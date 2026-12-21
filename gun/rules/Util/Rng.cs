namespace FpsStudy.Rules.Util;

/// <summary>A small seeded random source (SplitMix64), so a test or a proof sees the same numbers every run.</summary>
public sealed class Rng
{
    private ulong _state;

    public Rng(ulong seed) => _state = seed;

    /// <summary>A generator seeded from a name (FNV-1a), for example a sound recipe and its variant.</summary>
    public static Rng FromName(string name, ulong salt = 0)
    {
        ulong hash = 14695981039346656037UL ^ salt;
        foreach (char c in name)
        {
            hash ^= c;
            hash *= 1099511628211UL;
        }
        return new Rng(hash);
    }

    public ulong NextULong()
    {
        ulong z = _state += 0x9E3779B97F4A7C15UL;
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
        return z ^ (z >> 31);
    }

    /// <summary>[0, 1).</summary>
    public float NextFloat() => (NextULong() >> 40) * (1.0f / (1UL << 24));

    /// <summary>[-1, 1).</summary>
    public float Signed() => NextFloat() * 2f - 1f;

    public float Range(float min, float max) => min + (max - min) * NextFloat();

    public int Below(int maxExclusive) => maxExclusive <= 1 ? 0 : (int)(NextULong() % (ulong)maxExclusive);

    public bool Chance(float probability) => NextFloat() < probability;

    /// <summary>+1 or -1.</summary>
    public float Sign() => (NextULong() & 1) == 0 ? 1f : -1f;
}
