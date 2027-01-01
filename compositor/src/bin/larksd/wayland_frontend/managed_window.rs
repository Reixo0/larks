//! The protocol boundary for managed client windows.
//!
//! XDG and Xwayland enter Larks through different protocol callbacks, but
//! they become the same Smithay [`Window`] before shell policy sees them.
//! This adapter is the only place where managed-window policy may interpret
//! backend-specific state. Everything above it consumes [`ManagedWindowFacts`]
//! and invokes backend-neutral operations.

use smithay::desktop::Window;
use smithay::reexports::wayland_protocols::xdg::shell::server::xdg_toplevel;
use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::protocol::{wl_output, wl_surface::WlSurface};
use smithay::utils::{Logical, Rectangle, Serial, Size};
use smithay::wayland::compositor::with_states;
use smithay::wayland::shell::xdg::{
    SurfaceCachedState, ToplevelCachedState, ToplevelState, ToplevelSurface, XdgToplevelSurfaceData,
};
#[cfg(feature = "xwayland")]
use smithay::xwayland::xwm::{WmWindowType, X11Surface};
#[cfg(feature = "xwayland")]
use tracing::warn;

use super::{KeyboardFocusTarget, WindowIdentity};

/// How long an X11 app may take to draw one size of a resize before it is told
/// the next one anyway.
#[cfg(feature = "xwayland")]
const X11_RESIZE_PATIENCE: std::time::Duration = std::time::Duration::from_millis(250);

/// The sizes an X11 window is told while a pointer resizes it: one at a time,
/// the next once the app has drawn the last. Told every size on the way, a
/// slow app draws them all long after the pointer passed, and its contents
/// seem to move the wrong way.
#[cfg(feature = "xwayland")]
#[derive(Debug, Default)]
struct X11ResizePace {
    active: bool,
    told: Option<(Size<i32, Logical>, std::time::Instant)>,
    next: Option<Rectangle<i32, Logical>>,
}

#[cfg(feature = "xwayland")]
impl X11ResizePace {
    /// The rectangle to tell the app now, if it is ready for another.
    fn offer(
        &mut self,
        target: Rectangle<i32, Logical>,
        drawn: Size<i32, Logical>,
        now: std::time::Instant,
    ) -> Option<Rectangle<i32, Logical>> {
        self.next = Some(target);
        self.advance(drawn, now)
    }

    fn advance(
        &mut self,
        drawn: Size<i32, Logical>,
        now: std::time::Instant,
    ) -> Option<Rectangle<i32, Logical>> {
        let waiting = self.told.is_some_and(|(size, since)| {
            size != drawn && now.duration_since(since) < X11_RESIZE_PATIENCE
        });
        if waiting {
            return None;
        }
        let next = self.next.take()?;
        self.told = Some((next.size, now));
        Some(next)
    }
}

#[cfg(feature = "xwayland")]
fn with_x11_resize_pace<T>(surface: &X11Surface, run: impl FnOnce(&mut X11ResizePace) -> T) -> T {
    let pace = surface
        .user_data()
        .get_or_insert_threadsafe(std::sync::Mutex::<X11ResizePace>::default);
    run(&mut pace.lock().unwrap_or_else(|poisoned| poisoned.into_inner()))
}

/// Tells an app one size of a resize; one that can say when it has drawn it
/// shows nothing half done until then.
#[cfg(feature = "xwayland")]
fn send_x11_resize(surface: &X11Surface, target: Rectangle<i32, Logical>) {
    if let Err(error) = surface.configure_with_sync(target, Some(X11_RESIZE_PATIENCE)) {
        warn!(%error, window = surface.window_id(), "could not configure resized window");
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum ResizeConfigureIntent {
    NotNeeded,
    Send,
    Throttled,
}

fn resize_configure_intent(
    pending: Option<&ToplevelState>,
    sent: &ToplevelState,
    committed: Option<&ToplevelState>,
    force: bool,
    configure_in_flight: bool,
) -> ResizeConfigureIntent {
    let pending = pending.unwrap_or(sent);
    if pending == sent {
        return if force {
            if configure_in_flight {
                ResizeConfigureIntent::Throttled
            } else {
                ResizeConfigureIntent::Send
            }
        } else {
            ResizeConfigureIntent::NotNeeded
        };
    }
    let mut sent_with_pending_size = sent.clone();
    sent_with_pending_size.size = pending.size;
    // Throttle only interactive drag-resize size-only changes (niri pacing).
    // Non-interactive size changes (e.g. display rotation back to landscape
    // after a background app received an uncommitted portrait configure) must
    // be delivered immediately so the app does not wake up stuck at the stale
    // orientation size.
    if pending.states.contains(xdg_toplevel::State::Resizing)
        && *pending == sent_with_pending_size
        && committed.is_some_and(|committed| committed.size != sent.size)
    {
        ResizeConfigureIntent::Throttled
    } else {
        ResizeConfigureIntent::Send
    }
}

#[derive(Debug)]
struct ResizeConfigureSnapshot {
    pending: Option<ToplevelState>,
    sent: ToplevelState,
    committed: Option<ToplevelState>,
    sent_serial: Option<Serial>,
    committed_serial: Option<Serial>,
}

impl ResizeConfigureSnapshot {
    fn read(toplevel: &ToplevelSurface) -> Self {
        with_states(toplevel.wl_surface(), |states| {
            let role = states.data_map.get::<XdgToplevelSurfaceData>().unwrap();
            let role = role.lock().unwrap_or_else(|p| p.into_inner());
            let committed = states
                .cached_state
                .get::<ToplevelCachedState>()
                .current()
                .last_acked
                .clone();
            Self {
                pending: role.server_pending.clone(),
                sent: role.current_server_state(),
                committed: committed.as_ref().map(|configure| configure.state.clone()),
                sent_serial: role
                    .pending_configures()
                    .last()
                    .or(role.last_acked.as_ref())
                    .map(|configure| configure.serial),
                committed_serial: committed.map(|configure| configure.serial),
            }
        })
    }

    fn in_flight(&self) -> bool {
        self.sent_serial.is_some_and(|sent| {
            self.committed_serial
                .is_none_or(|committed| committed < sent)
        })
    }
}

/// Keeps a fixed-orientation window (e.g. a forced-landscape Android game) in
/// its requested orientation even if the compositor temporarily targets the
/// opposite display orientation while switching apps.
pub(super) fn orient_size_for_surface(
    surface: &WlSurface,
    size: Size<i32, Logical>,
) -> Size<i32, Logical> {
    if size.w <= 0 || size.h <= 0 || size.w == size.h {
        return size;
    }
    match super::orientation::requested(surface) {
        super::orientation::RequestedOrientation::Landscape
        | super::orientation::RequestedOrientation::SensorLandscape
            if size.w < size.h =>
        {
            Size::from((size.h, size.w))
        }
        super::orientation::RequestedOrientation::Portrait if size.w > size.h => {
            Size::from((size.h, size.w))
        }
        _ => size,
    }
}

fn send_paced_resize_configure(toplevel: &ToplevelSurface, force: bool) {
    if !toplevel.wl_surface().is_alive() || !toplevel.is_initial_configure_sent() {
        return;
    }
    let snapshot = ResizeConfigureSnapshot::read(toplevel);
    let intent = resize_configure_intent(
        snapshot.pending.as_ref(),
        &snapshot.sent,
        snapshot.committed.as_ref(),
        force,
        snapshot.in_flight(),
    );
    if intent == ResizeConfigureIntent::Send {
        toplevel.send_configure();
    }
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub(super) struct ClientWindowState {
    pub(super) fullscreen: bool,
    pub(super) maximized: bool,
    pub(super) resizing: bool,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct ManagedWindowFacts {
    pub(super) client_state: ClientWindowState,
    pub(super) server_side_decorated: bool,
    /// The app leaves its title bar to the shell.
    pub(super) title_bar: bool,
    pub(super) auxiliary: bool,
    pub(super) override_redirect: bool,
    pub(super) minimum_size: Size<i32, Logical>,
    pub(super) maximum_size: Size<i32, Logical>,
    pub(super) x11: bool,
    pub(super) protocol_window_id: Option<u32>,
    pub(super) transient_parent_id: Option<u32>,
    pub(super) opacity: f32,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum ClientStateRequestKind {
    Maximize,
    Unmaximize,
    Fullscreen,
    Unfullscreen,
}

enum ManagedWindowProtocol<'a> {
    Xdg(&'a ToplevelSurface),
    #[cfg(feature = "xwayland")]
    X11(&'a X11Surface),
}

fn prepare_geometry_reassertion(
    pending: &mut ToplevelState,
    target_size: Size<i32, Logical>,
    exact: bool,
) {
    if exact {
        pending.states.unset(xdg_toplevel::State::Resizing);
        pending.states.unset(xdg_toplevel::State::Fullscreen);
        pending.states.unset(xdg_toplevel::State::Maximized);
        pending.fullscreen_output = None;
    }
    pending.size = Some(target_size);
}

/// A managed Larks client window after its protocol has been normalized.
pub(super) struct ManagedWindow<'a> {
    protocol: ManagedWindowProtocol<'a>,
}

impl<'a> ManagedWindow<'a> {
    pub(super) fn new(window: &'a Window) -> Option<Self> {
        let protocol = match window.toplevel() {
            Some(toplevel) => ManagedWindowProtocol::Xdg(toplevel),
            None => {
                #[cfg(feature = "xwayland")]
                {
                    ManagedWindowProtocol::X11(window.x11_surface()?)
                }
                #[cfg(not(feature = "xwayland"))]
                {
                    return None;
                }
            }
        };
        Some(Self { protocol })
    }

    pub(super) fn facts(&self) -> ManagedWindowFacts {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                let (minimum_size, maximum_size) = with_states(toplevel.wl_surface(), |states| {
                    let mut cached = states.cached_state.get::<SurfaceCachedState>();
                    let current = cached.current();
                    (current.min_size, current.max_size)
                });
                ManagedWindowFacts {
                    client_state: ClientWindowState {
                        fullscreen: toplevel_has_state(toplevel, xdg_toplevel::State::Fullscreen),
                        maximized: toplevel_has_state(toplevel, xdg_toplevel::State::Maximized),
                        resizing: toplevel_has_state(toplevel, xdg_toplevel::State::Resizing),
                    },
                    server_side_decorated: true,
                    title_bar: super::handlers::title_bar_owner(toplevel.wl_surface())
                        == super::handlers::TitleBarOwner::Shell,
                    auxiliary: false,
                    override_redirect: false,
                    minimum_size,
                    maximum_size,
                    x11: false,
                    protocol_window_id: None,
                    transient_parent_id: None,
                    opacity: 1.0,
                }
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                let auxiliary = !matches!(surface.window_type(), None | Some(WmWindowType::Normal));
                let protocol_popup = matches!(
                    surface.window_type(),
                    Some(
                        WmWindowType::Combo
                            | WmWindowType::Dnd
                            | WmWindowType::DropdownMenu
                            | WmWindowType::Menu
                            | WmWindowType::Notification
                            | WmWindowType::PopupMenu
                            | WmWindowType::Tooltip
                    )
                );
                ManagedWindowFacts {
                    client_state: ClientWindowState {
                        fullscreen: surface.is_fullscreen(),
                        maximized: surface.is_maximized(),
                        resizing: false,
                    },
                    // Client motif hints do not choose Larks's frame policy.
                    // Only protocol-level popups and override-redirect surfaces
                    // are excluded from the managed toplevel frame.
                    server_side_decorated: !surface.is_override_redirect() && !protocol_popup,
                    title_bar: !surface.is_decorated()
                        && matches!(
                            surface.window_type(),
                            None | Some(
                                WmWindowType::Normal | WmWindowType::Dialog | WmWindowType::Utility
                            )
                        ),
                    auxiliary,
                    override_redirect: surface.is_override_redirect(),
                    minimum_size: surface.min_size().unwrap_or_else(|| Size::from((0, 0))),
                    maximum_size: surface.max_size().unwrap_or_else(|| Size::from((0, 0))),
                    x11: true,
                    protocol_window_id: Some(surface.window_id()),
                    transient_parent_id: surface.is_transient_for(),
                    opacity: normalized_x11_opacity(surface.opacity()),
                }
            }
        }
    }

    pub(super) fn keyboard_focus_target(&self) -> Option<KeyboardFocusTarget> {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                Some(KeyboardFocusTarget::Wayland(toplevel.wl_surface().clone()))
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                // Override-redirect windows are client-owned popups, not XWM
                // activation targets. Focusing one dismisses clients such as
                // Steam when their managed owner receives FocusOut.
                if surface.is_override_redirect() {
                    return None;
                }
                // Preserve X11Surface so Smithay performs the ICCCM focus
                // handshake as well as forwarding wl_keyboard events.
                surface.wl_surface()?;
                Some(KeyboardFocusTarget::X11(surface.clone()))
            }
        }
    }

    pub(super) fn metadata(&self) -> (String, String) {
        let mut title = String::new();
        let mut app_id = String::new();
        self.write_metadata(&mut title, &mut app_id);
        (title, app_id)
    }

    pub(super) fn write_metadata(&self, title: &mut String, app_id: &mut String) {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                with_states(toplevel.wl_surface(), |states| {
                    let Some(attributes) = states.data_map.get::<XdgToplevelSurfaceData>() else {
                        return;
                    };
                    let attributes = attributes
                        .lock()
                        .unwrap_or_else(|poisoned| poisoned.into_inner());
                    if let Some(value) = &attributes.title {
                        title.push_str(value);
                    }
                    if let Some(value) = &attributes.app_id {
                        app_id.push_str(value);
                    }
                });
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                title.push_str(&surface.title());
                app_id.push_str(&surface.class());
            }
        }
    }

    pub(super) fn identity(&self) -> Option<WindowIdentity> {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => with_states(toplevel.wl_surface(), |states| {
                let attributes = states
                    .data_map
                    .get::<XdgToplevelSurfaceData>()?
                    .lock()
                    .unwrap_or_else(|poisoned| poisoned.into_inner());
                WindowIdentity::wayland(attributes.app_id.as_deref()?)
            }),
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => (!surface.is_override_redirect())
                .then(|| surface.class())
                .and_then(|class| WindowIdentity::x11(&class)),
        }
    }

    pub(super) fn can_store_client_restore(&self) -> bool {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => toplevel.is_initial_configure_sent(),
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(_) => true,
        }
    }

    /// Publishes a backend-neutral activation change. `Window::set_activated`
    /// updates common Smithay state; only XDG needs an additional configure
    /// handshake, which stays behind this protocol boundary.
    pub(super) fn prepare_activation(&self, publish: bool) {
        if !publish {
            return;
        }
        if let ManagedWindowProtocol::Xdg(toplevel) = self.protocol
            && toplevel.wl_surface().is_alive()
        {
            toplevel.send_pending_configure();
        }
    }

    /// Applies the terminal protocol state for one normalized client request.
    /// Output selection, restore ownership, layout policy, and geometry are
    /// deliberately resolved before reaching this boundary.
    pub(super) fn prepare_client_state_request(
        &self,
        request: ClientStateRequestKind,
        target_size: Option<Size<i32, Logical>>,
        fullscreen_output: Option<wl_output::WlOutput>,
    ) -> bool {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                if !toplevel.wl_surface().is_alive() {
                    return false;
                }
                let changed = toplevel.with_pending_state(|pending| match request {
                    ClientStateRequestKind::Maximize => {
                        let mut changed = pending.states.set(xdg_toplevel::State::Maximized);
                        changed |= pending.states.unset(xdg_toplevel::State::Fullscreen);
                        changed |= pending.states.unset(xdg_toplevel::State::Resizing);
                        pending.fullscreen_output = None;
                        pending.size = target_size;
                        changed
                    }
                    ClientStateRequestKind::Unmaximize => {
                        let changed = pending.states.unset(xdg_toplevel::State::Maximized);
                        if changed && !pending.states.contains(xdg_toplevel::State::Fullscreen) {
                            pending.size = target_size;
                        }
                        changed
                    }
                    ClientStateRequestKind::Fullscreen => {
                        let mut changed = pending.states.set(xdg_toplevel::State::Fullscreen);
                        changed |= pending.states.unset(xdg_toplevel::State::Maximized);
                        changed |= pending.states.unset(xdg_toplevel::State::Resizing);
                        pending.fullscreen_output = fullscreen_output;
                        pending.size = target_size;
                        changed
                    }
                    ClientStateRequestKind::Unfullscreen => {
                        let changed = pending.states.unset(xdg_toplevel::State::Fullscreen);
                        if changed {
                            pending.fullscreen_output = None;
                            if !pending.states.contains(xdg_toplevel::State::Maximized) {
                                pending.size = target_size;
                            }
                        }
                        changed
                    }
                });
                if changed && toplevel.is_initial_configure_sent() {
                    toplevel.send_configure();
                }
                changed
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                let before = self.facts().client_state;
                let changed = match request {
                    ClientStateRequestKind::Maximize => {
                        if before.fullscreen
                            && let Err(error) = surface.set_fullscreen(false)
                        {
                            warn!(%error, window = surface.window_id(), "could not clear fullscreen state");
                        }
                        if !before.maximized
                            && let Err(error) = surface.set_maximized(true)
                        {
                            warn!(%error, window = surface.window_id(), "could not maximize window");
                        }
                        !before.maximized || before.fullscreen
                    }
                    ClientStateRequestKind::Unmaximize => {
                        if before.maximized
                            && let Err(error) = surface.set_maximized(false)
                        {
                            warn!(%error, window = surface.window_id(), "could not restore window");
                        }
                        before.maximized
                    }
                    ClientStateRequestKind::Fullscreen => {
                        if before.maximized
                            && let Err(error) = surface.set_maximized(false)
                        {
                            warn!(%error, window = surface.window_id(), "could not clear maximized state");
                        }
                        if !before.fullscreen
                            && let Err(error) = surface.set_fullscreen(true)
                        {
                            warn!(%error, window = surface.window_id(), "could not fullscreen window");
                        }
                        !before.fullscreen || before.maximized
                    }
                    ClientStateRequestKind::Unfullscreen => {
                        if before.fullscreen
                            && let Err(error) = surface.set_fullscreen(false)
                        {
                            warn!(%error, window = surface.window_id(), "could not leave fullscreen");
                        }
                        before.fullscreen
                    }
                };
                changed
            }
        }
    }

    /// Clears client-owned fullscreen/maximize constraints before a shell
    /// operation takes geometry ownership.
    pub(super) fn clear_geometry_constraints(&self) -> bool {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                if !toplevel.wl_surface().is_alive() {
                    return false;
                }
                toplevel.with_pending_state(|pending| {
                    let fullscreen = pending.states.unset(xdg_toplevel::State::Fullscreen);
                    let maximized = pending.states.unset(xdg_toplevel::State::Maximized);
                    if fullscreen {
                        pending.fullscreen_output = None;
                    }
                    fullscreen || maximized
                })
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                let fullscreen = surface.is_fullscreen();
                let maximized = surface.is_maximized();
                if fullscreen && let Err(error) = surface.set_fullscreen(false) {
                    warn!(%error, window = surface.window_id(), "could not clear X11 fullscreen for shell geometry");
                }
                if maximized && let Err(error) = surface.set_maximized(false) {
                    warn!(%error, window = surface.window_id(), "could not clear X11 maximized state for shell geometry");
                }
                fullscreen || maximized
            }
        }
    }

    /// Tells a Wayland app that the shell maximized it, with the next
    /// configure: one that draws its own bar shows the button to go back.
    pub(super) fn tell_maximized(&self, maximized: bool) {
        if let ManagedWindowProtocol::Xdg(toplevel) = self.protocol
            && maximized
            && toplevel.wl_surface().is_alive()
        {
            toplevel.with_pending_state(|pending| {
                pending.states.set(xdg_toplevel::State::Maximized);
            });
        }
    }

    /// Performs the protocol handshake for a shell-owned geometry target.
    /// The target itself is applied once by `set_window_geometry_target`.
    pub(super) fn prepare_shell_geometry(&self, target: Rectangle<i32, Logical>) {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                let size = orient_size_for_surface(toplevel.wl_surface(), target.size);
                toplevel.with_pending_state(|pending| {
                    pending.states.unset(xdg_toplevel::State::Resizing);
                    pending.size = Some(size);
                });
                send_paced_resize_configure(toplevel, false);
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(_) => {}
        }
    }

    pub(super) fn prepare_interactive_resize(&self, size: Size<i32, Logical>, finished: bool) {
        if let ManagedWindowProtocol::Xdg(toplevel) = self.protocol
            && toplevel.wl_surface().is_alive()
        {
            toplevel.with_pending_state(|pending| {
                if finished {
                    pending.states.unset(xdg_toplevel::State::Resizing);
                } else {
                    pending.states.set(xdg_toplevel::State::Resizing);
                }
                pending.size = Some(size);
            });
            send_paced_resize_configure(toplevel, false);
        }
        // The rectangle itself follows in `prepare_geometry_target`; the last
        // one goes out at once, whatever the app still draws.
        #[cfg(feature = "xwayland")]
        if let ManagedWindowProtocol::X11(surface) = self.protocol {
            with_x11_resize_pace(surface, |pace| {
                if finished {
                    *pace = X11ResizePace::default();
                } else {
                    pace.active = true;
                }
            });
        }
    }

    pub(super) fn accepts_interactive_resize_updates(&self) -> bool {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                toplevel.wl_surface().is_alive()
                    && toplevel.with_pending_state(|pending| {
                        pending.states.contains(xdg_toplevel::State::Resizing)
                            && !pending.states.contains(xdg_toplevel::State::Fullscreen)
                            && !pending.states.contains(xdg_toplevel::State::Maximized)
                    })
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                !surface.is_override_redirect()
                    && !surface.is_fullscreen()
                    && !surface.is_maximized()
            }
        }
    }

    /// Acknowledging a configure alone is insufficient: its state must have
    /// reached a root-surface commit before a size mismatch merits reassertion.
    pub(super) fn geometry_configure_in_flight(&self) -> bool {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                ResizeConfigureSnapshot::read(toplevel).in_flight()
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                with_x11_resize_pace(surface, |pace| pace.active)
            }
        }
    }

    pub(super) fn flush_pending_resize(&self) {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                send_paced_resize_configure(toplevel, false);
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                let next = with_x11_resize_pace(surface, |pace| {
                    pace.active
                        .then(|| pace.advance(surface.geometry().size, std::time::Instant::now()))
                        .flatten()
                });
                if let Some(next) = next {
                    send_x11_resize(surface, next);
                }
            }
        }
    }

    /// Sends the backend's terminal geometry operation. XDG size negotiation
    /// is prepared by the higher-level operation that owns its configure
    /// serial; X11 receives its ConfigureWindow here.
    pub(super) fn prepare_geometry_target(&self, target: Rectangle<i32, Logical>, force: bool) {
        #[cfg(feature = "xwayland")]
        {
            if let ManagedWindowProtocol::X11(surface) = self.protocol
                && !surface.is_override_redirect()
                && with_x11_resize_pace(surface, |pace| pace.active)
            {
                let next = with_x11_resize_pace(surface, |pace| {
                    pace.offer(target, surface.geometry().size, std::time::Instant::now())
                });
                if let Some(next) = next {
                    send_x11_resize(surface, next);
                }
                return;
            }
            if let ManagedWindowProtocol::X11(surface) = self.protocol
                && !surface.is_override_redirect()
                && (force || surface.last_configure() != target)
                && let Err(error) = surface.configure(target)
            {
                warn!(%error, window = surface.window_id(), "could not configure managed window geometry");
            }
        }
        #[cfg(not(feature = "xwayland"))]
        let _ = (target, force);
    }

    /// Reassert a compositor-owned target after a client committed a
    /// different buffer. This is one normalized operation; only the terminal
    /// protocol handshake differs.
    pub(super) fn reassert_geometry_target(&self, target: Rectangle<i32, Logical>, exact: bool) {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                toplevel.with_pending_state(|pending| {
                    prepare_geometry_reassertion(pending, target.size, exact);
                });
                if toplevel.is_initial_configure_sent() {
                    send_paced_resize_configure(toplevel, true);
                }
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(_) => self.prepare_geometry_target(target, true),
        }
    }

    pub(super) fn close(&self) -> bool {
        match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => {
                toplevel.send_close();
                true
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) => {
                if let Err(error) = surface.close() {
                    warn!(%error, "could not close managed window");
                    false
                } else {
                    true
                }
            }
        }
    }

    /// Acknowledges Larks's common minimized visibility state. X11 remains
    /// mapped while minimized so its live Flutter texture cannot go stale.
    /// A window `covered` by the lock screen stays suspended when restored.
    pub(super) fn prepare_minimized(&self, minimized: bool, covered: bool) {
        match self.protocol {
            ManagedWindowProtocol::Xdg(_) => self.prepare_suspended(minimized || covered),
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(surface) if !minimized => {
                if let Err(error) = surface.set_hidden(false) {
                    warn!(%error, window = surface.window_id(), "could not restore managed window");
                }
            }
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(_) => {}
        }
    }

    /// Sets xdg `suspended`: the window cannot be seen. X11 has no such state.
    pub(super) fn prepare_suspended(&self, suspended: bool) {
        let toplevel = match self.protocol {
            ManagedWindowProtocol::Xdg(toplevel) => toplevel,
            #[cfg(feature = "xwayland")]
            ManagedWindowProtocol::X11(_) => return,
        };
        let changed = toplevel.with_pending_state(|pending| {
            if suspended {
                pending.states.set(xdg_toplevel::State::Suspended)
            } else {
                pending.states.unset(xdg_toplevel::State::Suspended)
            }
        });
        if changed {
            toplevel.send_pending_configure();
        }
    }
}

#[cfg(feature = "xwayland")]
fn normalized_x11_opacity(opacity: Option<u32>) -> f32 {
    opacity.map_or(1.0, |value| value as f32 / u32::MAX as f32)
}

pub(super) fn toplevel_has_state(
    surface: &ToplevelSurface,
    xdg_state: xdg_toplevel::State,
) -> bool {
    if !surface.wl_surface().is_alive() {
        return false;
    }
    with_states(surface.wl_surface(), |states| {
        let Some(attributes) = states.data_map.get::<XdgToplevelSurfaceData>() else {
            return false;
        };
        let attributes = attributes
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        attributes
            .server_pending
            .clone()
            .unwrap_or_else(|| attributes.current_server_state())
            .states
            .contains(xdg_state)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[cfg(feature = "xwayland")]
    #[test]
    fn an_x11_app_is_told_the_next_size_once_it_drew_the_last() {
        use std::time::{Duration, Instant};
        let size = |w| Size::<i32, Logical>::from((w, 500));
        let rect = |w| Rectangle::<i32, Logical>::new((0, 0).into(), size(w));
        let start = Instant::now();
        let mut pace = X11ResizePace::default();
        assert_eq!(pace.offer(rect(910), size(900), start), Some(rect(910)));
        assert_eq!(pace.offer(rect(920), size(900), start), None);
        assert_eq!(pace.offer(rect(930), size(900), start), None);
        // Drawn: only the newest size goes out.
        assert_eq!(pace.advance(size(910), start), Some(rect(930)));
        assert_eq!(pace.advance(size(930), start), None);
        // An app that never takes the size does not hold up the drag.
        assert_eq!(pace.offer(rect(940), size(930), start), Some(rect(940)));
        assert_eq!(pace.offer(rect(950), size(930), start), None);
        let late = start + X11_RESIZE_PATIENCE + Duration::from_millis(1);
        assert_eq!(pace.advance(size(930), late), Some(rect(950)));
    }

    fn sized(width: i32) -> ToplevelState {
        ToplevelState {
            size: Some(Size::from((width, 600))),
            ..Default::default()
        }
    }

    #[test]
    fn resize_burst_waits_for_commit_then_sends_only_latest_size() {
        // Only a drag is paced; any other new size goes out at once.
        let dragged = |width| {
            let mut state = sized(width);
            state.states.set(xdg_toplevel::State::Resizing);
            state
        };
        let committed = dragged(800);
        let sent = dragged(900);
        for width in [910, 920, 930] {
            assert_eq!(
                resize_configure_intent(
                    Some(&dragged(width)),
                    &sent,
                    Some(&committed),
                    false,
                    true
                ),
                ResizeConfigureIntent::Throttled
            );
        }
        // An ack is not a commit. Only the committed state opens the gate,
        // even if the actual client geometry does not match the requested size.
        let latest = dragged(930);
        assert_eq!(
            resize_configure_intent(Some(&latest), &sent, Some(&sent), false, false),
            ResizeConfigureIntent::Send
        );
        assert_eq!(
            resize_configure_intent(None, &latest, Some(&sent), false, true),
            ResizeConfigureIntent::NotNeeded
        );
    }

    #[test]
    fn resize_state_changes_bypass_outstanding_size_request() {
        let committed = sized(800);
        let mut sent = sized(900);
        sent.states.set(xdg_toplevel::State::Resizing);
        let mut finished = sent.clone();
        finished.size = Some(Size::from((930, 600)));
        finished.states.unset(xdg_toplevel::State::Resizing);
        assert_eq!(
            resize_configure_intent(Some(&finished), &sent, Some(&committed), false, true),
            ResizeConfigureIntent::Send
        );
        let mut activated = sent.clone();
        activated.states.set(xdg_toplevel::State::Activated);
        assert_eq!(
            resize_configure_intent(Some(&activated), &sent, Some(&committed), false, true),
            ResizeConfigureIntent::Send
        );
        let mut maximized = sent.clone();
        maximized.states.set(xdg_toplevel::State::Maximized);
        assert_eq!(
            resize_configure_intent(Some(&maximized), &sent, Some(&committed), false, true),
            ResizeConfigureIntent::Send
        );
    }

    #[test]
    fn returning_to_last_requested_size_cancels_deferred_resize() {
        let committed = sized(800);
        let sent = sized(900);
        assert_eq!(
            resize_configure_intent(Some(&sent), &sent, Some(&committed), false, true),
            ResizeConfigureIntent::NotNeeded
        );
        assert_eq!(
            resize_configure_intent(Some(&sent), &sent, Some(&sent), false, false),
            ResizeConfigureIntent::NotNeeded
        );
    }

    #[test]
    fn forced_reassertion_waits_for_commit_even_after_ack() {
        let mut snapshot = ResizeConfigureSnapshot {
            pending: None,
            sent: sized(900),
            committed: Some(sized(800)),
            sent_serial: Some(Serial::from(20)),
            committed_serial: Some(Serial::from(19)),
        };
        assert!(snapshot.in_flight());
        assert_eq!(
            resize_configure_intent(
                None,
                &snapshot.sent,
                snapshot.committed.as_ref(),
                true,
                snapshot.in_flight()
            ),
            ResizeConfigureIntent::Throttled
        );
        snapshot.committed_serial = snapshot.sent_serial;
        snapshot.committed = Some(snapshot.sent.clone());
        assert!(!snapshot.in_flight());
        assert_eq!(
            resize_configure_intent(
                None,
                &snapshot.sent,
                snapshot.committed.as_ref(),
                true,
                snapshot.in_flight()
            ),
            ResizeConfigureIntent::Send
        );
    }

    #[test]
    fn resize_commit_serial_comparison_handles_wraparound() {
        let snapshot = ResizeConfigureSnapshot {
            pending: None,
            sent: sized(900),
            committed: Some(sized(800)),
            sent_serial: Some(Serial::from(1)),
            committed_serial: Some(Serial::from(u32::MAX)),
        };
        assert!(snapshot.in_flight());
    }

    #[test]
    fn ordinary_geometry_reassertion_preserves_live_resize_state() {
        let mut pending = ToplevelState::default();
        pending.states.set(xdg_toplevel::State::Resizing);

        prepare_geometry_reassertion(&mut pending, Size::from((900, 700)), false);

        assert!(pending.states.contains(xdg_toplevel::State::Resizing));
        assert_eq!(pending.size, Some(Size::from((900, 700))));
    }

    #[test]
    fn exact_geometry_reassertion_clears_client_constraints() {
        let mut pending = ToplevelState::default();
        pending.states.set(xdg_toplevel::State::Resizing);
        pending.states.set(xdg_toplevel::State::Fullscreen);
        pending.states.set(xdg_toplevel::State::Maximized);

        prepare_geometry_reassertion(&mut pending, Size::from((1080, 1920)), true);

        assert!(!pending.states.contains(xdg_toplevel::State::Resizing));
        assert!(!pending.states.contains(xdg_toplevel::State::Fullscreen));
        assert!(!pending.states.contains(xdg_toplevel::State::Maximized));
        assert_eq!(pending.size, Some(Size::from((1080, 1920))));
    }
}
