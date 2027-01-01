//! A display without hardware, for streaming a desk to another computer.
//!
//! It is an output like any other: Flutter renders it, windows open on it and
//! clients can capture it. Only its surface takes frames without showing them,
//! and a timer reports each frame presented at its refresh edge.

use std::cell::Cell;
use std::num::NonZeroU32;
use std::sync::PoisonError;

use smithay::backend::drm::{DrmError, PlaneInfo};
use smithay::reexports::calloop::timer::{TimeoutAction, Timer};

use super::presentation_clock::PageFlipCompletion;
use super::*;

pub(super) const NAME: &str = "Virtual-1";
/// The kernel hands out small object numbers, so these never name a real one.
const CONNECTOR: u32 = 0x7fff_0001;
const CRTC: u32 = 0x7fff_0002;
const PLANE: u32 = 0x7fff_0003;

/// The smallest and largest picture and refresh rate a stream may ask for.
const WIDTHS: std::ops::RangeInclusive<u32> = 640..=3840;
const HEIGHTS: std::ops::RangeInclusive<u32> = 480..=2160;
const REFRESH_HZ: std::ops::RangeInclusive<u32> = 24..=240;

static WANTED: Mutex<Option<VirtualMode>> = Mutex::new(None);
/// The picture size of the display that is running, once it is.
static RUNNING: Mutex<Option<(u16, u16, u32)>> = Mutex::new(None);

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) struct VirtualMode {
    pub(super) width: u32,
    pub(super) height: u32,
    pub(super) refresh_hz: u32,
}

impl VirtualMode {
    pub(super) fn new(width: u32, height: u32, refresh_hz: u32) -> Result<Self, String> {
        if !WIDTHS.contains(&width) || !HEIGHTS.contains(&height) {
            return Err(format!(
                "{width}x{height} is outside {}x{} to {}x{}",
                WIDTHS.start(),
                HEIGHTS.start(),
                WIDTHS.end(),
                HEIGHTS.end()
            ));
        }
        if !REFRESH_HZ.contains(&refresh_hz) {
            return Err(format!(
                "{refresh_hz} Hz is outside {} to {} Hz",
                REFRESH_HZ.start(),
                REFRESH_HZ.end()
            ));
        }
        // Video encoders take whole pairs of pixels only.
        if width % 2 != 0 || height % 2 != 0 {
            return Err(format!("{width}x{height} must be even in both directions"));
        }
        Ok(Self {
            width,
            height,
            refresh_hz,
        })
    }

    /// The mode without blanking: nothing is sent over a wire.
    fn drm_mode(self) -> Mode {
        let (width, height) = (self.width as u16, self.height as u16);
        let mut name = [0; 32];
        for (slot, byte) in name
            .iter_mut()
            .zip(format!("{width}x{height}").into_bytes())
        {
            *slot = byte as _;
        }
        // The pixel clock is in kHz, so round up: a rate just below the one
        // asked for would read as one hertz less.
        let clock = (self.width * self.height)
            .saturating_mul(self.refresh_hz)
            .div_ceil(1_000);
        Mode::from(drm_ffi::drm_mode_modeinfo {
            clock,
            hdisplay: width,
            hsync_start: width,
            hsync_end: width,
            htotal: width,
            hskew: 0,
            vdisplay: height,
            vsync_start: height,
            vsync_end: height,
            vtotal: height,
            vscan: 0,
            vrefresh: self.refresh_hz,
            flags: 0,
            type_: 0,
            name,
        })
    }
}

/// The display that should exist now.
pub(super) fn wanted() -> Option<VirtualMode> {
    *WANTED.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Says whether that changed anything; the caller then rescans the outputs.
pub(super) fn set_wanted(mode: Option<VirtualMode>) -> bool {
    let mut wanted = WANTED.lock().unwrap_or_else(PoisonError::into_inner);
    std::mem::replace(&mut *wanted, mode) != mode
}

/// Notes which virtual display the outputs in use hold.
pub(super) fn note_running(scanouts: &[Scanout]) {
    let running = scanouts
        .iter()
        .find(|scanout| scanout.surface.is_virtual())
        .map(|scanout| {
            let (width, height) = scanout.output.mode.size();
            (width, height, scanout.output.mode.vrefresh())
        });
    *RUNNING.lock().unwrap_or_else(PoisonError::into_inner) = running;
}

/// Whether the outputs in use are the ones asked for.
pub(super) fn settled() -> bool {
    let wanted = wanted().map(|mode| (mode.width as u16, mode.height as u16, mode.refresh_hz));
    *RUNNING.lock().unwrap_or_else(PoisonError::into_inner) == wanted
}

pub(super) fn is_virtual(name: &str) -> bool {
    name == NAME
}

fn handle<T: From<NonZeroU32>>(number: u32) -> T {
    NonZeroU32::new(number)
        .expect("virtual object numbers are not zero")
        .into()
}

/// The wanted display as an output, beside the connected ones.
pub(super) fn connected(configuration: &RuntimeOutputConfiguration) -> Option<ConnectedOutput> {
    let mode = wanted()?;
    Some(ConnectedOutput {
        id: OutputId(u64::from(CONNECTOR)),
        name: NAME.to_owned(),
        connector: handle(CONNECTOR),
        crtc: handle(CRTC),
        mode: mode.drm_mode(),
        transform: configuration.effective_transform(NAME),
        vrr_enabled: false,
        default_scale_120: SCALE_BASE,
    })
}

/// Where an output's frames go: to a real display, or nowhere.
pub(super) enum DisplaySurface {
    Kms(DrmSurface),
    Virtual(VirtualSurface),
}

pub(super) struct VirtualSurface {
    /// A real primary plane's formats, so every buffer pool stays alike.
    plane: PlaneInfo,
    mode: Cell<Mode>,
}

impl DisplaySurface {
    /// The surface for `output`, and the properties of the plane it uses.
    pub(super) fn create(
        drm: &mut DrmDevice,
        output: &ConnectedOutput,
    ) -> Result<(Self, AtlasPlaneProperties), Box<dyn Error>> {
        if !is_virtual(&output.name) {
            let surface = drm.create_surface(output.crtc, output.mode, &[output.connector])?;
            let properties = AtlasPlaneProperties::load(drm, surface.plane())?;
            return Ok((Self::Kms(surface), properties));
        }
        let crtc = *drm
            .crtcs()
            .first()
            .ok_or("the display device has no CRTC to take pixel formats from")?;
        let mut plane = drm
            .planes(&crtc)?
            .primary
            .into_iter()
            .next()
            .ok_or("the display device has no plane to take pixel formats from")?;
        let properties = AtlasPlaneProperties::load(drm, plane.handle)?;
        plane.handle = handle(PLANE);
        Ok((
            Self::Virtual(VirtualSurface {
                plane,
                mode: Cell::new(output.mode),
            }),
            properties,
        ))
    }

    pub(super) fn is_virtual(&self) -> bool {
        matches!(self, Self::Virtual(_))
    }

    pub(super) fn plane(&self) -> plane::Handle {
        self.plane_info().handle
    }

    pub(super) fn plane_info(&self) -> &PlaneInfo {
        match self {
            Self::Kms(surface) => surface.plane_info(),
            Self::Virtual(surface) => &surface.plane,
        }
    }

    pub(super) fn current_mode(&self) -> Mode {
        match self {
            Self::Kms(surface) => surface.current_mode(),
            Self::Virtual(surface) => surface.mode.get(),
        }
    }

    pub(super) fn pending_mode(&self) -> Mode {
        match self {
            Self::Kms(surface) => surface.pending_mode(),
            Self::Virtual(surface) => surface.mode.get(),
        }
    }

    pub(super) fn use_mode(&self, mode: Mode) -> Result<(), DrmError> {
        match self {
            Self::Kms(surface) => surface.use_mode(mode),
            Self::Virtual(surface) => {
                surface.mode.set(mode);
                Ok(())
            }
        }
    }

    pub(super) fn vrr_supported(
        &self,
        connector: connector::Handle,
    ) -> Result<VrrSupport, DrmError> {
        match self {
            Self::Kms(surface) => surface.vrr_supported(connector),
            Self::Virtual(_) => Ok(VrrSupport::NotSupported),
        }
    }

    pub(super) fn vrr_enabled(&self) -> bool {
        match self {
            Self::Kms(surface) => surface.vrr_enabled(),
            Self::Virtual(_) => false,
        }
    }

    pub(super) fn use_vrr(&self, enabled: bool) -> Result<(), DrmError> {
        match self {
            Self::Kms(surface) => surface.use_vrr(enabled),
            Self::Virtual(_) => Ok(()),
        }
    }

    pub(super) fn test_state<'a>(
        &self,
        planes: impl IntoIterator<Item = PlaneState<'a>>,
        allow_modeset: bool,
    ) -> Result<(), DrmError> {
        match self {
            Self::Kms(surface) => surface.test_state(planes, allow_modeset),
            Self::Virtual(_) => Ok(()),
        }
    }

    /// Whoever asks for an `event` must not wait for one from a virtual
    /// display: only [`present_at_edge`] reports its frames.
    pub(super) fn commit<'a>(
        &self,
        planes: impl IntoIterator<Item = PlaneState<'a>>,
        event: bool,
    ) -> Result<(), DrmError> {
        match self {
            Self::Kms(surface) => surface.commit(planes, event),
            Self::Virtual(_) => Ok(()),
        }
    }

    pub(super) fn clear(&self) -> Result<(), DrmError> {
        match self {
            Self::Kms(surface) => surface.clear(),
            Self::Virtual(_) => Ok(()),
        }
    }
}

/// The first refresh edge at or after `now` on the grid through `target`.
fn next_edge(now: Instant, target: Instant, interval: Duration) -> Instant {
    let Some(late) = now.checked_duration_since(target) else {
        return target;
    };
    let interval = interval.max(Duration::from_millis(1));
    let periods = late.as_nanos().div_ceil(interval.as_nanos());
    target + interval * u32::try_from(periods).unwrap_or(u32::MAX)
}

/// Reports the frame just submitted as presented at its refresh edge, as a
/// page flip would.
#[cfg(feature = "flutter")]
pub(super) fn present_at_edge(
    events: &mut RuntimeState,
    crtc: crtc::Handle,
    target: Instant,
    interval: Duration,
) -> Result<(), Box<dyn Error>> {
    let edge = next_edge(Instant::now(), target, interval);
    events
        .frontend()
        .loop_handle
        .insert_source(Timer::from_deadline(edge), move |_, _, state| {
            let now = Instant::now();
            let presented_at = presentation_clock::monotonic_now()
                .and_then(|clock| clock.checked_sub(now.saturating_duration_since(edge)));
            state.pending.remove(&crtc);
            state.completed_page_flips.push_back(PageFlipCompletion {
                crtc,
                observed_at: edge,
                presented_at,
                edge: presented_at,
                sequence: None,
            });
            TimeoutAction::Drop
        })
        .map_err(|error| format!("could not time a virtual display's frame: {error}"))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn made_up_mode_reads_back_as_asked() {
        for (width, height, refresh) in [(1920, 1080, 60), (2560, 1600, 144), (1366, 768, 75)] {
            let mode = VirtualMode::new(width, height, refresh).unwrap().drm_mode();
            let output: OutputMode = mode.into();
            assert_eq!(
                (output.size.w, output.size.h),
                (width as i32, height as i32)
            );
            assert!(
                output.refresh.abs_diff(refresh as i32 * 1000) <= 1,
                "{width}x{height}@{refresh} reads as {}",
                output.refresh
            );
            assert_eq!(mode.vrefresh(), refresh);
        }
    }

    #[test]
    fn unusable_modes_are_refused() {
        assert!(VirtualMode::new(320, 200, 60).is_err());
        assert!(VirtualMode::new(7680, 4320, 60).is_err());
        assert!(VirtualMode::new(1920, 1080, 0).is_err());
        assert!(VirtualMode::new(1921, 1080, 60).is_err());
    }

    #[test]
    fn late_frames_wait_for_the_next_edge() {
        let target = Instant::now();
        let interval = Duration::from_millis(16);
        assert_eq!(next_edge(target, target, interval), target);
        assert_eq!(
            next_edge(target - Duration::from_millis(5), target, interval),
            target
        );
        assert_eq!(
            next_edge(target + Duration::from_millis(1), target, interval),
            target + interval
        );
        assert_eq!(
            next_edge(target + Duration::from_millis(33), target, interval),
            target + interval * 3
        );
    }
}
