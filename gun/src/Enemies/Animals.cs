using System.Collections.Generic;
using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Combat;
using FpsStudy.Rules.Enemies;
using FpsStudy.Rules.Util;
using FpsStudy.Rules.Weapons;
using FpsStudy.Weapons;
using static System.FormattableString;
using NVec = System.Numerics.Vector3;

namespace FpsStudy.Enemies;

/// <summary>
/// How this game's wild animals take being shot at, by the lab's rules. Each animal the game tells of gets one of the
/// lab's brains (<see cref="EnemyBrain"/>) with its species' block of animals.json. The brain is held still (the animal
/// moves, grazes and attacks by the game's own AI) and used for what it does about gunfire: it hears near misses, hits
/// and herd-mates dying through its <see cref="Nerve"/>, picks a reaction after a short, lifelike delay, ranks it
/// against what it is already doing, and times it. This node carries those decisions to the animal ("react_set") and,
/// as in the lab, makes each one legible: a log line, and a line in the HUD's feed.
/// </summary>
/// <remarks>
/// In the lab this work is split between its Director and its Enemy nodes, which also move and draw the enemies. Here
/// the game does that (scripts/enemies/wild_dino.gd), so only the plumbing of reactions is left.
/// </remarks>
public partial class Animals : Node, IBrainWorld
{
    /// <summary>What the game is told an animal is doing about the gunfire ("react_set"); the game's WildDino.React.</summary>
    public enum Doing { Nothing, Flinch, Duck, Cover, Scatter, Flee, Stagger }

    private sealed class Animal
    {
        public Node3D Node = null!;
        public EnemyBrain Brain = null!;
        public string Species = "", Label = "";
        public Doing Told;
        public float FirstHitAt = -1;
        public int HitsTaken;
        /// <summary>What it is filed under: the node's id, kept because a freed node cannot be asked for it.</summary>
        public ulong Key;
    }

    private readonly Dictionary<ulong, Animal> _animals = new();
    private readonly List<Animal> _each = new();
    private readonly List<BrainNote> _notes = new();
    private readonly Rng _rng = new(77);
    private static readonly PartsConfig PlainParts = new();
    private int _nextId = 1;

    /// <summary>Animals with a brain now.</summary>
    public int Count => _animals.Count;
    /// <summary>Staggers since the game started (the session's numbers count reactions; a stagger is apart from them).</summary>
    public int Staggers { get; private set; }
    /// <summary>Attacks cancelled by a hit during their windup.</summary>
    public int Interrupts { get; private set; }

    // --- what the game tells ------------------------------------------------------------------------------------------

    /// <summary>A wild animal is in play. One whose species has no block in animals.json gets no brain: it does not react.</summary>
    public void Add(Node3D node, string species, string name)
    {
        ulong key = node.GetInstanceId();
        if (_animals.ContainsKey(key) || !Main.I.D.Enemies.Archetypes.TryGetValue(species, out var config)) return;
        _animals[key] = new Animal
        {
            Key = key,
            Node = node,
            Species = species,
            Label = $"{(name.Length > 0 ? name : config.Name)} {_nextId}",
            Brain = new EnemyBrain(_nextId, config, node.GlobalPosition.ToNum(), (ulong)(1000 + _nextId)),
        };
        _nextId++;
    }

    /// <summary>It left the game without dying (taken off the map).</summary>
    public void Remove(GodotObject node) => _animals.Remove(node.GetInstanceId());

    /// <summary>It died: the session's numbers, and its own kind nearby feel it.</summary>
    public void Died(GodotObject node)
    {
        if (!_animals.Remove(node.GetInstanceId(), out var dead)) return;
        float now = (float)Main.Clock;
        float ttk = dead.FirstHitAt < 0 ? 0 : now - dead.FirstHitAt;
        if (dead.HitsTaken > 0)
        {
            Main.I.Stats.Killed(dead.Species, ttk, dead.HitsTaken);
            Log.Line("Kill", Invariant($"{dead.Label} died: {dead.HitsTaken} hits in {ttk:0.00} s."));
        }
        if (!IsInstanceValid(dead.Node)) return;
        var where = dead.Node.GlobalPosition.ToNum();
        foreach (var other in _animals.Values)
            if (other.Species == dead.Species) other.Brain.AllyDied(where, now);
    }

    /// <summary>The animal's own damage multipliers by part (1 for one that has no block in animals.json).</summary>
    public PartsConfig Parts(GodotObject? node) =>
        node is not null && _animals.TryGetValue(node.GetInstanceId(), out var a) ? a.Brain.Config.Parts : PlainParts;

    /// <summary>animals.json was saved: the animals in play take the new numbers at once.</summary>
    public void Retune(EnemiesFile file)
    {
        foreach (var a in _animals.Values)
            if (file.Archetypes.TryGetValue(a.Species, out var config)) a.Brain.Retune(config);
    }

    // --- what the gun tells -------------------------------------------------------------------------------------------

    /// <summary>A shot (all its pellets) has flown: every animal it passed close to hears it, once per shot.</summary>
    public void ShotPassed(List<ShotTrace> traces, ThreatConfig threat)
    {
        var m = Main.I;
        float now = (float)Main.Clock;
        _each.Clear();
        _each.AddRange(_animals.Values);
        foreach (var a in _each)
        {
            if (!IsInstanceValid(a.Node)) continue;
            bool struck = false, near = false;
            var at = a.Node.GlobalPosition.ToNum();
            foreach (var t in traces)
            {
                struck |= ReferenceEquals(t.Hit, a.Node);
                // Only animals the shot went anywhere near are asked for their exact shape (a call into the game).
                near |= NVec.Distance(ShotGeometry.ClosestOnSegment(at, t.From.ToNum(), t.To.ToNum()), at) < threat.NearMissMeters + 12f;
            }
            if (struck || !near) continue;
            var core = a.Node.Call("shot_core").AsGodotArray();
            if (core.Count < 3) continue;
            NVec axisA = core[0].AsVector3().ToNum(), axisB = core[1].AsVector3().ToNum();
            float radius = core[2].AsSingle();
            NearMiss? best = null;
            foreach (var t in traces)
            {
                var miss = NearMisses.Measure(t.From.ToNum(), t.To.ToNum(), axisA, axisB, radius, threat.NearMissMeters);
                if (miss is { } found && (best is null || found.Intensity > best.Value.Intensity)) best = found;
            }
            if (best is not { } nearMiss) continue;
            m.Stats.NearMisses++;
            if (nearMiss.Intensity >= a.Brain.Config.Nerve.CloseCallIntensity) m.Stats.CloseCalls++;
            _notes.Clear();
            a.Brain.HeardNearMiss(nearMiss, threat.Power, now, _notes);
            foreach (var note in _notes) Noted(a, note);
        }
    }

    /// <summary>A bullet hurt it for <paramref name="damage"/> (what it really lost), fired from <paramref name="from"/>.</summary>
    public void Hurt(GodotObject node, float damage, Vector3 from)
    {
        if (!_animals.TryGetValue(node.GetInstanceId(), out var a) || !IsInstanceValid(a.Node)) return;
        float now = (float)Main.Clock;
        if (a.FirstHitAt < 0) a.FirstHitAt = now;
        a.HitsTaken++;
        // A hit while it winds up an attack may cancel the attack (shooting a winding-up animal is rewarded). The
        // attack is the game's own, not the brain's, so the game is asked and told.
        var rc = a.Brain.Config.Reactions;
        if (rc.PainChance > 0 && a.Node.Call("react_winding").AsBool() && _rng.Chance(rc.PainChance))
        {
            a.Node.Call("react_interrupt");
            Noted(a, new BrainNote(NoteKind.Interrupted, Reaction.Flinch, "hit during its windup"));
        }
        _notes.Clear();
        a.Brain.Hurt(damage, from.ToNum(), now, _notes);
        foreach (var note in _notes) Noted(a, note);
    }

    // --- every physics step -------------------------------------------------------------------------------------------

    public override void _PhysicsProcess(double delta)
    {
        if (_animals.Count == 0) return;
        var m = Main.I;
        float now = (float)Main.Clock;
        var player = m.Player.Body.GlobalPosition.ToNum();
        _each.Clear();
        _each.AddRange(_animals.Values);
        foreach (var a in _each)
        {
            if (!IsInstanceValid(a.Node))
            {
                // Freed without a word (the game normally says so first). Asking the node for its id here threw.
                _animals.Remove(a.Key);
                continue;
            }
            // Held still: the brain neither walks nor attacks (the game's AI does), it only reacts.
            var senses = new Senses { Now = now, Position = a.Node.GlobalPosition.ToNum(), Player = player, SeesPlayer = true, Passive = true, Hold = true };
            _notes.Clear();
            var intent = a.Brain.Tick((float)delta, senses, this, _notes);
            foreach (var note in _notes) Noted(a, note);
            var doing = a.Brain.Mode switch
            {
                Mode.Flinch => Doing.Flinch,
                Mode.Duck => Doing.Duck,
                Mode.Cover or Mode.InCover => Doing.Cover,
                Mode.Scatter => Doing.Scatter,
                Mode.Flee => Doing.Flee,
                Mode.Stagger => Doing.Stagger,
                _ => Doing.Nothing,
            };
            if (doing == a.Told) continue;
            a.Told = doing;
            var rc = a.Brain.Config.Reactions;
            float seconds = doing switch
            {
                Doing.Flinch => rc.FlinchSeconds,
                Doing.Scatter => rc.ScatterMeters / rc.ScatterSpeed,
                Doing.Stagger => rc.StaggerSeconds,
                _ => 0,
            };
            float speed = doing == Doing.Scatter ? rc.ScatterSpeed : rc.FleeSpeedMultiplier;
            a.Node.Call("react_set", (int)doing, intent.Direction.ToGodot(), a.Brain.Goal.ToGodot(), speed, seconds);
        }
    }

    /// <summary>A brain's note: log it and show it. (The lab also voices it; this game's animals are silent.)</summary>
    private void Noted(Animal a, BrainNote note)
    {
        var m = Main.I;
        switch (note.Kind)
        {
            case NoteKind.Reacted:
                m.Stats.Reacted(note.Reaction);
                Log.Line("React", Invariant($"{a.Label}: {note.Reaction.ToString().ToUpperInvariant()} ({note.Cause}), suppression {a.Brain.Nerve.Suppression:0.00}."));
                m.Hud.Feed($"{a.Label}: {Verb(note.Reaction)} ({note.Cause})", ReactionColor(note.Reaction));
                break;
            case NoteKind.Staggered:
                Staggers++;
                Log.Line("React", $"{a.Label}: STAGGERED ({note.Cause}).");
                m.Hud.Feed($"{a.Label}: staggered", new Color(1, 0.5f, 0.9f));
                break;
            case NoteKind.Interrupted:
                Interrupts++;
                Log.Line("React", $"{a.Label}: attack interrupted ({note.Cause}).");
                m.Hud.Feed($"{a.Label}: interrupted ({note.Cause})", new Color(1, 0.6f, 0.9f));
                break;
        }
    }

    private static string Verb(Reaction r) => r switch
    {
        Reaction.Flinch => "started",
        Reaction.Duck or Reaction.Cover => "cowered",
        Reaction.Scatter => "leapt aside",
        Reaction.Flee => "broke and ran",
        _ => r.ToString(),
    };

    private static Color ReactionColor(Reaction r) => r switch
    {
        Reaction.Flinch => new Color(0.85f, 0.85f, 0.85f),
        Reaction.Duck or Reaction.Cover => new Color(0.5f, 0.85f, 1f),
        Reaction.Scatter => new Color(1f, 0.85f, 0.35f),
        Reaction.Flee => new Color(1f, 0.55f, 0.25f),
        _ => Colors.White,
    };

    // --- what a brain may ask of the world -----------------------------------------------------------------------------

    /// <summary>This world has no cover to run to: a brain that wants cover ducks where it stands.</summary>
    public NVec? FindCover(int claimant, NVec from, NVec threat, float maxMeters, float height) => null;

    public bool Covered(NVec at, NVec threat, float height) => false;

    public void ReleaseCover(int claimant)
    {
    }

    /// <summary>The game keeps its own animals on the map.</summary>
    public NVec Clamp(NVec p) => p;
}
