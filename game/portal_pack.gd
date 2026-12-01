class_name PortalPack
extends RefCounted
## Trusted Pack 6 contract. The ZIP supplies data/art, never script paths.

const ID := "pack-6"
const FILE_NAME := "Pack-6-Portal.zip"
const PREFIX := "card_packs/pack_6_portal/"
const SOURCE := "res://packaging/card_packs/pack_6_portal/"
const SET_COUNTS := {"por": [215, 200], "p02": [165, 155]}
const COUNTS := {"published_printings": 380, "named_set_entries": 355,
	"distinct_cards": 318, "pack_card_entries": 380,
	"reprint_entries": 65, "new_rules_identities": 290}
const MAX_ENTRIES := 1356

## Reuse trusted earlier implementations even when their own pack is off.
const SHARED := {"Dry Spell": "hml", "Elvish Ranger": "all",
	"Mountain Goat": "ice", "Nature's Lore": "ice", "Pyroclasm": "ice", "Storm Crow": "all"}

## Only JSON and strings are cached; never card objects or Callables.
static var _records: Array = []
static var _names: Array[String] = []
## The two sets' printings, read once (smoothness campaign 2026-12-01: a
## check read and parsed both files four times).
static var _printings: Array = []

static func printings() -> Array:
	if _printings.is_empty():
		var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "cards.json"))
		rows.append_array(JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "cards_p02.json")))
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

static func scripts() -> Array:
	var out: Array = []
	var additions := new_names()
	for row in records():
		if additions.has(row.name):
			out.append({"name": row.name, "set": row.set,
				"path": "res://cards/sets/%s/%s.gd" % [row.set, snake(row.name)]})
	for name in SHARED:
		out.append({"name": name, "set": "por",
			"path": "res://cards/sets/%s/%s.gd" % [SHARED[name], snake(name)]})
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
		return {"ok": false, "why": "invalid ZIP directory or Pack 6 size limit exceeded"}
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
	return bounded_zip(path, MAX_ENTRIES)


## The same guard for any pack, with that pack's own entry count — Packs
## 1-5 call it too since the bug pass of 2026-10-03; they went straight to
## `ZIPReader.read_file`, which allocates whatever an entry DECLARES.
## [param max_bytes] bounds the archive and the sum of its declared sizes:
## 256 MiB for every pack but Packs 8, 9 and 10, whose three sets' pictures
## measure 253.7, 237.3 and 240.4 MiB, too close to it for a re-scanned
## picture set ([constant MirageBlockPack.MAX_BYTES], [constant
## TempestBlockPack.MAX_BYTES], [constant UrzaBlockPack.MAX_BYTES]).
static func bounded_zip(path: String, max_entries: int, max_bytes := 256 * 1024 * 1024) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 22 or file.get_length() > max_bytes: return false
	var tail_size := mini(65557, file.get_length())
	file.seek(file.get_length() - tail_size)
	var tail := file.get_buffer(tail_size)
	var end := tail.size() - 22
	while end >= 0:
		if tail.decode_u32(end) == 0x06054b50 and end + 22 + tail.decode_u16(end + 20) == tail.size(): break
		end -= 1
	if end < 0 or tail.decode_u16(end + 4) != 0 or tail.decode_u16(end + 6) != 0: return false
	if not one_list(file, tail, end): return false
	var count := tail.decode_u16(end + 10)
	if count > max_entries or count != tail.decode_u16(end + 8): return false
	var directory_end := file.get_length() - tail_size + end
	var offset := tail.decode_u32(end + 16)
	if offset + tail.decode_u32(end + 12) != directory_end: return false
	file.seek(offset)
	var total := 0
	for n in count:
		if file.get_position() + 46 > directory_end: return false
		var header := file.get_buffer(46)
		if header.decode_u32(0) != 0x02014b50 or header.decode_u16(34) != 0: return false
		var unpacked := header.decode_u32(24)
		if unpacked > 8 * 1024 * 1024: return false
		total += unpacked
		if total > max_bytes: return false
		var next := file.get_position() + header.decode_u16(28) + header.decode_u16(30) + header.decode_u16(32)
		if next > directory_end: return false
		file.seek(next)
	return file.get_position() == directory_end

## ONE LIST, WHOEVER READS (campaign of 2026-11-26, the rule [method
## PluginPackage.zip_entries] keeps since 2026-11-22). The engine's
## [ZIPReader] takes the LAST end mark of a file, wherever it sits, and a
## zip64 end record before any; the guard above takes the end record whose
## comment reaches the file's end. A zip made with two lists showed the
## guard one and the reader the other, and was unpacked past every bound.
## True when the record at [param end] of [param tail] (the file's last
## bytes) is the only one a reader can find: no end mark stands after it
## and no zip64 locator in the tail leads to a zip64 end record.
static func one_list(file: FileAccess, tail: PackedByteArray, end: int) -> bool:
	var last := tail.size() - 4
	while last > end and tail.decode_u32(last) != 0x06054b50:
		last -= 1
	if last != end: return false
	var length := file.get_length()
	var at64 := tail.find(0x07)
	while at64 >= 0:
		if at64 >= 3 and at64 + 13 <= tail.size() and tail.decode_u32(at64 - 3) == 0x07064b50:
			var where := tail.decode_s64(at64 + 5)
			if where >= 0 and where + 4 <= length:
				file.seek(where)
				if file.get_32() == 0x06064b50: return false
		at64 = tail.find(0x07, at64 + 1)
	return true

static func _inspect(reader: ZIPReader, art_trusted := false, path := "") -> Dictionary:
	var core := [PREFIX + "manifest.json", PREFIX + "catalog.json",
		PREFIX + "cards.json", PREFIX + "README.txt"]
	var artwork: Array = []
	var additions := new_names()
	additions.append_array(SHARED.keys())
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
		return {"ok": false, "why": "Pack 6 now includes Portal Second Age. Rebuild Pack-6-Portal.zip with the matching tools/pack_6_portal.py; saved decks are unchanged. Expected %d artwork files and exact metadata, without scripts." % artwork.size()}
	var manifest: Variant = JSON.parse_string(reader.read_file(PREFIX + "manifest.json").get_string_from_utf8())
	var catalog: Variant = JSON.parse_string(reader.read_file(PREFIX + "catalog.json").get_string_from_utf8())
	var cards: Variant = JSON.parse_string(reader.read_file(PREFIX + "cards.json").get_string_from_utf8())
	if not (manifest is Dictionary and catalog is Dictionary and cards is Array):
		return {"ok": false, "why": "invalid Pack 6 JSON"}
	var trusted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "manifest.json"))
	# The versions first, as Pack 1 checks them (review 2026-10-21,
	# cards-1): see [method PortalPack.version_refusal].
	var refusal := version_refusal(manifest, trusted, 6, FILE_NAME, PREFIX)
	if refusal != "":
		return {"ok": false, "why": refusal}
	var differs := manifest_mismatch(manifest, trusted)
	if differs != "":
		return {"ok": false, "why": "Pack 6 manifest mismatch: " + differs}
	if not _same(manifest.get("counts"), COUNTS) or not _same(manifest.get("new_rules_identities"), new_names()):
		return {"ok": false, "why": "Pack 6 counts or names do not match Portal"}
	var wanted_catalog := {"pack_format": 1, "pack_id": ID, "counts": COUNTS,
		"sets": catalog_sets()}
	if not _same(catalog, wanted_catalog) or cards != rows:
		return {"ok": false, "why": "Pack 6 checklist differs from the trusted Portal data"}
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
		return {"ok": false, "why": "Pack 6 metadata or artwork checksum does not match"}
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


# --- review 2026-10-21 cards-1: the versions before the rest ---
## THE VERSIONS BEFORE THE REST OF THE MANIFEST, for Packs 2-10, as
## [method CardPacks.inspect] has always checked them for Pack 1. Every
## contract compared the zip's manifest with its trusted copy key by key
## FIRST, and a manifest that passes that carries the trusted minimum, which
## the build always meets — so `requires game version` was dead code in all
## eight, and a pack built for a newer game, or an older build of the same
## pack, was refused as `Pack N manifest mismatch: version` (Packs 2-5) or
## `… : minimum_game_version` (Packs 6-9, whose keys are alphabetical).
## "" when both versions pass and [method manifest_mismatch] decides the
## rest; else the reason Options → Card Packs shows. A version that is not
## text is the manifest's fault, not a version, and is left to that
## comparison.
static func version_refusal(manifest: Dictionary, trusted: Dictionary,
		number: int, file_name: String, prefix: String) -> String:
	var current := String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	var minimum: Variant = manifest.get("minimum_game_version")
	if minimum is String and _version_less(current, minimum):
		return "requires game version %s or newer (this is %s)" % [minimum, current]
	var version: Variant = manifest.get("version")
	var wanted := str(trusted.get("version", ""))
	if version is String and version != wanted:
		return "this is Pack %d version %s, and this game needs version %s: rebuild %s with this release's tools/%s.py" % [
			number, version, wanted, file_name, prefix.get_slice("/", 1)]
	return ""


## THE NOTES PACKS CARRIED BEFORE THEIR TEXT WAS BROUGHT UP TO DATE
## (0.70.16, when Game of Chaos, Timmerian Fiends and the Alliances modes
## were made as printed): a Pack 3, 4 or 5 built with an earlier release
## carries one of these words for word, and is the same pack. Only these
## exact texts are taken; the note shown is then the current one.
## Campaign 2026-12-01: every note the git history of `packaging/
## card_packs/*/manifest.json` ever gave a pack whose `version` stayed
## the same — also Pack 5's first note (until 0.50.61) and Packs 8 and
## 9's first notes (0.50.11 and 0.50.15 until 0.50.61, which rewrote them
## without a version bump). Pack 6's first note came with version 1.1.0
## (a smaller card list) and is refused by its version; Packs 2, 7 and
## 10 never changed their note; Pack 1's contract never compared it.
## Each note is taken only for its own pack, [constant
## EARLIER_RULES_NOTE_PACKS] at the same index.
const EARLIER_RULES_NOTES: Array[String] = [
	"No other numbered pack is required. The game ships the executable card rules; this ZIP supplies checked metadata and artwork only. Digital adaptations: Balduvian Shaman changes colors only on the five colored Circles of Protection, and Game of Chaos stops after 30 flips per resolution. See the cards' rules text and Help.",
	"No other numbered pack is required. The game ships trusted executable card rules; this ZIP supplies checked metadata and artwork only. Ante cards follow the game's ante setting. Digital adaptation: Timmerian Fiends ownership exchanges exclude tokens. See Help and docs/simplified-cards.md.",
	"No other numbered pack is required. The ZIP provides metadata and artwork, never executable scripts. SIMPLIFIED: Fatal Lore, Library of Lat-Nam and Misfortune choose their opponent-controlled mode on resolution; Fatal Lore also selects its creatures then. See Help and docs/simplified-cards.md.",
	"No other numbered pack is required. The ZIP provides metadata and artwork, never executable scripts. SIMPLIFIED: Fatal Lore, Library of Lat-Nam and Misfortune choose their opponent-controlled mode on resolution; Fatal Lore also selects its creatures then. Bounty of the Hunt and Thawing Glaciers perform their cleanup actions without a response window. See Help and docs/simplified-cards.md.",
	"Original Mirage, Visions and Weatherlight artwork with current Oracle rules. The 43 cards the game already has keep their existing scripts; the 31 of them that live only in Ice Age, Homelands, Portal or Portal Second Age are provided by this pack too when that pack is off.",
	"Original Tempest, Stronghold and Exodus artwork with current Oracle rules. The 42 cards the game already has keep their existing scripts; the 27 of them that live only in Ice Age, Portal, Portal Second Age or Mirage are provided by this pack too when that pack is off.",
]
## The pack (`id` of its trusted manifest) each of [constant
## EARLIER_RULES_NOTES] belongs to, index for index.
const EARLIER_RULES_NOTE_PACKS: Array[String] = [
	"pack-3", "pack-4", "pack-5", "pack-5", "pack-8", "pack-9",
]


## Is [param note] one of [constant EARLIER_RULES_NOTES] given to the pack
## [param trusted] describes?
static func earlier_rules_note(note: String, trusted: Dictionary) -> bool:
	var pack := str(trusted.get("id", ""))
	for i in EARLIER_RULES_NOTES.size():
		if EARLIER_RULES_NOTES[i] == note and i < EARLIER_RULES_NOTE_PACKS.size() \
				and EARLIER_RULES_NOTE_PACKS[i] == pack:
			return true
	return false


## The first key of [param trusted] the zip's [param manifest] differs in,
## or "". Kinds first: `!=` between a number and text is a script error in
## this engine, and a hand-edited manifest reached it in every contract.
## A `rules_note` of [constant EARLIER_RULES_NOTES] for this pack is no
## difference: the manifest is given the current note in its place (it is
## the one the Card Packs page shows), and the pack built before stays usable.
static func manifest_mismatch(manifest: Dictionary, trusted: Dictionary) -> String:
	for key in trusted:
		var have: Variant = manifest.get(key)
		if key == "rules_note" and have is String and earlier_rules_note(have, trusted):
			manifest[key] = trusted[key]
			continue
		if typeof(have) != typeof(trusted[key]) or have != trusted[key]:
			return String(key)
	return ""
# --- end review 2026-10-21 cards-1 ---
