using Godot;

namespace FpsStudy.Boot;

/// <summary>
/// The gun's input actions, registered in code. Moving, jumping, sprinting and crouching are the game's own actions
/// (scripts/game.gd); only what the gun adds is registered here.
/// </summary>
public static class Keys
{
    public const string Fire = "fire", Aim = "aim", Reload = "reload", NextWeapon = "next_weapon", PrevWeapon = "prev_weapon";
    public const string ReticleBrighter = "reticle_brighter", ReticleDimmer = "reticle_dimmer";

    public static string Slot(int n) => "slot_" + n;

    public static void Register()
    {
        if (InputMap.HasAction(Fire)) return; // a scene reload: already there
        AddKey(Reload, Key.R);
        AddMouse(Fire, MouseButton.Left);
        AddMouse(Aim, MouseButton.Right);
        AddMouse(NextWeapon, MouseButton.WheelDown);
        AddMouse(PrevWeapon, MouseButton.WheelUp);
        for (int n = 1; n <= 9; n++) AddKey(Slot(n), (Key)((long)Key.Key1 + n - 1));
        AddKey(ReticleBrighter, Key.Bracketright);
        AddKey(ReticleDimmer, Key.Bracketleft);
        // Gamepad: the triggers fire and aim, the left shoulder reloads (X sends the pack).
        InputMap.ActionAddEvent(Fire, new InputEventJoypadMotion { Axis = JoyAxis.TriggerRight, AxisValue = 1 });
        InputMap.ActionAddEvent(Aim, new InputEventJoypadMotion { Axis = JoyAxis.TriggerLeft, AxisValue = 1 });
        InputMap.ActionAddEvent(Reload, new InputEventJoypadButton { ButtonIndex = JoyButton.LeftShoulder });
    }

    private static void AddKey(string action, Key key)
    {
        if (!InputMap.HasAction(action)) InputMap.AddAction(action);
        InputMap.ActionAddEvent(action, new InputEventKey { PhysicalKeycode = key });
    }

    private static void AddMouse(string action, MouseButton button)
    {
        if (!InputMap.HasAction(action)) InputMap.AddAction(action);
        InputMap.ActionAddEvent(action, new InputEventMouseButton { ButtonIndex = button });
    }
}
