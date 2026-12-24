# Darby Do for iOS

A small iOS and iPadOS app that runs the web game offline in a full-screen
WKWebView. It is meant for private TestFlight builds for family, not for App
Store release.

The web build (`dist/`) is copied into `DarbyDo/web/` and bundled into the app
as a folder. The app serves it from the bundle through a custom URL scheme
(`darbydo://app/index.html`) instead of `file://`, because ES modules, `fetch`,
WebAssembly and the AudioWorklet do not work from `file://` URLs. The scheme
name is the `appURLScheme` constant in `DarbyDo/GameWebView.swift`.

Requirements: Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`), and [Bun](https://bun.sh) if you build the web game
on the Mac.

## 1. Build the web bundle

```bash
./ios/build-web.sh
```

This runs `bun run build` at the repository root and mirrors `dist/` into
`ios/DarbyDo/web/`. If Bun is not installed but `ios/DarbyDo/web/index.html`
already exists (for example, copied from another machine), the script prints a
note and leaves the existing copy alone.

## 2. Generate the Xcode project

```bash
cd ios
xcodegen -q
```

This writes `DarbyDo.xcodeproj` and `DarbyDo/Info.plist`. Both are generated
and ignored by git. Run it again after changing `project.yml`. XcodeGen fails if
`DarbyDo/web` does not exist, so build the web bundle first.

## 3. Run on the simulator

```bash
cd ios
xcodebuild -project DarbyDo.xcodeproj -scheme DarbyDo \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

Or open `DarbyDo.xcodeproj` in Xcode and run it on an iPad simulator. Debug
builds have `isInspectable` turned on, so Safari's Develop menu can attach to
the web view.

## App icon

The icon is `DarbyDo/Assets.xcassets/AppIcon.appiconset/icon-1024.png`, a
1024x1024 PNG with no transparency. It is built from `art/raw/icon.png` by
`uv run tools/art/build.py icon` at the repo root. App Store Connect rejects
uploads whose icon has an alpha channel.

## 4. Archive and upload to TestFlight

Create an App Store Connect API key (Users and Access, Integrations, App Store
Connect API) with the App Manager role and download the `.p8` file. Create the
app record for `com.happycollision.darbydo` in App Store Connect once before the
first upload.

Save this as `ios/ExportOptions.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>destination</key>
  <string>upload</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>teamID</key>
  <string>9BUYLGNR2B</string>
</dict>
</plist>
```

Then, from `ios/`:

```bash
KEY_PATH=/path/to/AuthKey_XXXXXXXXXX.p8
KEY_ID=XXXXXXXXXX
ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx

xcodebuild archive \
  -project DarbyDo.xcodeproj -scheme DarbyDo \
  -destination 'generic/platform=iOS' \
  -archivePath build/DarbyDo.xcarchive \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" \
  -authenticationKeyID "$KEY_ID" \
  -authenticationKeyIssuerID "$ISSUER_ID"

xcodebuild -exportArchive \
  -archivePath build/DarbyDo.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath build/export \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" \
  -authenticationKeyID "$KEY_ID" \
  -authenticationKeyIssuerID "$ISSUER_ID"
```

With `destination` set to `upload`, the export step uploads the build to App
Store Connect. It shows up in TestFlight after processing.

Increase `CURRENT_PROJECT_VERSION` in `project.yml` (and run `xcodegen -q`)
before each new upload, because App Store Connect rejects a build number it has
already seen.

Apple rejects uploads built with a beta version of Xcode, so archive with a
release version of Xcode.

## Notes

- Audio uses the `.ambient` session category, so the ringer switch mutes the
  game and it mixes with other audio.
- If the web content process is killed, the app reloads the page.
