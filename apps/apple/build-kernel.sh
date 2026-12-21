#!/bin/sh
set -eu
cd "$SRCROOT/../.."
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"
case "$PLATFORM_NAME" in
  iphoneos) triple=aarch64-apple-ios ;;
  iphonesimulator) triple=aarch64-apple-ios-sim ;;
  macosx) triple=aarch64-apple-darwin ;;
  *) echo "Unsupported target: $PLATFORM_NAME" >&2; exit 1 ;;
esac
# Host build scripts need the macOS SDK, even for device targets.
unset SDKROOT
# Xcode's strip can misalign the LINKEDIT section of host proc macros.
# Keep those build tools intact. The linked app still uses the release profile.
export CARGO_PROFILE_RELEASE_BUILD_OVERRIDE_STRIP=none
export CARGO_TARGET_DIR="$PROJECT_TEMP_DIR/StackonRust"
cargo build --locked --release --target "$triple" -p stackon-apple
cp "$CARGO_TARGET_DIR/$triple/release/libstackon_apple.a" "$BUILT_PRODUCTS_DIR/"
