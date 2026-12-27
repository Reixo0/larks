//! Workers the Flutter session starts and feeds into the event loop.

use super::*;

pub(super) fn start_notification_server(
    event_loop: &mut EventLoop<'_, RuntimeState>,
) -> Result<Option<NotificationServer>, Box<dyn Error>> {
    let notification_events = Arc::new(Mutex::new(VecDeque::with_capacity(
        NOTIFICATION_EVENT_QUEUE_CAPACITY,
    )));
    let notification_publish_queue = Arc::clone(&notification_events);
    let (notification_sender, notification_source) = channel();
    match NotificationServer::start(move |event, _| {
        let should_wake = {
            let mut queue = notification_publish_queue
                .lock()
                .unwrap_or_else(std::sync::PoisonError::into_inner);
            let should_wake = queue.is_empty();
            if queue.len() == NOTIFICATION_EVENT_QUEUE_CAPACITY {
                queue.pop_front();
            }
            queue.push_back(event);
            should_wake
        };
        if should_wake {
            // One calloop message wakes the compositor for the complete
            // coalesced batch; the notification worker never busy-waits.
            let _ = notification_sender.send(());
        }
    }) {
        Ok(server) => {
            let notification_dispatch_queue = Arc::clone(&notification_events);
            event_loop.handle().insert_source(
                notification_source,
                move |event, _, state: &mut RuntimeState| {
                    if let ChannelEvent::Msg(()) = event {
                        let mut queue = notification_dispatch_queue
                            .lock()
                            .unwrap_or_else(std::sync::PoisonError::into_inner);
                        state.note_call_notifications(queue.iter());
                        let (quiet, ringer, vibrate) = state.wayland.as_ref().map_or(
                            (false, crate::notification_sound::RingerMode::Normal, true),
                            |frontend| {
                                (
                                    frontend.settings.do_not_disturb(),
                                    frontend.settings.ringer_mode(),
                                    frontend.settings.notification_vibrate(),
                                )
                            },
                        );
                        let in_call = !state.ongoing_calls.is_empty();
                        let picked = state
                            .wayland
                            .as_ref()
                            .and_then(|frontend| frontend.settings.notification_sound());
                        // Critical ones, such as an alarm, sound anyway.
                        let quiet = quiet
                            || state.wayland.as_ref().is_some_and(|frontend| {
                                !frontend.settings.alerts_with_screen_on()
                            }) && !crate::wayland_frontend::all_outputs_powered_off(state);
                        crate::notification_history::record(queue.iter());
                        crate::notification_apps::record(queue.iter());
                        crate::notification_sound::play(
                            queue.iter(),
                            quiet,
                            ringer,
                            vibrate,
                            in_call,
                            picked,
                        );
                        state.pending_notification_events.extend(queue.drain(..));
                    }
                },
            )?;
            Ok(Some(server))
        }
        Err(error) => {
            error!(%error, "Larks could not start its notification service");
            Ok(None)
        }
    }
}

pub(super) fn start_orientation_sensor(
    event_loop: &mut EventLoop<'_, RuntimeState>,
) -> Result<Option<orientation_sensor::OrientationSensor>, Box<dyn Error>> {
    match orientation_sensor::OrientationSensor::start() {
        Ok((sensor, source)) => {
            event_loop
                .handle()
                .insert_source(source, |event, _, state: &mut RuntimeState| {
                    if let ChannelEvent::Msg(orientation) = event {
                        orientation.update_pending(&mut state.pending_orientation);
                    }
                })?;
            Ok(Some(sensor))
        }
        Err(error) => {
            warn!(%error, "could not start the orientation sensor worker");
            Ok(None)
        }
    }
}

pub(super) fn start_screen_sensors(
    event_loop: &mut EventLoop<'_, RuntimeState>,
) -> Result<Option<screen_sensors::ScreenSensors>, Box<dyn Error>> {
    match screen_sensors::ScreenSensors::start() {
        Ok((sensors, source)) => {
            event_loop
                .handle()
                .insert_source(source, |event, _, state: &mut RuntimeState| match event {
                    ChannelEvent::Msg(screen_sensors::Reading::FaceDown(down)) => {
                        state.idle_policy.set_face_down(down, Instant::now());
                    }
                    ChannelEvent::Msg(screen_sensors::Reading::Covered { question, covered }) => {
                        if state.wake_question != Some(question) {
                            return;
                        }
                        state.wake_question = None;
                        if covered {
                            info!("wake key ignored: something covers the screen");
                        } else {
                            state.wake_key_confirmed = true;
                        }
                    }
                    ChannelEvent::Msg(screen_sensors::Reading::Shaken) => {
                        // One that was on its way as the screen went dark.
                        if !crate::wayland_frontend::all_outputs_powered_off(state) {
                            state.pending_gesture_action = crate::gesture_actions::shake_action();
                        }
                    }
                    ChannelEvent::Closed => {}
                })?;
            Ok(Some(sensors))
        }
        Err(error) => {
            warn!(%error, "could not start the screen's sensor worker");
            Ok(None)
        }
    }
}

pub(super) fn start_text_prediction(
    event_loop: &mut EventLoop<'_, RuntimeState>,
) -> Result<Option<text_prediction::TextPredictionService>, Box<dyn Error>> {
    match text_prediction::TextPredictionService::start() {
        Ok((service, source)) => {
            event_loop
                .handle()
                .insert_source(source, |event, _, state: &mut RuntimeState| {
                    if let ChannelEvent::Msg(prediction) = event {
                        state.pending_text_prediction = Some(prediction);
                    }
                })?;
            Ok(Some(service))
        }
        Err(error) => {
            warn!(%error, "could not start the keyboard word suggestions");
            Ok(None)
        }
    }
}
