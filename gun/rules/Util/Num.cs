using System.Numerics;

namespace FpsStudy.Rules.Util;

/// <summary>Small float helpers shared by the rules.</summary>
public static class Num
{
    public const float DegToRad = MathF.PI / 180f;
    public const float RadToDeg = 180f / MathF.PI;

    public static float Clamp01(float v) => v < 0 ? 0 : v > 1 ? 1 : v;

    public static float Lerp(float a, float b, float t) => a + (b - a) * t;

    public static float InverseLerp(float a, float b, float v) =>
        MathF.Abs(b - a) < 1e-6f ? 0 : Clamp01((v - a) / (b - a));

    public static float MoveToward(float from, float to, float maxStep) =>
        MathF.Abs(to - from) <= maxStep ? to : from + MathF.Sign(to - from) * maxStep;

    /// <summary>Frame-rate independent smoothing: closes about 63% of the gap every <paramref name="seconds"/>.</summary>
    public static float Damp(float from, float to, float seconds, float dt) =>
        seconds <= 0 ? to : to + (from - to) * MathF.Exp(-dt / seconds);

    public static float SmoothStep(float t)
    {
        t = Clamp01(t);
        return t * t * (3 - 2 * t);
    }

    public static float EaseOut(float t)
    {
        t = Clamp01(t);
        return 1 - (1 - t) * (1 - t);
    }

    public static Vector3 Flat(Vector3 v) => new(v.X, 0, v.Z);

    public static float FlatDistance(Vector3 a, Vector3 b)
    {
        float dx = a.X - b.X, dz = a.Z - b.Z;
        return MathF.Sqrt(dx * dx + dz * dz);
    }

    /// <summary>The flat (XZ) direction from one point to another, or zero when they stand on the same spot.</summary>
    public static Vector3 FlatDirection(Vector3 from, Vector3 to)
    {
        var d = Flat(to - from);
        float length = d.Length();
        return length < 1e-5f ? Vector3.Zero : d / length;
    }

    /// <summary>The flat vector turned 90 degrees to the right of <paramref name="v"/> (looking down -Z, right is +X).</summary>
    public static Vector3 RightOf(Vector3 v) => new(-v.Z, 0, v.X);

    public static Vector3 SafeNormalize(Vector3 v, Vector3 fallback)
    {
        float length = v.Length();
        return length < 1e-6f ? fallback : v / length;
    }
}
