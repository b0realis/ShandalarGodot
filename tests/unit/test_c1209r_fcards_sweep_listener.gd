extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 e) — A "FROM ANYWHERE" LISTENER
## AMONG A SWEEP'S VICTIMS. "Whenever another card is put into a graveyard
## from anywhere" (Planar Void) is never a leaves-the-battlefield ability
## (CR 603.6c, its last sentence), so it does not look back in time
## (CR 603.10a): only the objects that exist immediately after the event
## check it (CR 603.10). A Planar Void destroyed in the same event as other
## cards hears none of them — whichever order the sweep moves its victims
## in. It used to hear the ones moved before it. A listener that stays hears
## every one, and a card's own graveyard trigger (Serra Avatar's shape) still
## hears its own arrival.

const GRAVE := Mtg.EventType.CARD_PUT_INTO_GRAVEYARD


static func _void() -> CardData:
	return CardData.new("Test Void", "{B}", Mtg.CardType.ENCHANTMENT) \
		.triggered(TriggeredAbility.new(GRAVE, _void_exile,
			"Whenever another card is put into a graveyard from anywhere, exile that card.",
			_another_card))


static func _another_card(_g: MtgGame, s: CardInstance, e: GameEvent) -> bool:
	return e.data.get("instance") != s


static func _void_exile(g: MtgGame, _s: CardInstance, e: GameEvent) -> void:
	var card: CardInstance = e.data["instance"]
	if card.zone == Mtg.Zone.GRAVEYARD and card.graveyard_entry == int(e.data["graveyard_entry"]):
		g.exile_from_graveyard(card)


static func _charm(card_name := "Test Charm") -> CardData:
	return CardData.new(card_name, "{W}", Mtg.CardType.ENCHANTMENT)


static func _avatar() -> CardData:
	return CardData.new("Test Avatar", "{4}{W}", Mtg.CardType.ENCHANTMENT) \
		.with_graveyard_trigger(TriggeredAbility.new(GRAVE, _avatar_home,
			"When this is put into a graveyard from anywhere, shuffle it into its owner's library.",
			_self_moved))


static func _self_moved(_g: MtgGame, s: CardInstance, e: GameEvent) -> bool:
	return e.data.get("instance") == s


static func _avatar_home(g: MtgGame, s: CardInstance, e: GameEvent) -> void:
	if s.zone != Mtg.Zone.GRAVEYARD or s.graveyard_entry != int(e.data["graveyard_entry"]):
		return
	g.return_from_graveyard_to_library_top(s)
	g.shuffle_library(s.owner_id)


func _destroy_together(victims: Array) -> void:
	g.depart_together(victims, func(i: CardInstance) -> void: g.destroy(i))


func test_a_void_moved_last_hears_none_of_its_sweep() -> void:
	var a := put_synthetic(0, _charm("Test Charm A"))
	var b := put_synthetic(1, _charm("Test Charm B"))
	var void_ := put_synthetic(0, _void())
	_destroy_together([a, b, void_])
	assert_eq(void_.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.stack.size(), 0, "gone in the same event: it hears nothing (CR 603.6c, 603.10)")
	resolve_stack()
	assert_eq(a.zone, Mtg.Zone.GRAVEYARD, "not exiled")
	assert_eq(b.zone, Mtg.Zone.GRAVEYARD, "not exiled")


func test_a_void_moved_first_hears_none_of_its_sweep() -> void:
	var void_ := put_synthetic(0, _void())
	var a := put_synthetic(0, _charm("Test Charm A"))
	var b := put_synthetic(1, _charm("Test Charm B"))
	_destroy_together([void_, a, b])
	assert_eq(g.stack.size(), 0, "the same answer whichever order")
	assert_eq(a.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(b.zone, Mtg.Zone.GRAVEYARD)


func test_tranquility_with_a_planar_void_among_its_victims() -> void:
	CardPacks.set_enabled("pack-10", true)
	CardRegistry.ensure_loaded()
	advance_to_step(Mtg.Step.MAIN1)
	var crusade := put_battlefield(1, "Crusade")
	var moon := put_battlefield(1, "Bad Moon")
	var void_ := put_battlefield(1, "Planar Void")   # entered last: moved last
	var calm := give_hand(0, "Tranquility")
	add_mana(0, Mtg.ManaColor.G)
	add_mana(0, Mtg.ManaColor.C, 2)
	g.priority_player = 0
	assert_ok(g.cast_spell(0, calm, []))
	resolve_stack()
	assert_eq(void_.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(crusade.zone, Mtg.Zone.GRAVEYARD, "the Void that went with it exiles nothing")
	assert_eq(moon.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(calm.zone, Mtg.Zone.GRAVEYARD, "Tranquility arrives after the Void has gone")
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func test_a_void_that_stays_hears_every_victim() -> void:
	put_synthetic(0, _void())
	var a := put_synthetic(0, _charm("Test Charm A"))
	var b := put_synthetic(1, _charm("Test Charm B"))
	_destroy_together([a, b])
	assert_eq(g.stack.size(), 2, "one trigger per card of the sweep")
	resolve_stack()
	assert_eq(a.zone, Mtg.Zone.EXILE)
	assert_eq(b.zone, Mtg.Zone.EXILE)


func test_a_victims_own_graveyard_trigger_still_hears_itself() -> void:
	var void_ := put_synthetic(0, _void())
	var avatar := put_synthetic(1, _avatar())
	_destroy_together([avatar, void_])
	assert_eq(g.stack.size(), 1, "the Avatar's own trigger; the Void heard nothing")
	resolve_stack()
	assert_eq(avatar.zone, Mtg.Zone.LIBRARY)
	assert_eq(void_.zone, Mtg.Zone.GRAVEYARD)


func test_each_victim_is_announced_once_after_every_departure() -> void:
	put_synthetic(0, _void())
	var a := put_synthetic(0, _charm("Test Charm A"))
	var b := put_synthetic(1, _charm("Test Charm B"))
	var order: Array = []
	g.event_occurred.connect(func(e: GameEvent) -> void:
		if e.type in [Mtg.EventType.LEAVES_BATTLEFIELD, GRAVE]:
			order.append([e.type, e.data.get("instance")]))
	_destroy_together([a, b])
	assert_eq(order, [[Mtg.EventType.LEAVES_BATTLEFIELD, a], [Mtg.EventType.LEAVES_BATTLEFIELD, b],
		[GRAVE, a], [GRAVE, b]], "the arrivals once the whole event is over")
