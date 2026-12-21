using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Players;

public enum CrosshairShape { Cross, CrossDot, T, Circle, Dot }

/// <summary>
/// How the crosshair looks: feel.json holds the default, the Esc menu's Crosshair tab edits the player's own copy
/// (saved with their settings). Sizes are HUD pixels at the 1600 x 900 base; the gap is where the arms start, and with
/// <see cref="ShowsSpread"/> the arms move out to where the spread cone really is.
/// </summary>
public sealed class CrosshairStyle
{
    public CrosshairShape Shape { get; set; } = CrosshairShape.Cross;
    public float Length { get; set; } = 9f;
    public float Thickness { get; set; } = 2f;
    public float Gap { get; set; } = 4f;
    public string Color { get; set; } = "#FFFFFF";
    public float Opacity { get; set; } = 0.9f;
    public bool Outline { get; set; } = true;
    public bool CenterDot { get; set; }
    public bool ShowsSpread { get; set; } = true;

    public CrosshairStyle Copy() => (CrosshairStyle)MemberwiseClone();

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.length", Length, 1, 40);
        c.Range($"{at}.thickness", Thickness, 0.5f, 10);
        c.Range($"{at}.gap", Gap, 0, 40);
        c.Range($"{at}.opacity", Opacity, 0.05f, 1);
        c.True(IsHexColor(Color), $"{at}.color '{Color}' must be #RRGGBB.");
    }

    public static bool IsHexColor(string s) =>
        s.Length == 7 && s[0] == '#' && s.Skip(1).All(ch => Uri.IsHexDigit(ch));
}
