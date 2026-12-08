extends GutTest
## THE 28 DUNGEON TREASURES ARE NOT OFFERED OUTSIDE THE DUNGEONS BY DEFAULT
## (the owner's question, the GitHub issues round of 2026-12-08): the cards
## of [constant ShandalarWorld.DUNGEON_CARDS] stand on none of the lists a
## hero buys, trades, is given or picks from outside a dungeon — the
## traders (a town's, the Nomad's Bazaar, the Diamond Mine, the quest's
## reward), a town's shop, a won duel's cards, a lair's treasure card and
## its rare, a castle's picks, a creature's stake (a meeting's and a ruled
## town's), "a spell from my deck?", the starting deck — in a default
## adventure and in one with every card pack the suite can turn on (the
## packs switched once, as the economy tests switch them). With Campaign
## Settings' "All cards offered by traders" on, the paid traders may offer
## them; the quest's free reward still never does.
## Not covered here, as the round's report says: a lair's "rare of any kind"
## ([method LairEvent.rare_of_any_kind]) and the Tusk Guardian's won card
## (Ivory Tower), which give a treasure by 1997's own tables.

## The every-pack campaign: Pack 1 is never a campaign pack.
const CAMPAIGN_PACKS: Array[String] = ["pack-2", "pack-3", "pack-4", "pack-5", "pack-6", "pack-7",
	"pack-8", "pack-9", "pack-10"]
## Dice: this many seeds for each draw.
const SEEDS := 40

var _packs: Array[String] = []


func before_each() -> void:
	_packs = Settings.enabled_card_packs().duplicate()
	AdventureSetup.forget()


func after_each() -> void:
	_switch(_packs)
	AdventureSetup.forget()
	CardValue.forget()
	CardShop.forget()
	CardTrade.forget()
	LairEvent.forget()
	AdventurePacks.forget()


## Exactly the packs [param on] switched on in Options › Card Packs, in one
## rebuild of the card pool.
func _switch(on: Array) -> void:
	var off: Array[String] = []
	var wanted: Array[String] = []
	for id in CardPacks.available_ids():
		if CardPacks.is_enabled(id) and not id in on:
			off.append(id)
		elif not CardPacks.is_enabled(id) and id in on:
			wanted.append(id)
	if not off.is_empty():
		CardPacks.set_enabled_many(off, false)
	if not wanted.is_empty():
		CardPacks.set_enabled_many(wanted, true)


func _treasures() -> Dictionary:
	var out := {}
	for row in ShandalarWorld.DUNGEON_CARDS:
		out[String(row[1])] = true
	return out


## A hero who chose [param selected] on the Embark, on seed [param seed_text].
func _hero(selected: Array, seed_text := "48271") -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.seed_text = seed_text
	var ids: Array[String] = []
	ids.assign(selected)
	setup.packs = ids
	var versions := {}
	for id in ids:
		versions[id] = "1"
	var record := setup.resolve(versions)
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


## The treasures among [param names] (an Array of names or of `{name}` rows).
func _found(names: Array) -> Array[String]:
	var treasures := _treasures()
	var out: Array[String] = []
	for entry in names:
		var card_name := String((entry as Dictionary).get("name", "")) if entry is Dictionary else String(entry)
		if treasures.has(card_name) and not card_name in out:
			out.append(card_name)
	return out


## The towns and cities of [param player]'s world, a few.
func _towns(player: AdventurePlayer, most := 4) -> Array[int]:
	var out: Array[int] = []
	for slot in player.world.sites.size():
		var kind := int(player.world.sites[slot]["type"])
		if (kind == ShandalarWorld.TOWN or kind == ShandalarWorld.CITY) and out.size() < most:
			out.append(slot)
	return out


## EVERY ROAD OUTSIDE A DUNGEON for [param player] ([param label] the
## campaign's): none gives a treasure.
func _no_road_gives_one(player: AdventurePlayer, label: String) -> void:
	assert_false(player.all_trader_cards, "control: the default campaign settings (%s)" % label)
	assert_eq(_treasures().size(), 28, "control: the 28 treasures")
	for card_name in _treasures():
		assert_true(CardRegistry.has_card(String(card_name)), "control: %s known" % card_name)
	# The traders: their whole lists.
	for way in [CardTrade.TOWN, CardTrade.BAZAAR, CardTrade.MINE, CardTrade.REWARD]:
		var rows := CardTrade.for_trader(player, way)
		assert_gt(rows.size(), 500, "control: the %s's list (%s)" % [way, label])
		assert_eq(_found(rows), [] as Array[String], "the %s's list (%s)" % [way, label])
	assert_eq(_found(CardTrade.catalogue()), [] as Array[String], "the trades' catalogue (%s)" % label)
	for rows in AdventurePacks.pools(player):
		assert_eq(_found(rows), [] as Array[String], "a pack's cards (%s)" % label)
	for rows in AdventurePacks.pools(player, true):
		assert_eq(_found(rows), [] as Array[String], "a pack's shelves (%s)" % label)
	# A castle's three picks, every wizard's colour.
	for color in range(1, 6):
		var picks := CastleWin.offered(player, [], color)
		assert_gt(picks.size(), 50, "control: the castle's picks, colour %d (%s)" % [color, label])
		assert_eq(_found(picks), [] as Array[String], "a castle's picks, colour %d (%s)" % [color, label])
	# A town's shop: its stock, and its draws over many dice.
	assert_eq(_found(CardShop.stock()), [] as Array[String], "the shops' stock (%s)" % label)
	var shop: Array[String] = []
	var towns := _towns(player)
	assert_false(towns.is_empty(), "control: a town (%s)" % label)
	for slot in towns:
		var rules := CardShop._draw_rules(player, slot)
		for seed in SEEDS:
			var dice := MsvcRandom.new(1000 + seed * 7919)
			for place in 6:
				shop.append(CardShop._draw(place, false, dice, rules))
		shop.append_array(CardShop.offers(player, slot))
	assert_gt(shop.size(), 100, "control: the shops drew (%s)" % label)
	assert_eq(_found(shop), [] as Array[String], "a shop's cards (%s)" % label)
	# A duel won: the cards of the spoils, every creature, every colour.
	var won: Array[String] = []
	for row in range(1, CreatureBook.size()):
		for seed in 4:
			var meeting := {"row": row, "color": 1 + (row + seed) % 5}
			won.append_array(DuelSpoils.reward_cards(player, meeting, MsvcRandom.new(row * 131 + seed)))
	for seed in SEEDS:
		won.append_array(DuelSpoils.reward_cards(player, {"row": 10, "color": 1 + seed % 5},
			MsvcRandom.new(seed * 977 + 5)))
	assert_gt(won.size(), 100, "control: duels' cards drawn (%s)" % label)
	assert_eq(_found(won), [] as Array[String], "a won duel's cards (%s)" % label)
	# The creatures' stakes and "a spell from my deck?".
	var staked: Array[String] = []
	var tribute: Array = []
	for row in range(1, CreatureBook.size()):
		for seed in 6:
			staked.append(CreatureDeck.ante_draw(row, MsvcRandom.new(row * 37 + seed)))
			staked.append(RuledTowns.creature_stake(row, MsvcRandom.new(row * 53 + seed)))
		tribute.append_array(CreatureMeeting.spell_choices({"row": row}).keys())
	assert_eq(_found(staked), [] as Array[String], "a creature's stake (%s)" % label)
	assert_eq(_found(tribute), [] as Array[String], "a spell from a creature's deck (%s)" % label)
	# A lair's treasure card and its rare.
	var lair: Array[String] = []
	for color in range(0, 6):
		for seed in SEEDS:
			lair.append(LairEvent._treasure(MsvcRandom.new(seed * 31 + color), color, {}, player))
			lair.append(LairEvent._lair_rare(player, MsvcRandom.new(seed * 17 + color), color))
	assert_eq(_found(lair), [] as Array[String], "a lair's treasure card and rare (%s)" % label)
	# The starting deck, every colour and difficulty.
	var dealt: Array[String] = []
	for color in AdventurePlayer.COLORS:
		for difficulty in 4:
			for seed in 3:
				dealt.append_array(StarterDeck.deal(color, difficulty, MsvcRandom.new(seed * 101 + difficulty)))
	assert_gt(dealt.size(), 100, "control: starting decks dealt (%s)" % label)
	assert_eq(_found(dealt), [] as Array[String], "a starting deck (%s)" % label)


func test_a_default_adventure_offers_no_treasure_outside_the_dungeons() -> void:
	_switch([])
	for seed_text in ["48271", "12345", "90210"]:
		_no_road_gives_one(_hero([], seed_text), "no packs, seed %s" % seed_text)


func test_with_every_campaign_pack_still_none() -> void:
	var ids: Array[String] = []
	for id in CAMPAIGN_PACKS:
		if CardPacks.has_pack(id):
			ids.append(id)
	assert_eq(ids.size(), CAMPAIGN_PACKS.size(), "control: the suite's packs are all there")
	_switch(ids)
	var player := _hero(ids)
	assert_eq(AdventurePacks.campaign_packs(player).size() > 0, true, "control: the campaign has packs")
	assert_gt(CardTrade.for_trader(player, CardTrade.BAZAAR).size(), 3000, "control: every pack's cards")
	_no_road_gives_one(player, "every pack")


func test_all_trader_cards_opens_the_paid_traders_and_never_the_reward() -> void:
	_switch([])
	var player := _hero([])
	player.all_trader_cards = true
	for way in [CardTrade.TOWN, CardTrade.BAZAAR, CardTrade.MINE]:
		var offered := _found(CardTrade.for_trader(player, way))
		assert_eq(offered.size(), 28, "the %s may offer every treasure" % way)
	assert_eq(_found(CardTrade.for_trader(player, CardTrade.REWARD)), [] as Array[String],
		"the quest's free reward never")
	for color in range(1, 6):
		assert_eq(_found(CastleWin.offered(player, [], color)), [] as Array[String],
			"a castle's picks never (colour %d)" % color)
	# The trader's own refusal follows the list: a treasure asked of the
	# reward is not given.
	var asked := CardTrade.offer(player, "Black Lotus", CardTrade.REWARD)
	var before := player.cards.size()
	assert_false(bool(CardTrade.pay(player, asked, CardTrade.REWARD)["traded"]), "no Black Lotus as a reward")
	assert_eq(player.cards.size(), before)
