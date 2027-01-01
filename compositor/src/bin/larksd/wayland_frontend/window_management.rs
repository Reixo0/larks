use smithay::desktop::Window;
use smithay::output::Output;
use smithay::reexports::wayland_server::Resource;
use smithay::reexports::wayland_server::protocol::wl_output;
use smithay::reexports::wayland_server::protocol::wl_surface::WlSurface;
use smithay::utils::{Logical, Rectangle, Size};
#[cfg(feature = "flutter")]
use smithay::utils::{Point, SERIAL_COUNTER};
#[cfg(feature = "flutter")]
use smithay::wayland::seat::WaylandFocus;
use tracing::{info, warn};

#[cfg(feature = "flutter")]
use super::super::PendingWindowEvent;
use super::super::RuntimeState;
use super::super::window_grab::constrain_dimension;
#[cfg(feature = "flutter")]
use super::super::native_shortcut::Direction;
#[cfg(feature = "flutter")]
use super::super::window_placement_store::RestoredWindowPlacement;
#[cfg(feature = "flutter")]
use super::super::wire::{
    SnapSide, SnapZone, WindowAction, WindowArrangement, WindowCommand, WindowGeometry,
    WindowPlacementChange, WindowPlacementPhase,
};
use super::WindowGeometryAuthority;
#[cfg(feature = "flutter")]
use super::clamp_window_geometry;
#[cfg(feature = "flutter")]
use super::focus::clear_keyboard_focus;
use super::focus::request_keyboard_focus;
use super::managed_window::{ClientStateRequestKind, ClientWindowState, ManagedWindow};
#[cfg(feature = "flutter")]
use super::window_presentation::{
    ShellFixedMaximizeTransition, ShellFullscreenExit, ShellWindowPresentation,
};
#[cfg(feature = "flutter")]
use super::{WaylandFrontend, WindowId};

fn bound_geometry_size(mut geometry: Rectangle<i32, Logical>) -> Rectangle<i32, Logical> {
    geometry.size = Size::from((
        constrain_dimension(geometry.size.w, 1, 0),
        constrain_dimension(geometry.size.h, 1, 0),
    ));
    geometry
}

#[cfg(feature = "flutter")]
fn configured_window_size(
    requested: Size<i32, Logical>,
    minimum: Size<i32, Logical>,
    maximum: Size<i32, Logical>,
    compositor_owned: bool,
) -> Size<i32, Logical> {
    if compositor_owned {
        requested
    } else {
        Size::from((
            constrain_dimension(requested.w, minimum.w, maximum.w),
            constrain_dimension(requested.h, minimum.h, maximum.h),
        ))
    }
}

// Must match DesktopMetrics.frameBorder in the embedded shell.
pub(super) const SHELL_FRAME_BORDER: i32 = 1;

/// The height of the title bar the shell draws above a window on a desk. Must
/// match DesktopMetrics.titleBarHeight in the embedded shell.
pub(super) const SHELL_TITLE_BAR: i32 = 40;

/// What the shell draws around a window.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum ShellFrame {
    None,
    /// A border, around apps that bring their own title bar.
    Border,
    /// The border with a title bar on top.
    TitleBar,
}

impl ShellFrame {
    /// The room it takes on the left and right, on top, and at the bottom.
    pub(super) const fn insets(self) -> (i32, i32, i32) {
        match self {
            Self::None => (0, 0, 0),
            Self::Border => (SHELL_FRAME_BORDER, SHELL_FRAME_BORDER, SHELL_FRAME_BORDER),
            Self::TitleBar => (SHELL_FRAME_BORDER, SHELL_TITLE_BAR, SHELL_FRAME_BORDER),
        }
    }

    /// Without the title bar, for a window on the phone or in full screen.
    pub(super) const fn without_title_bar(self) -> Self {
        match self {
            Self::TitleBar => Self::Border,
            frame => frame,
        }
    }
}

pub(super) fn shell_draws_server_frame(window: &Window) -> ShellFrame {
    ManagedWindow::new(window).map_or(ShellFrame::None, |window| {
        let facts = window.facts();
        match (facts.server_side_decorated, facts.title_bar) {
            (false, _) => ShellFrame::None,
            (true, false) => ShellFrame::Border,
            (true, true) => ShellFrame::TitleBar,
        }
    })
}

pub(super) fn shell_content_geometry(
    frame: Rectangle<i32, Logical>,
    shell: ShellFrame,
) -> Rectangle<i32, Logical> {
    let (side, top, bottom) = shell.insets();
    inset_geometry(frame, side, top, bottom)
}

fn inset_geometry(
    mut frame: Rectangle<i32, Logical>,
    side: i32,
    top: i32,
    bottom: i32,
) -> Rectangle<i32, Logical> {
    if frame.size.w > side * 2 && frame.size.h > top + bottom {
        frame.loc.x += side;
        frame.loc.y += top;
        frame.size.w -= side * 2;
        frame.size.h -= top + bottom;
    }
    frame
}

pub(super) fn maximized_shell_content_geometry(
    frame: Rectangle<i32, Logical>,
    shell: ShellFrame,
) -> Rectangle<i32, Logical> {
    match shell {
        // The border goes, the title bar with its buttons stays.
        ShellFrame::TitleBar => inset_geometry(frame, 0, SHELL_TITLE_BAR, 0),
        ShellFrame::None | ShellFrame::Border => frame,
    }
}

/// Drop client-protocol fullscreen/maximize state before a shell-owned
/// configure or SUPER pointer interaction.
///
/// Larks's Flutter fullscreen is deliberately independent from XDG/EWMH
/// state. Keeping those states coupled makes a game's focus-loss request undo
/// SUPER+F and causes normal shell resize commands to be rejected.
#[cfg(feature = "flutter")]
pub(super) fn clear_client_geometry_constraints(window: &Window) -> bool {
    ManagedWindow::new(window).is_some_and(|window| window.clear_geometry_constraints())
}

/// Applies shell-owned geometry through the one managed-window adapter.
///
/// Policy callers never branch on XDG versus Xwayland. The only backend
/// distinction is the terminal protocol handshake: XDG needs a configure
/// serial, while `set_window_geometry_target` emits the X11 configure.
#[cfg(feature = "flutter")]
fn configure_shell_owned_geometry(
    state: &mut RuntimeState,
    window: &Window,
    target: Rectangle<i32, Logical>,
    authority: WindowGeometryAuthority,
) {
    let maximized = state.frontend().shell_maximized_on_desk(window);
    clear_client_geometry_constraints(window);
    if let Some(window) = ManagedWindow::new(window) {
        window.tell_maximized(maximized);
        window.prepare_shell_geometry(target);
    }
    state
        .frontend_mut()
        .set_window_geometry_target_with_authority(window, target, authority);
}

#[cfg(feature = "flutter")]
fn shell_maximized_geometry(
    frontend: &WaylandFrontend,
    window: &Window,
    from: Rectangle<i32, Logical>,
) -> Option<Rectangle<i32, Logical>> {
    let output = frontend.output_for_geometry(from)?.output.clone();
    let output_geometry = frontend.space.output_geometry(&output)?;
    Some(maximized_shell_content_geometry(
        frontend.maximize_work_area(Some(&output), output_geometry),
        frontend.shell_frame_in_place(window),
    ))
}

#[cfg(feature = "flutter")]
fn preserves_client_fullscreen_geometry(
    client_fullscreen: bool,
    current_target: Rectangle<i32, Logical>,
    requested_target: Rectangle<i32, Logical>,
) -> bool {
    client_fullscreen && current_target == requested_target
}

#[cfg(feature = "flutter")]
fn authoritative_geometry_rejects_configure(
    geometry_owned: bool,
    current_target: Rectangle<i32, Logical>,
    requested_target: Rectangle<i32, Logical>,
) -> bool {
    geometry_owned && current_target != requested_target
}

#[cfg(feature = "flutter")]
fn transfer_restore_geometry(
    mut restore: Rectangle<i32, Logical>,
    source_output: Rectangle<i32, Logical>,
    destination_output: Rectangle<i32, Logical>,
    destination_bounds: Rectangle<i32, Logical>,
) -> Rectangle<i32, Logical> {
    let translated_coordinate = |coordinate: i32, source: i32, destination: i32| {
        (i64::from(coordinate) - i64::from(source) + i64::from(destination))
            .clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32
    };
    restore.loc = Point::from((
        translated_coordinate(restore.loc.x, source_output.loc.x, destination_output.loc.x),
        translated_coordinate(restore.loc.y, source_output.loc.y, destination_output.loc.y),
    ));
    clamp_window_geometry(restore, destination_bounds)
}

/// Activates one managed client window through the single native focus path.
///
/// The Flutter scene owns Larks's visible z-order while Smithay and Xwayland
/// retain independent focus/stacking state. Keeping all three updates in one
/// transaction prevents a client from becoming keyboard-active underneath a
/// different visible window.
pub(super) fn activate_window(
    state: &mut RuntimeState,
    window: &Window,
    serial: smithay::utils::Serial,
) -> bool {
    #[cfg(feature = "flutter")]
    {
        let Some((window_id, minimized)) = state.wayland.as_ref().and_then(|frontend| {
            let root = frontend.window_root_surface(window)?;
            Some((
                frontend.surface_id(&root)?,
                frontend.surface_is_minimized(&root.id()),
            ))
        }) else {
            return false;
        };
        if minimized {
            state.frontend_mut().restore_window_workspace(window_id);
        } else if !state.frontend().window_is_on_active_workspace(window_id) {
            return false;
        }
    }
    let (keyboard, keyboard_focus) = {
        let frontend = state.frontend();
        let keyboard = frontend.seat.get_keyboard().expect("seat has no keyboard");
        let Some(keyboard_focus) = frontend.keyboard_focus_for_window(window) else {
            return false;
        };
        (keyboard, keyboard_focus)
    };

    #[cfg(feature = "flutter")]
    let window_id = state.wayland.as_ref().and_then(|frontend| {
        frontend
            .window_root_surface(window)
            .and_then(|surface| frontend.surface_id(&surface))
    });

    #[cfg(feature = "flutter")]
    let resumed;
    {
        let frontend = state.frontend_mut();
        #[cfg(feature = "flutter")]
        {
            resumed = frontend
                .window_root_surface(window)
                .is_some_and(|surface| frontend.set_surface_minimized(surface.id(), false));
            if resumed && let Some(managed) = ManagedWindow::new(window) {
                managed.prepare_minimized(false, frontend.window_covered(window));
            }
        }
        #[cfg(not(feature = "flutter"))]
        let resumed = false;

        frontend.raise_window(window, true);
        for candidate in frontend.space.elements() {
            let changed = candidate.set_activated(candidate == window);
            if let Some(managed) = ManagedWindow::new(candidate) {
                managed.prepare_activation(changed || (candidate == window && resumed));
            }
        }
    }

    request_keyboard_focus(state, &keyboard, Some(keyboard_focus), serial);
    #[cfg(feature = "flutter")]
    if let Some(window_id) = window_id {
        state.frontend_mut().record_workspace_focus(window_id);
        state
            .window_events
            .pending
            .push_activation(window_id, resumed);
    }
    state.scene_sync.mark_dirty();
    true
}

/// Brings `app_id`'s window forward for the client with process `asker`,
/// which must hold the keyboard focus itself: an app the person is using may
/// pass them on to another, and one behind may not take the screen. The calls
/// app's ringer is the exception: a call that comes in shows whatever is open.
#[cfg(feature = "flutter")]
pub(crate) fn hand_over_focus(state: &mut RuntimeState, app_id: &str, asker: i32) -> bool {
    if !state.client_activation_permitted() {
        return false;
    }
    let window = {
        let Some(frontend) = state.wayland.as_ref() else {
            return false;
        };
        let focused = frontend
            .seat
            .get_keyboard()
            .and_then(|keyboard| keyboard.current_focus())
            .and_then(|focus| focus.wl_surface().map(|surface| surface.into_owned()))
            .and_then(|surface| surface.client())
            .and_then(|client| client.get_credentials(&frontend.display_handle).ok())
            .map(|credentials| credentials.pid);
        let rings = app_id == frontend.settings.calls_app() && is_calls_ringer(asker);
        if focused != Some(asker) && !rings {
            tracing::debug!(
                app_id,
                asker,
                "refused a focus hand-over from an app not in front"
            );
            return false;
        }
        frontend.newest_window_of(app_id)
    };
    window.is_some_and(|window| activate_window(state, &window, SERIAL_COUNTER.next_serial()))
}

/// Whether process `pid` runs the calls app's ringer.
#[cfg(feature = "flutter")]
fn is_calls_ringer(pid: i32) -> bool {
    std::fs::read_link(format!("/proc/{pid}/exe")).is_ok_and(|exe| names_calls_ringer(&exe))
}

/// The kernel adds " (deleted)" once an update replaced the running file.
#[cfg(feature = "flutter")]
fn names_calls_ringer(exe: &std::path::Path) -> bool {
    exe.file_name()
        .and_then(|name| name.to_str())
        .is_some_and(|name| name.trim_end_matches(" (deleted)") == "calls-ringer")
}

/// Gives focus to the topmost remaining managed client window.
///
/// Window destruction removes the current keyboard target independently from
/// Flutter's visible stack. Re-enter the ordinary activation path so the
/// replacement receives protocol keyboard focus as well as shell activation.
#[cfg(feature = "flutter")]
pub(super) fn activate_topmost_window(state: &mut RuntimeState) -> bool {
    let next = {
        let frontend = state.frontend();
        frontend
            .space
            .elements()
            .rfind(|candidate| {
                ManagedWindow::new(candidate)
                    .is_some_and(|managed| !managed.facts().override_redirect)
                    && frontend.window_root_surface(candidate).is_some_and(|root| {
                        root.is_alive()
                            && !frontend.window_in_background(candidate)
                            && frontend
                                .surface_id(&root)
                                .is_some_and(|id| frontend.window_is_on_active_workspace(id))
                    })
            })
            .cloned()
    };
    next.is_some_and(|window| activate_window(state, &window, SERIAL_COUNTER.next_serial()))
}

/// Gives focus to a usable window when a workspace has no remembered target.
///
/// Native windows retain a compositor-owned stacking order, so try them from
/// topmost to bottommost. Local Flutter windows do not currently have an
/// equivalent native stack; they remain a last-resort target for workspaces
/// that contain no activatable client window.
#[cfg(feature = "flutter")]
fn activate_workspace_fallback(
    state: &mut RuntimeState,
    monitor_id: i64,
    workspace_id: u8,
) -> bool {
    let Some(output_id) = u64::try_from(monitor_id).ok() else {
        return false;
    };
    let (client_windows, local_window_ids) = {
        let frontend = state.frontend();
        let belongs_to_workspace = |window_id| {
            frontend
                .workspace_location(window_id)
                .is_some_and(|location| {
                    location.output.0 == output_id && location.workspace == workspace_id
                })
        };
        let client_windows = frontend
            .space
            .elements()
            .rev()
            .filter(|candidate| {
                ManagedWindow::new(candidate)
                    .is_some_and(|managed| !managed.facts().override_redirect)
                    && frontend.window_root_surface(candidate).is_some_and(|root| {
                        root.is_alive()
                            && !frontend.surface_is_minimized(&root.id())
                            && frontend
                                .surface_id(&root)
                                .is_some_and(&belongs_to_workspace)
                    })
            })
            .cloned()
            .collect::<Vec<_>>();
        let local_window_ids = frontend
            .local_windows
            .iter()
            .filter(|window| {
                !frontend.window_is_minimized(window.id) && belongs_to_workspace(window.id)
            })
            .map(|window| window.id)
            .collect::<Vec<_>>();
        (client_windows, local_window_ids)
    };

    for window in client_windows {
        if activate_window(state, &window, SERIAL_COUNTER.next_serial()) {
            return true;
        }
    }
    local_window_ids
        .into_iter()
        .any(|window_id| activate_local_flutter_window(state, window_id))
}

#[cfg(feature = "flutter")]
fn apply_window_command(state: &mut RuntimeState, command: WindowCommand) {
    match command {
        WindowCommand::Minimize { window_id } => {
            minimize_toplevel_by_id(state, window_id);
        }
        WindowCommand::CreateLocal {
            app_id,
            title,
            geometry,
        } => create_local_window(state, app_id, title, geometry),
        WindowCommand::SwitchWorkspace {
            monitor_id,
            workspace_id,
        } => {
            switch_monitor_workspace(state, monitor_id, workspace_id);
        }
        WindowCommand::MoveToWorkspace {
            window_id,
            monitor_id,
            workspace_id,
            follow,
        } => {
            move_window_to_workspace(state, window_id, monitor_id, workspace_id, follow);
        }
        WindowCommand::MoveToOutput {
            window_id,
            monitor_id,
        } => {
            move_window_between_phone_and_desk(state, window_id, monitor_id, true);
        }
        WindowCommand::HoldPet { pet_id, hold } => {
            if let Some(frontend) = state.wayland.as_mut()
                && frontend.hold_pet(pet_id, hold)
            {
                state.scene_sync.mark_window_dirty(pet_id);
            }
        }
        WindowCommand::CarryPet {
            pet_id,
            velocity_x,
            velocity_y,
        } => {
            if let Some(frontend) = state.wayland.as_mut() {
                frontend.carry_pet(pet_id, Point::from((velocity_x, velocity_y)));
            }
        }
        command => apply_targeted_window_command(state, command),
    }
}

#[cfg(feature = "flutter")]
fn create_local_window(
    state: &mut RuntimeState,
    app_id: String,
    title: String,
    geometry: WindowGeometry,
) {
    let created = state
        .frontend_mut()
        .create_local_flutter_window(app_id, title, geometry);
    match created {
        Ok(window_id) => {
            activate_local_flutter_window(state, window_id);
        }
        Err(error) => warn!(?error, "could not create local Flutter window"),
    }
}

#[cfg(feature = "flutter")]
fn apply_targeted_window_command(state: &mut RuntimeState, command: WindowCommand) {
    let window_id = command
        .window_id()
        .expect("non-global window command is missing its target");
    let is_local = state
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.is_local_flutter_window(window_id));
    if is_local {
        apply_local_window_command(state, window_id, command);
        return;
    }

    let window = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.window_for_id(window_id));
    let Some(window) = window else {
        warn!(window_id, ?command, "ignored command for stale window");
        return;
    };
    let root_surface = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.window_root_surface(&window));
    let Some(root_surface) = root_surface else {
        warn!(
            window_id,
            "ignored command for a window without a root surface"
        );
        return;
    };
    apply_client_window_command(state, window_id, &window, &root_surface, command);
}

#[cfg(feature = "flutter")]
fn apply_local_window_command(state: &mut RuntimeState, window_id: u64, command: WindowCommand) {
    match command {
        WindowCommand::Close { .. } => {
            let removed = state.frontend_mut().remove_local_flutter_window(window_id);
            if removed {
                state.scene_sync.mark_dirty();
            }
        }
        WindowCommand::Focus { .. } => {
            activate_local_flutter_window(state, window_id);
        }
        // In-bundle Flutter windows live in the shell's own isolate, which
        // routes Back to them itself.
        WindowCommand::NavigateBack { .. }
        | WindowCommand::BeginMove { .. }
        | WindowCommand::BeginResize { .. } => {}
        WindowCommand::ToggleMaximize { .. } => {
            queue_local_window_action(state, window_id, WindowAction::ToggleMaximize);
        }
        WindowCommand::Arrange { arrangement, .. } => {
            if arrangement == WindowArrangement::Fullscreen {
                queue_local_window_action(state, window_id, WindowAction::ToggleFullscreen);
            }
        }
        WindowCommand::Configure { geometry, .. } => {
            let changed = state
                .frontend_mut()
                .configure_local_flutter_window(window_id, geometry);
            if changed {
                state.scene_sync.mark_dirty();
            }
        }
        WindowCommand::Minimize { .. }
        | WindowCommand::CreateLocal { .. }
        | WindowCommand::SwitchWorkspace { .. }
        | WindowCommand::MoveToWorkspace { .. }
        | WindowCommand::MoveToOutput { .. }
        | WindowCommand::HoldPet { .. }
        | WindowCommand::CarryPet { .. } => unreachable!(),
    }
}

#[cfg(feature = "flutter")]
fn apply_client_window_command(
    state: &mut RuntimeState,
    window_id: u64,
    window: &Window,
    root_surface: &WlSurface,
    command: WindowCommand,
) {
    match command {
        WindowCommand::Close { .. } => {
            close_window(window);
        }
        WindowCommand::BeginMove { .. } => begin_title_bar_move(state, window),
        WindowCommand::BeginResize { edges, .. } => begin_edge_resize(state, window, edges),
        WindowCommand::ToggleMaximize { .. } => {
            activate_window(state, window, SERIAL_COUNTER.next_serial());
            toggle_shell_maximize(state, window);
        }
        WindowCommand::Arrange { arrangement, .. } => {
            activate_window(state, window, SERIAL_COUNTER.next_serial());
            match arrangement {
                WindowArrangement::Half(side) => {
                    snap_window(state, window, side, None);
                }
                WindowArrangement::Fullscreen => {
                    toggle_shell_fullscreen_focused_toplevel(state);
                }
            }
        }
        WindowCommand::Focus { .. } => {
            activate_window(state, window, SERIAL_COUNTER.next_serial());
        }
        WindowCommand::NavigateBack { .. } => {
            super::input::navigate_back(state, window);
        }
        WindowCommand::Configure {
            geometry,
            exact,
            ..
        } => configure_client_window(
            state,
            window_id,
            window,
            root_surface,
            geometry,
            exact,
        ),
        WindowCommand::Minimize { .. }
        | WindowCommand::CreateLocal { .. }
        | WindowCommand::SwitchWorkspace { .. }
        | WindowCommand::MoveToWorkspace { .. }
        | WindowCommand::MoveToOutput { .. }
        | WindowCommand::HoldPet { .. }
        | WindowCommand::CarryPet { .. } => unreachable!(),
    }
}

#[cfg(feature = "flutter")]
fn clamped_scene_coordinate(coordinate: f64) -> i32 {
    coordinate
        .round()
        .clamp(f64::from(i32::MIN), f64::from(i32::MAX)) as i32
}

#[cfg(feature = "flutter")]
fn transfer_shell_restore_between_outputs(
    frontend: &mut WaylandFrontend,
    root_surface: &WlSurface,
    current_target: Rectangle<i32, Logical>,
    requested_target: Rectangle<i32, Logical>,
) -> bool {
    let output_transfer = frontend
        .output_for_geometry(current_target)
        .and_then(|source| {
            frontend
                .output_for_geometry(requested_target)
                .map(|destination| {
                    (
                        source.id,
                        source.logical_geometry,
                        destination.id,
                        destination.logical_geometry,
                        destination.output.clone(),
                    )
                })
        })
        .filter(|(source_id, _, destination_id, _, _)| source_id != destination_id);
    let Some((_, source_geometry, _, destination_geometry, destination_output)) = output_transfer
    else {
        return false;
    };

    let destination_bounds =
        frontend.maximize_work_area(Some(&destination_output), destination_geometry);
    let Some(presentation) = frontend
        .window_record_for_surface_mut(&root_surface.id())
        .and_then(|record| record.shell_presentation.as_mut())
    else {
        return false;
    };
    presentation.map_geometries(|geometry| {
        transfer_restore_geometry(
            geometry,
            source_geometry,
            destination_geometry,
            destination_bounds,
        )
    });
    true
}

#[cfg(feature = "flutter")]
fn configure_client_window(
    state: &mut RuntimeState,
    window_id: u64,
    window: &Window,
    root_surface: &WlSurface,
    geometry: WindowGeometry,
    exact: bool,
) {
    let mobile_window = state
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.mobile_window_geometry(window).is_some());
    if mobile_window {
        state.frontend_mut().configure_mobile_window(window);
        return;
    }

    let frontend = state.frontend();
    let geometry_owned = frontend.window_geometry_authoritative(window);
    let scene_origin = frontend.atlas_origin;
    let Some(managed) = ManagedWindow::new(window) else {
        return;
    };
    let facts = managed.facts();
    if !exact && facts.client_state.resizing {
        warn!(
            window_id,
            "ignored Flutter configure during an active client resize"
        );
        return;
    }
    if facts.override_redirect {
        warn!(
            window_id,
            "ignored Flutter configure for an unmanaged window"
        );
        return;
    }

    let requested_size = Size::<i32, Logical>::from((
        geometry.width.round() as i32,
        geometry.height.round() as i32,
    ));
    // Fullscreen owns the output rectangle. Games commonly make their current
    // maximized resolution both the X11 minimum and maximum; honoring those
    // hints here would leave the native surface maximized while Flutter
    // stretches it fullscreen.
    let size = configured_window_size(
        requested_size,
        facts.minimum_size,
        facts.maximum_size,
        exact || geometry_owned,
    );
    let target_location = Point::<i32, Logical>::from((
        clamped_scene_coordinate(geometry.x + scene_origin.x),
        clamped_scene_coordinate(geometry.y + scene_origin.y),
    ));
    let target = Rectangle::new(target_location, size);
    if !exact
        && authoritative_geometry_rejects_configure(
            geometry_owned,
            frontend.window_geometry_target(window),
            target,
        )
    {
        // Flutter mirrors compositor geometry for rendering and also emits
        // interactive stacking placement. A managed layout remains the sole
        // geometry authority, except while shell fullscreen temporarily
        // overlays its retained tile.
        return;
    }

    let (preserve_client_fullscreen, transferred_shell_restore) = {
        let frontend = state.frontend_mut();
        let current_target = frontend.window_geometry_target(window);
        let preserve_client_fullscreen = !exact
            && preserves_client_fullscreen_geometry(
                facts.client_state.fullscreen,
                current_target,
                target,
            );
        let transferred_shell_restore =
            transfer_shell_restore_between_outputs(frontend, root_surface, current_target, target);
        (preserve_client_fullscreen, transferred_shell_restore)
    };
    if !preserve_client_fullscreen {
        // A different rectangle is a shell-authored move/resize, so the client
        // protocol must stop constraining geometry. An identical fullscreen
        // rectangle is only Flutter echoing the XDG/EWMH transition Rust
        // already granted; clearing it would make browsers require a second
        // click.
        clear_client_geometry_constraints(window);
        // The same goes for a window the shell maximized and echoes.
        managed.tell_maximized(state.frontend().shell_maximized_on_desk(window));
        state
            .frontend_mut()
            .clear_restore_geometry(&root_surface.id());
    }

    managed.prepare_shell_geometry(target);
    let frontend = state.frontend_mut();
    frontend.set_window_geometry_target_policy(window, target, exact);
    if transferred_shell_restore {
        frontend.remember_window_placement(window);
    }
    state.scene_sync.mark_dirty();
}

#[cfg(feature = "flutter")]
pub(in super::super) fn apply_window_commands(
    state: &mut RuntimeState,
    commands: impl IntoIterator<Item = WindowCommand>,
) -> Result<(), std::io::Error> {
    let mut had_commands = false;
    for command in commands {
        had_commands = true;
        apply_window_command(state, command);
    }
    // Shell commands arrive independently of client input and presentation.
    // In particular, a close sent after its preview leaves the screen must
    // reach the client even when no further client or output frame is due.
    if had_commands && let Some(frontend) = state.wayland.as_mut() {
        frontend.display_handle.flush_clients()?;
    }
    Ok(())
}

#[cfg(feature = "flutter")]
pub(super) fn switch_monitor_workspace(
    state: &mut RuntimeState,
    monitor_id: i64,
    workspace_id: u8,
) -> bool {
    let changed = state
        .frontend_mut()
        .switch_workspace(monitor_id, workspace_id);
    if !changed {
        return false;
    }

    let focused = focused_window(state);
    if let Some(window) = focused {
        let remains_visible = state.wayland.as_ref().is_some_and(|frontend| {
            frontend
                .window_root_surface(&window)
                .and_then(|root| frontend.surface_id(&root))
                .is_some_and(|window_id| frontend.window_is_on_active_workspace(window_id))
        });
        if !remains_visible {
            release_window_focus(state, &window);
        }
    }
    if let Some(local) = focused_local_window(state) {
        let remains_visible = state
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.window_is_on_active_workspace(local));
        if !remains_visible {
            state.frontend_mut().clear_local_flutter_focus();
        }
    }
    state.queue_workspace_action(monitor_id, workspace_id);
    let remembered = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.remembered_workspace_focus(monitor_id, workspace_id));
    let restored_focus = remembered.is_some_and(|window_id| {
        if state
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.is_local_flutter_window(window_id))
        {
            activate_local_flutter_window(state, window_id)
        } else if let Some(window) = state
            .wayland
            .as_ref()
            .and_then(|frontend| frontend.window_for_id(window_id))
        {
            activate_window(state, &window, SERIAL_COUNTER.next_serial())
        } else {
            false
        }
    });
    if !restored_focus {
        activate_workspace_fallback(state, monitor_id, workspace_id);
    }
    state.scene_sync.mark_dirty();
    true
}

#[cfg(feature = "flutter")]
pub(super) fn move_window_to_workspace(
    state: &mut RuntimeState,
    window_id: u64,
    monitor_id: Option<i64>,
    workspace_id: u8,
    follow: bool,
) -> bool {
    let requested_output = monitor_id
        .and_then(|monitor_id| u64::try_from(monitor_id).ok())
        .map(larks_core::topology::OutputId);
    restore_minimized_window_for_move(state, window_id);
    let location = {
        let frontend = state.frontend_mut();
        let location = frontend.move_window_to_workspace(window_id, requested_output, workspace_id);
        if location.is_some()
            && let Some(destination) = requested_output
        {
            move_window_geometry_to_output(frontend, window_id, destination);
        }
        location
    };
    let Some(location) = location else {
        return false;
    };
    let monitor_id = match i64::try_from(location.output.0) {
        Ok(monitor_id) => monitor_id,
        Err(_) => return false,
    };
    if follow {
        switch_monitor_workspace(state, monitor_id, workspace_id);
        if state
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.is_local_flutter_window(window_id))
        {
            activate_local_flutter_window(state, window_id);
        } else if let Some(window) = state
            .wayland
            .as_ref()
            .and_then(|frontend| frontend.window_for_id(window_id))
        {
            activate_window(state, &window, SERIAL_COUNTER.next_serial());
        }
    } else {
        if focused_local_window(state) == Some(window_id) {
            state.frontend_mut().clear_local_flutter_focus();
        }
        if let Some(window) = state
            .wayland
            .as_ref()
            .and_then(|frontend| frontend.window_for_id(window_id))
        {
            release_window_focus(state, &window);
        }
    }
    state.scene_sync.mark_dirty();
    true
}

/// Moves a client window between the phone and a desk, then, with
/// `activate`, brings it to the front there.
#[cfg(feature = "flutter")]
fn move_window_between_phone_and_desk(
    state: &mut RuntimeState,
    window_id: u64,
    monitor_id: i64,
    activate: bool,
) {
    let Some(destination) = u64::try_from(monitor_id)
        .ok()
        .map(larks_core::topology::OutputId)
    else {
        return;
    };
    let Some(window) = state.wayland.as_ref().and_then(|frontend| {
        (!frontend.is_local_flutter_window(window_id))
            .then(|| frontend.window_for_id(window_id))
            .flatten()
    }) else {
        return;
    };
    restore_minimized_window_for_move(state, window_id);
    if !state
        .frontend_mut()
        .move_window_between_phone_and_desk(&window, destination)
    {
        return;
    }
    if activate {
        activate_window(state, &window, SERIAL_COUNTER.next_serial());
    }
    state.scene_sync.mark_dirty();
}

/// Ends a desk window's drag beside the phone. Let go of with the pointer on
/// the phone, the window goes there and keeps its desk place from before the
/// drag; let go of with only its body over the phone, it returns to that
/// place. Returns whether the drag ended that way, with the window back at
/// `initial` as far as the desk shell is concerned.
#[cfg(feature = "flutter")]
pub(crate) fn finish_desk_window_drag(
    state: &mut RuntimeState,
    window: &Window,
    initial: Rectangle<i32, Logical>,
    pointer: Point<f64, Logical>,
) -> bool {
    let Some(frontend) = state.wayland.as_mut() else {
        return false;
    };
    let Some(phone) = frontend.phone_beside_desk() else {
        return false;
    };
    if !frontend
        .output_for_geometry(initial)
        .is_some_and(|output| frontend.output_is_desk(output))
    {
        return false;
    }
    let dropped_on_phone = frontend.point_on_phone(pointer);
    if !dropped_on_phone && !frontend.window_on_phone(window) {
        return false;
    }
    frontend.set_window_geometry_target(window, initial);
    if dropped_on_phone && frontend.move_window_between_phone_and_desk(window, phone) {
        activate_window(state, window, SERIAL_COUNTER.next_serial());
    }
    state.scene_sync.mark_dirty();
    true
}

/// Restores a minimized window into the workspace model before it moves.
///
/// Activation is not the only way back from minimization: the overview can
/// place a minimized window directly on another workspace. Protocol clients
/// are resumed exactly as activation resumes them, so the window never
/// arrives suspended (XDG) or hidden (X11) on its new workspace.
#[cfg(feature = "flutter")]
fn restore_minimized_window_for_move(state: &mut RuntimeState, window_id: u64) {
    let frontend = state.frontend_mut();
    if !frontend.window_is_minimized(window_id) {
        return;
    }
    let client_window = (!frontend.is_local_flutter_window(window_id))
        .then(|| frontend.window_for_id(window_id))
        .flatten()
        .and_then(|window| {
            let root = frontend.window_root_surface(&window)?;
            Some((window, root))
        });
    let Some((window, root)) = client_window else {
        frontend.set_local_flutter_window_minimized(window_id, false);
        return;
    };
    if !frontend.set_surface_minimized(root.id(), false) {
        return;
    }
    if let Some(managed) = ManagedWindow::new(&window) {
        managed.prepare_minimized(false, frontend.window_covered(&window));
    }
    state
        .window_events
        .pending
        .push(PendingWindowEvent::Action(window_id, WindowAction::Restore));
}

/// Shows the calls app's window over the phone's lock screen while one of
/// its calls stands: restored, running, and the screen woken when it first
/// shows there.
#[cfg(feature = "flutter")]
pub(crate) fn synchronize_over_lock_window(state: &mut RuntimeState) {
    let app_id = state.over_lock_app();
    let Some(frontend) = state.wayland.as_mut() else {
        return;
    };
    let Some(window) = frontend.set_over_lock_app(app_id.as_deref()) else {
        return;
    };
    if let Some(window_id) = frontend
        .window_root_surface(&window)
        .and_then(|root| frontend.surface_id(&root))
    {
        restore_minimized_window_for_move(state, window_id);
    }
    state.note_user_activity();
    state.scene_sync.mark_dirty();
}

#[cfg(feature = "flutter")]
fn move_window_geometry_to_output(
    frontend: &mut super::WaylandFrontend,
    window_id: u64,
    destination: larks_core::topology::OutputId,
) {
    let Some(destination_geometry) = frontend
        .outputs
        .iter()
        .find(|output| output.id == destination)
        .map(|output| output.logical_geometry)
    else {
        return;
    };
    if frontend.is_local_flutter_window(window_id) {
        let Some(current) = frontend.local_flutter_window_geometry(window_id) else {
            return;
        };
        let current_rect = Rectangle::<i32, Logical>::new(
            Point::from((current.x.round() as i32, current.y.round() as i32)),
            Size::from((current.width.round() as i32, current.height.round() as i32)),
        );
        let Some(source_geometry) = frontend
            .output_for_geometry(current_rect)
            .map(|output| output.logical_geometry)
        else {
            return;
        };
        let target = transfer_restore_geometry(
            current_rect,
            source_geometry,
            destination_geometry,
            destination_geometry,
        );
        frontend.set_local_flutter_window_global_geometry(
            window_id,
            WindowGeometry {
                x: f64::from(target.loc.x),
                y: f64::from(target.loc.y),
                width: f64::from(target.size.w),
                height: f64::from(target.size.h),
            },
        );
        return;
    }
    let Some(window) = frontend.window_for_id(window_id) else {
        return;
    };
    let current = frontend.window_geometry_target(&window);
    let Some(source_geometry) = frontend
        .output_for_geometry(current)
        .map(|output| output.logical_geometry)
    else {
        return;
    };
    let target = transfer_restore_geometry(
        current,
        source_geometry,
        destination_geometry,
        destination_geometry,
    );
    frontend.set_window_geometry_target(&window, target);
}

#[cfg(feature = "flutter")]
pub(super) fn activate_local_flutter_window(state: &mut RuntimeState, window_id: u64) -> bool {
    let frontend = state.frontend_mut();
    if frontend.window_is_minimized(window_id) {
        frontend.set_local_flutter_window_minimized(window_id, false);
    } else if !frontend.window_is_on_active_workspace(window_id) {
        return false;
    }
    if !frontend.focus_local_flutter_window(window_id) {
        return false;
    }
    frontend.record_workspace_focus(window_id);
    let keyboard = state
        .frontend()
        .seat
        .get_keyboard()
        .expect("seat has no keyboard");
    deactivate_client_windows(state.frontend_mut());
    clear_keyboard_focus(state, &keyboard, SERIAL_COUNTER.next_serial());
    state
        .window_events
        .pending
        .push(PendingWindowEvent::Activated(window_id));
    state.scene_sync.mark_dirty();
    true
}

#[cfg(feature = "flutter")]
fn deactivate_client_windows(frontend: &mut super::WaylandFrontend) {
    for candidate in frontend.space.elements() {
        let changed = candidate.set_activated(false);
        if let Some(managed) = ManagedWindow::new(candidate) {
            managed.prepare_activation(changed);
        }
    }
}

#[cfg(feature = "flutter")]
pub(in super::super) fn queue_local_flutter_window_placement(
    state: &mut RuntimeState,
    window_id: u64,
    phase: WindowPlacementPhase,
    change: WindowPlacementChange,
) {
    let placement = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.local_flutter_window_placement(window_id, phase, change));
    if let Some(placement) = placement {
        state
            .window_events
            .pending
            .push(PendingWindowEvent::Placement(placement));
    }
}

#[cfg(feature = "flutter")]
pub(in super::super) fn queue_window_placement(
    state: &mut RuntimeState,
    window: &Window,
    geometry: Rectangle<i32, Logical>,
    phase: WindowPlacementPhase,
    change: WindowPlacementChange,
) {
    queue_window_placement_for_monitor(state, window, geometry, geometry, phase, change);
}

#[cfg(feature = "flutter")]
pub(super) fn queue_window_placement_for_monitor(
    state: &mut RuntimeState,
    window: &Window,
    geometry: Rectangle<i32, Logical>,
    monitor_geometry: Rectangle<i32, Logical>,
    phase: WindowPlacementPhase,
    change: WindowPlacementChange,
) {
    queue_window_placement_for_monitor_with_persistence(
        state,
        window,
        geometry,
        monitor_geometry,
        phase,
        change,
        true,
    );
}

#[cfg(feature = "flutter")]
pub(super) fn queue_client_window_placement_for_monitor(
    state: &mut RuntimeState,
    window: &Window,
    geometry: Rectangle<i32, Logical>,
    monitor_geometry: Rectangle<i32, Logical>,
    phase: WindowPlacementPhase,
    change: WindowPlacementChange,
) {
    queue_window_placement_for_monitor_with_persistence(
        state,
        window,
        geometry,
        monitor_geometry,
        phase,
        change,
        false,
    );
}

#[cfg(feature = "flutter")]
fn queue_window_placement_for_monitor_with_persistence(
    state: &mut RuntimeState,
    window: &Window,
    geometry: Rectangle<i32, Logical>,
    monitor_geometry: Rectangle<i32, Logical>,
    phase: WindowPlacementPhase,
    change: WindowPlacementChange,
    persist: bool,
) {
    // A tab pulled out of a browser is moved before its window has a size.
    // The shell knows nothing of such a window yet, and takes no empty ones.
    if geometry.size.w < 1 || geometry.size.h < 1 {
        return;
    }
    let placement = {
        let frontend = state.frontend();
        let Some(placement) =
            frontend.window_placement(window, geometry, monitor_geometry, phase, change)
        else {
            return;
        };
        placement
    };
    if persist && phase == WindowPlacementPhase::End {
        state
            .frontend_mut()
            .remember_window_geometry(window, geometry);
    }
    state
        .window_events
        .pending
        .push(PendingWindowEvent::Placement(placement));
}

#[cfg(feature = "flutter")]
pub(super) fn queue_restored_window_state(
    state: &mut RuntimeState,
    window: &Window,
    restored: RestoredWindowPlacement,
    target: Rectangle<i32, Logical>,
) {
    // Rust retains the normal restore rectangle. Flutter mirrors the applied
    // target; publishing the restore rectangle here would shrink a maximized
    // or fullscreen window after its authoritative snapshot arrives.
    queue_client_window_placement_for_monitor(
        state,
        window,
        target,
        target,
        WindowPlacementPhase::End,
        WindowPlacementChange::Resize,
    );
    if restored.state.maximized {
        queue_window_action_for_window(state, window, WindowAction::Maximize);
    }
    if restored.state.fullscreen {
        queue_window_action_for_window(state, window, WindowAction::Fullscreen);
    }
}

#[cfg(feature = "flutter")]
pub(crate) fn queue_window_action_for_window(
    state: &mut RuntimeState,
    window: &Window,
    action: WindowAction,
) {
    let window_id = state.wayland.as_ref().and_then(|frontend| {
        frontend
            .window_root_surface(window)
            .and_then(|surface| frontend.surface_id(&surface))
    });
    if let Some(window_id) = window_id {
        state
            .window_events
            .pending
            .push(PendingWindowEvent::Action(window_id, action));
    }
}

#[cfg(feature = "flutter")]
fn focused_window(state: &RuntimeState) -> Option<Window> {
    let frontend = state.wayland.as_ref()?;
    let focused = frontend.seat.get_keyboard()?.current_focus()?;
    let surface = focused.wl_surface()?;
    let root = frontend.owning_toplevel_surface(&surface)?;
    frontend.window_for_root_surface(&root)
}

/// The user pressed on `output`. The shell sees no press inside an app: one
/// that moves the user to a desk whose app already has the focus is told as
/// its activation, so pop-ups come up where the user is.
#[cfg(feature = "flutter")]
pub(super) fn note_press(state: &mut RuntimeState, output: Option<larks_core::topology::OutputId>) {
    if !state.frontend_mut().note_press_output(output) {
        return;
    }
    let Some(window) = focused_window(state) else {
        return;
    };
    let frontend = state.frontend();
    let there = frontend
        .output_for_geometry(frontend.window_geometry_target(&window))
        .map(|entry| entry.id);
    if there != output || !frontend.window_on_desk(&window) {
        return;
    }
    let window_id = frontend
        .window_root_surface(&window)
        .and_then(|root| frontend.surface_id(&root));
    if let Some(window_id) = window_id {
        state
            .window_events
            .pending
            .push(PendingWindowEvent::Activated(window_id));
    }
}

#[cfg(feature = "flutter")]
pub(super) fn resize_focused_toplevel(
    state: &mut RuntimeState,
    action: super::super::keyboard_resize::KeyboardResize,
) -> bool {
    let Some(frontend) = state.wayland.as_ref() else {
        return false;
    };
    // Do not compete with an interactive grab or resize mobile full-output windows.
    if (frontend.mobile_shell && !frontend.phone_with_desk())
        || frontend.compositor_pointer_grab_active
        || frontend
            .seat
            .get_pointer()
            .is_some_and(|pointer| pointer.is_grabbed())
        || frontend
            .seat
            .get_touch()
            .is_some_and(|touch| touch.is_grabbed())
    {
        return false;
    }
    if let Some(window_id) = focused_local_window(state) {
        return resize_local_toplevel(state, window_id, action);
    }
    let Some(window) = focused_window(state) else {
        return false;
    };
    let Some(managed) = ManagedWindow::new(&window) else {
        return false;
    };
    if frontend.window_on_phone(&window) {
        return false;
    }
    let facts = managed.facts();
    let presentation = frontend.managed_window_presentation(&window);
    if facts.override_redirect
        || facts.client_state.resizing
        || presentation.fullscreen
        || presentation.maximized
        || frontend.window_geometry_locked(&window)
    {
        return false;
    }
    if !managed_client_grab_allowed(state, &window) {
        return false;
    }
    // Use the last requested geometry, so repeated keys accumulate even when a
    // Wayland client has not yet acknowledged the preceding configure.
    let current = frontend.window_geometry_target(&window);
    let Some(output) = frontend.output_for_geometry(current) else {
        return false;
    };
    let frame = frontend.maximize_work_area(Some(&output.output), output.logical_geometry);
    let work_area = shell_content_geometry(frame, shell_draws_server_frame(&window));
    let target = action.geometry(
        current,
        work_area,
        facts.minimum_size,
        facts.maximum_size,
        frontend.settings.keyboard_resize_step(),
    );
    if target == current {
        return false;
    }
    managed.prepare_shell_geometry(target);
    let frontend = state.frontend_mut();
    frontend.set_window_geometry_target_with_authority(
        &window,
        target,
        WindowGeometryAuthority::Pending,
    );
    queue_window_placement(
        state,
        &window,
        target,
        WindowPlacementPhase::End,
        WindowPlacementChange::Resize,
    );
    state.scene_sync.mark_dirty();
    true
}

#[cfg(feature = "flutter")]
fn resize_local_toplevel(
    state: &mut RuntimeState,
    window_id: u64,
    action: super::super::keyboard_resize::KeyboardResize,
) -> bool {
    let frontend = state.frontend();
    if frontend.input_layout.as_ref().is_some_and(|layout| {
        layout
            .windows
            .iter()
            .any(|region| region.window_id == window_id && region.geometry_locked())
    }) {
        return false;
    }
    let Some(geometry) = frontend.local_flutter_window_geometry(window_id) else {
        return false;
    };
    let current = Rectangle::new(
        Point::from((geometry.x.round() as i32, geometry.y.round() as i32)),
        Size::from((
            geometry.width.round() as i32,
            geometry.height.round() as i32,
        )),
    );
    let Some(output) = frontend.output_for_geometry(current) else {
        return false;
    };
    let work_area = frontend.maximize_work_area(Some(&output.output), output.logical_geometry);
    let target = action.geometry(
        current,
        work_area,
        // Match the minimum used by LocalFlutterWindowGrab.
        Size::from((64, 64)),
        Size::from((0, 0)),
        frontend.settings.keyboard_resize_step(),
    );
    if target == current {
        return false;
    }
    state
        .frontend_mut()
        .set_local_flutter_window_global_geometry(
            window_id,
            WindowGeometry {
                x: f64::from(target.loc.x),
                y: f64::from(target.loc.y),
                width: f64::from(target.size.w),
                height: f64::from(target.size.h),
            },
        );
    queue_local_flutter_window_placement(
        state,
        window_id,
        WindowPlacementPhase::End,
        WindowPlacementChange::Resize,
    );
    state.scene_sync.mark_dirty();
    true
}

/// Drop keyboard/activation focus only when `window` currently owns it.
///
/// Minimized clients remain mapped so Flutter can keep presenting their live
/// desktop widget. That makes clearing focus an explicit operation rather than
/// a side effect of unmapping the Wayland surface.
#[cfg(feature = "flutter")]
pub(super) fn release_window_focus(state: &mut RuntimeState, window: &Window) -> bool {
    if focused_window(state).as_ref() != Some(window) {
        return false;
    }

    let keyboard = state
        .frontend()
        .seat
        .get_keyboard()
        .expect("seat has no keyboard");
    let changed = window.set_activated(false);
    if let Some(managed) = ManagedWindow::new(window) {
        managed.prepare_activation(changed);
    }
    clear_keyboard_focus(state, &keyboard, SERIAL_COUNTER.next_serial());
    state.scene_sync.mark_dirty();
    true
}

#[cfg(feature = "flutter")]
fn focused_local_window(state: &RuntimeState) -> Option<u64> {
    state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.focused_local_flutter_window())
}

#[cfg(feature = "flutter")]
pub(super) fn focused_workspace_window(state: &RuntimeState) -> Option<(u64, i64)> {
    let frontend = state.wayland.as_ref()?;
    let window_id = frontend.focused_local_flutter_window().or_else(|| {
        let window = focused_window(state)?;
        let root = frontend.window_root_surface(&window)?;
        frontend.surface_id(&root)
    })?;
    let location = frontend.workspace_location(window_id)?;
    Some((window_id, i64::try_from(location.output.0).ok()?))
}

#[cfg(feature = "flutter")]
fn queue_local_window_action(state: &mut RuntimeState, window_id: u64, action: WindowAction) {
    state
        .window_events
        .pending
        .push(PendingWindowEvent::Action(window_id, action));
    state.scene_sync.mark_dirty();
}

#[cfg(feature = "flutter")]
pub(super) fn toggle_always_on_top_focused_toplevel(state: &mut RuntimeState) -> bool {
    let local_window_id = focused_local_window(state);
    let client_window = local_window_id
        .is_none()
        .then(|| focused_window(state))
        .flatten();
    let window_id = local_window_id.or_else(|| {
        let frontend = state.wayland.as_ref()?;
        let root = frontend.window_root_surface(client_window.as_ref()?)?;
        frontend.surface_id(&root)
    });
    let Some(window_id) = window_id else {
        return false;
    };

    let pinned = {
        let frontend = state.frontend_mut();
        let record = frontend.window_registry.ensure(WindowId::new(window_id));
        record.pinned = !record.pinned;
        record.pinned
    };
    if let Some(window) = client_window {
        if pinned {
            state.frontend_mut().raise_window(&window, true);
        }
    }
    state.scene_sync.mark_dirty();
    true
}

#[cfg(feature = "flutter")]
pub(super) fn minimize_focused_toplevel(state: &mut RuntimeState) -> bool {
    if let Some(window_id) = focused_local_window(state) {
        return minimize_toplevel_by_id(state, window_id);
    }
    let Some(window) = focused_window(state) else {
        return false;
    };
    minimize_window(state, &window)
}

#[cfg(feature = "flutter")]
pub(super) fn minimize_all_toplevels(state: &mut RuntimeState) -> bool {
    let (local_window_ids, client_windows) = {
        let frontend = state.frontend();
        let local_window_ids = frontend
            .local_windows
            .iter()
            .filter(|window| frontend.window_is_on_active_workspace(window.id))
            .map(|window| window.id)
            .collect::<Vec<_>>();
        let client_windows = frontend
            .space
            .elements()
            .filter(|window| {
                ManagedWindow::new(window).is_some_and(|managed| !managed.facts().override_redirect)
                    && frontend.window_root_surface(window).is_some_and(|root| {
                        root.is_alive()
                            && !frontend.surface_is_minimized(&root.id())
                            && frontend
                                .surface_id(&root)
                                .is_some_and(|id| frontend.window_is_on_active_workspace(id))
                    })
            })
            .cloned()
            .collect::<Vec<_>>();
        (local_window_ids, client_windows)
    };

    let mut minimized = false;
    for window_id in local_window_ids {
        minimized |= minimize_toplevel_by_id(state, window_id);
    }
    for window in client_windows {
        minimized |= minimize_window(state, &window);
    }
    minimized
}

#[cfg(feature = "flutter")]
pub(super) fn minimize_toplevel_by_id(state: &mut RuntimeState, window_id: u64) -> bool {
    let local = state
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.is_local_flutter_window(window_id));
    if local {
        let frontend = state.frontend_mut();
        if frontend.focused_local_flutter_window() == Some(window_id) {
            frontend.clear_local_flutter_focus();
        }
        if !frontend.set_local_flutter_window_minimized(window_id, true) {
            return false;
        }
        queue_local_window_action(state, window_id, WindowAction::Minimize);
        return true;
    }
    let Some(window) = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.window_for_id(window_id))
    else {
        return false;
    };
    minimize_window(state, &window)
}

#[cfg(feature = "flutter")]
fn minimize_window(state: &mut RuntimeState, window: &Window) -> bool {
    apply_managed_minimize(state, window, true)
}

#[cfg(feature = "flutter")]
pub(super) fn close_focused_toplevel(state: &mut RuntimeState) -> bool {
    if let Some(window_id) = focused_local_window(state) {
        return close_toplevel_by_id(state, window_id);
    }
    let Some(window) = focused_window(state) else {
        return false;
    };
    close_window(&window)
}

#[cfg(feature = "flutter")]
pub(super) fn close_toplevel_by_id(state: &mut RuntimeState, window_id: u64) -> bool {
    let local = state
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.is_local_flutter_window(window_id));
    if local {
        let removed = state.frontend_mut().remove_local_flutter_window(window_id);
        if removed {
            state.scene_sync.mark_dirty();
        }
        return removed;
    }
    let Some(window) = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.window_for_id(window_id))
    else {
        return false;
    };
    close_window(&window)
}

#[cfg(feature = "flutter")]
fn close_window(window: &Window) -> bool {
    #[cfg(feature = "xwayland")]
    if let Some(x11) = window.x11_surface() {
        let class = x11.class();
        let title = x11.title();
        let is_steam =
            class.eq_ignore_ascii_case("steam") || class.eq_ignore_ascii_case("steamwebhelper");
        if is_steam && (title.contains("Big Picture") || title.eq_ignore_ascii_case("steam")) {
            let _ = std::process::Command::new("/usr/local/bin/steam")
                .arg("-shutdown")
                .stdin(std::process::Stdio::null())
                .stdout(std::process::Stdio::null())
                .stderr(std::process::Stdio::null())
                .spawn();
            return true;
        }
    }
    ManagedWindow::new(window).is_some_and(|window| window.close())
}

#[cfg(feature = "flutter")]
struct ShellGeometryTransition {
    target: Rectangle<i32, Logical>,
    action: WindowAction,
}

#[cfg(feature = "flutter")]
fn resolve_fixed_maximize_transition(
    frontend: &mut WaylandFrontend,
    window: &Window,
    client: ClientWindowState,
) -> Option<ShellGeometryTransition> {
    let root_surface = frontend.window_root_surface(window)?;
    let surface_id = root_surface.id();
    let shell_presentation = frontend.take_shell_presentation(&surface_id);
    let shell_transition = shell_presentation.map(|presentation| {
        if client.fullscreen
            && let ShellWindowPresentation::Maximized { normal_geometry } = presentation
        {
            ShellFixedMaximizeTransition::SelectMaximized {
                normal_geometry,
                existing_geometry: None,
            }
        } else {
            presentation.toggle_fixed_maximize()
        }
    });

    let transition = match shell_transition {
        Some(ShellFixedMaximizeTransition::RestoreNormal { geometry }) => {
            frontend.clear_restore_geometry(&surface_id);
            ShellGeometryTransition {
                target: bound_geometry_size(geometry),
                action: WindowAction::Restore,
            }
        }
        Some(ShellFixedMaximizeTransition::SelectMaximized {
            normal_geometry,
            existing_geometry,
        }) => {
            let target = if let Some(existing_geometry) = existing_geometry {
                bound_geometry_size(existing_geometry)
            } else if let Some(target) = shell_maximized_geometry(frontend, window, normal_geometry)
            {
                target
            } else {
                if let Some(presentation) = shell_presentation {
                    frontend.set_shell_presentation(&surface_id, presentation);
                }
                return None;
            };
            frontend.set_shell_presentation(
                &surface_id,
                ShellWindowPresentation::Maximized { normal_geometry },
            );
            ShellGeometryTransition {
                target,
                action: WindowAction::Maximize,
            }
        }
        None if client.fullscreen => {
            let normal_geometry = frontend
                .take_restore_geometry(&surface_id)
                .unwrap_or_else(|| frontend.window_geometry_target(window));
            let target = shell_maximized_geometry(frontend, window, normal_geometry)?;
            frontend.set_shell_presentation(
                &surface_id,
                ShellWindowPresentation::Maximized { normal_geometry },
            );
            ShellGeometryTransition {
                target,
                action: WindowAction::Maximize,
            }
        }
        None if client.maximized => {
            let normal_geometry = frontend
                .take_restore_geometry(&surface_id)
                .unwrap_or_else(|| frontend.window_geometry_target(window));
            ShellGeometryTransition {
                target: bound_geometry_size(normal_geometry),
                action: WindowAction::Restore,
            }
        }
        None => {
            let normal_geometry = bound_geometry_size(frontend.window_geometry_target(window));
            let target = shell_maximized_geometry(frontend, window, normal_geometry)?;
            frontend.set_shell_presentation(
                &surface_id,
                ShellWindowPresentation::Maximized { normal_geometry },
            );
            ShellGeometryTransition {
                target,
                action: WindowAction::Maximize,
            }
        }
    };
    Some(transition)
}

#[cfg(feature = "flutter")]
/// Applies SUPER+W maximize.
pub(super) fn toggle_shell_maximize_focused_toplevel(state: &mut RuntimeState) -> bool {
    if let Some(window_id) = focused_local_window(state) {
        queue_local_window_action(state, window_id, WindowAction::ToggleMaximize);
        return true;
    }
    let Some(window) = focused_window(state) else {
        return false;
    };
    toggle_shell_maximize(state, &window)
}

#[cfg(feature = "flutter")]
fn toggle_shell_maximize(state: &mut RuntimeState, window: &Window) -> bool {
    let client = ManagedWindow::new(window)
        .map(|window| window.facts().client_state)
        .unwrap_or_default();

    let frontend = state.frontend();
    let presentation = frontend.managed_window_presentation(window);
    if !presentation.fullscreen && frontend.window_geometry_locked(window) {
        return true;
    }

    let transition = resolve_fixed_maximize_transition(state.frontend_mut(), window, client);
    let Some(transition) = transition else {
        return false;
    };
    let authority = if transition.action == WindowAction::Maximize {
        WindowGeometryAuthority::Shell
    } else {
        WindowGeometryAuthority::Pending
    };
    configure_shell_owned_geometry(state, window, transition.target, authority);
    state.frontend_mut().remember_window_placement(window);
    // State-setting actions are deliberate here. If Flutter is still
    // reconciling a fresh window snapshot, an idempotent Restore/Maximize
    // cannot invert the shell state the compositor just applied.
    queue_window_action_for_window(state, window, transition.action);
    state.scene_sync.mark_dirty();
    true
}

/// Where a maximized window goes when its title bar is dragged off: its own
/// size back, with the pointer at the same share of the bar.
#[cfg(feature = "flutter")]
fn dragged_off_maximized(
    maximized: Rectangle<i32, Logical>,
    normal: Size<i32, Logical>,
    pointer: Point<f64, Logical>,
) -> Rectangle<i32, Logical> {
    let share = ((pointer.x - f64::from(maximized.loc.x)) / f64::from(maximized.size.w.max(1)))
        .clamp(0.0, 1.0);
    Rectangle::new(
        Point::from((
            (pointer.x - share * f64::from(normal.w)).round() as i32,
            maximized.loc.y,
        )),
        normal,
    )
}

/// A window put on a half of its output.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) struct SnappedWindow {
    side: SnapSide,
    /// Where it was put. Anywhere else, it was moved or resized since.
    target: Rectangle<i32, Logical>,
    restore: Rectangle<i32, Logical>,
}

/// One half of the room windows have.
#[cfg(feature = "flutter")]
fn half_of(area: Rectangle<i32, Logical>, side: SnapSide) -> Rectangle<i32, Logical> {
    let left = area.size.w / 2;
    match side {
        SnapSide::Left => Rectangle::new(area.loc, (left, area.size.h).into()),
        SnapSide::Right => Rectangle::new(
            (area.loc.x + left, area.loc.y).into(),
            (area.size.w - left, area.size.h).into(),
        ),
    }
}

/// Where a snapped window goes back to. One that opened as large as the half,
/// where it was closed, gets a size of its own in the middle.
#[cfg(feature = "flutter")]
fn restore_beside_half(
    restore: Rectangle<i32, Logical>,
    half: Rectangle<i32, Logical>,
    area: Rectangle<i32, Logical>,
) -> Rectangle<i32, Logical> {
    const NEAR: i32 = 8;
    if (restore.size.w - half.size.w).abs() > NEAR || (restore.size.h - half.size.h).abs() > NEAR {
        return restore;
    }
    let size = Size::from((area.size.w * 11 / 20, area.size.h * 7 / 10));
    Rectangle::new(
        Point::from((
            area.loc.x + (area.size.w - size.w) / 2,
            area.loc.y + (area.size.h - size.h) / 2,
        )),
        size,
    )
}

/// The edge a pointer dragging a window has reached.
#[cfg(feature = "flutter")]
fn snap_zone_at(output: Rectangle<i32, Logical>, pointer: Point<f64, Logical>) -> Option<SnapZone> {
    const SIDE: f64 = 24.0;
    const TOP: f64 = 8.0;
    let output = output.to_f64();
    if !output.contains(pointer) {
        return None;
    }
    if pointer.x < output.loc.x + SIDE {
        Some(SnapZone::Half(SnapSide::Left))
    } else if pointer.x >= output.loc.x + output.size.w - SIDE {
        Some(SnapZone::Half(SnapSide::Right))
    } else if pointer.y < output.loc.y + TOP {
        Some(SnapZone::Maximize)
    } else {
        None
    }
}

/// Where a window being dragged goes if it is let go at `pointer`. Only on a
/// desk, and only where windows are placed freely.
#[cfg(feature = "flutter")]
pub(crate) fn drag_snap_zone(
    state: &RuntimeState,
    window: &Window,
    pointer: Point<f64, Logical>,
) -> Option<SnapZone> {
    let frontend = state.frontend();
    if frontend.window_geometry_locked(window) {
        return None;
    }
    let under = Rectangle::new(
        Point::from((pointer.x.floor() as i32, pointer.y.floor() as i32)),
        Size::from((1, 1)),
    );
    let output = frontend.output_for_geometry(under)?;
    if !frontend.output_is_desk(output) {
        return None;
    }
    snap_zone_at(frontend.space.output_geometry(&output.output)?, pointer)
}

/// The dragged window was let go on an edge; `from` is where it was before.
#[cfg(feature = "flutter")]
pub(crate) fn finish_snap_drag(
    state: &mut RuntimeState,
    window: &Window,
    zone: SnapZone,
    from: Rectangle<i32, Logical>,
) {
    match zone {
        SnapZone::Half(side) => {
            snap_window(state, window, side, Some(from));
        }
        SnapZone::Maximize => {
            state
                .frontend_mut()
                .set_window_geometry_target(window, from);
            toggle_shell_maximize(state, window);
        }
    }
}

#[cfg(feature = "flutter")]
fn snapped_window(frontend: &WaylandFrontend, window: &Window) -> Option<SnappedWindow> {
    let root = frontend.window_root_surface(window)?;
    let snapped = frontend.window_record_for_surface(&root.id())?.snapped?;
    (snapped.target == frontend.window_geometry_target(window)).then_some(snapped)
}

/// Puts a window on a half of its output, and remembers where it was.
#[cfg(feature = "flutter")]
fn snap_window(
    state: &mut RuntimeState,
    window: &Window,
    side: SnapSide,
    from: Option<Rectangle<i32, Logical>>,
) -> bool {
    let presentation = state.frontend().managed_window_presentation(window);
    {
        let frontend = state.frontend();
        if presentation.fullscreen
            || (!presentation.maximized && frontend.window_geometry_locked(window))
            || frontend.window_on_phone(window)
        {
            return false;
        }
    }
    let before = snapped_window(state.frontend(), window);
    if presentation.maximized && !toggle_shell_maximize(state, window) {
        return false;
    }
    let frontend = state.frontend_mut();
    let current = frontend.window_geometry_target(window);
    let restore = from
        .or_else(|| before.map(|snapped| snapped.restore))
        .or_else(|| snapped_window(frontend, window).map(|snapped| snapped.restore))
        .unwrap_or(current);
    let Some(output) = frontend
        .output_for_geometry(current)
        .map(|entry| entry.output.clone())
    else {
        return false;
    };
    let Some(output_geometry) = frontend.space.output_geometry(&output) else {
        return false;
    };
    let area = frontend.maximize_work_area(Some(&output), output_geometry);
    let target = shell_content_geometry(half_of(area, side), frontend.shell_frame_in_place(window));
    let restore = restore_beside_half(restore, target, area);
    place_window(state, window, target);
    let frontend = state.frontend_mut();
    if let Some(surface_id) = frontend.window_root_surface(window).map(|root| root.id())
        && let Some(record) = frontend.ensure_window_record_for_surface(&surface_id)
    {
        record.snapped = Some(SnappedWindow {
            side,
            target,
            restore,
        });
    }
    true
}

/// Gives a window a new place at once, and tells the shell.
#[cfg(feature = "flutter")]
fn place_window(state: &mut RuntimeState, window: &Window, target: Rectangle<i32, Logical>) {
    configure_shell_owned_geometry(state, window, target, WindowGeometryAuthority::Pending);
    state.frontend_mut().remember_window_placement(window);
    queue_window_placement(
        state,
        window,
        target,
        WindowPlacementPhase::End,
        WindowPlacementChange::Resize,
    );
    state.scene_sync.mark_dirty();
}

/// Fits maximized windows and halves to a work area that changed, on a desk
/// where windows are placed freely.
#[cfg(feature = "flutter")]
pub(crate) fn refit_desk_windows(state: &mut RuntimeState) {
    let frontend = state.frontend();
    let refits = frontend
        .space
        .elements()
        .filter_map(|window| {
            if frontend.window_on_phone(window) {
                return None;
            }
            let current = frontend.window_geometry_target(window);
            let presentation = frontend.managed_window_presentation(window);
            if presentation.fullscreen {
                return None;
            }
            if presentation.maximized {
                let target = shell_maximized_geometry(frontend, window, current)?;
                return (target != current).then(|| (window.clone(), target, None));
            }
            let snapped = snapped_window(frontend, window)?;
            let output = frontend.output_for_geometry(current)?;
            let area = frontend.maximize_work_area(Some(&output.output), output.logical_geometry);
            let target = shell_content_geometry(
                half_of(area, snapped.side),
                frontend.shell_frame_in_place(window),
            );
            (target != current).then(|| {
                (
                    window.clone(),
                    target,
                    Some(SnappedWindow { target, ..snapped }),
                )
            })
        })
        .collect::<Vec<_>>();
    for (window, target, snapped) in refits {
        let Some(snapped) = snapped else {
            // The shell fits its own picture of a maximized window.
            configure_shell_owned_geometry(
                state,
                &window,
                target,
                WindowGeometryAuthority::Pending,
            );
            continue;
        };
        place_window(state, &window, target);
        let frontend = state.frontend_mut();
        if let Some(surface_id) = frontend.window_root_surface(&window).map(|root| root.id())
            && let Some(record) = frontend.ensure_window_record_for_surface(&surface_id)
        {
            record.snapped = Some(snapped);
        }
    }
}

/// Super with an arrow, on a desk where windows are placed freely: to a half,
/// larger, or smaller. False leaves the keys to moving the focus.
#[cfg(feature = "flutter")]
pub(super) fn arrange_focused_toplevel(
    state: &mut RuntimeState,
    direction: Direction,
) -> bool {
    let Some(window) = focused_window(state) else {
        return false;
    };
    let (presentation, snapped) = {
        let frontend = state.frontend();
        if !frontend.phone_with_desk()
            || frontend.window_on_phone(&window)
        {
            return false;
        }
        (
            frontend.managed_window_presentation(&window),
            snapped_window(frontend, &window),
        )
    };
    if presentation.fullscreen {
        return true;
    }
    match direction {
        Direction::Left | Direction::Right => {
            let side = if direction == Direction::Left {
                SnapSide::Left
            } else {
                SnapSide::Right
            };
            match snapped {
                Some(snapped) if snapped.side == side => {}
                Some(snapped) if !presentation.maximized => {
                    place_window(state, &window, snapped.restore);
                }
                _ => {
                    snap_window(state, &window, side, None);
                }
            }
        }
        Direction::Up => {
            if !presentation.maximized {
                toggle_shell_maximize(state, &window);
            }
        }
        Direction::Down => {
            if presentation.maximized {
                toggle_shell_maximize(state, &window);
            } else if let Some(snapped) = snapped {
                place_window(state, &window, snapped.restore);
            } else {
                minimize_focused_toplevel(state);
            }
        }
    }
    true
}

/// The user started dragging a window by the title bar the shell draws. The
/// press went to Flutter; from here the compositor moves the window with the
/// pointer until the button is let go.
#[cfg(feature = "flutter")]
fn begin_title_bar_move(state: &mut RuntimeState, window: &Window) {
    move_desk_window(state, window, None);
}

/// The shell's title bar and edges under a finger: it carries the window
/// from here as the pointer would.
#[cfg(feature = "flutter")]
fn adopt_shell_touch(state: &mut RuntimeState, window: &Window) {
    if state.flutter_input.pointer_captured() || !state.frontend().window_on_desk(window) {
        return;
    }
    if let Some((slot, position)) = super::input::single_shell_touch(state) {
        super::input::adopt_touch_drag(state, slot, position);
    }
}

/// Whether the shell has the mouse button down, or a finger was adopted.
#[cfg(feature = "flutter")]
fn window_hold_captured(state: &RuntimeState) -> bool {
    state.flutter_input.pointer_captured() || state.frontend().touch_pointer.dragging()
}

/// Moves a window on a monitor with the pointer. `client_button` is the
/// button held on the app's own title bar, if the press went to the app.
#[cfg(feature = "flutter")]
pub(super) fn move_desk_window(
    state: &mut RuntimeState,
    window: &Window,
    client_button: Option<u32>,
) {
    const BTN_LEFT: u32 = 0x110;
    if client_button.is_none() {
        adopt_shell_touch(state, window);
    }
    let (pointer, position, on_phone, fullscreen, maximized) = {
        let frontend = state.frontend();
        let presentation = frontend.managed_window_presentation(window);
        (
            frontend.seat.get_pointer().expect("seat has no pointer"),
            frontend.pointer_location,
            frontend.window_on_phone(window),
            presentation.fullscreen,
            presentation.maximized,
        )
    };
    // Let go before the request arrived, or not a pointer: nothing to follow.
    // The press on an app's own bar holds the pointer for the app until now.
    let held = client_button.is_some() || (window_hold_captured(state) && !pointer.is_grabbed());
    info!(
        held,
        on_phone, fullscreen, maximized, "window asked to be moved"
    );
    if !held || on_phone || fullscreen {
        return;
    }
    let serial = SERIAL_COUNTER.next_serial();
    activate_window(state, window, serial);
    if maximized {
        let from = state.frontend().window_geometry_target(window);
        if !toggle_shell_maximize(state, window) {
            return;
        }
        let normal = state.frontend().window_geometry_target(window).size;
        configure_shell_owned_geometry(
            state,
            window,
            dragged_off_maximized(from, normal, position),
            WindowGeometryAuthority::Pending,
        );
    }
    if let Some(snapped) = snapped_window(state.frontend(), window) {
        configure_shell_owned_geometry(
            state,
            window,
            dragged_off_maximized(snapped.target, snapped.restore.size, position),
            WindowGeometryAuthority::Pending,
        );
    }
    if client_button.is_none() {
        state.flutter_input.cancel_device_lifecycles(true, false);
    }
    let geometry = state.frontend().window_geometry_target(window);
    state
        .frontend_mut()
        .set_compositor_pointer_grab_active(true);
    queue_window_placement(
        state,
        window,
        geometry,
        WindowPlacementPhase::Begin,
        WindowPlacementChange::Move,
    );
    let start_data = smithay::input::pointer::GrabStartData {
        focus: None,
        button: client_button.unwrap_or(BTN_LEFT),
        location: position,
    };
    pointer.set_grab(
        state,
        super::super::window_grab::MoveSurfaceGrab::new_compositor(
            start_data,
            window.clone(),
            geometry.loc,
        ),
        serial,
        smithay::input::pointer::Focus::Clear,
    );
    state.scene_sync.mark_dirty();
}

/// The user holds a window by an edge the shell offers. As with the title bar,
/// the press went to Flutter, and the compositor follows the pointer from here.
#[cfg(feature = "flutter")]
fn begin_edge_resize(
    state: &mut RuntimeState,
    window: &Window,
    edges: super::super::window_grab::ResizeEdges,
) {
    const BTN_LEFT: u32 = 0x110;
    adopt_shell_touch(state, window);
    let (pointer, position, on_phone, presentation) = {
        let frontend = state.frontend();
        (
            frontend.seat.get_pointer().expect("seat has no pointer"),
            frontend.pointer_location,
            frontend.window_on_phone(window),
            frontend.managed_window_presentation(window),
        )
    };
    if !window_hold_captured(state)
        || pointer.is_grabbed()
        || on_phone
        || presentation.fullscreen
        || presentation.maximized
        || !state.frontend().window_accepts_grab_updates(window)
    {
        return;
    }
    let serial = SERIAL_COUNTER.next_serial();
    activate_window(state, window, serial);
    state.flutter_input.cancel_device_lifecycles(true, false);
    let geometry = state.frontend().window_geometry_target(window);
    state
        .frontend_mut()
        .set_compositor_pointer_grab_active(true);
    queue_window_placement(
        state,
        window,
        geometry,
        WindowPlacementPhase::Begin,
        WindowPlacementChange::Resize,
    );
    state
        .frontend()
        .prepare_window_interactive_resize(window, geometry.size, false);
    let start_data = smithay::input::pointer::GrabStartData {
        focus: None,
        button: BTN_LEFT,
        location: position,
    };
    pointer.set_grab(
        state,
        super::super::window_grab::ResizeSurfaceGrab::new_compositor(
            start_data,
            window.clone(),
            edges,
            geometry.loc,
            geometry.size,
        ),
        serial,
        smithay::input::pointer::Focus::Clear,
    );
    state.scene_sync.mark_dirty();
}

#[cfg(feature = "flutter")]
fn toggle_local_vertical_maximize(state: &mut RuntimeState, window_id: u64) -> bool {
    let (target, restore) = {
        let frontend = state.frontend_mut();
        let Some(current) = frontend.local_flutter_window_geometry(window_id) else {
            return false;
        };
        if let Some((y, height)) = frontend
            .window_record_mut(window_id)
            .and_then(|record| record.vertical_restore_geometry.take())
        {
            (
                WindowGeometry {
                    x: current.x,
                    y,
                    width: current.width,
                    height,
                },
                None,
            )
        } else {
            let current_rect = Rectangle::<i32, Logical>::new(
                Point::from((current.x.round() as i32, current.y.round() as i32)),
                Size::from((
                    current.width.round().max(1.0) as i32,
                    current.height.round().max(1.0) as i32,
                )),
            );
            let Some(output) = frontend
                .output_for_geometry(current_rect)
                .map(|entry| entry.output.clone())
            else {
                return false;
            };
            let Some(output_geometry) = frontend.space.output_geometry(&output) else {
                return false;
            };
            let work_area = frontend.maximize_work_area(Some(&output), output_geometry);
            (
                WindowGeometry {
                    x: current.x,
                    y: f64::from(work_area.loc.y),
                    width: current.width,
                    height: f64::from(work_area.size.h),
                },
                Some((current.y, current.height)),
            )
        }
    };

    let frontend = state.frontend_mut();
    frontend.set_local_flutter_window_global_geometry(window_id, target);
    if let Some(restore) = restore {
        frontend
            .window_registry
            .ensure(WindowId::new(window_id))
            .vertical_restore_geometry = Some(restore);
    }
    queue_local_flutter_window_placement(
        state,
        window_id,
        WindowPlacementPhase::End,
        WindowPlacementChange::Resize,
    );
    state.scene_sync.mark_dirty();
    true
}

#[cfg(feature = "flutter")]
fn toggle_client_vertical_maximize(state: &mut RuntimeState, window: &Window) -> bool {
    let client_fullscreen =
        ManagedWindow::new(window).is_some_and(|window| window.facts().client_state.fullscreen);
    let (target, restore) = {
        let frontend = state.frontend_mut();
        if client_fullscreen || frontend.window_geometry_locked(window) {
            return true;
        }
        let Some(root_surface) = frontend.window_root_surface(window) else {
            return false;
        };
        let surface_id = root_surface.id();
        let current = bound_geometry_size(frontend.window_geometry_target(window));
        if let Some((y, height)) = frontend
            .window_record_for_surface_mut(&surface_id)
            .and_then(|record| record.vertical_restore_geometry.take())
        {
            (
                Rectangle::new(
                    Point::from((current.loc.x, y as i32)),
                    Size::from((current.size.w, height as i32)),
                ),
                None,
            )
        } else {
            let Some(output) = frontend
                .output_for_geometry(current)
                .map(|entry| entry.output.clone())
            else {
                return false;
            };
            let Some(output_geometry) = frontend.space.output_geometry(&output) else {
                return false;
            };
            let frame = frontend.maximize_work_area(Some(&output), output_geometry);
            let content = shell_content_geometry(frame, shell_draws_server_frame(window));
            (
                Rectangle::new(
                    Point::from((current.loc.x, content.loc.y)),
                    Size::from((current.size.w, content.size.h)),
                ),
                Some((
                    surface_id,
                    (f64::from(current.loc.y), f64::from(current.size.h)),
                )),
            )
        }
    };

    clear_client_geometry_constraints(window);
    if let Some(window) = ManagedWindow::new(window) {
        window.prepare_shell_geometry(target);
    }
    let frontend = state.frontend_mut();
    let authority = if restore.is_some() {
        WindowGeometryAuthority::Shell
    } else {
        WindowGeometryAuthority::Pending
    };
    frontend.set_window_geometry_target_with_authority(window, target, authority);
    if let Some((surface_id, geometry)) = restore {
        if let Some(record) = frontend.ensure_window_record_for_surface(&surface_id) {
            record.vertical_restore_geometry = Some(geometry);
        }
    }
    queue_window_placement_for_monitor(
        state,
        window,
        target,
        target,
        WindowPlacementPhase::End,
        WindowPlacementChange::Resize,
    );
    state.scene_sync.mark_dirty();
    true
}

#[cfg(feature = "flutter")]
/// Toggles a work-area-height alignment while preserving the focused window's
/// current horizontal position and width.
pub(super) fn toggle_shell_vertical_maximize_focused_toplevel(state: &mut RuntimeState) -> bool {
    if let Some(window_id) = focused_local_window(state) {
        return toggle_local_vertical_maximize(state, window_id);
    }
    let Some(window) = focused_window(state) else {
        return false;
    };
    toggle_client_vertical_maximize(state, &window)
}

#[cfg(feature = "flutter")]
fn resolve_shell_fullscreen_exit(
    frontend: &mut WaylandFrontend,
    window: &Window,
    root: &WlSurface,
    current: Rectangle<i32, Logical>,
) -> Option<ShellGeometryTransition> {
    let surface_id = root.id();
    let shell_presentation = frontend.take_shell_presentation(&surface_id);
    let transition = match shell_presentation.and_then(ShellWindowPresentation::exit_fullscreen) {
        Some(ShellFullscreenExit::Normal { geometry }) => ShellGeometryTransition {
            target: bound_geometry_size(geometry),
            action: WindowAction::Restore,
        },
        Some(ShellFullscreenExit::Maximized {
            normal_geometry,
            geometry,
        }) => {
            let target = bound_geometry_size(geometry);
            frontend.set_shell_presentation(
                &surface_id,
                ShellWindowPresentation::Maximized { normal_geometry },
            );
            ShellGeometryTransition {
                target,
                action: WindowAction::Maximize,
            }
        }
        None if let Some(ShellWindowPresentation::Maximized { normal_geometry }) =
            shell_presentation =>
        {
            let Some(target) = shell_maximized_geometry(frontend, window, normal_geometry) else {
                frontend.set_shell_presentation(
                    &surface_id,
                    ShellWindowPresentation::Maximized { normal_geometry },
                );
                return None;
            };
            frontend.set_shell_presentation(
                &surface_id,
                ShellWindowPresentation::Maximized { normal_geometry },
            );
            ShellGeometryTransition {
                target,
                action: WindowAction::Maximize,
            }
        }
        None => {
            let target = frontend
                .take_restore_geometry(&surface_id)
                .unwrap_or(current);
            ShellGeometryTransition {
                target: bound_geometry_size(target),
                action: WindowAction::Restore,
            }
        }
    };
    Some(transition)
}

#[cfg(feature = "flutter")]
fn resolve_shell_fullscreen_entry(
    frontend: &mut WaylandFrontend,
    root: &WlSurface,
    current: Rectangle<i32, Logical>,
    client: ClientWindowState,
) -> Option<ShellGeometryTransition> {
    let target = frontend
        .output_for_geometry(current)
        .map(|entry| entry.logical_geometry)?;

    let surface_id = root.id();
    let previous = frontend.take_shell_presentation(&surface_id).or_else(|| {
        client
            .maximized
            .then(|| ShellWindowPresentation::Maximized {
                normal_geometry: frontend
                    .take_restore_geometry(&surface_id)
                    .unwrap_or(current),
            })
    });
    frontend.set_shell_presentation(
        &surface_id,
        ShellWindowPresentation::fullscreen(current, previous),
    );
    Some(ShellGeometryTransition {
        target,
        action: WindowAction::Fullscreen,
    })
}

#[cfg(feature = "flutter")]
pub(super) fn toggle_shell_fullscreen_focused_toplevel(state: &mut RuntimeState) -> bool {
    if let Some(window_id) = focused_local_window(state) {
        queue_local_window_action(state, window_id, WindowAction::ToggleFullscreen);
        return true;
    }
    let Some(window) = focused_window(state) else {
        return false;
    };
    let client = ManagedWindow::new(&window)
        .map(|window| window.facts().client_state)
        .unwrap_or_default();

    // SUPER+F is compositor-owned. Rust resolves one physical output and
    // applies the complete geometry before Flutter mirrors the state; the
    // multi-output Flutter canvas is never a fullscreen target.
    let initial = {
        let frontend = state.frontend();
        let root = frontend.window_root_surface(&window);
        root.map(|root| {
            (
                root,
                frontend.managed_window_presentation(&window),
                bound_geometry_size(frontend.window_geometry_target(&window)),
                frontend.exact_window_geometry(&window).is_some(),
            )
        })
    };
    let Some((root, presentation, current, exact_geometry)) = initial else {
        return false;
    };
    if !presentation.fullscreen && exact_geometry {
        return true;
    }

    let transition = {
        let frontend = state.frontend_mut();
        if presentation.fullscreen {
            resolve_shell_fullscreen_exit(frontend, &window, &root, current)
        } else {
            resolve_shell_fullscreen_entry(frontend, &root, current, client)
        }
    };
    let Some(transition) = transition else {
        return false;
    };

    let authority = if matches!(
        transition.action,
        WindowAction::Fullscreen | WindowAction::Maximize
    ) {
        WindowGeometryAuthority::Shell
    } else {
        WindowGeometryAuthority::Pending
    };
    configure_shell_owned_geometry(state, &window, transition.target, authority);
    state.frontend_mut().remember_window_placement(&window);
    queue_window_action_for_window(state, &window, transition.action);
    state.scene_sync.mark_dirty();
    true
}

/// A protocol client request after XDG/Xwayland callback admission.
///
/// The optional output resource is meaningful only to XDG fullscreen's wire
/// acknowledgement. Output selection, geometry ownership, layout interaction,
/// and Flutter publication are otherwise identical for every managed window.
pub(super) enum ManagedClientStateRequest {
    Maximize,
    Unmaximize,
    Fullscreen(Option<wl_output::WlOutput>),
    Unfullscreen,
}

impl ManagedClientStateRequest {
    fn kind(&self) -> ClientStateRequestKind {
        match self {
            Self::Maximize => ClientStateRequestKind::Maximize,
            Self::Unmaximize => ClientStateRequestKind::Unmaximize,
            Self::Fullscreen(_) => ClientStateRequestKind::Fullscreen,
            Self::Unfullscreen => ClientStateRequestKind::Unfullscreen,
        }
    }

    fn fullscreen_output(&self) -> Option<&wl_output::WlOutput> {
        match self {
            Self::Fullscreen(output) => output.as_ref(),
            Self::Maximize | Self::Unmaximize | Self::Unfullscreen => None,
        }
    }
}

fn request_enters_client_state(kind: ClientStateRequestKind) -> bool {
    matches!(
        kind,
        ClientStateRequestKind::Maximize | ClientStateRequestKind::Fullscreen
    )
}

fn client_state_unconstrained_after(
    kind: ClientStateRequestKind,
    before: ClientWindowState,
) -> bool {
    match kind {
        ClientStateRequestKind::Unmaximize => !before.fullscreen,
        ClientStateRequestKind::Unfullscreen => !before.maximized,
        ClientStateRequestKind::Maximize | ClientStateRequestKind::Fullscreen => false,
    }
}

fn resolve_entering_client_state_target(
    state: &mut RuntimeState,
    window: &Window,
    request: &ManagedClientStateRequest,
    kind: ClientStateRequestKind,
    current: Rectangle<i32, Logical>,
) -> Option<(Rectangle<i32, Logical>, Option<wl_output::WlOutput>)> {
    let requested_output_resource = request.fullscreen_output();
    let (output, monitor, fullscreen_output) = {
        let frontend = state.frontend();
        let requested_output = requested_output_resource
            .and_then(Output::from_resource)
            .filter(|candidate| {
                frontend
                    .outputs
                    .iter()
                    .any(|entry| entry.output == *candidate)
            });
        let fullscreen_output = requested_output
            .as_ref()
            .and_then(|_| requested_output_resource.cloned());
        let output = requested_output
            .or_else(|| {
                frontend
                    .output_for_geometry(current)
                    .map(|entry| entry.output.clone())
            })?;
        let monitor = frontend.space.output_geometry(&output)?;
        (output, monitor, fullscreen_output)
    };

    if kind == ClientStateRequestKind::Fullscreen {
        return Some((monitor, fullscreen_output));
    }

    debug_assert_eq!(kind, ClientStateRequestKind::Maximize);
    let frontend = state.frontend();
    let target = maximized_shell_content_geometry(
        frontend.maximize_work_area(Some(&output), monitor),
        frontend.shell_frame_in_place(window),
    );
    Some((target, fullscreen_output))
}

fn store_client_restore_geometry(
    state: &mut RuntimeState,
    root: &WlSurface,
    current: Rectangle<i32, Logical>,
) {
    let restore = bound_geometry_size(current);
    let frontend = state.frontend_mut();
    if let Some(record) = frontend.ensure_window_record_for_surface(&root.id())
        && record.restore_geometry.is_none()
    {
        record.restore_geometry = Some(restore);
    }
}

fn apply_client_state_geometry(
    state: &mut RuntimeState,
    window: &Window,
    target: Option<Rectangle<i32, Logical>>,
    restore: Option<Rectangle<i32, Logical>>,
    unconstrained_after: bool,
) {
    if let Some(target) = target {
        state
            .frontend_mut()
            .set_window_geometry_target_with_authority(
                window,
                target,
                WindowGeometryAuthority::ClientState,
            );
        #[cfg(feature = "flutter")]
        // State entry has already happened in Rust. This packet describes the
        // current rectangle, not the normal rectangle retained for state exit.
        queue_client_window_placement_for_monitor(
            state,
            window,
            target,
            target,
            WindowPlacementPhase::End,
            WindowPlacementChange::Resize,
        );
        return;
    }
    if !unconstrained_after {
        return;
    }

    if let Some(restore) = restore {
        state
            .frontend_mut()
            .set_window_geometry_target(window, restore);
    } else {
        let frontend = state.frontend_mut();
        frontend.defer_client_sized_window_placement(window);
        frontend.clear_window_geometry_intent(window);
    }
}

#[cfg(feature = "flutter")]
fn publish_client_state_to_shell(state: &mut RuntimeState, window: &Window) {
    let presentation = state.frontend().managed_window_presentation(window);
    let action = if presentation.fullscreen {
        WindowAction::Fullscreen
    } else if presentation.maximized {
        WindowAction::Maximize
    } else {
        WindowAction::Restore
    };
    queue_window_action_for_window(state, window, action);
}

/// Applies one client state request through Larks's managed-window path.
///
/// XDG state/configure serials and X11 EWMH setters remain terminal protocol
/// handshakes. They do not own any shell policy beyond this function.
pub(super) fn apply_managed_client_state_request(
    state: &mut RuntimeState,
    window: &Window,
    request: ManagedClientStateRequest,
) -> bool {
    // On the phone a fullscreen request takes the whole screen and hides the
    // shell's bars (Android's immersive mode) instead of being refused.
    #[cfg(feature = "flutter")]
    if matches!(
        request,
        ManagedClientStateRequest::Fullscreen(_) | ManagedClientStateRequest::Unfullscreen
    ) && state
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.mobile_window_geometry(window).is_some())
    {
        let fullscreen = matches!(request, ManagedClientStateRequest::Fullscreen(_));
        state
            .frontend_mut()
            .set_mobile_window_fullscreen(window, fullscreen);
        state.scene_sync.mark_dirty();
        return true;
    }

    // On a monitor an app that maximizes itself takes the way of the shell's
    // own button, which remembers the size to go back to.
    #[cfg(feature = "flutter")]
    if let ManagedClientStateRequest::Maximize | ManagedClientStateRequest::Unmaximize = request
        && window.toplevel().is_some()
        && state.frontend().window_on_desk(window)
    {
        let frontend = state.frontend();
        let presentation = frontend.managed_window_presentation(window);
        let size = frontend.window_geometry_target(window).size;
        let wanted = matches!(request, ManagedClientStateRequest::Maximize);
        if !presentation.fullscreen && size.w > 0 && size.h > 0 {
            if presentation.maximized == wanted {
                // The app still waits for an answer.
                if let Some(toplevel) = window.toplevel()
                    && toplevel.is_initial_configure_sent()
                {
                    toplevel.send_configure();
                }
                return true;
            }
            return toggle_shell_maximize(state, window);
        }
    }

    #[cfg(feature = "flutter")]
    if let Some(exact) = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.exact_window_geometry(window))
    {
        configure_shell_owned_geometry(state, window, exact, WindowGeometryAuthority::Exact);
        state.scene_sync.mark_dirty();
        return true;
    }

    let root = state
        .wayland
        .as_ref()
        .and_then(|frontend| frontend.window_root_surface(window));
    let Some(root) = root else {
        return false;
    };
    state
        .frontend_mut()
        .mark_client_geometry_state_request(&root);

    #[cfg(feature = "flutter")]
    if state.frontend().window_shell_fullscreen_locked(window) {
        // Shell fullscreen is the geometry authority. Reject client attempts
        // to replace it and reassert the one retained target for both protocols.
        let target = state.frontend().window_geometry_target(window);
        configure_shell_owned_geometry(state, window, target, WindowGeometryAuthority::Shell);
        state.scene_sync.mark_dirty();
        return true;
    }

    let Some(managed) = ManagedWindow::new(window) else {
        return false;
    };
    let before = managed.facts().client_state;
    let kind = request.kind();
    let entering = request_enters_client_state(kind);
    let unconstrained_after = client_state_unconstrained_after(kind, before);
    let current = state.frontend().window_geometry_target(window);
    let (target, fullscreen_output) = if entering {
        let Some((target, fullscreen_output)) = resolve_entering_client_state_target(
            state,
            window,
            &request,
            kind,
            current,
        ) else {
            return false;
        };
        (Some(target), fullscreen_output)
    } else {
        (None, None)
    };

    if !before.fullscreen
        && !before.maximized
        && entering
        && managed.can_store_client_restore()
        && current.size.w > 0
        && current.size.h > 0
    {
        store_client_restore_geometry(state, &root, current);
    }
    let restore = if !entering && unconstrained_after {
        state
            .frontend_mut()
            .take_restore_geometry(&root.id())
            .map(bound_geometry_size)
    } else {
        None
    };

    let target_size = target.or(restore).map(|geometry| geometry.size);
    if !managed.prepare_client_state_request(kind, target_size, fullscreen_output) {
        return false;
    }

    apply_client_state_geometry(state, window, target, restore, unconstrained_after);
    #[cfg(feature = "flutter")]
    publish_client_state_to_shell(state, window);
    state.scene_sync.mark_dirty();
    true
}

/// Common admission gate for protocol-initiated move and resize grabs.
pub(super) fn managed_client_grab_allowed(state: &RuntimeState, window: &Window) -> bool {
    let Some(facts) = ManagedWindow::new(window).map(|window| window.facts()) else {
        return false;
    };
    if facts.override_redirect
        || facts.client_state.fullscreen
        || facts.client_state.maximized
    {
        return false;
    }
    #[cfg(feature = "flutter")]
    if state.wayland.as_ref().is_some_and(|frontend| {
        frontend.window_shell_fullscreen_locked(window)
            || frontend.exact_window_geometry(window).is_some()
    }) {
        return false;
    }
    true
}

#[cfg(feature = "flutter")]
pub(super) fn apply_managed_minimize(
    state: &mut RuntimeState,
    window: &Window,
    minimized: bool,
) -> bool {
    let Some(managed) = ManagedWindow::new(window) else {
        return false;
    };
    let Some((root, covered)) = state.wayland.as_ref().and_then(|frontend| {
        Some((
            frontend.window_root_surface(window)?,
            frontend.window_covered(window),
        ))
    }) else {
        return false;
    };
    managed.prepare_minimized(minimized, covered);
    state
        .frontend_mut()
        .set_surface_minimized(root.id(), minimized);
    if minimized {
        release_window_focus(state, window);
        queue_window_action_for_window(state, window, WindowAction::Minimize);
    } else {
        queue_window_action_for_window(state, window, WindowAction::Restore);
    }
    state.scene_sync.mark_dirty();
    true
}

/// Finalize the window side of a committed output-membership change.
///
/// KMS calls this only after retired CRTCs are dark and after replacement
/// Flutter startup can no longer fail. Keeping it separate from
/// `update_topology` also leaves rollback free to restore the untouched layout
/// trees when publication or engine startup fails.
#[cfg(feature = "flutter")]
pub(crate) fn finalize_topology_window_reconciliation(
    state: &mut RuntimeState,
    reconciliation: super::topology::TopologyWindowReconciliation,
) {
    for (window_id, output) in reconciliation.windows_to_return {
        if let Ok(monitor_id) = i64::try_from(output.0) {
            move_window_between_phone_and_desk(state, window_id, monitor_id, false);
        }
    }
    if !reconciliation.layout_membership_changed {
        return;
    }

    let mut changed = false;
    for window_id in reconciliation.windows_to_minimize {
        let local = state
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.is_local_flutter_window(window_id));
        if local {
            let frontend = state.frontend_mut();
            if frontend.focused_local_flutter_window() == Some(window_id) {
                frontend.clear_local_flutter_focus();
            }
            changed |= frontend.set_local_flutter_window_minimized(window_id, true);
            continue;
        }

        let Some(window) = state
            .wayland
            .as_ref()
            .and_then(|frontend| frontend.window_for_id(window_id))
        else {
            continue;
        };
        let Some(root) = state
            .wayland
            .as_ref()
            .and_then(|frontend| frontend.window_root_surface(&window))
        else {
            continue;
        };
        if let Some(managed) = ManagedWindow::new(&window) {
            managed.prepare_suspended(true);
        }
        let frontend = state.frontend_mut();
        changed |= frontend.set_surface_minimized(root.id(), true);
        release_window_focus(state, &window);
    }

    changed |= state
        .wayland
        .as_mut()
        .is_some_and(WaylandFrontend::arrange_phone_windows);
    if changed {
        state.scene_sync.mark_dirty();
    }
}

#[cfg(all(test, feature = "flutter"))]
mod tests {
    use smithay::utils::{Logical, Point, Rectangle, Size};

    use super::{
        ShellFrame, authoritative_geometry_rejects_configure, configured_window_size,
        maximized_shell_content_geometry, shell_content_geometry,
    };

    #[cfg(feature = "flutter")]
    #[test]
    fn only_the_calls_ringer_counts_as_one() {
        let ringer = |exe: &str| super::names_calls_ringer(std::path::Path::new(exe));
        assert!(ringer("/usr/bin/calls-ringer"));
        assert!(ringer("/usr/bin/calls-ringer (deleted)"));
        assert!(!ringer("/usr/bin/larks-calls"));
        assert!(!ringer("/opt/not-calls-ringer"));
        assert!(!ringer("/"));
    }

    fn rect(x: i32, y: i32, width: i32, height: i32) -> Rectangle<i32, Logical> {
        Rectangle::new(Point::from((x, y)), Size::from((width, height)))
    }

    #[test]
    fn managed_layout_accepts_shell_fullscreen_geometry() {
        let tile = rect(10, 10, 940, 1040);
        let fullscreen = rect(0, 0, 1920, 1080);

        assert!(authoritative_geometry_rejects_configure(
            true, tile, fullscreen
        ));
        assert!(!authoritative_geometry_rejects_configure(true, tile, tile));
        assert!(!authoritative_geometry_rejects_configure(
            false, tile, fullscreen
        ));
    }

    #[test]
    fn shell_fullscreen_overrides_fixed_client_size_hints() {
        let maximized = Size::<i32, Logical>::from((2542, 1397));
        let fullscreen = Size::<i32, Logical>::from((2560, 1440));

        assert_eq!(
            configured_window_size(fullscreen, maximized, maximized, false),
            maximized,
        );
        assert_eq!(
            configured_window_size(fullscreen, maximized, maximized, true),
            fullscreen,
        );
    }

    #[test]
    fn managed_layout_overrides_fixed_client_size_hints() {
        let client_fixed = Size::<i32, Logical>::from((2280, 1397));
        let tile = Size::<i32, Logical>::from((1265, 1397));

        assert_eq!(
            configured_window_size(tile, client_fixed, client_fixed, false),
            client_fixed,
        );
        assert_eq!(
            configured_window_size(tile, client_fixed, client_fixed, true),
            tile,
        );
    }

    #[test]
    fn a_maximized_window_takes_the_room_of_its_border() {
        let frame = rect(8, 40, 1904, 1032);

        assert_eq!(
            maximized_shell_content_geometry(frame, ShellFrame::Border),
            frame
        );
        assert_eq!(
            maximized_shell_content_geometry(frame, ShellFrame::None),
            frame
        );
    }

    #[test]
    fn a_title_bar_keeps_its_room_above_the_window() {
        let frame = rect(0, 0, 1920, 1012);
        assert_eq!(
            shell_content_geometry(frame, ShellFrame::TitleBar),
            rect(1, 40, 1918, 971),
        );
        // Maximized, only the bar stays.
        assert_eq!(
            maximized_shell_content_geometry(frame, ShellFrame::TitleBar),
            rect(0, 40, 1920, 972),
        );
        assert_eq!(
            shell_content_geometry(frame, ShellFrame::TitleBar.without_title_bar()),
            rect(1, 1, 1918, 1010),
        );
    }

    #[test]
    fn two_halves_fill_the_room_windows_have() {
        use super::{SnapSide, half_of};
        let area = rect(608, 0, 1921, 1012);
        assert_eq!(half_of(area, SnapSide::Left), rect(608, 0, 960, 1012));
        assert_eq!(half_of(area, SnapSide::Right), rect(1568, 0, 961, 1012));
    }

    #[test]
    fn a_window_that_opened_snapped_gets_a_size_of_its_own() {
        use super::restore_beside_half;
        let area = rect(608, 0, 1920, 1012);
        let half = rect(609, 40, 958, 971);
        let own = rect(900, 100, 600, 700);
        assert_eq!(restore_beside_half(own, half, area), own);
        assert_eq!(
            restore_beside_half(half, half, area),
            rect(1040, 152, 1056, 708)
        );
    }

    #[test]
    fn a_dragged_window_snaps_at_the_sides_and_the_top_edge() {
        use super::{SnapSide, SnapZone, snap_zone_at};
        let desk = rect(608, 0, 1920, 1080);
        let at = |x: f64, y: f64| snap_zone_at(desk, (x, y).into());
        assert_eq!(at(610.0, 500.0), Some(SnapZone::Half(SnapSide::Left)));
        assert_eq!(at(2527.0, 2.0), Some(SnapZone::Half(SnapSide::Right)));
        assert_eq!(at(1500.0, 3.0), Some(SnapZone::Maximize));
        // Holding a title bar at the top is not dropping on the edge.
        assert_eq!(at(1500.0, 20.0), None);
        // Past the edge is the phone.
        assert_eq!(at(600.0, 500.0), None);
    }

    #[test]
    fn a_maximized_window_dragged_off_stays_under_the_pointer() {
        let maximized = rect(608, 40, 1920, 972);
        let normal = Size::from((800, 600));
        // Three quarters along the bar, three quarters along the smaller one.
        assert_eq!(
            super::dragged_off_maximized(maximized, normal, (2048.0, 20.0).into()),
            rect(1448, 40, 800, 600),
        );
        assert_eq!(
            super::dragged_off_maximized(maximized, normal, (608.0, 20.0).into()),
            rect(608, 40, 800, 600),
        );
    }
}
