extends GutTest
## THE X WINDOW AND SOUL BURN'S "SPEND ONLY BLACK AND/OR RED MANA ON X"
## (campaign 2026-12-15b, fpool) — two people at one table, the real screen.
##
## Under a North Star charge, Celestial Dawn or Sunglasses of Urza the pool
## refused every X the cards' text pays, and the window (held to the pool
## since 2026-12-15) offered `(max: 0)`. The pool pays it now. Here the
## window's number is played through to the Spell Chain both ways a person
## pays: OK and the lands tapped by hand, and the double-click.
## `tests/cards/test_c1215b_fpool_spend_as.gd` holds the number itself to
## real casts on a table of boards.

var screen: DuelScreen
var _saved_stops: Variant = null


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null
	var config := DuelConfig.hotseat_default()
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	screen.game.players[0].hand.clear()
	screen.game.players[1].hand.clear()


func after_each() -> void:
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)
	for n in [3, 8]:
		CardPacks.set_enabled("pack-%d" % n, false)


func _packs(numbers: Array) -> void:
	for n in numbers:
		CardPacks.set_enabled("pack-%d" % n, true)
	CardRegistry.ensure_loaded()


func _main() -> MtgGame:
	var g: MtgGame = screen.game
	g._probing = true
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.awaiting_attackers = false
	g.awaiting_blockers = false
	g.priority_player = 0
	g._passes = 0
	g._probing = false
	g.recalculate()
	screen.mode = DuelScreen.Mode.NORMAL
	return g


func _make(pid: int, card_name: String, zone: int) -> CardInstance:
	var g: MtgGame = screen.game
	var data := CardRegistry.get_card(card_name)
	assert_not_null(data, card_name)
	var inst := CardInstance.new(data, g._next_instance_id, pid)
	g._next_instance_id += 1
	g._probing = true
	g._instances[inst.id] = inst
	if zone == Mtg.Zone.HAND:
		inst.zone = Mtg.Zone.HAND
		g.players[pid].hand.append(inst)
	else:
		g._put_on_battlefield(inst, pid)
		inst.summoning_sick = false
	g.recalculate()
	g._probing = false
	return inst


func _lands(card_name: String, count: int) -> Array:
	var out: Array = []
	for _n in count:
		out.append(_make(0, card_name, Mtg.Zone.BATTLEFIELD))
	return out


func _max() -> int:
	return int(screen._x_spin.max_value) if screen._x_spin != null else -1


## OK at the window's maximum, aim at [param victim], tap [param lands] by
## hand: the spell is on the Spell Chain for that X.
func _ok_and_tap(spell: CardInstance, victim: CardInstance, lands: Array, want: int) -> void:
	var g: MtgGame = screen.game
	screen._click_hand_card(spell)
	assert_not_null(screen._x_dialog, "the X question is up")
	if screen._x_dialog == null:
		return
	assert_eq(_max(), want, "(max: %d)" % want)
	assert_eq(_max(), g.max_x(0, spell), "the engine's bound")
	assert_eq(screen._auto_x_budget(), want, "the double-click asks the same")
	screen._x_spin.value = want
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the cast waits for its mana")
	assert_eq(screen._pending_card, spell)
	for land in lands:
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(g.stack.size(), 1, "the cast went through")
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, want)
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left floating")


## The double-click, then the aim: the spell is on the Spell Chain for
## [param want].
func _double_click(spell: CardInstance, victim: CardInstance, want: int) -> void:
	var g: MtgGame = screen.game
	screen._auto_cast(spell)
	await get_tree().process_frame
	if screen._pending_card == spell:
		screen._on_card_clicked(victim)
		await get_tree().process_frame
	assert_eq(g.stack.size(), 1, "the cast went through")
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, want)
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left floating")


# ------------------------------------------------------ a North Star charge --

func test_a_charge_pays_soul_burns_x_by_hand() -> void:
	# Seven Islands and a charge: {2}{B} and X = 4. The window said
	# `(max: 0)`, and before that `(max: 4)` with every cast refused.
	_packs([3])
	var islands := _lands("Island", 7)
	screen.game.players[0].any_color_spells = 1
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	var g := _main()
	await _ok_and_tap(spell, victim, islands, 4)
	assert_eq(g.players[0].any_color_spells, 0, "the charge paid for it")


func test_a_charge_pays_soul_burns_x_by_the_double_click() -> void:
	_packs([3])
	_lands("Island", 7)
	screen.game.players[0].any_color_spells = 1
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	await _double_click(spell, victim, 4)


# ---------------------------------------------------------- Celestial Dawn --

func test_celestial_dawn_pays_soul_burns_x_by_hand() -> void:
	_packs([3, 8])
	var lands := _lands("Island", 7)
	_make(0, "Celestial Dawn", Mtg.Zone.BATTLEFIELD)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	await _ok_and_tap(spell, victim, lands, 4)


func test_celestial_dawn_pays_soul_burns_x_by_the_double_click() -> void:
	_packs([3, 8])
	_lands("Island", 7)
	_make(0, "Celestial Dawn", Mtg.Zone.BATTLEFIELD)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	await _double_click(spell, victim, 4)


# ------------------------------------------------------ Sunglasses of Urza --

func test_the_sunglasses_pay_soul_burns_x_by_hand() -> void:
	_packs([3])
	var lands := _lands("Swamp", 1) + _lands("Plains", 5)
	_make(0, "Sunglasses of Urza", Mtg.Zone.BATTLEFIELD)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	await _ok_and_tap(spell, victim, lands, 3)


func test_the_sunglasses_pay_soul_burns_x_by_the_double_click() -> void:
	_packs([3])
	_lands("Swamp", 1)
	_lands("Plains", 5)
	_make(0, "Sunglasses of Urza", Mtg.Zone.BATTLEFIELD)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	await _double_click(spell, victim, 3)


# ------------------------------------------------------------ mana floating --

func test_mana_floated_before_the_click_counts() -> void:
	# Four of the seven Islands tapped by hand first, under a charge: the
	# window still says 4, and OK at 4 with the other three tapped casts it.
	_packs([3])
	var islands := _lands("Island", 7)
	screen.game.players[0].any_color_spells = 1
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	var g := _main()
	for land in islands.slice(0, 4):
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(g.players[0].mana_pool.total(), 4, "control: four blue floating")
	await _ok_and_tap(spell, victim, islands.slice(4), 4)


# ------------------------------------------------- the bar's sum while paying --

func test_the_bar_asks_for_soul_burns_x_too() -> void:
	# `CASTING: Soul Burn, Tap {2}{B}` for X = 4: the bar's sum left the X
	# out (a share only black and/or red may pay is no pip and no generic),
	# so it asked for three mana where seven are owed.
	_packs([3])
	var islands := _lands("Island", 7)
	screen.game.players[0].any_color_spells = 1
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	screen._x_spin.value = 4
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {6}{B}")
	for land in islands.slice(0, 3):
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {4}{B}", "three blue floating: four to go")


func test_the_bar_counts_floating_black_against_the_x() -> void:
	_packs([3])
	var swamps := _lands("Swamp", 7)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	screen._x_spin.value = 4
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	# Since 2026-12-16 the bar names the X's colors (test_c1216t_bar_x_colors.gd).
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {6}{B} ({4} of it black or red)")
	for land in swamps.slice(0, 3):
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {4} ({2} of it black or red)",
		"three black floating: the {B} and two of the X; two more X and the {2} to go")


func test_the_bar_asks_for_drain_lifes_x_as_it_did() -> void:
	# An X paid in pips was always in the sum.
	var swamps := _lands("Swamp", 6)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Drain Life", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	screen._x_spin.value = 4
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen._prompt_label.text, "CASTING: Drain Life, Tap {1}{B}{B}{B}{B}{B}")
	screen._on_card_clicked(swamps[0])
	await get_tree().process_frame
	assert_eq(screen._prompt_label.text, "CASTING: Drain Life, Tap {1}{B}{B}{B}{B}")


# ------------------------------------------------------------ no such effect --

func test_without_such_an_effect_blue_pays_no_x() -> void:
	_packs([3])
	_lands("Island", 6)
	_lands("Swamp", 1)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	assert_not_null(screen._x_dialog)
	assert_eq(_max(), 0, "the Swamp is the {B}; no black or red is left for X")
	screen._on_x_canceled()
