using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Players;

/// <summary>
/// Mouse sensitivity on the Source scale most FPS players know (CS, Apex, TF2): at sensitivity 1 a mouse count turns the
/// view 0.022 degrees. Distance per 360 depends on the mouse's DPI, which the game cannot read, so it is shown for
/// common DPIs.
/// </summary>
public static class Sensitivity
{
    public const float DegreesPerCountAtOne = 0.022f;
    public const float Min = 0.05f;
    public const float Max = 10f;

    public static float DegreesPerCount(float sensitivity) => DegreesPerCountAtOne * sensitivity;

    public static float FromDegreesPerCount(float degreesPerCount) => degreesPerCount / DegreesPerCountAtOne;

    /// <summary>Centimetres of mouse travel for a full turn at <paramref name="dpi"/>.</summary>
    public static float CmPer360(float sensitivity, float dpi) => 360f / DegreesPerCount(sensitivity) / dpi * 2.54f;
}

/// <summary>
/// The player's own settings (saved per user, not in the tuning data). A setting left null follows the tuning data's
/// default, so a designer's change to player.json still reaches players who never touched it.
/// </summary>
public sealed class PlayerSettings
{
    /// <summary>Mouse sensitivity on the Source scale (see <see cref="Players.Sensitivity"/>); null: player.json's default.</summary>
    public float? Sensitivity { get; set; }

    /// <summary>Exclusive fullscreen (true, the default) or a window.</summary>
    public bool? Fullscreen { get; set; }

    /// <summary>The player's crosshair; null: feel.json's default.</summary>
    public CrosshairStyle? Crosshair { get; set; }

    /// <summary>The holographic sight's brightness step; null: the weapon's default (weapons.json view.reticleBrightness).</summary>
    public int? ReticleBrightness { get; set; }

    /// <summary>How strong the camera lens is (0 a clean view, 1 as tuned in feel.json, up to 3); null: 1.</summary>
    public float? LensStrength { get; set; }

    /// <summary>How loud the whole game is (0 silent, 1 full: see <see cref="Players.Volume"/>); null: full.</summary>
    public float? Volume { get; set; }

    public void Validate(Checks c)
    {
        if (Sensitivity is { } s) c.Range("settings.sensitivity", s, Players.Sensitivity.Min, Players.Sensitivity.Max);
        if (Volume is { } v) c.Fraction("settings.volume", v);
        if (ReticleBrightness is { } b) c.Range("settings.reticleBrightness", b, 1, 40);
        if (LensStrength is { } l) c.Range("settings.lensStrength", l, 0, Feel.LensConfig.MaxStrength);
        Crosshair?.Validate(c, "settings.crosshair");
    }

    /// <summary>Degrees the view turns per mouse count: the player's setting, or the tuning default.</summary>
    public float DegreesPerCount(PlayerConfig defaults) =>
        Sensitivity is { } s ? Players.Sensitivity.DegreesPerCount(s) : defaults.MouseDegreesPerPixel;
}
