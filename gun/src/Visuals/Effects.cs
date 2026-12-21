using System.Collections.Generic;
using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Util;
using FpsStudy.Rules.Weapons;

namespace FpsStudy.Visuals;

/// <summary>
/// The world's share of each shot: tracers, sparks and dust where bullets land, bullet holes, the muzzle's light on the
/// floor, hit bursts on enemies and the chunks they break into. Everything is pooled; nothing allocates per shot except
/// the death chunks.
/// </summary>
public partial class Effects : Node3D
{
    private sealed class TracerSlot
    {
        public MeshInstance3D Node = null!;
        public Vector3 From, Dir;
        public float Length, Head, Speed, Streak, Width;
        public bool Live;
    }

    private sealed class Mark
    {
        public Decal Node = null!;
        public float Age;
    }

    private sealed class Line
    {
        public MeshInstance3D Node = null!;
        public ImmediateMesh Mesh = null!;
        public float Age = 99;
    }

    /// <summary>Bullet trace: the round's arc and the wake the wind carries.</summary>
    public BulletTraces Traces { get; private set; } = null!;

    private readonly List<TracerSlot> _tracers = new();
    /// <summary>A bullet impact waiting for the visible round to get there.</summary>
    private struct Landing
    {
        public Vector3 At, Normal, Dir;
        public float Left;
        public bool Live;
    }

    private readonly List<CpuParticles3D> _sparks = new();
    private readonly List<Mark> _marks = new();
    private readonly List<Line> _lines = new();
    private readonly Landing[] _landings = new Landing[64];
    private int _nextTracer, _nextSpark, _nextMark, _nextLine;
    private OmniLight3D _light = null!;
    private float _lightLeft;
    private float _lightEnergy;
    private readonly Rng _rng = new(4);
    private Node3D _debris = null!;
    private Impacts _impacts = null!;

    /// <summary>An empty magazine let fall on a reload, lying on the floor for a while.</summary>
    private sealed class DroppedMag
    {
        public RigidBody3D Body = null!;
        public MeshInstance3D Look = null!;
        public CollisionShape3D Shape = null!;
        public float Left;
        public bool Landed;
        public string Sound = "";
    }

    private readonly List<DroppedMag> _mags = new();
    private int _nextMag;
    private static readonly Vector3 Parked = new(0, -100, 0);

    public override void _Ready()
    {
        PhysicsInterpolationMode = PhysicsInterpolationModeEnum.Off; // moved per drawn frame
        // A hot orange streak that reads against both the pale sky and the grey floor (additive washes out on bright days).
        var tracerMaterial = new StandardMaterial3D
        {
            AlbedoColor = new Color(2.6f, 1.5f, 0.45f, 0.9f),
            ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded,
            Transparency = BaseMaterial3D.TransparencyEnum.Alpha,
        };
        for (int i = 0; i < 24; i++)
        {
            var node = new MeshInstance3D { Mesh = new BoxMesh { Size = Vector3.One }, MaterialOverride = tracerMaterial, Visible = false, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off };
            AddChild(node);
            _tracers.Add(new TracerSlot { Node = node });
        }

        var sparkMaterial = new StandardMaterial3D { VertexColorUseAsAlbedo = true, ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded };
        for (int i = 0; i < 16; i++)
        {
            var p = new CpuParticles3D
            {
                Emitting = false, OneShot = true, Amount = 14, Lifetime = 0.3f, Explosiveness = 1f, Randomness = 0.4f,
                Direction = Vector3.Up, Spread = 55f, InitialVelocityMin = 3f, InitialVelocityMax = 9f,
                Gravity = new Vector3(0, -14, 0), ScaleAmountMin = 0.6f, ScaleAmountMax = 1.3f, ParticleFlagAlignY = true,
                Mesh = new BoxMesh { Size = new Vector3(0.012f, 0.08f, 0.012f) }, MaterialOverride = sparkMaterial,
                CastShadow = GeometryInstance3D.ShadowCastingSetting.Off, LocalCoords = false,
            };
            AddChild(p);
            _sparks.Add(p);
        }

        _impacts = new Impacts { Name = "Impacts" };
        AddChild(_impacts);

        var hole = HoleTexture();
        for (int i = 0; i < 64; i++)
        {
            var decal = new Decal { TextureAlbedo = hole, Size = new Vector3(0.09f, 0.06f, 0.09f), Visible = false, UpperFade = 0.1f, LowerFade = 0.1f };
            AddChild(decal);
            _marks.Add(new Mark { Node = decal, Age = 99 });
        }

        var lineMaterial = new StandardMaterial3D { VertexColorUseAsAlbedo = true, ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded, NoDepthTest = true };
        for (int i = 0; i < 24; i++)
        {
            var mesh = new ImmediateMesh();
            var node = new MeshInstance3D { Mesh = mesh, MaterialOverride = lineMaterial, Visible = false, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off };
            AddChild(node);
            _lines.Add(new Line { Node = node, Mesh = mesh });
        }

        _light = new OmniLight3D { LightColor = new Color(1f, 0.78f, 0.45f), OmniRange = 7f, ShadowEnabled = false, Visible = false };
        AddChild(_light);

        Traces = new BulletTraces { Name = "Traces" };
        AddChild(Traces);

        // Chunks are physics bodies: they live outside this node so physics interpolation draws them smoothly.
        _debris = new Node3D { Name = "Debris" };
        GetParent().CallDeferred(Node.MethodName.AddChild, _debris);

        // Dropped magazines: six bodies, parked out of the way and frozen until one is let fall.
        for (int i = 0; i < 6; i++)
        {
            var m = new DroppedMag
            {
                Body = new RigidBody3D
                {
                    Name = $"Mag{i}", Mass = 0.13f, CollisionLayer = Layers.Debris, CollisionMask = Layers.World | Layers.Debris,
                    ContactMonitor = true, MaxContactsReported = 2, LinearDamp = 0.2f, AngularDamp = 0.6f, Freeze = true,
                    Visible = false, Position = Parked, PhysicsMaterialOverride = new PhysicsMaterial { Bounce = 0.25f, Friction = 0.8f },
                },
                Shape = new CollisionShape3D { Shape = new BoxShape3D() },
                Look = new MeshInstance3D(),
            };
            m.Body.AddChild(m.Shape);
            m.Body.AddChild(m.Look);
            m.Body.BodyEntered += _ => MagLanded(m);
            _debris.AddChild(m.Body);
            _mags.Add(m);
        }
    }

    /// <summary>
    /// An empty magazine let fall on a reload: it drops from just below the view (out of sight) to the floor, plays its
    /// landing <paramref name="sound"/> (none when it is "") and lies there for <paramref name="seconds"/>. Six at
    /// most; the oldest goes first.
    /// </summary>
    public void DropMag(MeshInstance3D look, float seconds, string sound)
    {
        if (seconds <= 0 || look.Mesh is null) return;
        var m = _mags[_nextMag];
        _nextMag = (_nextMag + 1) % _mags.Count;
        m.Look.Mesh = look.Mesh;
        m.Look.MaterialOverride = look.MaterialOverride;
        for (int s = 0; s < look.GetSurfaceOverrideMaterialCount(); s++) m.Look.SetSurfaceOverrideMaterial(s, look.GetSurfaceOverrideMaterial(s));
        var box = look.Mesh.GetAabb();
        ((BoxShape3D)m.Shape.Shape).Size = box.Size;
        m.Shape.Position = box.GetCenter();
        var player = Main.I.Player;
        var eye = player.Eye;
        var flat = new Vector3(eye.AimForward.X, 0, eye.AimForward.Z);
        flat = flat.LengthSquared() > 1e-4f ? flat.Normalized() : Vector3.Forward;
        m.Body.Freeze = false;
        m.Body.Visible = true;
        m.Body.GlobalTransform = new Transform3D(Basis.LookingAt(flat) * new Basis(Vector3.Forward, _rng.Range(-0.4f, 0.4f)),
                                                 eye.GlobalPosition + flat * 0.22f + Vector3.Down * 0.8f);
        m.Body.LinearVelocity = player.Velocity + Vector3.Down * 1.2f + flat * 0.25f;
        m.Body.AngularVelocity = new Vector3(_rng.Signed(), _rng.Signed(), _rng.Signed()) * 4f;
        m.Body.ResetPhysicsInterpolation();
        m.Left = seconds;
        m.Landed = false;
        m.Sound = sound;
    }

    private void MagLanded(DroppedMag m)
    {
        if (m.Landed || m.Left <= 0) return;
        m.Landed = true;
        float speed = m.Body.LinearVelocity.Length();
        Main.I.Sfx.PlayAt(m.Sound, m.Body.GlobalPosition, Mathf.LinearToDb(Mathf.Clamp(speed / 3f, 0.4f, 1f)));
    }

    public void Tracer(Vector3 from, Vector3 to, ViewConfig view)
    {
        var t = _tracers[_nextTracer];
        _nextTracer = (_nextTracer + 1) % _tracers.Count;
        var path = to - from;
        t.Length = path.Length();
        if (t.Length < 1f) return;
        t.From = from;
        t.Dir = path / t.Length;
        t.Head = 0;
        t.Speed = view.TracerSpeed;
        t.Streak = view.TracerLength;
        t.Width = view.TracerWidth;
        t.Live = true;
        t.Node.Visible = false;
    }

    public void MuzzleLight(Vector3 at, float energy)
    {
        _light.GlobalPosition = at;
        _lightEnergy = energy;
        _lightLeft = 0.05f;
        _light.LightEnergy = energy;
        _light.Visible = true;
    }

    /// <summary>
    /// A bullet hitting the Range: what it throws up (<see cref="Impacts"/>) and the mark it leaves, once the visible round
    /// gets there, <paramref name="delay"/> seconds from now. <paramref name="small"/>: an enemy's bolt, a few sparks.
    /// </summary>
    public void Impact(Vector3 at, Vector3 normal, Vector3 dir, bool small = false, float delay = 0)
    {
        if (!Main.I.On(FeelLayer.Impacts)) return;
        if (small)
        {
            var spark = _sparks[_nextSpark];
            _nextSpark = (_nextSpark + 1) % _sparks.Count;
            spark.GlobalTransform = new Transform3D(V.UpBasis(normal), at + normal * 0.02f);
            spark.Color = new Color(1.6f, 1.2f, 0.6f);
            spark.Amount = 6;
            spark.Restart();
            spark.Emitting = true;
            return;
        }
        if (delay > 0.001f)
        {
            for (int i = 0; i < _landings.Length; i++)
            {
                if (_landings[i].Live) continue;
                _landings[i] = new Landing { At = at, Normal = normal, Dir = dir, Left = delay, Live = true };
                return;
            }
        }
        Land(at, normal, dir);
    }

    private void Land(Vector3 at, Vector3 normal, Vector3 dir)
    {
        _impacts.Hit(at, normal, dir);
        if (!Main.I.On(FeelLayer.Decals)) return;
        // The mark lies along the way the bullet was going, a little off each time; a shot along the surface tears a
        // longer one than a shot square into it.
        var n = normal.Normalized();
        var along = dir - n * dir.Dot(n);
        along = along.LengthSquared() > 1e-6f ? along.Normalized() : V.UpBasis(n).Z;
        along = along.Rotated(n, _rng.Signed() * 0.2f);
        float stretch = Mathf.Clamp(0.5f / Mathf.Max(Mathf.Abs(dir.Normalized().Dot(n)), 0.05f), 1f, 2f);
        var mark = _marks[_nextMark];
        _nextMark = (_nextMark + 1) % _marks.Count;
        mark.Age = 0;
        mark.Node.Visible = true;
        mark.Node.Modulate = Colors.White;
        mark.Node.Size = new Vector3(0.09f, 0.06f, 0.09f * stretch);
        mark.Node.GlobalTransform = new Transform3D(new Basis(n.Cross(along), n, along), at);
    }

    /// <summary>A bullet hitting an enemy: a burst in its accent colour (bigger for a head or weak point).</summary>
    public void EnemyHit(Vector3 at, Vector3 normal, Color color, bool critical)
    {
        if (!Main.I.On(FeelLayer.Impacts)) return;
        var spark = _sparks[_nextSpark];
        _nextSpark = (_nextSpark + 1) % _sparks.Count;
        spark.GlobalTransform = new Transform3D(V.UpBasis(normal), at);
        spark.Color = new Color(color.R * 1.6f, color.G * 1.6f, color.B * 1.6f);
        spark.Amount = critical ? 22 : 12;
        spark.Restart();
        spark.Emitting = true;
    }

    /// <summary>Debug view: a line from where a bullet passed to the enemy that felt it.</summary>
    public void DebugLine(Vector3 a, Vector3 b, Color color)
    {
        var line = _lines[_nextLine];
        _nextLine = (_nextLine + 1) % _lines.Count;
        line.Mesh.ClearSurfaces();
        line.Mesh.SurfaceBegin(Mesh.PrimitiveType.Lines);
        line.Mesh.SurfaceSetColor(color);
        line.Mesh.SurfaceAddVertex(a);
        line.Mesh.SurfaceSetColor(color);
        line.Mesh.SurfaceAddVertex(b);
        line.Mesh.SurfaceEnd();
        line.Age = 0;
        line.Node.Visible = true;
    }

    public override void _Process(double delta)
    {
        float dt = (float)delta;
        for (int i = 0; i < _mags.Count; i++)
        {
            var m = _mags[i];
            if (m.Left <= 0) continue;
            m.Left -= dt;
            if (m.Left > 0) continue;
            m.Body.Freeze = true;
            m.Body.Visible = false;
            m.Body.GlobalPosition = Parked;
        }
        for (int i = 0; i < _landings.Length; i++)
        {
            ref var landing = ref _landings[i];
            if (!landing.Live) continue;
            landing.Left -= dt;
            if (landing.Left > 0) continue;
            landing.Live = false;
            Land(landing.At, landing.Normal, landing.Dir);
        }
        foreach (var t in _tracers)
        {
            if (!t.Live) continue;
            t.Head += t.Speed * dt;
            float tail = Mathf.Max(0, t.Head - t.Streak);
            float head = Mathf.Min(t.Head, t.Length);
            if (tail >= t.Length)
            {
                t.Live = false;
                t.Node.Visible = false;
                continue;
            }
            float len = Mathf.Max(0.01f, head - tail);
            var mid = t.From + t.Dir * (tail + len / 2);
            var look = Basis.LookingAt(t.Dir, Mathf.Abs(t.Dir.Y) > 0.98f ? Vector3.Right : Vector3.Up);
            t.Node.GlobalTransform = new Transform3D(new Basis(look.X * t.Width, look.Y * t.Width, look.Z * len), mid);
            t.Node.Visible = true;
        }
        if (_lightLeft > 0)
        {
            _lightLeft -= dt;
            _light.LightEnergy = _lightEnergy * Mathf.Max(0, _lightLeft / 0.05f);
            if (_lightLeft <= 0) _light.Visible = false;
        }
        foreach (var mark in _marks)
        {
            if (mark.Age > 30) continue;
            mark.Age += dt;
            if (mark.Age > 20) mark.Node.Modulate = new Color(1, 1, 1, Mathf.Max(0, 1 - (mark.Age - 20) / 10));
            if (mark.Age > 30) mark.Node.Visible = false;
        }
        foreach (var line in _lines)
        {
            if (line.Age > 1.5f) continue;
            line.Age += dt;
            if (line.Age > 1.5f) line.Node.Visible = false;
        }
    }

    /// <summary>A bullet hole: dark centre, soft ragged edge.</summary>
    private static ImageTexture HoleTexture()
    {
        // In concrete: a dark hole, a ring of freshly broken concrete paler than the floor round it, and a faint splash of
        // its dust, all ragged.
        const int size = 96;
        var image = Image.CreateEmpty(size, size, false, Image.Format.Rgba8);
        var rng = new Rng(9);
        for (int y = 0; y < size; y++)
        for (int x = 0; x < size; x++)
        {
            float dx = (x + 0.5f) / size * 2 - 1, dy = (y + 0.5f) / size * 2 - 1;
            float r = Mathf.Sqrt(dx * dx + dy * dy) + rng.Signed() * 0.05f;
            float angle = Mathf.Atan2(dy, dx);
            float rays = 0.6f + 0.4f * Mathf.Sin(angle * 7 + Mathf.Sin(angle * 3) * 2);
            float hole = Mathf.Clamp((0.2f - r) / 0.06f, 0, 1);
            float crater = Mathf.Clamp((0.36f + 0.12f * rays - r) / 0.1f, 0, 1);
            float splash = Mathf.Clamp((0.95f - r) / 0.45f, 0, 1) * rays * 0.3f;
            float a = Mathf.Max(hole, Mathf.Max(crater * 0.75f, splash));
            float shade = Mathf.Lerp(0.66f, 0.09f, hole);
            image.SetPixel(x, y, new Color(shade, shade, shade * 0.97f, a));
        }
        return ImageTexture.CreateFromImage(image);
    }
}
