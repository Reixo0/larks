//! Optional hapticd client. No hardware access or D-Bus waits on the UI thread.
use std::{
    io,
    sync::mpsc::{self, Receiver, SyncSender},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};
use tracing::{debug, info};
use zbus::blocking::{Connection, Proxy, connection::Builder};

const SERVICE: &str = "org.hapticd";
const PATH: &str = "/org/hapticd/Haptics";
const INTERFACE: &str = "org.hapticd.Haptics1";
const CALL_TIMEOUT: Duration = Duration::from_millis(250);
const MAX_AGE: Duration = Duration::from_millis(200);
const TAP_GAP: Duration = Duration::from_millis(18);

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Kind {
    Prewarm,
    /// EFFECT_CLICK: touch feedback (VIRTUAL_KEY, KEYBOARD_TAP).
    Tap,
    /// The on-screen keyboard's click, which its own setting allows.
    KeyTap,
    /// EFFECT_TICK (CONTEXT_CLICK).
    Tick,
    /// EFFECT_TEXTURE_TICK (CLOCK_TICK, SEGMENT_TICK).
    TextureTick,
    /// EFFECT_HEAVY_CLICK (LONG_PRESS).
    HeavyClick,
    /// EFFECT_DOUBLE_CLICK (REJECT).
    DoubleClick,
    /// MSDL POSITIVE_CONFIRMATION_MEDIUM_EMPHASIS (SWITCH_ON/OFF).
    SwitchToggle,
    /// MSDL POSITIVE_CONFIRMATION_LOW_EMPHASIS (UNLOCK, LOCK).
    Unlock,
    /// MSDL POSITIVE_CONFIRMATION_HIGH_EMPHASIS (SUCCESS).
    Success,
    /// MSDL NEGATIVE_CONFIRMATION_MEDIUM_EMPHASIS (FAILURE).
    Failure,
    /// A drag texture: a burst of low ticks.
    DragTexture,
    FingerprintRejected,
}

impl Kind {
    /// Flutter's `HapticFeedback.vibrate` argument as Android plays it:
    /// Flutter's Android embedder turns the types into HapticFeedbackConstants
    /// (light impact VIRTUAL_KEY, medium KEYBOARD_TAP, heavy CONTEXT_CLICK,
    /// selection click CLOCK_TICK, none LONG_PRESS), which Android's
    /// HapticFeedbackVibrationProvider plays as these effects.
    pub(crate) fn from_flutter(argument: Option<&str>) -> Self {
        match argument {
            Some("HapticFeedbackType.lightImpact" | "HapticFeedbackType.mediumImpact") => Kind::Tap,
            Some("HapticFeedbackType.heavyImpact") => Kind::Tick,
            Some("HapticFeedbackType.selectionClick") => Kind::TextureTick,
            _ => Kind::HeavyClick,
        }
    }

    /// Android's VibrationAttributes usage, which hapticd ranks: the
    /// fingerprint reader's error is USAGE_HARDWARE_FEEDBACK (biometric
    /// AcquisitionClient), the rest USAGE_TOUCH.
    fn usage(self) -> u32 {
        match self {
            Kind::FingerprintRejected => 50,
            _ => 18,
        }
    }

    /// Whether Settings lets it vibrate.
    fn allowed(self, policy: crate::system_sound::Policy) -> bool {
        match self {
            Kind::Prewarm => true,
            Kind::KeyTap | Kind::FingerprintRejected => policy.vibration,
            _ => policy.vibration && policy.touch,
        }
    }

    fn feedback(self) -> bool {
        !matches!(self, Kind::Prewarm | Kind::FingerprintRejected)
    }
}

pub(crate) struct Request {
    pub kind: Kind,
    /// The strength, 0 to 1 (Android's primitive scale).
    scale: f64,
    created: Instant,
}

pub(crate) struct HapticsClient {
    sender: Option<SyncSender<Request>>,
    worker: Option<JoinHandle<()>>,
}

impl HapticsClient {
    pub(crate) fn new() -> io::Result<Self> {
        let (sender, receiver) = mpsc::sync_channel(4);
        let worker = thread::Builder::new()
            .name("larks-haptics".into())
            .spawn(move || {
                crate::cpu_scheduling::normalize_current_worker("haptics");
                run(receiver);
            })?;
        let client = Self {
            sender: Some(sender),
            worker: Some(worker),
        };
        client.submit(Kind::Prewarm);
        Ok(client)
    }

    pub(crate) fn handle_packet(&self, packet: &[u8]) -> Result<(), &'static str> {
        let (kind, scale) = decode(packet)?;
        self.submit_scaled(kind, scale);
        Ok(())
    }

    pub(crate) fn feedback(&self, kind: Kind) {
        self.submit(kind);
    }

    pub(crate) fn fingerprint_rejected(&self) {
        self.submit(Kind::FingerprintRejected);
    }

    fn submit(&self, kind: Kind) {
        self.submit_scaled(kind, 1.0);
    }

    fn submit_scaled(&self, kind: Kind, scale: f64) {
        if !kind.allowed(crate::system_sound::policy()) {
            return;
        }
        if let Some(sender) = &self.sender {
            // Dropping feedback under overload is preferable to delayed taps.
            let _ = sender.try_send(Request {
                kind,
                scale,
                created: Instant::now(),
            });
        }
    }

    #[cfg(test)]
    pub(crate) fn recording() -> (Self, Receiver<Request>) {
        let (sender, receiver) = mpsc::sync_channel(4);
        (
            Self {
                sender: Some(sender),
                worker: None,
            },
            receiver,
        )
    }
}

impl Drop for HapticsClient {
    fn drop(&mut self) {
        self.sender.take();
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
    }
}

/// One byte for the effect, then optionally its strength (0-255).
fn decode(packet: &[u8]) -> Result<(Kind, f64), &'static str> {
    let (code, scale) = match packet {
        [code] => (*code, 1.0),
        [code, scale] => (*code, f64::from(*scale) / 255.0),
        _ => return Err("haptics expects an effect byte and an optional strength byte"),
    };
    let kind = match [code] {
        [0] => Ok(Kind::Prewarm),
        [1] => Ok(Kind::Tap),
        [2] => Ok(Kind::Tick),
        [3] => Ok(Kind::TextureTick),
        [4] => Ok(Kind::HeavyClick),
        [5] => Ok(Kind::DoubleClick),
        [6] => Ok(Kind::SwitchToggle),
        [7] => Ok(Kind::Unlock),
        [8] => Ok(Kind::Success),
        [9] => Ok(Kind::Failure),
        [10] => Ok(Kind::DragTexture),
        [11] => Ok(Kind::KeyTap),
        _ => Err("haptics expects one byte 0-11 (see Haptic in the SDK)"),
    }?;
    Ok((kind, scale))
}

fn pattern(kind: Kind) -> &'static [(u32, f64)] {
    match kind {
        Kind::Prewarm => &[],
        // 20 ms: the click Android's touch feedback picks on this phone
        // (the stock haptic driver's wave 2, at full gain).
        Kind::Tap | Kind::KeyTap => &[(20, 1.0)],
        // The stock driver's length bands: under 20 ms its light click,
        // under 60 its strong one.
        Kind::Tick => &[(10, 1.0)],
        Kind::TextureTick => &[(5, 1.0)],
        Kind::HeavyClick => &[(30, 1.0)],
        // LarksDroid's DOUBLE_CLICK.
        Kind::DoubleClick => &[(20, 1.0), (80, 0.0), (20, 1.0)],
        // MSDL's compositions (this motor plays primitives): PRIMITIVE_CLICK
        // as the 20 ms click, PRIMITIVE_TICK as the 10 ms one, each delay
        // after the previous primitive.
        Kind::SwitchToggle => &[(20, 1.0), (52, 0.0), (20, 1.0)],
        Kind::Unlock => &[(10, 1.0), (52, 0.0), (20, 1.0)],
        Kind::Success => &[(20, 1.0), (114, 0.0), (20, 1.0)],
        Kind::Failure => &[(20, 1.0), (114, 0.0), (20, 1.0), (114, 0.0), (20, 1.0)],
        // Android on this phone: the motor has no amplitude control, so the
        // texture's fallback waveform (10/20/20/10 ms steps) plays as one
        // 60 ms vibration, the stock driver's loop wave (a sine at f0) at
        // full gain; each new texture restarts it, so a drag hums.
        Kind::DragTexture => &[(60, 1.0)],
        Kind::FingerprintRejected => &[(35, 0.7), (60, 0.0), (35, 0.7)],
    }
}

fn run(receiver: Receiver<Request>) {
    let mut connection: Option<Connection> = None;
    let mut retry_after = Instant::now();
    let mut last_tap = None;
    let mut rejection_until = None;
    while let Ok(request) = receiver.recv() {
        let now = Instant::now();
        if now < retry_after
            || (request.kind != Kind::Prewarm && now.duration_since(request.created) > MAX_AGE)
        {
            continue;
        }
        if request.kind.feedback()
            // Repeats of one effect are spaced; another effect takes over.
            && (last_tap.is_some_and(|(kind, last): (Kind, Instant)| {
                kind == request.kind && now.duration_since(last) < TAP_GAP
            })
                || rejection_until.is_some_and(|until| now < until))
        {
            continue;
        }
        let result = (|| -> zbus::Result<()> {
            if connection.is_none() {
                connection = Some(Builder::system()?.method_timeout(CALL_TIMEOUT).build()?);
            }
            let proxy = Proxy::new(connection.as_ref().unwrap(), SERVICE, PATH, INTERFACE)?;
            if request.kind == Kind::Prewarm {
                // A harmless property read also activates the optional daemon.
                let _: u32 = proxy.get_property("MaxDurationMs")?;
            } else if request.created.elapsed() <= MAX_AGE {
                let steps: Vec<(u32, f64)> = pattern(request.kind)
                    .iter()
                    .map(|&(ms, strength)| (ms, strength * request.scale))
                    .collect();
                let id: u64 =
                    proxy.call("PlayPatternWithUsage", &("", steps, request.kind.usage()))?;
                if request.kind == Kind::FingerprintRejected {
                    rejection_until = Some(Instant::now() + Duration::from_millis(130));
                    info!(effect_id = id, "fingerprint rejection haptic accepted");
                } else {
                    last_tap = Some((request.kind, Instant::now()));
                }
            }
            Ok(())
        })();
        if let Err(error) = result {
            debug!(%error, "optional hapticd service unavailable");
            connection = None;
            retry_after = Instant::now() + Duration::from_secs(1);
        }
    }
    // Dropping the persistent connection cancels effects owned by this client.
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_valid_shell_packets_request_taps() {
        let (client, receiver) = HapticsClient::recording();
        for invalid in [&[][..], &[12][..], &[1, 0, 0][..]] {
            assert!(client.handle_packet(invalid).is_err());
        }
        assert!(receiver.try_recv().is_err());
        client.handle_packet(&[0]).unwrap();
        client.handle_packet(&[1]).unwrap();
        assert_eq!(receiver.recv().unwrap().kind, Kind::Prewarm);
        assert_eq!(receiver.recv().unwrap().kind, Kind::Tap);
    }
    #[test]
    fn feedback_is_bounded_and_rejection_has_two_pulses() {
        let (client, receiver) = HapticsClient::recording();
        for _ in 0..1000 {
            client.fingerprint_rejected();
        }
        assert_eq!(receiver.try_iter().count(), 4);
        assert_eq!(
            pattern(Kind::FingerprintRejected),
            &[(35, 0.7), (60, 0.0), (35, 0.7)]
        );
        assert!(pattern(Kind::Tap).iter().map(|s| s.0).sum::<u32>() <= 20);
        assert_eq!(
            Kind::from_flutter(Some("HapticFeedbackType.selectionClick")),
            Kind::TextureTick
        );
        assert_eq!(
            Kind::from_flutter(Some("HapticFeedbackType.heavyImpact")),
            Kind::Tick
        );
        assert_eq!(Kind::from_flutter(None), Kind::HeavyClick);
    }
}
