# Live Flutter UI development

Larks's reference desktop is a Flutter program, not a fixed compositor
decoration layer. Live UI development is intended to let a user open that
program in VSCodium, change any Dart-owned desktop behavior, save, and see the
running shell update without ending the Wayland session.

The boundary is architectural rather than artificial: Dart can change
anything implemented by the shell or exposed through Larks's native
protocols. A feature which needs new Wayland, DRM, input, or privileged native
behavior still needs a Rust and protocol change.

## Runtime model

The compositor owns the selected shell runtime and its recovery state. The
Flutter Settings application is a client of that state; it is not the only
way to recover the session.

Larks distinguishes three runtime modes:

- **Official optimized** — the packaged AOT shell and the normal default.
- **Custom optimized** — a Flutter AOT profile bundle built from the selected
  workspace, with the VM service retained for DevTools.
- **Live development** — a JIT bundle with debug checks and an authenticated
  loopback Dart VM service.

Changing between AOT and JIT is a full Flutter-engine replacement. Wayland
clients, native compositor state, KMS ownership, and the graphical session
remain alive while the old Flutter runtime shuts down and the new one starts.
If a custom or JIT runtime cannot be prepared or started, the launcher tries
the packaged AOT bundle instead.

The native engine library itself is a process-lifetime component. Dart source,
kernel, and asset changes can be rebuilt and reloaded without ending the
session, but installing or rebuilding a different `libflutter_engine.so`
requires one Larks session restart. Larks fingerprints the first JIT engine
loaded by a session and refuses to activate different native engine bytes in
that process instead of silently reusing a resident library.

The native controller starts every login with the official optimized UI.
Persisting a custom runtime across login should wait for crash-loop detection
and a pre-UI recovery mechanism.

## Current implementation

The initial vertical slice contains:

- a Developer destination in Larks Settings;
- source-workspace validation for `pubspec.yaml` and `lib/main.dart`;
- a bounded, versioned binary platform protocol for commands, runtime state,
  progress, errors, and source diagnostics;
- native persistence of the selected workspace and future auto-reload
  preference in `~/.config/larks/ui-development.json`;
- release AOT, profile AOT, and JIT project modes in the raw Flutter embedder;
- loopback-only VM-service startup with Dart service authentication codes
  retained and mDNS publication disabled;
- VM-service discovery from the embedder log and publication through both the
  Settings state channel and
  `$XDG_RUNTIME_DIR/larks/flutter-vm-service.json`;
- an in-process full Flutter-engine replacement for runtime-mode changes;
- packaged-AOT fallback if JIT preparation or startup fails;
- the native `larks-ui` client for inspecting, preparing, and attaching to
  the live workspace;
- `larksctl` as a shell-independent status and packaged-UI recovery path;
- and a VSCodium launch profile which waits for Larks's VM-service file, attaches
  through Flutter's own debug adapter, and requests hot reload for changed
  files when they are saved.

The protocol exposes unavailable actions as disabled. It does not pretend that
the following work is complete:

- a Larks-owned VM-service client for the Settings **Hot reload** button;
- native file watching for the **Reload when files change** switch;
- background optimized builds and last-working rollback;
- a versioned shell-bundle manifest and native capability negotiation.

Until the VM-service client is added, VSCodium or `flutter attach` owns Dart
compilation, DevFS synchronization, hot reload, and source error reporting.
This is useful rather than throwaway work: those are the same Flutter
semantics the final Larks tooling bridge must drive. A successful hot reload
preserves application state, replaces the changed Dart code, reassembles the
complete existing Flutter element tree, and schedules the refreshed frame.
The packaged VSCodium debug-adapter connection deliberately does not expose
debugger pause, breakpoint, stepping, or expression-evaluation control:
suspending the shell isolate would suspend the complete interactive desktop.
The package also includes the version-matched browser DevTools frontend for
Flutter Inspector, frame analysis, CPU and memory profiling, logging, and
other VM-service tooling. Browser DevTools can exercise broader VM-service
control than the restricted editor profile; pausing or evaluating the root
isolate can freeze the interactive desktop until it is resumed.

## Development package

The Flutter 3.47.5 engines and tool snapshot have been refreshed. Publication
of the matching development package remains paused until its complete archive,
offline workspace preparation, and live editor attach are validated for that
generation. See the [engine validation report](flutter-engine/3.47.5/VALIDATION.md).

Live development is intentionally optional. The normal `larks` package keeps
shipping only the optimized runtime; the version-coupled
`larks-ui-development` package owns the fork-built JIT and AOT profile
engines, pinned Flutter and Dart toolchain, native development client,
metadata, and licenses.

Install it from the Larks repository:

```sh
sudo pacman -S larks-ui-development
```

This is a self-contained, Larks-scoped toolchain rather than a dependency on
an arbitrary system Flutter installation. Flutter, Dart, the engine ABI, and
Larks's engine extensions remain one tested generation. The package retains
the Dart executables, compiler and service snapshots, standard-library
sources, Flutter framework and tool sources, engine artifacts, dependency
metadata, and license material exercised by Larks's assembly, editor, and
attach workflows. It also contains the locked source bodies required to
compile Larks's own Flutter shell offline. The editor profile points Dart
Code at this scoped SDK. Its pinned AOT and JIT analysis-server snapshots
and Flutter's generated `sky_engine` source map provide normal Dart and
`dart:ui` diagnostics and navigation through both Dart's CLI and Dart Code's
SDK discovery contract. It retains the matching browser DevTools web assets
needed for Inspector and performance analysis. It also retains Flutter's
profile `gen_snapshot` and GTK artifact as build inputs for the standard
profile assembly target; Larks still runs the resulting bundle through its
raw embedder and never installs or launches Flutter's GTK runner. SDK test
trees and unused Pub source trees remain excluded.

The immutable installation does not rely on the builder's home directory or a
user's existing Pub cache. Its executable interface is native Rust; the
package does not install a Larks-owned Bash wrapper. `larks-flutter` is an
editor-compatible entry point to the same compiled binary.

The Flutter command-line tool in that SDK is a deterministic AOT image run by
the pinned `dartaotruntime`. This only optimizes and stabilizes the tooling
that prepares and attaches to the shell; the live Larks UI still uses its
separate debug JIT engine and retains hot reload.

None of it is installed for users who keep the normal optimized Larks
runtime.

## One-command setup

After installing the optional package, create and start an editable copy of
Larks's UI with:

```sh
larksctl ui setup
```

The command clones the branch or release recorded by the installed package
from `https://github.com/Reixo0/larks.git` into `~/LarksUI`, verifies its
exact commit, overlays the matching packaged UI source, prepares its JIT bundle
offline with the pinned toolchain, selects `~/LarksUI/dart_shell` in the
native controller, and enters live development. The checkout starts on `main`
with the official repository as `origin`; normal Git commands can change
either. It never overwrites an existing checkout or user edits.
Choose another destination when desired:

```sh
larksctl ui setup /absolute/path/to/LarksUI
```

Open the created `dart_shell` directory—not the repository root—in VSCodium
and start **Attach to Larks live UI**. The included editor profile connects
to the authenticated VM service and requests hot reload when a changed Dart
file is saved. Keeping the editor workspace scoped to the Flutter shell makes
the live-edit boundary explicit: Rust compositor changes still require a
normal build and session restart.

The same automatic setup is available from **Settings → Developer → Create
and start editable UI**. The command-line path remains available from a
terminal or VT even when edited Flutter code cannot render Settings.


## Trust boundary

A custom Flutter shell is trusted session code. It can observe compositor
state and invoke every native action granted by the Larks shell protocol.
Debug mode also exposes a powerful Dart VM service to the local user. Browser
DevTools connects to that service and can perform operations—including
pausing the root isolate—which the supported VSCodium debug-adapter profile
withholds. Neither live development nor DevTools is a sandbox for untrusted
code.

The packaged UI remains the recovery root. `larksctl ui restore` is the
native escape path and does not depend on the custom Flutter UI rendering
successfully. Future custom-bundle activation must still add compatibility
validation, a last-working bundle, startup health confirmation, and bounded
crash-loop recovery.
