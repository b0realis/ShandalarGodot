extends GutTest
## GITHUB ISSUE #64 (2027-01-01): *"I wanted to use the green mana to untap
## the mountain … Then I expect the game to ask which mana to use. But the game
## used the red mana without asking me."* Where the pool holds more than the
## bill and two colors or more could pay its generic part, a single click waits
## for the player's color, as 1997's did, with Options' `Choose mana by hand`
## off too ([method ManaPool.choice_left], [method DuelScreen._ask_the_pool]).
## The LAN table's half is in test_c1208i_flan_table.gd, the controller's in
## test_pad_duel_2026_12_30.gd.

const W := Mtg.ManaColor.W
const U := Mtg.ManaColor.U
const B := Mtg.ManaColor.B
const R := Mtg.ManaColor.R
const G := Mtg.ManaColor.G
const C := Mtg.ManaColor.C

var screen: DuelScreen


func before_each() -> void:
	Settings.clear_value(Settings.CHOOSE_MANA)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var g := screen.game
	g.active_player = 0
	g.priority_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.players[0].hand.clear()
	g.players[0].battlefield.clear()
	g.players[0].mana_pool.clear()
	screen.mode = DuelScreen.Mode.NORMAL


func after_each() -> void:
	Settings.clear_value(Settings.CHOOSE_MANA)


func _make(card_name: String) -> CardInstance:
	var g := screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	return inst


func _hand(card_name: String) -> CardInstance:
	var inst := _make(card_name)
	inst.zone = Mtg.Zone.HAND
	screen.game.players[0].hand.append(inst)
	return inst


func _put(card_name: String) -> CardInstance:
	var inst := _make(card_name)
	screen.game._put_on_battlefield(inst, 0)
	inst.summoning_sick = false
	return inst


func _pool() -> ManaPool:
	return screen.game.players[0].mana_pool


## A real press and release in the middle of [param color]'s row.
func _click_pool(color: int, double := false) -> void:
	var at := _frame(color).get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		mb.double_click = double and pressed
		mb.position = at
		mb.global_position = at
		get_viewport().push_input(mb, true)
	await get_tree().process_frame


func _frame(color: int) -> Panel:
	for frame in screen._pool_frames:
		if frame.get_meta(&"pool") == [0, color]:
			return frame
	return null


## The colors whose row is framed now, both pools.
func _lit() -> Array:
	return screen._pool_frames.filter(func(f: Panel) -> bool: return f.visible) \
		.map(func(f: Panel) -> Array: return f.get_meta(&"pool"))


# ------------------------------------------------------- the pool's word --

func _choice(mana: Dictionary, cost: String, x := 0, usage: Array = [], restricted := {}) -> Dictionary:
	var pool := ManaPool.new()
	for color in mana: pool.add(color, mana[color])
	for key in restricted:
		for color in restricted[key]: pool.add_restricted(color, restricted[key][color], key)
	var before := str(pool)
	var said := pool.choice_left(ManaCost.parse(cost), x, usage)
	assert_eq(str(pool), before, "a question moves no mana")
	return said


func test_what_is_a_choice() -> void:
	assert_eq(_choice({R: 1, G: 1}, "{1}")["due"], 1, "the report")
	assert_eq(_choice({R: 1, G: 1}, "{X}", 1)["due"], 1, "its {X}")
	var bears := _choice({G: 2, R: 1}, "{1}{G}")
	assert_eq([bears["own"][G], bears["due"]], [1, 1], "the pip pays itself")
	var tome := _choice({C: 2, R: 2, G: 1}, "{4}")
	assert_eq([tome["own"][C], tome["due"]], [2, 2], "colorless first, as in 1997")
	var mine := _choice({R: 1, G: 1}, "{3}", 0, ["artifact"], {"artifact": {C: 2}})
	assert_eq([mine["own"][C], mine["due"]], [2, 1], "mana for this use alone goes first")


func test_what_is_none() -> void:
	assert_eq(_choice({R: 1, G: 1}, "{2}"), {}, "spent whole")
	assert_eq(_choice({R: 1}, "{2}"), {}, "short")
	assert_eq(_choice({R: 3}, "{1}"), {}, "one color")
	assert_eq(_choice({R: 2, G: 1}, "{1}{G}"), {}, "the green is the pip's: red is left alone")
	assert_eq(_choice({C: 1, R: 1}, "{1}"), {}, "colorless pays what it can")
	assert_eq(_choice({R: 1, G: 1}, "{G}"), {}, "no generic")
	assert_eq(_choice({R: 2}, "{1}", 0, [], {"artifact": {G: 1}}), {}, "mana this may not use is no choice")


# ------------------------------------------------------------- the report --

func test_the_candelabra_asks_and_takes_the_green() -> void:
	var forest := _put("Forest")
	var mountain := _put("Mountain")
	var lamp := _put("Candelabra of Tawnos")
	screen._refresh()
	screen._on_card_clicked(forest)
	screen._on_card_clicked(mountain)
	assert_eq([_pool().amount_of(G), _pool().amount_of(R)], [1, 1])
	assert_eq(_lit(), [], "nothing is asked yet")
	screen._open_ability_menu(lamp)
	screen._ability_menu.hide()
	screen._on_ability_chosen(lamp.cur_mana_abilities.size())
	screen._x_spin.value = 1
	screen._on_x_confirmed()
	screen._on_card_clicked(mountain)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "it waits for the player's color")
	assert_eq(screen._prompt_label.text,
		"ACTIVATING: Candelabra of Tawnos, Tap {1} (click a color in your mana pool)")
	assert_false(lamp.tapped)
	assert_eq(_lit(), [[0, G], [0, R]], "the two rows a click takes")
	await _click_pool(U)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "no blue there")
	await _click_pool(G)
	assert_eq(screen.game.stack.size(), 1, "activated")
	assert_eq([_pool().amount_of(G), _pool().amount_of(R)], [0, 1], "the green paid, the red floats")
	assert_eq(_lit(), [])
	screen.game.pass_priority(0)
	screen.game.pass_priority(1)
	assert_false(mountain.tapped, "the Mountain is up again")
	assert_true(forest.tapped)


func test_only_what_is_open_is_asked() -> void:
	var bears := _hand("Grizzly Bears")
	_pool().add(G, 2)
	_pool().add(R, 1)
	screen._refresh()
	screen._on_card_clicked(bears)
	assert_string_contains(screen._prompt_label.text, "Tap {1} (", "the {G} is given already")
	assert_eq([screen._mana_labels[0][G].text, screen._mana_labels[0][R].text], ["1", "1"])
	await _click_pool(R)
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq([_pool().amount_of(G), _pool().amount_of(R)], [1, 0])


func test_no_choice_no_question() -> void:
	for mana: Dictionary in [{G: 1, R: 1}, {G: 3}, {G: 1, C: 2}]:
		_pool().clear()
		for color in mana: _pool().add(color, mana[color])
		var bears := _hand("Grizzly Bears")
		screen._refresh()
		screen._on_card_clicked(bears)
		assert_eq(bears.zone, Mtg.Zone.STACK, "paid at once from %s" % [mana])
		screen.game.pass_priority(0)
		screen.game.pass_priority(1)


func test_a_double_click_pays_by_itself() -> void:
	var bears := _hand("Grizzly Bears")
	_pool().add(G, 2)
	_pool().add(R, 2)
	screen._refresh()
	screen._on_card_clicked(bears)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._auto_cast(bears)
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq(_pool().total(), 2)
	assert_false(_pool().has_aside())
	assert_false(screen._pays_by_itself, "the word is for that cast alone")


func test_a_land_pays_too_and_escape_gives_back() -> void:
	var bears := _hand("Grizzly Bears")
	var island := _put("Island")
	_pool().add(G, 2)
	_pool().add(R, 1)
	screen._refresh()
	screen._on_card_clicked(bears)
	screen._on_cancel()
	assert_eq([bears.zone, _pool().amount_of(G), _pool().amount_of(R), _pool().has_aside()],
		[Mtg.Zone.HAND, 2, 1, false])
	assert_eq(_lit(), [])
	screen._on_card_clicked(bears)
	screen._on_card_clicked(island)
	assert_eq(bears.zone, Mtg.Zone.STACK, "the Island's blue pays the {1}")
	assert_eq([_pool().amount_of(G), _pool().amount_of(R)], [1, 1])


func test_a_spending_rule_is_not_asked() -> void:
	var bears := _hand("Grizzly Bears")
	_put("Sunglasses of Urza")
	_pool().add(G, 2)
	_pool().add(R, 1)
	screen.game.recalculate()
	screen._refresh()
	assert_false(screen.game.players[0].mana_substitutions.is_empty(), "control")
	screen._on_card_clicked(bears)
	assert_eq(bears.zone, Mtg.Zone.STACK)
