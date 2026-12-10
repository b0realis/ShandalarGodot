extends GameTest
## THE 1997 COMBAT WINDOWS FORK ON THE SCREENS (rules-engine campaign
## 2026-12-10, fphase T4): RulesOptions.no_window_after_combat_damage.
## The engine half is tests/unit/test_c1210e_fphase_combat_windows_fork.gd;
## this is what a person sees: the Options row (off under every preset,
## a Custom table when on), the duel screen's own window list (no
## "first-strike damage has been dealt" window where the switch has taken
## it away, so Done and the automatic pass cannot wait in it), the bar
## after a combat, and the LAN table, whose rules carry the switch to the
## referee and to every seat's view.

const KEY := "no_window_after_combat_damage"
const LABEL := "No fast effects after combat damage"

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


func test_the_options_row_is_off_under_every_preset_and_on_is_custom() -> void:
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
		assert_false(row.button_pressed, "%s keeps both windows" % RulesOptions.PRESETS[index]["id"])
		assert_false(Settings.rule(KEY))
		row.button_pressed = true
		assert_eq(preset.get_item_text(preset.selected), RulesOptions.CUSTOM_LABEL,
			"switched on, %s is a Custom table" % RulesOptions.PRESETS[index]["id"])
		assert_true(Settings.rule(KEY))
		row.button_pressed = false
		assert_eq(preset.selected, index, "and off again, the preset's name is back")


func _screen() -> DuelScreen:
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	return screen


func test_no_first_strike_window_where_the_switch_took_it(on = use_parameters([false, true])) -> void:
	var screen := await _screen()
	var game: MtgGame = screen.game
	game.rules.set_fork(KEY, on)
	game._step_index = Mtg.STEP_ORDER.find(Mtg.Step.FIRST_STRIKE_DAMAGE)
	assert_eq(screen._instant_window_reason(), "" if on else "first-strike damage has been dealt",
		"the screen holds no window the rules have taken away")


func test_your_attack_comes_back_to_your_second_main_phase() -> void:
	var screen := await _screen()
	var game: MtgGame = screen.game
	game.rules.set_fork(KEY, true)
	game.active_player = 0
	var bears := CardInstance.new(CardRegistry.get_card("Grizzly Bears"), game._next_instance_id, 0)
	game._next_instance_id += 1
	game._instances[bears.id] = bears
	game._put_on_battlefield(bears, 0)
	bears.summoning_sick = false
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	assert_ok(game.declare_attackers(0, [bears.id]))
	assert_ok(game.pass_priority(0))
	assert_ok(game.pass_priority(1))
	assert_true(game.awaiting_blockers, "control: the computer's blocks are owed")
	assert_ok(game.declare_blockers(1, {}))
	var life := game.players[1].life
	assert_ok(game.pass_priority(0))
	assert_ok(game.pass_priority(1))
	assert_eq(game.current_step(), Mtg.Step.MAIN2, "no stop after the damage, none at the end of combat")
	assert_eq(game.players[1].life, life - 2)
	assert_string_starts_with(screen._status_message(), "Main phase (after combat): cast spells")


# ------------------------------------------------------- the LAN table --

var _referee: SgPracticeMatch


func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Friendly duel", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": 1,
		"ready": [true, true], "connected": [true, true], "game": _referee.view(seat),
		"deck_names": _referee.deck_names.duplicate(), "deck": {}}


func test_the_lan_table_carries_the_switch() -> void:
	var standard := SgTableRules.standard()
	assert_true(standard.forks.has(KEY), "the table rules name it")
	assert_false(standard.forks[KEY], "off at the standard table")
	var custom := SgTableRules.standard()
	custom.forks[KEY] = true
	assert_true(SgTableRules.valid(custom))
	assert_eq(SgTableRules.preset_label(custom), RulesOptions.CUSTOM_LABEL)
	# A table an older build remembered, without the key: filled OFF, its
	# preset kept (every preset answers OFF).
	var older := SgTableRules.standard()
	older.forks.erase(KEY)
	var upgraded: Dictionary = SgTableRules.upgraded(older)
	assert_false(upgraded.forks[KEY])
	assert_eq(SgTableRules.preset_label(upgraded), SgTableRules.preset_label(SgTableRules.standard()))
	# The referee plays it, and the guest's view shows the duel where it is.
	_referee = SgPracticeMatch.new(42)
	_referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	SgTableRules.apply(g, custom)
	assert_true(g.rules.no_window_after_combat_damage)
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {}))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(g.current_step(), Mtg.Step.MAIN2)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var guest := SgDuelView.new()
	viewport.add_child(guest)
	guest.present(_room(1), true, false)
	for i in 8:
		await get_tree().process_frame
	assert_true(guest.game.rules.no_window_after_combat_damage, "the guest's view carries the switch")
	assert_eq(guest.game.current_step(), Mtg.Step.MAIN2)
	assert_eq(guest.game.players[0].life, 18, "the guest (its own seat 0) took the damage")
