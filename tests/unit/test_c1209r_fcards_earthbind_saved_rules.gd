extends GutTest
## Rules campaign 2026-12-09 (fcards, R5) — A RULESET SAVED BEFORE THE
## EARTHBIND FORK. `RulesOptions.earthbind_always_grounds` is a new Options
## row, settings key and LAN table field whose presets DISAGREE (the 1997
## preset grounds, both modern ones follow the Oracle text), so a player who
## saved "1997 — Fifth Edition" with an older build would read the player
## default (the Oracle answer) and see "Custom". Settings revision 5 gives a
## file whose other forks match a preset that preset's answer, and the host's
## remembered LAN table is upgraded the same way (SgTableRules.upgraded).

const NEW := "earthbind_always_grounds"

var _path: String
var _existed := false
var _backup := PackedByteArray()


func before_each() -> void:
	Settings.flush()
	_path = ProjectSettings.globalize_path(Settings.PATH)
	_existed = FileAccess.file_exists(_path)
	if _existed:
		_backup = FileAccess.get_file_as_bytes(_path)


func after_each() -> void:
	if _existed:
		var file := FileAccess.open(_path, FileAccess.WRITE)
		file.store_buffer(_backup)
		file.close()
	elif FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Settings.reload_file()


func _boot_with(values: Dictionary) -> void:
	var file := ConfigFile.new()
	for key in values:
		file.set_value("options", key, values[key])
	assert_eq(file.save(Settings.PATH), OK)
	Settings.reload_file()


static func _on_disk(key: String) -> Variant:
	var file := ConfigFile.new()
	file.load(Settings.PATH)
	if not file.has_section_key("options", key):
		return null
	return file.get_value("options", key)


## What the last build's preset wrote: every fork but the new one, marked
## with the revision before this fork.
static func _older_file(preset: String) -> Dictionary:
	var options := RulesOptions.new()
	options.set_preset(preset)
	var stored := {Settings.RULES_REVISION_KEY: 4}
	for fork in RulesOptions.FORKS:
		if fork["key"] != NEW:
			stored["rule_" + fork["key"]] = options.get_fork(fork["key"])
	return stored


static func _live() -> RulesOptions:
	var live := RulesOptions.new()
	for fork in RulesOptions.FORKS:
		live.set_fork(fork["key"], Settings.rule(fork["key"]))
	return live


func test_the_revision_moved() -> void:
	assert_gte(Settings.RULES_REVISION, 5, "a fork the presets disagree about")


func test_a_saved_1997_preset_stays_the_1997_preset() -> void:
	_boot_with(_older_file("fifth"))
	assert_true(Settings.rule(NEW), "the 1997 wording")
	assert_eq(_on_disk("rule_" + NEW), true, "and the file says so")
	assert_eq(_on_disk(Settings.RULES_REVISION_KEY), Settings.RULES_REVISION)
	assert_eq(_live().preset(), "fifth")


func test_a_saved_modern_preset_needs_nothing_written() -> void:
	for preset in ["modern", "modern_mana_burn"]:
		_boot_with(_older_file(preset))
		assert_false(Settings.rule(NEW), "%s: the Oracle text" % preset)
		assert_null(_on_disk("rule_" + NEW))
		assert_eq(_live().preset(), preset)


func test_a_custom_mix_keeps_the_player_default() -> void:
	var stored := _older_file("fifth")
	stored["rule_mana_burn"] = false
	_boot_with(stored)
	assert_false(Settings.rule(NEW))
	assert_null(_on_disk("rule_" + NEW))


func test_a_remembered_1997_table_is_upgraded() -> void:
	var fifth := RulesOptions.new()
	fifth.set_preset("fifth")
	var table := SgTableRules.from_options(20, fifth)
	(table.forks as Dictionary).erase(NEW)
	assert_false(SgTableRules.valid(table), "an older table lacks the field")
	var upgraded: Variant = SgTableRules.upgraded(table)
	assert_true(SgTableRules.valid(upgraded))
	assert_true(bool(upgraded.forks[NEW]), "the 1997 table stays the 1997 table")
	assert_true(SgTableRules.options(upgraded).earthbind_always_grounds)
