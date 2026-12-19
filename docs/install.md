# Installing Kapt

Kapt is free and isn't signed with a paid Apple Developer ID or notarized yet. macOS therefore blocks
it the first time you open it. That's expected; this page shows how to get past it safely. You only
need to do it once per install or update.

Requirements: an **Apple Silicon Mac** (M1 or later) with **macOS 26 or later**.

- [Option 1: one-line install in Terminal (easiest)](#option-1-one-line-install-in-terminal-easiest)
- [Option 2: download the disk image](#option-2-download-the-disk-image)
- [Option 3: remove the warning with one Terminal command](#option-3-remove-the-warning-with-one-terminal-command)
- [Allow Screen Recording](#allow-screen-recording)
- [Updating](#updating)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)

## Option 1: one-line install in Terminal (easiest)

1. Open **Terminal** (press ⌘Space, type `Terminal`, press Return).
2. Paste this line and press Return:

   ```sh
   curl -fsSL https://raw.githubusercontent.com/lokielse/Kapt/main/scripts/install.sh | bash
   ```

The script downloads the latest release, copies `Kapt.app` into `/Applications` and opens it. Files
downloaded this way aren't marked as "from the internet", so **macOS doesn't block the app**. Run the
same line again any time to update; it quits the running copy first and resets the Screen Recording
permission so macOS asks for it again (see [Updating](#updating)).

The script is short; you can [read it](../scripts/install.sh) before running it.

## Option 2: download the disk image

1. **[Download Kapt.dmg](https://github.com/lokielse/Kapt/releases/latest/download/Kapt.dmg)** and double-click it.
2. In the window that opens, **drag Kapt onto the Applications folder**.
3. Eject the disk image (click ⏏ next to *Kapt* in Finder's sidebar).
4. Open **Applications** and double-click **Kapt**. macOS says **"Kapt" Not Opened**: *Apple could not
   verify "Kapt" is free of malware…* Click **Done** (not *Move to Trash*).
5. Open  → **System Settings** → **Privacy & Security**.
6. Scroll down to the **Security** section. You'll see *"Kapt" was blocked to protect your Mac.* Click **Open Anyway**.
7. Confirm with Touch ID or your Mac login password, then click **Open Anyway** once more.

Kapt opens and its icon appears in the menu bar. macOS remembers your choice for this version.

The **Open Anyway** button only appears for about an hour after you tried to open the app. If you
don't see it, double-click Kapt again, then go back to Privacy & Security.

> Always run Kapt from the Applications folder, not from the disk image or Downloads. Otherwise
> **Start automatically** stops working after a restart.

## Option 3: remove the warning with one Terminal command

If you've already dragged Kapt into Applications, this removes the "downloaded from the internet"
mark so macOS opens it without asking:

```sh
xattr -dr com.apple.quarantine /Applications/Kapt.app
```

Then open Kapt normally.

## Allow Screen Recording

Kapt needs the **Screen & System Audio Recording** permission to record.

1. Click the Kapt icon in the menu bar. macOS asks whether Kapt may record the screen; click
   **Open System Settings**.
2. In **Privacy & Security → Screen & System Audio Recording**, switch **Kapt** on.
3. If macOS asks you to quit and reopen Kapt, click **Quit & Reopen**.

If you record from a microphone, macOS also asks for the **Microphone** the first time you record.

## Updating

Run the [one-line install](#option-1-one-line-install-in-terminal-easiest) again, or download the new
disk image and replace Kapt in Applications.

Because Kapt isn't signed with a Developer ID, **each version looks like a new app to macOS**, so the
Screen Recording permission from the previous version stops working. The install script resets it for
you. If you updated with the disk image, reset it yourself:

```sh
tccutil reset ScreenCapture dev.soo.kapt
```

Then click the Kapt icon and allow Screen Recording again. A disk-image update also shows the
*Not Opened* warning once more; use **Open Anyway** as in [Option 2](#option-2-download-the-disk-image).

## Troubleshooting

**"Kapt is damaged and can't be opened. You should move it to the Trash."**
The download is fine; this is how macOS sometimes describes an app that isn't notarized. Run the command
from [Option 3](#option-3-remove-the-warning-with-one-terminal-command), or reinstall with [Option 1](#option-1-one-line-install-in-terminal-easiest).

**Kapt is switched on under Screen Recording, but clicking the menu bar icon only shows the permission message again.**
The permission belongs to an older version of Kapt (see [Updating](#updating)). Run
`tccutil reset ScreenCapture dev.soo.kapt`, or select Kapt in **Screen & System Audio Recording**, click
**–** to remove it, then click the Kapt icon and allow it again.

**No sound in the recording.**
Pick a microphone or turn on **System Audio** (right-click the menu bar icon). If the
microphone used to work before an update, reset it: `tccutil reset Microphone dev.soo.kapt`.

**"Kapt can't be opened because it was built for a different architecture" / it doesn't start on an Intel Mac.**
Kapt runs on Apple Silicon (M1 or later) only.

**Kapt doesn't start after I restart my Mac.**
Make sure it runs from `/Applications` and that **Start automatically** is on in Kapt's Settings. You can also
check  → System Settings → General → **Login Items**.

## Uninstall

1. Quit Kapt (right-click the menu bar icon → **Quit Kapt**).
2. Drag `/Applications/Kapt.app` to the Trash.
3. To remove its settings, export history and caches too:

   ```sh
   rm -rf ~/Library/Application\ Support/dev.soo.kapt ~/Library/Caches/dev.soo.kapt
   defaults delete dev.soo.kapt
   tccutil reset All dev.soo.kapt
   ```

Your exported GIFs and videos stay where you saved them (by default `~/Movies/Kapt`).
