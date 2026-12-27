extends RefCounted
## The same value-ID localization for the current terminal recap and an old
## history row. No saved translated words, no gameplay/model lookup by name.
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const StagedBosses := preload("res://scripts/bosses/staged_bosses.gd")
const Signs := preload("res://scripts/world/district_waymarks.gd")

static func _t(key: String) -> String:
	return TranslationServer.translate(key)

static func elapsed(ms: int) -> String:
	var secs:=floori(ms/1000.0)
	return "%d:%02d"%[floori(secs/60.0),secs%60]

static func district_name(id: StringName, unknown: String = "No seal chosen") -> String:
	if id==&"":return _t("No seal chosen")
	return _t(Signs.SHORT.get(id,unknown))

static func boss_name(id: StringName, fallback: String) -> String:
	var entry:=Roster.definition(id)
	if not entry.is_empty():return _t(entry.name)
	entry=StagedBosses.definition(id)
	if not entry.is_empty():return _t(entry.name)
	return _t(fallback)

static func wound_text(attacker: StringName, kind: StringName) -> String:
	if kind==&"":return _t("No hits taken")
	var enemy:=EnemyRegistry.get_enemy(attacker)
	var who:=boss_name(attacker,"Unknown source")
	if enemy!=null:who=_t(enemy.display_name)
	var move: String
	match kind:
		&"melee":move=_t("Melee strike")
		&"root_snare":move=_t("Root snare")
		&"lunge":move=_t("Lunge")
		&"bolt":move=_t("Magic bolt")
		&"marsh_island":move=_t("Marsh ember")
		&"paw":move=_t("Paw swipe")
		&"disc":move=_t("Disc pulse")
		&"ring":move=_t("Ring pulse")
		&"trample":move=_t("Trampling charge")
		&"pounce":move=_t("Pounce landing")
		&"counter_pounce":move=_t("Counterpounce landing")
		&"lunar_arc":move=_t("Lunar crescent")
		_:move=_t("Unknown attack")
	if kind==&"unattributed" and attacker==&"":return _t("Unidentified hit")
	return who+"\n"+move
