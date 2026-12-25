//! Compositor-owned inactivity policy for locking, display power, and suspend.
//!
//! Flutter publishes one bounded, versioned configuration packet. Physical
//! input and visible Wayland idle inhibitors remain native concerns, so the
//! policy keeps working while the shell is busy, restarting, or all outputs
//! are powered down.

use std::collections::BTreeSet;
use std::error::Error;
use std::ffi::CStr;
use std::fmt;
use std::time::{Duration, Instant};

use larks_core::topology::OutputId;

pub(super) const CHANNEL: &CStr = c"larks/idle_policy";
pub(super) const DISPLAY_POWER_CHANNEL: &CStr = c"larks/display_power";

const LEGACY_PACKET_BYTES: usize = size_of::<u64>();
const PACKET_BYTES: usize = 32;
const LEGACY_CONFIGURATION_PACKET_VERSION: u8 = 1;
const SUSPEND_MODE_CONFIGURATION_PACKET_VERSION: u8 = 2;
const POWER_BUTTON_CONFIGURATION_PACKET_VERSION: u8 = 3;
const PACKET_VERSION: u8 = 4;
const LOCK_ENABLED: u8 = 1 << 0;
const DPMS_ENABLED: u8 = 1 << 1;
const SUSPEND_ENABLED: u8 = 1 << 2;
const SCREEN_OFF_LOCK_ENABLED: u8 = 1 << 3;
const ENABLED_MASK: u8 = LOCK_ENABLED | DPMS_ENABLED | SUSPEND_ENABLED;
const DISPLAY_POWER_OFF: u8 = 1;
const DISPLAY_POWER_ON: u8 = 2;
const DISPLAY_POWER_HOLD: u8 = 3;
const DISPLAY_POWER_RELEASE: u8 = 4;
const MAX_TIMEOUT: Duration = Duration::from_secs(7 * 24 * 60 * 60);
const LOCK_AFTER_DPMS_DELAY: Duration = Duration::from_secs(5);
/// AOSP `NotificationShadeWindowControllerImpl.DEFAULT_KEYGUARD_USER_ACTIVITY_TIMEOUT`:
/// while the phone is locked, the screen turns off after 10 s of inactivity
/// (or the configured display timeout if shorter).
const LOCKSCREEN_DPMS_TIMEOUT: Duration = Duration::from_secs(10);
/// AOSP `PowerManagerService`: dim before display off for up to 20% of the
/// timeout, capped at 7 s (so 2 s on the 10 s lock screen).
const MAX_DIM_DURATION: Duration = Duration::from_secs(7);
/// Input while the phone lies on its screen: someone uses it, and it stays
/// lit this long before it may turn off early again
/// (face_down_interaction_backoff_millis).
const FACE_DOWN_BACKOFF: Duration = Duration::from_secs(60);
const MIN_TIMEOUT_FOR_DIM: Duration = Duration::from_secs(5);

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) struct IdlePowerRequest {
    pub(super) output: OutputId,
    pub(super) powered: bool,
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub(super) struct IdlePolicyConfiguration {
    pub(super) lock_timeout: Option<Duration>,
    pub(super) dpms_timeout: Option<Duration>,
    pub(super) suspend_timeout: Option<Duration>,
    pub(super) suspend_mode: SuspendMode,
    pub(super) power_button_action: PowerButtonAction,
    /// How long a session stays unlocked once its screen goes dark, by the
    /// power button or by the idle timeout. None locks at once on the power
    /// button, unless idle locking is off too, and leaves idle locking to
    /// `lock_timeout`.
    pub(super) lock_after_screen_off: Option<Duration>,
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
#[repr(u8)]
pub(super) enum PowerButtonAction {
    #[default]
    Dpms = 0,
    Suspend = 1,
    Hibernate = 2,
    PowerOff = 3,
}

impl PowerButtonAction {
    fn decode(value: u8) -> Option<Self> {
        match value {
            0 => Some(Self::Dpms),
            1 => Some(Self::Suspend),
            2 => Some(Self::Hibernate),
            3 => Some(Self::PowerOff),
            _ => None,
        }
    }

    pub(super) fn logind_method(self) -> Option<&'static str> {
        match self {
            Self::Dpms => None,
            Self::Suspend => Some("Suspend"),
            Self::Hibernate => Some("Hibernate"),
            Self::PowerOff => Some("PowerOff"),
        }
    }
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
#[repr(u8)]
pub(super) enum SuspendMode {
    #[default]
    SystemDefault = 0,
    S2Idle = 1,
    Shallow = 2,
    Deep = 3,
}

impl SuspendMode {
    fn decode(value: u8) -> Option<Self> {
        match value {
            0 => Some(Self::SystemDefault),
            1 => Some(Self::S2Idle),
            2 => Some(Self::Shallow),
            3 => Some(Self::Deep),
            _ => None,
        }
    }

    pub(super) fn kernel_value(self) -> Option<&'static str> {
        match self {
            Self::SystemDefault => None,
            Self::S2Idle => Some("s2idle"),
            Self::Shallow => Some("shallow"),
            Self::Deep => Some("deep"),
        }
    }
}

#[derive(Debug, Default, Eq, PartialEq)]
pub(super) struct IdlePolicyActions {
    pub(super) power_requests: Vec<IdlePowerRequest>,
    pub(super) lock: bool,
    pub(super) suspend: bool,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum IdlePolicyPacketError {
    InvalidSize(usize),
    UnsupportedVersion(u8),
    InvalidFlags(u8),
    InvalidSuspendMode(u8),
    InvalidPowerButtonAction(u8),
    NonZeroReservedBytes,
    ZeroTimeout(&'static str),
    TimeoutTooLarge {
        action: &'static str,
        milliseconds: u64,
    },
    TimeoutAfterSuspend(&'static str),
}

impl fmt::Display for IdlePolicyPacketError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidSize(size) => write!(
                formatter,
                "idle policy packet has {size} bytes; expected {LEGACY_PACKET_BYTES} or {PACKET_BYTES}"
            ),
            Self::UnsupportedVersion(version) => {
                write!(
                    formatter,
                    "unsupported idle policy packet version {version}"
                )
            }
            Self::InvalidFlags(flags) => {
                write!(
                    formatter,
                    "idle policy packet has invalid flags {flags:#04x}"
                )
            }
            Self::InvalidSuspendMode(mode) => {
                write!(
                    formatter,
                    "idle policy packet has invalid suspend mode {mode}"
                )
            }
            Self::InvalidPowerButtonAction(action) => {
                write!(
                    formatter,
                    "idle policy packet has invalid power button action {action}"
                )
            }
            Self::NonZeroReservedBytes => {
                formatter.write_str("idle policy packet reserved bytes must be zero")
            }
            Self::ZeroTimeout(action) => {
                write!(formatter, "idle {action} timeout must be greater than zero")
            }
            Self::TimeoutTooLarge {
                action,
                milliseconds,
            } => write!(
                formatter,
                "idle {action} timeout {milliseconds} ms exceeds the seven-day limit"
            ),
            Self::TimeoutAfterSuspend(action) => write!(
                formatter,
                "idle {action} timeout must not exceed the suspend timeout"
            ),
        }
    }
}

impl Error for IdlePolicyPacketError {}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum DisplayPowerPacketError {
    InvalidPacket,
}

impl fmt::Display for DisplayPowerPacketError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("display power packet must contain a one-byte DPMS command")
    }
}

impl Error for DisplayPowerPacketError {}

/// What the shell asks of the displays.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum DisplayPowerRequest {
    /// The screen goes dark as the power button turns it off.
    Off,
    /// The dark displays light up, as an input would light them: a
    /// notification arrived.
    On,
    /// The screen does not time out until it is let go: a game in front asked
    /// for that. The power button still turns it off.
    Hold(bool),
}

pub(super) fn decode_display_power(
    packet: &[u8],
) -> Result<DisplayPowerRequest, DisplayPowerPacketError> {
    match packet {
        [DISPLAY_POWER_OFF] => Ok(DisplayPowerRequest::Off),
        [DISPLAY_POWER_ON] => Ok(DisplayPowerRequest::On),
        [DISPLAY_POWER_HOLD] => Ok(DisplayPowerRequest::Hold(true)),
        [DISPLAY_POWER_RELEASE] => Ok(DisplayPowerRequest::Hold(false)),
        _ => Err(DisplayPowerPacketError::InvalidPacket),
    }
}

pub(super) fn decode_configuration(
    packet: &[u8],
) -> Result<IdlePolicyConfiguration, IdlePolicyPacketError> {
    if packet.len() == LEGACY_PACKET_BYTES {
        let milliseconds = u64::from_le_bytes(
            packet
                .try_into()
                .expect("legacy idle policy packet size was checked"),
        );
        return Ok(IdlePolicyConfiguration {
            dpms_timeout: (milliseconds != 0)
                .then(|| decode_timeout("display power-off", milliseconds))
                .transpose()?,
            ..IdlePolicyConfiguration::default()
        });
    }
    if packet.len() != PACKET_BYTES {
        return Err(IdlePolicyPacketError::InvalidSize(packet.len()));
    }
    let mut lock_after_screen_off = None;
    let mut enabled_mask = ENABLED_MASK;
    let (suspend_mode, power_button_action) = match packet[0] {
        LEGACY_CONFIGURATION_PACKET_VERSION => {
            if packet[2..8].iter().any(|byte| *byte != 0) {
                return Err(IdlePolicyPacketError::NonZeroReservedBytes);
            }
            (SuspendMode::SystemDefault, PowerButtonAction::Dpms)
        }
        SUSPEND_MODE_CONFIGURATION_PACKET_VERSION => {
            if packet[3..8].iter().any(|byte| *byte != 0) {
                return Err(IdlePolicyPacketError::NonZeroReservedBytes);
            }
            (
                SuspendMode::decode(packet[2])
                    .ok_or(IdlePolicyPacketError::InvalidSuspendMode(packet[2]))?,
                PowerButtonAction::Dpms,
            )
        }
        POWER_BUTTON_CONFIGURATION_PACKET_VERSION => {
            if packet[4..8].iter().any(|byte| *byte != 0) {
                return Err(IdlePolicyPacketError::NonZeroReservedBytes);
            }
            (
                SuspendMode::decode(packet[2])
                    .ok_or(IdlePolicyPacketError::InvalidSuspendMode(packet[2]))?,
                PowerButtonAction::decode(packet[3])
                    .ok_or(IdlePolicyPacketError::InvalidPowerButtonAction(packet[3]))?,
            )
        }
        PACKET_VERSION => {
            enabled_mask |= SCREEN_OFF_LOCK_ENABLED;
            let milliseconds = u32::from_le_bytes(
                packet[4..8]
                    .try_into()
                    .expect("screen-off lock delay has a fixed packet width"),
            );
            if packet[1] & SCREEN_OFF_LOCK_ENABLED != 0 {
                lock_after_screen_off =
                    Some(decode_timeout("screen-off lock", u64::from(milliseconds))?);
            } else if milliseconds != 0 {
                return Err(IdlePolicyPacketError::NonZeroReservedBytes);
            }
            (
                SuspendMode::decode(packet[2])
                    .ok_or(IdlePolicyPacketError::InvalidSuspendMode(packet[2]))?,
                PowerButtonAction::decode(packet[3])
                    .ok_or(IdlePolicyPacketError::InvalidPowerButtonAction(packet[3]))?,
            )
        }
        version => return Err(IdlePolicyPacketError::UnsupportedVersion(version)),
    };
    let flags = packet[1];
    if flags & !enabled_mask != 0 {
        return Err(IdlePolicyPacketError::InvalidFlags(flags));
    }
    let lock_timeout = decode_packet_timeout("lock", &packet[8..16])?;
    let dpms_timeout = decode_packet_timeout("display power-off", &packet[16..24])?;
    let suspend_timeout = decode_packet_timeout("suspend", &packet[24..32])?;
    if lock_timeout > suspend_timeout {
        return Err(IdlePolicyPacketError::TimeoutAfterSuspend("lock"));
    }
    if dpms_timeout > suspend_timeout {
        return Err(IdlePolicyPacketError::TimeoutAfterSuspend(
            "display power-off",
        ));
    }

    Ok(IdlePolicyConfiguration {
        lock_timeout: (flags & LOCK_ENABLED != 0).then_some(lock_timeout),
        dpms_timeout: (flags & DPMS_ENABLED != 0).then_some(dpms_timeout),
        suspend_timeout: (flags & SUSPEND_ENABLED != 0).then_some(suspend_timeout),
        suspend_mode,
        power_button_action,
        lock_after_screen_off,
    })
}

fn decode_packet_timeout(
    action: &'static str,
    bytes: &[u8],
) -> Result<Duration, IdlePolicyPacketError> {
    let milliseconds = u64::from_le_bytes(
        bytes
            .try_into()
            .expect("idle policy timeout has a fixed packet width"),
    );
    if milliseconds == 0 {
        return Err(IdlePolicyPacketError::ZeroTimeout(action));
    }
    decode_timeout(action, milliseconds)
}

fn decode_timeout(
    action: &'static str,
    milliseconds: u64,
) -> Result<Duration, IdlePolicyPacketError> {
    let timeout = Duration::from_millis(milliseconds);
    if timeout > MAX_TIMEOUT {
        return Err(IdlePolicyPacketError::TimeoutTooLarge {
            action,
            milliseconds,
        });
    }
    Ok(timeout)
}

/// Physical power keys are consumed before ordinary input-to-wake handling.
/// Releases and duplicate presses must never reverse the requested transition.
/// With `chords` (the mobile shell), Power and Volume Down together, in
/// either order, take a screenshot instead, and Power held for
/// [`POWER_MENU_HOLD`] asks for the power menu.
#[derive(Default)]
pub(super) struct PowerButton {
    held_devices: BTreeSet<String>,
    toggle_pending: bool,
    volume_down_held: bool,
    /// Volume Down's press waits for Power, which may follow at once.
    volume_down_held_back: bool,
    /// Volume Down's press went to a screenshot, so its release does too.
    volume_down_taken: bool,
    screenshot_requested: bool,
    /// When a screenshot was asked for, while its keys are down: with
    /// "Click to partial screenshot" a short one takes a part.
    chord_since: Option<Instant>,
    /// When Power went down, while a hold can still ask for the menu.
    held_since: Option<Instant>,
    /// When Power last went down, for a second press soon after.
    last_press: Option<Instant>,
    /// When that press ended, once it has.
    last_release: Option<Instant>,
    double_pressed: bool,
    /// Power went down since this was last asked.
    pressed: bool,
}

/// How soon a second press of Power makes a double press
/// (GestureLauncherService's CAMERA_POWER_DOUBLE_TAP_MAX_TIME_MS).
const DOUBLE_PRESS: Duration = Duration::from_millis(300);
/// How soon it may also come after the first press ends, however long that
/// one took.
const DOUBLE_PRESS_GAP: Duration = Duration::from_millis(200);

/// What Power and Volume Down together ask for.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum ChordScreenshot {
    Whole,
    Part,
}

/// How long Power is held for the power menu, as on Android.
pub(super) const POWER_MENU_HOLD: Duration = Duration::from_millis(500);

/// Where a Volume Down transition goes.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum VolumeDownRoute {
    /// To the seat, as usual.
    Deliver,
    /// Nowhere: it is part of a screenshot.
    Take,
    /// Nowhere yet: Power may follow. Deliver the press once
    /// `take_held_volume_down` says it still waits.
    HoldBack,
    /// A release while the press waited: deliver the press, then this.
    DeliverHeldPress,
}

impl PowerButton {
    pub(super) fn note_key(&mut self, device: &str, pressed: bool, chords: bool) {
        if pressed {
            if self.held_devices.insert(device.to_owned()) {
                if chords && self.volume_down_held {
                    self.ask_for_screenshot();
                    // A press that still waits never reaches the seat.
                    self.volume_down_taken = std::mem::take(&mut self.volume_down_held_back);
                    self.held_since = None;
                    self.last_press = None;
                } else {
                    let now = Instant::now();
                    if chords && self.second_press_until().is_some_and(|until| now <= until) {
                        self.double_pressed = true;
                        self.last_press = None;
                    } else {
                        self.last_press = Some(now);
                    }
                    self.last_release = None;
                    self.pressed = true;
                    self.toggle_pending = !self.toggle_pending;
                    self.held_since = chords.then_some(now);
                }
            }
        } else {
            self.held_devices.remove(device);
            if self.held_devices.is_empty() {
                self.held_since = None;
                self.last_release = Some(Instant::now());
            }
        }
    }

    fn ask_for_screenshot(&mut self) {
        self.screenshot_requested = true;
        self.chord_since = Some(Instant::now());
    }

    /// Until when another press makes the last one a double press.
    fn second_press_until(&self) -> Option<Instant> {
        let pressed = self.last_press? + DOUBLE_PRESS;
        Some(
            self.last_release
                .map_or(pressed, |released| pressed.max(released + DOUBLE_PRESS_GAP)),
        )
    }

    /// When the keys come to mean something else without another event: held
    /// long enough, or let go with no second press after.
    pub(super) fn hold_deadline(&self) -> Option<Instant> {
        let waiting = (self.toggle_pending && self.held_devices.is_empty())
            .then(|| self.second_press_until())
            .flatten();
        [self.held_since, self.chord_since]
            .into_iter()
            .flatten()
            .map(|since| since + POWER_MENU_HOLD)
            .chain(waiting)
            .min()
    }

    /// Whether the press that was let go may still become a double press.
    pub(super) fn awaits_second_press(&self, now: Instant) -> bool {
        self.toggle_pending && self.second_press_until().is_some_and(|until| now < until)
    }

    /// Whether Power has been held long enough for the power menu: once per
    /// press, and the press then leaves the screen as it is.
    pub(super) fn take_hold(&mut self, now: Instant) -> bool {
        if self
            .held_since
            .is_none_or(|since| now < since + POWER_MENU_HOLD)
        {
            return false;
        }
        self.held_since = None;
        self.last_press = None;
        self.toggle_pending = false;
        true
    }

    /// A press that cannot ask for the menu (a locked phone) stays a toggle.
    pub(super) fn forget_hold(&mut self) {
        self.held_since = None;
    }

    pub(super) fn note_volume_down(&mut self, pressed: bool, chords: bool) -> VolumeDownRoute {
        if !pressed {
            self.volume_down_held = false;
            if std::mem::take(&mut self.volume_down_taken) {
                return VolumeDownRoute::Take;
            }
            if std::mem::take(&mut self.volume_down_held_back) {
                return VolumeDownRoute::DeliverHeldPress;
            }
            return VolumeDownRoute::Deliver;
        }
        self.volume_down_held = true;
        if !chords {
            return VolumeDownRoute::Deliver;
        }
        if !self.held_devices.is_empty() {
            // Power's toggle waits for its release; the chord cancels it.
            self.toggle_pending = false;
            self.held_since = None;
            self.last_press = None;
            self.ask_for_screenshot();
            self.volume_down_taken = true;
            return VolumeDownRoute::Take;
        }
        self.volume_down_held_back = true;
        VolumeDownRoute::HoldBack
    }

    /// Power did not follow: whether the held press still waits, now to be
    /// delivered.
    pub(super) fn take_held_volume_down(&mut self) -> bool {
        std::mem::take(&mut self.volume_down_held_back)
    }

    pub(super) fn remove_device(&mut self, device: &str) {
        self.held_devices.remove(device);
    }

    /// The toggle a press asked for. With `wait_for_release` it comes only
    /// once the button is up, so Volume Down can still turn it into a
    /// screenshot.
    pub(super) fn take_toggle(&mut self, wait_for_release: bool) -> bool {
        if wait_for_release && !self.held_devices.is_empty() {
            return false;
        }
        std::mem::take(&mut self.toggle_pending)
    }

    /// The screenshot asked for. With `parts` it waits to see whether the
    /// keys are let go at once, for a part, or held.
    pub(super) fn take_screenshot(
        &mut self,
        parts: bool,
        now: Instant,
    ) -> Option<ChordScreenshot> {
        if !self.screenshot_requested {
            return None;
        }
        let mut taken = ChordScreenshot::Whole;
        if parts {
            let held = !self.held_devices.is_empty() && self.volume_down_held;
            if !held {
                taken = ChordScreenshot::Part;
            } else if self
                .chord_since
                .is_some_and(|since| now < since + POWER_MENU_HOLD)
            {
                return None;
            }
        }
        self.screenshot_requested = false;
        self.chord_since = None;
        Some(taken)
    }

    /// Whether Power went down since this was last asked.
    pub(super) fn take_press(&mut self) -> bool {
        std::mem::take(&mut self.pressed)
    }

    /// Whether Power was pressed twice in a row since this was last asked.
    pub(super) fn take_double_press(&mut self) -> bool {
        std::mem::take(&mut self.double_pressed)
    }

    /// Whether Power is down and may still become a long press.
    pub(super) fn holding(&self) -> bool {
        self.held_since.is_some()
    }

    /// The press did something of its own: it leaves the screen as it is.
    pub(super) fn swallow(&mut self) {
        self.toggle_pending = false;
        self.held_since = None;
    }
}

/// While a desk shares the session, the phone's panel keeps its own idle
/// clock: it goes dark when nobody touches it, and the power button turns
/// only it off and on, without locking.
#[derive(Debug)]
struct PhoneScreen {
    output: OutputId,
    last_touch: Instant,
    dpms_triggered: bool,
}

#[derive(Debug)]
pub(super) struct IdlePolicy {
    configuration: IdlePolicyConfiguration,
    last_activity: Instant,
    inhibited: bool,
    lock_triggered: bool,
    dpms_triggered: bool,
    suspend_triggered: bool,
    blanked_outputs: BTreeSet<OutputId>,
    manually_blanked: bool,
    /// When the dark screen locks, while `lock_after_screen_off` counts.
    screen_off_lock_at: Option<Instant>,
    /// Standalone mobile lock screen is showing: cap display timeout to
    /// `LOCKSCREEN_DPMS_TIMEOUT`, as on Android.
    locked_screen: bool,
    /// Pre-screen-off dim state (desired vs last applied by `dpms`).
    dimmed: bool,
    dim_applied: bool,
    phone: Option<PhoneScreen>,
    /// The sensors say the phone lies on its screen.
    lying_face_down: bool,
    /// It does, and so the phone's panel turns off early.
    face_down: bool,
    /// Not before this, since someone used it.
    face_down_after: Option<Instant>,
    /// Whether the display timeout shows the screen saver instead of turning
    /// the screen off: it is on and the phone charges.
    saver_allowed: bool,
    saver: Option<Saver>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum Saver {
    /// It took the place of a dark screen, while `saver_allowed`.
    Idle,
    /// Settings asked to see it: the screen still turns off on time.
    Preview,
}

impl Default for IdlePolicy {
    fn default() -> Self {
        Self {
            // Remain disabled until the persisted Flutter setting reaches the
            // compositor. This avoids applying a transient default while the
            // shell restores its settings file.
            configuration: IdlePolicyConfiguration::default(),
            last_activity: Instant::now(),
            inhibited: false,
            lock_triggered: false,
            dpms_triggered: false,
            suspend_triggered: false,
            blanked_outputs: BTreeSet::new(),
            manually_blanked: false,
            screen_off_lock_at: None,
            locked_screen: false,
            dimmed: false,
            dim_applied: false,
            phone: None,
            lying_face_down: false,
            face_down: false,
            face_down_after: None,
            saver_allowed: false,
            saver: None,
        }
    }
}

impl IdlePolicy {
    pub(super) fn power_button_action(&self) -> PowerButtonAction {
        self.configuration.power_button_action
    }

    pub(super) fn allow_saver(&mut self, allowed: bool) {
        self.saver_allowed = allowed;
    }

    pub(super) fn saver_showing(&self) -> bool {
        self.saver.is_some()
    }

    /// Shows the screen saver now, until the next input.
    pub(super) fn preview_saver(&mut self, now: Instant) {
        self.reset_idle_interval(now);
        self.saver = Some(Saver::Preview);
    }

    /// Follows the phone being laid on its screen and picked up. As on
    /// Android, the screen then dims and turns off within seconds, counted
    /// from the flip.
    pub(super) fn set_face_down(&mut self, down: bool, now: Instant) {
        self.lying_face_down = down;
        if down {
            self.begin_face_down(now);
        } else if std::mem::take(&mut self.face_down) && self.blanked_outputs.is_empty() {
            // Picked up before the screen went dark.
            self.restart_phone_interval(now);
            self.dimmed = false;
        }
    }

    fn begin_face_down(&mut self, now: Instant) {
        if !self.lying_face_down
            || self.face_down
            || self.face_down_after.is_some_and(|after| now < after)
        {
            return;
        }
        self.face_down = true;
        self.face_down_after = None;
        self.restart_phone_interval(now);
    }

    /// Starts the interval of the phone's panel over, without touching a
    /// desk's, the dimmed backlight or a screen saver.
    fn restart_phone_interval(&mut self, now: Instant) {
        if self.phone.is_some() {
            self.restart_phone_panel(now);
        } else if self.saver.is_none() {
            let dimmed = self.dimmed;
            self.reset_idle_interval(now);
            self.dimmed = dimmed;
        }
    }

    /// Someone uses the phone although it lies on its screen.
    fn end_face_down(&mut self, now: Instant) {
        if std::mem::take(&mut self.face_down) {
            self.face_down_after = Some(now + FACE_DOWN_BACKOFF);
        }
    }

    /// The display timeout of the phone's panel: lying on it, the time
    /// Android dims before it turns off.
    fn phone_dpms_timeout(&self) -> Option<Duration> {
        self.configuration.dpms_timeout.map(|timeout| {
            if self.face_down {
                (timeout / 5).min(MAX_DIM_DURATION)
            } else {
                timeout
            }
        })
    }

    pub(super) fn set_locked_screen(&mut self, locked: bool) {
        self.locked_screen = locked;
    }

    /// Returns `Some(true)` to dim the display or `Some(false)` to restore
    /// brightness whenever the idle-dim state changes.
    pub(super) fn take_dim_transition(&mut self) -> Option<bool> {
        if self.dimmed == self.dim_applied {
            return None;
        }
        self.dim_applied = self.dimmed;
        Some(self.dimmed)
    }

    /// Follows a desk joining the phone (`phone` names the phone's panel) or
    /// leaving it. Returns whether to lock: the phone's panel went dark at the
    /// desk without locking, and it is now the only screen.
    pub(super) fn set_phone_with_desk(&mut self, phone: Option<OutputId>, now: Instant) -> bool {
        let current = self.phone.as_ref().map(|screen| screen.output);
        if current == phone {
            return false;
        }
        self.phone = phone.map(|output| PhoneScreen {
            output,
            last_touch: now,
            dpms_triggered: false,
        });
        match (current, phone) {
            (Some(output), None) if self.blanked_outputs.contains(&output) => {
                self.manually_blanked = true;
                self.screen_went_off(now)
                    .unwrap_or(self.configuration.lock_timeout.is_some())
            }
            _ => false,
        }
    }

    /// Whether the phone's panel keeps its own idle clock.
    pub(super) fn phone_output(&self) -> Option<OutputId> {
        self.phone.as_ref().map(|screen| screen.output)
    }

    /// A finger touched the phone's panel.
    pub(super) fn note_phone_touch(&mut self, now: Instant) {
        if self.phone.is_some() {
            self.end_face_down(now);
        }
        self.restart_phone_panel(now);
    }

    fn restart_phone_panel(&mut self, now: Instant) {
        if let Some(phone) = self.phone.as_mut() {
            phone.last_touch = now;
            phone.dpms_triggered = false;
        }
    }

    /// The phone's panel goes dark once nobody touched it for the display
    /// timeout, while the desk keeps its own. A visible inhibitor on the
    /// phone holds it lit.
    pub(super) fn evaluate_phone(
        &mut self,
        now: Instant,
        inhibited: bool,
        powered: bool,
    ) -> Option<IdlePowerRequest> {
        self.begin_face_down(now);
        let timeout = self.phone_dpms_timeout();
        let phone = self.phone.as_mut()?;
        if inhibited {
            phone.last_touch = now;
            phone.dpms_triggered = false;
            return None;
        }
        if phone.dpms_triggered
            || !powered
            || timeout
                .is_none_or(|timeout| now.saturating_duration_since(phone.last_touch) < timeout)
        {
            return None;
        }
        phone.dpms_triggered = true;
        self.blanked_outputs.insert(phone.output);
        Some(IdlePowerRequest {
            output: phone.output,
            powered: false,
        })
    }

    /// A physical power press overrides the current output power state, even
    /// when an external power client originally switched the displays off.
    /// With a desk, it turns only the phone's panel off and on and never
    /// locks: the user goes on at the desk.
    pub(super) fn toggle_now(
        &mut self,
        outputs: impl IntoIterator<Item = (OutputId, bool)>,
        now: Instant,
    ) -> IdlePolicyActions {
        let was_dimmed = self.dimmed;
        self.reset_idle_interval(now);
        let outputs = outputs.into_iter().collect::<Vec<_>>();
        if let Some(phone) = self.phone.as_mut() {
            let output = phone.output;
            let powered = outputs
                .iter()
                .any(|(candidate, powered)| *candidate == output && *powered);
            if powered {
                phone.dpms_triggered = true;
                self.blanked_outputs.insert(output);
            } else {
                phone.last_touch = now;
                phone.dpms_triggered = false;
                self.blanked_outputs.remove(&output);
            }
            return IdlePolicyActions {
                power_requests: vec![IdlePowerRequest {
                    output,
                    powered: !powered,
                }],
                ..IdlePolicyActions::default()
            };
        }
        if outputs.iter().any(|(_, powered)| *powered) {
            // Keep pre-screen-off dim across an explicit blank so the panel
            // does not flash bright right before turning off; wake restores it.
            self.dimmed = was_dimmed;
            IdlePolicyActions {
                power_requests: self.blank_now(outputs),
                lock: self
                    .screen_went_off(now)
                    .unwrap_or(self.configuration.lock_timeout.is_some()),
                ..IdlePolicyActions::default()
            }
        } else {
            self.blanked_outputs.clear();
            self.manually_blanked = false;
            self.screen_off_lock_at = None;
            IdlePolicyActions {
                power_requests: outputs
                    .into_iter()
                    .map(|(output, _)| IdlePowerRequest {
                        output,
                        powered: true,
                    })
                    .collect(),
                ..IdlePolicyActions::default()
            }
        }
    }

    /// Blanks every powered output explicitly while retaining native
    /// input-to-wake semantics independently of the configured idle timeout.
    pub(super) fn blank_now(
        &mut self,
        outputs: impl IntoIterator<Item = (OutputId, bool)>,
    ) -> Vec<IdlePowerRequest> {
        let mut requests = Vec::new();
        for (output, powered) in outputs {
            if powered && self.blanked_outputs.insert(output) {
                requests.push(IdlePowerRequest {
                    output,
                    powered: false,
                });
            }
        }
        self.manually_blanked |= !requests.is_empty();
        requests
    }

    pub(super) fn configure(
        &mut self,
        configuration: IdlePolicyConfiguration,
        now: Instant,
    ) -> Vec<IdlePowerRequest> {
        if self.configuration == configuration {
            return Vec::new();
        }
        self.configuration = configuration;
        self.reset_idle_interval(now);
        if configuration.dpms_timeout.is_none() {
            return self.wake_blanked_outputs();
        }
        Vec::new()
    }

    /// The wake key targets the built-in panel, including an externally
    /// blanked display. It can never toggle a lit display off or unlock.
    pub(super) fn wake_output_now(&mut self, output: OutputId, now: Instant) -> IdlePowerRequest {
        self.reset_idle_interval(now);
        if let Some(phone) = self.phone.as_mut().filter(|phone| phone.output == output) {
            phone.last_touch = now;
            phone.dpms_triggered = false;
        }
        self.blanked_outputs.remove(&output);
        self.manually_blanked &= !self.blanked_outputs.is_empty();
        self.screen_off_lock_at = None;
        IdlePowerRequest {
            output,
            powered: true,
        }
    }

    /// How long the user has not touched any input device.
    pub(super) fn idle_for(&self, now: Instant) -> Duration {
        now.saturating_duration_since(self.last_activity)
    }

    pub(super) fn note_activity(&mut self, now: Instant) -> Vec<IdlePowerRequest> {
        if self.phone.is_none() {
            self.end_face_down(now);
        }
        self.reset_idle_interval(now);
        self.wake_blanked_outputs()
    }

    pub(super) fn evaluate<I>(
        &mut self,
        now: Instant,
        inhibited: bool,
        outputs: I,
    ) -> IdlePolicyActions
    where
        I: IntoIterator<Item = (OutputId, bool)>,
        I::IntoIter: Clone,
    {
        // The dark screen locks on time even while playback holds idling
        // off: the user chose to turn it off.
        let screen_off_lock = self.screen_off_lock_at.is_some_and(|at| now >= at);
        if screen_off_lock {
            self.screen_off_lock_at = None;
        }
        if inhibited {
            if !std::mem::replace(&mut self.inhibited, true) {
                self.reset_idle_interval(now);
            }
            // If playback starts remotely or between the timeout edge and the
            // KMS transition, honor it immediately rather than requiring a
            // separate physical input event.
            return IdlePolicyActions {
                // Inhibitors prevent automatic sleep; they cannot undo the
                // user's power button or explicit screen-off request.
                power_requests: if self.manually_blanked {
                    Vec::new()
                } else {
                    self.wake_blanked_outputs()
                },
                lock: screen_off_lock,
                ..IdlePolicyActions::default()
            };
        }
        if std::mem::replace(&mut self.inhibited, false) {
            // Give the user a full configured interval after playback ends.
            self.reset_idle_interval(now);
        }
        if self.phone.is_none() {
            self.begin_face_down(now);
        }

        let outputs = outputs.into_iter();
        self.blanked_outputs
            .retain(|blanked| outputs.clone().any(|(output, _)| output == *blanked));
        let elapsed = now.saturating_duration_since(self.last_activity);
        let mut actions = IdlePolicyActions {
            lock: screen_off_lock,
            ..IdlePolicyActions::default()
        };

        if !self.lock_triggered
            && self
                .effective_lock_timeout()
                .is_some_and(|timeout| elapsed >= timeout)
        {
            self.lock_triggered = true;
            actions.lock = true;
        }

        let phone = self.phone_output();
        if self.saver == Some(Saver::Idle) && !self.saver_allowed {
            // The charger is gone: the screen turns off as it would have.
            self.dpms_triggered = false;
        }
        if !self.dpms_triggered
            && !self.dimmed
            && self.saver != Some(Saver::Idle)
            && self
                .effective_dim_timeout()
                .is_some_and(|timeout| elapsed >= timeout)
            && outputs
                .clone()
                .any(|(output, powered)| Some(output) != phone && powered)
        {
            self.dimmed = true;
        }
        if !self.dpms_triggered
            && self
                .effective_dpms_timeout()
                .is_some_and(|timeout| elapsed >= timeout)
        {
            self.dpms_triggered = true;
            if self.saver_allowed && phone.is_none() && outputs.clone().any(|(_, powered)| powered)
            {
                // As on Android, the phone locks behind the screen saver as
                // it would behind a dark screen.
                self.saver = Some(Saver::Idle);
                self.dimmed = false;
                actions.lock |= self.screen_went_off(now) == Some(true);
                return actions;
            }
            self.saver = None;
            // The phone's panel keeps its own clock beside a desk.
            for (output, powered) in outputs.clone().filter(|(output, _)| Some(*output) != phone) {
                if powered && self.blanked_outputs.insert(output) {
                    actions.power_requests.push(IdlePowerRequest {
                        output,
                        powered: false,
                    });
                }
            }
            if !actions.power_requests.is_empty() && self.screen_went_off(now) == Some(true) {
                actions.lock = true;
            }
        }

        // If display-off and suspend share a threshold, give the compositor
        // one dispatch boundary to commit DPMS before logind suspends.
        // Beside a desk, nothing suspends while a screen is still lit.
        if actions.power_requests.is_empty()
            && (phone.is_none() || !outputs.clone().any(|(_, powered)| powered))
            && !self.suspend_triggered
            && self.saver.is_none()
            && self
                .effective_suspend_timeout()
                .is_some_and(|timeout| elapsed >= timeout)
        {
            self.suspend_triggered = true;
            actions.suspend = true;
        }
        actions
    }

    /// The next instant at which inactivity can trigger an action.
    ///
    /// Input, inhibitor, configuration, and explicit power events wake the
    /// compositor independently. Between those edges the idle policy needs no
    /// polling; this deadline is the only timer it contributes.
    pub(super) fn next_deadline(&self) -> Option<Instant> {
        let phone = self.phone.as_ref().and_then(|phone| {
            (!phone.dpms_triggered)
                .then_some(self.phone_dpms_timeout()?)
                .map(|timeout| phone.last_touch + timeout)
        });
        let idle = match (self.next_idle_deadline(), phone) {
            (Some(idle), Some(phone)) => Some(idle.min(phone)),
            (idle, phone) => idle.or(phone),
        };
        match (idle, self.screen_off_lock_at) {
            (Some(idle), Some(lock)) => Some(idle.min(lock)),
            (idle, lock) => idle.or(lock),
        }
    }

    fn next_idle_deadline(&self) -> Option<Instant> {
        if self.inhibited {
            return None;
        }
        let mut deadline = None;
        if !self.lock_triggered {
            deadline = earlier(deadline, self.effective_lock_timeout());
        }
        if !self.dpms_triggered {
            if !self.dimmed {
                deadline = earlier(deadline, self.effective_dim_timeout());
            }
            deadline = earlier(deadline, self.effective_dpms_timeout());
        }
        if !self.suspend_triggered && self.saver.is_none() {
            deadline = earlier(deadline, self.effective_suspend_timeout());
        }
        let deadline = deadline.map(|timeout| self.last_activity + timeout);
        let face_down = self
            .face_down_after
            .filter(|_| self.lying_face_down && !self.face_down && self.phone.is_none());
        match (deadline, face_down) {
            (Some(deadline), Some(face_down)) => Some(deadline.min(face_down)),
            (deadline, face_down) => deadline.or(face_down),
        }
    }

    pub(super) fn limit_dispatch_timeout(&self, now: Instant, timeout: Duration) -> Duration {
        self.next_deadline().map_or(timeout, |deadline| {
            timeout.min(deadline.saturating_duration_since(now))
        })
    }

    pub(super) fn note_external_power_request(&mut self, output: OutputId, _powered: bool) {
        // Explicit clients own their choice. In particular, an output which
        // wlopm leaves off must not be revived by the next activity edge.
        self.blanked_outputs.remove(&output);
    }

    pub(super) fn note_power_failure(&mut self, output: OutputId, _now: Instant) {
        self.blanked_outputs.remove(&output);
        // `dpms_triggered` remains set so a rejected KMS transition does not
        // retry every event-loop turn or postpone later suspend.
    }

    fn reset_idle_interval(&mut self, now: Instant) {
        self.last_activity = now;
        self.lock_triggered = false;
        self.dpms_triggered = false;
        self.suspend_triggered = false;
        self.dimmed = false;
        self.saver = None;
    }

    /// The screen just went dark: with a screen-off delay configured,
    /// whether to lock now, else when, kept for `evaluate`. None when no
    /// delay is configured.
    fn screen_went_off(&mut self, now: Instant) -> Option<bool> {
        let delay = self.configuration.lock_after_screen_off?;
        if delay.is_zero() {
            return Some(true);
        }
        self.screen_off_lock_at.get_or_insert(now + delay);
        Some(false)
    }

    fn effective_dim_timeout(&self) -> Option<Duration> {
        if self.face_down && self.phone.is_none() {
            return self.configuration.dpms_timeout.map(|_| Duration::ZERO);
        }
        let dpms = self.effective_dpms_timeout()?;
        if dpms < MIN_TIMEOUT_FOR_DIM {
            return None;
        }
        let dim_duration = (dpms / 5).min(MAX_DIM_DURATION);
        Some(dpms.saturating_sub(dim_duration))
    }

    fn effective_dpms_timeout(&self) -> Option<Duration> {
        let timeout = if self.phone.is_none() {
            self.phone_dpms_timeout()
        } else {
            self.configuration.dpms_timeout
        };
        timeout.map(|timeout| {
            if self.locked_screen {
                timeout.min(LOCKSCREEN_DPMS_TIMEOUT)
            } else {
                timeout
            }
        })
    }

    fn effective_lock_timeout(&self) -> Option<Duration> {
        self.configuration.lock_timeout.map(|timeout| {
            if self.configuration.dpms_timeout == Some(timeout) {
                timeout + LOCK_AFTER_DPMS_DELAY
            } else {
                timeout
            }
        })
    }

    fn effective_suspend_timeout(&self) -> Option<Duration> {
        self.configuration.suspend_timeout.map(|timeout| {
            self.effective_lock_timeout()
                .map_or(timeout, |lock_timeout| timeout.max(lock_timeout))
        })
    }

    /// Beside a desk, the phone's dark panel stays dark: only its power
    /// button, the wake key or a touch on it light it.
    fn wake_blanked_outputs(&mut self) -> Vec<IdlePowerRequest> {
        self.manually_blanked = false;
        self.screen_off_lock_at = None;
        let mut blanked = std::mem::take(&mut self.blanked_outputs);
        if let Some(phone) = self.phone_output()
            && blanked.remove(&phone)
        {
            self.blanked_outputs.insert(phone);
        }
        blanked
            .into_iter()
            .map(|output| IdlePowerRequest {
                output,
                powered: true,
            })
            .collect()
    }
}

fn earlier(current: Option<Duration>, candidate: Option<Duration>) -> Option<Duration> {
    match (current, candidate) {
        (Some(current), Some(candidate)) => Some(current.min(candidate)),
        (current, candidate) => current.or(candidate),
    }
}

#[cfg(test)]
#[path = "idle_policy/tests.rs"]
mod tests;
