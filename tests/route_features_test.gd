extends Node
## Generator metadata is the only evidence for a terrain preview. Even the
## same district/seed must not advertise a feature when preflight rejected it.
const FEATURES := preload("res://scripts/world/route_features.gd")
const FIELDS := {&"forest": &"forest_shortcut", &"swamp": &"swamp_crossing", &"graveyard": &"graveyard_watch", &"ruins": &"ruins_gate"}
const KEYS := {&"forest": "Windfall: cut / cover", &"swamp": "Muddy ford / dry bank", &"graveyard": "Watch aisle / detour", &"ruins": "Postern from far side"}
var checks := 0
var failures := 0
func ck(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("[%s] %s" % ["PASS" if ok else "FAIL",label])

func _ready() -> void:
	var all_found := {}
	for seed_id in range(64):
		var l := WorldLayout.new(seed_id,true,true)
		var good := true
		for zone in FIELDS:
			var field: StringName = FIELDS[zone]
			var original: Dictionary = l.get(field)
			var key := FEATURES.feature_key(l,zone)
			good = good and key == (KEYS[zone] if not original.is_empty() else "")
			if not original.is_empty(): all_found[zone]=true
			l.set(field,{}) # declared omission: exactly the same state as rejected preflight
			good = good and FEATURES.feature_key(l,zone).is_empty()
			for other in FIELDS:
				if other!=zone: good=good and FEATURES.feature_key(l,other)==(KEYS[other] if not l.get(FIELDS[other]).is_empty() else "")
			l.set(field,original)
		# Compare the actual offer string to the original legacy four lines;
		# descriptor adds one line, nowhere in distant signs.
		var r := RitualRoutes.new()
		r.layout=l
		var previous := l.rng_for("forked_omens").state
		for offer in RitualRoutePlan.options(l):
			var near := r._offer_text(offer,true)
			var distant := r._offer_text(offer,false)
			var key := FEATURES.feature_key(l,offer.zone)
			good = good and near.split("\n").size()==(5 if not key.is_empty() else 4) and distant.split("\n").size()==2
			for zone in FIELDS:
				var present := tr(KEYS[zone]) in near
				good = good and present==(zone==offer.zone and not key.is_empty()) and not tr(KEYS[zone]) in distant
		good=good and l.rng_for("forked_omens").state==previous
		r.free()
		ck(good,"seed %d: generated/omitted variants never promise unrelated local features" % seed_id)
	ck(all_found.size()==4,"all four real metadata kinds covered")
	for layout in [WorldLayout.new(42),WorldLayout.new(42,true)]:
		var none := true
		for zone in FIELDS: none=none and FEATURES.feature_key(layout,zone).is_empty()
		ck(none,"legacy profile has no feature descriptor")
	ck(FEATURES.feature_key(null,&"forest").is_empty() and FEATURES.feature_key(WorldLayout.new(42,true,true),&"clearing").is_empty(),"no fake feature for a missing world/clearing")
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
