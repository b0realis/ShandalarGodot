extends GutTest
## Campaign 2026-12-15 (pblock B2) — THE TERRITORY MENU'S `Done` AND
## `Cancel`, AND THE DOUBLE-CLICK THAT ARRANGES.
##
## `Duel.hlp`, topic **Territory**, lists `Done` and `Cancel` among the
## mini-menu's options and topic **Situation Bar** says the bar's buttons
## are the same commands; the 1997 executable puts them at the head of the
## menu, `Done` first, each only while the bar has that button, in the
## bar's own words (`@BUTTONLABELS`). The owner's picks: exactly that (no
## greyed entries), the menu's Done is the bar button's single pass, and a
## double-click on a territory's empty ground runs that territory's
## Arrange — a second one undoes it — with `DblClk` beside the Arrange line
## of the territory the menu was called on.

var screen: DuelScreen
var g: MtgGame


func before_each() -> void:
	Settings.clear_value(ArrangeButton.KEPT_MINE)   # kept between duels (issue #37)
	Settings.clear_value(ArrangeButton.KEPT_THEIRS)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	g = screen.game


func after_each() -> void:
	Settings.clear_value(ArrangeButton.KEPT_MINE)   # kept between duels (issue #37)
	Settings.clear_value(ArrangeButton.KEPT_THEIRS)
	if screen != null and screen._territory_menu != null:
		screen._territory_menu.hide()
	g = null


func _summon(card_name: String, pid: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _give(card_name: String, pid: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[pid].hand.append(inst)
	return inst


## Seat 0's first main phase, with priority and nothing going on.
func _my_main() -> void:
	g.active_player = 0
	g._step_index = Mtg.STEP_ORDER.find(Mtg.Step.MAIN1)
	g.awaiting_attackers = false
	g.awaiting_blockers = false
	g.priority_player = 0
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()


## Seat 1 attacks; seat 0 is asked for its blocks.
func _attack(attackers: Array) -> void:
	g._probing = true
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false
	var ids: Array = []
	for card: CardInstance in attackers: ids.append(card.id)
	assert_eq(g.declare_attackers(1, ids), "")
	for _i in 10:
		if g.awaiting_blockers: break
		g.pass_priority(g.priority_player)
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS, "control: the screen asks for the blocks")


## The open menu's lines, top to bottom, `--` for a rule.
func _lines(pid := 0) -> Array:
	screen._open_territory_menu(pid, Vector2(400, 500))
	var out: Array = []
	var menu: PopupMenu = screen._territory_menu
	for i in menu.item_count:
		out.append("--" if menu.is_item_separator(i) else menu.get_item_text(i))
	return out


func _choose(id: int) -> void:
	screen._territory_menu.hide()
	screen._territory_menu.id_pressed.emit(id)


func _press(pid: int, double: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = double
	click.position = Vector2(400, 500)
	click.global_position = Vector2(400, 500)
	screen._on_territory_input(click, pid)


# ==================================================== the entries by moment ==

func test_done_alone_heads_the_menu_in_a_quiet_main_phase() -> void:
	_my_main()
	assert_true(screen._done_applies(), "control: the bar's Done is lit")
	assert_false(screen._cancel_button.visible, "control: the bar has no Cancel")
	var lines := _lines()
	assert_eq(lines.slice(0, 2), ["Done", "Go to: Upkeep phase"])
	assert_false(lines.has("Cancel"))
	assert_false(screen._territory_menu.is_item_disabled(0))


func test_cancel_alone_heads_it_while_a_spell_is_aimed() -> void:
	_summon("Plains", 0)
	var ogre := _summon("Gray Ogre", 1)
	var swords := _give("Swords to Plowshares", 0)
	_my_main()
	screen._on_card_clicked(swords)
	assert_eq(screen.mode, DuelScreen.Mode.TARGETING, "control: the spell is being aimed")
	assert_false(screen._done_applies(), "control: one target, nothing for Done to close")
	var lines := _lines()
	assert_eq(lines.slice(0, 2), ["Cancel", "Go to: Upkeep phase"])
	assert_false(lines.has("Done"))
	# The entry is the bar's Cancel: the spell is dropped, the card stays.
	_choose(DuelScreen.BAR_CANCEL_ID)
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)
	assert_null(screen._pending_card)
	assert_eq(swords.zone, Mtg.Zone.HAND)
	assert_eq(ogre.zone, Mtg.Zone.BATTLEFIELD)


func test_both_head_it_while_blocks_are_pencilled() -> void:
	var minotaur := _summon("Hurloon Minotaur", 1)
	var knight := _summon("White Knight", 0)
	_attack([minotaur])
	assert_eq(_lines().slice(0, 2), ["Done", "Go to: Upkeep phase"], "nothing to cancel yet")
	screen._pick_block(knight)
	screen._pick_block(minotaur)
	screen._refresh()
	assert_true(screen._cancel_button.visible, "control: the bar has both buttons")
	assert_eq(_lines().slice(0, 3), ["Done", "Cancel", "Go to: Upkeep phase"])
	# Cancel clears the lineup, as the bar's does...
	_choose(DuelScreen.BAR_CANCEL_ID)
	assert_eq(screen._block_map, {})
	assert_true(g.awaiting_blockers)
	# ...and Done declares it.
	screen._pick_block(knight)
	screen._pick_block(minotaur)
	_lines()
	_choose(DuelScreen.BAR_DONE_ID)
	assert_false(g.awaiting_blockers, "the menu's Done is the bar's Done")
	assert_true(g.combat.is_blocking(knight.id, minotaur.id))


func test_neither_is_listed_while_no_seat_at_the_screen_may_act() -> void:
	_my_main()
	g.priority_player = -1
	assert_false(screen._done_applies(), "control: the bar's Done is dark")
	var lines := _lines()
	assert_eq(lines[0], "Go to: Upkeep phase", "the menu as it always was")
	assert_false(lines.has("Done"))
	assert_false(lines.has("Cancel"))
	# ...nor while the computer holds priority.
	screen._ais[1] = AiPlayer.new(1, AiProfile.wizard())
	g.priority_player = 1
	assert_eq(_lines()[0], "Go to: Upkeep phase")
	screen._ais.erase(1)
	g.priority_player = 0


func test_nothing_is_ever_greyed_in() -> void:
	# The original leaves out what does not apply; so do the two entries.
	_my_main()
	_lines()
	for i in screen._territory_menu.item_count:
		var id := screen._territory_menu.get_item_id(i)
		if id == DuelScreen.BAR_DONE_ID or id == DuelScreen.BAR_CANCEL_ID:
			assert_false(screen._territory_menu.is_item_disabled(i))
	assert_eq(screen._territory_menu.get_item_index(DuelScreen.BAR_CANCEL_ID), -1)


func test_the_entry_wears_the_bars_own_word() -> void:
	_my_main()
	screen._pass_button.text = "Begin"
	assert_eq(_lines()[0], "Begin", "at the beginning of combat the bar says Begin")


func test_the_menus_done_is_the_single_pass() -> void:
	_my_main()
	var step_before := g.current_step()
	_lines()
	_choose(DuelScreen.BAR_DONE_ID)
	assert_eq(g.priority_player, 1, "priority went to the other seat, once")
	assert_eq(g.current_step(), step_before, "and the duel did not run on")
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "no standing order was given")


func test_the_rest_of_the_menu_follows_as_before() -> void:
	_my_main()
	var lines := _lines()
	assert_eq(lines.slice(1, 15), [
		"Go to: Upkeep phase", "Go to: Draw phase", "Go to: Main phase (precombat)",
		"Go to: Main phase (combat)", "Go to: Attack Fast Effects phase",
		"Go to: Choose Defenders phase", "Go to: Block Fast Effects phase",
		"Go to: Resolve first strike damage", "Go to: Resolve combat",
		"Go to: Main phase (postcombat)", "Go to: Discard phase", "Go to: Cleanup phase",
		"Go to: Start of next turn", "Go to: next phase"])
	assert_eq(lines[15], "--")
	assert_eq(lines.slice(17), ["Arrange opponent's cards", "Duel Options...", "Show ID tags",
		"Show invisible effects", "Show all cards' summoning sickness", "Minimize", "Help...",
		"Concede"])


# ======================================================== the double-click ==

func test_dblclk_stands_beside_the_arrange_line_of_the_half_clicked() -> void:
	_my_main()
	var mine := _lines(0)
	var yours := mine[mine.find("--") + 1] as String
	assert_true(yours.begins_with("Arrange your cards "), yours)
	assert_true(yours.ends_with(TerritoryMenu.DOUBLE_CLICK), yours)
	assert_true(mine.has("Arrange opponent's cards"), "the other half's line says nothing of it")
	# Two people at one screen: the upper half's menu is the second
	# player's, and "your cards" there are the upper half's.
	var upper := _lines(1)
	assert_true((upper[upper.find("--") + 1] as String).ends_with("DblClk"), str(upper))
	assert_true(upper.has("Arrange opponent's cards"))
	# Against the computer its half's menu speaks for the player, and the
	# line that arranges the half clicked is the opponent's.
	screen._ais[1] = AiPlayer.new(1, AiProfile.wizard())
	var theirs := _lines(1)
	screen._ais.erase(1)
	assert_true(theirs.has("Arrange your cards"), str(theirs))
	var other := theirs[theirs.find("--") + 2] as String
	assert_true(other.begins_with("Arrange opponent's cards ") and other.ends_with("DblClk"), other)


func test_the_arrange_lines_still_arrange() -> void:
	_my_main()
	_lines(0)
	_choose(DuelScreen.REST_BASE)
	assert_eq(screen._arranged, [true, false])
	_lines(0)
	assert_true(screen._territory_menu.is_item_checked(
		screen._territory_menu.get_item_index(DuelScreen.REST_BASE)), "and the line wears its tick")


func test_a_double_click_on_the_ground_arranges_that_territory() -> void:
	_my_main()
	_press(0, false)
	assert_eq(screen._arranged, [false, false], "one click on the ground does nothing")
	_press(0, true)
	assert_eq(screen._arranged, [true, false], "the second arranges the territory clicked")
	assert_eq(screen._prompt_label.text, "Arrange your cards: on")
	screen._open_territory_menu(0, Vector2(400, 500))
	assert_true(screen._territory_menu.is_item_checked(
		screen._territory_menu.get_item_index(DuelScreen.REST_BASE)), "the menu's tick follows")
	screen._territory_menu.hide()


func test_a_second_double_click_undoes_it() -> void:
	_my_main()
	_press(1, false)
	_press(1, true)
	assert_eq(screen._arranged, [false, true], "the opponent's territory, and only it")
	assert_eq(screen._prompt_label.text, "Arrange opponent's cards: on")
	_press(1, false)
	_press(1, true)
	assert_eq(screen._arranged, [false, false])
	assert_eq(screen._prompt_label.text, "Arrange opponent's cards: off")


func test_both_presses_must_land_on_the_same_ground() -> void:
	_my_main()
	# The first press went to a card (it never reached the ground): the
	# engine still calls the second "double".
	_press(0, true)
	assert_eq(screen._arranged, [false, false], "a second press alone is no double-click")
	_press(0, false)
	_press(1, true)
	assert_eq(screen._arranged, [false, false], "nor two presses on different territories")
	# Too slow is two clicks.
	_press(0, false)
	screen._territory_press_ms -= DuelScreen.TERRITORY_DOUBLE_MS + 1
	_press(0, true)
	assert_eq(screen._arranged, [false, false], "nor two presses half a second apart")
	# A third press is a fresh first, not another double.
	_press(0, false)
	_press(0, true)
	_press(0, true)
	assert_eq(screen._arranged, [true, false], "arranged once, not twice")


func test_it_does_not_arrange_under_a_window() -> void:
	_my_main()
	screen._toss_active = true
	_press(0, false)
	_press(0, true)
	assert_eq(screen._arranged, [false, false], "the table is not in play yet")
	screen._toss_active = false


func test_the_pad_pointers_double_press_arrives_as_the_same_event() -> void:
	# PadControls and TouchControls synthesize the mouse button with its
	# `double_click` flag (`PadControls._button`); this is that event.
	_my_main()
	for double in [false, true]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = true
		mb.double_click = double
		mb.position = Vector2(400, 500)
		mb.global_position = Vector2(400, 500)
		mb.button_mask = MOUSE_BUTTON_MASK_LEFT
		mb.device = 0
		screen._on_territory_input(mb, 0)
	assert_eq(screen._arranged, [true, false])
	# ...and its right button opens the menu the two entries are on.
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = Vector2(400, 500)
	right.global_position = Vector2(400, 500)
	screen._on_territory_input(right, 0)
	assert_true(screen._territory_menu.visible)
	assert_eq(screen._territory_menu.get_item_text(0), "Done")
