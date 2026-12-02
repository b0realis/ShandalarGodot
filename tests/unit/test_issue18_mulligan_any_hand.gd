extends GameTest
## ISSUE #18 (2026-11-30, "Feature request - modern mulligan rules as an
## option"): *"I miss being able to voluntarily mulligan unworkable hands
## when playing in an ante system."* Magic Battle has let any hand go back,
## one card fewer each time, since the owner's ruling of 2026-09-08; the
## adventure kept 1997's (one free redraw, only of a hand with no land or
## nothing but land). THE OWNER'S RULING (2026-12-02, option A): a Campaign
## Settings box, "Mulligan any hand", off by default ([member
## AdventurePlayer.mulligan_any_hand]), that gives every duel of the
## adventure Magic Battle's opening ([method CreatureMeeting.campaign_rules]).

const KEY := "mulligan_any_hand"


func _hero(on: bool) -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Opening Hand"
	setup.color = "white"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "1812"
	setup.mulligan_any_hand = on
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	hero.monsters = []
	hero.cards = []
	for card_name in ["Plains", "Plains", "Plains", "Plains", "Plains", "Plains", "Plains", "Plains",
			"Savannah Lions", "Savannah Lions", "White Knight", "White Knight", "Pearled Unicorn"]:
		hero.cards.append({"card": card_name, "decks": [0]})
	hero.current_deck = 0
	return hero


## Every kind of adventure duel's config for [param hero]: a meeting's (a
## lair's and a ruled town's come through it), a dungeon room's and
## Arzakon's. (The plugin lands' duels call the same [method
## CreatureMeeting.campaign_rules] — pinned by the issue #13 test.)
func _configs(hero: AdventurePlayer) -> Dictionary:
	var druid := CreatureBook.row_named("Druid")
	var run := {"index": 13, "castle": false, "color": 3, "rules": DungeonDuels.CARRY,
		"monsters": [druid, 2, 3, 4, 5], "life_pool": 0, "dice_card": "", "card_in_effect": -1}
	return {"meeting": CreatureMeeting.duel_config(hero, CreatureMeeting.meet(hero, 22, 3)),
		"dungeon": DungeonDuels.duel_config(hero, run, DungeonDuels.setup(hero, run, 0)),
		"final battle": FinalBattle.duel_config(hero)}


func test_unticked_every_adventure_duel_keeps_the_1997_mulligan() -> void:
	var off := _configs(_hero(false))
	for kind: String in off:
		assert_eq((off[kind] as DuelConfig).mulligan_rule, MtgGame.MULLIGAN_1997,
			"%s: 1997's mulligan" % kind)


func test_ticked_every_adventure_duel_opens_as_a_magic_battle() -> void:
	var on := _configs(_hero(true))
	for kind: String in on:
		assert_eq((on[kind] as DuelConfig).mulligan_rule, "", "%s: any hand" % kind)


func test_the_campaign_rules_leave_a_config_alone_without_a_hero() -> void:
	var config := DuelConfig.new()
	config.mulligan_rule = MtgGame.MULLIGAN_1997
	CreatureMeeting.campaign_rules(config, null)
	assert_eq(config.mulligan_rule, MtgGame.MULLIGAN_1997)


## The engine's two doors, as the adventure's opening sets them
## ([method DuelOpening.arrange]): a three-land hand may go back under the
## box, one card fewer; under 1997's rule it may not.
func test_the_opening_s_door_follows_the_box() -> void:
	for on in [true, false]:
		var config := DuelConfig.new()
		config.decks = [_deck(), _deck()]
		config.mulligan_rule = MtgGame.MULLIGAN_1997
		var hero := _hero(on)
		CreatureMeeting.campaign_rules(config, hero)
		var game := MtgGame.new()
		DuelOpening.prepare(game, config, 7)
		assert_eq(game.mulligan_rule, "" if on else MtgGame.MULLIGAN_1997)
		game.deal_opening_hands()
		var hand: Array = game.players[0].hand
		hand.clear()
		for i in 7:
			var name := "Plains" if i < 3 else "Savannah Lions"
			var inst := CardInstance.new(CardRegistry.get_card(name), 990000 + i, 0)
			inst.zone = Mtg.Zone.HAND
			hand.append(inst)
		assert_eq(game.may_mulligan(0), on, "box %s: a three-land hand" % on)
		if on:
			assert_ok(game.take_mulligan(0))
			assert_eq(game.players[0].hand.size(), 6, "one card fewer")


func _deck() -> Array:
	var cards: Array = []
	for i in 20:
		cards.append("Plains")
		cards.append("Savannah Lions")
	return cards


func test_the_choice_rides_in_the_save() -> void:
	var hero := _hero(true)
	assert_true(hero.mulligan_any_hand, "the Embark's record begins the adventure with it")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(hero.to_dict()))
	assert_true(bool(saved["hero"][KEY]))
	assert_true(AdventurePlayer.from_dict(saved).mulligan_any_hand, "and a load")
	(saved["hero"] as Dictionary).erase(KEY)
	assert_false(AdventurePlayer.from_dict(saved).mulligan_any_hand, "a save from before it: off")
	(saved["hero"] as Dictionary)[KEY] = "yes"
	assert_false(AdventurePlayer.from_dict(saved).mulligan_any_hand, "an odd value: off")


func test_the_embark_remembers_it() -> void:
	var setup := AdventureSetup.new()
	assert_false(setup.mulligan_any_hand, "off for a new adventure")
	setup.mulligan_any_hand = true
	setup.remember()
	assert_true(AdventureSetup.restore([] as Array[String]).mulligan_any_hand, "the next visit")
	AdventureSetup.forget()
	assert_false(AdventureSetup.restore([] as Array[String]).mulligan_any_hand, "forgotten: off")
