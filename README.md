# Beacon

Beacon is a fast, native application launcher for macOS. Open it from anywhere with a global keyboard shortcut, search installed apps and common destinations, then press Return to launch the selected result.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/launcher-dark.png">
  <img src="docs/images/launcher-light.png" width="720" alt="Beacon launcher with favorite apps and commands">
</picture>

## Features

- Native SwiftUI and AppKit interface in a flat, monospaced, terminal-inspired style
- Light and dark appearances that can follow the system
- Global launcher shortcut (`⌥ Space` by default), including double-tap modifier support
- Search across system and user Applications folders
- Case-insensitive, diacritic-insensitive fuzzy matching
- Quick access to Applications
- Calculator and currency conversion, such as `2+2` or `2$ in uah`, in any language
- Clipboard history for the last 100 texts you copied
- Web search fallback in the default browser
- Extensions managed from the launcher, such as opening recent Visual Studio Code projects
- Keyboard navigation with the arrow keys and Return
- Favorites that you can add, remove, and rearrange from the keyboard
- Configurable global shortcut
- Update notices in the launcher, or automatic updates from GitHub Releases
- Menu-bar operation with no Dock icon

## Requirements

- macOS 26.0 or later
- Xcode 26 or later

## Build and run

1. Clone the repository:

   ```sh
   git clone https://github.com/dhkey/Beacon.git
   cd Beacon
   ```

2. Open `Beacon.xcodeproj` in Xcode.
3. Select the **Beacon** scheme and run the project.

You can also build from the command line:

```sh
xcodebuild -project Beacon.xcodeproj -scheme Beacon -configuration Debug build
```

## Releases

GitHub Actions runs the unit tests on every pull request to `master`, and tests and builds every push to it. [Release Please](https://github.com/googleapis/release-please) collects the changes merged since the last release in a release pull request that updates the version and `CHANGELOG.md`. Merging that pull request publishes a GitHub Release containing universal DMG, PKG, and ZIP packages.

### How the version is chosen

Release Please reads the Conventional Commits messages merged since the latest release. Because pull requests are squash-merged, these are the pull request titles:

| Commits since the last release | Next version |
| --- | --- |
| `type!:` in a title, or a `BREAKING CHANGE:` footer | major, for example `v1.2.0` → `v2.0.0` |
| `feat` | minor, for example `v1.2.0` → `v1.3.0` |
| `fix` or `perf` | patch, for example `v1.2.0` → `v1.2.1` |
| only `docs`, `ci`, `chore`, `refactor`, `test`, `style`, or `build` | no release pull request |

### Publish a release

1. Review the open pull request titled `chore(release): release X.Y.Z`. It stays up to date as more changes are merged.
2. Merge it when you want to publish the release.
3. Follow the run in [GitHub Actions](https://github.com/dhkey/Beacon/actions). It creates the tag and a draft release, builds the app with the matching version, uploads the packages, and then publishes the release.

If the build fails, the release stays a draft and Beacon does not offer it as an update. Rerun the failed jobs to finish publishing it. Do not create release tags by hand.

### Choose the version yourself

To release a version that the commit history would not produce, such as one containing only documentation changes, merge a pull request whose description ends with a `Release-As` footer:

```text
Release-As: 1.9.0
```

## Install a release

1. Download the DMG from the [latest GitHub Release](https://github.com/dhkey/Beacon/releases/latest).
2. Open the DMG and drag **Beacon** into the **Applications** folder.
3. In Applications, Control-click **Beacon**, choose **Open**, and confirm the macOS security prompt.

The PKG provides a guided installer, while the ZIP contains the standalone application. The packages are ad-hoc signed because the project does not use a paid Apple Developer account, so the first-launch security confirmation is unavoidable. Developer ID signing and notarization can be added later without changing the release process.

## Updates

Beacon checks the [latest GitHub Release](https://github.com/dhkey/Beacon/releases/latest) when it starts and every six hours. When a newer version is out, it appears as the last result in the launcher. Press `Return` on it to download the update, verify it, and relaunch Beacon with the new version. Search for **Check for Updates** to check right away.

Turn on **Install updates automatically** in Beacon Settings to download new versions in the background and relaunch Beacon while you are not using it. Beacon can replace itself only when it can write to its own application folder. Otherwise, such as after installing with the PKG, the update result opens the release page so you can download the new version yourself.

## Usage

1. Press `⌥ Space` to show or hide Beacon.
2. Type an application or command name.
3. Use `↑` and `↓` to move through results.
4. Press `Return` to open the selected result, or `Esc` to dismiss Beacon.
5. Press `⌘K` to add the selected result to your favorites or remove it, and `⌥↑` or `⌥↓` to rearrange favorites.

## Settings

Open **Beacon Settings** from the launcher or the menu-bar item to choose the appearance, record a different global shortcut, and manage extensions, clipboard history, and updates. Close the window with its close button, `Esc`, or `⌘W`.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
  <img src="docs/images/settings-light.png" width="560" alt="Beacon settings">
</picture>

## Calculator

Type arithmetic, such as `2+2`, `(1 + 2) * 3^2`, `200 + 15%`, or `sqrt(2)`, and the first result shows the answer: **2+2 = 4**. Press `Return` to copy it.

Type a currency conversion in any language, such as `2$ in uah`, `100 евро в долларах`, `50 € en dólares`, or `100美元换人民币`, to convert with the latest daily exchange rates. Without a target currency, as in `€20`, Beacon converts to the currency of your region. Exchange rates come from the free [currency-api](https://github.com/fawazahmed0/exchange-api) feed, and the last downloaded rates keep working offline.

## Clipboard history

Beacon remembers the last 100 texts you copy. Search for **Clipboard History** and press `Return` to open it, type to filter the items, and press `Return` to copy the selected one back to the clipboard. Press `⌘⌫` to delete the selected item, and `Esc` to go back. Add **Clipboard History** to your favorites with `⌘K` to open it with a single `Return`.

Beacon skips passwords and other items that apps such as password managers mark as private, and does not record copied files. The history stays on your Mac. Turn it off, or clear it, under **Clipboard** in Beacon Settings; turning it off deletes the saved history.

## Extensions

Extensions add commands to the launcher. Manage them on the launcher's **Extensions** page: search for **Manage Extensions**, or click **Manage Extensions** in Beacon Settings. Press `Return` to install or update the selected extension, `⌘⌫` to uninstall it, and `Esc` to go back. Beacon downloads extensions from the [dhkey/extensions](https://github.com/dhkey/extensions) repository, which also documents how to write one.

For example, the **Visual Studio Code** extension adds an **Open Recent Project** command. Run it, type to filter your recent projects and workspaces, and press `Return` to open the selected one in Visual Studio Code. Press `Esc` to go back to all results.

Extensions are JavaScript files that Beacon runs without network access. Each one lists the files it reads, the applications it opens items in, and the sites it links to; the Extensions page shows that list before you install or update the extension, and Beacon refuses everything else. Extensions can never ask for the data of browsers, password managers, or messengers, open items in a terminal, or run applications and scripts. Beacon installs only files that match the checksums in the extension catalog.

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup, testing instructions, and pull request guidelines.

## Tests

Run the unit and UI test targets with:

```sh
xcodebuild test -project Beacon.xcodeproj -scheme Beacon -destination 'platform=macOS'
```

The UI tests open Beacon and control the keyboard and pointer. To run only the unit tests, which stay in the background, add `-only-testing:BeaconTests`.

## Project structure

```text
Beacon/
├── App/                # Entry point, app lifecycle, and creation of services
├── Features/
│   ├── Launcher/       # Launcher state, search, favorites, panel, and views
│   ├── Applications/   # Finding installed applications
│   ├── Calculator/     # Arithmetic, currency conversion, and exchange rates
│   ├── Clipboard/      # Clipboard history
│   ├── Extensions/     # Extension installation and JavaScript runtime
│   ├── Shortcuts/      # Global shortcut and its recorder
│   ├── Appearance/     # Light and dark themes
│   ├── Updates/        # Update checks and installation
│   └── Settings/       # Settings window
└── Shared/             # Colors, fonts, controls, and system access
```

Each feature folder holds its logic together with its launcher results and settings. See [AGENTS.md](AGENTS.md) for how the parts work together.

Beacon indexes application metadata and keeps clipboard history locally. A web-search result opens Google in your default browser only when you choose it. Beacon contacts GitHub only to check for and download Beacon updates and to show and install extensions on the Extensions page, and downloads exchange rates only when you type a currency conversion and the saved rates are over six hours old.
