# Developing Larks plugins

The shell is one program: `dart_shell/lib/main.dart` names the plugins it is
built from, and `plugins/` holds them. This guide covers what a plugin may use.
Follow [AGENTS.md](../AGENTS.md) for execution and session-control rules.

## Integrate functionality through contracts

Use public interfaces from `larks_sdk`, `larks_flutter_sdk`, or a plugin's API
package. Obtain native-backed operations through supplied services; do not import
private shell controllers or duplicate native resource ownership inside a plugin.
Use the shared theme/material/input APIs for shell UI, and dispose subscriptions,
controllers, and other resources through their ordinary widget or owner lifecycle.
Annotations do not arrange cleanup.

### Declare your own position and visibility

Contribute `ShellSurface` from `package:larks_flutter_sdk/surfaces.dart`. The
reference desktop accepts `List<ShellSurface>`; it has no panel slot or clock
special case. Each contribution has a unique stable `id`, a `layer`, a
`place(environment)` method, and a widget `build(context, surface: ...)` method.
For example (inside a `@Plugin()` library, with the usual SDK/Flutter imports):

```dart
@Provides(ShellSurface)
final class MyDesktopWidget implements ShellSurface {
  const MyDesktopWidget();
  String get id => 'my_plugin.desktop_widget';
  ShellSurfaceLayer get layer => ShellSurfaceLayer.desktop;

  ShellSurfacePlacement? place(ShellSurfaceEnvironment env) {
    if (!env.isMainOutput) return null;
    return ShellSurfacePlacement(
      bounds: Rect.fromLTWH(env.workArea.left + 24,
          env.workArea.top + 24, 240, 120),
      visible: !env.locked && !env.wallpaperSelectorVisible,
      occupiesDesktop: true,
    );
  }

  Widget build(BuildContext context, {required ShellSurfaceContext surface}) =>
      const Center(child: Text('My desktop widget'));
}
```

Add `package:larks_flutter_sdk/surfaces.dart#ShellSurface` to advisory `provides`.
Bounds are arbitrary logical rectangles in the Flutter scene, not output-local
coordinates. Use `env.output.logicalRect` for an edge-attached surface or
`env.workArea` to avoid native reserved space. `ShellSurfacePlacement.edgeBounds`
is an optional helper. The host clips each instance to its output; a plugin
can build multiple internal widgets or contribute multiple surfaces. Layer order
is `desktop` (behind windows/previews), `desktopControls` (above the overview
barrier, below application windows), then `aboveWindows`. Security and platform
session overlays always remain above these layers. Within a layer, contribution
order determines painting order; overlapping declarations are not auto-packed.

`place` receives current output geometry, work area, main/default-output selection,
active workspace, fullscreen, overview, show-desktop, wallpaper-selector, lock,
and settings facts. It must be pure. Choose your own output and hide/show policy:
fullscreen is a fact, not a command to hide. Return `null` to opt out of an output
(disposes that instance); return `visible: false` to retain it through a temporary
hide. `occupiesDesktop: true` keeps minimized desktop previews out of its visible
bounds; it does not change native maximized window geometry.

Widgets rebuild with `surface.environment`; `surface.events` broadcasts subsequent
environments asynchronously for timers and side effects. Subscribe once during
widget initialization, use the snapshot for initial state, and cancel on disposal.
The stream belongs to the surface/output instance and closes when it is removed.
Events are distinct environment snapshots: unrelated host rebuilds do not emit
updates. Output values are compared rather than native snapshot identities.
`surface.services` exposes the host's public operations.

The SDK retains temporarily hidden surface state, suppresses input, focus and
semantics immediately, then stops painting/ticking after the fade. Use
`ShellSurfacePresentation.visibleOf(context)` to dismiss owned overlays. Ordinary
surfaces receive the SDK fade. Glass surfaces declare
`fade: ShellSurfaceFade.custom` in their placement and pass
`ShellSurfacePresentation.opacityOf(context)` to `ShellBackdropBlur.opacity` with
`separateChild: true`. This fades glass and foreground separately, preserving the
backdrop. Do not add a second whole-surface fade.

### Authoring, hosting, and temporary popups

Keep plugin imports focused: `surfaces.dart` exposes the contribution contract,
placement/context models, fade presentation, and the types used in their signatures.
`ShellSurface` and `ShellWorkArea` keep their canonical contract identities in that
library, including for manifests. No host widgets are re-exported there.

Root shell authors additionally import `surface_hosting.dart`. Call
`resolveShellSurfaces` once with the selected contributions and output environments,
then feed its immutable entries to `ShellSurfacePlane` for each scene layer. The
host owns retained state, event delivery, clipping and input suppression. Plugins
do not instantiate that lifecycle themselves.

For short-lived menus/dialogs, use `popups.dart`: `ShellPopupHost`,
`shellPopupControllerProvider` and `ShellPopupHandle` manage dismissal, focus and
input lifetimes. They create temporary UI instances, not plugin contributions.
`rendering.dart` contains native-window rendering primitives; `ShellOverlayHost`
from `shell.dart` supplies Flutter's root Overlay. These APIs have separate roles.
Do not add a new host slot for each new desktop widget: contribute a `ShellSurface`.
The specialized `ShellLauncher` remains a launcher-content contract, not a generic
placement API for new UI.

### Reserve space for native windows

Widget placement and native work areas are separate. A plugin needing reserved
space also contributes `ShellWorkArea` and implements
`reserve(ShellLayoutSettings) -> ShellWorkAreaReservation?`. Declare its edge,
total reserved thickness (including any desired window gap), and output names;
return null for no reservation. Hidden edges, nonpositive/invalid thicknesses
are rejected, and output-name lists are copied into immutable storage. Empty
output names use native configured defaults.
Add `package:larks_flutter_sdk/surfaces.dart#ShellWorkArea` to advisory `provides`.

The current native protocol supports **one shared edge/thickness/output selection**,
so `ShellWorkArea` is optional and exclusive. Competing providers are a composition
error; they are never silently discarded. Multiple unreserved UI surfaces are
supported. Different simultaneous native reservations per output/edge require a
future native protocol extension. The reference desktop applies the selected
reservation through the SDK; it does not decide the surface's painted rectangle.

For window UI, subscribe to `services.windows(monitorId)` and use
`activateWindow(id)`, `buildApplicationIcon(context, appId)`, and
`buildWindowPreview(context, id)`. A preview fits live client textures into its
constraints without resizing the client or forwarding pointer input. Overlay a
title and your own activation control in the plugin. Missing textures and local
in-bundle Flutter applications use an icon fallback; do not instantiate another
copy of the application's widget tree. The reference desktop keeps current
workspace and minimized surfaces presentation-visible. Custom shells must also
publish visibility for any native surfaces they show.

For a temporary preview hover effect, call
`services.emphasizeWindow(windowId, monitorId: monitorId)`
and retain its returned release callback. The reference desktop fades other
application windows and their popups on that monitor's current workspace,
leaving the target and other monitors/workspaces at their normal opacity.
Windows pinned to all workspaces participate on their own monitor. Pass the
hosting panel's monitor, not a workspace inferred from a minimized preview.
Its window surface and shadow fade separately so glass keeps its backdrop.
Call the callback on hover exit, popup dismissal, activation and owner disposal;
it is idempotent and cannot cancel a newer owner's request. Keep any hover delay
in the plugin. Emphasis does not focus, raise or unminimize a window. The host
clears it on target closure, activation, workspace/overview changes, Show Desktop,
window switching and locking. Reduced motion and animation scaling are respected.

Window enumeration is not a creation-order guarantee. Retain session-local
ordering in the plugin when focus changes should not reorder controls. Use
`services.applications` for launchable catalog entries, and persist their opaque
`id` when pinning an application. `appId` selects its icon; `windowAppIds` contains
host-provided aliases for matching running windows. Prefer exact app IDs over
aliases and avoid guessing when multiple entries match. Launch a saved entry
with `launchApplication(id, monitorId: ...)`, checking the returned success flag.
An entry may disappear after uninstalling its app; retain enough display metadata
to let the user remove a stale pin. Keep plugin preferences and ordering in the
plugin, and never persist or execute desktop command lines yourself.

Use
`monitorBounds(monitorId)` to constrain overlays to their output rather than the
whole multi-monitor scene. Register interactive overlay bounds with
`ShellInputRegion`. The shared tray accepts an optional `foregroundColor` for
its attention indicator; application-supplied icon colors remain intact.
Subscribe to `trayItemIds` and pass an ordered `itemIds` subset to
`buildSystemTray` when splitting tray icons between inline and overflow areas.
Omitting the subset renders all items; removed IDs are ignored. Keep activation
and context menus in the shared renderer rather than duplicating native handling.

`toggleDesktop()` and `desktopVisible` expose the reference desktop's temporary
reveal mode. It suppresses application painting and input across outputs while
retaining window geometry, stacking, and minimized state. Selecting/launching an
app, switching workspace, or opening overview/window switching exits the mode.
This is presentation state, not a native minimize command; custom desktop scenes
must consume the corresponding presentation and SDK input state too.

If an existing contract cannot express the feature, define a public interface
with `@ExtensionPoint` in an appropriate API package. Choose its cardinality:
`exactlyOne`, `zeroOrOne`, or `zeroOrMore`. Consumers request the interface through
constructor injection, and implementations declare `@Provides` with that type.
The consumer still needs to render or invoke its injected contributions; defining
an interface alone does not integrate behavior into a shell.

Provider selection and constructor wiring happen at build time. The result is one
compiled Flutter shell. Do not introduce runtime plugin scanning, reflection,
dynamic Dart modules, or a registry that decides which plugins to enable.
Ordinary dispatch to already selected handlers is fine.

## Animate without per-frame GPU allocations

A partly transparent `Opacity`, `FadeTransition` or `AnimatedOpacity` usually
renders its subtree into an offscreen layer. Larks reuses that layer while it
slides or changes size slightly, but a layer that keeps growing allocates new
GPU memory at each larger size, about 36 bytes per pixel, or 18 MB for a
640×800 panel. See
[the known issue](KNOWN_ISSUES.md#growing-animated-layers-allocate-gpu-memory)
for the details.

- **Fading in place or sliding is fine.** `Transform.translate` keeps the size,
  and an opacity of exactly 0 or 1 creates no layer.
- **To fade and scale, use `ShellFadeScale`** from
  `package:larks_flutter_sdk/rendering.dart` instead of combining `Opacity` or
  `FadeTransition` with `Transform.scale`, `ScaleTransition` or `AnimatedScale`.
  It renders the content once at its own size and scales the finished image,
  so one layer serves the whole animation:

  ```dart
  AnimatedBuilder(
    animation: reveal,
    child: const MyPanelContent(),
    builder: (context, child) => ShellFadeScale(
      opacity: reveal.value,
      scale: 0.95 + 0.05 * reveal.value,
      child: child!,
    ),
  );
  ```

- **When layout changes the size, fade the paint.** For content in a resizing
  rectangle or a growing clip, multiply the alpha of its colors instead of
  wrapping it in `Opacity`:

  ```dart
  DecoratedBox(
    decoration: BoxDecoration(
      color: colors.surfaceContainer.withValues(alpha: 0.42 * t),
      border: Border.all(
        color: colors.hairline.withValues(alpha: colors.hairline.a * t),
      ),
    ),
  );
  ```

- **Keep glass out of fades and `ShellFadeScale`.** Inside such a layer,
  `ShellBackdropBlur`, other backdrop filters and window surfaces sample the
  layer instead of the scene behind it. A plain `Transform.scale` or
  translation keeps them live; fade those leaves individually.

## Access lower-level platform capabilities

The SDK is the only Larks platform API. Do not depend on `larks_dart_shell`,
import another package's `lib/src`, or copy its bridge/controllers into a plugin.
Planning rejects private SDK imports and old runtime dependencies for every
plugin, including first-party packages. Public `state.dart`, `platform.dart`,
`models.dart`, `rendering.dart`, `input.dart` and `system_services.dart` expose the
same capabilities used by the stock UI.

For example, inside an SDK-bootstrapped `ConsumerWidget`, read
`ref.watch(shellControllerProvider)` for the current window snapshot, use
`ref.read(shellControllerProvider.notifier).closeWindow(window)` for semantic
close, and obtain `ref.read(larksBridgeProvider)` for native operations such as
`configureWindow`, `moveWindowToWorkspace` and output configuration. Use the
shared bridge/provider; creating another embedded bridge would replace native
channel handlers. Import providers from `state.dart` and typed models from
`models.dart`. Configuration and system-service providers preserve their existing
subscription/disposal lifetimes.

Reading `larksBridgeProvider` connects native reply channels immediately.
Display/settings/shortcut providers do not require `shellControllerProvider`.
Window consumers can subscribe to `windowSnapshots`, `windowsChanged` and
`windowActivations`; retain and cancel subscriptions with their owner.
`bridge.start` remains available for callback compatibility.

`ShellState` carries native snapshots, focus and authoritative security state.
Root plugins own their gestures, overlays, keyboard and transition policies;
reference profile/geometry types are internal to `larks_desktop`. Window hosting
widgets accept `contentPadding` for shell-specific in-bundle application insets.
Audio/brightness/screenshot command sends return `void`; native reads and event
streams supply their responses.

Public namespaces use explicit export lists. Import `service_backends.dart` for
backend construction/injection contracts, `lifecycle.dart` for plugin-owned
notifier guards and deferred event dispatch, and `workers.dart` for reusable
background isolates. Raw native codecs and channel definitions live in
`wire.dart`; ordinary operations remain on `platform.dart`'s shared typed bridge.
Implementation reducers, protocol parsers and test helpers are not plugin APIs.

A small component should use its supplied `ShellServices` when possible. A root
plugin implements `ShellApplication` and composes the SDK primitives directly.
It is responsible for its chosen layouts, window decorations, transient UI and
lock presentation. Native authentication/resource ownership remain enforced by
the compositor. See [custom shells](CUSTOM_SHELLS.md) for input, visibility,
lock-frame and lifetime responsibilities. Bootstrap mounts no hidden default UI.

`services.dart` also exposes focused window, application, desktop, workspace,
telemetry, audio, connectivity, media, presentation and tray interfaces. Accept
the smallest capability in your feature constructors/helpers, such as
`ShellWindowServices` for previews
or `ShellMediaServices` for playback controls. The supplied `ShellServices` bundle
implements all of them, so existing plugin calls remain valid.

`ShellAudioServices` supplies output volume and begin/change/commit interactions;
`ShellConnectivityServices` supplies the connected Wi-Fi network and its current
signal strength. `controls.dart` exposes the shared themed `RangeBar`,
`VerticalRangeBar` and `WifiStatusIcon` for consistent desktop/mobile controls.

`rendering.dart` exposes live window surfaces and the native window-plane layer;
`input.dart` exposes input regions, coordinate transforms and visibility layout.
These are low-level APIs: keep published client geometry synchronized with the
painted surfaces. `wire.dart` supplies protocol codecs when working on platform
integration; ordinary UI should prefer typed bridge/controller operations. Use a
prefix for raw wire types because they differ from application models.

SDK assets use `packages/larks_flutter_sdk/...` keys. They are included through
Pub dependencies, so plugins and standalone clients need no runtime asset copies.
New plugin-owned assets belong in that plugin's manifest and package namespace.
For low-level analysis use `tools/larks-pc plugin-check`: upstream Flutter's cached
`dart:ui` declarations do not contain Larks's native window-plane API.

## Make an action available to shortcuts

Implement `ShellAction` as in the example above. A package can contribute multiple
actions, whether or not it provides a visual surface. The reference desktop
receives the generated action list automatically; no per-plugin Rust enum, wire
message, or Settings picker entry is needed.

Use your package name as the action ID prefix and keep IDs stable across releases.
The saved mapping contains the ID, not the class name or localized label. Labels
and descriptions can use localization from `BuildContext`; the provider name
identifies the action's source in Settings. Handlers may return `Future<void>` and
can call plugin-owned controllers or public `context.services` operations. Keep
synchronous work short and handle a nullable `context.monitorId`.

IDs must match `[a-z0-9_]+\.[A-Za-z0-9_.-]+`, be at most 256 ASCII characters,
and be unique in the composition. `native.*` is reserved. Labels and provider
names must be nonempty and at most 256 UTF-8 bytes each; descriptions may be empty
and are limited to 2048 bytes. Text cannot contain control characters. Catalogs
are limited to 256 actions and 128 KiB of JSON.

After enabling and applying the plugin, choose its action under Settings →
Shortcuts → Larks actions and assign a key or supported gesture. Declaring an
action does **not** automatically assign a shortcut or overwrite a user's mapping.
A persisted target has this form:

```json
{"type":"pluginAction","id":"example_plugin.openPowerPreferences"}
```

Disabling the provider removes its action from the available catalog and stops
its saved bindings from dispatching. The bindings remain so enabling the same ID
restores them. Do not add a fallback that invokes disabled plugin functionality.

A custom shell must host its generated action list using the SDK's `shell.dart`
`ShellActionsBinding`, supplying `ShellServices` inside Larks's platform/provider
bootstrap. Mount one catalog owner; publication replaces the complete catalog.
Do not assume an alternative shell consumes a contract merely because a plugin
provides it.

The binding publishes descriptors and routes generation-tagged calls to handlers.
Shell replacement clears old registrations and queued calls. Locked sessions
cannot dispatch plugin actions, and handlers remain subject to native service
policy. Reuse this bridge when adding actions; it does not grant new native
capabilities that the underlying services do not implement.

## Let windows hold desktop pets

Desktop pets are layer surfaces that use the `larks-pet-v1` protocol: the
user can drop one on a window's edge or corner, and the window carries it.
[The protocol](protocol/pet-v1.md) keeps every window's geometry from the
pet's client, but for roughly where a pet lands, which the speed it is
dragged at tells it from version 3. The shell decides which window holds a dragged pet, and a
plugin supplies that rule through the optional, exclusive `ShellPetHolds`
contract (`package:larks_flutter_sdk/pets.dart`).

```dart
@Provides(ShellPetHolds)
final class BottomEdgesOnly implements ShellPetHolds {
  const BottomEdgesOnly();

  @override
  LarksPetHold? holdFor(PetDrag drag) {
    if (!(drag.pet.pet?.accepts(LarksWindowHold.bottom) ?? false)) {
      return null;
    }
    for (final (index, target) in drag.targets.indexed) {
      final frame = target.frame;
      if (!target.holdsPets || frame == null) continue;
      final near = (drag.anchor.dy - frame.bottom).abs() < 24 &&
          drag.anchor.dx >= frame.left &&
          drag.anchor.dx <= frame.right;
      final point = Offset(drag.anchor.dx, frame.bottom);
      if (near && !drag.coveredBefore(index, point) && drag.onScreen(point)) {
        return LarksPetHold(
          windowId: target.window!,
          hold: LarksWindowHold.bottom,
          share: (drag.anchor.dx - frame.left) / frame.width,
        );
      }
    }
    return null;
  }
}
```

- While the user drags a pet, the desktop calls `holdFor` whenever the pet or
  the scene changes.
- `PetDrag.targets` lists what the user sees, front to back.
- Return null to leave the pet free.
- Larks drops a hold the pet does not accept, or one on a window that is
  fullscreen or maximized. It applies the last hold when the user lets go.

What a held pet casts on its window, such as a shadow, comes from the
optional, exclusive `ShellPetShadows` contract. The reference desktop asks it
for each pet stacked above its window, and draws the answer over the pet's
rectangle, under every pet the window holds, clipped to the window's visible
frame. `PetShadow.surface` is the pet's surface as drawn, to shape the
shadow from its pixels; nothing reaches the pet's client.

```dart
@Provides(ShellPetShadows)
final class SoftShadows implements ShellPetShadows {
  const SoftShadows();

  @override
  Widget? shadowFor(PetShadow shadow) => Transform.translate(
    offset: const Offset(0, 3),
    child: ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
      child: ColorFiltered(
        colorFilter: const ColorFilter.mode(Color(0x40000000), BlendMode.srcIn),
        child: shadow.surface,
      ),
    ),
  );
}
```

The built-in `larks_pets` plugin provides the default rule and a contact
shadow. Leave it out of `main.dart` before using another provider of either. The
reference desktop draws held pets with their windows and reports their
on-screen velocity to the pet. A custom shell that hosts pets does that
itself, through `LarksBridge.holdPet` and `LarksBridge.carryPet`.

## Validate changes

```sh
tools/larks-pc plugin-check
```

checks the format and analyzes every plugin; the shell build compiles them in.
