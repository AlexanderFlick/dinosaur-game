using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

/// <summary>
/// The holographic sight's brightness, set with its buttons as on the real EXPS3: so many steps, from barely lit to
/// burning. The gun view draws a level from 0 (the dimmest step: faint, thin lines) to 1 (the brightest: the lines burn
/// toward white in the middle and throw a halo).
/// </summary>
public static class ReticleLight
{
    /// <summary>The level a step draws at: 0 at step 1, 1 at the last step.</summary>
    public static float Level(int step, int steps) => steps <= 1 ? 1 : Num.Clamp01((step - 1f) / (steps - 1f));

    /// <summary>A press of the buttons: <paramref name="by"/> steps brighter (or dimmer), stopping at the ends.</summary>
    public static int Step(int step, int by, int steps) => Math.Clamp(step + by, 1, Math.Max(1, steps));
}
