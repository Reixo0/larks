use std::ffi::{OsStr, OsString};
use std::os::fd::OwnedFd;
use std::process::Stdio;
use std::time::{Duration, Instant};

use larks_core::topology::SCALE_BASE;
use smithay::desktop::Window;
use smithay::input::pointer::{Focus, GrabStartData};
use smithay::reexports::calloop::timer::{TimeoutAction, Timer};
use smithay::reexports::calloop::{EventLoop, LoopHandle, RegistrationToken};
use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::protocol::wl_surface::WlSurface;
use smithay::reexports::wayland_server::{Client, DisplayHandle};
use smithay::utils::{Logical, Point, Rectangle, SERIAL_COUNTER, Size};
use smithay::wayland::compositor::CompositorClientState;
use smithay::wayland::seat::WaylandFocus;
use smithay::wayland::selection::SelectionTarget;
use smithay::wayland::selection::data_device::{
    clear_data_device_selection, current_data_device_selection_userdata,
    request_data_device_client_selection, set_data_device_selection,
};
use smithay::wayland::xwayland_keyboard_grab::{
    XWaylandKeyboardGrabHandler, XWaylandKeyboardGrabState,
};
use smithay::wayland::xwayland_shell::{XWaylandShellHandler, XWaylandShellState};
use smithay::xwayland::xwm::settings::Value as XSettingValue;
use smithay::xwayland::xwm::{Reorder, ResizeEdge, WmWindowProperty, XwmId};
use smithay::xwayland::{
    X11Surface, X11Wm, XWayland, XWaylandClientData, XWaylandEvent, XwmHandler,
};
use tracing::{debug, error, info, warn};

#[cfg(feature = "flutter")]
use super::super::PendingWindowEvent;
use super::super::RuntimeState;
use super::focus::request_keyboard_focus;
use super::window_management::activate_window;
use super::window_management::{
    ManagedClientStateRequest, apply_managed_client_state_request, managed_client_grab_allowed,
};
#[cfg(feature = "flutter")]
use super::window_management::{
    apply_managed_minimize, queue_restored_window_state, queue_window_placement,
};
use super::{
    KeyboardFocusTarget, MoveSurfaceGrab, ResizeEdges, ResizeSurfaceGrab, WindowIdentity,
    centered_transient_geometry, clamp_window_geometry, constrain_dimension,
    pointer_grab_drives_window,
};
#[cfg(feature = "flutter")]
use super::{WindowPlacementChange, WindowPlacementPhase};

const XWAYLAND_BASE_DPI: u32 = 96;
const XWAYLAND_SCALE_MODE_ENV: &str = "LARKS_XWAYLAND_SCALE_MODE";

/// The complete optional Xwayland subsystem.
///
/// Keeping every X11-owned resource behind this boundary makes runtime
/// disablement an absent value and compile-time disablement an empty facade.
pub(crate) struct XWaylandState {
    active: Option<ActiveXWayland>,
}

struct ActiveXWayland {
    shell_state: XWaylandShellState,
    _keyboard_grab_state: XWaylandKeyboardGrabState,
    xwm: Option<X11Wm>,
    #[cfg(feature = "flutter")]
    xembed_tray: Option<super::super::xembed_tray::XEmbedTray>,
    client: Client,
    source: RegistrationToken,
    /// When Xwayland died lately.
    deaths: Vec<Instant>,
    scale_mode: XWaylandScaleMode,
    scale_120: u32,
    /// The shell's own, and what a game leaves of it.
    engine_scale_120: u32,
    percent: u8,
    display: u32,
    /// The connector X11 apps were told is the main screen, or that there is
    /// none. Unset until they were told, and after the screens change.
    #[cfg(feature = "flutter")]
    main_screen: Option<Option<String>>,
}

/// Deaths of Xwayland within a minute after which it stays down.
const DEATHS_IN_A_ROW: usize = 5;

/// Starts Xwayland, on `display` if one is given.
fn launch(
    loop_handle: &LoopHandle<'static, RuntimeState>,
    display_handle: &DisplayHandle,
    display: Option<u32>,
    scale_120: u32,
    cursor_size: u32,
) -> Result<(RegistrationToken, Client, u32), Box<dyn std::error::Error>> {
    let xwayland_args = ["-dpi".to_owned(), dpi(scale_120).to_string()];
    let mut environment = vec![(
        OsString::from("XCURSOR_SIZE"),
        OsString::from(cursor_size.to_string()),
    )];
    #[cfg(feature = "flutter")]
    if let Some(cursor_environment) = crate::xcursor_sentinel::environment() {
        environment.extend(
            cursor_environment
                .into_iter()
                .map(|(name, value)| (OsString::from(name), OsString::from(value))),
        );
    }

    // Smithay has no pre-exec hook here. Temporarily widen this spawning
    // thread, synchronized with our guard, so Xwayland gets the app domain.
    let (source, client) = crate::cpu_scheduling::with_application_affinity(|| {
        XWayland::spawn(
            display_handle,
            display,
            environment,
            xwayland_args,
            true,
            Stdio::null(),
            // Why it stops is written nowhere else.
            Stdio::inherit(),
            |_| {},
        )
    })?;
    client
        .get_data::<XWaylandClientData>()
        .expect("Xwayland client is missing compositor state")
        .compositor_state
        .set_client_scale(client_scale(scale_120));
    let xdisplay = source.display_number();
    let xwm_loop_handle = loop_handle.clone();
    let xwm_display_handle = display_handle.clone();
    let xwm_client = client.clone();
    let token = loop_handle
        .insert_source(source, move |event, _, state| match event {
            XWaylandEvent::Ready {
                x11_socket,
                display_number,
            } => match X11Wm::start_wm(
                xwm_loop_handle.clone(),
                &xwm_display_handle,
                x11_socket,
                xwm_client.clone(),
            ) {
                Ok(mut xwm) => {
                    let Some(frontend) = state.wayland.as_mut() else {
                        error!(
                            display_number,
                            "Xwayland became ready without Wayland frontend state"
                        );
                        return;
                    };
                    let cursor_size = frontend.settings.cursor_size();
                    let active = frontend
                        .xwayland
                        .active
                        .as_mut()
                        .expect("Xwayland became ready after being disabled");
                    if let Err(error) =
                        publish_settings(&mut xwm, active.scale_120, cursor_size)
                    {
                        error!(%error, "could not publish Xwayland settings");
                    }
                    active.xwm = Some(xwm);
                    #[cfg(feature = "flutter")]
                    match super::super::xembed_tray::XEmbedTray::start(OsString::from(format!(
                        ":{}",
                        active.display
                    ))) {
                        Ok(tray) => active.xembed_tray = Some(tray),
                        Err(error) => {
                            warn!(%error, "could not start the XEmbed tray host")
                        }
                    }
                    info!(
                        display = %format_args!(":{display_number}"),
                        scale = client_scale(active.scale_120),
                        scale_mode = ?active.scale_mode,
                        dpi = dpi(active.scale_120),
                        cursor_size,
                        "Xwayland is ready"
                    );
                    state.scene_sync.mark_dirty();
                }
                Err(error) => {
                    error!(
                        %error,
                        display_number,
                        "could not start the Xwayland window manager"
                    );
                }
            },
            XWaylandEvent::Error => {
                error!(
                    display = %format_args!(":{xdisplay}"),
                    "Xwayland exited during startup"
                );
            }
        })?;

    Ok((token, client, xdisplay))
}

/// Xwayland is gone, and its apps with it: takes their windows away and
/// starts it again on the same display, for the apps opened next.
fn xwayland_died(state: &mut RuntimeState) {
    let windows: Vec<X11Surface> = state
        .frontend()
        .space
        .elements()
        .filter_map(|window| window.x11_surface().cloned())
        .collect();
    for surface in windows {
        unmap_x11_window(state, &surface);
        if let Some(root) = root_surface_for_x11(&surface) {
            state.frontend_mut().remove_surface_state(&root, false);
        }
    }
    state.scene_sync.mark_dirty();
    let frontend = state.frontend_mut();
    let handle = frontend.loop_handle.clone();
    let Some(active) = frontend.xwayland.active.as_mut() else {
        return;
    };
    active.xwm = None;
    #[cfg(feature = "flutter")]
    {
        active.xembed_tray = None;
        active.main_screen = None;
    }
    // Lets go of the display's lock and sockets.
    handle.remove(active.source);
    let now = Instant::now();
    active
        .deaths
        .retain(|death| now.duration_since(*death) < Duration::from_secs(60));
    active.deaths.push(now);
    if active.deaths.len() >= DEATHS_IN_A_ROW {
        error!("Xwayland keeps stopping; X11 apps stay off until Larks restarts");
        return;
    }
    let mut tries = 0;
    let timer = Timer::from_duration(Duration::from_millis(500));
    if let Err(error) = handle.insert_source(timer, move |_, _, state| {
        tries += 1;
        match relaunch(state) {
            Ok(()) => TimeoutAction::Drop,
            // The old one may still hold the display.
            Err(error) if tries < 20 => {
                debug!(%error, "Xwayland cannot start yet");
                TimeoutAction::ToDuration(Duration::from_millis(500))
            }
            Err(error) => {
                error!(%error, "could not start Xwayland again");
                TimeoutAction::Drop
            }
        }
    }) {
        error!(%error, "could not plan the restart of Xwayland");
    }
}

fn relaunch(state: &mut RuntimeState) -> Result<(), Box<dyn std::error::Error>> {
    let Some(frontend) = state.wayland.as_mut() else {
        return Ok(());
    };
    let cursor_size = frontend.settings.cursor_size();
    let Some(active) = frontend.xwayland.active.as_mut() else {
        return Ok(());
    };
    let (source, client, _) = launch(
        &frontend.loop_handle,
        &frontend.display_handle,
        Some(active.display),
        active.scale_120,
        cursor_size,
    )?;
    active.source = source;
    active.client = client;
    info!(display = active.display, "started Xwayland again");
    Ok(())
}

impl XWaylandState {
    pub(super) fn start(
        enabled: bool,
        event_loop: &mut EventLoop<'static, RuntimeState>,
        display_handle: &DisplayHandle,
        engine_scale_120: u32,
        settings: &super::SettingsManager,
    ) -> Result<Self, Box<dyn std::error::Error>> {
        if !enabled {
            info!("Xwayland disabled for this session");
            return Ok(Self { active: None });
        }

        let shell_state = XWaylandShellState::new::<RuntimeState>(display_handle);
        let keyboard_grab_state = XWaylandKeyboardGrabState::new::<RuntimeState>(display_handle);
        let scale_mode = scale_mode_from_environment();
        let scale_120 = scale_for_engine(engine_scale_120, scale_mode);
        let (source, client, xdisplay) = launch(
            &event_loop.handle(),
            display_handle,
            None,
            scale_120,
            settings.cursor_size(),
        )?;

        Ok(Self {
            active: Some(ActiveXWayland {
                shell_state,
                _keyboard_grab_state: keyboard_grab_state,
                xwm: None,
                #[cfg(feature = "flutter")]
                xembed_tray: None,
                client,
                source,
                deaths: Vec::new(),
                scale_mode,
                scale_120,
                engine_scale_120,
                percent: 100,
                display: xdisplay,
                #[cfg(feature = "flutter")]
                main_screen: None,
            }),
        })
    }

    pub(super) fn display_name(&self) -> Option<OsString> {
        self.active
            .as_ref()
            .map(|active| OsString::from(format!(":{}", active.display)))
    }

    pub(super) fn raise_windows(&mut self, windows: &[Window]) {
        let Some(xwm) = self.active.as_mut().and_then(|active| active.xwm.as_mut()) else {
            return;
        };
        for window in windows {
            let Some(surface) = window.x11_surface() else {
                continue;
            };
            // Override-redirect popups are absent from XWM's EWMH stack and
            // are already placed by Xwayland at map time.
            if surface.is_override_redirect() {
                continue;
            }
            if let Err(error) = xwm.raise_window(surface) {
                warn!(
                    %error,
                    window = surface.window_id(),
                    "could not synchronize X11 stacking order"
                );
            }
        }
    }

    pub(super) fn publish_selection(
        &mut self,
        selection: SelectionTarget,
        mime_types: Option<Vec<String>>,
    ) -> Result<(), String> {
        let Some(xwm) = self.active.as_mut().and_then(|active| active.xwm.as_mut()) else {
            return Ok(());
        };
        xwm.new_selection(selection, mime_types)
            .map_err(|error| error.to_string())
    }

    pub(super) fn send_selection(
        &mut self,
        selection: SelectionTarget,
        mime_type: String,
        fd: OwnedFd,
    ) -> Result<(), String> {
        self.active
            .as_mut()
            .and_then(|active| active.xwm.as_mut())
            .ok_or_else(|| "Xwayland clipboard owner disappeared".to_owned())?
            .send_selection(selection, mime_type, fd)
            .map_err(|error| error.to_string())
    }

    #[cfg(feature = "flutter")]
    pub(crate) fn take_xembed_event_signal(&self) -> bool {
        self.active
            .as_ref()
            .and_then(|active| active.xembed_tray.as_ref())
            .is_some_and(super::super::xembed_tray::XEmbedTray::take_event_signal)
    }

    #[cfg(feature = "flutter")]
    pub(crate) fn try_xembed_event(&self) -> Option<crate::xembed_tray_protocol::XEmbedTrayEvent> {
        self.active
            .as_ref()
            .and_then(|active| active.xembed_tray.as_ref())
            .and_then(super::super::xembed_tray::XEmbedTray::try_event)
    }

    #[cfg(feature = "flutter")]
    pub(crate) fn invoke_xembed(
        &self,
        command: crate::xembed_tray_protocol::XEmbedTrayCommand,
    ) -> bool {
        self.active
            .as_ref()
            .and_then(|active| active.xembed_tray.as_ref())
            .is_some_and(|tray| tray.invoke(command))
    }

    #[cfg(feature = "flutter")]
    pub(crate) fn request_xembed_replay(&self) {
        if let Some(tray) = self
            .active
            .as_ref()
            .and_then(|active| active.xembed_tray.as_ref())
        {
            tray.request_replay();
        }
    }
}

pub(super) fn client_compositor_state(client: &Client) -> Option<&CompositorClientState> {
    client
        .get_data::<XWaylandClientData>()
        .map(|data| &data.compositor_state)
}

pub(super) fn is_client(client: &Client) -> bool {
    client.get_data::<XWaylandClientData>().is_some()
}

pub(super) fn surface_client_scale(surface: &WlSurface) -> Option<f64> {
    surface.client().and_then(|client| {
        client
            .get_data::<XWaylandClientData>()
            .map(|data| data.compositor_state.client_scale())
    })
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum XWaylandScaleMode {
    Fractional,
    Integer,
}

impl XWaylandScaleMode {
    fn parse(value: Option<&OsStr>) -> Option<Self> {
        match value.and_then(OsStr::to_str).map(str::trim) {
            None | Some("") | Some("fractional") => Some(Self::Fractional),
            Some("integer") => Some(Self::Integer),
            Some(_) => None,
        }
    }
}

pub(super) fn scale_mode_from_environment() -> XWaylandScaleMode {
    let value = std::env::var_os(XWAYLAND_SCALE_MODE_ENV);
    match XWaylandScaleMode::parse(value.as_deref()) {
        Some(mode) => mode,
        None => {
            warn!(
                variable = XWAYLAND_SCALE_MODE_ENV,
                value = ?value,
                "ignored invalid Xwayland scale mode; expected fractional or integer"
            );
            XWaylandScaleMode::Fractional
        }
    }
}

pub(super) fn scale_for_engine(engine_scale_120: u32, mode: XWaylandScaleMode) -> u32 {
    let scale_120 = engine_scale_120.max(SCALE_BASE);
    match mode {
        XWaylandScaleMode::Fractional => scale_120,
        XWaylandScaleMode::Integer => scale_120.div_ceil(SCALE_BASE).saturating_mul(SCALE_BASE),
    }
}

fn share(engine_scale_120: u32, percent: u8) -> u32 {
    (engine_scale_120 * u32::from(percent) + 50) / 100
}

pub(super) fn client_scale(scale_120: u32) -> f64 {
    f64::from(scale_120.max(SCALE_BASE)) / f64::from(SCALE_BASE)
}

fn scaled_dpi(scale_120: u32, integer_scale: u32) -> u32 {
    let numerator = u64::from(XWAYLAND_BASE_DPI).saturating_mul(u64::from(scale_120));
    let denominator = u64::from(SCALE_BASE).saturating_mul(u64::from(integer_scale.max(1)));
    let rounded = numerator.saturating_add(denominator / 2) / denominator;
    u32::try_from(rounded).unwrap_or(u32::MAX)
}

pub(super) fn dpi(scale_120: u32) -> u32 {
    scaled_dpi(scale_120.max(SCALE_BASE), 1)
}

fn gdk_window_scale(scale_120: u32) -> u32 {
    scale_120.max(SCALE_BASE) / SCALE_BASE
}

fn gdk_unscaled_dpi(scale_120: u32) -> u32 {
    scaled_dpi(scale_120.max(SCALE_BASE), gdk_window_scale(scale_120))
}

pub(super) fn publish_settings(
    xwm: &mut X11Wm,
    scale_120: u32,
    cursor_size: u32,
) -> Result<(), smithay::xwayland::xwm::SettingsError> {
    let xft_dpi = i32::try_from(dpi(scale_120).saturating_mul(1024)).unwrap_or(i32::MAX);
    let unscaled_dpi =
        i32::try_from(gdk_unscaled_dpi(scale_120).saturating_mul(1024)).unwrap_or(i32::MAX);
    let window_scale = i32::try_from(gdk_window_scale(scale_120)).unwrap_or(i32::MAX);
    let mut settings = vec![
        (
            "Gdk/WindowScalingFactor".to_owned(),
            XSettingValue::Integer(window_scale),
        ),
        (
            "Gdk/UnscaledDPI".to_owned(),
            XSettingValue::Integer(unscaled_dpi),
        ),
        (
            "Gtk/CursorThemeSize".to_owned(),
            XSettingValue::Integer(i32::try_from(cursor_size).unwrap_or(i32::MAX)),
        ),
        // XSettings is visible only to GTK's X11 backend. Publishing the XIM
        // arm here leaves native Wayland clients on GTK's automatic context.
        (
            "Gtk/IMModule".to_owned(),
            XSettingValue::String(
                crate::settings::x11_gtk_input_method_backend_fallback().to_owned(),
            ),
        ),
        ("Xft/DPI".to_owned(), XSettingValue::Integer(xft_dpi)),
    ];
    #[cfg(feature = "flutter")]
    if crate::xcursor_sentinel::is_active() {
        settings.push((
            "Gtk/CursorThemeName".to_owned(),
            XSettingValue::String(crate::xcursor_sentinel::THEME_NAME.to_owned()),
        ));
    }
    xwm.set_xsettings(settings.into_iter())
}

impl super::WaylandFrontend {
    /// X11 pixels per logical one, while Xwayland runs.
    pub(super) fn xwayland_client_scale(&self) -> Option<f64> {
        let active = self.xwayland.active.as_ref()?;
        Some(client_scale(active.scale_120))
    }

    pub(super) fn set_xwayland_scale(
        &mut self,
        engine_scale_120: u32,
    ) -> Result<bool, Box<dyn std::error::Error>> {
        let Some(active) = self.xwayland.active.as_mut() else {
            return Ok(false);
        };
        active.engine_scale_120 = engine_scale_120;
        let scale_120 = scale_for_engine(
            share(engine_scale_120, active.percent),
            active.scale_mode,
        );
        if scale_120 == active.scale_120 {
            return Ok(false);
        }

        active
            .client
            .get_data::<XWaylandClientData>()
            .ok_or("Xwayland client is missing compositor state")?
            .compositor_state
            .set_client_scale(client_scale(scale_120));
        if let Some(xwm) = active.xwm.as_mut() {
            publish_settings(xwm, scale_120, self.settings.cursor_size())?;
        }
        active.scale_120 = scale_120;
        Ok(true)
    }

    /// Gives every X11 app `percent` of the screen's resolution.
    #[cfg(feature = "flutter")]
    pub(super) fn set_x11_percent(
        &mut self,
        percent: u8,
    ) -> Result<bool, Box<dyn std::error::Error>> {
        let Some(active) = self.xwayland.active.as_mut() else {
            return Ok(false);
        };
        if active.percent == percent {
            return Ok(false);
        }
        active.percent = percent;
        let engine_scale_120 = active.engine_scale_120;
        info!(percent, "X11 resolution follows the running game");
        self.set_xwayland_scale(engine_scale_120)
    }

    /// Makes the desk beside the phone X11's main screen: games take their
    /// resolution from it, and from the first screen, the phone, without one.
    /// Xwayland learns of a new screen a moment after us, so this is asked
    /// again whenever an X11 window opens.
    #[cfg(feature = "flutter")]
    pub(super) fn tell_x11_main_screen(&mut self) {
        let desk = self
            .phone_with_desk()
            .then(|| self.outputs.iter().find(|output| self.output_is_desk(output)))
            .flatten()
            .map(|output| output.output.clone());
        let name = desk.as_ref().map(|output| output.name());
        let Some(active) = self.xwayland.active.as_mut() else {
            return;
        };
        if active.main_screen.as_ref() == Some(&name) {
            return;
        }
        let Some(xwm) = active.xwm.as_mut() else {
            return;
        };
        match xwm.set_randr_primary_output(desk.as_ref()) {
            Ok(()) => {
                info!(screen = ?name, "told X11 apps their main screen");
                active.main_screen = Some(name);
            }
            Err(error) => debug!(%error, screen = ?name, "X11 does not know its main screen yet"),
        }
    }

    #[cfg(feature = "flutter")]
    pub(super) fn forget_x11_main_screen(&mut self) {
        if let Some(active) = self.xwayland.active.as_mut() {
            active.main_screen = None;
        }
    }

    #[cfg(feature = "flutter")]
    pub(crate) fn publish_xwayland_settings(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        let cursor_size = self.settings.cursor_size();
        if let Some(active) = self.xwayland.active.as_mut()
            && let Some(xwm) = active.xwm.as_mut()
        {
            publish_settings(xwm, active.scale_120, cursor_size)?;
        }
        Ok(())
    }

    pub(super) fn reconfigure_x11_for_scale(&self) -> Result<(), Box<dyn std::error::Error>> {
        for window in self.space.elements() {
            let Some(surface) = window.x11_surface() else {
                continue;
            };
            if !surface.is_override_redirect() {
                surface.configure(self.window_geometry_target(window))?;
            }
        }
        Ok(())
    }
}

fn window_for_x11(state: &RuntimeState, surface: &X11Surface) -> Option<Window> {
    state
        .wayland
        .as_ref()?
        .space
        .elements()
        .find(|window| window.x11_surface() == Some(surface))
        .cloned()
}

/// The pointer press that began on `window`, while the button is held.
fn x11_pointer_press(
    state: &RuntimeState,
    window: &Window,
) -> Option<GrabStartData<RuntimeState>> {
    let frontend = state.frontend();
    let root = frontend.window_root_surface(window)?;
    #[cfg(feature = "flutter")]
    if let Some(press) = frontend.held_client_pointer_press(&root) {
        return Some(press);
    }
    frontend
        .seat
        .get_pointer()?
        .grab_start_data()
        .filter(|start| {
            start
                .focus
                .as_ref()
                .is_some_and(|(focus, _)| focus.0 == root)
        })
}

fn root_surface_for_x11(surface: &X11Surface) -> Option<WlSurface> {
    surface.wl_surface()
}

fn initial_map_activates(override_redirect: bool) -> bool {
    !override_redirect
}

fn constrain_x11_size_to_output(
    mut geometry: Rectangle<i32, Logical>,
    output: Rectangle<i32, Logical>,
) -> Rectangle<i32, Logical> {
    geometry.size = Size::from((
        geometry.size.w.clamp(1, output.size.w.max(1)),
        geometry.size.h.clamp(1, output.size.h.max(1)),
    ));
    geometry
}

fn x11_monitor_geometry(
    geometry: Rectangle<i32, Logical>,
    physical_outputs: impl IntoIterator<Item = Rectangle<i32, Logical>>,
) -> Option<Rectangle<i32, Logical>> {
    let center = Point::from((
        geometry.loc.x.saturating_add(geometry.size.w / 2),
        geometry.loc.y.saturating_add(geometry.size.h / 2),
    ));
    super::choose_popup_output(physical_outputs, center, geometry)
}

fn initial_managed_x11_geometry(
    mut requested: Rectangle<i32, Logical>,
    output: Rectangle<i32, Logical>,
    anchor: Rectangle<i32, Logical>,
) -> Rectangle<i32, Logical> {
    if requested.size.w <= 0 || requested.size.h <= 0 {
        requested.size = Size::from((800, 600));
    }
    requested = constrain_x11_size_to_output(requested, output);
    centered_transient_geometry(requested.size, anchor, output)
}

/// Steam and its games open at the size, or in the full screen, set in them.
fn chooses_own_size(class: &str) -> bool {
    class == "steam" || class.starts_with("steam_app_")
}

#[cfg(any(feature = "flutter", test))]
fn map_x11_window(state: &mut RuntimeState, surface: X11Surface, override_redirect: bool) {
    if window_for_x11(state, &surface).is_some() {
        return;
    }
    if override_redirect && surface.class() == "larks-xembed-tray" {
        info!(
            window = surface.window_id(),
            "mapped the hidden XEmbed tray host"
        );
        return;
    }

    #[cfg(feature = "flutter")]
    state.frontend_mut().tell_x11_main_screen();
    let geometry = surface.last_configure();
    let window = Window::new_x11_window(surface.clone());
    let (configured, restored_record) = {
        let frontend = state.frontend_mut();
        let (configured, restored_record) = if override_redirect {
            (geometry, None)
        } else {
            let transient_parent = surface.is_transient_for().and_then(|parent_id| {
                frontend.space.elements().find_map(|candidate| {
                    candidate
                        .x11_surface()
                        .filter(|candidate| candidate.window_id() == parent_id)
                        .map(|_| frontend.window_geometry_target(candidate))
                })
            });
            let pointer = Point::<i32, Logical>::from((
                frontend.pointer_location.x.floor() as i32,
                frontend.pointer_location.y.floor() as i32,
            ));
            let output = transient_parent
                .and_then(|parent| {
                    frontend
                        .output_for_geometry(parent)
                        .map(|entry| entry.logical_geometry)
                })
                .or_else(|| {
                    #[cfg(feature = "flutter")]
                    if frontend.phone_with_desk() {
                        return frontend.new_window_output_geometry();
                    }
                    None
                })
                .or_else(|| {
                    frontend
                        .outputs
                        .iter()
                        .find(|entry| entry.logical_geometry.contains(pointer))
                        .map(|entry| entry.logical_geometry)
                })
                .or_else(|| frontend.outputs.first().map(|entry| entry.logical_geometry))
                .unwrap_or(frontend.desktop_bounds);
            let initial =
                initial_managed_x11_geometry(geometry, output, transient_parent.unwrap_or(output));
            // A window can ask for full screen before it opens.
            let initial = if surface.is_fullscreen() {
                output
            } else {
                initial
            };
            let identity = (!surface.is_fullscreen())
                .then(|| surface.class())
                .filter(|class| !chooses_own_size(class))
                .and_then(|class| WindowIdentity::x11(&class));
            let restored = identity.and_then(|identity| {
                transient_parent
                    .is_none()
                    .then(|| frontend.restored_placement_for_identity(&identity, output))
                    .flatten()
                    .map(|restored| (identity, restored))
            });
            match restored {
                Some((identity, mut restored)) => {
                    let minimum = surface.min_size().unwrap_or_else(|| Size::from((1, 1)));
                    let maximum = surface.max_size().unwrap_or_else(|| Size::from((0, 0)));
                    restored.geometry.size = Size::from((
                        constrain_dimension(restored.geometry.size.w, minimum.w, maximum.w),
                        constrain_dimension(restored.geometry.size.h, minimum.h, maximum.h),
                    ));
                    if let Some(output) = frontend.output_for_geometry(restored.geometry) {
                        restored.geometry =
                            clamp_window_geometry(restored.geometry, output.logical_geometry);
                    }
                    #[cfg(feature = "flutter")]
                    let target = frontend.apply_restored_window_state(
                        &window,
                        restored.geometry,
                        restored.state,
                    );
                    #[cfg(not(feature = "flutter"))]
                    let target = restored.geometry;
                    (target, Some((identity, restored)))
                }
                None => (initial, None),
            }
        };
        // Override-redirect surfaces are client-owned popups. Mapping one may
        // raise it visually, but must not clear the managed owner's active
        // state or publish the popup itself as the active desktop window.
        frontend.space.map_element(
            window.clone(),
            configured.loc,
            initial_map_activates(override_redirect),
        );
        frontend.update_window_output_membership(&window);
        if !override_redirect {
            frontend.announce_foreign_toplevel(&window);
            for candidate in frontend.space.elements() {
                let changed = candidate.set_activated(candidate == &window);
                if changed && let Some(toplevel) = candidate.toplevel() {
                    toplevel.send_pending_configure();
                }
            }
        }
        (configured, restored_record)
    };

    if let Some((identity, restored)) = restored_record.as_ref() {
        info!(
            backend = ?identity.backend(),
            app_id = identity.app_id(),
            x = configured.loc.x,
            y = configured.loc.y,
            width = configured.size.w,
            height = configured.size.h,
            maximized = restored.state.maximized,
            fullscreen = restored.state.fullscreen,
            "restored saved window placement"
        );
    }

    if !override_redirect && let Err(error) = surface.configure(configured) {
        warn!(%error, window = surface.window_id(), "could not configure a new X11 window");
    }
    if !override_redirect {
        // Publish the compositor's bounded geometry immediately. The game's
        // first buffer may still have virtual-desktop dimensions until it
        // handles ConfigureNotify; exposing that stale size to Flutter makes
        // the window span both monitors for at least one scene generation.
        state
            .frontend_mut()
            .set_window_geometry_target(&window, configured);
        #[cfg(feature = "flutter")]
        state.frontend_mut().configure_mobile_window(&window);
        #[cfg(feature = "flutter")]
        if let Some((_, restored)) = restored_record {
            queue_restored_window_state(state, &window, restored, configured);
        }
    }

    if !override_redirect {
        let keyboard = state
            .frontend()
            .seat
            .get_keyboard()
            .expect("seat has no keyboard");
        request_keyboard_focus(
            state,
            &keyboard,
            Some(KeyboardFocusTarget::X11(surface.clone())),
            SERIAL_COUNTER.next_serial(),
        );
        #[cfg(feature = "flutter")]
        if let Some(window_id) = state.wayland.as_ref().and_then(|frontend| {
            surface
                .wl_surface()
                .and_then(|root| frontend.surface_id(&root))
        }) {
            state
                .window_events
                .pending
                .push(PendingWindowEvent::Activated(window_id));
        }
    }
    state.scene_sync.mark_dirty();
    info!(
        window = surface.window_id(),
        override_redirect,
        title = surface.title(),
        class = surface.class(),
        "mapped X11 window"
    );
}

fn unmap_x11_window(state: &mut RuntimeState, surface: &X11Surface) {
    let Some(window) = window_for_x11(state, surface) else {
        return;
    };
    let keyboard = state
        .frontend()
        .seat
        .get_keyboard()
        .expect("seat has no keyboard");
    let was_focused = matches!(
        keyboard.current_focus(),
        Some(KeyboardFocusTarget::X11(ref focused)) if focused == surface
    );
    let next_focus = {
        let frontend = state.frontend_mut();
        #[cfg(feature = "flutter")]
        frontend.invalidate_window_input_routes(&window);
        frontend.remember_window_placement(&window);
        if let Some(root) = frontend.window_root_surface(&window) {
            frontend.remove_foreign_toplevel(&root);
            #[cfg(feature = "flutter")]
            frontend.remove_window_output_membership(&root);
        }
        frontend.space.unmap_elem(&window);
        if was_focused {
            let next = frontend
                .space
                .elements()
                .rfind(|candidate| {
                    // Not an app behind the one in front: on the phone that
                    // brought up a hidden app whenever a game closed.
                    candidate
                        .x11_surface()
                        .is_none_or(|x11| !x11.is_override_redirect())
                        && !frontend.window_in_background(candidate)
                })
                .cloned();
            for candidate in frontend.space.elements() {
                let changed = candidate.set_activated(next.as_ref() == Some(candidate));
                if changed && let Some(toplevel) = candidate.toplevel() {
                    toplevel.send_pending_configure();
                }
            }
            next.and_then(|window| frontend.keyboard_focus_for_window(&window))
        } else {
            None
        }
    };
    if !surface.is_override_redirect()
        && let Err(error) = surface.set_mapped(false)
    {
        warn!(%error, window = surface.window_id(), "could not unmap X11 window");
    }
    if was_focused {
        #[cfg(feature = "flutter")]
        let next_window_id = next_focus.as_ref().and_then(|focus| {
            let root = focus.wl_surface()?;
            state
                .wayland
                .as_ref()
                .and_then(|frontend| frontend.surface_id(&root))
        });
        request_keyboard_focus(state, &keyboard, next_focus, SERIAL_COUNTER.next_serial());
        #[cfg(feature = "flutter")]
        if let Some(window_id) = next_window_id {
            state
                .window_events
                .pending
                .push(PendingWindowEvent::Activated(window_id));
        }
    }
    state.scene_sync.mark_dirty();
}

impl XWaylandShellHandler for RuntimeState {
    fn xwayland_shell_state(&mut self) -> &mut XWaylandShellState {
        &mut self
            .frontend_mut()
            .xwayland
            .active
            .as_mut()
            .expect("Xwayland shell requested while Xwayland is disabled")
            .shell_state
    }

    fn surface_associated(&mut self, _xwm: XwmId, wl_surface: WlSurface, surface: X11Surface) {
        let frontend = self.frontend_mut();
        let stable_id = frontend.register_window(&wl_surface).get();
        let mapped_window = {
            frontend
                .space
                .elements()
                .find(|window| window.x11_surface() == Some(&surface))
                .cloned()
        };
        if let Some(window) = mapped_window {
            // Xwayland may map the X11 window before its wl_surface becomes
            // associated. The initial map cannot index a root surface in that
            // ordering, so finish the one-time membership update here.
            frontend.update_window_output_membership(&window);
            if !surface.is_override_redirect() {
                frontend.announce_foreign_toplevel(&window);
            }
            #[cfg(feature = "flutter")]
            {
                frontend.configure_mobile_window(&window);
                frontend.place_under_first_fullscreen(&window);
            }
        }
        #[cfg(feature = "flutter")]
        let focused = matches!(
            frontend
                .seat
                .get_keyboard()
                .and_then(|keyboard| keyboard.current_focus()),
            Some(KeyboardFocusTarget::X11(ref candidate)) if candidate == &surface
        );
        debug!(
            window = surface.window_id(),
            surface = ?wl_surface.id(),
            "associated X11 window with Wayland surface"
        );
        #[cfg(feature = "flutter")]
        if focused {
            self.window_events
                .pending
                .push(PendingWindowEvent::Activated(stable_id));
        }
        #[cfg(not(feature = "flutter"))]
        let _ = stable_id;
        self.scene_sync.mark_dirty();
    }
}

impl XWaylandKeyboardGrabHandler for RuntimeState {
    fn keyboard_focus_for_xsurface(&self, surface: &WlSurface) -> Option<KeyboardFocusTarget> {
        let frontend = self.wayland.as_ref()?;
        let window = frontend.window_for_root_surface(surface)?;
        frontend.keyboard_focus_for_window(&window)
    }
}

impl XwmHandler for RuntimeState {
    fn xwm_state(&mut self, _xwm: XwmId) -> &mut X11Wm {
        self.frontend_mut()
            .xwayland
            .active
            .as_mut()
            .expect("Xwayland handler requested while Xwayland is disabled")
            .xwm
            .as_mut()
            .expect("missing Xwayland window manager")
    }

    fn new_window(&mut self, _xwm: XwmId, _window: X11Surface) {}

    fn new_override_redirect_window(&mut self, _xwm: XwmId, _window: X11Surface) {}

    fn map_window_request(&mut self, _xwm: XwmId, window: X11Surface) {
        if let Err(error) = window.set_mapped(true) {
            warn!(%error, window = window.window_id(), "could not grant X11 map request");
            return;
        }
        map_x11_window(self, window, false);
    }

    fn mapped_override_redirect_window(&mut self, _xwm: XwmId, window: X11Surface) {
        map_x11_window(self, window, true);
    }

    fn unmapped_window(&mut self, _xwm: XwmId, window: X11Surface) {
        unmap_x11_window(self, &window);
    }

    fn destroyed_window(&mut self, _xwm: XwmId, window: X11Surface) {
        unmap_x11_window(self, &window);
        if let Some(root) = root_surface_for_x11(&window) {
            self.frontend_mut().remove_surface_state(&root, false);
        }
    }

    fn configure_request(
        &mut self,
        xwm: XwmId,
        window: X11Surface,
        x: Option<i32>,
        y: Option<i32>,
        width: Option<u32>,
        height: Option<u32>,
        _reorder: Option<Reorder>,
    ) {
        let element = window_for_x11(self, &window);
        #[cfg(feature = "flutter")]
        let geometry_authoritative = element
            .as_ref()
            .is_some_and(|element| self.frontend().window_geometry_authoritative(element));
        #[cfg(not(feature = "flutter"))]
        let geometry_authoritative = false;
        let mut geometry = element.as_ref().map_or_else(
            || window.last_configure(),
            |element| self.frontend().window_geometry_target(element),
        );
        if geometry_authoritative {
            if let Some(element) = element {
                #[cfg(feature = "flutter")]
                if x11_pointer_press(self, &element).is_some() {
                    info!(
                        window = window.window_id(),
                        ?x,
                        ?y,
                        "X11 app asked to place a window whose place Larks holds"
                    );
                }
                self.frontend_mut()
                    .reassert_window_geometry_target(&element);
            }
            self.scene_sync.mark_dirty();
            return;
        }
        // An app that answers each step of a drag with the size it had before
        // would pull the window back from the pointer.
        let dragged = element.as_ref().is_some_and(|element| {
            self.frontend()
                .seat
                .get_pointer()
                .is_some_and(|pointer| pointer_grab_drives_window(&pointer, element))
        });
        if dragged {
            return;
        }
        // An app that moves its window itself while the button is held on its
        // own title bar, as Steam does, gets the move every other app asks
        // for: the window then follows the pointer and not the app's answers.
        let own_size = |asked: Option<u32>, now: i32| {
            asked.is_none_or(|asked| i32::try_from(asked).is_ok_and(|asked| asked == now))
        };
        let moves = x.is_some_and(|x| x != geometry.loc.x) || y.is_some_and(|y| y != geometry.loc.y);
        #[cfg(feature = "flutter")]
        if moves
            && element
                .as_ref()
                .is_some_and(|element| x11_pointer_press(self, element).is_some())
        {
            info!(
                window = window.window_id(),
                ?x,
                ?y,
                ?width,
                ?height,
                ?geometry,
                "X11 app places its window while a button is held on it"
            );
        }
        if moves
            && own_size(width, geometry.size.w)
            && own_size(height, geometry.size.h)
            && element
                .as_ref()
                .is_some_and(|element| x11_pointer_press(self, element).is_some())
        {
            info!(window = window.window_id(), "X11 app moves its own window");
            self.move_request(xwm, window, 1);
            return;
        }
        if let Some(width) = width {
            geometry.size.w = i32::try_from(width).unwrap_or(i32::MAX).clamp(1, 16_384);
        }
        if let Some(height) = height {
            geometry.size.h = i32::try_from(height).unwrap_or(i32::MAX).clamp(1, 16_384);
        }
        if let Some(element) = element {
            let output_geometry = {
                let frontend = self.frontend();
                x11_monitor_geometry(
                    frontend.window_geometry_target(&element),
                    frontend.outputs.iter().map(|entry| entry.logical_geometry),
                )
            };
            if let Some(output_geometry) = output_geometry {
                if window.is_fullscreen() || window.is_maximized() {
                    geometry = output_geometry;
                } else {
                    geometry = constrain_x11_size_to_output(geometry, output_geometry);
                }
            }
            self.frontend_mut()
                .set_window_geometry_target(&element, geometry);
        } else if let Err(error) = window.configure(geometry) {
            warn!(%error, window = window.window_id(), "could not grant unmapped X11 configure request");
        }
        self.scene_sync.mark_dirty();
    }

    fn configure_notify(
        &mut self,
        _xwm: XwmId,
        window: X11Surface,
        geometry: Rectangle<i32, Logical>,
        _above: Option<u32>,
    ) {
        let Some(element) = window_for_x11(self, &window) else {
            return;
        };
        let frontend = self.frontend_mut();
        if window.is_override_redirect() {
            // Override-redirect geometry belongs to the client. Menus, combo
            // boxes and other popup surfaces must follow it exactly.
            frontend
                .space
                .map_element(element.clone(), geometry.loc, false);
        } else {
            // ConfigureNotify also follows compositor-issued X11 configures.
            // Feeding that notification back into Space gives the client a
            // second location authority and makes moves drift by frame extents
            // or by a stale pre-grab coordinate. Managed placement is always
            // owned by the compositor.
            let target = frontend.window_geometry_target(&element);
            frontend.space.relocate_element(&element, target.loc);
        }
        frontend.update_window_output_membership(&element);
        frontend.refresh_image_copy_constraints_if_changed();
        self.scene_sync.mark_dirty();
    }

    fn property_notify(&mut self, _xwm: XwmId, window: X11Surface, _property: WmWindowProperty) {
        if let Some(element) = window_for_x11(self, &window) {
            self.frontend_mut().update_foreign_toplevel(&element);
        }
        self.scene_sync.mark_dirty();
    }

    fn maximize_request(&mut self, _xwm: XwmId, window: X11Surface) {
        if let Some(window) = window_for_x11(self, &window) {
            apply_managed_client_state_request(self, &window, ManagedClientStateRequest::Maximize);
        }
    }

    fn unmaximize_request(&mut self, _xwm: XwmId, window: X11Surface) {
        if let Some(window) = window_for_x11(self, &window) {
            apply_managed_client_state_request(
                self,
                &window,
                ManagedClientStateRequest::Unmaximize,
            );
        }
    }

    fn fullscreen_request(&mut self, _xwm: XwmId, window: X11Surface) {
        if let Some(window) = window_for_x11(self, &window) {
            apply_managed_client_state_request(
                self,
                &window,
                ManagedClientStateRequest::Fullscreen(None),
            );
        }
    }

    fn unfullscreen_request(&mut self, _xwm: XwmId, window: X11Surface) {
        if let Some(window) = window_for_x11(self, &window) {
            apply_managed_client_state_request(
                self,
                &window,
                ManagedClientStateRequest::Unfullscreen,
            );
        }
    }

    fn minimize_request(&mut self, _xwm: XwmId, _window: X11Surface) {
        #[cfg(feature = "flutter")]
        if let Some(window) = window_for_x11(self, &_window) {
            apply_managed_minimize(self, &window, true);
        }
    }

    fn unminimize_request(&mut self, _xwm: XwmId, window: X11Surface) {
        #[cfg(feature = "flutter")]
        if let Some(window) = window_for_x11(self, &window) {
            apply_managed_minimize(self, &window, false);
        }
    }

    fn resize_request(&mut self, _xwm: XwmId, window: X11Surface, _button: u32, edge: ResizeEdge) {
        let Some(element) = window_for_x11(self, &window) else {
            return;
        };
        if !managed_client_grab_allowed(self, &element) {
            return;
        }
        let pointer = self
            .frontend()
            .seat
            .get_pointer()
            .expect("seat has no pointer");
        if pointer_grab_drives_window(&pointer, &element) {
            debug!(
                window = window.window_id(),
                "ignored repeated X11 resize during an active grab"
            );
            return;
        }
        let Some(start_data) = x11_pointer_press(self, &element) else {
            debug!(
                window = window.window_id(),
                "ignored X11 resize without a pointer grab"
            );
            return;
        };
        let geometry = self.frontend().window_geometry_target(&element);
        #[cfg(feature = "flutter")]
        queue_window_placement(
            self,
            &element,
            geometry,
            WindowPlacementPhase::Begin,
            WindowPlacementChange::Resize,
        );
        self.frontend()
            .prepare_window_interactive_resize(&element, geometry.size, false);
        pointer.set_grab(
            self,
            ResizeSurfaceGrab::new(
                start_data,
                element,
                ResizeEdges::from_x11(edge),
                geometry.loc,
                geometry.size,
            ),
            SERIAL_COUNTER.next_serial(),
            Focus::Clear,
        );
        self.scene_sync.mark_dirty();
    }

    fn move_request(&mut self, _xwm: XwmId, window: X11Surface, _button: u32) {
        let Some(element) = window_for_x11(self, &window) else {
            info!(
                window = window.window_id(),
                "X11 app asked to move a window Larks does not show"
            );
            return;
        };
        // As with a Wayland app's own title bar: off a maximized or snapped
        // place too.
        #[cfg(feature = "flutter")]
        if self.frontend().window_on_desk(&element) {
            let pointer = self
                .frontend()
                .seat
                .get_pointer()
                .expect("seat has no pointer");
            if pointer_grab_drives_window(&pointer, &element) {
                info!(
                    window = window.window_id(),
                    "X11 app asked to move its window during a move"
                );
                return;
            }
            match x11_pointer_press(self, &element) {
                Some(held) => {
                    super::window_management::move_desk_window(self, &element, Some(held.button));
                }
                None => info!(
                    window = window.window_id(),
                    "X11 app asked to move its window with no button held on it"
                ),
            }
            return;
        }
        if !managed_client_grab_allowed(self, &element) {
            return;
        }
        let pointer = self
            .frontend()
            .seat
            .get_pointer()
            .expect("seat has no pointer");
        if pointer_grab_drives_window(&pointer, &element) {
            debug!(
                window = window.window_id(),
                "ignored repeated X11 move during an active grab"
            );
            return;
        }
        let Some(start_data) = x11_pointer_press(self, &element) else {
            debug!(
                window = window.window_id(),
                "ignored X11 move without a pointer grab"
            );
            return;
        };
        let initial_location = self
            .frontend()
            .space
            .element_location(&element)
            .unwrap_or_default();
        // Flutter follows a native move through a retained paint translation
        // that is enabled only by this begin packet. Without it, every update
        // during the grab stays invisible until the end packet commits.
        #[cfg(feature = "flutter")]
        {
            let geometry = self.frontend().window_geometry_target(&element);
            queue_window_placement(
                self,
                &element,
                geometry,
                WindowPlacementPhase::Begin,
                WindowPlacementChange::Move,
            );
        }
        pointer.set_grab(
            self,
            MoveSurfaceGrab::new(start_data, element, initial_location),
            SERIAL_COUNTER.next_serial(),
            Focus::Clear,
        );
        self.scene_sync.mark_dirty();
    }

    fn active_window_request(
        &mut self,
        _xwm: XwmId,
        window: X11Surface,
        _timestamp: u32,
        _currently_active_window: Option<X11Surface>,
    ) {
        if !self.client_activation_permitted() {
            debug!(
                window = window.window_id(),
                "rejected X11 activation while locked"
            );
            return;
        }
        let Some(window) = window_for_x11(self, &window) else {
            return;
        };
        // As on Android, a game that waits in the background does not come
        // forward by itself: Wine asks for it when the screens change.
        #[cfg(feature = "flutter")]
        if self.frontend().waiting_game(&window) {
            info!("kept a game in the background from coming forward by itself");
            return;
        }
        if activate_window(self, &window, SERIAL_COUNTER.next_serial()) {
            debug!("honored X11 active-window request");
        }
    }

    fn allow_selection_access(&mut self, xwm: XwmId, selection: SelectionTarget) -> bool {
        #[cfg(feature = "flutter")]
        if self.secure_session_locked() {
            return false;
        }
        if selection != SelectionTarget::Clipboard {
            return false;
        }
        self.wayland
            .as_ref()
            .and_then(|frontend| frontend.seat.get_keyboard())
            .and_then(|keyboard| keyboard.current_focus())
            .and_then(|focus| focus.wl_surface().map(|surface| surface.into_owned()))
            .and_then(|surface| {
                self.wayland.as_ref()?.space.elements().find_map(|window| {
                    let x11 = window.x11_surface()?;
                    (x11.wl_surface().as_ref() == Some(&surface)).then(|| x11.xwm_id())
                })
            })
            .flatten()
            == Some(xwm)
    }

    fn send_selection(
        &mut self,
        _xwm: XwmId,
        selection: SelectionTarget,
        mime_type: String,
        fd: OwnedFd,
    ) {
        #[cfg(feature = "flutter")]
        if self.secure_session_locked() {
            return;
        }
        if selection != SelectionTarget::Clipboard {
            return;
        }
        let retained_item_id = current_data_device_selection_userdata(&self.frontend().seat)
            .and_then(|selection| selection.history_item_id());
        if let Some(item_id) = retained_item_id {
            super::clipboard_io::send_retained_selection(self, item_id, &mime_type, fd);
            return;
        }
        if let Err(error) =
            request_data_device_client_selection(&self.frontend().seat, mime_type, fd)
        {
            error!(%error, "could not send Wayland clipboard data to Xwayland");
        }
    }

    fn new_selection(&mut self, _xwm: XwmId, selection: SelectionTarget, mime_types: Vec<String>) {
        #[cfg(feature = "flutter")]
        if self.secure_session_locked() {
            return;
        }
        if selection != SelectionTarget::Clipboard {
            return;
        }
        super::clipboard_io::observe_selection(
            self,
            super::clipboard_io::CaptureOwner::Xwayland,
            &mime_types,
        );
        let frontend = self.frontend();
        set_data_device_selection(
            &frontend.display_handle,
            &frontend.seat,
            mime_types,
            super::super::clipboard::ClipboardSelection::Xwayland,
        );
    }

    fn cleared_selection(&mut self, _xwm: XwmId, selection: SelectionTarget) {
        #[cfg(feature = "flutter")]
        if self.secure_session_locked() {
            return;
        }
        if selection != SelectionTarget::Clipboard {
            return;
        }
        let xwayland_owned = self
            .wayland
            .as_ref()
            .and_then(|frontend| current_data_device_selection_userdata(&frontend.seat))
            .is_some_and(|selection| selection.is_xwayland());
        if xwayland_owned {
            super::clipboard_io::observe_selection(
                self,
                super::clipboard_io::CaptureOwner::Xwayland,
                &[],
            );
            let frontend = self.frontend();
            clear_data_device_selection(&frontend.display_handle, &frontend.seat);
        }
    }

    fn disconnected(&mut self, _xwm: XwmId) {
        warn!("lost the Xwayland window-manager connection");
        xwayland_died(self);
    }
}

#[cfg(test)]
mod tests {
    use super::initial_map_activates;

    #[test]
    fn override_redirect_mapping_does_not_take_activation() {
        assert!(initial_map_activates(false));
        assert!(!initial_map_activates(true));
    }
}
