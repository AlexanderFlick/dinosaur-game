class_name Species
extends RefCounted
## Data for every dinosaur in the game: body plan (used by DinoBody to generate the
## mesh and skeleton) and behaviour numbers (used by the AI).
##
## Body plan units are metres. `f` is distance forward from the model origin, `y` is
## height, `x` is distance from the centre line. The origin sits on the ground under
## the hips for bipeds and under the middle of the body for quadrupeds.
##
## spine keys: [f, y, half_width, radius_up, radius_down, bone]
## Bones along the spine: tail5..tail1, hips (root), spine1, spine2, neck1, neck2, head.
##
## To add a species, copy an entry, change the numbers and add it to ALL.

const RAPTOR := {
	"id": "raptor",
	"name": "Velociraptor",
	"quadruped": false,
	"spine": [
		[-2.30, 1.12, 0.012, 0.012, 0.012, "tail5"],
		[-1.85, 1.10, 0.028, 0.030, 0.030, "tail4"],
		[-1.40, 1.09, 0.045, 0.050, 0.050, "tail3"],
		[-0.95, 1.08, 0.065, 0.075, 0.078, "tail2"],
		[-0.50, 1.07, 0.105, 0.120, 0.130, "tail1"],
		[-0.05, 1.06, 0.170, 0.200, 0.225, "hips"],
		[0.30, 1.05, 0.190, 0.210, 0.270, "spine1"],
		[0.60, 1.08, 0.170, 0.200, 0.245, "spine2"],
		[0.80, 1.18, 0.110, 0.130, 0.150, "neck1"],
		[0.95, 1.37, 0.078, 0.092, 0.100, "neck2"],
		[1.06, 1.54, 0.072, 0.082, 0.086, "head"],
	],
	"head": {"len": 0.50, "w": 0.088, "h": 0.078, "jaw": 0.052, "pitch": -7.0, "teeth": 11, "tooth": 0.034, "beak": false, "eye": 0.026},
	"leg": {"hip": [0.15, 1.00, -0.02], "knee": [0.17, 0.66, 0.24], "ankle": [0.16, 0.34, -0.14], "toe": [0.16, 0.07, 0.04],
		"r": [0.125, 0.088, 0.046, 0.04], "toe_len": 0.24, "toe_r": 0.03, "claw": 0.07, "sickle": true},
	"arm": {"shoulder": [0.16, 0.97, 0.60], "elbow": [0.19, 0.79, 0.50], "wrist": [0.18, 0.71, 0.68], "hand": [0.17, 0.65, 0.80],
		"r": [0.05, 0.04, 0.03, 0.026], "claws": 3, "claw": 0.10, "is_leg": false},
	"feathers": true,
	"stride_walk": 1.4, "stride_run": 4.0, "leg_swing": 0.78, "bob": 0.055,
	"walk": 2.6, "run": 16.0, "accel": 26.0, "turn": 6.5,
	"health": 85.0, "damage": 13.0, "attack_range": 1.3, "attack_cd": 1.0,
	"radius": 0.45, "seg": [-0.7, 1.0], "height": 1.5, "size_class": 0,
	"base_color": Color(0.34, 0.27, 0.17), "belly_color": Color(0.74, 0.66, 0.50), "pattern_color": Color(0.09, 0.07, 0.05),
	"eye_color": Color(0.95, 0.62, 0.08), "pattern": 1, "pattern_scale": 1.0, "scale_size": 85.0,
	"meat": 40.0,
}

const GALLIMIMUS := {
	"id": "gallimimus",
	"name": "Gallimimus",
	"quadruped": false,
	"spine": [
		[-2.45, 1.50, 0.012, 0.012, 0.012, "tail5"],
		[-1.95, 1.50, 0.030, 0.032, 0.032, "tail4"],
		[-1.45, 1.49, 0.052, 0.055, 0.055, "tail3"],
		[-0.98, 1.48, 0.080, 0.085, 0.090, "tail2"],
		[-0.50, 1.47, 0.125, 0.140, 0.150, "tail1"],
		[-0.05, 1.46, 0.200, 0.235, 0.260, "hips"],
		[0.35, 1.45, 0.220, 0.245, 0.300, "spine1"],
		[0.70, 1.50, 0.190, 0.220, 0.255, "spine2"],
		[0.93, 1.68, 0.105, 0.115, 0.125, "neck1"],
		[1.04, 1.88, 0.075, 0.080, 0.085, "neck1"],
		[1.12, 2.10, 0.064, 0.068, 0.070, "neck2"],
		[1.18, 2.30, 0.058, 0.060, 0.062, "neck2"],
		[1.24, 2.46, 0.055, 0.058, 0.058, "head"],
	],
	"head": {"len": 0.36, "w": 0.062, "h": 0.056, "jaw": 0.03, "pitch": -4.0, "teeth": 0, "tooth": 0.0, "beak": true, "eye": 0.03},
	"leg": {"hip": [0.17, 1.38, -0.02], "knee": [0.19, 0.95, 0.30], "ankle": [0.18, 0.50, -0.16], "toe": [0.18, 0.08, 0.05],
		"r": [0.145, 0.088, 0.046, 0.04], "toe_len": 0.27, "toe_r": 0.03, "claw": 0.05, "sickle": false},
	"arm": {"shoulder": [0.19, 1.37, 0.68], "elbow": [0.21, 1.12, 0.60], "wrist": [0.20, 0.94, 0.78], "hand": [0.19, 0.84, 0.90],
		"r": [0.045, 0.036, 0.028, 0.022], "claws": 3, "claw": 0.07, "is_leg": false},
	"feathers": false,
	"stride_walk": 1.8, "stride_run": 4.8, "leg_swing": 0.8, "bob": 0.06,
	"walk": 2.0, "run": 15.2, "accel": 20.0, "turn": 3.4,
	"health": 60.0, "damage": 8.0, "attack_range": 1.6, "attack_cd": 1.6,
	"radius": 0.55, "seg": [-0.8, 1.0], "height": 2.5, "size_class": 0,
	"base_color": Color(0.46, 0.38, 0.26), "belly_color": Color(0.80, 0.74, 0.60), "pattern_color": Color(0.24, 0.17, 0.10),
	"eye_color": Color(0.12, 0.08, 0.04), "pattern": 4, "pattern_scale": 1.2, "scale_size": 80.0,
	"meat": 70.0,
}

const TRICERATOPS := {
	"id": "triceratops",
	"name": "Triceratops",
	"quadruped": true,
	"spine": [
		[-4.10, 1.15, 0.020, 0.020, 0.020, "tail5"],
		[-3.60, 1.38, 0.060, 0.065, 0.065, "tail4"],
		[-3.10, 1.60, 0.120, 0.130, 0.130, "tail3"],
		[-2.60, 1.80, 0.200, 0.210, 0.220, "tail2"],
		[-2.10, 1.95, 0.330, 0.340, 0.370, "tail1"],
		[-1.40, 2.05, 0.620, 0.550, 0.700, "hips"],
		[-0.40, 2.00, 0.740, 0.560, 0.860, "spine1"],
		[0.60, 1.90, 0.680, 0.520, 0.760, "spine2"],
		[1.25, 1.86, 0.440, 0.400, 0.440, "neck1"],
		[1.58, 1.82, 0.380, 0.350, 0.370, "neck2"],
		[1.82, 1.77, 0.350, 0.330, 0.330, "head"],
	],
	"head": {"len": 1.55, "w": 0.37, "h": 0.33, "jaw": 0.2, "pitch": -24.0, "teeth": 0, "tooth": 0.0, "beak": true, "eye": 0.05,
		"frill": [0.95, 0.80], "horns": [0.95, 0.32]},
	"leg": {"hip": [0.50, 1.75, -1.40], "knee": [0.56, 1.10, -1.12], "ankle": [0.56, 0.52, -1.45], "toe": [0.56, 0.13, -1.36],
		"r": [0.37, 0.26, 0.19, 0.21], "toe_len": 0.16, "toe_r": 0.085, "claw": 0.06, "sickle": false},
	"arm": {"shoulder": [0.52, 1.55, 0.62], "elbow": [0.63, 0.95, 0.46], "wrist": [0.61, 0.32, 0.60], "hand": [0.61, 0.11, 0.64],
		"r": [0.29, 0.21, 0.17, 0.19], "claws": 3, "claw": 0.06, "is_leg": true},
	"feathers": false,
	"stride_walk": 2.8, "stride_run": 5.4, "leg_swing": 0.5, "bob": 0.07,
	"walk": 1.5, "run": 11.5, "accel": 7.0, "turn": 1.5,
	"health": 1000.0, "damage": 42.0, "attack_range": 3.6, "attack_cd": 2.2,
	"radius": 1.05, "seg": [-1.9, 2.6], "height": 2.7, "size_class": 2,
	"front_armor": 0.35,
	"base_color": Color(0.33, 0.30, 0.24), "belly_color": Color(0.62, 0.56, 0.44), "pattern_color": Color(0.17, 0.13, 0.10),
	"eye_color": Color(0.20, 0.12, 0.05), "pattern": 4, "pattern_scale": 2.2, "scale_size": 34.0,
	"meat": 400.0,
}

const TYRANNOSAUR := {
	"id": "tyrannosaur",
	"name": "Tyrannosaurus",
	"quadruped": false,
	"spine": [
		[-6.00, 3.05, 0.030, 0.030, 0.030, "tail5"],
		[-5.00, 3.12, 0.100, 0.110, 0.110, "tail4"],
		[-4.00, 3.20, 0.200, 0.220, 0.220, "tail3"],
		[-3.00, 3.24, 0.380, 0.420, 0.440, "tail2"],
		[-1.80, 3.24, 0.600, 0.640, 0.700, "tail1"],
		[-0.20, 3.20, 0.900, 0.860, 1.150, "hips"],
		[1.00, 3.15, 1.000, 0.880, 1.350, "spine1"],
		[2.10, 3.30, 0.860, 0.820, 1.100, "spine2"],
		[2.80, 3.70, 0.620, 0.600, 0.700, "neck1"],
		[3.20, 4.12, 0.520, 0.520, 0.560, "neck2"],
		[3.48, 4.46, 0.470, 0.470, 0.470, "head"],
	],
	"head": {"len": 1.62, "w": 0.47, "h": 0.44, "jaw": 0.32, "pitch": -9.0, "teeth": 12, "tooth": 0.13, "beak": false, "eye": 0.055},
	"leg": {"hip": [0.55, 3.00, -0.10], "knee": [0.62, 1.95, 0.78], "ankle": [0.60, 0.95, -0.42], "toe": [0.60, 0.20, 0.20],
		"r": [0.52, 0.33, 0.18, 0.17], "toe_len": 0.72, "toe_r": 0.11, "claw": 0.2, "sickle": false},
	"arm": {"shoulder": [0.60, 2.86, 2.10], "elbow": [0.66, 2.52, 1.96], "wrist": [0.63, 2.32, 2.24], "hand": [0.61, 2.22, 2.38],
		"r": [0.10, 0.08, 0.06, 0.05], "claws": 2, "claw": 0.14, "is_leg": false},
	"feathers": false,
	"stride_walk": 4.2, "stride_run": 7.5, "leg_swing": 0.6, "bob": 0.16,
	"walk": 2.8, "run": 10.5, "accel": 5.5, "turn": 1.25,
	"health": 2800.0, "damage": 62.0, "attack_range": 4.6, "attack_cd": 2.6,
	"radius": 1.4, "seg": [-2.2, 3.6], "height": 4.9, "size_class": 2,
	"base_color": Color(0.25, 0.21, 0.16), "belly_color": Color(0.58, 0.50, 0.38), "pattern_color": Color(0.08, 0.06, 0.05),
	"eye_color": Color(0.85, 0.35, 0.05), "pattern": 2, "pattern_scale": 3.0, "scale_size": 26.0,
	"meat": 900.0,
}

const ALL := {
	"raptor": RAPTOR,
	"gallimimus": GALLIMIMUS,
	"triceratops": TRICERATOPS,
	"tyrannosaur": TYRANNOSAUR,
}


static func by_id(id: String) -> Dictionary:
	return ALL[id]


## Model-space position for a [x, y, f] triple (forward is -Z in Godot).
static func pos(v: Array, side: float = 1.0) -> Vector3:
	return Vector3(float(v[0]) * side, float(v[1]), -float(v[2]))
