using System.Text.Json.Serialization;
using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Enemies;

/// <summary>Procedural body plans: each reads differently at a glance (silhouette is part of enemy design).</summary>
public enum BodyShape { Skitter, Humanoid, Hulk }

/// <summary>What an enemy can do about being shot at, weakest to strongest.</summary>
public enum Reaction { None, Flinch, Duck, Cover, Scatter, Flee }

public enum AttackKind { Lunge, Volley, Slam }

/// <summary>enemies.json: every archetype, keyed by id.</summary>
public sealed class EnemiesFile
{
    public Dictionary<string, ArchetypeConfig> Archetypes { get; init; } = new();

    public void Validate(Checks c)
    {
        c.True(Archetypes.Count > 0, "enemies.json: no archetypes.");
        foreach (var (id, a) in Archetypes)
        {
            a.Id = id;
            a.Validate(c, $"enemies.{id}");
        }
    }
}

/// <summary>One kind of enemy: its body, health, movement, attack, nerve (how it takes being shot at) and reactions.</summary>
public sealed class ArchetypeConfig
{
    [JsonIgnore] public string Id { get; set; } = "";

    public string Name { get; init; } = "";
    /// <summary>One line on the design question this enemy asks of the player.</summary>
    public string Role { get; init; } = "";
    public BodyConfig Body { get; init; } = new();
    public float Health { get; init; } = 100;
    public PartsConfig Parts { get; init; } = new();
    public MoveConfig Move { get; init; } = new();
    public AttackConfig Attack { get; init; } = new();
    public NerveConfig Nerve { get; init; } = new();
    public ReactionsConfig Reactions { get; init; } = new();
    public EnemySounds Sounds { get; init; } = new();

    [JsonIgnore] public float CrouchHeight => Body.Height * Body.CrouchHeightFraction;

    public void Validate(Checks c, string at)
    {
        c.True(Name.Length > 0, $"{at}.name is empty.");
        c.Range($"{at}.body.height", Body.Height, 0.3f, 6);
        c.Range($"{at}.body.radius", Body.Radius, 0.1f, 2);
        c.Range($"{at}.body.headRadius", Body.HeadRadius, 0.05f, 1);
        c.Range($"{at}.body.crouchHeightFraction", Body.CrouchHeightFraction, 0.2f, 1);
        c.Range($"{at}.body.crouchLeanDegrees", Body.CrouchLeanDegrees, 0, 60);
        c.Positive($"{at}.body.mass", Body.Mass);
        c.True(Body.Color.StartsWith('#') && Body.Color.Length is 7, $"{at}.body.color must be #RRGGBB.");
        c.True(Body.Accent.StartsWith('#') && Body.Accent.Length is 7, $"{at}.body.accent must be #RRGGBB.");
        c.Positive($"{at}.health", Health);
        c.Positive($"{at}.parts.head", Parts.Head);
        c.Positive($"{at}.parts.body", Parts.Body);
        c.Positive($"{at}.parts.limb", Parts.Limb);
        c.Positive($"{at}.parts.weak", Parts.Weak);

        c.Positive($"{at}.move.walkSpeed", Move.WalkSpeed);
        c.Positive($"{at}.move.runSpeed", Move.RunSpeed);
        c.Positive($"{at}.move.crouchSpeed", Move.CrouchSpeed);
        c.Positive($"{at}.move.accel", Move.Accel);
        c.Positive($"{at}.move.turnDegreesPerSecond", Move.TurnDegreesPerSecond);
        c.Positive($"{at}.move.engageMeters", Move.EngageMeters);
        c.NotNegative($"{at}.move.keepAwayMeters", Move.KeepAwayMeters);
        c.NotNegative($"{at}.move.zigzagMeters", Move.ZigzagMeters);
        c.Positive($"{at}.move.zigzagSeconds", Move.ZigzagSeconds);
        c.NotNegative($"{at}.move.wanderMeters", Move.WanderMeters);

        var k = Attack;
        c.Positive($"{at}.attack.rangeMeters", k.RangeMeters);
        c.NotNegative($"{at}.attack.windupSeconds", k.WindupSeconds);
        c.NotNegative($"{at}.attack.aimLockSeconds", k.AimLockSeconds);
        c.True(k.AimLockSeconds <= k.WindupSeconds, $"{at}.attack.aimLockSeconds must not be longer than windupSeconds.");
        c.NotNegative($"{at}.attack.strikeSeconds", k.StrikeSeconds);
        c.NotNegative($"{at}.attack.recoverSeconds", k.RecoverSeconds);
        c.NotNegative($"{at}.attack.cooldownSeconds", k.CooldownSeconds);
        c.NotNegative($"{at}.attack.damage", k.Damage);
        c.Positive($"{at}.attack.lungeSpeed", k.LungeSpeed);
        c.Range($"{at}.attack.shots", k.Shots, 1, 20);
        c.Positive($"{at}.attack.projectileSpeed", k.ProjectileSpeed);
        c.NotNegative($"{at}.attack.spreadDegrees", k.SpreadDegrees);
        c.NotNegative($"{at}.attack.missMeters", k.MissMeters);
        c.Positive($"{at}.attack.radiusMeters", k.RadiusMeters);
        c.Range($"{at}.attack.arcDegrees", k.ArcDegrees, 1, 360);
        c.NotNegative($"{at}.attack.knockbackSpeed", k.KnockbackSpeed);

        var n = Nerve;
        c.Fraction($"{at}.nerve.nearMissGain", n.NearMissGain);
        c.Fraction($"{at}.nerve.hitGain", n.HitGain);
        c.Fraction($"{at}.nerve.allyDeathGain", n.AllyDeathGain);
        c.NotNegative($"{at}.nerve.allyDeathMeters", n.AllyDeathMeters);
        c.NotNegative($"{at}.nerve.decayPerSecond", n.DecayPerSecond);
        c.True(n.ReactionDelaySeconds is { Length: 2 } && n.ReactionDelaySeconds[0] >= 0 && n.ReactionDelaySeconds[1] >= n.ReactionDelaySeconds[0],
            $"{at}.nerve.reactionDelaySeconds must be [min, max] with 0 <= min <= max.");
        c.Fraction($"{at}.nerve.closeCallIntensity", n.CloseCallIntensity);
        c.Fraction($"{at}.nerve.suppressedAt", n.SuppressedAt);
        c.Fraction($"{at}.nerve.breakAt", n.BreakAt);
        c.Fraction($"{at}.nerve.calmAt", n.CalmAt);
        c.True(n.CalmAt <= n.SuppressedAt && n.SuppressedAt <= n.BreakAt, $"{at}.nerve: calmAt <= suppressedAt <= breakAt must hold.");
        c.NotNegative($"{at}.nerve.sameReactionCooldownSeconds", n.SameReactionCooldownSeconds);

        var r = Reactions;
        c.NotNegative($"{at}.reactions.flinchSeconds", r.FlinchSeconds);
        c.Fraction($"{at}.reactions.painChance", r.PainChance);
        c.Positive($"{at}.reactions.duckSeconds", r.DuckSeconds);
        c.NotNegative($"{at}.reactions.coverSearchMeters", r.CoverSearchMeters);
        c.NotNegative($"{at}.reactions.coverHoldSeconds", r.CoverHoldSeconds);
        c.Positive($"{at}.reactions.scatterMeters", r.ScatterMeters);
        c.Positive($"{at}.reactions.scatterSpeed", r.ScatterSpeed);
        c.Positive($"{at}.reactions.fleeSeconds", r.FleeSeconds);
        c.Positive($"{at}.reactions.fleeMeters", r.FleeMeters);
        c.Positive($"{at}.reactions.fleeSpeedMultiplier", r.FleeSpeedMultiplier);
        c.NotNegative($"{at}.reactions.staggerDamage", r.StaggerDamage);
        c.Positive($"{at}.reactions.staggerWindowSeconds", r.StaggerWindowSeconds);
        c.NotNegative($"{at}.reactions.staggerSeconds", r.StaggerSeconds);
        c.NotNegative($"{at}.reactions.staggerCooldownSeconds", r.StaggerCooldownSeconds);
    }
}

public sealed class BodyConfig
{
    public BodyShape Shape { get; init; } = BodyShape.Humanoid;
    public float Height { get; init; } = 1.8f;
    public float Radius { get; init; } = 0.32f;
    public float HeadRadius { get; init; } = 0.17f;
    public string Color { get; init; } = "#8A8F99";
    /// <summary>Eyes, telegraph glow, hit sparks.</summary>
    public string Accent { get; init; } = "#FF5A1F";
    /// <summary>Crouched height as a share of standing height (cover only hides it when the block is at least that tall).</summary>
    public float CrouchHeightFraction { get; init; } = 0.62f;
    /// <summary>Crouched all the way, the trunk leans forward this far over the hips (the knees bend for the rest of the drop).</summary>
    public float CrouchLeanDegrees { get; init; } = 20f;
    /// <summary>Divides knockback; 1 is a person.</summary>
    public float Mass { get; init; } = 1f;
    /// <summary>A glowing weak point (the Hulk's is on its back).</summary>
    public bool WeakPoint { get; init; }
}

/// <summary>The target's own damage multipliers by part (times the gun's head and limb multipliers).</summary>
public sealed class PartsConfig
{
    public float Head { get; init; } = 1;
    public float Body { get; init; } = 1;
    public float Limb { get; init; } = 1;
    public float Weak { get; init; } = 1;
}

public sealed class MoveConfig
{
    public float WalkSpeed { get; init; } = 2.5f;
    public float RunSpeed { get; init; } = 5f;
    /// <summary>Running hunched to cover.</summary>
    public float CrouchSpeed { get; init; } = 3.5f;
    public float Accel { get; init; } = 25f;
    public float TurnDegreesPerSecond { get; init; } = 360f;
    /// <summary>It fights from inside this distance (melee: its reach; ranged: the far edge of its band).</summary>
    public float EngageMeters { get; init; } = 2.5f;
    /// <summary>Ranged: it backs off when the player comes closer than this.</summary>
    public float KeepAwayMeters { get; init; }
    /// <summary>Side-to-side weave while closing in (0: straight).</summary>
    public float ZigzagMeters { get; init; }
    public float ZigzagSeconds { get; init; } = 1f;
    /// <summary>Passive: how far it strolls from where it spawned.</summary>
    public float WanderMeters { get; init; } = 6f;
}

public sealed class AttackConfig
{
    public AttackKind Kind { get; init; } = AttackKind.Lunge;
    /// <summary>It starts an attack from this distance.</summary>
    public float RangeMeters { get; init; } = 2.5f;
    /// <summary>The telegraph: how long the tell plays before the attack lands.</summary>
    public float WindupSeconds { get; init; } = 0.4f;
    /// <summary>The last part of the windup during which it stops tracking (sidestep now).</summary>
    public float AimLockSeconds { get; init; } = 0.15f;
    /// <summary>Lunge: dash time. Volley: time from the first shot to the last. Slam: the impact moment.</summary>
    public float StrikeSeconds { get; init; } = 0.3f;
    public float RecoverSeconds { get; init; } = 0.5f;
    public float CooldownSeconds { get; init; } = 1.5f;
    public float Damage { get; init; } = 10f;
    public float LungeSpeed { get; init; } = 12f;
    public int Shots { get; init; } = 3;
    public float ProjectileSpeed { get; init; } = 30f;
    public float SpreadDegrees { get; init; } = 2f;
    /// <summary>Volley: the opening shot cracks past the player by about this much, a warning rather than a hit (0: aimed).</summary>
    public float MissMeters { get; init; } = 1.2f;
    public float RadiusMeters { get; init; } = 3.5f;
    public float ArcDegrees { get; init; } = 140f;
    public float KnockbackSpeed { get; init; } = 6f;
}

/// <summary>
/// How it takes being shot at. Suppression runs 0 to 1: each near miss closes part of the gap to 1 (gain x intensity x
/// the gun's power), hits and nearby deaths add more, and it drains over time. The reaction a near miss triggers depends
/// on how close it was (a close call) and how suppressed the enemy already is.
/// </summary>
public sealed class NerveConfig
{
    /// <summary>Near misses and deaths around it do nothing; only heavy damage staggers it.</summary>
    public bool Fearless { get; init; }
    public float NearMissGain { get; init; } = 0.2f;
    public float HitGain { get; init; } = 0.2f;
    public float AllyDeathGain { get; init; } = 0.3f;
    public float AllyDeathMeters { get; init; } = 8f;
    public float DecayPerSecond { get; init; } = 0.2f;
    /// <summary>[min, max]: a reaction starts this long after the shot (instant reads as robotic).</summary>
    public float[] ReactionDelaySeconds { get; init; } = { 0.12f, 0.25f };
    /// <summary>A near miss at or above this intensity is a close call.</summary>
    public float CloseCallIntensity { get; init; } = 0.6f;
    public Reaction CloseCall { get; init; } = Reaction.Cover;
    /// <summary>Any other near miss while suppression is at or above <see cref="SuppressedAt"/>.</summary>
    public Reaction Suppressed { get; init; } = Reaction.Duck;
    /// <summary>Any other near miss (a startle).</summary>
    public Reaction Startled { get; init; } = Reaction.Flinch;
    public float SuppressedAt { get; init; } = 0.45f;
    /// <summary>At or above <see cref="BreakAt"/> it breaks: this reaction wins over everything.</summary>
    public Reaction Broken { get; init; } = Reaction.Flee;
    public float BreakAt { get; init; } = 0.9f;
    /// <summary>Below this it comes out of cover or stops fleeing.</summary>
    public float CalmAt { get; init; } = 0.25f;
    /// <summary>The same reaction again within this time only extends the current one.</summary>
    public float SameReactionCooldownSeconds { get; init; } = 0.6f;
}

public sealed class ReactionsConfig
{
    public float FlinchSeconds { get; init; } = 0.25f;
    /// <summary>Whether a startle flinch breaks a windup.</summary>
    public bool FlinchInterruptsWindup { get; init; } = true;
    /// <summary>The chance a hit during a windup cancels the attack (shooting a winding-up enemy is rewarded).</summary>
    public float PainChance { get; init; } = 0.5f;
    public float DuckSeconds { get; init; } = 1.2f;
    public float CoverSearchMeters { get; init; } = 10f;
    /// <summary>The least time in cover before it peeks (ranged) or moves on (melee).</summary>
    public float CoverHoldSeconds { get; init; } = 1.5f;
    public float ScatterMeters { get; init; } = 4f;
    public float ScatterSpeed { get; init; } = 10f;
    /// <summary>Hunched (smaller) while it scatters.</summary>
    public bool ScatterLow { get; init; } = true;
    public float FleeSeconds { get; init; } = 2.5f;
    public float FleeMeters { get; init; } = 15f;
    public float FleeSpeedMultiplier { get; init; } = 1.1f;
    /// <summary>This much damage inside <see cref="StaggerWindowSeconds"/> staggers it whatever it was doing (0: never).</summary>
    public float StaggerDamage { get; init; } = 60f;
    public float StaggerWindowSeconds { get; init; } = 1f;
    public float StaggerSeconds { get; init; } = 0.8f;
    /// <summary>After a stagger it cannot be staggered again for this long (no stagger-locking a big enemy).</summary>
    public float StaggerCooldownSeconds { get; init; } = 3f;
}

/// <summary>Sound recipe names for this enemy ("" plays nothing).</summary>
public sealed class EnemySounds
{
    public string Windup { get; init; } = "";
    public string Strike { get; init; } = "";
    public string Bark { get; init; } = "";
    public string Pain { get; init; } = "";
    public string Death { get; init; } = "";

    public IEnumerable<(string Key, string Name)> All()
    {
        yield return ("windup", Windup);
        yield return ("strike", Strike);
        yield return ("bark", Bark);
        yield return ("pain", Pain);
        yield return ("death", Death);
    }
}
