using Godot;
using FpsStudy.Boot;

namespace FpsStudy.Players;

/// <summary>
/// The player as the gun sees them. In the lab this is the player's body itself; here the body is the game's own
/// (scripts/player/hunter_player.gd), which moves it and tells this node how it stands each physics step. What stays
/// here is the aim: the mouse turns it the moment it moves (recoil eats a pull against the climb first), and the
/// <see cref="Eye"/> is the view.
/// </summary>
public partial class Pawn : Node
{
    /// <summary>The player's own aim in degrees (recoil adds on top). Yaw + turns left, pitch + looks up.</summary>
    public float Yaw { get; set; }
    public float Pitch { get; set; }
    public bool Crouching { get; set; }
    public bool Sprinting { get; set; }
    public bool Grounded { get; set; } = true;
    /// <summary>Flat speed over walking speed.</summary>
    public float SpeedFraction { get; set; }
    public Vector3 Velocity { get; set; }
    /// <summary>Dead: no shooting, no looking.</summary>
    public bool Down { get; set; }
    /// <summary>How far the view has sunk to the ground after dying (0 standing, 1 lying).</summary>
    public float Slump { get; set; }
    /// <summary>The game holds the controls (its scripted test).</summary>
    public bool Locked { get; set; }
    /// <summary>The game's own mouse sensitivity setting, on top of the gun's.</summary>
    public float LookScale { get; set; } = 1f;
    public bool InvertY { get; set; }
    /// <summary>The body that is moved (the game's player).</summary>
    public Node3D Body { get; set; } = null!;
    public Eye Eye { get; private set; } = null!;

    /// <summary>Mouse movement (pixels) since the gun view last took it, for sway.</summary>
    public Vector2 MouseSinceFrame { get; set; }

    public override void _Ready()
    {
        Eye = new Eye { Name = "Eye" };
        AddChild(Eye);
    }

    public override void _UnhandledInput(InputEvent e)
    {
        if (e is not InputEventMouseMotion motion || !Main.I.MouseCaptured || Down || Locked) return;
        Turn(motion.ScreenRelative.X, motion.ScreenRelative.Y);
        MouseSinceFrame += motion.ScreenRelative;
    }

    /// <summary>Turns the aim by a mouse movement in counts (right and down are positive), as the mouse does.</summary>
    public void Turn(float countsRight, float countsDown)
    {
        float degreesPerCount = Main.I.DegreesPerCount * LookScale; // the player's settings
        TurnDegrees(countsRight * degreesPerCount, (InvertY ? -countsDown : countsDown) * degreesPerCount);
    }

    /// <summary>Turns the aim by degrees (right and down are positive), slower aimed in, as the gamepad's stick does.</summary>
    public void TurnDegrees(float degreesRight, float degreesDown)
    {
        var arsenal = Main.I.Arsenal;
        float scale = arsenal.SensitivityScale;
        // A pull against the recoil eats the climb first (Rules Recoil.Absorb*): what is left moves the player's aim.
        float right = arsenal.Recoil.AbsorbYaw(degreesRight * scale);
        float up = arsenal.Recoil.AbsorbPitch(-degreesDown * scale);
        Yaw = Mathf.Wrap(Yaw - right, -180f, 180f);
        Pitch = Mathf.Clamp(Pitch + up, -88f, 88f);
    }
}
