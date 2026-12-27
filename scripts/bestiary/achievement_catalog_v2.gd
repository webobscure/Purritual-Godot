extends RefCounted
## Frozen second cohort. These names are stable API IDs, not translated
## labels, roster positions or mutable eligibility lists. Later releases
## must add another cohort rather than silently expanding this one.
const PANTHEON_SEEN := "FIELD_PANTHEON_SEEN_V2"
const PANTHEON_DEFEATED := "FIELD_PANTHEON_DEFEATED_V2"
const FOUR_DISTRICTS := "FIELD_FOUR_DISTRICTS_VISITED_V2"
const PANTHEON: Array[String] = [
	"boss/great_one", "boss/veiled_oracle", "boss/briar_regent",
	"boss/bengal_huntress", "boss/lunar_guardian"]
const DISTRICTS: Array[StringName] = [&"forest",&"swamp",&"graveyard",&"ruins"]
const Catalog := preload("res://scripts/bestiary/catalog.gd")

static func region_id(zone: StringName) -> String:
	return "region/" + String(zone) if zone in DISTRICTS else ""

static func progress(facts: Dictionary, visited: Array[String], available: bool) -> Dictionary:
	var seen:=0
	var defeated:=0
	for id in PANTHEON:
		var bits:=int(facts.get(id,0))
		if bits & Catalog.SEEN: seen+=1
		if bits & Catalog.SEEN and bits & Catalog.DEFEATED: defeated+=1
	var districts:=0
	if available:
		for zone in DISTRICTS:
			if region_id(zone) in visited:districts+=1
	return {"seen":seen,"defeated":defeated,"pantheon_total":PANTHEON.size(),
		"districts":districts,"district_total":DISTRICTS.size(),"regions_available":available}

static func earned(facts: Dictionary, visited: Array[String], available: bool) -> PackedStringArray:
	var p:=progress(facts,visited,available)
	var ids:=PackedStringArray()
	if p.seen==p.pantheon_total:ids.append(PANTHEON_SEEN)
	if p.defeated==p.pantheon_total:ids.append(PANTHEON_DEFEATED)
	if p.regions_available and p.districts==p.district_total:ids.append(FOUR_DISTRICTS)
	return ids
