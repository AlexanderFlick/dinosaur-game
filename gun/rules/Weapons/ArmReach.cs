using System.Numerics;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>
/// The player's arms hang from the body, not from the gun. Each shoulder stays where the body has it, each hand goes where
/// the hold or the reload clip puts it on the gun, and the elbow bends between them toward where elbows hang (a pole: down
/// and out). This finds the elbow: the point the upper arm's length from the shoulder and the forearm's from the wrist, on
/// the pole's side (two-bone inverse kinematics).
/// <para>
/// When the hand reaches farther than the arm, the shoulder comes forward to it, as a real shoulder blade slides when the
/// arm reaches out, so the hand never leaves the gun. Close to full stretch the arm straightens ever more slowly and never
/// locks (a straight arm's elbow could flip sides from one frame to the next): from <see cref="SoftFrom"/> of its length
/// the reach eases toward <see cref="Straightest"/>, and the shoulder makes up the rest. A hand too close to the shoulder
/// for the arm to fold to pushes the shoulder back instead.
/// </para>
/// </summary>
public static class ArmReach
{
    /// <summary>The arm straightens freely up to this share of its full length...</summary>
    public const float SoftFrom = 0.9f;
    /// <summary>...and eases toward this share, never past it.</summary>
    public const float Straightest = 0.985f;

    /// <summary>Where the shoulder ended up (moved only when the hand was out of reach), the elbow, and the wrist.</summary>
    public readonly record struct Arm(Vector3 Shoulder, Vector3 Elbow, Vector3 Wrist);

    /// <summary>
    /// The arm from <paramref name="shoulder"/> to <paramref name="wrist"/>, its upper arm and forearm this long, the elbow
    /// bent toward <paramref name="pole"/> (a direction; only its part square to the arm counts), and never more than
    /// <paramref name="maxRise"/> above the shoulder along <paramref name="up"/> (a real elbow lifts about as high as its
    /// shoulder and no higher): one that would swings down round the arm until it is.
    /// </summary>
    public static Arm Solve(Vector3 shoulder, Vector3 wrist, float upper, float fore, Vector3 pole, Vector3 up = default, float maxRise = float.PositiveInfinity)
    {
        var arm = Bend(shoulder, wrist, upper, fore, pole);
        if (float.IsPositiveInfinity(maxRise) || up.LengthSquared() < 1e-12f) return arm;
        up = Vector3.Normalize(up);
        // The elbow lies on a circle round the line from the shoulder to the wrist: its height along up there is
        // centre + a cos(phi) + b sin(phi), phi measured from where the pole put it (phi 0).
        var along = Vector3.Normalize(arm.Wrist - arm.Shoulder);
        var centre = arm.Shoulder + along * Vector3.Dot(arm.Elbow - arm.Shoulder, along);
        var toElbow = arm.Elbow - centre;
        float radius = toElbow.Length();
        if (radius < 1e-6f) return arm;
        var e1 = toElbow / radius;
        var e2 = Vector3.Cross(along, e1);
        float a = radius * Vector3.Dot(e1, up), b = radius * Vector3.Dot(e2, up);
        float room = Vector3.Dot(shoulder, up) + maxRise - Vector3.Dot(centre, up);
        if (a <= room) return arm;
        // Too high: the heights over room lie in an arc round phi0 (half of it either side); go to its nearer end.
        float reach = MathF.Sqrt(a * a + b * b);
        float phi0 = MathF.Atan2(b, a);
        float half = room <= -reach ? MathF.PI : MathF.Acos(Math.Clamp(room / reach, -1f, 1f));
        float lo = phi0 - half, hi = phi0 + half;
        float phi = MathF.Abs(lo) < MathF.Abs(hi) ? lo : hi;
        return arm with { Elbow = centre + radius * (MathF.Cos(phi) * e1 + MathF.Sin(phi) * e2) };
    }

    /// <summary>The arm with its elbow toward the pole, nothing else asked of it.</summary>
    private static Arm Bend(Vector3 shoulder, Vector3 wrist, float upper, float fore, Vector3 pole)
    {
        float full = upper + fore;
        var toWrist = wrist - shoulder;
        float d = toWrist.Length();
        var along = d > 1e-6f ? toWrist / d : -Vector3.UnitZ;
        float reach = Reach(d, full);
        float least = MathF.Abs(upper - fore) + 0.02f * full;
        if (reach < least) reach = least;
        if (MathF.Abs(reach - d) > 1e-7f) shoulder = wrist - along * reach;

        // The elbow sits on the circle of points upper from the shoulder and fore from the wrist, on the pole's side.
        float cos = Math.Clamp((upper * upper + reach * reach - fore * fore) / (2 * upper * reach), -1f, 1f);
        float sin = MathF.Sqrt(1 - cos * cos);
        var side = pole - along * Vector3.Dot(pole, along);
        side = side.LengthSquared() > 1e-10f ? Vector3.Normalize(side) : Square(along);
        return new Arm(shoulder, shoulder + upper * (cos * along + sin * side), wrist);
    }

    /// <summary>
    /// How far apart the shoulder and the wrist end up for a hand this far from the shoulder: the distance itself up to
    /// <see cref="SoftFrom"/> of the arm, then easing toward <see cref="Straightest"/> of it, smoothly (no kink where
    /// the easing starts).
    /// </summary>
    public static float Reach(float distance, float full)
    {
        float soft = SoftFrom * full, most = Straightest * full;
        if (distance <= soft) return distance;
        float room = most - soft;
        return soft + room * (1 - MathF.Exp(-(distance - soft) / room));
    }

    /// <summary>
    /// The pole when the hand leads the elbow. A wrist bends only so far before it looks broken, so the elbow swings round
    /// (as a real one does when the hand turns) toward where it would be with the wrist straight: the forearm running
    /// straight back from the hand, along <paramref name="straightFore"/> (the forearm's direction toward the wrist that a
    /// straight wrist gives), <paramref name="fore"/> long. That pole is blended with the body's (down and out) by
    /// <paramref name="lead"/>: 0 the body's alone, 1 the hand's alone. Only their parts square to the line from the
    /// shoulder to the wrist count; a hand's pole that falls on that line leaves the body's.
    /// </summary>
    public static Vector3 LedPole(Vector3 shoulder, Vector3 wrist, Vector3 straightFore, float fore, Vector3 bodyPole, float lead)
    {
        var axis = Num.SafeNormalize(wrist - shoulder, -Vector3.UnitZ);
        var body = Across(bodyPole, axis);
        var hand = Across(wrist - straightFore * fore - shoulder, axis);
        if (hand == Vector3.Zero || lead <= 0) return body == Vector3.Zero ? Square(axis) : body;
        if (body == Vector3.Zero || lead >= 1) return hand;
        var blended = Vector3.Lerp(body, hand, lead);
        // Nearly opposite: no halfway exists; the stronger one wins.
        return blended.LengthSquared() < 1e-6f ? (lead >= 0.5f ? hand : body) : Vector3.Normalize(blended);
    }

    /// <summary>The unit direction of <paramref name="v"/>'s part square to <paramref name="axis"/>, or zero when it has none.</summary>
    private static Vector3 Across(Vector3 v, Vector3 axis)
    {
        var side = v - axis * Vector3.Dot(v, axis);
        return side.LengthSquared() > 1e-10f ? Vector3.Normalize(side) : Vector3.Zero;
    }

    /// <summary>Some direction square to <paramref name="v"/> (a unit vector), for when the pole runs along the arm.</summary>
    private static Vector3 Square(Vector3 v)
    {
        var other = MathF.Abs(v.Y) < 0.9f ? Vector3.UnitY : Vector3.UnitX;
        return Num.SafeNormalize(Vector3.Cross(Vector3.Cross(v, other), v), Vector3.UnitX);
    }
}
