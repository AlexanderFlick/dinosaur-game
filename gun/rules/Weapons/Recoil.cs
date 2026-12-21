using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>
/// Where recoil has pushed the aim. Each shot kicks the aim up (and sideways); <see cref="RecoilConfig.RecoverFraction"/>
/// of the kick is held here and returns by itself after a short delay, the rest moves the player's own aim for good
/// (the player pulls it down). Pulling down during a spray eats the recoverable climb first, so the recovery never drags
/// the aim below where the player put it. Degrees; pitch + is up, yaw + is right.
/// </summary>
public sealed class Recoil
{
    public float Pitch { get; private set; }
    public float Yaw { get; private set; }

    private float _sinceKick = float.PositiveInfinity;

    /// <summary>One shot's kick. Returns the permanent part (pitch, yaw), which the caller adds to the player's aim.</summary>
    public (float Pitch, float Yaw) Kick(RecoilConfig c, int shotIndex, float adsBlend, bool crouched, Rng rng)
    {
        float scale = Num.Lerp(1, c.AdsMultiplier, Num.Clamp01(adsBlend)) * (crouched ? c.CrouchMultiplier : 1f);
        if (shotIndex == 0) scale *= c.FirstShotMultiplier;

        float pitch, yaw;
        if (shotIndex < c.Pattern.Count)
        {
            var step = c.Pattern[shotIndex];
            yaw = step[0] * c.YawDegrees;
            pitch = step[1] * c.PitchDegrees + rng.Signed() * c.PitchJitterDegrees;
        }
        else
        {
            pitch = c.PitchDegrees + rng.Signed() * c.PitchJitterDegrees;
            yaw = rng.Signed() * c.YawDegrees + c.YawBiasDegrees;
        }
        pitch *= scale;
        yaw *= scale;

        float keepPitch = pitch * c.RecoverFraction, keepYaw = yaw * c.RecoverFraction;
        if (Pitch + keepPitch > c.MaxClimbDegrees) keepPitch = MathF.Max(0, c.MaxClimbDegrees - Pitch);
        Pitch += keepPitch;
        Yaw += keepYaw;
        _sinceKick = 0;
        return (pitch * (1 - c.RecoverFraction), yaw * (1 - c.RecoverFraction));
    }

    /// <summary>The recoverable part drifts back to zero after the delay, at the recovery speed.</summary>
    public void Tick(RecoilConfig c, float dt)
    {
        _sinceKick += dt;
        if (_sinceKick < c.RecoverDelaySeconds) return;
        float length = MathF.Sqrt(Pitch * Pitch + Yaw * Yaw);
        if (length <= 0) return;
        float step = c.RecoverDegreesPerSecond * dt;
        if (step >= length)
        {
            Pitch = 0;
            Yaw = 0;
            return;
        }
        float k = (length - step) / length;
        Pitch *= k;
        Yaw *= k;
    }

    /// <summary>The player moved the aim up by <paramref name="delta"/> (negative: down). Returns the part left for the player's own aim.</summary>
    public float AbsorbPitch(float delta)
    {
        float left = Absorb(Pitch, delta, out float offset);
        Pitch = offset;
        return left;
    }

    /// <summary>The player moved the aim right by <paramref name="delta"/> (negative: left). Returns the part left for the player's own aim.</summary>
    public float AbsorbYaw(float delta)
    {
        float left = Absorb(Yaw, delta, out float offset);
        Yaw = offset;
        return left;
    }

    public void Reset()
    {
        Pitch = 0;
        Yaw = 0;
        _sinceKick = float.PositiveInfinity;
    }

    private static float Absorb(float offset, float delta, out float newOffset)
    {
        newOffset = offset;
        if (offset == 0 || delta == 0 || MathF.Sign(offset) == MathF.Sign(delta)) return delta;
        float take = MathF.Min(MathF.Abs(offset), MathF.Abs(delta));
        newOffset = offset - MathF.Sign(offset) * take;
        return delta + MathF.Sign(offset) * take;
    }
}
