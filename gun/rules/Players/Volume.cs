namespace FpsStudy.Rules.Players;

/// <summary>
/// The Esc menu's volume slider (0 to 1) as the decibels the whole mix is turned down by. The slider is squared first,
/// so its middle sounds about half as loud (-12 dB) instead of barely quieter (-6, plain gain); at 0 it is silent.
/// </summary>
public static class Volume
{
    public const float SilentDb = -80f;

    public static float Db(float share) => share <= 0.001f ? SilentDb : MathF.Max(SilentDb, 20f * MathF.Log10(share * share));
}
