extends GameTest
## GITHUB ISSUE #67 (2027-01-01): *"I only see the names, not the damage to be
## done, nor the targets … no idea how the player would have to deal with 2 or
## more creatures sharing the same name with different values of P/T."* A
## question for a target names each permanent with what is seen of it
## ([method DuelScreen.permanent_note]) and says the damage that has to be
## counted ([member TriggeredAbility.damage_now]); and its window folds away to
## look at the table ([method DuelScreen._fold_question]), where nothing can be
## played until it is back.

var screen: DuelScreen


func before_each() -> void:
	CardPacks.set_enabled(PortalPack.ID, true)
	super.before_each()


func after_each() -> void:
	super.after_each()
	CardPacks.set_enabled(PortalPack.ID, false)


func _open() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 6700
	screen.config = config
	add_child_autofree(screen)
	await wait_process_frames(2)
	g = screen.game
	for p in g.players:
		p.hand.clear()
		p.battlefield.clear()
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()


## The Fire Dragon of the report comes in over [param mountains] Mountains.
func _dragon(mountains := 3) -> PlayerChoice:
	for _i in mountains:
		put_battlefield(0, "Mountain")
	var dragon := give_hand(0, "Fire Dragon")
	add_mana(0, Mtg.ManaColor.R, 9)
	assert_ok(g.cast_spell(0, dragon, []))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_not_null(g.awaiting_choice, "control: the Dragon asks for its target")
	# Headless, the screen keeps the window for a machine with a display.
	screen._build_choice_overlay(g.awaiting_choice)
	return g.awaiting_choice


# ------------------------------------------------------------- the lines --

func test_the_report() -> void:
	await _open()
	put_battlefield(1, "War Mammoth")
	var small := put_battlefield(1, "Grizzly Bears")
	var big := put_battlefield(1, "Grizzly Bears")
	big.counters["+1/+1"] = 2
	big.damage = 1
	small.tapped = true
	put_battlefield(0, "Llanowar Elves")
	g.recalculate()
	var asked := _dragon()
	assert_eq(DuelScreen.choice_question(asked), "Select target creature. Fire Dragon deals 3 damage.")
	var lines := DuelScreen.choice_options(asked)
	for line in ["War Mammoth (3/3, theirs)", "Llanowar Elves (1/1, yours)", "Fire Dragon (6/6, yours)",
			"Grizzly Bears #%d (2/2, theirs, tapped)" % small.id,
			"Grizzly Bears #%d (4/4, 1 damage, theirs)" % big.id]:
		assert_has(lines, line)
	var at := lines.find("Grizzly Bears #%d (4/4, 1 damage, theirs)" % big.id)
	assert_eq(DuelScreen.choice_line_card(asked, at), big)
	screen._on_choice_option(at)
	assert_eq(g.stack.back().targets[0].instance_id, big.id, "the line read is the creature hit")


func test_a_list_with_a_player_in_it_tells_them_apart_too() -> void:
	var asked := PlayerChoice.new(PlayerChoice.Kind.OPTION, 0, "Select any target.")
	var a := put_battlefield(1, "Grizzly Bears")
	var b := put_battlefield(1, "Grizzly Bears")
	var masked := put_battlefield(1, "Serra Angel")
	masked.face_down = true
	var refs: Array[TargetRef] = [TargetRef.player(1), TargetRef.card(a), TargetRef.card(b), TargetRef.card(masked)]
	for ref in refs: asked.options.append(g.target_label(ref))
	asked.option_cards = g.cards_of(refs)
	var lines := DuelScreen.choice_options(asked)
	assert_eq(lines[0], g.players[1].player_name)
	assert_eq(lines[1], "Grizzly Bears #%d (2/2)" % a.id)
	assert_eq(lines[2], "Grizzly Bears #%d (2/2)" % b.id)
	assert_string_starts_with(lines[3], "%s #%d" % [DuelScreen.FACE_DOWN_LINE, masked.id])
	assert_eq(DuelScreen.choice_line_card(asked, 2), b)
	assert_null(DuelScreen.choice_line_card(asked, 0))


func test_other_lines_are_left_alone() -> void:
	var asked := PlayerChoice.new(PlayerChoice.Kind.OPTION, 0, "Untap?")
	asked.options = ["Untap it.", "Don't."] as Array[String]
	assert_eq(DuelScreen.choice_options(asked), ["Untap it.", "Don't."])
	assert_eq(DuelScreen.permanent_note(put_battlefield(0, "Forest")), "")
	assert_eq(DuelScreen.permanent_note(put_battlefield(0, "Forest"), "", true), DuelScreen.TAPPED_NOTE)


# --------------------------------------------------------- the table seen --

func test_the_window_folds_away_and_comes_back() -> void:
	await _open()
	put_battlefield(1, "War Mammoth")
	var asked := _dragon()
	var scrim := screen._choice_overlay as ColorRect
	var window := screen._selection_window()
	(window.find_child("FoldQuestion", true, false) as Button).pressed.emit()
	assert_true(screen.question_folded())
	assert_false(window.visible)
	assert_eq([scrim.color.a8, scrim.mouse_filter], [0, Control.MOUSE_FILTER_IGNORE], "no dim, and the pointer reaches the table")
	assert_eq(screen._pass_button.text, "Answer")
	assert_eq(screen._prompt_label.text, "Select target creature. Fire Dragon deals 3 damage.")
	assert_false(screen._cancel_button.visible)
	assert_false(screen._arrows._links.any(func(link: Dictionary) -> bool: return link["color"] == TargetArrows.SPELL_COLOR),
		"no arrow to a target nobody has chosen")
	for card in screen.find_children("*", "", true, false):
		if card is MiniCard and card.instance != null and card.instance.zone == Mtg.Zone.BATTLEFIELD:
			assert_false((card as MiniCard).active_states().has(MiniCard.State.IS_TARGET), "nor a mark on it")
	screen._pass_button.pressed.emit()
	assert_false(screen.question_folded())
	assert_true(window.visible)
	assert_eq([scrim.color.a8, scrim.mouse_filter], [160, Control.MOUSE_FILTER_STOP])
	assert_eq(screen._pass_button.text, "Done")
	assert_eq(screen._prompt_label.text, "Process Fire Dragon")
	assert_eq(g.awaiting_choice, asked, "still the same question")


func test_the_keys_bring_it_back_and_answer_nothing() -> void:
	await _open()
	put_battlefield(1, "War Mammoth")
	var asked := _dragon()
	for key in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]:
		screen._fold_question(true)
		_press(KEY_1)
		_press(KEY_DOWN)
		assert_true(screen.question_folded(), "a digit or an arrow is not for a window out of sight")
		assert_eq(g.awaiting_choice, asked)
		_press(key)
		assert_false(screen.question_folded(), OS.get_keycode_string(key))
		assert_eq(g.awaiting_choice, asked)
	_press(KEY_1)
	assert_null(g.awaiting_choice, "in sight, 1 is the first line")
	assert_eq(screen._pass_button.text, "Done")


func _press(key: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	screen._unhandled_key_input(event)


## Every door of the table tried while the question is away: nothing moves.
func test_the_table_is_read_not_played() -> void:
	await _open()
	var mammoth := put_battlefield(1, "War Mammoth")
	var asked := _dragon()
	var bolt := give_hand(0, "Lightning Bolt")
	screen._refresh()
	screen._fold_question(true)
	var before := _state()
	for inst: CardInstance in [bolt, mammoth] + g.players[0].battlefield:
		screen._on_card_clicked(inst)
		screen._auto_cast(inst)
		screen._open_card_menu(inst, Vector2(300, 300))
	for pid in 2:
		screen._on_life_clicked(pid)
	for slot in 6:
		screen._on_phase_bar_slot(0, slot)
	screen._open_mana_menu(Vector2(40, 700))
	screen._open_hand_menu(Vector2(900, 400))
	for menu in screen.find_children("*", "PopupMenu", true, false):
		assert_false((menu as PopupMenu).visible, "no menu opens")
	assert_eq(_state(), before)
	assert_eq([screen.mode, screen._pending_card], [DuelScreen.Mode.NORMAL, null])
	assert_eq(g.awaiting_choice, asked)
	assert_true(screen.question_folded())


func _state() -> Array:
	return [g.players[0].hand.size(), g.stack.size(), g.players[0].mana_pool.total(), g.current_step(),
		g.players[0].battlefield.map(func(i: CardInstance) -> bool: return i.tapped), g.players[1].life]


func test_a_new_question_comes_in_sight() -> void:
	await _open()
	put_battlefield(1, "War Mammoth")
	_dragon()
	screen._fold_question(true)
	screen._close_choice_overlay()
	assert_false(screen.question_folded())
	screen._build_choice_overlay(g.awaiting_choice)
	assert_false(screen.question_folded())
	assert_true(screen._selection_window().visible)


# ------------------------------------------------------------ the number --

func test_the_other_counted_damage() -> void:
	for card_name: String in COUNTED:
		var trigger: TriggeredAbility = null
		var data: CardData = load(COUNTED[card_name]).new().build()
		for ability in data.triggered_abilities:
			if ability.damage_now.is_valid():
				trigger = ability
		assert_not_null(trigger, card_name)
		var source := put_synthetic(0, data)
		source.counters["fuse"] = 3
		source.cur_power = 3
		assert_eq(trigger.damage_now.call(g, source, 0), 3, card_name)
	var gone := CardInstance.new(load(COUNTED["Incendiary"]).new().build(), 9000, 0)
	gone.zone = Mtg.Zone.GRAVEYARD
	gone.last_counters = {"fuse": 2}
	for ability in gone.data.triggered_abilities:
		if ability.damage_now.is_valid():
			assert_eq(ability.damage_now.call(g, gone, 0), 2, "as it last stood")


const COUNTED := {"Incendiary": "res://cards/sets/uds/incendiary.gd",
	"Dwarven Vigilantes": "res://cards/sets/vis/dwarven_vigilantes.gd"}
