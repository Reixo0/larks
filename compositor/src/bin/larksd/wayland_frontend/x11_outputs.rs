//! The screens X11 apps see.
//!
//! Xwayland gets `wl_output` objects of its own instead of the ones Wayland
//! clients share. On the phone the screen turns upright for home while a
//! landscape game waits in the background. Android stops such an app and does
//! not tell it; a Windows game under Wine that hears of it moves its picture
//! inside its window and never puts it back. So X11 keeps seeing a landscape
//! screen. While an upright X11 app is in front of such a game, a second
//! screen fills the space below it, so that touches reach the whole app.
//!
//! The modes are in X11's own pixels and already turned, so Xwayland needs no
//! `xdg_output` and is not offered one.

use std::any::TypeId;
use std::sync::{Arc, Mutex, Weak as ArcWeak};
use std::time::Duration;

use larks_core::topology::OutputId;
use smithay::output::Output;
use smithay::reexports::calloop::timer::{TimeoutAction, Timer};
use smithay::reexports::wayland_server::backend::{ClientId, GlobalId};
use smithay::reexports::wayland_server::protocol::wl_output::{
    self, Mode as ModeFlags, Subpixel, Transform, WlOutput,
};
use smithay::reexports::wayland_server::{
    Client, DataInit, DisplayHandle, New, Resource, Weak,
};
use smithay::utils::{Logical, Rectangle, Size};
use smithay::wayland::output::WlOutputData;
use smithay::wayland::{Dispatch2, GlobalDispatch2};
use tracing::warn;

use super::{RuntimeState, WaylandFrontend};

const VERSION: u32 = 4;

#[derive(Clone, Debug, PartialEq, Eq)]
struct Screen {
    location: (i32, i32),
    size: (i32, i32),
    millimetres: (i32, i32),
    refresh: i32,
}

#[derive(Debug)]
struct Shared {
    name: String,
    screen: Mutex<Screen>,
    instances: Mutex<Vec<Weak<WlOutput>>>,
}

impl Shared {
    fn send(&self, output: &WlOutput) {
        let screen = self.screen.lock().unwrap().clone();
        output.geometry(
            screen.location.0,
            screen.location.1,
            screen.millimetres.0,
            screen.millimetres.1,
            Subpixel::Unknown,
            "Larks".into(),
            self.name.clone(),
            Transform::Normal,
        );
        output.mode(
            ModeFlags::Current | ModeFlags::Preferred,
            screen.size.0,
            screen.size.1,
            screen.refresh,
        );
        if output.version() >= 2 {
            output.done();
        }
    }
}

impl Shared {
    fn show(&self, screen: Screen) {
        if *self.screen.lock().unwrap() == screen {
            return;
        }
        *self.screen.lock().unwrap() = screen;
        for output in self.instances.lock().unwrap().iter() {
            if let Ok(output) = output.upgrade() {
                self.send(&output);
            }
        }
    }
}

/// The global only Xwayland sees.
pub(super) struct X11OutputGlobal(Arc<Shared>);

pub(super) struct X11OutputData(ArcWeak<Shared>);

impl GlobalDispatch2<WlOutput, RuntimeState> for X11OutputGlobal {
    fn bind(
        &self,
        _state: &mut RuntimeState,
        _handle: &DisplayHandle,
        _client: &Client,
        resource: New<WlOutput>,
        data_init: &mut DataInit<'_, RuntimeState>,
    ) {
        let output = data_init.init(resource, X11OutputData(Arc::downgrade(&self.0)));
        if output.version() >= 4 {
            output.name(self.0.name.clone());
        }
        if output.version() >= 2 {
            output.scale(1);
        }
        self.0.send(&output);
        self.0.instances.lock().unwrap().push(output.downgrade());
    }

    fn can_view(&self, client: &Client) -> bool {
        super::xwayland::is_client(client)
    }
}

impl Dispatch2<WlOutput, RuntimeState> for X11OutputData {
    fn request(
        &self,
        _state: &mut RuntimeState,
        _client: &Client,
        _resource: &WlOutput,
        _request: wl_output::Request,
        _handle: &DisplayHandle,
        _data_init: &mut DataInit<'_, RuntimeState>,
    ) {
    }

    fn destroyed(&self, _state: &mut RuntimeState, _client: ClientId, output: &WlOutput) {
        if let Some(shared) = self.0.upgrade() {
            shared
                .instances
                .lock()
                .unwrap()
                .retain(|instance| instance.id() != output.id());
        }
    }
}

/// Whether Xwayland is kept from a global: the shared outputs, which turn with
/// the phone, and `xdg_output`, which only knows those.
pub(super) fn hidden_from_x11(interface: &str, data: TypeId) -> bool {
    interface == "zxdg_output_manager_v1" || data == TypeId::of::<WlOutputData>()
}

/// A screen's place in the topology, and whether it is the space below it.
type Key = (OutputId, bool);

#[derive(Default)]
pub(super) struct X11Outputs {
    entries: Vec<(Key, GlobalId, Arc<Shared>)>,
}

/// One screen in X11's pixels; `landscape` lays an upright one on its side.
fn screen(
    geometry: Rectangle<i32, Logical>,
    scale: f64,
    millimetres: (i32, i32),
    refresh: i32,
    landscape: bool,
) -> Screen {
    let mut size: Size<i32, Logical> = geometry.size;
    if landscape && size.h > size.w {
        size = Size::from((size.h, size.w));
    }
    let pixels = |value: i32| (f64::from(value) * scale).round() as i32;
    let (short, long) = (
        millimetres.0.min(millimetres.1),
        millimetres.0.max(millimetres.1),
    );
    Screen {
        location: (pixels(geometry.loc.x), pixels(geometry.loc.y)),
        size: (pixels(size.w), pixels(size.h)),
        millimetres: if size.w > size.h {
            (long, short)
        } else {
            (short, long)
        },
        refresh,
    }
}

/// What `lying`, a landscape screen, leaves uncovered of an upright one.
fn below(lying: &Screen) -> Screen {
    let (long, short) = lying.size;
    Screen {
        location: (lying.location.0, lying.location.1 + short),
        size: (short, long - short),
        ..lying.clone()
    }
}

fn physical_size(output: &Output) -> (i32, i32) {
    let size = output.physical_properties().size;
    (size.w, size.h)
}

impl WaylandFrontend {
    /// Tells Xwayland of the screens as X11 apps should see them now. Cheap
    /// when nothing changed.
    pub(crate) fn sync_x11_outputs(&mut self) {
        let Some(scale) = self.xwayland_client_scale() else {
            return;
        };
        let landscape = self.landscape_game_open();
        let upright_app = landscape && self.upright_x11_app_in_front();
        let mut wanted = Vec::with_capacity(self.outputs.len() + 1);
        for entry in &self.outputs {
            let refresh = entry
                .output
                .current_mode()
                .map_or(60_000, |mode| mode.refresh);
            let screen = screen(
                entry.logical_geometry,
                scale,
                physical_size(&entry.output),
                refresh,
                landscape,
            );
            if upright_app {
                wanted.push(((entry.id, true), entry.connector.clone() + "-below", below(&screen)));
            }
            wanted.push(((entry.id, false), entry.connector.clone(), screen));
        }

        let display = self.display_handle.clone();
        let mut gone = Vec::new();
        self.x11_outputs.entries.retain(|(key, global, _)| {
            let kept = wanted.iter().any(|(id, _, _)| id == key);
            if !kept {
                gone.push(global.clone());
            }
            kept
        });
        for global in gone {
            // Xwayland may be about to bind it: a screen that is already
            // removed then is a protocol error, which ends every X11 app.
            display.disable_global::<RuntimeState>(global.clone());
            let handle = display.clone();
            let removal = self.loop_handle.insert_source(
                Timer::from_duration(Duration::from_secs(5)),
                move |_, _, _| {
                    handle.remove_global::<RuntimeState>(global.clone());
                    TimeoutAction::Drop
                },
            );
            if let Err(error) = removal {
                warn!(%error, "could not remove an X11 screen later");
            }
        }
        for (key, name, screen) in wanted {
            let known = self.x11_outputs.entries.iter().find(|(id, _, _)| *id == key);
            if let Some((_, _, shared)) = known {
                shared.show(screen);
                continue;
            }
            let shared = Arc::new(Shared {
                name,
                screen: Mutex::new(screen),
                instances: Mutex::default(),
            });
            let global = display
                .create_global::<RuntimeState, WlOutput, _>(VERSION, X11OutputGlobal(shared.clone()));
            self.x11_outputs.entries.push((key, global, shared));
        }
    }

    /// Whether a landscape game runs on the phone, in front or not.
    #[cfg(feature = "flutter")]
    fn landscape_game_open(&self) -> bool {
        self.mobile_shell
            && self.outputs.len() == 1
            && self
                .space
                .elements()
                .any(super::minimized::holds_landscape)
    }

    #[cfg(not(feature = "flutter"))]
    fn landscape_game_open(&self) -> bool {
        false
    }

    #[cfg(feature = "flutter")]
    fn upright_x11_app_in_front(&self) -> bool {
        let upright = self
            .outputs
            .iter()
            .all(|entry| entry.logical_geometry.size.h > entry.logical_geometry.size.w);
        upright
            && self.topmost_window().is_some_and(|window| {
                window.x11_surface().is_some() && !super::minimized::holds_landscape(&window)
            })
    }

    #[cfg(not(feature = "flutter"))]
    fn upright_x11_app_in_front(&self) -> bool {
        false
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const UPRIGHT: (i32, i32) = (608, 1344);

    fn seen(size: (i32, i32), landscape: bool) -> Screen {
        let geometry = Rectangle::from_size(size.into());
        screen(geometry, 2.0, (72, 158), 144_000, landscape)
    }

    #[test]
    fn x11_sees_the_screen_in_its_own_pixels() {
        let upright = seen(UPRIGHT, false);
        assert_eq!(upright.size, (1216, 2688));
        assert_eq!(upright.millimetres, (72, 158));
    }

    #[test]
    fn a_landscape_game_behind_home_sees_no_turn() {
        assert_eq!(seen(UPRIGHT, true), seen((1344, 608), true));
        assert_eq!(seen(UPRIGHT, true).size, (2688, 1216));
        assert_eq!(seen(UPRIGHT, true).millimetres, (158, 72));
    }

    #[test]
    fn an_upright_app_before_a_game_has_its_whole_screen() {
        let lying = seen(UPRIGHT, true);
        let rest = below(&lying);
        assert_eq!(rest.location, (0, 1216));
        assert_eq!(rest.size, (1216, 1472));
        assert_eq!(rest.location.1 + rest.size.1, 2688);
    }

    #[test]
    fn xwayland_gets_only_its_own_outputs() {
        assert!(hidden_from_x11("wl_output", TypeId::of::<WlOutputData>()));
        assert!(!hidden_from_x11("wl_output", TypeId::of::<X11OutputGlobal>()));
        assert!(hidden_from_x11("zxdg_output_manager_v1", TypeId::of::<()>()));
        assert!(!hidden_from_x11("wl_seat", TypeId::of::<()>()));
    }
}
