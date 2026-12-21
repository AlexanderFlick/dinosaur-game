using System.Text;
using FpsStudy.Rules.Enemies;
using static System.FormattableString;

namespace FpsStudy.Rules.Combat;

/// <summary>A session's numbers, so an impression ("the grunt feels spongy") can be checked against what happened.</summary>
public sealed class StudyStats
{
    public int Shots, Bullets, Hits, Headshots, WeakHits, Kills, NearMisses, CloseCalls, Downs;
    public float DamageDealt, DamageTaken;

    private readonly Dictionary<Reaction, int> _reactions = new();
    private readonly Dictionary<string, List<float>> _timeToKill = new();
    private readonly Dictionary<string, List<int>> _hitsToKill = new();

    public float Accuracy => Bullets == 0 ? 0 : (float)Hits / Bullets;

    public void Reacted(Reaction r) => _reactions[r] = _reactions.GetValueOrDefault(r) + 1;

    public int ReactionsOf(Reaction r) => _reactions.GetValueOrDefault(r);

    /// <summary>An enemy died: seconds from its first hit, and the hits it took.</summary>
    public void Killed(string archetype, float secondsFromFirstHit, int hitsTaken)
    {
        Kills++;
        if (!_timeToKill.TryGetValue(archetype, out var times)) _timeToKill[archetype] = times = new List<float>();
        if (!_hitsToKill.TryGetValue(archetype, out var hits)) _hitsToKill[archetype] = hits = new List<int>();
        times.Add(secondsFromFirstHit);
        hits.Add(hitsTaken);
    }

    public string Summary()
    {
        var sb = new StringBuilder();
        sb.Append(Invariant($"shots {Shots}, hits {Hits}/{Bullets} ({Accuracy:P0}), heads {Headshots}, weak points {WeakHits}, kills {Kills}"));
        sb.Append(Invariant($", near misses {NearMisses} (close calls {CloseCalls}), damage dealt {DamageDealt:0}, taken {DamageTaken:0}, downs {Downs}"));
        if (_reactions.Count > 0)
            sb.Append("; reactions ").Append(string.Join(", ", _reactions.OrderBy(p => p.Key).Select(p => $"{p.Key.ToString().ToLowerInvariant()} {p.Value}")));
        foreach (var (id, times) in _timeToKill.OrderBy(p => p.Key))
            sb.Append(Invariant($"; {id}: {times.Count} killed, median time to kill {Median(times):0.00} s, median hits {Median(_hitsToKill[id].Select(h => (float)h).ToList()):0.#}"));
        return sb.ToString();
    }

    public static float Median(List<float> values)
    {
        if (values.Count == 0) return 0;
        var sorted = values.OrderBy(v => v).ToList();
        int mid = sorted.Count / 2;
        return sorted.Count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
    }
}
