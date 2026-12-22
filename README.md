# ultrawideTools

An [AutoHotkey v2](https://www.autohotkey.com/) script that splits an ultrawide monitor into three slots (left, center and right) and snaps windows into them with one key press. Snapped windows lose their borders and fill their slot exactly, with no gaps.

It's built for ultrawide monitors, but should work on any screen shape.

[![Download ultrawideTools.ahk](https://img.shields.io/badge/Download-ultrawideTools.ahk-2ea44f?style=for-the-badge&logo=autohotkey&logoColor=white)](https://github.com/Frequill/ultrawide-tools/releases/latest/download/ultrawideTools.ahk)

Save the script anywhere on your PC. With [AutoHotkey v2](#install) installed, just double-click it and you're good to go.

## Demo

https://github.com/user-attachments/assets/9c05d4c1-cbbf-4e69-b916-4c1489afaa4d

🔊 The video has narration, so turn the sound on in the player.

## Gaming in 16:9 on an ultrawide

Gaming on ultrawide is often a mixed bag. Sometimes games don't support ultrawide aspect ratios, other times you just want to play a game in regular widescreen (16:9), but that often gives you black bars...

With ultrawideTools, run the game **in windowed mode** at 16:9 instead, and snap it to the center slot:

1. Press **Alt+Down** to hide the taskbar, so the full screen height is free.
2. In the game, pick **windowed** mode and a 16:9 resolution that matches your screen height (2560×1440 on a 5120×1440 or 3440×1440 monitor, 1920×1080 on a 3840×1080 or 2560×1080 monitor).
3. Click the game window and press **Alt+Up**.

**Mouse off, or picture stretched?** Some older games don't notice that their window was resized. Press **Alt+Shift+Up** instead: it centers the game without resizing it, with black around it.

On an ultrawide monitor, the center slot is exactly a 16:9 screen, so the game becomes a borderless 16:9 picture in the middle, at its full resolution, without scaling. Next to it you get:

- **Space on the sides** for a guide, chat, Discord or youtube/twitch etc, each snapped with Alt+Left / Alt+Right.
- **Dimmers** (Alt+Shift+Left / Right) that darken the side slots step by step, down to black, so the game stands alone without distractions. They're click-through, so the windows under them still work, steam/discord notifications will STILL show up, even if that part of the screen is otherwise dimmed.

Exclusive fullscreen games can't be moved this way; switch them to windowed mode first.

## Features

- **Three slots:** snap the active window to the left, center or right part of the screen. Press the same key again to put it back exactly where it was.
- **Gap-free and borderless:** snapped windows fill their slot to the pixel, with square corners and no border line. Apps that draw their own title bar (Chrome, Discord, VS Code, File Explorer, Windows Terminal...) keep their own buttons and look right.
- **Taskbar toggle:** hide the taskbar completely (no pop-up when the mouse touches the edge) and give its space to your windows, or bring it back.
- **Side dimmers:** darken the left and/or right slot in several steps.
- **Automatic 16:9 center:** on any ultrawide, the center slot is a 16:9 screen at the monitor's full height (1080p, 1440p or 4K, depending on the monitor). On regular 16:9 monitors you get three equal slots. You can also set the width yourself.
- **Rebindable hotkeys:** every key can be changed by editing the script in Notepad or any other text editor.
- **Self-healing:** hotkeys, the hidden taskbar and the dimmers recover by themselves after sleep, lock/unlock, Explorer restarts and monitor changes.
- **Safe exit:** windows get their borders back and the taskbar returns when you exit the script normally.

## Install

1. Install **AutoHotkey v2**. Either run this in PowerShell or a terminal:

   ```powershell
   winget install --id AutoHotkey.AutoHotkey -e
   ```

   or download the installer from [autohotkey.com](https://www.autohotkey.com/).

2. [Download `ultrawideTools.ahk`](https://github.com/Frequill/ultrawide-tools/releases/latest/download/ultrawideTools.ahk), put it anywhere you like and double-click it. A green **H** icon in the system tray shows it's running (Windows may hide it under the **^** arrow).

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
| Alt+Shift+Up | Center the active window without resizing it, for games where the mouse is off after Alt+Up |
| Alt+Right | Snap the active window to the right slot (press again to put it back) |
| Alt+Down | Hide / show the taskbar |
| Alt+Shift+Left | Cycle the left dimmer (darker on each press, then off) |
| Alt+Shift+Right | Cycle the right dimmer |
| Alt+Shift+Down | Reset everything: release all windows, show the taskbar, turn off the dimmers |

Snapping a window into a slot that's taken puts the window that was there back where it came from.

**All hotkeys are rebindable.** The script itself can be opened with any text editor, like Notepad. This section at the top is where you can change the keybindings if you'd like:

```autohotkey
; ------------------------------------------------------------
; HOTKEYS - change the keys here
;   ! = Alt   + = Shift   ^ = Ctrl   # = Win        e.g. "#!vk25" = Win+Alt+Left
;   Arrow keys are written as key codes: vk25 = Left, vk26 = Up, vk27 = Right, vk28 = Down.
;   That's on purpose: written as "Left" etc. they still work, but through AutoHotkey's
;   keyboard hook, which Windows can silently drop after lock/unlock, sleep or heavy load.
;   Letters and F-keys can be written normally ("^!s", "^!F9"). Use "" to turn a key off.
;   Pick combos Windows doesn't use itself (not Win+Left, Win+A...), or they fall back to the hook.
; ------------------------------------------------------------
KEY_SNAP_LEFT     := "!vk25"     ; Alt+Left         snap to the left slot
KEY_SNAP_CENTER   := "!vk26"     ; Alt+Up           snap to the center slot
KEY_SNAP_RIGHT    := "!vk27"     ; Alt+Right        snap to the right slot
KEY_CENTER_AS_IS  := "!+vk26"    ; Alt+Shift+Up     center without resizing (for games where the mouse is off)
KEY_TASKBAR       := "!vk28"     ; Alt+Down         hide / show the taskbar
KEY_DIM_LEFT      := "!+vk25"    ; Alt+Shift+Left   cycle the left dimmer
KEY_DIM_RIGHT     := "!+vk27"    ; Alt+Shift+Right  cycle the right dimmer
KEY_RESET         := "!+vk28"    ; Alt+Shift+Down   reset everything (windows, taskbar, dimmers)
```

Save the file and double-click the script again to reload it with your new keys.

## Settings

Open `ultrawideTools.ahk` in a text editor. The settings are at the top, each explained in the file:

| Setting | Default | What it does |
| --- | --- | --- |
| `KEY_...` | Alt + arrows | The hotkeys |
| `CENTER_RATIO` | `"auto"` | How wide the center slot is. `"auto"` makes it 16:9 at the monitor's full height on ultrawides (2560×1440 on 5120×1440 and 3440×1440) and gives three equal slots on 16:9 monitors. Set a share of the screen width such as `0.4` to choose yourself, for example for wider side slots on 21:9 |
| `BORDERLESS` | `true` | Remove title bars and borders from snapped windows |
| `DARKNESS_LEVELS` | `[128, 179, 217, 255]` | The dimmer steps (255 = black) |
| `RUN_AS_ADMIN` | `false` | Set to `true` to also move windows of apps that run as administrator |

Save the file and double-click it again to reload it.

## Good to know

- Made and tested on Windows 11. It hasn't been tested on Windows 10; removing the rounded corners and the border line around windows is a Windows 11 feature.
- Windows of apps running as administrator can only be moved when `RUN_AS_ADMIN` is `true`.
- The slots are worked out per monitor, for the monitor the window is on. The dimmers cover the primary monitor.

## Free for everyone!

I hereby grant everyone and anyone permission to use this however they'd like. Copy it, change it, share it, I don't care lol
