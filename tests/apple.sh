#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/stackon-apple.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

target=${CARGO_TARGET_DIR:-target}
cargo build --release --locked -p stackon-apple --target-dir "$target"
xcrun --sdk macosx swiftc -target "$(uname -m)-apple-macosx14.0" -swift-version 6 -parse-as-library \
  -module-cache-path "$work/modules" \
  -import-objc-header bindings/apple/include/StackonCore.h \
  apps/apple/Stackon/Engine.swift apps/apple/Stackon/TableStore.swift \
  apps/apple/Stackon/TableAudio.swift tests/apple.swift \
  -L "$target/release" -lstackon_apple -o "$work/apple-tests"
"$work/apple-tests" "$work"
