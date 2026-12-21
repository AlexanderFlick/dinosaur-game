using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Weapons;

namespace FpsStudy.Visuals;

/// <summary>
/// Bullet trace: the round as long-range shooters see it through a scope. The hit is already resolved (instantly, at
/// the crosshair); this is only what the eye sees: a glowing round flying a ballistic arc (<see cref="TracePath"/>)
/// into that hit at the tracer's speed, and behind it a wake of disturbed air (a ribbon that bends what is behind it)
/// which widens, swirls, drifts with the gusting wind and fades. Every live wake is rebuilt each frame into one mesh.
/// </summary>
public partial class BulletTraces : Node3D
{
    private sealed class Shot
    {
        public TracePath Path;
        public TraceConfig Config = null!;
        public float Speed, Age, StreakLength, StreakWidth, HeadGlow, Seed;
        public bool Live;
    }

    private const float SegmentMeters = 1.1f;
    private const int MaxSegments = 90;

    private readonly Shot[] _shots = new Shot[32];
    private readonly Rules.Util.Rng _rng = new(8128);
    private int _next;
    private ImmediateMesh _wake = null!, _heads = null!;
    private ShaderMaterial _wakeMaterial = null!, _headMaterial = null!;
    private bool _wakeOpen, _headsOpen;
    private Vector3 _prevLeft, _prevRight;
    private float _prevU, _prevAlpha;
    /// <summary>How wide one screen pixel is at a metre (radians), this frame.</summary>
    private float _pixel = 0.0015f;

    public override void _Ready()
    {
        PhysicsInterpolationMode = PhysicsInterpolationModeEnum.Off;
        for (int i = 0; i < _shots.Length; i++) _shots[i] = new Shot();
        _wakeMaterial = new ShaderMaterial { Shader = new Shader { Code = WakeShader } };
        _headMaterial = new ShaderMaterial { Shader = new Shader { Code = HeadShader } };
        _wake = new ImmediateMesh();
        _heads = new ImmediateMesh();
        AddChild(new MeshInstance3D { Name = "Wakes", Mesh = _wake, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off });
        AddChild(new MeshInstance3D { Name = "Heads", Mesh = _heads, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off });
    }

    /// <summary>A shot left <paramref name="muzzle"/> and (instantly) hit <paramref name="hit"/>: show its flight and wake.</summary>
    public void Fire(Vector3 muzzle, Vector3 hit, ViewConfig view, float headGlow)
    {
        var shot = _shots[_next];
        _next = (_next + 1) % _shots.Length;
        var (wx, wz) = Main.I.D.Range.Wind.At(Main.Clock);
        // Each round its own arc: a little higher or lower, a little to one side (always arcing over into the hit).
        shot.Path = new TracePath(muzzle.ToNum(), hit.ToNum(), view.Trace, new System.Numerics.Vector3(wx, 0, wz), _rng.Signed(), _rng.Signed());
        shot.Config = view.Trace;
        shot.Speed = Mathf.Max(1f, view.TracerSpeed);
        shot.StreakLength = view.TracerLength;
        shot.StreakWidth = view.TracerWidth;
        shot.HeadGlow = headGlow;
        shot.Age = 0;
        shot.Seed = _rng.Range(0f, 100f);
        shot.Live = shot.Path.Length > 1f;
    }

    public override void _Process(double delta)
    {
        float dt = (float)delta;
        var camera = GetViewport().GetCamera3D();
        _wake.ClearSurfaces();
        _heads.ClearSurfaces();
        if (camera is null) return;
        var eye = camera.GlobalPosition;
        _pixel = 2 * Mathf.Tan(Mathf.DegToRad(camera.Fov) / 2) / Mathf.Max(1f, GetViewport().GetVisibleRect().Size.Y);
        var (wx, wz) = Main.I.D.Range.Wind.At(Main.Clock);
        var wind = new Vector3(wx, 0, wz);
        foreach (var shot in _shots)
        {
            if (!shot.Live) continue;
            shot.Age += dt;
            float length = shot.Path.Length, flight = length / shot.Speed;
            if (shot.Age > flight + shot.Config.LifeSeconds)
            {
                shot.Live = false;
                continue;
            }
            _wakeMaterial.SetShaderParameter("distortion", shot.Config.Distortion);
            _wakeMaterial.SetShaderParameter("vapor", shot.Config.Vapor);
            DrawWake(shot, eye, wind);
            if (shot.HeadGlow > 0 && shot.Age < flight) DrawHead(shot, eye);
        }
        if (_wakeOpen) _wake.SurfaceEnd();
        if (_headsOpen) _heads.SurfaceEnd();
        _wakeOpen = _headsOpen = false;
    }

    private void DrawWake(Shot shot, Vector3 eye, Vector3 wind)
    {
        var c = shot.Config;
        float length = shot.Path.Length;
        float head = Mathf.Min(1f, shot.Age * shot.Speed / length);
        float start = Mathf.Min(1f, c.StartMeters / length);
        if (head <= start) return;
        int segments = Mathf.Clamp(Mathf.CeilToInt((head - start) * length / SegmentMeters), 1, MaxSegments);
        for (int i = 0; i <= segments; i++)
        {
            float s = start + (head - start) * i / segments;
            float age = Mathf.Max(0, shot.Age - s * length / shot.Speed); // how long ago the round passed here
            float fade = 1 - age / c.LifeSeconds;
            float alpha = fade <= 0 ? 0 : fade * fade * Mathf.Min(1, age / 0.03f) * Mathf.Min(1, (s - start) * length / 2f);
            float width = c.Width + c.WidthGrowth * age;
            // The air the round disturbed drifts with the wind, and swirls more as it spreads.
            float m = s * length;
            var swirl = new Vector3(Mathf.Sin(m * 0.9f + shot.Seed + age * 3.1f), 0.6f * Mathf.Sin(m * 1.3f + shot.Seed * 1.7f + age * 2.3f),
                                    Mathf.Cos(m * 0.7f + shot.Seed + age * 2.7f)) * (0.01f + 0.10f * age);
            var p = shot.Path.At(s).ToGodot() + wind * (c.WindCarry * age) + swirl;
            var tangent = shot.Path.Tangent(s).ToGodot();
            var side = tangent.Cross((eye - p).Normalized());
            side = side.LengthSquared() > 1e-8f ? side.Normalized() * (width / 2) : Vector3.Up * (width / 2);
            var left = p - side;
            var right = p + side;
            if (i > 0) WakeQuad(_prevLeft, _prevRight, left, right, _prevU, m, _prevAlpha, alpha);
            _prevLeft = left;
            _prevRight = right;
            _prevU = m;
            _prevAlpha = alpha;
        }
    }

    private void WakeQuad(Vector3 l0, Vector3 r0, Vector3 l1, Vector3 r1, float u0, float u1, float a0, float a1)
    {
        if (a0 <= 0.001f && a1 <= 0.001f) return;
        if (!_wakeOpen)
        {
            _wake.SurfaceBegin(Mesh.PrimitiveType.Triangles, _wakeMaterial);
            _wakeOpen = true;
        }
        WakeVertex(l0, u0, 0, a0);
        WakeVertex(r0, u0, 1, a0);
        WakeVertex(r1, u1, 1, a1);
        WakeVertex(l0, u0, 0, a0);
        WakeVertex(r1, u1, 1, a1);
        WakeVertex(l1, u1, 0, a1);
    }

    private void WakeVertex(Vector3 p, float u, float v, float alpha)
    {
        _wake.SurfaceSetColor(new Color(1, 1, 1, alpha));
        _wake.SurfaceSetUV(new Vector2(u, v));
        _wake.SurfaceAddVertex(p);
    }

    /// <summary>
    /// The round itself (<see cref="HeadShader"/>): a burning streak riding the arc, brightest at the round, flickering a
    /// little. Its glow is wider than the round and never less than a few pixels across, so it reads at any distance.
    /// </summary>
    private void DrawHead(Shot shot, Vector3 eye)
    {
        float length = shot.Path.Length;
        float head = Mathf.Min(1f, shot.Age * shot.Speed / length);
        float tail = Mathf.Max(0f, head - shot.StreakLength / length);
        if (head <= tail) return;
        if (!_headsOpen)
        {
            _heads.SurfaceBegin(Mesh.PrimitiveType.Triangles, _headMaterial);
            _headsOpen = true;
        }
        float glow = shot.HeadGlow * (0.85f + 0.15f * Mathf.Sin(shot.Age * 90f + shot.Seed));
        const int pieces = 4;
        Vector3 pl = default, pr = default;
        float pu = 0;
        for (int i = 0; i <= pieces; i++)
        {
            float s = tail + (head - tail) * i / pieces;
            var p = shot.Path.At(s).ToGodot();
            var toEye = eye - p;
            float width = Mathf.Max(shot.StreakWidth * 3f, toEye.Length() * _pixel * 9f);
            var side = shot.Path.Tangent(s).ToGodot().Cross(toEye.Normalized()).Normalized() * (width / 2);
            float u = (float)i / pieces; // 0 the tail, 1 the round
            var (l, r) = (p - side, p + side);
            if (i > 0)
            {
                HeadVertex(pl, pu, 0, glow);
                HeadVertex(pr, pu, 1, glow);
                HeadVertex(r, u, 1, glow);
                HeadVertex(pl, pu, 0, glow);
                HeadVertex(r, u, 1, glow);
                HeadVertex(l, u, 0, glow);
            }
            (pl, pr, pu) = (l, r, u);
        }
    }

    private void HeadVertex(Vector3 p, float u, float v, float alpha)
    {
        _heads.SurfaceSetColor(new Color(1, 1, 1, alpha));
        _heads.SurfaceSetUV(new Vector2(u, v));
        _heads.SurfaceAddVertex(p);
    }

    /// <summary>
    /// A burning round: a yellow-white core in an orange-red glow, brightest at the round (UV.x 1) and fading back along
    /// its trail (UV.x 0), bright enough to bloom. UV.y runs across; vertex alpha is how bright it burns this frame. It
    /// is its own light, so the haze does not dim it.
    /// </summary>
    private const string HeadShader = @"
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

void fragment() {
    float across = UV.y * 2.0 - 1.0;
    float core = exp(-across * across * 16.0);
    float glow = exp(-across * across * 4.0);
    float trail = pow(UV.x, 2.2);
    float tip = smoothstep(0.8, 1.0, UV.x);
    float heat = core * (0.5 + 0.5 * tip);
    vec3 c = mix(vec3(1.0, 0.24, 0.05), vec3(1.0, 0.88, 0.6), heat);
    ALBEDO = c * (2.0 + 3.0 * heat);
    ALPHA = clamp((core * 0.95 + glow * 0.4) * trail * COLOR.a, 0.0, 1.0);
}";

    /// <summary>
    /// The wake: it shows what is behind it, pushed about by moving noise (refraction), with a little vapour. UV.x is
    /// metres along the path, UV.y across the ribbon; vertex alpha is how fresh the disturbed air is.
    /// </summary>
    private const string WakeShader = @"
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float distortion = 0.01;
uniform float vapor = 0.16;
uniform vec3 vapor_color : source_color = vec3(0.93, 0.95, 0.98);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
    float across = abs(UV.y * 2.0 - 1.0);
    float body = 1.0 - smoothstep(0.2, 1.0, across);
    float strength = COLOR.a * body;
    vec2 p = vec2(UV.x * 2.2 - TIME * 1.6, UV.y * 3.0 + TIME * 0.7);
    vec2 n = vec2(noise(p), noise(p + vec2(5.2, 1.3))) - 0.5;
    float near = clamp(6.0 / max(-VERTEX.z, 0.1), 0.6, 1.0);
    vec3 behind = textureLod(screen, SCREEN_UV + n * distortion * strength * near, 0.0).rgb;
    float swirl = noise(p * 1.7 + vec2(3.1, 7.7));
    ALBEDO = mix(behind, vapor_color, clamp(vapor * strength * (0.3 + swirl), 0.0, 1.0));
    ALPHA = clamp(strength * 1.4, 0.0, 1.0);
}";
}
