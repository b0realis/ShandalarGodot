extends GutTest
## BRONZE TABLET IN THE ADVENTURE (players' reports, 2026-11-29: "Bronze
## Tablet does not work in the adventure"). A real map meeting's duel (its
## stakes make it a duel played for ante), the hero's Tablet on the
## creature's Mox: the creature's pilot was asked "Pay 10 life to keep Mox
## Pearl?" with the card's hint (more than 10 life) and paid, at 11 life
## down to 1, so the Tablet was buried and nothing changed hands. The Mox
## is exiled whatever it answers: the life bought only ownership after the
## duel, and a pilot keeps no collection. It now declines, on every rung.
## (A person asked the same question still answers it: [HumanAgent].)

var base: Dictionary
var player: AdventurePlayer


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Tablet Player"
	setup.color = "green"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "1129"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func before_each() -> void:
	player = AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(base)))
	player.monsters = []
	player.monster_timer = 4
	player.cards = []
	for card_name in ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
			"Llanowar Elves", "Llanowar Elves", "Llanowar Elves", "Llanowar Elves", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
			"Giant Growth", "Giant Growth", "Bronze Tablet", "Bronze Tablet"]:
		player.cards.append({"card": String(card_name), "decks": [0]})
	player.current_deck = 0


## The meeting's duel with the creature at [param creature_life] on
## [param difficulty]; the hero's Tablet turned on the creature's Mox.
## Returns [creature's life after, the Mox's owner, the Tablet's owner].
func _ransom(creature_life: int, difficulty: int) -> Array:
	player.difficulty = difficulty
	var meeting := CreatureMeeting.meet(player, 1, 1)
	meeting["hero_ante"] = ["Llanowar Elves"] as Array[String]
	meeting["hero_ante_at"] = [12] as Array[int]
	var config := CreatureMeeting.duel_config(player, meeting)
	config.lives = [20, creature_life]
	config.first_player = 0
	config.rng_seed = 1129
	var duel: HeadlessDuel = await HeadlessDuel.begin(config)
	var game := duel.game
	assert_true(game.ante_enabled, "a map meeting is played for ante")
	assert_true(game.agents[1] is AiPlayer, "the creature's own pilot answers")
	var guard := 0
	while game.current_step() != Mtg.Step.MAIN1 and guard < 50:
		game.pass_priority(game.priority_player)
		guard += 1
	var tablet: CardInstance = null
	for pile: Array in [game.players[0].hand, game.players[0].library]:
		for inst: CardInstance in pile.duplicate():
			if inst.data.card_name == "Bronze Tablet" and tablet == null:
				pile.erase(inst)
				tablet = inst
	game._put_on_battlefield(tablet, 0)
	tablet.tapped = false
	tablet.summoning_sick = false
	var mox := CardInstance.new(CardRegistry.get_card("Mox Pearl"), game._next_instance_id, 1)
	game._next_instance_id += 1
	game._instances[mox.id] = mox
	game._put_on_battlefield(mox, 1)
	game.players[0].mana_pool.add(Mtg.ManaColor.C, 4)
	assert_eq(game.activate_ability(0, tablet, 0, [TargetRef.card(mox)]), "")
	guard = 0
	while not game.stack.is_empty() and guard < 20:
		game.pass_priority(game.priority_player)
		guard += 1
	return [game.players[1].life, mox.owner_id, tablet.owner_id]


func test_the_creature_never_pays_the_ransom() -> void:
	for life in [11, 15, 20, 30]:
		for difficulty in [0, 1, 2, 3]:
			var got := await _ransom(life, difficulty)
			assert_eq(got, [life, 0, 1],
				"creature at %d life, difficulty %d: no life paid, the Mox the hero's, the Tablet the creature's" % [life, difficulty])


func test_at_ten_life_or_less_nothing_changes_either() -> void:
	assert_eq(await _ransom(5, 3), [5, 0, 1])
