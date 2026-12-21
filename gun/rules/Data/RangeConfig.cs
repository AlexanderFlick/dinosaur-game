namespace FpsStudy.Rules.Data;

/// <summary>
/// What is left of the lab's range.json here: the wind. The Range itself (its floor, cover blocks and spawns) stayed
/// in the lab; this game has its own world.
/// </summary>
public sealed class RangeConfig
{
    /// <summary>The wind that carries bullet trace and impact dust (it does not move bullets: the hit is instant).</summary>
    public WindConfig Wind { get; init; } = new();
}

public sealed class WindConfig
{
    /// <summary>Where the air moves toward: 0 is straight down the Range (-z, away from the start), 90 is to the right (+x).</summary>
    public float TowardDegrees { get; init; } = 90f;
    /// <summary>Metres per second.</summary>
    public float Speed { get; init; } = 3.5f;
    /// <summary>How much it gusts (0 steady, 1 from calm to double).</summary>
    public float Gusts { get; init; } = 0.4f;

    /// <summary>The wind's velocity now (x, z), gusting smoothly over time.</summary>
    public (float X, float Z) At(double time)
    {
        float gust = 1f + Gusts * (0.6f * MathF.Sin((float)time * 0.71f) + 0.4f * MathF.Sin((float)time * 1.93f + 1.3f));
        float a = TowardDegrees * MathF.PI / 180f;
        return (MathF.Sin(a) * Speed * gust, -MathF.Cos(a) * Speed * gust);
    }
}
