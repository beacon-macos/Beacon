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
| 🔎 **Search** | Fuzzy matching across system and user applications, including Finder and the utilities of macOS, that ignores case and diacritics, with web search as a fallback |
| 🧮 **[Calculator](#calculator-and-currencies)** | Arithmetic and currency conversion, such as `2+2` or `2$ in uah`, in any language |
| 📋&nbsp;**[Clipboard&nbsp;history](#clipboard-history)** | The last 100 texts and images you copied, encrypted on your Mac |
| 💻 **[Quick&nbsp;terminal](#quick-terminal)** | Type `>` to use your shell with its completion and aliases, or programs such as vim, right in the launcher |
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

On the first launch, Beacon asks whether to keep a [clipboard history](#clipboard-history), whether to [install updates automatically](#updates), and whether to open at login. All of them are off until you turn them on, and you can change them later in Beacon Settings. When it opens at login, Beacon waits in the menu bar without showing the launcher.

The PKG provides a guided installer, while the ZIP contains the standalone application. The packages are ad-hoc signed because the project does not use a paid Apple Developer account, so the first-launch security confirmation is unavoidable. Developer ID signing and notarization can be added later without changing the release process.

## Keyboard

| Keys | Action |
| --- | --- |
| `⌥ Space` | Show or hide Beacon |
| `↑` `↓` | Move through results; `↑` on the first one goes to the settings button |
| `Return` | Open the selected result |
| `⌘K` | Show the options of the selected result, such as adding it to your favorites or moving an application to the Trash |
| `⌥↑` `⌥↓` | Rearrange favorites |
| `⌘⌫` | Delete the selected clipboard item, or uninstall the selected extension |
| `→` `←` | Move through the buttons of the selected extension, and press one with `Return` |
| `>` | Open the quick terminal from an empty search field |
| `Tab` | Complete a command or file name in the quick terminal |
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

When clipboard history is on, Beacon remembers the last 100 texts and images you copy. Search for **Clipboard History** and press `Return` to open it, type to filter the items, and press `Return` to paste the selected one into the field that you opened Beacon from. To paste, Beacon needs your permission under **Privacy & Security › Accessibility** in System Settings; without it, the item is only copied. On an image, `Return` first shows it large inside the launcher, and `Return` again pastes it; `Esc` goes back to the list. Choose **Copy** with `⌘K` to only copy the item, or **Paste** to paste an image without looking at it. Type `image` to see only images. Press `⌘⌫` to delete the selected item, and `Esc` to go back. Add **Clipboard History** to your favorites from its `⌘K` options to open it with a single `Return`.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/clipboard-dark.png">
    <img src="docs/images/clipboard-light.png" width="640" alt="Clipboard history in Beacon">
  </picture>
</p>

Beacon skips passwords and other items that apps such as password managers mark as private, and does not record copied files. It keeps images of up to 25 MB, and up to 200 MB of them in total.

The history stays on your Mac, encrypted with a key in your macOS keychain, and is left out of Time Machine backups. macOS gives the key only to Beacon, so other programs cannot read the saved history, and extensions have no access to it at all. An update that Beacon installs itself keeps the history: the old version passes the key to the new one. After you install another version by hand, the history starts anew, because macOS treats it as a different application. While something is on the clipboard itself, other programs can read it, as with anything you copy. Turn it off, or clear it, under **Clipboard** in Beacon Settings; turning it off deletes the saved history.

## Quick terminal

Type `>` in the search field, or search for **Quick Terminal**, to use your shell without opening a terminal window. What you type after `>` is typed into the shell, and `Return` runs it.

It is the shell of your macOS account with your own settings, so `Tab` completion, aliases, history, and the prompt work as in your terminal, and variables and the directory stay between commands. If that shell is missing, Beacon uses zsh, which is a part of macOS. Programs such as `vim`, `top`, or `ssh` work too.

- `Esc` goes back to all results while the shell waits for a command. While a program runs, the program gets `Esc`. `⌃[` always sends it, for shells with vi keys.
- `⌘K` goes back to all results at any time, opens the current directory in Terminal, clears the output, or stops the running program.
- To keep a command, press `⌘K` and choose **Save Command…**, or search for **Save Terminal Command**. Beacon suggests the last command, and you can change it before you save it. It becomes a row among your favorites, and `Return` runs it in the terminal. `⌘K` on the row deletes it.
- Scroll, or press `⇧` with `Page Up` or `Page Down`, to see older output. Beacon keeps about 5,000 lines.
- Select text with the mouse and press `⌘C` to copy it. Programs cannot use the mouse.

The shell and its programs keep running while Beacon is hidden or shows other results, and Beacon opens on the terminal again if you left it there. The shell ends when you type `exit` or quit Beacon. Automatic updates wait for a running program, but not for jobs in the background, and the shell starts anew after an update.

## Extensions

Extensions add commands to the launcher. Manage them on the launcher's **Extensions** page: search for **Manage Extensions**, or choose **Manage Extensions** under **Extensions** in Beacon Settings. Press `Return` to install or update the selected extension, `⌘⌫` to uninstall it, `→` to reach its buttons, such as the one that shows its permissions, and `Esc` to go back. Beacon downloads extensions from the [dhkey/beacon-extensions](https://github.com/dhkey/beacon-extensions) repository, which also documents how to write one.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/extensions-dark.png">
    <img src="docs/images/extensions-light.png" width="640" alt="The Extensions page in Beacon">
  </picture>
</p>

For example, the **Visual Studio Code** extension adds an **Open Recent Project** command. Run it, type to filter your recent projects and workspaces, and press `Return` to open the selected one in Visual Studio Code. Press `Esc` to go back to all results.

Some commands work with the text you type instead of searching it. The search field then grows with the text, `⇧Return` starts a new line, and `Return` can paste the result into the field that you opened Beacon from; choose **Copy** with `⌘K` to only copy it. These commands run once you stop typing for a moment. To run them with `Return` instead, choose **On Return** on the extension's page in Beacon Settings; the next `Return` then uses the result. To paste, Beacon needs your permission under **Privacy & Security › Accessibility** in System Settings.

An extension that works with a service of yours, such as a webhook, has its own page under **Extensions** in Beacon Settings, where you enter the address and, if the service needs one, a token. Beacon keeps them in a file that only your account can read and does not show them again. The page opens by itself the first time you run the extension's command. Uninstalling the extension deletes what you entered.

Extensions are JavaScript files that Beacon runs without network access, except to send data to the addresses you enter in their settings. Each one lists the files it reads, the applications it opens items in, the sites it links to, and whether it sends data to those addresses; Beacon shows that list and waits for you to allow it before it installs an extension or an update that asks for more, and refuses everything else. Extensions can never ask for the data of browsers, password managers, or messengers, open items in a terminal, or run applications and scripts. Beacon installs only files that match the checksums in the extension catalog.

## Appearance and settings

Beacon comes in light and dark, and can follow the system.

| Light | Dark |
| --- | --- |
| <img src="docs/images/launcher-light.png" alt="Beacon launcher in the light appearance"> | <img src="docs/images/launcher-dark.png" alt="Beacon launcher in the dark appearance"> |

Open **Beacon Settings** from the launcher or the menu-bar item to choose the appearance, record a different global shortcut, open Beacon at login, and manage extensions with their settings, clipboard history, and updates, each on its own tab. Like the launcher, the settings close when you click elsewhere.

| Keys | Action |
| --- | --- |
| `←` `→` | Switch tabs, or choose the appearance when it is selected |
| `⌘1` – `⌘5` | Open a tab directly |
| `⌃Tab` `⌃⇧Tab` | Go to the next or previous tab |
| `↓` `↑` | Move from the tabs through the settings, and back |
| `Return` | Change the selected setting or press its button |
| `Esc` | Go back from the settings of an extension, or close the window |
| `⌘W` | Close the window |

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

Before it unpacks an update, Beacon verifies that the archive was signed with one of the project's [signing keys](#signing-keys). Beacon never installs an update whose signature is missing or invalid; it shows the reason in Beacon Settings, and the update result opens the release page instead. The signature covers only updates that Beacon installs itself, not packages that you download by hand.

Turn on **Install updates automatically** in Beacon Settings to download new versions in the background and relaunch Beacon while you are not using it. Beacon can replace itself only when it can write to its own application folder. Otherwise, such as after installing with the PKG, the update result opens the release page so you can download the new version yourself.

The first time you open Beacon after an update, the launcher shows the new version. Click **What’s New** to read the changelog; the notice is gone the next time.

## Privacy

Beacon indexes application metadata and keeps clipboard history locally. A web-search result opens Google in your default browser only when you choose it. Beacon contacts GitHub only to check for and download Beacon updates and to show and install extensions on the Extensions page, sends data to the addresses in the settings of your extensions only when their commands run, and downloads exchange rates only when you type a currency conversion and the saved rates are over six hours old.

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
│   ├── LoginItem/      # Opening Beacon at login
│   ├── Setup/          # Questions on the first launch
│   └── Settings/       # Settings window
└── Shared/             # Colors, fonts, controls, and system access
```

Each feature folder holds its logic together with its launcher results and settings. See [AGENTS.md](AGENTS.md) for how the parts work together.

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup, testing instructions, and pull request guidelines.

<details>
<summary><b>How releases work</b></summary>
<br>

GitHub Actions runs the unit tests on every pull request to `master`, and tests and builds every push to it. [Release Please](https://github.com/googleapis/release-please) collects the changes merged since the last release in a release pull request that updates the version and `CHANGELOG.md`. Merging that pull request publishes a GitHub Release containing universal DMG, PKG, and ZIP packages and the signature of the ZIP.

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
3. Follow the run in [GitHub Actions](https://github.com/dhkey/Beacon/actions). It creates the tag and a draft release, builds the app with the matching version, signs the ZIP, uploads the packages, and publishes the release. If a job fails, the release stays a draft; rerun the failed jobs.

If the workflow's signing key is lost or stolen, sign and publish the draft with the backup key from an up-to-date checkout, with the [GitHub CLI](https://cli.github.com) signed in:

1. Copy the ID of the run whose **Sign and publish the release** job failed from its address, and download the packages that it built:

   ```sh
   gh run download <run-id> --name Beacon-build --dir dist
   ```

2. Sign the ZIP. When macOS asks for permission to use the key, choose **Allow** and not **Always Allow**, which would let any Swift script read the key.

   ```sh
   scripts/update-key.swift sign dist/Beacon-vX.Y.Z.zip
   ```

3. Check that the build trusts the public key that the script printed. If this prints `0`, do not publish the release: its users could not install later updates signed with that key.

   ```sh
   unzip -p dist/Beacon-vX.Y.Z.zip Beacon.app/Contents/MacOS/Beacon | grep -acF "<public-key>"
   ```

4. Upload the packages with the signature, and publish the draft:

   ```sh
   gh release upload vX.Y.Z dist/Beacon-vX.Y.Z.* --clobber
   gh release edit vX.Y.Z --title "Beacon vX.Y.Z" --draft=false --latest
   ```

Never publish a draft on the GitHub website: without a signature, Beacon refuses to install it. Do not create release tags by hand.

#### Signing keys

Beacon installs only updates signed with an Ed25519 key whose public key is in `Updater.signingPublicKeys` ([Updater+Signature.swift](Beacon/Features/Updates/Updater+Signature.swift)). There are two:

- The workflow signs releases with the `UPDATE_SIGNING_KEY` Actions secret. Anyone who can change the workflow on `master` can ship an update, so protect the accounts that can.
- The backup key is only in the maintainer's login keychain, for when the workflow's key is lost or stolen. `scripts/update-key.swift generate` creates it and prints its public key. To save a copy, open **Beacon Update Signing Key** in Keychain Access, select **Show password**, and keep the value in a password manager. Never add it to GitHub.

To replace the workflow's key:

1. Create a key and print its public key with OpenSSL 3, for example from Homebrew:

   ```sh
   openssl genpkey -algorithm ed25519 -out update-key.pem
   openssl pkey -in update-key.pem -pubout -outform DER | tail -c 32 | base64
   ```

2. Add the public key to `Updater.signingPublicKeys`, and publish a release signed with an old key. Beacon trusts the new key once that release is installed.
3. Store the new key with `gh secret set UPDATE_SIGNING_KEY < update-key.pem`, delete the file, and remove the old public key from the list.

If the key is stolen, replace the secret and remove its public key right away, and sign that release with the backup key.

#### Choose the version yourself

To release a version that the commit history would not produce, such as one containing only documentation changes, merge a pull request whose description ends with a `Release-As` footer:

```text
Release-As: 1.9.0
```

</details>
