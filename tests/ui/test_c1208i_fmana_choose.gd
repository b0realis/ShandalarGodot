extends GutTest
## GITHUB ISSUE #24 — "Cannot manually pay for spells" (2026-12-08): *"If I
## have two swamps, two islands in play, and a Dark Ritual and two Hypnotic
## Specters in hand, it's not possible for me to cast them both. If I cast
## the Dark Ritual first, the game uses all 3 BBB to cast the specter. In
## the original game ... you can double-click any spell or ability to
## auto-tap ... or single-click to allow for manual mana selection."*
##
## The owner's pick: an Options switch, `Choose mana by hand`, OFF by
## default — off, nothing changes (floating mana pays first, as it always
## has). On, a single click on a spell or an ability waits for the player to
## choose the mana: a land tapped gives its mana to the cast, a colour
## clicked in the mana pool gives one of its mana (a double-click there,
## all of it the cast can use); a double-click on the card pays
## automatically as before. Shift+click does what the switch's click does,
## once, whatever the switch says.

const KEY := Settings.CHOOSE_MANA

var screen: DuelScreen


func before_each() -> void:
	Settings.clear_value(KEY)
	_shift(false)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame


func after_each() -> void:
	_shift(false)
	Settings.clear_value(KEY)


func _on() -> bool:
	return bool(Settings.get_value(KEY, false))


func _shift(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.physical_keycode = KEY_SHIFT
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _hand(card_name: String, pid := 0) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[pid].hand.append(inst)
	return inst


func _put(card_name: String, pid := 0) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _main_phase() -> void:
	var g: MtgGame = screen.game
	g.active_player = 0
	g.priority_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.players[0].hand.clear()
	g.players[0].battlefield.clear()
	g.players[0].mana_pool.clear()
	screen.mode = DuelScreen.Mode.NORMAL


func _resolve() -> void:
	var g: MtgGame = screen.game
	assert_eq(g.pass_priority(0), "")
	assert_eq(g.pass_priority(1), "", "both pass: the top of the chain resolves")
	screen._refresh()


func _pool() -> ManaPool:
	return screen.game.players[0].mana_pool


## The pool's number beside [param color], as the player reads it.
func _shown(color: int) -> String:
	return (screen._mana_labels[0][color] as Label).text


## A left click on [param color]'s row of the player's mana pool, the way
## the mouse delivers it.
func _click_pool(color: int, double := false) -> void:
	var count: Label = screen._mana_labels[0][color]
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.double_click = double
	press.position = Vector2(20, count.position.y + 8)
	(count.get_parent() as Control).gui_input.emit(press)
	await get_tree().process_frame


## The issue's board: two Swamps, two Islands, Dark Ritual and two
## Hypnotic Specters.
func _issue_board() -> Dictionary:
	_main_phase()
	var board := {
		"swamps": [_put("Swamp"), _put("Swamp")],
		"islands": [_put("Island"), _put("Island")],
		"ritual": _hand("Dark Ritual"),
		"specters": [_hand("Hypnotic Specter"), _hand("Hypnotic Specter")],
	}
	screen._refresh()
	return board


## Dark Ritual off the first Swamp, resolved: {B}{B}{B} floating.
func _ritual(board: Dictionary) -> void:
	screen._on_card_clicked(board["ritual"])
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the Ritual waits for its Swamp")
	screen._on_card_clicked(board["swamps"][0])
	assert_eq((board["ritual"] as CardInstance).zone, Mtg.Zone.STACK, "the Ritual is cast")
	_resolve()
	assert_eq(_pool().total_of(Mtg.ManaColor.B), 3, "{B}{B}{B} floating")


# ------------------------------------------------- the switch off: today --

func test_the_switch_is_off_by_default() -> void:
	assert_eq(KEY, "choose_mana_by_hand")
	assert_false(_on())
	assert_false(Settings.choose_mana_by_hand())


func test_switch_off_the_first_specter_spends_all_three_black() -> void:
	var board := _issue_board()
	_ritual(board)
	var first: CardInstance = board["specters"][0]
	screen._on_card_clicked(first)
	assert_eq(first.zone, Mtg.Zone.STACK, "cast at once from the pool")
	assert_eq(_pool().total(), 0, "floating mana pays first: all three black went")
	_resolve()
	var second: CardInstance = board["specters"][1]
	screen._on_card_clicked(second)
	assert_eq(second.zone, Mtg.Zone.HAND, "one Swamp cannot pay {B}{B}: refused")
	assert_ne(screen.mode, DuelScreen.Mode.PAYING)


func test_switch_off_the_pool_does_not_answer_a_click() -> void:
	var board := _issue_board()
	_pool().add(Mtg.ManaColor.U, 1)
	screen._on_card_clicked(board["specters"][0])
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {B}{B}",
		"the blue paid the generic at once, as it always has")
	await _click_pool(Mtg.ManaColor.U)
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {B}{B}")


# ------------------------------------------------- the switch on: issue #24 --

func test_switch_on_the_issue_board_casts_both_specters() -> void:
	Settings.set_value(KEY, true)
	var board := _issue_board()
	_ritual(board)
	var first: CardInstance = board["specters"][0]
	screen._on_card_clicked(first)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "waits although the pool could pay")
	assert_eq(first.zone, Mtg.Zone.HAND)
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {1}{B}{B}")
	assert_eq(_shown(Mtg.ManaColor.B), "3")
	await _click_pool(Mtg.ManaColor.B)
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {1}{B}")
	assert_eq(_shown(Mtg.ManaColor.B), "2", "one black given to the Specter")
	await _click_pool(Mtg.ManaColor.B)
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {1}")
	screen._on_card_clicked(board["islands"][0])
	assert_eq(first.zone, Mtg.Zone.STACK, "B, B and an Island: cast")
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)
	assert_eq(_pool().total_of(Mtg.ManaColor.B), 1, "the third black still floats")
	assert_eq(_shown(Mtg.ManaColor.B), "1")
	_resolve()
	var second: CardInstance = board["specters"][1]
	screen._on_card_clicked(second)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	await _click_pool(Mtg.ManaColor.B)
	screen._on_card_clicked(board["swamps"][1])
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {1}")
	screen._on_card_clicked(board["islands"][1])
	assert_eq(second.zone, Mtg.Zone.STACK, "the last black, a Swamp and an Island")
	_resolve()
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD, "both Specters on the battlefield")
	assert_eq(_pool().total(), 0)


func test_shift_click_chooses_the_mana_with_the_switch_off() -> void:
	var board := _issue_board()
	_ritual(board)
	var first: CardInstance = board["specters"][0]
	_shift(true)
	screen._on_card_clicked(first)
	_shift(false)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "Shift+click waits for the mana")
	await _click_pool(Mtg.ManaColor.B)
	await _click_pool(Mtg.ManaColor.B)
	screen._on_card_clicked(board["islands"][0])
	assert_eq(first.zone, Mtg.Zone.STACK)
	_resolve()
	var second: CardInstance = board["specters"][1]
	_shift(true)
	screen._on_card_clicked(second)
	_shift(false)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	await _click_pool(Mtg.ManaColor.B)
	screen._on_card_clicked(board["swamps"][1])
	screen._on_card_clicked(board["islands"][1])
	_resolve()
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD, "both Specters, the switch off")


func test_a_plain_click_after_a_shift_click_is_plain_again() -> void:
	var board := _issue_board()
	_ritual(board)
	_shift(true)
	screen._on_card_clicked(board["specters"][0])
	_shift(false)
	screen._on_cancel()
	assert_eq(_pool().total_of(Mtg.ManaColor.B), 3, "nothing spent, nothing lost")
	screen._on_card_clicked(board["specters"][0])
	assert_eq((board["specters"][0] as CardInstance).zone, Mtg.Zone.STACK,
		"no Shift, the switch off: the pool pays at once, as today")


# ------------------------------------------------------------- the rest --

func test_switch_on_a_double_click_pays_automatically() -> void:
	Settings.set_value(KEY, true)
	var board := _issue_board()
	_ritual(board)
	var first: CardInstance = board["specters"][0]
	screen._on_card_clicked(first)    # the first click of the pair
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._auto_cast(first)          # the second
	assert_eq(first.zone, Mtg.Zone.STACK, "paid automatically")
	assert_eq(_pool().total(), 0, "floating mana first, as the double-click always paid")
	for land in board["islands"] + [board["swamps"][1]]:
		assert_false((land as CardInstance).tapped, "no land was needed")


func test_switch_on_escape_leaves_the_mana_floating() -> void:
	Settings.set_value(KEY, true)
	var board := _issue_board()
	_ritual(board)
	screen._on_card_clicked(board["specters"][0])
	await _click_pool(Mtg.ManaColor.B)
	screen._on_card_clicked(board["islands"][0])
	screen._on_cancel()
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)
	assert_eq(screen._pending_card, null)
	assert_eq(_pool().total_of(Mtg.ManaColor.B), 3, "the black picked stays in the pool")
	assert_eq(_pool().total_of(Mtg.ManaColor.U), 1, "and so does the Island's blue")
	assert_eq(_pool().amount_of(Mtg.ManaColor.B), 3, "all of it spendable again")
	assert_eq(_shown(Mtg.ManaColor.B), "3")
	assert_eq(_shown(Mtg.ManaColor.U), "1")


func test_switch_on_a_short_pool_waits_as_it_always_did() -> void:
	Settings.set_value(KEY, true)
	_main_phase()
	var forests := [_put("Forest"), _put("Forest")]
	var bears := _hand("Grizzly Bears")
	screen._refresh()
	screen._on_card_clicked(bears)
	assert_eq(screen._prompt_label.text, "CASTING: Grizzly Bears, Tap {1}{G}")
	screen._on_card_clicked(forests[0])
	assert_eq(screen._prompt_label.text, "CASTING: Grizzly Bears, Tap {1}")
	screen._on_card_clicked(forests[1])
	assert_eq(bears.zone, Mtg.Zone.STACK)


func test_switch_on_a_spell_out_of_reach_is_still_refused() -> void:
	Settings.set_value(KEY, true)
	_main_phase()
	_put("Forest")
	var bears := _hand("Grizzly Bears")
	screen._refresh()
	screen._on_card_clicked(bears)
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL, "one Forest cannot pay {1}{G}: refused")
	assert_eq(bears.zone, Mtg.Zone.HAND)
	_pool().add(Mtg.ManaColor.U, 1)
	screen._refresh()
	screen._on_card_clicked(bears)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING,
		"the floating blue counts toward what is in reach")
	assert_eq(_shown(Mtg.ManaColor.U), "1", "and waits in the pool to be chosen")


func test_switch_on_a_colour_the_bill_cannot_use_stays_in_the_pool() -> void:
	Settings.set_value(KEY, true)
	var board := _issue_board()
	_pool().add(Mtg.ManaColor.U, 1)
	var ritual: CardInstance = board["ritual"]
	screen._on_card_clicked(ritual)
	assert_eq(screen._prompt_label.text, "CASTING: Dark Ritual, Tap {B}")
	await _click_pool(Mtg.ManaColor.U)
	assert_eq(_shown(Mtg.ManaColor.U), "1", "blue pays no black pip: it stays")
	assert_eq(screen._prompt_label.text, "CASTING: Dark Ritual, Tap {B}")
	screen._on_card_clicked(board["islands"][0])
	assert_eq(_shown(Mtg.ManaColor.U), "2", "the Island's blue floats beside it")
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._on_card_clicked(board["swamps"][0])
	assert_eq(ritual.zone, Mtg.Zone.STACK)
	assert_eq(_pool().amount_of(Mtg.ManaColor.U), 2, "both blue float, spendable")


func test_switch_on_a_double_click_on_a_colour_gives_all_it_can() -> void:
	Settings.set_value(KEY, true)
	var board := _issue_board()
	_ritual(board)
	var first: CardInstance = board["specters"][0]
	screen._on_card_clicked(first)
	await _click_pool(Mtg.ManaColor.B, true)
	assert_eq(first.zone, Mtg.Zone.STACK, "{1}{B}{B} from three black")
	assert_eq(_pool().total(), 0)


func test_switch_on_an_ability_waits_for_its_mana() -> void:
	Settings.set_value(KEY, true)
	_main_phase()
	var dragon := _put("Shivan Dragon")
	_put("Mountain")
	_pool().add(Mtg.ManaColor.R, 2)
	screen._refresh()
	screen._on_card_clicked(dragon)
	screen._on_ability_chosen(0)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the pump waits for its mana")
	assert_eq(screen._prompt_label.text, "ACTIVATING: Shivan Dragon, Tap {R}")
	assert_eq(_shown(Mtg.ManaColor.R), "2")
	await _click_pool(Mtg.ManaColor.R)
	assert_eq(screen.game.stack.size(), 1, "the firebreathing is on the chain")
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1)
	assert_eq(_shown(Mtg.ManaColor.R), "1")


func test_switch_off_an_ability_takes_the_floating_mana() -> void:
	_main_phase()
	var dragon := _put("Shivan Dragon")
	_pool().add(Mtg.ManaColor.R, 2)
	screen._refresh()
	screen._on_card_clicked(dragon)
	screen._on_ability_chosen(0)
	assert_eq(screen.game.stack.size(), 1, "paid from the pool at once")
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1)


func test_switch_on_an_x_spell_is_paid_by_hand() -> void:
	Settings.set_value(KEY, true)
	_main_phase()
	var mountain := _put("Mountain")
	var victim := _put("Grizzly Bears", 1)
	screen.game.recalculate()
	_pool().add(Mtg.ManaColor.R, 3)
	var disintegrate := _hand("Disintegrate")
	screen._refresh()
	screen._on_card_clicked(disintegrate)
	assert_not_null(screen._x_dialog)
	assert_eq(int(screen._x_spin.max_value), 3, "three red and a Mountain, less the {R}")
	screen._x_spin.value = 2
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(screen._prompt_label.text, "CASTING: Disintegrate, Tap {2}{R}")
	await _click_pool(Mtg.ManaColor.R)
	await _click_pool(Mtg.ManaColor.R)
	screen._on_card_clicked(mountain)
	assert_eq(screen.game.stack.size(), 1, "X = 2 from two red and the Mountain")
	assert_eq(screen.game.stack[0].x_value, 2)
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1, "the third red still floats")


func test_switch_on_an_additional_cost_question_keeps_the_picks() -> void:
	Settings.set_value(KEY, true)
	_main_phase()
	var g: MtgGame = screen.game
	var swamp := _put("Swamp")
	var bears := _put("Grizzly Bears")
	_put("Grizzly Bears")
	_pool().add(Mtg.ManaColor.B, 1)
	var sacrifice := _hand("Sacrifice")
	screen._refresh()
	screen._on_card_clicked(sacrifice)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._on_card_clicked(swamp)
	assert_not_null(g.awaiting_choice, "which creature: the cast waits on the answer")
	assert_eq(_pool().total_of(Mtg.ManaColor.B), 2, "nothing spent yet")
	assert_eq(g.answer_choice(bears.id), "")
	screen._refresh()
	assert_eq(sacrifice.zone, Mtg.Zone.STACK)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(_pool().amount_of(Mtg.ManaColor.B), 1,
		"the Swamp paid; the black that floated before is back in the pool")


func test_switch_on_the_pool_menu_spends_one_mana() -> void:
	Settings.set_value(KEY, true)
	var board := _issue_board()
	_ritual(board)
	screen._on_card_clicked(board["specters"][0])
	screen._open_mana_menu(Vector2.ZERO)
	var black := screen._mana_menu.get_item_index(0)
	var blue := screen._mana_menu.get_item_index(1)
	assert_false(screen._mana_menu.is_item_disabled(black), "Spend 1 mana: black is live")
	assert_true(screen._mana_menu.is_item_disabled(blue), "no blue floats")
	screen._mana_menu.hide()
	screen._on_mana_menu_chosen(0)
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {1}{B}")


func test_the_options_switch() -> void:
	var options: Node = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await get_tree().process_frame
	var switch := options.find_child("ChooseManaByHand", true, false) as CheckButton
	assert_not_null(switch, "a switch on the Options screen")
	assert_false(switch.button_pressed, "off unless chosen")
	assert_string_contains(switch.tooltip_text, "Shift+click")
	switch.button_pressed = true
	assert_true(_on(), "saved")
	Settings.reload_file()
	assert_true(_on(), "and read back from the file")
	switch.button_pressed = false
	assert_false(_on())


func test_shift_click_on_a_permanent_carries_to_its_menu() -> void:
	# Shift held on the click that opens the ability menu, let go before the
	# ability is chosen from it.
	_main_phase()
	var dragon := _put("Shivan Dragon")
	_pool().add(Mtg.ManaColor.R, 1)
	screen._refresh()
	_shift(true)
	screen._on_card_clicked(dragon)
	_shift(false)
	screen._on_ability_chosen(0)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the pump waits for its mana")
	assert_eq(screen.game.stack.size(), 0)
	screen._on_cancel()
	screen._on_card_clicked(dragon)
	screen._on_ability_chosen(0)
	assert_eq(screen.game.stack.size(), 1, "a plain click: the pool pays, as today")


func test_switch_on_artifact_mana_is_given_to_an_artifact() -> void:
	# Mishra's Workshop's kind of mana ("spend this only to cast artifact
	# spells") waits aside under its own restriction and is given back as
	# that: the panel's colorless row, or the menu's Spend 1 mana: artifact.
	Settings.set_value(KEY, true)
	_main_phase()
	_pool().add_restricted(Mtg.ManaColor.C, 2, "artifact")
	var ring := _hand("Sol Ring")
	screen._refresh()
	screen._on_card_clicked(ring)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(_shown(Mtg.ManaColor.C), "2")
	screen._open_mana_menu(Vector2.ZERO)
	var artifact := screen._mana_menu.get_item_index(DuelScreen.POOL_MENU_ARTIFACT)
	assert_false(screen._mana_menu.is_item_disabled(artifact), "Spend 1 mana: artifact is live")
	screen._mana_menu.hide()
	screen._on_mana_menu_chosen(DuelScreen.POOL_MENU_ARTIFACT)
	assert_eq(ring.zone, Mtg.Zone.STACK, "one artifact mana paid the Ring")
	assert_eq(_pool().restricted_total("artifact"), 1, "the other is back, still artifact mana")
