//! Display-power request collection, idle policy, and atomic KMS transitions.

use super::kms_render::output_plane_state;
use super::*;

pub(super) fn collect_output_power_requests(events: &mut RuntimeState) {
    let requests = events
        .wayland
        .as_mut()
        .map(wayland_frontend::WaylandFrontend::take_output_power_requests)
        .unwrap_or_default();
    for request in requests {
        #[cfg(feature = "flutter")]
        events
            .idle_policy
            .note_external_power_request(request.output, request.powered);
        if request.powered {
            events.ambient_display.client_off.remove(&request.output);
        } else {
            events.ambient_display.client_off.insert(request.output);
        }
        events
            .output_power_requests
            .insert(request.output, request.powered);
    }
}

#[derive(Debug, Default)]
pub(super) struct DpmsTopologyGuard {
    parked_outputs: BTreeSet<OutputId>,
    waking_outputs: BTreeSet<OutputId>,
    wake_grace_until: Option<Instant>,
    deferred_removal: bool,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) struct DeferredDpmsTopology {
    pub(super) missing_outputs: usize,
    pub(super) grace_until: Option<Instant>,
    pub(super) first_observation: bool,
}

impl DpmsTopologyGuard {
    pub(super) fn note_powered_off(&mut self, output: OutputId) {
        self.waking_outputs.remove(&output);
        self.parked_outputs.insert(output);
        if self.waking_outputs.is_empty() {
            self.wake_grace_until = None;
        }
    }

    pub(super) fn note_wake(&mut self, output: OutputId, now: Instant) {
        self.parked_outputs.remove(&output);
        self.waking_outputs.insert(output);
        self.wake_grace_until = Some(now + DPMS_WAKE_TOPOLOGY_GRACE);
    }

    pub(super) fn defer_missing_outputs(
        &mut self,
        now: Instant,
        current: impl IntoIterator<Item = OutputId>,
        observed: impl IntoIterator<Item = OutputId>,
    ) -> Option<DeferredDpmsTopology> {
        self.expire_wake_grace(now);
        let current = current.into_iter().collect::<BTreeSet<_>>();
        let observed = observed.into_iter().collect::<BTreeSet<_>>();
        let missing = current
            .iter()
            .copied()
            .filter(|output| !observed.contains(output))
            .collect::<Vec<_>>();

        if missing.is_empty() {
            // A connector can briefly report connected before another link
            // training event makes it disappear. Keep the output eligible for
            // debounce through the complete wake interval, but cancel any
            // pending removal now that the expected topology was observed.
            self.deferred_removal = false;
            return None;
        }
        if observed.iter().any(|output| !current.contains(output))
            || missing.iter().any(|output| {
                !self.parked_outputs.contains(output) && !self.waking_outputs.contains(output)
            })
        {
            self.cancel();
            return None;
        }

        let grace_until = missing
            .iter()
            .any(|output| self.waking_outputs.contains(output))
            .then_some(self.wake_grace_until)
            .flatten();
        let first_observation = !std::mem::replace(&mut self.deferred_removal, true);
        Some(DeferredDpmsTopology {
            missing_outputs: missing.len(),
            grace_until,
            first_observation,
        })
    }

    pub(super) fn service_deadline(&mut self, now: Instant) -> bool {
        if self.wake_grace_until.is_none_or(|deadline| now < deadline) {
            return false;
        }
        self.waking_outputs.clear();
        self.wake_grace_until = None;
        std::mem::take(&mut self.deferred_removal)
    }

    pub(super) fn limit_dispatch_timeout(&self, now: Instant, timeout: Duration) -> Duration {
        if !self.deferred_removal {
            return timeout;
        }
        self.wake_grace_until.map_or(timeout, |deadline| {
            timeout.min(deadline.saturating_duration_since(now))
        })
    }

    pub(super) fn cancel(&mut self) {
        *self = Self::default();
    }

    fn expire_wake_grace(&mut self, now: Instant) {
        if self
            .wake_grace_until
            .is_some_and(|deadline| now >= deadline)
        {
            self.waking_outputs.clear();
            self.wake_grace_until = None;
            self.deferred_removal = false;
        }
    }
}

/// Whether a double tap on the dark screen turns it on ("Tap to wake").
static TAP_TO_WAKE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(true);

/// Whether the screen saver shows while the phone charges.
static SCREEN_SAVER: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// The shell keeps the screen from timing out, for the game in front.
static SCREEN_HELD: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Whether the wake key asks the proximity sensor first ("Prevent accidental
/// wake-up").
static CHECK_COVERED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Whether the screen turns off soon after the phone is laid on it.
static FACE_DOWN: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(true);

/// Whether the charger coming or going lights the screen ("Wake on plug").
static WAKE_ON_PLUG: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// A cable was connected or disconnected since the last frame.
static PLUGGED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Takes the settings as they are now. The defaults are EvolutionX's, but for
/// Tap to wake, which Larks had before its switch.
pub(super) fn follow(document: &serde_json::Map<String, serde_json::Value>) {
    let display = document.get("display");
    for (key, default, setting) in [
        ("tapToWake", true, &TAP_TO_WAKE),
        ("screenSaver", false, &SCREEN_SAVER),
        ("preventAccidentalWake", false, &CHECK_COVERED),
        ("faceDownDetection", true, &FACE_DOWN),
        ("wakeOnPlug", false, &WAKE_ON_PLUG),
    ] {
        let on = display
            .and_then(|display| display.get(key))
            .and_then(serde_json::Value::as_bool)
            .unwrap_or(default);
        setting.store(on, std::sync::atomic::Ordering::Relaxed);
    }
}

#[cfg(feature = "flutter")]
pub(super) fn face_down_detection() -> bool {
    FACE_DOWN.load(std::sync::atomic::Ordering::Relaxed)
}

/// The phone was connected to a cable or taken off it; called from the
/// charger's thread.
pub(super) fn note_plugged() {
    if WAKE_ON_PLUG.load(std::sync::atomic::Ordering::Relaxed) {
        PLUGGED.store(true, std::sync::atomic::Ordering::Release);
        loop_wake::wake();
    }
}

/// Whether KEY_WAKEUP from the device named `device` may wake: the touch
/// controller's gestures only with the setting on.
#[cfg(feature = "flutter")]
pub(super) fn wakes(device: &str) -> bool {
    !device.ends_with("_gesture") || TAP_TO_WAKE.load(std::sync::atomic::Ordering::Relaxed)
}

/// KEY_WAKEUP, such as a touch controller's double tap, is a key press that
/// also lights the built-in panel, even beside a desk where other keys leave
/// it dark. It never turns a lit panel off and never unlocks.
#[cfg(feature = "flutter")]
pub(super) fn synchronize_wake_key(scanouts: &[Scanout], events: &mut RuntimeState) {
    let pressed = std::mem::take(&mut events.wake_key_pressed);
    let confirmed = std::mem::take(&mut events.wake_key_confirmed);
    if !pressed && !confirmed {
        return;
    }
    let panel = dark_panel(scanouts, events);
    if !confirmed && panel.is_some() && CHECK_COVERED.load(std::sync::atomic::Ordering::Relaxed) {
        if events.wake_question.is_some() {
            return;
        }
        if let Some(sensors) = events.screen_sensors.as_mut() {
            events.wake_question = Some(sensors.ask_covered());
            return;
        }
    }
    events.note_user_activity();
    let Some(panel) = panel else {
        return;
    };
    wake_panel(panel, events);
    info!(output = %panel.output.name, "wake key requested display wake");
}

/// "Wake on plug": the charger coming or going lights the dark panel and ends
/// the screen saver. The always-on display stays, as on Android.
#[cfg(feature = "flutter")]
pub(super) fn synchronize_power_source(scanouts: &[Scanout], events: &mut RuntimeState) {
    if !PLUGGED.swap(false, std::sync::atomic::Ordering::AcqRel) {
        return;
    }
    let Some(always_on) = events
        .wayland
        .as_ref()
        .filter(|frontend| frontend.mobile_shell())
        .map(|frontend| frontend.settings.always_on_display())
    else {
        return;
    };
    match dark_panel(scanouts, events) {
        // Nor does a call's screen light up at the ear.
        Some(panel)
            if always_on || events.ambient_display.client_off.contains(&panel.output.id) => {}
        Some(panel) => {
            wake_panel(panel, events);
            info!(output = %panel.output.name, "power source changed: display wake");
        }
        None if events.idle_policy.saver_showing() => events.note_user_activity(),
        None => {}
    }
}

/// The built-in panel, if it is dark.
#[cfg(feature = "flutter")]
fn dark_panel<'a>(scanouts: &'a [Scanout], events: &RuntimeState) -> Option<&'a Scanout> {
    scanouts
        .iter()
        .find(|scanout| output_policy::is_internal_panel(&scanout.output.name))
        .filter(|scanout| {
            let output = scanout.output.id;
            let powered = events
                .output_power_requests
                .get(&output)
                .copied()
                .unwrap_or(scanout.powered);
            !powered || events.fingerprint.exclusive_for(output)
        })
}

#[cfg(feature = "flutter")]
fn wake_panel(panel: &Scanout, events: &mut RuntimeState) {
    events.fingerprint.independent_wake();
    let request = events
        .idle_policy
        .wake_output_now(panel.output.id, Instant::now());
    events.queue_idle_power_requests([request]);
}

#[cfg(feature = "flutter")]
/// Tells the idle policy whether a desk shares the session with the phone,
/// and locks if the phone's panel is left dark and alone.
#[cfg(feature = "flutter")]
fn synchronize_phone_with_desk(events: &mut RuntimeState, now: Instant) {
    let phone = events
        .wayland
        .as_ref()
        .and_then(wayland_frontend::WaylandFrontend::phone_beside_desk);
    if !events.idle_policy.set_phone_with_desk(phone, now) {
        return;
    }
    if let Some(authentication) = events.authentication.as_ref() {
        if authentication.lock_automatically() {
            synchronize_authentication_boundary(events);
            info!("locked the session: the desk left and the phone is dark");
        }
    } else {
        warn!("could not lock after the desk left: authentication is unavailable");
    }
}

/// Does what a gesture was given to do (PhoneWindowManager's
/// performKeyAction), with its haptic.
#[cfg(feature = "flutter")]
fn synchronize_gesture_action(scanouts: &[Scanout], events: &mut RuntimeState) {
    use crate::gesture_actions::Action;
    let Some(action) = events.pending_gesture_action.take() else {
        return;
    };
    match action {
        Action::Camera => events.queue_shell_action(wire::ShellAction::OpenCamera, None),
        Action::Shell(number) => {
            events.queue_shell_action(wire::ShellAction::Run(number), None);
        }
        Action::Screenshot => events.screenshot_requested = true,
        Action::PartialScreenshot => request_partial_screenshot(scanouts, events),
        Action::Torch => crate::button_actions::toggle_torch(),
        Action::ScreenOff => {
            let phone = events.idle_policy.phone_output();
            if power_button_screen_lit(phone, scanouts, events) {
                toggle_screen(scanouts, events);
            }
        }
    }
    if let Some(authentication) = events.authentication.as_ref() {
        authentication.haptic_feedback(crate::haptics::Kind::HeavyClick);
    }
    info!(?action, "a gesture did what it was given");
}

fn request_partial_screenshot(scanouts: &[Scanout], events: &mut RuntimeState) {
    let panel = scanouts
        .iter()
        .find(|scanout| output_policy::is_internal_panel(&scanout.output.name))
        .and_then(|scanout| i64::try_from(scanout.output.id.0).ok());
    events.request_screenshot_selection(panel);
}

pub(super) fn synchronize_power_button(scanouts: &[Scanout], events: &mut RuntimeState) {
    #[cfg(feature = "flutter")]
    synchronize_gesture_action(scanouts, events);
    match events.power_button.take_screenshot(
        crate::button_actions::partial_screenshot(),
        Instant::now(),
    ) {
        Some(idle_policy::ChordScreenshot::Whole) => events.screenshot_requested = true,
        Some(idle_policy::ChordScreenshot::Part) => request_partial_screenshot(scanouts, events),
        None => {}
    }
    #[cfg(feature = "flutter")]
    synchronize_phone_with_desk(events, Instant::now());
    let phone = events.idle_policy.phone_output();
    // In the mobile shell a lit screen goes dark on release, so Volume Down
    // can still make the press a screenshot. A dark screen wakes at once.
    let mobile = events
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.mobile_shell());
    let lit = power_button_screen_lit(phone, scanouts, events);
    let (pressed, twice) = (
        events.power_button.take_press(),
        events.power_button.take_double_press(),
    );
    if mobile && twice && crate::button_actions::double_press_camera() {
        // The first press may have turned the screen off already.
        events.power_button.swallow();
        if !lit {
            toggle_screen(scanouts, events);
        }
        events.queue_shell_action(wire::ShellAction::OpenCamera, None);
        info!("power button pressed twice: camera");
        return;
    }
    if mobile && lit && pressed && crate::button_actions::end_call() {
        events.power_button.swallow();
        info!("power button ends the call");
        return;
    }
    // "Long press for torch": with the screen dark, or the torch on, a long
    // press is the torch's, so a short one waits for its release.
    let torch = mobile
        && events.power_button.holding()
        && crate::button_actions::torch_long_press()
        && (!lit || crate::button_actions::torch_lit());
    if torch && events.power_button.take_hold(Instant::now()) {
        crate::button_actions::toggle_torch();
        if let Some(authentication) = events.authentication.as_ref() {
            authentication.haptic_feedback(crate::haptics::Kind::Tick);
        }
        return;
    }
    // Held on a lit phone, Power asks for the shell's power menu instead of
    // turning the screen off. The shell decides whether to show it while
    // locked (lockScreen.powerMenuOnLockScreen).
    #[cfg(feature = "flutter")]
    if mobile && lit && events.power_button.take_hold(Instant::now()) {
        events.queue_shell_action(wire::ShellAction::PowerMenu, None);
        info!("power button held: power menu");
        return;
    }
    // A lit screen going dark also locks, so with a double press for the
    // camera it first waits to see that no second press comes.
    if mobile
        && lit
        && crate::button_actions::double_press_camera()
        && events.power_button.awaits_second_press(Instant::now())
    {
        return;
    }
    if !events.power_button.take_toggle(mobile && (lit || torch)) {
        return;
    }
    let action = events.idle_policy.power_button_action();
    if action != idle_policy::PowerButtonAction::Dpms {
        if events
            .system_controls
            .as_ref()
            .is_some_and(|controls| controls.power_button_action(action))
        {
            info!(?action, "power button requested system power action");
        } else {
            warn!(?action, "could not request power-button system action");
        }
        return;
    }
    toggle_screen(scanouts, events);
    info!("power button requested compositor-owned display power toggle");
}

/// Whether the screen the power button turns off is lit. An output lit only
/// to draw the always-on clock counts as dark. Beside a desk the button
/// belongs to the phone's panel alone.
fn power_button_screen_lit(
    phone: Option<OutputId>,
    scanouts: &[Scanout],
    events: &RuntimeState,
) -> bool {
    scanouts
        .iter()
        .filter(|scanout| phone.is_none_or(|phone| scanout.output.id == phone))
        .any(|scanout| {
            events
                .output_power_requests
                .get(&scanout.output.id)
                .copied()
                .unwrap_or(scanout.powered)
                && !events.ambient_display.refreshing(scanout.output.id)
                && !events
                    .ambient_display
                    .is_screen_off_holding(scanout.output.id)
        })
}

/// Turns the screen off or on as the power button does.
fn toggle_screen(scanouts: &[Scanout], events: &mut RuntimeState) {
    events.fingerprint.independent_wake();
    // Queued requests are the effective state until the atomic KMS gate runs.
    let outputs = scanouts
        .iter()
        .map(|scanout| {
            let output = scanout.output.id;
            (
                output,
                events
                    .output_power_requests
                    .get(&output)
                    .copied()
                    .unwrap_or(scanout.powered)
                    && !events.ambient_display.refreshing(output)
                    && !events.ambient_display.is_screen_off_holding(output),
            )
        })
        .collect::<Vec<_>>();
    let actions = events.idle_policy.toggle_now(outputs, Instant::now());
    if actions.lock {
        let defer_for_screen_off = events.wayland.as_ref().is_some_and(|frontend| {
            frontend.mobile_shell() && !frontend.settings.always_on_display()
        });
        if defer_for_screen_off {
            events.ambient_display.pending_lock = true;
        } else if let Some(authentication) = events.authentication.as_ref() {
            // Close the security gate before queuing DPMS off. Waking only
            // restores display power; authentication remains locked.
            if authentication.lock_automatically() {
                synchronize_authentication_boundary(events);
                info!("locked the session before power-button display off");
            }
        } else {
            warn!("could not lock on power button: authentication is unavailable");
        }
    }
    events.queue_idle_power_requests(actions.power_requests);
}

#[cfg(feature = "flutter")]
pub(super) fn synchronize_idle_dpms(scanouts: &[Scanout], events: &mut RuntimeState, now: Instant) {
    // Presentation and the always-on clock own bounded wakes and restore
    // the prior power state.
    if events.fingerprint.active() || events.ambient_display.refresh_under_way() {
        return;
    }
    synchronize_phone_with_desk(events, now);
    if let Some(phone) = events.idle_policy.phone_output() {
        let inhibited = screen_held() | events.frontend_mut().phone_idle_inhibited();
        let powered = scanouts
            .iter()
            .any(|scanout| scanout.output.id == phone && scanout.powered);
        if let Some(request) = events.idle_policy.evaluate_phone(now, inhibited, powered) {
            events.queue_idle_power_requests([request]);
            info!("turned the phone's idle panel off beside the desk");
        }
    }
    let any_powered = scanouts.iter().any(|scanout| scanout.powered);
    if let Some(authentication) = events.authentication.as_ref() {
        authentication.set_display_powered(any_powered);
    }
    let locked_screen = events
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.mobile_shell())
        && events.idle_policy.phone_output().is_none()
        && events
            .authentication
            .as_ref()
            .is_some_and(|authentication| authentication.locked());
    events.idle_policy.set_locked_screen(locked_screen);
    let saver = SCREEN_SAVER.load(std::sync::atomic::Ordering::Relaxed)
        && system_sound::charging()
        && events
            .wayland
            .as_ref()
            .is_some_and(|frontend| frontend.mobile_shell());
    events.idle_policy.allow_saver(saver);
    let inhibited = screen_held() | events.frontend_mut().idle_inhibited();
    let idle_policy::IdlePolicyActions {
        power_requests,
        lock,
        suspend,
    } = events.idle_policy.evaluate(
        now,
        inhibited,
        scanouts
            .iter()
            .map(|scanout| (scanout.output.id, scanout.powered)),
    );
    if let Some(dim) = events.idle_policy.take_dim_transition()
        && let Some(controls) = &events.system_controls
    {
        let toward = if dim {
            system_controls::BrightnessFade::DimFraction {
                factor: 0.45,
                floor: 0.03,
                duration: Duration::from_millis(300),
            }
        } else {
            system_controls::BrightnessFade::Restore {
                duration: Duration::from_millis(150),
            }
        };
        for scanout in scanouts {
            if !dim || scanout.powered {
                controls.fade_brightness(scanout.output.name.clone(), toward);
            }
        }
    }
    events.queue_idle_power_requests(power_requests);
    if lock {
        if let Some(authentication) = events.authentication.as_ref() {
            if authentication.lock_automatically() {
                info!("locked the session after inactivity");
            }
        } else {
            warn!("could not lock the session after inactivity: authentication is unavailable");
        }
    }
    if suspend {
        if events
            .system_controls
            .as_ref()
            .is_some_and(system_controls::SystemControls::suspend)
        {
            info!("requested system suspend after inactivity");
        } else {
            warn!("could not request system suspend after inactivity");
        }
    }
}

#[cfg(feature = "flutter")]
pub(super) fn synchronize_idle_dpms_configuration(
    runtime: &mut flutter_runtime::FlutterRuntime,
    events: &mut RuntimeState,
) {
    let Some(mut configuration) = runtime.take_idle_policy() else {
        return;
    };
    // A phone's power button turns the screen off and on; it is pressed far
    // too often to suspend or power off.
    if events
        .wayland
        .as_ref()
        .is_some_and(|frontend| frontend.mobile_shell())
    {
        configuration.power_button_action = idle_policy::PowerButtonAction::Dpms;
    }
    if events
        .system_controls
        .as_ref()
        .is_none_or(|controls| !controls.set_suspend_mode(configuration.suspend_mode))
    {
        warn!("could not synchronize the selected suspend mode");
    }
    let requests = events.idle_policy.configure(configuration, Instant::now());
    events.queue_idle_power_requests(requests);
    info!(
        lock_timeout_seconds = configuration.lock_timeout.map(|timeout| timeout.as_secs()),
        dpms_timeout_seconds = configuration.dpms_timeout.map(|timeout| timeout.as_secs()),
        suspend_timeout_seconds = configuration
            .suspend_timeout
            .map(|timeout| timeout.as_secs()),
        suspend_mode = configuration
            .suspend_mode
            .kernel_value()
            .unwrap_or("system-default"),
        power_button_action = ?configuration.power_button_action,
        "configured automatic inactivity policy"
    );
}

#[cfg(feature = "flutter")]
pub(super) fn hold_screen(held: bool) {
    if SCREEN_HELD.swap(held, std::sync::atomic::Ordering::Relaxed) != held {
        info!(held, "screen timeout held for a game");
    }
}

#[cfg(feature = "flutter")]
fn screen_held() -> bool {
    SCREEN_HELD.load(std::sync::atomic::Ordering::Relaxed)
}

#[cfg(feature = "flutter")]
pub(super) fn synchronize_requested_display_power(
    runtime: &mut flutter_runtime::FlutterRuntime,
    scanouts: &[Scanout],
    events: &mut RuntimeState,
) {
    match runtime.take_display_power_request() {
        None | Some(idle_policy::DisplayPowerRequest::Hold(_)) => {}
        Some(idle_policy::DisplayPowerRequest::Off) => {
            // A double tap to sleep is the power button pressed on a lit
            // screen: beside a desk it turns off the phone's panel alone.
            synchronize_phone_with_desk(events, Instant::now());
            let phone = events.idle_policy.phone_output();
            if power_button_screen_lit(phone, scanouts, events) {
                toggle_screen(scanouts, events);
                info!("shell turned the screen off as the power button does");
            }
        }
        Some(idle_policy::DisplayPowerRequest::On) => {
            // The idle timer starts again, so the screen stays on for the
            // usual timeout; clients are not told of user activity.
            let requests = events.idle_policy.note_activity(Instant::now());
            events.queue_idle_power_requests(requests);
            info!("requested compositor-owned display power-on");
        }
    }
}

#[cfg(feature = "flutter")]
pub(super) fn apply_output_power_requests(
    runtime: &mut flutter_runtime::FlutterRuntime,
    scheduler: &mut output_scheduler::OutputScheduler,
    swapchain: &mut RenderSwapchains,
    scanouts: &mut [Scanout],
    events: &mut RuntimeState,
) -> Result<bool, Box<dyn Error>> {
    let requests = std::mem::take(&mut events.output_power_requests);
    let mut deferred = BTreeMap::new();
    let mut power_off = Vec::new();
    let mut power_on = Vec::new();
    let mut power_changed = false;

    for (output, powered) in requests {
        let Some(scanout_index) = scanouts
            .iter()
            .position(|scanout| scanout.output.id == output)
        else {
            events
                .idle_policy
                .note_power_failure(output, Instant::now());
            events.frontend_mut().fail_output_power(output);
            continue;
        };
        let current = scanouts[scanout_index].powered;
        if current == powered {
            if powered {
                scheduler.cancel_power_off(output, scanouts);
            }
            if !powered || !scheduler.power_on_pending(output) {
                let announce = !events.ambient_display.refreshing(output);
                events
                    .frontend_mut()
                    .output_power_applied(output, powered, announce);
            }
            continue;
        }

        if powered {
            power_on.push((output, scanout_index));
        } else {
            power_off.push((output, scanout_index));
        }
    }

    // Stop every affected pipeline before disabling any CRTC. This is real
    // DRM DPMS: `clear()` turns off the connector, CRTC, and planes. Like
    // Niri, wake does not recommit this parked framebuffer. The output is
    // re-enabled only after Flutter produces a fresh frame below.
    let mut waiting_for_power_off = false;
    for &(output, _) in &power_off {
        waiting_for_power_off |= scheduler.begin_power_off(runtime, output, scanouts)?;
    }
    if waiting_for_power_off {
        deferred.extend(power_off.iter().map(|(output, _)| (*output, false)));
    } else if !power_off.is_empty() {
        let mut targets = Vec::with_capacity(power_off.len());
        for &(output, scanout_index) in &power_off {
            let framebuffer_index = scheduler
                .scanning_framebuffer_index(output, scanouts)
                .ok_or("DPMS power-off output has no scheduler framebuffer")?;
            targets.push((output, scanout_index, framebuffer_index));
        }

        let mut cleared = Vec::with_capacity(targets.len());
        let mut failure = None;
        for &(output, scanout_index, framebuffer_index) in &targets {
            match scanouts[scanout_index].surface.clear() {
                Ok(()) => cleared.push((output, scanout_index, framebuffer_index)),
                Err(error) => {
                    failure = Some((scanout_index, error.to_string()));
                    break;
                }
            }
        }

        if let Some((failed_index, error)) = failure {
            let mut rollback_failures = Vec::new();
            for &(output, scanout_index, framebuffer_index) in &cleared {
                let pool = swapchain
                    .outputs()
                    .and_then(|outputs| outputs.for_output(output))
                    .ok_or("DPMS rollback output has no physical buffer pool")?;
                let framebuffer = pool
                    .buffers
                    .get(framebuffer_index)
                    .ok_or("DPMS rollback framebuffer exceeds its output pool")?
                    .framebuffer();
                let state = output_plane_state(&scanouts[scanout_index], framebuffer, pool.size);
                let restore = scanouts[scanout_index]
                    .surface
                    .test_state([state.clone()], true)
                    .and_then(|()| scanouts[scanout_index].surface.commit([state], false));
                if let Err(rollback_error) = restore {
                    rollback_failures.push(format!(
                        "{}: {rollback_error}",
                        scanouts[scanout_index].output.name
                    ));
                }
            }
            for &(output, _) in &power_off {
                scheduler.cancel_power_off(output, scanouts);
                events
                    .idle_policy
                    .note_power_failure(output, Instant::now());
                events.frontend_mut().fail_output_power(output);
            }
            warn!(
                output = scanouts[failed_index].output.name,
                %error,
                restored_outputs = cleared.len(),
                requested_outputs = power_off.len(),
                "aborted compositor-owned display power-off batch"
            );
            if !rollback_failures.is_empty() {
                events.kms_presentation_recovery_requested = true;
                warn!(
                    failures = rollback_failures.join("; "),
                    "DPMS power-off rollback needs in-session KMS recovery"
                );
            }
        } else {
            for &(output, scanout_index, _) in &targets {
                scheduler.power_off(runtime, output, scanouts)?;
                scanouts[scanout_index].powered = false;
                events.dpms_topology.note_powered_off(output);
                power_changed = true;
                events.output_control_dirty = true;
                events.pending.remove(&scanouts[scanout_index].output.crtc);
                info!(
                    output = scanouts[scanout_index].output.name,
                    "powered off KMS output through DRM DPMS"
                );
                let announce = !events.ambient_display.refreshing(output);
                events
                    .frontend_mut()
                    .output_power_applied(output, false, announce);
                // A finger on the glass as a client blanks the output, such
                // as at the ear: its lift is dropped while dark, and without
                // this the UI waits for it forever.
                if events.ambient_display.client_off.contains(&output) {
                    wayland_frontend::reset_all_input_devices(events);
                }
            }
        }
    }

    if !power_on.is_empty() {
        // Resume Flutter to build the lock UI, but KMS remains off until a
        // frame tagged after its layout acknowledgement passes the wake gate.
        runtime.prepare_locked_wake()?;
        for &(output, scanout_index) in &power_on {
            let framebuffer_index = scheduler
                .stable_framebuffer_index(output)
                .ok_or("DPMS wake output has no parked framebuffer")?;
            scheduler.power_on(
                runtime,
                scanout_index,
                framebuffer_index,
                scanouts,
                swapchain
                    .outputs()
                    .ok_or("DPMS wake has no physical output pools")?,
            )?;
            scanouts[scanout_index].powered = true;
            events.dpms_topology.note_wake(output, Instant::now());
            events.topology_dirty = true;
            power_changed = true;
            events.output_control_dirty = true;
            info!(
                output = scanouts[scanout_index].output.name,
                "queued a fresh frame to power on the KMS output"
            );
        }
    }

    runtime.set_outputs_visible(scanouts.iter().any(|scanout| scanout.powered))?;
    events.output_power_requests = deferred;
    Ok(power_changed)
}

#[cfg(test)]
#[path = "dpms/tests.rs"]
mod tests;
