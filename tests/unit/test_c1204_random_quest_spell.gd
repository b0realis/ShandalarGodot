extends GutTest
## RANDOM QUEST SPELL (the owner, 2026-12-04: *"The quests where you bring a
## coloured spell were chosen by random in original. We have a picker now?
## Lets add switch to campaign settings on embark screen - keep random quest
## spell picker on/off (with off default)."*) — the model's side: the card
## a card quest takes drawn on the adventure's dice ([method
## Quests.draw_card_for_quest]) from 1997's pool — every card of the hero's
## of the colour and class, in a deck or not (`FindDeckSlotForQuestColorAndType`,
## adventureWorldUi.c 428–451, reads every slot) — each copy one chance;
## the same dice draw the same card; the card given as the picker gives it;
## the setting rides in the save (an old one reads off) and the Embark
## remembers it; the offer and the wise man say which way the card goes.

var player: AdventurePlayer
var destination := -1
## Cards of the quest's colour (red) and class, cheapest first, and one
## that does not fit.
var fits: Array[String] = []
var other := ""
const SAVES := "user://adventure_tests_c1204_random_quest"
const KEY := "random_quest_spell"


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	setup.random_quest_spell = true
	var record := setup.resolve({})
	player = AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	for slot in player.world.sites.size():
		if int(player.world.sites[slot]["type"]) == ShandalarWorld.TOWN and not TownStatus.linked(player.world, slot):
			destination = slot
			break
	player.quest = {"type": Quests.CARD, "destination": destination, "giver": 0, "color": 4, "data": -1,
		"deadline": player.quest_timer + 79}
	var wanted := Quests.card_class(destination)
	var priced: Array = []
	fits.clear()
	other = ""
	for card_name in CardRegistry.all_names():
		if not CardTrade.in_adventure(String(card_name)):
			continue
		var f := CardValue.facts(CardRegistry.get_card(card_name))
		if int(f.get("color", 0)) & 16 != 0 and int(f.get("type", 0)) & wanted != 0:
			priced.append([CardValue.price_of(f), String(card_name)])
		elif other == "" and int(f.get("color", 0)) & 16 == 0 and int(f.get("type", 0)) & CardValue.LAND == 0:
			other = String(card_name)
	priced.sort()
	for entry: Array in priced:
		fits.append(String(entry[1]))


func after_each() -> void:
	WiseMan.forget()
	AdventureSetup.forget()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


## What the dice [param state] draw among [param rows] (the picker's rows,
## each `copies` chances in their order): the name, and the dice after.
static func _expected(rows: Array[Dictionary], state: int) -> Array:
	var copies := 0
	for row in rows:
		copies += int(row["copies"])
	var dice := MsvcRandom.new(state)
	var chance := dice.below(copies)
	for row in rows:
		chance -= int(row["copies"])
		if chance < 0:
			return [String(row["name"]), dice.state]
	return ["", dice.state]


func test_the_card_drawn_is_the_dice_s_among_every_copy_that_fits() -> void:
	assert_gt(fits.size(), 3, "the pool has cards of the kind")
	var cheap := fits[0]
	var dear := fits[fits.size() - 1]
	var middle := fits[fits.size() / 2]
	player.cards = [{"card": cheap, "decks": [0, 1]}, {"card": other, "decks": []},
		{"card": dear, "decks": [0]}, {"card": dear, "decks": []}, {"card": middle, "decks": []},
		{"card": dear, "decks": [1]}]
	var rows := Quests.cards_for_quest(player)
	var seen := {}
	for state in [1, 7, 4242, 99991, 0x7FFFFFFF, 123456789]:
		player.dice = state
		var want := _expected(rows, state)
		assert_eq(Quests.draw_card_for_quest(player), String(want[0]), "dice %d" % state)
		assert_eq(player.dice, int(want[1]), "one die cast, the dice moved on")
		seen[String(want[0])] = true
	assert_false(seen.has(other), "a card that does not fit is never drawn")
	assert_eq(player.cards.size(), 6, "drawing gives nothing")
	assert_true(Quests.has_quest(player), "the quest still under way")


func test_the_same_dice_draw_the_same_card_after_a_save() -> void:
	player.cards = [{"card": fits[0], "decks": []}, {"card": fits[1], "decks": [0]},
		{"card": fits[2], "decks": []}, {"card": fits[3], "decks": [1]}]
	player.dice = 31337
	var saved: Dictionary = JSON.parse_string(JSON.stringify(player.to_dict()))
	var first := Quests.draw_card_for_quest(player)
	var again := AdventurePlayer.from_dict(saved)
	assert_eq(again.dice, 31337, "the dice saved")
	assert_eq(Quests.draw_card_for_quest(again), first, "the save draws the same card")
	assert_eq(again.dice, player.dice)
	var twice := Quests.draw_card_for_quest(player)
	assert_eq(Quests.draw_card_for_quest(again), twice, "and the next draw too")


## 1997 read every slot, the deck's and the others alike: a card the hero
## holds only in a deck is drawn as well, and among a deck's card and a
## loose one each copy is one chance.
func test_a_deck_card_and_a_loose_card_are_drawn_alike() -> void:
	var loose := fits[0]
	var decked := fits[1]
	player.cards = [{"card": decked, "decks": [0]}]
	player.dice = 5
	assert_eq(Quests.draw_card_for_quest(player), decked, "the only card that fits, in a deck")
	player.cards = [{"card": loose, "decks": []}, {"card": decked, "decks": [0]}, {"card": decked, "decks": [1]},
		{"card": decked, "decks": [0, 1]}]
	var counts := {loose: 0, decked: 0}
	for state in 400:
		player.dice = state * 7919 + 1
		var drawn := Quests.draw_card_for_quest(player)
		counts[drawn] = int(counts.get(drawn, 0)) + 1
	assert_eq(counts.size(), 2, "only the two")
	assert_gt(int(counts[loose]), 40, "the loose card is drawn (%d of 400)" % int(counts[loose]))
	assert_gt(int(counts[decked]), int(counts[loose]) * 2, "three copies, three chances (%d)" % int(counts[decked]))


func test_nothing_that_fits_draws_nothing_and_casts_no_die() -> void:
	player.cards = [{"card": other, "decks": [0]}]
	player.dice = 777
	assert_eq(Quests.draw_card_for_quest(player), "")
	assert_eq(player.dice, 777, "no die cast")
	player.cards = [{"card": fits[0], "decks": []}]
	player.quest = {}
	assert_eq(Quests.draw_card_for_quest(player), "", "no card quest")
	assert_eq(player.dice, 777)


## The card drawn is given as the picker gives it: the copy no deck holds
## first, the amulet, the link, the keeper's words.
func test_the_card_drawn_is_given_as_the_picker_gives_one() -> void:
	var card := fits[0]
	player.cards = [{"card": card, "decks": [0]}, {"card": other, "decks": []}, {"card": card, "decks": []}]
	player.dice = 2024
	var drawn := Quests.draw_card_for_quest(player)
	assert_eq(drawn, card, "the one name that fits")
	var red := int(player.amulets["red"])
	var done := Quests.complete_at(player, destination, drawn)
	assert_eq(done["lines"][0], "The people are pleased to receive the %s spell." % card)
	assert_eq(player.cards, [{"card": card, "decks": [0]}, {"card": other, "decks": []}],
		"the spare copy went; the deck keeps its own")
	assert_eq(int(player.amulets["red"]), red + 1)
	assert_true(TownStatus.linked(player.world, destination))
	assert_false(Quests.has_quest(player), "the quest is done")


func test_the_offer_and_the_wise_man_say_the_card_is_drawn() -> void:
	var village := -1
	for slot in player.world.sites.size():
		if int(player.world.sites[slot]["type"]) == ShandalarWorld.VILLAGE:
			village = slot
			break
	var quest := player.quest.duplicate(true)
	player.quest = {}
	player.quest_offer = {"type": Quests.CARD, "destination": destination, "color": 4, "at": village}
	assert_eq(Quests.offer_words(player)[2], Quests.RANDOM_WORDS)
	player.random_quest_spell = false
	assert_eq(Quests.offer_words(player)[2], Quests.CHOOSE_WORDS, "off: the picker's words, as before")
	player.quest = quest
	player.cards = [{"card": fits[0], "decks": []}]
	assert_string_contains(WiseMan.reminder(player), "There you choose a %s of yours to give." % Quests.spell_name(4, destination))
	player.random_quest_spell = true
	assert_string_contains(WiseMan.reminder(player), "There you give a %s of yours, drawn at random." % Quests.spell_name(4, destination))


func test_the_choice_rides_in_the_save() -> void:
	assert_true(player.random_quest_spell, "the Embark's record begins the adventure with it")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(player.to_dict()))
	assert_eq(int(saved["version"]), 9, "the save format stays 9")
	assert_true(bool(saved["hero"][KEY]))
	assert_true(AdventurePlayer.from_dict(saved).random_quest_spell, "and a load")
	(saved["hero"] as Dictionary)[KEY] = false
	assert_false(AdventurePlayer.from_dict(saved).random_quest_spell)
	(saved["hero"] as Dictionary).erase(KEY)
	assert_false(AdventurePlayer.from_dict(saved).random_quest_spell, "a save from before it: off, the picker")
	(saved["hero"] as Dictionary)[KEY] = "yes"
	assert_false(AdventurePlayer.from_dict(saved).random_quest_spell, "an odd value: off")


func test_off_for_a_new_adventure_and_the_embark_remembers_it() -> void:
	var setup := AdventureSetup.new()
	assert_false(setup.random_quest_spell, "off for a new adventure")
	assert_false(bool(setup.resolve({})[KEY]))
	setup.random_quest_spell = true
	setup.remember()
	assert_true(AdventureSetup.restore([] as Array[String]).random_quest_spell, "the next visit")
	AdventureSetup.forget()
	assert_false(AdventureSetup.restore([] as Array[String]).random_quest_spell, "forgotten: off")
