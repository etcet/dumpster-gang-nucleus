# Dumpster Gang: Nucleus Co-op handler

Play [Dumpster Gang](https://store.steampowered.com/app/2870790/) split-screen on one PC with
[Nucleus Co-op](https://github.com/SplitScreen-Me/splitscreenme-nucleus): up to 4 players, one controller each.

![Two players side by side in Dumpster Gang's camp, player 1 hosting](docs/screenshot.jpg)

The game's co-op is online-only. This handler gives each game window its own emulated Steam account
([gbe_fork](https://github.com/Detanup01/gbe_fork)) and its own emulated Epic Online Services account
([EOS-Reimagined](https://github.com/anishgoyal1108/EOS-Reimagined)), so the windows find each other on your PC.
EOS-Reimagined is an **alpha**: expect rough edges.

## Install

1. Download `DumpsterGang-Nucleus-<version>.zip` from [Releases](https://github.com/etcet/dumpster-gang-nucleus/releases).
2. Extract it into Nucleus' `handlers` folder, so that `handlers\Dumpster Gang.js` and `handlers\Dumpster Gang\` exist.
3. In Nucleus, add the game (Auto-Search, or Add Game and pick `RaccoonGame-Win64-Shipping.exe` from
   `Dumpster Gang\RaccoonGame\Binaries\Win64`).
4. In the game's Nucleus options, turn on "Assign Gamepads By Index".

## Play

- Assign one controller per player, choose a layout, and press Play.
- Player 1: Start Game > Play With Friends > Host.
- Everyone else: Start Game > Play With Friends > Join, then pick player 1 under Friends Playing Now.
- DualShock/DualSense pads: use DS4Windows with "Hide DS4 Controller" turned on (it uses HidHide). While
  DS4Windows runs, the game shows PlayStation button prompts.
- Separate audio per player: use Nucleus' per-player audio device setting.

Your normal Steam saves are not touched: each Nucleus player has its own profile and save folder.

## Why these emulators

Nucleus comes with its own Steam and Epic emulators, but neither works with this game, so the handler ships
newer ones:

- **Steam:** Nucleus' built-in Goldberg is too old for the game's Steam library (Steamworks 1.64). It lacks the
  two startup functions the game calls, so the game crashes at launch, and 4 of the 22 Steam interface versions
  the game uses. gbe_fork, the maintained successor of Goldberg, has all of them.
- **Epic:** multiplayer runs on Epic Online Services, even in the Steam version. Hosting a game needs an Epic
  sign-in, and Epic's real servers refuse emulated Steam accounts. Nucleus' bundled Epic emulator (Nemirtingas,
  2022) implements the Epic SDK up to version 1.15, but the game uses 1.19 and needs 13 functions Nemirtingas
  doesn't have. With it, the game's online features never start and it falls back to offline. EOS-Reimagined
  targets the game's SDK version (1.19), provides every Epic function the game uses, and runs a local Epic
  service that the windows share.

Both are built from source here, so every shipped DLL can be traced to its exact source commit (see
`BUILD-INFO.txt`). `AGENTS.md` lists everything that was tried, under "Dead ends".

## Build from source

Needs Windows, Git, Visual Studio 2022 (or Build Tools) with "Desktop development with C++", and PowerShell.

```powershell
git clone https://github.com/etcet/dumpster-gang-nucleus.git
cd dumpster-gang-nucleus
.\tools\build.ps1      # fetches the submodules it needs, builds both emulators, stages build\stage
.\tools\deploy.ps1     # copies the build into D:\nucleus\handlers (-NucleusDir to change)
.\tools\package.ps1    # zips it into dist\ for a release
```

Both emulators are git submodules under `external\`, built from source. `build.ps1` fetches only the submodules
it needs, so clone without `--recurse-submodules`. The first build also compiles gbe_fork's third-party
libraries and takes a while; later builds reuse them. `.\tools\build.ps1 -HandlerOnly` rebuilds just the handler.

`AGENTS.md` has the technical notes: how the handler works, the game's quirks, and how to test.

## License

The handler and scripts are GPL-3.0 (`LICENSE`). EOS-Reimagined is GPL-3.0 and gbe_fork is LGPL-3.0; their
licenses (and gbe_fork's `CREDITS.md` with the licenses of the libraries it includes) ship in the handler
folder, and `BUILD-INFO.txt` there names the exact source commit of each DLL.
Not affiliated with the game's developers, Valve or Epic Games.
