using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Enemies;

/// <summary>
/// One enemy's suppression meter (0 to 1) and the reaction it picks. Each scare closes part of the gap to 1, so steady
/// fire pins an enemy down without ever overflowing, and it drains back over time.
/// </summary>
public sealed class Nerve
{
    public float Suppression { get; private set; }

    public void Tick(NerveConfig c, float dt) => Suppression = MathF.Max(0, Suppression - c.DecayPerSecond * dt);

    public void Add(float amount) => Suppression = Num.Clamp01(Suppression + Num.Clamp01(amount) * (1 - Suppression));

    public void Reset() => Suppression = 0;

    /// <summary>A shot passed close by. Returns what it wants to do about it (before its reaction delay).</summary>
    public Reaction NearMiss(NerveConfig c, float intensity, float power)
    {
        if (c.Fearless) return Reaction.None;
        Add(c.NearMissGain * Num.Clamp01(intensity) * power);
        return Choose(c, closeCall: intensity >= c.CloseCallIntensity);
    }

    /// <summary>An ally died this far away.</summary>
    public Reaction AllyDied(NerveConfig c, float meters)
    {
        if (c.Fearless || c.AllyDeathGain <= 0 || meters > c.AllyDeathMeters) return Reaction.None;
        Add(c.AllyDeathGain * (1 - 0.5f * meters / MathF.Max(0.01f, c.AllyDeathMeters)));
        return Choose(c, closeCall: false);
    }

    /// <summary>It was hit. Returns a reaction only when the pain has pushed it past suppressed.</summary>
    public Reaction Hurt(NerveConfig c)
    {
        if (c.Fearless) return Reaction.None;
        Add(c.HitGain);
        if (Suppression >= c.BreakAt) return c.Broken;
        return Suppression >= c.SuppressedAt ? c.Suppressed : Reaction.None;
    }

    private Reaction Choose(NerveConfig c, bool closeCall)
    {
        if (Suppression >= c.BreakAt) return c.Broken;
        if (closeCall) return c.CloseCall;
        if (Suppression >= c.SuppressedAt) return c.Suppressed;
        return c.Startled;
    }
}
