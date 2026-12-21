using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Synth;

/// <summary>
/// sounds.json: every sound the study plays, as a recipe of layers rendered at startup (and again on a data reload).
/// Generated first: a gunshot is a click, a thump, a crack and a tail, each a few numbers you can tune. A layer can also
/// be a recording (a .wav under godot/sounds, downloaded under a licence that lets it be shared), cut, filtered and
/// mixed with the generated layers like any other. One the owner downloaded under a licence that does not let it be
/// shared lives under godot/sounds/local/ on their machine only, and its recipe names a stand-in for everywhere else.
/// </summary>
public sealed class SoundsFile
{
    public int SampleRate { get; init; } = 44100;
    public Dictionary<string, SoundRecipe> Sounds { get; init; } = new();

    public void Validate(Checks c)
    {
        c.Range("sounds.sampleRate", SampleRate, 8000, 96000);
        foreach (var (name, recipe) in Sounds)
        {
            recipe.Validate(c, $"sounds.{name}");
            if (recipe.OrElse.Length > 0)
                c.True(recipe.OrElse != name && Sounds.TryGetValue(recipe.OrElse, out var standIn) && !standIn.PlaysLocal,
                       $"sounds.{name}.orElse names '{recipe.OrElse}': it must be another sound, made without a local recording.");
            c.True(!recipe.PlaysLocal || recipe.OrElse.Length > 0,
                   $"sounds.{name} plays a recording under local/ (not in the repo): it needs an orElse to play where that is missing.");
        }
    }

    /// <summary>The recipe that plays under this name: its own, or its stand-in when one of its recordings is missing.</summary>
    public SoundRecipe Playing(string name, Func<string, bool> recordingThere)
    {
        var recipe = Sounds[name];
        bool missing = recipe.Layers.Any(l => l.Type == LayerType.Sample && !recordingThere(l.File));
        return missing && recipe.OrElse.Length > 0 ? Sounds[recipe.OrElse] : recipe;
    }
}

public enum LayerType { Noise, Tone, Ring, Click, Sample }

public enum Wave { Sine, Triangle, Square, Saw }

public sealed class SoundRecipe
{
    /// <summary>How many takes to render; each play picks one (never the same twice running), so repeats do not machine-gun.</summary>
    public int Variants { get; init; } = 3;
    /// <summary>The peak level the render is normalised to (0 to 1): the loudness knob.</summary>
    public float Gain { get; init; } = 0.8f;
    /// <summary>Each take is pitched by up to this fraction up or down.</summary>
    public float PitchJitter { get; init; } = 0.03f;
    /// <summary>Volume offset when played (decibels).</summary>
    public float VolumeDb { get; init; }
    /// <summary>3D sounds: the distance (metres) at which it is at full volume before falling off.</summary>
    public float UnitMeters { get; init; } = 6f;
    public List<SoundLayer> Layers { get; init; } = new();
    /// <summary>
    /// The sound played in its place when one of its recordings is not there: a recording under godot/sounds/local/ is
    /// the owner's own download, used on their machine and never in the repo (its licence does not allow sharing it), so
    /// a recipe that plays one names a synthesized stand-in here.
    /// </summary>
    public string OrElse { get; init; } = "";

    /// <summary>Whether it plays a recording that is not in the repo (under godot/sounds/local/).</summary>
    public bool PlaysLocal => Layers.Any(l => l.Type == LayerType.Sample && SoundLayer.IsLocal(l.File));

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.variants", Variants, 1, 12);
        c.Range($"{at}.gain", Gain, 0, 1);
        c.Range($"{at}.pitchJitter", PitchJitter, 0, 0.5f);
        c.Range($"{at}.volumeDb", VolumeDb, -60, 24);
        c.Positive($"{at}.unitMeters", UnitMeters);
        c.True(Layers.Count > 0, $"{at} has no layers.");
        for (int i = 0; i < Layers.Count; i++) Layers[i].Validate(c, $"{at}.layers[{i}]");
    }
}

/// <summary>
/// One layer: a source (noise, a swept tone, a ring of partials, a resonant click, or a recording), filters, an envelope
/// (attack, then an exponential decay with time constant <see cref="Decay"/>), optional drive, and optional repeats
/// (bounces). A recording plays its own envelope: it is cut from <see cref="From"/> to <see cref="To"/> (its length is
/// that cut, at the take's pitch) and only its ends are faded so the cut does not click.
/// </summary>
public sealed class SoundLayer
{
    public LayerType Type { get; init; } = LayerType.Noise;
    /// <summary>Sample: the recording, a .wav under godot/sounds (e.g. "third_party/rifle-foley/mag_in.wav").</summary>
    public string File { get; init; } = "";
    /// <summary>Sample: where in the recording the cut starts and ends (seconds; <see cref="To"/> 0 runs to its end).</summary>
    public float From { get; init; }
    public float To { get; init; }
    /// <summary>Start time (seconds).</summary>
    public float At { get; init; }
    public float Length { get; init; } = 0.1f;
    public float Gain { get; init; } = 1f;
    public float Attack { get; init; } = 0.001f;
    /// <summary>Seconds for the level to fall to about 37% (0: no decay).</summary>
    public float Decay { get; init; } = 0.05f;
    public float Freq { get; init; } = 440f;
    /// <summary>Tone: sweeps from <see cref="Freq"/> to this (0: no sweep).</summary>
    public float FreqEnd { get; init; }
    public Wave Wave { get; init; } = Wave.Sine;
    /// <summary>Ring: the partials (Hz). Higher partials decay faster.</summary>
    public float[] Partials { get; init; } = Array.Empty<float>();
    public float Lowpass { get; init; }
    public float Highpass { get; init; }
    public float Bandpass { get; init; }
    public float Q { get; init; } = 0.9f;
    /// <summary>Soft saturation (0: clean).</summary>
    public float Drive { get; init; }
    public float VibratoHz { get; init; }
    /// <summary>Vibrato depth as a fraction of the frequency.</summary>
    public float VibratoDepth { get; init; }
    /// <summary>Amplitude flutter rate (chitters, growls).</summary>
    public float FlutterHz { get; init; }
    public float FlutterDepth { get; init; }
    public int Repeat { get; init; } = 1;
    public float RepeatGap { get; init; } = 0.08f;
    /// <summary>Each repeat's level relative to the one before.</summary>
    public float RepeatFalloff { get; init; } = 0.5f;

    public void Validate(Checks c, string at)
    {
        c.NotNegative($"{at}.at", At);
        c.Range($"{at}.length", Length, 0.001f, 6);
        c.Range($"{at}.gain", Gain, 0, 4);
        c.NotNegative($"{at}.attack", Attack);
        c.NotNegative($"{at}.decay", Decay);
        c.Range($"{at}.freq", Freq, 1, 20000);
        c.Range($"{at}.freqEnd", FreqEnd, 0, 20000);
        c.Range($"{at}.lowpass", Lowpass, 0, 20000);
        c.Range($"{at}.highpass", Highpass, 0, 20000);
        c.Range($"{at}.bandpass", Bandpass, 0, 20000);
        c.Range($"{at}.q", Q, 0.1f, 40);
        c.Range($"{at}.drive", Drive, 0, 20);
        c.NotNegative($"{at}.vibratoHz", VibratoHz);
        c.Range($"{at}.vibratoDepth", VibratoDepth, 0, 1);
        c.NotNegative($"{at}.flutterHz", FlutterHz);
        c.Range($"{at}.flutterDepth", FlutterDepth, 0, 1);
        c.Range($"{at}.repeat", Repeat, 1, 16);
        c.NotNegative($"{at}.repeatGap", RepeatGap);
        c.Range($"{at}.repeatFalloff", RepeatFalloff, 0, 1);
        c.True(Type != LayerType.Ring || Partials.Length > 0, $"{at}: a ring layer needs partials.");
        if (Type == LayerType.Sample)
        {
            c.True(IsRecordingPath(File), $"{at}.file '{File}' must name a .wav under godot/sounds (letters, digits, - _ . and /, no '..').");
            c.NotNegative($"{at}.from", From);
            c.True(To == 0 || To > From, $"{at}.to is {To}: it must be after from ({From}), or 0 for the recording's end.");
        }
    }

    /// <summary>A recording on the owner's machine only (godot/sounds/local/, git-ignored): see <see cref="SoundRecipe.OrElse"/>.</summary>
    public static bool IsLocal(string path) => path.StartsWith("local/", StringComparison.Ordinal);

    /// <summary>A path under godot/sounds to a .wav: no way out of the folder, nothing a file system might read oddly.</summary>
    public static bool IsRecordingPath(string path) =>
        path.EndsWith(".wav", StringComparison.OrdinalIgnoreCase) && !path.StartsWith('/') && !path.Contains("..") &&
        path.All(ch => char.IsAsciiLetterOrDigit(ch) || ch is '-' or '_' or '.' or '/');
}
