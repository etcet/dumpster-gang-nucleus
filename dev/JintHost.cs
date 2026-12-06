// JintHost: runs a Nucleus handler in Nucleus' own script engine (Jint), configured the way Nucleus does it:
//   new Engine(cfg => cfg.AllowClr(typeof(Nucleus.Gaming.Coop.GameOption).Assembly)); importNamespace('Nucleus.Gaming')
// so Jint incompatibilities show up here exactly as they would in Nucleus, without starting Nucleus.
//
// Usage: JintHost.exe <handler.js> <instanceDir> <envDir> <rootInstallFolder> [probe expressions...]
//   With probe expressions, only those are evaluated (handy for checking what Jint allows).
//   Without them, the handler is loaded and Game.Play() is run once.
// Environment variables:
//   NUCLEUS_DIR        Nucleus folder (default D:\nucleus); Jint.dll and Nucleus.Gaming.dll are loaded from it.
//   DG_OPTION_PROMPTS  value for Context.Options["ButtonPrompts"] (unset = no choice made).
// Game.Folder is the handler's own folder: "<folder of handler.js>\<handler file name without .js>".
// Context is a stub with what this handler uses; StartProcess calls Nucleus' real GenericContext.StartProcess.
// Build with build.ps1.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.Serialization;

public class StubContext
{
    public object RealCtx; public MethodInfo RealStart;
    public string Inst, Env, Root;
    public string RootInstallFolder { get { return Root; } }      // Nucleus gives the exe folder here
    public string EnvironmentPlayer { get { return Env; } }
    public string UserProfileConfigPath { get { return "AppData\\Local\\RaccoonGame\\Saved\\Config\\Windows"; } }
    public int Width { get { return 1920; } }
    public int Height { get { return 2160; } }
    public int PlayerID { get { return 0; } }
    public string Nickname { get { return "Player1"; } }
    public string EpicLang { get { return "en"; } }
    public string StartArguments { get; set; }
    public Dictionary<string, object> Options = new Dictionary<string, object>();
    public string GetFolder(object folder) { return Inst; }
    public bool StartProcess(string path, string args, bool asAdmin)
    {
        Console.WriteLine("  [StartProcess] " + path + " " + args);
        return (bool)RealStart.Invoke(RealCtx, new object[] { path, args, asAdmin });
    }
    public void Log(string msg) { Console.WriteLine("  [Log] " + msg); }
    public void WriteTextFile(string path, object lines) { Console.WriteLine("  [WriteTextFile] " + path); }
    public void ModifySaveFile(string a, string b, object type, object values) { Console.WriteLine("  [ModifySaveFile] " + a); }
}

public static class Program
{
    static string NucleusDir;

    static Assembly Resolve(object s, ResolveEventArgs e)
    {
        string p = Path.Combine(NucleusDir, new AssemblyName(e.Name).Name + ".dll");
        return File.Exists(p) ? Assembly.LoadFrom(p) : null;
    }

    public static int Main(string[] args)
    {
        if (args.Length < 4)
        {
            Console.WriteLine("Usage: JintHost.exe <handler.js> <instanceDir> <envDir> <rootInstallFolder> [probe expressions...]");
            return 2;
        }
        NucleusDir = Environment.GetEnvironmentVariable("NUCLEUS_DIR");
        if (string.IsNullOrEmpty(NucleusDir)) NucleusDir = @"D:\nucleus";
        AppDomain.CurrentDomain.AssemblyResolve += Resolve;
        return Run(args);
    }

    static string JsString(string s) { return "'" + s.Replace("\\", "\\\\").Replace("'", "\\'") + "'"; }

    static int Run(string[] args)
    {
        Assembly ng = Assembly.LoadFrom(Path.Combine(NucleusDir, "Nucleus.Gaming.dll"));
        Type[] types;
        try { types = ng.GetTypes(); } catch (ReflectionTypeLoadException ex) { types = ex.Types.Where(t => t != null).ToArray(); }
        Type gc = types.First(t => t.FullName == "Nucleus.Gaming.GenericContext");
        Assembly gameOptionAsm = types.First(t => t.FullName == "Nucleus.Gaming.Coop.GameOption").Assembly;

        var ctx = new StubContext
        {
            RealCtx = FormatterServices.GetUninitializedObject(gc),
            RealStart = gc.GetMethod("StartProcess"),
            Inst = args[1], Env = args[2], Root = args[3]
        };
        string opt = Environment.GetEnvironmentVariable("DG_OPTION_PROMPTS");
        if (!string.IsNullOrEmpty(opt)) ctx.Options["ButtonPrompts"] = opt;

        string handler = Path.GetFullPath(args[0]);
        string handlerFolder = Path.Combine(Path.GetDirectoryName(handler), Path.GetFileNameWithoutExtension(handler));

        var engine = new Jint.Engine(cfg => cfg.AllowClr(gameOptionAsm));
        engine.SetValue("Context", ctx);
        engine.Execute("var Nucleus = importNamespace('Nucleus.Gaming');");
        engine.Execute("var Game = { Hook: {}, ProtoInput: {}, Folder: " + JsString(handlerFolder) + ", " +
                       "AddOption: function (t, d, k, v) { Context.Log('AddOption ' + k + ' = [' + v + ']'); } };");

        if (args.Length > 4)
        {
            for (int i = 4; i < args.Length; i++)
            {
                try { Console.WriteLine("OK   " + args[i] + "  => " + engine.Execute(args[i]).GetCompletionValue()); }
                catch (Exception ex) { Console.WriteLine("FAIL " + args[i] + "  => " + ex.GetType().Name + ": " + ex.Message); }
            }
            return 0;
        }

        try
        {
            Console.WriteLine("== running handler top level");
            engine.Execute(File.ReadAllText(handler));
            Console.WriteLine("== running Game.Play()");
            engine.Execute("Game.Play();");
            Console.WriteLine("== Game.Play() finished without errors");
            Console.WriteLine("StartArguments: " + ctx.StartArguments);
            return 0;
        }
        catch (Jint.Runtime.JavaScriptException jex)
        {
            Console.WriteLine("== FAILED (JavaScriptException) line " + jex.LineNumber + ": " + jex.Message);
            return 1;
        }
        catch (Exception ex)
        {
            Console.WriteLine("== FAILED (" + ex.GetType().Name + "): " + ex.Message);
            Console.WriteLine(ex.StackTrace);
            return 1;
        }
    }
}
