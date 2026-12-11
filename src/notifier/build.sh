#!/bin/zsh
# Builds "Claude Tunnel.app" (notifications and the "What goes through the tunnel" window, claude-tunnel icon) into DEST_DIR.
#   src/notifier/build.sh DEST_DIR
# Needs swiftc (Xcode Command Line Tools, which Homebrew already installs). Exit 1 if it cannot build;
# notify.sh then falls back to plain osascript notifications.
set -e
R=${0:A:h:h:h}; DEST=${1:?usage: build.sh DEST_DIR}; APP="$DEST/Claude Tunnel.app"
command -v swiftc >/dev/null || { print -u2 "swiftc not found"; exit 1; }
T=$(mktemp -d); trap 'rm -rf $T' EXIT
mkdir -p "$T/Claude Tunnel.app/Contents/MacOS" "$T/Claude Tunnel.app/Contents/Resources"
swiftc -O -target $(uname -m)-apple-macos11 -o "$T/Claude Tunnel.app/Contents/MacOS/claude-tunnel-notify" \
  $R/src/notifier/main.swift $R/src/notifier/AppsWindow.swift 2>$T/err || { cat $T/err >&2; exit 1; }
cp $R/assets/ClaudeTunnel.icns "$T/Claude Tunnel.app/Contents/Resources/"
cat > "$T/Claude Tunnel.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.naletchik.claude-tunnel</string>
  <key>CFBundleName</key><string>Claude Tunnel</string>
  <key>CFBundleDisplayName</key><string>Claude Tunnel</string>
  <key>CFBundleExecutable</key><string>claude-tunnel-notify</string>
  <key>CFBundleIconFile</key><string>ClaudeTunnel</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$T/Claude Tunnel.app" 2>/dev/null
mkdir -p "$DEST"; rm -rf "$APP"; mv "$T/Claude Tunnel.app" "$APP"
# make Notification Center pick up the name and icon right away
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" 2>/dev/null || true
