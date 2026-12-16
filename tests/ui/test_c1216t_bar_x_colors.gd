extends GutTest
## THE BAR NAMES THE COLORS OF A SHARE ONLY CERTAIN COLORS MAY PAY (the
## owner, 2026-12-16: "implement it"). While a Soul Burn for X = 4 was paid
## the Situation Bar read `Tap {6}{B}` and did not say that four of the six
## must be black or red. It reads `Tap {6}{B} ({4} of it black or red)`,
## and names the colors that may pay the share here: white too under
## Sunglasses of Urza, white alone under Celestial Dawn, none under a North
## Star charge (any mana pays it). `DuelScreen._paying_prompt`,
## `DuelScreen.share_colors`, `ManaPool.share_colors`.

var screen: DuelScreen
var _saved_stops: Variant = null


func before_all() -> void:
	# Ice Age (Soul Burn), Alliances (Primitive Justice), Mirage (Celestial
	# Dawn): switched on once for the file.
	for n in [3, 5, 8]:
		CardPacks.set_enabled("pack-%d" % n, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for n in [3, 5, 8]:
		CardPacks.set_enabled("pack-%d" % n, false)
	CardRegistry.ensure_loaded()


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


## Soul Burn for X = [param x] aimed at a Grizzly Bears: the bar's line.
func _soul_burn_bar(x: int) -> String:
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	assert_not_null(screen._x_dialog, "the X question is up")
	if screen._x_dialog == null:
		return ""
	screen._x_spin.value = x
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the cast waits for its mana")
	return screen._prompt_label.text


# ------------------------------------------------------------ the words --

func test_the_colors_are_named_in_wubrg_order() -> void:
	assert_eq(DuelScreen.color_list(Mtg.ManaColor.B | Mtg.ManaColor.R), "black or red")
	assert_eq(DuelScreen.color_list(Mtg.ManaColor.R | Mtg.ManaColor.G), "red or green")
	assert_eq(DuelScreen.color_list(Mtg.ManaColor.W | Mtg.ManaColor.B | Mtg.ManaColor.R),
		"white, black or red")
	assert_eq(DuelScreen.color_list(Mtg.ManaColor.W), "white")
	assert_eq(DuelScreen.color_list(0), "")


# ------------------------------------------------------------ Soul Burn --

func test_soul_burns_x_is_named_black_or_red() -> void:
	var swamps := _lands("Swamp", 7)
	assert_eq(_soul_burn_bar(4), "CASTING: Soul Burn, Tap {6}{B} ({4} of it black or red)")
	for land in swamps.slice(0, 3):
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {4} ({2} of it black or red)",
		"three black floating: the {B} and two of the X; two more of the X are named")


func test_the_note_goes_when_the_x_is_paid() -> void:
	var swamps := _lands("Swamp", 7)
	_soul_burn_bar(4)
	for land in swamps.slice(0, 5):
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {2}",
		"five black floating: the {B} and the whole X; the {2} is any mana")


func test_an_x_of_zero_names_nothing() -> void:
	_lands("Swamp", 3)
	assert_eq(_soul_burn_bar(0), "CASTING: Soul Burn, Tap {2}{B}")


func test_drain_lifes_x_is_pips_and_has_no_note() -> void:
	_lands("Swamp", 6)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Drain Life", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	screen._x_spin.value = 4
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen._prompt_label.text, "CASTING: Drain Life, Tap {1}{B}{B}{B}{B}{B}")


func test_under_sunglasses_white_pays_the_x_too() -> void:
	var lands := _lands("Swamp", 1) + _lands("Plains", 5)
	_make(0, "Sunglasses of Urza", Mtg.Zone.BATTLEFIELD)
	assert_eq(_soul_burn_bar(3), "CASTING: Soul Burn, Tap {5}{B} ({3} of it white, black or red)")
	for land in lands.slice(1, 3):
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {3}{B} ({1} of it white, black or red)",
		"two white floating pay two of the X, as the pool spends them")


func test_under_celestial_dawn_only_white_pays_the_x() -> void:
	_lands("Island", 7)
	_make(0, "Celestial Dawn", Mtg.Zone.BATTLEFIELD)
	assert_eq(_soul_burn_bar(4), "CASTING: Soul Burn, Tap {6}{B} ({4} of it white)",
		"black and red pay only as colorless there; the Islands are Plains")


func test_under_a_charge_no_color_is_named() -> void:
	_lands("Island", 7)
	screen.game.players[0].any_color_spells = 1
	assert_eq(_soul_burn_bar(4), "CASTING: Soul Burn, Tap {6}{B}",
		"a North Star charge pays the X with any mana")


# ----------------------------------------------------- Primitive Justice --

func test_primitive_justices_extra_target_is_red_or_green() -> void:
	# An additional cost, which a charge does not pay: named under one too.
	var g := _main()
	_lands("Mountain", 2)
	_lands("Forest", 2)
	g.players[0].any_color_spells = 1
	var targets: Array = []
	for card_name in ["Sol Ring", "Jayemdae Tome"]:
		targets.append(TargetRef.card(_make(1, card_name, Mtg.Zone.BATTLEFIELD)))
	var spell := _make(0, "Primitive Justice", Mtg.Zone.HAND)
	var bill := g.spell_payment(0, spell.data, 0, targets.size(), spell, 0, targets)
	var cost: ManaCost = bill["cost"]
	assert_true(cost.restricted_x_additional, "the share is an additional cost")
	assert_eq(DuelScreen.color_list(DuelScreen.share_colors(cost, g.players[0])), "red or green")
	screen._pending_card = spell
	screen._pending_pid = 0
	screen._pending_ability_index = -1
	screen._pending_x = 0
	screen._pending_mode = 0
	assert_string_contains(screen._paying_prompt(targets), "({1} of it red or green)")
	screen._pending_card = null
