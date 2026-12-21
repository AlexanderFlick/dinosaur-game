using FpsStudy.Rules.Enemies;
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

    /// <summary>One bullet's damage: the gun's per-hit damage, falloff, the gun's part multiplier and the target's own.</summary>
    public static float Amount(DamageConfig weapon, PartsConfig target, HitPart part, float meters)
    {
        float multiplier = part switch
        {
            HitPart.Head => weapon.HeadMultiplier * target.Head,
            HitPart.Limb => weapon.LimbMultiplier * target.Limb,
            HitPart.Weak => target.Weak,
            _ => target.Body,
        };
        return weapon.PerHit * Falloff(weapon, meters) * multiplier;
    }
}
