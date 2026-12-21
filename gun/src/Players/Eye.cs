using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Feel;
using FpsStudy.Rules.Util;
using FpsStudy.Rules.Weapons;
using FpsStudy.Weapons;
using NVec = System.Numerics.Vector3;

namespace FpsStudy.Players;

/// <summary>
/// The player's view, placed every drawn frame before anything else reads it: where the body is drawn (between
/// physics steps), at eye height, turned by the mouse aim plus recoil. Shots leave from <see cref="AimOrigin"/> along
/// <see cref="AimBasis"/>; on top of that the camera carries what is only felt: the punch of each shot, shake, the
/// landing dip, the head's bobs in a reload (the flick, the seat), the walk bob and the field of view (aim in, sprint, a shot's FOV punch).
/// </summary>
public partial class Eye : Camera3D
{
    public Vector3 AimOrigin { get; private set; }
    public Basis AimBasis { get; private set; } = Basis.Identity;
    public Vector3 AimForward => -AimBasis.Z;
    /// <summary>A fixed field of view for scripted pictures (the shots' sight-picture mockups); null in play.</summary>
    public float? FovOverride { get; set; }
    /// <summary>Eye height above the feet (crouch eased in).</summary>
    public float Height { get; private set; } = 1.6f;

    private Pawn _player = null!;
    private Spring3 _punch, _dip;
    private float _look;
    /// <summary>The head's bobs in the reload: as the new magazine seats (view.reload.headDip*), and with the flick (flickHead*).</summary>
    private HeadBob _seatBob, _flickBob;

    /// <summary>How far the view looks down at the reload's work now (degrees): the gun view holds the gun where the body has it meanwhile.</summary>
    public float LookDownDegrees => _look;
    /// <summary>How far the head is bobbed down now, as a magazine seats (metres, negative down; for the proof).</summary>
    public float HeadDip => _seatBob.Offset.Y;
    /// <summary>Where the flick has the head now (metres: right, up, back; degrees: pitch up, turn left, lean left; for the proof).</summary>
    public (NVec Meters, NVec Degrees) FlickHead => (_flickBob.Offset, _flickBob.Turn);
    private readonly Shake _shake = new();
    private readonly Rng _rng = new(31);
    private float _crouch, _bobPhase, _fovPunch, _sprintFov;

    public override void _Ready()
    {
        _player = GetParent<Pawn>();
        TopLevel = true;
        PhysicsInterpolationMode = PhysicsInterpolationModeEnum.Off;
        ProcessPriority = -100;
        Near = 0.03f;
        Far = 1600f; // this game's skyline is far off
        CullMask = 0xFFFFF & ~GunView.RenderBit;
        Fov = Main.I.D.Player.FovDegrees;
        Height = Main.I.D.Player.EyeHeight;
        Current = true;
    }

    /// <summary>A shot's camera feedback (the punch and shake are visual: the aim does not move), softer aimed in.</summary>
    public void Kick(ViewConfig v, float aimed)
    {
        float k = Mathf.Lerp(1f, v.AimedPunch, aimed), shake = Mathf.Lerp(1f, v.AimedShake, aimed);
        if (Main.I.On(FeelLayer.CameraPunch)) _punch.Kick(new NVec(v.PunchPitchDegrees * k, 0, _rng.Signed() * v.PunchRollDegrees * k), NVec.Zero);
        if (Main.I.On(FeelLayer.Shake)) _shake.Add(v.ShakeTrauma * shake);
        if (Main.I.On(FeelLayer.FovPunch)) _fovPunch += v.FovPunchDegrees * k;
    }

    /// <summary>A small nudge of the view (degrees: pitch, yaw, roll), as a reload's beats give it; visual only.</summary>
    public void Nudge(NVec degrees) => _punch.Kick(degrees, NVec.Zero);

    /// <summary>
    /// The new magazine seated: the head bobs down view.reload.headDipMeters, nodding down headDipDegrees with it, and
    /// springs back: through rest after headDipSeconds, past it by headDipBounce of the bob (visual only: the aim does
    /// not move).
    /// </summary>
    public void SeatDip(ReloadViewConfig r)
    {
        if (!Main.I.On(FeelLayer.ReloadHeadDip) || (r.HeadDipMeters <= 0 && r.HeadDipDegrees == 0)) return;
        _seatBob.Kick(new NVec(0, -r.HeadDipMeters, 0), new NVec(-r.HeadDipDegrees, 0, 0), r.HeadDipSeconds, r.HeadDipBounce);
    }

    /// <summary>
    /// The hand snaps the gun into the flick: the head goes with it, out to view.reload.flickHeadMeters and
    /// flickHeadDegrees, and springs back (visual only: the aim does not move).
    /// </summary>
    public void FlickDip(ReloadViewConfig r)
    {
        if (!Main.I.On(FeelLayer.ReloadHeadDip)) return;
        var meters = new NVec(r.FlickHeadMeters[0], r.FlickHeadMeters[1], r.FlickHeadMeters[2]);
        var degrees = new NVec(r.FlickHeadDegrees[0], r.FlickHeadDegrees[1], r.FlickHeadDegrees[2]);
        if (meters == NVec.Zero && degrees == NVec.Zero) return;
        _flickBob.Kick(meters, degrees, r.FlickHeadSeconds, r.FlickHeadBounce);
    }

    public void AddShake(float trauma)
    {
        if (Main.I.On(FeelLayer.Shake)) _shake.Add(trauma);
    }

    /// <summary>Taking a hit: the view snaps away from the hit.</summary>
    public void Hit(float damage, Vector3 from)
    {
        var feel = Main.I.D.Feel.Damage;
        var local = GlobalTransform.Basis.Inverse() * (from - GlobalPosition);
        float side = local.X >= 0 ? -1 : 1;
        float k = Mathf.Clamp(damage / 20f, 0.4f, 2f);
        if (Main.I.On(FeelLayer.CameraPunch)) _punch.Kick(new NVec(feel.PunchDegrees * 0.5f * k, side * feel.PunchDegrees * 0.6f * k, side * feel.PunchDegrees * k), NVec.Zero);
        AddShake(feel.ShakeTrauma * k);
    }

    public void Land(float fallSpeed)
    {
        var p = Main.I.D.Player;
        if (fallSpeed < 2f) return;
        _dip.Kick(new NVec(0, -Mathf.Min(p.LandingDipMaxMeters, fallSpeed * p.LandingDipPerSpeed), 0), NVec.Zero);
    }

    public override void _Process(double delta)
    {
        float dt = (float)delta;
        var d = Main.I.D;
        var p = d.Player;
        var arsenal = Main.I.Arsenal;
        var body = _player.Body.GetGlobalTransformInterpolated().Origin;

        _crouch = Num.Damp(_crouch, _player.Crouching ? 1 : 0, p.CrouchSeconds, dt);
        Height = Mathf.Lerp(p.EyeHeight, p.CrouchEyeHeight, _crouch);

        var recoil = arsenal.Recoil;
        float yaw = _player.Yaw - recoil.Yaw, pitch = Mathf.Clamp(_player.Pitch + recoil.Pitch, -89f, 89f);
        AimBasis = new Basis(Vector3.Up, Mathf.DegToRad(yaw)) * new Basis(Vector3.Right, Mathf.DegToRad(pitch));
        // Dead, the view sinks to the ground (this game's own; the lab only goes "down").
        AimOrigin = body + Vector3.Up * Mathf.Lerp(Height, 0.25f, _player.Slump);

        _punch.Step(NVec.Zero, d.Feel.Punch.Stiffness, d.Feel.Punch.Damping, dt);
        _dip.Step(NVec.Zero, 140f, 17f, dt);
        _seatBob.Step(dt);
        _flickBob.Step(dt);
        var headTurn = _seatBob.Turn + _flickBob.Turn;
        var headMove = _seatBob.Offset + _flickBob.Offset;
        var shake = _shake.Tick(d.Feel.Shake, dt);

        if (_player.Grounded && _player.SpeedFraction > 0.1f) _bobPhase += dt * (6.5f + 3f * Mathf.Min(_player.SpeedFraction, 1.6f));
        float bob = Mathf.Sin(_bobPhase * 2f) * p.BobMeters * Mathf.Min(_player.SpeedFraction, 1.5f) * (1f - 0.8f * arsenal.Aiming.Progress);

        // Aiming in, the head settles onto the stock with the gun's seat: the view dips and comes back (the aim does not move).
        float seat = Main.I.On(FeelLayer.AimSeat) ? -arsenal.Weapon.View.Aim.SeatViewDegrees * arsenal.Aiming.Sink : 0;
        // Reloading a magazine, the head dips to watch the work, following the gun into its working pose (the aim does
        // not move); a reload cut short brings it straight back up.
        var gun = arsenal.Gun;
        bool working = gun.Phase == GunPhase.Reloading && arsenal.Weapon.Reload.Style == ReloadStyle.Magazine && Main.I.On(FeelLayer.ReloadLook);
        _look = Num.Damp(_look, working ? arsenal.Weapon.View.Reload.LookDownDegrees * ReloadClip.Lift(gun.ReloadFraction, arsenal.Weapon.Reload, arsenal.Weapon.View.Reload) : 0, 0.05f, dt);
        var feel = new Vector3(Mathf.DegToRad(_punch.Value.X + shake.X + seat - _look + headTurn.X), Mathf.DegToRad(_punch.Value.Y + shake.Y + headTurn.Y), Mathf.DegToRad(_punch.Value.Z + shake.Z + headTurn.Z));
        // The head's bobs move it in its own frame (right, up, back), turned with the aim.
        GlobalTransform = new Transform3D(AimBasis * Basis.FromEuler(feel + new Vector3(0, 0, _player.Slump * 1.1f)), AimOrigin + Vector3.Up * (bob + _dip.Value.Y) + AimBasis * new Vector3(headMove.X, headMove.Y, headMove.Z));

        _fovPunch = Num.Damp(_fovPunch, 0, 0.07f, dt);
        _sprintFov = Num.Damp(_sprintFov, _player.Sprinting ? p.SprintFovDegrees : 0, 0.15f, dt);
        // The zoom follows the drawn gun to the eye (already eased).
        Fov = FovOverride ?? p.FovDegrees * Mathf.Lerp(1f, arsenal.Weapon.Ads.FovMultiplier, arsenal.Aiming.Progress) + _sprintFov + _fovPunch;
    }
}
