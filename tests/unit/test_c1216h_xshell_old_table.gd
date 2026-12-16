extends GutTest
## A HOST'S REMEMBERED LAN TABLE FROM AN OLDER BUILD MOVES TO THE NEW BURN
## TIMING (bug campaign 2026-12-16, hshell-6; game/settings.gd
## `_migrate_burn_table`, rules revision 4 of issue #22).
##
## A table remembered by 0.70.18 holds the ten forks that build knew. The
## move judged it on every fork implemented today and gave up at the first
## one it lacked, so since `potential_draws`,
## `no_window_after_combat_damage` and `shields_before_damage_effects`
## arrived no older table moved: a 30-life table on "Modern rules, mana
## burn on" read "Custom" and kept the pools emptying at every step. A fork
## the table lacks arrived after it was saved; the table's reader fills it
## ([method SgTableRules.upgraded]), so the move judges the forks it holds.

const TIMING := "pool_empties_on_attack"
## The forks a 0.70.18 build stored in a table (RulesOptions.IMPLEMENTED
## of that build).
const TEN_FORKS := ["mana_burn", "attackers_revocable", "tapped_artifacts_stop",
	"life_checked_at_phase_end", "pool_empties_on_attack", "free_damage_assignment",
	"damage_prevention_window", "damage_effects_fixed_order", "sacrifice_clauses_wait",
	"modern_legend_rule"]
## An older table still: before the fixed order, the waiting sacrifice
## clauses and the legend rule.
const SEVEN_FORKS := ["mana_burn", "attackers_revocable", "tapped_artifacts_stop",
	"life_checked_at_phase_end", "pool_empties_on_attack", "free_damage_assignment",
	"damage_prevention_window"]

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


## The old "Modern rules, mana burn on": the pools emptied at every step.
static func _old_burn() -> RulesOptions:
	var old := RulesOptions.new()
	old.set_preset("modern_mana_burn")
	old.set_fork(TIMING, false)
	return old


## A revision-3 settings file whose remembered table holds only [param keys]
## of [param options], at [param life].
func _boot_with_table(keys: Array, options: RulesOptions, life := 30) -> void:
	var forks := {}
	for key: String in keys:
		forks[key] = options.get_fork(key)
	var file := ConfigFile.new()
	file.set_value("options", Settings.RULES_REVISION_KEY, 3)
	file.set_value("options", SgTableRulesSetup.KEY, {"life": life, "forks": forks})
	assert_eq(file.save(Settings.PATH), OK)
	Settings.reload_file()


static func _stored_table() -> Dictionary:
	var file := ConfigFile.new()
	file.load(Settings.PATH)
	return file.get_value("options", SgTableRulesSetup.KEY, {})


func test_a_ten_fork_table_on_the_old_mix_moves() -> void:
	_boot_with_table(TEN_FORKS, _old_burn())
	var remembered := SgTableRulesSetup.remembered()
	assert_true(bool(remembered.forks[TIMING]), "the 0.70.18 table takes the new timing")
	assert_eq(SgTableRules.brief(remembered), "Modern rules, mana burn on  ·  30 life", "and keeps its preset's name")
	var stored := _stored_table()
	assert_true(bool(stored.get("forks", {}).get(TIMING, false)), "written to the file")
	assert_eq((stored.get("forks", {}) as Dictionary).size(), TEN_FORKS.size(),
		"only the timing changed: the reader fills the rest")


func test_an_older_seven_fork_table_on_the_old_mix_moves_too() -> void:
	_boot_with_table(SEVEN_FORKS, _old_burn(), 25)
	var remembered := SgTableRulesSetup.remembered()
	assert_true(bool(remembered.forks[TIMING]))
	assert_eq(SgTableRules.brief(remembered), "Modern rules, mana burn on  ·  25 life")


func test_a_ten_fork_table_on_another_mix_is_left_alone() -> void:
	var custom := _old_burn()
	custom.mana_burn = false
	custom.attackers_revocable = false
	_boot_with_table(TEN_FORKS, custom)
	assert_false(bool(SgTableRulesSetup.remembered().forks[TIMING]), "another mix keeps its timing")
	var fifth := RulesOptions.new()
	fifth.set_preset("fifth")
	_boot_with_table(TEN_FORKS, fifth)
	assert_eq(bool(SgTableRulesSetup.remembered().forks[TIMING]), fifth.get_fork(TIMING),
		"the 1997 table keeps its own")


func test_a_table_without_the_timing_has_nothing_to_move() -> void:
	var keys := TEN_FORKS.duplicate()
	keys.erase(TIMING)
	_boot_with_table(keys, _old_burn())
	assert_false((_stored_table().get("forks", {}) as Dictionary).has(TIMING), "no timing was invented")
	_boot_with_table([], _old_burn())
	assert_false((_stored_table().get("forks", {}) as Dictionary).has(TIMING), "an empty table is no mix")
