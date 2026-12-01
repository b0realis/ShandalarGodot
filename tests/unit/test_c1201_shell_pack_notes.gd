extends GutTest
## A PACK BUILT WITH ANY EARLIER RELEASE KEEPS WORKING (campaign 2026-12-01,
## shell F1 and F2).
##
## F1: 0.50.61 rewrote the trusted `rules_note` of Packs 5, 8 and 9 without
## a version bump, and the contracts compare every trusted key: a Pack 5
## built before 0.50.61, or a Pack 8 or 9 built with 0.50.11-0.50.60, was
## refused as "Pack N manifest mismatch: rules_note" — the same pack.
## [constant PortalPack.EARLIER_RULES_NOTES] now holds every note the git
## history of `packaging/card_packs/*/manifest.json` ever gave a pack whose
## version stayed; each is taken for its own pack only. A walk of the git
## history cannot run in CI, so [constant HISTORY] pins it here: a later
## note change fails [method test_every_note_a_pack_ever_carried_is_taken]
## until the old note is added to both lists.
##
## F2: Pack 1's contract never compared its note, so a Pack 1 built before
## 0.70.17 still called Shahrazad and Word of Command digital adaptations
## on its badge; the note shown is now this build's
## ([method PackRecipes.pack_one_rules_note]).
##
## Each zip is the runner's own metadata-only pack (`SHANDALAR_PACK_N`)
## with its manifest's note changed and nothing else.

const SCRATCH := "user://c1201_shell_pack_notes"

## Every `rules_note` of `packaging/card_packs/<pack>/manifest.json` in its
## git history, oldest first, with the pack version it shipped with; the
## last one is the current note. (`git log -p` on each manifest, 2026-12-01.)
const HISTORY := {
	1: [["1.0.0", "Chaos Orb, Falling Star, Shahrazad, and Word of Command use clearly marked digital adaptations because their tabletop procedures cannot be reproduced faithfully in this duel interface. Reprints share one name-based rules identity and the same copy accounting."],
		["1.0.0", "Chaos Orb and Falling Star use clearly marked digital adaptations because their tabletop procedures cannot be reproduced faithfully in this duel interface; Word of Command plays as printed, and Shahrazad plays its sub-battle on a table of its own (not in LAN play). Reprints share one name-based rules identity and the same copy accounting."]],
	2: [["1.0.0", "This expansion is optional and does not require Pack 1. Decks remain name-based. Original decks and the default card pool are unchanged while this pack is disabled."]],
	3: [["1.0.0", "No other numbered pack is required. The game ships the executable card rules; this ZIP supplies checked metadata and artwork only. Digital adaptations: Balduvian Shaman changes colors only on the five colored Circles of Protection, and Game of Chaos stops after 30 flips per resolution. See the cards' rules text and Help."],
		["1.0.0", "No other numbered pack is required. The game ships the executable card rules; this ZIP supplies checked metadata and artwork only. Digital adaptation: Balduvian Shaman changes colors only on the five colored Circles of Protection. See the card's rules text and Help."]],
	4: [["1.0.0", "No other numbered pack is required. The game ships trusted executable card rules; this ZIP supplies checked metadata and artwork only. Ante cards follow the game's ante setting. Digital adaptation: Timmerian Fiends ownership exchanges exclude tokens. See Help and docs/simplified-cards.md."],
		["1.0.0", "No other numbered pack is required. The game ships trusted executable card rules; this ZIP supplies checked metadata and artwork only. Ante cards follow the game's ante setting. See Help."]],
	5: [["1.0.0", "No other numbered pack is required. The ZIP provides metadata and artwork, never executable scripts. SIMPLIFIED: Fatal Lore, Library of Lat-Nam and Misfortune choose their opponent-controlled mode on resolution; Fatal Lore also selects its creatures then. Bounty of the Hunt and Thawing Glaciers perform their cleanup actions without a response window. See Help and docs/simplified-cards.md."],
		["1.0.0", "No other numbered pack is required. The ZIP provides metadata and artwork, never executable scripts. SIMPLIFIED: Fatal Lore, Library of Lat-Nam and Misfortune choose their opponent-controlled mode on resolution; Fatal Lore also selects its creatures then. See Help and docs/simplified-cards.md."],
		["1.0.0", "No other numbered pack is required. The ZIP provides metadata and artwork, never executable scripts. See Help."]],
	6: [["1.1.0", "Original Portal artwork with current Oracle rules, including modern card types and special casting restrictions."],
		["2.0.0", "Original Portal and Second Age artwork with current Oracle rules, including modern card types and special casting restrictions."]],
	7: [["1.0.0", "Fifth Edition adds no new rules identity: every card already has a script in the game or in Packs 2 to 4. The pack contributes its 449 printings with artwork, four illustrations for each basic land, and a Fifth Edition source for the 147 Ice Age, Homelands and Fallen Empires cards it reprints."]],
	8: [["1.0.0", "Original Mirage, Visions and Weatherlight artwork with current Oracle rules. The 43 cards the game already has keep their existing scripts; the 31 of them that live only in Ice Age, Homelands, Portal or Portal Second Age are provided by this pack too when that pack is off."],
		["1.0.0", "Original Mirage, Visions and Weatherlight artwork with current Oracle rules. The 48 cards the game already has (the five basic lands among them) keep their existing scripts; the 31 of them that live only in Ice Age, Homelands, Portal or Portal Second Age are provided by this pack too when that pack is off."]],
	9: [["1.0.0", "Original Tempest, Stronghold and Exodus artwork with current Oracle rules. The 42 cards the game already has keep their existing scripts; the 27 of them that live only in Ice Age, Portal, Portal Second Age or Mirage are provided by this pack too when that pack is off."],
		["1.0.0", "Original Tempest, Stronghold and Exodus artwork with current Oracle rules. The 47 cards the game already has (the five basic lands among them) keep their existing scripts; the 27 of them that live only in Ice Age, Portal, Portal Second Age or Mirage are provided by this pack too when that pack is off."]],
	10: [["1.0.0", "Original Urza's Saga, Urza's Legacy and Urza's Destiny artwork with current Oracle rules. The 30 cards the game already has (the five basic lands among them) keep their existing scripts; the 18 of them that live only in Ice Age, Portal, Portal Second Age or Mirage are provided by this pack too when that pack is off."]],
}


## [file name, path prefix] of Pack [param number].
func _row(number: int) -> Array:
	match number:
		1: return [CardPacks.FILE_NAME, CardPacks.PREFIX]
		2: return [FallenEmpiresPack.FILE_NAME, FallenEmpiresPack.PREFIX]
		3: return [IceAgePack.FILE_NAME, IceAgePack.PREFIX]
		4: return [HomelandsPack.FILE_NAME, HomelandsPack.PREFIX]
		5: return [AlliancesPack.FILE_NAME, AlliancesPack.PREFIX]
		6: return [PortalPack.FILE_NAME, PortalPack.PREFIX]
		7: return [FifthEditionPack.FILE_NAME, FifthEditionPack.PREFIX]
		8: return [MirageBlockPack.FILE_NAME, MirageBlockPack.PREFIX]
		9: return [TempestBlockPack.FILE_NAME, TempestBlockPack.PREFIX]
		10: return [UrzaBlockPack.FILE_NAME, UrzaBlockPack.PREFIX]
	return []


func _inspect(number: int, path: String) -> Dictionary:
	match number:
		1: return CardPacks.inspect(path)
		2: return FallenEmpiresPack.inspect(path)
		3: return IceAgePack.inspect(path)
		4: return HomelandsPack.inspect(path)
		5: return AlliancesPack.inspect(path)
		6: return PortalPack.inspect(path)
		7: return FifthEditionPack.inspect(path)
		8: return MirageBlockPack.inspect(path)
		9: return TempestBlockPack.inspect(path)
		10: return UrzaBlockPack.inspect(path)
	return {}


func _trusted(number: int) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		"res://packaging/" + String(_row(number)[1]) + "manifest.json"))
	return parsed if parsed is Dictionary else {}


## Pack [param number] rebuilt under `<SCRATCH>/<tag>/` from the runner's
## metadata-only zip with its manifest's `rules_note` set to [param note].
## Its path, or "" when the runner built no such pack.
func _build(number: int, note: String, tag: String) -> String:
	var source := OS.get_environment("SHANDALAR_PACK_%d" % number)
	if source == "" or not FileAccess.file_exists(source):
		return ""
	var prefix: String = _row(number)[1]
	var reader := ZIPReader.new()
	assert_eq(reader.open(source), OK)
	var entries := {}
	for name in reader.get_files():
		entries[name] = reader.read_file(name).get_string_from_utf8()
	reader.close()
	var manifest: Dictionary = JSON.parse_string(entries[prefix + "manifest.json"])
	manifest["rules_note"] = note
	entries[prefix + "manifest.json"] = JSON.stringify(manifest, "  ")
	var folder := SCRATCH.path_join(tag)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var path := ProjectSettings.globalize_path(folder.path_join(String(_row(number)[0])))
	# Written by Python's zipfile, as the runner's packs are (and as
	# tests/unit/test_review_2026_10_21_pack_versions.gd writes them):
	# ZIPPacker adds a folder entry of its own, which no pack layout allows.
	var spec := path + ".json"
	var file := FileAccess.open(spec, FileAccess.WRITE)
	file.store_string(JSON.stringify(entries))
	file.close()
	var output := []
	var status := OS.execute("python3", ["-I", "-c",
		"import json, sys, zipfile\nentries = json.load(open(sys.argv[1], encoding='utf-8'))\nwith zipfile.ZipFile(sys.argv[2], 'w', zipfile.ZIP_DEFLATED) as z:\n    for name, text in entries.items():\n        z.writestr(name, text.encode('utf-8'))\n",
		spec, path], output, true)
	assert_eq(status, 0, "\n".join(PackedStringArray(output)))
	return path


func test_the_history_ends_with_each_packs_current_note() -> void:
	# The guard: a note changed later without a line here fails at once.
	for number: int in HISTORY:
		var trusted := _trusted(number)
		var notes: Array = HISTORY[number]
		assert_eq(String(notes.back()[1]), String(trusted.get("rules_note", "")),
			"Pack %d's current note is the last of its history: a changed note goes into PortalPack.EARLIER_RULES_NOTES and here" % number)
		assert_eq(String(notes.back()[0]), String(trusted.get("version", "")), "Pack %d's version" % number)
	assert_eq(PackRecipes.pack_one_rules_note(), String(_trusted(1)["rules_note"]),
		"the script's copy of Pack 1's note is the packaging file's")


func test_every_note_a_pack_ever_carried_is_taken() -> void:
	# The rule in the contract, pack by pack: an earlier note of the same
	# version is taken for that pack and no other.
	for number: int in HISTORY:
		if number == 1:
			continue   # Pack 1's contract never compares its note (F2 below)
		var trusted := _trusted(number)
		var notes: Array = HISTORY[number]
		for i in notes.size() - 1:
			var old: Array = notes[i]
			var wanted := String(old[0]) == String(trusted["version"])
			assert_eq(PortalPack.earlier_rules_note(String(old[1]), trusted), wanted,
				"Pack %d's note #%d (version %s)" % [number, i + 1, old[0]])
			for other: int in HISTORY:
				if other != number and other != 1:
					assert_false(PortalPack.earlier_rules_note(String(old[1]), _trusted(other)),
						"Pack %d's old note is not taken for Pack %d" % [number, other])
	assert_eq(PortalPack.EARLIER_RULES_NOTES.size(), PortalPack.EARLIER_RULES_NOTE_PACKS.size())


func test_packs_5_8_and_9_built_before_0_50_61_are_accepted_and_show_the_current_note() -> void:
	for number in [5, 8, 9]:
		var old_note := String(HISTORY[number][0][1])
		var path := _build(number, old_note, "first_note_%d" % number)
		assert_ne(path, "", "the runner built Pack %d" % number)
		if path == "":
			continue
		var report := _inspect(number, path)
		assert_true(bool(report.get("ok", false)), "Pack %d with its first note: %s" % [number, report.get("why", "")])
		assert_eq(String(report.get("manifest", {}).get("rules_note", "")), String(_trusted(number)["rules_note"]),
			"Pack %d shows the current note" % number)


func test_another_packs_old_note_is_still_a_manifest_mismatch() -> void:
	# Pack 8 with Pack 9's first note, Pack 3 with Pack 4's: not their own.
	for pair in [[8, 9], [9, 8], [3, 4], [5, 3]]:
		var path := _build(int(pair[0]), String(HISTORY[int(pair[1])][0][1]), "foreign_%d_%d" % pair)
		assert_ne(path, "")
		if path == "":
			continue
		var report := _inspect(int(pair[0]), path)
		assert_false(bool(report.get("ok", true)))
		assert_eq(String(report.get("why", "")), "Pack %d manifest mismatch: rules_note" % int(pair[0]))


func test_an_older_pack_1_shows_this_builds_note() -> void:
	var path := _build(1, String(HISTORY[1][0][1]), "pack_one_first_note")
	assert_ne(path, "", "the runner built Pack 1")
	if path == "":
		return
	var report := CardPacks.inspect(path)
	assert_true(bool(report.get("ok", false)), String(report.get("why", "")))
	var shown := String(report.get("manifest", {}).get("rules_note", ""))
	assert_eq(shown, String(HISTORY[1][1][1]))
	assert_false(shown.contains("Shahrazad, and Word of Command use"), "no longer called adaptations")
	assert_string_contains(shown, "Word of Command plays as printed")
