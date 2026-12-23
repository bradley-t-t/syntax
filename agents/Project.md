# Syntax

A native text editor for the Mac, written in Swift with AppKit. Bundle id `com.taylorurl.Syntax`.

## Where things are

- `project.yml` is the Xcode project. XcodeGen makes `Syntax.xcodeproj` from it, and that file is never committed. New files under `app/` and `resources/` join the target on their own; packages and build settings are added in `project.yml`.
- `app/` is the app. Everything but `SyntaxApp.swift` and `AppDelegate.swift` goes under a layer and a domain folder, such as `app/services/documents/PrintService.swift`.
- A type named `...View` lives under `app/views/`, even when it subclasses `NSTextView`.
- `tool/` is the `syntax` command, copied to `Contents/Helpers/syntax`. Its target is `SyntaxTool`, because `syntax` and `Syntax` are one name to the disk.
- `packages/grammars/` is a local Swift package. Only the app target uses it. `Sources/` and the module folders in it keep their capitals, because Swift finds them by those names.
- `resources/` holds what is bundled and is not code: `Info.plist`, the entitlements, the icon. `resources/queries/<language>/` is copied with its folders.

## Rules

- Keep the deployment target at 27.0, the oldest release the app supports.
- Keep the App Sandbox off: the folder sidebar and the `syntax` command open any path.
- Copy no code from a GPL project: the app is under the MIT license.
- Add the license of each new package or vendored grammar to `resources/Licenses.txt`, which ships in the app.
- The version badges in `README.md` read `project.yml` and `packages/grammars/Package.swift`. After renaming a key either badge reads, change its address in `README.md`.

## Build

```bash
xcodegen generate
xcodebuild -project Syntax.xcodeproj -scheme Syntax -destination 'platform=macOS,arch=arm64' -derivedDataPath build CODE_SIGN_IDENTITY=- build
open build/Build/Products/Debug/Syntax.app
```

`scripts/window-shot.swift` opens a built app, captures its front window to a PNG and quits it:

```bash
swiftc -swift-version 5 -o build/window-shot scripts/window-shot.swift
build/window-shot build/Build/Products/Debug/Syntax.app build/window.png [file ...]
```

## Land

Changes reach `main` by a pull request, squashed to one commit, once `check` and `build` pass.
