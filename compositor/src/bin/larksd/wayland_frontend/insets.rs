//! Per-surface opt-outs and native mobile client geometry.

use super::managed_window::ManagedWindow;
use super::*;
use smithay::reexports::wayland_server::{Client, DataInit, Dispatch, GlobalDispatch, New};

pub mod protocol {
    pub mod server {
        #![allow(
            dead_code,
            non_camel_case_types,
            non_upper_case_globals,
            non_snake_case,
            unused_imports,
            unused_unsafe,
            unused_variables,
            clippy::all,
            missing_docs
        )]
        use wayland_server;
        use wayland_server::protocol::*;
        pub mod __interfaces {
            use wayland_server::backend as wayland_backend;
            use wayland_server::protocol::__interfaces::*;
            wayland_scanner::generate_interfaces!("protocol/larks-insets-v1.xml");
        }
        use self::__interfaces::*;
        wayland_scanner::generate_server_code!("protocol/larks-insets-v1.xml");
    }
}

use protocol::server::larks_insets_manager_v1::{self, LarksInsetsManagerV1};
use protocol::server::larks_keyboard_inset_v1::{self, LarksKeyboardInsetV1};

#[cfg(test)]
#[path = "insets/tests.rs"]
mod tests;

fn configure_mobile_toplevel(toplevel: &ToplevelSurface, size: Size<i32, Logical>) {
    let fullscreen = mobile_fullscreen_requested(toplevel.wl_surface());
    toplevel.with_pending_state(|pending| {
        pending.size = Some(size);
        // A client that asked for fullscreen gets the whole screen and is
        // told so; the shell hides its bars as for Android's immersive mode.
        if fullscreen {
            pending.states.set(xdg_toplevel::State::Fullscreen);
        } else {
            pending.states.unset(xdg_toplevel::State::Fullscreen);
        }
        pending.states.unset(xdg_toplevel::State::Maximized);
        // Mobile clients fill their assigned rectangle, including dialogs and
        // clients managing their own insets. Leave unrelated state bits alone.
        for edge in [
            xdg_toplevel::State::TiledLeft,
            xdg_toplevel::State::TiledRight,
            xdg_toplevel::State::TiledTop,
            xdg_toplevel::State::TiledBottom,
        ] {
            pending.states.set(edge);
        }
    });
    // Smithay compares with the last sent/acked state and filters unsupported
    // tiled states for legacy clients. Reconciliation must not force a configure.
    toplevel.send_pending_configure();
}

#[cfg(feature = "flutter")]
pub(super) fn configure_desktop_toplevel(
    toplevel: &ToplevelSurface,
    size: Size<i32, Logical>,
    state: WindowPlacementState,
) {
    toplevel.with_pending_state(|pending| {
        pending.size = Some(size);
        pending.states.unset(xdg_toplevel::State::Resizing);
        if !state.fullscreen {
            pending.fullscreen_output = None;
        }
        for edge in [
            xdg_toplevel::State::TiledLeft,
            xdg_toplevel::State::TiledRight,
            xdg_toplevel::State::TiledTop,
            xdg_toplevel::State::TiledBottom,
        ] {
            pending.states.unset(edge);
        }
        for (flag, enabled) in [
            (xdg_toplevel::State::Fullscreen, state.fullscreen),
            (xdg_toplevel::State::Maximized, state.maximized),
        ] {
            if enabled {
                pending.states.set(flag);
            } else {
                pending.states.unset(flag);
            }
        }
    });
    toplevel.send_pending_configure();
}

/// Mobile-only windows have no previous desktop placement. Retain the client
/// size where it fits and center it inside the desktop's reserved work area.
#[cfg(feature = "flutter")]
fn initial_desktop_geometry(
    size: Size<i32, Logical>,
    bounds: Rectangle<i32, Logical>,
) -> Rectangle<i32, Logical> {
    let size = Size::from((
        size.w.clamp(1, bounds.size.w.max(1)),
        size.h.clamp(1, bounds.size.h.max(1)),
    ));
    topology::centered_transient_geometry(size, bounds, bounds)
}

/// Matches the mobile status bar's logical height. Output scaling is applied
/// by the ordinary client configure/viewport and native texture projection.
/// The bars a mobile window leaves free, as Android lays out an app that does
/// not draw behind its system bars: the status bar on top, whose height the
/// display cutout setting decides, and the gesture navigation bar at the
/// bottom (24 dp). The dp are the shell's: the output's short side is 1216 px
/// at 468 dpi.
const MOBILE_NAVIGATION_DP: f64 = 24.0;
const MOBILE_SHORT_SIDE_DP: f64 = 1216.0 * 160.0 / 468.0;

/// The (top, bottom) bars of an output, in its logical pixels.
fn mobile_bar_insets(
    output: Rectangle<i32, Logical>,
    cutout: crate::display_cutout::Cutout,
) -> (i32, i32) {
    let dp = (f64::from(output.size.w.min(output.size.h)) / MOBILE_SHORT_SIDE_DP).max(1.0);
    let room = (output.size.h - 1).max(0);
    let status = cutout.status_dp(output.size.w > output.size.h);
    let top = ((status * dp).round() as i32).min(room);
    let bottom = ((MOBILE_NAVIGATION_DP * dp).round() as i32).min(room - top);
    (top, bottom.max(0))
}

struct SelfManagedInsets;

/// The client draws behind the navigation bar (larks-insets-v1
/// set_behind_navigation).
struct BehindNavigation;

fn behind_navigation(surface: &WlSurface) -> bool {
    with_states(surface, |states| {
        states.data_map.get::<BehindNavigation>().is_some()
    })
}

/// The (top, bottom) bars left free of a window: none of one that manages
/// them itself or is fullscreen.
fn reserved_bars((top, bottom): (i32, i32), whole: bool, behind_navigation: bool) -> (i32, i32) {
    match (whole, behind_navigation) {
        (true, _) => (0, 0),
        (false, true) => (top, 0),
        (false, false) => (top, bottom),
    }
}

/// An xdg client asked for fullscreen (set_fullscreen). On the phone it then
/// covers the whole screen and the shell hides its bars while it is in front,
/// as Android's immersive mode. X11 clients keep this in _NET_WM_STATE.
struct MobileFullscreen(std::sync::Mutex<bool>);

/// `size` lying on its side: what a landscape game keeps while the screen
/// stands upright behind it.
fn landscape(size: Size<i32, Logical>) -> Size<i32, Logical> {
    Size::from((size.w.max(size.h), size.w.min(size.h)))
}

pub(super) fn mobile_fullscreen_requested(surface: &WlSurface) -> bool {
    with_states(surface, |states| {
        states
            .data_map
            .get::<MobileFullscreen>()
            .and_then(|value| value.0.lock().ok().map(|value| *value))
            .unwrap_or(false)
    })
}

pub(super) fn set_mobile_fullscreen_requested(surface: &WlSurface, fullscreen: bool) {
    with_states(surface, |states| {
        states
            .data_map
            .insert_if_missing_threadsafe(|| MobileFullscreen(std::sync::Mutex::new(false)));
        if let Some(stored) = states.data_map.get::<MobileFullscreen>()
            && let Ok(mut value) = stored.0.lock()
        {
            *value = fullscreen;
        }
    });
}

pub(super) fn self_managed(surface: &WlSurface) -> bool {
    with_states(surface, |states| {
        states.data_map.get::<SelfManagedInsets>().is_some()
    })
}

/// The system bars a surface's client hides while it is in front
/// (larks-insets-v1 set_hidden_bars): bit 0 the status bar, bit 1 the
/// navigation bar.
struct HiddenBars(std::sync::Mutex<u32>);

const HIDDEN_BARS_ALL: u32 = 0b11;

pub(super) fn hidden_bars(surface: &WlSurface) -> u32 {
    with_states(surface, |states| {
        states
            .data_map
            .get::<HiddenBars>()
            .and_then(|bars| bars.0.lock().ok().map(|value| *value))
            .unwrap_or(0)
    })
}

fn set_hidden_bars(surface: &WlSurface, bars: u32) {
    with_states(surface, |states| {
        states
            .data_map
            .insert_if_missing_threadsafe(|| HiddenBars(std::sync::Mutex::new(0)));
        if let Some(stored) = states.data_map.get::<HiddenBars>()
            && let Ok(mut value) = stored.0.lock()
        {
            *value = bars;
        }
    });
}

/// Surfaces laid out around the on-screen keyboard instead of being lifted
/// by the shell, and the keyboard height the shell last reported.
#[derive(Debug, Default)]
pub(super) struct KeyboardInsets {
    objects: Vec<KeyboardInset>,
    height: u32,
}

#[derive(Debug)]
struct KeyboardInset {
    resource: LarksKeyboardInsetV1,
    surface: WlSurface,
    sent: u32,
}

pub(super) fn init(display: &DisplayHandle) {
    display.create_global::<RuntimeState, LarksInsetsManagerV1, _>(4, ());
}

impl GlobalDispatch<LarksInsetsManagerV1, ()> for RuntimeState {
    fn bind(
        _state: &mut Self,
        _handle: &DisplayHandle,
        _client: &Client,
        resource: New<LarksInsetsManagerV1>,
        _data: &(),
        data_init: &mut DataInit<'_, Self>,
    ) {
        data_init.init(resource, ());
    }
}

impl Dispatch<LarksInsetsManagerV1, ()> for RuntimeState {
    fn request(
        state: &mut Self,
        _client: &Client,
        resource: &LarksInsetsManagerV1,
        request: larks_insets_manager_v1::Request,
        _data: &(),
        _handle: &DisplayHandle,
        data_init: &mut DataInit<'_, Self>,
    ) {
        match request {
            larks_insets_manager_v1::Request::SetSelfManaged { surface } => {
                if self_managed(&surface) {
                    return;
                }
                if with_renderer_surface_state(&surface, |state| state.buffer().is_some())
                    .unwrap_or(false)
                {
                    resource.post_error(
                        larks_insets_manager_v1::Error::MappedSurface,
                        "declare self-managed insets before attaching the initial buffer",
                    );
                    return;
                }
                with_states(&surface, |states| {
                    states
                        .data_map
                        .insert_if_missing_threadsafe(|| SelfManagedInsets);
                });
                if let Some(frontend) = state.wayland.as_mut()
                    && let Some(window) = frontend.window_for_root_surface(&surface)
                {
                    frontend.configure_mobile_window(&window);
                }
                state.scene_sync.mark_dirty();
            }
            larks_insets_manager_v1::Request::GetKeyboardInset { id, surface } => {
                let Some(frontend) = state.wayland.as_mut() else {
                    return;
                };
                if frontend.keyboard_inset_surface(&surface) {
                    resource.post_error(
                        larks_insets_manager_v1::Error::KeyboardInsetExists,
                        "the surface already has a keyboard inset object",
                    );
                    return;
                }
                let resource = data_init.init(id, ());
                let height = frontend.keyboard_inset_height(&surface);
                resource.inset(height, 0);
                frontend.keyboard_insets.objects.push(KeyboardInset {
                    resource,
                    surface,
                    sent: height,
                });
                // The shell stops lifting the surface's window.
                state.scene_sync.mark_dirty();
            }
            larks_insets_manager_v1::Request::SetHiddenBars { surface, bars } => {
                let bars = bars & HIDDEN_BARS_ALL;
                if hidden_bars(&surface) != bars {
                    tracing::debug!(surface = ?surface.id(), bars, "window hides system bars");
                    set_hidden_bars(&surface, bars);
                    // The shell hides or shows its bars for the window.
                    state.scene_sync.mark_dirty();
                }
            }
            larks_insets_manager_v1::Request::SetBehindNavigation { surface } => {
                if behind_navigation(&surface) {
                    return;
                }
                with_states(&surface, |states| {
                    states
                        .data_map
                        .insert_if_missing_threadsafe(|| BehindNavigation);
                });
                if let Some(frontend) = state.wayland.as_mut()
                    && let Some(window) = frontend.window_for_root_surface(&surface)
                {
                    frontend.configure_mobile_window(&window);
                }
                state.scene_sync.mark_dirty();
            }
            larks_insets_manager_v1::Request::Destroy => {}
        }
    }
}

impl Dispatch<LarksKeyboardInsetV1, ()> for RuntimeState {
    fn request(
        _state: &mut Self,
        _client: &Client,
        _resource: &LarksKeyboardInsetV1,
        _request: larks_keyboard_inset_v1::Request,
        _data: &(),
        _handle: &DisplayHandle,
        _data_init: &mut DataInit<'_, Self>,
    ) {
    }

    fn destroyed(state: &mut Self, _client: ClientId, resource: &LarksKeyboardInsetV1, _: &()) {
        if let Some(frontend) = state.wayland.as_mut() {
            frontend
                .keyboard_insets
                .objects
                .retain(|object| object.resource != *resource);
        }
        state.scene_sync.mark_dirty();
    }
}

impl WaylandFrontend {
    /// Whether the surface is laid out around the on-screen keyboard, so the
    /// shell must not lift its window.
    pub(super) fn keyboard_inset_surface(&self, surface: &WlSurface) -> bool {
        self.keyboard_insets
            .objects
            .iter()
            .any(|object| object.surface == *surface)
    }

    /// Only mobile app windows reach the bottom of the output, so only the
    /// mobile presentation reports the keyboard over them, and only to
    /// windows on the phone: the keyboard never shows on a desk.
    fn keyboard_inset_height(&self, surface: &WlSurface) -> u32 {
        // The keyboard is over the app whose editor is active, and only
        // that app's windows make room for it: an app brought to the front
        // while the keyboard stays remembered for another must not.
        let owns_keyboard = self
            .text_input
            .active_editor_client()
            .is_some_and(|owner| surface.client().is_some_and(|client| client.id() == owner));
        if owns_keyboard && self.mobile_shell && self.surface_on_phone(surface) {
            self.keyboard_insets.height
        } else {
            0
        }
    }

    fn surface_on_phone(&self, surface: &WlSurface) -> bool {
        if !self.phone_with_desk() {
            return true;
        }
        self.owning_toplevel_surface(surface)
            .is_none_or(|root| self.root_on_phone(&root.id()))
    }

    /// Keyboard focus or the active editor changed: the keyboard may be
    /// over another app now.
    pub(super) fn refresh_keyboard_insets(&mut self) {
        self.send_keyboard_insets(0);
    }

    /// The shell's keyboard starts moving to `height` logical pixels over
    /// `duration` milliseconds.
    pub(super) fn set_keyboard_height(&mut self, height: u32, duration: u32) {
        self.keyboard_insets.height = height;
        self.send_keyboard_insets(duration);
    }

    fn send_keyboard_insets(&mut self, duration: u32) {
        let heights = self
            .keyboard_insets
            .objects
            .iter()
            .map(|object| self.keyboard_inset_height(&object.surface))
            .collect::<Vec<_>>();
        for (object, height) in self.keyboard_insets.objects.iter_mut().zip(heights) {
            if object.sent != height && object.surface.is_alive() {
                object.resource.inset(height, duration);
                object.sent = height;
            }
        }
    }
}

impl WaylandFrontend {
    #[cfg(feature = "flutter")]
    pub(super) fn set_mobile_presentation(&mut self, mobile: bool) -> bool {
        if self.mobile_shell == mobile {
            return false;
        }
        let windows = self.space.elements().cloned().collect::<Vec<_>>();
        if mobile {
            // Save desktop targets before mobile policy overwrites them. The
            // layout keeps its own normal rectangles for a later return.
            for window in &windows {
                let Some(root) = self.window_root_surface(window) else {
                    continue;
                };
                let target = self.window_geometry_target(window);
                let state = self.window_placement_state(window);
                if let Some(record) = self.ensure_window_record_for_surface(&root.id()) {
                    let intent = record.geometry_intent.unwrap_or_else(|| {
                        WindowGeometryIntent::for_contract(
                            target,
                            WindowGeometryAuthority::Pending,
                            None,
                        )
                    });
                    record.mobile_restore = Some((intent, state));
                }
            }
            self.mobile_shell = true;
            for window in &windows {
                self.configure_mobile_window(window);
            }
        } else {
            // Filter before changing the mode so system UI and unmanaged X11
            // surfaces retain their independent placement policy.
            let windows = windows
                .into_iter()
                .filter(|window| self.mobile_window_geometry(window).is_some())
                .collect::<Vec<_>>();
            self.mobile_shell = false;
            for window in &windows {
                let Some(root) = self.window_root_surface(window) else {
                    continue;
                };
                let saved = self
                    .window_record_for_surface_mut(&root.id())
                    .and_then(|record| record.mobile_restore.take());
                let (mut target, mut authority, mut state) = if let Some((intent, state)) = saved {
                    (intent.target, intent.authority, state)
                } else {
                    let current = self.window_geometry_target(window);
                    let Some(output) = self.output_for_geometry(current) else {
                        continue;
                    };
                    let bounds =
                        self.maximize_work_area(Some(&output.output), output.logical_geometry);
                    let bounds = shell_content_geometry(bounds, shell_draws_server_frame(window));
                    (
                        initial_desktop_geometry(current.size, bounds),
                        WindowGeometryAuthority::Pending,
                        WindowPlacementState::default(),
                    )
                };
                if !self.window_layout.manages_geometry()
                    && !state.fullscreen
                    && let Some(record) = self.window_record_for_surface_mut(&root.id())
                    && record.shell_presentation.is_none()
                    && let Some(normal) = record.layout_restore_geometry.take()
                {
                    target = normal;
                    authority = WindowGeometryAuthority::Pending;
                    state.maximized = false;
                }
                if let Some(toplevel) = window.toplevel() {
                    configure_desktop_toplevel(toplevel, target.size, state);
                }
                self.set_window_geometry_target_with_authority(window, target, authority);
            }
            self.rebuild_window_layout();
        }
        self.send_keyboard_insets(0);
        self.client_input_route_cache = None;
        info!(mobile, "changed native window presentation");
        true
    }

    pub(super) fn mobile_window_geometry(
        &self,
        window: &Window,
    ) -> Option<Rectangle<i32, Logical>> {
        if !self.mobile_shell
            || ManagedWindow::new(window).is_some_and(|window| window.facts().override_redirect)
        {
            return None;
        }
        let root = self.window_root_surface(window)?;
        let system_ui = window.toplevel().is_some_and(|toplevel| {
            with_states(toplevel.wl_surface(), |states| {
                let Some(data) = states.data_map.get::<XdgToplevelSurfaceData>() else {
                    return false;
                };
                let data = data.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
                data.app_id
                    .as_deref()
                    .into_iter()
                    .chain(data.title.as_deref())
                    .any(|name| name == "denia-home" || name.starts_with("denia-systemui"))
            })
        });
        if system_ui {
            return None;
        }
        let output = self.output_for_geometry(self.window_geometry_target(window));
        // A window on a desk keeps desktop placement.
        if output.is_some_and(|output| self.output_is_desk(output)) {
            return None;
        }
        let mut geometry = output
            .or_else(|| self.phone_output())
            .map(|output| output.logical_geometry)
            .or_else(|| self.fallback_output_geometry())?;
        // As on an Android phone the bars show in both orientations, except
        // over a fullscreen window, which covers the whole screen.
        let (top, bottom) = reserved_bars(
            mobile_bar_insets(geometry, crate::display_cutout::current()),
            self_managed(&root) || self.mobile_window_fullscreen(window),
            behind_navigation(&root),
        );
        geometry.loc.y += top;
        geometry.size.h -= top + bottom;
        if super::minimized::holds_landscape(window) {
            geometry.size = landscape(geometry.size);
        }
        Some(geometry)
    }

    /// The window asked for fullscreen: xdg set_fullscreen, or an X11
    /// _NET_WM_STATE_FULLSCREEN set before or after mapping.
    pub(super) fn mobile_window_fullscreen(&self, window: &Window) -> bool {
        #[cfg(feature = "xwayland")]
        if let Some(surface) = window.x11_surface() {
            // A game in a window draws for the whole screen all the same: with
            // the bars' strips taken off, its picture hung below the screen.
            return surface.is_fullscreen() || super::minimized::holds_landscape(window);
        }
        self.window_root_surface(window)
            .is_some_and(|root| mobile_fullscreen_requested(&root))
    }

    /// Enters or leaves fullscreen for a phone window: it takes the whole
    /// screen and the shell hides its bars (an edge swipe shows them).
    pub(super) fn set_mobile_window_fullscreen(&mut self, window: &Window, fullscreen: bool) {
        #[cfg(feature = "xwayland")]
        if let Some(surface) = window.x11_surface() {
            if let Err(error) = surface.set_fullscreen(fullscreen) {
                tracing::warn!(%error, "could not set X11 fullscreen state");
            }
        }
        if let Some(root) = self.window_root_surface(window) {
            set_mobile_fullscreen_requested(&root, fullscreen);
        }
        tracing::debug!(fullscreen, "phone window fullscreen");
        self.configure_mobile_window(window);
    }

    /// The system bars the window hides while it is in front: those its
    /// client hides (larks-insets-v1), or both while it is fullscreen.
    pub(super) fn window_hidden_bars(&self, window: &Window, surface: &WlSurface) -> u32 {
        let bars = hidden_bars(surface);
        if self.mobile_shell
            && self.mobile_window_fullscreen(window)
            && self.mobile_window_geometry(window).is_some()
        {
            bars | HIDDEN_BARS_ALL
        } else {
            bars
        }
    }

    /// The status bar is as tall as another cutout wants: every phone window
    /// gets its new size.
    pub(crate) fn refit_mobile_windows(&mut self) {
        if !self.mobile_shell {
            return;
        }
        let windows = self.space.elements().cloned().collect::<Vec<_>>();
        for window in &windows {
            self.configure_mobile_window(window);
        }
    }

    pub(super) fn configure_mobile_window(&mut self, window: &Window) {
        let Some(target) = self.mobile_window_geometry(window) else {
            return;
        };
        if let Some(toplevel) = window.toplevel() {
            configure_mobile_toplevel(toplevel, target.size);
        }
        // An unchanged geometry target can still need a state-only configure.
        // Avoid rewriting geometry/authority when only XDG state has changed.
        if self.recorded_exact_window_geometry(window) == Some(target) {
            return;
        }
        self.set_window_geometry_target_with_authority(
            window,
            target,
            WindowGeometryAuthority::Exact,
        );
    }

    /// The (top, bottom) strips the window leaves to the bars.
    pub(super) fn mobile_window_inset(&self, window: &Window) -> (i32, i32) {
        let Some(geometry) = self.mobile_window_geometry(window) else {
            return (0, 0);
        };
        self.output_for_geometry(geometry).map_or((0, 0), |output| {
            let screen = output.logical_geometry;
            (
                (geometry.loc.y - screen.loc.y).max(0),
                (screen.loc.y + screen.size.h - geometry.loc.y - geometry.size.h).max(0),
            )
        })
    }
}

impl WaylandFrontend {
    /// Project a larger window canvas around the original client buffer. The
    /// engine draws the reserved strip inside the root TextureLayer; client
    /// DMA-BUF imports, storage, and buffer-only updates remain unchanged.
    pub(super) fn project_mobile_inset(
        &self,
        window: &Window,
        content: Rectangle<i32, Logical>,
        layers: &mut [SurfaceLayerDescription],
        textures: &mut [ExternalTextureFrame],
    ) -> Rectangle<i32, Logical> {
        let (top, bottom) = self.mobile_window_inset(window);
        if top <= 0 && bottom <= 0 {
            return content;
        }
        // A window that kept a smaller size of its own (a fixed-size dialog)
        // is shown centred at that size, without the bars' strips. One that
        // took the phone's size in either dimension, as between a rotation
        // and its new buffer, keeps them.
        if let Some(target) = self.mobile_window_geometry(window)
            && (content.size.w - target.size.w).abs() > 2
            && (content.size.h - target.size.h).abs() > 2
        {
            return content;
        }
        let Some(root_id) = self
            .window_root_surface(window)
            .and_then(|root| self.surface_id(&root))
        else {
            return content;
        };
        let Some(root_index) = layers
            .iter()
            .position(|layer| layer.surface_id == root_id && layer.texture_id > 0)
        else {
            return content;
        };
        let frame = Rectangle::new(
            (content.loc.x, content.loc.y - top).into(),
            (
                content.size.w,
                content.size.h.saturating_add(top).saturating_add(bottom),
            )
                .into(),
        );
        let scale = self
            .output_for_geometry(self.window_geometry_target(window))
            .map_or(1.0, |output| {
                output.output.current_scale().fractional_scale()
            });
        let width = (f64::from(frame.size.w) * scale).round().max(1.0);
        let height = (f64::from(frame.size.h) * scale).round().max(1.0);
        let sx = width / f64::from(frame.size.w);
        let sy = height / f64::from(frame.size.h);
        // Clip ordinary children in source geometry, without adding Flutter
        // clip layers. Popups retain their own surface-tree coordinates.
        for layer in layers
            .iter_mut()
            .filter(|layer| layer.popup_root_surface_id == 0)
        {
            clip_layer_to_content(layer, content, layer.surface_id == root_id);
            if layer.texture_id == 0
                && let Some(texture) = textures
                    .iter_mut()
                    .find(|texture| texture.texture_id == layer.surface_id as i64)
            {
                texture.expects_sample = false;
            }
        }
        let root = &mut layers[root_index];
        let root_texture = textures
            .iter_mut()
            .find(|texture| texture.texture_id == root_id as i64);
        // A cropped root is published in canvas coordinates; this presentation
        // replaces that canvas, so address the original buffer directly.
        let source = super::surface_pipeline::canvas_rect_to_buffer(
            root_texture
                .as_ref()
                .and_then(|texture| texture.presentation.as_ref()),
            [
                root.texture_source_x,
                root.texture_source_y,
                root.texture_source_width,
                root.texture_source_height,
            ],
        );
        let destination = [
            (root.surface_x - f64::from(frame.loc.x)) * sx,
            (root.surface_y - f64::from(frame.loc.y)) * sy,
            root.surface_width * sx,
            root.surface_height * sy,
        ];
        // The app covers all but the bars' strips: the status strip takes the
        // app's top colour and the navigation strip its bottom colour, as
        // Android apps draw both. The strips stay outside the app: under a
        // translucent app they would show through it as extra layers.
        let top = destination[1].clamp(0.0, height);
        let bottom = (destination[1] + destination[3]).clamp(top, height);
        let presentation = larks_flutter_engine::ExternalTexturePresentation {
            struct_size: std::mem::size_of::<larks_flutter_engine::ExternalTexturePresentation>(),
            width,
            height,
            source,
            destination,
            background: [0.0, 0.0, width, top],
            // The engine samples the current app image; black is the empty-source fallback.
            background_argb: 0xff000000,
            bottom_background: [0.0, bottom, width, height - bottom],
        };
        if let Some(texture) = root_texture {
            texture.presentation = Some(presentation);
        }
        root.width = width as u32;
        root.height = height as u32;
        root.surface_x = f64::from(frame.loc.x);
        root.surface_y = f64::from(frame.loc.y);
        root.surface_width = f64::from(frame.size.w);
        root.surface_height = f64::from(frame.size.h);
        root.texture_source_x = 0.0;
        root.texture_source_y = 0.0;
        root.texture_source_width = width;
        root.texture_source_height = height;
        extend_bottom_subsurface(layers, textures, root_id, content, frame, scale);
        frame
    }
}

/// Clients such as Firefox draw everything in a subsurface over an empty
/// root, so the root has no bottom colour to give. The topmost subsurface
/// that reaches the content's bottom edge gets its own canvas, extended down
/// over the navigation strip, which continues its bottom row like the root's.
fn extend_bottom_subsurface(
    layers: &mut [SurfaceLayerDescription],
    textures: &mut [ExternalTextureFrame],
    root_id: u64,
    content: Rectangle<i32, Logical>,
    frame: Rectangle<i32, Logical>,
    scale: f64,
) {
    let content_bottom = f64::from(content.loc.y + content.size.h);
    let frame_bottom = f64::from(frame.loc.y + frame.size.h);
    if frame_bottom <= content_bottom {
        return;
    }
    let middle = f64::from(content.loc.x) + f64::from(content.size.w) / 2.0;
    let Some(layer) = layers
        .iter_mut()
        .filter(|layer| {
            layer.popup_root_surface_id == 0
                && layer.surface_id != root_id
                && layer.texture_id > 0
                && layer.surface_width > 0.0
                && layer.surface_height > 0.0
                && layer.surface_x <= middle
                && layer.surface_x + layer.surface_width >= middle
                && layer.surface_y + layer.surface_height >= content_bottom - 0.5
        })
        .max_by_key(|layer| layer.composition_order)
    else {
        return;
    };
    let Some(texture) = textures
        .iter_mut()
        .find(|texture| texture.texture_id == layer.surface_id as i64)
    else {
        return;
    };
    let source = super::surface_pipeline::canvas_rect_to_buffer(
        texture.presentation.as_ref(),
        [
            layer.texture_source_x,
            layer.texture_source_y,
            layer.texture_source_width,
            layer.texture_source_height,
        ],
    );
    let extended = frame_bottom - layer.surface_y;
    let width = (layer.surface_width * scale).round().max(1.0);
    let height = (extended * scale).round().max(1.0);
    let content_height = (layer.surface_height * scale).round().clamp(1.0, height);
    texture.presentation = Some(larks_flutter_engine::ExternalTexturePresentation {
        struct_size: std::mem::size_of::<larks_flutter_engine::ExternalTexturePresentation>(),
        width,
        height,
        source,
        destination: [0.0, 0.0, width, content_height],
        // No top background: the subsurface's own pixels stay as they are.
        background_argb: 0xff000000,
        // Only the strip under the subsurface, not under its own pixels.
        bottom_background: [0.0, content_height, width, height - content_height],
        ..Default::default()
    });
    layer.width = width as u32;
    layer.height = height as u32;
    layer.surface_height = extended;
    layer.texture_source_x = 0.0;
    layer.texture_source_y = 0.0;
    layer.texture_source_width = width;
    layer.texture_source_height = height;
}

fn clip_layer_to_content(
    layer: &mut SurfaceLayerDescription,
    content: Rectangle<i32, Logical>,
    root: bool,
) {
    if layer.surface_width <= 0.0 || layer.surface_height <= 0.0 {
        return;
    }
    let left = layer.surface_x.max(f64::from(content.loc.x));
    let top = layer.surface_y.max(f64::from(content.loc.y));
    let right =
        (layer.surface_x + layer.surface_width).min(f64::from(content.loc.x + content.size.w));
    let bottom =
        (layer.surface_y + layer.surface_height).min(f64::from(content.loc.y + content.size.h));
    if right <= left || bottom <= top {
        if root {
            // Keep the root texture as the virtual canvas for the strip even
            // when all client content is supplied by subsurfaces.
            layer.surface_width = 0.0;
            layer.surface_height = 0.0;
            layer.texture_source_width = 0.0;
            layer.texture_source_height = 0.0;
        } else {
            // Preserve non-empty protocol geometry and parent identity for
            // descendants, but do not paint or wait to sample this buffer.
            layer.texture_id = 0;
        }
        return;
    }
    let sx = layer.texture_source_width / layer.surface_width;
    let sy = layer.texture_source_height / layer.surface_height;
    layer.texture_source_x += (left - layer.surface_x) * sx;
    layer.texture_source_y += (top - layer.surface_y) * sy;
    layer.surface_x = left;
    layer.surface_y = top;
    layer.surface_width = (right - left).max(0.0);
    layer.surface_height = (bottom - top).max(0.0);
    layer.texture_source_width = layer.surface_width * sx;
    layer.texture_source_height = layer.surface_height * sy;
}
