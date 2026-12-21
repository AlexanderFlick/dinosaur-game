# Recordings

The rifle's sounds (`gun/data/sounds.json`) are generated first. A layer can also play a recording from this folder
(`"type": "sample", "file": "third_party/<name>/<file>.wav"`, cut with `from` and `to`), when one sounds better than
anything the synth makes. A downloaded recording goes in `third_party/<name>/` with a `SOURCE.md` naming where it came
from, its author and its licence, and only if that licence is CC0 (or CC BY, with Alex's say-so and its credit in the
menu's Controls tab): this repo is public.

A recording whose licence does not let it be shared as it is (a paid one, or Pixabay's: free to use, not to be passed
on) lives in `local/` instead, on the owner's machine only: the folder is git-ignored, and its `SOURCE.md` sits beside
it there. The recipe that plays one names a made stand-in (`"orElse": "<another sound>"`), which plays wherever the
recording is missing, so the game works without it. The lab's reload uses one such recording
(`local/gun-mag-insert-1.wav`); copy the lab's `godot/sounds/local/` folder here to hear it in this game too.

Godot does not import this folder (`.gdignore`): the game reads the `.wav` files as they are when it renders the sounds.
