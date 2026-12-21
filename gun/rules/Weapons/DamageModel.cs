using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>Which part of a body a shot struck.</summary>
public enum HitPart { Body, Head, Limb, Weak }

public static class DamageModel
{
    /// <summary>Full damage to the falloff start, then down in a straight line to the minimum fraction at the falloff end.</summary>
    public static float Falloff(DamageConfig c, float meters)
    {
        if (meters <= c.FalloffStartMeters) return 1;
        if (meters >= c.FalloffEndMeters) return c.FalloffMinFraction;
        return Num.Lerp(1, c.FalloffMinFraction, Num.InverseLerp(c.FalloffStartMeters, c.FalloffEndMeters, meters));
    }

    /// <summary>
    /// One bullet's damage to an animal: the gun's per-hit damage, falloff and the gun's part multiplier. (The lab's own
    /// version also takes each enemy's part multipliers, which came with its enemies and stayed there.)
    /// </summary>
    public static float Amount(DamageConfig weapon, HitPart part, float meters)
    {
        float multiplier = part switch
        {
            HitPart.Head => weapon.HeadMultiplier,
            HitPart.Limb => weapon.LimbMultiplier,
            _ => 1f,
        };
        return weapon.PerHit * Falloff(weapon, meters) * multiplier;
    }
}
