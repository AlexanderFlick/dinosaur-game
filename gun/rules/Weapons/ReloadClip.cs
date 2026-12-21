using System.Numerics;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>Where a baked reload clip's own moments fall, as fractions of the clip: the old magazine comes out, the new one is seated, the bolt closes (empty reloads; NaN when the clip has none).</summary>
public readonly record struct ClipMarks(float MagOut, float MagIn, float Bolt = float.NaN);

/// <summary>
/// The hands' reload is a clip baked in Blender (tools/hands_model), played as the reload runs. This maps the reload's
/// progress onto the clip's time, stage by stage: the clip's moments are pinned to the reload's stages (reload.magOutAt,
/// magInAt, boltAt), and between them it runs evenly. However the stages are tuned, the hand seats the magazine on the
/// frame the rounds count and the click plays, and lets the charging handle go on the frame the bolt slams.
/// </summary>
public static class ReloadClip
{
    /// <summary>
    /// How far into the reload's working pose the gun is (0 at the hip, 1 up in the frame for the magazine work): it comes
    /// up over the first <see cref="ReloadViewConfig.LiftSpan"/> of the reload, and goes back down over
    /// <see cref="ReloadViewConfig.LowerSpan"/> from <see cref="ReloadViewConfig.LowerAfter"/> after the new magazine is
    /// seated (and at the latest so it is down by the end), so it is down before the left hand takes the handguard again:
    /// the hand meets it where it holds it, the wrist not folded over a raised, canted gun. Until then the left hand keeps
    /// hold of the seated magazine (<see cref="Time"/>'s hold): the pause at the top. An empty reload charges with
    /// the gun low (view.reload.chargeTilt*). The gun's tilt and the view's look down at the work follow it.
    /// </summary>
    public static float Lift(float fraction, ReloadConfig r, ReloadViewConfig v)
    {
        float down = Math.Max(0.01f, v.LowerSpan);
        float back = Math.Min(1 - down, Num.Clamp01(r.MagInAt) + v.LowerAfter);
        return Num.SmoothStep(fraction / Math.Max(0.01f, v.LiftSpan)) * (1 - Num.SmoothStep((fraction - back) / down));
    }

    /// <summary>
    /// The flick that throws the old magazine out, <paramref name="seconds"/> from the release (negative before it): how much
    /// of it the gun has made (0 at rest, 1 at the release). First a windup (the owner: "the flick of the magazine needs a
    /// little windup"): over <see cref="ReloadViewConfig.FlickWindupSeconds"/> the hand takes the gun the other way by
    /// <see cref="ReloadViewConfig.FlickWindup"/> of the flick, easing out and in. Then it twists the gun about its wrist
    /// (<see cref="ReloadViewConfig.FlickDegrees"/>) and pushes it down the magazine well
    /// (<see cref="ReloadViewConfig.FlickMeters"/>), from there, faster and faster over the last
    /// <see cref="ReloadViewConfig.FlickSeconds"/> before the release, and stops it over
    /// <see cref="ReloadViewConfig.FlickStopSeconds"/>, going a little past 1 (the magazine, let go, flies on:
    /// <see cref="Throw"/>); then brings it back over <see cref="ReloadViewConfig.FlickBackSeconds"/>, easing in and out.
    /// </summary>
    public static float Flick(float seconds, ReloadViewConfig v)
    {
        float snap = Math.Max(0.005f, v.FlickSeconds), back = Math.Max(0, v.FlickWindup), windup = Math.Max(0, v.FlickWindupSeconds);
        if (!Flicks(v) || seconds <= -snap - windup) return 0;
        if (seconds <= -snap) return -back * Num.SmoothStep((seconds + snap + windup) / Math.Max(1e-4f, windup));
        if (seconds <= 0)
        {
            float u = 1 + seconds / snap;
            return -back + (1 + back) * u * u;
        }
        float rate = FlickRate(v), stop = Math.Max(0, v.FlickStopSeconds);
        if (seconds < stop) return 1 + rate * seconds - rate * seconds * seconds / (2 * stop);
        float bottom = 1 + rate * stop / 2;
        return bottom * (1 - Num.SmoothStep((seconds - stop) / Math.Max(0.01f, v.FlickBackSeconds)));
    }

    /// <summary>Whether the reload flicks the magazine out at all (a push or a twist to make).</summary>
    public static bool Flicks(ReloadViewConfig v) => v.FlickMeters > 0 || Turn(v).LengthSquared() > 0;

    /// <summary>How fast the flick is going at the release, in shares of it a second (0 without one): from the windup's far end to the release in FlickSeconds, faster and faster.</summary>
    public static float FlickRate(ReloadViewConfig v) => Flicks(v) ? 2 * (1 + Math.Max(0, v.FlickWindup)) / Math.Max(0.005f, v.FlickSeconds) : 0;

    /// <summary>The flick's whole twist about the right wrist, as a turn in the gun's own frame (radians about x, muzzle up; y, muzzle left; z, top leaning left).</summary>
    public static Vector3 Turn(ReloadViewConfig v) =>
        v.FlickDegrees is { Length: 3 } d ? new Vector3(d[0], d[1], d[2]) * (MathF.PI / 180) : Vector3.Zero;

    /// <summary>
    /// The old magazine as it is let go, in the gun's own frame: the well, <paramref name="wellFromWrist"/> from the wrist
    /// the gun twists about, is going round the wrist and down the well (<paramref name="wellDown"/>) at the flick's rate
    /// at the release, and the magazine keeps that speed and that spin (metres and radians a second).
    /// </summary>
    public static (Vector3 Velocity, Vector3 Spin) Throw(Vector3 wellFromWrist, Vector3 wellDown, ReloadViewConfig v)
    {
        float rate = FlickRate(v);
        var turn = Turn(v);
        return ((wellDown * v.FlickMeters + Vector3.Cross(turn, wellFromWrist)) * rate, turn * rate);
    }

    /// <summary>
    /// The clip's time (0 to 1) for a reload this far along (0 to 1). Once the new magazine is seated the clip waits there
    /// for <paramref name="hold"/> of the reload (view.reload.lowerAfter: the gun stays up and the left hand keeps hold of
    /// the seated magazine through the seat's jolt, as a hand does: the owner, "in a real reload, you would still be
    /// holding on during the reaction of your right hand"), then plays the hand's way back in what is left: never more
    /// than half the time to the next stage (the bolt, or the end), so the rest is not squeezed to nothing.
    /// </summary>
    public static float Time(float fraction, ReloadConfig r, ReloadKind kind, ClipMarks marks, float hold = 0)
    {
        float f = Num.Clamp01(fraction);
        bool bolt = kind == ReloadKind.Empty && !float.IsNaN(marks.Bolt);
        // The stages (from) and the clip's marks (to), in order; a bolt stage only on an empty reload.
        Span<float> from = stackalloc float[6];
        Span<float> to = stackalloc float[6];
        int n = 0;
        Add(ref n, from, to, 0, 0);
        Add(ref n, from, to, r.MagOutAt, marks.MagOut);
        Add(ref n, from, to, r.MagInAt, marks.MagIn);
        float next = bolt ? r.BoltAt : 1;
        Add(ref n, from, to, r.MagInAt + Math.Clamp(hold, 0, Math.Max(0, (next - r.MagInAt) / 2)), marks.MagIn);
        if (bolt) Add(ref n, from, to, r.BoltAt, marks.Bolt);
        Add(ref n, from, to, 1, 1);
        for (int i = 1; i < n; i++)
        {
            if (f > from[i] && i < n - 1) continue;
            float span = from[i] - from[i - 1];
            float s = span <= 1e-6f ? 1 : Num.Clamp01((f - from[i - 1]) / span);
            return to[i - 1] + (to[i] - to[i - 1]) * s;
        }
        return 1;
    }

    private static void Add(ref int n, Span<float> from, Span<float> to, float stage, float mark)
    {
        // Each point at or after the one before, so a stage tuned out of order never runs the clip backwards.
        float a = n == 0 ? 0 : Math.Max(from[n - 1], Num.Clamp01(stage));
        float b = n == 0 ? 0 : Math.Max(to[n - 1], Num.Clamp01(mark));
        from[n] = a;
        to[n] = b;
        n++;
    }
}
