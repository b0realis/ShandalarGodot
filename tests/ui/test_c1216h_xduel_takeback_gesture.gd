extends GutTest
## TAKE BACK MANA AND THE DOUBLE-CLICK (the bug campaign of 2026-12-16,
## hduel-1; Options' `Take back mana`, [ManaTakeback]).
##
## The double-click's auto-cast taps through its own plan, not through the
## click a single tap is noted by, so its taps were never noted: Cancel left
## the lands tapped and their mana floating (to burn under the 1997 rules),
## and a click on such a land said it was already tapped. Pinned here: the
## gesture's taps go back with a canceled spell (one land, and every land an
## X spell's gesture tapped), they are noted as a click's are, the switch off
## is today's 1997 behavior, and — while a spell waits for its mana — a tap
## taken back is said on the bar before the bill comes back (hduel's "for
## later").

const KEY := Settings.TAKE_BACK_MANA
const BY_HAND := Settings.CHOOSE_MANA

var screen: DuelScreen
var g: MtgGame
var _saved := {}


func before_each() -> void:
	for key in [KEY, BY_HAND]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.set_value(KEY, true)
	Settings.clear_value(BY_HAND)
	screen = await _table()


func after_each() -> void:
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])


## A table in seat 0's first main phase, its hand and pool empty.
func _table() -> DuelScreen:
	var table: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(table)
	await get_tree().process_frame
	g = table.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	g.players[0].hand.clear()
	g.players[0].mana_pool.clear()
	table.mode = DuelScreen.Mode.NORMAL
	table._refresh()
	return table


func _put(pid: int, card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _give(card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[0].hand.append(inst)
	return inst


func _bar() -> String:
	return screen._prompt_label.text


func _pool() -> ManaPool:
	return g.players[0].mana_pool


## The double-click on [param card]: its first click, then the gesture.
func _double_click(card: CardInstance) -> void:
	screen._on_card_clicked(card)
	screen._auto_cast(card)


func _tapped(lands: Array) -> int:
	var count := 0
	for land: CardInstance in lands:
		if land.tapped:
			count += 1
	return count


# ------------------------------------------------- the gesture's taps --

func test_cancel_gives_back_the_land_a_double_click_tapped() -> void:
	var mountain := _put(0, "Mountain")
	_put(1, "Grizzly Bears")
	var bolt := _give("Lightning Bolt")
	g.recalculate()
	_double_click(bolt)
	assert_eq(screen.mode, DuelScreen.Mode.TARGETING, "control: the gesture tapped and now aims")
	assert_true(mountain.tapped, "control: the gesture tapped the Mountain")
	assert_eq(screen._takeback.sources(0), [mountain.id], "the gesture's tap is noted as a click's is")
	screen._on_escape()
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)
	assert_eq(bolt.zone, Mtg.Zone.HAND, "the spell is back in hand, as always")
	assert_false(mountain.tapped, "Cancel untaps the Mountain the gesture tapped")
	assert_eq(_pool().total(), 0, "and its mana leaves the pool: nothing to burn")
	assert_eq(_bar(), DuelScreen.TAKEBACK_CANCELED)


func test_cancel_gives_back_every_land_an_x_spells_gesture_tapped() -> void:
	var lands: Array = []
	for i in 5:
		lands.append(_put(0, "Mountain"))
	_put(1, "Grizzly Bears")
	var fireball := _give("Fireball")
	g.recalculate()
	_double_click(fireball)
	assert_eq(_tapped(lands), 5, "control: the gesture put every land into X")
	screen._on_escape()
	assert_eq(_tapped(lands), 0, "Cancel gives every one of them back")
	assert_eq(_pool().total(), 0)


func test_a_land_tapped_before_the_gesture_stays() -> void:
	var early := _put(0, "Mountain")
	var mountain := _put(0, "Mountain")
	_put(1, "Grizzly Bears")
	var bolt := _give("Lightning Bolt")
	g.recalculate()
	screen._on_card_clicked(early)
	assert_true(early.tapped, "control: a land tapped before the spell")
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1)
	_double_click(bolt)
	assert_eq(screen.mode, DuelScreen.Mode.TARGETING, "control: the pool paid, the gesture aims")
	assert_false(mountain.tapped, "control: the floating red paid, the second Mountain was not needed")
	screen._on_escape()
	assert_true(early.tapped, "a land tapped before the spell stays, as for a click's cast")
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1)
	screen._on_card_clicked(early)
	assert_false(early.tapped, "and a click takes it back")


func test_switch_off_the_gestures_taps_stand_as_in_1997() -> void:
	Settings.set_value(KEY, false)
	var mountain := _put(0, "Mountain")
	_put(1, "Grizzly Bears")
	var bolt := _give("Lightning Bolt")
	g.recalculate()
	_double_click(bolt)
	assert_true(mountain.tapped)
	screen._on_escape()
	assert_true(mountain.tapped, "switch off: the Mountain stays tapped")
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1, "and its mana floats, as in 1997")
	assert_true(screen._takeback.notes.is_empty(), "nothing was noted")


func test_the_gesture_still_casts_a_spell_with_no_target() -> void:
	var lands: Array = []
	for i in 6:
		lands.append(_put(0, "Forest"))
	var wurm := _give("Craw Wurm")
	g.recalculate()
	_double_click(wurm)
	assert_eq(g.stack.size(), 1, "the gesture taps and casts, as always")
	assert_eq(_pool().total(), 0)
	assert_true(screen._takeback.offers(g, 0).is_empty(), "a cast spell's mana is spent: nothing to take back")


# ------------------------------ while a spell waits: the note is seen --

func test_a_take_back_while_a_spell_waits_is_said_then_the_bill_returns() -> void:
	var lands: Array = []
	for i in 6:
		lands.append(_put(0, "Forest"))
	var wurm := _give("Craw Wurm")
	g.recalculate()
	screen._on_card_clicked(wurm)
	screen._on_card_clicked(lands[0])
	screen._on_card_clicked(lands[1])
	assert_eq(_bar(), "CASTING: Craw Wurm, Tap {4}", "control: the bill")
	screen._on_card_clicked(lands[1])
	assert_false(lands[1].tapped, "control: taken back")
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "control: the spell still waits")
	assert_eq(_bar(), "Forest untapped. Its mana is taken back.", "the take-back is said on the bar")
	assert_eq(screen._prompt_label.get_theme_color("font_color"), DuelScreen.NOTICE, "in the notice's ink")
	screen._on_flash_expired()
	assert_eq(_bar(), "CASTING: Craw Wurm, Tap {4}{G}", "then the bill comes back, with the land owed again")
	for land in lands:
		if not land.tapped:
			screen._on_card_clicked(land)
	assert_eq(g.stack.size(), 1, "and the spell is cast once its mana is there")
