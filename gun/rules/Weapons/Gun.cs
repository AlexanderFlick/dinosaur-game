using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Weapons;

public enum GunPhase { Ready, Reloading, Lowered, Raising }

public enum ReloadKind { None, Tactical, Empty }

public enum GunEventKind { Fired, DryFire, Cycled, ReloadStarted, MagOut, MagIn, ShellIn, BoltClosed, ReloadFinished, ReloadCancelled, Raised }

/// <summary>Something the gun did this tick. <see cref="Rounds"/> is the count after it.</summary>
public readonly record struct GunEvent(GunEventKind Kind, int ShotIndex = 0, ReloadKind Reload = ReloadKind.None, int Rounds = 0, bool LowAmmo = false);

/// <summary>What the player is doing with the gun this tick.</summary>
public struct GunInput
{
    public bool TriggerHeld;
    /// <summary>The trigger went down this tick.</summary>
    public bool TriggerPressed;
    public bool ReloadPressed;
    /// <summary>A reload to watch (the Esc menu's Try it): it starts even with a full magazine, swapping it for another full one.</summary>
    public bool ReloadEvenIfFull;
    public bool Sprinting;
}

/// <summary>
/// One gun's state machine: the trigger (auto, semi, burst, with a short input buffer), the magazine, the reload with
/// its stages (tactical or empty for magazines, shell by shell for pumps), reload cancels, sprint-to-fire and swaps.
/// It only decides; it reports what happened as <see cref="GunEvent"/>s for the view, the sounds and the shots.
/// </summary>
public sealed class Gun
{
    private enum ShellStep { Open, Insert, Close }

    public WeaponConfig Config { get; private set; }
    public int Rounds { get; private set; }
    /// <summary>-1 when the reserve is endless.</summary>
    public int Reserve { get; private set; }
    public GunPhase Phase { get; private set; } = GunPhase.Ready;
    public ReloadKind Reload { get; private set; }
    public float ReloadElapsed { get; private set; }
    /// <summary>The whole reload (for a per-shell reload, the estimate when it started).</summary>
    public float ReloadDuration { get; private set; }
    /// <summary>A magazine reload is past the point where the new rounds count (a per-shell reload once a shell is in).</summary>
    public bool ReloadCommitted { get; private set; }
    /// <summary>Shots in the current spray, 0 for the first.</summary>
    public int ShotIndex { get; private set; }
    public float SinceShot { get; private set; } = float.PositiveInfinity;
    /// <summary>The last round was fired from a magazine gun: the bolt stays back until a reload closes it.</summary>
    public bool BoltOpen { get; private set; }

    private float _cooldown, _raiseLeft, _raiseTotal, _buffer, _cycleLeft = -1, _autoReloadLeft = -1;
    private int _burstLeft;
    private bool _wasFiring, _magOutDone, _magInDone, _boltDone, _startedEmpty;
    private ShellStep _shellStep;
    private float _stepLeft;

    public Gun(WeaponConfig config)
    {
        Config = config;
        Rounds = config.Ammo.Magazine;
        Reserve = config.Ammo.Reserve;
    }

    public int Capacity => Config.Ammo.Magazine;
    public bool Endless => Config.Ammo.Reserve < 0;
    public bool HasReserve => Endless || Reserve > 0;
    public bool CanReload => Phase != GunPhase.Reloading && Rounds < Capacity && HasReserve;
    public float ReloadFraction => Phase == GunPhase.Reloading && ReloadDuration > 0 ? Num.Clamp01(ReloadElapsed / ReloadDuration) : 0;
    public float RaiseProgress => Phase != GunPhase.Raising || _raiseTotal <= 0 ? 1 : Num.Clamp01(1 - _raiseLeft / _raiseTotal);
    public bool StartedEmpty => _startedEmpty;

    /// <summary>New numbers from a data reload: the state carries over where it can.</summary>
    public void Retune(WeaponConfig config)
    {
        Config = config;
        Rounds = Math.Min(Rounds, config.Ammo.Magazine + (config.Ammo.Chamber ? 1 : 0));
        if (config.Ammo.Reserve < 0) Reserve = -1;
        else if (Reserve < 0) Reserve = config.Ammo.Reserve;
    }

    /// <summary>Full magazine, fresh reserve, bolt closed (a restart or a proof).</summary>
    public void Refill()
    {
        Rounds = Capacity;
        Reserve = Config.Ammo.Reserve;
        BoltOpen = false;
        Phase = GunPhase.Ready;
        Reload = ReloadKind.None;
        _autoReloadLeft = -1;
    }

    /// <summary>This gun was just swapped to: it comes up over its raise time. A reload in progress is lost.</summary>
    public void Raise(List<GunEvent> events)
    {
        if (Phase == GunPhase.Reloading) Cancel(events);
        Phase = GunPhase.Raising;
        _raiseTotal = _raiseLeft = Config.Fire.RaiseSeconds;
        _burstLeft = 0;
        _buffer = 0;
        if (_raiseLeft <= 0) Phase = GunPhase.Ready;
    }

    public void Tick(float dt, in GunInput input, List<GunEvent> events)
    {
        SinceShot += dt;
        _cooldown -= dt;
        if (_buffer > 0) _buffer -= dt;

        TickCycle(dt, events);
        TickRaise(dt, events);
        TickSprint(input);

        if (input.TriggerPressed) BufferPress();
        if (input.ReloadPressed && (CanReload || input.ReloadEvenIfFull && Phase != GunPhase.Reloading && HasReserve)) StartReload(events);
        if (Phase == GunPhase.Reloading)
        {
            if (input.TriggerPressed) InterruptReload(events);
            if (Phase == GunPhase.Reloading) TickReload(dt, events);
        }

        TickTrigger(input, events);
        TickAutoReload(dt, events);
    }

    private void BufferPress()
    {
        // A press is kept for a moment, and for as long as the gun is coming up, so no tap is eaten.
        float wait = Phase switch
        {
            GunPhase.Lowered => Config.Fire.SprintToFireSeconds,
            GunPhase.Raising => _raiseLeft,
            _ => Math.Max(0, _cooldown),
        };
        _buffer = Math.Max(_buffer, Config.Fire.InputBufferSeconds + wait);
    }

    private void TickCycle(float dt, List<GunEvent> events)
    {
        if (_cycleLeft < 0) return;
        _cycleLeft -= dt;
        if (_cycleLeft > 0) return;
        _cycleLeft = -1;
        events.Add(new GunEvent(GunEventKind.Cycled, Rounds: Rounds));
    }

    private void TickRaise(float dt, List<GunEvent> events)
    {
        if (Phase != GunPhase.Raising) return;
        _raiseLeft -= dt;
        if (_raiseLeft > 0) return;
        _raiseLeft = 0;
        Phase = GunPhase.Ready;
        events.Add(new GunEvent(GunEventKind.Raised, Rounds: Rounds));
    }

    private void TickSprint(in GunInput input)
    {
        if (input.Sprinting)
        {
            if (Phase is GunPhase.Ready or GunPhase.Raising)
            {
                Phase = GunPhase.Lowered;
                _burstLeft = 0;
            }
        }
        else if (Phase == GunPhase.Lowered)
        {
            Phase = GunPhase.Raising;
            _raiseTotal = _raiseLeft = Config.Fire.SprintToFireSeconds;
            if (_raiseLeft <= 0) Phase = GunPhase.Ready;
        }
    }

    private void TickTrigger(in GunInput input, List<GunEvent> events)
    {
        if (Phase != GunPhase.Ready)
        {
            _wasFiring = false;
            return;
        }
        var fire = Config.Fire;
        bool wants = fire.Mode switch
        {
            FireMode.Auto => input.TriggerHeld || _buffer > 0,
            FireMode.Burst => _burstLeft > 0 || _buffer > 0,
            _ => _buffer > 0,
        };
        if (!wants)
        {
            if (_cooldown < 0) _cooldown = 0;
            _wasFiring = false;
            return;
        }
        // The first shot of a pull times the next one from now, not from a tick that already passed.
        if (!_wasFiring && _cooldown < 0) _cooldown = 0;
        _wasFiring = true;

        // A shot is due when the cooldown has run out (to a tenth of a millisecond, so float error never slips a tick).
        for (int shots = 0; _cooldown <= 1e-4f && shots < 4; shots++)
        {
            if (Rounds <= 0)
            {
                if (_buffer > 0)
                {
                    events.Add(new GunEvent(GunEventKind.DryFire, Rounds: 0));
                    _buffer = 0;
                    _burstLeft = 0;
                    if (Config.Reload.AutoReload && CanReload) StartReload(events);
                }
                _cooldown = 0;
                return;
            }
            if (fire.Mode == FireMode.Burst && _burstLeft <= 0) _burstLeft = fire.BurstCount;
            Fire(events);
            _buffer = 0;
            if (fire.Mode == FireMode.Semi) break;
            if (fire.Mode == FireMode.Burst)
            {
                _burstLeft--;
                if (_burstLeft <= 0)
                {
                    _cooldown += fire.BurstGapSeconds;
                    break;
                }
            }
            else if (!input.TriggerHeld) break;
        }
    }

    private void Fire(List<GunEvent> events)
    {
        Rounds--;
        ShotIndex = SinceShot > Config.Recoil.ResetSeconds ? 0 : ShotIndex + 1;
        SinceShot = 0;
        _cooldown += Config.Fire.IntervalSeconds;
        if (Config.Fire.CycleSeconds > 0 && Rounds > 0) _cycleLeft = Config.Fire.CycleSeconds;
        if (Rounds == 0)
        {
            BoltOpen = Config.Reload.Style == ReloadStyle.Magazine;
            if (Config.Reload.AutoReload) _autoReloadLeft = Config.Reload.AutoReloadDelaySeconds;
        }
        bool low = Rounds > 0 && Rounds <= Config.Ammo.LowAmmoAt;
        events.Add(new GunEvent(GunEventKind.Fired, ShotIndex, Rounds: Rounds, LowAmmo: low));
    }

    private void TickAutoReload(float dt, List<GunEvent> events)
    {
        if (_autoReloadLeft < 0) return;
        _autoReloadLeft -= dt;
        if (_autoReloadLeft > 0) return;
        _autoReloadLeft = -1;
        if (Rounds == 0 && CanReload && (Phase is GunPhase.Ready or GunPhase.Lowered)) StartReload(events);
    }

    private void StartReload(List<GunEvent> events)
    {
        var r = Config.Reload;
        Reload = Rounds > 0 ? ReloadKind.Tactical : ReloadKind.Empty;
        Phase = GunPhase.Reloading;
        ReloadElapsed = 0;
        ReloadCommitted = false;
        _magOutDone = _magInDone = _boltDone = false;
        _burstLeft = 0;
        _autoReloadLeft = -1;
        _cycleLeft = -1;
        _startedEmpty = Rounds == 0;
        if (r.Style == ReloadStyle.Magazine)
        {
            ReloadDuration = Reload == ReloadKind.Tactical ? r.TacticalSeconds : r.EmptySeconds;
        }
        else
        {
            _shellStep = ShellStep.Open;
            _stepLeft = r.OpenSeconds;
            ReloadDuration = r.OpenSeconds + ShellsToLoad() * r.ShellSeconds + (_startedEmpty ? r.EmptyCloseSeconds : r.CloseSeconds);
        }
        events.Add(new GunEvent(GunEventKind.ReloadStarted, Reload: Reload, Rounds: Rounds));
    }

    private int ShellsToLoad()
    {
        int need = Math.Max(0, Capacity - Rounds);
        return Endless ? need : Math.Min(need, Reserve);
    }

    private void TickReload(float dt, List<GunEvent> events)
    {
        var r = Config.Reload;
        ReloadElapsed += dt;
        if (r.Style == ReloadStyle.Magazine)
        {
            float f = ReloadElapsed / ReloadDuration;
            if (!_magOutDone && f >= r.MagOutAt)
            {
                // The release drops the old magazine free (nobody keeps it): its rounds fall with it, and only the
                // chambered round is left to fire if the reload is cut short now.
                _magOutDone = true;
                if (Reload == ReloadKind.Tactical) Rounds = Config.Ammo.Chamber ? Math.Min(Rounds, 1) : 0;
                events.Add(new GunEvent(GunEventKind.MagOut, Reload: Reload, Rounds: Rounds));
            }
            if (!_magInDone && f >= r.MagInAt) MagIn(events);
            if (Reload == ReloadKind.Empty && !_boltDone && f >= r.BoltAt) CloseBolt(events);
            if (f >= 1) Finish(events);
            return;
        }

        _stepLeft -= dt;
        for (int guard = 0; _stepLeft <= 0 && Phase == GunPhase.Reloading && guard < 16; guard++)
        {
            switch (_shellStep)
            {
                case ShellStep.Open:
                    if (ShellsToLoad() > 0)
                    {
                        _shellStep = ShellStep.Insert;
                        _stepLeft += r.ShellSeconds;
                    }
                    else BeginClose(r);
                    break;
                case ShellStep.Insert:
                    Rounds++;
                    if (!Endless) Reserve--;
                    ReloadCommitted = true;
                    events.Add(new GunEvent(GunEventKind.ShellIn, Reload: Reload, Rounds: Rounds));
                    if (ShellsToLoad() > 0) _stepLeft += r.ShellSeconds;
                    else BeginClose(r);
                    break;
                case ShellStep.Close:
                    if (_startedEmpty) CloseBolt(events);
                    Finish(events);
                    break;
            }
        }
    }

    private void BeginClose(ReloadConfig r)
    {
        _shellStep = ShellStep.Close;
        _stepLeft += _startedEmpty ? r.EmptyCloseSeconds : r.CloseSeconds;
    }

    private void MagIn(List<GunEvent> events)
    {
        _magInDone = true;
        int want = Reload == ReloadKind.Tactical && Config.Ammo.Chamber ? Capacity + 1 : Capacity;
        int need = Math.Max(0, want - Rounds);
        int take = Endless ? need : Math.Min(need, Reserve);
        Rounds += take;
        if (!Endless) Reserve -= take;
        ReloadCommitted = true;
        events.Add(new GunEvent(GunEventKind.MagIn, Reload: Reload, Rounds: Rounds));
    }

    private void CloseBolt(List<GunEvent> events)
    {
        _boltDone = true;
        BoltOpen = false;
        events.Add(new GunEvent(GunEventKind.BoltClosed, Reload: Reload, Rounds: Rounds));
    }

    /// <summary>The trigger during a reload: past the commit point the rest is skipped; before it, a gun with rounds stops reloading.</summary>
    private void InterruptReload(List<GunEvent> events)
    {
        if (Rounds <= 0 && !ReloadCommitted) return;
        if (Config.Reload.Style == ReloadStyle.Magazine && ReloadCommitted)
        {
            Finish(events);
            return;
        }
        if (!Config.Reload.FireCancels) return;
        Cancel(events);
        _cooldown = Math.Max(_cooldown, Config.Reload.CancelToFireSeconds);
        BufferPress();
    }

    private void Finish(List<GunEvent> events)
    {
        if (Config.Reload.Style == ReloadStyle.Magazine)
        {
            if (!_magInDone) MagIn(events);
            if (Reload == ReloadKind.Empty && !_boltDone) CloseBolt(events);
        }
        var kind = Reload;
        Phase = GunPhase.Ready;
        Reload = ReloadKind.None;
        events.Add(new GunEvent(GunEventKind.ReloadFinished, Reload: kind, Rounds: Rounds));
    }

    private void Cancel(List<GunEvent> events)
    {
        var kind = Reload;
        // A pump started empty must still chamber a shell before it can fire.
        if (Config.Reload.Style == ReloadStyle.PerShell && _startedEmpty && Rounds > 0 && !_boltDone) CloseBolt(events);
        Phase = GunPhase.Ready;
        Reload = ReloadKind.None;
        events.Add(new GunEvent(GunEventKind.ReloadCancelled, Reload: kind, Rounds: Rounds));
    }
}
