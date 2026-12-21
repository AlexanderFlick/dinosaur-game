using System.Numerics;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>How the shooter stands this shot: aimed in (0 to 1), moving (speed / walk speed), in the air, crouched.</summary>
public readonly record struct Stance(float AdsBlend, float MoveFraction, bool Airborne, bool Crouched);

/// <summary>The cone shots land in: a base by stance plus bloom, which grows with each shot and recovers over time.</summary>
public sealed class Spread
{
    public float Bloom { get; private set; }

    public float Current(SpreadConfig c, Stance s)
    {
        float ads = Num.Clamp01(s.AdsBlend);
        float baseDegrees = Num.Lerp(c.HipDegrees, c.AdsDegrees, ads);
        float move = c.MoveDegrees * Num.Clamp01(s.MoveFraction) * Num.Lerp(1f, 0.5f, ads);
        float air = s.Airborne ? c.AirDegrees : 0;
        float stance = (baseDegrees + move + air) * (s.Crouched ? c.CrouchMultiplier : 1f);
        return stance + Bloom * Num.Lerp(1f, 0.6f, ads);
    }

    /// <summary>The cone for this shot (dead centre for a perfect first shot, aimed in).</summary>
    public float ForShot(SpreadConfig c, Stance s, int shotIndex) =>
        c.FirstShotPerfect && shotIndex == 0 && s.AdsBlend > 0.95f && !s.Airborne ? 0 : Current(c, s);

    public void OnShot(SpreadConfig c) => Bloom = MathF.Min(c.BloomMaxDegrees, Bloom + c.BloomPerShotDegrees);

    public void Tick(SpreadConfig c, float dt) => Bloom = MathF.Max(0, Bloom - c.BloomRecoveryDegreesPerSecond * dt);

    public void Reset() => Bloom = 0;
}

/// <summary>Directions inside cones and pellet patterns.</summary>
public static class Aim
{
    /// <summary>A unit direction inside a cone of half-angle <paramref name="degrees"/> around <paramref name="forward"/>, even over the cone's cross-section.</summary>
    public static Vector3 InCone(Vector3 forward, Vector3 right, Vector3 up, float degrees, Rng rng)
    {
        if (degrees <= 0) return forward;
        float radius = MathF.Tan(degrees * Num.DegToRad) * MathF.Sqrt(rng.NextFloat());
        float angle = rng.NextFloat() * MathF.Tau;
        return Vector3.Normalize(forward + right * (radius * MathF.Cos(angle)) + up * (radius * MathF.Sin(angle)));
    }

    /// <summary><paramref name="forward"/> turned by an offset in degrees (x right, y up).</summary>
    public static Vector3 Offset(Vector3 forward, Vector3 right, Vector3 up, float xDegrees, float yDegrees) =>
        Vector3.Normalize(forward + right * MathF.Tan(xDegrees * Num.DegToRad) + up * MathF.Tan(yDegrees * Num.DegToRad));

    /// <summary>
    /// Pellet offsets in degrees (x right, y up) for one blast. Fixed: one pellet in the centre and rings around it (with a
    /// little jitter), so every blast covers the same shape. Random: pellets anywhere in the circle.
    /// </summary>
    public static void Pellets(int count, float radiusDegrees, bool fixedPattern, Rng rng, List<(float X, float Y)> into)
    {
        into.Clear();
        if (count <= 1)
        {
            into.Add((0, 0));
            return;
        }
        if (!fixedPattern)
        {
            for (int i = 0; i < count; i++)
            {
                float r = radiusDegrees * MathF.Sqrt(rng.NextFloat());
                float a = rng.NextFloat() * MathF.Tau;
                into.Add((r * MathF.Cos(a), r * MathF.Sin(a)));
            }
            return;
        }
        into.Add((0, 0));
        int rest = count - 1;
        int inner = rest > 8 ? rest / 3 : 0;
        AddRing(into, inner, radiusDegrees * 0.42f, 0.5f, radiusDegrees, rng);
        AddRing(into, rest - inner, radiusDegrees * 0.85f, 0f, radiusDegrees, rng);
    }

    private static void AddRing(List<(float X, float Y)> into, int n, float ringRadius, float phase, float radius, Rng rng)
    {
        float jitter = radius * 0.06f;
        for (int i = 0; i < n; i++)
        {
            float a = (i + phase) / n * MathF.Tau + MathF.PI / 2;
            into.Add((ringRadius * MathF.Cos(a) + rng.Signed() * jitter, ringRadius * MathF.Sin(a) + rng.Signed() * jitter));
        }
    }
}
