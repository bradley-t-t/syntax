# Syntax

A native text editor for the Mac, written in Swift with AppKit. Bundle id `com.taylorurl.Syntax`.

## Where things are

- `project.yml` is the Xcode project. XcodeGen makes `Syntax.xcodeproj` from it, and that file is never committed. New files under `app/` and `resources/` join the target on their own; packages and build settings are added in `project.yml`.
- `app/` is the app. Everything but `SyntaxApp.swift` and `AppDelegate.swift` goes under a layer and a domain folder, such as `app/services/documents/PrintService.swift`.
- Only a whole screen has a type named `...View`. A piece that one screen uses goes in the `parts/` folder beside that screen, such as `app/views/editors/parts/EditorTextArea.swift`.
- `app/constants/assistants/AssistantProviderConstants.swift` lists the AI services. One that speaks OpenAI's Chat Completions API needs only an entry there; another needs a service that conforms to `AssistantReplying`. What each model lets a user change comes from the service itself where it says so, and from `ModelOptionsConstants.swift` where it does not. Offer only what the service documents, because a setting it does not know makes the whole message fail.
- `ChatHistoryService` keeps each chat as one JSON file in `~/Library/Application Support/com.taylorurl.Syntax/Chats/`. Give a field added to `SavedChat`, `ChatSummary` or `ChatMessage` an optional type, or chats saved by an older version no longer open.
- A theme is an entry in `app/constants/themes/ThemeListConstants.swift`. Its text colors need a contrast of 4.5 on the background, the current line and the selection.
- `tool/` is the `syntax` command, copied to `Contents/Helpers/syntax`. Its target is `SyntaxTool`, because `syntax` and `Syntax` are one name to the disk.
- `packages/grammars/` is a local Swift package. Only the app target uses it. `Sources/` and the module folders in it keep their capitals, because Swift finds them by those names.
- `packages/markdown-editor/` is the editor of a Markdown page, in JavaScript on ProseMirror. A block nobody edits keeps its text in the file to the letter; keep it so. After changing it, run `npm ci` and `npm run build` there, and commit `resources/markdown-editor.js`, which is what ships.
- `resources/` holds what is bundled and is not code: `Info.plist`, the entitlements, the icon. `resources/queries/<language>/` is copied with its folders.

## Rules

- Keep the deployment target at 27.0, the oldest release the app supports.
- Keep the App Sandbox off: the folder sidebar and the `syntax` command open any path.
- Store an API key only in the keychain, through `AssistantKeychainService`. Never write one to the defaults or a log.
- Copy no code from a GPL project: the app is under the MIT license.
- Add the license of each new package or vendored grammar to `resources/Licenses.txt`, which ships in the app.
- The version badges in `README.md` read `project.yml`, `packages/grammars/Package.swift` and `packages/markdown-editor/package.json`. After renaming a key a badge reads, change its address in `README.md`.

## Build

```bash
xcodegen generate
xcodebuild -project Syntax.xcodeproj -scheme Syntax -destination 'platform=macOS,arch=arm64' -derivedDataPath build CODE_SIGN_IDENTITY=- build
open build/Build/Products/Debug/Syntax.app
```

`scripts/WindowShot.swift` opens a built app, captures its front window to a PNG and quits it:

```bash
swiftc -swift-version 5 -o build/WindowShot scripts/WindowShot.swift
build/WindowShot build/Build/Products/Debug/Syntax.app build/window.png [file ...]
```

## Land

Changes reach `main` by a pull request, squashed to one commit, once `check` and `build` pass.

## Release

Raise `MARKETING_VERSION` in `project.yml` to release. `release.yml` builds each version that has no release yet and publishes it from `main`. The download is not notarized, so its notes tell people how to open it.

- Every installed copy looks for a new release every four hours and installs it by itself, through `app/services/updates/`. What is merged with a raised version reaches everyone.
- `release.yml` signs with the certificate in the `SIGNING_CERTIFICATE` secret. An installed copy accepts an update signed with that certificate only, so never replace it. A copy built from source has no certificate and never updates.
- Keep the archive's name, `Syntax-<version>.zip`, and the tag, `v<version>`. Installed copies look for both.

## Contributing

- Open an issue before starting a large change, so its direction is agreed first. A small fix goes straight to a pull request.
- Report a security problem through a [private security advisory](https://github.com/bradley-t-t/syntax/security/advisories/new), never in a public issue. Include what an attacker gains, the versions of Syntax and macOS, and the steps that show it.
- Install XcodeGen with `brew install xcodegen`. Run `xcodegen generate` again after adding, moving or deleting a file.
- Fork, branch from `main`, and keep the pull request to one change.
- Open files in the built app and try what changed, in light and dark mode when it shows on screen.
- Say in the pull request what changed, why and how it was tried, with a screenshot when it shows on screen.
- Contributions are released under the MIT license.
