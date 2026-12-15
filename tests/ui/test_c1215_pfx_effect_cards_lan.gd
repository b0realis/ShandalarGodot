extends GameTest
## THE EFFECT CARDS AT A LAN TABLE AND AT A HOTSEAT ONE (campaign
## 2026-12-15, pfx — `Show invisible effects`). A guest's screen is the
## real duel screen over a projection that runs no rules: it draws the
## effect cards from the notes its view carried
## (tests/unit/test_c1215_pfx_effect_wire.gd pins the wire). Both seats of
## a LAN table and both players of a hotseat table see the same cards; a
## guest's switch is the guest's own.

var referee: SgPracticeMatch
var revision := 1
var _saved: Variant = null


func before_each() -> void:
	super.before_each()
	_saved = Settings.get_value(EffectCards.TOGGLE, null) if Settings.has_value(EffectCards.TOGGLE) else null
	Settings.set_value(EffectCards.TOGGLE, false)
	g.rules.set_preset("modern")
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())


func after_each() -> void:
	if _saved == null:
		Settings.clear_value(EffectCards.TOGGLE)
	else:
		Settings.set_value(EffectCards.TOGGLE, _saved)
	referee = null
	super.after_each()


func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "Friendly duel", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _screen(seat := 0) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.present(_room(seat), true, false)
	return screen


func _pump() -> void:
	for i in 8:
		await get_tree().process_frame


func _local(screen: SgDuelView, card: CardInstance) -> CardInstance:
	return screen.game.find_instance(screen.projection.local_id(referee._handle(int(screen._room.seat), card)))


func _effect_cards(root: Node) -> Array:
	var out: Array = []
	for card in root.find_children("*", "MiniCard", true, false):
		if not card.is_queued_for_deletion() and card.instance != null \
				and EffectCards.is_effect(card.instance.data):
			out.append(card)
	return out


func _titles(cards: Array) -> Array:
	var out: Array = []
	for card in cards:
		out.append(card.instance.data.card_name)
	out.sort()
	return out


## A Giant Growth on seat 0's Bears, a shield on its Skeletons, and seat
## 1's Rukh Egg cracked: three effect cards, one of them with no permanent
## under it.
func _make_effects() -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	var bear := put_battlefield(0, "Grizzly Bears")
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	var egg := put_battlefield(1, "Rukh Egg")
	for color in Mtg.WUBRG:
		add_mana(0, color, 3)
	assert_ok(g.cast_spell(0, give_hand(0, "Giant Growth"), [TargetRef.card(bear)]))
	resolve_stack()
	assert_ok(g.activate_ability(0, skeletons, 0))
	resolve_stack()
	assert_ok(g.cast_spell(0, give_hand(0, "Lightning Bolt"), [TargetRef.card(egg)]))
	resolve_stack()
	g.players[0].mana_pool.clear()
	return [bear, skeletons, egg]


func test_both_seats_of_a_lan_table_see_the_effect_cards() -> void:
	var made := _make_effects()
	Settings.set_value(EffectCards.TOGGLE, true)
	for seat in 2:
		var screen := _screen(seat)
		await _pump()
		assert_eq(_titles(_effect_cards(screen)), ["PowerUp Effect", "Regeneration Effect", "Rukh Egg"],
			"seat %d" % seat)
		var host := _local(screen, made[0])
		assert_eq(screen._fan_steps(host), 1, "seat %d fans the Bears' effect card" % seat)
		var card: MiniCard = null
		for one in _effect_cards(screen):
			if one.instance.data.card_name == "PowerUp Effect":
				card = one
		assert_eq(card.instance.data.oracle_text, "Grizzly Bears gains +3/+3 until end of turn.")
		assert_eq(EffectCards.source_of(card.instance.data), "Giant Growth")
		# The waiting bird stands in its controller's territory: the egg's
		# seat, which is the lower one at that seat's own screen.
		var egg_seat := 0 if seat == 1 else 1
		assert_eq(screen._effect_layer.cards_of(egg_seat).size(), 1, "seat %d" % seat)
		assert_eq(screen._effect_layer.cards_of(1 - egg_seat).size(), 0)
		card.mouse_entered.emit()
		assert_eq(screen._card_preview._type_label.text, "Effect — Giant Growth")
		screen._card_preview.show_back()


func test_a_guest_with_the_switch_off_sees_todays_table() -> void:
	_make_effects()
	var screen := _screen(1)
	await _pump()
	assert_eq(_effect_cards(screen).size(), 0, "the switch is the guest's own, and off")
	assert_eq(screen._effect_layer.get_child_count(), 0)
	Settings.set_value(EffectCards.TOGGLE, true)
	screen._refresh()
	await _pump()
	assert_eq(_effect_cards(screen).size(), 3, "on, from the notes the view already carried")


func test_the_cards_leave_a_guests_table_with_the_effects() -> void:
	_make_effects()
	Settings.set_value(EffectCards.TOGGLE, true)
	var screen := _screen(1)
	await _pump()
	assert_eq(_effect_cards(screen).size(), 3)
	g.set_agent(0, DecisionAgent.new())
	g.set_agent(1, DecisionAgent.new())
	g.interactive_choices = false
	advance_to_next_turn()
	revision += 1
	screen.present(_room(1), true, false)
	await _pump()
	assert_eq(_effect_cards(screen).size(), 0, "the next view carries none")


func test_a_hotseat_table_shows_both_players_the_same_cards() -> void:
	# One table, two players at it: nothing about an effect card is a
	# seat's secret.
	Settings.set_value(EffectCards.TOGGLE, true)
	var config := DuelConfig.hotseat_default()
	config.rng_seed = 61215
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 800)
	await _pump()
	var hot: MtgGame = screen.game
	var next := 96800
	var made: Array = []
	for pid in 2:
		var inst := CardInstance.new(CardRegistry.get_card("Grizzly Bears"), next + pid, pid)
		hot._instances[inst.id] = inst
		hot._put_on_battlefield(inst, pid)
		hot.continuous.add_until_eot_pump(inst.id, 3, 3)
		made.append(inst)
	hot.recalculate()
	screen._refresh()
	await _pump()
	var seen := _effect_cards(screen)
	assert_eq(seen.size(), 2, "one behind each player's Bears")
	for pid in 2:
		assert_eq(screen._fan_steps(made[pid]), 1, "seat %d" % pid)
