extends GameTest
## "THE SAME NAME AS THAT CREATURE" OFF A FACE-DOWN CREATURE (robustness
## campaign 2026-12-16, rengine-1).
##
## A face-down permanent has no name (CR 708.2), and "that creature" is the
## creature as it last existed on the battlefield (CR 608.2h), so no card
## shares a name with an Illusionary Mask creature — the rule Mask of the
## Mimic already followed (`sth/_costs.gd` MimicSearch: "a face-down creature
## has no name, so no card can be found"). Eradicate read the masked card's
## real name and exiled every copy from its controller's hand and library;
## Remembrance read it once the creature lay face up in the graveyard and
## fetched a copy. The DIES event now says the creature died face down.

const PACKS := ["pack-10"]


func before_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, false)


func before_each() -> void:
	super()
	g.rules.set_preset("modern")
	advance_to_step(Mtg.Step.MAIN1)


func _mask(pid: int, card_name: String) -> CardInstance:
	var inst := give_hand(pid, card_name)
	g.put_from_hand_face_down(inst, pid)
	inst.summoning_sick = false
	return inst


func _to_library(pid: int, card_name: String) -> void:
	var c := _make_instance(pid, card_name)
	c.zone = Mtg.Zone.LIBRARY
	g.players[pid].library.append(c)


func _count(list: Array, card_name: String) -> int:
	var n := 0
	for c in list:
		if (c as CardInstance).data.card_name == card_name: n += 1
	return n


func _logged(text: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(text): return true
	return false


## Seat 1: the creature on the table, one more in hand, two in the library;
## seat 0 casts Eradicate on it.
func _eradicate(masked: bool, secret := "Craw Wurm") -> void:
	var it := _mask(1, secret) if masked else put_battlefield(1, secret)
	give_hand(1, secret)
	for i in 2: _to_library(1, secret)
	var era := give_hand(0, "Eradicate")
	add_mana(0, Mtg.ManaColor.B, 2)
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.cast_spell(0, era, [TargetRef.card(it)]))
	resolve_stack()
	assert_eq(it.zone, Mtg.Zone.EXILE, "the target itself is exiled")


func test_eradicate_on_a_masked_creature_finds_no_copy() -> void:
	for secret in ["Craw Wurm", "Llanowar Elves"]:
		before_each()
		_eradicate(true, secret)
		var p := g.players[1]
		assert_eq(_count(p.exile, secret), 1, "%s: only the masked one is exiled" % secret)
		assert_eq(_count(p.hand, secret), 1, "%s: the copy in hand stays" % secret)
		assert_eq(_count(p.library, secret), 2, "%s: the copies in the library stay" % secret)
		assert_true(_logged("a face-down creature has no name, so no card can be found"),
			"%s: the log says why nothing was found" % secret)


func test_eradicate_on_an_open_creature_still_takes_every_copy() -> void:
	_eradicate(false)
	var p := g.players[1]
	assert_eq(_count(p.exile, "Craw Wurm"), 4, "control: the target and its three copies")
	assert_eq(_count(p.hand, "Craw Wurm"), 0)
	assert_eq(_count(p.library, "Craw Wurm"), 0)


## Destroyed without damage: damage would turn the Mask's creature face up
## before it died.
func _remembrance(masked: bool) -> CardInstance:
	put_battlefield(0, "Remembrance")
	var it := _mask(0, "Craw Wurm") if masked else put_battlefield(0, "Craw Wurm")
	_to_library(0, "Craw Wurm")
	var terror := give_hand(0, "Terror")
	add_mana(0, Mtg.ManaColor.B, 1)
	add_mana(0, Mtg.ManaColor.C, 1)
	assert_ok(g.cast_spell(0, terror, [TargetRef.card(it)]))
	resolve_stack()
	assert_eq(it.zone, Mtg.Zone.GRAVEYARD, "control: it died")
	return it


func test_remembrance_finds_nothing_for_a_masked_creature() -> void:
	var deaths: Array = []
	g.event_occurred.connect(func(e: GameEvent) -> void:
		if e.type == Mtg.EventType.DIES: deaths.append(e.data.duplicate()))
	_remembrance(true)
	assert_eq(_count(g.players[0].hand, "Craw Wurm"), 0, "no copy is fetched")
	assert_eq(_count(g.players[0].library, "Craw Wurm"), 1, "the copy stays in the library")
	assert_true(_logged("Remembrance: a face-down creature has no name, so no card can be found"))
	assert_eq(deaths.size(), 1)
	if deaths.size() == 1:
		assert_true(bool(deaths[0].get("face_down", false)), "the DIES event says it died face down")


func test_remembrance_still_fetches_for_an_open_creature() -> void:
	var deaths: Array = []
	g.event_occurred.connect(func(e: GameEvent) -> void:
		if e.type == Mtg.EventType.DIES: deaths.append(e.data.duplicate()))
	_remembrance(false)
	assert_eq(_count(g.players[0].hand, "Craw Wurm"), 1, "control: the copy is fetched")
	assert_eq(_count(g.players[0].library, "Craw Wurm"), 0)
	assert_eq(deaths.size(), 1)
	if deaths.size() == 1:
		assert_false(bool(deaths[0].get("face_down", false)), "an open creature died face up")
