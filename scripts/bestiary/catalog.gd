extends RefCounted
## The actual RUN pools, not the larger prototype design table. Keys are save/API identifiers,
## independent of display names, artwork and page positions.
const SEEN := 1
const CAUGHT := 2
const OFFERED := 4
const DEFEATED := 8
const GOD := "boss/great_one" # Frozen v1 Godfall credit.
const ORACLE := "boss/veiled_oracle"
const REGENT := "boss/briar_regent"
## Only playable encounters. Key by the packed scene actually used by LevelFlow, not node
## names or display text. A multi-variant boss roster can supply definitions at this seam.
const BOSS_FOLIOS := {
	"res://scenes/entities/great_one.tscn": {"id": &"great_one", "title": "The Great One"},
	"res://scenes/entities/bosses/veiled_oracle.tscn": {"id": &"veiled_oracle", "title": "The Veiled Oracle"},
	"res://scenes/entities/bosses/briar_regent.tscn": {"id": &"briar_regent", "title": "The Briar Regent"}
}
const SHELVES := ["Familiars", "Adversaries", "Divinities"]
const HINTS := {
	"normal_cat": "Watch which way it bolts. A tired cat gives you time to finish a catch.",
	"fat_cat": "An easy catch, but a heavy passenger. Carry it closer before throwing.",
	"black_cat": "Its blink can break your approach. Wait for it to reappear before chasing.",
	"ghost_cat": "Watch its outline: an ethereal cat cannot be held. Catch it while it is solid.",
	"golden_cat": "Fast and difficult to catch. Follow its escape rather than committing to an early grab.",
	"shadow_creature": "The Ash Feral follows the pilgrim, not the cat. Step out of its marked swipe.",
	"fast_shadow": "The narrow shadow lunges along its tell. Sidestep the line, then strike during recovery.",
	"skeleton_cultist": "It keeps its distance and throws bolts. Cross the firing line instead of following it.",
	"tiny_demon": "Watch the cats as well as yourself. This thief can seize a loose cat and run away.",
	"great_one": "The altar's answer is a paw, not a blessing. Leave the marked ground before the swipe lands.",
	"veiled_oracle": "When the disc lights up, step outside it. When only the ring lights up, the middle is safe.",
	"briar_regent": "When the strip lights up, step aside. Strike while the Regent recovers from its charge."
}
const NOTES := {
	"shadow_creature": "The ash kept the shape of the animal after the animal had gone.",
	"fast_shadow": "Its shadow arrives first. Its feet rarely touch the same patch of earth twice.",
	"skeleton_cultist": "A congregation of one, still reciting its last service.",
	"tiny_demon": "The margins of this page are full of tiny, paw-shaped corrections.",
	"great_one": "Pilgrims call the clearing empty. The thing asleep beneath it disagrees.",
	"veiled_oracle": "No one saw the Sphynx draw its first circle. The stone remembers every one since.",
	"briar_regent": "Its crown takes root wherever its paws break the earth."
}

var pages: Dictionary = {}
var shelves := [[], [], []]

func _init() -> void:
	for d in CatRegistry.spawnable():
		_add(0, "cat/", d.id, d.display_name, d.description, "%s   ·   %d base energy" % [
			String(CatDefinition.Rarity.keys()[d.rarity]).capitalize(), d.ritual_energy])
	for d in EnemyRegistry.archive_v1():
		_add(1, "enemy/", d.id, d.display_name, NOTES.get(String(d.id), ""), "Hunt encounter")
	for data in BOSS_FOLIOS.values():
		_add(2, "boss/", data.id, data.title, NOTES.get(String(data.id), ""), "Ritual encounter")

func boss_id(scene_path: String) -> String:
	if not BOSS_FOLIOS.has(scene_path): return ""
	return "boss/" + String(BOSS_FOLIOS[scene_path].id)

func _add(shelf: int, prefix: String, raw: StringName, title: String, lore: String, tag: String) -> void:
	var id := prefix + String(raw)
	pages[id] = {"id": id, "raw": String(raw), "shelf": shelf, "title": title, "lore": lore,
		"hint": HINTS.get(String(raw), "Observe this creature in the clearing."), "tag": tag}
	shelves[shelf].append(id)

func allowed(id: String) -> int:
	if not pages.has(id): return 0
	return (SEEN | CAUGHT | OFFERED) if pages[id].shelf == 0 else (SEEN | DEFEATED)
