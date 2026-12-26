//! Holds the shell's games to their frame rate and resolution.
//!
//! A frame rate is held by giving a window its frame callbacks less often,
//! and its buffers: a game that does not wait for the screen asks for no
//! callbacks, but has only so many buffers to draw into. Xwayland does not
//! wait for its buffers, so an X11 game is held by its callbacks alone.
//! A lower resolution is told to a Wayland client as a lower scale; its
//! picture stays as large on screen. X11 knows one scale for every app, so
//! the lowest wanted by a running game is everyone's.

use std::collections::{HashMap, HashSet, VecDeque};
use std::error::Error;
use std::sync::Arc;

use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::backend::ObjectId;

use super::{FrameTick, WaylandFrontend, WlSurface};
use crate::client_release::ClientRelease;
use crate::game_limits::{Limit, Pacer};

/// A held window's buffers by the surface that showed them, the oldest first.
type Held = HashMap<ObjectId, VecDeque<Arc<ClientRelease>>>;

#[derive(Debug, Default)]
pub(super) struct GameWindows {
    /// By root surface, those that are held to a rate.
    paced: HashMap<ObjectId, Pacer>,
    /// The root surfaces of those whose buffers are kept.
    keeps: HashSet<ObjectId>,
    /// By root surface, the buffers not given back yet.
    held: HashMap<ObjectId, Held>,
    /// By root surface, those that draw at less than the screen's resolution.
    percent: HashMap<ObjectId, u8>,
}

impl GameWindows {
    /// Whether the window rooted at `root` gets the callbacks of this frame.
    /// If so, each of its surfaces gets a buffer back.
    pub(super) fn draws(&mut self, root: &ObjectId, tick: &FrameTick) -> bool {
        let draws = self
            .paced
            .get_mut(root)
            .is_none_or(|pacer| pacer.draws(tick.render_deadline, tick.nominal_interval));
        if draws && let Some(held) = self.held.get_mut(root) {
            held.retain(|_, buffers| {
                buffers.pop_front();
                !buffers.is_empty()
            });
            if held.is_empty() {
                self.held.remove(root);
            }
        }
        draws
    }

    pub(super) fn holds(&self, root: &ObjectId) -> bool {
        self.held.contains_key(root)
    }

    pub(super) fn holds_any(&self) -> bool {
        !self.held.is_empty()
    }

    pub(super) fn forget(&mut self, root: &ObjectId) {
        self.paced.remove(root);
        self.keeps.remove(root);
        self.held.remove(root);
        self.percent.remove(root);
    }
}

impl WaylandFrontend {
    /// Gives a client the buffer back that `surface` showed until now, or
    /// keeps it until the next frame its window may draw.
    pub(super) fn give_back(&mut self, surface: &WlSurface, release: Option<Arc<ClientRelease>>) {
        /// More than a client draws into: one that is on no screen, and so
        /// gets no frames, is not left without any.
        const MOST: usize = 8;
        let Some(release) = release.filter(|_| !self.game_windows.keeps.is_empty()) else {
            return;
        };
        let root = self.toplevel_candidate_surface(surface).id();
        if !self.game_windows.keeps.contains(&root) {
            return;
        }
        let buffers = self
            .game_windows
            .held
            .entry(root)
            .or_default()
            .entry(surface.id())
            .or_default();
        buffers.push_back(release);
        if buffers.len() > MOST {
            buffers.pop_front();
        }
    }

    pub(crate) fn set_game_limits(&mut self, limits: &[Limit]) -> Result<(), Box<dyn Error>> {
        let mut x11_percent = 100;
        let mut paced = HashMap::new();
        let mut keeps = HashSet::new();
        let mut percent = HashMap::new();
        for limit in limits {
            if limit.window == 0 {
                x11_percent = x11_percent.min(limit.percent);
                continue;
            }
            let Some(window) = self.window_for_id(limit.window) else {
                continue;
            };
            let Some(root) = self.window_root_surface(&window) else {
                continue;
            };
            if let Some(pacer) = Pacer::new(limit.fps) {
                // One that keeps its rate keeps its place in it.
                let pacer = self
                    .game_windows
                    .paced
                    .remove(&root.id())
                    .filter(|held| held.period() == pacer.period())
                    .unwrap_or(pacer);
                paced.insert(root.id(), pacer);
                if window.x11_surface().is_none() {
                    keeps.insert(root.id());
                }
            }
            if limit.percent < 100 {
                if window.x11_surface().is_some() {
                    x11_percent = x11_percent.min(limit.percent);
                } else {
                    percent.insert(root.id(), limit.percent);
                }
            }
        }
        self.game_windows.paced = paced;
        self.game_windows
            .held
            .retain(|root, _| keeps.contains(root));
        self.game_windows.keeps = keeps;
        let before = std::mem::replace(&mut self.game_windows.percent, percent);
        let changed = self
            .space
            .elements()
            .filter(|window| {
                self.window_root_surface(window).is_some_and(|root| {
                    before.get(&root.id()) != self.game_windows.percent.get(&root.id())
                })
            })
            .cloned()
            .collect::<Vec<_>>();
        for window in changed {
            let mut surfaces = Vec::new();
            window.with_surfaces(|surface, _| surfaces.push(surface.clone()));
            for surface in surfaces {
                self.update_surface_fractional_scale(&surface);
            }
        }
        if self.set_x11_percent(x11_percent)? {
            // The screen first: a game asks how large it is once it is told
            // of its own new size.
            #[cfg(feature = "xwayland")]
            self.sync_x11_outputs();
            self.reconfigure_x11_for_scale()?;
        }
        Ok(())
    }

    /// `output_scale`, less what the game rooted at `root` is held to.
    pub(super) fn game_scale(&self, root: &WlSurface, output_scale: f64) -> f64 {
        self.game_windows
            .percent
            .get(&root.id())
            .map_or(output_scale, |percent| {
                output_scale * f64::from(*percent) / 100.0
            })
    }
}
