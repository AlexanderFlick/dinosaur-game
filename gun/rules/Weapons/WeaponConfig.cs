using System.Text.Json.Serialization;
using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Weapons;

public enum FireMode { Auto, Semi, Burst }

public enum ReloadStyle { Magazine, PerShell }

/// <summary>weapons.json: the loadout (keys 1 to 9) and every gun, keyed by id.</summary>
public sealed class WeaponsFile
{
    public List<string> Loadout { get; init; } = new();
    public Dictionary<string, WeaponConfig> Weapons { get; init; } = new();

    public void Validate(Checks c)
    {
        c.True(Loadout.Count is >= 1 and <= 9, "weapons.json: the loadout needs 1 to 9 weapons.");
        foreach (var id in Loadout)
            c.True(Weapons.ContainsKey(id), $"weapons.json: the loadout names '{id}', which is not in weapons.");
        foreach (var (id, weapon) in Weapons)
        {
            weapon.Id = id;
            weapon.Validate(c, $"weapons.{id}");
        }
    }
}

/// <summary>Everything about one gun in one block, so a study tunes it in one place.</summary>
public sealed class WeaponConfig
{
    [JsonIgnore] public string Id { get; set; } = "";

    public string Name { get; init; } = "";
    public string Blurb { get; init; } = "";
    public FireConfig Fire { get; init; } = new();
    public DamageConfig Damage { get; init; } = new();
    public AmmoConfig Ammo { get; init; } = new();
    public ReloadConfig Reload { get; init; } = new();
    public SpreadConfig Spread { get; init; } = new();
    public RecoilConfig Recoil { get; init; } = new();
    public AdsConfig Ads { get; init; } = new();
    public ThreatConfig Threat { get; init; } = new();
    public ViewConfig View { get; init; } = new();
    public WeaponSounds Sounds { get; init; } = new();

    public void Validate(Checks c, string at)
    {
        c.True(Name.Length > 0, $"{at}.name is empty.");
        c.Range($"{at}.fire.roundsPerMinute", Fire.RoundsPerMinute, 10, 2400);
        c.Range($"{at}.fire.pellets", Fire.Pellets, 1, 32);
        c.Range($"{at}.fire.burstCount", Fire.BurstCount, 1, 10);
        c.NotNegative($"{at}.fire.burstGapSeconds", Fire.BurstGapSeconds);
        c.Range($"{at}.fire.inputBufferSeconds", Fire.InputBufferSeconds, 0, 0.5f);
        c.NotNegative($"{at}.fire.cycleSeconds", Fire.CycleSeconds);
        c.True(Fire.CycleSeconds < Fire.IntervalSeconds,
            $"{at}.fire.cycleSeconds {Fire.CycleSeconds} must be shorter than the time between shots ({Fire.IntervalSeconds:0.###} s).");
        c.NotNegative($"{at}.fire.raiseSeconds", Fire.RaiseSeconds);
        c.NotNegative($"{at}.fire.sprintToFireSeconds", Fire.SprintToFireSeconds);

        c.Positive($"{at}.damage.perHit", Damage.PerHit);
        c.Positive($"{at}.damage.headMultiplier", Damage.HeadMultiplier);
        c.Positive($"{at}.damage.limbMultiplier", Damage.LimbMultiplier);
        c.NotNegative($"{at}.damage.falloffStartMeters", Damage.FalloffStartMeters);
        c.True(Damage.FalloffEndMeters >= Damage.FalloffStartMeters, $"{at}.damage.falloffEndMeters must not be below falloffStartMeters.");
        c.Fraction($"{at}.damage.falloffMinFraction", Damage.FalloffMinFraction);
        c.Range($"{at}.damage.rangeMeters", Damage.RangeMeters, 1, 1000);
        c.NotNegative($"{at}.damage.knockback", Damage.Knockback);

        c.Range($"{at}.ammo.magazine", Ammo.Magazine, 1, 500);
        c.True(Ammo.Reserve >= -1, $"{at}.ammo.reserve must be -1 (endless) or a count.");
        c.NotNegative($"{at}.ammo.lowAmmoAt", Ammo.LowAmmoAt);

        var r = Reload;
        c.Positive($"{at}.reload.tacticalSeconds", r.TacticalSeconds);
        c.Positive($"{at}.reload.emptySeconds", r.EmptySeconds);
        c.True(r.MagOutAt >= 0 && r.MagOutAt < r.MagInAt && r.MagInAt <= r.BoltAt && r.BoltAt <= 1,
            $"{at}.reload: magOutAt < magInAt <= boltAt must hold, all from 0 to 1 (now {r.MagOutAt}, {r.MagInAt}, {r.BoltAt}).");
        c.Positive($"{at}.reload.shellSeconds", r.ShellSeconds);
        c.NotNegative($"{at}.reload.openSeconds", r.OpenSeconds);
        c.NotNegative($"{at}.reload.closeSeconds", r.CloseSeconds);
        c.NotNegative($"{at}.reload.emptyCloseSeconds", r.EmptyCloseSeconds);
        c.NotNegative($"{at}.reload.cancelToFireSeconds", r.CancelToFireSeconds);
        c.NotNegative($"{at}.reload.autoReloadDelaySeconds", r.AutoReloadDelaySeconds);

        var s = Spread;
        c.Range($"{at}.spread.hipDegrees", s.HipDegrees, 0, 30);
        c.Range($"{at}.spread.adsDegrees", s.AdsDegrees, 0, 30);
        c.NotNegative($"{at}.spread.moveDegrees", s.MoveDegrees);
        c.NotNegative($"{at}.spread.airDegrees", s.AirDegrees);
        c.Range($"{at}.spread.crouchMultiplier", s.CrouchMultiplier, 0, 2);
        c.NotNegative($"{at}.spread.bloomPerShotDegrees", s.BloomPerShotDegrees);
        c.NotNegative($"{at}.spread.bloomMaxDegrees", s.BloomMaxDegrees);
        c.NotNegative($"{at}.spread.bloomRecoveryDegreesPerSecond", s.BloomRecoveryDegreesPerSecond);
        c.Range($"{at}.spread.pelletSpreadDegrees", s.PelletSpreadDegrees, 0, 45);
        c.True(Fire.Pellets == 1 || s.PelletSpreadDegrees > 0, $"{at}: a gun with {Fire.Pellets} pellets needs spread.pelletSpreadDegrees above 0.");

        var k = Recoil;
        c.NotNegative($"{at}.recoil.pitchDegrees", k.PitchDegrees);
        c.NotNegative($"{at}.recoil.pitchJitterDegrees", k.PitchJitterDegrees);
        c.NotNegative($"{at}.recoil.yawDegrees", k.YawDegrees);
        c.NotNegative($"{at}.recoil.firstShotMultiplier", k.FirstShotMultiplier);
        c.Range($"{at}.recoil.adsMultiplier", k.AdsMultiplier, 0, 2);
        c.Range($"{at}.recoil.crouchMultiplier", k.CrouchMultiplier, 0, 2);
        c.Fraction($"{at}.recoil.recoverFraction", k.RecoverFraction);
        c.NotNegative($"{at}.recoil.recoverDelaySeconds", k.RecoverDelaySeconds);
        c.NotNegative($"{at}.recoil.recoverDegreesPerSecond", k.RecoverDegreesPerSecond);
        c.NotNegative($"{at}.recoil.resetSeconds", k.ResetSeconds);
        c.Positive($"{at}.recoil.maxClimbDegrees", k.MaxClimbDegrees);
        for (int i = 0; i < k.Pattern.Count; i++)
            c.True(k.Pattern[i] is { Length: 2 }, $"{at}.recoil.pattern[{i}] must be [yaw, pitch].");

        c.Range($"{at}.ads.fovMultiplier", Ads.FovMultiplier, 0.1f, 1);
        c.NotNegative($"{at}.ads.inSeconds", Ads.InSeconds);
        c.NotNegative($"{at}.ads.outSeconds", Ads.OutSeconds);
        c.Range($"{at}.ads.moveSpeedMultiplier", Ads.MoveSpeedMultiplier, 0, 1);
        c.Range($"{at}.ads.sensitivityMultiplier", Ads.SensitivityMultiplier, 0.05f, 2);

        c.Range($"{at}.threat.nearMissMeters", Threat.NearMissMeters, 0.1f, 20);
        c.NotNegative($"{at}.threat.power", Threat.Power);

        var v = View;
        c.True(v.Model is "radian" or "blocks", $"{at}.view.model '{v.Model}' must be radian or blocks.");
        c.True(v.Hands.All(ch => char.IsAsciiLetterOrDigit(ch) || ch is '-' or '_'),
            $"{at}.view.hands '{v.Hands}' must be a folder name under godot/models/third_party (or empty for none).");
        c.Vec3($"{at}.view.hipPosition", v.HipPosition);
        c.Vec3($"{at}.view.hipRotationDegrees", v.HipRotationDegrees);
        for (int i = 0; i < 3 && v.HipPosition is { Length: 3 } && v.HipRotationDegrees is { Length: 3 }; i++)
        {
            c.Range($"{at}.view.hipPosition[{i}]", v.HipPosition[i], -1, 1);
            c.Range($"{at}.view.hipRotationDegrees[{i}]", v.HipRotationDegrees[i], -90, 90);
        }
        c.Range($"{at}.view.hipFov", v.HipFov, 20, 120);
        c.Vec3($"{at}.view.sprintPosition", v.SprintPosition);
        c.Vec3($"{at}.view.sprintRotationDegrees", v.SprintRotationDegrees);
        c.Positive($"{at}.view.adsDepth", v.AdsDepth);
        c.Range($"{at}.view.reticleDegrees", v.ReticleDegrees, 0.3f, 12);
        c.True(Players.CrosshairStyle.IsHexColor(v.ReticleColor), $"{at}.view.reticleColor '{v.ReticleColor}' must be #RRGGBB.");
        c.Range($"{at}.view.reticleSteps", v.ReticleSteps, 2, 40);
        c.Range($"{at}.view.reticleBrightness", v.ReticleBrightness, 1, v.ReticleSteps);
        c.Fraction($"{at}.view.reticleParallax", v.ReticleParallax);
        v.Aim.Validate(c, $"{at}.view.aim");
        c.Positive($"{at}.view.springStiffness", v.SpringStiffness);
        c.NotNegative($"{at}.view.springDamping", v.SpringDamping);
        c.True(v.TracerEvery >= 0, $"{at}.view.tracerEvery must be 0 (never) or more.");
        c.Positive($"{at}.view.tracerSpeed", v.TracerSpeed);
        c.Range($"{at}.view.shakeTrauma", v.ShakeTrauma, 0, 1);
        c.Fraction($"{at}.view.aimedKick", v.AimedKick);
        c.Fraction($"{at}.view.aimedPunch", v.AimedPunch);
        c.Fraction($"{at}.view.aimedShake", v.AimedShake);
        c.Fraction($"{at}.view.aimedSway", v.AimedSway);
        c.Range($"{at}.view.aimedSightFov", v.AimedSightFov, 10, 90);
        c.Range($"{at}.view.aimedFocusBlur", v.AimedFocusBlur, 0, 30);
        c.Range($"{at}.view.muzzleFlashSeconds", v.MuzzleFlashSeconds, 0.01f, 0.3f);
        v.Trace.Validate(c, $"{at}.view.trace");
        v.Reload.Validate(c, $"{at}.view.reload");
        v.Arms.Validate(c, $"{at}.view.arms");
        v.Weight.Validate(c, $"{at}.view.weight");
        v.Look.Validate(c, $"{at}.view.look");
    }
}

public sealed class FireConfig
{
    public FireMode Mode { get; init; } = FireMode.Auto;
    public float RoundsPerMinute { get; init; } = 600;
    public int BurstCount { get; init; } = 3;
    public float BurstGapSeconds { get; init; } = 0.25f;
    /// <summary>Pellets per shot (shotguns); each is its own ray, with its own damage.</summary>
    public int Pellets { get; init; } = 1;
    /// <summary>A press this early (during the cooldown, a reload cancel or sprint-to-fire) still fires once the gun is ready.</summary>
    public float InputBufferSeconds { get; init; } = 0.12f;
    /// <summary>A pump or bolt cycles this long after each shot (0: none). Must be shorter than the time between shots.</summary>
    public float CycleSeconds { get; init; }
    /// <summary>Swapping to this gun: how long until it can fire.</summary>
    public float RaiseSeconds { get; init; } = 0.35f;
    /// <summary>After a sprint: how long until it can fire.</summary>
    public float SprintToFireSeconds { get; init; } = 0.15f;

    [JsonIgnore] public float IntervalSeconds => 60f / RoundsPerMinute;
}

public sealed class DamageConfig
{
    /// <summary>Per bullet (per pellet for shotguns), before falloff and the part hit.</summary>
    public float PerHit { get; init; } = 20;
    public float HeadMultiplier { get; init; } = 2f;
    public float LimbMultiplier { get; init; } = 0.75f;
    public float FalloffStartMeters { get; init; } = 30;
    public float FalloffEndMeters { get; init; } = 60;
    public float FalloffMinFraction { get; init; } = 0.6f;
    public float RangeMeters { get; init; } = 300;
    /// <summary>Speed (m/s) a hit pushes the target along the shot, divided by the target's mass.</summary>
    public float Knockback { get; init; } = 0.5f;
}

public sealed class AmmoConfig
{
    public int Magazine { get; init; } = 30;
    /// <summary>A tactical reload (rounds left) keeps one in the chamber: the gun holds magazine + 1 after it.</summary>
    public bool Chamber { get; init; } = true;
    /// <summary>-1: endless reserve (the range studies feel, not ammo economy).</summary>
    public int Reserve { get; init; } = -1;
    /// <summary>From this many rounds left, each shot adds the low-ammo tick.</summary>
    public int LowAmmoAt { get; init; } = 8;
}

public sealed class ReloadConfig
{
    public ReloadStyle Style { get; init; } = ReloadStyle.Magazine;
    public float TacticalSeconds { get; init; } = 1.9f;
    public float EmptySeconds { get; init; } = 2.4f;
    /// <summary>Fractions of the reload: the old magazine comes out, the new one goes in (from here on the rounds count), the bolt closes (empty reloads).</summary>
    public float MagOutAt { get; init; } = 0.2f;
    public float MagInAt { get; init; } = 0.62f;
    public float BoltAt { get; init; } = 0.85f;
    // Per-shell reloads (shotguns): open, one shell at a time, close. Started empty, the close also chambers a round.
    public float OpenSeconds { get; init; } = 0.35f;
    public float ShellSeconds { get; init; } = 0.48f;
    public float CloseSeconds { get; init; } = 0.3f;
    public float EmptyCloseSeconds { get; init; } = 0.55f;
    /// <summary>Pulling the trigger with rounds loaded ends the reload (before the magazine is in, the old count stays).</summary>
    public bool FireCancels { get; init; } = true;
    public float CancelToFireSeconds { get; init; } = 0.12f;
    /// <summary>An empty gun starts reloading by itself after <see cref="AutoReloadDelaySeconds"/>.</summary>
    public bool AutoReload { get; init; } = true;
    public float AutoReloadDelaySeconds { get; init; } = 0.25f;
}

public sealed class SpreadConfig
{
    /// <summary>Half-angle of the cone shots land in, standing still from the hip.</summary>
    public float HipDegrees { get; init; } = 1.5f;
    public float AdsDegrees { get; init; } = 0.2f;
    /// <summary>Added at walking speed and above (scaled by speed).</summary>
    public float MoveDegrees { get; init; } = 1.0f;
    public float AirDegrees { get; init; } = 3f;
    public float CrouchMultiplier { get; init; } = 0.75f;
    public float BloomPerShotDegrees { get; init; } = 0.3f;
    public float BloomMaxDegrees { get; init; } = 2.5f;
    public float BloomRecoveryDegreesPerSecond { get; init; } = 6f;
    /// <summary>Aimed in, the first shot after a pause flies dead centre.</summary>
    public bool FirstShotPerfect { get; init; }
    /// <summary>Shotguns: the radius of the pellet pattern around the shot's centre line.</summary>
    public float PelletSpreadDegrees { get; init; }
    /// <summary>Shotguns: a fixed pattern (rings) or random pellets.</summary>
    public bool PelletPatternFixed { get; init; } = true;
}

public sealed class RecoilConfig
{
    /// <summary>How far one shot lifts the aim.</summary>
    public float PitchDegrees { get; init; } = 0.5f;
    public float PitchJitterDegrees { get; init; } = 0.1f;
    /// <summary>Side to side, random each shot (or the pattern's yaw scale).</summary>
    public float YawDegrees { get; init; } = 0.15f;
    /// <summary>A drift to the right (+) or left (-) per shot.</summary>
    public float YawBiasDegrees { get; init; }
    /// <summary>Optional spray pattern: [yaw scale, pitch scale] for shot n of a spray. Past its end, shots are random.</summary>
    public List<float[]> Pattern { get; init; } = new();
    public float FirstShotMultiplier { get; init; } = 1.3f;
    public float AdsMultiplier { get; init; } = 0.75f;
    public float CrouchMultiplier { get; init; } = 0.85f;
    /// <summary>The share of each kick the gun brings back by itself. The rest stays: the player pulls it down.</summary>
    public float RecoverFraction { get; init; } = 0.85f;
    public float RecoverDelaySeconds { get; init; } = 0.06f;
    public float RecoverDegreesPerSecond { get; init; } = 10f;
    /// <summary>A pause this long starts a new spray (shot index 0).</summary>
    public float ResetSeconds { get; init; } = 0.3f;
    /// <summary>The recoverable climb never goes past this.</summary>
    public float MaxClimbDegrees { get; init; } = 10f;
}

public sealed class AdsConfig
{
    public float FovMultiplier { get; init; } = 0.8f;
    public float InSeconds { get; init; } = 0.18f;
    public float OutSeconds { get; init; } = 0.14f;
    public float MoveSpeedMultiplier { get; init; } = 0.65f;
    public float SensitivityMultiplier { get; init; } = 0.8f;
}

/// <summary>How scary this gun's shots are to enemies.</summary>
public sealed class ThreatConfig
{
    /// <summary>A shot passing within this of an enemy's body is a near miss (intensity 0 at this distance, 1 grazing).</summary>
    public float NearMissMeters { get; init; } = 2.5f;
    /// <summary>Scales the suppression a near miss adds (per shot; pellets of one blast count once).</summary>
    public float Power { get; init; } = 1f;
}

/// <summary>The first person view of the gun and the feedback each shot gives.</summary>
public sealed class ViewConfig
{
    /// <summary>The skin that draws it: "radian" (the Blender model, tools/rifle_model) or "blocks" (the placeholder).</summary>
    public string Model { get; init; } = "radian";
    /// <summary>The player's arms on the gun: a model under godot/models/third_party/<name>/arms.gltf (tools/hands_model), or "" for none.</summary>
    public string Hands { get; init; } = "";
    /// <summary>Metres from the eye (+x right, +y up, -z ahead).</summary>
    public float[] HipPosition { get; init; } = { 0.2f, -0.19f, -0.42f };
    /// <summary>The gun's turn at the hip (degrees: x lifts the muzzle, y turns it left, z rolls it).</summary>
    public float[] HipRotationDegrees { get; init; } = { 0f, 0f, 0f };
    /// <summary>The gun's own view's field of view at the hip (degrees, top to bottom; aimed in it narrows to <see cref="AimedSightFov"/>).</summary>
    public float HipFov { get; init; } = 52f;
    /// <summary>Aimed in, the sight line sits on the eye; this is how far ahead the gun's origin sits.</summary>
    public float AdsDepth { get; init; } = 0.2f;
    /// <summary>The holographic sight's ring, degrees across (it is seen at infinity: the same size however close the sight).</summary>
    public float ReticleDegrees { get; init; } = 3.2f;
    /// <summary>The reticle's lit colour (#RRGGBB).</summary>
    public string ReticleColor { get; init; } = "#FF2A14";
    /// <summary>How many brightness steps the sight's buttons have.</summary>
    public int ReticleSteps { get; init; } = 20;
    /// <summary>The step it is on until the player picks their own (saved in their settings).</summary>
    public int ReticleBrightness { get; init; } = 12;
    /// <summary>
    /// How much the reticle drifts with the sight when the gun moves against the eye (the walk, breathing, a landing): 0
    /// stays on the aim, 1 rides with the window. Turning (the gun's rotation) never moves it.
    /// </summary>
    public float ReticleParallax { get; init; }
    /// <summary>The path the gun takes from the hip to the eye and back.</summary>
    public AimMotionConfig Aim { get; init; } = new();
    public float[] SprintPosition { get; init; } = { 0.12f, -0.26f, -0.34f };
    public float[] SprintRotationDegrees { get; init; } = { -14f, 38f, 16f };
    public float KickBackMeters { get; init; } = 0.04f;
    public float KickUpDegrees { get; init; } = 3f;
    public float KickRollDegrees { get; init; } = 2f;
    public float KickSideMeters { get; init; } = 0.005f;
    public float SpringStiffness { get; init; } = 260f;
    public float SpringDamping { get; init; } = 24f;
    /// <summary>The camera's own kick (visual only: the aim does not move).</summary>
    public float PunchPitchDegrees { get; init; } = 0.8f;
    public float PunchRollDegrees { get; init; } = 0.5f;
    public float ShakeTrauma { get; init; } = 0.12f;
    public float FovPunchDegrees { get; init; } = 0.6f;
    /// <summary>Aimed in, the share left of the gun's own kick (the sight's housing jumps less).</summary>
    public float AimedKick { get; init; } = 0.55f;
    /// <summary>Aimed in, the share left of the camera's punch and FOV punch.</summary>
    public float AimedPunch { get; init; } = 0.6f;
    /// <summary>Aimed in, the share left of the camera's shake (its trauma builds up in a long burst).</summary>
    public float AimedShake { get; init; } = 0.6f;
    /// <summary>Aimed in, the share left of the gun's lag behind the mouse (the cheek is on the stock: the gun turns with the head).</summary>
    public float AimedSway { get; init; } = 0.3f;
    /// <summary>Aimed in, the gun's own view narrows to this (degrees; 52 at the hip), so the sight fills more of the screen.</summary>
    public float AimedSightFov { get; init; } = 52f;
    /// <summary>Aimed in, the sight goes out of focus by this much (pixels at the 1600 x 900 base): the eye is on the target.</summary>
    public float AimedFocusBlur { get; init; }
    public float MuzzleFlashScale { get; init; } = 1f;
    /// <summary>How long the flash burns (it flares, shrinks and cools over this).</summary>
    public float MuzzleFlashSeconds { get; init; } = 0.05f;
    public float MuzzleLightEnergy { get; init; } = 4f;
    /// <summary>A tracer every nth shot (1: every shot, 0: never).</summary>
    public int TracerEvery { get; init; } = 1;
    public float TracerSpeed { get; init; } = 350f;
    public float TracerLength { get; init; } = 3.5f;
    public float TracerWidth { get; init; } = 0.025f;
    public bool EjectShells { get; init; } = true;
    /// <summary>The bullet's trace: the visible round flies an arc into the hit (the hit itself is instant) and leaves a wake the wind carries.</summary>
    public TraceConfig Trace { get; init; } = new();
    /// <summary>How the reload lands beyond the hands' clip: its beats, the charging handle's pull, the dropped magazines.</summary>
    public ReloadViewConfig Reload { get; init; } = new();
    /// <summary>Where the arms hang from: the shoulders stay with the body and the elbows bend toward their poles (<see cref="ArmReach"/>).</summary>
    public ArmsConfig Arms { get; init; } = new();
    /// <summary>The gun's weight when one arm holds it (<see cref="GunWeight"/>).</summary>
    public GunWeightConfig Weight { get; init; } = new();
    /// <summary>How the gun's surfaces take the light, and the light it gets (<see cref="GunLookConfig"/>).</summary>
    public GunLookConfig Look { get; init; } = new();
}

/// <summary>
/// How the gun's surfaces take the light, and the light it gets (the owner: "Dynamic lighting would impact and reflect
/// like the metal it is made from"). The receivers and handguard are aluminium under their finish: how much it reads as
/// metal (0: a coating that only shines a little; 1: bare metal, its colour in its reflections) and how rough it is (0:
/// a mirror; 1: chalk). The steel (pins, barrel, bolt carrier, the controls) has its own. The grain is the fine texture
/// no mesh carries: the anodize's satin, the Cerakote's tooth, the polymer's stippling (0: none, 1: as made). The sun
/// shades the gun with its own parts and the hands on it, and with whatever stands between it and the sun on the Range;
/// the occlusion darkens its creases and slots (contact shadow, 0: off).
/// </summary>
public sealed class GunLookConfig
{
    public float FinishMetallic { get; init; } = 0.6f;
    public float FinishRoughness { get; init; } = 0.42f;
    public float SteelMetallic { get; init; } = 0.85f;
    public float SteelRoughness { get; init; } = 0.33f;
    public float Grain { get; init; } = 1f;
    /// <summary>The sun casts the gun's and the Range's shadows on it.</summary>
    public bool Shadows { get; init; } = true;
    /// <summary>How soft the sun's shadows on the gun are (the shadow's blur, in its own texels).</summary>
    public float ShadowSoftness { get; init; } = 1.5f;
    public float Occlusion { get; init; } = 1f;
    /// <summary>A light that turns with the view (from up and to the right), so the gun reads with the sun behind it: its strength (0: off; the sun is about 1.15).</summary>
    public float Fill { get; init; } = 0.35f;

    public void Validate(Checks c, string at)
    {
        c.Fraction($"{at}.finishMetallic", FinishMetallic);
        c.Fraction($"{at}.finishRoughness", FinishRoughness);
        c.Fraction($"{at}.steelMetallic", SteelMetallic);
        c.Fraction($"{at}.steelRoughness", SteelRoughness);
        c.Range($"{at}.grain", Grain, 0, 3);
        c.Range($"{at}.shadowSoftness", ShadowSoftness, 0, 6);
        c.Range($"{at}.occlusion", Occlusion, 0, 4);
        c.Range($"{at}.fill", Fill, 0, 3);
    }
}

/// <summary>
/// The gun's weight when the right arm alone holds it, the left hand away from the handguard (<see cref="GunWeight"/>):
/// it sags and its muzzle drops, the arm catches it, and it wanders and trembles until the left hand takes it again.
/// </summary>
public sealed class GunWeightConfig
{
    /// <summary>How far the gun sinks when the right arm alone takes its weight...</summary>
    public float SagMeters { get; init; } = 0.02f;
    /// <summary>...how far its muzzle drops (the weight hangs ahead of the grip)...</summary>
    public float SagDegrees { get; init; } = 4f;
    /// <summary>...and how much further it rolls (its top to the right).</summary>
    public float SagRollDegrees { get; init; } = 2f;
    /// <summary>The arm catches it: back through where it settles after this long...</summary>
    public float CatchSeconds { get; init; } = 0.3f;
    /// <summary>...having swung past by this share (0.01: barely; 0.8: very springy).</summary>
    public float CatchBounce { get; init; } = 0.2f;
    /// <summary>One-handed, the muzzle wanders this much (degrees) and the gun this much (metres)...</summary>
    public float SwayDegrees { get; init; } = 0.7f;
    public float SwayMeters { get; init; } = 0.003f;
    /// <summary>...and trembles this much (degrees, quick).</summary>
    public float TremorDegrees { get; init; } = 0.06f;

    public void Validate(Checks c, string at)
    {
        c.Range($"{at}.sagMeters", SagMeters, 0, 0.1f);
        c.Range($"{at}.sagDegrees", SagDegrees, -30, 30);
        c.Range($"{at}.sagRollDegrees", SagRollDegrees, -30, 30);
        c.Range($"{at}.catchSeconds", CatchSeconds, 0.03f, 2);
        c.Range($"{at}.catchBounce", CatchBounce, 0.01f, 0.8f);
        c.Range($"{at}.swayDegrees", SwayDegrees, 0, 5);
        c.Range($"{at}.swayMeters", SwayMeters, 0, 0.03f);
        c.Range($"{at}.tremorDegrees", TremorDegrees, 0, 1);
    }
}

/// <summary>
/// The arms hang from the body, not from the gun: each shoulder stays where the body has it (metres from the eye: +x
/// right, +y up, -z ahead), each hand goes where the hold or the reload clip puts it on the gun, and each elbow bends
/// toward its pole, a direction in the same space (<see cref="ArmReach"/>). However the gun moves (the aim, a sprint, a
/// reload's tilt, a kick), the arms reach for it from the shoulders instead of swinging with it.
/// </summary>
public sealed class ArmsConfig
{
    public float[] LeftShoulder { get; init; } = { -0.17f, -0.21f, 0.04f };
    public float[] RightShoulder { get; init; } = { 0.18f, -0.2f, 0.08f };
    /// <summary>Which way each elbow points (only the part square to the arm counts).</summary>
    public float[] LeftElbow { get; init; } = { -0.5f, -1f, 0.2f };
    public float[] RightElbow { get; init; } = { 0.8f, -1f, 0.3f };
    /// <summary>
    /// The share of the wrist's twist away from straight (about the forearm) that the forearm takes along its length
    /// instead, as a real forearm turns: 0 leaves it all in the wrist, where it pinches the glove's cuff.
    /// </summary>
    public float ForearmTwist { get; init; } = 0.8f;
    /// <summary>
    /// How much each hand leads its elbow: the elbow swings round toward where it would be with the wrist straight (0: it
    /// bends toward its pole alone, and the wrist takes whatever turn the hand needs; 1: the hand alone decides). The left
    /// hand's grips (the handguard's C-clamp, the magazine) keep a bent wrist and want the elbow down; the right hand on
    /// the grip and the charging handle wants its elbow free.
    /// </summary>
    public float LeftWristLead { get; init; }
    public float RightWristLead { get; init; } = 0.7f;
    /// <summary>An elbow never rises more than this above its shoulder (metres): led by its hand, it swings round the arm no higher.</summary>
    public float MaxElbowRise { get; init; } = 0.05f;

    public void Validate(Checks c, string at)
    {
        Each($"{at}.leftShoulder", LeftShoulder, 0.6f);
        Each($"{at}.rightShoulder", RightShoulder, 0.6f);
        Each($"{at}.leftElbow", LeftElbow, 10);
        Each($"{at}.rightElbow", RightElbow, 10);
        c.True(LeftElbow is not { Length: 3 } || LeftElbow.Any(x => x != 0), $"{at}.leftElbow must point somewhere (not [0, 0, 0]).");
        c.True(RightElbow is not { Length: 3 } || RightElbow.Any(x => x != 0), $"{at}.rightElbow must point somewhere (not [0, 0, 0]).");
        c.Fraction($"{at}.forearmTwist", ForearmTwist);
        c.Fraction($"{at}.leftWristLead", LeftWristLead);
        c.Fraction($"{at}.rightWristLead", RightWristLead);
        c.Range($"{at}.maxElbowRise", MaxElbowRise, -0.3f, 0.5f);

        void Each(string key, float[] xyz, float limit)
        {
            c.Vec3(key, xyz);
            if (xyz is { Length: 3 })
                for (int i = 0; i < 3; i++) c.Range($"{key}[{i}]", xyz[i], -limit, limit);
        }
    }
}

/// <summary>
/// How a magazine reload is drawn beyond the hands' clip (tools/hands_model, timed by <see cref="ReloadClip"/>). Its two
/// beats, the new magazine seated and the bolt slamming home, each jolt the gun quickly and stop it dead (critically
/// damped: no bounce), with a share in the view. The charging handle comes back with the hand that pulls it. Empty
/// magazines fall to the floor and lie there a while.
/// </summary>
public sealed class ReloadViewConfig
{
    /// <summary>
    /// The new magazine seated: the palm's drive makes the gun jump. It lifts this far and tips its muzzle up this much
    /// (the push lands ahead of the grip, which the other hand holds; negative tips it down), and rolls this much back
    /// toward upright from the reload's cant (negative: further into it). Then it swings: back through rest after
    /// seatSeconds, past it by seatBounce of the jump, and settles.
    /// </summary>
    public float SeatMeters { get; init; } = 0.004f;
    public float SeatDegrees { get; init; } = 1.2f;
    public float SeatRollDegrees { get; init; }
    public float SeatSeconds { get; init; } = 0.1f;
    public float SeatBounce { get; init; } = 0.3f;
    /// <summary>
    /// The new magazine seated, the head bobs too (the reloadHeadDip layer; visual only, the aim does not move): the view
    /// drops this far and nods down this much, comes back through rest after headDipSeconds, past it by headDipBounce of
    /// the drop, and settles. 0 and 0: no bob.
    /// </summary>
    public float HeadDipMeters { get; init; }
    public float HeadDipDegrees { get; init; }
    public float HeadDipSeconds { get; init; } = 0.2f;
    public float HeadDipBounce { get; init; } = 0.15f;
    /// <summary>The new magazine's top catching in the well knocks the gun this share of the seat's jump.</summary>
    public float CatchShare { get; init; }
    /// <summary>
    /// The reload's moves (the gun coming up, the insert, the charge, sinking back) are where the gun is headed; it gets
    /// there through a spring (the reloadFollow layer) that reaches each new pose in about followSeconds and overshoots it
    /// by followBounce of the move, then settles, so it never stops dead.
    /// </summary>
    public float FollowSeconds { get; init; } = 0.15f;
    public float FollowBounce { get; init; } = 0.3f;
    /// <summary>From the seat on (and once the reload is over) the gun eases into each move without passing it, within 5% of it after this long.</summary>
    public float ReturnSeconds { get; init; } = 0.25f;
    /// <summary>The gun comes up into the frame over this share of the reload...</summary>
    public float LiftSpan { get; init; } = 0.15f;
    /// <summary>...and goes back down over this share, starting this long after the new magazine is seated (shares of the reload).</summary>
    public float LowerSpan { get; init; } = 0.15f;
    public float LowerAfter { get; init; } = 0.06f;
    /// <summary>Just before the magazine seats, the gun comes down this far to meet it (then the push drives it up).</summary>
    public float MeetMeters { get; init; }
    /// <summary>The charging handle yanked back (empty reloads): the hand drags the gun back toward the eye this far and lifts its muzzle this much.</summary>
    public float ChargeBackMeters { get; init; }
    public float ChargeBackDegrees { get; init; }
    /// <summary>Through a magazine reload the view looks down this far at the work, as the head dips to watch the well (visual only: the aim does not move).</summary>
    public float LookDownDegrees { get; init; }
    /// <summary>The bolt slammed home: the gun jolts forward this far and its muzzle dips this much.</summary>
    public float BoltMeters { get; init; } = 0.005f;
    public float BoltDegrees { get; init; } = 0.8f;
    /// <summary>How long a beat takes to come back to rest.</summary>
    public float BeatSeconds { get; init; } = 0.1f;
    /// <summary>The view's own nudge on each beat (degrees; visual only, the aim does not move).</summary>
    public float PunchDegrees { get; init; } = 0.25f;
    /// <summary>How far the charging handle comes back when pulled.</summary>
    public float ChargeMeters { get; init; } = 0.07f;
    /// <summary>An empty magazine dropped on the floor lies there this long.</summary>
    public float DropSeconds { get; init; } = 30f;
    /// <summary>
    /// The flick that throws the old magazine out (the magFlick layer): over the last <see cref="FlickSeconds"/> before the
    /// release the right hand twists the gun about its wrist by <see cref="FlickDegrees"/> (x muzzle up, y muzzle left, z top
    /// leaning left) and pushes it this far down the magazine well, faster and faster; it stops it over
    /// <see cref="FlickStopSeconds"/> and brings it back over <see cref="FlickBackSeconds"/>. The magazine, let go at the
    /// release, keeps the speed and the spin the well had (<see cref="ReloadClip.Throw"/>). Both 0: it falls out by itself.
    /// </summary>
    public float FlickMeters { get; init; }
    public float[] FlickDegrees { get; init; } = { 0f, 0f, 0f };
    /// <summary>Before the flick, the hand winds up: it takes the gun this share of the flick the other way, over <see cref="FlickWindupSeconds"/> (0: none).</summary>
    public float FlickWindup { get; init; }
    public float FlickWindupSeconds { get; init; } = 0.1f;
    /// <summary>
    /// As the hand snaps the gun into the flick, the head goes with it (the reloadHeadDip layer; visual only, the aim does
    /// not move): out to these offsets (metres: right, up, back; degrees: pitch up, turn left, lean left), back through
    /// rest after flickHeadSeconds, past it by flickHeadBounce, and settles. All 0: the head stays still.
    /// </summary>
    public float[] FlickHeadMeters { get; init; } = { 0f, 0f, 0f };
    public float[] FlickHeadDegrees { get; init; } = { 0f, 0f, 0f };
    public float FlickHeadSeconds { get; init; } = 0.25f;
    public float FlickHeadBounce { get; init; } = 0.15f;
    public float FlickSeconds { get; init; } = 0.05f;
    public float FlickStopSeconds { get; init; } = 0.02f;
    public float FlickBackSeconds { get; init; } = 0.2f;
    /// <summary>
    /// Through a magazine reload the gun comes up and in and cants, so the well shows (metres: right, up, back toward the
    /// eye; degrees: muzzle up, muzzle left, top leaning left). The arms ride on the gun, so a big turn swings them too.
    /// </summary>
    public float[] TiltMeters { get; init; } = { -0.03f, 0.06f, 0.02f };
    public float[] TiltDegrees { get; init; } = { 8f, 10f, -16f };
    /// <summary>On an empty reload, while the right hand works the charging handle, the gun turns on top of the tilt to show it.</summary>
    public float[] ChargeTiltMeters { get; init; } = { 0f, 0f, 0f };
    public float[] ChargeTiltDegrees { get; init; } = { 0f, 0f, 0f };
    /// <summary>
    /// As the left hand brings the new magazine up, the gun comes up on top of the tilt so the well and the magazine
    /// going in show (the view itself stays free), and sinks back once it is seated and the hand lets go.
    /// </summary>
    public float[] InsertTiltMeters { get; init; } = { 0f, 0f, 0f };
    public float[] InsertTiltDegrees { get; init; } = { 0f, 0f, 0f };

    public void Validate(Checks c, string at)
    {
        Each($"{at}.tiltMeters", TiltMeters, 0.3f);
        Each($"{at}.tiltDegrees", TiltDegrees, 60);
        Each($"{at}.chargeTiltMeters", ChargeTiltMeters, 0.3f);
        Each($"{at}.chargeTiltDegrees", ChargeTiltDegrees, 60);
        Each($"{at}.insertTiltMeters", InsertTiltMeters, 0.3f);
        Each($"{at}.insertTiltDegrees", InsertTiltDegrees, 60);
        c.Range($"{at}.seatMeters", SeatMeters, 0, 0.03f);
        c.Range($"{at}.seatDegrees", SeatDegrees, -10, 10);
        c.Range($"{at}.seatRollDegrees", SeatRollDegrees, -20, 20);
        c.Range($"{at}.seatSeconds", SeatSeconds, 0.02f, 1);
        c.Range($"{at}.seatBounce", SeatBounce, 0.01f, 0.8f);
        c.Fraction($"{at}.catchShare", CatchShare);
        c.Range($"{at}.headDipMeters", HeadDipMeters, 0, 0.05f);
        c.Range($"{at}.headDipDegrees", HeadDipDegrees, -5, 5);
        c.Range($"{at}.headDipSeconds", HeadDipSeconds, 0.03f, 1);
        c.Range($"{at}.headDipBounce", HeadDipBounce, 0.01f, 0.8f);
        Each($"{at}.flickHeadMeters", FlickHeadMeters, 0.05f);
        Each($"{at}.flickHeadDegrees", FlickHeadDegrees, 10);
        c.Range($"{at}.flickHeadSeconds", FlickHeadSeconds, 0.03f, 1);
        c.Range($"{at}.flickHeadBounce", FlickHeadBounce, 0.01f, 0.8f);
        c.Range($"{at}.followSeconds", FollowSeconds, 0.03f, 1);
        c.Range($"{at}.followBounce", FollowBounce, 0.01f, 0.8f);
        c.Range($"{at}.returnSeconds", ReturnSeconds, 0.03f, 2);
        c.Range($"{at}.liftSpan", LiftSpan, 0.01f, 0.5f);
        c.Range($"{at}.lowerSpan", LowerSpan, 0.01f, 0.5f);
        c.Range($"{at}.lowerAfter", LowerAfter, 0, 0.5f);
        c.Range($"{at}.meetMeters", MeetMeters, 0, 0.03f);
        c.Range($"{at}.chargeBackMeters", ChargeBackMeters, 0, 0.05f);
        c.Range($"{at}.chargeBackDegrees", ChargeBackDegrees, -10, 10);
        c.Range($"{at}.lookDownDegrees", LookDownDegrees, 0, 30);
        c.Range($"{at}.boltMeters", BoltMeters, 0, 0.03f);
        c.Range($"{at}.boltDegrees", BoltDegrees, 0, 10);
        c.Range($"{at}.beatSeconds", BeatSeconds, 0.02f, 1);
        c.Range($"{at}.punchDegrees", PunchDegrees, 0, 5);
        c.Range($"{at}.chargeMeters", ChargeMeters, 0, 0.12f);
        c.Range($"{at}.dropSeconds", DropSeconds, 0, 600);
        c.Range($"{at}.flickMeters", FlickMeters, 0, 0.08f);
        Each($"{at}.flickDegrees", FlickDegrees, 20);
        c.Fraction($"{at}.flickWindup", FlickWindup);
        c.Range($"{at}.flickWindupSeconds", FlickWindupSeconds, 0.02f, 0.4f);
        c.Range($"{at}.flickSeconds", FlickSeconds, 0.01f, 0.3f);
        c.Range($"{at}.flickStopSeconds", FlickStopSeconds, 0, 0.1f);
        c.Range($"{at}.flickBackSeconds", FlickBackSeconds, 0.02f, 1);

        void Each(string key, float[] xyz, float limit)
        {
            c.Vec3(key, xyz);
            if (xyz is { Length: 3 })
                for (int i = 0; i < 3; i++) c.Range($"{key}[{i}]", xyz[i], -limit, limit);
        }
    }
}

/// <summary>
/// How the drawn gun travels from the hip to the eye and back (the time is ads.inSeconds and outSeconds, see
/// <see cref="AimMotion"/>): as two hands carry it, the support hand travelling and the gun swinging about it, coming in
/// square, and seating into the shoulder when it arrives.
/// </summary>
public sealed class AimMotionConfig
{
    /// <summary>Where the support hand holds the gun, which the gun turns about on its way (the gun's space: from its origin on the bore, +y up, -z toward the muzzle).</summary>
    public float[] SupportHandMeters { get; init; } = { 0f, -0.045f, -0.125f };
    /// <summary>Halfway, how far that hand is off its straight line from the hip (the eye's space: +x right, +y up, -z ahead).</summary>
    public float[] ArcMeters { get; init; } = { 0f, 0.012f, 0f };
    /// <summary>
    /// How far the gun swings about the hand on the way, at most two thirds of the way and gone at the eye: x lifts the
    /// muzzle, y turns it toward the middle (left), z leans its top in.
    /// </summary>
    public float[] SwingDegrees { get; init; } = { 5f, 8f, 12f };
    /// <summary>Arriving, the gun seats into the shoulder, a touch exaggerated: it sinks back (and a little down) this far...</summary>
    public float SeatMeters { get; init; } = 0.008f;
    /// <summary>...its muzzle nodding down this much...</summary>
    public float SeatDegrees { get; init; } = 1.4f;
    /// <summary>...comes back through where it rests after this long...</summary>
    public float SeatSeconds { get; init; } = 0.14f;
    /// <summary>...swings past it by this share of the sink, and settles.</summary>
    public float SeatBounce { get; init; } = 0.25f;
    /// <summary>The view dips with it, as the head settles onto the stock (visual only: the aim does not move).</summary>
    public float SeatViewDegrees { get; init; } = 0.3f;
    /// <summary>Breathing: a slow drift of the gun, a little more at the hip. Aimed in, the housing drifts round the reticle, which stays on the aim.</summary>
    public float BreathMeters { get; init; } = 0.0006f;
    public float BreathDegrees { get; init; } = 0.15f;

    public void Validate(Checks c, string at)
    {
        Each($"{at}.supportHandMeters", SupportHandMeters, 0.5f);
        Each($"{at}.arcMeters", ArcMeters, 0.2f);
        Each($"{at}.swingDegrees", SwingDegrees, 45);
        c.Range($"{at}.seatMeters", SeatMeters, 0, 0.05f);
        c.Range($"{at}.seatDegrees", SeatDegrees, 0, 10);
        c.Range($"{at}.seatSeconds", SeatSeconds, 0.03f, 1);
        c.Range($"{at}.seatBounce", SeatBounce, 0, 0.8f);
        c.Range($"{at}.seatViewDegrees", SeatViewDegrees, 0, 5);
        c.Range($"{at}.breathMeters", BreathMeters, 0, 0.01f);
        c.Range($"{at}.breathDegrees", BreathDegrees, 0, 3);

        void Each(string key, float[] xyz, float limit)
        {
            c.Vec3(key, xyz);
            if (xyz is { Length: 3 })
                for (int i = 0; i < 3; i++) c.Range($"{key}[{i}]", xyz[i], -limit, limit);
        }
    }
}

/// <summary>
/// How a shot's trace looks. The round (a glowing head, at the tracer's speed) flies a ballistic arc from the muzzle into
/// where the instant hit landed: it bows up (gravity) and upwind (the crosswind), both growing with the square of the
/// distance. Behind it a wake of disturbed air (screen-space refraction plus a little vapour) widens, drifts with the
/// wind and fades, so the wind can be read off it, as long-range shooters read trace through a scope.
/// </summary>
public sealed class TraceConfig
{
    public bool Enabled { get; init; } = true;
    /// <summary>How high the path bows over 100 m (metres; more for longer shots, with the square of the distance).</summary>
    public float ArcAt100Meters { get; init; } = 0.45f;
    /// <summary>How far upwind it bows over 100 m, per m/s of crosswind.</summary>
    public float WindBowAt100Meters { get; init; } = 0.08f;
    /// <summary>Each round's arc (and upwind bow) is this share higher or lower than the last, at random. Below 1, so it always arcs over.</summary>
    public float Variation { get; init; } = 0.15f;
    /// <summary>Each round also strays sideways (level, never up or down) by up to this over 100 m.</summary>
    public float SideScatterAt100Meters { get; init; } = 0.06f;
    /// <summary>The wake starts this far from the muzzle.</summary>
    public float StartMeters { get; init; } = 2.5f;
    public float LifeSeconds { get; init; } = 0.9f;
    public float Width { get; init; } = 0.03f;
    /// <summary>How fast the wake spreads (metres of width per second).</summary>
    public float WidthGrowth { get; init; } = 0.22f;
    /// <summary>How hard the wake bends what is behind it (share of the screen).</summary>
    public float Distortion { get; init; } = 0.01f;
    /// <summary>A faint whiteness in the wake (0: pure refraction).</summary>
    public float Vapor { get; init; } = 0.16f;
    /// <summary>Share of the wind's speed the wake drifts at.</summary>
    public float WindCarry { get; init; } = 0.85f;
    /// <summary>How bright the round itself is (0: only the wake shows).</summary>
    public float HeadGlow { get; init; } = 0.6f;

    public void Validate(Checks c, string at)
    {
        c.NotNegative($"{at}.arcAt100Meters", ArcAt100Meters);
        c.NotNegative($"{at}.windBowAt100Meters", WindBowAt100Meters);
        c.Range($"{at}.variation", Variation, 0, 0.9f);
        c.NotNegative($"{at}.sideScatterAt100Meters", SideScatterAt100Meters);
        c.NotNegative($"{at}.startMeters", StartMeters);
        c.Range($"{at}.lifeSeconds", LifeSeconds, 0.05f, 5);
        c.Positive($"{at}.width", Width);
        c.NotNegative($"{at}.widthGrowth", WidthGrowth);
        c.Range($"{at}.distortion", Distortion, 0, 0.1f);
        c.Fraction($"{at}.vapor", Vapor);
        c.Range($"{at}.windCarry", WindCarry, 0, 2);
        c.Fraction($"{at}.headGlow", HeadGlow);
    }
}

/// <summary>Names of sound recipes in sounds.json ("" plays nothing).</summary>
public sealed class WeaponSounds
{
    public string Shot { get; init; } = "";
    public string Dry { get; init; } = "";
    public string MagOut { get; init; } = "";
    public string MagIn { get; init; } = "";
    public string Bolt { get; init; } = "";
    public string Cycle { get; init; } = "";
    public string ShellIn { get; init; } = "";
    public string Shell { get; init; } = "";
    public string LowAmmo { get; init; } = "";
    public string Raise { get; init; } = "";
    /// <summary>Aiming in: the cloth and kit as it comes up.</summary>
    public string AimIn { get; init; } = "";
    /// <summary>Reaching the eye: the stock meeting the cheek and the shoulder.</summary>
    public string AimSeat { get; init; } = "";
    public string AimOut { get; init; } = "";
    /// <summary>An empty magazine hitting the floor.</summary>
    public string MagDrop { get; init; } = "";
    /// <summary>The charging handle pulled back (it slamming home is <see cref="Bolt"/>).</summary>
    public string Charge { get; init; } = "";
    /// <summary>The new magazine's top catching in the well (the arms' clip: the end of the guide).</summary>
    public string MagCatch { get; init; } = "";
    /// <summary>The palm meeting the magazine's floor plate to drive it home (the clip's drive); its seating is <see cref="MagIn"/>.</summary>
    public string MagDrive { get; init; } = "";

    public IEnumerable<(string Key, string Name)> All()
    {
        yield return ("magDrop", MagDrop);
        yield return ("charge", Charge);
        yield return ("magCatch", MagCatch);
        yield return ("magDrive", MagDrive);
        yield return ("aimIn", AimIn);
        yield return ("aimSeat", AimSeat);
        yield return ("aimOut", AimOut);
        yield return ("shot", Shot);
        yield return ("dry", Dry);
        yield return ("magOut", MagOut);
        yield return ("magIn", MagIn);
        yield return ("bolt", Bolt);
        yield return ("cycle", Cycle);
        yield return ("shellIn", ShellIn);
        yield return ("shell", Shell);
        yield return ("lowAmmo", LowAmmo);
        yield return ("raise", Raise);
    }
}
