# Building Larks

Larks supports PC source builds on x86-64 and ARM64 (AArch64). It builds three
runtime components:

- the Rust compositor and native control client in `compositor/`;
- the embedded Flutter shell bundle in `dart_shell/`;
- the standalone Flutter Settings Wayland application in `settings_app/`.

Downloaded toolchains and native build output live outside the checkout by
default. A first bootstrap needs network access; later development builds
reuse the pinned cache.

The native [scene/presentation transfer boundary](GPU_TRANSFER.md) supports
GLES Flutter rendering on a GPU different from the selected KMS output owner.

The turnkey helper and paths below document the current x86-64 reference build.
An ARM64 build uses the same locked Larks, Flutter, and Skia sources with an
architecture-matched Flutter engine and shell bundle; do not reuse the x86-64
engine artifacts on ARM64. First-party ARM64 packages are not published yet.

## Building with your local engine

During development, the Flutter engine is built from the two fork trees as
they are on disk, uncommitted changes included, and the build cache is kept:
only what changed is rebuilt.

| To | Run |
| --- | --- |
| Prepare only the current host's release engine | [Host release engine only](#host-release-engine-only) |
| Build everything: engine, shell, Settings, compositor | `tools/larks-pc build` |
| Build the engine and the shell only | `tools/larks-pc bundle` |
| The same, then reload the shell in the running session | `tools/larks-pc refresh` |
| Deploy everything to a lab host | `tools/larks-lab-deploy USER@HOST` |
| Try an engine change for one login | `tools/larks-pc engine-test-build`, then `engine-test-check` and `engine-test-arm` |

Nothing needs to be committed, locked or checked out first, and no other
source tree is needed. Each build says which trees it used; `+…` is a hash of
their uncommitted changes:

```text
Using the local Flutter and Skia trees as they are on disk:
  Flutter 48e0f675…+40df9477… at /mnt/exty/larks-flutter-fork-3.44.7
  Skia    5b495e3e… at /mnt/exty/larks-skia-fork-3.44.7
```

Not for development:

- `tools/larks-flutter-engine build`, `refresh-metadata` and `verify` use the
  commits pinned in `prebuilt/flutter-engine/SOURCE_LOCK.json`. They are for
  CI and releases.
- The Flutter shell tests (`tools/larks-pc test` and `flutter-test`) run on
  a debug engine from those pinned commits, and need the forks clean at them.
  While the forks are ahead of the lock, test with `sdk-test`, `plugin-check`
  and `compositor-test`.
- Never make a lock-pinned copy of the forks to get around either. A push
  carries everything local, so the complete local combination must be
  validated before pushing, not built implicitly for an engine-only request.

Before pushing, commit in the forks, advance the lock to their HEADs, and run
`tools/larks-flutter-engine refresh-metadata` once
([Pinned Flutter generation](#pinned-flutter-generation)).

### Host release engine only

A local engine update or session-restart preparation defaults to **the
current host's native RELEASE engine only**. Reuse a completed matching
engine and necessary compiler prerequisites rather than rebuilding them.
ARM/cross outputs, debug/profile, development-engine tests, shell/Settings,
compositor, full application/distribution and plugin-kit builds are separate
scopes, not engine prerequisites. `larks-pc build`, `bundle`, and `refresh`,
and `larks-flutter-engine prepare-app-build` prepare broader targets and
must not be used for this request.

On the current x86-64 workstation, the minimal incremental engine command
from the repository root is:

```sh
cache="${LARKS_FLUTTER_ENGINE_CACHE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/larks/flutter-engine}"
flutter="${LARKS_FLUTTER_SOURCE_ROOT:-/mnt/exty/larks-flutter-fork-3.44.7}"
jobs="$(nproc)"; jobs="$((jobs > 4 ? jobs - 4 : 1))"
flock "$cache/build.lock" env \
  PATH="$flutter/engine/src/flutter/third_party/depot_tools:$PATH" \
  DEPOT_TOOLS_UPDATE=0 \
  /usr/bin/ninja -C "$cache/build/out/larks_host_release" \
  -j "$jobs" libflutter_engine.so
```

This selects only the engine target and its actual dependencies. It does not
assemble, install, or activate an application bundle. Use `-n` with Ninja for
a lightweight readiness check when the engine already exists; a matching
`no work to do` result needs no compilation. Coordinate the shared cache
lock with other builds. The command is for this native x86-64 host, not an
instruction to also build ARM; a native ARM host uses its own architecture
mapping from `tools/lib/larks-architecture.sh`.

Before reuse, check the ELF architecture, `args.gn` host/target CPU and
release runtime modes, local SHA-256, and canonical Flutter/Skia source
state, including uncommitted changes. Check graph provenance with
`larks_engine_output_root` from `tools/lib/larks-local-engine.sh`; it must
resolve to the selected canonical Flutter tree's `engine/src`. If the graph
is missing, points elsewhere, or needs new configuration, first run
`tools/larks-flutter-engine prepare-graph`. That generates only the native
release graph, without an engine or application build. Do not switch to
the lock-pinned `build`/`verify` path for a development engine. If a required
host compiler artifact is absent, select its specific release target;
do not rebuild completed compilers or add cross/debug/profile targets.

**Engine ready does not mean gallery/bundle compatible or active.** A shell,
Settings app or selected plugin bundle built against another engine may
still be incompatible. Report its actual next step separately; do not make
extra builds implicit or assume restarting alone fixes it. Reuse existing
safe staging and never truncate an engine mapped by any running process.
Installation/activation must preserve previous versions and rollback backups.
For authorized test-device deployments, follow the
[no automatic rollback policy](../AGENTS.md#test-device-deployment-failures-no-automatic-rollback),
including when service activation fails: report installed/selected/running
state separately, and ask the Doctor before switching back. Local workstation activation still waits at the standard
user-owned session checkpoint. This command neither authorizes a restart/logout
nor arms an isolated engine test.

Plugin-kit preparation is a separate scope, not an engine readiness gate.
For an explicitly requested kit, `prepare-larks-plugin-kit --provenance
development` verifies the canonical native release graph without building it,
and records actual fork revisions, dirty-input hashes and compiler inventory.
Its default `locked-release` mode still requires the source lock and committed
engine checksum. Never change the source lock, spoof metadata, or create a
pinned source projection to prepare a development kit. See
[plugin build-input provenance](PLUGIN_DEVELOPMENT.md#build-input-provenance).

## Quick start

Validate or provision the pinned Flutter SDK and fetch Rust dependencies:

```sh
tools/larks-pc bootstrap
```

Inspect the host, build, and run the test suites:

```sh
tools/larks-pc doctor
tools/larks-pc build
tools/larks-pc test
```

Normal builds include Xwayland. To compile and run a Wayland-only compositor,
set the same switch for the build and session commands:

```sh
LARKS_PC_XWAYLAND=0 tools/larks-pc build
LARKS_PC_XWAYLAND=0 tools/larks-pc session
```

Xwayland is a default Cargo feature. The environment switch builds the
compositor with `--no-default-features --features flutter`, so Smithay's
Xwayland implementation and `x11rb` are absent from the resolved build graph.
A normal binary can instead disable only server startup for one invocation
with `larksd --no-xwayland`.

Validate the Dart-only plugin SDK without building a Flutter development engine:

```sh
tools/larks-pc sdk-test
```

This checks formatting, analysis, and SDK tests with the pinned Dart toolchain.
It is also included in `tools/larks-pc test`.

The Dart suite focuses on wire compatibility, authentication, power actions,
persistence, plugin composition/build/activation, and native geometry authority.
Widget appearance, layout, animation, and per-feature smoke tests are omitted.

Check the Flutter-facing SDK and first-party plugins without building a
development engine:

```sh
tools/larks-pc plugin-check
```

This resolves each package's locked dependencies and checks formatting and static
analysis. The normal release bundle build compiles their shell integration.
It is also included in `tools/larks-pc test`.

Run only the lock-matched Flutter shell tests, optionally forwarding a test
path or other `flutter test` arguments:

```sh
tools/larks-pc flutter-test
tools/larks-pc flutter-test test/platform/larks_wire_test.dart
```

The release compositor is written to:

```text
$XDG_CACHE_HOME/larks/pc-build/rust/release/larksd
```

The matching native control and recovery client is written to:

```text
$XDG_CACHE_HOME/larks/pc-build/rust/release/larksctl
```

The Flutter bundle is written to:

```text
dart_shell/build/linux/x64/release/bundle
```

The Settings application bundle is written to:

```text
settings_app/build/linux/x64/release/bundle
```

Build only that client with `tools/larks-pc settings`.

Set `LARKS_PC_DEPENDENCY_ROOT`, `LARKS_PC_BUILD_ROOT`, or
`LARKS_PC_RUST_TARGET` to place the corresponding caches elsewhere.

## Pinned Flutter generation

The current development generation couples:

- Flutter `3.47.5`;
- the exact Larks Flutter and Skia fork commits in
  `prebuilt/flutter-engine/SOURCE_LOCK.json`;
- upstream Flutter compatibility revision
  `6a19cca56475dbfba1478ee68d7bd0c2ef891da1`;
- Dart `3.13.4`;
- engine artifact revision `af7e796e161ae0bb1ff0758c71a7105418bd9ded`;
- the generated Rust embedder ABI in
  `compositor/flutter-engine/src/sys.rs`.

All downstream Flutter, engine, and Skia changes are commits in the locked
forks. The repository does not reconstruct them from patches.

### Engine source workflow

Local engine development has exactly two editable roots:

```text
/mnt/exty/larks-flutter-fork-3.44.7
/mnt/exty/larks-skia-fork-3.44.7
```

The Flutter tree's `engine/src/flutter/third_party/skia` resolves to the
second root. Edit, format, test, and commit engine source only in those trees.
Set `LARKS_FLUTTER_SOURCE_ROOT` and `LARKS_SKIA_SOURCE_ROOT` together to
relocate them. Local GN and Ninja output lives below
`$LARKS_FLUTTER_ENGINE_CACHE_ROOT/build`; no second local Flutter or Skia
source tree belongs in that cache. An isolated builder without the canonical
pair may retain a detached, lock-pinned source projection. Never patch or
commit such a projection; tooling may replace it.

During development the canonical trees are used as they are on disk
([Building with your local engine](#building-with-your-local-engine)). The
engine built from them is checked against its own checksum
(`libflutter_engine.so.local.sha256`) rather than the committed one. One GN
output serves every build; a build from another tree regenerates it first.

The lock's exact Flutter and Skia commits are the immutable authority for CI
and release builds. Before pushing, commit in the forks and advance the lock
to their HEADs, so that what is pushed is what was tested. CI never inherits
a developer checkout; it validates or provisions a detached projection of the
lock. Only verified artifacts, dependencies, compatible build outputs, and
locked projections may be reused across jobs.

Normal builds consume a locally rebuilt engine staged as
`prebuilt/flutter-engine/linux-x64-release/libflutter_engine.so`. The library
is ignored by Git; its expected checksum, source revisions, build arguments,
licenses, and rebuild instructions remain tracked beside it in
[`BUILD_INFO.md`](../prebuilt/flutter-engine/linux-x64-release/BUILD_INFO.md).
`tools/larks-flutter-engine build` reuses an exact artifact cache hit without
running GN or Ninja. When the source lock or GN arguments change, it retains
compatible mode-specific Ninja outputs for an incremental rebuild. Any
cache-managed source checkout remains build-only. Its only host normalization
fixes Flutter's generated toolchain-job count to the committed value before
regenerating and comparing the complete GN graph. Routine Dart and Rust builds
do not run `bindgen`. Arch packaging uses the verified output selected by that
tool, so the engine package and Larks package always derive from the same
checked input.

For CI and releases there are two deliberately separate commands:

```sh
# Build or reuse the locked engine; an unchanged lock is an exact cache hit.
tools/larks-flutter-engine build

# Run exactly once after deliberately advancing SOURCE_LOCK.json.
tools/larks-flutter-engine refresh-metadata
```

`refresh-metadata` regenerates the release mode's tracked `args.gn` and
canonical checksum, incrementally rebuilds invalidated release targets,
populates the new revision-keyed cache entry, and stages the verified release
engine below `prebuilt/`. Debug and profile modes are included only with the
separately requested `LARKS_FLUTTER_ENGINE_DEVELOPMENT_MODES=1` scope.
Do not invoke the routine `build` command and manually fix successive mode
checksum failures during a lock advance.

During a controlled engine upgrade, regenerate and check the committed
bindings with:

```sh
tools/generate-flutter-embedder-bindings
tools/generate-flutter-embedder-bindings --check
```

## Host requirements

The host needs:

- the Rust toolchain selected by the repository-level `rust-toolchain.toml`;
- `pkg-config`;
- RealtimeKit (`rtkit`) for the compositor's unprivileged high-priority
  scheduling fallback;
- Xwayland, unless building with `LARKS_PC_XWAYLAND=0`;
- the Fontconfig development files used by the Linux engine's system-font
  backend;
- the development libraries used by Smithay's DRM, GBM/EGL, libinput,
  libseat, udev, and libxkbcommon backends.

Only binding regeneration needs Clang and libclang. Run
`tools/larks-pc doctor` for the authoritative check on the current host.
Larks uses lowest-priority `SCHED_RR` only when the inherited host limits let
it keep a non-fatal realtime guard. Otherwise RTKit gives the compositor,
Flutter display, and Flutter raster threads a negative nice value without
changing them to a realtime policy. Larks remains usable with ordinary CPU
scheduling when neither grant is available.

## Local session

Install or remove the development display-manager entry with:

```sh
tools/larks-pc install-session
tools/larks-pc remove-session
```

The packaged session is separate from this development entry. Do not replace
or restart a running compositor implicitly; activate a newly built session
only at an explicit test checkpoint.
