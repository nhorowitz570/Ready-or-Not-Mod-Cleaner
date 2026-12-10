# Ready or Not Mod Cleaner

If Ready or Not crashes on startup or acts strange after modding, this gets it back to a clean install without reinstalling the game. It can also turn single mods on and off, find mods that fight over the same files, and look through crash reports for the usual causes.

It doesn't delete anything. A cleanup moves every file to `Desktop\RoN Mod Cleaner\Cleanup <date>`, and Undo a cleanup puts it all back.

## How to use

1. Download `RoN Mod Cleaner.bat`.
2. If you use Vortex, open it, click **Purge** on the Mods page, and close it. Otherwise Vortex puts the mods straight back.
3. Close the game and double-click the file.

Click around with the mouse, or use the arrow keys, Enter and Esc. Number keys jump to a page.

It finds the game in any Steam library on its own. If it can't, set it on the Game folder page.

## Pages

- **Clean my game**: tick what to move out, then Start cleaning. Your choices are saved for next time.
- **Mods**: every pak mod and UE4SS Lua mod, on or off. Click one to flip it. Pak mods that are off wait in `%APPDATA%\RoN Mod Cleaner\disabled`. Mods marked `!` are older than the last game update, which is the most common reason a mod breaks.
- **Conflicts**: reads every pak mod and lists the ones that replace the same game files, with a guess at which one wins.
- **Diagnose a crash**: reads the newest crash report, the game log and the UE4SS log. It points out things like a crash inside UE4SS or a driver, outdated mods, UE4SS set up for the wrong engine version, and mods installed twice.
  - **Copy for AI** puts a ready-made question on your clipboard with your mod list, the crash and the logs, for ChatGPT, Claude or similar. Your Windows user name is taken out of the paths. It also saves a copy as a .txt.
  - **Crash report** zips the log and newest crash so you can send it to someone.
- **UE4SS**: shows what's installed and installs 4.0.0 from the official RE-UE4SS release. It checks the SHA-256 and sets it up for Ready or Not (UE 5.3, default mods off). Any old UE4SS gets moved out first.
- **Undo a cleanup**: puts an earlier cleanup back.

## What Clean my game can move

| Option | What |
|---|---|
| Pak mods | `~mods`, `LogicMods` and any .pak/.utoc/.ucas the game didn't ship with |
| UE4SS and loader DLLs | `ue4ss`, `Mods`, `dwmapi.dll`, `xinput1_3.dll`, `version.dll`, `dsound.dll` and similar |
| ReShade | `dxgi.dll`, ReShade ini and log files, `.addon` files, `reshade-shaders` |
| Other extra files in Win64 | anything else in `Binaries\Win64` that isn't part of the game |
| Other extra files in the game folder | anything in `Engine`, `ReadyOrNot\Content` or the main folder that isn't in the game's own file list (`Manifest_NonUFSFiles_Win64.txt`) |
| Modded sound banks | `Content\FMOD\Desktop\ModBanks` |
| In-game mod.io downloads | mods from the in-game browser |
| Settings and caches | `%LOCALAPPDATA%\ReadyOrNot\Saved` except `SaveGames`: Engine.ini, GameUserSettings.ini, Input.ini, logs and shader caches. Graphics and keybinds reset |

It can also save a mod list, make a crash report, clear Steam launch options, run a Steam repair and install UE4SS as part of the cleanup.

The Steam repair is what fixes mods that overwrote the game's own files, like replaced sound banks. Leave it on unless you know you don't need it.

Launch options can only be changed while Steam is closed. If Steam is open, the cleaner shows them and tells you where to clear them.

It leaves alone your save games, screenshots, Steam Cloud files and Vortex's own bookkeeping files.

## Notes

- The conflict finder uses [repak](https://github.com/trumank/repak) to read pak files. The first scan downloads it (about 2 MB) from its GitHub release and checks the SHA-256. To skip the download, put `repak_cli-x86_64-pc-windows-msvc.zip` next to the .bat.
- To install UE4SS without internet, put `UE4SS_v4.0.0.zip` next to the .bat.
- Settings, repak and turned-off mods live in `%APPDATA%\RoN Mod Cleaner`.
- If Vortex manages your mods, turn them on and off in Vortex instead. Changes made here show up in Vortex as external changes.
- It sizes its own window. From Windows Terminal it opens a plain console window instead, since Terminal can't be resized by a script.
- The .bat starts PowerShell with the script inside it, so there's only one file to share.
