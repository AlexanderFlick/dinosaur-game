using System.Numerics;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Combat;

/// <summary>Ray and segment tests for shots against bodies (spheres and capsules).</summary>
public static class ShotGeometry
{
    /// <summary>Closest distance between segments p1-q1 and p2-q2; s and t (0 to 1) place the closest points on each.</summary>
    public static float SegmentSegment(Vector3 p1, Vector3 q1, Vector3 p2, Vector3 q2, out float s, out float t)
    {
        // Ericson, Real-Time Collision Detection, 5.1.9.
        Vector3 d1 = q1 - p1, d2 = q2 - p2, r = p1 - p2;
        float a = Vector3.Dot(d1, d1), e = Vector3.Dot(d2, d2), f = Vector3.Dot(d2, r);
        const float eps = 1e-9f;
        if (a <= eps && e <= eps)
        {
            s = t = 0;
            return (p1 - p2).Length();
        }
        if (a <= eps)
        {
            s = 0;
            t = Num.Clamp01(f / e);
        }
        else
        {
            float c = Vector3.Dot(d1, r);
            if (e <= eps)
            {
                t = 0;
                s = Num.Clamp01(-c / a);
            }
            else
            {
                float b = Vector3.Dot(d1, d2), denom = a * e - b * b;
                s = denom > eps ? Num.Clamp01((b * f - c * e) / denom) : 0;
                t = (b * s + f) / e;
                if (t < 0)
                {
                    t = 0;
                    s = Num.Clamp01(-c / a);
                }
                else if (t > 1)
                {
                    t = 1;
                    s = Num.Clamp01((b - c) / a);
                }
            }
        }
        return (p1 + d1 * s - (p2 + d2 * t)).Length();
    }

    /// <summary>How far along a ray (unit direction) it first enters a sphere, or null. A ray starting inside hits at 0.</summary>
    public static float? RaySphere(Vector3 origin, Vector3 dir, float maxDistance, Vector3 center, float radius)
    {
        var oc = origin - center;
        float c = Vector3.Dot(oc, oc) - radius * radius;
        if (c <= 0) return 0;
        float b = Vector3.Dot(oc, dir);
        float h = b * b - c;
        if (h < 0) return null;
        float t = -b - MathF.Sqrt(h);
        return t < 0 || t > maxDistance ? null : t;
    }

    /// <summary>How far along a ray (unit direction) it first enters a capsule (segment a-b, radius), or null. A ray starting inside hits at 0.</summary>
    public static float? RayCapsule(Vector3 origin, Vector3 dir, float maxDistance, Vector3 a, Vector3 b, float radius)
    {
        var end = origin + dir * maxDistance;
        float gap = SegmentSegment(origin, end, a, b, out float s, out _);
        if (gap > radius) return null;
        if (SegmentSegment(origin, origin, a, b, out _, out _) <= radius) return 0;

        // The entry point: the cylinder's side first, then the two end caps (Quilez's capsule intersection).
        Vector3 ba = b - a, oa = origin - a;
        float baba = Vector3.Dot(ba, ba), bard = Vector3.Dot(ba, dir), baoa = Vector3.Dot(ba, oa);
        float rdoa = Vector3.Dot(dir, oa), oaoa = Vector3.Dot(oa, oa);
        float qa = baba - bard * bard, qb = baba * rdoa - baoa * bard, qc = baba * oaoa - baoa * baoa - radius * radius * baba;
        float h = qb * qb - qa * qc;
        if (qa > 1e-9f && h >= 0)
        {
            float t = (-qb - MathF.Sqrt(h)) / qa;
            float y = baoa + t * bard;
            if (y > 0 && y < baba && t >= 0 && t <= maxDistance) return t;
        }
        float? capA = RaySphere(origin, dir, maxDistance, a, radius);
        float? capB = RaySphere(origin, dir, maxDistance, b, radius);
        if (capA is { } ta && (capB is not { } tb0 || ta <= tb0)) return ta;
        if (capB is { } tb) return tb;
        return s * maxDistance; // grazing within float error: the closest approach
    }

    /// <summary>The point on segment a-b closest to p.</summary>
    public static Vector3 ClosestOnSegment(Vector3 a, Vector3 b, Vector3 p)
    {
        var ab = b - a;
        float len2 = Vector3.Dot(ab, ab);
        if (len2 < 1e-12f) return a;
        return a + ab * Num.Clamp01(Vector3.Dot(p - a, ab) / len2);
    }
}

/// <summary>A shot that passed close to a body without hitting it.</summary>
/// <param name="Gap">Metres between the bullet's path and the body's surface (0: it grazed).</param>
/// <param name="Intensity">1 when grazing, falling to 0 at the gun's near-miss distance.</param>
/// <param name="BulletPoint">Where on its path the bullet came closest.</param>
/// <param name="Escape">Flat direction from the bullet's path to the body: away from the shot (zero if it passed straight overhead).</param>
/// <param name="ShotDirection">The shot's direction.</param>
public readonly record struct NearMiss(float Gap, float Intensity, Vector3 BulletPoint, Vector3 Escape, Vector3 ShotDirection);

public static class NearMisses
{
    /// <summary>
    /// How close a shot segment (from muzzle to where it stopped) passed a body whose core is the segment axisA-axisB with
    /// the given radius. Null when it passed farther than <paramref name="nearMeters"/> from the surface, or came closest
    /// within <paramref name="minAlong"/> of the muzzle (the body is behind or beside the shooter, not downrange).
    /// </summary>
    public static NearMiss? Measure(Vector3 from, Vector3 to, Vector3 axisA, Vector3 axisB, float bodyRadius, float nearMeters, float minAlong = 1f)
    {
        float length = (to - from).Length();
        if (length < 1e-4f) return null;
        float centerGap = ShotGeometry.SegmentSegment(from, to, axisA, axisB, out float s, out float t);
        if (s * length < minAlong) return null;
        float gap = MathF.Max(0, centerGap - bodyRadius);
        if (gap > nearMeters) return null;
        var bullet = from + (to - from) * s;
        var body = axisA + (axisB - axisA) * t;
        var dir = (to - from) / length;
        return new NearMiss(gap, 1 - gap / nearMeters, bullet, Num.FlatDirection(bullet, body), dir);
    }
}
