using System.Collections.Generic;
using System.Text.Json;
using Godot;
using FpsStudy.Boot;
using FpsStudy.Rules.Util;
using FpsStudy.Rules.Weapons;

namespace FpsStudy.Weapons;

/// <summary>
/// One of the arms' reload clips and its moments (arms.json, written by tools/hands_model with the clip): the stages it
/// is pinned by, when the new magazine is in play and when the left hand carries it by its body (gripped low, from the
/// pouch to the seat; an older clip let go at the end of the guide and the magazine waited in the well,
/// <see cref="ArmsRig.PartialMeters"/> short of seated, for the palm to drive it home), when it catches in the well and
/// when the drive starts, and on an empty reload when the right hand holds the charging handle and when it starts
/// pulling it. Times are fractions of the clip.
/// </summary>
public sealed class ArmsClip
{
    public string Name = "";
    public ClipMarks Marks;
    public float HeldFrom, HeldTo;
    /// <summary>When the left hand carries the new magazine by its body (-1: it carries it by the base the whole time).</summary>
    public float GuideFrom = -1, GuideTo = -1;
    /// <summary>When the magazine's top catches in the well, short of seated (the knock and its sound; -1: none).</summary>
    public float Catch = -1;
    /// <summary>When the hand starts to drive the caught magazine home (-1: none).</summary>
    public float Drive = -1;
    public float ChargeFrom = -1, ChargeTo = -1, Pull = -1;
    internal Animation Animation = null!;
    internal int[] Tracks = System.Array.Empty<int>();
    internal int[] Bones = System.Array.Empty<int>();
    internal Animation.TrackType[] Types = System.Array.Empty<Animation.TrackType>();

    public bool Holds(float t) => t >= HeldFrom && t < HeldTo;
    public bool Guides(float t) => GuideFrom >= 0 && t >= GuideFrom && t < GuideTo;
    /// <summary>The magazine is in the well, short of seated, waiting for the palm (from the end of the guide to the seat).</summary>
    public bool Waits(float t) => GuideTo >= 0 && t >= GuideTo && t < HeldTo;
    public bool Charges(float t) => ChargeFrom >= 0 && t >= ChargeFrom && t < ChargeTo;
}

/// <summary>
/// The player's arms on the gun (tools/hands_model): a model skinned to its skeleton, standing in the hold (the
/// skeleton's rest), with two reload clips. Through a reload the gun view samples a clip at the time
/// <see cref="ReloadClip"/> maps the reload's progress to, blended with the hold, so a reload cut short eases back.
/// The hold and the clips say where each hand is on the gun; <see cref="Reach"/> then hangs the arms from the body's
/// shoulders to those hands. Nothing allocates per frame: the clips' tracks are matched to bones once.
/// </summary>
public sealed class ArmsRig
{
    public ArmsClip Tactical { get; private init; } = null!;
    public ArmsClip Empty { get; private init; } = null!;
    /// <summary>How far short of seated the new magazine catches in the well, where it waits for the palm.</summary>
    public float PartialMeters { get; private init; }
    /// <summary>How far the charging handle comes back in the clip.</summary>
    public float ChargeMeters { get; private init; }

    private Skeleton3D _skeleton = null!;
    private Transform3D _skeletonInSkin;
    private int _magHand, _chargeHand;
    private Quaternion[] _restRotation = null!;
    private Vector3[] _restPosition = null!, _restScale = null!;
    private bool _atRest = true;
    private Chain _left = null!, _right = null!;
    /// <summary>Metres per unit of the skeleton's space.</summary>
    private float _toMeters = 1;

    /// <summary>
    /// One arm's bones from the shoulder to the hand (the upper arm is a root bone), how long each is in the skeleton's
    /// space, the hand's turn in the forearm's frame with the wrist straight (the model's bind pose, its unposed shape),
    /// and where the wrist is in the hold.
    /// </summary>
    private sealed class Chain
    {
        public int Upper, Fore, Hand;
        public float UpperLength, ForeLength;
        public Quaternion Neutral = Quaternion.Identity;
        public Vector3 HoldWrist;
    }

    /// <summary>Where the skeleton sits in the skin's space (the gun's).</summary>
    public Transform3D SkeletonInSkin => _skeletonInSkin;

    /// <summary>
    /// How much the left hand is carrying the gun on the handguard: 1 in the hold, falling to 0 as the hold or the clip
    /// takes it more than a few centimetres from there (to fetch a magazine). Updated by <see cref="Pose"/> and <see cref="Rest"/>.
    /// </summary>
    public float LeftSupport { get; private set; } = 1;

    /// <summary>The rig for an arms model already under the skin's root, or null (logged) when a part is missing.</summary>
    public static ArmsRig? Make(Node3D arms, Node3D skinRoot, string infoPath)
    {
        var skeleton = arms.FindChildren("*", nameof(Skeleton3D), true, false) is { Count: > 0 } found ? found[0] as Skeleton3D : null;
        var player = arms.FindChildren("*", nameof(AnimationPlayer), true, false) is { Count: > 0 } players ? players[0] as AnimationPlayer : null;
        if (skeleton is null || player is null || !FileAccess.FileExists(infoPath))
        {
            Log.Line("Gun", $"The arms have no {(skeleton is null ? "skeleton" : player is null ? "clips" : infoPath)}: they hold still.");
            return null;
        }
        using var info = JsonDocument.Parse(FileAccess.GetFileAsString(infoPath));
        var root = info.RootElement;
        int Bone(string name) => skeleton.FindBone(name) is var b and >= 0 ? b : skeleton.FindBone(name.Replace('.', '_'));
        int bones = skeleton.GetBoneCount();
        var rig = new ArmsRig
        {
            ChargeMeters = root.TryGetProperty("chargeMeters", out var cm) ? cm.GetSingle() : 0.07f,
            PartialMeters = root.TryGetProperty("partialMeters", out var pm) ? pm.GetSingle() : 0,
            Tactical = Clip(player, skeleton, root, "ReloadTactical"),
            Empty = Clip(player, skeleton, root, "ReloadEmpty"),
            _skeleton = skeleton,
            _skeletonInSkin = GunSkin.RelativeTo(skeleton, skinRoot),
            _magHand = Bone(root.GetProperty("magHand").GetString()!),
            _chargeHand = Bone(root.GetProperty("chargeHand").GetString()!),
            _restRotation = new Quaternion[bones],
            _restPosition = new Vector3[bones],
            _restScale = new Vector3[bones],
            _left = MakeChain(skeleton, Bone, "L"),
            _right = MakeChain(skeleton, Bone, "R"),
        };
        if (rig._left.Upper < 0 || rig._left.Fore < 0 || rig._left.Hand < 0 || rig._right.Upper < 0 || rig._right.Fore < 0 || rig._right.Hand < 0)
        {
            Log.Line("Gun", "The arms lack an upper_arm, forearm or hand bone: they hold still.");
            return null;
        }
        for (int b = 0; b < bones; b++)
        {
            var rest = skeleton.GetBoneRest(b);
            rig._restRotation[b] = rest.Basis.GetRotationQuaternion().Normalized();
            rig._restPosition[b] = rest.Origin;
            rig._restScale[b] = rest.Basis.Scale;
        }
        rig._toMeters = rig._skeletonInSkin.Basis.Scale.X;
        // The wrists' straight turn, from the skin's bind pose (the shape the mesh was made in).
        Skin? skin = null;
        foreach (var node in arms.FindChildren("*", nameof(MeshInstance3D), true, false))
            if (node is MeshInstance3D { Skin: { } found2 }) skin = found2;
        foreach (var chain in new[] { rig._left, rig._right })
        {
            if (skin is not null && Bind(skin, skeleton, chain.Fore) is { } fore && Bind(skin, skeleton, chain.Hand) is { } hand)
                chain.Neutral = (fore.AffineInverse() * hand).Basis.Orthonormalized().GetRotationQuaternion().Normalized();
            else
            {
                chain.Neutral = rig._restRotation[chain.Hand];
                Log.Line("Gun", "The arms' skin has no bind pose for the wrists: their hold stands in for straight.");
            }
        }
        player.Active = false; // the clips are sampled here, not played
        return rig;
    }

    /// <summary>A bone's place in the skeleton's space when the skin was bound to it (null if the skin does not bind it).</summary>
    private static Transform3D? Bind(Skin skin, Skeleton3D skeleton, int bone)
    {
        string name = skeleton.GetBoneName(bone);
        for (int i = 0; i < skin.GetBindCount(); i++)
            if (skin.GetBindBone(i) == bone || skin.GetBindName(i) == name) return skin.GetBindPose(i).AffineInverse();
        return null;
    }

    private static Chain MakeChain(Skeleton3D skeleton, System.Func<string, int> bone, string side)
    {
        var chain = new Chain { Upper = bone($"upper_arm.{side}"), Fore = bone($"forearm.{side}"), Hand = bone($"hand.{side}") };
        if (chain.Upper < 0 || chain.Fore < 0 || chain.Hand < 0) return chain;
        var upper = skeleton.GetBoneGlobalRest(chain.Upper).Origin;
        var fore = skeleton.GetBoneGlobalRest(chain.Fore).Origin;
        chain.HoldWrist = skeleton.GetBoneGlobalRest(chain.Hand).Origin;
        chain.UpperLength = upper.DistanceTo(fore);
        chain.ForeLength = fore.DistanceTo(chain.HoldWrist);
        return chain;
    }

    private static ArmsClip Clip(AnimationPlayer player, Skeleton3D skeleton, JsonElement root, string name)
    {
        var clip = new ArmsClip { Name = name, Animation = player.GetAnimation(name) };
        var at = root.GetProperty("clips").GetProperty(name);
        float Get(string key, float otherwise) => at.TryGetProperty(key, out var v) ? v.GetSingle() : otherwise;
        clip.Marks = new ClipMarks(Get("magOut", 0.2f), Get("magIn", 0.6f), Get("bolt", float.NaN));
        var held = at.GetProperty("held");
        clip.HeldFrom = held[0].GetSingle();
        clip.HeldTo = held[1].GetSingle();
        if (at.TryGetProperty("guide", out var guide))
        {
            clip.GuideFrom = guide[0].GetSingle();
            clip.GuideTo = guide[1].GetSingle();
            clip.Catch = Get("catch", clip.GuideTo);
            clip.Drive = Get("drive", -1);
        }
        if (at.TryGetProperty("charge", out var charge))
        {
            clip.ChargeFrom = charge[0].GetSingle();
            clip.ChargeTo = charge[1].GetSingle();
        }
        clip.Pull = Get("pull", -1);
        var tracks = new List<int>();
        var bones = new List<int>();
        var types = new List<Animation.TrackType>();
        var animation = clip.Animation;
        for (int i = 0; i < animation.GetTrackCount(); i++)
        {
            var type = animation.TrackGetType(i);
            if (type is not (Animation.TrackType.Position3D or Animation.TrackType.Rotation3D or Animation.TrackType.Scale3D)) continue;
            var path = animation.TrackGetPath(i);
            if (path.GetSubNameCount() == 0) continue;
            int bone = skeleton.FindBone(path.GetSubName(0));
            if (bone < 0) continue;
            tracks.Add(i);
            bones.Add(bone);
            types.Add(type);
        }
        clip.Tracks = tracks.ToArray();
        clip.Bones = bones.ToArray();
        clip.Types = types.ToArray();
        return clip;
    }

    /// <summary>The arms at this point of a clip (a fraction of it), blended with the hold by weight (1: the clip itself).</summary>
    public void Pose(ArmsClip clip, float time, float weight)
    {
        // The arms were hung from the shoulders last frame (Reach), and the clip keys only what moves: Godot's import
        // drops tracks that never change (the bones' positions among them), so the arms start from the hold.
        RestChain(_left);
        RestChain(_right);
        var animation = clip.Animation;
        double at = Mathf.Clamp(time, 0f, 1f) * animation.Length;
        for (int i = 0; i < clip.Tracks.Length; i++)
        {
            int track = clip.Tracks[i], bone = clip.Bones[i];
            switch (clip.Types[i])
            {
                case Animation.TrackType.Rotation3D:
                    _skeleton.SetBonePoseRotation(bone, _restRotation[bone].Slerp(animation.RotationTrackInterpolate(track, at).Normalized(), weight));
                    break;
                case Animation.TrackType.Position3D:
                    _skeleton.SetBonePosePosition(bone, _restPosition[bone].Lerp(animation.PositionTrackInterpolate(track, at), weight));
                    break;
                default:
                    _skeleton.SetBonePoseScale(bone, _restScale[bone].Lerp(animation.ScaleTrackInterpolate(track, at), weight));
                    break;
            }
        }
        _atRest = false;
        float off = Posed(_left.Hand).Origin.DistanceTo(_left.HoldWrist) * _toMeters;
        LeftSupport = 1 - Num.SmoothStep((off - 0.01f) / 0.04f);
    }

    /// <summary>The arms in the hold.</summary>
    public void Rest()
    {
        LeftSupport = 1;
        if (!_atRest)
        {
            for (int b = 0; b < _restRotation.Length; b++)
            {
                _skeleton.SetBonePoseRotation(b, _restRotation[b]);
                _skeleton.SetBonePosePosition(b, _restPosition[b]);
                _skeleton.SetBonePoseScale(b, _restScale[b]);
            }
            _atRest = true;
            return;
        }
        // The fingers are still in the hold; the arms were hung from the shoulders last frame (Reach), so they go back.
        RestChain(_left);
        RestChain(_right);
    }

    private void RestChain(Chain arm)
    {
        RestBone(arm.Upper);
        RestBone(arm.Fore);
        RestBone(arm.Hand);
    }

    private void RestBone(int b)
    {
        _skeleton.SetBonePoseRotation(b, _restRotation[b]);
        _skeleton.SetBonePosePosition(b, _restPosition[b]);
    }

    /// <summary>
    /// Hangs both arms from the body (after <see cref="Pose"/> or <see cref="Rest"/> has put the hands where they go on
    /// the gun): each shoulder where the body has it, each hand kept exactly where it was, the elbow between them bent
    /// toward its pole (<see cref="ArmReach"/>). <paramref name="skinInBody"/> is where the gun's skin is in the eye's space.
    /// </summary>
    public void Reach(Transform3D skinInBody, ArmsConfig c)
    {
        var bodyToSkeleton = (skinInBody * _skeletonInSkin).AffineInverse();
        var up = (bodyToSkeleton.Basis * Vector3.Up).Normalized();
        float maxRise = c.MaxElbowRise / _toMeters;
        Hang(_left, bodyToSkeleton * V.Vec(c.LeftShoulder), bodyToSkeleton.Basis * V.Vec(c.LeftElbow), c.LeftWristLead, c.ForearmTwist, up, maxRise);
        Hang(_right, bodyToSkeleton * V.Vec(c.RightShoulder), bodyToSkeleton.Basis * V.Vec(c.RightElbow), c.RightWristLead, c.ForearmTwist, up, maxRise);
    }

    /// <summary>For the scripted shots: where an elbow is in the skin's space, as drawn.</summary>
    public Vector3 ElbowInSkin(bool left) => _skeletonInSkin * _skeleton.GetBoneGlobalPose(left ? _left.Fore : _right.Fore).Origin;

    /// <summary>For the scripted shots: where a bone's joint (its head) is in the skin's space, as drawn (NaN when there is no such bone).</summary>
    public Vector3 JointInSkin(string bone)
    {
        int i = _skeleton.FindBone(bone);
        return i < 0 ? new Vector3(float.NaN, float.NaN, float.NaN) : _skeletonInSkin * _skeleton.GetBoneGlobalPose(i).Origin;
    }

    /// <summary>
    /// One arm from this shoulder to its hand (all in the skeleton's space). The arm as the hold or the clip has it gives
    /// the hand's place and turn on the gun. The elbow bends toward the body's pole, swung round by the hand toward where
    /// a straight wrist would put it (view.arms.wristLead). The upper arm and the forearm are turned onto the new shoulder
    /// and elbow keeping their turn about the elbow's hinge, so the elbow still folds the way it did; the hand keeps its
    /// turn on the gun, and a share of the wrist's twist away from straight goes to the forearm instead (forearmTwist).
    /// </summary>
    private void Hang(Chain arm, Vector3 shoulder, Vector3 bodyPole, float lead, float twistShare, Vector3 up, float maxRise)
    {
        var s = _skeleton;
        Quaternion uRot = s.GetBonePoseRotation(arm.Upper), fRot = s.GetBonePoseRotation(arm.Fore), hRot = s.GetBonePoseRotation(arm.Hand);
        Vector3 uPos = s.GetBonePosePosition(arm.Upper), fPos = s.GetBonePosePosition(arm.Fore), hPos = s.GetBonePosePosition(arm.Hand);
        // The arm as posed (skeleton space; the upper arm is a root bone).
        var upperTurn = uRot.Normalized();
        var foreTurn = (upperTurn * fRot).Normalized();
        var handTurn = (foreTurn * hRot).Normalized();
        var elbowAt = uPos + upperTurn * fPos;
        var wristAt = elbowAt + foreTurn * hPos;
        var along = hPos.LengthSquared() > 1e-12f ? hPos.Normalized() : Vector3.Up; // the forearm's length, in its own frame

        // Where the forearm would run with the wrist straight: the hand's turn with the wrist's bend taken out.
        var straightFore = (handTurn * arm.Neutral.Inverse()).Normalized() * along;
        var pole = ArmReach.LedPole(shoulder.ToNum(), wristAt.ToNum(), straightFore.ToNum(), arm.ForeLength, bodyPole.ToNum(), lead).ToGodot();
        var solved = ArmReach.Solve(shoulder.ToNum(), wristAt.ToNum(), arm.UpperLength, arm.ForeLength, pole.ToNum(), up.ToNum(), maxRise);
        var newShoulder = solved.Shoulder.ToGodot();
        var newElbow = solved.Elbow.ToGodot();

        // The elbow's hinge, before and after: square to both bones.
        var a0 = (elbowAt - uPos).Normalized();
        var f0 = (wristAt - elbowAt).Normalized();
        var a1 = (newElbow - newShoulder).Normalized();
        var f1 = (wristAt - newElbow).Normalized();
        var hinge0 = Hinge(a0, f0, upperTurn * Vector3.Right);
        var hinge1 = Hinge(a1, f1, HingeToward(pole, a1));
        var newUpper = (Onto(a0, hinge0, a1, hinge1) * upperTurn).Normalized();
        var newFore = (Onto(f0, hinge0, f1, hinge1) * foreTurn).Normalized();

        // The wrist's twist away from straight, shared with the forearm (it turns along its length, as a real one does).
        if (twistShare > 0)
        {
            var twist = TwistAbout((newFore.Inverse() * handTurn).Normalized() * arm.Neutral.Inverse(), along);
            newFore = (newFore * Quaternion.Identity.Slerp(twist, twistShare)).Normalized();
        }

        s.SetBonePosePosition(arm.Upper, newShoulder);
        s.SetBonePoseRotation(arm.Upper, newUpper);
        s.SetBonePoseRotation(arm.Fore, (newUpper.Inverse() * newFore).Normalized());
        s.SetBonePoseRotation(arm.Hand, (newFore.Inverse() * handTurn).Normalized());
    }

    /// <summary>The part of a turn that is about this axis (a unit vector in the same frame), the short way round.</summary>
    private static Quaternion TwistAbout(Quaternion q, Vector3 axis)
    {
        var about = axis * new Vector3(q.X, q.Y, q.Z).Dot(axis);
        var twist = new Quaternion(about.X, about.Y, about.Z, q.W);
        if (twist.LengthSquared() < 1e-10f) return Quaternion.Identity;
        twist = twist.Normalized();
        return twist.W < 0 ? -twist : twist;
    }

    /// <summary>For the scripted shots: how far a wrist is from straight, as drawn: its bend, and its twist about the forearm (degrees).</summary>
    public (float Bend, float Twist) WristTurn(bool left)
    {
        var arm = left ? _left : _right;
        var off = (_skeleton.GetBonePoseRotation(arm.Hand).Normalized() * arm.Neutral.Inverse()).Normalized();
        if (off.W < 0) off = -off;
        var twist = TwistAbout(off, _skeleton.GetBonePosePosition(arm.Hand).Normalized());
        var bend = (off * twist.Inverse()).Normalized();
        if (bend.W < 0) bend = -bend;
        return (Mathf.RadToDeg(bend.GetAngle()), Mathf.RadToDeg(twist.GetAngle()));
    }

    /// <summary>The elbow's hinge axis for an upper arm and forearm running these ways, or (nearly straight) the fallback made square to the upper arm.</summary>
    private static Vector3 Hinge(Vector3 upper, Vector3 fore, Vector3 fallback)
    {
        var n = upper.Cross(fore);
        if (n.LengthSquared() > 1e-8f) return n.Normalized();
        var f = fallback - upper * fallback.Dot(upper);
        return f.LengthSquared() > 1e-8f ? f.Normalized() : HingeToward(-Vector3.Up, upper);
    }

    /// <summary>
    /// The elbow's hinge for an arm running along <paramref name="axis"/> with the elbow out toward <paramref name="v"/>
    /// (the same way round as upper x fore gives: a nearly straight arm bent toward v has upper ~ axis + v, fore ~ axis - v).
    /// </summary>
    private static Vector3 HingeToward(Vector3 v, Vector3 axis)
    {
        var side = v - axis * v.Dot(axis);
        if (side.LengthSquared() < 1e-8f) side = Mathf.Abs(axis.Y) < 0.9f ? Vector3.Up - axis * axis.Y : Vector3.Right - axis * axis.X;
        return side.Normalized().Cross(axis).Normalized();
    }

    /// <summary>The turn that carries the frame (dir, hinge) onto (dir', hinge'): both are made of a bone's direction and the hinge square to it.</summary>
    private static Quaternion Onto(Vector3 dir, Vector3 hinge, Vector3 dirTo, Vector3 hingeTo)
    {
        var from = new Basis(dir, hinge, dir.Cross(hinge));
        var to = new Basis(dirTo, hingeTo, dirTo.Cross(hingeTo));
        return (to * from.Transposed()).GetRotationQuaternion();
    }

    /// <summary>The left hand (which carries the magazine) in the skin's space, as posed now.</summary>
    public Transform3D MagHand => _skeletonInSkin * Posed(_magHand);

    /// <summary>The right hand (which pulls the charging handle) in the skin's space, as posed now.</summary>
    public Transform3D ChargeHand => _skeletonInSkin * Posed(_chargeHand);

    /// <summary>
    /// A bone's place in the skeleton's space as its pose now stands, worked out from the bones' own poses. The
    /// skeleton's cached global poses are not brought up to date while it is outside the scene tree, which is where the
    /// skin's load measures how the magazine and the charging handle sit in the hands.
    /// </summary>
    private Transform3D Posed(int bone)
    {
        var t = Local(bone);
        for (int p = _skeleton.GetBoneParent(bone); p >= 0; p = _skeleton.GetBoneParent(p)) t = Local(p) * t;
        return t;
    }

    private Transform3D Local(int b) =>
        new(new Basis(_skeleton.GetBonePoseRotation(b).Normalized()) * Basis.FromScale(_skeleton.GetBonePoseScale(b)), _skeleton.GetBonePosePosition(b));
}
