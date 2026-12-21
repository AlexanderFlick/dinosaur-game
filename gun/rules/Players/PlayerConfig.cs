using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Players;

/// <summary>player.json: how the player moves, looks and takes damage.</summary>
public sealed class PlayerConfig
{
    public float WalkSpeed { get; init; } = 5.6f;
    public float SprintSpeed { get; init; } = 8.6f;
    public float CrouchSpeed { get; init; } = 2.8f;
    public float GroundAccel { get; init; } = 70f;
    public float GroundDecel { get; init; } = 55f;
    public float AirAccel { get; init; } = 10f;
    public float JumpSpeed { get; init; } = 4.8f;
    public float Gravity { get; init; } = 15f;
    public float Radius { get; init; } = 0.35f;
    public float Height { get; init; } = 1.8f;
    public float EyeHeight { get; init; } = 1.62f;
    public float CrouchEyeHeight { get; init; } = 1.05f;
    /// <summary>Smoothing time of the eye going down and up.</summary>
    public float CrouchSeconds { get; init; } = 0.07f;
    public float MouseDegreesPerPixel { get; init; } = 0.07f;
    /// <summary>Vertical field of view.</summary>
    public float FovDegrees { get; init; } = 68f;
    public float SprintFovDegrees { get; init; } = 4f;
    public float Health { get; init; } = 100f;
    public float RegenDelaySeconds { get; init; } = 4f;
    public float RegenPerSecond { get; init; } = 30f;
    /// <summary>The camera's own walk bob (metres; keep it small, it is the first thing that makes people sick).</summary>
    public float BobMeters { get; init; } = 0.012f;
    /// <summary>Landing: the eye dips by fall speed x this, up to <see cref="LandingDipMaxMeters"/>.</summary>
    public float LandingDipPerSpeed { get; init; } = 0.012f;
    public float LandingDipMaxMeters { get; init; } = 0.09f;

    public void Validate(Checks c)
    {
        c.Positive("player.walkSpeed", WalkSpeed);
        c.Positive("player.sprintSpeed", SprintSpeed);
        c.Positive("player.crouchSpeed", CrouchSpeed);
        c.Positive("player.groundAccel", GroundAccel);
        c.Positive("player.groundDecel", GroundDecel);
        c.NotNegative("player.airAccel", AirAccel);
        c.NotNegative("player.jumpSpeed", JumpSpeed);
        c.Positive("player.gravity", Gravity);
        c.Range("player.radius", Radius, 0.1f, 1);
        c.Range("player.height", Height, 0.5f, 3);
        c.True(EyeHeight < Height && CrouchEyeHeight < EyeHeight && CrouchEyeHeight > 0, "player: crouchEyeHeight < eyeHeight < height must hold.");
        c.NotNegative("player.crouchSeconds", CrouchSeconds);
        c.Range("player.mouseDegreesPerPixel", MouseDegreesPerPixel, 0.001f, 2);
        c.Range("player.fovDegrees", FovDegrees, 30, 120);
        c.Range("player.sprintFovDegrees", SprintFovDegrees, 0, 30);
        c.Positive("player.health", Health);
        c.NotNegative("player.regenDelaySeconds", RegenDelaySeconds);
        c.NotNegative("player.regenPerSecond", RegenPerSecond);
        c.Range("player.bobMeters", BobMeters, 0, 0.2f);
        c.NotNegative("player.landingDipPerSpeed", LandingDipPerSpeed);
        c.NotNegative("player.landingDipMaxMeters", LandingDipMaxMeters);
    }
}

/// <summary>The player's health: damage, a pause, then regeneration. At 0 the player is down until revived.</summary>
public sealed class PlayerHealth
{
    private float _sinceDamage = float.PositiveInfinity;

    public PlayerHealth(float max)
    {
        Max = max;
        Value = max;
    }

    public float Max { get; private set; }
    public float Value { get; private set; }
    public bool Down => Value <= 0;

    /// <summary>Takes damage (none in god mode, but the hit still counts as recent). Returns the health actually lost.</summary>
    public float Damage(float amount, bool god)
    {
        _sinceDamage = 0;
        if (god || Down || amount <= 0) return 0;
        float before = Value;
        Value = MathF.Max(0, Value - amount);
        return before - Value;
    }

    public void Tick(PlayerConfig c, float dt)
    {
        _sinceDamage += dt;
        if (!Down && _sinceDamage >= c.RegenDelaySeconds) Value = MathF.Min(Max, Value + c.RegenPerSecond * dt);
    }

    public void Revive(float max)
    {
        Max = max;
        Value = max;
        _sinceDamage = float.PositiveInfinity;
    }
}
