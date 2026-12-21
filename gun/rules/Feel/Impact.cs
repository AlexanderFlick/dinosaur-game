using System.Numerics;
using FpsStudy.Rules.Data;
using FpsStudy.Rules.Players;
using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Feel;

/// <summary>What one bit of an impact is.</summary>
public enum MoteKind : byte { Dust, Chip, Spark, Flash }

/// <summary>
/// One bit of what a bullet throws up: a puff of pulverised concrete, a chip of it, a spark, or the flash where it struck.
/// Puffs are drawn as soft balls that billow out, thin from their edges and fade; the rest as small dots smeared along
/// their motion.
/// </summary>
public struct Mote
{
    public MoteKind Kind;
    public Vector3 Position, Velocity;
    public float Age, Life;
    /// <summary>Across (metres) when thrown, and, for dust, once it has billowed out.</summary>
    public float Start, End;
    public float Opacity;
    /// <summary>How the drawn picture is turned (radians), and how fast it turns.</summary>
    public float Spin, SpinRate;
    /// <summary>Its own swirl in the air.</summary>
    public float Seed;
    /// <summary>The height it cannot sink below: the surface it came off, or the Range's floor.</summary>
    public float Floor;
    /// <summary>Which puff picture (dust only).</summary>
    public byte Picture;
    /// <summary>A chip lying still on the floor.</summary>
    public bool Resting;

    public readonly bool Live => Age < Life;
}

/// <summary>
/// A bullet hitting the Range, and what it throws up. A jet of dust is thrown out of the hole, leaning from straight out
/// of the surface toward the bullet's mirror path (the ricochet), so a shot along the floor kicks its dust forward and up
/// and a shot square into a wall throws it straight back out; more dust rolls out low along the surface; chips fly
/// ballistic and bounce on the floor; on some hits a few sparks skip off along the ricochet, from a flash where it struck.
/// Dust is so light the air stops it at once: it slows to the wind's speed within a fraction of a second, then drifts
/// with it, swirls and settles. Motes live in a fixed ring (nothing is allocated per hit); a new hit reuses the oldest.
/// </summary>
public sealed class ImpactField
{
    public const float Gravity = 9.8f;
    /// <summary>The share of a chip's speed along the floor it keeps when it bounces (it scrapes).</summary>
    private const float SlideKeep = 0.55f;

    public readonly Mote[] Motes;
    private int _next;

    public ImpactField(int capacity = 1024) => Motes = new Mote[Math.Max(16, capacity)];

    public int CountLive()
    {
        int n = 0;
        foreach (var m in Motes)
            if (m.Live) n++;
        return n;
    }

    public void Clear()
    {
        Array.Clear(Motes);
        _next = 0;
    }

    /// <summary>
    /// A bullet travelling along <paramref name="shot"/> struck a surface facing <paramref name="normal"/> at
    /// <paramref name="at"/>. <paramref name="floorY"/> is the Range's floor, where what falls comes to rest.
    /// </summary>
    public void Hit(Vector3 at, Vector3 normal, Vector3 shot, ImpactConfig c, Rng rng, float floorY = 0)
    {
        var n = Num.SafeNormalize(normal, Vector3.UnitY);
        var d = Num.SafeNormalize(shot, -n);
        var mirror = Mirror(d, n);
        var axis = PlumeAxis(n, d, c.Ricochet);
        // Along the surface, the way the bullet was going (a shot square on has no such way: pick any).
        var along = d - Vector3.Dot(d, n) * n;
        along = along.LengthSquared() > 1e-4f ? Vector3.Normalize(along) : Across(n);
        // Dust settles onto what it came off when that is a floor (a block's top, or the Range); off a wall, the Range.
        float surface = n.Y > 0.7f ? MathF.Max(at.Y, floorY) : floorY;

        var jet = c.Jet;
        for (int i = 0; i < jet.Count; i++)
        {
            // Each puff leans its own share of the way toward the ricochet, then strays inside the cone around that.
            var lean = Num.SafeNormalize(n + mirror * (c.Ricochet * rng.Range(0.4f, 1.3f)), axis);
            float fast = rng.NextFloat();
            ref var m = ref Add();
            Puff(ref m, jet, InCone(lean, jet.SpreadDegrees, rng), fast, rng, at + n * (jet.StartMeters * 0.5f), surface);
        }

        var low = c.Base;
        for (int i = 0; i < low.Count; i++)
        {
            // Rolling out low along the surface: mostly the way the bullet was going, some to the sides, a little back.
            var flat = Turn(along, n, rng.Signed() * 1.9f);
            float rise = rng.NextFloat() * low.SpreadDegrees * Num.DegToRad;
            ref var m = ref Add();
            Puff(ref m, low, flat * MathF.Cos(rise) + n * MathF.Sin(rise), rng.NextFloat(), rng, at + n * (low.StartMeters * 0.4f), surface);
        }

        var spray = c.Spray;
        for (int i = 0; i < spray.Count; i++)
        {
            // The first instant: a fan of fine dust, fast and short-lived, drawn as streaks.
            var lean = Num.SafeNormalize(n + mirror * (c.Ricochet * rng.Range(0.3f, 1.5f)), axis);
            ref var m = ref Add();
            Puff(ref m, spray, InCone(lean, spray.SpreadDegrees, rng), rng.NextFloat(), rng, at + n * spray.StartMeters, surface);
        }

        var chips = c.Chips;
        for (int i = 0; i < chips.Count; i++)
        {
            var lean = Num.SafeNormalize(n + mirror * (c.Ricochet * rng.Range(0.6f, 1.6f)), axis);
            ref var m = ref Add();
            m.Kind = MoteKind.Chip;
            m.Velocity = InCone(lean, chips.SpreadDegrees, rng) * rng.Range(chips.SpeedMetersPerSecond[0], chips.SpeedMetersPerSecond[1]);
            m.Start = m.End = rng.Range(chips.SizeMeters[0], chips.SizeMeters[1]);
            m.Position = at + n * m.Start;
            m.Life = chips.Seconds * rng.Range(0.75f, 1.25f);
            m.Opacity = 1;
            Dress(ref m, rng, surface);
        }

        var sparks = c.Sparks;
        if (sparks.Count > 0 && rng.Chance(sparks.Chance))
        {
            int count = 1 + rng.Below(sparks.Count);
            var skip = Num.SafeNormalize(mirror + n * 0.12f, n);
            for (int i = 0; i < count; i++)
            {
                ref var m = ref Add();
                m.Kind = MoteKind.Spark;
                m.Velocity = InCone(skip, sparks.SpreadDegrees, rng) * rng.Range(sparks.SpeedMetersPerSecond[0], sparks.SpeedMetersPerSecond[1]);
                m.Start = m.End = sparks.WidthMeters;
                m.Position = at + n * 0.01f;
                m.Life = sparks.Seconds * rng.Range(0.5f, 1f);
                m.Opacity = 1;
                Dress(ref m, rng, surface);
            }
            if (sparks.FlashMeters > 0)
            {
                ref var flash = ref Add();
                flash.Kind = MoteKind.Flash;
                flash.Start = flash.End = sparks.FlashMeters;
                flash.Position = at + n * (sparks.FlashMeters * 0.3f);
                flash.Life = 0.035f;
                flash.Opacity = 1;
                Dress(ref flash, rng, surface);
            }
        }
    }

    /// <summary>A Brute's slam: a ring of dust rolling out along the floor from where its fists came down.</summary>
    public void Slam(Vector3 at, float radius, ImpactConfig c, Rng rng) => Ring(at, radius, c.Slam, rng);

    /// <summary>A ring of dust rolling out along the floor from <paramref name="at"/> (a Brute's slam, a body landing).</summary>
    public void Ring(Vector3 at, float radius, PuffConfig s, Rng rng)
    {
        for (int i = 0; i < s.Count; i++)
        {
            float a = (i + rng.Range(-0.35f, 0.35f)) * MathF.Tau / Math.Max(1, s.Count);
            var flat = new Vector3(MathF.Cos(a), 0, MathF.Sin(a));
            float rise = rng.NextFloat() * s.SpreadDegrees * Num.DegToRad;
            ref var m = ref Add();
            Puff(ref m, s, flat * MathF.Cos(rise) + Vector3.UnitY * MathF.Sin(rise), rng.NextFloat(), rng,
                at + flat * (radius * 0.3f) + Vector3.UnitY * (s.StartMeters * 0.4f), at.Y);
        }
    }

    /// <summary>Moves everything on by <paramref name="dt"/> seconds in a wind blowing at <paramref name="wind"/> (m/s).</summary>
    public void Step(float dt, Vector3 wind, ImpactConfig c)
    {
        if (dt <= 0) return;
        float toAir = 1 - MathF.Exp(-c.DustDrag * dt);
        float chipKeep = MathF.Exp(-c.Chips.Drag * dt);
        for (int i = 0; i < Motes.Length; i++)
        {
            ref var m = ref Motes[i];
            if (!m.Live) continue;
            m.Age += dt;
            switch (m.Kind)
            {
                case MoteKind.Dust:
                {
                    // The air it was thrown into: the wind, a slow settle, and a swirl that grows as the cloud spreads.
                    float swirl = c.Turbulence * MathF.Min(1, m.Age * 2);
                    var air = new Vector3(
                        wind.X * c.WindCarry + swirl * MathF.Sin(m.Seed + m.Age * 1.7f),
                        -c.DustSettle + swirl * 0.5f * MathF.Sin(m.Seed * 1.3f + m.Age * 1.1f),
                        wind.Z * c.WindCarry + swirl * MathF.Cos(m.Seed * 0.7f + m.Age * 1.9f));
                    m.Velocity += (air - m.Velocity) * toAir;
                    m.Position += m.Velocity * dt;
                    float lowest = m.Floor + SizeAt(m) * 0.25f;
                    if (m.Position.Y < lowest)
                    {
                        m.Position.Y = lowest;
                        if (m.Velocity.Y < 0) m.Velocity.Y = 0;
                    }
                    break;
                }
                case MoteKind.Chip or MoteKind.Spark when !m.Resting:
                {
                    m.Velocity.Y -= Gravity * dt;
                    m.Velocity *= chipKeep;
                    m.Position += m.Velocity * dt;
                    float lowest = m.Floor + m.Start * 0.5f;
                    if (m.Position.Y < lowest && m.Velocity.Y < 0)
                    {
                        m.Position.Y = lowest;
                        m.Velocity = new Vector3(m.Velocity.X * SlideKeep, -m.Velocity.Y * c.Chips.Bounce, m.Velocity.Z * SlideKeep);
                        if (m.Kind == MoteKind.Chip && m.Velocity.Y < 0.6f)
                        {
                            m.Velocity = Vector3.Zero;
                            m.Resting = true;
                        }
                    }
                    break;
                }
            }
        }
    }

    /// <summary>How far across it is now (metres): dust billows out fast at first, then slowly.</summary>
    public static float SizeAt(in Mote m)
    {
        if (m.Kind != MoteKind.Dust) return m.Start;
        float k = 1 - Num.Clamp01(m.Age / m.Life);
        return m.Start + (m.End - m.Start) * (1 - k * k * k);
    }

    /// <summary>How solid it looks now: dust is there at once and thins away; a chip fades where it lies; a spark dies down.</summary>
    public static float OpacityAt(in Mote m)
    {
        float u = Num.Clamp01(m.Age / m.Life);
        return m.Kind switch
        {
            MoteKind.Dust => m.Opacity * Num.Clamp01(m.Age / 0.03f) * MathF.Pow(1 - u, 1.5f),
            MoteKind.Chip => m.Opacity * Num.Clamp01((1 - u) / 0.3f),
            _ => m.Opacity * (1 - u),
        };
    }

    /// <summary>Dust thins from its edges as it ages: 0 whole, rising until only its densest wisps are left.</summary>
    public static float ThinningAt(in Mote m) =>
        m.Kind == MoteKind.Dust ? 0.75f * MathF.Pow(Num.Clamp01(m.Age / m.Life), 1.2f) : 0;

    /// <summary>
    /// The way the dust jet is thrown: from straight out of the surface (<paramref name="ricochet"/> 0) leaning toward
    /// the bullet's mirror path. Square on, it comes straight back out whatever the lean.
    /// </summary>
    public static Vector3 PlumeAxis(Vector3 normal, Vector3 shot, float ricochet)
    {
        var n = Num.SafeNormalize(normal, Vector3.UnitY);
        return Num.SafeNormalize(n + Mirror(Num.SafeNormalize(shot, -n), n) * ricochet, n);
    }

    /// <summary>The bullet's path mirrored in the surface.</summary>
    public static Vector3 Mirror(Vector3 d, Vector3 n) => d - 2 * Vector3.Dot(d, n) * n;

    private ref Mote Add()
    {
        ref var m = ref Motes[_next];
        _next = (_next + 1) % Motes.Length;
        m = default;
        return ref m;
    }

    /// <summary>A puff of dust thrown along <paramref name="dir"/>: the faster it goes, the thinner it is.</summary>
    private static void Puff(ref Mote m, PuffConfig p, Vector3 dir, float fast, Rng rng, Vector3 at, float floor)
    {
        m.Kind = MoteKind.Dust;
        m.Position = at;
        m.Velocity = dir * Num.Lerp(p.SpeedMetersPerSecond[0], p.SpeedMetersPerSecond[1], fast);
        m.Life = rng.Range(p.Seconds[0], p.Seconds[1]);
        m.Start = p.StartMeters;
        m.End = Num.Lerp(p.EndMeters[1], p.EndMeters[0], fast);
        m.Opacity = p.Opacity * Num.Lerp(1f, 0.6f, fast);
        Dress(ref m, rng, floor);
        m.Picture = (byte)rng.Below(3);
    }

    private static void Dress(ref Mote m, Rng rng, float floor)
    {
        m.Spin = rng.Range(0, MathF.Tau);
        m.SpinRate = rng.Signed() * 0.8f;
        m.Seed = rng.Range(0, 100);
        m.Floor = floor;
    }

    /// <summary>A direction inside the cone of <paramref name="degrees"/> half-angle around <paramref name="axis"/>, even over its area.</summary>
    public static Vector3 InCone(Vector3 axis, float degrees, Rng rng)
    {
        float cosMax = MathF.Cos(Math.Clamp(degrees, 0, 180) * Num.DegToRad);
        float cos = 1 - rng.NextFloat() * (1 - cosMax);
        float sin = MathF.Sqrt(MathF.Max(0, 1 - cos * cos));
        float turn = rng.NextFloat() * MathF.Tau;
        var x = Across(axis);
        var y = Vector3.Cross(axis, x);
        return axis * cos + (x * MathF.Cos(turn) + y * MathF.Sin(turn)) * sin;
    }

    /// <summary>A unit vector square to <paramref name="v"/>.</summary>
    private static Vector3 Across(Vector3 v)
    {
        var helper = MathF.Abs(v.Y) < 0.9f ? Vector3.UnitY : Vector3.UnitX;
        return Vector3.Normalize(Vector3.Cross(helper, v));
    }

    /// <summary><paramref name="v"/> turned by <paramref name="radians"/> about the unit <paramref name="axis"/>.</summary>
    private static Vector3 Turn(Vector3 v, Vector3 axis, float radians)
    {
        float cos = MathF.Cos(radians), sin = MathF.Sin(radians);
        return v * cos + Vector3.Cross(axis, v) * sin + axis * (Vector3.Dot(axis, v) * (1 - cos));
    }
}

/// <summary>
/// feel.json impact: what a bullet throws up where it hits the Range (concrete), and when. Dust, chips and sparks are
/// all the impacts layer.
/// </summary>
public sealed class ImpactConfig
{
    /// <summary>The dust, the hole and the hit's sound wait for the visible round to get there (view.tracerSpeed).</summary>
    public bool WaitForRound { get; init; } = true;
    /// <summary>Then the hit's sound takes the distance over this to reach the player (0: at once).</summary>
    public float SoundMetersPerSecond { get; init; } = 343f;
    public string DustColor { get; init; } = "#B9B6B0";
    /// <summary>How far the dust leans from straight out of the surface toward the bullet's mirror path.</summary>
    public float Ricochet { get; init; } = 1.6f;
    /// <summary>How fast thrown dust slows to the air's speed (per second: at 7 it keeps a third of its speed after 0.16 s).</summary>
    public float DustDrag { get; init; } = 7f;
    /// <summary>How fast the dust sinks once it hangs (m/s; negative rises).</summary>
    public float DustSettle { get; init; } = 0.06f;
    /// <summary>The share of the wind's speed the dust drifts at.</summary>
    public float WindCarry { get; init; } = 0.9f;
    /// <summary>How hard the hanging dust swirls (m/s).</summary>
    public float Turbulence { get; init; } = 0.2f;
    /// <summary>Fast motes are drawn smeared along their motion over this long (a camera's shutter).</summary>
    public float SmearSeconds { get; init; } = 0.022f;
    /// <summary>The jet thrown out of the hole.</summary>
    public PuffConfig Jet { get; init; } = new();
    /// <summary>The first instant: a fan of fine dust, fast and gone in a moment, drawn as streaks.</summary>
    public PuffConfig Spray { get; init; } = new()
    {
        Count = 14, SpeedMetersPerSecond = new[] { 6f, 16f }, SpreadDegrees = 30, StartMeters = 0.015f,
        EndMeters = new[] { 0.05f, 0.12f }, Seconds = new[] { 0.2f, 0.45f }, Opacity = 0.45f,
    };
    /// <summary>The dust rolling out low along the surface.</summary>
    public PuffConfig Base { get; init; } = new();
    /// <summary>A Brute's slam: a ring of dust rolling out along the floor.</summary>
    public PuffConfig Slam { get; init; } = new();
    public ChipConfig Chips { get; init; } = new();
    public SparkConfig Sparks { get; init; } = new();

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.soundMetersPerSecond", SoundMetersPerSecond, 0, 5000);
        c.True(CrosshairStyle.IsHexColor(DustColor), $"{at}.dustColor '{DustColor}' must be #RRGGBB.");
        c.Range($"{at}.ricochet", Ricochet, 0, 5);
        c.Range($"{at}.dustDrag", DustDrag, 0.5f, 50);
        c.Range($"{at}.dustSettle", DustSettle, -1, 1);
        c.Range($"{at}.windCarry", WindCarry, 0, 2);
        c.Range($"{at}.turbulence", Turbulence, 0, 3);
        c.Range($"{at}.smearSeconds", SmearSeconds, 0, 0.1f);
        Jet.Validate(c, $"{at}.jet");
        Spray.Validate(c, $"{at}.spray");
        Base.Validate(c, $"{at}.base");
        Slam.Validate(c, $"{at}.slam");
        Chips.Validate(c, $"{at}.chips");
        Sparks.Validate(c, $"{at}.sparks");
    }

    /// <summary>A [min, max] pair inside [lo, hi].</summary>
    internal static void Span(Checks c, string at, float[] v, float lo, float hi)
    {
        if (v is not { Length: 2 }) c.Add($"{at} must be two numbers [min, max].");
        else c.True(v[0] >= lo && v[1] <= hi && v[0] <= v[1], $"{at} is [{v[0]}, {v[1]}]: it must be a [min, max] from {lo} to {hi}.");
    }
}

/// <summary>Puffs of dust: how many, how they are thrown, how big they billow and how long they hang.</summary>
public sealed class PuffConfig
{
    public int Count { get; init; } = 8;
    /// <summary>[min, max] m/s when thrown.</summary>
    public float[] SpeedMetersPerSecond { get; init; } = { 3, 14 };
    /// <summary>The jet: the cone around its lean. Low dust: how far above the surface it may rise.</summary>
    public float SpreadDegrees { get; init; } = 18f;
    /// <summary>Across when thrown (metres).</summary>
    public float StartMeters { get; init; } = 0.04f;
    /// <summary>[min, max] across once billowed out (the fastest are the thinnest).</summary>
    public float[] EndMeters { get; init; } = { 0.25f, 0.55f };
    /// <summary>[min, max] how long it hangs.</summary>
    public float[] Seconds { get; init; } = { 1.0f, 1.8f };
    public float Opacity { get; init; } = 0.85f;

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.count", Count, 0, 32);
        ImpactConfig.Span(c, $"{at}.speedMetersPerSecond", SpeedMetersPerSecond, 0, 60);
        c.Range($"{at}.spreadDegrees", SpreadDegrees, 0, 90);
        c.Range($"{at}.startMeters", StartMeters, 0.005f, 2);
        ImpactConfig.Span(c, $"{at}.endMeters", EndMeters, 0.01f, 5);
        ImpactConfig.Span(c, $"{at}.seconds", Seconds, 0.05f, 10);
        c.Fraction($"{at}.opacity", Opacity);
    }
}

/// <summary>Chips of concrete flung out ballistic: they bounce on the floor and lie there until they fade.</summary>
public sealed class ChipConfig
{
    public int Count { get; init; } = 9;
    public float[] SpeedMetersPerSecond { get; init; } = { 3, 15 };
    public float SpreadDegrees { get; init; } = 30f;
    public float[] SizeMeters { get; init; } = { 0.004f, 0.012f };
    public float Seconds { get; init; } = 1.3f;
    /// <summary>The share of its falling speed a chip (or a spark) bounces back up with.</summary>
    public float Bounce { get; init; } = 0.3f;
    /// <summary>How fast the air slows them (per second; small: they are heavy for their size).</summary>
    public float Drag { get; init; } = 0.4f;
    public string Color { get; init; } = "#6E6A64";

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.count", Count, 0, 64);
        ImpactConfig.Span(c, $"{at}.speedMetersPerSecond", SpeedMetersPerSecond, 0, 80);
        c.Range($"{at}.spreadDegrees", SpreadDegrees, 0, 90);
        ImpactConfig.Span(c, $"{at}.sizeMeters", SizeMeters, 0.001f, 0.1f);
        c.Range($"{at}.seconds", Seconds, 0.05f, 10);
        c.Range($"{at}.bounce", Bounce, 0, 0.9f);
        c.Range($"{at}.drag", Drag, 0, 10);
        c.True(CrosshairStyle.IsHexColor(Color), $"{at}.color '{Color}' must be #RRGGBB.");
    }
}

/// <summary>Sparks: some hits strike them (the jacket or a steel core on stone), skipping off along the ricochet.</summary>
public sealed class SparkConfig
{
    /// <summary>The share of hits that spark.</summary>
    public float Chance { get; init; } = 0.3f;
    /// <summary>Up to this many (at least one).</summary>
    public int Count { get; init; } = 4;
    public float[] SpeedMetersPerSecond { get; init; } = { 12, 30 };
    /// <summary>The cone around the ricochet.</summary>
    public float SpreadDegrees { get; init; } = 15f;
    /// <summary>How long the longest lasts (the rest less, down to half).</summary>
    public float Seconds { get; init; } = 0.12f;
    public float WidthMeters { get; init; } = 0.01f;
    /// <summary>The flash where it struck, across (0: none).</summary>
    public float FlashMeters { get; init; } = 0.1f;
    public string Color { get; init; } = "#FFB45A";
    /// <summary>How bright (over 1 it blooms).</summary>
    public float Glow { get; init; } = 8f;

    public void Validate(Checks c, string at)
    {
        c.Fraction($"{at}.chance", Chance);
        c.Range($"{at}.count", Count, 0, 16);
        ImpactConfig.Span(c, $"{at}.speedMetersPerSecond", SpeedMetersPerSecond, 0, 150);
        c.Range($"{at}.spreadDegrees", SpreadDegrees, 0, 90);
        c.Range($"{at}.seconds", Seconds, 0.01f, 1);
        c.Range($"{at}.widthMeters", WidthMeters, 0.001f, 0.1f);
        c.Range($"{at}.flashMeters", FlashMeters, 0, 1);
        c.True(CrosshairStyle.IsHexColor(Color), $"{at}.color '{Color}' must be #RRGGBB.");
        c.Range($"{at}.glow", Glow, 0, 50);
    }
}
