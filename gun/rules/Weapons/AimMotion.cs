using System.Numerics;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>
/// How the drawn gun travels between the hip and the eye. Its progress (0 at the hip, 1 with the sight on the eye) is a
/// critically damped spring toward where the player wants the gun: it leaves quickly and lands softly, never overshoots,
/// and turning back midway never jumps. On the way the gun swings off the straight line (an arc), cants and dips, and all
/// of that is gone by the time it reaches the eye, so the sight comes in square. Reaching the eye it seats into the
/// shoulder (<see cref="Seated"/> once per raise, then <see cref="Sink"/> swings and settles). This is how the gun is drawn
/// and how far the view zooms; accuracy, speed and sensitivity follow the gun's own aim blend, which takes ads.inSeconds
/// (or outSeconds) exactly, as the spring does to within 2%.
/// </summary>
public sealed class AimMotion
{
    /// <summary>Past this on the way in, the gun has reached the eye (and seats).</summary>
    public const float ArrivedAt = 0.97f;
    // A critically damped spring from rest is 98% of the way there at wt = 5.83: (1 + wt) e^-wt = 0.02.
    private const float Reach = 5.83f;

    /// <summary>0 at the hip, 1 with the sight on the eye.</summary>
    public float Progress { get; private set; }
    public float Velocity { get; private set; }
    /// <summary>On the frame the gun reaches the eye: how far it came (1 from the hip, less when it turned back partway). 0 on every other frame.</summary>
    public float Seated { get; private set; }
    /// <summary>
    /// The seat into the shoulder: 0 at rest, 1 at the bottom of a full seat. It comes back through 0 after seat seconds,
    /// swings past by the seat bounce and settles (view.aim); the gun and the view both ride on it.
    /// </summary>
    public float Sink => _seat.Value;

    private bool _raising, _arrived;
    private float _from;
    private Bob _seat;

    public void Tick(bool aiming, float inSeconds, float outSeconds, AimMotionConfig c, float dt)
    {
        Seated = 0;
        if (aiming && !_raising)
        {
            _raising = true;
            _arrived = Progress >= ArrivedAt;
            _from = Progress;
        }
        else if (!aiming) _raising = false;

        float target = aiming ? 1 : 0;
        float w = Reach / MathF.Max(0.02f, aiming ? inSeconds : outSeconds);
        // x'' = w^2 (target - x) - 2 w x', stepped in slices short enough to stay stable at any frame rate.
        int slices = Math.Clamp((int)MathF.Ceiling(dt * MathF.Max(240f, 4 * w)), 1, 256);
        float h = dt / slices, p = Progress, v = Velocity;
        for (int i = 0; i < slices; i++)
        {
            v += (w * w * (target - p) - 2 * w * v) * h;
            p += v * h;
        }
        // Turning back hard can carry it a hair past an end: it stops there.
        if (p < 0 || p > 1)
        {
            p = Num.Clamp01(p);
            v = 0;
        }
        Progress = p;
        Velocity = v;

        var (stiffness, damping) = SpringShape.Swing(c.SeatSeconds, c.SeatBounce);
        if (_raising && !_arrived && Progress >= ArrivedAt)
        {
            _arrived = true;
            Seated = Num.Clamp01((ArrivedAt - _from) / ArrivedAt);
            _seat.Kick(SpringShape.KickFor(Seated, stiffness, damping));
        }
        _seat.Step(stiffness, damping, dt);
    }

    /// <summary>Back at the hip at once.</summary>
    public void Reset()
    {
        Progress = Velocity = Seated = 0;
        _raising = _arrived = false;
        _seat.Reset();
    }

    /// <summary>
    /// The gun's pose in the eye's space (metres, +x right, +y up, -z ahead; Euler degrees as the gun view turns the gun:
    /// x lifts the muzzle, y turns it left, z leans its top left) at a progress from the hip to the eye. The gun is moved
    /// as two hands move it: the support hand travels from where it holds the gun at the hip to where it holds it aimed
    /// in (bowing a little off the straight line), and the gun turns about that hand, the swing growing and then easing
    /// out so the rear (receiver, sight) comes up into the eye last and square. Without the arc, the hand goes straight and
    /// the gun only unwinds its hip turn.
    /// </summary>
    public static (Vector3 Position, Vector3 Rotation) Pose(Vector3 hipPosition, Vector3 hipRotation, Vector3 aimedPosition, float progress,
        AimMotionConfig c, bool arc = true)
    {
        float p = Num.Clamp01(progress);
        var hand = Vec(c.SupportHandMeters);
        var rotation = hipRotation * (1 - p);
        var at = Vector3.Lerp(hipPosition + Turn(hipRotation, hand), aimedPosition + hand, p);
        if (arc)
        {
            at += Vec(c.ArcMeters) * (4 * p * (1 - p));                   // the hand's path: widest halfway
            rotation += Vec(c.SwingDegrees) * (6.75f * p * p * (1 - p)); // the swing: most two thirds of the way, gone at the eye
        }
        return (at - Turn(rotation, hand), rotation);
    }

    /// <summary>
    /// A point on the gun turned by Euler degrees the way the gun view (Godot, YXZ) turns the gun: the roll (z) first, then
    /// the pitch (x), then the yaw (y).
    /// </summary>
    public static Vector3 Turn(Vector3 degrees, Vector3 point) =>
        Vector3.Transform(point, Quaternion.CreateFromYawPitchRoll(degrees.Y * Num.DegToRad, degrees.X * Num.DegToRad, degrees.Z * Num.DegToRad));

    private static Vector3 Vec(float[] xyz) => new(xyz[0], xyz[1], xyz[2]);

    /// <summary>
    /// How much of a holographic sight's reticle shows, 0 to 1. The reticle is projected at infinity on the aim, so it
    /// shows only while the sight's window is in front of the eye with room for the ring, fading as the aim nears the
    /// window's edge, and it fades in over the end of the raise. Angles in radians: the aim's offset from the window's
    /// centre, the window's half size, the ring's radius.
    /// </summary>
    public static float ReticleShows(float progress, Vector2 offset, Vector2 half, float ring)
    {
        float roomX = MathF.Max(1e-4f, half.X - ring), roomY = MathF.Max(1e-4f, half.Y - ring);
        float off = MathF.Max(MathF.Abs(offset.X) / roomX, MathF.Abs(offset.Y) / roomY);
        float inWindow = 1 - Num.SmoothStep((off - 0.7f) / 0.3f);
        float arriving = Num.SmoothStep((progress - 0.75f) / 0.2f);
        return inWindow * arriving;
    }
}
