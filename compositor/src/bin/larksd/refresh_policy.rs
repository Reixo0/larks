//! Automatic refresh rate for panels that change rate without a modeset.
//!
//! A command mode panel whose driver switches rates live accepts a new
//! `MODE_ID` with the same size, line length and pixel clock in a plain atomic
//! commit, without `ALLOW_MODESET`. Such an output runs at its configured rate
//! while the user interacts and while content keeps drawing faster than the
//! low rate, and drops to the low rate when it settles. The switch is a
//! CRTC-only nonblocking commit: the kernel applies it between two frames, so
//! nothing blanks and the plane pipeline keeps its own commits.

use std::collections::VecDeque;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use super::kms_state::optional_named_property;
use super::*;

/// Stay at the configured rate this long after the last input event.
const BOOST_AFTER_INPUT: Duration = Duration::from_millis(1000);
/// Window for the presented frame rate.
const RATE_WINDOW: Duration = Duration::from_millis(250);
/// Content presenting faster than this keeps the configured rate.
const FAST_CONTENT_MILLIHZ: u64 = 80_000;
/// How long fast content holds the configured rate after its last window.
const BOOST_AFTER_FAST_CONTENT: Duration = Duration::from_millis(300);
/// Pause before retrying a commit the kernel refused as busy.
const BUSY_RETRY: Duration = Duration::from_millis(2);
/// The low rate an idle output drops to.
const LOW_REFRESH_MILLIHZ: i32 = 60_000;
/// How often the CRTC's mode is read back while an output runs its low rate.
/// A full commit (display power-on, session resume, sleep restoration) sets
/// the configured mode again, and not every path changes what the policy
/// observes.
const VERIFY_INTERVAL: Duration = Duration::from_secs(1);
/// A powered output whose CRTC does not run its mode yet (the power-on
/// commit is still on its way) is looked at again this often, this many
/// times.
const PENDING_RETRY: Duration = Duration::from_millis(250);
const PENDING_ATTEMPTS: u32 = 20;

/// What the display settings say of the rate.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Wanted {
    /// The rate an idle output drops to at most ("Minimum refresh rate").
    minimum_millihz: i32,
    /// Always the configured rate ("Extreme refresh rate").
    extreme: bool,
}

static WANTED: Mutex<Wanted> = Mutex::new(Wanted {
    minimum_millihz: LOW_REFRESH_MILLIHZ,
    extreme: false,
});

/// Takes the settings as they are now.
pub(super) fn follow(document: &serde_json::Map<String, serde_json::Value>) {
    let display = document.get("display");
    let minimum = display
        .and_then(|display| display.get("minimumRefreshRate"))
        .and_then(serde_json::Value::as_u64)
        .map_or(LOW_REFRESH_MILLIHZ, |hertz| hertz.min(1_000) as i32 * 1_000);
    let extreme = display
        .and_then(|display| display.get("extremeRefreshRate"))
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false);
    *WANTED
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner) = Wanted {
        minimum_millihz: minimum.max(LOW_REFRESH_MILLIHZ),
        extreme,
    };
}

fn wanted() -> Wanted {
    *WANTED
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

static LAST_INTERACTION: Mutex<Option<Instant>> = Mutex::new(None);

/// The user produced an input event.
pub(super) fn note_interaction() {
    *LAST_INTERACTION
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner) = Some(Instant::now());
}

static LAST_FAST_REPORT: Mutex<Option<Instant>> = Mutex::new(None);

/// A client reported content it produces on its own clock running at
/// `millihz`. LarksDroid does: Android draws on its own vsync and only the
/// newest frame per grant reaches the compositor, so at the low rate fast
/// Android content never shows in the presented frame rate.
pub(super) fn note_content_rate(millihz: u32) {
    if u64::from(millihz) >= FAST_CONTENT_MILLIHZ {
        *LAST_FAST_REPORT
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner) = Some(Instant::now());
    }
}

fn last_fast_report() -> Option<Instant> {
    *LAST_FAST_REPORT
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

fn last_interaction() -> Option<Instant> {
    *LAST_INTERACTION
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

fn refresh_millihz(mode: Mode) -> i32 {
    OutputMode::from(mode).refresh
}

/// Whether `low` keeps the link timing of `high`: only the vertical blanking,
/// and so the refresh rate, differs.
fn same_link(high: Mode, low: Mode) -> bool {
    high.size() == low.size()
        && high.hsync() == low.hsync()
        && high.clock() == low.clock()
        && high.flags() == low.flags()
}

fn same_timing(a: Mode, b: Mode) -> bool {
    same_link(a, b) && a.vsync() == b.vsync()
}

struct AdaptiveOutput {
    output: OutputId,
    crtc: crtc::Handle,
    mode_id: property::Handle,
    /// The configured mode; the kernel runs it after every full commit.
    high: Mode,
    low: Mode,
    low_active: bool,
    /// The CRTC runs `high` or `low`; false while it is off or runs
    /// another mode, when nothing is committed.
    live: bool,
}

pub(super) struct RefreshPolicy {
    enabled: bool,
    wanted: Wanted,
    outputs: Vec<AdaptiveOutput>,
    /// Configured mode and power of every scanout at the last evaluation.
    observed: Vec<(OutputId, Mode, bool)>,
    frames: VecDeque<(Instant, u64)>,
    boost_until: Option<Instant>,
    retry_at: Option<Instant>,
    verify_at: Option<Instant>,
    /// When to rebuild again for an output whose CRTC was not running yet,
    /// and how many attempts are left.
    pending_at: Option<Instant>,
    pending_attempts: u32,
}

impl RefreshPolicy {
    pub(super) fn new() -> Self {
        let enabled = std::env::var("LARKS_AUTO_REFRESH").map_or(true, |value| value != "0");
        if !enabled {
            info!("automatic refresh rate disabled by LARKS_AUTO_REFRESH=0");
        } else {
            gamepad_boost::spawn();
        }
        Self {
            enabled,
            wanted: wanted(),
            outputs: Vec::new(),
            observed: Vec::new(),
            frames: VecDeque::new(),
            boost_until: None,
            retry_at: None,
            verify_at: None,
            pending_at: None,
            pending_attempts: 0,
        }
    }

    /// Rebuilds the adaptive outputs after a configuration or power change.
    /// Every full commit sets the configured mode again, so each output starts
    /// at its high rate.
    /// Says whether a powered output's CRTC did not run its mode yet.
    fn rebuild(&mut self, drm: &DrmDevice, scanouts: &mut [Scanout]) -> bool {
        let mut pending = false;
        self.outputs.clear();
        self.observed = scanouts
            .iter()
            .map(|scanout| (scanout.output.id, scanout.output.mode, scanout.powered))
            .collect();
        for scanout in scanouts.iter_mut() {
            scanout.effective_mode = None;
            if !scanout.powered {
                continue;
            }
            match adaptive_output(drm, scanout, self.wanted.minimum_millihz) {
                Ok(Some(output)) => {
                    info!(
                        output = scanout.output.name,
                        high_millihz = refresh_millihz(output.high),
                        low_millihz = refresh_millihz(output.low),
                        "automatic refresh rate"
                    );
                    self.outputs.push(output);
                }
                Ok(None) => {}
                Err(Eligibility::NotRunning) => pending = true,
                Err(Eligibility::Failed(error)) => {
                    debug!(output = scanout.output.name, %error, "no automatic refresh rate");
                }
            }
        }
        pending
    }

    /// Picks each output's rate and commits a change. `presented_frames`
    /// counts every page flip presented so far.
    pub(super) fn service(
        &mut self,
        now: Instant,
        drm: &DrmDevice,
        scanouts: &mut [Scanout],
        presented_frames: u64,
        frame_scheduler: &mut frame_scheduler::FrameScheduler,
    ) {
        if !self.enabled || !drm.is_active() {
            return;
        }
        let wanted = wanted();
        let another_minimum = wanted.minimum_millihz != self.wanted.minimum_millihz;
        self.wanted = wanted;
        if another_minimum {
            // The outputs are looked at again from their configured rate.
            for output in self.outputs.iter().filter(|output| output.low_active) {
                if let Err(error) =
                    commit_mode(drm, output.crtc, output.mode_id, output.high, false)
                {
                    warn!(%error, "could not leave the low refresh rate");
                }
            }
        }
        let changed = another_minimum
            || self.observed.len() != scanouts.len()
            || scanouts
                .iter()
                .zip(&self.observed)
                .any(|(scanout, observed)| {
                    *observed != (scanout.output.id, scanout.output.mode, scanout.powered)
                });
        let retry_pending = self.pending_at.is_some_and(|at| now >= at);
        if changed || retry_pending {
            if changed {
                self.pending_attempts = PENDING_ATTEMPTS;
            }
            let pending = self.rebuild(drm, scanouts);
            self.pending_at = None;
            if pending && self.pending_attempts > 0 {
                self.pending_attempts -= 1;
                self.pending_at = Some(now + PENDING_RETRY);
            }
            frame_scheduler.retime(scanouts);
            self.boost_until = Some(now + BOOST_AFTER_INPUT);
        }
        if self.outputs.is_empty() {
            return;
        }

        self.frames.push_back((now, presented_frames));
        while self
            .frames
            .front()
            .is_some_and(|(at, _)| now.saturating_duration_since(*at) > RATE_WINDOW)
            && self.frames.len() > 1
        {
            self.frames.pop_front();
        }
        if let Some(interaction) = last_interaction() {
            let until = interaction + BOOST_AFTER_INPUT;
            if self.boost_until.is_none_or(|boost| boost < until) {
                self.boost_until = Some(until);
            }
        }
        if let Some(report) = last_fast_report() {
            let until = report + BOOST_AFTER_FAST_CONTENT;
            if self.boost_until.is_none_or(|boost| boost < until) {
                self.boost_until = Some(until);
            }
        }
        if let (Some((first_at, first)), Some((last_at, last))) =
            (self.frames.front(), self.frames.back())
        {
            let span = last_at.saturating_duration_since(*first_at);
            if span >= RATE_WINDOW / 2 {
                let millihz = (last - first) * 1_000_000_000_000 / span.as_nanos().max(1) as u64;
                if millihz >= FAST_CONTENT_MILLIHZ {
                    let until = now + BOOST_AFTER_FAST_CONTENT;
                    if self.boost_until.is_none_or(|boost| boost < until) {
                        self.boost_until = Some(until);
                    }
                }
            }
        }
        let mut retimed = false;
        if self.verify_at.is_none_or(|at| now >= at) {
            self.verify_at = Some(now + VERIFY_INTERVAL);
            retimed |= self.verify(drm, scanouts);
        }
        if self.retry_at.is_some_and(|retry| now < retry) {
            if retimed {
                frame_scheduler.retime(scanouts);
            }
            return;
        }
        self.retry_at = None;

        let want_low =
            !self.wanted.extreme && self.boost_until.is_none_or(|boost| now >= boost);
        for output in &mut self.outputs {
            if !output.live || output.low_active == want_low {
                continue;
            }
            let mode = if want_low { output.low } else { output.high };
            match commit_mode(drm, output.crtc, output.mode_id, mode, false) {
                Ok(()) => {
                    output.low_active = want_low;
                    if let Some(scanout) = scanouts
                        .iter_mut()
                        .find(|scanout| scanout.output.id == output.output)
                    {
                        scanout.effective_mode = want_low.then_some(output.low);
                    }
                    retimed = true;
                    debug!(
                        refresh_millihz = refresh_millihz(mode),
                        "switched refresh rate"
                    );
                }
                Err(error) if error.raw_os_error() == Some(libc::EBUSY) => {
                    self.retry_at = Some(now + BUSY_RETRY);
                }
                Err(error) => {
                    warn!(%error, "refresh rate switch failed; keeping the configured rate");
                    if let Some(scanout) = scanouts
                        .iter_mut()
                        .find(|scanout| scanout.output.id == output.output)
                    {
                        scanout.effective_mode = None;
                    }
                    retimed = true;
                    output.low_active = false;
                    output.low = output.high;
                }
            }
        }
        if retimed {
            frame_scheduler.retime(scanouts);
        }
    }

    /// Reads each CRTC's mode back and follows what the kernel runs; says
    /// whether a frame clock changed.
    fn verify(&mut self, drm: &DrmDevice, scanouts: &mut [Scanout]) -> bool {
        let mut retimed = false;
        for output in &mut self.outputs {
            let current = drm.get_crtc(output.crtc).ok().and_then(|crtc| crtc.mode());
            let (live, low_active) = match current {
                Some(mode) if same_timing(mode, output.low) => (true, true),
                Some(mode) if same_timing(mode, output.high) => (true, false),
                _ => (false, false),
            };
            output.live = live;
            if output.low_active != low_active {
                debug!(
                    low_active,
                    "the CRTC's refresh rate changed outside the policy"
                );
                output.low_active = low_active;
                if let Some(scanout) = scanouts
                    .iter_mut()
                    .find(|scanout| scanout.output.id == output.output)
                {
                    scanout.effective_mode = low_active.then_some(output.low);
                }
                retimed = true;
            }
        }
        retimed
    }

    pub(super) fn limit_dispatch_timeout(&self, now: Instant, timeout: Duration) -> Duration {
        let mut timeout = timeout;
        if let Some(pending) = self.pending_at {
            timeout = timeout.min(pending.saturating_duration_since(now));
        }
        if self.outputs.is_empty() {
            return timeout;
        }
        if let Some(retry) = self.retry_at {
            timeout = timeout.min(retry.saturating_duration_since(now));
        }
        // Nothing drops when the boost ends if the rate is held.
        if !self.wanted.extreme
            && self.outputs.iter().any(|output| !output.low_active)
            && let Some(boost) = self.boost_until
        {
            timeout = timeout.min(boost.saturating_duration_since(now));
        }
        // A reset to the high rate is found by the next read-back.
        if self.outputs.iter().any(|output| output.low_active)
            && let Some(verify) = self.verify_at
        {
            timeout = timeout.min(verify.saturating_duration_since(now));
        }
        timeout
    }
}

/// Why an output has no automatic refresh rate now.
enum Eligibility {
    /// Its CRTC does not run the configured mode yet.
    NotRunning,
    Failed(Box<dyn Error>),
}

impl From<std::io::Error> for Eligibility {
    fn from(error: std::io::Error) -> Self {
        Self::Failed(error.into())
    }
}

impl From<Box<dyn Error>> for Eligibility {
    fn from(error: Box<dyn Error>) -> Self {
        Self::Failed(error)
    }
}

fn adaptive_output(
    drm: &DrmDevice,
    scanout: &Scanout,
    minimum_millihz: i32,
) -> Result<Option<AdaptiveOutput>, Eligibility> {
    let high = scanout.output.mode;
    if scanout.surface.is_virtual() || refresh_millihz(high) <= minimum_millihz + 500 {
        return Ok(None);
    }
    // A mode change on a CRTC that is off needs a modeset: test only once
    // the power-on commit runs the configured mode.
    let running = drm.get_crtc(scanout.output.crtc)?.mode();
    if !running.is_some_and(|mode| same_timing(mode, high)) {
        return Err(Eligibility::NotRunning);
    }
    let Some(low) = drm
        .get_connector(scanout.output.connector, false)?
        .modes()
        .iter()
        .copied()
        .filter(|mode| same_link(high, *mode))
        .filter(|mode| {
            (minimum_millihz - 500..refresh_millihz(high) - 500).contains(&refresh_millihz(*mode))
        })
        .min_by_key(|mode| refresh_millihz(*mode))
    else {
        return Ok(None);
    };
    let Some(mode_id) = optional_named_property(drm, scanout.output.crtc, "MODE_ID")? else {
        return Ok(None);
    };
    // Only a kernel that switches this panel live takes the mode without a
    // modeset.
    if let Err(error) = commit_mode(drm, scanout.output.crtc, mode_id, low, true) {
        debug!(output = scanout.output.name, %error, "live refresh switch refused");
        return Ok(None);
    }
    Ok(Some(AdaptiveOutput {
        output: scanout.output.id,
        crtc: scanout.output.crtc,
        mode_id,
        high,
        low,
        low_active: false,
        live: true,
    }))
}

fn commit_mode(
    drm: &DrmDevice,
    crtc: crtc::Handle,
    mode_id: property::Handle,
    mode: Mode,
    test_only: bool,
) -> std::io::Result<()> {
    let blob = drm.create_property_blob(&mode)?;
    let mut request = AtomicModeReq::new();
    request.add_property(crtc, mode_id, blob);
    let flags = if test_only {
        AtomicCommitFlags::TEST_ONLY
    } else {
        AtomicCommitFlags::NONBLOCK
    };
    let result = drm.atomic_commit(flags, request);
    if let property::Value::Blob(id) = blob
        && let Err(error) = drm.destroy_property_blob(id)
    {
        debug!(%error, "could not release a refresh mode blob");
    }
    result
}

/// Passes Guide on to [`crate::game_pad`], and otherwise
/// watches `/dev/input/event*` gamepad devices read-only (never grabbing) and
/// calls `cpu_scheduling::note_interaction()` on button presses or meaningful
/// stick/trigger movement so controller navigation boosts refresh rate and
/// scheduling hints just like touch/pointer/keyboard input.
mod gamepad_boost {
    use std::collections::HashMap;
    use std::ffi::CString;
    use std::fs;
    use std::os::fd::RawFd;
    use std::path::PathBuf;
    use std::sync::Once;
    use std::time::{Duration, Instant};

    use tracing::{debug, info};

    const EV_KEY: u16 = 0x01;
    const EV_ABS: u16 = 0x03;
    const ABS_HAT0X: u16 = 0x10;
    const ABS_HAT3Y: u16 = 0x17;
    const BTN_JOYSTICK: usize = 0x120;
    const BTN_GAMEPAD_FIRST: usize = 0x130;
    const BTN_GAMEPAD_LAST: usize = 0x13f;
    const EVIOCGBIT_EV_KEY_96: libc::c_ulong = 0x8060_4521;
    const INTERACTION_THROTTLE: Duration = Duration::from_millis(50);

    #[repr(C)]
    #[derive(Clone, Copy)]
    struct InputEvent {
        tv_sec: i64,
        tv_usec: i64,
        type_: u16,
        code: u16,
        value: i32,
    }

    #[repr(C)]
    #[derive(Default)]
    struct InputAbsInfo {
        value: i32,
        minimum: i32,
        maximum: i32,
        fuzz: i32,
        flat: i32,
        resolution: i32,
    }

    struct OpenPad {
        fd: RawFd,
        path: PathBuf,
        abs_anchor: HashMap<u16, (i32, i32)>, // code -> (last_triggered, threshold)
        chord: crate::game_pad::Chord,
    }

    impl Drop for OpenPad {
        fn drop(&mut self) {
            unsafe {
                libc::close(self.fd);
            }
        }
    }

    fn eviocgabs(code: u16) -> libc::c_ulong {
        (2u64 << 30 | 24u64 << 16 | (u64::from(b'E') << 8) | (0x40 + u64::from(code)))
            as libc::c_ulong
    }

    fn bit_set(bits: &[u8], bit: usize) -> bool {
        let byte = bit / 8;
        byte < bits.len() && (bits[byte] & (1 << (bit % 8))) != 0
    }

    fn is_gamepad_fd(fd: RawFd) -> bool {
        let mut key_bits = [0u8; 96];
        let rc = unsafe { libc::ioctl(fd, EVIOCGBIT_EV_KEY_96 as _, key_bits.as_mut_ptr()) };
        if rc < 0 {
            return false;
        }
        bit_set(&key_bits, BTN_JOYSTICK)
            || (BTN_GAMEPAD_FIRST..=BTN_GAMEPAD_LAST).any(|b| bit_set(&key_bits, b))
    }

    fn axis_threshold(fd: RawFd, code: u16) -> i32 {
        let mut info = InputAbsInfo::default();
        let rc = unsafe { libc::ioctl(fd, eviocgabs(code) as _, &mut info as *mut InputAbsInfo) };
        if rc < 0 {
            return 64;
        }
        let span = i64::from(info.maximum) - i64::from(info.minimum);
        let pct = (span.abs() * 3 / 100) as i32;
        pct.max(info.flat).max(info.fuzz * 2).max(16)
    }

    fn try_open_gamepad(path: &PathBuf) -> Option<OpenPad> {
        let cpath = CString::new(path.to_str()?).ok()?;
        let fd = unsafe {
            libc::open(
                cpath.as_ptr(),
                libc::O_RDONLY | libc::O_NONBLOCK | libc::O_CLOEXEC,
            )
        };
        if fd < 0 {
            return None;
        }
        if !is_gamepad_fd(fd) {
            unsafe { libc::close(fd) };
            return None;
        }
        info!(device = %path.display(), "watching gamepad for interaction boost");
        Some(OpenPad {
            fd,
            path: path.clone(),
            abs_anchor: HashMap::new(),
            chord: crate::game_pad::Chord::default(),
        })
    }

    fn scan_gamepads(pads: &mut Vec<OpenPad>) {
        let Ok(entries) = fs::read_dir("/dev/input") else {
            return;
        };
        for entry in entries.flatten() {
            let name = entry.file_name();
            let Some(name_str) = name.to_str() else {
                continue;
            };
            if !name_str.starts_with("event") {
                continue;
            }
            let path = entry.path();
            if pads.iter().any(|p| p.path == path) {
                continue;
            }
            if let Some(pad) = try_open_gamepad(&path) {
                pads.push(pad);
            }
        }
    }

    pub(super) fn spawn() {
        static STARTED: Once = Once::new();
        STARTED.call_once(|| {
            if let Err(error) = std::thread::Builder::new()
                .name("gamepad-boost".into())
                .spawn(run)
            {
                debug!(%error, "could not start gamepad interaction watcher");
            }
        });
    }

    fn run() {
        let inotify_fd = unsafe { libc::inotify_init1(libc::IN_NONBLOCK | libc::IN_CLOEXEC) };
        if inotify_fd >= 0 {
            if let Ok(dir) = CString::new("/dev/input") {
                unsafe {
                    libc::inotify_add_watch(
                        inotify_fd,
                        dir.as_ptr(),
                        libc::IN_CREATE | libc::IN_ATTRIB | libc::IN_DELETE,
                    );
                }
            }
        }

        let mut pads: Vec<OpenPad> = Vec::new();
        scan_gamepads(&mut pads);

        let mut last_boost = Instant::now() - INTERACTION_THROTTLE;
        let mut ev_buf = [InputEvent {
            tv_sec: 0,
            tv_usec: 0,
            type_: 0,
            code: 0,
            value: 0,
        }; 32];
        let mut inotify_buf = [0u8; 4096];

        loop {
            let mut pfds: Vec<libc::pollfd> = Vec::with_capacity(pads.len() + 1);
            if inotify_fd >= 0 {
                pfds.push(libc::pollfd {
                    fd: inotify_fd,
                    events: libc::POLLIN,
                    revents: 0,
                });
            }
            let pad_offset = pfds.len();
            for pad in &pads {
                pfds.push(libc::pollfd {
                    fd: pad.fd,
                    events: libc::POLLIN,
                    revents: 0,
                });
            }

            if pfds.is_empty() {
                std::thread::sleep(Duration::from_secs(2));
                scan_gamepads(&mut pads);
                continue;
            }

            let rc = unsafe { libc::poll(pfds.as_mut_ptr(), pfds.len() as libc::nfds_t, -1) };
            if rc < 0 {
                let err = std::io::Error::last_os_error();
                if err.raw_os_error() == Some(libc::EINTR) {
                    continue;
                }
                std::thread::sleep(Duration::from_millis(200));
                continue;
            }

            let mut need_rescan = false;
            if inotify_fd >= 0 && (pfds[0].revents & libc::POLLIN) != 0 {
                loop {
                    let n = unsafe {
                        libc::read(
                            inotify_fd,
                            inotify_buf.as_mut_ptr().cast(),
                            inotify_buf.len(),
                        )
                    };
                    if n <= 0 {
                        break;
                    }
                    need_rescan = true;
                }
            }

            let mut interacted = false;
            let mut remove_indices: Vec<usize> = Vec::new();
            for (idx, pfd) in pfds[pad_offset..].iter().enumerate() {
                if (pfd.revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL)) != 0 {
                    remove_indices.push(idx);
                    continue;
                }
                if (pfd.revents & libc::POLLIN) == 0 {
                    continue;
                }
                let pad = &mut pads[idx];
                loop {
                    let n = unsafe {
                        libc::read(
                            pad.fd,
                            ev_buf.as_mut_ptr().cast(),
                            std::mem::size_of_val(&ev_buf),
                        )
                    };
                    if n < 0 {
                        let errno = std::io::Error::last_os_error().raw_os_error();
                        if errno == Some(libc::EAGAIN) || errno == Some(libc::EWOULDBLOCK) {
                            break;
                        }
                        remove_indices.push(idx);
                        break;
                    }
                    if n == 0 {
                        remove_indices.push(idx);
                        break;
                    }
                    let count = (n as usize) / std::mem::size_of::<InputEvent>();
                    for ev in &ev_buf[..count] {
                        match ev.type_ {
                            EV_KEY => {
                                interacted = true;
                                if let Some(request) = pad.chord.key(ev.code, ev.value) {
                                    crate::game_pad::publish(request);
                                }
                            }
                            EV_ABS => {
                                if (ABS_HAT0X..=ABS_HAT3Y).contains(&ev.code) {
                                    interacted = true;
                                } else {
                                    let entry =
                                        pad.abs_anchor.entry(ev.code).or_insert_with(|| {
                                            (ev.value, axis_threshold(pad.fd, ev.code))
                                        });
                                    if (ev.value - entry.0).abs() >= entry.1 {
                                        entry.0 = ev.value;
                                        interacted = true;
                                    }
                                }
                            }
                            _ => {}
                        }
                    }
                }
            }

            for idx in remove_indices.into_iter().rev() {
                pads.swap_remove(idx);
            }
            if need_rescan {
                scan_gamepads(&mut pads);
            }
            if interacted {
                let now = Instant::now();
                if now.saturating_duration_since(last_boost) >= INTERACTION_THROTTLE {
                    last_boost = now;
                    crate::cpu_scheduling::note_interaction();
                }
            }
        }
    }
}
