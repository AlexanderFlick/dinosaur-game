using FpsStudy.Rules.Data;
using FpsStudy.Rules.Players;

namespace FpsStudy.Rules.Feel;

/// <summary>
/// The feedback layers a shot, a hit and a kill are built from. Each can be switched off in feel.json (or all at once
/// with the bare toggle), so a study can feel what one layer adds.
/// </summary>
public enum FeelLayer
{
    MuzzleFlash, MuzzleLight, Tracers, Trace, Impacts, Decals, Shells, GunKick, GunSway, AimArc, AimSeat, CameraPunch, Shake, FovPunch,
    HitMarkers, HitSounds, KillSounds, EnemyFlash, EnemyFlinch, DeathChunks, Ragdolls, BodyThuds, MechSounds, LowAmmoTick, AimSounds,
    ReloadBeats, ReloadFollow, MagFlick, DroppedMags, GunWeight, ReloadLook, ReloadHeadDip,
    LensDistortion, LensSoftness, LensFringe, LensVignette, LensGrain, MotionBlur,
    Barks, Telegraphs, DamageVignette,
    /// <summary>Not in the lab (there the feed is always on): the lines that say what an animal just did about the gunfire.</summary>
    ReactionFeed,
}

/// <summary>feel.json: the feedback layers and the numbers of the camera, crosshair and markers.</summary>
public sealed class FeelConfig
{
    /// <summary>Layer name (camelCase) to on/off. A layer left out is on.</summary>
    public Dictionary<string, bool> Layers { get; init; } = new();
    public ShakeConfig Shake { get; init; } = new();
    public PunchConfig Punch { get; init; } = new();
    /// <summary>The default crosshair (players edit their own copy in the Esc menu).</summary>
    public CrosshairStyle Crosshair { get; init; } = new();
    public MarkerConfig HitMarker { get; init; } = new();
    public DamageFeelConfig Damage { get; init; } = new();
    public KillConfig Kill { get; init; } = new();
    /// <summary>The body a kill leaves: how the shot throws it, how it falls and lands, how long it lies.</summary>
    public RagdollConfig Ragdoll { get; init; } = new();
    /// <summary>What a bullet throws up where it hits the Range.</summary>
    public ImpactConfig Impact { get; init; } = new();
    /// <summary>The camera's glass and shutter on the main view.</summary>
    public LensConfig Lens { get; init; } = new();

    public static string KeyOf(FeelLayer layer)
    {
        var name = layer.ToString();
        return char.ToLowerInvariant(name[0]) + name[1..];
    }

    public bool IsOn(FeelLayer layer) => !Layers.TryGetValue(KeyOf(layer), out bool on) || on;

    public void Validate(Checks c)
    {
        var known = Enum.GetValues<FeelLayer>().Select(KeyOf).ToHashSet();
        foreach (var key in Layers.Keys)
            c.True(known.Contains(key), $"feel.layers has '{key}', which is not a layer ({string.Join(", ", known)}).");
        c.NotNegative("feel.shake.maxPitchDegrees", Shake.MaxPitchDegrees);
        c.NotNegative("feel.shake.maxYawDegrees", Shake.MaxYawDegrees);
        c.NotNegative("feel.shake.maxRollDegrees", Shake.MaxRollDegrees);
        c.Positive("feel.shake.frequency", Shake.Frequency);
        c.NotNegative("feel.shake.decayPerSecond", Shake.DecayPerSecond);
        c.Positive("feel.punch.stiffness", Punch.Stiffness);
        c.NotNegative("feel.punch.damping", Punch.Damping);
        Crosshair.Validate(c, "feel.crosshair");
        c.Positive("feel.hitMarker.seconds", HitMarker.Seconds);
        c.Positive("feel.hitMarker.size", HitMarker.Size);
        c.Positive("feel.damage.vignetteSeconds", Damage.VignetteSeconds);
        c.NotNegative("feel.damage.punchDegrees", Damage.PunchDegrees);
        c.Range("feel.damage.shakeTrauma", Damage.ShakeTrauma, 0, 1);
        c.Range("feel.kill.chunks", Kill.Chunks, 0, 40);
        c.Positive("feel.kill.chunkSeconds", Kill.ChunkSeconds);
        c.NotNegative("feel.kill.chunkSpeed", Kill.ChunkSpeed);
        Ragdoll.Validate(c, "feel.ragdoll");
        Impact.Validate(c, "feel.impact");
        Lens.Validate(c, "feel.lens");
    }
}

public sealed class ShakeConfig
{
    public float MaxPitchDegrees { get; init; } = 2.5f;
    public float MaxYawDegrees { get; init; } = 2f;
    public float MaxRollDegrees { get; init; } = 3f;
    public float Frequency { get; init; } = 22f;
    /// <summary>Trauma lost per second (shake is trauma squared).</summary>
    public float DecayPerSecond { get; init; } = 1.6f;
}

/// <summary>The spring the camera's visual kick rides on.</summary>
public sealed class PunchConfig
{
    public float Stiffness { get; init; } = 180f;
    public float Damping { get; init; } = 18f;
}

public sealed class MarkerConfig
{
    public float Seconds { get; init; } = 0.22f;
    public float KillSeconds { get; init; } = 0.4f;
    public float Size { get; init; } = 11f;
}

public sealed class DamageFeelConfig
{
    public float VignetteSeconds { get; init; } = 0.6f;
    public float PunchDegrees { get; init; } = 2.5f;
    public float ShakeTrauma { get; init; } = 0.3f;
}

public sealed class KillConfig
{
    public int Chunks { get; init; } = 8;
    public float ChunkSeconds { get; init; } = 3.5f;
    public float ChunkSpeed { get; init; } = 5f;
}

/// <summary>
/// The body a kill leaves (the ragdolls layer; rules/Enemies/BodyPlan.cs): every segment of the enemy becomes a rigid
/// body, joined to its parent within these limits, starting from the pose and the motion it died in. The killing shot
/// pushes it (BodyPush): the same push whatever it hits, so it sends a light body flying and barely rocks a heavy one,
/// which falls under its own weight. It falls heavier than real, lands with a thud (bodyThuds), lies a while and sinks
/// into the floor. A shot into a body already down pushes it too.
/// </summary>
public sealed class RagdollConfig
{
    /// <summary>A body of mass 1 (enemies.json body.mass) weighs this much (kg).</summary>
    public float KgPerMass { get; init; } = 75f;
    /// <summary>The killing shot pushes as hard as it takes to throw a body of mass 1 this fast (m/s)...</summary>
    public float KillPush { get; init; } = 2f;
    /// <summary>...this share of it into the part it hit, where it hit (it snaps ahead of the body), the rest into the trunk through its middle...</summary>
    public float Snap { get; init; } = 0.4f;
    /// <summary>...a head shot this many times as hard...</summary>
    public float HeadKick { get; init; } = 1.25f;
    /// <summary>...tipped up by this share of the push (a body thrown, not slid along the floor).</summary>
    public float Lift { get; init; } = 0.15f;
    /// <summary>A shot into a body already down pushes as hard as it takes to throw a body of mass 1 this fast.</summary>
    public float ShotPush { get; init; } = 2.5f;
    /// <summary>Bodies fall this many times as hard as real ones: heavier, less floaty.</summary>
    public float GravityScale { get; init; } = 1.6f;
    public float LinearDamp { get; init; } = 0.1f;
    public float AngularDamp { get; init; } = 1.5f;
    /// <summary>
    /// How far a head, an arm and a leg swing at the neck, shoulder and hip, [forward, back] in degrees from where they
    /// hang at rest (sideways, the average of the two); a Skitter's legs swing evenly, legDegrees each way. Any of them
    /// twists up to twistDegrees.
    /// </summary>
    public float[] Neck { get; init; } = { 40f, 30f };
    public float[] Shoulder { get; init; } = { 150f, 40f };
    public float[] Hip { get; init; } = { 120f, 20f };
    public float LegDegrees { get; init; } = 75f;
    public float TwistDegrees { get; init; } = 25f;
    /// <summary>How far an elbow and a knee fold from straight (they open only a few degrees past it).</summary>
    public float ElbowDegrees { get; init; } = 145f;
    public float KneeDegrees { get; init; } = 155f;
    /// <summary>A part landing faster than this (m/s) thuds; a heavy one landing faster than twice it raises dust.</summary>
    public float ThudSpeed { get; init; } = 1.5f;
    /// <summary>A body lies this long, then sinks into the floor over sinkSeconds. This many at most: the oldest goes first.</summary>
    public float LifeSeconds { get; init; } = 30f;
    public float SinkSeconds { get; init; } = 2f;
    public int MaxBodies { get; init; } = 12;
    /// <summary>The dust a heavy piece (a fifth of the body or more) raises landing at twice thudSpeed or harder: a small ring along the floor.</summary>
    public PuffConfig Dust { get; init; } = new()
    {
        Count = 6, SpeedMetersPerSecond = new[] { 0.8f, 2.2f }, SpreadDegrees = 8, StartMeters = 0.15f,
        EndMeters = new[] { 0.5f, 0.9f }, Seconds = new[] { 0.9f, 1.6f }, Opacity = 0.4f,
    };

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.kgPerMass", KgPerMass, 1, 1000);
        c.Range($"{at}.killPush", KillPush, 0, 50);
        c.Fraction($"{at}.snap", Snap);
        c.Range($"{at}.headKick", HeadKick, 0, 10);
        c.Range($"{at}.lift", Lift, 0, 2);
        c.Range($"{at}.shotPush", ShotPush, 0, 50);
        c.Range($"{at}.gravityScale", GravityScale, 0.1f, 5);
        c.Range($"{at}.linearDamp", LinearDamp, 0, 10);
        c.Range($"{at}.angularDamp", AngularDamp, 0, 20);
        Reach($"{at}.neck", Neck);
        Reach($"{at}.shoulder", Shoulder);
        Reach($"{at}.hip", Hip);
        c.Range($"{at}.legDegrees", LegDegrees, 0, 170);
        c.Range($"{at}.twistDegrees", TwistDegrees, 0, 120);
        c.Range($"{at}.elbowDegrees", ElbowDegrees, 0, 170);
        c.Range($"{at}.kneeDegrees", KneeDegrees, 0, 170);
        c.NotNegative($"{at}.thudSpeed", ThudSpeed);
        c.Range($"{at}.lifeSeconds", LifeSeconds, 1, 600);
        c.Range($"{at}.sinkSeconds", SinkSeconds, 0.1f, 20);
        c.Range($"{at}.maxBodies", MaxBodies, 1, 64);
        Dust.Validate(c, $"{at}.dust");

        void Reach(string key, float[] pair)
        {
            c.True(pair is { Length: 2 }, $"{key} must be two numbers [forward, back] in degrees.");
            if (pair is not { Length: 2 }) return;
            c.Range($"{key}[0]", pair[0], 0, 175);
            c.Range($"{key}[1]", pair[1], 0, 175);
        }
    }
}
