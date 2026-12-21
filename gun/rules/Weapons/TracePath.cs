using System.Numerics;

namespace FpsStudy.Rules.Weapons;

/// <summary>
/// The path a shot's trace draws: from the muzzle into the point the instant hit landed, bowed up (gravity: the round is
/// lobbed onto the target, as a zeroed rifle's is) and upwind (the shooter holds into the crosswind, which then carries
/// the round back onto the target). Both bows grow with the square of the distance, so close shots are nearly straight
/// and long ones arc. Every round differs a little (<see cref="TraceConfig.Variation"/>): its arc is a bit higher or
/// lower and it strays a little sideways, but it always arcs over and falls into the hit, never dipping under the line or
/// rising at the end, so nothing reads as defying gravity.
/// </summary>
public readonly struct TracePath
{
    public readonly Vector3 Start, End;
    /// <summary>The offset from the straight line at the middle of the path.</summary>
    public readonly Vector3 Bow;
    public readonly float Length;

    /// <param name="vary">This round's draw for the arc, -1 to 1 (0: the nominal arc).</param>
    /// <param name="stray">This round's draw for the sideways stray, -1 to 1.</param>
    public TracePath(Vector3 start, Vector3 end, TraceConfig c, Vector3 wind, float vary = 0f, float stray = 0f)
    {
        Start = start;
        End = end;
        var d = end - start;
        Length = d.Length();
        var dir = Length > 1e-4f ? d / Length : -Vector3.UnitZ;
        float k = Length / 100f * (Length / 100f);
        float scale = 1f + c.Variation * Math.Clamp(vary, -1f, 1f); // above 0 while Variation < 1: always an arc over
        var across = wind - Vector3.Dot(wind, dir) * dir;
        across.Y = 0;
        var level = Vector3.Cross(dir, Vector3.UnitY);
        level = level.LengthSquared() > 1e-8f ? Vector3.Normalize(level) : Vector3.UnitX;
        Bow = Vector3.UnitY * (c.ArcAt100Meters * k * scale)
              - across * (c.WindBowAt100Meters * k * scale)
              + level * (c.SideScatterAt100Meters * k * Math.Clamp(stray, -1f, 1f));
    }

    /// <summary>The point a share <paramref name="s"/> (0 to 1) of the way along.</summary>
    public Vector3 At(float s) => Vector3.Lerp(Start, End, s) + Bow * (4f * s * (1f - s));

    public Vector3 Tangent(float s)
    {
        var t = End - Start + Bow * (4f - 8f * s);
        float length = t.Length();
        return length > 1e-6f ? t / length : -Vector3.UnitZ;
    }
}
