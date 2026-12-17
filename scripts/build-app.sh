#!/bin/bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$PROJECT_ROOT/dist"
APP_PATH="$DIST_DIR/ScreenShift.app"
ICONSET_DIR="$PROJECT_ROOT/.build/ScreenShift.iconset"
MODULE_CACHE_DIR="$PROJECT_ROOT/.build/module-cache"
PACKAGE_CACHE_DIR="$PROJECT_ROOT/.build/cache"

cd "$PROJECT_ROOT"

if [[ "$(uname -s)" != "Darwin" ]]; then
  printf '%s\n' 'ScreenShift must be built on macOS.' >&2
  exit 1
fi

for tool in swift iconutil codesign ditto lipo plutil; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Missing required tool: %s\n' "$tool" >&2
    exit 1
  fi
done

# Keep toolchain caches inside the project, including when run in a sandbox.
mkdir -p "$MODULE_CACHE_DIR" "$PACKAGE_CACHE_DIR"
export CLANG_MODULE_CACHE_PATH="$MODULE_CACHE_DIR"

# Separate SwiftPM builds also work with Command Line Tools alone; a multi-arch
# SwiftPM invocation can require Xcode's xcbuild. This project has no dependencies.
# --disable-sandbox only disables SwiftPM's nested manifest sandbox.
BUILD_OPTIONS=(--disable-sandbox --cache-path "$PACKAGE_CACHE_DIR" --configuration release)
BINARY_SLICES=()
for ARCH in arm64 x86_64; do
  SCRATCH_DIR="$PROJECT_ROOT/.build/$ARCH"
  swift build "${BUILD_OPTIONS[@]}" --scratch-path "$SCRATCH_DIR" --arch "$ARCH" --product ScreenShift
  BIN_DIR="$(swift build "${BUILD_OPTIONS[@]}" --scratch-path "$SCRATCH_DIR" --arch "$ARCH" --show-bin-path)"
  BINARY_SLICES+=("$BIN_DIR/ScreenShift")
done

# Only remove generated files inside this project's dist directory.
mkdir -p "$DIST_DIR"
rm -rf "$APP_PATH" "$ICONSET_DIR"
mkdir -p "$APP_PATH/Contents/MacOS" "$APP_PATH/Contents/Resources" "$ICONSET_DIR"
lipo -create "${BINARY_SLICES[@]}" -output "$APP_PATH/Contents/MacOS/ScreenShift"
chmod 755 "$APP_PATH/Contents/MacOS/ScreenShift"
cp "$PROJECT_ROOT/Resources/Info.plist" "$APP_PATH/Contents/Info.plist"
plutil -lint "$APP_PATH/Contents/Info.plist"

swift -module-cache-path "$MODULE_CACHE_DIR" "$PROJECT_ROOT/scripts/make-icon.swift" "$ICONSET_DIR"
iconutil --convert icns --output "$APP_PATH/Contents/Resources/AppIcon.icns" "$ICONSET_DIR"

# Ad-hoc signing is local integrity signing, not Developer ID or notarization.
codesign --force --sign - "$APP_PATH"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
lipo "$APP_PATH/Contents/MacOS/ScreenShift" -verify_arch arm64 x86_64

ZIP_PATH="$DIST_DIR/ScreenShift-macOS-universal.zip"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"

printf '\nBuilt: %s\nArchive: %s\n' "$APP_PATH" "$ZIP_PATH"
