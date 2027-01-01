//! A phone with a monitor plugged in.
//!
//! With the mobile shell, the built-in panel stays the phone and every other
//! output is a desk that runs the desktop shell. A window follows the policy
//! of the output it is on: on the phone it fills the panel and pauses when
//! minimized, on a desk it keeps desktop placement.
//! Without a built-in panel, or without a desk, the whole session is the
//! phone, as before.

use larks_core::topology::OutputId;
use smithay::desktop::Window;
use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::backend::ObjectId;
use smithay::utils::{Logical, Point, Rectangle, Size};

use super::super::output_policy::is_internal_panel;
use super::super::window_placement_store::WindowPlacementState;
use super::insets::configure_desktop_toplevel;
use super::managed_window::ManagedWindow;
use super::window_management::{ShellFrame, shell_content_geometry, shell_draws_server_frame};
use super::window_presentation::ShellWindowPresentation;
use super::{WaylandFrontend, WaylandOutput, WindowGeometryAuthority};

/// Where a window was on a desk, kept while it is on the phone so it can go
/// back to the same place.
#[derive(Clone, Debug)]
pub(super) struct DeskPlacement {
    pub(super) connector: String,
    pub(super) geometry: Rectangle<i32, Logical>,
    pub(super) state: WindowPlacementState,
    /// The desk was unplugged under the window: it goes back when that desk
    /// returns, unless the user opened it on the phone meanwhile.
    pub(super) return_on_replug: bool,
}

impl WaylandFrontend {
    /// The built-in panel that runs the mobile shell.
    pub(super) fn phone_output(&self) -> Option<&WaylandOutput> {
        if !self.mobile_shell {
            return None;
        }
        self.outputs
            .iter()
            .find(|output| is_internal_panel(&output.connector))
    }

    pub(in super::super) fn phone_output_id(&self) -> Option<OutputId> {
        self.phone_output().map(|output| output.id)
    }

    /// Whether `output` is a desk: the mobile shell runs, a built-in panel
    /// carries it, and `output` is another display.
    pub(super) fn output_is_desk(&self, output: &WaylandOutput) -> bool {
        self.mobile_shell && !is_internal_panel(&output.connector) && self.phone_output().is_some()
    }

    /// Whether the phone shares the session with at least one desk.
    pub(crate) fn phone_with_desk(&self) -> bool {
        self.outputs
            .iter()
            .any(|output| self.output_is_desk(output))
    }

    /// The phone's panel, while a desk shares the session.
    pub(crate) fn phone_beside_desk(&self) -> Option<OutputId> {
        self.phone_with_desk()
            .then(|| self.phone_output().map(|output| output.id))
            .flatten()
    }

    /// Whether `window` sits on a desk and keeps desktop policy.
    pub(super) fn window_on_desk(&self, window: &Window) -> bool {
        self.mobile_shell
            && self
                .output_for_geometry(self.window_geometry_target(window))
                .is_some_and(|output| self.output_is_desk(output))
    }

    /// Whether the phone's screen is the touchpad and keyboard of a monitor.
    pub(crate) fn phone_is_touchpad(&self) -> bool {
        self.mobile_shell && self.input_deck_output.is_some()
    }

    /// Whether the shell maximized `window` on a desk.
    pub(super) fn shell_maximized_on_desk(&self, window: &Window) -> bool {
        self.window_on_desk(window)
            && self
                .window_root_surface(window)
                .and_then(|root| self.window_record_for_surface(&root.id()))
                .and_then(|record| record.shell_presentation)
                .is_some_and(|presentation| {
                    !presentation.is_fullscreen() && presentation.has_maximized_underlay()
                })
    }

    /// Whether `window` follows the phone's policy.
    pub(super) fn window_on_phone(&self, window: &Window) -> bool {
        self.mobile_shell && !self.window_on_desk(window)
    }

    /// The frame the shell draws around `window` where it is now: the phone
    /// shows no title bars.
    pub(super) fn shell_frame_in_place(&self, window: &Window) -> ShellFrame {
        let frame = shell_draws_server_frame(window);
        if self.window_on_phone(window) {
            frame.without_title_bar()
        } else {
            frame
        }
    }

    /// The smallest and largest size an app allows its window.
    pub(crate) fn window_size_constraints(
        &self,
        window: &Window,
    ) -> (Size<i32, Logical>, Size<i32, Logical>) {
        ManagedWindow::new(window).map_or_else(
            || (Size::from((0, 0)), Size::from((0, 0))),
            |window| {
                let facts = window.facts();
                (facts.minimum_size, facts.maximum_size)
            },
        )
    }

    /// Fits every window that is on the phone to its screen.
    pub(super) fn arrange_phone_windows(&mut self) -> bool {
        #[cfg(feature = "flutter")]
        if self.mobile_shell {
            let windows = self.space.elements().cloned().collect::<Vec<_>>();
            for window in windows {
                self.configure_mobile_window(&window);
            }
        }
        false
    }

    /// Where a window that just showed its first picture on a desk goes. One
    /// with a remembered place keeps it, moved only as far as its title bar
    /// needs to stay on the screen; any other opens near the middle, a step
    /// from the one before. None if it is already there.
    pub(super) fn settle_new_desk_window(
        &mut self,
        window: &Window,
        placed: bool,
    ) -> Option<Rectangle<i32, Logical>> {
        if !self.window_on_desk(window) || shell_draws_server_frame(window) == ShellFrame::None {
            return None;
        }
        let presentation = self.managed_window_presentation(window);
        if presentation.fullscreen {
            return None;
        }
        if presentation.maximized {
            self.settle_size_under_maximized(window);
            return None;
        }
        let root = self.window_root_surface(window)?;
        let dialog = self.window_has_transient_parent(window);
        let (restored, kept_size) = self
            .window_record_for_surface_mut(&root.id())
            .map_or((false, None), |record| {
                (record.restored_position, record.restored_size.take())
            });
        let placed = placed || dialog || restored;
        let opened = self.window_geometry_target(window);
        let output = self.output_for_geometry(opened)?;
        let geometry = output.logical_geometry;
        let area = self.maximize_work_area(Some(&output.output), geometry);
        let bounds = shell_content_geometry(area, shell_draws_server_frame(window));
        let constraints = self.window_size_constraints(window);
        // Browsers bring back the upright size they had on the phone, whatever
        // their place here was.
        let size = if dialog || !phone_shaped(opened.size, constraints, bounds.size) {
            opened.size
        } else {
            match kept_size {
                Some(kept) if phone_shaped(kept, constraints, bounds.size) => opened.size,
                Some(kept) => kept,
                None => default_desk_geometry(bounds).size,
            }
        };
        let current = Rectangle::new(opened.loc, size);
        let target = settled_desk_geometry(
            current,
            bounds,
            (!placed).then_some(current.loc.x - geometry.loc.x),
        );
        if target == opened {
            return None;
        }
        if target.size != opened.size
            && let Some(managed) = super::managed_window::ManagedWindow::new(window)
        {
            managed.prepare_shell_geometry(target);
        }
        self.set_window_geometry_target(window, target);
        self.update_window_output_membership(window);
        Some(target)
    }

    /// A window that came up maximized may have no size to go back to, or one
    /// that is as large as the desk or made for the phone: gives it a usual one.
    fn settle_size_under_maximized(&mut self, window: &Window) {
        let Some(root) = self.window_root_surface(window) else {
            return;
        };
        let Some(output) = self.output_for_geometry(self.window_geometry_target(window)) else {
            return;
        };
        let area = self.maximize_work_area(Some(&output.output), output.logical_geometry);
        let bounds = shell_content_geometry(area, shell_draws_server_frame(window));
        let constraints = self.window_size_constraints(window);
        let usual = |normal: Rectangle<i32, Logical>| {
            if fills(normal.size, bounds.size)
                || phone_shaped(normal.size, constraints, bounds.size)
            {
                default_desk_geometry(bounds)
            } else {
                normal
            }
        };
        let Some(record) = self.ensure_window_record_for_surface(&root.id()) else {
            return;
        };
        if let Some(ShellWindowPresentation::Maximized { normal_geometry }) =
            &mut record.shell_presentation
        {
            *normal_geometry = usual(*normal_geometry);
        } else {
            record.restore_geometry = Some(
                record
                    .restore_geometry
                    .map_or_else(|| default_desk_geometry(bounds), usual),
            );
        }
    }

    /// A window that came up in full screen on a desk was never any other
    /// size: gives it a place to go to when it leaves full screen.
    pub(super) fn place_under_first_fullscreen(&mut self, window: &Window) {
        if !self.window_on_desk(window) || !self.managed_window_presentation(window).fullscreen {
            return;
        }
        let Some(root) = self.window_root_surface(window) else {
            return;
        };
        let Some(output) = self.output_for_geometry(self.window_geometry_target(window)) else {
            return;
        };
        let area = self.maximize_work_area(Some(&output.output), output.logical_geometry);
        let bounds = shell_content_geometry(area, shell_draws_server_frame(window));
        if let Some(record) = self.ensure_window_record_for_surface(&root.id()) {
            record
                .restore_geometry
                .get_or_insert(default_desk_geometry(bounds));
        }
    }

    /// [`Self::window_on_phone`] for the window rooted at `root`.
    pub(super) fn root_on_phone(&self, root: &ObjectId) -> bool {
        if !self.mobile_shell {
            return false;
        }
        if !self.phone_with_desk() {
            return true;
        }
        self.surface_ids
            .get(root)
            .and_then(|id| self.window_for_id(*id))
            .is_none_or(|window| !self.window_on_desk(&window))
    }

    /// Whether a touch or press at `point` lands on the phone.
    pub(super) fn point_on_phone<T: Into<f64> + Copy>(&self, point: Point<T, Logical>) -> bool {
        if !self.mobile_shell {
            return false;
        }
        let point = Point::<i32, Logical>::from((
            point.x.into().floor() as i32,
            point.y.into().floor() as i32,
        ));
        !self
            .outputs
            .iter()
            .any(|output| output.logical_geometry.contains(point) && self.output_is_desk(output))
    }

    /// Where a new window opens: on the output the user last pressed, so an
    /// app launched from the phone opens there and one launched from a desk
    /// opens on that desk.
    pub(super) fn new_window_output_geometry(&self) -> Option<Rectangle<i32, Logical>> {
        if self.phone_with_desk()
            && let Some(output) = self
                .last_press_output
                .and_then(|id| self.outputs.iter().find(|output| output.id == id))
        {
            return Some(output.logical_geometry);
        }
        self.fallback_output_geometry()
    }

    /// Remembers the output under a touch down or button press. Returns
    /// whether the one before was on another.
    pub(super) fn note_press_output(&mut self, output: Option<OutputId>) -> bool {
        let changed = output.is_some() && output != self.last_press_output;
        if changed {
            self.last_press_output = output;
        }
        changed
    }

    /// The output that contains `point`.
    pub(super) fn output_id_at(&self, point: Point<f64, Logical>) -> Option<OutputId> {
        let point = Point::<i32, Logical>::from((point.x.floor() as i32, point.y.floor() as i32));
        self.outputs
            .iter()
            .find(|output| output.logical_geometry.contains(point))
            .map(|output| output.id)
    }
}

impl WaylandFrontend {
    /// Moves a client window between the phone and a desk. A window that
    /// comes to the phone fills it and remembers where it was on the desk; one
    /// that goes to a desk gets that place back, or a centered default.
    /// Returns whether the window moved.
    pub(super) fn move_window_between_phone_and_desk(
        &mut self,
        window: &Window,
        destination: OutputId,
    ) -> bool {
        let Some(root) = self.window_root_surface(window) else {
            return false;
        };
        let Some(output) = self.outputs.iter().find(|output| output.id == destination) else {
            return false;
        };
        let to_desk = self.output_is_desk(output);
        let from_desk = self.window_on_desk(window);
        // A window that left with this desk can lie where the desk is now
        // and still be as the phone had it.
        let returning = to_desk
            && self
                .window_record_for_surface(&root.id())
                .and_then(|record| record.desk_placement.as_ref())
                .is_some_and(|placement| {
                    placement.return_on_replug && placement.connector == output.connector
                });
        if !self.phone_with_desk() || (to_desk == from_desk && !returning) {
            return false;
        }
        let output_geometry = output.logical_geometry;
        let connector = output.connector.clone();
        if to_desk {
            self.lay_out_on_desk(window, destination, None);
        } else {
            let current = self.window_geometry_target(window);
            let placement = self
                .output_for_geometry(current)
                .map(|output| DeskPlacement {
                    connector: output.connector.clone(),
                    geometry: current,
                    state: self.window_placement_state(window),
                    return_on_replug: false,
                });
            if let Some(record) = self.ensure_window_record_for_surface(&root.id()) {
                record.desk_placement = placement;
            }
            // Land on the phone first, so the mobile policy finds it there.
            self.set_window_geometry_target_with_authority(
                window,
                output_geometry,
                WindowGeometryAuthority::Pending,
            );
            self.configure_mobile_window(window);
        }
        self.update_window_output_membership(window);
        self.arrange_phone_windows();
        tracing::info!(
            window = ?root.id(),
            output = connector,
            to_desk,
            "moved window between phone and desk"
        );
        true
    }
}

impl WaylandFrontend {
    /// Gives a window from the phone its place on the desk `destination`: the
    /// one it had there, else the middle, a step on for each `cascade`.
    pub(super) fn lay_out_on_desk(
        &mut self,
        window: &Window,
        destination: OutputId,
        cascade: Option<i32>,
    ) -> bool {
        let Some(root) = self.window_root_surface(window) else {
            return false;
        };
        let Some(output) = self
            .outputs
            .iter()
            .find(|output| output.id == destination && self.output_is_desk(output))
        else {
            return false;
        };
        let connector = output.connector.clone();
        let bounds = self.maximize_work_area(Some(&output.output), output.logical_geometry);
        let bounds = shell_content_geometry(bounds, shell_draws_server_frame(window));
        let own_size = own_size_on_phone(
            window.geometry().size,
            self.window_geometry_target(window).size,
        );
        let saved = self
            .window_record_for_surface_mut(&root.id())
            .and_then(|record| record.desk_placement.take())
            .filter(|placement| {
                placement.connector == connector && bounds.contains_rect(placement.geometry)
            });
        let (target, state) = saved.map_or_else(
            || {
                let middle = own_size.map_or_else(
                    || default_desk_geometry(bounds),
                    |size| super::centered_transient_geometry(size, bounds, bounds),
                );
                (
                    cascade.map_or(middle, |step| {
                        settled_desk_geometry(middle, bounds, Some(step * 48))
                    }),
                    WindowPlacementState::default(),
                )
            },
            |placement| (placement.geometry, placement.state),
        );
        if let Some(toplevel) = window.toplevel() {
            configure_desktop_toplevel(toplevel, target.size, state);
        }
        self.set_window_geometry_target_with_authority(
            window,
            target,
            WindowGeometryAuthority::Pending,
        );
        self.update_window_output_membership(window);
        true
    }

    /// Whether `window` still has the phone's place while the phone serves as
    /// touchpad and keyboard, which takes its apps to the desk.
    pub(super) fn window_under_input_deck(&self, window: &Window) -> bool {
        let geometry = self.window_geometry_target(window);
        self.input_deck_output
            .and_then(|deck| self.outputs.iter().find(|output| output.id == deck))
            .is_some_and(|deck| {
                deck.logical_geometry
                    .contains(super::topology::rectangle_center(geometry))
            })
    }

    /// Before desks go away: remembers where their windows were, so they go
    /// back when the same desk returns. `retained` names the outputs that stay.
    pub(super) fn remember_windows_of_leaving_desks(&mut self, retained: &[(OutputId, &str)]) {
        if !self.phone_with_desk() {
            return;
        }
        let windows = self.space.elements().cloned().collect::<Vec<_>>();
        for window in windows {
            let geometry = self.window_geometry_target(&window);
            let Some(output) = self.output_for_geometry(geometry) else {
                continue;
            };
            if !self.output_is_desk(output)
                || retained
                    .iter()
                    .any(|(id, name)| *id == output.id && *name == output.connector)
            {
                continue;
            }
            let placement = DeskPlacement {
                connector: output.connector.clone(),
                geometry,
                state: self.window_placement_state(&window),
                return_on_replug: true,
            };
            if let Some(root) = self.window_root_surface(&window)
                && let Some(record) = self.ensure_window_record_for_surface(&root.id())
            {
                record.desk_placement = Some(placement);
            }
        }
    }

    /// Windows that left with a desk now plugged in again as `added`.
    pub(super) fn windows_returning_to_desks(&self, added: &[OutputId]) -> Vec<(u64, OutputId)> {
        let desks = self
            .outputs
            .iter()
            .filter(|output| added.contains(&output.id) && self.output_is_desk(output))
            .collect::<Vec<_>>();
        if desks.is_empty() {
            return Vec::new();
        }
        self.space
            .elements()
            .filter_map(|window| {
                let root = self.window_root_surface(window)?;
                let on_phone = self.window_on_phone(window);
                let current = self
                    .output_for_geometry(self.window_geometry_target(window))
                    .map(|output| output.id);
                let placement = self
                    .window_record_for_surface(&root.id())?
                    .desk_placement
                    .as_ref()?;
                let desk = desks.iter().find(|desk| {
                    placement.return_on_replug
                        && desk.connector == placement.connector
                        && returns_to_desk(on_phone, current, desk.id)
                })?;
                Some((*self.surface_ids.get(&root.id())?, desk.id))
            })
            .collect()
    }

    /// The user opened the window on the phone: it stays there when its desk
    /// returns.
    pub(super) fn keep_window_on_phone(&mut self, root: &ObjectId) {
        if let Some(placement) = self
            .window_record_for_surface_mut(root)
            .and_then(|record| record.desk_placement.as_mut())
        {
            placement.return_on_replug = false;
        }
    }
}

/// Whether a window that left with a desk goes back to it: from the phone, or
/// from under the desk itself, which can come back over a window the phone
/// still has at its own size. One now on another desk stays there.
fn returns_to_desk(on_phone: bool, current: Option<OutputId>, desk: OutputId) -> bool {
    on_phone || current == Some(desk)
}

/// `current` inside `bounds`, centred and shifted by a step of `cascade` when
/// it has no place of its own yet. A window larger than the bounds, as apps
/// used to the phone's height are, becomes as large as they are.
fn settled_desk_geometry(
    current: Rectangle<i32, Logical>,
    bounds: Rectangle<i32, Logical>,
    cascade: Option<i32>,
) -> Rectangle<i32, Logical> {
    let current = Rectangle::new(
        current.loc,
        Size::from((
            current.size.w.min(bounds.size.w.max(1)),
            current.size.h.min(bounds.size.h.max(1)),
        )),
    );
    let wanted = cascade.map_or(current, |cascade| {
        // Five steps around the middle, then over again.
        let step = (cascade / 48).rem_euclid(5) * 32 - 64;
        Rectangle::new(
            Point::from((
                bounds.loc.x + (bounds.size.w - current.size.w) / 2 + step,
                bounds.loc.y + (bounds.size.h - current.size.h) / 2 + step,
            )),
            current.size,
        )
    });
    super::topology::clamp_window_geometry(wanted, bounds)
}

/// Whether an app opened as it would on the phone, though it can take another
/// size: upright and most of the desk's height, or as flat as the phone is on
/// its side.
fn phone_shaped(
    size: Size<i32, Logical>,
    (minimum, maximum): (Size<i32, Logical>, Size<i32, Logical>),
    bounds: Size<i32, Logical>,
) -> bool {
    let wider = i64::from(bounds.w) * 3 / 5;
    let can_widen = maximum.w == 0 || i64::from(maximum.w) >= wider;
    let fits = i64::from(minimum.h) <= i64::from(bounds.h) * 7 / 10;
    let upright =
        can_widen && fits && size.w < size.h && i64::from(size.h) * 2 > i64::from(bounds.h);
    let taller = i64::from(bounds.h) * 7 / 10;
    let flat = (maximum.h == 0 || i64::from(maximum.h) >= taller)
        && i64::from(minimum.w) <= wider
        && i64::from(size.w) > i64::from(size.h) * 2
        && i64::from(size.w) * 2 > i64::from(bounds.w)
        && i64::from(size.h) * 20 < i64::from(bounds.h) * 13;
    upright || flat
}

/// Whether a window of `size` leaves next to nothing of the desk free.
fn fills(size: Size<i32, Logical>, bounds: Size<i32, Logical>) -> bool {
    i64::from(size.w) * 20 >= i64::from(bounds.w) * 19
        && i64::from(size.h) * 20 >= i64::from(bounds.h) * 19
}

/// The size of a window that didn't fill the phone though asked to, as a
/// dialog of fixed size: it keeps that size on a desk too.
fn own_size_on_phone(
    drawn: Size<i32, Logical>,
    asked: Size<i32, Logical>,
) -> Option<Size<i32, Logical>> {
    let smaller = |drawn: i32, asked: i32| drawn > 0 && drawn < asked - 2;
    (smaller(drawn.w, asked.w) && smaller(drawn.h, asked.h)).then_some(drawn)
}

/// A window new to a desk takes most of its work area's height, centered, and
/// is no wider than 16:10.
fn default_desk_geometry(bounds: Rectangle<i32, Logical>) -> Rectangle<i32, Logical> {
    let height = (bounds.size.h * 4 / 5).max(1);
    let size = Size::from(((bounds.size.w * 2 / 3).min(height * 8 / 5).max(1), height));
    Rectangle::new(
        Point::from((
            bounds.loc.x + (bounds.size.w - size.w) / 2,
            bounds.loc.y + (bounds.size.h - size.h) / 2,
        )),
        size,
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_dialog_that_left_the_phone_unfilled_keeps_its_size_on_a_desk() {
        let size = |w: i32, h: i32| Size::<i32, Logical>::from((w, h));
        let phone = size(608, 1260);
        assert_eq!(
            own_size_on_phone(size(300, 229), phone),
            Some(size(300, 229))
        );
        assert_eq!(own_size_on_phone(phone, phone), None);
        // Between a rotation and its new picture one side still fits.
        assert_eq!(own_size_on_phone(size(608, 500), phone), None);
        assert_eq!(own_size_on_phone(size(0, 0), phone), None);
    }

    #[test]
    fn only_a_tall_window_that_can_widen_loses_its_phone_shape() {
        let size = |w: i32, h: i32| Size::<i32, Logical>::from((w, h));
        let free = (size(1, 1), size(0, 0));
        let desk = size(1920, 1012);
        assert!(phone_shaped(size(416, 919), free, desk));
        assert!(!phone_shaped(size(900, 620), free, desk));
        // A small upright tool keeps the size it asked for.
        assert!(!phone_shaped(size(320, 480), free, desk));
        assert!(!phone_shaped(
            size(416, 919),
            (size(416, 919), size(416, 919)),
            desk
        ));
        assert!(!phone_shaped(
            size(416, 919),
            (size(1, 900), size(0, 0)),
            desk
        ));
    }

    #[test]
    fn a_window_as_flat_as_the_phone_on_its_side_loses_that_shape() {
        let size = |w: i32, h: i32| Size::<i32, Logical>::from((w, h));
        let free = (size(1, 1), size(0, 0));
        let desk = size(1920, 1012);
        assert!(phone_shaped(size(1298, 569), free, desk));
        assert!(phone_shaped(size(1261, 599), free, desk));
        // A small bar, and one that cannot be taller, keep what they asked for.
        assert!(!phone_shaped(size(600, 120), free, desk));
        assert!(!phone_shaped(
            size(1298, 569),
            (size(1, 1), size(0, 569)),
            desk
        ));
        assert!(fills(size(1920, 1079), desk));
        for desk in [desk, size(3440, 1372), size(1280, 720)] {
            let own = default_desk_geometry(Rectangle::from_size(desk)).size;
            assert!(!phone_shaped(own, free, desk) && !fills(own, desk));
        }
    }

    #[test]
    fn a_window_returns_from_the_phone_or_from_under_its_desk() {
        let (desk, other) = (OutputId(2), OutputId(3));
        assert!(returns_to_desk(true, Some(OutputId(1)), desk));
        assert!(returns_to_desk(false, Some(desk), desk));
        assert!(!returns_to_desk(false, Some(other), desk));
        assert!(!returns_to_desk(false, None, desk));
    }

    #[test]
    fn a_new_window_opens_near_the_middle_with_its_title_bar_on_screen() {
        let rect = |x: i32, y: i32, w: i32, h: i32| {
            Rectangle::<i32, Logical>::new((x, y).into(), (w, h).into())
        };
        let bounds = rect(609, 40, 1918, 971);
        // Third in a row: the middle step.
        assert_eq!(
            settled_desk_geometry(rect(704, 96, 800, 600), bounds, Some(96)),
            rect(1168, 225, 800, 600),
        );
        // A remembered place under the top edge comes down, no more.
        assert_eq!(
            settled_desk_geometry(rect(700, 0, 800, 600), bounds, None),
            rect(700, 40, 800, 600),
        );
        // Larger than the desk: as large as it.
        assert_eq!(
            settled_desk_geometry(rect(608, 0, 2400, 1400), bounds, Some(0)),
            bounds,
        );
    }
}
