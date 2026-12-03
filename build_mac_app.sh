#!/bin/bash
set -euo pipefail

PKG_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(dirname "$PKG_DIR")"
# Optional settings (used by the release build; plain local builds need none of them):
#   OUT_DIR        where Zero Breach.app is written (default: the folder above this one)
#   SIGN_IDENTITY  codesign identity (default "-", a local-only signature)
#   ARCHS          e.g. "arm64 x86_64" for a universal build (default: this Mac's chip)
#   TOOLKIT_DIR    a checkout of Zero-Breach-Toolkit to put inside the app
#   PYTHON_DIR     a folder with arm64/ and x86_64/ Python builds to put inside the app
#   VERSION        version number (default 1.0.0); BUILD_NUMBER (default 1)
OUT_DIR="${OUT_DIR:-$ROOT_DIR}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
APP_DIR="$OUT_DIR/Zero Breach.app"
ARCH_FLAGS=()
for a in ${ARCHS:-}; do ARCH_FLAGS+=(--arch "$a"); done

echo "Building ZeroBreachApp (release)..."
cd "$PKG_DIR"
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product ZeroBreachApp
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --product ZeroBreachGuard

BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"
BIN_PATH="$BIN_DIR/ZeroBreachApp"
GUARD_BIN_PATH="$BIN_DIR/ZeroBreachGuard"
if [ ! -f "$BIN_PATH" ]; then
    echo "Error: compiled binary not found at $BIN_PATH"
    exit 1
fi

echo "Creating Zero Breach.app bundle..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/ZeroBreachApp"
chmod +x "$APP_DIR/Contents/MacOS/ZeroBreachApp"

# Generate native macOS app icon (.icns) using Swift + AppKit
ICONSET_DIR="$PKG_DIR/.build/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" << 'SWIFT'
import AppKit

let outDir = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, name) in sizes {
    let size = NSSize(width: px, height: px)
    let img = NSImage(size: size)
    img.lockFocus()

    let rect = NSRect(origin: .zero, size: size)
    let inset = CGFloat(px) * 0.08
    let rounded = NSBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset),
                               xRadius: CGFloat(px) * 0.22,
                               yRadius: CGFloat(px) * 0.22)
    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.07, green: 0.24, blue: 0.56, alpha: 1.0),
        NSColor(calibratedRed: 0.04, green: 0.54, blue: 0.58, alpha: 1.0)
    ])!
    grad.draw(in: rounded, angle: -45)

    // Shield symbol
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: CGFloat(px) * 0.48, weight: .semibold)
    if let sym = NSImage(systemSymbolName: "shield.lefthalf.filled.badge.checkmark", accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig) {
        let tinted = NSImage(size: sym.size)
        tinted.lockFocus()
        NSColor.white.set()
        let symRect = NSRect(origin: .zero, size: sym.size)
        sym.draw(in: symRect)
        symRect.fill(using: .sourceAtop)
        tinted.unlockFocus()

        let drawRect = NSRect(
            x: (CGFloat(px) - sym.size.width) / 2.0,
            y: (CGFloat(px) - sym.size.height) / 2.0,
            width: sym.size.width,
            height: sym.size.height
        )
        tinted.draw(in: drawRect)
    }

    img.unlockFocus()
    if let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
    }
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$APP_DIR/Contents/Resources/AppIcon.icns"

cat > "$APP_DIR/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>ZeroBreachApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>org.zerobreach.macapp</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Zero Breach</string>
    <key>CFBundleDisplayName</key>
    <string>Zero Breach</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>Zero Breach opens Terminal to guide you through collecting data from an Android phone.</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

# Bundle the background Guard helper as a login item (registered via SMAppService).
GUARD_APP="$APP_DIR/Contents/Library/LoginItems/Zero Breach Guard.app"
mkdir -p "$GUARD_APP/Contents/MacOS" "$GUARD_APP/Contents/Resources"
cp "$GUARD_BIN_PATH" "$GUARD_APP/Contents/MacOS/ZeroBreachGuard"
chmod +x "$GUARD_APP/Contents/MacOS/ZeroBreachGuard"
cp "$APP_DIR/Contents/Resources/AppIcon.icns" "$GUARD_APP/Contents/Resources/AppIcon.icns"
cat > "$GUARD_APP/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>ZeroBreachGuard</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>org.zerobreach.macapp.guard</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Zero Breach Guard</string>
    <key>CFBundleDisplayName</key>
    <string>Zero Breach Guard</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

for plist in "$APP_DIR/Contents/Info.plist" "$GUARD_APP/Contents/Info.plist"; do
    plutil -replace CFBundleShortVersionString -string "$VERSION" "$plist"
    plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$plist"
done

# Put the scanner engine inside the app, with its licence files.
if [ -n "${TOOLKIT_DIR:-}" ]; then
    ENGINE="$APP_DIR/Contents/Resources/Zero-Breach-Toolkit"
    mkdir -p "$ENGINE"
    for item in scan iocs locales third_party docs LICENSE NOTICE PRIVACY.md README.md; do
        cp -R "$TOOLKIT_DIR/$item" "$ENGINE/"
    done
    find "$ENGINE" -name __pycache__ -type d -prune -exec rm -rf {} +
    git -C "$TOOLKIT_DIR" rev-parse HEAD > "$ENGINE/ENGINE_COMMIT"
fi
if [ -n "${PYTHON_DIR:-}" ]; then
    cp -R "$PYTHON_DIR" "$APP_DIR/Contents/Resources/Python"
fi

# Sign inside-out: Python's own files, then the helper, then the main app.
SIGN=(codesign --force --sign "$SIGN_IDENTITY")
[ "$SIGN_IDENTITY" = "-" ] || SIGN+=(--options runtime --timestamp)
if [ -n "${PYTHON_DIR:-}" ]; then
    find "$APP_DIR/Contents/Resources/Python" -type f -print0 | while IFS= read -r -d '' f; do
        if file -b "$f" | grep -q "Mach-O"; then
            "${SIGN[@]}" --entitlements "$PKG_DIR/packaging/python.entitlements" "$f"
        fi
    done
fi
"${SIGN[@]}" "$GUARD_APP"
"${SIGN[@]}" --entitlements "$PKG_DIR/packaging/app.entitlements" "$APP_DIR"
echo "Successfully built: $APP_DIR"
