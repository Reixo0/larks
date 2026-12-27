use super::*;

#[repr(C)]
struct PaThreadedMainloop {
    _private: [u8; 0],
}

#[repr(C)]
struct PaMainloopApi {
    _private: [u8; 0],
}

#[repr(C)]
struct PaContext {
    _private: [u8; 0],
}

#[repr(C)]
struct PaOperation {
    _private: [u8; 0],
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct PaSampleSpec {
    format: c_int,
    rate: u32,
    channels: u8,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct PaChannelMap {
    channels: u8,
    map: [c_int; 32],
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct PaCVolume {
    channels: u8,
    values: [u32; 32],
}

#[repr(C)]
struct PaServerInfo {
    user_name: *const c_char,
    host_name: *const c_char,
    server_version: *const c_char,
    server_name: *const c_char,
    sample_spec: PaSampleSpec,
    default_sink_name: *const c_char,
    default_source_name: *const c_char,
    cookie: u32,
    channel_map: PaChannelMap,
}

#[repr(C)]
struct PaSinkInfoPrefix {
    name: *const c_char,
    index: u32,
    description: *const c_char,
    sample_spec: PaSampleSpec,
    channel_map: PaChannelMap,
    owner_module: u32,
    volume: PaCVolume,
    mute: c_int,
    monitor_source: u32,
    monitor_source_name: *const c_char,
    latency: u64,
    driver: *const c_char,
    flags: c_int,
    proplist: *mut PaProplist,
    configured_latency: u64,
    base_volume: u32,
    state: c_int,
    n_volume_steps: u32,
    card: u32,
    n_ports: u32,
    ports: *mut *mut PaSinkPortInfo,
    active_port: *mut PaSinkPortInfo,
}

#[repr(C)]
struct PaSinkPortInfo {
    name: *const c_char,
    description: *const c_char,
    priority: u32,
    available: c_int,
}

#[repr(C)]
struct PaProplist {
    _private: [u8; 0],
}

#[repr(C)]
struct PaSinkInputInfoPrefix {
    index: u32,
    name: *const c_char,
    owner_module: u32,
    client: u32,
    sink: u32,
    sample_spec: PaSampleSpec,
    channel_map: PaChannelMap,
    volume: PaCVolume,
    buffer_usec: u64,
    sink_usec: u64,
    resample_method: *const c_char,
    driver: *const c_char,
    mute: c_int,
    proplist: *mut PaProplist,
}

type ContextStateCallback = Option<unsafe extern "C" fn(*mut PaContext, *mut c_void)>;
type ServerInfoCallback =
    Option<unsafe extern "C" fn(*mut PaContext, *const PaServerInfo, *mut c_void)>;
type SinkInfoCallback =
    Option<unsafe extern "C" fn(*mut PaContext, *const PaSinkInfoPrefix, c_int, *mut c_void)>;
type SinkInputInfoCallback =
    Option<unsafe extern "C" fn(*mut PaContext, *const PaSinkInputInfoPrefix, c_int, *mut c_void)>;
type SuccessCallback = Option<unsafe extern "C" fn(*mut PaContext, c_int, *mut c_void)>;
type SubscriptionCallback = Option<unsafe extern "C" fn(*mut PaContext, u32, u32, *mut c_void)>;

struct PulseApi {
    _library: Library,
    mainloop_new: unsafe extern "C" fn() -> *mut PaThreadedMainloop,
    mainloop_free: unsafe extern "C" fn(*mut PaThreadedMainloop),
    mainloop_start: unsafe extern "C" fn(*mut PaThreadedMainloop) -> c_int,
    mainloop_stop: unsafe extern "C" fn(*mut PaThreadedMainloop),
    mainloop_lock: unsafe extern "C" fn(*mut PaThreadedMainloop),
    mainloop_unlock: unsafe extern "C" fn(*mut PaThreadedMainloop),
    mainloop_wait: unsafe extern "C" fn(*mut PaThreadedMainloop),
    mainloop_signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
    mainloop_get_api: unsafe extern "C" fn(*mut PaThreadedMainloop) -> *mut PaMainloopApi,
    context_new: unsafe extern "C" fn(*mut PaMainloopApi, *const c_char) -> *mut PaContext,
    context_unref: unsafe extern "C" fn(*mut PaContext),
    context_connect:
        unsafe extern "C" fn(*mut PaContext, *const c_char, u32, *const c_void) -> c_int,
    context_disconnect: unsafe extern "C" fn(*mut PaContext),
    context_get_state: unsafe extern "C" fn(*const PaContext) -> c_int,
    context_set_state_callback:
        unsafe extern "C" fn(*mut PaContext, ContextStateCallback, *mut c_void),
    context_set_subscribe_callback:
        unsafe extern "C" fn(*mut PaContext, SubscriptionCallback, *mut c_void),
    context_subscribe:
        unsafe extern "C" fn(*mut PaContext, u32, SuccessCallback, *mut c_void) -> *mut PaOperation,
    context_get_server_info:
        unsafe extern "C" fn(*mut PaContext, ServerInfoCallback, *mut c_void) -> *mut PaOperation,
    context_get_sink_info_by_name: unsafe extern "C" fn(
        *mut PaContext,
        *const c_char,
        SinkInfoCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_get_sink_info_list:
        unsafe extern "C" fn(*mut PaContext, SinkInfoCallback, *mut c_void) -> *mut PaOperation,
    context_set_default_sink: unsafe extern "C" fn(
        *mut PaContext,
        *const c_char,
        SuccessCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_set_sink_volume_by_name: unsafe extern "C" fn(
        *mut PaContext,
        *const c_char,
        *const PaCVolume,
        SuccessCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_set_sink_mute_by_name: unsafe extern "C" fn(
        *mut PaContext,
        *const c_char,
        c_int,
        SuccessCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_get_sink_input_info_list: unsafe extern "C" fn(
        *mut PaContext,
        SinkInputInfoCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_get_sink_input_info: unsafe extern "C" fn(
        *mut PaContext,
        u32,
        SinkInputInfoCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_set_sink_input_volume: unsafe extern "C" fn(
        *mut PaContext,
        u32,
        *const PaCVolume,
        SuccessCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_set_sink_input_mute: unsafe extern "C" fn(
        *mut PaContext,
        u32,
        c_int,
        SuccessCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    context_move_sink_input_by_name: unsafe extern "C" fn(
        *mut PaContext,
        u32,
        *const c_char,
        SuccessCallback,
        *mut c_void,
    ) -> *mut PaOperation,
    operation_unref: unsafe extern "C" fn(*mut PaOperation),
    cvolume_avg: unsafe extern "C" fn(*const PaCVolume) -> u32,
    cvolume_set: unsafe extern "C" fn(*mut PaCVolume, u32, u32) -> *mut PaCVolume,
    proplist_gets: unsafe extern "C" fn(*const PaProplist, *const c_char) -> *const c_char,
}

impl PulseApi {
    fn load() -> Result<Self, String> {
        // SAFETY: the library name is fixed and every copied symbol remains
        // valid because the Library is retained by PulseApi for its lifetime.
        unsafe {
            let library = Library::new("libpulse.so.0")
                .map_err(|error| format!("could not load libpulse.so.0: {error}"))?;
            macro_rules! symbol {
                ($name:literal) => {
                    *library
                        .get(concat!($name, "\0").as_bytes())
                        .map_err(|error| format!("missing libpulse symbol {}: {error}", $name))?
                };
            }
            Ok(Self {
                mainloop_new: symbol!("pa_threaded_mainloop_new"),
                mainloop_free: symbol!("pa_threaded_mainloop_free"),
                mainloop_start: symbol!("pa_threaded_mainloop_start"),
                mainloop_stop: symbol!("pa_threaded_mainloop_stop"),
                mainloop_lock: symbol!("pa_threaded_mainloop_lock"),
                mainloop_unlock: symbol!("pa_threaded_mainloop_unlock"),
                mainloop_wait: symbol!("pa_threaded_mainloop_wait"),
                mainloop_signal: symbol!("pa_threaded_mainloop_signal"),
                mainloop_get_api: symbol!("pa_threaded_mainloop_get_api"),
                context_new: symbol!("pa_context_new"),
                context_unref: symbol!("pa_context_unref"),
                context_connect: symbol!("pa_context_connect"),
                context_disconnect: symbol!("pa_context_disconnect"),
                context_get_state: symbol!("pa_context_get_state"),
                context_set_state_callback: symbol!("pa_context_set_state_callback"),
                context_set_subscribe_callback: symbol!("pa_context_set_subscribe_callback"),
                context_subscribe: symbol!("pa_context_subscribe"),
                context_get_server_info: symbol!("pa_context_get_server_info"),
                context_get_sink_info_by_name: symbol!("pa_context_get_sink_info_by_name"),
                context_get_sink_info_list: symbol!("pa_context_get_sink_info_list"),
                context_set_default_sink: symbol!("pa_context_set_default_sink"),
                context_set_sink_volume_by_name: symbol!("pa_context_set_sink_volume_by_name"),
                context_set_sink_mute_by_name: symbol!("pa_context_set_sink_mute_by_name"),
                context_get_sink_input_info_list: symbol!("pa_context_get_sink_input_info_list"),
                context_get_sink_input_info: symbol!("pa_context_get_sink_input_info"),
                context_set_sink_input_volume: symbol!("pa_context_set_sink_input_volume"),
                context_set_sink_input_mute: symbol!("pa_context_set_sink_input_mute"),
                context_move_sink_input_by_name: symbol!("pa_context_move_sink_input_by_name"),
                operation_unref: symbol!("pa_operation_unref"),
                cvolume_avg: symbol!("pa_cvolume_avg"),
                cvolume_set: symbol!("pa_cvolume_set"),
                proplist_gets: symbol!("pa_proplist_gets"),
                _library: library,
            })
        }
    }
}

struct PulseSignal {
    mainloop: *mut PaThreadedMainloop,
    signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
}

struct PulseSubscription {
    commands: SyncSender<AudioCommand>,
}

const PA_SUBSCRIPTION_MASK_SINK: u32 = 1 << 0;
const PA_SUBSCRIPTION_MASK_SINK_INPUT: u32 = 1 << 2;
const PA_SUBSCRIPTION_MASK_SERVER: u32 = 1 << 7;
const PA_SUBSCRIPTION_EVENT_FACILITY_MASK: u32 = 0x0f;
const PA_SUBSCRIPTION_EVENT_TYPE_MASK: u32 = 0x30;
const PA_SUBSCRIPTION_EVENT_CHANGE: u32 = 0x10;
const PA_SUBSCRIPTION_EVENT_SINK: u32 = 0;
const PA_SUBSCRIPTION_EVENT_SINK_INPUT: u32 = 2;
const PA_SUBSCRIPTION_EVENT_SERVER: u32 = 7;
const PA_PORT_AVAILABLE_NO: c_int = 1;
const PA_SINK_RUNNING: c_int = 0;

/// The session manager's per-role sinks, and the streams that carry each one
/// on to the real output; see `AudioRole`.
const ROLE_SINK_PREFIX: &str = "input.loopback.sink.role.";
const ROLE_STREAM_PREFIX: &str = "output.loopback.sink.role.";

unsafe extern "C" fn on_subscription_event(
    _context: *mut PaContext,
    event_type: u32,
    _index: u32,
    userdata: *mut c_void,
) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: PulseConnection retains the subscription allocation until the
    // callback is unregistered and the threaded mainloop has stopped.
    let subscription = unsafe { &*userdata.cast::<PulseSubscription>() };
    match event_type & PA_SUBSCRIPTION_EVENT_FACILITY_MASK {
        PA_SUBSCRIPTION_EVENT_SINK => {
            let _ = subscription.commands.try_send(AudioCommand::ReadLevel);
            let _ = subscription.commands.try_send(AudioCommand::RequestRoles);
            if event_type & PA_SUBSCRIPTION_EVENT_TYPE_MASK != PA_SUBSCRIPTION_EVENT_CHANGE {
                let _ = subscription.commands.try_send(AudioCommand::RequestDevices);
            }
        }
        PA_SUBSCRIPTION_EVENT_SERVER => {
            let _ = subscription.commands.try_send(AudioCommand::ReadLevel);
            let _ = subscription.commands.try_send(AudioCommand::RequestDevices);
        }
        PA_SUBSCRIPTION_EVENT_SINK_INPUT => {
            let _ = subscription.commands.try_send(AudioCommand::RequestStreams);
        }
        _ => {}
    }
}

unsafe extern "C" fn on_context_state(_context: *mut PaContext, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: PulseConnection pins this allocation until after the context is
    // disconnected and its threaded mainloop has stopped.
    let signal = unsafe { &*userdata.cast::<PulseSignal>() };
    // SAFETY: the callback is invoked by the live mainloop owning this handle.
    unsafe { (signal.signal)(signal.mainloop, 0) };
}

struct PulseConnection {
    mainloop: *mut PaThreadedMainloop,
    context: *mut PaContext,
    signal: Box<PulseSignal>,
    subscription: Box<PulseSubscription>,
    started: bool,
}

impl PulseConnection {
    fn connect(
        api: &PulseApi,
        subscription_commands: SyncSender<AudioCommand>,
    ) -> Result<Self, &'static str> {
        // SAFETY: all handles are created and destroyed through the matching
        // libpulse API and remain confined to the audio worker.
        unsafe {
            let mainloop = (api.mainloop_new)();
            if mainloop.is_null() {
                return Err("could not allocate PulseAudio mainloop");
            }
            let application = c"Larks Rust";
            let context = (api.context_new)((api.mainloop_get_api)(mainloop), application.as_ptr());
            if context.is_null() {
                (api.mainloop_free)(mainloop);
                return Err("could not allocate PulseAudio context");
            }
            let mut connection = Self {
                mainloop,
                context,
                signal: Box::new(PulseSignal {
                    mainloop,
                    signal: api.mainloop_signal,
                }),
                subscription: Box::new(PulseSubscription {
                    commands: subscription_commands,
                }),
                started: false,
            };
            (api.context_set_state_callback)(
                context,
                Some(on_context_state),
                (&mut *connection.signal as *mut PulseSignal).cast(),
            );
            (api.context_set_subscribe_callback)(
                context,
                Some(on_subscription_event),
                (&mut *connection.subscription as *mut PulseSubscription).cast(),
            );
            if (api.context_connect)(context, ptr::null(), 0, ptr::null()) < 0
                || (api.mainloop_start)(mainloop) < 0
            {
                connection.close(api);
                return Err("could not start PulseAudio connection");
            }
            connection.started = true;
            (api.mainloop_lock)(mainloop);
            while context_state_is_good((api.context_get_state)(context))
                && (api.context_get_state)(context) != PA_CONTEXT_READY
            {
                (api.mainloop_wait)(mainloop);
            }
            let ready = (api.context_get_state)(context) == PA_CONTEXT_READY;
            (api.mainloop_unlock)(mainloop);
            if !ready {
                connection.close(api);
                return Err("PulseAudio context did not become ready");
            }

            (api.mainloop_lock)(mainloop);
            let query = SuccessQuery {
                mainloop,
                signal: api.mainloop_signal,
                state: Mutex::new(SuccessQueryState {
                    done: false,
                    success: false,
                }),
            };
            let operation = (api.context_subscribe)(
                context,
                PA_SUBSCRIPTION_MASK_SINK
                    | PA_SUBSCRIPTION_MASK_SINK_INPUT
                    | PA_SUBSCRIPTION_MASK_SERVER,
                Some(on_success),
                (&query as *const SuccessQuery).cast_mut().cast(),
            );
            let subscribed = wait_for_success(api, &connection, operation, &query);
            (api.mainloop_unlock)(mainloop);
            if !subscribed {
                connection.close(api);
                return Err("could not subscribe to PulseAudio state changes");
            }
            info!("Larks Rust audio connected through native libpulse");
            Ok(connection)
        }
    }

    fn close(&mut self, api: &PulseApi) {
        // SAFETY: close is called at most once for handles owned by this value.
        unsafe {
            if !self.context.is_null() {
                if self.started {
                    (api.mainloop_lock)(self.mainloop);
                    (api.context_set_subscribe_callback)(self.context, None, ptr::null_mut());
                    (api.context_disconnect)(self.context);
                    (api.mainloop_unlock)(self.mainloop);
                }
                if self.started {
                    (api.mainloop_stop)(self.mainloop);
                }
                self.started = false;
                (api.context_unref)(self.context);
                self.context = ptr::null_mut();
            }
            if !self.mainloop.is_null() {
                (api.mainloop_free)(self.mainloop);
                self.mainloop = ptr::null_mut();
            }
        }
    }
}

const PA_CONTEXT_READY: c_int = 4;

fn context_state_is_good(state: c_int) -> bool {
    (0..=PA_CONTEXT_READY).contains(&state)
}

struct ServerQuery {
    mainloop: *mut PaThreadedMainloop,
    signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
    state: Mutex<ServerQueryState>,
}

struct ServerQueryState {
    done: bool,
    sink: Option<CString>,
}

fn lock_unpoisoned<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    match mutex.lock() {
        Ok(guard) => guard,
        Err(poisoned) => poisoned.into_inner(),
    }
}

unsafe extern "C" fn on_server_info(
    _context: *mut PaContext,
    info: *const PaServerInfo,
    userdata: *mut c_void,
) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: query lives on the waiting worker stack until this callback has
    // completed and the operation is unreferenced.
    let query = unsafe { &*userdata.cast::<ServerQuery>() };
    let mut state = lock_unpoisoned(&query.state);
    if !info.is_null() {
        // SAFETY: libpulse owns a valid info record for this callback.
        let sink = unsafe { (*info).default_sink_name };
        if !sink.is_null() {
            // SAFETY: PulseAudio strings are NUL-terminated for callback life.
            state.sink = Some(unsafe { CStr::from_ptr(sink) }.to_owned());
        }
    }
    state.done = true;
    drop(state);
    // SAFETY: this is the live mainloop associated with the query.
    unsafe { (query.signal)(query.mainloop, 0) };
}

struct SinkQuery {
    mainloop: *mut PaThreadedMainloop,
    signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
    state: Mutex<SinkQueryState>,
}

struct SinkQueryState {
    done: bool,
    sink: Option<PulseSinkState>,
}

struct PulseSinkState {
    index: u32,
    volume: PaCVolume,
    channels: u8,
    muted: bool,
    available: bool,
}

struct SinkListQuery {
    mainloop: *mut PaThreadedMainloop,
    signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
    cvolume_avg: unsafe extern "C" fn(*const PaCVolume) -> u32,
    default_sink: CString,
    state: Mutex<SinkListQueryState>,
}

struct SinkListQueryState {
    done: bool,
    success: bool,
    devices: Vec<AudioDeviceState>,
    roles: Vec<RoleSinkState>,
}

struct RoleSinkState {
    role: AudioRole,
    level: f64,
    muted: bool,
    running: bool,
}

/// The real outputs and the role sinks in front of them.
struct SinkList {
    devices: Vec<AudioDeviceState>,
    roles: Vec<RoleSinkState>,
}

fn role_of_sink(name: &CStr) -> Option<AudioRole> {
    let suffix = name.to_str().ok()?.strip_prefix(ROLE_SINK_PREFIX)?;
    AudioRole::ALL
        .into_iter()
        .find(|role| role.sink_suffix() == suffix)
}

fn role_sink_name(role: AudioRole) -> CString {
    CString::new(format!("{ROLE_SINK_PREFIX}{}", role.sink_suffix()))
        .expect("role sink names have no NUL")
}

fn pulse_description(value: *const c_char) -> Option<String> {
    if value.is_null() {
        return None;
    }
    // SAFETY: callers pass strings owned by PulseAudio for callback life.
    let value = unsafe { CStr::from_ptr(value) }.to_string_lossy();
    let value = value.trim();
    (!value.is_empty()).then(|| value.to_owned())
}

fn sink_description(info: &PaSinkInfoPrefix, fallback: &CStr) -> String {
    let port_description = if info.active_port.is_null() {
        None
    } else {
        // SAFETY: active_port belongs to this sink-info callback record.
        pulse_description(unsafe { (*info.active_port).description })
    };
    port_description
        .or_else(|| pulse_description(info.description))
        .unwrap_or_else(|| fallback.to_string_lossy().into_owned())
}

fn sink_is_available(info: &PaSinkInfoPrefix) -> bool {
    info.active_port.is_null() || {
        // UNKNOWN is deliberately selectable: many built-in outputs do not
        // implement jack detection. Only an explicit NO means disconnected.
        unsafe { (*info.active_port).available != PA_PORT_AVAILABLE_NO }
    }
}

unsafe extern "C" fn on_sink_list(
    _context: *mut PaContext,
    info: *const PaSinkInfoPrefix,
    end_of_list: c_int,
    userdata: *mut c_void,
) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: query remains live until the list operation completes.
    let query = unsafe { &*userdata.cast::<SinkListQuery>() };
    let mut state = lock_unpoisoned(&query.state);
    if end_of_list < 0 {
        state.done = true;
    } else if end_of_list > 0 {
        state.done = true;
        state.success = true;
    } else if !info.is_null() {
        // SAFETY: libpulse supplies this record and its strings for callback life.
        let info = unsafe { &*info };
        if !info.name.is_null() {
            // SAFETY: PulseAudio callback strings are NUL-terminated.
            let name = unsafe { CStr::from_ptr(info.name) };
            if let Some(role) = role_of_sink(name) {
                // SAFETY: volume is a complete pa_cvolume copied from libpulse.
                let average = unsafe { (query.cvolume_avg)(&info.volume) };
                state.roles.push(RoleSinkState {
                    role,
                    level: (f64::from(average) / 65_536.0).clamp(0.0, 1.0),
                    muted: info.mute != 0,
                    running: info.state == PA_SINK_RUNNING,
                });
            } else if state.devices.len() < MAX_AUDIO_DEVICES {
                let description = sink_description(info, name);
                state.devices.push(AudioDeviceState {
                    name: truncate_utf8(
                        name.to_string_lossy().into_owned(),
                        MAX_AUDIO_DEVICE_NAME_BYTES,
                    ),
                    description: truncate_utf8(description, MAX_AUDIO_DEVICE_DESCRIPTION_BYTES),
                    active: name == query.default_sink.as_c_str(),
                    available: sink_is_available(info),
                });
            }
        }
    }
    let done = state.done;
    drop(state);
    if done {
        // SAFETY: this is the live mainloop associated with the query.
        unsafe { (query.signal)(query.mainloop, 0) };
    }
}

unsafe extern "C" fn on_sink_info(
    _context: *mut PaContext,
    info: *const PaSinkInfoPrefix,
    end_of_list: c_int,
    userdata: *mut c_void,
) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: query remains live until the operation completes.
    let query = unsafe { &*userdata.cast::<SinkQuery>() };
    let mut state = lock_unpoisoned(&query.state);
    if end_of_list != 0 {
        state.done = true;
    } else if !info.is_null() {
        // SAFETY: libpulse supplies a valid ABI-stable prefix for the callback.
        let info = unsafe { &*info };
        let channels = if info.channel_map.channels > 0 {
            info.channel_map.channels
        } else {
            info.volume.channels
        };
        if channels > 0 {
            state.sink = Some(PulseSinkState {
                index: info.index,
                volume: info.volume,
                channels,
                muted: info.mute != 0,
                available: sink_is_available(info),
            });
        }
    }
    let done = state.done;
    drop(state);
    if done {
        // SAFETY: this is the live mainloop associated with the query.
        unsafe { (query.signal)(query.mainloop, 0) };
    }
}

struct SinkInputQuery {
    mainloop: *mut PaThreadedMainloop,
    signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
    state: Mutex<SinkInputQueryState>,
}

struct SinkInputQueryState {
    done: bool,
    input: Option<PulseSinkInputState>,
}

struct PulseSinkInputState {
    channels: u8,
    muted: bool,
}

unsafe extern "C" fn on_sink_input_info(
    _context: *mut PaContext,
    info: *const PaSinkInputInfoPrefix,
    end_of_list: c_int,
    userdata: *mut c_void,
) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: query remains live until the introspection operation completes.
    let query = unsafe { &*userdata.cast::<SinkInputQuery>() };
    let mut state = lock_unpoisoned(&query.state);
    if end_of_list != 0 {
        state.done = true;
    } else if !info.is_null() {
        // SAFETY: libpulse supplies the stable sink-input prefix for callback life.
        let info = unsafe { &*info };
        let channels = if info.channel_map.channels > 0 {
            info.channel_map.channels
        } else {
            info.volume.channels
        };
        if channels > 0 {
            state.input = Some(PulseSinkInputState {
                channels,
                muted: info.mute != 0,
            });
        }
    }
    let done = state.done;
    drop(state);
    if done {
        // SAFETY: this is the live mainloop associated with the query.
        unsafe { (query.signal)(query.mainloop, 0) };
    }
}

struct SinkInputListQuery {
    mainloop: *mut PaThreadedMainloop,
    signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
    proplist_gets: unsafe extern "C" fn(*const PaProplist, *const c_char) -> *const c_char,
    cvolume_avg: unsafe extern "C" fn(*const PaCVolume) -> u32,
    state: Mutex<SinkInputListQueryState>,
}

struct SinkInputListQueryState {
    done: bool,
    success: bool,
    streams: Vec<AudioStreamState>,
    /// The output the media role sink's stream plays on.
    media_output: Option<u32>,
    /// The PipeWire nodes of every role's stream to the output.
    role_nodes: Vec<u32>,
}

unsafe extern "C" fn on_sink_input_list(
    _context: *mut PaContext,
    info: *const PaSinkInputInfoPrefix,
    end_of_list: c_int,
    userdata: *mut c_void,
) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: query remains live until the list operation completes.
    let query = unsafe { &*userdata.cast::<SinkInputListQuery>() };
    let mut state = lock_unpoisoned(&query.state);
    if end_of_list < 0 {
        state.done = true;
    } else if end_of_list > 0 {
        state.done = true;
        state.success = true;
    } else if !info.is_null() && state.streams.len() < MAX_AUDIO_STREAMS {
        // SAFETY: libpulse supplies the stable sink-input prefix for callback life.
        let info = unsafe { &*info };
        // SAFETY: the proplist belongs to this callback record.
        if unsafe { is_media_role_stream(query.proplist_gets, info) } {
            state.media_output = Some(info.sink);
        }
        // A role sink carrying its sound on to the output is not an app.
        // SAFETY: the proplist belongs to this callback record.
        if unsafe { is_role_stream(query.proplist_gets, info) } {
            // SAFETY: as above.
            let node =
                unsafe { pulse_proplist_str(query.proplist_gets, info.proplist, c"object.id") };
            state.role_nodes.extend(node.and_then(|node| node.parse::<u32>().ok()));
        } else {
            // SAFETY: volume is a complete pa_cvolume copied from libpulse.
            let average = unsafe { (query.cvolume_avg)(&info.volume) };
            state.streams.push(AudioStreamState {
                id: info.index,
                // SAFETY: every inspected string is owned by libpulse for callback life.
                name: unsafe { pulse_stream_name(query.proplist_gets, info) },
                level_percent: ((f64::from(average) / 65_536.0).clamp(0.0, 1.0) * 100.0).round()
                    as u8,
                muted: info.mute != 0,
                // SAFETY: proplist is valid for the active callback.
                pid: unsafe { pulse_stream_pid(query.proplist_gets, info) },
            });
        }
    }
    let done = state.done;
    drop(state);
    if done {
        // SAFETY: this is the live mainloop associated with the query.
        unsafe { (query.signal)(query.mainloop, 0) };
    }
}

unsafe fn is_media_role_stream(
    proplist_gets: unsafe extern "C" fn(*const PaProplist, *const c_char) -> *const c_char,
    info: &PaSinkInputInfoPrefix,
) -> bool {
    if info.proplist.is_null() {
        return false;
    }
    // SAFETY: proplist and the key are valid for the active callback.
    let value = unsafe { proplist_gets(info.proplist, c"node.name".as_ptr()) };
    // SAFETY: a non-null value is a callback-lifetime NUL-terminated string.
    !value.is_null()
        && unsafe { CStr::from_ptr(value) }.to_bytes()
            == format!("{ROLE_STREAM_PREFIX}{}", AudioRole::Media.sink_suffix()).as_bytes()
}

unsafe fn is_role_stream(
    proplist_gets: unsafe extern "C" fn(*const PaProplist, *const c_char) -> *const c_char,
    info: &PaSinkInputInfoPrefix,
) -> bool {
    if info.proplist.is_null() {
        return false;
    }
    // SAFETY: proplist and the key are valid for the active callback.
    let value = unsafe { proplist_gets(info.proplist, c"node.name".as_ptr()) };
    // SAFETY: a non-null value is a callback-lifetime NUL-terminated string.
    !value.is_null()
        && unsafe { CStr::from_ptr(value) }
            .to_bytes()
            .starts_with(ROLE_STREAM_PREFIX.as_bytes())
}

unsafe fn pulse_proplist_str(
    proplist_gets: unsafe extern "C" fn(*const PaProplist, *const c_char) -> *const c_char,
    proplist: *const PaProplist,
    property: &CStr,
) -> Option<String> {
    if proplist.is_null() {
        return None;
    }
    // SAFETY: proplist and property are valid for the active callback.
    let value = unsafe { proplist_gets(proplist, property.as_ptr()) };
    if value.is_null() {
        return None;
    }
    // SAFETY: non-null value is a callback-lifetime NUL-terminated string.
    let text = unsafe { CStr::from_ptr(value) }.to_string_lossy().into_owned();
    if text.trim().is_empty() {
        None
    } else {
        Some(text)
    }
}

unsafe fn pulse_stream_pid(
    proplist_gets: unsafe extern "C" fn(*const PaProplist, *const c_char) -> *const c_char,
    info: &PaSinkInputInfoPrefix,
) -> Option<u32> {
    unsafe { pulse_proplist_str(proplist_gets, info.proplist, c"application.process.id") }
        .and_then(|value| value.trim().parse::<u32>().ok())
}

unsafe fn pulse_stream_name(
    proplist_gets: unsafe extern "C" fn(*const PaProplist, *const c_char) -> *const c_char,
    info: &PaSinkInputInfoPrefix,
) -> String {
    let app_name =
        unsafe { pulse_proplist_str(proplist_gets, info.proplist, c"application.name") };
    let node_name = unsafe { pulse_proplist_str(proplist_gets, info.proplist, c"node.name") };
    if app_name
        .as_deref()
        .is_some_and(|n| n.starts_with("larksdroid."))
        || node_name
            .as_deref()
            .is_some_and(|n| n.starts_with("larksdroid."))
    {
        return "Android apps".into();
    }
    let binary =
        unsafe { pulse_proplist_str(proplist_gets, info.proplist, c"application.process.binary") };
    if binary
        .as_deref()
        .is_some_and(|b| b.eq_ignore_ascii_case("steamwebhelper") || b.eq_ignore_ascii_case("steam"))
    {
        return "Steam".into();
    }
    let name = app_name
        .or_else(|| unsafe { pulse_proplist_str(proplist_gets, info.proplist, c"media.name") })
        .or_else(|| unsafe { pulse_proplist_str(proplist_gets, info.proplist, c"application.id") })
        .or_else(|| {
            if info.name.is_null() {
                None
            } else {
                // SAFETY: info.name is a callback-lifetime NUL-terminated PulseAudio string.
                Some(
                    unsafe { CStr::from_ptr(info.name) }
                        .to_string_lossy()
                        .into_owned(),
                )
            }
        })
        .unwrap_or_else(|| "Unknown application".into());
    truncate_utf8(name, MAX_AUDIO_STREAM_NAME_BYTES)
}

fn truncate_utf8(mut value: String, maximum: usize) -> String {
    if value.len() <= maximum {
        return value;
    }
    let mut boundary = maximum;
    while boundary > 0 && !value.is_char_boundary(boundary) {
        boundary -= 1;
    }
    value.truncate(boundary);
    value
}

struct SuccessQuery {
    mainloop: *mut PaThreadedMainloop,
    signal: unsafe extern "C" fn(*mut PaThreadedMainloop, c_int),
    state: Mutex<SuccessQueryState>,
}

struct SuccessQueryState {
    done: bool,
    success: bool,
}

unsafe extern "C" fn on_success(_context: *mut PaContext, success: c_int, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    // SAFETY: query remains live until the operation completes.
    let query = unsafe { &*userdata.cast::<SuccessQuery>() };
    let mut state = lock_unpoisoned(&query.state);
    state.success = success != 0;
    state.done = true;
    drop(state);
    // SAFETY: this is the live mainloop associated with the query.
    unsafe { (query.signal)(query.mainloop, 0) };
}

fn query_default_sink(api: &PulseApi, connection: &PulseConnection) -> Option<CString> {
    // SAFETY: the threaded mainloop lock serializes every context operation;
    // the stack query stays live until its operation is complete or the
    // context leaves a usable state.
    unsafe {
        let query = ServerQuery {
            mainloop: connection.mainloop,
            signal: api.mainloop_signal,
            state: Mutex::new(ServerQueryState {
                done: false,
                sink: None,
            }),
        };
        (api.mainloop_lock)(connection.mainloop);
        let operation = (api.context_get_server_info)(
            connection.context,
            Some(on_server_info),
            (&query as *const ServerQuery).cast_mut().cast(),
        );
        if operation.is_null() {
            (api.mainloop_unlock)(connection.mainloop);
            return None;
        }
        while !lock_unpoisoned(&query.state).done
            && context_state_is_good((api.context_get_state)(connection.context))
        {
            (api.mainloop_wait)(connection.mainloop);
        }
        (api.operation_unref)(operation);
        (api.mainloop_unlock)(connection.mainloop);
        lock_unpoisoned(&query.state).sink.take()
    }
}

fn query_sink(api: &PulseApi, connection: &PulseConnection, sink: &CStr) -> Option<PulseSinkState> {
    // SAFETY: see query_default_sink; the same ownership and locking rules
    // apply to this introspection operation.
    unsafe {
        let query = SinkQuery {
            mainloop: connection.mainloop,
            signal: api.mainloop_signal,
            state: Mutex::new(SinkQueryState {
                done: false,
                sink: None,
            }),
        };
        (api.mainloop_lock)(connection.mainloop);
        let operation = (api.context_get_sink_info_by_name)(
            connection.context,
            sink.as_ptr(),
            Some(on_sink_info),
            (&query as *const SinkQuery).cast_mut().cast(),
        );
        if operation.is_null() {
            (api.mainloop_unlock)(connection.mainloop);
            return None;
        }
        while !lock_unpoisoned(&query.state).done
            && context_state_is_good((api.context_get_state)(connection.context))
        {
            (api.mainloop_wait)(connection.mainloop);
        }
        (api.operation_unref)(operation);
        (api.mainloop_unlock)(connection.mainloop);
        lock_unpoisoned(&query.state).sink.take()
    }
}

fn query_audio_devices(
    api: &PulseApi,
    connection: &PulseConnection,
) -> Option<Vec<AudioDeviceState>> {
    query_sink_list(api, connection).map(|list| list.devices)
}

fn query_sink_list(api: &PulseApi, connection: &PulseConnection) -> Option<SinkList> {
    let default_sink = query_default_sink(api, connection)?;
    // SAFETY: the threaded-mainloop lock serializes the list operation and
    // the callback copies all server-owned strings before returning.
    unsafe {
        let query = SinkListQuery {
            mainloop: connection.mainloop,
            signal: api.mainloop_signal,
            cvolume_avg: api.cvolume_avg,
            default_sink,
            state: Mutex::new(SinkListQueryState {
                done: false,
                success: false,
                devices: Vec::with_capacity(8),
                roles: Vec::with_capacity(AudioRole::ALL.len()),
            }),
        };
        (api.mainloop_lock)(connection.mainloop);
        let operation = (api.context_get_sink_info_list)(
            connection.context,
            Some(on_sink_list),
            (&query as *const SinkListQuery).cast_mut().cast(),
        );
        if operation.is_null() {
            (api.mainloop_unlock)(connection.mainloop);
            return None;
        }
        while !lock_unpoisoned(&query.state).done
            && context_state_is_good((api.context_get_state)(connection.context))
        {
            (api.mainloop_wait)(connection.mainloop);
        }
        (api.operation_unref)(operation);
        (api.mainloop_unlock)(connection.mainloop);
        let mut state = lock_unpoisoned(&query.state);
        state
            .devices
            .sort_by_cached_key(|device| device.description.to_lowercase());
        state.success.then(|| SinkList {
            devices: std::mem::take(&mut state.devices),
            roles: std::mem::take(&mut state.roles),
        })
    }
}

/// The role the main level sets, as Android picks the stream for its volume
/// keys: the call during a call, else a sounding alarm or ringtone, else media.
/// None when there are no role sinks.
fn active_role(roles: &[RoleSinkState], call_active: bool) -> Option<AudioRole> {
    if roles.is_empty() {
        return None;
    }
    let running = |role| roles.iter().any(|sink| sink.role == role && sink.running);
    [AudioRole::Call, AudioRole::Alarm, AudioRole::Ringtone]
        .into_iter()
        .find(|role| (*role == AudioRole::Call && call_active) || running(*role))
        .or(Some(AudioRole::Media))
}

fn sink_is_headphone(name: &str) -> bool {
    name.starts_with("bluez_output.")
        || name.contains("Headphones")
        || name.contains("Headset")
        || name.starts_with("alsa_output.usb-")
}

/// The sink the main level sets: the active role's, or without role sinks the
/// default output. Also refreshes `headphones_connected` from `list.devices`.
fn level_sink(
    api: &PulseApi,
    connection: &PulseConnection,
    call_active: bool,
    headphones_connected: &AtomicBool,
) -> Option<CString> {
    let list = query_sink_list(api, connection)?;
    let connected = list
        .devices
        .iter()
        .any(|device| device.active && sink_is_headphone(&device.name));
    headphones_connected.store(connected, Ordering::Relaxed);
    match active_role(&list.roles, call_active) {
        Some(role) => Some(role_sink_name(role)),
        None => query_default_sink(api, connection),
    }
}

fn audio_role_states(roles: &[RoleSinkState], call_active: bool) -> Vec<AudioRoleState> {
    let active = active_role(roles, call_active);
    AudioRole::ALL
        .into_iter()
        .filter_map(|role| {
            let sink = roles.iter().find(|sink| sink.role == role)?;
            Some(AudioRoleState {
                role,
                level_percent: (sink.level * 100.0).round() as u8,
                muted: sink.muted,
                active: active == Some(role),
            })
        })
        .collect()
}

fn query_sink_input(
    api: &PulseApi,
    connection: &PulseConnection,
    stream_id: u32,
) -> Option<PulseSinkInputState> {
    // SAFETY: the threaded-mainloop lock serializes this operation and the
    // stack query stays live through the terminal callback.
    unsafe {
        let query = SinkInputQuery {
            mainloop: connection.mainloop,
            signal: api.mainloop_signal,
            state: Mutex::new(SinkInputQueryState {
                done: false,
                input: None,
            }),
        };
        (api.mainloop_lock)(connection.mainloop);
        let operation = (api.context_get_sink_input_info)(
            connection.context,
            stream_id,
            Some(on_sink_input_info),
            (&query as *const SinkInputQuery).cast_mut().cast(),
        );
        if operation.is_null() {
            (api.mainloop_unlock)(connection.mainloop);
            return None;
        }
        while !lock_unpoisoned(&query.state).done
            && context_state_is_good((api.context_get_state)(connection.context))
        {
            (api.mainloop_wait)(connection.mainloop);
        }
        (api.operation_unref)(operation);
        (api.mainloop_unlock)(connection.mainloop);
        lock_unpoisoned(&query.state).input.take()
    }
}

fn query_sink_inputs(
    api: &PulseApi,
    connection: &PulseConnection,
) -> Option<Vec<AudioStreamState>> {
    query_sink_input_list(api, connection).map(|state| state.streams)
}

/// Where the media role sink's sound goes now: the output's index.
fn query_media_output(api: &PulseApi, connection: &PulseConnection) -> Option<u32> {
    query_sink_input_list(api, connection).and_then(|state| state.media_output)
}

fn query_sink_input_list(
    api: &PulseApi,
    connection: &PulseConnection,
) -> Option<SinkInputListQueryState> {
    // SAFETY: the threaded-mainloop lock serializes this operation and the
    // callback never retains any server-owned pointers.
    unsafe {
        let query = SinkInputListQuery {
            mainloop: connection.mainloop,
            signal: api.mainloop_signal,
            proplist_gets: api.proplist_gets,
            cvolume_avg: api.cvolume_avg,
            state: Mutex::new(SinkInputListQueryState {
                done: false,
                success: false,
                streams: Vec::with_capacity(16),
                media_output: None,
                role_nodes: Vec::with_capacity(8),
            }),
        };
        (api.mainloop_lock)(connection.mainloop);
        let operation = (api.context_get_sink_input_info_list)(
            connection.context,
            Some(on_sink_input_list),
            (&query as *const SinkInputListQuery).cast_mut().cast(),
        );
        if operation.is_null() {
            (api.mainloop_unlock)(connection.mainloop);
            return None;
        }
        while !lock_unpoisoned(&query.state).done
            && context_state_is_good((api.context_get_state)(connection.context))
        {
            (api.mainloop_wait)(connection.mainloop);
        }
        (api.operation_unref)(operation);
        (api.mainloop_unlock)(connection.mainloop);
        let state = query
            .state
            .into_inner()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        state.success.then_some(state)
    }
}

fn wait_for_success(
    api: &PulseApi,
    connection: &PulseConnection,
    operation: *mut PaOperation,
    query: &SuccessQuery,
) -> bool {
    if operation.is_null() {
        return false;
    }
    // SAFETY: caller holds the threaded mainloop lock; query stays alive until
    // the operation callback finishes or the context fails.
    unsafe {
        while !lock_unpoisoned(&query.state).done
            && context_state_is_good((api.context_get_state)(connection.context))
        {
            (api.mainloop_wait)(connection.mainloop);
        }
        (api.operation_unref)(operation);
    }
    lock_unpoisoned(&query.state).success
}

fn read_pulse_state(
    api: &PulseApi,
    connection: &PulseConnection,
    sink: &CStr,
) -> Option<(f64, bool)> {
    let state = query_sink(api, connection, sink)?;
    // SAFETY: state.volume is a complete pa_cvolume copied from libpulse.
    let current = unsafe { (api.cvolume_avg)(&state.volume) } as f64 / 65_536.0;
    Some((current.clamp(0.0, 1.0), state.muted))
}

fn set_pulse_level(
    api: &PulseApi,
    connection: &PulseConnection,
    sink: &CStr,
    target: f64,
) -> Option<f64> {
    let state = query_sink(api, connection, sink)?;
    let target = target.clamp(0.0, MAX_AUDIO_LEVEL);
    let pulse_level = (target * 65_536.0).round() as u32;
    let mut volume = PaCVolume::default();
    // SAFETY: volume is a complete pa_cvolume and channels came from the
    // validated server record. The context stays locked through completion.
    unsafe {
        (api.cvolume_set)(&mut volume, u32::from(state.channels), pulse_level);
        (api.mainloop_lock)(connection.mainloop);
    }
    let volume_query = SuccessQuery {
        mainloop: connection.mainloop,
        signal: api.mainloop_signal,
        state: Mutex::new(SuccessQueryState {
            done: false,
            success: false,
        }),
    };
    // SAFETY: sink and volume remain live through the synchronous wait.
    let volume_operation = unsafe {
        (api.context_set_sink_volume_by_name)(
            connection.context,
            sink.as_ptr(),
            &volume,
            Some(on_success),
            (&volume_query as *const SuccessQuery).cast_mut().cast(),
        )
    };
    let volume_applied = wait_for_success(api, connection, volume_operation, &volume_query);
    // SAFETY: balances the lock acquired above.
    unsafe { (api.mainloop_unlock)(connection.mainloop) };
    if !volume_applied {
        return None;
    }

    if target > 0.0 && state.muted {
        // Raising a level is an explicit request to hear that output.
        // SAFETY: the context operation is serialized by the mainloop lock.
        unsafe { (api.mainloop_lock)(connection.mainloop) };
        let mute_query = SuccessQuery {
            mainloop: connection.mainloop,
            signal: api.mainloop_signal,
            state: Mutex::new(SuccessQueryState {
                done: false,
                success: false,
            }),
        };
        // SAFETY: sink remains live through the synchronous wait.
        let mute_operation = unsafe {
            (api.context_set_sink_mute_by_name)(
                connection.context,
                sink.as_ptr(),
                0,
                Some(on_success),
                (&mute_query as *const SuccessQuery).cast_mut().cast(),
            )
        };
        let unmuted = wait_for_success(api, connection, mute_operation, &mute_query);
        // SAFETY: balances the lock acquired above.
        unsafe { (api.mainloop_unlock)(connection.mainloop) };
        if !unmuted {
            return None;
        }
    }

    Some(target.clamp(0.0, 1.0))
}

fn adjust_pulse_level(
    api: &PulseApi,
    connection: &PulseConnection,
    sink: &CStr,
    delta: f64,
) -> Option<f64> {
    let state = query_sink(api, connection, sink)?;
    // SAFETY: state.volume is a valid pa_cvolume copied from libpulse.
    let current = unsafe { (api.cvolume_avg)(&state.volume) } as f64 / 65_536.0;
    let target = (current + delta).clamp(0.0, MAX_AUDIO_LEVEL);
    set_pulse_level(api, connection, sink, target)
}

fn toggle_pulse_mute(api: &PulseApi, connection: &PulseConnection, sink: &CStr) -> Option<f64> {
    let state = query_sink(api, connection, sink)?;
    // SAFETY: the context operation is serialized by the threaded-mainloop lock.
    unsafe { (api.mainloop_lock)(connection.mainloop) };
    let query = SuccessQuery {
        mainloop: connection.mainloop,
        signal: api.mainloop_signal,
        state: Mutex::new(SuccessQueryState {
            done: false,
            success: false,
        }),
    };
    // SAFETY: sink remains live through the synchronous wait.
    let operation = unsafe {
        (api.context_set_sink_mute_by_name)(
            connection.context,
            sink.as_ptr(),
            if state.muted { 0 } else { 1 },
            Some(on_success),
            (&query as *const SuccessQuery).cast_mut().cast(),
        )
    };
    let applied = wait_for_success(api, connection, operation, &query);
    // SAFETY: balances the lock acquired above.
    unsafe { (api.mainloop_unlock)(connection.mainloop) };
    if !applied {
        return None;
    }
    // SAFETY: state.volume is a valid server-provided pa_cvolume.
    let level = unsafe { (api.cvolume_avg)(&state.volume) } as f64 / 65_536.0;
    Some(level.clamp(0.0, 1.0))
}

fn set_pulse_stream_level(
    api: &PulseApi,
    connection: &PulseConnection,
    stream_id: u32,
    target: f64,
) -> Option<()> {
    let state = query_sink_input(api, connection, stream_id)?;
    let target = target.clamp(0.0, 1.0);
    let mut volume = PaCVolume::default();
    // SAFETY: volume is a complete pa_cvolume and the channel count came from
    // the queried sink-input record.
    unsafe {
        (api.cvolume_set)(
            &mut volume,
            u32::from(state.channels),
            (target * 65_536.0).round() as u32,
        );
        (api.mainloop_lock)(connection.mainloop);
    }
    let volume_query = SuccessQuery {
        mainloop: connection.mainloop,
        signal: api.mainloop_signal,
        state: Mutex::new(SuccessQueryState {
            done: false,
            success: false,
        }),
    };
    // SAFETY: volume remains live through the synchronous wait.
    let operation = unsafe {
        (api.context_set_sink_input_volume)(
            connection.context,
            stream_id,
            &volume,
            Some(on_success),
            (&volume_query as *const SuccessQuery).cast_mut().cast(),
        )
    };
    let applied = wait_for_success(api, connection, operation, &volume_query);
    // SAFETY: balances the lock acquired above.
    unsafe { (api.mainloop_unlock)(connection.mainloop) };
    if !applied {
        return None;
    }

    if target > 0.0 && state.muted {
        // SAFETY: the context operation is serialized by the mainloop lock.
        unsafe { (api.mainloop_lock)(connection.mainloop) };
        let mute_query = SuccessQuery {
            mainloop: connection.mainloop,
            signal: api.mainloop_signal,
            state: Mutex::new(SuccessQueryState {
                done: false,
                success: false,
            }),
        };
        // SAFETY: no borrowed callback data escapes the wait.
        let operation = unsafe {
            (api.context_set_sink_input_mute)(
                connection.context,
                stream_id,
                0,
                Some(on_success),
                (&mute_query as *const SuccessQuery).cast_mut().cast(),
            )
        };
        let unmuted = wait_for_success(api, connection, operation, &mute_query);
        // SAFETY: balances the lock acquired above.
        unsafe { (api.mainloop_unlock)(connection.mainloop) };
        if !unmuted {
            return None;
        }
    }
    Some(())
}

fn move_pulse_stream(
    api: &PulseApi,
    connection: &PulseConnection,
    stream_id: u32,
    sink: &CStr,
) -> bool {
    // SAFETY: the context operation is serialized by the threaded-mainloop lock.
    unsafe { (api.mainloop_lock)(connection.mainloop) };
    let query = SuccessQuery {
        mainloop: connection.mainloop,
        signal: api.mainloop_signal,
        state: Mutex::new(SuccessQueryState {
            done: false,
            success: false,
        }),
    };
    // SAFETY: sink and query remain live through the synchronous wait.
    let operation = unsafe {
        (api.context_move_sink_input_by_name)(
            connection.context,
            stream_id,
            sink.as_ptr(),
            Some(on_success),
            (&query as *const SuccessQuery).cast_mut().cast(),
        )
    };
    let moved = wait_for_success(api, connection, operation, &query);
    // SAFETY: balances the lock acquired above.
    unsafe { (api.mainloop_unlock)(connection.mainloop) };
    moved
}

fn set_pulse_output_device(api: &PulseApi, connection: &PulseConnection, name: &str) -> Option<()> {
    let sink = CString::new(name).ok()?;
    let sink_state = query_sink(api, connection, &sink)?;
    if !sink_state.available {
        // Keep the existing default without treating a disconnected jack as
        // a failed Pulse connection. The refreshed device snapshot will
        // reconcile any client that attempted the unavailable selection.
        return Some(());
    }

    // SAFETY: the context operation is serialized by the threaded-mainloop lock.
    unsafe { (api.mainloop_lock)(connection.mainloop) };
    let query = SuccessQuery {
        mainloop: connection.mainloop,
        signal: api.mainloop_signal,
        state: Mutex::new(SuccessQueryState {
            done: false,
            success: false,
        }),
    };
    // SAFETY: sink and query remain live through the synchronous wait.
    let operation = unsafe {
        (api.context_set_default_sink)(
            connection.context,
            sink.as_ptr(),
            Some(on_success),
            (&query as *const SuccessQuery).cast_mut().cast(),
        )
    };
    let selected = wait_for_success(api, connection, operation, &query);
    // SAFETY: balances the lock acquired above.
    unsafe { (api.mainloop_unlock)(connection.mainloop) };
    if !selected {
        return None;
    }

    // A default sink affects new streams. Move current application streams as
    // well so the Dashboard selection is audible immediately. Role sinks follow
    // the default output by themselves, and their streams must stay on them.
    if query_sink_list(api, connection).is_some_and(|list| !list.roles.is_empty()) {
        return Some(());
    }
    if let Some(streams) = query_sink_inputs(api, connection) {
        for stream in streams {
            let _ = move_pulse_stream(api, connection, stream.id, &sink);
        }
    }
    Some(())
}

/// callaudio, which holds the call's own volume: the modem's voice reaches the
/// DSP directly, so the call role's sink carries no call sound and its level
/// is copied here instead.
struct CallAudio {
    proxy: Option<zbus::blocking::Proxy<'static>>,
    pushed: Option<u32>,
}

impl CallAudio {
    const SERVICE: &'static str = "org.callaudio";
    const PATH: &'static str = "/org/callaudio";
    const INTERFACE: &'static str = "org.callaudio.CallAudio1";

    fn new() -> Self {
        Self {
            proxy: None,
            pushed: None,
        }
    }

    fn proxy(&mut self) -> Option<&zbus::blocking::Proxy<'static>> {
        if self.proxy.is_none() {
            let connection = zbus::blocking::Connection::session().ok()?;
            self.proxy = zbus::blocking::Proxy::new_owned(
                connection,
                Self::SERVICE,
                Self::PATH,
                Self::INTERFACE,
            )
            .ok();
        }
        self.proxy.as_ref()
    }

    /// A call is up; false without callaudio.
    fn active(&mut self) -> bool {
        self.proxy()
            .and_then(|proxy| proxy.get_property::<bool>("Active").ok())
            .unwrap_or(false)
    }

    /// Gives the call the call role's level, when it changed.
    fn follow(&mut self, level: f64) {
        let Some(proxy) = self.proxy() else {
            return;
        };
        let Ok(maximum) = proxy.get_property::<u32>("VolumeMax") else {
            return;
        };
        let volume = (level.clamp(0.0, 1.0) * f64::from(maximum)).round() as u32;
        if self.pushed == Some(volume) {
            return;
        }
        if let Some(proxy) = self.proxy.as_ref()
            && proxy.set_property("Volume", volume).is_ok()
        {
            self.pushed = Some(volume);
        }
    }
}

/// Media's level per output, as Android keeps a stream's volume per device
/// (AudioService's VolumeStreamState index per device): moving to another
/// output brings back the level last used there. Kept in
/// `$XDG_STATE_HOME/larks/output-volumes`, a line per output:
/// `<sink name>\t<level>`.
struct OutputVolumes {
    current: Option<CString>,
    /// A louder level for the new output, held until media's sound has
    /// moved there: raised earlier it would play loud on the old one.
    pending: Option<(CString, f64, std::time::Instant)>,
    saved: HashMap<String, f64>,
    path: Option<std::path::PathBuf>,
}

impl OutputVolumes {
    fn load() -> Self {
        let path = std::env::var_os("XDG_STATE_HOME")
            .map(std::path::PathBuf::from)
            .or_else(|| {
                std::env::var_os("HOME")
                    .map(|home| std::path::Path::new(&home).join(".local/state"))
            })
            .map(|base| base.join("larks/output-volumes"));
        let saved = path
            .as_ref()
            .and_then(|path| std::fs::read_to_string(path).ok())
            .map(|text| {
                text.lines()
                    .filter_map(|line| {
                        let (name, level) = line.split_once('\t')?;
                        Some((
                            name.to_owned(),
                            level.trim().parse::<f64>().ok()?.clamp(0.0, 1.0),
                        ))
                    })
                    .collect()
            })
            .unwrap_or_default();
        Self {
            current: None,
            pending: None,
            saved,
            path,
        }
    }

    fn store(&self) {
        let Some(path) = self.path.as_ref() else {
            return;
        };
        let mut text = String::new();
        for (name, level) in &self.saved {
            text.push_str(&format!("{name}\t{level:.4}\n"));
        }
        if let Some(parent) = path.parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        let temp = path.with_extension("tmp");
        if std::fs::write(&temp, text).is_ok() {
            let _ = std::fs::rename(&temp, path);
        }
    }

    /// The default output is [output] now: keeps the media level for the
    /// one before and gives the media sink [output]'s. True when the level
    /// was changed here.
    fn follow(&mut self, api: &PulseApi, connection: &PulseConnection, output: CString) -> bool {
        if self.current.as_ref() == Some(&output) {
            return false;
        }
        let previous = self.current.replace(output.clone());
        // The first look after a start: the media sink holds this output's
        // level already.
        let Some(previous) = previous else {
            return false;
        };
        let media = role_sink_name(AudioRole::Media);
        let Some((level, muted)) = read_pulse_state(api, connection, &media) else {
            return false;
        };
        let leaving = if muted { 0.0 } else { level };
        self.saved
            .insert(previous.to_string_lossy().into_owned(), leaving);
        let arriving = self.saved.get(output.to_string_lossy().as_ref()).copied();
        self.store();
        self.pending = None;
        match arriving {
            // Quieter: at once, so the new output never plays it louder.
            Some(arriving) if arriving < leaving - 0.001 || (muted && arriving <= 0.0) => {
                set_pulse_level(api, connection, &media, arriving).is_some()
            }
            Some(arriving) if arriving > leaving + 0.001 || muted => {
                self.pending = Some((output, arriving, std::time::Instant::now()));
                self.settle(api, connection)
            }
            _ => false,
        }
    }

    /// Gives a held louder level once media plays on its output (or after a
    /// second, if the move is never seen). True when the level was set.
    fn settle(&mut self, api: &PulseApi, connection: &PulseConnection) -> bool {
        let Some((output, level, since)) = self.pending.as_ref() else {
            return false;
        };
        if self.current.as_ref() != Some(output) {
            self.pending = None;
            return false;
        }
        let moved = query_sink(api, connection, output)
            .is_some_and(|sink| query_media_output(api, connection) == Some(sink.index));
        if !moved && since.elapsed() < std::time::Duration::from_secs(1) {
            return false;
        }
        let level = *level;
        self.pending = None;
        set_pulse_level(api, connection, &role_sink_name(AudioRole::Media), level).is_some()
    }

    /// The owner set media's level: a held one is dropped.
    fn forget_pending(&mut self) {
        self.pending = None;
    }
}

/// Wakes the audio worker for a new audio adjustment.
static MIX_CHANGED: Mutex<Option<SyncSender<AudioCommand>>> = Mutex::new(None);

pub(super) fn mix_changed() {
    if let Some(commands) = lock_unpoisoned(&MIX_CHANGED).as_ref() {
        // A full queue wakes the worker as well.
        let _ = commands.try_send(AudioCommand::Mix);
    }
}

/// Which of the role streams have which audio adjustment.
struct GivenMix {
    mix: crate::sound_mix::Mix,
    nodes: Vec<u32>,
}

impl GivenMix {
    /// Gives the adjustment to every role stream that has not got it: all of
    /// them after a change, and those WirePlumber makes anew.
    fn follow(&mut self, api: &PulseApi, connection: &PulseConnection) {
        let mix = crate::sound_mix::mix();
        if self.mix != mix {
            self.mix = mix;
            self.nodes.clear();
        } else if mix == crate::sound_mix::PLAIN {
            return;
        }
        let Some(list) = query_sink_input_list(api, connection) else {
            return;
        };
        self.nodes.retain(|node| list.role_nodes.contains(node));
        for node in list.role_nodes {
            // One that refuses is not asked again until the next change.
            if !self.nodes.contains(&node) {
                crate::sound_mix::give(node, mix);
                self.nodes.push(node);
            }
        }
    }
}

pub(super) fn run_audio_worker(
    commands: Receiver<AudioCommand>,
    events: SystemControlEventSender,
    subscription_commands: SyncSender<AudioCommand>,
    headphones_connected: Arc<AtomicBool>,
) {
    let api = match PulseApi::load() {
        Ok(api) => api,
        Err(error) => {
            warn!(%error, "native audio controls are unavailable");
            while !matches!(commands.recv(), Ok(AudioCommand::Stop) | Err(_)) {}
            return;
        }
    };
    let mut connection: Option<PulseConnection> = None;
    let mut failure_latched = false;
    let mut call_audio = CallAudio::new();
    // The sink of the last level sent: a report moves the shell's baseline,
    // and a batch that reports nothing must not.
    let mut reported_target: Option<CString> = None;
    let mut output_volumes = OutputVolumes::load();
    let mut given_mix = GivenMix {
        mix: crate::sound_mix::PLAIN,
        nodes: Vec::new(),
    };
    *lock_unpoisoned(&MIX_CHANGED) = Some(subscription_commands.clone());
    // A level the worker set quietly (an output's own level coming back) can
    // reach PipeWire after the read that reported it: the next report would
    // then look like a change someone made and pop the volume dialog. Reports
    // nobody asked for stay quiet until this time.
    let mut quiet_until: Option<std::time::Instant> = None;
    let mut reported_level: Option<(f64, bool)> = None;
    // Connected from the start, not at the shell's first audio request: an
    // output that changes before then must be seen too.
    match PulseConnection::connect(&api, subscription_commands.clone()) {
        Ok(active) => {
            if let Some(output) = query_default_sink(&api, &active) {
                output_volumes.follow(&api, &active, output);
            }
            given_mix.follow(&api, &active);
            connection = Some(active);
        }
        Err(error) => {
            failure_latched = true;
            warn!(%error, "native audio connection failed");
        }
    }
    'worker: while let Ok(first) = commands.recv() {
        let mut level = None;
        let mut delta = 0.0;
        let mut adjusted = false;
        let mut toggle_mute = false;
        let mut state_requested = false;
        let mut request_serial = 0;
        let mut streams_requested = false;
        let mut stream_levels = HashMap::<u32, f64>::new();
        let mut devices_requested = false;
        let mut selected_device = None;
        let mut roles_requested = false;
        let mut role_levels = Vec::<(AudioRole, f64)>::new();

        let mut absorb = |command: AudioCommand| -> bool {
            match command {
                AudioCommand::ReadLevel => state_requested = true,
                AudioCommand::SetLevel {
                    level: next,
                    request_serial: serial,
                } => {
                    level = Some(next.clamp(0.0, 1.0));
                    delta = 0.0;
                    adjusted = false;
                    request_serial = serial;
                    state_requested = true;
                }
                AudioCommand::Adjust(next) => {
                    adjusted = true;
                    if let Some(current) = level.as_mut() {
                        *current = (*current + next).clamp(0.0, MAX_AUDIO_LEVEL);
                    } else {
                        delta = (delta + next).clamp(-MAX_AUDIO_LEVEL, MAX_AUDIO_LEVEL);
                    }
                    request_serial = 0;
                    state_requested = true;
                }
                AudioCommand::ToggleMute => {
                    toggle_mute = !toggle_mute;
                    state_requested = true;
                    request_serial = 0;
                }
                AudioCommand::RequestStreams => streams_requested = true,
                AudioCommand::SetStreamLevel { stream_id, level } => {
                    stream_levels.insert(stream_id, level.clamp(0.0, 1.0));
                    streams_requested = true;
                }
                AudioCommand::RequestDevices => devices_requested = true,
                AudioCommand::SetDevice { name } => {
                    selected_device = Some(name);
                    devices_requested = true;
                    state_requested = true;
                    streams_requested = true;
                }
                AudioCommand::RequestRoles => roles_requested = true,
                AudioCommand::SetRoleLevel { role, level } => {
                    role_levels.retain(|(pending, _)| *pending != role);
                    role_levels.push((role, level.clamp(0.0, 1.0)));
                    roles_requested = true;
                    state_requested = true;
                }
                // Every turn looks at it.
                AudioCommand::Mix => {}
                AudioCommand::Stop => return false,
            }
            true
        };

        if !absorb(first) {
            break;
        }
        while let Ok(command) = commands.try_recv() {
            if !absorb(command) {
                break 'worker;
            }
        }
        if connection.is_none() {
            match PulseConnection::connect(&api, subscription_commands.clone()) {
                Ok(active) => connection = Some(active),
                Err(error) => {
                    if !std::mem::replace(&mut failure_latched, true) {
                        warn!(%error, "native audio connection failed");
                    }
                    continue;
                }
            }
        }
        let Some(active) = connection.as_ref() else {
            continue;
        };
        given_mix.follow(&api, active);
        let call_active = call_audio.active();
        let Some(target) = level_sink(&api, active, call_active, &headphones_connected) else {
            if !std::mem::replace(&mut failure_latched, true) {
                warn!("native PulseAudio operation failed; reconnecting");
            }
            if let Some(mut active) = connection.take() {
                active.close(&api);
            }
            continue;
        };
        let changed_here =
            level.is_some() || delta != 0.0 || toggle_mute || !role_levels.is_empty();
        let retargeted = reported_target
            .as_ref()
            .is_some_and(|reported| *reported != target);
        let mut quiet = retargeted && !changed_here;
        let mut operation_failed = false;
        if let Some(level) = level {
            operation_failed |= set_pulse_level(&api, active, &target, level).is_none();
        }
        if !operation_failed && delta != 0.0 {
            operation_failed |= adjust_pulse_level(&api, active, &target, delta).is_none();
        }
        if !operation_failed && toggle_mute {
            operation_failed |= toggle_pulse_mute(&api, active, &target).is_none();
        }
        if role_levels
            .iter()
            .any(|(role, _)| *role == AudioRole::Media)
        {
            output_volumes.forget_pending();
        }
        for (role, role_level) in role_levels {
            if operation_failed {
                break;
            }
            operation_failed |=
                set_pulse_level(&api, active, &role_sink_name(role), role_level).is_none();
        }
        if !operation_failed {
            for (stream_id, stream_level) in stream_levels {
                if set_pulse_stream_level(&api, active, stream_id, stream_level).is_none() {
                    // A stream can legitimately disappear between the UI
                    // snapshot and this write. Refresh the list without
                    // discarding the otherwise healthy Pulse connection.
                    streams_requested = true;
                }
            }
        }
        if !operation_failed && let Some(name) = selected_device {
            operation_failed |= set_pulse_output_device(&api, active, &name).is_none();
        }
        // Media's level follows the output (also when Bluetooth or a plug
        // moves it); the restored level is reported quietly, so the volume
        // dialog does not pop up.
        if !operation_failed
            && let Some(output) = query_default_sink(&api, active)
            && (output_volumes.follow(&api, active, output) || output_volumes.settle(&api, active))
        {
            quiet = true;
            state_requested = true;
            roles_requested = true;
            quiet_until = Some(std::time::Instant::now() + std::time::Duration::from_secs(1));
        }
        if !changed_here && quiet_until.is_some_and(|until| std::time::Instant::now() < until) {
            quiet = true;
        }
        if !operation_failed && state_requested {
            if let Some((level, muted)) = read_pulse_state(&api, active, &target) {
                if !quiet
                    && !changed_here
                    && reported_target.as_ref() == Some(&target)
                    && reported_level.is_some_and(|last| last != (level, muted))
                {
                    info!(
                        target = %target.to_string_lossy(),
                        level,
                        muted,
                        "audio level changed outside Larks"
                    );
                }
                reported_target = Some(target.clone());
                reported_level = Some((level, muted));
                let _ = events.try_send(SystemControlEvent::AudioLevel {
                    level,
                    muted,
                    limit_reached: adjusted && (level <= 0.0 || level >= 1.0),
                    request_serial,
                    quiet,
                });
            } else {
                operation_failed = true;
            }
        }
        if !operation_failed && streams_requested {
            if let Some(streams) = query_sink_inputs(&api, active) {
                let _ = events.try_send(SystemControlEvent::AudioStreams(streams));
            } else {
                operation_failed = true;
            }
        }
        if !operation_failed && devices_requested {
            if let Some(devices) = query_audio_devices(&api, active) {
                let _ = events.try_send(SystemControlEvent::AudioDevices(devices));
            } else {
                operation_failed = true;
            }
        }
        if !operation_failed && (roles_requested || state_requested) {
            if let Some(list) = query_sink_list(&api, active) {
                if let Some(call) = list.roles.iter().find(|sink| sink.role == AudioRole::Call) {
                    call_audio.follow(if call.muted { 0.0 } else { call.level });
                }
                if roles_requested {
                    let roles = audio_role_states(&list.roles, call_active);
                    let _ = events.try_send(SystemControlEvent::AudioRoles(roles));
                }
            } else {
                operation_failed = true;
            }
        }
        if operation_failed {
            if !std::mem::replace(&mut failure_latched, true) {
                warn!("native PulseAudio operation failed; reconnecting");
            }
            if let Some(mut active) = connection.take() {
                active.close(&api);
            }
        } else {
            failure_latched = false;
        }
    }
    if let Some(mut active) = connection {
        active.close(&api);
    }
}
