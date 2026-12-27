//! How often a minimized window may draw, and what Larks shows meanwhile.
//!
//! On the phone a minimized window gets no frame callbacks: it is paused, and
//! Larks keeps showing its last frame. Some clients draw a transparent
//! buffer once they are suspended; that frame never reaches the scene. The
//! callbacks a paused window asks for are parked and sent once it is
//! restored, and the kept frame stays until the restored window shows a new
//! one. The desktop shell lets minimized windows draw at the output's rate,
//! and so do windows on a desk next to the phone.
//!
//! The phone's lock screen covers every window: all of them are suspended
//! while the session is locked, so apps stay paused until it unlocks. The
//! one exception is the calls app's window while its call stands: it shows
//! over the lock screen and keeps running.

use std::collections::HashSet;

use smithay::desktop::Window;
use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::backend::ObjectId;
use smithay::reexports::wayland_server::protocol::wl_surface::WlSurface;

use super::WaylandFrontend;
use super::managed_window::ManagedWindow;

/// How often a window gets frame callbacks. Per-app rates for minimized
/// windows go here.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum FramePace {
    /// Every output frame it is on.
    Output,
    /// None until it is restored.
    Paused,
}

#[derive(Debug, Default)]
pub(super) struct MinimizedWindows {
    /// Paused windows that asked for a frame callback.
    parked: HashSet<ObjectId>,
    /// Restored windows still showing their kept frame.
    thawing: HashSet<ObjectId>,
    /// The textures of frozen windows in the scene last built: they keep
    /// their frame without being given a new one.
    kept_textures: Vec<u64>,
    /// The lock screen covers every window.
    covered: bool,
    /// The calls app's window shown over the lock screen, by root surface.
    over_lock: Option<ObjectId>,
}

/// Whether `app_id` is a game Steam started.
pub(super) fn is_steam_game(app_id: &str) -> bool {
    app_id
        .strip_prefix("steam_app_")
        .is_some_and(|id| !id.is_empty() && id.bytes().all(|byte| byte.is_ascii_digit()))
}

/// Whether `window` is a game made for a landscape screen: Steam's games, in
/// a window or fullscreen, and other fullscreen X11 windows (Steam's Big
/// Picture among them). They cannot cleanly survive a portrait aspect flip, so
/// the phone stays in landscape for them and they keep their size behind home.
pub(super) fn holds_landscape(window: &Window) -> bool {
    window.x11_surface().is_some_and(|surface| {
        !surface.is_override_redirect()
            && (surface.is_fullscreen()
                || (surface.is_transient_for().is_none() && is_steam_game(&surface.class())))
    })
}

impl WaylandFrontend {
    fn is_steam_window(&self, root: &ObjectId) -> bool {
        self.space.elements().any(|window| {
            self.window_root_surface(window)
                .is_some_and(|surface| surface.id() == *root)
                && ManagedWindow::new(window)
                    .and_then(|managed| managed.identity())
                    .is_some_and(|identity| {
                        let app_id = identity.app_id();
                        app_id.eq_ignore_ascii_case("steam")
                            || app_id.eq_ignore_ascii_case("steamwebhelper")
                    })
        })
    }

    fn frame_pace(&self, root: &ObjectId) -> FramePace {
        if self.surface_is_minimized(root) && self.root_on_phone(root) {
            // Steam's in-game overlay shares steamwebhelper's compositor thread
            // with the minimized Big Picture window; parking its frame callbacks
            // while a game is in front stalls the overlay to a few FPS.
            if !self.minimized_windows.covered
                && !self.home_showing()
                && self.is_steam_window(root)
            {
                return FramePace::Output;
            }
            FramePace::Paused
        } else {
            FramePace::Output
        }
    }

    /// Queues the frame callbacks of the window rooted at `root` for the next
    /// output frame, or parks them while the window is paused.
    pub(super) fn queue_window_frame_callbacks(&mut self, root: ObjectId) {
        match self.frame_pace(&root) {
            FramePace::Output => {
                self.pending_frame_callback_windows.insert(root);
            }
            FramePace::Paused => {
                self.minimized_windows.parked.insert(root);
            }
        }
    }

    /// Gives parked windows their frames again once nothing pauses them any
    /// more. Steam's window is parked while home or the lock screen shows, and
    /// is not restored when a game comes back to the front: without this the
    /// overlay it draws in the game stays stalled.
    pub(super) fn unpark_running_windows(&mut self) {
        if self.minimized_windows.parked.is_empty() {
            return;
        }
        let running = self
            .minimized_windows
            .parked
            .iter()
            .filter(|root| self.frame_pace(root) == FramePace::Output)
            .cloned()
            .collect::<Vec<_>>();
        for root in running {
            self.minimized_windows.parked.remove(&root);
            self.pending_frame_callback_windows.insert(root);
        }
    }

    /// Whether `window`, or the app its dialog belongs to, is behind the app
    /// in front.
    pub(super) fn window_in_background(&self, window: &Window) -> bool {
        [window.clone(), self.transient_family_root(window)]
            .iter()
            .filter_map(|window| self.window_root_surface(window))
            .any(|root| self.surface_is_minimized(&root.id()))
    }

    /// Whether `window` is a Steam game behind home or another app than Steam,
    /// whose own Resume brings the game forward.
    #[cfg(feature = "xwayland")]
    pub(super) fn waiting_game(&self, window: &Window) -> bool {
        self.mobile_shell
            && window
                .x11_surface()
                .is_some_and(|surface| is_steam_game(&surface.class()))
            && self.window_in_background(window)
            && !self.foreground_window().is_some_and(|front| {
                front
                    .x11_surface()
                    .is_some_and(|surface| surface.class() == "steam")
            })
    }

    /// Follows the window rooted at `root` being minimized or restored.
    pub(super) fn minimized_changed(&mut self, root: &ObjectId, minimized: bool) {
        if !self.root_on_phone(root) {
            return;
        }
        if minimized {
            if self.frame_pace(root) == FramePace::Paused {
                self.minimized_windows.thawing.remove(root);
                if self.pending_frame_callback_windows.remove(root) {
                    self.minimized_windows.parked.insert(root.clone());
                }
            }
        } else {
            self.keep_window_on_phone(root);
            self.minimized_windows.thawing.insert(root.clone());
            if self.minimized_windows.parked.remove(root) {
                self.pending_frame_callback_windows.insert(root.clone());
            }
        }
    }

    /// Whether the lock screen covers every window: they stay suspended.
    pub(super) fn windows_covered(&self) -> bool {
        self.minimized_windows.covered
    }

    /// Whether the phone shows its home or lock screen: locked with no app
    /// shown over it, or unlocked with no app in front, as the shell says.
    pub(crate) fn home_showing(&self) -> bool {
        if !self.mobile_shell {
            return false;
        }
        if self.minimized_windows.covered {
            return self.minimized_windows.over_lock.is_none();
        }
        self.input_layout
            .as_ref()
            .is_some_and(|layout| layout.home_shown())
    }

    /// The phone shows its recent apps over unlocked windows.
    pub(crate) fn overview_showing(&self) -> bool {
        self.mobile_shell
            && !self.minimized_windows.covered
            && self
                .input_layout
                .as_ref()
                .is_some_and(|layout| layout.overview_shown())
    }

    /// The app window in front, none while home shows. Menus and splash
    /// windows do not count: they come and go over an app, and the app below
    /// them still says how the screen turns.
    pub(super) fn foreground_window(&self) -> Option<Window> {
        self.topmost_window_where(|window| {
            !window.x11_surface().is_some_and(|surface| {
                surface.is_override_redirect()
                    || (surface.is_transient_for().is_some() && !surface.is_fullscreen())
            })
        })
    }

    /// Whether the app in front is one of the shell's games.
    pub(super) fn foreground_window_is_game(&self) -> bool {
        self.foreground_window()
            .and_then(|window| self.window_root_surface(&window))
            .and_then(|root| self.window_id_for_surface(&root.id()))
            .is_some_and(|id| crate::game_limits::is_game(id.get()))
    }

    /// The window in front, an app's dialog or menu included.
    #[cfg(feature = "xwayland")]
    pub(super) fn topmost_window(&self) -> Option<Window> {
        self.topmost_window_where(|_| true)
    }

    fn topmost_window_where(&self, wanted: impl Fn(&Window) -> bool) -> Option<Window> {
        if !self.mobile_shell || self.home_showing() {
            return None;
        }
        self.input_layout
            .as_ref()?
            .windows
            .iter()
            .filter(|region| region.visible())
            .filter_map(|region| Some((region.z, self.window_for_id(region.window_id)?)))
            .filter(|(_, window)| wanted(window))
            .max_by_key(|(z, _)| *z)
            .map(|(_, window)| window)
    }

    /// The orientation the front application window asks for: the visible
    /// window highest in the shell's stacking order. Unspecified on the
    /// desktop, on the home and lock screens, and for windows that ask for
    /// nothing.
    pub(crate) fn foreground_orientation(&self) -> super::orientation::RequestedOrientation {
        self.foreground_window()
            .map(|window| {
                let explicit = self
                    .window_root_surface(&window)
                    .map(|root| super::orientation::requested(&root))
                    .unwrap_or_default();
                if explicit != super::orientation::RequestedOrientation::Unspecified {
                    return explicit;
                }
                if holds_landscape(&window) {
                    return super::orientation::RequestedOrientation::SensorLandscape;
                }
                explicit
            })
            .unwrap_or_default()
    }

    /// Whether the lock screen keeps `window` suspended: every window but the
    /// one shown over it.
    pub(super) fn window_covered(&self, window: &Window) -> bool {
        self.minimized_windows.covered && !self.window_over_lock(window)
    }

    pub(super) fn window_over_lock(&self, window: &Window) -> bool {
        self.minimized_windows
            .over_lock
            .as_ref()
            .is_some_and(|over_lock| {
                self.window_root_surface(window)
                    .is_some_and(|root| root.id() == *over_lock)
            })
    }

    /// The newest of an app's windows: an alarm's screen opens in a window
    /// of its own beside the app's main one.
    pub(super) fn newest_window_of(&self, app_id: &str) -> Option<Window> {
        self.space
            .elements()
            .filter(|window| {
                ManagedWindow::new(window)
                    .and_then(|managed| managed.identity())
                    .is_some_and(|identity| identity.app_id() == app_id)
            })
            .max_by_key(|window| {
                self.window_root_surface(window)
                    .and_then(|root| self.surface_id(&root))
            })
            .cloned()
    }

    /// Shows the window of `app_id` over the lock screen and lets it run, or
    /// none with `None`. Returns the window when it newly shows there.
    #[cfg(feature = "flutter")]
    pub(crate) fn set_over_lock_app(&mut self, app_id: Option<&str>) -> Option<Window> {
        let window = app_id
            .filter(|_| self.mobile_shell && self.minimized_windows.covered)
            .and_then(|app_id| self.newest_window_of(app_id));
        let root = window
            .as_ref()
            .and_then(|window| self.window_root_surface(window))
            .map(|root| root.id());
        if root == self.minimized_windows.over_lock {
            return None;
        }
        let previous = std::mem::replace(&mut self.minimized_windows.over_lock, root);
        if let Some(previous) = previous
            && let Some(managed) = self
                .space
                .elements()
                .find(|window| {
                    self.window_root_surface(window)
                        .is_some_and(|root| root.id() == previous)
                })
                .and_then(ManagedWindow::new)
        {
            managed
                .prepare_suspended(self.windows_covered() || self.surface_is_minimized(&previous));
        }
        let window = window?;
        if let Some(managed) = ManagedWindow::new(&window) {
            managed.prepare_suspended(false);
        }
        Some(window)
    }

    /// Follows the phone's session lock: suspends every window while the
    /// lock screen covers it, and gives unlocked windows back their state.
    pub(crate) fn set_windows_covered(&mut self, covered: bool) {
        if !self.mobile_shell || self.minimized_windows.covered == covered {
            return;
        }
        self.minimized_windows.covered = covered;
        self.minimized_windows.over_lock = None;
        for window in self.space.elements() {
            let Some(managed) = ManagedWindow::new(window) else {
                continue;
            };
            let minimized = self
                .window_root_surface(window)
                .is_some_and(|root| self.surface_is_minimized(&root.id()));
            managed.prepare_suspended(covered || minimized);
        }
        self.unpark_running_windows();
    }

    #[cfg(feature = "flutter")]
    pub(crate) fn mobile_shell(&self) -> bool {
        self.mobile_shell
    }

    /// Whether the window rooted at `root` shows its kept frame instead of
    /// its committed buffers.
    pub(super) fn window_frozen(&self, root: &ObjectId) -> bool {
        (self.surface_is_minimized(root) || self.minimized_windows.thawing.contains(root))
            && self.root_on_phone(root)
    }

    /// A surface committed new content: a restored window it belongs to
    /// shows its buffers again from this commit on.
    pub(super) fn thaw_on_visual_commit(&mut self, surface: &WlSurface) {
        if self.minimized_windows.thawing.is_empty() {
            return;
        }
        let Some(root) = self.owning_toplevel_surface(surface) else {
            return;
        };
        if !self.surface_is_minimized(&root.id()) {
            self.minimized_windows.thawing.remove(&root.id());
        }
    }

    pub(super) fn clear_kept_textures(&mut self) {
        self.minimized_windows.kept_textures.clear();
    }

    pub(super) fn keep_texture(&mut self, texture_id: u64) {
        self.minimized_windows.kept_textures.push(texture_id);
    }

    /// The textures of frozen windows in the scene last built.
    pub fn kept_texture_ids(&self) -> &[u64] {
        &self.minimized_windows.kept_textures
    }

    pub(super) fn forget_minimized_window(&mut self, root: &ObjectId) {
        self.minimized_windows.parked.remove(root);
        self.minimized_windows.thawing.remove(root);
    }
}

#[cfg(test)]
mod tests {
    use super::is_steam_game;

    #[test]
    fn steam_games_are_told_from_steam_and_other_apps() {
        assert!(is_steam_game("steam_app_413150"));
        for other in ["steam", "steam_app_", "steam_app_12a", "dolphin-emu", ""] {
            assert!(!is_steam_game(other), "{other}");
        }
    }
}
