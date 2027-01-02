extends GutTest
## GITHUB ISSUE #77 (2 January 2027): "Mana by hand ON but the game still used
## all my red mana". Destructive Urge ({1}{R}{R}) waited for its mana over two
## colorless and two blue floating; Dwarven Hold gave {R}{R}{R}, and the third
## red, meant for a Fireball, paid the {1}. A tap pays the pips of its own color;
## what it made beyond them waits for the player where another color could pay
## as well ([method ManaPool.hold_spare]). The referee's half is in
## test_c1208i_flan_referee.gd.

const W := Mtg.ManaColor.W
const U := Mtg.ManaColor.U
const B := Mtg.ManaColor.B
const R := Mtg.ManaColor.R
const G := Mtg.ManaColor.G
const C := Mtg.ManaColor.C

var screen: DuelScreen


const PACKS := ["pack-2", "pack-10"]      # Dwarven Hold; Destructive Urge


func before_all() -> void:
	CardRegistry.ensure_loaded()
	for id in PACKS:
		CardPacks.set_enabled(id, true)
	assert_not_null(CardRegistry.get_card("Dwarven Hold"))


func after_all() -> void:
	for id in PACKS:
		CardPacks.set_enabled(id, false)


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


func _aside(mana: Dictionary) -> ManaPool:
	var pool := ManaPool.new()
	for color in mana: pool.add(color, mana[color])
	pool.set_aside_all()
	return pool


func test_what_a_tap_leaves_to_say() -> void:
	var urge := ManaCost.parse("{1}{R}{R}")
	var pool := _aside({C: 2, U: 2})
	pool.add(R, 3)
	assert_true(pool.hold_spare({}, urge, []))
	assert_eq([pool.amount_of(R), pool.aside_of(R), pool.aside_of(C)], [2, 1, 2], "the third red waits")
	# One red was given before: one pip left for the tap.
	pool = _aside({U: 1})
	pool.add(R, 3)
	assert_true(pool.hold_spare({R: 1}, urge, []))
	assert_eq([pool.amount_of(R), pool.aside_of(R)], [2, 1])


func test_what_a_tap_leaves_no_doubt_about() -> void:
	for row in [
			[{}, {R: 3}, {}, "{1}{R}{R}", "nothing else in the pool"],
			[{R: 2}, {R: 3}, {}, "{1}{R}{R}", "only more of the same"],
			[{U: 2}, {R: 3}, {}, "{3}", "tapped for the generic part"],
			[{U: 2}, {R: 3}, {R: 2}, "{1}{R}{R}", "its pips had been given"],
			[{U: 2}, {R: 1}, {}, "{1}{R}{R}", "one mana, one pip"],
			[{U: 2}, {C: 2}, {}, "{2}{R}", "colorless pays by itself"]]:
		var pool := _aside(row[0])
		for color in row[1]: pool.add(color, row[1][color])
		var had := pool.open_mana()
		assert_false(pool.hold_spare(row[2], ManaCost.parse(row[3]), []), row[4])
		assert_eq(pool.open_mana(), had, row[4])


## The report's board: the Urge aimed at a creature, {C}{C}{U}{U} floating.
func _the_urge(by_hand: bool) -> Array:
	Settings.set_value(Settings.CHOOSE_MANA, by_hand)
	var bear := _put("Citanul Hierophants")
	var hold := _put("Dwarven Hold")
	hold.tapped = false
	hold.counters["storage"] = 3
	var urge := _hand("Destructive Urge")
	_pool().add(C, 2)
	_pool().add(U, 2)
	screen._refresh()
	screen._on_card_clicked(urge)
	screen._on_card_clicked(bear)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "it waits for its red")
	screen._on_card_clicked(hold)
	await get_tree().process_frame
	var question := screen.game.awaiting_choice
	if question != null:      # how many counters?
		var all := question.options.size() - 1
		screen._on_choice_option(all if question.options[all].contains("3") else 0)
		await get_tree().process_frame
	return [urge, hold]


func test_the_report_the_third_red_stays() -> void:
	var urge: CardInstance = (await _the_urge(true))[0]
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the {1} is the player's to say")
	assert_eq(screen._prompt_label.text, "CASTING: Destructive Urge, Tap {1} (click a color in your mana pool)")
	assert_eq([_pool().aside_of(R), _pool().aside_of(C), _pool().aside_of(U)], [1, 2, 2])
	assert_true(_frame(C).visible and _frame(R).visible and _frame(U).visible, "each can be clicked")
	await _click_pool(C)
	assert_eq(urge.zone, Mtg.Zone.STACK, "cast")
	assert_eq([_pool().amount_of(R), _pool().amount_of(C), _pool().amount_of(U), _pool().has_aside()],
		[1, 1, 2, false], "the red is there for the Fireball")


func test_a_click_on_the_red_gives_it() -> void:
	var urge: CardInstance = (await _the_urge(true))[0]
	await _click_pool(R)
	assert_eq(urge.zone, Mtg.Zone.STACK)
	assert_eq([_pool().amount_of(R), _pool().amount_of(C)], [0, 2])


func test_with_the_switch_off_the_colorless_pays() -> void:
	var urge: CardInstance = (await _the_urge(false))[0]
	assert_eq(urge.zone, Mtg.Zone.STACK, "nothing to ask: colorless pays by itself")
	assert_eq([_pool().amount_of(R), _pool().amount_of(C)], [1, 1])


func test_a_forest_with_wild_growth_still_pays_both() -> void:
	Settings.set_value(Settings.CHOOSE_MANA, true)
	var forest := _put("Forest")
	var growth := _put("Wild Growth")
	growth.attached_to = forest.id
	forest.attachments.append(growth.id)
	screen.game.recalculate()
	var bears := _hand("Grizzly Bears")
	screen._refresh()
	screen._on_card_clicked(bears)
	screen._on_card_clicked(forest)
	await get_tree().process_frame
	assert_eq(bears.zone, Mtg.Zone.STACK, "{G}{G} for {1}{G}, one click")
