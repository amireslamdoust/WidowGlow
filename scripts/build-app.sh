#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="WidowGlow"
BUILD_DIR="$ROOT/.build/app"
APP_DIR="$ROOT/${APP_NAME}.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"

echo "Building universal ${APP_NAME} (arm64 + x86_64)..."
swift build -c release --arch arm64 --arch x86_64 --product WidowGlowApp
swift build -c release --arch arm64 --arch x86_64 --product widowglow-watchdog

BIN=""
for candidate in \
    "$ROOT/.build/apple/Products/Release/WidowGlowApp" \
    "$ROOT/.build/Release/WidowGlowApp"
do
    if [ -x "$candidate" ]; then
        BIN="$candidate"
        break
    fi
done

if [ -z "$BIN" ]; then
    echo "Unable to locate the WidowGlowApp release binary." >&2
    exit 1
fi

rm -rf "$APP_DIR" "$BUILD_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

WATCHDOG=""
for candidate in \
    "$ROOT/.build/apple/Products/Release/widowglow-watchdog" \
    "$ROOT/.build/Release/widowglow-watchdog"
do
    if [ -x "$candidate" ]; then
        WATCHDOG="$candidate"
        break
    fi
done
if [ -n "$WATCHDOG" ]; then
    cp "$WATCHDOG" "$MACOS_DIR/widowglow-watchdog"
    chmod +x "$MACOS_DIR/widowglow-watchdog"
fi
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

if command -v lipo >/dev/null 2>&1; then
    echo "Architectures: $(lipo -archs "$MACOS_DIR/$APP_NAME")"
fi

echo "Built $APP_DIR"
