#!/bin/bash

APP_NAME="MiddleTap"
APP_DIR="/Users/pratham.r/.gemini/antigravity/scratch/MiddleTap/$APP_NAME.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

# 1. Create Structure
mkdir -p "$MACOS"
mkdir -p "$RESOURCES"

# 2. Copy Logic
cp "/Users/pratham.r/.gemini/antigravity/scratch/MiddleTap/MiddleTapApp.py" "$RESOURCES/MiddleTapApp.py"

# 3. Create Launch Executable
cp "MiddleTapBinary" "$MACOS/MiddleTap"
chmod +x "$MACOS/MiddleTap"

# 4. Create Info.plist
cat << EOF > "$CONTENTS/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>MiddleTap</string>
    <key>CFBundleIdentifier</key>
    <string>com.user.middletap</string>
    <key>CFBundleName</key>
    <string>MiddleTap</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
</dict>
</plist>
EOF

# 5. Handle Icon
if [ -f "$RESOURCES/AppIcon.png" ]; then
    echo "Using existing icon."
else
    # Try to find it in the current directory if it was there
    cp "AppIcon.png" "$RESOURCES/AppIcon.png" 2>/dev/null || echo "Icon not found, skipping."
fi

echo "MiddleTap.app has been rebuilt in $APP_DIR"
echo "You can now drag it to your Applications folder."
