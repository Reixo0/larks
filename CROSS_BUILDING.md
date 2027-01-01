### 1. Install prerequisites

On the x86-64 build machine, install:

- Git, jq, Ninja, pkg-config and Rustup
- aarch64-linux-gnu-gcc, g++ and ar
- The host dependencies listed in docs/BUILDING.md
- An ARM64 sysroot containing development libraries for DRM, EGL, GBM, libinput, libseat, udev, libxkbcommon, Fontconfig and GTK 3

Clone Larks:

git clone https://github.com/Reixo0/larks.git
cd larks

### 2. Configure the build

Choose the sysroot and job count:

export TARGET_SYSROOT=/absolute/path/to/aarch64-linux-sysroot
export LARKS_BUILD_JOBS=6

export LARKS_USER_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/larks"
export LARKS_PC_DEPENDENCY_ROOT="$LARKS_USER_CACHE/pc-dependencies"
export LARKS_FLUTTER_ENGINE_CACHE_ROOT="$LARKS_USER_CACHE/flutter-engine"

mkdir -p "$LARKS_USER_CACHE"
export LARKS_CROSS_WORK
LARKS_CROSS_WORK="$(mktemp -d "$LARKS_USER_CACHE/cross-linux-arm64.XXXXXX")"

The sysroot must match the target device’s libc and libraries. An Android/NDK sysroot will not work.

### 3. Download the locked dependencies

tools/larks-pc bootstrap
tools/larks-flutter-engine prepare-app-build
rustup target add aarch64-unknown-linux-gnu

The first run needs network access. These commands use the Flutter and Skia revisions locked by prebuilt/flutter-engine/SOURCE_LOCK.json.

### 4. Build the ARM64 Flutter engine

export LARKS_ENGINE_SOURCE="$LARKS_FLUTTER_ENGINE_CACHE_ROOT/checkout/engine/src"
export LARKS_HOST_ENGINE_OUT="$LARKS_FLUTTER_ENGINE_CACHE_ROOT/build/out/larks_host_release"
export LARKS_ARM_ENGINE_ROOT="$LARKS_FLUTTER_ENGINE_CACHE_ROOT/build-arm64"
export LARKS_ARM_ENGINE_OUT="$LARKS_ARM_ENGINE_ROOT/out/larks_linux_arm64_release"
export LARKS_DEPOT_TOOLS="$LARKS_ENGINE_SOURCE/flutter/third_party/depot_tools"

test -d "$LARKS_ENGINE_SOURCE"
test -d "$LARKS_HOST_ENGINE_OUT"

(
    cd "$LARKS_ENGINE_SOURCE"

    PATH="$LARKS_DEPOT_TOOLS/.cipd_bin:$LARKS_DEPOT_TOOLS:$PATH" \
    DEPOT_TOOLS_UPDATE=0 \
    VPYTHON_VIRTUALENV_ROOT="$LARKS_FLUTTER_ENGINE_CACHE_ROOT/vpython" \
    ./flutter/tools/gn \
        --runtime-mode=release \
        --linux \
        --linux-cpu=arm64 \
        --enable-fontconfig \
        --out-dir="$LARKS_ARM_ENGINE_ROOT" \
        --target-dir=larks_linux_arm64_release

    PATH="$LARKS_DEPOT_TOOLS/.cipd_bin:$LARKS_DEPOT_TOOLS:$PATH" \
    DEPOT_TOOLS_UPDATE=0 \
    VPYTHON_VIRTUALENV_ROOT="$LARKS_FLUTTER_ENGINE_CACHE_ROOT/vpython" \
    /usr/bin/ninja \
        -C "$LARKS_ARM_ENGINE_OUT" \
        -j "$LARKS_BUILD_JOBS" \
        libflutter_engine.so \
        libflutter_linux_gtk.so \
        clang_x64/gen_snapshot \
        flutter_patched_sdk \
        flutter/shell/platform/linux:publish_headers_linux
)

Confirm the result:

file "$LARKS_ARM_ENGINE_OUT/libflutter_engine.so"
file "$LARKS_ARM_ENGINE_OUT/clang_x64/gen_snapshot"

The engine must report ARM aarch64. clang_x64/gen_snapshot must report x86-64 because it runs on the build machine while generating ARM64 AOT code.

### 5. Create the Flutter cross-build view

export LARKS_ENGINE_VIEW="$LARKS_CROSS_WORK/engine-view"
export LARKS_ARM_ENGINE_VIEW="$LARKS_ENGINE_VIEW/out/larks_linux_arm64_release"

mkdir -p "$LARKS_ENGINE_VIEW/out" "$LARKS_ARM_ENGINE_VIEW"

ln -s "$LARKS_ENGINE_SOURCE/flutter" "$LARKS_ENGINE_VIEW/flutter"
ln -s "$LARKS_HOST_ENGINE_OUT" \
    "$LARKS_ENGINE_VIEW/out/larks_host_release"

for path in "$LARKS_ARM_ENGINE_OUT"/*; do
    name="${path##*/}"
    test "$name" = gen_snapshot && continue
    ln -s "$path" "$LARKS_ARM_ENGINE_VIEW/$name"
done

ln -s "$LARKS_ARM_ENGINE_OUT/clang_x64/gen_snapshot" \
    "$LARKS_ARM_ENGINE_VIEW/gen_snapshot"

### 6. Build the ARM64 shell

export LARKS_FLUTTER="$LARKS_PC_DEPENDENCY_ROOT/flutter/bin/flutter"
export LARKS_SHELL_ASSEMBLY="$LARKS_CROSS_WORK/shell-assembly"

(
    cd dart_shell

    "$LARKS_FLUTTER" pub get

    "$LARKS_FLUTTER" assemble \
        --local-engine-src-path="$LARKS_ENGINE_VIEW" \
        --local-engine=larks_linux_arm64_release \
        --local-engine-host=larks_host_release \
        --suppress-analytics \
        --resource-pool-size="$LARKS_BUILD_JOBS" \
        --output="$LARKS_SHELL_ASSEMBLY" \
        -dTargetFile=lib/main.dart \
        -dBuildMode=release \
        -dTargetPlatform=linux-arm64 \
        -dDartObfuscation=false \
        -dTrackWidgetCreation=true \
        -dTreeShakeIcons=true \
        release_bundle_linux-arm64_assets
)

Verify the AOT library:

file "$LARKS_SHELL_ASSEMBLY/lib/libapp.so"

It must report ARM aarch64.

### 7. Cross-build the Rust compositor

Configure Cargo and pkg-config:

export PKG_CONFIG_ALLOW_CROSS=1
export PKG_CONFIG_SYSROOT_DIR="$TARGET_SYSROOT"
export PKG_CONFIG_LIBDIR="$TARGET_SYSROOT/usr/lib/pkgconfig:$TARGET_SYSROOT/usr/lib/aarch64-linux-gnu/pkgconfig:$TARGET_SYSROOT/usr/lib64/pkgconfig:$TARGET_SYSROOT/usr/share/pkgconfig"

export CC_aarch64_unknown_linux_gnu=aarch64-linux-gnu-gcc
export CXX_aarch64_unknown_linux_gnu=aarch64-linux-gnu-g++
export AR_aarch64_unknown_linux_gnu=aarch64-linux-gnu-ar
export CFLAGS_aarch64_unknown_linux_gnu="--sysroot=$TARGET_SYSROOT"
export CXXFLAGS_aarch64_unknown_linux_gnu="--sysroot=$TARGET_SYSROOT"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER=aarch64-linux-gnu-gcc
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_RUSTFLAGS="-C link-arg=--sysroot=$TARGET_SYSROOT -C link-arg=-Wl,-rpath-link,$TARGET_SYSROOT/usr/lib -C link-arg=-Wl,-rpath-link,$TARGET_SYSROOT/lib"
export CARGO_TARGET_DIR="$LARKS_CROSS_WORK/rust"
export CARGO_NET_OFFLINE=true

Check the target dependencies:

pkg-config --exists libdrm gbm egl libinput libseat libudev xkbcommon

Build:

(
    cd compositor

    cargo build \
        --locked \
        --offline \
        --release \
        --target aarch64-unknown-linux-gnu \
        --features flutter \
        --bin larksd \
        --bin larksctl \
        --jobs "$LARKS_BUILD_JOBS"

    cargo build \
        --locked \
        --offline \
        --release \
        --target aarch64-unknown-linux-gnu \
        -p larks-portal \
        --jobs "$LARKS_BUILD_JOBS"
)

### 8. Assemble the deployable payload

export LARKS_PAYLOAD="$LARKS_CROSS_WORK/payload"
export LARKS_RUST_RELEASE="$CARGO_TARGET_DIR/aarch64-unknown-linux-gnu/release"

install -d \
    "$LARKS_PAYLOAD/bin" \
    "$LARKS_PAYLOAD/bundle/lib" \
    "$LARKS_PAYLOAD/bundle/data/flutter_assets"

install -m755 "$LARKS_RUST_RELEASE/larksd" \
    "$LARKS_PAYLOAD/bin/larksd"
install -m755 "$LARKS_RUST_RELEASE/larksctl" \
    "$LARKS_PAYLOAD/bin/larksctl"
install -m755 "$LARKS_RUST_RELEASE/larks-portal" \
    "$LARKS_PAYLOAD/bin/larks-portal"

install -m755 "$LARKS_ARM_ENGINE_OUT/libflutter_engine.so" \
    "$LARKS_PAYLOAD/bundle/lib/libflutter_engine.so"
install -m755 "$LARKS_SHELL_ASSEMBLY/lib/libapp.so" \
    "$LARKS_PAYLOAD/bundle/lib/libapp.so"
install -m644 "$LARKS_ARM_ENGINE_OUT/icudtl.dat" \
    "$LARKS_PAYLOAD/bundle/data/icudtl.dat"

cp -a "$LARKS_SHELL_ASSEMBLY/flutter_assets/." \
    "$LARKS_PAYLOAD/bundle/data/flutter_assets/"

install -m644 dev/larks-outputs.conf \
    "$LARKS_PAYLOAD/outputs.conf"

Verify every native artifact:

file \
    "$LARKS_PAYLOAD/bin/larksd" \
    "$LARKS_PAYLOAD/bin/larksctl" \
    "$LARKS_PAYLOAD/bin/larks-portal" \
    "$LARKS_PAYLOAD/bundle/lib/libflutter_engine.so" \
    "$LARKS_PAYLOAD/bundle/lib/libapp.so"

Every file must report ARM aarch64.

Create the archive:

(
    cd "$LARKS_PAYLOAD"
    find bin bundle -type f -print0 |
        sort -z |
        xargs -0 sha256sum > SHA256SUMS
)

tar -C "$LARKS_CROSS_WORK" \
    -czf "$LARKS_CROSS_WORK/larks-linux-arm64.tar.gz" \
    payload

printf 'Finished: %s\n' \
    "$LARKS_CROSS_WORK/larks-linux-arm64.tar.gz"

### 9. Start it on the device

After installing the target runtime dependencies and extracting the payload:

cd /path/to/payload
sha256sum -c SHA256SUMS

export LARKS_SHELL_PROFILE=mobile

bin/larksd \
    --device /dev/dri/card0 \
    --output-config outputs.conf \
    --wayland \
    --flutter-bundle bundle

If rendering uses a separate DRM render node, add:

--render-device /dev/dri/renderD128

The compositor must be launched from a proper seat/VT environment with access to DRM, input devices and the system services Larks uses.