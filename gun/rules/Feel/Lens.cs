using System.Numerics;
using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Feel;

/// <summary>
/// feel.json lens: the main view seen through a camera's glass and shutter, the look of the "hyper real" bodycam games.
/// A barrel bends the view (the middle a little magnified, the edges squeezed), softness grows toward the edges (sharp
/// in the middle: what reads as foveated), red and blue part toward the edges, the corners darken, the sensor adds
/// grain, and the shutter smears the world as the camera turns. All of it is drawn over the world (the gun takes the
/// glass but not the turn's smear: it turns with the camera); the HUD stays clean. The middle of the view never moves,
/// so the crosshair stays exactly on the aim. Pixels are at the 1600 x 900 base, like the HUD.
/// </summary>
public sealed class LensConfig
{
    /// <summary>How hard the barrel bends: 0 is a perfect pinhole; bodycams are around 0.3 and up.</summary>
    public float Distortion { get; init; } = 0.12f;
    /// <summary>How soft the corners are (pixels of blur).</summary>
    public float Softness { get; init; } = 2.5f;
    /// <summary>Where the softness starts: 0 the middle, 1 the corners.</summary>
    public float SoftStart { get; init; } = 0.4f;
    /// <summary>How far red and blue part at the corners (pixels).</summary>
    public float Fringe { get; init; } = 1.5f;
    /// <summary>How much darker the corners are (0 none, 1 black).</summary>
    public float Vignette { get; init; } = 0.3f;
    /// <summary>The share of a frame the shutter is open (0.5 is a film camera's 180 degrees; 0: no motion blur).</summary>
    public float Shutter { get; init; } = 0.5f;
    /// <summary>The longest smear a fast turn draws (pixels).</summary>
    public float MotionBlurMaxPixels { get; init; } = 40f;
    /// <summary>The sensor's noise (share of full brightness, more in the shadows).</summary>
    public float Grain { get; init; } = 0.025f;

    /// <summary>The top of the player's lens slider: three times the tuned look, a body camera at its worst.</summary>
    public const float MaxStrength = 3f;

    /// <summary>
    /// The look at a strength from the player's slider: 0 a clean view, 1 the look as tuned here, up to
    /// <see cref="MaxStrength"/>. Every effect scales together, each stopping at its own limit (the corners never go
    /// black, the shutter is never open longer than the frame).
    /// </summary>
    public LensLook At(float strength)
    {
        float k = Math.Clamp(strength, 0, MaxStrength);
        return new LensLook(
            MathF.Min(Distortion * k, 0.6f),
            MathF.Min(Softness * k, 20f),
            SoftStart,
            MathF.Min(Fringe * k, 20f),
            MathF.Min(Vignette * k, 0.85f),
            MathF.Min(Grain * k, 0.12f),
            MathF.Min(Shutter * k, 1f),
            MathF.Min(MotionBlurMaxPixels * k, 160f));
    }

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.distortion", Distortion, 0, 1);
        c.Range($"{at}.softness", Softness, 0, 20);
        c.Fraction($"{at}.softStart", SoftStart);
        c.Range($"{at}.fringe", Fringe, 0, 20);
        c.Fraction($"{at}.vignette", Vignette);
        c.Fraction($"{at}.shutter", Shutter);
        c.Range($"{at}.motionBlurMaxPixels", MotionBlurMaxPixels, 0, 200);
        c.Range($"{at}.grain", Grain, 0, 0.3f);
    }

    /// <summary>
    /// The scale that keeps the view's left and right edges on the screen's edges once the barrel has bent it. Below 1:
    /// the barrel magnifies the middle by 1 over this. (The top and bottom then lose a little; the corners reach a little
    /// past the picture, where the vignette is darkest.)
    /// </summary>
    public static float Fill(float distortion, float aspect) => 1f / (1f + distortion * aspect * aspect / 4f);

    /// <summary>
    /// Where a point of the screen (0 to 1 across and down) takes its picture from: the lens shader's mapping. The middle
    /// stays put, everything else is pulled toward it by the bend.
    /// </summary>
    public static Vector2 Source(Vector2 screen, float distortion, float aspect)
    {
        var shape = new Vector2(aspect, 1);
        var p = (screen - new Vector2(0.5f)) * shape;
        float bend = (1 + distortion * p.LengthSquared()) * Fill(distortion, aspect);
        return p * bend / shape + new Vector2(0.5f);
    }
}

/// <summary>The lens's look at one strength (<see cref="LensConfig.At"/>): what the lens passes draw.</summary>
public readonly record struct LensLook(
    float Distortion, float Softness, float SoftStart, float Fringe, float Vignette, float Grain, float Shutter, float MotionBlurMaxPixels);
