//! Interactive managed-window move/resize grabs owned by the native frontend.

use smithay::backend::input::ButtonState;
use smithay::desktop::Window;
use smithay::input::Seat;
#[cfg(feature = "xwayland")]
use smithay::input::pointer::PointerHandle;
use smithay::input::pointer::{
    AxisFrame, ButtonEvent, GestureHoldBeginEvent, GestureHoldEndEvent, GesturePinchBeginEvent,
    GesturePinchEndEvent, GesturePinchUpdateEvent, GestureSwipeBeginEvent, GestureSwipeEndEvent,
    GestureSwipeUpdateEvent, GrabStartData, MotionEvent, PointerGrab, PointerInnerHandle,
    RelativeMotionEvent,
};
use smithay::reexports::wayland_protocols::xdg::shell::server::xdg_toplevel;
use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::protocol::wl_surface::WlSurface;
use smithay::utils::{Logical, Point, Rectangle, Serial, Size};
#[cfg(feature = "xwayland")]
use smithay::xwayland::xwm::ResizeEdge as X11ResizeEdge;

use super::RuntimeState;
#[cfg(feature = "flutter")]
use super::wire::{WindowGeometry, WindowPlacementChange, WindowPlacementPhase};

type PointerFocus = <RuntimeState as smithay::input::SeatHandler>::PointerFocus;

const MAX_WINDOW_DIMENSION: i32 = 16_384;

/// Applies the client-provided XDG size hints without ever constructing the
/// inverted range that [`Ord::clamp`] rejects. Zero means "unbounded" for the
/// maximum size; negative hints and a maximum smaller than the minimum are
/// treated conservatively instead of allowing a client request to panic the
/// compositor. Client hints can never raise the result above the compositor's
/// texture and atlas dimension limit.
pub(super) fn constrain_dimension(requested: i32, minimum: i32, maximum: i32) -> i32 {
    let lower = minimum.clamp(1, MAX_WINDOW_DIMENSION);
    let upper = if maximum == 0 {
        MAX_WINDOW_DIMENSION
    } else if maximum < lower {
        lower
    } else {
        maximum.min(MAX_WINDOW_DIMENSION)
    };
    requested.max(lower).min(upper)
}

fn requested_resize_dimension(initial: i32, delta: f64, grows_with_pointer: bool) -> i32 {
    if !delta.is_finite() {
        return initial;
    }
    let delta = if grows_with_pointer { delta } else { -delta };
    round_to_i32_saturating(f64::from(initial) + delta, initial)
}

fn round_to_i32_saturating(value: f64, fallback: i32) -> i32 {
    if value.is_nan() {
        fallback
    } else if value <= f64::from(i32::MIN) {
        i32::MIN
    } else if value >= f64::from(i32::MAX) {
        i32::MAX
    } else {
        value.round() as i32
    }
}

fn translated_move_location(
    initial: Point<i32, Logical>,
    pointer_start: Point<f64, Logical>,
    pointer_current: Point<f64, Logical>,
) -> Option<Point<i32, Logical>> {
    if !pointer_start.x.is_finite()
        || !pointer_start.y.is_finite()
        || !pointer_current.x.is_finite()
        || !pointer_current.y.is_finite()
    {
        return None;
    }
    let delta = pointer_current - pointer_start;
    Some(Point::from((
        round_to_i32_saturating(f64::from(initial.x) + delta.x, initial.x),
        round_to_i32_saturating(f64::from(initial.y) + delta.y, initial.y),
    )))
}

fn anchored_resize_origin(origin: i32, initial_extent: i32, resized_extent: i32) -> i32 {
    let anchored = i64::from(origin) + i64::from(initial_extent) - i64::from(resized_extent);
    anchored.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32
}

macro_rules! forward_pointer_events {
    () => {
        fn relative_motion(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            focus: Option<(PointerFocus, Point<f64, Logical>)>,
            event: &RelativeMotionEvent,
        ) {
            handle.relative_motion(data, focus, event);
        }

        fn axis(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            details: AxisFrame,
        ) {
            handle.axis(data, details);
        }

        fn frame(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
        ) {
            handle.frame(data);
        }

        fn gesture_swipe_begin(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GestureSwipeBeginEvent,
        ) {
            handle.gesture_swipe_begin(data, event);
        }

        fn gesture_swipe_update(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GestureSwipeUpdateEvent,
        ) {
            handle.gesture_swipe_update(data, event);
        }

        fn gesture_swipe_end(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GestureSwipeEndEvent,
        ) {
            handle.gesture_swipe_end(data, event);
        }

        fn gesture_pinch_begin(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GesturePinchBeginEvent,
        ) {
            handle.gesture_pinch_begin(data, event);
        }

        fn gesture_pinch_update(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GesturePinchUpdateEvent,
        ) {
            handle.gesture_pinch_update(data, event);
        }

        fn gesture_pinch_end(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GesturePinchEndEvent,
        ) {
            handle.gesture_pinch_end(data, event);
        }

        fn gesture_hold_begin(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GestureHoldBeginEvent,
        ) {
            handle.gesture_hold_begin(data, event);
        }

        fn gesture_hold_end(
            &mut self,
            data: &mut RuntimeState,
            handle: &mut PointerInnerHandle<'_, RuntimeState>,
            event: &GestureHoldEndEvent,
        ) {
            handle.gesture_hold_end(data, event);
        }
    };
}

pub(super) fn checked_pointer_grab(
    seat: &Seat<RuntimeState>,
    surface: &WlSurface,
    serial: Serial,
) -> Option<GrabStartData<RuntimeState>> {
    let pointer = seat.get_pointer()?;
    if !pointer.has_grab(serial) {
        return None;
    }
    let start_data = pointer.grab_start_data()?;
    let (focus, _) = start_data.focus.as_ref()?;
    focus
        .id()
        .same_client_as(&surface.id())
        .then_some(start_data)
}

/// The same for a finger on the app's own title bar or edge. It leaves the
/// app and carries the window as a held left button from here.
#[cfg(feature = "flutter")]
pub(super) fn adopt_client_touch(
    state: &mut RuntimeState,
    seat: &Seat<RuntimeState>,
    surface: &WlSurface,
    serial: Serial,
) -> Option<GrabStartData<RuntimeState>> {
    const BTN_LEFT: u32 = 0x110;
    let touch = seat.get_touch()?;
    if !touch.has_grab(serial) {
        return None;
    }
    let start = touch.grab_start_data()?;
    let slot = i32::from(start.slot);
    // Smithay's start data has no focus for a touch: ask the finger's route.
    let adopted = state.frontend().client_touch_is_on(slot, surface)
        && super::wayland_frontend::adopt_touch_drag(state, slot, start.location);
    adopted.then_some(GrabStartData {
        focus: None,
        button: BTN_LEFT,
        location: start.location,
    })
}

/// Whether `pointer` already drives an interactive move or resize of `window`.
///
/// Chromium-based X11 clients such as Steam can send `_NET_WM_MOVERESIZE`
/// twice for one press. Replacing the active grab would end its placement
/// transaction, which leaves Flutter painting the window at its pre-drag
/// position until release, and would restart the delta from the original
/// press with an already-moved origin.
#[cfg(feature = "xwayland")]
pub(super) fn pointer_grab_drives_window(
    pointer: &PointerHandle<RuntimeState>,
    window: &Window,
) -> bool {
    pointer
        .with_grab(|_, grab| {
            grab.downcast_ref::<MoveSurfaceGrab>()
                .is_some_and(|grab| &grab.window == window)
                || grab
                    .downcast_ref::<ResizeSurfaceGrab>()
                    .is_some_and(|grab| &grab.window == window)
        })
        .unwrap_or(false)
}

fn window_is_mapped(data: &RuntimeState, window: &Window) -> bool {
    let Some(frontend) = data.wayland.as_ref() else {
        return false;
    };
    let Some(surface) = frontend.window_root_surface(window) else {
        return false;
    };
    surface.is_alive()
        && frontend
            .space
            .elements()
            .any(|candidate| candidate == window)
}

fn window_accepts_grab_updates(data: &RuntimeState, window: &Window) -> bool {
    window_is_mapped(data, window)
        && data
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.window_accepts_grab_updates(window))
}

pub(super) struct MoveSurfaceGrab {
    start_data: GrabStartData<RuntimeState>,
    window: Window,
    initial_location: Point<i32, Logical>,
    last_pointer_location: Point<f64, Logical>,
    forward_buttons: bool,
    /// The edge the pointer is at, where letting go snaps the window.
    #[cfg(feature = "flutter")]
    snap: Option<super::wire::SnapZone>,
}

impl MoveSurfaceGrab {
    pub(super) fn new(
        start_data: GrabStartData<RuntimeState>,
        window: Window,
        initial_location: Point<i32, Logical>,
    ) -> Self {
        let last_pointer_location = start_data.location;
        Self {
            start_data,
            window,
            initial_location,
            last_pointer_location,
            forward_buttons: true,
            #[cfg(feature = "flutter")]
            snap: None,
        }
    }

    /// Build a compositor-owned grab. Pointer button transitions still pass
    /// through Smithay so its physical pressed-button bookkeeping remains
    /// correct, but are not leaked to the client below the SUPER binding.
    #[cfg(feature = "flutter")]
    pub(super) fn new_compositor(
        start_data: GrabStartData<RuntimeState>,
        window: Window,
        initial_location: Point<i32, Logical>,
    ) -> Self {
        let last_pointer_location = start_data.location;
        Self {
            start_data,
            window,
            initial_location,
            last_pointer_location,
            forward_buttons: false,
            #[cfg(feature = "flutter")]
            snap: None,
        }
    }
}

impl PointerGrab<RuntimeState> for MoveSurfaceGrab {
    fn motion(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        _focus: Option<(PointerFocus, Point<f64, Logical>)>,
        event: &MotionEvent,
    ) {
        handle.motion(data, None, event);
        if !window_accepts_grab_updates(data, &self.window) {
            handle.unset_grab(self, data, event.serial, event.time, true);
            return;
        }
        self.last_pointer_location = event.location;
        let Some(location) = translated_move_location(
            self.initial_location,
            self.start_data.location,
            event.location,
        ) else {
            return;
        };
        let geometry = {
            let frontend = data.frontend();
            let current = frontend.window_geometry_target(&self.window);
            Rectangle::new(location, current.size)
        };
        data.frontend_mut()
            .set_window_geometry_target(&self.window, geometry);
        #[cfg(feature = "flutter")]
        {
            super::wayland_frontend::queue_window_placement(
                data,
                &self.window,
                geometry,
                WindowPlacementPhase::Update,
                WindowPlacementChange::Move,
            );
            let snap = super::wayland_frontend::drag_snap_zone(data, &self.window, event.location);
            if snap != self.snap {
                self.snap = snap;
                super::wayland_frontend::queue_window_action_for_window(
                    data,
                    &self.window,
                    super::wire::WindowAction::SnapPreview(snap),
                );
            }
        }
        // The placement event is the authoritative high-rate Flutter update.
        // Rebuilding the complete surface snapshot for every pointer sample is
        // redundant; the final grab state is synchronized from unset().
    }

    fn button(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        event: &ButtonEvent,
    ) {
        if self.forward_buttons {
            handle.button(data, event);
        }
        if event.state == ButtonState::Released
            && !handle.current_pressed().contains(&self.start_data.button)
        {
            handle.unset_grab(self, data, event.serial, event.time, true);
        }
    }

    forward_pointer_events!();

    fn start_data(&self) -> &GrabStartData<RuntimeState> {
        &self.start_data
    }

    fn unset(&mut self, data: &mut RuntimeState) {
        #[cfg(feature = "flutter")]
        if !self.forward_buttons {
            data.frontend_mut()
                .set_compositor_pointer_grab_active(false);
        }
        #[cfg(feature = "flutter")]
        if window_accepts_grab_updates(data, &self.window) {
            let current = data.frontend().window_geometry_target(&self.window);
            let initial = Rectangle::new(self.initial_location, current.size);
            let geometry = if super::wayland_frontend::finish_desk_window_drag(
                data,
                &self.window,
                initial,
                self.last_pointer_location,
            ) {
                initial
            } else {
                current
            };
            super::wayland_frontend::queue_window_placement(
                data,
                &self.window,
                geometry,
                WindowPlacementPhase::End,
                WindowPlacementChange::Move,
            );
            if let Some(zone) = self.snap.take() {
                super::wayland_frontend::queue_window_action_for_window(
                    data,
                    &self.window,
                    super::wire::WindowAction::SnapPreview(None),
                );
                super::wayland_frontend::finish_snap_drag(data, &self.window, zone, initial);
            }
        }
        data.scene_sync.mark_dirty();
    }
}

/// The user dragging a desktop pet (`larks-pet-v1`), from a press on it.
/// Larks moves the layer itself while the shell names what would hold it;
/// the pet gets no pointer events until it is let go, and then hears only
/// where.
#[cfg(feature = "flutter")]
pub(super) struct PetMoveGrab {
    start_data: GrabStartData<RuntimeState>,
    surface: WlSurface,
    /// Where the pet is held, from its top left.
    hold: Point<f64, Logical>,
}

#[cfg(feature = "flutter")]
impl PetMoveGrab {
    pub(super) fn new(
        start_data: GrabStartData<RuntimeState>,
        surface: WlSurface,
        hold: Point<f64, Logical>,
    ) -> Self {
        Self {
            start_data,
            surface,
            hold,
        }
    }
}

#[cfg(feature = "flutter")]
impl PointerGrab<RuntimeState> for PetMoveGrab {
    fn motion(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        _focus: Option<(PointerFocus, Point<f64, Logical>)>,
        event: &MotionEvent,
    ) {
        handle.motion(data, None, event);
        if !event.location.x.is_finite() || !event.location.y.is_finite() {
            return;
        }
        let dragged = data
            .wayland
            .as_mut()
            .and_then(|frontend| frontend.drag_pet(&self.surface, event.location - self.hold));
        match dragged {
            Some(id) => data.scene_sync.mark_window_dirty(id),
            // No longer a pet, or no longer mapped.
            None => handle.unset_grab(self, data, event.serial, event.time, true),
        }
    }

    fn button(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        event: &ButtonEvent,
    ) {
        handle.button(data, event);
        if event.state == ButtonState::Released
            && !handle.current_pressed().contains(&self.start_data.button)
        {
            handle.unset_grab(self, data, event.serial, event.time, true);
        }
    }

    forward_pointer_events!();

    fn start_data(&self) -> &GrabStartData<RuntimeState> {
        &self.start_data
    }

    fn unset(&mut self, data: &mut RuntimeState) {
        if let Some(frontend) = data.wayland.as_mut() {
            frontend.drop_pet(&self.surface);
        }
        data.scene_sync.mark_dirty();
    }
}

/// The least width and height the compositor's own resizing leaves a window.
const SMALLEST_HELD: (i32, i32) = (220, 120);

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) struct ResizeEdges {
    top: bool,
    bottom: bool,
    left: bool,
    right: bool,
}

impl ResizeEdges {
    pub(super) fn from_xdg(edge: xdg_toplevel::ResizeEdge) -> Option<Self> {
        use xdg_toplevel::ResizeEdge as Edge;
        let edges = match edge {
            Edge::Top => Self::new(true, false, false, false),
            Edge::Bottom => Self::new(false, true, false, false),
            Edge::Left => Self::new(false, false, true, false),
            Edge::Right => Self::new(false, false, false, true),
            Edge::TopLeft => Self::new(true, false, true, false),
            Edge::BottomLeft => Self::new(false, true, true, false),
            Edge::TopRight => Self::new(true, false, false, true),
            Edge::BottomRight => Self::new(false, true, false, true),
            _ => return None,
        };
        Some(edges)
    }

    #[cfg(feature = "xwayland")]
    pub(super) const fn from_x11(edge: X11ResizeEdge) -> Self {
        match edge {
            X11ResizeEdge::Top => Self::new(true, false, false, false),
            X11ResizeEdge::Bottom => Self::new(false, true, false, false),
            X11ResizeEdge::Left => Self::new(false, false, true, false),
            X11ResizeEdge::Right => Self::new(false, false, false, true),
            X11ResizeEdge::TopLeft => Self::new(true, false, true, false),
            X11ResizeEdge::BottomLeft => Self::new(false, true, true, false),
            X11ResizeEdge::TopRight => Self::new(true, false, false, true),
            X11ResizeEdge::BottomRight => Self::new(false, true, false, true),
        }
    }

    /// The shell's word for it: 1 top, 2 bottom, 4 left, 8 right. None for no
    /// edge, or for two that face each other.
    pub(super) const fn from_bits(bits: u32) -> Option<Self> {
        let edges = Self::new(bits & 1 != 0, bits & 2 != 0, bits & 4 != 0, bits & 8 != 0);
        if bits == 0 || bits > 0xf || (edges.top && edges.bottom) || (edges.left && edges.right) {
            return None;
        }
        Some(edges)
    }

    const fn new(top: bool, bottom: bool, left: bool, right: bool) -> Self {
        Self {
            top,
            bottom,
            left,
            right,
        }
    }
}

/// Compositor-owned SUPER+pointer grab for a window whose content and native
/// identity are local to the embedded Flutter shell. It publishes the same
/// placement phases as XDG/X11 grabs, without inventing a Wayland surface.
#[cfg(feature = "flutter")]
pub(super) struct LocalFlutterWindowGrab {
    start_data: GrabStartData<RuntimeState>,
    window_id: u64,
    initial_geometry: WindowGeometry,
    last_geometry: WindowGeometry,
    change: WindowPlacementChange,
    resize_edges: Option<ResizeEdges>,
}

#[cfg(feature = "flutter")]
impl LocalFlutterWindowGrab {
    pub(super) fn new_move(
        start_data: GrabStartData<RuntimeState>,
        window_id: u64,
        geometry: WindowGeometry,
    ) -> Self {
        Self {
            start_data,
            window_id,
            initial_geometry: geometry,
            last_geometry: geometry,
            change: WindowPlacementChange::Move,
            resize_edges: None,
        }
    }

    pub(super) fn new_resize(
        start_data: GrabStartData<RuntimeState>,
        window_id: u64,
        geometry: WindowGeometry,
        resize_edges: ResizeEdges,
    ) -> Self {
        Self {
            start_data,
            window_id,
            initial_geometry: geometry,
            last_geometry: geometry,
            change: WindowPlacementChange::Resize,
            resize_edges: Some(resize_edges),
        }
    }

    fn update_geometry(&mut self, location: Point<f64, Logical>) {
        if !location.x.is_finite()
            || !location.y.is_finite()
            || !self.start_data.location.x.is_finite()
            || !self.start_data.location.y.is_finite()
        {
            return;
        }
        let delta = location - self.start_data.location;
        let Some(edges) = self.resize_edges else {
            self.last_geometry.x = (self.initial_geometry.x + delta.x).round();
            self.last_geometry.y = (self.initial_geometry.y + delta.y).round();
            return;
        };

        let requested_width = if edges.left {
            self.initial_geometry.width - delta.x
        } else if edges.right {
            self.initial_geometry.width + delta.x
        } else {
            self.initial_geometry.width
        };
        let requested_height = if edges.top {
            self.initial_geometry.height - delta.y
        } else if edges.bottom {
            self.initial_geometry.height + delta.y
        } else {
            self.initial_geometry.height
        };
        let width = constrain_local_dimension(requested_width, self.initial_geometry.width);
        let height = constrain_local_dimension(requested_height, self.initial_geometry.height);
        self.last_geometry = WindowGeometry {
            x: if edges.left {
                self.initial_geometry.x + self.initial_geometry.width - width
            } else {
                self.initial_geometry.x
            },
            y: if edges.top {
                self.initial_geometry.y + self.initial_geometry.height - height
            } else {
                self.initial_geometry.y
            },
            width,
            height,
        };
    }
}

#[cfg(feature = "flutter")]
fn constrain_local_dimension(requested: f64, fallback: f64) -> f64 {
    if requested.is_finite() {
        requested
            .round()
            .clamp(64.0, f64::from(MAX_WINDOW_DIMENSION))
    } else {
        fallback
    }
}

#[cfg(feature = "flutter")]
impl PointerGrab<RuntimeState> for LocalFlutterWindowGrab {
    fn motion(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        _focus: Option<(PointerFocus, Point<f64, Logical>)>,
        event: &MotionEvent,
    ) {
        handle.motion(data, None, event);
        if !data
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.is_local_flutter_window(self.window_id))
        {
            handle.unset_grab(self, data, event.serial, event.time, true);
            return;
        }
        self.update_geometry(event.location);
        data.frontend_mut()
            .set_local_flutter_window_global_geometry(self.window_id, self.last_geometry);
        super::wayland_frontend::queue_local_flutter_window_placement(
            data,
            self.window_id,
            WindowPlacementPhase::Update,
            self.change,
        );
    }

    fn button(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        event: &ButtonEvent,
    ) {
        if event.state == ButtonState::Released
            && !handle.current_pressed().contains(&self.start_data.button)
        {
            handle.unset_grab(self, data, event.serial, event.time, true);
        }
    }

    forward_pointer_events!();

    fn start_data(&self) -> &GrabStartData<RuntimeState> {
        &self.start_data
    }

    fn unset(&mut self, data: &mut RuntimeState) {
        if data
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.is_local_flutter_window(self.window_id))
        {
            super::wayland_frontend::queue_local_flutter_window_placement(
                data,
                self.window_id,
                WindowPlacementPhase::End,
                self.change,
            );
        }
        data.scene_sync.mark_dirty();
    }
}

pub(super) struct ResizeSurfaceGrab {
    start_data: GrabStartData<RuntimeState>,
    window: Window,
    edges: ResizeEdges,
    initial_location: Point<i32, Logical>,
    initial_size: Size<i32, Logical>,
    last_location: Point<i32, Logical>,
    last_size: Size<i32, Logical>,
    finished: bool,
    forward_buttons: bool,
}

impl ResizeSurfaceGrab {
    pub(super) fn new(
        start_data: GrabStartData<RuntimeState>,
        window: Window,
        edges: ResizeEdges,
        initial_location: Point<i32, Logical>,
        initial_size: Size<i32, Logical>,
    ) -> Self {
        let initial_size = Size::from((
            initial_size.w.clamp(1, MAX_WINDOW_DIMENSION),
            initial_size.h.clamp(1, MAX_WINDOW_DIMENSION),
        ));
        Self {
            start_data,
            window,
            edges,
            initial_location,
            initial_size,
            last_location: initial_location,
            last_size: initial_size,
            finished: false,
            forward_buttons: true,
        }
    }

    /// Equivalent to [`Self::new`], but consumes the initiating pointer button
    /// as a compositor binding instead of forwarding it to the client.
    #[cfg(feature = "flutter")]
    pub(super) fn new_compositor(
        start_data: GrabStartData<RuntimeState>,
        window: Window,
        edges: ResizeEdges,
        initial_location: Point<i32, Logical>,
        initial_size: Size<i32, Logical>,
    ) -> Self {
        let mut grab = Self::new(start_data, window, edges, initial_location, initial_size);
        grab.forward_buttons = false;
        grab
    }

    fn finish(&mut self, data: &mut RuntimeState) {
        if self.finished {
            return;
        }
        self.finished = true;
        #[cfg(feature = "flutter")]
        if !self.forward_buttons {
            data.frontend_mut()
                .set_compositor_pointer_grab_active(false);
        }
        let constrained = data
            .wayland
            .as_ref()
            .is_none_or(|frontend| !frontend.window_accepts_grab_updates(&self.window));
        if let Some(frontend) = data.wayland.as_ref() {
            frontend.prepare_window_interactive_resize(&self.window, self.last_size, true);
        }
        if constrained || !window_is_mapped(data, &self.window) {
            data.scene_sync.mark_dirty();
            return;
        }
        let target = Rectangle::new(self.last_location, self.last_size);
        data.frontend_mut()
            .set_window_geometry_target(&self.window, target);
        #[cfg(feature = "flutter")]
        super::wayland_frontend::queue_window_placement(
            data,
            &self.window,
            target,
            WindowPlacementPhase::End,
            WindowPlacementChange::Resize,
        );
        data.scene_sync.mark_dirty();
    }
}

impl PointerGrab<RuntimeState> for ResizeSurfaceGrab {
    fn motion(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        _focus: Option<(PointerFocus, Point<f64, Logical>)>,
        event: &MotionEvent,
    ) {
        handle.motion(data, None, event);
        if !window_accepts_grab_updates(data, &self.window)
            || data.wayland.as_ref().is_none_or(|frontend| {
                !frontend.window_accepts_interactive_resize_updates(&self.window)
            })
        {
            handle.unset_grab(self, data, event.serial, event.time, true);
            return;
        }
        let delta = event.location - self.start_data.location;
        let mut requested_width = self.initial_size.w;
        let mut requested_height = self.initial_size.h;
        if self.edges.left {
            requested_width = requested_resize_dimension(self.initial_size.w, delta.x, false);
        } else if self.edges.right {
            requested_width = requested_resize_dimension(self.initial_size.w, delta.x, true);
        }
        if self.edges.top {
            requested_height = requested_resize_dimension(self.initial_size.h, delta.y, false);
        } else if self.edges.bottom {
            requested_height = requested_resize_dimension(self.initial_size.h, delta.y, true);
        }

        let (mut minimum, maximum) = data
            .wayland
            .as_ref()
            .map(|frontend| frontend.window_size_constraints(&self.window))
            .unwrap_or_else(|| (Size::from((1, 1)), Size::from((0, 0))));
        if !self.forward_buttons {
            // An app that names no smallest size still keeps enough of its
            // window to take hold of again.
            minimum = Size::from((
                minimum.w.max(SMALLEST_HELD.0.min(self.initial_size.w)),
                minimum.h.max(SMALLEST_HELD.1.min(self.initial_size.h)),
            ));
        }
        self.last_size = Size::from((
            constrain_dimension(requested_width, minimum.w, maximum.w),
            constrain_dimension(requested_height, minimum.h, maximum.h),
        ));
        self.last_location = Point::from((
            if self.edges.left {
                anchored_resize_origin(
                    self.initial_location.x,
                    self.initial_size.w,
                    self.last_size.w,
                )
            } else {
                self.initial_location.x
            },
            if self.edges.top {
                anchored_resize_origin(
                    self.initial_location.y,
                    self.initial_size.h,
                    self.last_size.h,
                )
            } else {
                self.initial_location.y
            },
        ));

        data.frontend()
            .prepare_window_interactive_resize(&self.window, self.last_size, false);
        let target = Rectangle::new(self.last_location, self.last_size);
        data.frontend_mut()
            .set_window_geometry_target(&self.window, target);
        #[cfg(feature = "flutter")]
        super::wayland_frontend::queue_window_placement(
            data,
            &self.window,
            target,
            WindowPlacementPhase::Update,
            WindowPlacementChange::Resize,
        );
        // Client commits publish new texture/size metadata.  Until then the
        // placement event lets Flutter scale the last buffer without a second
        // full-scene walk for this pointer sample.
    }

    fn button(
        &mut self,
        data: &mut RuntimeState,
        handle: &mut PointerInnerHandle<'_, RuntimeState>,
        event: &ButtonEvent,
    ) {
        if self.forward_buttons {
            handle.button(data, event);
        }
        if event.state == ButtonState::Released
            && !handle.current_pressed().contains(&self.start_data.button)
        {
            handle.unset_grab(self, data, event.serial, event.time, true);
        }
    }

    forward_pointer_events!();

    fn start_data(&self) -> &GrabStartData<RuntimeState> {
        &self.start_data
    }

    fn unset(&mut self, data: &mut RuntimeState) {
        self.finish(data);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn translated_move_location_preserves_pointer_offset_and_rejects_non_finite_input() {
        let initial = Point::<i32, Logical>::from((100, 200));
        let start = Point::<f64, Logical>::from((320.25, 180.75));
        assert_eq!(
            translated_move_location(initial, start, Point::from((400.75, 151.25))),
            Some(Point::from((181, 171)))
        );
        assert_eq!(
            translated_move_location(initial, start, Point::from((f64::NAN, 151.25))),
            None
        );
    }
}
