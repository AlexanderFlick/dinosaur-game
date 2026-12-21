using System;
using System.Collections.Generic;
using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Synth;
using FpsStudy.Rules.Util;

namespace FpsStudy.Sound;

/// <summary>
/// Every sound, rendered from sounds.json at startup (and again when the file is saved) into in-memory clips, played
/// through pools of players: flat ones for the player's own gun, positioned ones for the world. Each play picks a
/// different take than last time.
/// </summary>
public partial class Sfx : Node
{
    private readonly Dictionary<string, AudioStreamWav[]> _clips = new();
    private readonly Dictionary<string, SoundRecipe> _recipes = new();
    private readonly Dictionary<string, int> _lastTake = new();
    private readonly List<(double At, string Name, float Db, Vector3? Where)> _later = new();
    private readonly Rng _rng = new(5);
    private AudioStreamPlayer[] _flat = Array.Empty<AudioStreamPlayer>();
    private AudioStreamPlayer3D[] _spatial = Array.Empty<AudioStreamPlayer3D>();
    private int _nextFlat, _nextSpatial;
    private double _now;

    public override void _Ready()
    {
        _flat = new AudioStreamPlayer[20];
        for (int i = 0; i < _flat.Length; i++) AddChild(_flat[i] = new AudioStreamPlayer());
        _spatial = new AudioStreamPlayer3D[28];
        for (int i = 0; i < _spatial.Length; i++)
            AddChild(_spatial[i] = new AudioStreamPlayer3D { AttenuationModel = AudioStreamPlayer3D.AttenuationModelEnum.InverseDistance, MaxDistance = 250 });
        Build(Main.I.D.Sounds);
    }

    public void Build(SoundsFile file)
    {
        ulong started = Time.GetTicksMsec();
        _clips.Clear();
        _recipes.Clear();
        int takes = 0;
        var recordings = new Dictionary<string, Recording?>();
        foreach (var (name, own) in file.Sounds)
        {
            // A recipe whose recording is not on this machine (godot/sounds/local/) plays its stand-in.
            var recipe = file.Playing(name, path => Load(recordings, path) is not null);
            if (recipe != own) Log.Line("Sound", $"{name}: its recording is not here, so it plays '{own.OrElse}'.");
            var clips = new AudioStreamWav[recipe.Variants];
            for (int v = 0; v < recipe.Variants; v++)
                clips[v] = ToClip(SoundSynth.Render(name, recipe, v, file.SampleRate, path => Load(recordings, path)), file.SampleRate);
            _clips[name] = clips;
            _recipes[name] = recipe;
            takes += recipe.Variants;
        }
        Log.Line("Sound", $"Rendered {file.Sounds.Count} sounds ({takes} takes" +
            (recordings.Count > 0 ? $", {recordings.Count} recording{(recordings.Count == 1 ? "" : "s")}" : "") +
            $") in {Time.GetTicksMsec() - started} ms.");
    }

    /// <summary>
    /// A recording a recipe plays (godot/sounds/PATH), read once per build. godot/sounds has a .gdignore: Godot never
    /// imports the files, the synth reads them as they are. One that is missing or unreadable is logged and plays nothing.
    /// </summary>
    private static Recording? Load(Dictionary<string, Recording?> cache, string path)
    {
        if (cache.TryGetValue(path, out var known)) return known;
        Recording? recording = null;
        string at = $"{Main.SoundsDir}/{path}";
        if (!Godot.FileAccess.FileExists(at)) Log.Line("Sound", $"No recording at {at}: that layer is silent.");
        else
        {
            try
            {
                recording = Recording.FromWav(Godot.FileAccess.GetFileAsBytes(at), path);
            }
            catch (FpsStudy.Rules.Data.DataError e)
            {
                Log.Line("Sound", $"{e.Message} That layer is silent.");
            }
        }
        cache[path] = recording;
        return recording;
    }

    private static AudioStreamWav ToClip(float[] samples, int rate)
    {
        var bytes = new byte[samples.Length * 2];
        for (int i = 0; i < samples.Length; i++)
        {
            short s = (short)Math.Clamp((int)(samples[i] * 32767f), short.MinValue, short.MaxValue);
            bytes[2 * i] = (byte)(s & 0xFF);
            bytes[2 * i + 1] = (byte)((s >> 8) & 0xFF);
        }
        return new AudioStreamWav { Format = AudioStreamWav.FormatEnum.Format16Bits, MixRate = rate, Stereo = false, Data = bytes };
    }

    private AudioStreamWav? Take(string name, out SoundRecipe recipe)
    {
        recipe = null!;
        if (string.IsNullOrEmpty(name) || !_clips.TryGetValue(name, out var clips)) return null;
        recipe = _recipes[name];
        int take = clips.Length == 1 ? 0 : _rng.Below(clips.Length);
        if (clips.Length > 1 && _lastTake.TryGetValue(name, out int last) && take == last) take = (take + 1) % clips.Length;
        _lastTake[name] = take;
        return clips[take];
    }

    /// <summary>A flat sound (the player's own).</summary>
    public void Play(string name, float db = 0, float pitch = 1)
    {
        var clip = Take(name, out var recipe);
        if (clip is null) return;
        var player = NextFlat();
        player.Stream = clip;
        player.VolumeDb = recipe.VolumeDb + db;
        player.PitchScale = pitch;
        player.Play();
    }

    /// <summary>A sound in the world at <paramref name="at"/>.</summary>
    public void PlayAt(string name, Vector3 at, float db = 0, float pitch = 1)
    {
        var clip = Take(name, out var recipe);
        if (clip is null) return;
        var player = _spatial[_nextSpatial];
        _nextSpatial = (_nextSpatial + 1) % _spatial.Length;
        player.Stream = clip;
        player.GlobalPosition = at;
        player.UnitSize = recipe.UnitMeters;
        player.VolumeDb = recipe.VolumeDb + db;
        player.PitchScale = pitch;
        player.Play();
    }

    /// <summary>A flat sound a moment from now (a shell hitting the floor).</summary>
    public void PlayLater(string name, float delay, float db = 0)
    {
        if (!string.IsNullOrEmpty(name)) _later.Add((_now + delay, name, db, null));
    }

    /// <summary>A sound in the world a moment from now (a bullet's hit, once the round and then its sound arrive).</summary>
    public void PlayAtLater(string name, Vector3 at, float delay, float db = 0)
    {
        if (string.IsNullOrEmpty(name)) return;
        if (delay <= 0) PlayAt(name, at, db);
        else _later.Add((_now + delay, name, db, at));
    }

    public override void _Process(double delta)
    {
        _now += delta;
        for (int i = _later.Count - 1; i >= 0; i--)
        {
            var (when, name, db, where) = _later[i];
            if (when > _now) continue;
            if (where is { } at) PlayAt(name, at, db);
            else Play(name, db);
            _later.RemoveAt(i);
        }
    }

    private AudioStreamPlayer NextFlat()
    {
        for (int i = 0; i < _flat.Length; i++)
        {
            var candidate = _flat[(_nextFlat + i) % _flat.Length];
            if (candidate.Playing) continue;
            _nextFlat = (_nextFlat + i + 1) % _flat.Length;
            return candidate;
        }
        var oldest = _flat[_nextFlat];
        _nextFlat = (_nextFlat + 1) % _flat.Length;
        return oldest;
    }
}
