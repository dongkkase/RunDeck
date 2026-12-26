# <img src="docs/app-icon.png" width="44" height="44" alt=""> RunDeck

**[Download for macOS](https://github.com/dongkkase/RunDeck/releases/latest/download/RunDeck-macOS-universal.zip)** · [Releases and SHA-256](https://github.com/dongkkase/RunDeck/releases/latest) · [Buy Me a Coffee](https://buymeacoffee.com/dongkkase) · [한국어 안내](README.md)

**Run builds, tests and scripts from the macOS menu bar.** Save a command with its working directory and launch it with a click. Close the panel while the command runs. Click an input request or a completion notification to return to that run and its output.

macOS 14 or later · Apple Silicon and Intel · English and Korean

> **Before you install**
>
> RunDeck 1.4.0 is signed with a Developer ID. It has not been notarized by Apple, so macOS may block the downloaded app. Read [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445) or [build from source](#build-from-source).

![RunDeck with a compact grid of commands grouped by project](docs/en/social-preview.png)

[Command list](docs/en/list.png) · [Grid](docs/en/grid.png) · [Compact grid](docs/en/compact.png) · [Editor](docs/en/editor.png) · [Icons](docs/en/icons.png) · [Failed run](docs/en/log.png)

## First run

RunDeck checks the first language in your Mac’s preferred languages each time it starts. If Korean is first, RunDeck opens in Korean. All other languages use English, even if Korean appears further down the list. Changing the interface language leaves your saved command names, groups, scripts and logs intact.

1. Extract the ZIP, move `RunDeck.app` to Applications and open it. When updating, finish active jobs and quit the old version before replacing the app. Your commands and logs are stored separately.
2. Click the terminal icon in the menu bar. RunDeck lives there and has no Dock icon.
3. Try **Mac System Info** to see a command run. A new library has five example commands for checking your Mac and tools. Projects and devices in the screenshots are examples.
4. Press **⌘G** to create an empty group and click **+** beside its name. Enter a name, choose the directory with **Choose…** and type a command. For example, select a Swift package folder and enter `swift test`. Press **⌘S** to save.
5. Click a command or select it with the arrow keys and press **Return**. Click its stop button to stop a running command. Allow notifications to hear about results and input requests while the panel is hidden.
6. Press **⌘L** for the latest log or **⌘Y** for the history. Choose **All → Failed** to show failed runs only.

<details>
<summary>Verify the downloaded ZIP</summary>

Save `SHA256SUMS.txt` and `RunDeck-macOS-universal.zip` from the [same release](https://github.com/dongkkase/RunDeck/releases/latest) to a single folder. In that folder, run the following command before extracting the archive.

```bash
shasum -a 256 -c SHA256SUMS.txt
```

Expect `RunDeck-macOS-universal.zip: OK`. If the checksum differs, discard the download.

</details>

## Organize your commands

- **Views** — Press **⌘1**, **⌘2** or **⌘3** for list, grid or compact grid. The command list and history remember separate layouts.
- **Groups** — Drag commands to reorder them or [move them into a different group](docs/en/move-empty.png). To [reorder groups](docs/en/move-group.png), clear the search and drag their headings in **All Groups**. Press **Esc** to cancel a drag.
- **Folders** — Use **Recent** to choose from the ten most recent working directories. Adding a command to a group preselects a directory if all its commands share one.
- **Icons** — Press **⌘I** in the editor to search 240 symbols by English or Korean keywords. Pick a tint or press **⌘O** to import an image, ICNS, ICO or a Mac app icon.
- **Project icons** — The **Main Icon** tab shows up to 12 images from the working directory, prioritizing app icons and logos. For groups, all selected commands must share a directory. RunDeck skips the home directory, build output and dependencies. **Frequently Used** lists the most common icons across saved commands and groups.
- **Badges** — Open the [Badge tab](docs/en/icon-badges.png) or press **⇧⌘I** while editing. Pick iOS, Android, TV, Phone or another symbol for the [upper-right corner of the main icon](docs/en/badge-grid.png). Set the badge color independently or choose **No Badge** to remove it.
- **Apply and save** — The picker stays open while you choose the main icon and optional badge. Switch tabs to preview them together. Click **Apply** or press **Return** to update the editor, or press **Esc** to cancel. Press **⌘S** in the editor to save the command or group.
- **Appearance** — Click **RunDeck** in the bottom-left corner to open the menu beside the button. You can also right-click the menu bar icon. **Theme** switches between [light](docs/en/theme-light.png), [dark](docs/en/theme-dark.png), system and [Liquid Glass](docs/en/theme-glass.png). Native glass requires macOS 26 or later. Drag the panel edges or use **Window Size** to choose a preset.

## Interactive commands

When a command needs your attention, click the **Input Needed** badge. If several commands are waiting, choose one from the [waiting list](docs/en/input-waiting.png). Use the arrow keys and **Return** for a selection menu. For a [text prompt](docs/en/input-line.png), type a response and press **Return**.

When the last line in an interactive terminal reads `Enter 키를 누르면 종료합니다` (“Press Enter to exit”), RunDeck sends **Return** once without showing an input notification. The script’s exit code determines the result.

![Example of choosing an iOS device with the arrow keys](docs/en/input-menu.png)

Try this in a new command to test a text prompt.

```bash
printf 'Build name: ' && read -r name && printf 'Selected build: %s\n' "$name"
```

Choose **Detect Automatically** for automatic detection, **Always Interactive** to always allocate a terminal or **Log Only** for output only. Prompt detection can miss some tools. Open the active log to respond manually. The terminal has 82 columns and 12 rows, with limited support for full-screen programs.

## Logs and privacy

- Commands run with your user account’s permissions. Review the working directory and script. Enable **Confirm before running** to ask for confirmation before a sensitive action.
- The log combines standard output and standard error. Exit code zero counts as success. Connect steps with `&&` when every step must succeed. Using `open` records the launch result. Run an app’s executable directly to capture its output.
- The viewer shows the most recent 256 KiB. Choose **Open Full Log** to open the full file. RunDeck keeps the latest 200 completed runs and protects active jobs and unread failures from automatic cleanup.
- Local data lives in `~/Library/Application Support/RunDeck/`. The library is in `Deck.json`, transcripts in `Logs/` and imported icons in `Icons/`. These files can contain sensitive text. Keep credentials out of commands and output. Programs can print even a masked answer.
- Redact private paths, device IDs, credentials and logs before filing a [public issue](https://github.com/dongkkase/RunDeck/issues).

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌘N / ⌘G | Create a command / group |
| ⌘I / ⇧⌘I | Open the Main Icon / Badge tab in the editor |
| Arrow keys / Return | Navigate icons / apply both tabs together |
| ⌘E / ⌘D / ⌘P | Edit / duplicate / toggle favorite |
| ⌘K | Open the action menu |
| ⌘S | Save the command or group |
| ⌘F | Search commands, icons or displayed log text |
| ⌘R / ⌘. | Run the current command again / stop |
| Esc / ⌘W / ⌘Q | Back / hide panel / quit |

## Build from source

RunDeck is a Swift package built with SwiftUI, AppKit and C. It has no third-party package dependencies. Xcode 26 or later with the macOS SDK is recommended. Quit a running copy of RunDeck before opening the new one.

```bash
git clone https://github.com/dongkkase/RunDeck.git
cd RunDeck
swift test
bash scripts/build-app.sh
open dist/RunDeck.app
```

The default build uses local ad hoc signing. For a universal app and ZIP under `dist/<version>/`, run `bash scripts/build-app.sh --universal --versioned`. For distribution, set `RUNDECK_SIGNING_IDENTITY` to a valid signing identity in your keychain. Keep private keys out of the repository. Notarization is a separate step.

The debug checks use a temporary library and save screenshots under `.build/previews/`. They require a graphical Mac session. The input check also uses `python3`.

```bash
swift build
.build/debug/RunDeck --render-previews
.build/debug/RunDeck --render-previews --check-icons
.build/debug/RunDeck --render-previews --check-save
.build/debug/RunDeck --render-previews --check-input
.build/debug/RunDeck --render-previews --check-appearance
.build/debug/RunDeck --render-previews --check-language -AppleLanguages '(ko-KR, en)'
.build/debug/RunDeck --render-previews --check-language -AppleLanguages '(fr-FR, ko-KR, en)'
```

## Support

[Buy Me a Coffee](https://buymeacoffee.com/dongkkase) opens the same page as the coffee button in the command list and **RunDeck → Buy Me a Coffee**.
