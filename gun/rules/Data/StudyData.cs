using FpsStudy.Rules.Enemies;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Players;
using FpsStudy.Rules.Synth;
using FpsStudy.Rules.Weapons;

namespace FpsStudy.Rules.Data;

/// <summary>
/// The gun's tuning files and the animals' nerve, loaded and checked together (names that point across files must
/// resolve). The lab's enemies.json is animals.json here: one block per species of this game, in the lab's own format,
/// of which this game reads the parts, the nerve and the reactions. The lab's Range stayed in the lab.
/// </summary>
public sealed class StudyData
{
    public static readonly string[] FileNames = { "weapons.json", "animals.json", "player.json", "feel.json", "sounds.json" };

    public required WeaponsFile Weapons { get; init; }
    public required EnemiesFile Enemies { get; init; }
    public required PlayerConfig Player { get; init; }
    public required FeelConfig Feel { get; init; }
    public RangeConfig Range { get; init; } = new();
    public required SoundsFile Sounds { get; init; }

    /// <summary>Reads each file through <paramref name="read"/> (file name to text). Throws <see cref="DataError"/> naming every problem.</summary>
    public static StudyData Load(Func<string, string> read)
    {
        var data = new StudyData
        {
            Weapons = StudyJson.Parse<WeaponsFile>(read("weapons.json"), "weapons.json"),
            Enemies = StudyJson.Parse<EnemiesFile>(read("animals.json"), "animals.json"),
            Player = StudyJson.Parse<PlayerConfig>(read("player.json"), "player.json"),
            Feel = StudyJson.Parse<FeelConfig>(read("feel.json"), "feel.json"),
            Sounds = StudyJson.Parse<SoundsFile>(read("sounds.json"), "sounds.json"),
        };
        var c = new Checks();
        data.Weapons.Validate(c);
        data.Enemies.Validate(c);
        data.Player.Validate(c);
        data.Feel.Validate(c);
        data.Sounds.Validate(c);
        foreach (var (id, w) in data.Weapons.Weapons)
            foreach (var (key, name) in w.Sounds.All())
                c.True(name.Length == 0 || data.Sounds.Sounds.ContainsKey(name), $"weapons.{id}.sounds.{key} names '{name}', which is not in sounds.json.");
        foreach (var (id, a) in data.Enemies.Archetypes)
            foreach (var (key, name) in a.Sounds.All())
                c.True(name.Length == 0 || data.Sounds.Sounds.ContainsKey(name), $"animals.{id}.sounds.{key} names '{name}', which is not in sounds.json.");
        foreach (var name in RequiredSounds)
            c.True(data.Sounds.Sounds.ContainsKey(name), $"sounds.json needs '{name}' (the game plays it).");
        c.ThrowIfAny("The gun's data files have problems");
        return data;
    }

    /// <summary>Sounds the game plays by name, outside any gun.</summary>
    public static readonly string[] RequiredSounds = { "hit_body", "hit_head", "kill", "impact", "player_hurt" };
}
