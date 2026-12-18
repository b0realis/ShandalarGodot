extends GutTest
## `SPEND 1 MANA: <COLOR>` IS LIVE WHEREVER 1997 HAD IT LIVE (campaign
## 2026-12-18, oduel D2; Feature Ledger duel-077).
##
## 1997, read from the program (the matching decompilation of magic.exe):
## the mana pool's menu (`wndproc_MAGICGAME_ManaSummaryClass`, 0x00539550)
## appends a spend on WM_INITMENU only while `g_duel_modal_action_active`
## and some `g_mana_charge` is unpaid — while `charge_mana` (0x00432f00),
## the one routine every payment goes through, waits in its loop for the
## player to pick a source or a pool color (`select_card_for_action`; a
## spend comes back as selection code -3 with the color). Outside a payment
## the menu holds `Help...` alone. So the spends were live exactly while a
## payment waited for the player's mana; here that is a cast or an ability
## paid by hand (`Choose mana by hand`, Shift+click — issue #24), its X and
## its additional costs included, for whichever seat pays, at a hotseat as
## at a single seat. Outside such a payment every spend is grey.

const KEY := Settings.CHOOSE_MANA
const R := Mtg.ManaColor.R
const B := Mtg.ManaColor.B

var screen: DuelScreen


func before_each() -> void:
	Settings.clear_value(KEY)
	screen = null


func after_each() -> void:
	Settings.clear_value(KEY)
	screen = null
	await get_tree().process_frame


func _open(hotseat := false) -> void:
	if hotseat:
		var config := DuelConfig.hotseat_default()
		config.pilots = [null, null]
		config.hotseat_privacy = false
		config.pace = 0.0
		screen = load("res://game/duel/duel_screen.tscn").instantiate()
		screen.config = config
	else:
		screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()


func _main_phase(pid := 0) -> void:
	var g: MtgGame = screen.game
	g._probing = true
	g.active_player = pid
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = pid
	g._probing = false
	for p in g.players:
		p.hand.clear()
		p.battlefield.clear()
		p.mana_pool.clear()
	screen.mode = DuelScreen.Mode.NORMAL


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


func _pool(pid := 0) -> ManaPool:
	return screen.game.players[pid].mana_pool


## `@MENU_MANAPOOL` as the right-click on [param pid]'s mana column opens
## it: which of the seven spends are live.
func _live_spends(pid := 0) -> Array[int]:
	screen._mana_menu.set_meta("pid", pid)
	screen._open_mana_menu(Vector2.ZERO)
	var live: Array[int] = []
	for row in 7:
		if not screen._mana_menu.is_item_disabled(screen._mana_menu.get_item_index(row)):
			live.append(row)
	screen._mana_menu.hide()
	return live


## The menu's row of [param color] (`Spend 1 mana: black` is row 0).
func _row(color: int) -> int:
	return DuelScreen.POOL_ROWS.find(color)


func test_outside_a_payment_every_spend_is_grey() -> void:
	Settings.set_value(KEY, true)
	await _open()
	_main_phase()
	_pool().add(R, 2)
	_pool().add_restricted(Mtg.ManaColor.C, 1, "artifact")
	screen._refresh()
	assert_eq(_live_spends(), [] as Array[int], "no payment waits: nothing to spend into")
	screen._open_mana_menu(Vector2.ZERO)
	var help := screen._mana_menu.get_item_index(CardMenu.help_id(CardMenu.MANA_POOL))
	assert_false(screen._mana_menu.is_item_disabled(help), "Help... is always there")
	screen._mana_menu.hide()


func test_a_payment_the_pool_settles_by_itself_leaves_them_grey() -> void:
	# Choose mana by hand off: a single click pays from the pool first, so a
	# cast short of mana waits for a land with the pool already counted —
	# 1997's double-click auto-cast, which asked for no spend either.
	await _open()
	_main_phase()
	_put("Swamp")
	_put("Swamp")
	_pool().add(B, 1)
	var specter := _hand("Hypnotic Specter")
	screen._refresh()
	screen._on_card_clicked(specter)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "short of mana: waits for a land")
	assert_eq(_live_spends(), [] as Array[int])


func test_an_ability_paid_by_hand_spends_through_the_menu() -> void:
	Settings.set_value(KEY, true)
	await _open()
	_main_phase()
	var dragon := _put("Shivan Dragon")
	_pool().add(R, 2)
	_pool().add(B, 1)
	screen._refresh()
	screen._on_card_clicked(dragon)
	screen._on_ability_chosen(0)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the pump waits for its mana")
	assert_eq(_live_spends(), [_row(B), _row(R)] as Array[int],
		"each color the pool holds aside for it")
	screen._on_mana_menu_chosen(_row(R))
	assert_eq(screen.game.stack.size(), 1, "one red from the menu paid the firebreathing")
	assert_eq(_pool().total_of(R), 1)
	assert_eq(_pool().total_of(B), 1, "the black was never given")
	assert_eq(_live_spends(), [] as Array[int], "the payment is done: grey again")


func test_an_x_spell_paid_by_hand_spends_through_the_menu() -> void:
	Settings.set_value(KEY, true)
	await _open()
	_main_phase()
	var mountain := _put("Mountain")
	var victim := _put("Grizzly Bears", 1)
	screen.game.recalculate()
	_pool().add(R, 3)
	var disintegrate := _hand("Disintegrate")
	screen._refresh()
	screen._on_card_clicked(disintegrate)
	assert_not_null(screen._x_dialog)
	if screen._x_dialog == null:
		return
	screen._x_spin.value = 2
	screen._on_x_confirmed()
	screen._on_card_clicked(victim)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_eq(_live_spends(), [_row(R)] as Array[int])
	screen._on_mana_menu_chosen(_row(R))
	assert_eq(screen._prompt_label.text, "CASTING: Disintegrate, Tap {2}",
		"the red goes to the red pip first")
	screen._on_mana_menu_chosen(_row(R))
	assert_eq(screen._prompt_label.text, "CASTING: Disintegrate, Tap {1}")
	screen._on_card_clicked(mountain)
	assert_eq(screen.game.stack.size(), 1, "X = 2: two red from the menu and the Mountain")
	if screen.game.stack.size() == 1:
		assert_eq(screen.game.stack[0].x_value, 2)


func test_a_hotseats_second_seat_spends_from_its_own_pool() -> void:
	Settings.set_value(KEY, true)
	await _open(true)
	_main_phase(1)
	_pool(1).add(B, 3)
	_pool(0).add(B, 2)
	_put("Island", 1)
	var specter := _hand("Hypnotic Specter", 1)
	screen._refresh()
	screen._on_card_clicked(specter)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the second seat's cast waits for its mana")
	assert_eq(_live_spends(1), [_row(B)] as Array[int], "its own column offers its black")
	assert_eq(_live_spends(0), [] as Array[int], "the other seat's column offers nothing")
	screen._mana_menu.set_meta("pid", 1)
	screen._on_mana_menu_chosen(_row(B))
	assert_eq(screen._prompt_label.text, "CASTING: Hypnotic Specter, Tap {1}{B}")
	assert_eq(_pool(0).total_of(B), 2, "the first seat's pool is untouched")
