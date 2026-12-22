using System.Collections.Generic;
using Godot;
using FpsStudy.Enemies;
using FpsStudy.Players;
using FpsStudy.Rules.Combat;
using FpsStudy.Rules.Data;
using FpsStudy.Rules.Enemies;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Players;
using FpsStudy.Rules.Weapons;
using FpsStudy.Sound;
using FpsStudy.Ui;
using FpsStudy.Visuals;
using FpsStudy.Weapons;
using FpsStudy.World;

namespace FpsStudy.Boot;

/// <summary>
/// The rifle from the FPS Study lab, set up inside this game. In the lab this class is the whole program; here it is
/// the gun's host: it loads the gun's data, builds the gun's nodes (sound, effects, the eye, the gun and its view, the
/// gun's part of the HUD), and stands between them and the game. The gun's nodes reach each other through
/// <see cref="I"/>, as they do in the lab, so their code came over almost unchanged.
/// </summary>
/// <remarks>
/// The game's side is scripts/player/hunter_player.gd. It makes this node, calls <see cref="Setup"/> and adds it under
/// the player. From then on the game tells it how the body stands (<see cref="SetBody"/>), and it asks the game what a
/// shot's ray meets ("gun_ray"), hurts what it hit ("gun_hit") and passes on splashes and messages.
/// </remarks>
public partial class Main : Node
{
    public const string DataDir = "res://gun/data", ModelsDir = "res://gun/models", SoundsDir = "res://gun/sounds";

    public static Main I { get; private set; } = null!;

    /// <summary>Seconds of play (stops while paused): the time the gun's effects and logs use.</summary>
    public static double Clock { get; private set; }

    public DataFiles Data { get; private set; } = null!;
    public StudyData D => Data.Current;
    public Arena Arena { get; } = new();
    public Pawn Player { get; private set; } = null!;
    public Arsenal Arsenal { get; private set; } = null!;
    public GunView GunView { get; private set; } = null!;
    public Effects Fx { get; private set; } = null!;
    public Sfx Sfx { get; private set; } = null!;
    public Hud Hud { get; private set; } = null!;
    /// <summary>How the game's wild animals take being shot at (the lab's nerve and reactions).</summary>
    public Animals Animals { get; private set; } = null!;
    /// <summary>The session's numbers, as the lab keeps them: printed when the hunt ends.</summary>
    public StudyStats Stats { get; } = new();

    /// <summary>The player's own gun settings (sensitivity, crosshair, the sight's brightness).</summary>
    public PlayerSettings Settings { get; private set; } = new();

    /// <summary>Every feedback layer off: the bare gun, to feel what the layers add.</summary>
    public bool Bare { get; set; }

    private Node3D _hunter = null!;
    private float _waterLevel = float.NegativeInfinity;
    private PhysicsRayQueryParameters3D? _ray;
    private double _resumedAt = -1;
    private bool _wasCaptured;
    private string _problem = "";

    /// <summary>Whether a feedback layer is on now.</summary>
    public bool On(FeelLayer layer) => !Bare && D.Feel.IsOn(layer);

    /// <summary>The first moment after the mouse was captured again: that click must not fire.</summary>
    public bool JustResumed => Time.GetTicksMsec() / 1000.0 - _resumedAt < 0.15;

    public bool MouseCaptured => Input.MouseMode == Input.MouseModeEnum.Captured;

    /// <summary>Degrees the view turns per mouse count: the player's sensitivity, or player.json's default.</summary>
    public float DegreesPerCount => Settings.DegreesPerCount(D.Player);

    /// <summary>The crosshair on screen: the player's own, or feel.json's default.</summary>
    public CrosshairStyle Crosshair => Settings.Crosshair ?? D.Feel.Crosshair;

    /// <summary>The holographic sight's brightness step: the player's own, or the weapon's.</summary>
    public int ReticleStep
    {
        get
        {
            var v = Arsenal.Weapon.View;
            return ReticleLight.Step(Settings.ReticleBrightness ?? v.ReticleBrightness, 0, v.ReticleSteps);
        }
    }

    /// <summary>The sight's buttons: a step brighter (or dimmer), remembered.</summary>
    public void StepReticle(int by)
    {
        var v = Arsenal.Weapon.View;
        int step = ReticleLight.Step(ReticleStep, by, v.ReticleSteps);
        Settings.ReticleBrightness = step;
        SettingsStore.Save(Settings);
        Toast($"Reticle brightness {step} / {v.ReticleSteps}");
    }

    // --- what the game calls -----------------------------------------------------------------------------------------

    /// <summary>Why the gun could not be set up (its data files have a mistake), or "" when it is ready.</summary>
    public string Problem() => _problem;

    /// <summary>Before this node enters the tree: the body that carries the gun, and how high the water lies.</summary>
    public void Setup(Node3D hunter, float waterLevel)
    {
        _hunter = hunter;
        _waterLevel = waterLevel;
    }

    /// <summary>The view: the game's camera while the gun is carried.</summary>
    public Camera3D Camera() => Player.Eye;

    /// <summary>The world's sun, so the gun is lit as the world is.</summary>
    public void SetSun(DirectionalLight3D sun) => Arena.Sun = sun;

    /// <summary>The world's air (its environment), so the gun takes its sky, ambient light, exposure and colour grade.</summary>
    public void SetAir(Godot.Environment air) => Arena.Air = air;

    /// <summary>The game's own mouse settings, on top of the gun's sensitivity.</summary>
    public void SetLook(float scale, bool invertY)
    {
        Player.LookScale = scale;
        Player.InvertY = invertY;
    }

    public void SetAim(float yawRadians, float pitchRadians)
    {
        Player.Yaw = Mathf.RadToDeg(yawRadians);
        Player.Pitch = Mathf.RadToDeg(pitchRadians);
    }

    public float YawRadians() => Mathf.DegToRad(Player.Yaw);

    public float PitchRadians() => Mathf.DegToRad(Player.Pitch);

    /// <summary>Turns the aim by degrees (right and down are positive): the gamepad's stick.</summary>
    public void TurnDegrees(float degreesRight, float degreesDown)
    {
        if (!Player.Down && !Player.Locked) Player.TurnDegrees(degreesRight, degreesDown);
    }

    /// <summary>Shakes the view (0 to 1): a roar close by, a hard landing.</summary>
    public void Shake(float trauma) => Player.Eye.AddShake(trauma);

    /// <summary>How the body stands, every physics step.</summary>
    public void SetBody(bool crouching, bool sprinting, bool grounded, float speedFraction, Vector3 velocity)
    {
        Player.Crouching = crouching;
        Player.Sprinting = sprinting;
        Player.Grounded = grounded;
        Player.SpeedFraction = speedFraction;
        Player.Velocity = velocity;
    }

    /// <summary>Dead (no shooting, the view sinks by <paramref name="slump"/>, 0 to 1) or back up.</summary>
    public void SetDown(bool down, float slump)
    {
        Player.Down = down;
        Player.Slump = slump;
    }

    /// <summary>The game holds the controls (its scripted test): the mouse and the buttons do nothing.</summary>
    public void SetLocked(bool locked) => Player.Locked = locked;

    public bool WantsAim() => Arsenal.WantsAim;

    /// <summary>The trigger is down (a sprint stops for it).</summary>
    public bool TriggerHeld() => !Player.Locked && MouseCaptured && Input.IsActionPressed(Keys.Fire);

    /// <summary>How much slower the body moves for aiming in (1 at the hip).</summary>
    public float MoveScale() => Mathf.Lerp(1f, Arsenal.Weapon.Ads.MoveSpeedMultiplier, Arsenal.AdsBlend);

    /// <summary>How the body moves (gun/data/player.json), read by the game each physics step so a saved change shows at once.</summary>
    public Godot.Collections.Dictionary Numbers()
    {
        var p = D.Player;
        return new Godot.Collections.Dictionary
        {
            ["walk"] = p.WalkSpeed, ["sprint"] = p.SprintSpeed, ["crouch"] = p.CrouchSpeed,
            ["ground_accel"] = p.GroundAccel, ["ground_decel"] = p.GroundDecel, ["air_accel"] = p.AirAccel,
            ["jump"] = p.JumpSpeed, ["gravity"] = p.Gravity, ["radius"] = p.Radius, ["height"] = p.Height,
            ["health"] = p.Health,
        };
    }

    /// <summary>The body came down at this speed: the view dips.</summary>
    public void Land(float fallSpeed) => Player.Eye.Land(fallSpeed);

    /// <summary>Something hurt the player from over there: the view snaps away and an arc shows where from.</summary>
    public void PlayerHurt(float amount, Vector3 from)
    {
        Stats.DamageTaken += amount;
        Hud.Damaged(from, amount);
        Player.Eye.Hit(amount, from);
        Sfx.Play("player_hurt");
    }

    /// <summary>This frame's input instead of the mouse (the game's scripted test).</summary>
    public void ScriptInput(bool triggerHeld, bool triggerPressed, bool reloadPressed, bool aim)
    {
        Arsenal.Script = new GunInput { TriggerHeld = triggerHeld, TriggerPressed = triggerPressed, ReloadPressed = reloadPressed };
        Arsenal.ScriptAim = aim;
    }

    /// <summary>No spread and no recoil, so a shot goes exactly where it is aimed (the scripted test).</summary>
    public void SetSteady(bool steady) => Arsenal.Steady = steady;

    /// <summary>The gun's numbers now, for the scripted test and the log.</summary>
    public Godot.Collections.Dictionary Report() => new()
    {
        ["weapon"] = Arsenal.Weapon.Name, ["rounds"] = Arsenal.Gun.Rounds, ["phase"] = Arsenal.Gun.Phase.ToString(),
        ["shots"] = Stats.Shots, ["hits"] = Stats.Hits, ["kills"] = Stats.Kills, ["sounds"] = D.Sounds.Sounds.Count,
        ["arms"] = GunView.Arms is not null,
        ["animals"] = Animals.Count, ["near_misses"] = Stats.NearMisses, ["close_calls"] = Stats.CloseCalls,
        ["flinches"] = Stats.ReactionsOf(Reaction.Flinch), ["scatters"] = Stats.ReactionsOf(Reaction.Scatter),
        ["flees"] = Stats.ReactionsOf(Reaction.Flee), ["staggers"] = Animals.Staggers, ["interrupts"] = Animals.Interrupts,
    };

    /// <summary>A wild animal is in play: from now on it reacts to gunfire as its species' block in animals.json says.</summary>
    public void AnimalAdd(Node3D animal, string species, string name) => Animals.Add(animal, species, name);

    /// <summary>It was taken off the map without dying.</summary>
    public void AnimalRemove(GodotObject animal) => Animals.Remove(animal);

    /// <summary>It died (of anything): its own kind nearby feel it.</summary>
    public void AnimalDied(GodotObject animal) => Animals.Died(animal);

    // --- what the gun asks of the game -------------------------------------------------------------------------------

    /// <summary>
    /// What a shot's ray meets first within <paramref name="range"/>: the ground, a trunk or a rock (the physics world's
    /// first layer), the water's surface, or an animal (the game's own test against its animals: "gun_ray").
    /// </summary>
    public WorldHit Trace(Vector3 origin, Vector3 dir, float range)
    {
        float t = range;
        var kind = Struck.Nothing;
        var normal = Vector3.Up;
        _ray ??= new PhysicsRayQueryParameters3D { CollisionMask = Layers.World, CollideWithAreas = false };
        _ray.From = origin;
        _ray.To = origin + dir * range;
        var ground = _hunter.GetWorld3D().DirectSpaceState.IntersectRay(_ray);
        if (ground.Count > 0)
        {
            t = (ground["position"].AsVector3() - origin).Length();
            normal = ground["normal"].AsVector3();
            kind = Struck.Ground;
        }
        if (dir.Y < -1e-5f && origin.Y > _waterLevel)
        {
            float toWater = (origin.Y - _waterLevel) / -dir.Y;
            if (toWater < t)
            {
                t = toWater;
                normal = Vector3.Up;
                kind = Struck.Water;
            }
        }
        var animal = _hunter.Call("gun_ray", origin, dir, t).AsGodotDictionary();
        if (animal is not null && animal.Count > 0)
            return new WorldHit(Struck.Animal, animal["t"].AsSingle(), -dir, animal["animal"].AsGodotObject(), (HitPart)animal["part"].AsInt32());
        return new WorldHit(kind, t, normal, null, HitPart.Body);
    }

    /// <summary>
    /// A bullet fired from <paramref name="from"/> struck an animal. The game takes the health off (it may take less
    /// than asked: armour) and says how much it took; the animal's nerve hears of it. True if that killed it.
    /// </summary>
    public bool Hurt(GodotObject animal, float damage, HitPart part, Vector3 from, Vector3 at, Vector3 dir, out float dealt)
    {
        dealt = _hunter.Call("gun_hit", animal, damage, (int)part, at, dir).AsSingle();
        bool killed = !IsInstanceValid(animal) || !animal.Get("alive").AsBool();
        if (!killed && dealt > 0) Animals.Hurt(animal, dealt, from);
        return killed;
    }

    /// <summary>A bullet went into the water there, <paramref name="delay"/> seconds from now.</summary>
    public void Splash(Vector3 at, float delay) => _hunter.Call("gun_splash", at, delay);

    /// <summary>A shot was fired along these paths (one per pellet): the game's animals may hear it or feel it pass.</summary>
    public void ShotPassed(List<ShotTrace> traces)
    {
        if (traces.Count > 0) _hunter.Call("gun_fired", traces[0].From, traces[0].To);
    }

    /// <summary>A short message on the game's HUD (and in the log when it is an error).</summary>
    public void Toast(string text, bool error = false)
    {
        if (error) GD.PrintErr(text);
        _hunter.Call("gun_toast", text);
    }

    // --- the node ----------------------------------------------------------------------------------------------------

    public override void _Ready()
    {
        I = this;
        ProcessPriority = -110; // before the eye (-100): it knows the mouse came back before the gun reads the trigger
        Keys.Register();
        try
        {
            Data = new DataFiles();
        }
        catch (DataError e)
        {
            // A mistake in the data files, named by file and key: the game says so and carries on without the gun.
            _problem = e.Message;
            GD.PrintErr(e.Message);
            SetProcess(false);
            SetPhysicsProcess(false);
            return;
        }
        Settings = SettingsStore.Load();
        Log.Line("Gun", $"The rifle from the FPS Study lab: {D.Weapons.Weapons.Count} weapon(s), {D.Sounds.Sounds.Count} sounds.");

        Sfx = Add(new Sfx { Name = "Sfx" });
        Fx = Add(new Effects { Name = "Fx" });
        Player = Add(new Pawn { Name = "Pawn", Body = _hunter });
        Arsenal = Add(new Arsenal { Name = "Arsenal" });
        GunView = Add(new GunView { Name = "GunView" });
        Hud = Add(new Hud { Name = "GunHud" });
        Animals = Add(new Animals { Name = "Animals" });

        Data.Reloaded += OnReloaded;
        Data.Failed += message => Toast(message, error: true);
    }

    private T Add<T>(T node) where T : Node
    {
        AddChild(node);
        return node;
    }

    public override void _ExitTree()
    {
        // The hunt is over (the game is closing, or the player went back to being a raptor): the session's numbers, as
        // the lab prints them, so an impression ("the Triceratops feels spongy") can be checked against what happened.
        if (Stats.Shots > 0) Log.Line("Study", "Session: " + Stats.Summary());
        if (I == this) I = null!;
    }

    public override void _Process(double delta)
    {
        Data.Poll(delta);
        bool captured = MouseCaptured;
        if (captured && !_wasCaptured) _resumedAt = Time.GetTicksMsec() / 1000.0;
        _wasCaptured = captured;
    }

    public override void _PhysicsProcess(double delta) => Clock += delta;

    private void OnReloaded(StudyData data, List<string> changed)
    {
        Arsenal.Retune(data.Weapons);
        Animals.Retune(data.Enemies);
        if (changed.Contains("sounds.json")) Sfx.Build(data.Sounds);
        Toast($"Reloaded {string.Join(", ", changed)}");
        Log.Line("Data", $"Reloaded {string.Join(", ", changed)}.");
    }
}
