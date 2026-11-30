extends GutTest
## THE MODERN LEGEND RULE SWITCH (the owner's word of 2026-11-30: *"keep
## [the rules] as is but let's implement a new modern legend rule on/off
## switch in Options that lets you pick which one"*):
## RulesOptions.modern_legend_rule, Options › Rules "Modern legend rule
## (choose which to keep)".
##
## Its 1997 answer is OFF and its modern answer ON, and EVERY preset carries
## it as an exception at OFF, the way `sacrifice_clauses_wait` is kept: the
## default changes nothing, every preset still reads by its name, and
## switching it on is a "Custom" mix. It reaches the Options row, Help's
## rules page, the card-kinds page's legend paragraph and the settings file
## like every other implemented fork; an older settings file needs nothing
## written for it, since every preset answers it the same as the default.

const KEY := "modern_legend_rule"
const LABEL := "Modern legend rule (choose which to keep)"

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


# ================================================================ the fork ==

func test_the_fork_is_implemented_with_its_two_answers() -> void:
	var fork := _fork()
	assert_false(fork.is_empty(), "a fork")
	assert_true(RulesOptions.IMPLEMENTED.has(KEY), "and a live one")
	assert_eq(RulesOptions.FORKS.back()["key"], KEY, "the tenth row, after the ninth")
	assert_false(bool(fork["fifth_value"]), "1997: the newest is buried")
	assert_true(RulesOptions.modern_answer(fork), "modern: the controller chooses")
	assert_eq(String(fork["label"]), LABEL)
	assert_string_contains(String(fork["fifth"]), "buried")
	assert_string_contains(String(fork["fifth"]), "newest")
	assert_string_contains(String(fork["modern"]), "choose")
	assert_string_contains(String(fork["modern"]), "graveyard")
	for text in [String(fork["fifth"]), String(fork["modern"]), String(fork["label"])]:
		assert_false(text.contains("CR "), "no rules citation in player text: " + text)
		assert_false(text.contains("docs/"), text)
	assert_string_contains(String(fork["source"]), "704.5j", "the citation lives in the source")


func test_every_preset_keeps_it_off_and_still_reads_by_name() -> void:
	for entry in RulesOptions.PRESETS:
		var rules := RulesOptions.new()
		rules.set_preset(entry["id"])
		assert_false(rules.get_fork(KEY), "%s keeps the 1997 legend rule" % entry["id"])
		assert_eq(rules.preset(), entry["id"], "and reads as itself")
		rules.set_fork(KEY, true)
		assert_eq(rules.preset(), "custom", "%s with it on is a custom mix" % entry["id"])
	assert_eq(RulesOptions.new().preset(), "modern", "a fresh engine still reads Modern rules")
	var stale := RulesOptions.new()
	stale.set_preset("no such preset")
	assert_false(stale.get_fork(KEY), "a stale preset name is the Modern rules preset, exceptions and all")


# ============================================================ the settings ==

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


static func _live() -> RulesOptions:
	var live := RulesOptions.new()
	for fork in RulesOptions.FORKS:
		live.set_fork(fork["key"], Settings.rule(fork["key"]))
	return live


func test_the_player_default_is_off() -> void:
	_boot_with({"music_volume_db": -6.0})
	assert_false(Settings.rule(KEY))
	assert_null(_on_disk("rule_" + KEY), "reading a default writes nothing")
	assert_eq(_live().preset(), RulesOptions.DEFAULT_PRESET)


func test_a_ruleset_saved_before_the_switch_keeps_its_preset() -> void:
	for preset in ["modern", "modern_mana_burn", "fifth"]:
		var options := RulesOptions.new()
		options.set_preset(preset)
		var stored := {Settings.RULES_REVISION_KEY: Settings.RULES_REVISION}
		for fork in RulesOptions.FORKS:
			if fork["key"] != KEY:
				stored["rule_" + String(fork["key"])] = options.get_fork(fork["key"])
		_boot_with(stored)
		assert_false(Settings.rule(KEY), preset)
		assert_eq(_live().preset(), preset, "%s: the Options screen still names it" % preset)
		assert_null(_on_disk("rule_" + KEY), "%s: nothing written for it" % preset)


func test_a_stored_answer_is_the_player_s() -> void:
	_boot_with({"rule_" + KEY: true})
	assert_true(Settings.rule(KEY))
	assert_eq(_live().preset(), "custom")


# ======================================================= the screens ==

func _help_text(title: String) -> String:
	var text := ""
	for page: Dictionary in HelpPages.pages():
		if String(page.get("title", "")) != title:
			continue
		for block: Dictionary in page["blocks"]:
			text += String(block.get("text", "")) + "\n"
	return text


func test_help_explains_the_switch() -> void:
	var rules := _help_text("Which rules this game plays by")
	assert_string_contains(rules, LABEL)
	assert_string_contains(rules, "choose")
	var kinds := _help_text("The kinds of card")
	assert_string_contains(kinds, "the 1997 rule, first in time, first in right",
		"the default explanation stays the 1997 rule")
	assert_string_contains(kinds, "Modern legend rule switch")
	assert_string_contains(kinds, "chooses which one to keep")


func test_the_options_row_flips_the_readout_to_custom_and_back() -> void:
	var saved := {}
	for fork in RulesOptions.FORKS:
		var key: String = "rule_" + fork["key"]
		saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	var screen: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var row: CheckButton = null
	var preset: OptionButton = null
	var stack: Array[Node] = [screen]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CheckButton and node.text == LABEL:
			row = node
		elif node is OptionButton and node.item_count == RulesOptions.PRESETS.size() + 1 \
				and node.get_item_text(node.item_count - 1) == RulesOptions.CUSTOM_LABEL:
			preset = node
		stack.append_array(node.get_children())
	assert_not_null(row, "the Options row")
	assert_not_null(preset)
	if row == null or preset == null: return
	assert_false(row.disabled, "switchable")
	assert_false(row.button_pressed, "off by default")
	assert_string_contains(row.tooltip_text, "1997: ")
	assert_string_contains(row.tooltip_text, "Modern: ")
	assert_string_contains(row.tooltip_text, "buried")
	assert_eq(preset.get_item_text(preset.selected), "Modern rules, mana burn on")
	# The row fits its line beside its "?" button: the label is not cut.
	var line := row.get_parent() as Control
	await get_tree().process_frame
	assert_lte(row.get_combined_minimum_size().x, line.size.x,
		"the row's text fits (%s of %s px)" % [row.get_combined_minimum_size().x, line.size.x])
	row.button_pressed = true
	assert_true(Settings.rule(KEY))
	assert_eq(preset.get_item_text(preset.selected), "Custom")
	row.button_pressed = false
	assert_false(Settings.rule(KEY))
	assert_eq(preset.get_item_text(preset.selected), "Modern rules, mana burn on", "and back")
	preset.item_selected.emit(2)            # 1997 — Fifth Edition
	assert_false(row.button_pressed, "the 1997 preset keeps it off")
	preset.item_selected.emit(0)            # Modern rules
	assert_false(row.button_pressed, "and so does Modern rules")
	for key in saved:
		if saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, saved[key])
