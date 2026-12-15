extends GutTest
## THE LOCAL X WINDOW ON THE ENGINE'S BOUND (campaign 2026-12-15, X1;
## docs/duel-todo.md §2.5).
##
## `(max: %d)` is `MtgGame.max_x` now, and the owner's rule for it is that
## it is exactly what the cast then takes. `tests/unit/
## test_c1215_px_x_bound.gd` holds the bound itself to real casts on a table
## of boards; this file holds the SCREEN to the bound and plays the offered
## X through to the Spell Chain:
##
##  * a charged mana battery counts its counters in the window, and the X
##    it buys can be paid by hand (the battery asks its 1997 question) or
##    by the double-click (the fewest counters that pay, unasked);
##  * an {X}-only spell under a cost reduction is offered its real X (the
##    local window said `(max: 0)`);
##  * Soul Burn's black-or-red X is what the pool pays (under a North Star
##    charge all of it, since the follow-up of 2026-12-15:
##    tests/ui/test_c1215b_fpool_window.gd plays it through);
##  * and what the owner did NOT pick stays as it was: a spell with no X
##    beside a charged battery is not marked castable, and a click on it is
##    dropped.

var screen: DuelScreen
var _saved_stops: Variant = null


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null
	# Two people at one table: nobody answers a cast by itself, so the spell
	# stays on the Spell Chain to be read.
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
	for n in [3, 8, 9]:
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


func _battery(counters: int, card_name := "Red Mana Battery") -> CardInstance:
	var battery := _make(0, card_name, Mtg.Zone.BATTLEFIELD)
	battery.counters["charge"] = counters
	return battery


func _max() -> int:
	return int(screen._x_spin.max_value) if screen._x_spin != null else -1


# ------------------------------------------------- a charged mana battery --

func test_the_window_counts_a_charged_batterys_counters() -> void:
	# Two Mountains and a battery with three counters: six mana, one for the
	# {R}. The window said `(max: 2)`.
	_lands("Mountain", 2)
	_battery(3)
	var spell := _make(0, "Earthquake", Mtg.Zone.HAND)
	var g := _main()
	screen._click_hand_card(spell)
	assert_not_null(screen._x_dialog, "the X question is up")
	assert_eq(_max(), 5, "(max: 5)")
	assert_eq(_max(), g.max_x(0, spell), "and it is the engine's bound")
	assert_eq(screen._auto_x_budget(), 5, "the double-click asks the same")
	screen._on_x_canceled()


func test_an_empty_battery_is_still_one_mana() -> void:
	_lands("Mountain", 2)
	_battery(0)
	var spell := _make(0, "Earthquake", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	assert_eq(_max(), 2)
	screen._on_x_canceled()


func test_the_offered_x_is_paid_by_hand() -> void:
	# The player's own way: dial the max, aim, then tap. The cast WAITS for
	# its mana (it was dropped as unreachable while the reach test counted
	# the battery as one), the battery asks its 1997 question when it is
	# tapped, and the spell goes when the mana is there.
	var mountains := _lands("Mountain", 2)
	var battery := _battery(3)
	var victim := _make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Disintegrate", Mtg.Zone.HAND)
	var g := _main()
	screen._click_hand_card(spell)
	assert_eq(_max(), 5)
	screen._x_spin.value = 5
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the cast is held open for its mana")
	assert_eq(screen._pending_card, spell)
	screen._on_card_clicked(battery)
	assert_not_null(g.awaiting_choice, "the battery asks how many counters")
	if g.awaiting_choice == null:
		return
	assert_eq(g.awaiting_choice.prompt,
		"How many counters do you wish to spend for additional mana? (max: 3)")
	screen._on_choice_option(3)
	await get_tree().process_frame
	assert_eq(int(battery.counters.get("charge", 0)), 0)
	for land in mountains:
		screen._on_card_clicked(land)
	await get_tree().process_frame
	assert_eq(g.stack.size(), 1, "the cast went through")
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, 5)
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left floating")


func test_the_double_click_spends_the_counters_unasked() -> void:
	# "ALL of the mana you have": the gesture's X is the same bound, and its
	# taps spend the battery's counters without the question.
	_lands("Mountain", 2)
	var battery := _battery(3)
	var spell := _make(0, "Earthquake", Mtg.Zone.HAND)
	var g := _main()
	screen._auto_cast(spell)
	await get_tree().process_frame
	assert_null(g.awaiting_choice, "nobody was asked")
	assert_eq(g.stack.size(), 1, "the cast went through")
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, 5)
	assert_eq(int(battery.counters.get("charge", 0)), 0, "all three counters paid")
	assert_true(battery.tapped)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_the_double_click_leaves_a_marked_battery_alone() -> void:
	# `Don't auto tap this card`: out of the gesture's X and of its taps.
	_lands("Mountain", 2)
	var battery := _battery(3)
	var spell := _make(0, "Earthquake", Mtg.Zone.HAND)
	var g := _main()
	screen._no_auto_tap[battery.id] = true
	screen._auto_cast(spell)
	await get_tree().process_frame
	assert_eq(g.stack.size(), 1)
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, 1, "two Mountains: the {R} and X = 1")
	assert_false(battery.tapped)
	assert_eq(int(battery.counters.get("charge", 0)), 3)


func test_an_abilitys_x_counts_the_counters_too() -> void:
	_lands("Island", 1)
	_battery(2, "Blue Mana Battery")
	var lamp := _make(0, "Aladdin's Lamp", Mtg.Zone.BATTLEFIELD)
	var g := _main()
	screen._pending_card = lamp
	screen._pending_pid = 0
	screen._pending_ability_index = 0
	screen._open_x_dialog()
	assert_not_null(screen._x_dialog)
	assert_eq(_max(), 4, "an Island and three from the battery")
	assert_eq(_max(), g.max_x(0, lamp, 0))
	screen._on_x_canceled()


# ------------------------------- an {X}-only spell under a cost reduction --

func test_shifting_wall_under_a_helm_of_awakening_is_offered_its_x() -> void:
	# {X} less {1}: X = 1 costs nothing. A plan of no taps read as "cannot
	# be paid" and the local window said `(max: 0)`.
	_packs([8, 9])
	_lands("Mountain", 5)
	_make(0, "Helm of Awakening", Mtg.Zone.BATTLEFIELD)
	var wall := _make(0, "Shifting Wall", Mtg.Zone.HAND)
	var g := _main()
	screen._click_hand_card(wall)
	assert_not_null(screen._x_dialog)
	assert_eq(_max(), 6, "five Mountains and the Helm's {1}")
	screen._on_x_canceled()
	screen._auto_cast(wall)
	await get_tree().process_frame
	assert_eq(g.stack.size(), 1, "and the double-click casts it")
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, 6)


func test_shifting_wall_for_one_is_cast_for_nothing() -> void:
	_packs([8, 9])
	_make(0, "Helm of Awakening", Mtg.Zone.BATTLEFIELD)
	var wall := _make(0, "Shifting Wall", Mtg.Zone.HAND)
	var g := _main()
	screen._click_hand_card(wall)
	assert_eq(_max(), 1, "no land at all: X = 1 is free")
	screen._x_spin.value = 1
	screen._on_x_confirmed()
	await get_tree().process_frame
	assert_eq(g.stack.size(), 1)
	if g.stack.size() == 1:
		assert_eq(g.stack[0].x_value, 1)


# ------------------------------------------------- Soul Burn's restricted X --

func test_soul_burn_under_a_north_star_charge_offers_the_x_the_cast_takes() -> void:
	# Seven Islands and a charge: {2}{B} and X = 4. The window said
	# `(max: 4)` while the pool refused every X of it, then `(max: 0)`; the
	# pool pays the X through the charge now, so 4 it is.
	_packs([3])
	_lands("Island", 7)
	screen.game.players[0].any_color_spells = 1
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	assert_not_null(screen._x_dialog)
	assert_eq(_max(), 4)
	assert_eq(screen._auto_x_budget(), 4)
	screen._on_x_canceled()


func test_soul_burn_counts_its_real_black_and_red() -> void:
	_packs([3])
	_lands("Swamp", 3)
	_lands("Mountain", 2)
	_lands("Forest", 3)
	var spell := _make(0, "Soul Burn", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	assert_eq(_max(), 4, "five black or red, one of them the {B}; the Forests pay the {2}")
	screen._on_x_canceled()


# ------------------------------------------------------ what did not move --

func test_a_spell_without_x_beside_a_charged_battery_is_as_it_was() -> void:
	# The owner's pick was the X window only: the castable mark still reads
	# the battery as one mana, and a click on a six-mana spell is dropped.
	_lands("Mountain", 2)
	_battery(3)
	var dragon := _make(0, "Shivan Dragon", Mtg.Zone.HAND)
	_main()
	assert_ne(screen._highlight_for(dragon), MiniCard.Highlight.CASTABLE, "not marked castable")
	screen._click_hand_card(dragon)
	assert_null(screen._pending_card, "the cast is dropped")
	assert_eq(screen._prompt_label.text, "not enough mana for Shivan Dragon ({4}{R}{R})")


func test_plain_boards_read_as_they_did() -> void:
	_lands("Mountain", 6)
	_make(1, "Grizzly Bears", Mtg.Zone.BATTLEFIELD)
	var spell := _make(0, "Disintegrate", Mtg.Zone.HAND)
	_main()
	screen._click_hand_card(spell)
	assert_eq(_max(), 5)
	screen._on_x_canceled()
