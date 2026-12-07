extends GutTest
## THE VERDICTS KEPT FOR WHAT THEY READ (the smoothness campaign of
## 2026-12-07, F4): every tick in the Handicap window made a new dictionary
## of handicaps, and [method Handicaps.refusal] kept its verdicts for one
## dictionary — so each tick judged every card again (15-25 ms with all ten
## packs), even At most 60 cards, One copy, No mulligans and the Bazaar's
## one card, which change no card's verdict. The verdicts are now kept for
## the parts of the handicaps a verdict reads: those four cost no judgement,
## and a handicap ticked back finds its verdicts kept. Every verdict is still
## the one a fresh judgement gives.

const DECK_FLAGS: Array[String] = [Handicaps.MOST_60, Handicaps.ONE_COPY, Handicaps.NO_MULLIGANS,
	Handicaps.BAZAAR_ONE]
const SAMPLE: Array[String] = ["Serra Angel", "Shivan Dragon", "Black Lotus", "Dark Ritual",
	"Hypnotic Specter", "Contract from Below", "Llanowar Elves", "Lightning Bolt", "Sol Ring",
	"City of Brass", "Mountain", "Forest", "Mox Ruby", "Juggernaut", "Wrath of God"]


func before_each() -> void:
	CardRegistry.ensure_loaded()


func _with(base: Dictionary, key: String) -> Dictionary:
	var now := base.duplicate(true)
	now[key] = true
	return Handicaps.cleaned(now)


func test_a_deck_or_duel_flag_judges_no_card_again() -> void:
	var base := Handicaps.cleaned({Handicaps.PAUPER: true, Handicaps.COLORS: "red"})
	var counted := Handicaps.allowed_count(base, [])
	Handicaps.refusal(base, "Serra Angel")
	var table: Dictionary = Handicaps._verdicts
	assert_true(table.has("Serra Angel"), "the card judged")
	for key in DECK_FLAGS:
		var ticked := _with(base, key)
		assert_false(is_same(ticked, base))
		assert_eq(Handicaps.allowed_count(ticked, []), counted, key)
		Handicaps.refusal(ticked, "Serra Angel")
		assert_true(is_same(Handicaps._verdicts, table), "%s: the verdicts kept, no card judged again" % key)


func test_a_handicap_ticked_back_finds_its_verdicts() -> void:
	var base := Handicaps.cleaned({Handicaps.COLORS: "green"})
	var counted := Handicaps.allowed_count(base, [])
	Handicaps.refusal(base, "Serra Angel")
	var table: Dictionary = Handicaps._verdicts
	var ticked := _with(base, Handicaps.NO_POWER_NINE)
	Handicaps.allowed_count(ticked, [])
	Handicaps.refusal(ticked, "Serra Angel")
	assert_false(is_same(Handicaps._verdicts, table), "a handicap that bars cards: verdicts of its own")
	var back := Handicaps.cleaned(base.duplicate(true))
	assert_eq(Handicaps.allowed_count(back, []), counted)
	Handicaps.refusal(back, "Serra Angel")
	assert_true(is_same(Handicaps._verdicts, table), "ticked back: the verdicts kept")


func test_every_verdict_is_a_fresh_judgement() -> void:
	var cases: Array[Dictionary] = [
		{},
		{Handicaps.PAUPER: true},
		{Handicaps.PEASANT: true, Handicaps.NO_ANTE_CARDS: true},
		{Handicaps.COLORS: "red", Handicaps.MOST_60: true},
		{Handicaps.COLORS: Handicaps.COLORLESS, Handicaps.ONE_COPY: true},
		{Handicaps.NO_POWER_NINE: true, Handicaps.NO_DARK_RITUAL: true},
		{Handicaps.NO_HYPNOTIC_SPECTER: true, Handicaps.NO_MULLIGANS: true},
		{Handicaps.EXCLUDED: ["Serra Angel", "Lightning Bolt"]},
		{Handicaps.EXCLUDED: ["Shivan Dragon"], Handicaps.BAZAAR_ONE: true},
		{Handicaps.EXCLUDED: ["Shivan Dragon", "Sol Ring"]},
		{Handicaps.PAUPER: true, Handicaps.COLORS: "blue", Handicaps.EXCLUDED: ["Juggernaut"]},
	]
	# Twice round, each case a new dictionary every time, in an order that
	# leaves and comes back to each key.
	for round in 2:
		for raw in cases:
			var handicaps := Handicaps.cleaned(raw)
			for card_name in SAMPLE:
				assert_eq(Handicaps.refusal(handicaps, card_name), Handicaps._judged(handicaps, card_name) if not handicaps.is_empty() else "",
					"%s under %s" % [card_name, handicaps])
	# The list read: a card barred, then allowed again.
	var barred := Handicaps.cleaned({Handicaps.EXCLUDED: ["Serra Angel"]})
	assert_ne(Handicaps.refusal(barred, "Serra Angel"), "")
	var other := Handicaps.cleaned({Handicaps.EXCLUDED: ["Shivan Dragon"]})
	assert_eq(Handicaps.refusal(other, "Serra Angel"), "", "another list: allowed")
	assert_ne(Handicaps.refusal(other, "Shivan Dragon"), "")


func test_the_count_follows_the_verdicts() -> void:
	var packs: Array = []
	var all := Handicaps.allowed_count({}, packs)
	assert_eq(all.x, all.y, "none: every card")
	var red := Handicaps.cleaned({Handicaps.COLORS: "red"})
	var counted := Handicaps.allowed_count(red, packs)
	var by_hand := 0
	var known := 0
	for row in Handicaps.pickable(packs):
		var card_name := String(row["name"])
		if not CardRegistry.has_card(card_name):
			continue
		known += 1
		if Handicaps._judged(red, card_name) == "":
			by_hand += 1
	assert_eq(counted, Vector2i(by_hand, known))
	var barred := Handicaps.cleaned({Handicaps.COLORS: "red", Handicaps.EXCLUDED: ["Lightning Bolt"]})
	assert_eq(Handicaps.allowed_count(barred, packs), Vector2i(by_hand - 1, known), "one red card more barred")
	assert_eq(Handicaps.allowed_count(_with(red, Handicaps.MOST_60), packs), counted, "At most 60: the same count")
