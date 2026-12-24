<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/banner-dark.png">
    <img src="docs/images/banner-light.png" width="100%" alt="Beacon, a fast, native, keyboard-first launcher for macOS">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/dhkey/Beacon/releases/latest"><img src="https://img.shields.io/github/v/release/dhkey/Beacon?style=flat-square&amp;label=release&amp;color=3B5FCC" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-22252B?style=flat-square&amp;logo=apple&amp;logoColor=white" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-A8501F?style=flat-square&amp;logo=swift&amp;logoColor=white" alt="Built with SwiftUI and AppKit">
  <img src="https://img.shields.io/badge/dependencies-none-3F7A34?style=flat-square" alt="No third-party dependencies">
</p>

<p align="center">
  <a href="https://github.com/dhkey/Beacon/releases/latest"><b>Download</b></a> ·
  <a href="#features">Features</a> ·
  <a href="#keyboard">Keyboard</a> ·
  <a href="#extensions">Extensions</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

Open Beacon from anywhere with a global keyboard shortcut, search installed apps and common destinations, then press `Return` to launch the selected result.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/demo-dark.gif">
    <img src="docs/images/demo-light.gif" width="720" alt="Beacon finding Safari, adding a percentage, converting currency, and browsing clipboard history">
  </picture>
</p>

## Features

| Feature | What it does |
| --- | --- |
| 🔎 **Search** | Fuzzy matching across system and user Applications folders that ignores case and diacritics, with web search as a fallback |
| 🧮 **[Calculator](#calculator-and-currencies)** | Arithmetic and currency conversion, such as `2+2` or `2$ in uah`, in any language |
| 📋&nbsp;**[Clipboard&nbsp;history](#clipboard-history)** | The last 100 texts you copied, kept on your Mac |
| 🧩 **[Extensions](#extensions)** | More commands, such as opening recent Visual Studio Code projects |
| ⭐ **Favorites** | Add, remove, and rearrange them from the keyboard |
| ⌨️ **[Global&nbsp;shortcut](#keyboard)** | `⌥ Space` by default, or any combination or double-tapped modifier you record |
| 🎨 **[Appearance](#appearance-and-settings)** | A flat, monospaced, terminal-inspired style in light and dark that can follow the system |
| 🔄 **[Updates](#updates)** | Notices in the launcher, or automatic updates from GitHub Releases |

Beacon lives in the menu bar, with no Dock icon.

## Install

Beacon requires macOS 26.0 or later.

1. Download the DMG from the [latest GitHub Release](https://github.com/dhkey/Beacon/releases/latest).
2. Open the DMG and drag **Beacon** into the **Applications** folder.
3. In Applications, Control-click **Beacon**, choose **Open**, and confirm the macOS security prompt.

The PKG provides a guided installer, while the ZIP contains the standalone application. The packages are ad-hoc signed because the project does not use a paid Apple Developer account, so the first-launch security confirmation is unavoidable. Developer ID signing and notarization can be added later without changing the release process.

## Keyboard

| Keys | Action |
| --- | --- |
| `⌥ Space` | Show or hide Beacon |
| `↑` `↓` | Move through results |
| `Return` | Open the selected result |
| `⌘K` | Add the selected result to your favorites, or remove it |
| `⌥↑` `⌥↓` | Rearrange favorites |
| `⌘⌫` | Delete the selected clipboard item, or uninstall the selected extension |
| `→` `←` | Move through the buttons of the selected extension, and press one with `Return` |
| `Esc` | Go back, or dismiss Beacon |

## Calculator and currencies

Type arithmetic, such as `2+2`, `(1 + 2) * 3^2`, `200 + 15%`, or `sqrt(2)`, and the first result shows the answer: **2+2 = 4**. Press `Return` to copy it.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/calculator-dark.png">
    <img src="docs/images/calculator-light.png" width="640" alt="Beacon answering an arithmetic expression">
  </picture>
</p>

Type a currency conversion in any language, such as `2$ in uah`, `100 евро в долларах`, `50 € en dólares`, or `100美元换人民币`, to convert with the latest daily exchange rates. Without a target currency, as in `€20`, Beacon converts to the currency of your region. Exchange rates come from the free [currency-api](https://github.com/fawazahmed0/exchange-api) feed, and the last downloaded rates keep working offline.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/currency-dark.png">
    <img src="docs/images/currency-light.png" width="640" alt="Beacon converting 100 euros to US dollars from a query in Russian">
  </picture>
</p>

## Clipboard history

Beacon remembers the last 100 texts you copy. Search for **Clipboard History** and press `Return` to open it, type to filter the items, and press `Return` to copy the selected one back to the clipboard. Press `⌘⌫` to delete the selected item, and `Esc` to go back. Add **Clipboard History** to your favorites with `⌘K` to open it with a single `Return`.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/clipboard-dark.png">
    <img src="docs/images/clipboard-light.png" width="640" alt="Clipboard history in Beacon">
  </picture>
</p>

Beacon skips passwords and other items that apps such as password managers mark as private, and does not record copied files. The history stays on your Mac. Turn it off, or clear it, under **Clipboard** in Beacon Settings; turning it off deletes the saved history.

## Extensions

Extensions add commands to the launcher. Manage them on the launcher's **Extensions** page: search for **Manage Extensions**, or choose **Manage Extensions** under **Extensions** in Beacon Settings. Press `Return` to install or update the selected extension, `⌘⌫` to uninstall it, `→` to reach its buttons, such as the one that shows its permissions, and `Esc` to go back. Beacon downloads extensions from the [dhkey/extensions](https://github.com/dhkey/extensions) repository, which also documents how to write one.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/extensions-dark.png">
    <img src="docs/images/extensions-light.png" width="640" alt="The Extensions page in Beacon">
  </picture>
</p>

For example, the **Visual Studio Code** extension adds an **Open Recent Project** command. Run it, type to filter your recent projects and workspaces, and press `Return` to open the selected one in Visual Studio Code. Press `Esc` to go back to all results.

Extensions are JavaScript files that Beacon runs without network access. Each one lists the files it reads, the applications it opens items in, and the sites it links to; Beacon shows that list and waits for you to allow it before it installs an extension or an update that asks for more, and refuses everything else. Extensions can never ask for the data of browsers, password managers, or messengers, open items in a terminal, or run applications and scripts. Beacon installs only files that match the checksums in the extension catalog.

## Appearance and settings

Beacon comes in light and dark, and can follow the system.

| Light | Dark |
| --- | --- |
| <img src="docs/images/launcher-light.png" alt="Beacon launcher in the light appearance"> | <img src="docs/images/launcher-dark.png" alt="Beacon launcher in the dark appearance"> |

Open **Beacon Settings** from the launcher or the menu-bar item to choose the appearance, record a different global shortcut, and manage extensions, clipboard history, and updates, each on its own tab.

| Keys | Action |
| --- | --- |
| `←` `→` | Switch tabs, or choose the appearance when it is selected |
| `⌘1` – `⌘5` | Open a tab directly |
| `⌃Tab` `⌃⇧Tab` | Go to the next or previous tab |
| `↓` `↑` | Move from the tabs through the settings, and back |
| `Return` | Change the selected setting or press its button |
| `Esc` `⌘W` | Close the window |

<details>
<summary><b>Show the settings window</b></summary>
<br>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
    <img src="docs/images/settings-light.png" width="560" alt="Beacon settings">
  </picture>
</p>

</details>

## Updates

Beacon checks the [latest GitHub Release](https://github.com/dhkey/Beacon/releases/latest) when it starts and every six hours. When a newer version is out, it appears as the last result in the launcher. Press `Return` on it to download the update, verify it, and relaunch Beacon with the new version. Search for **Check for Updates** to check right away.

Before it unpacks an update, Beacon verifies that the archive was signed with the maintainer's [signing key](#signing-key), which GitHub never holds. Beacon never installs an update whose signature is missing or invalid; it shows the reason in Beacon Settings, and the update result opens the release page instead. The signature covers only updates that Beacon installs itself, not packages that you download by hand.

Turn on **Install updates automatically** in Beacon Settings to download new versions in the background and relaunch Beacon while you are not using it. Beacon can replace itself only when it can write to its own application folder. Otherwise, such as after installing with the PKG, the update result opens the release page so you can download the new version yourself.

## Privacy

Beacon indexes application metadata and keeps clipboard history locally. A web-search result opens Google in your default browser only when you choose it. Beacon contacts GitHub only to check for and download Beacon updates and to show and install extensions on the Extensions page, and downloads exchange rates only when you type a currency conversion and the saved rates are over six hours old.

## Build from source

You need macOS 26.0 or later and Xcode 26 or later. Beacon has no third-party dependencies.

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

### Tests

Run the unit and UI test targets with:

```sh
xcodebuild test -project Beacon.xcodeproj -scheme Beacon -destination 'platform=macOS'
```

The UI tests open Beacon and control the keyboard and pointer. To run only the unit tests, which stay in the background, add `-only-testing:BeaconTests`.

### Project structure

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

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup, testing instructions, and pull request guidelines.

<details>
<summary><b>How releases work</b></summary>
<br>

GitHub Actions runs the unit tests on every pull request to `master`, and tests and builds every push to it. [Release Please](https://github.com/googleapis/release-please) collects the changes merged since the last release in a release pull request that updates the version and `CHANGELOG.md`. Merging that pull request creates a draft GitHub Release containing universal DMG, PKG, and ZIP packages, which the maintainer then signs and publishes from their Mac.

#### How the version is chosen

Release Please reads the Conventional Commits messages merged since the latest release. Because pull requests are squash-merged, these are the pull request titles:

| Commits since the last release | Next version |
| --- | --- |
| `type!:` in a title, or a `BREAKING CHANGE:` footer | major, for example `v1.2.0` → `v2.0.0` |
| `feat` | minor, for example `v1.2.0` → `v1.3.0` |
| `fix` or `perf` | patch, for example `v1.2.0` → `v1.2.1` |
| only `docs`, `ci`, `chore`, `refactor`, `test`, `style`, or `build` | no release pull request |

#### Publish a release

1. Review the open pull request titled `chore(release): release X.Y.Z`. It stays up to date as more changes are merged.
2. Merge it when you want to publish the release.
3. Follow the run in [GitHub Actions](https://github.com/dhkey/Beacon/actions). It creates the tag and a draft release, builds the app with the matching version, and uploads the packages. If the build fails, rerun the failed jobs.
4. When the run has finished, sign and publish the release from an up-to-date checkout, with the [GitHub CLI](https://cli.github.com) signed in:

   ```sh
   scripts/publish-release.sh vX.Y.Z
   ```

   The script checks that the packages in the draft are the ones the workflow built, lists the changes since the last release, and lets you try the app. After you confirm, it signs the ZIP with the key from your keychain, uploads `Beacon-vX.Y.Z.zip.sig`, and publishes the release. When macOS asks for permission to use the key, choose **Allow** and not **Always Allow**, which would let any Swift script read the key.

Beacon does not offer a draft as an update. Never publish one on the GitHub website: without a signature, Beacon refuses to install it. The build is kept for 14 days; after that, rerun the **Build Beacon** job before you publish. Do not create release tags by hand.

#### Signing key

Beacon installs only updates signed with an Ed25519 key whose public key is in `Updater.signingPublicKeys` ([Updater+Signature.swift](Beacon/Features/Updates/Updater+Signature.swift)). The private key is only in the maintainer's login keychain. Never add it to GitHub, including Actions secrets.

To set it up once:

1. Create the key. The command saves it in your login keychain and prints only the public key:

   ```sh
   scripts/update-key.swift generate
   ```

2. Add the public key to `Updater.signingPublicKeys` and merge that change before the next release.
3. Back up the private key: in Keychain Access, open **Beacon Update Signing Key**, select **Show password**, and save the value in a password manager. To restore it, choose **File > New Password Item** and enter `Beacon Update Signing Key` as the name, `primary` as the account, and the saved value as the password.

To replace the key:

1. Run `scripts/update-key.swift generate <name>` and add the new public key to the list, next to the old one.
2. Publish a release signed with the old key. Beacon trusts both keys once it is installed.
3. Sign later releases with `scripts/publish-release.sh vX.Y.Z <name>`, and remove the old public key from the list.

Versions that do not trust the new key open the release page instead of updating themselves. If the old key is lost or stolen, skip the second step: remove its public key, sign with the new key, and ask people to install that release by hand.

#### Choose the version yourself

To release a version that the commit history would not produce, such as one containing only documentation changes, merge a pull request whose description ends with a `Release-As` footer:

```text
Release-As: 1.9.0
```

</details>
