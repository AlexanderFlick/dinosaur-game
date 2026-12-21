using System.Collections.Generic;
using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Weapons;

namespace FpsStudy.Ui;

public enum HitKind { Body, Head, Weak, Kill }

/// <summary>
/// The gun's part of the HUD: a crosshair whose arms sit where the spread cone really is (and which follows the true
/// aim through camera punch and shake), hit markers, where damage came from, the ammo count, and the reaction feed
/// (what the animals just did about the gunfire, and why). Health, the pack, the target and messages are the game's
/// own HUD (scripts/ui/hud.gd), drawn over this one.
/// </summary>
public partial class Hud : CanvasLayer
{
    private HudCanvas _canvas = null!;
    private Label _ammo = null!, _weapon = null!;
    private VBoxContainer _feed = null!;
    private readonly List<(Label Label, double At)> _feedLines = new();
    private string _lastAmmo = "";

    // Read by the canvas.
    public Vector2 AimPoint { get; private set; }
    public float SpreadPixels { get; private set; }
    public float CrosshairAlpha { get; private set; } = 1;
    public HitKind MarkerKind { get; private set; }
    public float MarkerAge { get; private set; } = 99;
    public readonly List<(float Angle, float Age, float Strength)> DamageArcs = new();

    public override void _Ready()
    {
        Layer = 0; // with the gun (it is added after the gun view, so it draws over it), under the game's own HUD and menu
        ProcessMode = ProcessModeEnum.Always;
        _canvas = new HudCanvas { Hud = this, MouseFilter = Control.MouseFilterEnum.Ignore };
        AddChild(_canvas);
        _canvas.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        _ammo = Text(40, HorizontalAlignment.Right);
        Place(_ammo, Control.LayoutPreset.BottomRight, new Vector2(-330, -112), new Vector2(-44, -60));
        _weapon = Text(18, HorizontalAlignment.Right, new Color(1, 1, 1, 0.75f));
        Place(_weapon, Control.LayoutPreset.BottomRight, new Vector2(-430, -140), new Vector2(-44, -114));
        _feed = new VBoxContainer { MouseFilter = Control.MouseFilterEnum.Ignore };
        AddChild(_feed);
        Place(_feed, Control.LayoutPreset.TopLeft, new Vector2(24, 24), new Vector2(760, 280));
    }

    private Label Text(int size, HorizontalAlignment align, Color? color = null)
    {
        var label = new Label { HorizontalAlignment = align, MouseFilter = Control.MouseFilterEnum.Ignore };
        label.AddThemeFontSizeOverride("font_size", size);
        label.AddThemeColorOverride("font_color", color ?? Colors.White);
        label.AddThemeColorOverride("font_outline_color", new Color(0, 0, 0, 0.85f));
        label.AddThemeConstantOverride("outline_size", 6);
        AddChild(label);
        return label;
    }

    private static void Place(Control c, Control.LayoutPreset preset, Vector2 topLeft, Vector2 bottomRight)
    {
        c.SetAnchorsPreset(preset);
        c.OffsetLeft = topLeft.X;
        c.OffsetTop = topLeft.Y;
        c.OffsetRight = bottomRight.X;
        c.OffsetBottom = bottomRight.Y;
    }

    // --- what the game tells the HUD -------------------------------------------------------------------------------

    public void Marker(HitKind kind)
    {
        if (!Main.I.On(FeelLayer.HitMarkers)) return;
        if (MarkerAge < 0.05f && kind < MarkerKind) return; // a stronger marker this instant stays
        MarkerKind = kind;
        MarkerAge = 0;
    }

    public void Damaged(Vector3 from, float amount)
    {
        var eye = Main.I.Player.Eye;
        var local = eye.GlobalTransform.Basis.Inverse() * (from - eye.GlobalPosition);
        float angle = Mathf.Atan2(local.X, -local.Z);
        DamageArcs.Add((angle, 0, Mathf.Clamp(amount / 20f, 0.4f, 1f)));
    }

    /// <summary>A line in the feed: what an animal just did about being shot at, and why. It fades after a few seconds.</summary>
    public void Feed(string text, Color color)
    {
        if (!Main.I.On(FeelLayer.ReactionFeed)) return;
        var label = new Label { Text = text, MouseFilter = Control.MouseFilterEnum.Ignore };
        label.AddThemeFontSizeOverride("font_size", 16);
        label.AddThemeColorOverride("font_color", color);
        label.AddThemeColorOverride("font_outline_color", new Color(0, 0, 0, 0.85f));
        label.AddThemeConstantOverride("outline_size", 5);
        _feed.AddChild(label);
        _feedLines.Add((label, Time.GetTicksMsec() / 1000.0));
        while (_feedLines.Count > 7)
        {
            _feedLines[0].Label.QueueFree();
            _feedLines.RemoveAt(0);
        }
    }

    /// <summary>A short message: the game's own HUD shows it.</summary>
    public void Toast(string text, bool error = false) => Main.I.Toast(text, error);

    // --- every frame -----------------------------------------------------------------------------------------------

    public override void _Process(double delta)
    {
        // Behind the game's menu (the tree is paused) the crosshair and the count would only be clutter.
        Visible = !GetTree().Paused && !Main.I.Player.Down;
        if (!Visible) return;
        float dt = (float)delta;
        var m = Main.I;
        var arsenal = m.Arsenal;
        var gun = arsenal.Gun;
        var eye = m.Player.Eye;

        // The true aim on screen (camera punch and shake move the view, not the aim).
        var size = _canvas.Size;
        float tanHalf = Mathf.Tan(Mathf.DegToRad(eye.Fov) / 2);
        var local = eye.GlobalTransform.Basis.Inverse() * eye.AimForward;
        float k = size.Y / 2 / tanHalf;
        AimPoint = size / 2 + (local.Z < -0.01f ? new Vector2(local.X / -local.Z, -local.Y / -local.Z) * k : Vector2.Zero);
        SpreadPixels = Mathf.Tan(Mathf.DegToRad(arsenal.CurrentSpread)) * k;
        float targetAlpha = gun.Phase is GunPhase.Lowered or GunPhase.Reloading ? 0.25f : 1f - Mathf.Clamp(arsenal.Aiming.Progress * 1.6f - 0.4f, 0, 1);
        CrosshairAlpha = Mathf.MoveToward(CrosshairAlpha, targetAlpha, dt * 8);

        MarkerAge += dt;
        for (int i = DamageArcs.Count - 1; i >= 0; i--)
        {
            var arc = DamageArcs[i];
            arc.Age += dt;
            if (arc.Age > 1.2f) DamageArcs.RemoveAt(i);
            else DamageArcs[i] = arc;
        }
        _canvas.QueueRedraw();

        double now = Time.GetTicksMsec() / 1000.0;
        for (int i = _feedLines.Count - 1; i >= 0; i--)
        {
            var (label, at) = _feedLines[i];
            float age = (float)(now - at);
            label.Modulate = new Color(1, 1, 1, Mathf.Clamp(1 - (age - 4) / 1.5f, 0, 1));
            if (age > 5.5f)
            {
                label.QueueFree();
                _feedLines.RemoveAt(i);
            }
        }

        string ammo = gun.Phase == GunPhase.Reloading ? $"{gun.Rounds}  reloading" : gun.Endless ? $"{gun.Rounds} / \u221e" : $"{gun.Rounds} / {gun.Reserve}";
        if (ammo != _lastAmmo)
        {
            _lastAmmo = ammo;
            _ammo.Text = ammo;
            _weapon.Text = $"{arsenal.Weapon.Name}";
        }
        bool lowAmmo = gun.Rounds <= arsenal.Weapon.Ammo.LowAmmoAt;
        _ammo.AddThemeColorOverride("font_color", gun.Rounds == 0 ? new Color(1, 0.3f, 0.25f) : lowAmmo ? new Color(1, 0.8f, 0.3f) : Colors.White);
    }
}

/// <summary>Draws the crosshair, hit markers and damage arcs.</summary>
public partial class HudCanvas : Control
{
    public Hud Hud { get; set; } = null!;

    public override void _Draw()
    {
        var feel = Main.I.D.Feel;
        var c = Hud.AimPoint;
        CrosshairPainter.Draw(this, c, Main.I.Crosshair, Hud.SpreadPixels, Hud.CrosshairAlpha);

        var marker = feel.HitMarker;
        float life = Hud.MarkerKind == HitKind.Kill ? marker.KillSeconds : marker.Seconds;
        if (Hud.MarkerAge < life)
        {
            float t = Hud.MarkerAge / life;
            float pop = Hud.MarkerKind == HitKind.Kill ? 1.5f - 0.5f * t : 1.15f - 0.15f * t;
            var color = Hud.MarkerKind switch
            {
                HitKind.Kill => new Color(1, 0.25f, 0.2f),
                HitKind.Head => new Color(1, 0.78f, 0.2f),
                HitKind.Weak => new Color(0.35f, 0.95f, 1f),
                _ => Colors.White,
            };
            color.A = 1 - t * t;
            float inner = 6 * pop, outer = (6 + marker.Size) * pop;
            float width = Hud.MarkerKind == HitKind.Kill ? 3.5f : 2.5f;
            foreach (var d in new[] { new Vector2(1, 1), new Vector2(1, -1), new Vector2(-1, 1), new Vector2(-1, -1) })
            {
                var n = d.Normalized();
                DrawLine(c + n * inner, c + n * outer, color, width, true);
            }
            if (Hud.MarkerKind == HitKind.Kill) DrawArc(c, outer + 6, 0, Mathf.Tau, 40, new Color(color, color.A * 0.6f), 2f, true);
        }

        var center = Size / 2;
        foreach (var (angle, age, strength) in Hud.DamageArcs)
        {
            float a = (1 - age / 1.2f) * strength;
            float mid = angle - Mathf.Pi / 2;
            DrawArc(center, 130, mid - 0.38f, mid + 0.38f, 24, new Color(1, 0.15f, 0.1f, a), 7f, true);
        }
    }
}
