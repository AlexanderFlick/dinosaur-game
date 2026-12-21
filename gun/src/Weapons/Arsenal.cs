using System;
using System.Collections.Generic;
using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Util;
using FpsStudy.Rules.Weapons;
using FpsStudy.Ui;
using NVec = System.Numerics.Vector3;

namespace FpsStudy.Weapons;

/// <summary>One shot's path: from the eye to where it stopped, and the animal it hit (if any).</summary>
public readonly record struct ShotTrace(Vector3 From, Vector3 To, GodotObject? Hit);

/// <summary>What a shot's ray met first.</summary>
public enum Struck { Nothing, Ground, Water, Animal }

/// <summary>Where a shot stopped: how far along its ray, on what, and for an animal which one and which part of it.</summary>
public readonly record struct WorldHit(Struck Kind, float T, Vector3 Normal, GodotObject? Animal, HitPart Part);

/// <summary>
/// The player's guns. Every drawn frame it feeds the input to the held <see cref="Gun"/> (the rules), and turns what
/// the gun did into a shot: rays from the eye through the spread cone, damage, near misses for every enemy the shot
/// passed, and the feedback (sound, flash, tracer, kick, recoil, markers). Firing per drawn frame, from the drawn
/// eye, keeps what you see and what you hit the same. What the rays meet is the game's to say (<see cref="Main.Trace"/>):
/// its ground, trunks and rocks, its water, its animals.
/// </summary>
public partial class Arsenal : Node
{
    public Recoil Recoil { get; } = new();
    public Spread Spread { get; } = new();
    /// <summary>How aimed in the gun counts as (0 to 1, linear over ads.inSeconds): accuracy, recoil, speed and sensitivity follow it.</summary>
    public float AdsBlend { get; private set; }
    /// <summary>How far the drawn gun is on its way to the eye (eased, and it seats on arrival): the gun's pose and the zoom follow it.</summary>
    public AimMotion Aiming { get; } = new();
    public bool WantsAim { get; private set; }
    /// <summary>The cone the next shot lands in (degrees), for the crosshair.</summary>
    public float CurrentSpread { get; private set; }
    public Gun Gun => _guns[_held];
    public WeaponConfig Weapon => Gun.Config;
    public float SensitivityScale => Mathf.Lerp(1f, Weapon.Ads.SensitivityMultiplier, AdsBlend);

    /// <summary>Proofs: no spread and no recoil, so a shot goes exactly where it is aimed.</summary>
    public bool Steady { get; set; }
    /// <summary>Proofs and shot runs: this frame's input instead of the mouse.</summary>
    public GunInput? Script { get; set; }
    public bool ScriptAim { get; set; }

    public event Action<GunEvent>? Fired;
    public event Action<GunEvent>? Event;

    private readonly List<Gun> _guns = new();
    private readonly List<GunEvent> _events = new();
    private readonly List<(float X, float Y)> _pellets = new();
    private readonly List<ShotTrace> _traces = new();
    private readonly Rng _rng = new(1234);
    private int _held, _shotCount;

    public override void _Ready()
    {
        // After the eye is placed (-100), before the gun view (-90) and the effects: a shot's flash, kick and tracer
        // show on the very frame it fires, not one frame late.
        ProcessPriority = -95;
        foreach (var id in Main.I.D.Weapons.Loadout) _guns.Add(new Gun(Main.I.D.Weapons.Weapons[id]));
    }

    public void Retune(WeaponsFile weapons)
    {
        for (int i = 0; i < _guns.Count && i < weapons.Loadout.Count; i++)
            if (weapons.Weapons.TryGetValue(weapons.Loadout[i], out var w)) _guns[i].Retune(w);
    }

    public Stance Stance()
    {
        var p = Main.I.Player;
        return new Stance(AdsBlend, p.SpeedFraction, !p.Grounded, p.Crouching);
    }

    public override void _Process(double delta)
    {
        float dt = (float)delta;
        var p = Main.I.Player;
        bool control = !p.Down && !p.Locked && Main.I.MouseCaptured && !Main.I.JustResumed;
        var input = Script ?? (control
            ? new GunInput
            {
                TriggerHeld = Input.IsActionPressed(Keys.Fire),
                TriggerPressed = Input.IsActionJustPressed(Keys.Fire),
                ReloadPressed = Input.IsActionJustPressed(Keys.Reload),
            }
            : default);
        input.Sprinting = p.Sprinting;
        Script = null;
        if (control) PickWeapon();

        bool canAim = Gun.Phase is GunPhase.Ready or GunPhase.Raising;
        bool wasAiming = WantsAim;
        WantsAim = canAim && (ScriptAim || (control && Input.IsActionPressed(Keys.Aim)));
        var ads = Weapon.Ads;
        AdsBlend = Num.MoveToward(AdsBlend, WantsAim ? 1 : 0, dt / Mathf.Max(0.01f, WantsAim ? ads.InSeconds : ads.OutSeconds));
        Aiming.Tick(WantsAim, ads.InSeconds, ads.OutSeconds, Weapon.View.Aim, dt);
        AimSounds(wasAiming);

        _events.Clear();
        Gun.Tick(dt, input, _events);
        Recoil.Tick(Weapon.Recoil, dt);
        Spread.Tick(Weapon.Spread, dt);
        CurrentSpread = Steady ? 0 : Spread.Current(Weapon.Spread, Stance());
        foreach (var e in _events) Handle(e);
    }

    private void PickWeapon()
    {
        int want = _held;
        for (int n = 1; n <= _guns.Count; n++)
            if (Input.IsActionJustPressed(Keys.Slot(n))) want = n - 1;
        bool up = Input.IsActionJustPressed(Keys.PrevWeapon), down = Input.IsActionJustPressed(Keys.NextWeapon);
        if (WantsAim)
        {
            // Aimed in, the wheel works the sight's brightness buttons instead.
            if (up) Main.I.StepReticle(1);
            if (down) Main.I.StepReticle(-1);
        }
        else
        {
            if (down) want = (_held + 1) % _guns.Count;
            if (up) want = (_held + _guns.Count - 1) % _guns.Count;
        }
        if (want != _held) Swap(want);
    }

    public void Swap(int index)
    {
        if (index == _held || index < 0 || index >= _guns.Count) return;
        _held = index;
        _events.Clear();
        Gun.Raise(_events);
        Recoil.Reset();
        Spread.Reset();
        Main.I.Sfx.Play(Weapon.Sounds.Raise);
        Main.I.GunView.Swapped();
        Log.Line("Gun", $"Swapped to the {Weapon.Name}.");
    }

    private void Handle(GunEvent e)
    {
        var s = Weapon.Sounds;
        var sfx = Main.I.Sfx;
        bool mech = Main.I.On(FeelLayer.MechSounds);
        switch (e.Kind)
        {
            case GunEventKind.Fired:
                Shoot(e);
                break;
            case GunEventKind.DryFire:
                sfx.Play(s.Dry);
                Log.Line("Gun", "Click: empty.");
                break;
            case GunEventKind.Cycled:
                if (mech) sfx.Play(s.Cycle);
                break;
            case GunEventKind.ReloadStarted:
                Log.Line("Gun", $"{Weapon.Name}: {e.Reload.ToString().ToLowerInvariant()} reload with {e.Rounds} left.");
                break;
            case GunEventKind.MagOut:
                if (mech) sfx.Play(s.MagOut);
                Main.I.GunView.MagDropped();
                break;
            case GunEventKind.MagIn:
                if (mech) sfx.Play(s.MagIn);
                Main.I.GunView.MagSeated();
                break;
            case GunEventKind.ShellIn:
                if (mech) sfx.Play(s.ShellIn);
                break;
            case GunEventKind.BoltClosed:
                if (mech) sfx.Play(s.Bolt);
                Main.I.GunView.BoltClosed();
                break;
            case GunEventKind.ReloadFinished:
                Log.Line("Gun", $"{Weapon.Name}: reloaded, {e.Rounds} rounds.");
                break;
            case GunEventKind.ReloadCancelled:
                Log.Line("Gun", $"{Weapon.Name}: reload cancelled with {e.Rounds} rounds.");
                break;
        }
        Event?.Invoke(e);
    }

    private void Shoot(GunEvent e)
    {
        var m = Main.I;
        var p = m.Player;
        var eye = p.Eye;
        var w = Weapon;
        _shotCount++;

        // The shot's centre line inside the spread cone, then each pellet around it.
        float cone = Steady ? 0 : Spread.ForShot(w.Spread, Stance(), e.ShotIndex);
        var basis = eye.AimBasis.Orthonormalized();
        var center = Aim.InCone((-basis.Z).ToNum(), basis.X.ToNum(), basis.Y.ToNum(), cone, _rng);
        var right = NVec.Normalize(NVec.Cross(center, basis.Y.ToNum()));
        var up = NVec.Cross(right, center);
        Aim.Pellets(w.Fire.Pellets, w.Spread.PelletSpreadDegrees, w.Spread.PelletPatternFixed, _rng, _pellets);

        var origin = eye.AimOrigin;
        var muzzle = m.GunView.MuzzleInWorld();
        // What this shot shows in flight: the trace (an arc and a wake the wind carries), the plain tracer, or nothing.
        bool shows = w.View.TracerEvery > 0 && _shotCount % w.View.TracerEvery == 0;
        var flight = !shows ? Flight.None
            : w.View.Trace.Enabled && m.On(FeelLayer.Trace) ? Flight.Trace
            : m.On(FeelLayer.Tracers) ? Flight.Tracer : Flight.None;
        _traces.Clear();
        var result = new ShotResult();
        foreach (var (x, y) in _pellets)
        {
            var dir = (w.Fire.Pellets > 1 && !Steady ? Aim.Offset(center, right, up, x, y) : center).ToGodot();
            Trace(origin, dir, w, muzzle, flight, ref result);
        }
        m.Animals.ShotPassed(_traces, w.Threat);
        m.ShotPassed(_traces);
        m.Stats.Shots++;
        m.Stats.Bullets += _pellets.Count;

        // What the player feels and hears.
        m.Sfx.Play(w.Sounds.Shot);
        if (e.LowAmmo && m.On(FeelLayer.LowAmmoTick))
            m.Sfx.Play(w.Sounds.LowAmmo, 0, 1f + 0.06f * (w.Ammo.LowAmmoAt - e.Rounds)); // rises as the magazine empties
        if (w.View.EjectShells && m.On(FeelLayer.Shells)) m.Sfx.PlayLater(w.Sounds.Shell, _rng.Range(0.32f, 0.5f), -4);
        m.GunView.Fired(e);
        eye.Kick(w.View, Aiming.Progress);
        if (m.On(FeelLayer.MuzzleLight)) m.Fx.MuzzleLight(muzzle, w.View.MuzzleLightEnergy);
        if (result.AnyHit) m.Hud.Marker(result.Kill ? HitKind.Kill : result.Head ? HitKind.Head : HitKind.Body);
        if (result.AnyHit && m.On(FeelLayer.HitSounds))
            m.Sfx.Play(result.Head ? "hit_head" : "hit_body", result.Kill ? -3 : 0);
        if (result.Kill && m.On(FeelLayer.KillSounds)) m.Sfx.Play("kill");

        // Recoil lands after the shot: this shot went where the player aimed.
        if (!Steady)
        {
            var (pitch, yaw) = Recoil.Kick(w.Recoil, e.ShotIndex, AdsBlend, p.Crouching, _rng);
            p.Pitch = Mathf.Clamp(p.Pitch + pitch, -88f, 88f);
            p.Yaw -= yaw;
        }
        Spread.OnShot(w.Spread);
        Fired?.Invoke(e);
    }

    /// <summary>Cloth as the gun comes up or goes down, and the stock meeting the cheek when it arrives (as hard as it came).</summary>
    private void AimSounds(bool wasAiming)
    {
        var m = Main.I;
        if (!m.On(FeelLayer.AimSounds)) return;
        var s = Weapon.Sounds;
        if (WantsAim && !wasAiming && Aiming.Progress < 0.9f) m.Sfx.Play(s.AimIn);
        else if (!WantsAim && wasAiming && Aiming.Progress > 0.3f) m.Sfx.Play(s.AimOut);
        if (Aiming.Seated > 0) m.Sfx.Play(s.AimSeat, Mathf.LinearToDb(Mathf.Lerp(0.4f, 1f, Aiming.Seated)));
    }

    private struct ShotResult
    {
        public bool AnyHit, Head, Kill;
    }

    private enum Flight { None, Tracer, Trace }

    private void Trace(Vector3 origin, Vector3 dir, WeaponConfig w, Vector3 muzzle, Flight flight, ref ShotResult result)
    {
        var m = Main.I;
        float range = w.Damage.RangeMeters;
        var hit = m.Trace(origin, dir, range);
        float t = hit.T;
        var end = origin + dir * t;
        // What it throws up, its mark and its sound wait for the visible round to get there; then the sound has to come back.
        var impact = m.D.Feel.Impact;
        float arrives = impact.WaitForRound ? (end - muzzle).Length() / Mathf.Max(1f, w.View.TracerSpeed) : 0;
        float heard = arrives + (impact.SoundMetersPerSecond > 0 ? t / impact.SoundMetersPerSecond : 0);
        switch (hit.Kind)
        {
            case Struck.Animal:
                float damage = DamageModel.Amount(w.Damage, m.Animals.Parts(hit.Animal), hit.Part, t);
                bool killed = m.Hurt(hit.Animal!, damage, hit.Part, origin, end, dir, out float dealt);
                result.AnyHit = true;
                result.Head |= hit.Part == HitPart.Head;
                result.Kill |= killed;
                m.Stats.Hits++;
                m.Stats.DamageDealt += dealt;
                if (hit.Part == HitPart.Head) m.Stats.Headshots++;
                break;
            case Struck.Ground:
                m.Fx.Impact(end, hit.Normal, dir, delay: arrives);
                if (m.On(FeelLayer.Impacts)) m.Sfx.PlayAtLater("impact", end, heard, -3);
                break;
            case Struck.Water:
                m.Splash(end, arrives);
                break;
        }
        _traces.Add(new ShotTrace(origin, end, hit.Animal));
        if (flight == Flight.Trace) m.Fx.Traces.Fire(muzzle, end, w.View, m.On(FeelLayer.Tracers) ? w.View.Trace.HeadGlow : 0);
        else if (flight == Flight.Tracer) m.Fx.Tracer(muzzle, end, w.View);
    }
}
