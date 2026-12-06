# Dumpster Gang: Nucleus Co-op handler

Notes for agents working on this handler. Status (2026-12-05): **working** in Nucleus with both emulators
built from source (EOSR and gbe_fork, MSVC). Two players on one PC with two DS4s: host and join, a mission,
menus, PlayStation button prompts and per-player audio were each checked. A DS4 that dropped out mid-game
reconnected and kept working.

## Repo layout

| Path | What |
|---|---|
| `handler/Dumpster Gang.js` | The handler. Its header comments explain each workaround. |
| `handler/Dumpster Gang/` | Optional extra static files for the handler folder (none yet). DLLs are never committed. |
| `external/eos-reimagined` | Git submodule: EOS-Reimagined Epic emulator (GPL-3.0), built from source. Pinned to `v0.1.0-alpha.1`. |
| `external/gbe_fork` | Git submodule: gbe_fork Steam emulator (LGPL-3.0), built from source. Pinned to `release-2026_09_27`. Only its `api_regular` x64 project is built. |
| `tools/build.ps1` | Builds both emulators, runs EOSR's tests, then stages everything in `build/stage`, laid out like Nucleus' `handlers` folder, with `BUILD-INFO.txt` and all licenses. `-HandlerOnly` reuses both emulator builds; `-SkipEosr`, `-SkipGbe` reuse one; `-SkipTests` skips EOSR's tests; `-RebuildGbeDeps` forces gbe_fork's libraries to rebuild. |
| `tools/deploy.ps1` | Mirrors `build/stage` into `D:\nucleus\handlers` (keeps `*.log`). |
| `tools/package.ps1` | Zips `build/stage` into `dist/DumpsterGang-Nucleus-<VERSION>.zip`. |
| `dev/` | Jint test host (see "Testing without Nucleus"). |
| `VERSION` | Handler version, used in the zip name and BUILD-INFO. |

`build/`, `dist/`, `dev/bin/` and `*.log` are ignored.

Workflow: edit `handler/`, run `tools/build.ps1 -HandlerOnly`, then `dev/test-handler.ps1`, then `tools/deploy.ps1`, then test in Nucleus.

**gbe_fork build notes:**
- Its build tools (premake, CMake, 7-Zip) and library sources live in nested submodules that point at branches of gbe_fork's own repo. `build.ps1` initializes only the four Windows ones (`third-party/{common,deps,build}/win`, `third-party/deps/common`), so don't clone with `--recurse-submodules`: that also pulls the Linux branches.
- Its scripts need LF line endings: `build.ps1` checks out with `core.autocrlf=false` and sets that in each of those repos.
- Step 1, slow, only when the library sources change (`build/gbe-deps.stamp`): `premake5-deps.lua` builds curl, protobuf, mbedtls, zlib, etc. into `external/gbe_fork/build/deps`.
- Step 2: `premake5.lua` generates `gbe.sln`, then MSBuild builds `api_regular`, which outputs `external/gbe_fork/build/win/vs2022/release/regular/x64/steam_api64.dll`.
- The libraries are linked statically, so `gbe_fork-CREDITS.md` (their licenses) ships with the DLL.
- Microsoft Defender quarantined gbe_fork's prebuilt release archive twice, which is one reason for building from source. If Defender flags a build output, tell the user. Never change Defender settings.
- The previously used prebuilt DLL (release-2026_09_27, `release/regular/x64`) had SHA-256 `70d9826a…5445ea9`. Ours won't match byte-for-byte (different build machine, no fake signature).

## Environment

- **Game:** Steam app 2870790, Unreal Engine 5.8, at `C:\Program Files (x86)\Steam\steamapps\common\Dumpster Gang`.
  - Real exe: `RaccoonGame\Binaries\Win64\RaccoonGame-Win64-Shipping.exe`. The root `RaccoonGame.exe` only launches it.
  - Steam library: `Engine\Binaries\ThirdParty\Steamworks\Steamv164\Win64\steam_api64.dll` (Steamworks 1.64).
  - Epic library: `Engine\Binaries\Win64\EOSSDK-Win64-Shipping.dll`. It is delay-loaded, and the game imports 300 functions from it.
- **Nucleus Co-op:** `D:\nucleus` (Nucleus Co-op 2.4.2 per its UI and readme; the exe's file version still says 2.3.0.0. Jint 2.11.58).
  - Instances live in `D:\nucleus\content\DumpsterGang\Instance{n}` and are deleted after each session.
  - Each player's profile folder is `%USERPROFILE%\NucleusCoop\Player{n}`.
  - Nucleus's own log: `D:\nucleus\debug-log.txt`. The handler's own logs: `D:\nucleus\handlers\Dumpster Gang\handler-playerN.log`, `junction-playerN.log`.
- **Controllers:** two DS4s through DS4Windows (Xbox 360 emulation) with HidHide hiding the real pads. In the game's Nucleus options, turn on "Assign Gamepads By Index".
- **Audio:** use Nucleus's per-player audio routing to give each player a separate output device.
- **Tools:** Git, GitHub CLI (`gh`), Visual Studio 2022 Community with the C++ workload (its CMake is used; none on PATH). No real Python (only the Store stub), so EOSR's two Python tests are skipped.
  - EOSR's tests open sockets, so Windows Firewall asks about each test exe on a fresh build. Cancel is fine: the tests only talk to each other on this PC. The user doesn't want firewall rules for them; earlier ones were removed.

## What Game.Play does, in order

1. Sets start arguments `-windowed -ResX -ResY -nosplash` and edits the player's `GameUserSettings.ini` (windowed mode, instance size).
2. Writes the player's `Engine.ini`:
   - `UIScaleRule=ScaleToFit`, so the menus aren't cropped in tall side-by-side windows.
   - `dg.Glyphs.BrandOverride`: 1 (PlayStation) while DS4Windows runs, else -1 (the game's own detection, which sees DS4Windows pads as Xbox). It checks with `tasklist` through cmd; the result is in `tasklist-playerN.log`.
3. Replaces the instance's `RaccoonGame\Content\Paks` folder of file symlinks with a **junction** to the real Paks folder.
   - It only deletes entries that carry the reparse-point flag.
   - It verifies the junction afterwards and throws a clear error if it doesn't work.
4. Copies gbe_fork and writes its `steam_settings`. Each player gets Steam ID `76561199023125438 + PlayerID`, built as a string.
5. Copies EOS-Reimagined over the instance's Epic DLL.

The real game files are never modified. Both DLLs are listed in `FileSymlinkExclusions`, so each instance gets real copies to replace.

## Hard-won facts

**Nucleus (some contradict its readme):**
- `Context.RootInstallFolder` is the **exe folder** (`...\RaccoonGame\Binaries\Win64`), not the game root.
- `Context.Log` writes nothing to `debug-log.txt`. Log to your own file instead.
- `Game.Play` runs after Nucleus links the files, in the non-elevated Nucleus process. File symlinks are impossible there (error 1314); junctions work.
- `Context.StartProcess(path, args, asAdmin)` checks `File.Exists(path)`, uses ShellExecute and doesn't wait.
  - Pass the full `cmd.exe` path: `System.Environment.GetEnvironmentVariable("ComSpec")`.
  - Poll for the result.
- `Game.AddOption(title, desc, key, [choices])` adds a choice to the options screen; the first choice is the default. Read it back with `Context.Options[key]`. Any option adds a second setup page, so this handler has none: the whole setup is one page.
- `Game.Folder` is `handlers\<handler name>`: the handler reads its DLLs from there and writes its logs there.

**Jint (handler engine):**
- Scripts can reach only `Nucleus.Gaming` and mscorlib, so `System.Diagnostics` is unavailable ("can't be used as constructor").
- Enum `.ToString()` fails. Use bitwise tests instead, e.g. `fileInfo.Attributes & 1024` for ReparsePoint.
- .NET arrays expose `.length`.
- Steam64 IDs lose precision as JS numbers. Build them as strings.

**The game:**
- Cross-drive file symlinks to .pak/.ucas/.utoc files report size 0, and the game crashes with a null read on FAsyncLoadingThread. That's why the handler uses the junction.
- "Failed to open descriptor file ../../../RaccoonGame/RaccoonGame.uproject" means the paks didn't mount. The `.uproject` lives inside the pak.
- The game **deletes the user `Engine.ini`** a few seconds after reading it, so write it before every launch.
- Multiplayer is Epic-based (`oss=EOS`, with Steam used only for sign-in). The host flow requires an Epic sign-in, and no setting turns that off.
- Best diagnostic: `Saved\OnlineDebug.log`, in the player's profile folder under `AppData\Local\RaccoonGame\`. The shipping build writes no UE logs.
  - Crash reports go to `Saved\Crashes`.
  - For crashes that escape UE, check Windows Event Log → Application, event 1000.
- Joining: Start Game > Play With Friends > Host on player 1. On player 2: Play With Friends > Join > Friends Playing Now.
- Start-up timing (2026-12-05, `PauseBetweenStarts = 5`, was 15): P1 window at ~8 s after Play, P2 starts at ~19 s, both placed at ~51 s (about 60 s with 15). Nucleus places each window when the next one opens (`ResetWindows`); the last window is placed only ~30 s after it appears, while the game loads. EOS-Reimagined claims profile slots with lock files, so starts close together are safe.
- A window in gameplay captures the mouse. Press Esc there to free it (controllers are unaffected).
  - With two windows (fake focus) both clip and re-centre the real cursor, so it sticks mid-screen and jiggles. The handler turns on ProtoInput's SetCursorPos, GetCursorPos and ClipCursor hooks against this. Confirmed 2026-12-05: the cursor stays hidden and free, and appears only when the mouse is moved.

**EOS-Reimagined:**
- Each window's emulated Epic profile lives in `%LOCALAPPDATA%\eos-reimagined` (one profile slot per running copy). `EOSR_DATA_DIR` overrides the folder.
- Upstream's release DLL is cross-built with MinGW; we build with MSVC (upstream CI runs its tests on MSVC too). The DLLs differ byte-for-byte, so retest in game after changing the toolchain or the pinned commit.

## Dead ends (don't retry without a new reason)

- **Nucleus's built-in Goldberg** (`Game.UseGoldberg`): it lacks `SteamInternal_SteamAPI_Init` and `SteamInternal_GameServer_Init_V2`, so the game crashes with 0xC06D007F. Still true in Nucleus 2.4.2: its `utils\GoldbergEmu` DLLs (2025, from its Goldberg updater) export neither function.
  - Static check (2026-12-05): the game (Steamworks 1.64) imports 16 Steam functions; Nucleus' Goldberg lacks those 2 (newer SDK startup functions). The game also asks for 22 interface versions by name, and Goldberg has none of these 4: `STEAMAPPS_INTERFACE_VERSION009`, `SteamFriends018`, `STEAMUGC_INTERFACE_VERSION021`, `STEAMUSERSTATS_INTERFACE_VERSION013`. gbe_fork (release-2026_09_27) has all 16 functions and all 22 interfaces.
- **Nucleus's bundled Nemirtingas Epic emulator** (v0.12.0, 2022; still the bundled build in Nucleus 2.4.2, whose release notes never mention it):
  - Without a config it crashes inside the emulator (0xC0000409).
  - With a config the game starts, but Epic's online system fails and the game falls back to `oss=NULL`.
  - Why (static check, 2026-12-05): the game ships Epic SDK **1.19.1.2**, and Nemirtingas implements SDK versions only up to **1.15.1**. Of the 300 EOS functions the game imports (delay-loaded), Nemirtingas lacks 13, all newer API: `EOS_Connect_Logout`, `EOS_Ecom_QueryOwnershipBySandboxIds`, `EOS_Lobby_{Add,Remove}NotifyLeaveLobbyRequested`, `EOS_P2P_{Add,Remove}NotifyPeerConnectionInterrupted`, `EOS_Sanctions_CreatePlayerSanctionAppeal`, `EOS_Sessions_{Add,Remove}NotifyLeaveSessionRequested`, `EOS_UI_SetToggleFriendsButton`, `EOS_UserInfo_BestDisplayName_Release`, `EOS_UserInfo_CopyBestDisplayName`, `EOS_UserInfo_CopyBestDisplayNameWithPlatform`. Calling any of them would crash with 0xC06D007F. EOS-Reimagined targets 1.19.1.2 and exports all 300.
  - Not proven: why the fallback happened before any missing function was called. Most likely the EOS platform failed to start because the game passes 1.19-era option versions that Nemirtingas doesn't accept. The shipping build writes no Unreal logs, so confirming this would need a debugger or an API monitor.
- **Real Epic servers** reject gbe's Steam tickets (`EOS_Connect_ExternalTokenValidationFailed`).
- **Steam-only `Engine.ini`** (`DefaultPlatformService=Steam`): Steam works (`oss=STEAM`), but hosting aborts with "Not connected to online services".
- **Real Steam without gbe_fork** (tested 2026-12-05, both windows on the user's real Steam account, source-built EOS-Reimagined):
  - Both windows start, EOS sign-in succeeds with the real Steam ticket (EOSR ignores the ticket's contents), and hosting works.
  - Friends Playing Now stays empty: it lists Steam friends' lobbies, and one account can't see its own.
  - Invite Code finds the host's session through EOS, but the join fails at once (`EOS JoinSession result=UnknownError`). The game starts its session as soon as it creates it, with join-in-progress off (`jip=0`), and EOSR's `join_session` refuses to join a session that has started unless join-in-progress is on.
  - Revisit if EOSR changes that check, e.g. if real EOS turns out to allow it. Then a "Real Steam" option could drop gbe_fork.
  - Caution: real-Steam test copies write to the user's real `SaveGames\<SteamID>` folder, and Steam Cloud uploads it. That test added `FurnitureData_i.sav` and `LobbyItems_i.sav` (left in place, already synced).

## Changing an emulator (EOS-Reimagined or gbe_fork)

The same applies to `external/gbe_fork` (upstream `Detanup01/gbe_fork`, default branch `dev`). Below, EOS-Reimagined is the example.

- Work in `external/eos-reimagined` on a branch; `origin` should be the user's fork (`etcet/EOS-Reimagined`) and `upstream` the original. Push the branch to the fork and open the PR against upstream with `gh pr create --repo anishgoyal1108/EOS-Reimagined`.
- To ship a patched build before upstream merges it, commit the new submodule commit in this repo. It must be pushed to the fork, or clones can't fetch it.
- To update to a new upstream release: `git -C external/eos-reimagined fetch upstream --tags`, check out the tag, rebuild, retest in game, commit the submodule bump.

## Testing without Nucleus

- **Jint host (`dev/`):** runs the staged handler's `Game.Play()` in Nucleus's own script engine, configured as Nucleus does it. It reproduces Nucleus's Jint errors exactly. It needs Nucleus installed (it links Nucleus's `Jint.dll` and `Nucleus.Gaming.dll`).
  - Run `tools/build.ps1 -SkipEosr`, then `dev/test-handler.ps1`. It builds the host the first time and runs `Game.Play()` against a fake instance in `%TEMP%`.
  - It checks the junction, both DLLs, `configs.user.ini` and `Engine.ini`, then cleans up.
  - Paks scenarios (`-Scenario`): `missing` (default), `junction`, `plain` (non-link files, which must never be deleted), and `links` (real symlinks; needs admin rights or Developer Mode).
  - `-Probe "<js>", ...` evaluates expressions instead, to check what Jint allows. `-Keep` leaves the fake instance for inspection.
  - `Context` is a stub, so add any new `Context` member the handler starts using to `dev/JintHost.cs`.
- **Real launches:**
  - Build test copies: copy the game files except Paks, junction Paks, then add the gbe DLL and `steam_settings` and the EOS-Reimagined DLL.
  - Give each copy its own `EOSR_DATA_DIR` folder.
  - These copies share your real `%LOCALAPPDATA%\RaccoonGame`. Back up `Saved\Config` first, and afterwards delete the test Steam ID save folders.
  - Clicking the windows with computer control needs access granted for the copy's exe path and for `nvidia overlay.exe`.
  - In a Nucleus session, grant `D:\nucleus\content\DumpsterGang\Instance{n}\RaccoonGame\Binaries\Win64\RaccoonGame-Win64-Shipping.exe` *before* the first screenshot: a screenshot minimizes windows of apps not granted.
- **Safety:**
  - Remove a junction with `[IO.Directory]::Delete(path, $false)` *before* any recursive delete.
  - Never modify files under the Steam install.

## Publishing

- Bump `VERSION`, commit, run `tools/build.ps1` (with tests) and `tools/package.ps1`. The packager warns if the build came from uncommitted changes.
- (L)GPL: the zip ships both emulator DLLs, so their exact sources must stay available. BUILD-INFO.txt names each repo and commit, so keep those commits pushed to the submodules' remotes (the user's forks once they exist).
- Before attaching a new zip to a release, scan both DLLs on VirusTotal.
  - 2026-12-05: both current builds scanned, 0 detections from 69 engines each (4 engines could not process them). EOSR `b67eb091…82bee5`, gbe_fork `bc38edc9…5c7660ca`. Release with `build.ps1 -HandlerOnly` to ship these exact files; a rebuild changes the hashes and needs a new scan.

## Open items

- EOS-Reimagined is an alpha; its developer plans a tested release around January 2027.
- A game update that changes the Steam or Epic library, or the folder layout, may need handler changes. Start from `handler-player1.log` and `OnlineDebug.log`.
