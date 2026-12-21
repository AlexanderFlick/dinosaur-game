using System.Numerics;
using FpsStudy.Rules.Combat;
using FpsStudy.Rules.Util;
using static System.FormattableString;

namespace FpsStudy.Rules.Enemies;

public enum Mode { Wander, Approach, Engage, Flinch, Duck, Cover, InCover, Scatter, Flee, Stagger, Dead }

public enum AttackPhase { None, Windup, Strike, Recover }

public enum MoveKind { Stop, Path, Dash }

/// <summary>What an enemy knows this tick.</summary>
public struct Senses
{
    public float Now;
    public Vector3 Position;
    /// <summary>The player's feet.</summary>
    public Vector3 Player;
    /// <summary>A clear line from its standing eye to the player.</summary>
    public bool SeesPlayer;
    /// <summary>The Range's passive switch: no attacks, it strolls about (it still reacts).</summary>
    public bool Passive;
    /// <summary>Proofs: stand still unless reacting.</summary>
    public bool Hold;
}

/// <summary>What the brain wants the body to do this tick.</summary>
public struct Intent
{
    public MoveKind Move;
    /// <summary>Path: where to go.</summary>
    public Vector3 Target;
    /// <summary>Dash: flat unit direction.</summary>
    public Vector3 Direction;
    public float Speed;
    public bool Crouch;
    /// <summary>A point to turn toward.</summary>
    public Vector3 Face;
    /// <summary>The attack lands (slam) or springs (lunge) this tick.</summary>
    public bool StrikeNow;
    /// <summary>A volley shot fired this tick (its index), or -1.</summary>
    public int VolleyShot;
}

public enum NoteKind { Reacted, Shrugged, Windup, Strike, Staggered, Interrupted }

/// <summary>Something worth showing, hearing or logging: a reaction and its cause, a telegraph, a stagger.</summary>
public readonly record struct BrainNote(NoteKind Kind, Reaction Reaction = Reaction.None, string Cause = "");

/// <summary>What the brain may ask of the Range.</summary>
public interface IBrainWorld
{
    Vector3? FindCover(int claimant, Vector3 from, Vector3 threat, float maxMeters, float height);
    bool Covered(Vector3 at, Vector3 threat, float height);
    void ReleaseCover(int claimant);
    Vector3 Clamp(Vector3 p);
}

/// <summary>
/// One enemy's decisions: close in, fight (a telegraphed windup, the strike, a recovery), and react to being shot at.
/// Near misses, hits and nearby deaths go through its <see cref="Nerve"/>; the reaction it picks starts after a short,
/// human-like delay and only if it is stronger than what it is already doing (fire keeps a ducking enemy down).
/// </summary>
public sealed class EnemyBrain
{
    public int Id { get; }
    public ArchetypeConfig Config { get; private set; }
    public Mode Mode { get; private set; } = Mode.Approach;
    public float ModeTime { get; private set; }
    public AttackPhase Attack { get; private set; }
    public float AttackTime { get; private set; }
    public Nerve Nerve { get; } = new();
    public Reaction LastReaction { get; private set; }
    public string LastCause { get; private set; } = "";
    public int ReactionCount { get; private set; }
    /// <summary>Where it is heading in Cover, Flee or Wander.</summary>
    public Vector3 Goal => _goal;
    /// <summary>Where the windup locked its aim.</summary>
    public Vector3 AimPoint => _aim;
    public Reaction Pending => _pending;

    private readonly Rng _rng;
    private readonly Vector3 _home;
    private Vector3 _goal, _dash, _aim, _pos, _pendingEscape, _pendingShot;
    private float _dt, _cooldown, _wanderNext, _sinceSeen, _zigPhase, _strafeSign, _strafeFlipAt;
    private float _staggerStart = -99, _staggerDamage, _lastStaggerAt = -99, _lastReactAt = -99, _pendingAt;
    private int _volleyFired;
    private Reaction _pending, _lastReactKind;
    private string _pendingCause = "";

    public EnemyBrain(int id, ArchetypeConfig config, Vector3 home, ulong seed)
    {
        Id = id;
        Config = config;
        _home = home;
        _pos = home;
        _goal = home;
        _rng = new Rng(seed);
        _zigPhase = _rng.NextFloat() * MathF.Tau;
        _strafeSign = _rng.Sign();
        _cooldown = _rng.Range(0.3f, 1f) * config.Attack.CooldownSeconds;
    }

    public bool Dead => Mode == Mode.Dead;

    /// <summary>Its mode, and the attack phase when attacking (for labels and logs).</summary>
    public string Describe() => Attack == AttackPhase.None ? Mode.ToString() : $"{Mode}/{Attack}";

    public void Retune(ArchetypeConfig config) => Config = config;

    /// <summary>A shot passed close by (see <see cref="NearMisses.Measure"/>).</summary>
    public void HeardNearMiss(in NearMiss m, float power, float now, List<BrainNote> notes)
    {
        if (Dead) return;
        var r = Nerve.NearMiss(Config.Nerve, m.Intensity, power);
        bool close = m.Intensity >= Config.Nerve.CloseCallIntensity;
        string cause = Invariant($"{(close ? "close call" : "near miss")} {m.Gap:0.00} m");
        if (r == Reaction.None)
        {
            notes.Add(new BrainNote(NoteKind.Shrugged, Cause: cause));
            return;
        }
        Queue(r, now, cause, m.Escape, m.ShotDirection);
    }

    /// <summary>It was hit for <paramref name="damage"/> from <paramref name="from"/>.</summary>
    public void Hurt(float damage, Vector3 from, float now, List<BrainNote> notes)
    {
        if (Dead) return;
        var rc = Config.Reactions;
        if (now - _staggerStart > rc.StaggerWindowSeconds)
        {
            _staggerStart = now;
            _staggerDamage = 0;
        }
        _staggerDamage += damage;
        if (rc.StaggerDamage > 0 && _staggerDamage >= rc.StaggerDamage && now - _lastStaggerAt >= rc.StaggerCooldownSeconds)
        {
            _staggerDamage = 0;
            _lastStaggerAt = now;
            CancelAttack();
            _pending = Reaction.None;
            Enter(Mode.Stagger);
            notes.Add(new BrainNote(NoteKind.Staggered, Cause: Invariant($"{rc.StaggerDamage:0}+ damage in {rc.StaggerWindowSeconds:0.#} s")));
            return;
        }
        if (Attack == AttackPhase.Windup && Mode != Mode.Stagger && _rng.Chance(rc.PainChance))
        {
            CancelAttack();
            Enter(Mode.Flinch);
            notes.Add(new BrainNote(NoteKind.Interrupted, Reaction.Flinch, "hit during its windup"));
        }
        var shot = Num.FlatDirection(from, _pos);
        var r = Nerve.Hurt(Config.Nerve);
        if (r != Reaction.None) Queue(r, now, "taking hits", Num.RightOf(shot) * _rng.Sign(), shot);
    }

    /// <summary>An ally died at <paramref name="where"/>.</summary>
    public void AllyDied(Vector3 where, float now)
    {
        if (Dead) return;
        float meters = Num.FlatDistance(where, _pos);
        var r = Nerve.AllyDied(Config.Nerve, meters);
        if (r != Reaction.None) Queue(r, now, Invariant($"ally down {meters:0.0} m away"), Num.FlatDirection(where, _pos), Vector3.Zero);
    }

    public void Die()
    {
        CancelAttack();
        _pending = Reaction.None;
        Enter(Mode.Dead);
    }

    public Intent Tick(float dt, in Senses s, IBrainWorld world, List<BrainNote> notes)
    {
        _dt = dt;
        _pos = s.Position;
        var intent = new Intent { Move = MoveKind.Stop, Face = s.Player, VolleyShot = -1 };
        if (Dead) return intent;
        ModeTime += dt;
        Nerve.Tick(Config.Nerve, dt);
        if (_cooldown > 0) _cooldown -= dt;
        _sinceSeen = s.SeesPlayer ? 0 : _sinceSeen + dt;
        if ((s.Passive || s.Hold) && Attack == AttackPhase.Windup) CancelAttack();

        if (_pending != Reaction.None && s.Now >= _pendingAt && Attack != AttackPhase.Strike)
        {
            var r = _pending;
            _pending = Reaction.None;
            React(r, s, world, notes);
        }

        float dist = Num.FlatDistance(s.Position, s.Player);
        var rc = Config.Reactions;
        switch (Mode)
        {
            case Mode.Wander:
                Wander(s, world, ref intent);
                break;
            case Mode.Approach:
                Approach(s, world, dist, ref intent, notes);
                break;
            case Mode.Engage:
                Engage(s, world, dist, ref intent, notes);
                break;
            case Mode.Flinch:
                if (ModeTime >= rc.FlinchSeconds) Resume(s);
                break;
            case Mode.Duck:
                intent.Crouch = true;
                if ((ModeTime >= rc.DuckSeconds && Nerve.Suppression < Config.Nerve.SuppressedAt) || ModeTime >= rc.DuckSeconds * 4) Resume(s);
                break;
            case Mode.Cover:
                intent.Move = MoveKind.Path;
                intent.Target = _goal;
                intent.Speed = Config.Move.CrouchSpeed;
                intent.Crouch = true;
                intent.Face = _goal;
                if (Num.FlatDistance(s.Position, _goal) < 0.7f || ModeTime > 5f) Enter(Mode.InCover);
                break;
            case Mode.InCover:
                InCover(s, world, dist, ref intent, notes);
                break;
            case Mode.Scatter:
                intent.Move = MoveKind.Dash;
                intent.Direction = _dash;
                intent.Speed = rc.ScatterSpeed;
                intent.Crouch = rc.ScatterLow;
                if (ModeTime >= rc.ScatterMeters / rc.ScatterSpeed) Resume(s);
                break;
            case Mode.Flee:
                Flee(s, ref intent);
                break;
            case Mode.Stagger:
                if (ModeTime >= rc.StaggerSeconds) Resume(s);
                break;
        }
        if (Mode is not (Mode.Cover or Mode.InCover)) world.ReleaseCover(Id);
        return intent;
    }

    private void Wander(in Senses s, IBrainWorld world, ref Intent intent)
    {
        if (!s.Passive && !s.Hold)
        {
            Enter(Mode.Approach);
            return;
        }
        if (s.Hold) return;
        bool arrived = Num.FlatDistance(s.Position, _goal) < 0.6f;
        if (s.Now >= _wanderNext)
        {
            float a = _rng.NextFloat() * MathF.Tau, r = Config.Move.WanderMeters * MathF.Sqrt(_rng.NextFloat());
            _goal = world.Clamp(_home + new Vector3(MathF.Cos(a) * r, 0, MathF.Sin(a) * r));
            _wanderNext = s.Now + _rng.Range(3f, 6f);
            arrived = false;
        }
        if (arrived) return; // idle: it watches the player
        intent.Move = MoveKind.Path;
        intent.Target = _goal;
        intent.Speed = Config.Move.WalkSpeed;
        intent.Face = _goal;
    }

    private void Approach(in Senses s, IBrainWorld world, float dist, ref Intent intent, List<BrainNote> notes)
    {
        if (s.Passive || s.Hold)
        {
            Enter(Mode.Wander);
            return;
        }
        bool ranged = Config.Attack.Kind == AttackKind.Volley;
        float engage = Config.Move.EngageMeters;
        if (dist <= engage && (!ranged || s.SeesPlayer))
        {
            Enter(Mode.Engage);
            Engage(s, world, dist, ref intent, notes);
            return;
        }
        var toward = Num.FlatDirection(s.Position, s.Player);
        var target = s.Player;
        if (ranged && dist > engage) target = s.Player - toward * (engage * 0.75f);
        if (Config.Move.ZigzagMeters > 0 && dist > 5f)
        {
            float swing = MathF.Sin(ModeTime * MathF.Tau / Config.Move.ZigzagSeconds + _zigPhase);
            target += Num.RightOf(toward) * (swing * Config.Move.ZigzagMeters);
        }
        intent.Move = MoveKind.Path;
        intent.Target = world.Clamp(target);
        intent.Speed = Config.Move.RunSpeed;
    }

    private void Engage(in Senses s, IBrainWorld world, float dist, ref Intent intent, List<BrainNote> notes)
    {
        if (s.Passive || s.Hold)
        {
            CancelAttack();
            Enter(Mode.Wander);
            return;
        }
        if (Attack != AttackPhase.None)
        {
            TickAttack(s, ref intent, notes);
            return;
        }
        var a = Config.Attack;
        bool ranged = a.Kind == AttackKind.Volley;
        if (dist > Config.Move.EngageMeters * 1.25f || (ranged && _sinceSeen > 1.5f))
        {
            Enter(Mode.Approach);
            return;
        }
        if (ranged)
        {
            var away = Num.FlatDirection(s.Player, s.Position);
            if (s.Now >= _strafeFlipAt)
            {
                _strafeSign = -_strafeSign;
                _strafeFlipAt = s.Now + _rng.Range(1.2f, 2.6f);
            }
            var spot = s.Position + Num.RightOf(away) * (_strafeSign * 2.5f);
            if (dist < Config.Move.KeepAwayMeters) spot += away * 4f;
            intent.Move = MoveKind.Path;
            intent.Target = world.Clamp(spot);
            intent.Speed = Config.Move.WalkSpeed;
        }
        else
        {
            intent.Move = MoveKind.Path;
            intent.Target = s.Player;
            intent.Speed = Config.Move.RunSpeed;
        }
        if (_cooldown <= 0 && dist <= a.RangeMeters && (!ranged || s.SeesPlayer)) BeginWindup(s, ref intent, notes);
    }

    private void InCover(in Senses s, IBrainWorld world, float dist, ref Intent intent, List<BrainNote> notes)
    {
        var a = Config.Attack;
        var n = Config.Nerve;
        intent.Crouch = true;
        if (Attack != AttackPhase.None)
        {
            if (Attack == AttackPhase.Windup && Nerve.Suppression >= n.SuppressedAt)
            {
                // Pinned: the fire got heavy again before it could shoot.
                CancelAttack();
                ModeTime = 0;
                notes.Add(new BrainNote(NoteKind.Interrupted, Reaction.Duck, "pinned down while peeking"));
                return;
            }
            TickAttack(s, ref intent, notes);
            intent.Move = MoveKind.Stop;
            intent.Crouch = Attack is not (AttackPhase.Windup or AttackPhase.Strike);
            return;
        }
        if (!world.Covered(s.Position, s.Player, Config.CrouchHeight))
        {
            Resume(s); // flanked: this cover is no use any more
            return;
        }
        if (ModeTime < Config.Reactions.CoverHoldSeconds) return;
        bool settled = Nerve.Suppression < n.SuppressedAt;
        bool calm = Nerve.Suppression < n.CalmAt;
        bool ranged = a.Kind == AttackKind.Volley;
        if (ranged && settled && !s.Passive && !s.Hold && s.SeesPlayer && _cooldown <= 0 && dist <= a.RangeMeters)
        {
            BeginWindup(s, ref intent, notes); // peek and shoot
            intent.Crouch = false;
            return;
        }
        if (calm && (!ranged || s.Passive || s.Hold || ModeTime > 8f || (!s.SeesPlayer && ModeTime > 3f))) Resume(s);
    }

    private void Flee(in Senses s, ref Intent intent)
    {
        var rc = Config.Reactions;
        bool calm = Nerve.Suppression < Config.Nerve.CalmAt;
        if ((ModeTime >= rc.FleeSeconds && calm) || ModeTime >= rc.FleeSeconds * 3)
        {
            Resume(s);
            return;
        }
        if (Num.FlatDistance(s.Position, _goal) < 1f)
        {
            intent.Crouch = true; // nowhere left to run: it cowers
            return;
        }
        intent.Move = MoveKind.Path;
        intent.Target = _goal;
        intent.Speed = Config.Move.RunSpeed * rc.FleeSpeedMultiplier;
        intent.Face = _goal;
    }

    private void BeginWindup(in Senses s, ref Intent intent, List<BrainNote> notes)
    {
        Attack = AttackPhase.Windup;
        AttackTime = 0;
        _aim = s.Player;
        _volleyFired = 0;
        intent.Move = MoveKind.Stop;
        notes.Add(new BrainNote(NoteKind.Windup));
    }

    private void TickAttack(in Senses s, ref Intent intent, List<BrainNote> notes)
    {
        var a = Config.Attack;
        AttackTime += _dt;
        intent.Move = MoveKind.Stop;
        switch (Attack)
        {
            case AttackPhase.Windup:
                intent.Crouch = a.Kind == AttackKind.Lunge; // it coils before it springs
                if (AttackTime <= a.WindupSeconds - a.AimLockSeconds) _aim = s.Player;
                intent.Face = _aim;
                if (AttackTime >= a.WindupSeconds)
                {
                    Attack = AttackPhase.Strike;
                    AttackTime = 0;
                    _volleyFired = 0;
                    _dash = Num.SafeNormalize(Num.Flat(_aim - s.Position), -Vector3.UnitZ);
                    intent.StrikeNow = true;
                    notes.Add(new BrainNote(NoteKind.Strike));
                }
                break;
            case AttackPhase.Strike:
                switch (a.Kind)
                {
                    case AttackKind.Lunge:
                        intent.Move = MoveKind.Dash;
                        intent.Direction = _dash;
                        intent.Speed = a.LungeSpeed;
                        intent.Face = s.Position + _dash;
                        break;
                    case AttackKind.Volley:
                        float gap = a.Shots > 1 ? a.StrikeSeconds / (a.Shots - 1) : 0;
                        if (_volleyFired < a.Shots && AttackTime >= _volleyFired * gap)
                        {
                            intent.VolleyShot = _volleyFired;
                            _volleyFired++;
                        }
                        break;
                    default:
                        intent.Face = _aim;
                        break;
                }
                bool done = a.Kind == AttackKind.Volley ? _volleyFired >= a.Shots : AttackTime >= a.StrikeSeconds;
                if (done)
                {
                    Attack = AttackPhase.Recover;
                    AttackTime = 0;
                }
                break;
            case AttackPhase.Recover:
                if (AttackTime >= a.RecoverSeconds)
                {
                    Attack = AttackPhase.None;
                    AttackTime = 0;
                    _cooldown = a.CooldownSeconds * _rng.Range(0.8f, 1.2f);
                }
                break;
        }
    }

    private void Queue(Reaction r, float now, string cause, Vector3 escape, Vector3 shot)
    {
        if (r == Reaction.None || (int)r < (int)_pending) return;
        var delay = Config.Nerve.ReactionDelaySeconds;
        float due = now + _rng.Range(delay[0], delay[1]);
        _pendingAt = _pending == Reaction.None ? due : MathF.Min(_pendingAt, due);
        _pending = r;
        _pendingCause = cause;
        _pendingEscape = escape;
        _pendingShot = shot;
    }

    private void React(Reaction r, in Senses s, IBrainWorld world, List<BrainNote> notes)
    {
        int current = Rank(Mode), wanted = (int)r;
        bool repeat = r == _lastReactKind && s.Now - _lastReactAt < Config.Nerve.SameReactionCooldownSeconds;
        bool alreadyCovered = r == Reaction.Cover && Mode is Mode.Cover or Mode.InCover && world.Covered(_goal, s.Player, Config.CrouchHeight);
        if (wanted < current || (wanted == current && repeat) || alreadyCovered)
        {
            // Already doing this or something stronger: more fire only keeps it down longer.
            if (Mode is Mode.Duck or Mode.InCover) ModeTime = 0;
            return;
        }
        if (Attack == AttackPhase.Windup && r == Reaction.Flinch && !Config.Reactions.FlinchInterruptsWindup)
        {
            notes.Add(new BrainNote(NoteKind.Shrugged, r, _pendingCause + ", mid-windup"));
            return;
        }
        CancelAttack();
        switch (r)
        {
            case Reaction.Flinch:
                Enter(Mode.Flinch);
                break;
            case Reaction.Duck:
                Enter(Mode.Duck);
                break;
            case Reaction.Cover:
                if (world.FindCover(Id, s.Position, s.Player, Config.Reactions.CoverSearchMeters, Config.CrouchHeight) is { } spot)
                {
                    _goal = spot;
                    Enter(Mode.Cover);
                }
                else
                {
                    r = Reaction.Duck; // nowhere to run: it hits the deck
                    Enter(Mode.Duck);
                }
                break;
            case Reaction.Scatter:
                _dash = ScatterDirection(s);
                Enter(Mode.Scatter);
                break;
            case Reaction.Flee:
                var away = Num.FlatDirection(s.Player, s.Position);
                if (away == Vector3.Zero) away = -Vector3.UnitZ;
                _goal = world.Clamp(s.Position + away * Config.Reactions.FleeMeters);
                Enter(Mode.Flee);
                break;
        }
        LastReaction = r;
        LastCause = _pendingCause;
        _lastReactKind = r;
        _lastReactAt = s.Now;
        ReactionCount++;
        notes.Add(new BrainNote(NoteKind.Reacted, r, _pendingCause));
    }

    /// <summary>Away from the bullet's path, and a little away from the shooter.</summary>
    private Vector3 ScatterDirection(in Senses s)
    {
        var away = Num.FlatDirection(s.Player, s.Position);
        var side = _pendingEscape;
        if (side == Vector3.Zero)
        {
            var shot = Num.SafeNormalize(Num.Flat(_pendingShot), away == Vector3.Zero ? -Vector3.UnitZ : -away);
            side = Num.RightOf(shot) * _rng.Sign();
        }
        return Num.SafeNormalize(side + away * 0.35f, side);
    }

    private void Resume(in Senses s) => Enter(s.Passive || s.Hold ? Mode.Wander : Mode.Approach);

    private void Enter(Mode mode)
    {
        Mode = mode;
        ModeTime = 0;
    }

    private void CancelAttack()
    {
        if (Attack == AttackPhase.None) return;
        Attack = AttackPhase.None;
        AttackTime = 0;
        _cooldown = MathF.Max(_cooldown, Config.Attack.CooldownSeconds * 0.5f);
    }

    private static int Rank(Mode m) => m switch
    {
        Mode.Flinch => 1,
        Mode.Duck => 2,
        Mode.Cover or Mode.InCover => 3,
        Mode.Scatter => 4,
        Mode.Flee => 5,
        Mode.Stagger => 6,
        Mode.Dead => 9,
        _ => 0,
    };
}
