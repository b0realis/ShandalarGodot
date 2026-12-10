extends GutTest
## THE FORK FOR END-OF-TURN EFFECTS (rules and AI campaign 2026-12-09, R3,
## duel-011): RulesOptions.delayed_effects_at_once, Options › Rules
## "End-of-turn effects happen at once".
##
## The 1997 game ran what a card says happens "at end of combat" or "at end
## of turn" with nobody able to answer it — `Duel.hlp`, topic Cleanup
## Phase: *"Anything that a card says happens at end of turn happens at the
## very end of the cleanup phase ... neither player can use fast effects"*;
## topic Combat: *"Finally, combat ends. Any effects that happen at end of
## combat take place. Neither player can do anything during this step."*
## Modern Magic makes each of them a delayed triggered ability on the
## stack (CR 603.7). So the fork's 1997 answer is ON (the 1997 preset) and
## both modern presets — and a fresh engine — answer OFF. It is a fork like
## the others: an Options row, a settings key, a LAN table field; a
## settings file or a remembered LAN table saved before it existed keeps
## the preset it was saved under.

const KEY := "delayed_effects_at_once"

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


static func _fork() -> Dictionary:
	for fork in RulesOptions.FORKS:
		if fork["key"] == KEY:
			return fork
	return {}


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


## What a build before this fork wrote for [param preset]: every other
## fork, at [param revision].
static func _older_file(preset: String, revision: int, without: Array = []) -> Dictionary:
	var options := RulesOptions.new()
	options.set_preset(preset)
	var stored := {Settings.RULES_REVISION_KEY: revision}
	for fork in RulesOptions.FORKS:
		if fork["key"] != KEY and not without.has(fork["key"]):
			stored["rule_" + fork["key"]] = options.get_fork(fork["key"])
	return stored


static func _live() -> RulesOptions:
	var live := RulesOptions.new()
	for fork in RulesOptions.FORKS:
		live.set_fork(fork["key"], Settings.rule(fork["key"]))
	return live


# ================================================================ the fork ==

func test_the_fork_is_implemented_with_its_two_answers() -> void:
	var fork := _fork()
	assert_false(fork.is_empty(), "a fork")
	assert_true(RulesOptions.IMPLEMENTED.has(KEY), "and a live one")
	assert_true(bool(fork["fifth_value"]), "1997: it happens at once")
	assert_false(RulesOptions.modern_answer(fork), "modern: a delayed trigger on the stack")
	assert_eq(String(fork["label"]), "End-of-turn effects happen at once")
	assert_string_contains(String(fork["fifth"]), "Cockatrice")
	assert_string_contains(String(fork["fifth"]), "Nobody can answer it")
	assert_string_contains(String(fork["modern"]), "Spell Chain")
	for text in [String(fork["fifth"]), String(fork["modern"]), String(fork["label"])]:
		assert_false(text.contains("CR "), "no rules citation in player text: " + text)
		assert_false(text.contains("docs/"), text)
		assert_false(text.contains("colour"), "American English: " + text)
	assert_string_contains(String(fork["source"]), "Duel.hlp")
	assert_string_contains(String(fork["source"]), "603.7", "the citation lives in the source")


func test_the_presets_answer_it_by_their_edition() -> void:
	var fifth := RulesOptions.new()
	fifth.set_preset("fifth")
	assert_true(fifth.delayed_effects_at_once, "1997 — Fifth Edition: at once")
	for preset in ["modern", "modern_mana_burn"]:
		var rules := RulesOptions.new()
		rules.set_preset(preset)
		assert_false(rules.delayed_effects_at_once, "%s: on the stack" % preset)
		assert_eq(rules.preset(), preset, "and it still reads as itself")
		rules.delayed_effects_at_once = true
		assert_eq(rules.preset(), "custom", "%s with it on is a custom mix" % preset)
	assert_false(RulesOptions.new().delayed_effects_at_once, "a fresh engine plays the modern answer")
	assert_eq(RulesOptions.new().preset(), "modern")
	fifth.delayed_effects_at_once = false
	assert_eq(fifth.preset(), "custom")


# ======================================================== the settings ==

func test_the_player_default_is_the_stack() -> void:
	_boot_with({"music_volume_db": -6.0})
	assert_false(Settings.rule(KEY))
	assert_null(_on_disk("rule_" + KEY), "reading a default writes nothing")
	assert_eq(_live().preset(), RulesOptions.DEFAULT_PRESET)


func test_a_saved_1997_preset_stays_the_1997_preset() -> void:
	# 0.70.20-0.70.31 wrote revision 4; the oldest files revision 2, before
	# the fixed damage order (revision 3) existed too.
	_boot_with(_older_file("fifth", 4))
	assert_true(Settings.rule(KEY), "revision 4: the 1997 answer")
	assert_eq(_on_disk("rule_" + KEY), true, "and the file says so")
	assert_eq(_on_disk(Settings.RULES_REVISION_KEY), Settings.RULES_REVISION)
	assert_eq(_live().preset(), "fifth", "the Options screen still names the preset")
	_boot_with(_older_file("fifth", 2, ["damage_effects_fixed_order"]))
	assert_true(Settings.rule(KEY), "revision 2: the 1997 answer")
	assert_true(Settings.rule("damage_effects_fixed_order"), "and revision 3's fork too")
	assert_eq(_live().preset(), "fifth")


func test_a_saved_modern_preset_needs_nothing_written() -> void:
	for preset in ["modern", "modern_mana_burn"]:
		_boot_with(_older_file(preset, 4))
		assert_false(Settings.rule(KEY), "%s: on the stack" % preset)
		assert_null(_on_disk("rule_" + KEY), "%s: the default already says so" % preset)
		assert_eq(_live().preset(), preset)


func test_a_custom_mix_keeps_the_player_default() -> void:
	var stored := _older_file("fifth", 4)
	stored["rule_mana_burn"] = false
	_boot_with(stored)
	assert_false(Settings.rule(KEY), "a custom mix: the player default")
	assert_null(_on_disk("rule_" + KEY))
	assert_eq(_on_disk(Settings.RULES_REVISION_KEY), Settings.RULES_REVISION, "looked at once")


func test_a_file_of_this_revision_is_not_touched() -> void:
	_boot_with(_older_file("fifth", Settings.RULES_REVISION))
	assert_false(Settings.rule(KEY), "already looked at: not again")
	assert_null(_on_disk("rule_" + KEY))


# ======================================================== the LAN table ==

func test_the_lan_table_carries_the_fork() -> void:
	var standard := SgTableRules.standard()
	assert_true(standard.forks.has(KEY))
	assert_false(standard.forks[KEY], "the standard table stacks them")
	assert_true(SgDuelPresentation.RULES.has(KEY), "every seat's view carries it")
	var custom := SgTableRules.standard()
	custom.forks[KEY] = true
	assert_true(SgTableRules.valid(custom))
	assert_eq(SgTableRules.brief(custom), "Custom  ·  20 life")
	var game := MtgGame.new()
	SgTableRules.apply(game, custom)
	assert_true(game.rules.delayed_effects_at_once, "the referee's game plays it")


func test_a_remembered_older_table_keeps_its_preset() -> void:
	for preset in ["modern", "modern_mana_burn", "fifth"]:
		var options := RulesOptions.new()
		options.set_preset(preset)
		var older := SgTableRules.from_options(30, options)
		older.forks.erase(KEY)
		assert_false(SgTableRules.valid(older), "an older build's table is not this build's shape")
		var upgraded: Dictionary = SgTableRules.upgraded(older)
		assert_true(SgTableRules.valid(upgraded), preset)
		assert_eq(bool(upgraded.forks[KEY]), preset == "fifth", preset)
		assert_eq(SgTableRules.preset_label(upgraded), RulesOptions.preset_label(preset))


## The host's remembered table on the OLD burn mix (before revision 4) was
## saved before this fork too: it still moves to the new pool timing.
func test_a_remembered_old_burn_table_without_the_fork_still_moves() -> void:
	var old := RulesOptions.new()
	old.set_preset("modern_mana_burn")
	old.pool_empties_on_attack = false
	var table := SgTableRules.from_options(30, old)
	table.forks.erase(KEY)
	_boot_with({Settings.RULES_REVISION_KEY: 3, SgTableRulesSetup.KEY: table})
	var remembered := SgTableRulesSetup.remembered()
	assert_true(bool(remembered.forks["pool_empties_on_attack"]), "the phase timing now")
	assert_eq(SgTableRules.brief(remembered), "Modern rules, mana burn on  ·  30 life")
