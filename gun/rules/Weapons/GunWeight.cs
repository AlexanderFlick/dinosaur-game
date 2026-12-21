using System.Numerics;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>
/// The rifle's weight in the hands (view.weight). With the left hand on the handguard, both arms carry it and it holds
/// still. When the left hand lets go (to fetch a magazine), the right arm alone takes the weight: the gun sags and its
/// muzzle drops (the weight hangs ahead of the grip), overshooting a little as the arm catches it, and while one arm holds
/// it, it wanders slowly (the arm's big muscles) and trembles a little (the small ones). When the left hand takes the
/// handguard again, the gun is lifted back and eases to rest without swinging past (the owner: the end of a reload
/// should ease, not wiggle).
/// </summary>
public sealed class GunWeight
{
    private Spring3 _load;
    private float _alone, _time, _lastAlone;
    private bool _lifting;

    /// <summary>Where the weight puts the gun (metres: +x right, +y up, +z back toward the eye).</summary>
    public Vector3 Position { get; private set; }
    /// <summary>How the weight turns it (degrees: x lifts the muzzle, y turns it left, z leans its top left).</summary>
    public Vector3 Rotation { get; private set; }
    /// <summary>How much of the weight the right arm alone carries now (0 to about 1; the catch swings it a little past).</summary>
    public float Load => _load.Value.X;

    /// <summary><paramref name="support"/>: how much the left hand carries the gun (1 on the handguard, 0 away from it).</summary>
    public void Step(float support, GunWeightConfig c, float dt)
    {
        float alone = 1 - Num.Clamp01(support);
        // Once the left hand starts taking the weight back, the arms lift it back and ease it to rest; the catch (the
        // hand letting go) swings past and settles.
        if (alone < _lastAlone - 1e-4f) _lifting = true;
        else if (alone > _lastAlone + 1e-4f) _lifting = false;
        _lastAlone = alone;
        var (stiffness, damping) = _lifting ? SpringShape.Settle(c.CatchSeconds) : SpringShape.Swing(c.CatchSeconds, c.CatchBounce);
        _load.Step(new Vector3(alone, 0, 0), stiffness, damping, dt);
        _alone = Num.Damp(_alone, alone, 0.2f, dt);
        _time += dt;
        float t = _time, sag = _load.Value.X;
        // Sums of sines at unrelated rates: smooth, and never quite repeating.
        float rise = MathF.Sin(t * 1.9f) * 0.55f + MathF.Sin(t * 3.3f + 1.1f) * 0.3f + MathF.Sin(t * 5.1f + 2.3f) * 0.15f;
        float side = MathF.Sin(t * 1.4f + 0.6f) * 0.55f + MathF.Sin(t * 2.9f + 2.0f) * 0.3f + MathF.Sin(t * 4.7f + 0.3f) * 0.15f;
        float tremor = MathF.Sin(t * 49f) * 0.6f + MathF.Sin(t * 61f + 1.7f) * 0.4f;
        float sway = c.SwayDegrees * _alone, drift = c.SwayMeters * _alone;
        Position = new Vector3(side * drift, -c.SagMeters * sag + rise * drift, 0);
        Rotation = new Vector3(-c.SagDegrees * sag + rise * sway + tremor * c.TremorDegrees * _alone, side * sway, -c.SagRollDegrees * sag);
    }

    public void Reset()
    {
        _load.Reset();
        _alone = _lastAlone = 0;
        _lifting = false;
        Position = Rotation = Vector3.Zero;
    }
}
