# ultrawideTools

An [AutoHotkey v2](https://www.autohotkey.com/) script that splits an ultrawide monitor into three slots (left, center and right) and snaps windows into them with one key press. Snapped windows lose their borders and fill their slot exactly, with no gaps.

It's built for super-ultrawide (32:9) monitors, but works on any screen shape.

[![Download ultrawideTools.ahk](https://img.shields.io/badge/Download-ultrawideTools.ahk-2ea44f?style=for-the-badge&logo=autohotkey&logoColor=white)](https://github.com/Frequill/ultrawide-tools/releases/latest/download/ultrawideTools.ahk)

Save the script anywhere on your PC. With [AutoHotkey v2](#install) installed, just double-click it and you're good to go.

## Demo

https://github.com/user-attachments/assets/9c05d4c1-cbbf-4e69-b916-4c1489afaa4d

🔊 The video has narration, so turn the sound on in the player.

## Gaming in 16:9 on an ultrawide

Many games don't support 32:9, or look stretched in it. Playing them fullscreen gives you black bars, or stretched, cut-off UI.

With ultrawideTools, run the game **in windowed mode** at 16:9 instead, and snap it to the center slot:

1. Press **Alt+Down** to hide the taskbar, so the full screen height is free.
2. In the game, pick **windowed** mode and a 16:9 resolution that matches your screen height (2560×1440 on a 5120×1440 monitor, 1920×1080 on a 3840×1080 monitor).
3. Click the game window and press **Alt+Up**.

On a 32:9 monitor the center slot is exactly a 16:9 screen, so the game becomes a borderless 16:9 picture in the middle, at its full resolution, without scaling. Next to it you get:

- **Space on the sides** for a guide, chat, Discord or a video, each snapped with Alt+Left / Alt+Right.
- **Dimmers** (Alt+Shift+Left / Right) that darken the side slots step by step, down to black, so the game stands alone without distractions. They're click-through, so the windows under them still work.

On a 21:9 monitor the center slot is narrower by default (40%). For a 16:9 center, set `CENTER_RATIO` to the screen height × 16/9 ÷ the screen width, for example `0.744` on 3440×1440. See [Settings](#settings).

Exclusive fullscreen games can't be moved this way; switch them to windowed mode first.

## Features

- **Three slots:** snap the active window to the left, center or right part of the screen. Press the same key again to put it back exactly where it was.
- **Gap-free and borderless:** snapped windows fill their slot to the pixel, with square corners and no border line. Apps that draw their own title bar (Chrome, Discord, VS Code, File Explorer, Windows Terminal...) keep their own buttons and look right.
- **Taskbar toggle:** hide the taskbar completely (no pop-up when the mouse touches the edge) and give its space to your windows, or bring it back.
- **Side dimmers:** darken the left and/or right slot in several steps.
- **Screen shape detection:** the center slot's width is picked automatically for 32:9, 21:9 and 16:9 screens, or set it yourself.
- **Rebindable hotkeys:** every key can be changed by editing the script in Notepad or any other text editor.
- **Self-healing:** hotkeys, the hidden taskbar and the dimmers recover by themselves after sleep, lock/unlock, Explorer restarts and monitor changes.
- **Safe exit:** windows get their borders back and the taskbar returns when the script closes.

## Install

1. Install **AutoHotkey v2**. Either run this in PowerShell or a terminal:

   ```powershell
   winget install --id AutoHotkey.AutoHotkey -e
   ```

   or download the installer from [autohotkey.com](https://www.autohotkey.com/).

2. [Download `ultrawideTools.ahk`](https://github.com/Frequill/ultrawide-tools/releases/latest/download/ultrawideTools.ahk), put it anywhere you like and double-click it. A green **H** icon in the system tray shows it's running.

### Start it with Windows (optional)

To have it start by itself when you log in, right-click an empty spot in the folder where you put the script, choose **Open in Terminal**, and run:

```powershell
$s = (New-Object -ComObject WScript.Shell).CreateShortcut("$([Environment]::GetFolderPath('Startup'))\ultrawideTools.lnk"); $s.TargetPath = "$PWD\ultrawideTools.ahk"; $s.Save()
```

This puts a shortcut to the script in your Startup folder. If you move the script later, run it again from the new folder. To stop it starting with Windows:

```powershell
Remove-Item "$([Environment]::GetFolderPath('Startup'))\ultrawideTools.lnk"
```

## Hotkeys

| Keys | Action |
| --- | --- |
| Alt+Left | Snap the active window to the left slot (press again to put it back) |
| Alt+Up | Snap the active window to the center slot (press again to put it back) |
| Alt+Right | Snap the active window to the right slot (press again to put it back) |
| Alt+Down | Hide / show the taskbar |
| Alt+Shift+Left | Cycle the left dimmer (darker on each press, then off) |
| Alt+Shift+Right | Cycle the right dimmer |
| Alt+Shift+Down | Reset everything: release all windows, show the taskbar, turn off the dimmers |

Snapping a window into a slot that's taken puts the window that was there back where it came from.

**All hotkeys are rebindable:** open `ultrawideTools.ahk` in Notepad or any other text editor, change the keys at the top, save, and double-click the script to reload it. A key can be turned off by setting it to `""`.

## Settings

Open `ultrawideTools.ahk` in a text editor. The settings are at the top, each explained in the file:

| Setting | Default | What it does |
| --- | --- | --- |
| `KEY_...` | Alt + arrows | The hotkeys |
| `CENTER_RATIO` | `"auto"` | The center slot's share of the screen width. `"auto"` gives 50% on 32:9, 40% on 21:9 and equal thirds on 16:9. Set a number such as `0.5` to choose yourself |
| `BORDERLESS` | `true` | Remove title bars and borders from snapped windows |
| `DARKNESS_LEVELS` | `[128, 179, 217, 255]` | The dimmer steps (255 = black) |
| `RUN_AS_ADMIN` | `false` | Set to `true` to also move windows of apps that run as administrator |

Save the file and double-click it again to reload it.

## Good to know

- Made and tested on Windows 11. It hasn't been tested on Windows 10, where square corners and the hidden border line aren't available.
- Windows of apps running as administrator can only be moved when `RUN_AS_ADMIN` is `true`.
- The slots are worked out per monitor, for the monitor the window is on. The dimmers cover the primary monitor.

## Free for everyone

I hereby grant everyone and anyone permission to use this however they'd like. Copy it, change it, share it, I don't care lol
