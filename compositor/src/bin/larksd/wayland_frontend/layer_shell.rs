//! Generic wlr-layer-shell lifecycle and output placement.

use super::*;

/// Index of the output that receives a layer surface which names none: the
/// configured primary (the snapshot's `ticker`), else the first connected one.
fn default_output_index(ids: &[OutputId], primary: Option<OutputId>) -> Option<usize> {
    primary
        .and_then(|primary| ids.iter().position(|id| *id == primary))
        .or_else(|| (!ids.is_empty()).then_some(0))
}

#[cfg(test)]
mod default_output_tests {
    use super::*;

    const IDS: [OutputId; 3] = [OutputId(1), OutputId(2), OutputId(3)];

    #[test]
    fn unnamed_layer_surface_goes_to_the_primary_output() {
        assert_eq!(default_output_index(&IDS, Some(OutputId(2))), Some(1));
    }

    #[test]
    fn falls_back_to_first_without_a_connected_primary() {
        assert_eq!(default_output_index(&IDS, None), Some(0));
        assert_eq!(default_output_index(&IDS, Some(OutputId(9))), Some(0));
        assert_eq!(default_output_index(&[], Some(OutputId(2))), None);
    }
}

impl WaylandFrontend {
    pub(super) fn layer_surface_for_surface(
        &self,
        surface: &WlSurface,
    ) -> Option<DesktopLayerSurface> {
        let root = self.toplevel_candidate_surface(surface);
        self.outputs.iter().find_map(|entry| {
            layer_map_for_output(&entry.output)
                .layer_for_surface(&root, WindowSurfaceType::TOPLEVEL)
                .cloned()
        })
    }

    pub(super) fn layer_root_surface(&self, surface: &WlSurface) -> Option<(WlSurface, OutputId)> {
        let root = self.toplevel_candidate_surface(surface);
        self.outputs.iter().find_map(|entry| {
            let map = layer_map_for_output(&entry.output);
            map.layer_for_surface(
                &root,
                WindowSurfaceType::TOPLEVEL | WindowSurfaceType::SUBSURFACE,
            )
            .map(|layer| (layer.wl_surface().clone(), entry.id))
        })
    }

    pub(super) fn layer_keyboard_focus_for_surface(
        &self,
        surface: &WlSurface,
    ) -> Option<KeyboardFocusTarget> {
        let layer = self.layer_surface_for_surface(surface)?;
        layer
            .can_receive_keyboard_focus()
            .then(|| KeyboardFocusTarget::Wayland(layer.wl_surface().clone()))
    }

    /// Returns the topmost mapped top/overlay layer which requested exclusive
    /// keyboard focus. Layer-shell requires this focus to remain authoritative
    /// even when the pointer is over another client.
    pub(super) fn exclusive_layer_keyboard_focus(&self) -> Option<KeyboardFocusTarget> {
        for kind in [WlrLayer::Overlay, WlrLayer::Top] {
            for output in &self.outputs {
                let map = layer_map_for_output(&output.output);
                if let Some(layer) = map.layers_on(kind).rev().find(|layer| {
                    layer.cached_state().keyboard_interactivity == KeyboardInteractivity::Exclusive
                }) {
                    return Some(KeyboardFocusTarget::Wayland(layer.wl_surface().clone()));
                }
            }
        }
        None
    }

    /// The prompt on the phone that was given the keyboard, while it is up.
    #[cfg(feature = "flutter")]
    pub(super) fn phone_prompt_focus(&self) -> Option<KeyboardFocusTarget> {
        let prompt = self.focused_prompt.as_ref()?;
        self.outputs.iter().find_map(|output| {
            layer_map_for_output(&output.output)
                .layers()
                .find(|layer| layer.wl_surface().id() == *prompt)
                .map(|layer| KeyboardFocusTarget::Wayland(layer.wl_surface().clone()))
        })
    }

    /// Whether `surface` is a prompt on the phone's screen that has just come
    /// up: Larks's own overlay, drawn, asking for the keyboard, and not
    /// given it yet.
    #[cfg(feature = "flutter")]
    fn is_new_phone_prompt(&self, surface: &WlSurface) -> bool {
        if !self.mobile_shell || self.focused_prompt.as_ref() == Some(&surface.id()) {
            return false;
        }
        let Some((root, output_id)) = self.layer_root_surface(surface) else {
            return false;
        };
        if root != *surface
            || self
                .outputs
                .iter()
                .find(|entry| entry.id == output_id)
                .is_none_or(|output| {
                    let map = layer_map_for_output(&output.output);
                    map.layer_for_surface(surface, WindowSurfaceType::TOPLEVEL)
                        .is_none_or(|layer| {
                            layer.layer() != WlrLayer::Overlay
                                || !layer.namespace().starts_with("dev.larks.")
                                || layer.cached_state().keyboard_interactivity
                                    != KeyboardInteractivity::Exclusive
                                || layer.bbox().is_empty()
                        })
                })
        {
            return false;
        }
        self.phone_beside_desk()
            .is_none_or(|phone| phone == output_id)
    }

    pub(super) fn commit_layer_surface(&mut self, surface: &WlSurface) -> bool {
        let Some((root, output_id)) = self.layer_root_surface(surface) else {
            return false;
        };
        if root != *surface {
            return false;
        }
        let Some(output) = self.outputs.iter().find(|entry| entry.id == output_id) else {
            return false;
        };
        let initial_configure_sent = with_states(&root, |states| {
            states
                .data_map
                .get::<LayerSurfaceData>()
                .is_some_and(|data| {
                    data.lock()
                        .unwrap_or_else(|poisoned| poisoned.into_inner())
                        .initial_configure_sent
                })
        });
        let mut map = layer_map_for_output(&output.output);
        let changed = map.arrange();
        if !initial_configure_sent
            && let Some(layer) = map.layer_for_surface(&root, WindowSurfaceType::TOPLEVEL)
        {
            layer.layer_surface().send_configure();
        }
        changed
    }

    fn set_layer_surface_scale(&self, surface: &WlSurface, output: &Output) {
        let preferred_scale =
            Self::client_preferred_scale(surface, output.current_scale().fractional_scale());
        with_states(surface, |states| {
            with_fractional_scale(states, |fractional_scale| {
                fractional_scale.set_preferred_scale(preferred_scale);
            });
        });
    }
}

impl WlrLayerShellHandler for RuntimeState {
    fn shell_state(&mut self) -> &mut WlrLayerShellState {
        &mut self.frontend_mut().layer_shell_state
    }

    fn new_layer_surface(
        &mut self,
        surface: WlrLayerSurface,
        requested_output: Option<wl_output::WlOutput>,
        _layer: WlrLayer,
        namespace: String,
    ) {
        let frontend = self.frontend_mut();
        let output = requested_output
            .as_ref()
            .and_then(Output::from_resource)
            .and_then(|requested| {
                frontend
                    .outputs
                    .iter()
                    .find(|entry| entry.output == requested)
                    .map(|entry| entry.output.clone())
            })
            .or_else(|| {
                let ids = frontend
                    .outputs
                    .iter()
                    .map(|entry| entry.id)
                    .collect::<Vec<_>>();
                default_output_index(&ids, frontend.ticker_output)
                    .map(|index| frontend.outputs[index].output.clone())
            });
        let Some(output) = output else {
            surface.send_close();
            return;
        };

        frontend.set_layer_surface_scale(surface.wl_surface(), &output);
        let layer = DesktopLayerSurface::new(surface, namespace);
        if let Err(error) = layer_map_for_output(&output).map_layer(&layer) {
            warn!(%error, "could not map layer-shell surface");
            layer.layer_surface().send_close();
            return;
        }
        self.scene_sync.mark_dirty();
    }

    fn new_popup(&mut self, parent: WlrLayerSurface, popup: PopupSurface) {
        let frontend = self.frontend_mut();
        let popup_surface = popup.wl_surface().clone();
        // XdgShellHandler::new_popup already tracks every XDG popup. At that
        // point a layer-shell popup is still parentless, so PopupManager keeps
        // it in its pending list until the first surface commit. Tracking it
        // again here, after get_popup assigns the layer parent, inserts it into
        // the popup tree immediately; the first commit then inserts the pending
        // entry a second time and publishes the same surface twice.
        if let Some((_, output_id)) = frontend.layer_root_surface(parent.wl_surface())
            && let Some(output) = frontend.outputs.iter().find(|entry| entry.id == output_id)
        {
            frontend.set_layer_surface_scale(&popup_surface, &output.output);
        }
        self.scene_sync.mark_dirty();
    }

    fn layer_destroyed(&mut self, surface: WlrLayerSurface) {
        super::input::cancel_touch_for_surface(self, surface.wl_surface());
        let frontend = self.frontend_mut();
        for output in &frontend.outputs {
            let mut map = layer_map_for_output(&output.output);
            let Some(layer) = map
                .layers()
                .find(|layer| layer.layer_surface() == &surface)
                .cloned()
            else {
                continue;
            };
            map.unmap_layer(&layer);
            break;
        }
        #[cfg(feature = "flutter")]
        frontend
            .pending_layer_frame_callback_roots
            .remove(&surface.wl_surface().id());
        #[cfg(feature = "flutter")]
        let waiting = if frontend.focused_prompt.as_ref() == Some(&surface.wl_surface().id()) {
            frontend.focused_prompt = None;
            frontend.focus_after_prompt.take()
        } else {
            None
        };
        frontend.remove_surface_state(surface.wl_surface(), false);
        self.scene_sync.mark_dirty();
        #[cfg(feature = "flutter")]
        if let Some(focus) = waiting.filter(smithay::utils::IsAlive::alive)
            && !self.secure_session_locked()
            && let Some(keyboard) = self.frontend().seat.get_keyboard()
        {
            super::focus::request_keyboard_focus(
                self,
                &keyboard,
                Some(focus),
                smithay::utils::SERIAL_COUNTER.next_serial(),
            );
        }
    }
}

/// Gives a prompt the keyboard as soon as it shows on the phone, with the
/// on-screen one, as Android's dialogs that ask for text have it. While the
/// shell holds the keyboard the prompt waits for a later commit.
#[cfg(feature = "flutter")]
pub(super) fn focus_new_prompt(state: &mut RuntimeState, surface: &WlSurface) {
    if state.secure_session_locked() || !state.frontend().is_new_phone_prompt(surface) {
        return;
    }
    let frontend = state.frontend_mut();
    if frontend.text_input.shell_captures_keyboard() {
        return;
    }
    let Some(keyboard) = frontend.seat.get_keyboard() else {
        return;
    };
    frontend.focused_prompt = Some(surface.id());
    frontend.focus_after_prompt = None;
    frontend.text_input.allow_panel_on_focus();
    super::focus::request_keyboard_focus(
        state,
        &keyboard,
        Some(KeyboardFocusTarget::Wayland(surface.clone())),
        smithay::utils::SERIAL_COUNTER.next_serial(),
    );
}
