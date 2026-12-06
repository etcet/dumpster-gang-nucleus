// Nucleus Co-op handler - Dumpster Gang (Steam 2870790, Unreal Engine 5.8)
// License: GPL-3.0. The handler folder's BUILD-INFO.txt lists the exact emulator versions and checksums.
//
// How it works: each instance gets its own emulated Steam account via gbe_fork (the maintained
// Goldberg fork). The instances see each other as LAN Steam "friends" and join through Steam lobbies.
//
// STEAM EMULATOR: Nucleus' built-in Goldberg (Game.UseGoldberg) is NOT used. It lacks
// SteamInternal_SteamAPI_Init / SteamInternal_GameServer_Init_V2, which this game (Steamworks 1.64)
// imports, so the game crashed at start with 0xC06D007F. Instead Game.Play copies gbe_fork's
// steam_api64.dll from this handler's folder ("handlers\Dumpster Gang\steam_api64.dll") and writes
// gbe_fork's steam_settings for each player.
//   Source: github.com/Detanup01/gbe_fork (LGPL-3.0), built from source: the source repo has it as the
//   external/gbe_fork git submodule; BUILD-INFO.txt names the exact commit.
//
// EPIC (EOS) EMULATOR: the game's multiplayer needs an Epic Online Services sign-in, which real Epic
// servers refuse for an emulated Steam account. Game.Play copies EOS-Reimagined's
// EOSSDK-Win64-Shipping.dll from this handler's folder into each instance; it signs each window in to a
// local, emulated Epic, and the windows find each other on this PC. Players then join through
// Play With Friends > Join > Friends Playing Now.
//   Source: github.com/anishgoyal1108/EOS-Reimagined (GPL-3.0, alpha!), built from source: the source repo
//   has it as the external/eos-reimagined git submodule; BUILD-INFO.txt names the exact commit.
//   Each player's emulated Epic identity lives in %LOCALAPPDATA%\eos-reimagined (one profile slot per copy).
// Nucleus' bundled Nemirtingas Epic Emu (Game.UseNemirtingasEpicEmu) is NOT used: its 2022 build does not
// start Epic's online system for this game, which then falls back to offline mode.
//
// FALLBACKS (edit below if something doesn't work):
//  - Playing DS4 pads WITHOUT DS4Windows:
//      set Game.ProtoInput.UseDinputRedirection = true; (no rumble, check button layout).

// GAME DATA: Nucleus links files into each instance as file symlinks. Unreal's asset loader crashes
// (null read on FAsyncLoadingThread) when its .pak/.ucas/.utoc files are cross-drive file symlinks, which
// report a size of 0. Game.Play therefore replaces the instance's RaccoonGame\Content\Paks folder with a
// directory junction to the real Paks folder, so the files report their true sizes.

Game.GUID = "DumpsterGang";
Game.GameName = "Dumpster Gang";
Game.SteamID = "2870790";
Game.ExecutableName = "RaccoonGame-Win64-Shipping.exe";
Game.ExecutableContext = ["tbb12.dll"];
Game.BinariesFolder = "RaccoonGame\\Binaries\\Win64";
Game.MaxPlayers = 4;
Game.MaxPlayersOneMonitor = 4;
Game.SymlinkGame = true;
Game.SymlinkExe = false;
Game.HandlerInterval = 100;
Game.PauseBetweenStarts = 5; // seconds. EOS-Reimagined locks its profile slot, so copies starting close together get separate profiles.
Game.ForceFinishOnPlay = true;
Game.SupportsPositioning = true;
Game.SupportsKeyboard = false;
Game.DPIHandling = true;

// Shown in Nucleus' narrow "Handler Notes" panel, so it stays short: just how to get into one game.
Game.Description =
  "*<Player 1|98,226,76>*\nStart Game > Play With Friends > Host\n\n" +
  "*<Everyone else|98,226,76>*\nStart Game > Play With Friends > Join > Friends Playing Now";

// No Game.AddOption: any option adds a second setup page in Nucleus. Button prompts are picked
// automatically in Game.Play instead (PlayStation while DS4Windows runs, otherwise the game's own choice).

// ---------- Steam emulation (gbe_fork, set up in Game.Play) ----------
Game.UseGoldberg = false;
// Real copies per instance (not links), so replacing them never touches the original game files.
Game.FileSymlinkExclusions = ["steam_api64.dll", "EOSSDK-Win64-Shipping.dll"];

// ---------- Epic emulation: EOS-Reimagined, set up in Game.Play (Nemirtingas disabled, see note at top) ----------
Game.UseNemirtingasEpicEmu = false;

// ---------- Per-player config / saves ----------
Game.UseNucleusEnvironment = true;
Game.UserProfileConfigPath = "AppData\\Local\\RaccoonGame\\Saved\\Config\\Windows";
Game.UserProfileSavePath = "AppData\\Local\\RaccoonGame\\Saved\\SaveGames";

// ---------- Windows ----------
Game.Hook.ForceFocus = false;
Game.Hook.ForceFocusWindowName = "Dumpster Gang";
Game.HasDynamicWindowTitle = true;
Game.SetWindowHook = true;
Game.ResetWindows = true;
Game.HideTaskbar = true;
Game.HookFocus = true;
Game.FakeFocus = true;

// ---------- Controllers (XInput, DS4 via DS4Windows) ----------
Game.Hook.CustomDllEnabled = false;
Game.Hook.XInputEnabled = false;
Game.Hook.XInputReroute = false;
Game.Hook.DInputEnabled = false;
Game.Hook.DInputForceDisable = false;

Game.ProtoInput.InjectStartup = false;
Game.ProtoInput.InjectRuntime_RemoteLoadMethod = false;
Game.ProtoInput.InjectRuntime_EasyHookMethod = true;
Game.ProtoInput.InjectRuntime_EasyHookStealthMethod = false;
Game.ProtoInput.FocusHooks = true;
Game.ProtoInput.BlockedMessages = [0x0008]; // WM_KILLFOCUS
// In gameplay each window keeps clipping and re-centring the mouse (fake focus makes every window think it is
// in front), so the real cursor got stuck mid-screen and jiggled, and the game could switch to keyboard prompts.
// These hooks make the games move and clip ProtoInput's invisible fake cursor instead of the real one.
Game.ProtoInput.SetCursorPosHook = true;
Game.ProtoInput.GetCursorPosHook = true;
Game.ProtoInput.ClipCursorHook = true;
Game.ProtoInput.ClipCursorHookCreatesFakeClip = true;
Game.ProtoInput.XinputHook = true;
Game.ProtoInput.UseOpenXinput = true;
Game.ProtoInput.UseDinputRedirection = false;

Game.Play = function () {
  Context.StartArguments = "-windowed -ResX=" + Context.Width + " -ResY=" + Context.Height + " -nosplash";

  // --- Force windowed at the instance size in this player's GameUserSettings.ini ---
  var cfgDir = Context.EnvironmentPlayer + Context.UserProfileConfigPath;
  var cfg = cfgDir + "\\GameUserSettings.ini";
  System.IO.Directory.CreateDirectory(cfgDir);
  if (!System.IO.File.Exists(cfg)) {
    Context.WriteTextFile(cfg, ["[/Script/Engine.GameUserSettings]"]);
  }
  var sec = "/Script/Engine.GameUserSettings";
  Context.ModifySaveFile(cfg, cfg, Nucleus.SaveType.INI, [
    new Nucleus.IniSaveInfo(sec, "bUseVSync", "False"),
    new Nucleus.IniSaveInfo(sec, "FullscreenMode", "2"),
    new Nucleus.IniSaveInfo(sec, "LastConfirmedFullscreenMode", "2"),
    new Nucleus.IniSaveInfo(sec, "PreferredFullscreenMode", "2"),
    new Nucleus.IniSaveInfo(sec, "ResolutionSizeX", "" + Context.Width),
    new Nucleus.IniSaveInfo(sec, "ResolutionSizeY", "" + Context.Height),
    new Nucleus.IniSaveInfo(sec, "LastUserConfirmedResolutionSizeX", "" + Context.Width),
    new Nucleus.IniSaveInfo(sec, "LastUserConfirmedResolutionSizeY", "" + Context.Height)
  ]);

  // Progress goes to "handlers\Dumpster Gang\handler-playerN.log" (Context.Log does not reach debug-log.txt).
  var dgLogPath = Game.Folder + "\\handler-player" + (Context.PlayerID + 1) + ".log";
  System.IO.File.WriteAllText(dgLogPath, "");
  var dgLog = function (msg) { System.IO.File.AppendAllText(dgLogPath, new Date().toISOString() + " " + msg + "\r\n"); };
  var cmdExe = System.Environment.GetEnvironmentVariable("ComSpec");

  // --- Button prompts: PlayStation if DS4Windows is running ---
  // DS4Windows presents DS4/DualSense pads as Xbox 360 pads, so the game's own detection would show Xbox
  // prompts. Handlers can't list processes (no System.Diagnostics), so run tasklist through cmd (Context.StartProcess
  // does not wait). cmd writes to a .tmp file and renames it when done, so the handler only ever reads a closed
  // file (Jint can't catch the .NET error a still-open file would raise). Waits up to 5 s; if the check fails,
  // the game decides.
  var taskLog = Game.Folder + "\\tasklist-player" + (Context.PlayerID + 1) + ".log";
  if (System.IO.File.Exists(taskLog)) { System.IO.File.Delete(taskLog); }
  Context.StartProcess(cmdExe, '/c tasklist /NH /FI "IMAGENAME eq DS4Windows.exe" > "' + taskLog + '.tmp" 2>&1' +
    ' & move /y "' + taskLog + '.tmp" "' + taskLog + '" > nul', false);
  for (var t = 0; t < 50 && !System.IO.File.Exists(taskLog); t++) { System.Threading.Thread.Sleep(100); }
  var checked = System.IO.File.Exists(taskLog);
  var ds4Windows = checked && ("" + System.IO.File.ReadAllText(taskLog)).toLowerCase().indexOf("ds4windows.exe") >= 0;
  dgLog("DS4Windows check finished: " + checked + " | DS4Windows running: " + ds4Windows);

  // --- Engine.ini: menu scaling and button prompts ---
  // The game reads this user Engine.ini at start and then deletes it, so it is written before every launch.
  // ScaleToFit sizes the menus to fit the whole window; the default rule crops the left and right menu
  // options in tall windows (side-by-side layout). dg.Glyphs.BrandOverride: 1 = PlayStation, 0 = Xbox,
  // -1 = automatic (the game's own detection).
  var brand = ds4Windows ? "1" : "-1";
  System.IO.File.WriteAllText(cfgDir + "\\Engine.ini",
    "[/Script/Engine.UserInterfaceSettings]\r\n" +
    "UIScaleRule=ScaleToFit\r\n" +
    "DesignScreenSize=(X=1920,Y=1080)\r\n" +
    "\r\n" +
    "[SystemSettings]\r\n" +
    "dg.Glyphs.BrandOverride=" + brand + "\r\n");

  // --- Replace the instance's Paks folder (full of file symlinks) with a junction to the real one ---
  var PAK_PROBE = "\\RaccoonGame-Windows.pak"; // a file every working Paks folder contains
  var instPaks = System.IO.Path.GetFullPath(
    Context.GetFolder(Nucleus.Folder.InstancedGameFolder) + "\\RaccoonGame\\Content\\Paks");
  // Context.RootInstallFolder is the folder holding the exe (RaccoonGame\Binaries\Win64), not the game's
  // top folder: walk up from it to the folder that has RaccoonGame\Content\Paks.
  var realRoot = System.IO.Path.GetFullPath(Context.RootInstallFolder);
  for (var up = 0; up < 5 && realRoot && !System.IO.File.Exists(realRoot + "\\RaccoonGame\\Content\\Paks" + PAK_PROBE); up++) {
    realRoot = System.IO.Path.GetDirectoryName(realRoot);
  }
  var realPaks = realRoot + "\\RaccoonGame\\Content\\Paks";
  dgLog("RootInstallFolder: " + Context.RootInstallFolder);
  dgLog("real Paks: " + realPaks + " | instance Paks: " + instPaks);
  if (!realRoot || !System.IO.File.Exists(realPaks + PAK_PROBE)) {
    throw new Error("Dumpster Gang handler: could not find the game's RaccoonGame\\Content\\Paks folder from " +
      Context.RootInstallFolder + ". Nothing was changed. Details: " + dgLogPath);
  }

  var REPARSE = 1024; // FileAttributes.ReparsePoint: set on symlinks and junctions, never on real files
  var paksInfo = new System.IO.DirectoryInfo(instPaks);
  var safeToReplace = true;
  dgLog("instance Paks exists: " + paksInfo.Exists);
  if (paksInfo.Exists) {
    if ((paksInfo.Attributes & REPARSE) != 0) {
      // Already a junction (instance kept from an earlier session). Keep it if it leads to the game data;
      // if it is broken, remove just the junction (never its target) and create it again below.
      if (System.IO.File.Exists(instPaks + PAK_PROBE)) {
        safeToReplace = false;
        dgLog("Paks is already a working junction, nothing to do");
      } else {
        System.IO.Directory.Delete(instPaks, false);
        dgLog("Paks was a broken junction: removed it");
      }
    } else {
      var entries = paksInfo.GetFiles();
      // The script engine may hand back a JavaScript array (length) or a .NET array (Length).
      var count = (entries.length !== undefined) ? entries.length : entries.Length;
      if (count == 0) { safeToReplace = false; } // unexpected: leave it alone
      // Only delete if EVERY entry is a link: a real file here would mean we are not in an instance copy.
      for (var f = 0; f < count; f++) {
        var isLink = (entries[f].Attributes & REPARSE) != 0;
        dgLog("  " + entries[f].Name + " link=" + isLink);
        if (!isLink) { safeToReplace = false; }
      }
      if (paksInfo.GetDirectories().length > 0) { safeToReplace = false; }
      dgLog("entries: " + count + " | replace with junction: " + safeToReplace);
      if (safeToReplace) {
        for (var f = 0; f < count; f++) { System.IO.File.Delete(entries[f].FullName); } // deletes the link only
        System.IO.Directory.Delete(instPaks, false);
      }
    }
  }
  if (safeToReplace) {
    // Handlers can only reach Nucleus.Gaming and .NET's core library (no System.Diagnostics), and this code
    // runs without admin rights, so a directory symlink is not possible. A junction needs no admin rights:
    // run mklink /J through Context.StartProcess (needs the full cmd.exe path; it does not wait), then wait
    // up to 15 s for the junction to appear. mklink's output goes to a log file in the handler folder.
    var mkLog = Game.Folder + "\\junction-player" + (Context.PlayerID + 1) + ".log";
    var started = Context.StartProcess(cmdExe,
      '/c mklink /J "' + instPaks + '" "' + realPaks + '" > "' + mkLog + '" 2>&1', false);
    var waited = 0;
    while (!System.IO.Directory.Exists(instPaks) && waited < 15000) {
      System.Threading.Thread.Sleep(100);
      waited += 100;
    }
    var ok = System.IO.File.Exists(instPaks + PAK_PROBE); // false (no exception) if the junction is broken
    dgLog("mklink started: " + started + " | waited ms: " + waited + " | junction works: " + ok);
    if (!ok) {
      throw new Error("Dumpster Gang handler: could not link the game data folder (Paks) for player " +
        (Context.PlayerID + 1) + ". See " + mkLog + " and " + dgLogPath);
    }
  }

  // --- gbe_fork Steam emulator ---
  // Files are written with File.WriteAllText (UTF-8 without BOM) so gbe_fork parses them cleanly.
  var inst = Context.GetFolder(Nucleus.Folder.InstancedGameFolder);
  var steamDir = inst + "\\Engine\\Binaries\\ThirdParty\\Steamworks\\Steamv164\\Win64";
  var instDll = steamDir + "\\steam_api64.dll";
  if (System.IO.File.Exists(instDll)) {
    System.IO.File.Delete(instDll); // removes only the instance copy (or link), never the original
  }
  System.IO.File.Copy(Game.Folder + "\\steam_api64.dll", instDll, true);

  // Steam64 IDs are built as strings: 17-digit numbers lose precision in JavaScript.
  var steamId = "7656119902312" + (5438 + Context.PlayerID);
  var settingsDir = steamDir + "\\steam_settings";
  System.IO.Directory.CreateDirectory(settingsDir);
  System.IO.File.WriteAllText(settingsDir + "\\steam_appid.txt", "2870790");
  System.IO.File.WriteAllText(settingsDir + "\\configs.user.ini",
    "[user::general]\r\n" +
    "account_name=" + Context.Nickname + "\r\n" +
    "account_steamid=" + steamId + "\r\n" +
    "language=english\r\n");
  System.IO.File.WriteAllText(settingsDir + "\\configs.main.ini",
    "[main::connectivity]\r\n" +
    "disable_lan_only=0\r\n" +
    "disable_networking=0\r\n" +
    "offline=0\r\n");
  // The game also reads steam_appid.txt from its working folder.
  System.IO.File.WriteAllText(inst + "\\RaccoonGame\\Binaries\\Win64\\steam_appid.txt", "2870790");

  // --- EOS-Reimagined Epic emulator (see note at top) ---
  var eosDll = inst + "\\Engine\\Binaries\\Win64\\EOSSDK-Win64-Shipping.dll";
  if (System.IO.File.Exists(eosDll)) {
    System.IO.File.Delete(eosDll); // removes only the instance copy (or link), never the original
  }
  System.IO.File.Copy(Game.Folder + "\\EOSSDK-Win64-Shipping.dll", eosDll, true);
  dgLog("EOS-Reimagined installed: " + eosDll + " (" + new System.IO.FileInfo(eosDll).Length + " bytes)");
};
