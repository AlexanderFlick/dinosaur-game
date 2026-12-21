using System;
using System.Collections.Generic;
using System.IO;
using Godot;
using FpsStudy.Rules.Data;
using static System.FormattableString;

namespace FpsStudy.Boot;

/// <summary>Log lines with a tag and the session clock, so a play session can be read back: [React] t=12.34 Grunt 3 ...</summary>
public static class Log
{
    public static void Line(string tag, string message) => GD.Print(Invariant($"[{tag}] t={Main.Clock:0.00} {message}"));
}

/// <summary>
/// The data files in gun/data, watched while the game runs: save one and it reloads within half a second. A file that
/// fails to load or validate leaves the last good data in place and reports why.
/// </summary>
public sealed class DataFiles
{
    private readonly string _dir;
    private readonly Dictionary<string, DateTime> _stamps = new();
    private double _sincePoll;

    public DataFiles()
    {
        _dir = ProjectSettings.GlobalizePath(Main.DataDir);
        Current = StudyData.Load(Read);
        Stamp();
    }

    public StudyData Current { get; private set; }

    /// <summary>New data, and the files that changed.</summary>
    public event Action<StudyData, List<string>>? Reloaded;

    public event Action<string>? Failed;

    public void Poll(double delta)
    {
        _sincePoll += delta;
        if (_sincePoll < 0.5) return;
        _sincePoll = 0;
        var changed = Changed();
        if (changed.Count == 0) return;
        try
        {
            Current = StudyData.Load(Read);
            Reloaded?.Invoke(Current, changed);
        }
        catch (DataError e)
        {
            Failed?.Invoke(e.Message);
        }
        catch (IOException e)
        {
            Failed?.Invoke(e.Message); // saved mid-write: the next poll tries again
            foreach (var name in changed) _stamps.Remove(name);
        }
    }

    /// <summary>A data file's text as it is now.</summary>
    public string Text(string name) => Read(name);

    /// <summary>
    /// Saves a data file the game changed itself (the Esc menu's Tuning tab), and has the next poll reload it at once,
    /// just as a save from an editor would be (a toast says so, and the log has it).
    /// </summary>
    public void Write(string name, string text)
    {
        File.WriteAllText(Path.Combine(_dir, name), text);
        _sincePoll = 0.5;
    }

    private string Read(string name)
    {
        var path = Path.Combine(_dir, name);
        return File.Exists(path) ? File.ReadAllText(path) : Godot.FileAccess.GetFileAsString(Main.DataDir + "/" + name);
    }

    private void Stamp()
    {
        foreach (var name in StudyData.FileNames)
        {
            var path = Path.Combine(_dir, name);
            if (File.Exists(path)) _stamps[name] = File.GetLastWriteTimeUtc(path);
        }
    }

    private List<string> Changed()
    {
        var changed = new List<string>();
        foreach (var name in StudyData.FileNames)
        {
            var path = Path.Combine(_dir, name);
            if (!File.Exists(path)) continue;
            var stamp = File.GetLastWriteTimeUtc(path);
            if (_stamps.TryGetValue(name, out var old) && old == stamp) continue;
            _stamps[name] = stamp;
            changed.Add(name);
        }
        return changed;
    }
}

/// <summary>
/// The player's own gun settings (sensitivity on the Source scale, crosshair, the sight's brightness), kept in
/// user://gun_settings.json. Until that file exists, the FPS Study lab's own settings file is read instead when it is
/// on this machine, so the gun handles here as it was set up there. A file that does not parse is set aside for the
/// defaults (and reported), never a reason not to start.
/// </summary>
public static class SettingsStore
{
    public const string Path = "user://gun_settings.json";

    private static readonly System.Text.Json.JsonSerializerOptions WriteOptions = new(StudyJson.Options)
    {
        WriteIndented = true,
        DefaultIgnoreCondition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull,
    };

    public static Rules.Players.PlayerSettings Load()
    {
        if (Godot.FileAccess.FileExists(Path)) return Parse(Godot.FileAccess.GetFileAsString(Path), "gun_settings.json") ?? new();
        try
        {
            // user:// is .../app_userdata/<this game>; the lab's folder sits beside it.
            string lab = System.IO.Path.Combine(System.IO.Path.GetDirectoryName(OS.GetUserDataDir().TrimEnd('/', '\\')) ?? "", "FPS Study", "settings.json");
            if (File.Exists(lab) && Parse(File.ReadAllText(lab), "the lab's settings.json") is { } settings)
            {
                Log.Line("Settings", "No gun settings here yet: using the FPS Study lab's (sensitivity, crosshair, reticle).");
                return settings;
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException)
        {
            Log.Line("Settings", $"The lab's settings could not be read: {e.Message}");
        }
        return new();
    }

    private static Rules.Players.PlayerSettings? Parse(string text, string name)
    {
        try
        {
            var settings = StudyJson.Parse<Rules.Players.PlayerSettings>(text, name);
            var checks = new Checks();
            settings.Validate(checks);
            if (checks.Errors.Count == 0) return settings;
            Log.Line("Settings", $"Ignoring {name}: {string.Join(" ", checks.Errors)}");
        }
        catch (DataError e)
        {
            Log.Line("Settings", $"Ignoring {name}: {e.Message}");
        }
        return null;
    }

    public static void Save(Rules.Players.PlayerSettings settings)
    {
        using var file = Godot.FileAccess.Open(Path, Godot.FileAccess.ModeFlags.Write);
        if (file is null)
        {
            Log.Line("Settings", $"Could not write {Path}: {Godot.FileAccess.GetOpenError()}");
            return;
        }
        file.StoreString(System.Text.Json.JsonSerializer.Serialize(settings, WriteOptions));
    }
}

/// <summary>Conversions between the rules' vectors and Godot's, and small helpers.</summary>
public static class V
{
    public static Vector3 ToGodot(this System.Numerics.Vector3 v) => new(v.X, v.Y, v.Z);

    public static System.Numerics.Vector3 ToNum(this Vector3 v) => new(v.X, v.Y, v.Z);

    public static Vector3 Vec(float[] xyz) => new(xyz[0], xyz[1], xyz[2]);

    public static Quaternion ToGodot(this System.Numerics.Quaternion q) => new(q.X, q.Y, q.Z, q.W);

    /// <summary>A basis whose +Y is <paramref name="up"/> (any spin around it).</summary>
    public static Basis UpBasis(Vector3 up)
    {
        up = up.Normalized();
        var helper = Mathf.Abs(up.Y) < 0.95f ? Vector3.Up : Vector3.Right;
        var x = helper.Cross(up).Normalized();
        var z = x.Cross(up).Normalized();
        return new Basis(x, up, z);
    }

    /// <summary>A basis whose +Y points along <paramref name="dir"/> (for meshes stretched along a direction).</summary>
    public static Basis AlongY(Vector3 dir) => UpBasis(dir);
}

/// <summary>
/// Physics layers (bits). In this game the ground, trunks and rocks are on the first; the fourth is the gun's own
/// (dropped magazines), which meet the world and each other and nothing else.
/// </summary>
public static class Layers
{
    public const uint World = 1u << 0;
    public const uint Debris = 1u << 3;
}
