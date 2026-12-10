extends GutTest
## GITHUB ISSUE #22, THE SAVED SETTINGS (rules revision 4). "Modern rules,
## mana burn on" now empties the pools at phase ends (the owner's ruling of
## 2026-12-04). A file on the old burn mix, stored or left at the player
## default, moves with the preset; any other mix keeps the step timing it
## was played under. So does the host's remembered SGManalink table.

const TIMING := "pool_empties_on_attack"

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


## The old "Modern rules, mana burn on": the new preset with the step clear.
static func _old_burn() -> RulesOptions:
	var old := RulesOptions.new()
	old.set_preset("modern_mana_burn")
	old.set_fork(TIMING, false)
	return old


## A revision-3 file with every fork of [param options] stored, as the
## Options screen's preset writes them.
static func _stored(options: RulesOptions) -> Dictionary:
	var out := {Settings.RULES_REVISION_KEY: 3}
	for fork in RulesOptions.FORKS:
		out["rule_" + fork["key"]] = options.get_fork(fork["key"])
	return out


static func _live() -> RulesOptions:
	var live := RulesOptions.new()
	for fork in RulesOptions.FORKS:
		live.set_fork(fork["key"], Settings.rule(fork["key"]))
	return live


func test_a_saved_burn_preset_moves_with_the_preset() -> void:
	_boot_with(_stored(_old_burn()))
	assert_true(Settings.rule(TIMING), "the phase timing now")
	assert_eq(_live().preset(), "modern_mana_burn", "and it keeps its name")
	assert_eq(_on_disk("rule_" + TIMING), true, "written")
	assert_eq(_on_disk(Settings.RULES_REVISION_KEY), Settings.RULES_REVISION)
	assert_gte(Settings.RULES_REVISION, 4, "revision 4, or a later one (5: the delayed-effects and Earthbind forks, 2026-12-09)")


func test_a_burn_preset_partly_stored_moves_too() -> void:
	# A file holding some of the old answers, the rest left at the default.
	_boot_with({Settings.RULES_REVISION_KEY: 3, "rule_mana_burn": true, "rule_" + TIMING: false})
	assert_true(Settings.rule(TIMING))
	assert_eq(_live().preset(), "modern_mana_burn")


func test_plain_modern_and_1997_are_untouched() -> void:
	for preset in ["modern", "fifth"]:
		var options := RulesOptions.new()
		options.set_preset(preset)
		_boot_with(_stored(options))
		assert_eq(Settings.rule(TIMING), options.pool_empties_on_attack, preset)
		assert_eq(_live().preset(), preset)


func test_a_custom_mix_keeps_the_step_timing_it_played() -> void:
	# One switch turned by hand, the rest at the old default: the timing was
	# the old default's step clear, so it is written down.
	_boot_with({Settings.RULES_REVISION_KEY: 3, "rule_attackers_revocable": false})
	assert_false(Settings.rule(TIMING), "the mix plays as it did")
	assert_eq(_on_disk("rule_" + TIMING), false)
	assert_true(Settings.rule("mana_burn"))


func test_a_file_with_no_rules_reads_the_new_default() -> void:
	_boot_with({Settings.RULES_REVISION_KEY: 3, "music_volume": 0.5})
	assert_true(Settings.rule(TIMING))
	assert_null(_on_disk("rule_" + TIMING), "nothing written for a default")


func test_a_mix_chosen_on_this_build_is_left_alone() -> void:
	var stored := _stored(_old_burn())
	stored[Settings.RULES_REVISION_KEY] = 4
	_boot_with(stored)
	assert_false(Settings.rule(TIMING), "burn with the step clear, chosen as Custom")
	assert_eq(_live().preset(), "custom")


func test_a_remembered_host_table_on_the_old_mix_moves() -> void:
	var table := SgTableRules.from_options(30, _old_burn())
	_boot_with({Settings.RULES_REVISION_KEY: 3, SgTableRulesSetup.KEY: table})
	var remembered := SgTableRulesSetup.remembered()
	assert_true(bool(remembered.forks[TIMING]))
	assert_eq(SgTableRules.brief(remembered), "Modern rules, mana burn on  ·  30 life")
	var custom := _old_burn()
	custom.mana_burn = false
	custom.attackers_revocable = false
	var other := SgTableRules.from_options(30, custom)
	_boot_with({Settings.RULES_REVISION_KEY: 3, SgTableRulesSetup.KEY: other})
	assert_false(bool(SgTableRulesSetup.remembered().forks[TIMING]), "another mix is left alone")
