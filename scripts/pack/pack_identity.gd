class_name PackIdentity
extends RefCounted
## Who each raptor in the pack is: a name, a marking and its old scars.
##
## Everything comes from one number, the order in which the raptor joined the pack, so the
## first raptor is the same animal every time the game is played. A raptor that dies takes
## its number with it: the one that replaces it is somebody new (PackManager hands the
## numbers out).
##
## The marking and the scars are drawn by shaders/dino_marks.gdshaderinc, on the bought
## model and on the generated body alike. Game.pack_look() turns what is chosen here into
## the look a body is built with.

## Given in this order. After the last, the list starts again with "II" after the name.
const NAMES := [
	"Kestrel", "Rook", "Sable", "Flint", "Bramble", "Ember", "Thorn", "Shrike", "Ash", "Moss",
	"Wren", "Slate", "Hazel", "Fern", "Onyx", "Briar", "Dusk", "Cinder", "Marrow", "Pike",
	"Thistle", "Vesper", "Juno", "Rust", "Sorrel", "Lark", "Jet", "Nettle", "Quill", "Garnet",
	"Tansy", "Burr", "Sedge", "Kite", "Merlin", "Gale", "Tarn", "Osier", "Lichen", "Yarrow",
]

## The markings, by the number the shader knows them by.
enum Mark { PLAIN, STRIPE, BANDS, HOOD, DAPPLE, RINGS, BLAZE }

## What each marking is called on the nameplate.
const MARK_WORDS := ["plain", "stripe-backed", "banded", "hooded", "dappled", "ring-tailed", "pale-shouldered"]

## Which marking each raptor gets, in turn, so that a pack of seven has one of each.
const MARK_ORDER := [Mark.BANDS, Mark.HOOD, Mark.RINGS, Mark.STRIPE, Mark.DAPPLE, Mark.BLAZE, Mark.PLAIN]

## Where a scar can be, as the bits the shader reads.
const SCAR_SNOUT := 1
const SCAR_NECK := 2
const SCAR_FLANK := 4
const SCAR_HIP := 8
const SCAR_TAIL := 16
const SCAR_WORDS := {SCAR_SNOUT: "scarred snout", SCAR_NECK: "scarred neck", SCAR_FLANK: "clawed flank", SCAR_HIP: "scarred hip", SCAR_TAIL: "scarred tail"}

## How many scars each raptor carries, in turn: most have one or none, and a pack of six
## has one old fighter.
const SCAR_COUNTS := [0, 1, 0, 2, 1, 3, 1, 0, 2, 0, 1, 0]


static func name_of(n: int) -> String:
	var base: String = NAMES[n % NAMES.size()]
	var round_no := n / NAMES.size()
	if round_no == 0:
		return base
	return "%s %s" % [base, ["II", "III", "IV", "V", "VI"][mini(round_no - 1, 4)]]


## Everything about raptor number `n`: "name", "mark" (a Mark), "pale" (the marking is
## lighter than the hide instead of darker), "strength", "size" and "seed" for the
## marking, "scars" and "scar_sides" (bits), "words" (a line for the nameplate) and
## "scar_words" (the same without the marking, for when packmates do not vary).
static func make(n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 104729 * (n + 1) + 13
	var mark: int = MARK_ORDER[n % MARK_ORDER.size()]
	var pale := mark == Mark.BLAZE or ((mark == Mark.BANDS or mark == Mark.DAPPLE or mark == Mark.RINGS) and rng.randf() < 0.3)
	var count: int = SCAR_COUNTS[n % SCAR_COUNTS.size()]
	var sites := [SCAR_SNOUT, SCAR_NECK, SCAR_FLANK, SCAR_HIP, SCAR_TAIL]
	# (The first scar goes round the sites in turn, so that neighbours differ.)
	if count > 0:
		sites.push_front(sites.pop_at((n * 2) % sites.size()))
	var scars := 0
	var words: Array[String] = []
	var scar_words: Array[String] = []
	if mark != Mark.PLAIN:
		words.append(String(MARK_WORDS[mark]))
	for i in count:
		var site: int = sites.pop_at(0 if i == 0 else rng.randi_range(0, sites.size() - 1))
		scars |= site
		words.append(String(SCAR_WORDS[site]))
		scar_words.append(String(SCAR_WORDS[site]))
	return {
		"name": name_of(n),
		"mark": mark,
		"pale": pale,
		"strength": rng.randf_range(0.7, 0.92),
		"size": rng.randf_range(0.85, 1.25),
		"seed": rng.randf(),
		"scars": scars,
		"scar_sides": rng.randi_range(0, 31),
		"words": ", ".join(words),
		"scar_words": ", ".join(scar_words),
	}
