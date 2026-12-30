extends GameTest
## SHIELDS BEFORE OTHER DAMAGE EFFECTS ON THE SCREENS (AI campaign
## 2026-12-11, fplay): RulesOptions.shields_before_damage_effects. The engine
## half is tests/unit/test_c1211a_fplay_shields_first_fork.gd; this is what
## a person sees: the Options › Rules row (on under every preset since GitHub
## issue #34, a Custom table when off) and the LAN table, whose rules carry
## the switch to the referee and to every seat's view, and fill it ON in a
## table an older build remembered.

const KEY := "shields_before_damage_effects"
const LABEL := "Shields before other damage effects"

var _saved := {}


func before_each() -> void:
	super.before_each()
	for fork in RulesOptions.FORKS:
		var key: String = "rule_" + fork["key"]
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)


func after_each() -> void:
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	super.after_each()


func _walk(node: Node) -> Array:
	var out := [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out


func test_the_options_row_is_on_under_every_preset_and_off_is_custom() -> void:
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await get_tree().process_frame
	var row: CheckButton = null
	var preset: OptionButton = null
	for node in _walk(options):
		if node is CheckButton and node.text == LABEL:
			row = node
		if node is OptionButton and node.item_count == RulesOptions.PRESETS.size() + 1 \
				and node.get_item_text(node.item_count - 1) == RulesOptions.CUSTOM_LABEL:
			preset = node
	assert_not_null(row, "the Options › Rules row")
	assert_not_null(preset)
	if row == null or preset == null:
		return
	assert_false(row.disabled, "a live switch")
	assert_string_contains(row.tooltip_text, "1997:")
	assert_string_contains(row.tooltip_text, "Modern:")
	for index in RulesOptions.PRESETS.size():
		preset.item_selected.emit(index)
		assert_true(row.button_pressed, "%s: the shields first" % RulesOptions.PRESETS[index]["id"])
		assert_true(Settings.rule(KEY))
		row.button_pressed = false
		assert_eq(preset.get_item_text(preset.selected), RulesOptions.CUSTOM_LABEL,
			"switched off, %s is a Custom table" % RulesOptions.PRESETS[index]["id"])
		assert_false(Settings.rule(KEY))
		row.button_pressed = true
		assert_eq(preset.selected, index, "and on again, the preset's name is back")


func test_the_lan_table_carries_the_switch() -> void:
	var standard := SgTableRules.standard()
	assert_true(standard.forks.has(KEY), "the table rules name it")
	assert_true(standard.forks[KEY], "on at the standard table")
	var custom := SgTableRules.standard()
	custom.forks[KEY] = false
	assert_true(SgTableRules.valid(custom))
	assert_eq(SgTableRules.preset_label(custom), RulesOptions.CUSTOM_LABEL)
	assert_false(SgTableRules.options(custom).get_fork(KEY), "every seat's view of the table")
	# A table an older build remembered, without the key: filled ON, its
	# preset kept (every preset answers ON) — the 1997 table too.
	for id in ["modern_mana_burn", "fifth"]:
		var options := RulesOptions.new()
		options.set_preset(id)
		var older := SgTableRules.from_options(20, options)
		older.forks.erase(KEY)
		var upgraded: Dictionary = SgTableRules.upgraded(older)
		assert_true(upgraded.forks[KEY], id)
		assert_eq(SgTableRules.preset_label(upgraded), RulesOptions.preset_label(id), id)
	# The referee plays it.
	SgTableRules.apply(g, custom)
	assert_false(g.rules.shields_before_damage_effects)
	var plain := MtgGame.new()
	SgTableRules.apply(plain, SgTableRules.standard())
	assert_true(plain.rules.shields_before_damage_effects)
