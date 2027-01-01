# Larks documentation

This directory contains Larks's project-level design, development, protocol,
performance, packaging, and release documentation. Component-specific build
metadata and attribution remain beside the files they describe.

Project-level release documents live at the repository root:

- [Changelog](../CHANGELOG.md)
- [Roadmap](../ROADMAP.md)
- [Security policy](../SECURITY.md)
- [Beta contribution policy](../CONTRIBUTING.md)

## Development and architecture

- [Build Larks](BUILDING.md)
- [Known issues](KNOWN_ISSUES.md)
- [Architecture](architecture.md)
- [Session startup and locking](SESSION_STARTUP.md)
- [larksctl](LARKSCTL.md)
- [Keyboard window resizing](keyboard-shortcuts.md)
- [Touch display keyboard and touchpad](INPUT_DECK.md)
- [Live Flutter UI development](UI_DEVELOPMENT.md)
- [Liquid motion: the mobile control animation recipe](LIQUID_MOTION.md)
- [Custom Flutter shells](CUSTOM_SHELLS.md)
- [Plugin SDK package and validation](../packages/larks_sdk/README.md)
- [Flutter plugin contracts](../packages/larks_flutter_sdk/README.md)
- [Original top-bar plugin](../plugins/larks_top_bar/README.md)
- [Windows-style taskbar](https://github.com/denialwm/denial-plugins/tree/main/plugins/denial_taskbar)
- [Screenshots and screen sharing](SCREEN_CAPTURE.md)
- [Window rendering diagnostics](RENDER_AUDIT.md)

## Protocols

- [Platform-channel inventory](protocol/CHANNEL_INVENTORY.md)
- [Larks wire format](protocol/WIRE_FORMAT.md)
- [Control protocol v1](protocol/control-v1.md)
- [Pet protocol v1](protocol/pet-v1.md)
- [Wayland text input v3](protocol/text-input-v3.md)

The versioned FlatBuffers schema and generated bindings remain under
[`protocol/`](../protocol/).

## Colocated references

The following documentation stays with its implementation or artifact:

- [`compositor/README.md`](../compositor/README.md)
- [`protocol/golden/README.md`](../protocol/golden/README.md)
- [Flutter Engine validation](flutter-engine/3.47.5/VALIDATION.md)
- [`prebuilt/flutter-engine/.../BUILD_INFO.md`](../prebuilt/flutter-engine/linux-x64-release/BUILD_INFO.md)
- [`tools/flutter-embedder-bindings/README.md`](../tools/flutter-embedder-bindings/README.md)
