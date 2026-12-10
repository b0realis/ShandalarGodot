extends GutTest
## THE POTENTIAL-DRAW FORK IN A SAVED RULESET (rules-engine campaign
## 2026-12-10, fdraw). `RulesOptions.potential_draws` is an Options row,
## settings key and LAN table field whose presets DISAGREE (the 1997 preset
## on, both modern ones off), so a player who saved "1997 — Fifth Edition"
## with an older build must not read the player default (off) and see
## "Custom". `Settings.FORKS_SINCE_REVISION_5` judges it as revision 5
## judged its own forks — here for a file of revision 4, which an older
## build wrote without the three newest forks; a revision-5 file is read the
## same way once `Settings.RULES_REVISION` is 6 (the lead's bump). The
## host's remembered LAN table is upgraded by `SgTableRules.upgraded`.

const NEW := "potential_draws"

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


## What a build before the revision-5 forks wrote: every fork it knew,
## marked revision 4 — neither the revision-5 forks nor this one.
static func _older_file(preset: String) -> Dictionary:
	var options := RulesOptions.new()
	options.set_preset(preset)
	var stored := {Settings.RULES_REVISION_KEY: 4}
	for fork in RulesOptions.FORKS:
		if fork["key"] != NEW and not Settings.FORKS_SINCE_REVISION_3.has(fork["key"]):
			stored["rule_" + fork["key"]] = options.get_fork(fork["key"])
	return stored


static func _live() -> RulesOptions:
	var live := RulesOptions.new()
	for fork in RulesOptions.FORKS:
		live.set_fork(fork["key"], Settings.rule(fork["key"]))
	return live


func test_it_is_migrated_as_a_fork_the_presets_disagree_about() -> void:
	assert_true(Settings.FORKS_SINCE_REVISION_5.has(NEW))


func test_an_older_1997_file_stays_the_1997_preset() -> void:
	_boot_with(_older_file("fifth"))
	assert_true(Settings.rule(NEW), "the draws wait")
	assert_eq(_on_disk("rule_" + NEW), true, "and the file says so")
	for key: String in Settings.FORKS_SINCE_REVISION_3:
		assert_true(Settings.rule(key), key + " took the 1997 answer with it")
	assert_eq(_live().preset(), "fifth")


func test_an_older_modern_file_needs_nothing_written() -> void:
	for preset in ["modern", "modern_mana_burn"]:
		_boot_with(_older_file(preset))
		assert_false(Settings.rule(NEW), "%s: drawn as the step begins" % preset)
		assert_null(_on_disk("rule_" + NEW))
		assert_eq(_live().preset(), preset)


func test_an_older_custom_mix_keeps_the_player_default() -> void:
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
	assert_eq(SgTableRules.preset_label(upgraded), "1997 — Fifth Edition")


func test_a_remembered_standard_table_is_upgraded_off() -> void:
	var table := SgTableRules.standard()
	(table.forks as Dictionary).erase(NEW)
	var upgraded: Variant = SgTableRules.upgraded(table)
	assert_true(SgTableRules.valid(upgraded))
	assert_false(bool(upgraded.forks[NEW]))
