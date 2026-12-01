class_name FifthEditionPack
extends RefCounted
## Trusted Pack 7 contract. The ZIP supplies data/art, never script paths.
## Fifth Edition is a pure reprint set: it adds printings, never identities.

const ID := "pack-7"
const FILE_NAME := "Pack-7-Fifth-Edition.zip"
const PREFIX := "card_packs/pack_7_fifth_edition/"
const SOURCE := "res://packaging/card_packs/pack_7_fifth_edition/"
const SET_COUNTS := {"5ed": [449, 434]}
const COUNTS := {"published_printings": 449, "named_set_entries": 434,
	"distinct_cards": 434, "pack_card_entries": 449,
	"reprint_entries": 434, "new_rules_identities": 0}
const MAX_ENTRIES := 1196
const SHARED_COUNT := 147

## Only JSON and strings are cached; never card objects or Callables.
static var _records: Array = []
static var _names: Array[String] = []
static var _shared: Dictionary = {}
## The set's printings, read once (smoothness campaign 2026-12-01: a check
## read and parsed the file three times).
static var _printings: Array = []

## The 147 Ice Age, Homelands and Fallen Empires cards Fifth Edition
## reprints, keyed to the set whose trusted script the pack reuses even
## when that pack is off. Read from shared_names.json in the source folder.
static func shared() -> Dictionary:
	if _shared.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "shared_names.json"))
		assert(raw is Dictionary and raw.size() == SHARED_COUNT)
		_shared = raw
	return _shared.duplicate()

static func printings() -> Array:
	if _printings.is_empty():
		var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "cards.json"))
		_printings = rows
	return _printings.duplicate(true)

static func catalog_sets() -> Dictionary:
	var rows := printings()
	var sets := {}
	for code in SET_COUNTS:
		var members: Array[String] = []
		var listed := {}
		for row in rows:
			if row.set == code and not listed.has(row.name):
				listed[row.name] = true
				members.append(row.name)
		members.sort()
		sets[code] = {"names": members, "named_cards": SET_COUNTS[code][1],
			"published_printings": SET_COUNTS[code][0]}
	return sets

static func records() -> Array:
	if not _records.is_empty():
		return _records.duplicate(true)
	var raw := printings()
	var seen := {}
	var out: Array = []
	for row in raw:
		if not seen.has(row.name):
			seen[row.name] = true
			out.append(row)
	_records = out
	return out.duplicate(true)

static func names() -> Array[String]:
	if not _names.is_empty():
		return _names.duplicate()
	var out: Array[String] = []
	for row in records():
		out.append(String(row.name))
	out.sort()
	_names = out
	return out.duplicate()

static func new_names() -> Array[String]:
	var reprints: Array = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "reprint_names.json"))
	var out := names()
	for name in reprints:
		out.erase(String(name))
	return out

## No card is new: every script lives in the original expansion folder.
static func scripts() -> Array:
	var out: Array = []
	var origins := shared()
	for name in origins:
		out.append({"name": name, "set": "5ed",
			"path": "res://cards/sets/%s/%s.gd" % [origins[name], snake(name)]})
	return out

static func snake(value: String) -> String:
	var out := ""
	for character in value.to_lower():
		var code := character.unicode_at(0)
		out += character if (code >= 97 and code <= 122) or (code >= 48 and code <= 57) else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")

static func inspect(path: String, art_trusted := false) -> Dictionary:
	if path.get_file() != FILE_NAME:
		return {"ok": false, "why": "must be named exactly " + FILE_NAME}
	if not _bounded_zip(path):
		return {"ok": false, "why": "invalid ZIP directory or Pack 7 size limit exceeded"}
	var reader := ZIPReader.new()
	if reader.open(path) != OK:
		return {"ok": false, "why": "not a ZIP file"}
	var report := _inspect(reader, art_trusted, path)
	reader.close()
	report["path"] = path
	return report

## Inspect declared uncompressed lengths before ZIPReader allocates them.
## Our builder produces ordinary, single-disk ZIPs, never ZIP64 archives.
static func _bounded_zip(path: String) -> bool:
	# The one shared guard (campaign of 2026-11-26): this was a copy of it,
	# with the same bounds, and missed what the shared one learned.
	return PortalPack.bounded_zip(path, MAX_ENTRIES)

static func _inspect(reader: ZIPReader, art_trusted := false, path := "") -> Dictionary:
	var core := [PREFIX + "manifest.json", PREFIX + "catalog.json",
		PREFIX + "cards.json", PREFIX + "README.txt"]
	var artwork: Array = []
	var additions := new_names()
	additions.append_array(shared().keys())
	# Looked up by name for every picture: a table, not a list scan
	# (smoothness campaign 2026-12-01).
	var adding := {}
	for one in additions:
		adding[one] = true
	var rows := printings()
	var seen := {}
	var fallback := {}
	for row in rows:
		var key: String = row.set + ":" + row.name
		var stem := snake(row.name) + ("__" + String(row.collector_number) if seen.has(key) else "")
		for suffix in [".jpg", "_card.jpg"]:
			artwork.append(PREFIX + "art/" + row.set + "/" + stem + suffix)
			if adding.has(row.name) and not fallback.has(row.name):
				artwork.append("skin/cardart/" + stem + suffix)
		seen[key] = true
		fallback[row.name] = true
	var all_files := core + artwork
	all_files.sort()
	core.sort()
	var got := Array(reader.get_files())
	got.sort()
	var has_art := got == all_files
	if not has_art and (got != core or not OS.has_feature("shandalar_test")):
		return {"ok": false, "why": "Rebuild Pack-7-Fifth-Edition.zip with the matching tools/pack_7_fifth_edition.py. Expected %d artwork files and exact metadata, without scripts." % artwork.size()}
	var manifest: Variant = JSON.parse_string(reader.read_file(PREFIX + "manifest.json").get_string_from_utf8())
	var catalog: Variant = JSON.parse_string(reader.read_file(PREFIX + "catalog.json").get_string_from_utf8())
	var cards: Variant = JSON.parse_string(reader.read_file(PREFIX + "cards.json").get_string_from_utf8())
	if not (manifest is Dictionary and catalog is Dictionary and cards is Array):
		return {"ok": false, "why": "invalid Pack 7 JSON"}
	var trusted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "manifest.json"))
	# The versions first, as Pack 1 checks them (review 2026-10-21,
	# cards-1): see [method PortalPack.version_refusal].
	var refusal := PortalPack.version_refusal(manifest, trusted, 7, FILE_NAME, PREFIX)
	if refusal != "":
		return {"ok": false, "why": refusal}
	var differs := PortalPack.manifest_mismatch(manifest, trusted)
	if differs != "":
		return {"ok": false, "why": "Pack 7 manifest mismatch: " + differs}
	if not _same(manifest.get("counts"), COUNTS) or not _same(manifest.get("new_rules_identities"), new_names()):
		return {"ok": false, "why": "Pack 7 counts or names do not match Fifth Edition"}
	var wanted_catalog := {"pack_format": 1, "pack_id": ID, "counts": COUNTS,
		"sets": catalog_sets()}
	if not _same(catalog, wanted_catalog) or cards != rows:
		return {"ok": false, "why": "Pack 7 checklist differs from the trusted Fifth Edition data"}
	var sums := {}
	for name in ["catalog.json", "cards.json", "README.txt"]:
		sums[name] = _sha(reader.read_file(PREFIX + name))
	artwork.sort()
	# The pictures' digest, or the manifest's word for it on a sealed
	# pack whose pictures passed at an earlier start ([PackSeal]).
	var art_sum := PackSeal.artwork_sha256(reader, artwork if has_art else [],
		PackSeal.claimed_artwork(manifest) if art_trusted and has_art else "", path)
	var expected := {"algorithm": "sha256", "metadata": sums,
		"artwork": {"files": artwork.size() if has_art else 0, "sha256": art_sum}}
	if not _same(manifest.get("checksums"), expected):
		return {"ok": false, "why": "Pack 7 metadata or artwork checksum does not match"}
	return {"ok": true, "why": "", "manifest": manifest, "catalog": catalog,
		"cards": cards, "has_art": has_art}

static func _sha(payload: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(payload)
	return hashing.finish().hex_encode()

## JSON numbers deserialize as floats; container equality is type-strict.
static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	return a == b

static func _version_less(left: String, right: String) -> bool:
	var a := left.split(".")
	var b := right.split(".")
	for i in 3:
		var av := int(a[i]) if i < a.size() else 0
		var bv := int(b[i]) if i < b.size() else 0
		if av != bv:
			return av < bv
	return false
