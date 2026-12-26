/// Shared platform bridge, typed operation results and native events.
/// Protocol codecs and channel constants are available from wire.dart.
/// Obtain the existing bridge through larksBridgeProvider in state.dart.
library;

export 'src/platform/bridge/input_deck_client.dart' show InputDeckSnapshot;

export 'src/platform/authentication_protocol.dart'
    show AuthenticationPromptStyle;
export 'src/platform/larks_bridge.dart'
    show LarksBridge, LarksOutputControlException;
export 'src/platform/larks_bridge_models.dart'
    show
        LarksAudioDevice,
        LarksAudioState,
        LarksAudioStream,
        LarksBrightnessState,
        LarksSettingsDocument,
        LarksShellAction,
        LarksShellActionEvent,
        LarksSoftwareDimmingState,
        LarksTextInputState,
        LarksTextPrediction;
export 'src/platform/bridge/session_client.dart' show GameWindowLimit;
