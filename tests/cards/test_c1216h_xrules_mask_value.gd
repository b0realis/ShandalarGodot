extends GameTest
## Bug campaign 2026-12-16 (xrules, hrules-1) — A FACE-DOWN PERMANENT'S
## MANA VALUE IS 0 (CR 708.2). Ten cards read the printed cost of the card
## under an Illusionary Mask: Subdue made a masked "2/2" a 2/8 when a Craw
## Wurm hid under it, which told the table what the mask held; Sacrifice
## paid six black mana for it. They read [method MtgGame.mana_value_of]
## now, which is 0 for a face-down permanent on the battlefield.
##
## Every case runs under two hidden cards (Craw Wurm, mana value 6, and
## Llanowar Elves, 1) and must come out the same — the mana value 0 — and
## an open creature still gives its printed value (the control).

const BIG := "Craw Wurm"
const SMALL := "Llanowar Elves"
const PACKS := ["pack-3", "pack-5"]   # Ice Age (Whistle, Burnt Offering), Alliances (Surge)


func before_all() -> void:
	for id in PACKS:
		CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	g = null
	for id in PACKS:
		CardPacks.set_enabled(id, false)


func _mask(pid: int, secret: String) -> CardInstance:
	var c := give_hand(pid, secret)
	g.put_from_hand_face_down(c, pid)
	assert_true(c.face_down, "precondition: masked")
	c.summoning_sick = false
	return c


func _all_mana(pid: int, n := 8) -> void:
	for c in [Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B, Mtg.ManaColor.R, Mtg.ManaColor.G]:
		add_mana(pid, c, n)


# ------------------------------------------------- pumps by the mana value --

## Seat 0 casts [param spell] at seat [param seat]'s masked [param secret]
## (or at an open one with [param open]); the creature's P/T after it.
func _pump(spell: String, seat: int, secret: String, open := false) -> String:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var m: CardInstance = put_battlefield(seat, secret) if open else _mask(seat, secret)
	var s := give_hand(0, spell)
	give_hand(0, "Shivan Dragon")   # Surge of Strength's red card to discard
	_all_mana(0)
	assert_ok(g.cast_spell(0, s, [TargetRef.card(m)]))
	resolve_stack()
	assert_eq(m.face_down, not open, "the mask stays down")
	return "%d/%d" % [m.cur_power, m.cur_toughness]


func test_subdue_great_defender_and_surge_give_a_mask_nothing() -> void:
	for seat in [1, 0]:
		for secret in [BIG, SMALL]:
			assert_eq(_pump("Subdue", seat, secret), "2/2", "Subdue on a masked %s" % secret)
			assert_eq(_pump("Great Defender", seat, secret), "2/2", "Great Defender on a masked %s" % secret)
			assert_eq(_pump("Surge of Strength", seat, secret), "2/2", "Surge of Strength on a masked %s" % secret)


func test_an_open_creature_still_gives_its_printed_value() -> void:
	assert_eq(_pump("Subdue", 1, BIG, true), "6/10")
	assert_eq(_pump("Great Defender", 1, BIG, true), "6/10")
	assert_eq(_pump("Surge of Strength", 0, SMALL, true), "2/1")


func test_subdues_log_line_does_not_count_the_hidden_cost() -> void:
	for secret in [BIG, SMALL]:
		var lines: Array = []
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var m := _mask(1, secret)
		g.log_appended.connect(func(line: String, _meta: Dictionary) -> void: lines.append(line))
		var s := give_hand(0, "Subdue")
		add_mana(0, Mtg.ManaColor.G)
		assert_ok(g.cast_spell(0, s, [TargetRef.card(m)]))
		resolve_stack()
		var told := lines.filter(func(t): return String(t).contains("subdues"))
		assert_eq(told.size(), 1)
		assert_string_contains(String(told[0]), "(+0/+0, no combat damage)")


# ------------------------------------------- the artifacts' abilities --

## Seat 0's [param card_name] at its own masked [param secret]; the mask's
## P/T and counters after it.
func _own_ability(card_name: String, secret: String) -> String:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var m := _mask(0, secret)
	var src := put_battlefield(0, card_name)
	_all_mana(0)
	assert_ok(g.activate_ability(0, src, 0, [TargetRef.card(m)]))
	resolve_stack()
	assert_true(m.face_down, "the mask stays down")
	return "%d/%d %s" % [m.cur_power, m.cur_toughness, str(m.counters)]


func test_kry_shield_and_living_armor_give_a_mask_nothing() -> void:
	for secret in [BIG, SMALL]:
		assert_eq(_own_ability("Kry Shield", secret), "2/2 {  }", "Kry Shield on a masked %s" % secret)
		assert_eq(_own_ability("Living Armor", secret), "2/2 {  }", "Living Armor on a masked %s" % secret)


## Seat 1 whistles at seat 0's masked [param secret] in seat 0's first main
## phase; what seat 0 paid to ignore it (X is the creature's mana value).
func _whistle(secret: String) -> int:
	before_each()
	var m := _mask(0, secret)
	var whistle := put_battlefield(1, "Arcum's Whistle")
	advance_to_next_turn()
	advance_to_next_turn()   # seat 0's turn: controlled since it began
	assert_eq(g.active_player, 0)
	add_mana(0, Mtg.ManaColor.G, 8)
	assert_ok(g.pass_priority(0))
	add_mana(1, Mtg.ManaColor.C, 3)
	assert_ok(g.activate_ability(1, whistle, 0, [TargetRef.card(m)]))
	resolve_stack()
	assert_true(m.face_down, "the mask stays down")
	assert_false(m.must_attack_this_turn, "the ransom was paid")
	return 8 - g.players[0].mana_pool.amount_of(Mtg.ManaColor.G)


func test_arcums_whistle_asks_a_mask_for_nothing() -> void:
	assert_eq(_whistle(BIG), 0, "the ransom of a masked Craw Wurm")
	assert_eq(_whistle(SMALL), 0, "the ransom of a masked Llanowar Elves")


# ---------------------------------------------------------------- Juxtapose --

func _juxtapose(secret: String) -> String:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Grizzly Bears")           # mana value 2
	var ogre := put_battlefield(1, "Gray Ogre")   # mana value 3
	var m := _mask(1, secret)                     # mana value 0
	var j := give_hand(0, "Juxtapose")
	_all_mana(0)
	assert_ok(g.cast_spell(0, j, [TargetRef.player(1)]))
	resolve_stack()
	return "the mask" if m.controller_id == 0 else ("Gray Ogre" if ogre.controller_id == 0 else "nothing")


func test_juxtapose_ranks_a_mask_at_zero() -> void:
	assert_eq(_juxtapose(BIG), "Gray Ogre", "a masked Craw Wurm")
	assert_eq(_juxtapose(SMALL), "Gray Ogre", "a masked Llanowar Elves")


# ------------------------------------------- the sacrifice-as-a-cost spells --

## Seat 0 casts [param spell], eating its own masked [param secret] (its
## only creature); the mana it made.
func _eat(spell: String, secret: String) -> int:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var m := _mask(0, secret)
	var s := give_hand(0, spell)
	add_mana(0, Mtg.ManaColor.G if spell == "Metamorphosis" else Mtg.ManaColor.B)
	assert_ok(g.cast_spell(0, s))
	assert_eq(m.zone, Mtg.Zone.GRAVEYARD, "the cost ate the mask")
	resolve_stack()
	var pool := g.players[0].mana_pool
	return pool.restricted_total("creature") if spell == "Metamorphosis" \
		else pool.amount_of(Mtg.ManaColor.B) + pool.amount_of(Mtg.ManaColor.R)


func test_a_sacrificed_mask_is_worth_zero() -> void:
	for secret in [BIG, SMALL]:
		assert_eq(_eat("Sacrifice", secret), 0, "Sacrifice of a masked %s" % secret)
		assert_eq(_eat("Burnt Offering", secret), 0, "Burnt Offering of a masked %s" % secret)
		assert_eq(_eat("Metamorphosis", secret), 1, "Metamorphosis of a masked %s: 1 plus 0" % secret)


func test_a_sacrificed_open_creature_keeps_its_printed_value() -> void:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var wurm := put_battlefield(0, BIG)
	var s := give_hand(0, "Sacrifice")
	add_mana(0, Mtg.ManaColor.B)
	assert_ok(g.cast_spell(0, s))
	assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD)
	resolve_stack()
	assert_eq(g.players[0].mana_pool.amount_of(Mtg.ManaColor.B), 6)


# ------------------------------------------------------------- the helper --

func test_the_helper_reads_zero_only_for_a_face_down_permanent() -> void:
	assert_eq(g.mana_value_of(null), 0)
	var open := put_battlefield(1, BIG)
	assert_eq(g.mana_value_of(open), 6, "an open creature: its printed value")
	var m := _mask(1, BIG)
	assert_eq(g.mana_value_of(m), 0, "face down on the battlefield (CR 708.2)")
	g.destroy(m)
	assert_eq(m.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.mana_value_of(m), 6, "face up in the graveyard: the card's own")
	assert_eq(g.mana_value_of(give_hand(0, "Llanowar Elves")), 1, "a card in a hand")
