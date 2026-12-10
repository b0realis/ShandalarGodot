extends GameTest
## THE SOAK'S PLAYER TAKES THE FIVE DOORS IT NEVER REACHED (campaign
## 2026-12-09, fhouse H2; duel-100, the ROADMAP bullet "The soak's
## `HumanClicker` (`tools/duel_soak.gd`) never reaches five of the human
## seat's paths").
##
## The duel soak's human seat answered every held question by calling
## `_on_choice_option` itself, sent a chain ability to `_try_take_target`,
## set each blocker against one attacker, only ever closed the graveyard,
## and never right-clicked a territory, asked to concede or folded the hand.
## Each door is now taken through the screen's own input path — a real key
## event through the viewport for the number keys and the hand, the line's
## or the dialog's own button, the chain entry's own widget, the plate's and
## the territory's `gui_input` handlers, the menus' `id_pressed` — and each
## is drawn from the clicker's seeded RNG, so a soak failure still replays.
##
## Every test below drives a live [DuelScreen] with the clicker. The
## question overlay is not built on a headless display
## ([method DuelScreen._open_choice_overlay]), so the tests build it as the
## other overlay tests do.

const SOAK := preload("res://tools/duel_soak.gd")

var screen: DuelScreen
## The settings file as it was: the menu's display switches and Arrange
## write it, as they do for a player (the soak puts it back the same way).
var _settings_before: Variant = null


func before_each() -> void:
	_settings_before = SOAK.snapshot_settings()


## A table at seat 0's own first main phase with priority, against the
## computer, which does not move on its own in a test (pace 1000).
func _open() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	g = screen.game
	g._probing = true
	for p in g.players:
		p.hand.clear()
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	g._probing = false
	screen._toss_active = false


func after_each() -> void:
	g = null
	await get_tree().process_frame
	SOAK.restore_settings(_settings_before)


func _clicker(seed_value: int):
	return SOAK.HumanClicker.new(screen, seed_value)


## Nether Void's toll on our own Grizzly Bears, held for seat 0 as a yes/no
## question, with its overlay up. Line 0 pays, line 1 declines.
func _held_toll() -> Array:
	put_battlefield(1, "Nether Void")
	for land in ["Mountain", "Mountain", "Mountain"]:
		put_battlefield(0, land)   # the toll is asked only when it can be paid
	var bears := give_hand(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_eq(g.cast_spell(0, bears, []), "")
	g.pass_priority(0)
	g.pass_priority(1)
	var choice: PlayerChoice = g.awaiting_choice
	assert_not_null(choice, "control: the toll is held for the player")
	if choice != null:
		assert_eq(choice.kind, PlayerChoice.Kind.YES_NO)
		screen._build_choice_overlay(choice)
		assert_not_null(screen._choice_overlay, "control: the overlay is up")
	return [choice, bears]


# ------------------------------------------- 1. the number keys and the lines --

func test_a_number_key_answers_the_held_question() -> void:
	await _open()
	var held := _held_toll()
	var choice: PlayerChoice = held[0]
	if choice == null:
		return
	var clicker = _clicker(1)
	assert_true(clicker._press_number_key(choice, 1), "line 2 has a number key")
	assert_null(g.awaiting_choice, "the 2 key answered the question")
	assert_eq((held[1] as CardInstance).zone, Mtg.Zone.GRAVEYARD, "declined: the toll countered the Bears")
	assert_eq(int(clicker.doors.get("number key", 0)), 1)


func test_no_number_key_past_the_ninth_line() -> void:
	await _open()
	var many := PlayerChoice.new(PlayerChoice.Kind.OPTION, 0, "Choose one")
	for i in 12:
		many.options.append("Line %s" % char(65 + i))
	var clicker = _clicker(1)
	assert_false(clicker._press_number_key(many, 9), "no key answers the tenth line")
	assert_true(DuelScreen.choice_line_for_digit(many, 9) == 8, "control: 9 is the ninth")


func test_the_overlays_own_line_button_answers() -> void:
	await _open()
	var held := _held_toll()
	if held[0] == null:
		return
	var clicker = _clicker(1)
	assert_true(clicker._press_overlay_line(1), "the overlay has a line 2 button")
	assert_null(g.awaiting_choice, "its own button answered")
	assert_eq((held[1] as CardInstance).zone, Mtg.Zone.GRAVEYARD)
	assert_eq(int(clicker.doors.get("line button", 0)), 1)


func test_a_cost_question_is_withdrawn_by_the_overlays_cancel() -> void:
	await _open()
	var altar := put_battlefield(0, "Ashnod's Altar")
	var bear := put_battlefield(0, "Grizzly Bears")
	assert_eq(g.tap_for_mana(0, altar), "")
	var choice: PlayerChoice = g.awaiting_choice
	assert_not_null(choice, "control: held on the sacrifice")
	if choice == null:
		return
	screen._build_choice_overlay(choice)
	var clicker = _clicker(1)
	assert_true(clicker._press_withdraw(), "the overlay carries a Cancel")
	assert_null(g.awaiting_choice, "withdrawn")
	assert_eq(bear.zone, Mtg.Zone.BATTLEFIELD, "nothing was sacrificed")
	assert_eq(int(clicker.doors.get("withdraw", 0)), 1)


## Over seeds, the tick answers held questions by all three doors.
func test_the_tick_takes_every_door_of_a_question() -> void:
	var seen := {}
	for seed_value in range(1, 9):
		await _open()
		var held := _held_toll()
		if held[0] == null:
			return
		var clicker = _clicker(seed_value)
		for _i in 5:
			if g.awaiting_choice == null:
				break
			clicker.tick()
		assert_null(g.awaiting_choice, "seed %d answered within five ticks" % seed_value)
		for door in clicker.doors:
			seen[door] = true
	assert_true(seen.has("number key"), "a number key answered (%s)" % [seen.keys()])
	assert_true(seen.has("line button"), "a line button answered (%s)" % [seen.keys()])
	assert_true(seen.has("handler"), "the handler still answers too (%s)" % [seen.keys()])


# --------------------------------------------------- 2. a chain ability click --

func test_an_ability_target_is_clicked_on_the_chain() -> void:
	await _open()
	var rod := put_battlefield(1, "Rod of Ruin")
	add_mana(1, Mtg.ManaColor.R, 3)
	g.pass_priority(0)
	assert_eq(g.activate_ability(1, rod, 0, [TargetRef.player(0)]), "", "control: the Rod is on the chain")
	g.pass_priority(1)
	assert_eq(g.priority_player, 0, "control: seat 0 answers it")
	var rust := give_hand(0, "Rust")
	add_mana(0, Mtg.ManaColor.G, 1)
	screen._refresh()
	await get_tree().process_frame
	screen._on_card_clicked(rust)
	assert_eq(screen.mode, DuelScreen.Mode.TARGETING, "control: Rust aims")
	var clicker = _clicker(3)
	for _i in 4:
		if screen.mode != DuelScreen.Mode.TARGETING:
			break
		clicker.tick()
	assert_eq(int(clicker.doors.get("chain entry", 0)), 1, "the Rod's chain entry was clicked")
	assert_eq(rust.zone, Mtg.Zone.STACK, "Rust is cast at it")


# ------------------------------------------------ 3. a many-to-one block --

func _blocking_table() -> Array:
	await _open()
	g.active_player = 1
	g._step_index = Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_BLOCKERS)
	g.awaiting_blockers = true
	screen.mode = DuelScreen.Mode.BLOCKERS
	var ogre := put_battlefield(1, "Gray Ogre")
	var minotaur := put_battlefield(1, "Hurloon Minotaur")
	for inst in [ogre, minotaur]:
		g.combat.attackers[inst.id] = true
		inst.tapped = true
	var giant := put_battlefield(0, "Two-Headed Giant of Foriys")
	return [giant, ogre, minotaur]


func test_one_blocker_is_set_against_two_attackers() -> void:
	var both := 0
	for seed_value in range(1, 9):
		var table := await _blocking_table()
		var giant: CardInstance = table[0]
		var clicker = _clicker(seed_value)
		clicker.tick()
		var blocked: Array = g.combat.attackers_blocked_by(giant.id)
		assert_true(blocked.size() <= 2, "seed %d: the Giant blocks at most two" % seed_value)
		if blocked.size() == 2:
			both += 1
			assert_eq(int(clicker.doors.get("block on several", 0)), 1)
	assert_gt(both, 0, "some seed sets the Giant against both attackers")


func test_an_ordinary_blocker_draws_nothing_more() -> void:
	# No extra draw for a blocker the screen has put down: the seeds of a
	# soak with no multi-blocker play as they did.
	var table := await _blocking_table()
	var bears := put_battlefield(0, "Grizzly Bears")
	var clicker = _clicker(5)
	clicker._block_more(bears, [table[1].id, table[2].id])
	var fresh := RandomNumberGenerator.new()
	fresh.seed = 5
	assert_eq(clicker.rng.randf(), fresh.randf(), "the RNG was not drawn")


# ---------------------------------------------------------- 4. the graveyard --

func test_a_pile_opens_by_its_plate_and_closes_by_its_own_doors() -> void:
	await _open()
	var dead := put_battlefield(0, "Grizzly Bears")
	g.destroy(dead, false)
	var closers := {}
	for seed_value in range(1, 13):
		var clicker = _clicker(seed_value)
		assert_true(clicker._open_pile(), "seed %d: a pile with a card opens" % seed_value)
		assert_true(screen.graveyard_is_open(), "seed %d: the view is up" % seed_value)
		clicker._close_pile()
		await get_tree().process_frame   # the view's Done closes on idle
		assert_false(screen.graveyard_is_open(), "seed %d: and closed again" % seed_value)
		for door in clicker.doors:
			closers[door] = true
	assert_true(closers.has("pile opened") and closers.has("pile menu"),
		"by a left click and by the plate's menu (%s)" % [closers.keys()])
	assert_true(closers.has("pile done") and closers.has("pile clicked shut"),
		"shut by its Done and by its plate (%s)" % [closers.keys()])


func test_an_empty_table_has_no_pile_to_open() -> void:
	await _open()
	assert_false(_clicker(1)._open_pile())
	assert_false(screen.graveyard_is_open())


# ------------------------- 5. the territory menu, Concede and the hand --

func test_the_territory_menu_opens_and_its_concede_is_cancelled() -> void:
	await _open()
	var clicker = _clicker(2)
	clicker.menu_away_odds = 0.0
	clicker.menu_concede_odds = 1.0
	assert_true(clicker._open_territory_menu())
	assert_true(screen._territory_menu.visible, "the right-click opened the menu")
	clicker.tick()
	assert_false(screen._territory_menu.visible, "the entry closed the menu")
	assert_true(screen._question_holds_duel(), "Concede asked its question")
	clicker.concede_yes_odds = 0.0
	clicker.tick()
	assert_false(screen._question_holds_duel(), "answered by its own Cancel")
	assert_false(g.game_over, "and the duel goes on")
	assert_eq(int(clicker.doors.get("concede cancelled", 0)), 1)


func test_yes_im_sure_concedes_the_duel() -> void:
	await _open()
	screen._ask_to_concede()
	var clicker = _clicker(2)
	clicker.concede_yes_odds = 1.0
	clicker.tick()
	assert_true(g.game_over, "the duel is over")
	assert_eq(g.winner, 1, "the computer wins it")
	assert_eq(int(clicker.doors.get("conceded", 0)), 1)


func test_the_menu_never_takes_a_window_the_clicker_cannot_drive() -> void:
	await _open()
	for seed_value in range(1, 41):
		var clicker = _clicker(seed_value)
		clicker.menu_away_odds = 0.0
		clicker.menu_concede_odds = 0.0
		clicker.concede_yes_odds = 0.0
		clicker._open_territory_menu()
		clicker.tick()
		assert_null(screen._options_dialog, "seed %d: no Duel Options" % seed_value)
		assert_false(screen.mini_help_open(), "seed %d: no Help" % seed_value)
		if screen._question_holds_duel():
			screen._cancel_concede()


func test_the_hand_folds_by_its_key_and_its_title_bar() -> void:
	await _open()
	var clicker = _clicker(1)
	var hand: StackHand = clicker._stack_hand()
	assert_not_null(hand, "control: the hand window (not the fan)")
	if hand == null:
		return
	var seen := {}
	for _i in 12:
		var was := hand.is_collapsed()
		assert_true(clicker._fold_hand())
		assert_ne(hand.is_collapsed(), was, "each fold flips the window")
	for door in clicker.doors:
		seen[door] = true
	assert_true(seen.has("hand key") and seen.has("hand title"), "by the key and by the bar (%s)" % [seen.keys()])


## The table's gestures come from the tick itself, seeded, on a quiet board.
func test_the_tick_makes_the_tables_gestures() -> void:
	await _open()
	var dead := put_battlefield(1, "Grizzly Bears")
	g.destroy(dead, false)
	var clicker = _clicker(7)
	clicker.graveyard_odds = 0.1
	clicker.territory_odds = 0.1
	clicker.hand_odds = 0.1
	clicker.concede_yes_odds = 0.0
	for _i in 300:
		if g.game_over:
			break
		clicker.tick()
		await get_tree().process_frame
	assert_false(g.game_over, "nobody conceded")
	for door in ["pile opened", "territory menu", "hand key"]:
		assert_gt(int(clicker.doors.get(door, 0)), 0, "the tick reached '%s' (%s)" % [door, clicker.doors])
