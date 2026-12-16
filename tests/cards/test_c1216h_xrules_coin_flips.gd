extends GameTest
## Bug campaign 2026-12-16 (xrules, hrules-3) — ORCISH CAPTAIN'S AND GOBLIN
## KITES' FLIPS ARE COIN FLIPS TO THE TABLE (CR 705).
##
## Both drew their coin from the game's rng by themselves, so the table was
## never told: no COIN_FLIPPED event (the 1997 coin window, the short notice,
## a LAN seat's `coin` event), and the Captain's flip was not even logged.
## They flip through [method MtgGame.flip_coin] now, as every other card
## does: one event, one log line, and the result the card acts on is the
## flip the table saw.

var flips: Array = []
var lines: Array[String] = []


func before_all() -> void:
	CardPacks.set_enabled("pack-2", true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	g = null
	CardPacks.set_enabled("pack-2", false)


func before_each() -> void:
	super()
	flips.clear()
	lines.clear()
	g.event_occurred.connect(func(e: GameEvent) -> void:
		if e.type == Mtg.EventType.COIN_FLIPPED: flips.append(e.data))
	g.log_appended.connect(func(line: String, _meta: Dictionary) -> void: lines.append(line))


## The lines that tell a flip's result (not the activation or the stack's
## "Resolving:" line, which quote the card's own text).
func _flip_lines() -> Array:
	return lines.filter(func(t: String) -> bool:
		return t.ends_with("wins the flip") or t.ends_with("loses the flip"))


func _captain(seed: int) -> void:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var captain := put_battlefield(0, "Orcish Captain")
	var orc := put_battlefield(0, "Orcish Captain")   # a 1/1 Orc
	g.rng.seed = 1000 + seed
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.activate_ability(0, captain, 0, [TargetRef.card(orc)]))
	resolve_stack()
	assert_eq(flips.size(), 1, "one COIN_FLIPPED event")
	if flips.size() != 1: return
	assert_eq(int(flips[0].player), 0, "the activating player flips")
	var won := bool(flips[0].won)
	assert_eq(_flip_lines(), ["P0 flips a coin: %s" % ("wins the flip" if won else "loses the flip")])
	if won:
		assert_eq([orc.zone, orc.cur_power, orc.cur_toughness], [Mtg.Zone.BATTLEFIELD, 3, 1],
			"a won flip: +2/+0")
	else:
		assert_eq(orc.zone, Mtg.Zone.GRAVEYARD, "a lost flip: -0/-2 on a 1/1")


func test_orcish_captains_flip_is_told_to_the_table() -> void:
	for seed in 6:
		_captain(seed)


func _kites(seed: int) -> void:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var kites := put_battlefield(0, "Goblin Kites")
	var bears := put_battlefield(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.activate_ability(0, kites, 0, [TargetRef.card(bears)]))
	resolve_stack()
	assert_true(bears.has_keyword(Mtg.Keyword.FLYING))
	assert_eq(flips.size(), 0, "no flip until the end step")
	g.rng.seed = 2000 + seed
	advance_to_step(Mtg.Step.END)
	resolve_stack()
	assert_eq(flips.size(), 1, "one COIN_FLIPPED event")
	if flips.size() != 1: return
	assert_eq(int(flips[0].player), 0, "the Kites' controller flips")
	var won := bool(flips[0].won)
	assert_eq(_flip_lines(), ["P0 flips a coin: %s" % ("wins the flip" if won else "loses the flip")],
		"one line for the flip")
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD if won else Mtg.Zone.GRAVEYARD,
		"a lost flip sacrifices the creature")


func test_goblin_kites_flip_is_told_to_the_table() -> void:
	for seed in 6:
		_kites(seed)
