using Godot;
using FpsStudy.Rules.Players;

namespace FpsStudy.Ui;

/// <summary>Draws a <see cref="CrosshairStyle"/>: the HUD's crosshair and the Esc menu's preview are the same drawing.</summary>
public static class CrosshairPainter
{
    /// <param name="spreadPixels">Where the spread cone's edge is (the arms move out to it when the style follows the spread).</param>
    public static void Draw(CanvasItem canvas, Vector2 center, CrosshairStyle style, float spreadPixels, float alpha)
    {
        if (alpha <= 0.01f) return;
        var color = Color.FromHtml(style.Color);
        color.A = style.Opacity * alpha;
        float gap = style.ShowsSpread ? Mathf.Max(style.Gap, spreadPixels) : style.Gap;
        var c = center.Round();
        if (style.Outline) Layer(canvas, c, style, gap, new Color(0, 0, 0, 0.75f * style.Opacity * alpha), 1f);
        Layer(canvas, c, style, gap, color, 0f);
    }

    private static void Layer(CanvasItem canvas, Vector2 c, CrosshairStyle s, float gap, Color color, float grow)
    {
        float t = s.Thickness, len = s.Length, g = Mathf.Round(gap);
        if (s.Shape is CrosshairShape.Cross or CrosshairShape.CrossDot or CrosshairShape.T)
        {
            Rect(canvas, c.X + g, c.Y - t / 2, len, t, color, grow);
            Rect(canvas, c.X - g - len, c.Y - t / 2, len, t, color, grow);
            Rect(canvas, c.X - t / 2, c.Y + g, t, len, color, grow);
            if (s.Shape != CrosshairShape.T) Rect(canvas, c.X - t / 2, c.Y - g - len, t, len, color, grow);
        }
        if (s.Shape == CrosshairShape.Circle) canvas.DrawArc(c, g + len / 2, 0, Mathf.Tau, 64, color, t + grow * 2, true);
        if (s.CenterDot || s.Shape is CrosshairShape.CrossDot or CrosshairShape.Dot)
        {
            float d = Mathf.Max(2f, t + (s.Shape == CrosshairShape.Dot ? 1f : 0f));
            Rect(canvas, c.X - d / 2, c.Y - d / 2, d, d, color, grow);
        }
    }

    private static void Rect(CanvasItem canvas, float x, float y, float w, float h, Color color, float grow) =>
        canvas.DrawRect(new Rect2(Mathf.Round(x - grow), Mathf.Round(y - grow), Mathf.Round(w + grow * 2), Mathf.Round(h + grow * 2)), color);
}

/// <summary>The Esc menu's crosshair preview, over a light and a dark band; the arms breathe to show how they follow the spread.</summary>
public partial class CrosshairPreview : Control
{
    private float _time;

    public override void _Process(double delta)
    {
        _time += (float)delta;
        QueueRedraw();
    }

    public override void _Draw()
    {
        var size = Size;
        DrawRect(new Rect2(0, 0, size.X, size.Y / 2), new Color(0.55f, 0.6f, 0.68f));
        DrawRect(new Rect2(0, size.Y / 2, size.X, size.Y / 2), new Color(0.22f, 0.23f, 0.25f));
        var style = Boot.Main.I.Crosshair;
        float spread = style.ShowsSpread ? (Mathf.Sin(_time * 1.8f) * 0.5f + 0.5f) * 12f : 0f;
        CrosshairPainter.Draw(this, size / 2, style, spread, 1f);
    }
}
