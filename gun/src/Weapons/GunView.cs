using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Util;
using FpsStudy.Rules.Weapons;
using FpsStudy.World;
using FpsStudy.Players;
using NVec = System.Numerics.Vector3;
using NVec2 = System.Numerics.Vector2;

namespace FpsStudy.Weapons;

/// <summary>
/// The first person gun. It is drawn by its own camera into a transparent layer under the HUD, so it keeps its framing
/// when the view zooms and never clips into a wall. The pose is built every drawn frame from the gun's state: on its way
/// between the hip and the eye (<see cref="AimMotion"/>: an arc, a cant and a dip, then the seat into the shoulder),
/// lowered for a sprint, tilted for a reload (magazine out, new one in, bolt home), plus springs for the kick of each
/// shot, sway from the mouse, breathing, the walk bob and the landing. The look is a <see cref="GunSkin"/> (weapons.json
/// view.model); a data reload that names another skin swaps it.
/// </summary>
public partial class GunView : CanvasLayer
{
    /// <summary>Render layer 20: only the gun camera draws it.</summary>
    public const uint RenderBit = 1u << 19;

    /// <summary>The gun's own view at the hip (degrees); aimed in it narrows to view.aimedSightFov.</summary>
    private const float HipFov = 52; // the camera's first; every frame it follows weapons.json view.hipFov

    private SubViewport _viewport = null!;
    private Camera3D _camera = null!;
    private Godot.Environment _environment = null!;
    /// <summary>The sun for the gun alone, following the Range's (<see cref="Light"/>), and the fill that turns with the view.</summary>
    private DirectionalLight3D _sun = null!, _fill = null!;
    /// <summary>The look last applied (weapons.json view.look; a data reload brings a new one).</summary>
    private GunLookConfig? _look;
    /// <summary>The world's sky, once the gun has taken it for its own reflections and ambient light (<see cref="Air"/>).</summary>
    private Sky? _worldSky;
    /// <summary>The fill light's colour and the sun's strength in the lab, where the gun's look was tuned.</summary>
    private static readonly Color LabFill = new(1.0f, 0.95f, 0.88f);
    private const float LabSun = 1.15f;
    /// <summary>Whether the head has gone with this reload's flick yet.</summary>
    private bool _flickHeadDone;
    private TextureRect _picture = null!;
    private ShaderMaterial _focus = null!, _reticleLook = null!;
    private ColorRect _reticle = null!;
    private Node3D _rig = null!;
    private GunSkin _skin = null!;
    private string _skinRequested = "", _handsRequested = "";
    private Spring3 _kickPos, _kickRot, _swayRot, _landPos, _beatPos, _beatRot, _seatPos, _seatRot, _followPos, _followRot, _liftPos, _liftRot;
    private readonly GunWeight _weight = new();
    /// <summary>Where the gun is held in the body's space this frame (the eye's, before its look down at a reload).</summary>
    private Transform3D _inBody = Transform3D.Identity;
    private ArmsClip? _clip;
    private float _clipTime, _reloadWeight, _dropAge = -1;
    private bool _pulled, _caught, _driven;
    /// <summary>The old magazine thrown by the flick (magFlick): whether it is thrown (or falls out by itself), and its flight in the camera's space.</summary>
    private bool _throws, _inFlight, _thrownPlaced;
    private float _thrownTravel, _thrownAge;
    private Transform3D _thrownStart;
    private Vector3 _thrownAt, _thrownVelocity, _thrownSpin;
    private float _sprint, _bobPhase, _breath, _boltBack, _raise = 1, _flashAge = 99, _flashSeed, _flashPop;
    private double _lastShot = -99;
    /// <summary>How far the sight has moved against the eye with the body this frame (metres, in the view).</summary>
    private Vector3 _moved;

    /// <summary>Where the holographic reticle is drawn (screen units at the 1600 x 900 base), for the scripted checks.</summary>
    public Vector2 ReticleCentre => _reticle.Position + _reticle.Size / 2;

    /// <summary>
    /// For the scripted shots (tools/shots.ps1): the gun layer seen from here (in the eye's space) instead of from the
    /// eye, beside a stand-in body (head, torso, the shoulders the arms hang from), so the arms can be checked against
    /// where a body is. Null: from the eye, as played.
    /// </summary>
    public Transform3D? Outside { get; set; }

    /// <summary>For the proof: where the magazine is in the world now.</summary>
    public Vector3 MagWorld => _skin.Mag.GlobalPosition;

    /// <summary>For the proof: where a seated magazine sits in the world now (the gun's well), and the way out of the well (the gun's down along it).</summary>
    public Vector3 WellWorld => MagParent.GlobalTransform * _skin.MagHomeTransform.Origin;
    public Vector3 WellOut => (MagParent.GlobalTransform.Basis * Vector3.Down).Normalized();

    private Node3D MagParent => _skin.Mag.GetParent() as Node3D ?? _rig;

    /// <summary>For the proof: how the last magazine the flick threw was let go, in the world (metres a second), and how fast it spun (radians a second).</summary>
    public Vector3 Thrown { get; private set; }
    public float ThrownSpin { get; private set; }

    /// <summary>For the proof: how the magazine is turned in the world now.</summary>
    public Basis MagTurn => _skin.Mag.GlobalTransform.Basis.Orthonormalized();

    /// <summary>
    /// For the scripted shots: where the left hand's joints are against the magazine as drawn now: the wrist in the
    /// magazine's own frame, and each joint's distance from its box (mm, negative inside; a finger's joint lies about 8 to
    /// 10 mm inside the glove, so that far out is a finger touching).
    /// </summary>
    public string LeftHandOnMag()
    {
        if (_skin.Arms is not { } arms || _skin.Mag is not MeshInstance3D look || look.Mesh is null) return "no arms or magazine";
        var box = look.Mesh.GetAabb();
        var toMag = look.GlobalTransform.AffineInverse() * _skin.Root.GlobalTransform;
        var wrist = toMag * arms.JointInSkin("hand.L");
        var text = new System.Text.StringBuilder(System.FormattableString.Invariant($"wrist at ({wrist.X:0.000}, {wrist.Y:0.000}, {wrist.Z:0.000}) in the magazine's frame (its box {box.Position.X:0.000} to {box.End.X:0.000}, {box.Position.Y:0.000} to {box.End.Y:0.000}, {box.Position.Z:0.000} to {box.End.Z:0.000}); from it:"));
        foreach (var bone in new[] { "hand.L", "palm.02.L", "f_index.02.L", "f_index.03.L", "f_middle.03.L", "f_ring.03.L", "f_pinky.03.L", "thumb.02.L", "thumb.03.L" })
        {
            var p = toMag * arms.JointInSkin(bone);
            var lo = box.Position - p;
            var hi = p - box.End;
            var gap = new Vector3(Mathf.Max(lo.X, hi.X), Mathf.Max(lo.Y, hi.Y), Mathf.Max(lo.Z, hi.Z));
            float d = gap.X > 0 || gap.Y > 0 || gap.Z > 0 ? new Vector3(Mathf.Max(gap.X, 0), Mathf.Max(gap.Y, 0), Mathf.Max(gap.Z, 0)).Length() : Mathf.Max(gap.X, Mathf.Max(gap.Y, gap.Z));
            text.Append(System.FormattableString.Invariant($" {bone} {d * 1000:+0;-0}"));
        }
        return text.ToString();
    }

    /// <summary>
    /// For the scripted shots: the eye against the magazine as drawn now, in the magazine's own frame: where it is, which way
    /// it looks, which way is up for it, and how tall its view is (degrees). The hands' build renders its previews from
    /// there, so the grip is judged from where the player sees it.
    /// </summary>
    public string EyeOnMag()
    {
        if (_skin.Mag is not Node3D mag) return "no magazine";
        var toMag = mag.GlobalTransform.AffineInverse();
        var eye = _camera.GlobalTransform;
        var at = toMag * eye.Origin;
        var look = (toMag.Basis * -eye.Basis.Z).Normalized();
        var up = (toMag.Basis * eye.Basis.Y).Normalized();
        return System.FormattableString.Invariant(
            $"at ({at.X:0.0000}, {at.Y:0.0000}, {at.Z:0.0000}), looking ({look.X:0.0000}, {look.Y:0.0000}, {look.Z:0.0000}), up ({up.X:0.0000}, {up.Y:0.0000}, {up.Z:0.0000}), {_camera.Fov:0.0} degrees tall");
    }

    /// <summary>For the proof: how the gun is turned in the view now (degrees: x muzzle up, y muzzle left, z its top leaning left).</summary>
    public Vector3 HeldTurn => _rig.RotationDegrees;

    /// <summary>For the scripted shots: the arms (null without them).</summary>
    public ArmsRig? Arms => _skin.Arms;

    /// <summary>For the scripted shots: where the magazine would ride in the left hand now, against where it sits at home (its offset, and the angle between them).</summary>
    public (Vector3 Offset, float Degrees) MagAgainstHome()
    {
        if (_skin.Arms is not { } arms) return (Vector3.Zero, 0);
        var carried = _skin.MagParentInverse * arms.MagHand * _skin.MagInHand;
        var home = _skin.MagHomeTransform;
        float angle = Mathf.RadToDeg((home.Basis.Orthonormalized().GetRotationQuaternion().Inverse() * carried.Basis.Orthonormalized().GetRotationQuaternion()).GetAngle());
        return (carried.Origin - home.Origin, angle > 180 ? 360 - angle : angle);
    }

    /// <summary>For the scripted shots: how far a wrist is from straight, its bend and twist in degrees (null without arms).</summary>
    public (float Bend, float Twist)? WristTurn(bool left) => _skin.Arms?.WristTurn(left);

    /// <summary>For the scripted shots: where an elbow is in the eye's space as drawn (null without arms).</summary>
    public Vector3? ElbowInEye(bool left) => _skin.Arms is { } arms ? _rig.Transform * _skin.Root.Transform * arms.ElbowInSkin(left) : null;

    /// <summary>For the scripted shots: where a hand's wrist is in the eye's space as drawn (null without arms).</summary>
    public Vector3? WristInEye(bool left) => _skin.Arms is { } arms
        ? (_rig.Transform * _skin.Root.Transform * (left ? arms.MagHand : arms.ChargeHand)).Origin
        : null;

    /// <summary>For the scripted shots: the middle of the left hand's fingers, in the eye's space (where the fist holds the magazine).</summary>
    public Vector3? LeftFingersInEye()
    {
        if (_skin.Arms is not { } arms) return null;
        var toEye = _rig.Transform * _skin.Root.Transform;
        var sum = Vector3.Zero;
        foreach (var bone in new[] { "f_index.02.L", "f_middle.02.L", "f_ring.02.L", "f_pinky.02.L" }) sum += toEye * arms.JointInSkin(bone);
        return sum / 4;
    }
    private Node3D? _body;
    private Node3D _torso = null!, _leftShoulderMark = null!, _rightShoulderMark = null!;
    private bool _boltLocked;
    private readonly Rng _rng = new(77);
    private readonly Shell[] _shells = new Shell[10];
    private int _nextShell;

    private sealed class Shell
    {
        public MeshInstance3D Node = null!;
        public Vector3 Velocity, Spin;
        public float Age = 99;
    }

    public override void _Ready()
    {
        Layer = 0;
        ProcessPriority = -90; // after the eye has been placed and the gun has fired this frame
        PhysicsInterpolationMode = PhysicsInterpolationModeEnum.Off; // posed every drawn frame, as the eye is
        _viewport = new SubViewport
        {
            TransparentBg = true,
            HandleInputLocally = false,
            Msaa3D = Viewport.Msaa.Msaa4X,
            RenderTargetUpdateMode = SubViewport.UpdateMode.Always,
        };
        _environment = GunEnvironment();
        _camera = new Camera3D
        {
            Fov = HipFov, Near = 0.01f, Far = 10, CullMask = RenderBit, Environment = _environment,
            PhysicsInterpolationMode = PhysicsInterpolationModeEnum.Off, // posed every drawn frame, with the eye
        };
        _viewport.AddChild(_camera);
        AddChild(_viewport);
        _camera.Current = true;
        // A fill light that turns with the view and reaches only the gun, so it reads whichever way the player faces (how
        // strong: weapons.json view.look.fill). Every light here sits on the gun's own layer: the gun camera culls lights
        // by its layers as it does meshes, and on the default layer this one (and the muzzle flash's) never lit the gun.
        _fill = new DirectionalLight3D
        {
            Name = "Fill",
            Layers = RenderBit,
            LightCullMask = RenderBit,
            LightEnergy = 0.35f,
            LightColor = LabFill,
            ShadowEnabled = false,
            RotationDegrees = new Vector3(-35, 25, 0),
        };
        _camera.AddChild(_fill);
        // The sun, for the gun alone: the Range's (its direction, colour and strength, followed every frame), lighting
        // only the gun layer and casting shadows on it: its own (the sight on the rail, the hands on the handguard, the
        // magazine in its well) and the Range's (step behind a block and the gun goes into its shade). Its shadow map
        // covers only the two and a half metres round the eye, so it is sharp at the gun's scale.
        _sun = new DirectionalLight3D
        {
            Name = "GunSun",
            Layers = RenderBit, // a light on another layer than the gun camera draws is culled with it
            LightCullMask = RenderBit,
            SkyMode = DirectionalLight3D.SkyModeEnum.LightOnly,
            ShadowEnabled = true,
            ShadowCasterMask = uint.MaxValue,
            DirectionalShadowMode = DirectionalLight3D.ShadowMode.Orthogonal,
            DirectionalShadowMaxDistance = 2.5f,
            ShadowBias = 0.02f,
            ShadowNormalBias = 1.0f,
            ShadowBlur = 1.5f,
            Visible = false,
        };
        _viewport.AddChild(_sun);
        // The gun's picture, out of focus by as much as the eye is on the target (aimed in), and over it the hologram's
        // reticle, which is never out of focus.
        _focus = new ShaderMaterial { Shader = new Shader { Code = FocusShader } };
        _picture = new TextureRect
        {
            Texture = _viewport.GetTexture(),
            MouseFilter = Control.MouseFilterEnum.Ignore,
            ExpandMode = TextureRect.ExpandModeEnum.IgnoreSize,
            StretchMode = TextureRect.StretchModeEnum.Scale,
            Material = _focus,
        };
        AddChild(_picture);
        _picture.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        _reticleLook = new ShaderMaterial { Shader = new Shader { Code = GunSkin.ReticleShader } };
        _reticleLook.SetShaderParameter("ring_share", GunSkin.ReticleRingShare);
        _reticleLook.SetShaderParameter("tick_reach", GunSkin.ReticleTickReach);
        _reticle = new ColorRect { Material = _reticleLook, MouseFilter = Control.MouseFilterEnum.Ignore, Visible = false };
        AddChild(_reticle);
        GetTree().Root.SizeChanged += Resize;
        Resize();

        _rig = new Node3D { Name = "Rig" };
        _camera.AddChild(_rig);
        EnsureSkin(Main.I.Arsenal.Weapon.View);
        var brass = new StandardMaterial3D { AlbedoColor = new Color(0.85f, 0.65f, 0.28f), Metallic = 0.9f, Roughness = 0.35f };
        for (int i = 0; i < _shells.Length; i++)
        {
            var node = new MeshInstance3D { Mesh = new CylinderMesh { TopRadius = 0.0045f, BottomRadius = 0.0045f, Height = 0.022f, RadialSegments = 8 }, MaterialOverride = brass, Layers = RenderBit, Visible = false, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off };
            _camera.AddChild(node);
            _shells[i] = new Shell { Node = node };
        }
    }

    public override void _ExitTree()
    {
        GetTree().Root.SizeChanged -= Resize;
        _skin?.Surfaces.Clear(); // let the materials go with the meshes
    }

    private void Resize()
    {
        var size = GetTree().Root.Size;
        _viewport.Size = new Vector2I(Mathf.Max(1, size.X), Mathf.Max(1, size.Y));
    }

    /// <summary>
    /// The gun's own light (the viewport is transparent, so its sky is never drawn, only lit with): a sky like the Range's
    /// daylight without its blue, for reflections and half the ambient, and a warm neutral for the other half. Under the
    /// Range's blue sky the anodize's tinted sheen reflects as plain grey and dark parts go navy.
    /// </summary>
    /// <remarks>
    /// Its screen-space occlusion darkens the gun's creases, slots and pockets and where the hands meet it (a radius of a
    /// few centimetres: the gun's scale, not the Range's); weapons.json view.look.occlusion sets how much.
    /// </remarks>
    private static Godot.Environment GunEnvironment() => new()
    {
        BackgroundMode = Godot.Environment.BGMode.Sky,
        Sky = new Sky { SkyMaterial = GunSky() },
        AmbientLightSource = Godot.Environment.AmbientSource.Sky,
        AmbientLightSkyContribution = 0.5f,
        AmbientLightColor = new Color(0.62f, 0.58f, 0.52f),
        AmbientLightEnergy = 1.0f,
        ReflectedLightSource = Godot.Environment.ReflectionSource.Sky,
        TonemapMode = Godot.Environment.ToneMapper.Filmic,
        SsaoEnabled = true,
        SsaoRadius = 0.04f,
        SsaoIntensity = 1.6f,
        SsaoPower = 1.4f,
        SsaoDetail = 0.6f,
        SsaoHorizon = 0.06f,
        SsaoSharpness = 0.98f,
        SsaoLightAffect = 0.1f,
    };

    /// <summary>
    /// The gun's sun follows the Range's (it never moves now, but it costs nothing to follow), and the look follows the
    /// data: the surfaces, the sun's shadows and the occlusion, set again whenever weapons.json reloads or the skin changes.
    /// </summary>
    private void Light(GunLookConfig look)
    {
        if (Main.I.Arena is { } arena && arena.Sun is { } sun)
        {
            _sun.GlobalBasis = sun.GlobalBasis;
            _sun.LightColor = sun.LightColor;
            _sun.LightEnergy = sun.LightEnergy;
            _sun.Visible = sun.Visible;
        }
        Air(look);
        if (ReferenceEquals(look, _look)) return;
        _look = look;
        _fill.Visible = look.Fill > 0;
        _sun.ShadowEnabled = look.Shadows;
        _sun.ShadowBlur = look.ShadowSoftness;
        _environment.SsaoEnabled = look.Occlusion > 0;
        _environment.SsaoIntensity = 1.6f * look.Occlusion;
        _skin.Look(look);
    }

    /// <summary>
    /// The rest of the world's light, where the world gives its air (the lab's Range has one fixed daylight and gives none,
    /// and there the gun keeps the light it was tuned in). The gun is drawn in a viewport of its own, so none of the
    /// world's air reaches it unless it is brought over: without this the rifle and the arms were the same daylight grey
    /// and tan under a red dusk, a blue night and a white mist.
    /// </summary>
    /// <remarks>
    /// Followed every frame, as the sun is, because the world's mood drifts. The ambient light (how much, what colour,
    /// how much of it from the sky), the exposure and tone curve, and the colour grade are the world's own numbers, and
    /// the sky the gun is lit by and reflects is the world's own sky, so the gun comes out of the same pipeline as the
    /// grass beside it. The fill takes the colour of the world's shade and falls off with the sun: at its lab strength
    /// under a moon it would be the brightest light on the gun.
    /// <para>
    /// Sharing the sky: a sky's reflections are worked out again whenever the suns it is drawn with change, and the
    /// engine compares them with whichever view was drawn last. The world's view has the world's sun and the gun's view
    /// has the gun's, so the gun's sun is made the same in every way the sky can see (direction, colour, strength and
    /// size) and the fill is kept out of the sky; otherwise the two views would each redo the sky every frame.
    /// </para>
    /// </remarks>
    private void Air(GunLookConfig look)
    {
        if (Main.I.Arena is not { Air: { } air } arena)
        {
            _fill.LightEnergy = look.Fill;
            return;
        }
        if (air.Sky is { } sky && !ReferenceEquals(sky, _worldSky))
        {
            _worldSky = sky;
            _environment.Sky = sky;
            _fill.SkyMode = DirectionalLight3D.SkyModeEnum.LightOnly;
            _sun.SkyMode = DirectionalLight3D.SkyModeEnum.LightAndSky;
        }
        if (arena.Sun is { } sun && _sun.LightAngularDistance != sun.LightAngularDistance) _sun.LightAngularDistance = sun.LightAngularDistance;
        if (_environment.AmbientLightEnergy != air.AmbientLightEnergy) _environment.AmbientLightEnergy = air.AmbientLightEnergy;
        if (_environment.AmbientLightColor != air.AmbientLightColor) _environment.AmbientLightColor = air.AmbientLightColor;
        if (_environment.AmbientLightSkyContribution != air.AmbientLightSkyContribution) _environment.AmbientLightSkyContribution = air.AmbientLightSkyContribution;
        if (_environment.TonemapMode != air.TonemapMode) _environment.TonemapMode = air.TonemapMode;
        if (_environment.TonemapExposure != air.TonemapExposure) _environment.TonemapExposure = air.TonemapExposure;
        if (_environment.TonemapWhite != air.TonemapWhite) _environment.TonemapWhite = air.TonemapWhite;
        if (_environment.AdjustmentEnabled != air.AdjustmentEnabled) _environment.AdjustmentEnabled = air.AdjustmentEnabled;
        if (_environment.AdjustmentBrightness != air.AdjustmentBrightness) _environment.AdjustmentBrightness = air.AdjustmentBrightness;
        if (_environment.AdjustmentContrast != air.AdjustmentContrast) _environment.AdjustmentContrast = air.AdjustmentContrast;
        if (_environment.AdjustmentSaturation != air.AdjustmentSaturation) _environment.AdjustmentSaturation = air.AdjustmentSaturation;
        if (_environment.AdjustmentColorCorrection != air.AdjustmentColorCorrection) _environment.AdjustmentColorCorrection = air.AdjustmentColorCorrection;

        var shade = air.AmbientLightColor;
        float most = Mathf.Max(shade.R, Mathf.Max(shade.G, shade.B));
        var tint = most > 0.001f ? new Color(shade.R / most, shade.G / most, shade.B / most) : LabFill;
        var colour = LabFill.Lerp(tint, 0.75f);
        if (_fill.LightColor != colour) _fill.LightColor = colour;
        float sunShare = arena.Sun is { } key ? Mathf.Clamp(key.LightEnergy / LabSun, 0.35f, 1f) : 1f;
        _fill.LightEnergy = look.Fill * sunShare;
    }

    /// <summary>A bright warm-white horizon, a softer top and a dark ground: what a rifle's metal shows its tint best in.</summary>
    private static ProceduralSkyMaterial GunSky() => new()
    {
        SkyTopColor = new Color(0.52f, 0.53f, 0.55f),
        SkyHorizonColor = new Color(0.86f, 0.84f, 0.80f),
        SkyCurve = 0.12f,
        GroundHorizonColor = new Color(0.60f, 0.58f, 0.54f),
        GroundBottomColor = new Color(0.20f, 0.19f, 0.18f),
        GroundCurve = 0.04f,
    };

    private void EnsureSkin(ViewConfig view)
    {
        if (view.Model == _skinRequested && view.Hands == _handsRequested && _skin is not null) return;
        _skinRequested = view.Model;
        _handsRequested = view.Hands;
        _skin?.Root.QueueFree();
        _skin = GunSkin.Make(view.Model, view.Hands);
        _rig.AddChild(_skin.Root);
        _clip = null;
        _reloadWeight = 0;
        _look = null; // the new skin takes the look
        Log.Line("Gun", _skin.Arms is null ? $"Skin: {_skin.Name}." : $"Skin: {_skin.Name}, held by {view.Hands} (reload clips: " +
            $"{_skin.Arms.Tactical.Name}, {_skin.Arms.Empty.Name}).");
    }

    /// <summary>For the scripted shots: where the magazine is on the screen now (pixels of the main view; null when it is behind the eye).</summary>
    public Vector2? MagOnScreen()
    {
        var local = _camera.GlobalTransform.AffineInverse() * _skin.Mag.GlobalPosition;
        if (local.Z > -0.01f) return null;
        var size = (Vector2)_viewport.Size;
        float focal = size.Y / 2 / Mathf.Tan(Mathf.DegToRad(_camera.Fov) / 2);
        var screen = (size / 2 + new Vector2(local.X, -local.Y) / -local.Z * focal) / size;
        return screen * Main.I.Player.Eye.GetViewport().GetVisibleRect().Size;
    }

    /// <summary>Where the muzzle appears in the world camera's view, at the same depth: tracers and the muzzle light start there.</summary>
    public Vector3 MuzzleInWorld()
    {
        var eye = Main.I.Player.Eye;
        _camera.GlobalTransform = eye.GlobalTransform; // this frame's view (the shot is processed before this node's own frame)
        // Projected by hand from this frame's view (the camera's own projection runs a frame behind).
        var local = _camera.GlobalTransform.AffineInverse() * _skin.Muzzle.GlobalPosition;
        if (local.Z > -0.01f) return eye.AimOrigin + eye.AimForward * 0.6f;
        float depth = -local.Z;
        var size = (Vector2)_viewport.Size;
        float focal = size.Y / 2 / Mathf.Tan(Mathf.DegToRad(_camera.Fov) / 2);
        var screen = (size / 2 + new Vector2(local.X, -local.Y) / depth * focal) / size;
        var main = eye.GetViewport().GetVisibleRect().Size;
        return eye.ProjectPosition(screen * main, depth);
    }

    // --- events from the gun -------------------------------------------------------------------------------------

    public void Fired(GunEvent e)
    {
        var v = Main.I.Arsenal.Weapon.View;
        float k = Mathf.Lerp(1f, v.AimedKick, Main.I.Arsenal.Aiming.Progress);
        if (Main.I.On(FeelLayer.GunKick))
        {
            // +z is back toward the eye; +x pitch lifts the muzzle.
            _kickPos.Kick(new NVec(_rng.Signed() * v.KickSideMeters, v.KickBackMeters * 0.15f, v.KickBackMeters) * k, NVec.Zero);
            _kickRot.Kick(new NVec(v.KickUpDegrees, _rng.Signed() * v.KickUpDegrees * 0.25f, _rng.Signed() * v.KickRollDegrees) * k, NVec.Zero);
        }
        _boltBack = 1;
        _boltLocked = e.Rounds == 0;
        if (Main.I.On(FeelLayer.MuzzleFlash))
        {
            // Each shot its own burst; the first after a pause pops (the can's own air burns too).
            _flashAge = 0;
            _flashSeed = _rng.Range(0f, 100f);
            _flashPop = Main.Clock - _lastShot > 1.0 ? 1f : 0f;
            float s = v.MuzzleFlashScale * _rng.Range(0.85f, 1.15f);
            _skin.Flash.Node.Scale = new Vector3(s, s, s * _rng.Range(0.85f, 1.3f));
            _skin.Flash.Node.Rotation = new Vector3(0, 0, _rng.Range(0, Mathf.Tau));
        }
        _lastShot = Main.Clock;
        if (v.EjectShells && Main.I.On(FeelLayer.Shells)) Eject();
    }

    /// <summary>
    /// The new magazine seated: the palm's drive makes the whole gun jump. It goes up and tips its muzzle up (the push
    /// lands ahead of the grip, which the other hand holds) and rolls back toward upright from the reload's cant; then it
    /// swings back past where it was and settles (view.reload seat*: seatSeconds to come back through rest, seatBounce of
    /// the jump past it). The head bobs down with it (view.reload.headDip*).
    /// </summary>
    public void MagSeated()
    {
        var r = Main.I.Arsenal.Weapon.View.Reload;
        Knock(r, 1);
        Main.I.Player.Eye.SeatDip(r);
    }

    /// <summary>The magazine knocks the gun this share of the seat's jump (the seat itself 1; its top catching in the well, view.reload.catchShare).</summary>
    private void Knock(ReloadViewConfig r, float share)
    {
        if (!Main.I.On(FeelLayer.ReloadBeats) || share <= 0) return;
        var (stiffness, damping) = SpringShape.Swing(r.SeatSeconds, r.SeatBounce);
        float speed = SpringShape.KickFor(share, stiffness, damping);
        _seatPos.Kick(NVec.Zero, new NVec(0, r.SeatMeters, 0) * speed);
        _seatRot.Kick(NVec.Zero, new NVec(r.SeatDegrees, 0, r.SeatRollDegrees) * speed);
        Main.I.Player.Eye.Nudge(new NVec(-r.PunchDegrees * share, 0, 0));
    }

    /// <summary>The bolt slammed home: the gun jolts forward and its muzzle dips.</summary>
    public void BoltClosed()
    {
        _boltLocked = false;
        var r = Main.I.Arsenal.Weapon.View.Reload;
        Jolt(new NVec(0, -r.BoltMeters * 0.3f, -r.BoltMeters), new NVec(-r.BoltDegrees, 0, 0), r);
    }

    /// <summary>
    /// One of the reload's beats: the gun jumps by these offsets at once and comes back to rest over view.reload.beatSeconds
    /// without swinging past (critically damped), and the view gets a nudge (visual only).
    /// </summary>
    private void Jolt(NVec move, NVec turn, ReloadViewConfig r)
    {
        if (!Main.I.On(FeelLayer.ReloadBeats)) return;
        var (stiffness, damping) = Beat(r.BeatSeconds);
        float speed = SpringShape.KickFor(1, stiffness, damping);
        _beatPos.Kick(NVec.Zero, move * speed);
        _beatRot.Kick(NVec.Zero, turn * speed);
        Main.I.Player.Eye.Nudge(new NVec(-r.PunchDegrees, 0, 0));
    }

    /// <summary>A critically damped spring that is back to rest (within 5%) after this long.</summary>
    private static (float Stiffness, float Damping) Beat(float seconds) => SpringShape.Settle(seconds);

    /// <summary>
    /// The magazine release, on either reload: the old magazine comes free of the well (the left hand is already on its way
    /// to a new one). With the flick (magFlick) the right hand has just snapped the gun round its wrist, and the magazine
    /// flies on with the well's speed and the gun's spin (Throw); without it, gravity is enough. And (droppedMags) one lands
    /// on the floor below, out of sight, where it lies a while.
    /// </summary>
    public void MagDropped()
    {
        _dropAge = 0;
        var w = Main.I.Arsenal.Weapon;
        _throws = Main.I.On(FeelLayer.MagFlick) && _skin.Arms is not null && ReloadClip.Flicks(w.View.Reload);
        _thrownPlaced = false;
        _thrownTravel = 0;
        if (!Main.I.On(FeelLayer.DroppedMags) || _skin.Mag is not MeshInstance3D look) return;
        Main.I.Fx.DropMag(look, w.View.Reload.DropSeconds, w.Sounds.MagDrop);
    }

    /// <summary>
    /// The old magazine thrown by the flick: let go at the release with the well's speed and the gun's spin (the twist about
    /// the wrist and the push down the well: ReloadClip.Throw), it flies free of the gun (in the camera's space, as the
    /// casings do) while the gun stops and comes back, gravity bending it down and the spin tumbling it, until it is out of
    /// sight (the world has it from there: MagDropped). Placed once the gun is posed for the frame, so it leaves from where
    /// the well is drawn.
    /// </summary>
    private void Throw(float dt)
    {
        if (!_inFlight) return;
        var held = _camera.GlobalTransform.AffineInverse() * MagParent.GlobalTransform;
        if (!_thrownPlaced)
        {
            _thrownPlaced = true;
            _thrownAge = 0;
            _thrownStart = held * _skin.MagHomeTransform;
            _thrownAt = _thrownStart.Origin;
            var (wrist, well, down) = FlickFrame();
            var (velocity, spin) = ReloadClip.Throw((well - wrist).ToNum(), down.ToNum(), Main.I.Arsenal.Weapon.View.Reload);
            var gun = _rig.Transform.Basis; // the gun as drawn now, in the camera's space, the flick's twist in it
            _thrownVelocity = gun * velocity.ToGodot();
            _thrownSpin = gun * spin.ToGodot();
            Thrown = _camera.GlobalTransform.Basis * _thrownVelocity;
            ThrownSpin = _thrownSpin.Length();
        }
        else
        {
            _thrownAge += dt;
            _thrownVelocity += _camera.GlobalTransform.Basis.Inverse() * new Vector3(0, -9.8f, 0) * dt;
            _thrownAt += _thrownVelocity * dt;
        }
        _thrownTravel = (_thrownAt - _thrownStart.Origin).Length();
        float turned = _thrownSpin.Length() * _thrownAge;
        var basis = turned > 1e-5f ? new Basis(_thrownSpin.Normalized(), turned) * _thrownStart.Basis : _thrownStart.Basis;
        _skin.Mag.Transform = held.AffineInverse() * new Transform3D(basis, _thrownAt);
    }

    /// <summary>
    /// The flick this far into it (1 at the release), in the gun's own frame (the rig's): twisted about the right wrist
    /// (view.reload.flickDegrees) and pushed down the magazine well (flickMeters).
    /// </summary>
    private Transform3D Flicked(float amount, ReloadViewConfig r)
    {
        var (wrist, _, down) = FlickFrame();
        var turn = ReloadClip.Turn(r).ToGodot() * amount;
        float angle = turn.Length();
        var basis = angle > 1e-6f ? new Basis(turn / angle, angle) : Basis.Identity;
        return new Transform3D(basis, wrist - basis * wrist + down * (r.FlickMeters * amount));
    }

    /// <summary>Where the flick works, in the gun's own frame (the rig's): the right wrist it twists about (as the clip holds it now), the magazine well, and the way out of it.</summary>
    private (Vector3 Wrist, Vector3 Well, Vector3 Down) FlickFrame()
    {
        var skin = _skin.Root.Transform;
        var parent = skin * _skin.MagParentInverse.AffineInverse();
        var well = parent * _skin.MagHomeTransform.Origin;
        var wrist = _skin.Arms is { } arms ? skin * arms.ChargeHand.Origin : well;
        return (wrist, well, (parent.Basis * Vector3.Down).Normalized());
    }

    public void Swapped() => _raise = 0;

    private void Eject()
    {
        var shell = _shells[_nextShell];
        _nextShell = (_nextShell + 1) % _shells.Length;
        shell.Age = 0;
        shell.Node.Visible = true;
        shell.Node.Position = _camera.ToLocal(_skin.Port.GlobalPosition);
        shell.Node.Rotation = new Vector3(0, 0, Mathf.Pi / 2);
        shell.Velocity = new Vector3(_rng.Range(1.4f, 2.1f), _rng.Range(0.9f, 1.5f), _rng.Range(0.1f, 0.4f));
        shell.Spin = new Vector3(_rng.Range(-20f, 20f), _rng.Range(-30f, 30f), _rng.Range(10f, 30f));
    }

    // --- every frame ---------------------------------------------------------------------------------------------

    public override void _Process(double delta)
    {
        float dt = (float)delta;
        EnsureSkin(Main.I.Arsenal.Weapon.View);
        Light(Main.I.Arsenal.Weapon.View.Look);
        _camera.GlobalTransform = Main.I.Player.Eye.GlobalTransform;
        Pose(dt);
        if (Outside is { } outside) SeenFrom(outside);
        else if (_body is not null) _body.Visible = false;
        for (int i = 0; i < _shells.Length; i++)
        {
            var s = _shells[i];
            if (s.Age > 0.5f) continue;
            s.Age += dt;
            s.Velocity += new Vector3(0, -7f, 0) * dt;
            s.Node.Position += s.Velocity * dt;
            s.Node.Rotation += s.Spin * dt;
            if (s.Age > 0.5f) s.Node.Visible = false;
        }
    }

    /// <summary>
    /// The gun layer seen from <paramref name="outside"/> (the body's space: the eye's, without its look down at a reload),
    /// the gun and arms left where the body holds them, with the stand-in body.
    /// </summary>
    private void SeenFrom(Transform3D outside)
    {
        var back = outside.AffineInverse();
        var eye = Main.I.Player.Eye;
        var body = eye.GlobalTransform * new Transform3D(new Basis(Vector3.Right, Mathf.DegToRad(eye.LookDownDegrees)), Vector3.Zero);
        _camera.GlobalTransform = body * outside;
        _camera.Fov = 45;
        _focus.SetShaderParameter(BlurPx, 0f);
        _reticle.Visible = false;
        _rig.Transform = back * _inBody;
        _body ??= StandIn();
        _body.Transform = back;
        _body.Visible = true;
        var arms = Main.I.Arsenal.Weapon.View.Arms;
        Vector3 left = V.Vec(arms.LeftShoulder), right = V.Vec(arms.RightShoulder);
        _leftShoulderMark.Position = left;
        _rightShoulderMark.Position = right;
        // The torso hangs from the shoulders' line, turned as they are (a bladed stance turns it).
        var across = new Vector3(right.X - left.X, 0, right.Z - left.Z).Normalized();
        var basis = new Basis(across, Vector3.Up, across.Cross(Vector3.Up));
        _torso.Transform = new Transform3D(basis, (left + right) / 2 + new Vector3(0, -0.24f, 0) + basis * new Vector3(0, 0, 0.03f));
    }

    /// <summary>A plain stand-in body for <see cref="Outside"/>: the head round the eye, the neck, the torso, and a marker at each shoulder.</summary>
    private Node3D StandIn()
    {
        var body = new Node3D { Name = "StandIn" };
        _camera.AddChild(body);
        var skin = new StandardMaterial3D { AlbedoColor = new Color(0.72f, 0.74f, 0.78f), Roughness = 0.8f };
        var mark = new StandardMaterial3D { AlbedoColor = new Color(1f, 0.45f, 0.1f), ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded };
        MeshInstance3D Part(Node3D parent, Mesh mesh, Material material, Vector3 at)
        {
            var part = new MeshInstance3D { Mesh = mesh, MaterialOverride = material, Position = at, Layers = RenderBit, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off };
            parent.AddChild(part);
            return part;
        }
        // The eyes are at the front of the head.
        Part(body, new SphereMesh { Radius = 0.095f, Height = 0.23f }, skin, new Vector3(0, 0.0f, 0.085f));
        Part(body, new CylinderMesh { TopRadius = 0.055f, BottomRadius = 0.06f, Height = 0.12f }, skin, new Vector3(0, -0.15f, 0.1f));
        _torso = new Node3D { Name = "Torso" };
        body.AddChild(_torso);
        Part(_torso, new BoxMesh { Size = new Vector3(0.34f, 0.5f, 0.2f) }, skin, Vector3.Zero);
        _leftShoulderMark = Part(body, new SphereMesh { Radius = 0.025f, Height = 0.05f }, mark, Vector3.Zero);
        _rightShoulderMark = Part(body, new SphereMesh { Radius = 0.025f, Height = 0.05f }, mark, Vector3.Zero);
        return body;
    }

    private void Pose(float dt)
    {
        var arsenal = Main.I.Arsenal;
        var player = Main.I.Player;
        var gun = arsenal.Gun;
        var w = arsenal.Weapon;
        var v = w.View;

        // Hip to eye along the aim motion's path (an arc, a cant and a dip on the way; square at the eye). Arriving, the
        // gun seats into the shoulder, a touch exaggerated: it sinks back (and a little down), the muzzle nods, it swings
        // a little past rest and settles.
        var aim = arsenal.Aiming;
        float ads = aim.Progress;
        var aimed = new Vector3(0, -_skin.SightHeight, -v.AdsDepth);
        var (aimPos, aimRot) = AimMotion.Pose(V.Vec(v.HipPosition).ToNum(), V.Vec(v.HipRotationDegrees).ToNum(), aimed.ToNum(), ads, v.Aim,
                                              Main.I.On(FeelLayer.AimArc));
        var pos = aimPos.ToGodot();
        var rot = aimRot.ToGodot();
        if (Main.I.On(FeelLayer.AimSeat))
        {
            pos += new Vector3(0, -0.35f, 1f) * (v.Aim.SeatMeters * aim.Sink);
            rot += new Vector3(-1f, 0, 0.4f) * (v.Aim.SeatDegrees * aim.Sink);
        }

        // Breathing: a slow drift, a little more at the hip. Aimed in, the housing drifts round the reticle, which stays
        // on the aim (it is a hologram, below) but for a slight parallax.
        var breathing = Vector3.Zero;
        if (Main.I.On(FeelLayer.GunSway))
        {
            _breath += dt;
            float k = Mathf.Lerp(1.6f, 1f, ads);
            float rise = Mathf.Sin(_breath * 1.35f) * 0.75f + Mathf.Sin(_breath * 2.9f + 1.1f) * 0.25f; // the chest, about 4.5 s a breath
            float drift = Mathf.Sin(_breath * 0.8f + 0.6f) * 0.7f + Mathf.Sin(_breath * 1.9f) * 0.3f;   // the body's slower sway
            breathing = new Vector3(drift * 0.6f, rise, 0) * (v.Aim.BreathMeters * k);
            pos += breathing;
            rot += new Vector3(rise, -drift, 0) * (v.Aim.BreathDegrees * k);
        }

        _sprint = Num.Damp(_sprint, gun.Phase == GunPhase.Lowered ? 1 : 0, 0.07f, dt);
        pos = pos.Lerp(V.Vec(v.SprintPosition), _sprint);
        rot = rot.Lerp(V.Vec(v.SprintRotationDegrees), _sprint);

        // A swap: the gun comes up from below over its raise time.
        _raise = Mathf.Min(1, _raise + dt / Mathf.Max(0.05f, w.Fire.RaiseSeconds));
        float lowered = 1 - Num.EaseOut(_raise);
        pos += new Vector3(0, -0.22f, 0.06f) * lowered;
        rot += new Vector3(-35, 0, 12) * lowered;

        // Reload: the gun comes up and in, canted, so the magazine well is in view while the magazine comes out and the
        // new one goes in. These moves are where the gun is headed: with reloadFollow on it gets there through a spring
        // that overshoots each new pose a little and settles (view.reload.followSeconds, followBounce), so it never stops
        // dead; off, it moves exactly as they say.
        var movePos = Vector3.Zero;
        var moveRot = Vector3.Zero;
        float f = gun.ReloadFraction;
        // The big move up into the frame and back down eases in without passing its pose (overshooting a move that size
        // swung the gun past it and back right as the magazine release was pressed); the smaller moves of the work
        // below follow through and wobble.
        float tilt = gun.Phase == GunPhase.Reloading ? ReloadClip.Lift(f, w.Reload, v.Reload) : 0;
        var (liftStiffness, liftDamping) = SpringShape.Settle(v.Reload.ReturnSeconds);
        _liftPos.Step((V.Vec(v.Reload.TiltMeters) * tilt).ToNum(), liftStiffness, liftDamping, dt);
        _liftRot.Step((V.Vec(v.Reload.TiltDegrees) * tilt).ToNum(), liftStiffness, liftDamping, dt);
        pos += _liftPos.Value.ToGodot();
        rot += _liftRot.Value.ToGodot();
        // An empty reload's charge: while the right hand works the charging handle, the gun turns to show it.
        float charge = 0;
        if (gun.Phase == GunPhase.Reloading && gun.Reload == ReloadKind.Empty && _skin.Arms is { Empty: { ChargeFrom: >= 0 } empty })
        {
            float at = ReloadClip.Time(f, w.Reload, ReloadKind.Empty, empty.Marks, v.Reload.LowerAfter);
            charge = Num.SmoothStep((at - (empty.ChargeFrom - 0.1f)) / 0.1f) * (1 - Num.SmoothStep((at - empty.ChargeTo) / 0.1f));
        }
        movePos += V.Vec(v.Reload.ChargeTiltMeters) * charge;
        moveRot += V.Vec(v.Reload.ChargeTiltDegrees) * charge;
        if (gun.Phase == GunPhase.Reloading && w.Reload.Style == ReloadStyle.Magazine && _skin.Arms is { } held)
        {
            var clip = gun.Reload == ReloadKind.Empty ? held.Empty : held.Tactical;
            float at = ReloadClip.Time(f, w.Reload, gun.Reload, clip.Marks, v.Reload.LowerAfter), seat = clip.Marks.MagIn;
            // Seeing the new magazine in: as the hand brings it up, the gun comes up into view (the reload is otherwise
            // heads-up, the gun low), and sinks back once it is seated and the hand lets go.
            float insert = Num.SmoothStep((at - (seat - 0.24f)) / 0.12f) * (1 - Num.SmoothStep((at - (seat + 0.03f)) / 0.12f));
            movePos += V.Vec(v.Reload.InsertTiltMeters) * insert;
            moveRot += V.Vec(v.Reload.InsertTiltDegrees) * insert;
            // Meeting the magazine: as the new one comes up to the well, the gun comes down a little to meet it, and the
            // palm's push drives it back up as it seats (MagSeated).
            float meet = Num.SmoothStep((at - (seat - 0.12f)) / 0.1f) * (1 - Num.SmoothStep((at - seat) / 0.02f));
            movePos += new Vector3(0, -v.Reload.MeetMeters * meet, 0);
        }
        // The flick (magFlick): into the release the right hand snaps the gun round its wrist and down the magazine well and
        // stops it dead, and the old magazine, let go, flies on (Throw). It goes on after the follow spring, so the stop
        // stays sharp.
        float flick = 0;
        if (gun.Phase == GunPhase.Reloading && w.Reload.Style == ReloadStyle.Magazine && _skin.Arms is not null && Main.I.On(FeelLayer.MagFlick))
        {
            float toRelease = (f - w.Reload.MagOutAt) * gun.ReloadDuration;
            flick = ReloadClip.Flick(toRelease, v.Reload);
            // The head goes with the snap, once a reload (view.reload.flickHead*).
            bool snapping = ReloadClip.Flicks(v.Reload) && toRelease >= -v.Reload.FlickSeconds;
            if (snapping && !_flickHeadDone) Main.I.Player.Eye.FlickDip(v.Reload);
            _flickHeadDone = snapping;
        }
        else _flickHeadDone = false;
        if (Main.I.On(FeelLayer.ReloadFollow))
        {
            // Into the work the gun overshoots each new pose and settles; from the seat on, and once the reload is over,
            // it eases into each one without passing it (the owner: the end should ease, not wiggle).
            bool easing = gun.Phase != GunPhase.Reloading || f >= w.Reload.MagInAt;
            var (followStiffness, followDamping) = easing
                ? SpringShape.Settle(v.Reload.ReturnSeconds)
                : SpringShape.Swing(v.Reload.FollowSeconds, v.Reload.FollowBounce);
            _followPos.Step(movePos.ToNum(), followStiffness, followDamping, dt);
            _followRot.Step(moveRot.ToNum(), followStiffness, followDamping, dt);
        }
        else
        {
            _followPos = new Spring3 { Value = movePos.ToNum() };
            _followRot = new Spring3 { Value = moveRot.ToNum() };
        }
        pos += _followPos.Value.ToGodot();
        rot += _followRot.Value.ToGodot();
        AnimateReload(gun, w, dt);
        // The gun's weight: when the left hand leaves the handguard, the right arm alone holds it up.
        if (Main.I.On(FeelLayer.GunWeight)) _weight.Step(_skin.Arms?.LeftSupport ?? 1, v.Weight, dt);
        else _weight.Reset();
        pos += _weight.Position.ToGodot();
        rot += _weight.Rotation.ToGodot();

        // Walk bob (a figure eight), weaker aimed in.
        if (player.Grounded && player.SpeedFraction > 0.1f) _bobPhase += dt * (6.5f + 3f * Mathf.Min(player.SpeedFraction, 1.6f));
        float bobAmount = Mathf.Min(player.SpeedFraction, 1.5f) * Mathf.Lerp(1f, 0.12f, ads);
        var bob = new Vector3(Mathf.Sin(_bobPhase) * 0.012f, Mathf.Sin(_bobPhase * 2) * 0.008f, 0) * bobAmount;

        // Sway: at the hip the gun lags the mouse a little. Aimed in, the cheek is on the stock and the gun turns with the
        // head, so almost none is left (view.aimedSway): otherwise the sight trails the reticle, which is on the aim.
        var mouse = player.MouseSinceFrame;
        player.MouseSinceFrame = Vector2.Zero;
        var swayTarget = Main.I.On(FeelLayer.GunSway) && dt > 0
            ? new NVec(Mathf.Clamp(mouse.Y * 0.04f, -4, 4), Mathf.Clamp(mouse.X * 0.05f, -5, 5), Mathf.Clamp(mouse.X * 0.03f, -3, 3)) * Mathf.Lerp(1f, v.AimedSway, ads)
            : NVec.Zero;
        _swayRot.Step(swayTarget, 120f, 16f, dt);
        _kickPos.Step(NVec.Zero, v.SpringStiffness, v.SpringDamping, dt);
        _kickRot.Step(NVec.Zero, v.SpringStiffness * 0.8f, v.SpringDamping * 0.9f, dt);
        _landPos.Step(NVec.Zero, 160f, 14f, dt);

        var (beatStiffness, beatDamping) = Beat(v.Reload.BeatSeconds);
        _beatPos.Step(NVec.Zero, beatStiffness, beatDamping, dt);
        _beatRot.Step(NVec.Zero, beatStiffness, beatDamping, dt);
        var (seatStiffness, seatDamping) = SpringShape.Swing(v.Reload.SeatSeconds, v.Reload.SeatBounce);
        _seatPos.Step(NVec.Zero, seatStiffness, seatDamping, dt);
        _seatRot.Step(NVec.Zero, seatStiffness, seatDamping, dt);
        _rig.Position = pos + bob + _kickPos.Value.ToGodot() + _landPos.Value.ToGodot() + _beatPos.Value.ToGodot() + _seatPos.Value.ToGodot();
        _rig.RotationDegrees = rot + _swayRot.Value.ToGodot() + _kickRot.Value.ToGodot() + _beatRot.Value.ToGodot() + _seatRot.Value.ToGodot();
        if (flick > 0) _rig.Transform = _rig.Transform * Flicked(flick, v.Reload);
        // The arms hang from the body's shoulders to wherever the gun now puts the hands. While the view looks down at a
        // reload's work (Eye), the gun stays where the body holds it and the view tilts over it.
        _inBody = _rig.Transform;
        _skin.Arms?.Reach(_inBody * _skin.Root.Transform, v.Arms);
        float look = player.Eye.LookDownDegrees;
        if (look != 0) _rig.Transform = new Transform3D(new Basis(Vector3.Right, Mathf.DegToRad(look)), Vector3.Zero) * _inBody;
        Throw(dt);
        // How far the sight has moved against the eye with the body (the walk, breathing, a landing; not the kick, the
        // seat or a turn): the reticle's parallax follows a share of it.
        _moved = breathing + bob + _landPos.Value.ToGodot();

        // Bolt: snaps back on each shot and runs home, or stays back on an empty magazine.
        _boltBack = _boltLocked ? 1 : Mathf.Max(0, _boltBack - dt / 0.05f);
        _skin.Bolt.Position = _skin.BoltHome + new Vector3(0, 0, 0.035f * _boltBack);

        // Aimed in, the gun's own view narrows (the sight fills more of the screen) and the sight goes out of focus: the
        // eye is on the target.
        _camera.Fov = Mathf.Lerp(v.HipFov, v.AimedSightFov, ads);
        _focus.SetShaderParameter(BlurPx, ads * v.AimedFocusBlur * _viewport.Size.Y / 900f);
        Hologram(player.Eye, gun, ads);

        // The flash: drawn at its age this frame, then aged (so the shot's own frame shows it fresh).
        var flash = _skin.Flash;
        float life = Mathf.Max(0.01f, v.MuzzleFlashSeconds);
        flash.Node.Visible = _flashAge < life;
        if (flash.Node.Visible)
        {
            float age = _flashAge / life;
            Burn(flash.Star, age);
            Burn(flash.Blade, age);
            // The light it throws on the gun and the hands, as big as the flash (view.muzzleFlashScale: a can's is small).
            flash.Light.LightEnergy = Main.I.On(FeelLayer.MuzzleLight) ? 3f * v.MuzzleFlashScale * (1 - age) * (1 - age) * (1 + _flashPop) : 0;
            _flashAge += dt;
        }
    }

    private void Burn(ShaderMaterial look, float age)
    {
        look.SetShaderParameter(FlashAge, age);
        look.SetShaderParameter(FlashSeed, _flashSeed);
        look.SetShaderParameter(FlashPop, _flashPop);
    }

    private static readonly StringName FlashAge = "age", FlashSeed = "seed", FlashPop = "pop", ReticleLevel = "level",
        ReticleColor = "color", BlurPx = "blur_px";
    private ViewConfig? _reticleColorOf;

    /// <summary>
    /// The holographic reticle is seen at infinity: it sits on the true aim whatever the gun does (kick, sway, breathing)
    /// and shows only while the sight's window is in front of the eye, coming in over the end of the raise. It is drawn
    /// over the gun's picture, so it stays sharp while the sight goes out of focus, at its angular size in the gun's own
    /// view (which narrows aimed in, so it grows with the window).
    /// </summary>
    private void Hologram(Eye eye, Gun gun, float aimed)
    {
        _reticle.Visible = false;
        if (!_skin.Holographic || _skin.Sight is not { } sight) return;
        var v = Main.I.Arsenal.Weapon.View;
        var view = _camera.GlobalTransform;
        var aim = (view.Basis.Inverse() * eye.AimForward).Normalized();
        var window = _camera.ToLocal(sight.GlobalPosition);
        float depth = Mathf.Max(0.03f, -window.Z);
        float ring = Mathf.DegToRad(v.ReticleDegrees) / 2;
        float shows = gun.Phase == GunPhase.Reloading || aim.Z > -0.1f ? 0 : AimMotion.ReticleShows(aimed,
            new NVec2(Mathf.Atan2(aim.X, -aim.Z) - Mathf.Atan2(window.X, depth), Mathf.Atan2(aim.Y, -aim.Z) - Mathf.Atan2(window.Y, depth)),
            new NVec2(Mathf.Atan2(_skin.SightWindow.X, depth), Mathf.Atan2(_skin.SightWindow.Y, depth)), ring * GunSkin.ReticleTickReach);
        if (shows <= 0.01f) return;
        // Where the aim falls on the gun's picture, projected by hand from this frame's view: the camera's own projection
        // runs a frame behind, which put the reticle off the aim (and off the middle) through a fast turn.
        var picture = _picture.Size;
        float focal = picture.Y / 2 / Mathf.Tan(Mathf.DegToRad(_camera.Fov) / 2);
        // A slight parallax: as the body moves the sight against the eye, the reticle drifts a share of the way with it.
        var parallax = new Vector2(_moved.X, -_moved.Y) / depth * focal * v.ReticleParallax;
        var at = picture / 2 + new Vector2(aim.X, -aim.Y) / -aim.Z * focal + parallax;
        float side = 2 * focal * Mathf.Tan(ring) / GunSkin.ReticleRingShare;
        _reticle.Size = new Vector2(side, side);
        _reticle.Position = at - _reticle.Size / 2;
        _reticle.Modulate = new Color(1, 1, 1, shows);
        _reticle.Visible = true;
        // How brightly it is lit: the sight's buttons (the player's step).
        if (!ReferenceEquals(v, _reticleColorOf))
        {
            _reticleColorOf = v;
            _reticleLook.SetShaderParameter(ReticleColor, Color.FromHtml(v.ReticleColor));
        }
        _reticleLook.SetShaderParameter(ReticleLevel, ReticleLight.Level(Main.I.ReticleStep, v.ReticleSteps));
    }

    /// <summary>
    /// The gun's picture out of focus by <c>blur_px</c> (pixels of its own texture): a disc of taps in a golden-angle
    /// spiral, weighted by alpha, so the gun's edges soften into the view behind instead of darkening.
    /// </summary>
    private const string FocusShader = @"
shader_type canvas_item;
uniform float blur_px = 0.0;

void fragment() {
    if (blur_px < 0.3) {
        COLOR = texture(TEXTURE, UV);
    } else {
        vec4 sum = vec4(0.0);
        for (int i = 0; i < 24; i++) {
            float a = float(i) * 2.39996;
            vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 24.0) * blur_px * TEXTURE_PIXEL_SIZE;
            vec4 c = texture(TEXTURE, UV + o);
            sum += vec4(c.rgb * c.a, c.a);
        }
        sum /= 24.0;
        COLOR = vec4(sum.rgb / max(sum.a, 0.0001), sum.a);
    }
}";

    /// <summary>
    /// The reload's hands and parts. With arms, the clip for this reload (tactical or empty) plays at the time its
    /// stages pin it to (<see cref="ReloadClip"/>), blended back to the hold over 0.12 s when a reload is cut short. The
    /// magazine rides in the left hand while it holds it; on an empty reload the old one falls free from the well and
    /// none shows until the new one is in the hand. The charging handle comes back with the right hand that pulls it
    /// and slams home as the bolt closes. Without arms the magazine drops out and comes back by itself.
    /// </summary>
    private void AnimateReload(Gun gun, WeaponConfig w, float dt)
    {
        var r = w.Reload;
        var arms = _skin.Arms;
        bool reloading = gun.Phase == GunPhase.Reloading && r.Style == ReloadStyle.Magazine;
        _inFlight = false;
        if (arms is null)
        {
            AnimateMagazine(gun, r);
            return;
        }
        if (reloading)
        {
            _clip = gun.Reload == ReloadKind.Empty ? arms.Empty : arms.Tactical;
            _clipTime = ReloadClip.Time(gun.ReloadFraction, r, gun.Reload, _clip.Marks, w.View.Reload.LowerAfter);
            _reloadWeight = 1;
        }
        else
        {
            _reloadWeight = Mathf.Max(0, _reloadWeight - dt / 0.12f);
            _pulled = false;
            _caught = false;
            _driven = false;
            _dropAge = -1;
        }
        if (_clip is not null && _reloadWeight > 0) arms.Pose(_clip, _clipTime, Num.SmoothStep(_reloadWeight));
        else arms.Rest();

        var mag = _skin.Mag;
        if (reloading && MagInPlay(arms, _clip!, _clipTime) is { } inPlay)
        {
            mag.Transform = inPlay;
            mag.Visible = true;
        }
        else if (reloading && _clipTime >= _clip!.Marks.MagOut && _clipTime < _clip.HeldFrom)
        {
            // The old one came free at the release; the new one is not in the hand yet.
            if (_dropAge >= 0) _dropAge += dt;
            if (_throws)
            {
                // Thrown by the flick: it flies free of the gun until it is out of sight (placed once the gun is posed: Throw).
                _inFlight = _dropAge >= 0 && _thrownTravel < 0.45f;
                mag.Visible = _inFlight;
            }
            else
            {
                // Falling free from the well until it is out of sight (the world has it from there: MagDropped).
                float fall = _dropAge >= 0 ? 4.9f * _dropAge * _dropAge : 0;
                mag.Transform = Dropping(mag, fall);
                mag.Visible = _dropAge >= 0 && fall < 0.45f;
            }
        }
        else
        {
            mag.Transform = _skin.MagHomeTransform;
            mag.Visible = true;
        }

        if (_skin.Handle is { } handle)
        {
            float pull = 0;
            if (reloading && _clip!.Charges(_clipTime))
            {
                var carried = _skin.HandleParentInverse * arms.ChargeHand * _skin.HandleInHand;
                pull = Mathf.Clamp(carried.Origin.Z - _skin.HandleHome.Z, 0, arms.ChargeMeters);
            }
            handle.Position = _skin.HandleHome + new Vector3(0, 0, pull);
        }

        if (reloading && _clip!.Pull >= 0 && !_pulled && _clipTime >= _clip.Pull)
        {
            // The charging handle yanked back: the hand drags the gun back toward the eye.
            _pulled = true;
            if (Main.I.On(FeelLayer.MechSounds)) Main.I.Sfx.Play(w.Sounds.Charge);
            var rv = w.View.Reload;
            Jolt(new NVec(0, 0, rv.ChargeBackMeters), new NVec(rv.ChargeBackDegrees, 0, 0), rv);
        }

        if (reloading && _clip!.Catch >= 0 && !_caught && _clipTime >= _clip.Catch)
        {
            // The new magazine's top catches in the well: a small knock before the beat.
            _caught = true;
            if (Main.I.On(FeelLayer.MechSounds)) Main.I.Sfx.Play(w.Sounds.MagCatch);
            Knock(w.View.Reload, w.View.Reload.CatchShare);
        }
        if (reloading && _clip!.Drive >= 0 && !_driven && _clipTime >= _clip.Drive)
        {
            // The fist starts to drive it home (the seat's own sound plays as it seats).
            _driven = true;
            if (Main.I.On(FeelLayer.MechSounds)) Main.I.Sfx.Play(w.Sounds.MagDrive);
        }
    }

    /// <summary>
    /// The old magazine falling free, <paramref name="fall"/> metres along: it slides out the length of the well, along it
    /// (the well holds it straight), then falls straight down the way the world falls, whatever the gun's cant, tipping
    /// forward a little as it goes. (It used to fall along the gun's own down: with the gun canted for the reload it slid
    /// out sideways, as if pulled.)
    /// </summary>
    private Transform3D Dropping(Node3D mag, float fall)
    {
        const float well = 0.05f;
        var home = _skin.MagHomeTransform;
        var t = home.Translated(new Vector3(0, -Mathf.Min(fall, well), 0));
        float free = fall - well;
        if (free <= 0 || mag.GetParent() is not Node3D parent) return t;
        var down = (parent.GlobalTransform.Basis.Inverse() * Vector3.Down).Normalized();
        var tip = new Basis(home.Basis.X.Normalized(), Mathf.DegToRad(-60f * free));
        return new Transform3D(tip * t.Basis, t.Origin + down * free);
    }

    /// <summary>
    /// Where the new magazine is at this moment of a clip, the arms posed at it (null when it is not in play): in the
    /// left hand's fist, gripped by its body from the pouch to the seat (the hand catches it in the well short of seated,
    /// holds it there a beat and drives it home). An older clip let go at the end of the guide: the magazine then waited
    /// in the well while the hand dropped to its floor plate, and went home only as far as the palm drove it. A clip
    /// without a guide carries it in the hand all the way.
    /// </summary>
    private Transform3D? MagInPlay(ArmsRig arms, ArmsClip clip, float t)
    {
        if (clip.Guides(t)) return _skin.MagParentInverse * arms.MagHand * _skin.MagInGuide;
        if (clip.Waits(t))
        {
            float below = arms.PartialMeters;
            if (clip.Drive >= 0 && t >= clip.Drive)
            {
                // The palm under the floor plate: the magazine goes as far home as it is pushed.
                var pushed = _skin.MagParentInverse * arms.MagHand * _skin.MagInHand;
                below = Mathf.Clamp(_skin.MagHomeTransform.Origin.Y - pushed.Origin.Y, 0, arms.PartialMeters);
            }
            return _skin.MagHomeTransform.Translated(new Vector3(0, -below, 0));
        }
        if (clip.Holds(t)) return _skin.MagParentInverse * arms.MagHand * _skin.MagInHand;
        return null;
    }

    /// <summary>For the proof: how far below home the new magazine is at this moment of the tactical clip (NaN when it is not in play). It poses the arms there.</summary>
    public float MagBelowHome(float t)
    {
        if (_skin.Arms is not { } arms) return float.NaN;
        arms.Pose(arms.Tactical, t, 1);
        return MagInPlay(arms, arms.Tactical, t) is { } at ? _skin.MagHomeTransform.Origin.Y - at.Origin.Y : float.NaN;
    }

    /// <summary>No arms: the magazine drops out of the well and the new one comes up by itself.</summary>
    private void AnimateMagazine(Gun gun, ReloadConfig r)
    {
        var mag = _skin.Mag;
        if (gun.Phase != GunPhase.Reloading || r.Style != ReloadStyle.Magazine)
        {
            mag.Position = _skin.MagHome;
            mag.Visible = true;
            return;
        }
        float f = gun.ReloadFraction, outAt = r.MagOutAt, inAt = r.MagInAt;
        float drop;
        if (f < outAt) drop = 0;
        else if (f < outAt + 0.08f) drop = 0.35f * Num.SmoothStep((f - outAt) / 0.08f);
        else if (f < inAt - 0.14f) drop = 1;
        else if (f < inAt) drop = 0.25f * (1 - Num.EaseOut((f - (inAt - 0.14f)) / 0.14f));
        else drop = 0;
        mag.Visible = drop < 0.9f;
        mag.Position = _skin.MagHome + new Vector3(0, -Mathf.Min(drop, 0.35f), 0);
    }
}
