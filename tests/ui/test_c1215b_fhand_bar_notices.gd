extends GameTest
## THE SITUATION BAR'S NOTICES ARE NOT REFUSALS (the follow-up round of
## 2026-12-15, H1). The owner: *"\"Arrange your cards: on\" is drawn in the
## red used for refusals. - ok make it nicer :)"*.
##
## The bar has three voices. Its standing sentence is pale; a refusal is
## red with a white border and leaves by itself (§3.10); and a NOTICE — a
## thing the player switched, a thing the duel announces — is held for the
## same moment in an ink of its own ([constant DuelScreen.NOTICE]), without
## the border. Until this round every notice the screen flashed went
## through the refusal's own door and wore its red: the arrange switch, a
## Stop set or removed, the Don't auto tap marks, the mana mark, `Paused:`,
## an extra turn, `No creature can block.`.
##
## A refusal stays red: the engine's own, an illegal block, a card that is
## phased out, a Done held back.

var screen: DuelScreen
var referee: SgPracticeMatch
var revision := 1
var _saved := {}
const KEYS := [PhaseStops.SETTING_KEY, NoAutoTapMark.SHOW_KEY,
	ArrangeButton.KEPT_MINE, ArrangeButton.KEPT_THEIRS]


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	for key: String in KEYS:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.set_value(NoAutoTapMark.SHOW_KEY, false)
	Settings.clear_value(ArrangeButton.KEPT_MINE)   # kept between duels (issue #37)
	Settings.clear_value(ArrangeButton.KEPT_THEIRS)
	super.before_each()


func after_each() -> void:
	for key: String in KEYS:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	referee = null
	screen = null
	g = null
	await get_tree().process_frame


# ---------------------------------------------------------------- fixture --

## The duel screen against the computer, seat 0's first main phase.
func _open(config: DuelConfig = null) -> void:
	if config == null:
		config = DuelConfig.hotseat_default()
		config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	g = screen.game
	_stand_in(Mtg.Step.MAIN1)


func _stand_in(step: int, pid := 0) -> void:
	g._probing = true
	g.active_player = pid
	g._enter_step(Mtg.STEP_ORDER.find(step))
	g.priority_player = pid
	g.awaiting_attackers = false
	g.awaiting_blockers = false
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._flash_until_ms = 0
	screen._refresh()


func _summon(card_name: String, pid: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _press_ground(pid: int, double: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = double
	click.position = Vector2(400, 500)
	click.global_position = Vector2(400, 500)
	screen._on_territory_input(click, pid)


## The ink the bar's sentence wears now.
func _ink(on: DuelScreen = null) -> Color:
	return (screen if on == null else on)._prompt_label.get_theme_color("font_color")


## The notice's ink, by the screen's own constant (read by name, so the
## script loads on a tree that has none yet).
func _notice_ink() -> Variant:
	return (load("res://game/duel/duel_screen.gd") as Script).get_script_constant_map().get("NOTICE")


## [param text] stands on the bar as a notice: its own ink, no border.
func _assert_notice(text: String, on: DuelScreen = null) -> void:
	var table: DuelScreen = screen if on == null else on
	assert_eq(table._prompt_label.text, text)
	assert_ne(_ink(table), DuelScreen.WARNING, "'%s' is not in the refusal's red" % text)
	assert_eq(_ink(table), _notice_ink(), "'%s' wears the notice's ink" % text)
	assert_eq(table._prompt_label.get_theme_constant("outline_size"), 0,
		"'%s' has no border: the white border is the refusal's" % text)
	assert_gt(table._flash_until_ms, Time.get_ticks_msec(), "'%s' is held for a moment" % text)


func _assert_refusal(contains: String) -> void:
	assert_string_contains(screen._prompt_label.text, contains)
	assert_eq(_ink(), DuelScreen.WARNING, "'%s' is a refusal: red" % contains)
	assert_eq(screen._prompt_label.get_theme_constant("outline_size"), DuelScreen.WARNING_OUTLINE_SIZE,
		"with its white border")


# ------------------------------------------------------------ the ink itself --

func test_the_notice_ink_is_neither_the_bars_own_nor_the_refusals() -> void:
	var ink: Variant = _notice_ink()
	assert_true(ink is Color, "the screen names a notice ink")
	if not (ink is Color):
		return
	assert_ne(ink, DuelScreen.WARNING, "not the refusal's red")
	assert_ne(ink, OriginalDialog.HIGHLIGHT, "not the standing sentence's pale ink")
	# Nothing on it reads as red: red does not lead the other channels.
	var c: Color = ink
	assert_lt(c.r - maxf(c.g, c.b), 0.2, "no red cast")


# ------------------------------------------------- the owner's case: Arrange --

func test_a_double_click_that_arranges_is_a_notice() -> void:
	await _open()
	_press_ground(0, false)
	_press_ground(0, true)
	assert_eq(screen._arranged, [true, false], "control: the territory clicked is arranged")
	_assert_notice("Arrange your cards: on")
	_press_ground(0, false)
	_press_ground(0, true)
	_assert_notice("Arrange your cards: off")
	_press_ground(1, false)
	_press_ground(1, true)
	_assert_notice("Arrange opponent's cards: on")


func test_the_arrange_switch_under_the_large_card_is_a_notice() -> void:
	await _open()
	screen._on_arrange_toggled(true)
	_assert_notice("Arrange your cards: on")
	screen._on_arrange_toggled(false)
	_assert_notice("Arrange your cards: off")


# ------------------------------------------------------- the other notices --

func test_a_stop_set_and_removed_are_notices() -> void:
	await _open()
	screen._phase_menu_target = [PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, 2]
	screen._on_phase_menu_chosen(DuelScreen.PhaseMenu.MARK)
	assert_true(screen.stops.is_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, 2), "control: marked")
	assert_string_contains(screen._prompt_label.text, ": Stop set")
	_assert_notice(screen._prompt_label.text)
	screen._on_phase_menu_chosen(DuelScreen.PhaseMenu.MARK)
	assert_string_contains(screen._prompt_label.text, ": Stop removed")
	_assert_notice(screen._prompt_label.text)


func test_the_dont_auto_tap_marks_are_notices() -> void:
	await _open()
	var forest := _summon("Forest", 0)
	screen._refresh()
	screen._card_menu_inst = forest
	screen._on_card_menu_chosen(DuelScreen.CARD_MENU_NO_AUTO_TAP)
	_assert_notice("Don't auto tap this card: Forest")
	screen._card_menu_inst = forest
	screen._on_card_menu_chosen(DuelScreen.CARD_MENU_NO_AUTO_TAP)
	_assert_notice("Forest: auto tap on")
	# The strip's switch: with nothing marked it says how to mark a card.
	screen._on_no_auto_tap_toggled(true)
	_assert_notice(DuelScreen.NO_AUTO_TAP_NONE)
	screen._no_auto_tap[forest.id] = true
	screen._on_no_auto_tap_toggled(true)
	_assert_notice("Don't auto tap marks: on")
	screen._on_no_auto_tap_toggled(false)
	_assert_notice("Don't auto tap marks: off")


func test_the_mana_mark_is_a_notice() -> void:
	await _open()
	var vault := _summon("Mana Vault", 0)
	screen._refresh()
	screen._card_menu_inst = vault
	screen._on_card_menu_chosen(DuelScreen.CARD_MENU_CHOOSE_MANA)
	_assert_notice("Choose the mana for its payments: Mana Vault")
	screen._card_menu_inst = vault
	screen._on_card_menu_chosen(DuelScreen.CARD_MENU_CHOOSE_MANA)
	_assert_notice("Mana Vault: pays its costs automatically")


func test_a_run_that_comes_to_rest_says_paused_as_a_notice() -> void:
	# The screen's own default table, as tests/ui/test_phase_stops.gd runs it.
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	g = screen.game
	screen.stops.set_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, 2, true)
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.UPKEEP))
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()
	screen._on_phase_bar_slot(PhaseStops.Half.YOURS, 3)
	_assert_notice("Paused: Draw phase")


func test_an_extra_turn_is_announced_as_a_notice() -> void:
	await _open()
	screen._drawn_turn = g.turn_number
	screen._drawn_active = g.active_player
	g.turn_number += 1          # the same player, the next turn: an extra one
	screen._watch_for_extra_turn()
	_assert_notice("%s takes an extra turn!" % g.players[g.active_player].player_name)


func test_no_creature_can_block_is_a_notice() -> void:
	await _open()
	assert_eq(DuelScreen.NO_BLOCKERS_NOTE, "No creature can block.")
	var flyer := _summon("Serra Angel", 1)
	_summon("Grizzly Bears", 0)
	g._probing = true
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false
	assert_eq(g.declare_attackers(1, [flyer.id]), "")
	for _i in 10:
		if g.awaiting_blockers:
			break
		g.pass_priority(g.priority_player)
	assert_true(g.awaiting_blockers, "control: the blocks are asked for")
	assert_true(screen._declare_no_blockers(), "control: the screen declares none by itself")
	_assert_notice(DuelScreen.NO_BLOCKERS_NOTE)


# ------------------------------------------------ held, then handed back --

func test_a_notice_is_held_over_a_redraw_and_then_gives_the_bar_back() -> void:
	await _open()
	screen._on_arrange_toggled(true)
	screen._refresh()
	_assert_notice("Arrange your cards: on")
	screen._on_flash_expired()
	assert_eq(screen._prompt_label.text, screen._status_message(), "the standing sentence is back")
	assert_eq(_ink(), OriginalDialog.HIGHLIGHT, "in the bar's own pale ink")
	assert_eq(screen._prompt_label.get_theme_constant("outline_size"), 0)


func test_a_refusal_after_a_notice_is_red_and_a_notice_after_it_is_not() -> void:
	await _open()
	var bears := _summon("Grizzly Bears", 0)
	bears.phased_out = true
	screen._refresh()
	screen._on_arrange_toggled(true)
	_assert_notice("Arrange your cards: on")
	screen._on_card_clicked(bears)   # on the table to be read, not used
	_assert_refusal("Grizzly Bears is phased out.")
	screen._on_arrange_toggled(false)
	_assert_notice("Arrange your cards: off")
	# The older notes keep one voice with them.
	screen._library_menu.set_meta("pid", 0)
	screen._on_library_menu_chosen(0)
	assert_string_contains(screen._prompt_label.text, "Your library: ")
	_assert_notice(screen._prompt_label.text)
	# And a plain sentence set by the duel takes the notice's ink off.
	screen._set_prompt("Select target creature.")
	assert_eq(_ink(), OriginalDialog.HIGHLIGHT)


# ------------------------------------------------------ refusals stay red --

func test_refusals_keep_the_red() -> void:
	await _open()
	var bears := _summon("Grizzly Bears", 0)
	screen._refresh()
	screen._report("not enough mana for Craw Wurm ({4}{G}{G})")
	_assert_refusal("Not enough mana")
	screen._report("Illegal block. Hurloon Minotaur must be blocked by at least 2 creatures.")
	_assert_refusal("Illegal block.")
	bears.phased_out = true
	screen._on_card_clicked(bears)
	_assert_refusal("Grizzly Bears is phased out.")
	bears.phased_out = false
	screen._report(DuelScreen.loop_limit_message("Wizard", false))
	assert_eq(_ink(), DuelScreen.WARNING, "the loop limit's message keeps its red and white")


# ---------------------------------------------------------- a hotseat table --

func test_a_hotseat_table_names_the_seat_in_the_notice() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = true
	config.rng_seed = 92000
	await _open(config)
	screen._on_arrange_toggled(true)
	_assert_notice("%s — Arrange your cards: on" % DuelConfig.seat_label(0))
	screen._report("Illegal target.")
	_assert_refusal("Illegal target.")


# --------------------------------------------------------------- a LAN seat --

func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Notice table", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _act(action: Dictionary, view: SgDuelView, seat: int) -> void:
	var error := referee.act(seat, action)
	if not error.is_empty():
		view.show_notice(error)
	else:
		revision += 1
	view.present.call_deferred(_room(seat), true, false)


func _net_screen(seat: int) -> SgDuelView:
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.action_requested.connect(_act.bind(view, seat))
	view.present(_room(seat), true, false)
	return view


func test_a_lan_seat_reads_its_notices_the_same(seat = use_parameters([0, 1])) -> void:
	var vault := put_battlefield(seat, "Mana Vault")
	var view := _net_screen(seat)
	for i in 4:
		await get_tree().process_frame
	view._on_arrange_toggled(true)
	_assert_notice("Arrange your cards: on", view)
	# The seat's own mark, said before the referee answers.
	var local := view.game.find_instance(view.projection.local_id(referee._handle(seat, vault)))
	assert_not_null(local, "control: the Vault on the networked table")
	if local == null:
		return
	view._card_menu_inst = local
	view._on_card_menu_chosen(DuelScreen.CARD_MENU_CHOOSE_MANA)
	_assert_notice("Choose the mana for its payments: Mana Vault", view)
	for i in 8:
		await get_tree().process_frame
	view._card_menu_inst = local
	view._on_card_menu_chosen(DuelScreen.CARD_MENU_CHOOSE_MANA)
	_assert_notice("Mana Vault: pays its costs automatically", view)
	for i in 8:
		await get_tree().process_frame
	# What the referee refuses is still a refusal.
	view.show_notice("Not enough available mana for this action.")
	assert_eq(_ink(view), DuelScreen.WARNING, "the referee's refusal is red")
