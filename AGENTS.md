# AGENTS.md

This file contains repository-specific guidance for coding agents working on Beacon.

Read [`CONTRIBUTING.md`](CONTRIBUTING.md) as well. It is the source of truth for branch names, commit messages, scopes, pull request titles, and the test commands, and it applies to agents exactly as it applies to human contributors.

## Project overview

Beacon is a native macOS application launcher written in Swift with SwiftUI and AppKit. It runs as a menu-bar accessory, presents a floating launcher panel, indexes local applications, registers a global keyboard shortcut, and opens the selected application or destination.

The project intentionally has no third-party dependencies.

## Requirements

- macOS 26.0 or later
- Xcode 26 or later
- Use the `Beacon` scheme in `Beacon.xcodeproj`

## Architecture

The code is organized in vertical slices: everything a feature needs, from its logic to its launcher results and settings section, is in its folder.

- `Beacon/App/`: the entry point, `AppDelegate`, and `AppDependencies`, the only place that creates services and connects them
- `Beacon/Features/Launcher/`: `LauncherModel` (query, open page, selection, and running results, split by topic into `LauncherModel+….swift`), `LauncherSearch` (the results of each page), search ranking, favorites, the panel, and the launcher's views
- `Beacon/Features/Applications/`: finding and indexing installed applications
- `Beacon/Features/Calculator/`: arithmetic, currency conversion, and exchange rates
- `Beacon/Features/Clipboard/`: recording texts and images, skipping private items, and saving the clipboard history encrypted (`ClipboardStore`) with a key from the keychain (`ClipboardKey`); after an update, the replaced version sends the key to the new one (`ClipboardKeyHandover`), because the keychain gives a key only to the version that added it. Tests must use `InMemoryClipboardKeychain`
- `Beacon/Features/Terminal/`: the person's shell on the launcher's terminal page: its process in a pseudo-terminal, the parser, the screen that its output changes, and the grid of cells in it (`TerminalParser`, `TerminalScreen`, `TerminalGrid`), the visible and selected lines (`TerminalViewport`), the view that turns events into input (`TerminalScreenView`), and what draws the lines (`TerminalRenderer`); also the commands that the person saved to run them from the launcher; extensions must never reach any of it
- `Beacon/Features/Extensions/`: extension manifests, installing from `dhkey/beacon-extensions`, the JavaScriptCore runtime with its host API, and the permissions that limit what extensions read and open
- `Beacon/Features/Shortcuts/`: the global shortcut, its registration, and its recorder
- `Beacon/Features/Appearance/`: the theme and its picker
- `Beacon/Features/Updates/`: checking GitHub Releases, verifying and installing updates, and relaunching
- `Beacon/Features/LoginItem/`: opening Beacon at login, which macOS stores and the person can also change in System Settings
- `Beacon/Features/Setup/`: the questions on the first launch; until they are answered, `AppDelegate` starts neither the clipboard history nor the update checks
- `Beacon/Features/Settings/`: the settings window, its layout, and the sections that belong to no single feature
- `Beacon/Shared/`: the palette, font, and controls, `FloatingPanel`, which the launcher and the settings are shown in, `Workspace`, which wraps `NSWorkspace`, and `KeyCode` and other small helpers that several features use
- `BeaconTests/`: unit tests using Swift Testing, in the same folders as the features; `Support/` has shared helpers
- `BeaconUITests/`: UI test target
- `.github/workflows/build-and-release.yml`: CI tests, builds, the Release Please pull request, and signing and publishing the release when that pull request is merged
- `scripts/`: `update-key.swift` creates the backup update signing key and signs with it when CI cannot sign a release; only the maintainer runs it
- `release-please-config.json`, `.release-please-manifest.json`: Release Please settings and the last released version; Release Please updates the manifest and `CHANGELOG.md`

How the parts work together:

- A feature describes what it offers as `LauncherResult`s. To add one, create its results in the feature's folder, add a `LauncherTarget` case for what running it does, and handle that case in `LauncherModel+Running.swift`; results for the home page also go into `LauncherSearch`. What else can be done with a result is a `ResultOption`, listed by ⌘K: create the options next to the results and return them from `LauncherModel.options(for:)`.
- Types receive their dependencies in `init` and do not reach for other services themselves. Create new services in `AppDependencies`.
- Tests build a launcher with `LauncherModel(defaults:…)` from `BeaconTests/Support` and replace only the services they are about. `WorkspaceSpy` records what would be opened.

## Working rules

- Read the relevant implementation and tests before changing behavior.
- Name branches, commits, and pull requests as `CONTRIBUTING.md` specifies: `feat/theme-settings`, `feat(settings): add theme setting with light and dark appearances`.
- Keep changes focused and preserve unrelated user modifications in the worktree.
- Follow the style of the surrounding Swift code; keep to the architecture above, and do not add a package or dependency unless the task requires it.
- Do not write comments by default. Never restate what the code, a name, or a type already says, and do not add file headers or a doc comment to every declaration. Comment only in rare cases, when the reason cannot be seen in the code: a workaround for macOS behavior, a security constraint, a protocol code, or an invariant that is easy to break. Prefer a clearer name to a comment.
- Keep UI-bound mutable state and AppKit interactions on `@MainActor`.
- Keep slow filesystem discovery and extension scripts away from the main actor.
- Keep the extension host API in `ExtensionRuntime.swift` small and read-only, and check every path and address that a script supplies with `ExtensionAccess`. Scripts reach the network only through `ExtensionSender`, which posts to the addresses that the person entered in `ExtensionSettings`, and never see those addresses or the secrets sent with them. Beacon must not know anything about a particular extension. Document any change to it in the `dhkey/extensions` CONTRIBUTING guide, and keep the rules in `ExtensionPermissions.swift` the same as in its `scripts/validate.mjs`.
- Preserve keyboard-first behavior: arrow-key navigation, Return to launch, Escape to dismiss, and the configurable global shortcut.
- Preserve accessibility labels and identifiers when changing interactive UI.
- Add or update tests for search normalization, ranking, selection, persistence, and other testable behavior changes.
- Do not edit or commit `xcuserdata`, DerivedData, build products, or generated release packages.
- Do not change signing, entitlements, the deployment target, bundle identifiers, or release behavior unless explicitly requested.
- Do not create or push tags or publish a GitHub Release unless explicitly requested.
- Never create, read, or print the real update signing keys. Only the publishing step in CI may use the `UPDATE_SIGNING_KEY` secret, and the backup key never leaves the maintainer's keychain. Tests use throwaway keys.
- Pin GitHub Actions to a full commit SHA with the version in a comment.

## Build and test

Run the unit tests used by CI:

```sh
xcodebuild test \
  -project Beacon.xcodeproj \
  -scheme Beacon \
  -destination 'platform=macOS' \
  -derivedDataPath test-build \
  -only-testing:BeaconTests \
  CODE_SIGNING_ALLOWED=NO
```

Run all configured tests when a change affects user-interface behavior:

```sh
xcodebuild test \
  -project Beacon.xcodeproj \
  -scheme Beacon \
  -destination 'platform=macOS'
```

For UI changes, also launch the app and manually verify the affected flow when the environment permits it.

## Before handing off

- Review `git diff` and ensure only intended files changed.
- Delete every comment that the diff adds unless it is one of the rare cases above.
- Run `git diff --check`.
- Run the most relevant tests, or clearly state why they could not be run.
- Summarize the behavior changed and the verification performed.
