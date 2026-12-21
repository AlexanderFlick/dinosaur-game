using System;
using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Util;
using NVec = System.Numerics.Vector3;

namespace FpsStudy.Visuals;

/// <summary>
/// Draws what bullets throw up where they hit (<see cref="ImpactField"/> decides it and moves it). Every puff of dust,
/// chip and spark is one quad facing the camera in a single MultiMesh, sorted back to front each frame and sent in one
/// buffer. Dust is lit by the sun as a ball of billows (a sphere's normal, roughened by its picture's), thins from its
/// edges as it ages and fades softly where it meets the floor, a block or the eye; fast motes smear along their motion,
/// as a camera's shutter would draw them; sparks glow.
/// </summary>
public partial class Impacts : Node3D
{
    private const int Capacity = 1024;
    /// <summary>Per instance: a 3 x 4 transform, a colour and four custom numbers.</summary>
    private const int Floats = 20;
    /// <summary>A puff's picture fills this share of its quad, so the quad is drawn this much bigger than the puff.</summary>
    private const float DustQuad = 1.3f;
    /// <summary>A dot's soft edge needs room too.</summary>
    private const float DotQuad = 2f;

    private readonly ImpactField _field = new(Capacity);
    private readonly Rng _rng = new(31);
    private readonly float[] _buffer = new float[Capacity * Floats];
    private readonly float[] _keys = new float[Capacity];
    private readonly int[] _order = new int[Capacity];
    private MultiMesh _multimesh = null!;
    private Rid _rid;
    private int _drawn;
    private ImpactConfig? _colorsOf;
    private Color _dust, _chip, _spark;

    public override void _Ready()
    {
        _multimesh = new MultiMesh
        {
            TransformFormat = MultiMesh.TransformFormatEnum.Transform3D,
            UseColors = true,
            UseCustomData = true,
            Mesh = new QuadMesh { Size = Vector2.One },
            InstanceCount = Capacity,
            VisibleInstanceCount = 0,
        };
        _rid = _multimesh.GetRid();
        var material = new ShaderMaterial { Shader = new Shader { Code = MoteShader } };
        material.SetShaderParameter("pictures", Pictures());
        AddChild(new MultiMeshInstance3D
        {
            Name = "Motes",
            Multimesh = _multimesh,
            MaterialOverride = material,
            CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
            CustomAabb = new Aabb(new Vector3(-1000, -50, -1000), new Vector3(2000, 300, 2000)),
        });
    }

    /// <summary>A bullet travelling along <paramref name="dir"/> struck the Range at <paramref name="at"/>, on a surface facing <paramref name="normal"/>.</summary>
    public void Hit(Vector3 at, Vector3 normal, Vector3 dir) =>
        _field.Hit(at.ToNum(), normal.ToNum(), dir.ToNum(), Main.I.D.Feel.Impact, _rng);

    /// <summary>A Brute's slam: a ring of dust rolling out along the floor.</summary>
    public void Slam(Vector3 at, float radius) => _field.Slam(at.ToNum(), radius, Main.I.D.Feel.Impact, _rng);

    /// <summary>A ring of <paramref name="puffs"/> rolling out along the floor (a body landing).</summary>
    public void Ring(Vector3 at, float radius, Rules.Feel.PuffConfig puffs) => _field.Ring(at.ToNum(), radius, puffs, _rng);

    public override void _Process(double delta)
    {
        var c = Main.I.D.Feel.Impact;
        var (wx, wz) = Main.I.D.Range.Wind.At(Main.Clock);
        _field.Step((float)delta, new NVec(wx, 0, wz), c);
        var camera = GetViewport().GetCamera3D();
        if (camera is null) return;
        Recolor(c);

        var view = camera.GlobalTransform;
        var eye = view.Origin;
        var right = view.Basis.X.Normalized();
        var up = view.Basis.Y.Normalized();
        var back = view.Basis.Z.Normalized();
        var motes = _field.Motes;
        int count = 0;
        for (int i = 0; i < motes.Length; i++)
        {
            if (!motes[i].Live) continue;
            float depth = -(motes[i].Position.ToGodot() - eye).Dot(back);
            if (depth < 0.05f) continue; // behind the eye
            _keys[count] = -depth;       // the farthest drawn first
            _order[count] = i;
            count++;
        }
        if (count == 0 && _drawn == 0) return;
        Array.Sort(_keys, _order, 0, count);
        for (int k = 0; k < count; k++) Write(k * Floats, motes[_order[k]], c, right, up, back);
        RenderingServer.MultimeshSetBuffer(_rid, _buffer);
        _multimesh.VisibleInstanceCount = count;
        _drawn = count;
    }

    private void Recolor(ImpactConfig c)
    {
        if (ReferenceEquals(c, _colorsOf)) return;
        _colorsOf = c;
        // Instance colours reach the shader as they are: linear, as it lights in.
        _dust = Color.FromHtml(c.DustColor).SrgbToLinear();
        _chip = Color.FromHtml(c.Chips.Color).SrgbToLinear();
        _spark = Color.FromHtml(c.Sparks.Color).SrgbToLinear();
    }

    /// <summary>One mote's quad: facing the camera, turned, smeared along its motion across the view; its colour; its look.</summary>
    private void Write(int o, in Mote m, ImpactConfig c, Vector3 right, Vector3 up, Vector3 back)
    {
        bool dust = m.Kind == MoteKind.Dust;
        float size = ImpactField.SizeAt(m);
        var p = m.Position.ToGodot();
        float spin = dust ? m.Spin + m.SpinRate * m.Age : m.Spin;
        float cos = Mathf.Cos(spin), sin = Mathf.Sin(spin);
        float quad = size * (dust ? DustQuad : DotQuad);
        var x = (right * cos + up * sin) * quad;
        var y = (up * cos - right * sin) * quad;
        // Its motion across the view stretches it that way (its front stays where it is, the smear trails behind).
        var v = m.Velocity.ToGodot();
        var across = v - back * v.Dot(back);
        float speed = across.Length();
        float smear = speed * c.SmearSeconds;
        if (smear > size * 0.02f)
        {
            var along = across / speed;
            float stretch = smear / size;
            x += along * (x.Dot(along) * stretch);
            y += along * (y.Dot(along) * stretch);
            p -= along * (smear * 0.5f);
        }

        var b = _buffer;
        b[o] = x.X; b[o + 1] = y.X; b[o + 2] = back.X; b[o + 3] = p.X;
        b[o + 4] = x.Y; b[o + 5] = y.Y; b[o + 6] = back.Y; b[o + 7] = p.Y;
        b[o + 8] = x.Z; b[o + 9] = y.Z; b[o + 10] = back.Z; b[o + 11] = p.Z;

        var color = m.Kind switch { MoteKind.Dust => _dust, MoteKind.Chip => _chip, _ => _spark };
        float shade = dust ? 0.9f + 0.15f * (m.Seed % 1f) : 1f; // no two puffs quite the same
        b[o + 12] = color.R * shade;
        b[o + 13] = color.G * shade;
        b[o + 14] = color.B * shade;
        b[o + 15] = ImpactField.OpacityAt(m);
        // Custom: which picture, what it is (0 dust, 1 chip, 2 glowing), how thinned (dust) or how bright (sparks),
        // and how softly it meets what is behind it (metres).
        b[o + 16] = dust ? m.Picture : 3;
        b[o + 17] = m.Kind switch { MoteKind.Dust => 0, MoteKind.Chip => 1, _ => 2 };
        b[o + 18] = m.Kind switch { MoteKind.Dust => ImpactField.ThinningAt(m), MoteKind.Chip => 0, _ => c.Sparks.Glow };
        b[o + 19] = dust ? size * 0.5f : Mathf.Max(0.004f, size);
    }

    /// <summary>
    /// The pictures, 2 x 2: three puffs of billows (soft balls heaped together, roughened by noise) and a soft dot for chips
    /// and sparks. Alpha is how dense; RGB is the surface normal of the billows, as if the density were height, for the light.
    /// </summary>
    private static ImageTexture Pictures()
    {
        const int cell = 128, size = cell * 2;
        var density = new float[size * size];
        var rng = new Rng(57);
        Span<float> bx = stackalloc float[14], by = stackalloc float[14], br = stackalloc float[14];
        for (int c = 0; c < 4; c++)
        {
            int ox = c % 2 * cell, oy = c / 2 * cell;
            for (int i = 0; i < bx.Length; i++)
            {
                float a = rng.NextFloat() * Mathf.Tau, d = i == 0 ? 0 : rng.Range(0.12f, 0.5f);
                bx[i] = Mathf.Cos(a) * d;
                by[i] = Mathf.Sin(a) * d;
                br[i] = i == 0 ? 0.36f : rng.Range(0.12f, 0.26f);
            }
            for (int y = 0; y < cell; y++)
            for (int x = 0; x < cell; x++)
            {
                float u = (x + 0.5f) / cell * 2 - 1, v = (y + 0.5f) / cell * 2 - 1;
                float r = Mathf.Sqrt(u * u + v * v);
                float value;
                if (c == 3)
                {
                    value = 1 - Num.SmoothStep((r - 0.2f) / 0.6f); // solid to 0.2, gone by 0.8
                }
                else
                {
                    float heap = 0;
                    for (int i = 0; i < bx.Length; i++)
                    {
                        float dx = u - bx[i], dy = v - by[i];
                        heap += Mathf.Exp(-(dx * dx + dy * dy) / (br[i] * br[i]));
                    }
                    float s = c * 17.3f;
                    float grain = 0.5f * Noise(u * 3 + s, v * 3) + 0.3f * Noise(u * 7 + s, v * 7 + 3.1f) + 0.2f * Noise(u * 15 + s, v * 15 + 7.7f);
                    float edge = 1 - Num.SmoothStep((r - 0.62f) / 0.33f); // nothing past 0.95 of the cell
                    value = Mathf.Clamp((1 - Mathf.Exp(-heap * 1.1f)) * (0.55f + 0.6f * grain) * edge, 0, 1);
                }
                density[(oy + y) * size + ox + x] = value;
            }
        }

        var bytes = new byte[size * size * 4];
        for (int y = 0; y < size; y++)
        for (int x = 0; x < size; x++)
        {
            int cx = x / cell * cell, cy = y / cell * cell;
            float At(int px, int py) => density[Math.Clamp(py, cy, cy + cell - 1) * size + Math.Clamp(px, cx, cx + cell - 1)];
            // Height falls away from each heap, so its normal leans out (the picture's up is the texture's -y).
            var n = new Vector3(-(At(x + 1, y) - At(x - 1, y)) * 6, (At(x, y + 1) - At(x, y - 1)) * 6, 1).Normalized();
            int o = (y * size + x) * 4;
            bytes[o] = (byte)(n.X * 127.5f + 127.5f);
            bytes[o + 1] = (byte)(n.Y * 127.5f + 127.5f);
            bytes[o + 2] = (byte)(n.Z * 127.5f + 127.5f);
            bytes[o + 3] = (byte)(density[y * size + x] * 255);
        }
        var image = Image.CreateFromData(size, size, false, Image.Format.Rgba8, bytes);
        image.GenerateMipmaps();
        return ImageTexture.CreateFromImage(image);
    }

    /// <summary>Smooth value noise, 0 to 1.</summary>
    private static float Noise(float x, float y)
    {
        int ix = Mathf.FloorToInt(x), iy = Mathf.FloorToInt(y);
        float fx = x - ix, fy = y - iy;
        fx = fx * fx * (3 - 2 * fx);
        fy = fy * fy * (3 - 2 * fy);
        return Mathf.Lerp(Mathf.Lerp(Hash(ix, iy), Hash(ix + 1, iy), fx), Mathf.Lerp(Hash(ix, iy + 1), Hash(ix + 1, iy + 1), fx), fy);
    }

    private static float Hash(int x, int y)
    {
        uint h = (uint)(x * 374761393 + y * 668265263);
        h = (h ^ (h >> 13)) * 1274126177u;
        return (h ^ (h >> 16)) / (float)uint.MaxValue;
    }

    /// <summary>
    /// The motes. INSTANCE_CUSTOM: x the picture, y what it is (0 dust, 1 chip, 2 glowing), z how thinned (dust) or how
    /// bright (sparks), w how softly it meets what is behind it. Each quad lies square to the view (built so on the CPU).
    /// </summary>
    private const string MoteShader = @"
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D pictures : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float near_meters = 0.5;

varying vec2 cell_uv;
varying vec4 data;
varying vec3 axis_x;
varying vec3 axis_y;

void vertex() {
    data = INSTANCE_CUSTOM;
    cell_uv = UV;
    UV = (UV + vec2(mod(INSTANCE_CUSTOM.x, 2.0), floor(INSTANCE_CUSTOM.x / 2.0))) * 0.5;
    axis_x = normalize(MODELVIEW_MATRIX[0].xyz);
    axis_y = normalize(MODELVIEW_MATRIX[1].xyz);
}

void fragment() {
    vec4 picture = texture(pictures, UV);
    float kind = data.y;
    // Dust is as thick as its picture, thinning from its edges as it ages (only the densest wisps outlast it); chips
    // and sparks are hard dots.
    float alpha = kind < 0.5
        ? clamp((picture.a - data.z) / max(0.25, 1.0 - data.z), 0.0, 1.0)
        : smoothstep(0.15, 0.6, picture.a);
    // Soft where it meets a surface behind it, and gone right in front of the eye.
    float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
    vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
    behind.xyz /= behind.w;
    alpha *= clamp((VERTEX.z - behind.z) / max(data.w, 0.002), 0.0, 1.0);
    alpha *= smoothstep(near_meters * 0.3, near_meters, -VERTEX.z);
    ALPHA = clamp(alpha * COLOR.a, 0.0, 1.0);
    if (kind > 1.5) {
        ALBEDO = vec3(0.0);
        EMISSION = COLOR.rgb * data.z;
    } else {
        // A loose ball of billows: a flattened sphere's normal, roughened by the picture's, so the sun lights one side
        // without making it look solid.
        vec2 q = (cell_uv * 2.0 - 1.0) * vec2(0.8, -0.8);
        vec3 ball = vec3(q, sqrt(max(0.0, 1.0 - dot(q, q))));
        vec3 n = normalize(ball + vec3((picture.rgb * 2.0 - 1.0).xy * 0.6, 0.0));
        NORMAL = normalize(axis_x * n.x + axis_y * n.y + vec3(0.0, 0.0, n.z));
        ALBEDO = COLOR.rgb;
        if (kind < 0.5) BACKLIGHT = COLOR.rgb * 0.5;
    }
}";
}
