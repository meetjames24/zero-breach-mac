#!/bin/bash
set -euo pipefail

PKG_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(dirname "$PKG_DIR")"
APP_DIR="$ROOT_DIR/Zero Breach.app"

echo "Building ZeroBreachApp (release)..."
cd "$PKG_DIR"
swift build -c release --product ZeroBreachApp
swift build -c release --product ZeroBreachGuard

BIN_PATH="$PKG_DIR/.build/release/ZeroBreachApp"
GUARD_BIN_PATH="$PKG_DIR/.build/release/ZeroBreachGuard"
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

# Sign inside-out: helper first, then the main app.
codesign --force --sign - "$GUARD_APP"
codesign --force --sign - "$APP_DIR"
echo "Successfully built: $APP_DIR"
