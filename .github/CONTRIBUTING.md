# Contributing to Syntax

Bug reports, ideas and pull requests are welcome.

## Report a bug or suggest a change

- Search the [open issues](https://github.com/bradley-t-t/syntax/issues) first, then [open a new one](https://github.com/bradley-t-t/syntax/issues/new/choose).
- Open an issue before starting a large change, so its direction is agreed before the work is done. A small fix can go straight to a pull request.
- Report a security problem privately, as [SECURITY.md](SECURITY.md) says.

## Set up

A Mac with Apple silicon, on the macOS version in the README or later, with the Xcode and XcodeGen versions listed there.

```bash
brew install xcodegen
git clone https://github.com/<your account>/syntax.git
cd syntax
xcodegen generate
open Syntax.xcodeproj
```

Run the `Syntax` scheme in Xcode, or build from the command line:

```bash
xcodebuild -project Syntax.xcodeproj -scheme Syntax -destination 'platform=macOS,arch=arm64' -derivedDataPath build CODE_SIGN_IDENTITY=- build
open build/Build/Products/Debug/Syntax.app
```

- Edit `project.yml`, never `Syntax.xcodeproj`: the project file is generated and is not committed.
- Run `xcodegen generate` again after adding, moving or deleting a file.

## Write the change

- Read [agents/Project.md](../agents/Project.md) for where each kind of file goes and the rules that hold everywhere.
- Name each file in PascalCase for the type in it, with acronyms in capitals: `MarkdownRenderService.swift`.
- Put code under its layer (`models`, `services`, `utils`, `views`, `constants`), then a folder for its subject: `app/services/previews/`.
- Write a comment only for a reason the code cannot show.
- Use only code whose license allows it in an MIT project, which rules out the GPL. Add the license of any new package to `resources/Licenses.txt`.

## Open a pull request

1. Fork the repository and branch from `main`.
2. Keep the pull request to one change.
3. Open files in the built app and try what changed, in light and dark mode when it shows on screen.
4. Say what changed, why, and how it was tried. Add a screenshot when it shows on screen.
5. Wait for `check` and `build` to pass. A maintainer reviews it and squashes it into one commit on `main`.

Contributions are released under the [MIT License](../LICENSE).

## Conduct

Be respectful and keep discussion on the work. Harassment, insults and personal attacks are removed, and repeating them ends access to the project.
