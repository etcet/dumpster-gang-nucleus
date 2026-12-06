# Dumpster Gang: Nucleus Co-op handler

Play [Dumpster Gang](https://store.steampowered.com/app/2870790/) split-screen on one PC with
[Nucleus Co-op](https://github.com/SplitScreen-Me/splitscreenme-nucleus): up to 4 players, one controller each.

The game's co-op is online-only. This handler gives each game window its own emulated Steam account
([gbe_fork](https://github.com/Detanup01/gbe_fork)) and its own emulated Epic Online Services account
([EOS-Reimagined](https://github.com/anishgoyal1108/EOS-Reimagined)), so the windows find each other on your PC.
EOS-Reimagined is an **alpha**: expect rough edges.

## Install

1. Download `DumpsterGang-Nucleus-<version>.zip` from Releases.
2. Extract it into Nucleus' `handlers` folder, so that `handlers\Dumpster Gang.js` and `handlers\Dumpster Gang\` exist.
3. In Nucleus, add the game (Auto-Search, or Add Game and pick `RaccoonGame-Win64-Shipping.exe` from
   `Dumpster Gang\RaccoonGame\Binaries\Win64`).
4. In the game's Nucleus options, turn on "Assign Gamepads By Index". Pick the button prompts you want.

## Play

- Assign one controller per player, choose a layout, and press Play.
- Player 1: Start Game > Play With Friends > Host.
- Player 2: Start Game > Play With Friends > Join, then pick player 1 under Friends Playing Now.
- DualShock/DualSense pads: use DS4Windows (Xbox 360 emulation) with HidHide hiding the real pads, and set
  "Button prompts" to PlayStation.
- Separate audio per player: use Nucleus' per-player audio device setting.

Your normal Steam saves are not touched: each Nucleus player has its own profile and save folder.

## Build from source

Needs Windows, Git, Visual Studio 2022 (or Build Tools) with "Desktop development with C++", and PowerShell.

```powershell
git clone --recurse-submodules <this repo>
cd dumpster-gang-nucleus
.\tools\build.ps1      # builds EOS-Reimagined, runs its tests, fetches gbe_fork, stages build\stage
.\tools\deploy.ps1     # copies the build into D:\nucleus\handlers (-NucleusDir to change)
.\tools\package.ps1    # zips it into dist\ for a release
```

Antivirus software often quarantines gbe_fork's release archive. If the download is blocked, get
`release/regular/x64/steam_api64.dll` from the archive pinned in `deps/gbe_fork.json` and run
`.\tools\build.ps1 -GbeFrom <path to steam_api64.dll>`. Only a DLL matching the pinned SHA-256 is accepted.

`AGENTS.md` has the technical notes: how the handler works, the game's quirks, and how to test.

## License

The handler and scripts are GPL-3.0 (`LICENSE`). EOS-Reimagined is GPL-3.0 and gbe_fork is LGPL-3.0; their
licenses ship in the handler folder, and `BUILD-INFO.txt` there names the exact source of each DLL.
Not affiliated with the game's developers, Valve or Epic Games.
