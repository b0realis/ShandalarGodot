extends GutTest
## A LAIR ENTERED WITH A BIG BAG (the smoothness campaign of 2026-12-07,
## smoothadv 5): [method LairEvent.begin] asked the card facts of every card
## of the bag for the Oasis's list — 16-20 ms with 3,000 distinct cards, at
## every lair. Whether a name is one the Oasis may take is kept now, so the
## next lair walks the bag with one look a card. The list, the dice and
## what the lair holds are the same.

var player: AdventurePlayer


func before_each() -> void:
	CardRegistry.ensure_loaded()
	LairEvent.forget()
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	var record := setup.resolve({})
	player = AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	var names: Array = CardRegistry.all_names()
	player.cards = []
	for i in 600:
		player.cards.append({"card": String(names[(i * 7) % names.size()]), "decks": []})
	player.cards.append({"card": "No Such Card Anywhere", "decks": []})


func after_each() -> void:
	CardValue.forget()
	CardShop.forget()
	LairEvent.forget()


## What [method LairEvent.begin] drew before the names were kept: the lair's
## rare, then the Oasis's card among the uncommon and rare ones, each card's
## facts read.
func _as_before(seed: int, lair: Dictionary) -> Dictionary:
	var dice := MsvcRandom.new(seed)
	var rare := LairEvent._lair_rare(player, dice, clampi(int(lair.get("color", 1)), 0, 5))
	var dear: Array[int] = []
	for i in player.cards.size():
		var card_name := String((player.cards[i] as Dictionary).get("card", ""))
		if CardRegistry.has_card(card_name) \
				and CardShop.shop_rarity(AdventurePacks.facts(player, card_name)) >= 2:
			dear.append(i)
	return {"lair_rare": rare, "oasis": dear[dice.below(dear.size())] if not dear.is_empty() else -1}


func _begin(seed: int, lair: Dictionary) -> Dictionary:
	player.dice = seed
	return LairEvent.begin(player, lair)


func test_the_same_lair_with_the_names_kept() -> void:
	for seed in [3, 17, 4242, 99991]:
		for color in [0, 2, 4]:
			var lair := {"slot": 1, "color": color}
			var expected := _as_before(seed, lair)
			var first := _begin(seed, lair)
			var dice_after := player.dice
			var again := _begin(seed, lair)
			assert_eq(int(first["oasis"]), int(expected["oasis"]), "the Oasis's card as before (%d, %d)" % [seed, color])
			assert_eq(String(first["lair_rare"]), String(expected["lair_rare"]))
			assert_eq(again, first, "the same lair from the same dice")
			assert_eq(player.dice, dice_after, "the dice drawn alike")


func test_the_next_lair_reads_no_card_s_facts() -> void:
	var lair := {"slot": 1, "color": 2}
	var read := LairEvent.dear_reads
	_begin(7, lair)
	var distinct := {}
	for entry in player.cards:
		distinct[String(entry["card"])] = true
	assert_eq(LairEvent.dear_reads - read, distinct.size(), "each name read once")
	read = LairEvent.dear_reads
	_begin(8, lair)
	_begin(9, lair)
	assert_eq(LairEvent.dear_reads, read, "kept: no name read again")
	player.cards.append({"card": "Serra Angel", "decks": []})
	_begin(10, lair)
	assert_lte(LairEvent.dear_reads - read, 1, "a card won: that name alone, if new")


func test_kept_names_are_read_again_when_what_they_rest_on_moves() -> void:
	var lair := {"slot": 1, "color": 2}
	_begin(7, lair)
	var read := LairEvent.dear_reads
	# The campaign's packs (Fifth Edition's rarity, [method AdventurePacks.fifth_printing]).
	player.packs = [{"id": FifthEditionPack.ID}]
	_begin(7, lair)
	assert_gt(LairEvent.dear_reads, read, "another campaign's packs: read again")
	assert_eq(int(_begin(7, lair)["oasis"]), int(_as_before(7, lair)["oasis"]), "and right for them")
	player.packs = []
	read = LairEvent.dear_reads
	_begin(7, lair)
	assert_gt(LairEvent.dear_reads, read, "back: read again")
	# The card pool.
	read = LairEvent.dear_reads
	CardRegistry.revision += 1
	_begin(7, lair)
	CardRegistry.revision -= 1
	assert_gt(LairEvent.dear_reads, read, "the pool moved: read again")
	# The skin's tables forgotten ([method SkinPack._forget_adventure_tables]).
	_begin(7, lair)
	read = LairEvent.dear_reads
	LairEvent.forget()
	_begin(7, lair)
	assert_gt(LairEvent.dear_reads, read, "forgotten: read again")
