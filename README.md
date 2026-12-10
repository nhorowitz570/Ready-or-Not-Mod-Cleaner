# Ready or Not Mod Cleaner

If Ready or Not crashes on startup or acts strange after modding, this script gets it back to a clean install without reinstalling the game.

It doesn't delete anything. Every file it touches gets moved to `Desktop\RoN Mod Cleaner\Cleanup <date>`, and you can put it all back from the menu.

## How to use

1. Download `RoN Mod Cleaner.bat`.
2. If you use Vortex, open it, click **Purge** on the Mods page, and close it. Otherwise Vortex puts the mods straight back.
3. Close the game and double-click the file.
4. Use the arrow keys and Enter to get around. Esc goes back.

It finds the game in any Steam library on its own. If it can't, it asks you to paste the game folder.

## Menu

- **Clean my game**: shows what it found, then moves it out and asks Steam to verify the game files.
- **Options**: pick what gets moved. Your choices are saved for next time.
- **Save my mod list**: writes a .txt of everything installed, including which UE4SS Lua mods are on or off.
- **Make a crash report**: zips the game log, the newest crash and a file listing so you can send it to someone.
- **Install UE4SS 4.0.0**: downloads it from the official RE-UE4SS release, checks the SHA-256, and sets it up for Ready or Not (UE 5.3, default mods off). Any old UE4SS gets moved out first.
- **Put a cleanup back**: undoes a cleanup.

## Options

Things it can move out:

| Option | What |
|---|---|
| Pak mods | `~mods`, `LogicMods` and any .pak/.utoc/.ucas the game didn't ship with |
| UE4SS and loader DLLs | `ue4ss`, `Mods`, `dwmapi.dll`, `xinput1_3.dll`, `version.dll`, `dsound.dll` and similar |
| ReShade | `dxgi.dll`, ReShade ini and log files, `.addon` files, `reshade-shaders` |
| Other extra files in Win64 | anything else in `Binaries\Win64` that isn't part of the game |
| Modded sound banks | `Content\FMOD\Desktop\ModBanks` |
| In-game mod.io downloads | mods from the in-game browser |
| Settings and caches | `%LOCALAPPDATA%\ReadyOrNot\Saved` except `SaveGames`, so graphics and keybinds reset |

It can also save a mod list, make a crash report, run a Steam repair and install UE4SS as part of the cleanup.

Your save games are never touched.

## Notes

- The settings file is at `%APPDATA%\RoN Mod Cleaner\settings.json`.
- To install UE4SS without internet, put `UE4SS_v4.0.0.zip` next to the .bat.
- The .bat starts PowerShell with the script inside it, so there's only one file to share.
