using System.Collections.Generic;
using Godot;
using FpsStudy.Boot;

namespace FpsStudy.Weapons;

/// <summary>
/// The look of the first person gun and the parts the view animates: the magazine (drops out on a reload), the bolt
/// (runs back on each shot), the muzzle (flash, tracers), the ejection port (cases) and the sight line (aiming in puts
/// it on the eye). Two skins: "radian", the Blender model (tools/rifle_model), and "blocks", the placeholder built here.
/// </summary>
public sealed class GunSkin
{
    public string Name = "";
    public Node3D Root = null!;
    public Node3D Mag = null!;
    public Node3D Bolt = null!;
    public Node3D Muzzle = null!;
    public Node3D Port = null!;
    public MuzzleFlash Flash = null!;
    /// <summary>The middle of the sight's window, on the sight line.</summary>
    public Node3D? Sight;
    /// <summary>A holographic sight: the gun view draws its reticle on the aim (false: the sight has its own dot).</summary>
    public bool Holographic;
    /// <summary>Half the sight window's width and height (metres): the reticle shows while the aim is inside it.</summary>
    public Vector2 SightWindow;
    /// <summary>The sight line's height above the skin's origin, and how far it sits ahead of it.</summary>
    public float SightHeight;
    public float SightAhead;
    public Vector3 MagHome, BoltHome;
    /// <summary>The magazine at home, and the way from the skin's space into its parent's (it rides in the left hand).</summary>
    public Transform3D MagHomeTransform, MagParentInverse;
    /// <summary>The charging handle (null when the model has none), where it rests, and the way into its parent's space.</summary>
    public Node3D? Handle;


    public Vector3 HandleHome;
    public Transform3D HandleParentInverse;
    /// <summary>The player's arms (null without them): they play the reload clips.</summary>
    public ArmsRig? Arms;
    /// <summary>
    /// Where the magazine sits in the left hand, and the charging handle in the right, while they hold them; and where the
    /// magazine sits in the left hand while it guides it in by its body (the clip's guide).
    /// </summary>
    public Transform3D MagInHand, HandleInHand, MagInGuide;
    /// <summary>The model's surfaces as drawn (by the Blender script's material names), each with its grain's own strength: <see cref="Look"/> retunes them.</summary>
    public readonly List<(string Name, StandardMaterial3D Material, float Grain)> Surfaces = new();

    /// <summary>
    /// How the surfaces take the light (weapons.json view.look): the finish on the receivers, the handguard and the optic,
    /// the steel, and the grain on everything. Called again whenever the data is reloaded.
    /// </summary>

    public void Look(Rules.Weapons.GunLookConfig look)
    {
        foreach (var (name, material, grain) in Surfaces)
        {
            switch (name)
            {
                case "Anodize" or "Optic":
                    material.Metallic = look.FinishMetallic;
                    material.Roughness = look.FinishRoughness;
                    break;
                case "BlackAnodize": // the controls: black anodized, a shade glossier where thumbs polish them
                    material.Metallic = look.FinishMetallic;
                    material.Roughness = look.FinishRoughness * 0.9f;
                    break;
                case "Steel":
                    material.Metallic = look.SteelMetallic;
                    material.Roughness = look.SteelRoughness;
                    break;
                case "Stainless":
                    material.Metallic = 1;
                    material.Roughness = look.SteelRoughness * 0.85f;
                    break;
            }
            if (material.NormalEnabled) material.NormalScale = grain * look.Grain;
        }
    }

    /// <summary>The skin a weapon's view.model names (the blocks when a model cannot be loaded), held by view.hands.</summary>
    public static GunSkin Make(string model, string hands)
    {
        if (model == "radian" && Imported("radian", Main.ModelsDir + "/radian_model1.glb") is { } radian)
        {
            AddArms(radian, hands); // posed on this rifle, so only on it
            return radian;
        }
        if (model != "blocks") Log.Line("Gun", $"The '{model}' skin could not be loaded: showing the blocks.");
        return BlockRifle.Build();
    }

    /// <summary>
    /// The player's arms: a model posed on this rifle by tools/hands_model (right hand on the grip, left C-clamping the
    /// handguard), in the rifle's own space, so it rides with the gun, with its reload clips. The magazine rides in the
    /// left hand as it sits when that hand seats it; the charging handle in the right as it sits when that hand takes it.
    /// </summary>
    private static void AddArms(GunSkin skin, string name)
    {
        if (string.IsNullOrEmpty(name)) return;
        string folder = $"{Main.ModelsDir}/third_party/{name}";
        string path = $"{folder}/arms.gltf";
        if (!ResourceLoader.Exists(path))
        {
            Log.Line("Gun", $"No arms at {path}.");
            return;
        }
        var arms = GD.Load<PackedScene>(path).Instantiate<Node3D>();
        arms.Name = "Arms";
        skin.Root.AddChild(arms);
        GunLayer(arms);
        var rig = ArmsRig.Make(arms, skin.Root, $"{folder}/arms.json");
        if (rig is null) return;
        rig.Pose(rig.Tactical, rig.Tactical.Marks.MagIn, 1);
        skin.MagInHand = rig.MagHand.AffineInverse() * RelativeTo(skin.Mag, skin.Root);
        if (rig.Tactical.Catch >= 0)
        {
            // As it catches, the hand holds the magazine by its body, in the well short of seated.
            rig.Pose(rig.Tactical, rig.Tactical.Catch, 1);
            var caught = skin.MagParentInverse.AffineInverse() * skin.MagHomeTransform.Translated(new Vector3(0, -rig.PartialMeters, 0));
            skin.MagInGuide = rig.MagHand.AffineInverse() * caught;
        }
        if (skin.Handle is not null && rig.Empty.ChargeFrom >= 0)
        {
            rig.Pose(rig.Empty, rig.Empty.ChargeFrom, 1);
            skin.HandleInHand = rig.ChargeHand.AffineInverse() * RelativeTo(skin.Handle, skin.Root);
        }
        rig.Pose(rig.Tactical, 0, 0);
        skin.Arms = rig;
    }

    /// <summary>
    /// A model exported by a Blender script: it must have nodes named Mag, Bolt, Muzzle, Port and Sight, and may have
    /// Window (a corner of the sight's window), and ChargingHandle.
    /// </summary>
    private static GunSkin? Imported(string name, string path)
    {
        if (!ResourceLoader.Exists(path)) return null;
        var root = GD.Load<PackedScene>(path).Instantiate<Node3D>();
        Node3D? Find(string part) => root.FindChild(part, true, false) as Node3D;
        var (mag, bolt, muzzle, port, sight) = (Find("Mag"), Find("Bolt"), Find("Muzzle"), Find("Port"), Find("Sight"));
        if (mag is null || bolt is null || muzzle is null || port is null || sight is null)
        {
            Log.Line("Gun", $"{path} lacks one of Mag, Bolt, Muzzle, Port, Sight.");
            root.Free();
            return null;
        }
        GunLayer(root);
        var surfaces = new List<(string, StandardMaterial3D, float)>();
        Surface(root, surfaces);
        var sightAt = RelativeTo(sight, root).Origin;
        var corner = Find("Window") is { } window ? RelativeTo(window, root).Origin - sightAt : new Vector3(0.015f, 0.011f, 0);
        var skin = new GunSkin
        {
            Name = name, Root = root, Mag = mag, Bolt = bolt, Muzzle = muzzle, Port = port,
            SightHeight = sightAt.Y, SightAhead = -sightAt.Z, MagHome = mag.Position, BoltHome = bolt.Position,
            Flash = AddFlash(muzzle),
            Sight = sight,
            Holographic = true,
            SightWindow = new Vector2(Mathf.Abs(corner.X), Mathf.Abs(corner.Y)),
            MagHomeTransform = mag.Transform,
            MagParentInverse = ParentInverse(mag, root),
            Handle = Find("ChargingHandle"),
        };
        skin.Surfaces.AddRange(surfaces);
        if (skin.Handle is { } handle)
        {
            skin.HandleHome = handle.Position;
            skin.HandleParentInverse = ParentInverse(handle, root);
        }
        return skin;
    }

    /// <summary>From the root's space into the node's parent's.</summary>
    private static Transform3D ParentInverse(Node3D node, Node3D root) =>
        node.GetParent() is Node3D parent && parent != root ? RelativeTo(parent, root).AffineInverse() : Transform3D.Identity;

    /// <summary>
    /// Every mesh draws only in the gun layer. It casts its shadow on itself (the gun's own sun, which lights nothing
    /// else: <see cref="GunView"/>), never on the Range, whose sun leaves the gun layer out.
    /// </summary>
    public static void GunLayer(Node node)
    {
        if (node is GeometryInstance3D mesh)
        {
            mesh.Layers = GunView.RenderBit;
            mesh.CastShadow = GeometryInstance3D.ShadowCastingSetting.On;
        }
        foreach (var child in node.GetChildren()) GunLayer(child);
    }

    /// <summary>
    /// The model's surfaces. Colour comes from its vertex colours (each part's shade and its worn edges, painted by the
    /// Blender script); the grain no mesh can carry is a noise normal map laid on in 3D (triplanar in the gun's own space:
    /// no UVs, no seams, and it moves with the gun): a satin grain on the anodize, the optic and the steel, a sprayed tooth
    /// on the Cerakote and the rubber, stippling on the polymer, coarser on the grip's and the magazine's textured fields.
    /// How each takes the light comes from the data (<see cref="Look"/>).
    /// </summary>
    private static void Surface(Node node, List<(string, StandardMaterial3D, float)> surfaces)
    {
        if (node is MeshInstance3D instance && instance.Mesh is ArrayMesh mesh)
        {
            for (int i = 0; i < mesh.GetSurfaceCount(); i++)
            {
                if (mesh.SurfaceGetMaterial(i) is not StandardMaterial3D source) continue;
                if (source.ResourceName == "Glass")
                {
                    instance.SetSurfaceOverrideMaterial(i, _glass ??= new ShaderMaterial { Shader = new Shader { Code = GlassShader } });
                    continue;
                }
                var material = (StandardMaterial3D)source.Duplicate();
                // Colour from the vertex colours (linear, as glTF stores them), but for the markings: their grey is their own
                // (cut into a part, they carry its paint, which would turn them back to black).
                material.VertexColorUseAsAlbedo = mesh.SurfaceGetFormat(i).HasFlag(Mesh.ArrayFormat.FormatColor) && source.ResourceName != "Engraving";
                float strength = 0;
                if (Grain(source.ResourceName) is var (texture, grain, tileMeters))
                {
                    material.NormalEnabled = true;
                    material.NormalTexture = texture;
                    material.NormalScale = strength = grain;
                    material.Uv1Triplanar = true;
                    material.Uv1Scale = Vector3.One / tileMeters;
                }
                // Black polymer and rubber get a softer sheen, or the Range's blue sky turns them navy.
                if (source.ResourceName is "BlackPolymer" or "Rubber" or "Stipple") material.MetallicSpecular = 0.3f;
                // Anodize: its satin sheen varies a little across the part (bead-blasting is never even).
                if (source.ResourceName is "Anodize" or "BlackAnodize" or "Optic")
                {
                    material.RoughnessTexture = _gloss ??= Gloss();
                    material.RoughnessTextureChannel = BaseMaterial3D.TextureChannel.Red;
                }
                instance.SetSurfaceOverrideMaterial(i, material);
                surfaces.Add((source.ResourceName, material, strength));
            }
        }
        foreach (var child in node.GetChildren()) Surface(child, surfaces);
    }

    private static NoiseTexture2D? _satin, _tooth, _stipple, _gloss;

    /// <summary>How rough the anodize is from place to place: 0.8 to 1.1 of its own roughness, in soft patches a few centimetres across.</summary>
    private static NoiseTexture2D Gloss()
    {
        var ramp = new Gradient();
        ramp.SetColor(0, new Color(0.8f, 0.8f, 0.8f));
        ramp.SetColor(1, new Color(1.1f, 1.1f, 1.1f));
        return new NoiseTexture2D
        {
            Width = 128, Height = 128, Seamless = true, ColorRamp = ramp,
            Noise = new FastNoiseLite { NoiseType = FastNoiseLite.NoiseTypeEnum.SimplexSmooth, Frequency = 0.03f, Seed = 7, FractalOctaves = 2 },
        };
    }

    /// <summary>The grain for a material the Blender script names: its normal map, how strong, and how many metres one tile covers.</summary>
    private static (NoiseTexture2D Texture, float Strength, float TileMeters)? Grain(string material) => material switch
    {
        "Anodize" or "BlackAnodize" or "Optic" => (_satin ??= Bumps(FastNoiseLite.NoiseTypeEnum.SimplexSmooth, 0.09f, 3, 2.5f), 0.35f, 0.03f),
        "Steel" or "Stainless" => (_satin ??= Bumps(FastNoiseLite.NoiseTypeEnum.SimplexSmooth, 0.09f, 3, 2.5f), 0.2f, 0.03f),
        "Cerakote" or "Rubber" => (_tooth ??= Bumps(FastNoiseLite.NoiseTypeEnum.Simplex, 0.22f, 2, 3f), 0.55f, 0.025f),
        "Polymer" or "BlackPolymer" => (_stipple ??= Bumps(FastNoiseLite.NoiseTypeEnum.Cellular, 0.1f, 1, 5f), 0.9f, 0.03f),
        // The grip's stippled fields and the magazine's dots: the same cells, deeper.
        "Stipple" => (_stipple ??= Bumps(FastNoiseLite.NoiseTypeEnum.Cellular, 0.1f, 1, 5f), 1.8f, 0.03f),
        _ => null,
    };

    private static NoiseTexture2D Bumps(FastNoiseLite.NoiseTypeEnum type, float frequency, int octaves, float bump) => new()
    {
        Width = 256, Height = 256, Seamless = true, AsNormalMap = true, BumpStrength = bump,
        Noise = new FastNoiseLite
        {
            NoiseType = type, Frequency = frequency, Seed = 41,
            FractalType = octaves > 1 ? FastNoiseLite.FractalTypeEnum.Fbm : FastNoiseLite.FractalTypeEnum.None, FractalOctaves = octaves,
            CellularReturnType = FastNoiseLite.CellularReturnTypeEnum.Distance,
        },
    };

    internal static Transform3D RelativeTo(Node3D node, Node3D root)
    {
        var t = node.Transform;
        for (var parent = node.GetParent() as Node3D; parent is not null && parent != root; parent = parent.GetParent() as Node3D) t = parent.Transform * t;
        return t;
    }

    /// <summary>
    /// The muzzle flash (<see cref="FlashShader"/>): a star of burning gas seen along the bore and two crossed blades of
    /// it along the shot (alpha-blended: the gun layer is transparent), and the light it throws on the gun for a moment.
    /// The gun view animates it.
    /// </summary>
    public static MuzzleFlash AddFlash(Node3D muzzle)
    {
        var node = new Node3D { Name = "Flash", Visible = false };
        muzzle.AddChild(node);
        var shader = new Shader { Code = FlashShader };
        var star = new ShaderMaterial { Shader = shader };
        star.SetShaderParameter("kind", 0);
        var blade = new ShaderMaterial { Shader = shader };
        blade.SetShaderParameter("kind", 1);
        Quad(node, new Vector2(0.13f, 0.13f), star, new Vector3(0, 0, -0.02f), Vector3.Zero);
        Quad(node, new Vector2(0.09f, 0.2f), blade, new Vector3(0, 0, -0.09f), new Vector3(90, 0, 0));
        Quad(node, new Vector2(0.09f, 0.2f), blade, new Vector3(0, 0, -0.09f), new Vector3(90, 90, 0));
        var light = new OmniLight3D
        {
            // On the gun's own layer: the gun camera culls lights by their layers (on the default one it never lit the gun).
            Name = "FlashLight", Layers = GunView.RenderBit, LightCullMask = GunView.RenderBit, LightColor = new Color(1f, 0.7f, 0.4f),
            OmniRange = 0.6f, LightEnergy = 0, ShadowEnabled = false, Position = new Vector3(0, 0, -0.04f),
        };
        node.AddChild(light);
        return new MuzzleFlash { Node = node, Star = star, Blade = blade, Light = light };
    }

    private static void Quad(Node3D parent, Vector2 size, Material material, Vector3 position, Vector3 rotationDegrees)
    {
        parent.AddChild(new MeshInstance3D
        {
            Mesh = new QuadMesh { Size = size },
            MaterialOverride = material,
            Position = position,
            RotationDegrees = rotationDegrees,
            Layers = GunView.RenderBit,
            CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
        });
    }

    /// <summary>Share of the reticle quad's half size the ring's radius takes (the ticks reach further out, and a glow beyond them).</summary>
    public const float ReticleRingShare = 0.7f;
    /// <summary>How far out the reticle's ticks reach, in ring radii.</summary>
    public const float ReticleTickReach = 1.25f;

    /// <summary>
    /// The EXPS3's reticle, drawn fresh each frame over the gun's picture (so the sight's focus blur never touches it: it
    /// is a hologram at infinity) and crisp at any size: the 68 MOA ring with four ticks out at 12, 3, 6 and 9 o'clock and
    /// the 1 MOA dot (each at least a pixel and a half wide, or they would vanish), lit like the real one's laser:
    /// grainy with its speckle, faint and thin at the dimmest steps, and at the brightest burning toward white in the
    /// middle of its lines and throwing a red halo. <c>level</c> is the brightness, 0 to 1; the rect's alpha (modulate)
    /// is the window fit.
    /// </summary>
    public const string ReticleShader = @"
shader_type canvas_item;

uniform vec4 color = vec4(1.0, 0.16, 0.08, 1.0);
uniform float level = 0.6;
uniform float ring_share = 0.7;
uniform float tick_reach = 1.25;
uniform float line = 0.028;
uniform float dot_size = 0.02;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
// From q (folded into one quadrant) to the tick along x: the segment from the ring out to the reach.
float tick(vec2 q) { return length(vec2(max(max(1.0 - q.x, q.x - tick_reach), 0.0), q.y)); }

void fragment() {
    float fade = COLOR.a;
    vec2 p = (UV * 2.0 - 1.0) / ring_share;
    vec2 q = abs(p);
    float px = max(fwidth(p.x), 1e-5);
    float half_line = max(line, 0.75 * px);
    float d = min(abs(length(p) - 1.0) - half_line, min(tick(q), tick(q.yx)) - half_line * 0.85);
    d = min(d, length(p) - max(dot_size, 1.2 * px));
    float lit = 1.0 - smoothstep(-0.6 * px, 0.6 * px, d);
    float grain = 0.6 * noise(UV * 150.0) + 0.4 * noise(UV * 380.0);
    float body = mix(0.3, 1.0, smoothstep(0.0, 0.55, level));
    float burn = smoothstep(0.55, 1.0, level);
    float halo = exp(-max(d, 0.0) / (px * mix(1.0, 5.0, burn))) * burn * 0.45 * (1.0 - lit);
    vec3 hot = mix(color.rgb, vec3(1.0, 0.9, 0.86), lit * burn * (0.35 + 0.65 * grain));
    COLOR = vec4(hot * mix(0.8, 1.0, level), clamp(lit * body * (0.65 + 0.35 * grain) + halo, 0.0, 1.0) * fade);
}";

    /// <summary>
    /// The sight's window: coated glass with a faint blue-green tint and a soft streak of reflected sky across it (laid
    /// across the view, so it sits still while the eye is behind the sight). It goes out of focus with the rest of the
    /// sight when aimed in.
    /// </summary>
    private const string GlassShader = @"
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.66, 0.82, 0.8);

void fragment() {
    vec2 s = SCREEN_UV - 0.5;
    float streak = 1.0 - smoothstep(0.0, 0.07, abs(dot(s, normalize(vec2(1.0, -0.55))) + 0.05));
    ALBEDO = mix(tint, vec3(1.0), streak * 0.7);
    ALPHA = 0.035 + 0.07 * streak;
    ROUGHNESS = 0.06;
    METALLIC = 0.0;
    SPECULAR = 0.6;
}";

    private static ShaderMaterial? _glass;

    /// <summary>
    /// The muzzle flash, a different burst every shot (<c>seed</c>): <c>kind</c> 0, the star of burning gas round the
    /// can's mouth, seen along the bore (ragged tongues and a white-hot core); 1, a blade of it along the shot (a jet
    /// thrown from the can, widest a little way out, ragged, cooling toward its tip; UV.y runs from the can to the tip).
    /// Over its few frames (<c>age</c> 0 to 1) it is biggest and white-hot at once, then shrinks and cools through yellow
    /// and orange to a dull red. <c>pop</c>: the first shot after a pause, when the can's own air burns too (bigger,
    /// brighter).
    /// </summary>
    private const string FlashShader = @"
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform int kind = 0;
uniform float age = 0.0;
uniform float seed = 0.0;
uniform float pop = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
    float fade = ALPHA;
    float grow = mix(1.0, 0.75, age) * mix(1.0, 1.6, pop);
    float alpha;
    float core;
    if (kind == 0) {
        vec2 p = (UV * 2.0 - 1.0) / grow;
        float r = length(p);
        float a = atan(p.y, p.x);
        float tongues = 0.5 + 0.5 * noise(vec2(a * 2.4 + seed * 17.0, seed * 3.1));
        tongues *= 0.7 + 0.3 * sin(a * 5.0 + seed * 6.283);
        float edge = mix(0.55, 1.0, tongues) * mix(0.95, 0.55, age);
        float body = 1.0 - smoothstep(edge * 0.45, edge, r);
        core = 1.0 - smoothstep(0.0, 0.3 * (1.0 - 0.5 * age), r);
        alpha = max(body * (0.6 + 0.4 * noise(p * 7.0 + seed * 9.0)), core);
    } else {
        float x = UV.x * 2.0 - 1.0;
        float reach = grow * (0.85 + 0.15 * hash(vec2(seed, 1.7)));
        float along = UV.y / reach;
        float width = (0.3 + 0.5 * sin(clamp(along, 0.0, 1.0) * 2.5)) * (1.0 - smoothstep(0.75, 1.0, along));
        float ragged = noise(vec2(x * 3.0, along * 6.0 - age * 5.0) + seed * 11.0);
        float body = 1.0 - smoothstep(width * (0.55 + 0.45 * ragged) * 0.6, width * (0.55 + 0.45 * ragged), abs(x));
        core = (1.0 - smoothstep(0.0, 0.2, abs(x))) * (1.0 - smoothstep(0.0, 0.4, along));
        alpha = max(body * (0.45 + 0.55 * ragged), core) * (1.0 - smoothstep(0.85, 1.05, along));
    }
    float heat = clamp((1.0 - age) * (0.55 + 0.45 * core) + 0.25 * pop, 0.0, 1.0);
    vec3 cool = mix(vec3(0.7, 0.12, 0.04), vec3(1.0, 0.45, 0.1), smoothstep(0.0, 0.45, heat));
    vec3 hot = mix(vec3(1.0, 0.75, 0.3), vec3(1.0, 0.95, 0.85), smoothstep(0.75, 1.0, heat));
    ALBEDO = mix(cool, hot, smoothstep(0.4, 0.8, heat)) * (1.4 + 1.2 * core * (1.0 - age)) * mix(1.0, 1.3, pop);
    ALPHA = clamp(alpha * (1.0 - age * age), 0.0, 1.0) * fade;
}";
}

/// <summary>The muzzle flash's parts (<see cref="GunSkin.AddFlash"/>): the gun view animates them shot by shot.</summary>
public sealed class MuzzleFlash
{
    public Node3D Node = null!;
    public ShaderMaterial Star = null!, Blade = null!;
    public OmniLight3D Light = null!;
}

/// <summary>The placeholder rifle, built from boxes and cylinders: receiver, barrel, handguard, a reflex sight with a red dot.</summary>
public static class BlockRifle
{
    public static GunSkin Build()
    {
        var root = new Node3D { Name = "BlockRifle" };
        var metal = new StandardMaterial3D { AlbedoColor = new Color(0.34f, 0.35f, 0.38f), Metallic = 0.3f, Roughness = 0.45f };
        var polymer = new StandardMaterial3D { AlbedoColor = new Color(0.2f, 0.205f, 0.215f), Roughness = 0.75f };
        var accent = new StandardMaterial3D { AlbedoColor = new Color(0.95f, 0.45f, 0.12f), Roughness = 0.6f };
        var dot = new StandardMaterial3D { AlbedoColor = new Color(3f, 0.2f, 0.15f), ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded };
        const float sight = 0.08f;

        Box(root, new Vector3(0.055f, 0.075f, 0.30f), metal, new Vector3(0, 0, -0.05f));
        Box(root, new Vector3(0.03f, 0.012f, 0.22f), metal, new Vector3(0, 0.044f, -0.05f));
        Box(root, new Vector3(0.036f, 0.012f, 0.05f), polymer, new Vector3(0, 0.056f, 0));
        Box(root, new Vector3(0.004f, 0.036f, 0.008f), polymer, new Vector3(-0.019f, 0.079f, -0.015f));
        Box(root, new Vector3(0.004f, 0.036f, 0.008f), polymer, new Vector3(0.019f, 0.079f, -0.015f));
        Box(root, new Vector3(0.042f, 0.004f, 0.008f), polymer, new Vector3(0, 0.099f, -0.015f));
        Part(root, new SphereMesh { Radius = 0.0012f, Height = 0.0024f, RadialSegments = 8, Rings = 4 }, dot, new Vector3(0, sight, -0.015f));
        Cylinder(root, 0.012f, 0.30f, metal, new Vector3(0, 0.012f, -0.35f));
        Box(root, new Vector3(0.05f, 0.05f, 0.22f), polymer, new Vector3(0, 0.005f, -0.30f));
        Box(root, new Vector3(0.002f, 0.012f, 0.16f), accent, new Vector3(0.026f, 0.0f, -0.30f));
        Cylinder(root, 0.016f, 0.05f, metal, new Vector3(0, 0.012f, -0.515f));
        Box(root, new Vector3(0.035f, 0.09f, 0.04f), polymer, new Vector3(0, -0.07f, 0.06f), new Vector3(-15, 0, 0));
        Box(root, new Vector3(0.04f, 0.06f, 0.18f), polymer, new Vector3(0, -0.01f, 0.19f));

        var mag = new Node3D { Name = "Mag", Position = new Vector3(0, -0.04f, -0.08f) };
        root.AddChild(mag);
        Box(mag, new Vector3(0.035f, 0.13f, 0.06f), metal, new Vector3(0, -0.06f, 0), new Vector3(10, 0, 0));
        Box(mag, new Vector3(0.036f, 0.012f, 0.062f), accent, new Vector3(0, -0.125f, 0.011f), new Vector3(10, 0, 0));
        var bolt = new Node3D { Name = "Bolt", Position = new Vector3(0.033f, 0.02f, -0.02f) };
        root.AddChild(bolt);
        Box(bolt, new Vector3(0.016f, 0.012f, 0.03f), metal, Vector3.Zero);
        var muzzle = new Node3D { Name = "Muzzle", Position = new Vector3(0, 0.012f, -0.545f) };
        root.AddChild(muzzle);
        var port = new Node3D { Name = "Port", Position = new Vector3(0.03f, 0.022f, -0.04f) };
        root.AddChild(port);

        return new GunSkin
        {
            Name = "blocks", Root = root, Mag = mag, Bolt = bolt, Muzzle = muzzle, Port = port,
            SightHeight = sight, SightAhead = 0.015f, MagHome = mag.Position, BoltHome = bolt.Position,
            Flash = GunSkin.AddFlash(muzzle),
        };
    }

    private static void Part(Node3D parent, Mesh mesh, Material material, Vector3 position, Vector3 rotationDegrees = default) =>
        parent.AddChild(new MeshInstance3D
        {
            Mesh = mesh, MaterialOverride = material, Position = position, RotationDegrees = rotationDegrees,
            Layers = GunView.RenderBit, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
        });

    private static void Box(Node3D parent, Vector3 size, Material material, Vector3 position, Vector3 rotationDegrees = default) =>
        Part(parent, new BoxMesh { Size = size }, material, position, rotationDegrees);

    private static void Cylinder(Node3D parent, float radius, float length, Material material, Vector3 position) =>
        Part(parent, new CylinderMesh { TopRadius = radius, BottomRadius = radius, Height = length, RadialSegments = 12 }, material, position, new Vector3(90, 0, 0));
}
