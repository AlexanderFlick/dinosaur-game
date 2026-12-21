using System.Numerics;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Feel;

/// <summary>A damped spring in three axes (offsets: positions or Euler degrees). Stepped in small slices, so it stays stable at any frame rate.</summary>
public struct Spring3
{
    public Vector3 Value;
    public Vector3 Velocity;

    public void Kick(Vector3 displacement, Vector3 velocity)
    {
        Value += displacement;
        Velocity += velocity;
    }

    public void Step(Vector3 target, float stiffness, float damping, float dt)
    {
        const float maxSlice = 1f / 240f;
        int slices = Math.Clamp((int)MathF.Ceiling(dt / maxSlice), 1, 64);
        float h = dt / slices;
        for (int i = 0; i < slices; i++)
        {
            var acceleration = (target - Value) * stiffness - Velocity * damping;
            Velocity += acceleration * h;
            Value += Velocity * h;
        }
    }

    public void Reset()
    {
        Value = Vector3.Zero;
        Velocity = Vector3.Zero;
    }
}

/// <summary>
/// A damped spring in one axis whose motion over each step is solved exactly rather than stepped in slices, so a kick
/// swings it precisely as <see cref="SpringShape"/> says, at any frame rate. Pulls toward 0.
/// </summary>
public struct Bob
{
    public float Value;
    public float Velocity;

    public void Kick(float velocity) => Velocity += velocity;

    public void Step(float stiffness, float damping, float dt)
    {
        // x(t) = e^(-a t) (x0 cos(wd t) + (v0 + a x0) / wd sin(wd t)), with a = damping / 2 and wd^2 = stiffness - a^2.
        float a = damping / 2;
        float wd = MathF.Sqrt(MathF.Max(1e-6f, stiffness - a * a));
        float e = MathF.Exp(-a * dt), cos = MathF.Cos(wd * dt), sin = MathF.Sin(wd * dt);
        float x = Value, v = Velocity;
        Value = e * (x * cos + (v + a * x) / wd * sin);
        Velocity = e * (v * cos - (a * v + stiffness * x) / wd * sin);
    }

    public void Reset() => Value = Velocity = 0;
}

/// <summary>
/// A bob of the head (visual only): kicked, it moves out to its offsets (metres: right, up, back; degrees: pitch up, turn
/// left, lean left) along one spring, comes back through rest after its seconds, past it by its bounce of the bob, and
/// settles. A new kick takes the new offsets and adds to what is still moving.
/// </summary>
public struct HeadBob
{
    private Bob _spring;
    private float _stiffness, _damping;
    public Vector3 Meters, Degrees;

    /// <summary>How far out it is now: 0 at rest, 1 at the full bob.</summary>
    public float Share => _spring.Value;

    public Vector3 Offset => Meters * _spring.Value;
    public Vector3 Turn => Degrees * _spring.Value;

    public void Kick(Vector3 meters, Vector3 degrees, float seconds, float bounce)
    {
        (_stiffness, _damping) = SpringShape.Swing(seconds, bounce);
        (Meters, Degrees) = (meters, degrees);
        _spring.Kick(SpringShape.KickFor(1, _stiffness, _damping));
    }

    public void Step(float dt)
    {
        if (_stiffness > 0) _spring.Step(_stiffness, _damping, dt);
    }
}

/// <summary>Springs in plain terms: how long a swing takes and how much it bounces, and how hard to kick for a given swing.</summary>
public static class SpringShape
{
    /// <summary>
    /// A spring (stiffness and damping, as <see cref="Spring3.Step"/> takes them) that, kicked from rest, swings out and
    /// comes back through rest after <paramref name="seconds"/>, then swings past rest by <paramref name="bounce"/> of its
    /// first swing (0.01 to 0.8) and settles.
    /// </summary>
    public static (float Stiffness, float Damping) Swing(float seconds, float bounce)
    {
        float l = -MathF.Log(Math.Clamp(bounce, 0.01f, 0.8f));
        float zeta = l / MathF.Sqrt(MathF.PI * MathF.PI + l * l);
        float w = MathF.PI / MathF.Max(0.02f, seconds) / MathF.Sqrt(1 - zeta * zeta);
        return (w * w, 2 * zeta * w);
    }

    /// <summary>
    /// A spring that eases to a new target without ever passing it (critically damped): within 5% of it after
    /// <paramref name="seconds"/>.
    /// </summary>
    public static (float Stiffness, float Damping) Settle(float seconds)
    {
        float w = 4.7f / MathF.Max(0.02f, seconds);
        return (w * w, 2 * w);
    }

    /// <summary>The speed to kick a spring at rest with so that it swings out <paramref name="peak"/> at most.</summary>
    public static float KickFor(float peak, float stiffness, float damping)
    {
        float w = MathF.Sqrt(MathF.Max(1e-6f, stiffness));
        float zeta = damping / (2 * w);
        if (zeta >= 0.999f) return peak * w * MathF.E; // critically damped (overdamped, near enough): it peaks at v / (w e)
        float s = MathF.Sqrt(1 - zeta * zeta);
        return peak * w * MathF.Exp(zeta * MathF.Atan2(s, zeta) / s);
    }
}

/// <summary>
/// Trauma-based camera shake: events add trauma (0 to 1), it drains linearly, and the shake is trauma squared, so small
/// knocks stay subtle and big ones hit hard. The motion is a sum of sines, smooth rather than jittery.
/// </summary>
public sealed class Shake
{
    private float _time;

    public float Trauma { get; private set; }

    public void Add(float amount) => Trauma = Num.Clamp01(Trauma + amount);

    /// <summary>Advances and returns (pitch, yaw, roll) in degrees.</summary>
    public Vector3 Tick(ShakeConfig c, float dt)
    {
        _time += dt;
        Trauma = MathF.Max(0, Trauma - c.DecayPerSecond * dt);
        float s = Trauma * Trauma;
        if (s <= 0) return Vector3.Zero;
        float t = _time * c.Frequency;
        return new Vector3(c.MaxPitchDegrees * s * Wave(t, 0.1f), c.MaxYawDegrees * s * Wave(t, 17.3f), c.MaxRollDegrees * s * Wave(t, 41.7f));
    }

    private static float Wave(float x, float seed) =>
        MathF.Sin(x + seed) * 0.5f + MathF.Sin(x * 2.17f + seed * 1.3f) * 0.3f + MathF.Sin(x * 4.53f + seed * 2.1f) * 0.2f;
}
