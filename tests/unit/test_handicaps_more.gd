extends GutTest
## THE SECOND LIST OF HANDICAPS (the owner, 2026-12-06, from the
## suggestions: "commons and uncommons only game, No ante cards, No
## mulligans, A Hall of Fame that also acknowledges handicap!, A shareable
## challenge code (seed plus handicaps)"), and the owner's next ask: "check
## if multiple handicaps work well together" — Peasant and Pauper, the ante
## cards, the hero's mulligan barred in every adventure duel, the Hall's
## count and order, the challenge code written and read (and a stranger's
## words refused), and every deck rule dealt together.

const FOLDER := "user://adventure_tests_handicaps_more"
const HALL := "user://hall_tests_handicaps_more.json"


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER


func after_each() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventurePlayer.forget_saves()
	AdventureSetup.forget()
	for path in [HALL, HALL + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _hero(cards: Array, handicaps: Dictionary) -> AdventurePlayer:
	var player := AdventurePlayer.new()
	player.difficulty = 1
	player.handicaps = handicaps
	for card_name in cards:
		player.cards.append({"card": card_name, "decks": [0]})
	return player


# ---------------------------------------------------------- the rarity --

func test_peasant_takes_commons_and_uncommons() -> void:
	var peasant := {Handicaps.PEASANT: true}
	assert_eq(Handicaps.refusal(peasant, "Dark Ritual"), "", "a common")
	assert_eq(Handicaps.refusal(peasant, "Serra Angel"), "", "an uncommon")
	assert_eq(Handicaps.refusal(peasant, "Forest"), "", "basic lands always")
	assert_string_contains(Handicaps.refusal(peasant, "Shivan Dragon"), "never printed as a common or an uncommon")
	assert_ne(Handicaps.refusal(peasant, "Black Lotus"), "")
	assert_eq(Handicaps.rarest("Dark Ritual"), Handicaps.COMMON)
	assert_eq(Handicaps.rarest("Serra Angel"), Handicaps.UNCOMMON)
	assert_eq(Handicaps.rarest("Shivan Dragon"), Handicaps.RARER)


func test_pauper_is_the_stricter_and_wins() -> void:
	var both := Handicaps.cleaned({Handicaps.PAUPER: true, Handicaps.PEASANT: true})
	assert_eq(both, {Handicaps.PAUPER: true}, "one rarity kept: Pauper")
	assert_eq(Handicaps.rarity(both), Handicaps.PAUPER)
	assert_eq(Handicaps.rarity({Handicaps.PEASANT: true}), Handicaps.PEASANT)
	assert_eq(Handicaps.rarity({}), "")
	assert_string_contains(Handicaps.refusal(both, "Serra Angel"), "Pauper")


# ------------------------------------------------------- the ante cards --

func test_no_ante_cards_bars_the_cards_that_play_for_ante() -> void:
	var h := {Handicaps.NO_ANTE_CARDS: true}
	for card_name in ["Contract from Below", "Darkpact", "Demonic Attorney", "Jeweled Bird"]:
		if CardRegistry.has_card(card_name):
			assert_string_contains(Handicaps.refusal(h, card_name), "plays for ante", card_name)
	assert_eq(Handicaps.refusal(h, "Dark Ritual"), "")
	assert_eq(Handicaps.refusal({}, "Contract from Below"), "", "none: allowed")
	var player := _hero(["Contract from Below", "Swamp", "Dark Ritual"], h)
	assert_eq(Handicaps.settle(player), ["Contract from Below"] as Array[String])


# --------------------------------------------------------- the mulligans --

func test_no_mulligans_bars_the_heros_seat_in_every_adventure_duel() -> void:
	var player := _hero(["Swamp"], {Handicaps.NO_MULLIGANS: true})
	var config := DuelConfig.new()
	config.mulligan_rule = MtgGame.MULLIGAN_1997
	CreatureMeeting.campaign_rules(config, player)
	assert_eq(config.mulligans_barred, [true, false] as Array[bool], "the hero's seat only")
	player.mulligan_any_hand = true
	var any := DuelConfig.new()
	CreatureMeeting.campaign_rules(any, player)
	assert_eq(any.mulligan_rule, "", "Mulligan any hand still chosen")
	assert_eq(any.mulligans_barred, [true, false] as Array[bool], "and the handicap still wins")
	var free := DuelConfig.new()
	CreatureMeeting.campaign_rules(free, _hero([], {}))
	assert_eq(free.mulligans_barred, [false, false] as Array[bool], "none: both may")


func test_a_barred_seat_may_not_mulligan_under_either_rule() -> void:
	for rule in ["", MtgGame.MULLIGAN_1997]:
		var game := MtgGame.new()
		var deck: Array = []
		for i in 40:
			deck.append("Plains" if i % 2 == 0 else "Grizzly Bears")
		game.setup(deck, deck.duplicate(), "Hero", "Creature", 20, 20, 4242)
		game.mulligan_rule = rule
		game.mulligans_barred = [true, false]
		game.deal_opening_hands()
		assert_false(game.may_mulligan(0), "rule '%s': the hero keeps" % rule)
		assert_ne(game.take_mulligan(0), "", "refused")
		assert_eq(game.players[0].hand.size(), 7)


# ------------------------------------------------------------ the Hall --

func test_the_hall_counts_and_ranks_the_handicaps() -> void:
	assert_eq(Handicaps.count({}), 0)
	assert_eq(Handicaps.count({Handicaps.PAUPER: true, Handicaps.COLORS: "red",
		Handicaps.EXCLUDED: ["Lightning Bolt", "Serra Angel"], Handicaps.NO_MULLIGANS: true}), 4,
		"each flag, the deck's colors and the list: one each")
	# A handicap that bars nothing the others allow is no handicap (the bug
	# campaign): free ticks do not count.
	assert_eq(Handicaps.count({Handicaps.PAUPER: true, Handicaps.NO_POWER_NINE: true}), 1, "Pauper bars the Nine")
	assert_eq(Handicaps.count({Handicaps.COLORS: "red", Handicaps.NO_DARK_RITUAL: true}), 1, "a black card")
	assert_eq(Handicaps.count({Handicaps.PAUPER: true, Handicaps.COLORS: "red",
		Handicaps.EXCLUDED: ["Shivan Dragon", "Serra Angel"]}), 2, "a list of cards barred already")
	assert_eq(Handicaps.count({Handicaps.EXCLUDED: ["Nowhere Card"]}), 0, "a card the game does not know")
	assert_eq(Handicaps.count({Handicaps.NO_ANTE_CARDS: true}), 1)
	assert_eq(Handicaps.count({Handicaps.NO_ANTE_CARDS: true, Handicaps.PAUPER: true}), 1,
		"no ante card was printed as a common")
	var plain := {"name": "A", "score": 500, "difficulty": 3, "days": 10, "date": "2026", "handicap_count": 0}
	var hard := {"name": "B", "score": 500, "difficulty": 0, "days": 90, "date": "2027", "handicap_count": 3}
	assert_true(HallOfFame.best_first(hard, plain), "equal years: the more handicaps first")
	plain["score"] = 501
	assert_true(HallOfFame.best_first(plain, hard), "the years first")


func test_a_won_line_keeps_its_handicaps() -> void:
	var player := _hero([], {Handicaps.PEASANT: true, Handicaps.ONE_COPY: true})
	player.name = "Kiri"
	player.adventure_id = "hall-handicaps"
	player.ended = AdventurePlayer.ENDED_WON
	player.final = {"score": 700, "days": 50, "wins": 30, "date": "2026-12-06T10:00:00Z"}
	var line := HallOfFame.entry_of(player)
	assert_eq(line["handicap_count"], 2)
	assert_eq(line["handicaps"], "One of each · Peasant")
	assert_eq(HallOfFame.add(player, HALL), 1)
	var back := HallOfFame.entries(HALL)
	assert_eq(back[0]["handicap_count"], 2, "read back")
	assert_eq(back[0]["handicaps"], "One of each · Peasant")
	var cell := HallOfFamePane.handicaps_cell(back[0])
	assert_eq(cell.text, "2")
	assert_string_contains(cell.tooltip_text, "Won under 2 handicaps: One of each · Peasant")
	cell.free()
	var none := HallOfFamePane.handicaps_cell({"handicap_count": 0})
	assert_eq(none.text, "", "none: an empty cell")
	none.free()


func test_an_old_line_counts_its_words_and_a_wild_count_is_held() -> void:
	var out := {}
	HallOfFame._read_handicaps({"handicaps": "Pauper · No Power Nine"}, out)
	assert_eq(out["handicap_count"], 2, "no count kept: its parts counted")
	HallOfFame._read_handicaps({"handicaps": "", "handicap_count": 7}, out)
	assert_eq(out["handicap_count"], 0, "no words: none")
	HallOfFame._read_handicaps({"handicaps": "Pauper", "handicap_count": 1e12}, out)
	assert_eq(out["handicap_count"], HallOfFame.HANDICAPS_COUNTED)


# ----------------------------------------------------- the challenge code --

func test_a_code_is_written_and_read_back_whole() -> void:
	var h := Handicaps.cleaned({Handicaps.COLORS: "red", Handicaps.PEASANT: true, Handicaps.NO_MULLIGANS: true,
		Handicaps.BAZAAR_ONE: true, Handicaps.NO_ANTE_CARDS: true, Handicaps.MOST_60: true})
	var code := ChallengeCode.encode("143507", "black", 3, true, h)
	assert_true(code.begins_with("SHC-"), code)
	assert_lt(code.length(), 40, "short enough to share: " + code)
	var read := ChallengeCode.read(code)
	assert_eq(read, {"seed_text": "143507", "color": "black", "difficulty": 3, "ironman": true, "handicaps": h})
	assert_eq(ChallengeCode.read(code.to_lower().replace("-", " ")), read, "case and spacing do not matter")
	var none := ChallengeCode.read(ChallengeCode.encode("Marko's world", "white", 0, false, {}))
	assert_eq(none["seed_text"], "Marko's world", "a word seed")
	assert_eq(none["handicaps"], {})
	assert_false(none["ironman"])


func test_a_code_carries_the_players_list() -> void:
	var names: Array = []
	for i in 300:
		names.append("Some Card Named %03d" % i)
	names.append("Shivan Dragon")
	var h := Handicaps.cleaned({Handicaps.EXCLUDED: names, Handicaps.PAUPER: true})
	var code := ChallengeCode.encode("1", "green", 1, false, h)
	var read := ChallengeCode.read(code)
	assert_eq(read["handicaps"], h, "every name back")
	assert_lt(code.length(), 2500, "deflated")


func test_a_strangers_words_are_no_code() -> void:
	var code := ChallengeCode.encode("143507", "red", 2, false, {Handicaps.PAUPER: true})
	for bad in ["", "hello", "SHC-", "SHC-0000-0000", code + "A", code.left(code.length() - 1), "SHC-U!!!",
			"x".repeat(ChallengeCode.LONGEST + 1)]:
		assert_true(ChallengeCode.read(bad).has("why"), "refused: " + bad.left(40))
	# One letter changed: the check catches it.
	var last := code.substr(code.length() - 3, 1)
	var other := "0" if last != "0" else "1"
	var typo := code.left(code.length() - 3) + other + code.right(2)
	assert_true(ChallengeCode.read(typo).has("why"), "a typo is caught")
	# A newer version's code.
	var bytes := ChallengeCode._bytes_of(code)
	bytes[0] = ChallengeCode.VERSION + 1
	var body := bytes.slice(0, bytes.size() - 2)
	body.append_array(ChallengeCode._check(body))
	assert_eq(ChallengeCode.read(ChallengeCode._written(body))["why"], ChallengeCode.NEWER)


func test_a_code_taken_sets_the_challenge_and_keeps_lands_off_the_list() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Mine"
	var h := {Handicaps.EXCLUDED: ["Shivan Dragon", "Strip Mine", "Forest"], Handicaps.NO_MULLIGANS: true}
	var read := ChallengeCode.read(ChallengeCode.encode("777", "blue", 2, true, h))
	ChallengeCode.take(setup, read)
	assert_eq([setup.seed_text, setup.color, setup.difficulty, setup.ironman], ["777", "blue", 2, true])
	assert_eq(setup.handicaps, {Handicaps.EXCLUDED: ["Shivan Dragon"], Handicaps.NO_MULLIGANS: true},
		"no land on the list: a basic never, another land as the picker")
	assert_eq(setup.player_name, "Mine", "the hero stays the player's own")
	assert_eq(ChallengeCode.of(setup), ChallengeCode.encode("777", "blue", 2, true, setup.handicaps))
	assert_string_contains(ChallengeCode.said(read), "World seed 777, blue, Sorcerer, Ironman")


# ------------------------------------------------- together (the owner) --

## EVERY DECK RULE TOGETHER: each deck color, each rarity, one copy and the
## 60, with every named card barred — for each hero color and difficulty,
## the first deck is dealt within them all, holds spells to play, settles
## to itself, and the pre-duel rescue finds nothing to say of it.
func test_every_deck_rule_dealt_together() -> void:
	var hues: Array[String] = ["", "white", "blue", "black", "red", "green", Handicaps.COLORLESS]
	var rarities: Array[String] = ["", Handicaps.PEASANT, Handicaps.PAUPER]
	var thinnest := {}
	for hue in hues:
		for rule in rarities:
			for copies in 2:
				for sixty in 2:
					var h := {Handicaps.NO_POWER_NINE: true, Handicaps.NO_DARK_RITUAL: true,
						Handicaps.NO_HYPNOTIC_SPECTER: true, Handicaps.NO_ANTE_CARDS: true}
					if hue != "":
						h[Handicaps.COLORS] = hue
					if rule != "":
						h[rule] = true
					if copies == 1:
						h[Handicaps.ONE_COPY] = true
					if sixty == 1:
						h[Handicaps.MOST_60] = true
					h = Handicaps.cleaned(h)
					for color in AdventurePlayer.COLORS:
						for level in 4:
							var dealt := StarterDeck.deal(color, level, MsvcRandom.new(97 + level), false, "", h)
							var tag := "%s %s %d %d %s %d" % [hue, rule, copies, sixty, color, level]
							var problems := Handicaps.deck_problems(h, _counts(dealt))
							assert_true(problems.is_empty(), tag + ": " + str(problems))
							var spells := 0
							for card_name in dealt:
								if not CardRegistry.get_card(card_name).is_land():
									spells += 1
							var key := "%s/%s/%d" % [hue, rule, copies]
							thinnest[key] = mini(int(thinnest.get(key, 999)), spells)
							var player := _hero(dealt, h)
							player.difficulty = level
							assert_true(Handicaps.settle(player).is_empty(), tag + ": settles to itself")
	for key in thinnest:
		assert_gte(int(thinnest[key]), 8, "spells to play in the thinnest deal of " + key)
	gut.p("Thinnest deals (spells): %s" % str(thinnest))


func _counts(names: Array) -> Dictionary:
	var out := {}
	for name in names:
		out[name] = int(out.get(name, 0)) + 1
	return out


func test_the_cards_left_are_counted_and_nothing_left_still_deals() -> void:
	var every := Handicaps.allowed_count({}, [])
	assert_gt(every.y, 300, "the base cards, lands left out")
	assert_eq(every.x, every.y)
	var thin := Handicaps.allowed_count({Handicaps.COLORS: Handicaps.COLORLESS, Handicaps.PAUPER: true}, [])
	assert_lt(thin.x, HandicapWindow.FEW, "Colorless only and Pauper leave few: %s" % thin)
	assert_gt(thin.x, 0)
	# Every card barred by the player's own list: the first deck is lands,
	# whole, and settles to itself.
	var names: Array = []
	for row in Handicaps.pickable([]):
		names.append(String(row["name"]))
	var h := Handicaps.cleaned({Handicaps.EXCLUDED: names, Handicaps.COLORS: Handicaps.COLORLESS})
	assert_eq(Handicaps.allowed_count(h, []).x, 0)
	for level in 4:
		var dealt := StarterDeck.deal("red", level, MsvcRandom.new(5), false, "", h)
		assert_gte(dealt.size(), CreatureMeeting.DECK_LEAST[level], "whole at level %d" % level)
		assert_true(Handicaps.deck_problems(h, _counts(dealt)).is_empty())


func test_a_short_list_is_written_plain_and_a_long_one_deflated() -> void:
	var short := {Handicaps.EXCLUDED: ["Lord of the Pit", "Shivan Dragon"]}
	var code := ChallengeCode.encode("1", "red", 0, false, short)
	assert_eq(ChallengeCode._bytes_of(code)[4] & 0xC0, 0x80, "a list, plain")
	assert_eq(ChallengeCode.read(code)["handicaps"], short)
	var names: Array = []
	for i in 50:
		names.append("A Long Card Name %02d" % i)
	var long := Handicaps.cleaned({Handicaps.EXCLUDED: names})
	var packed := ChallengeCode.encode("1", "red", 0, false, long)
	assert_eq(ChallengeCode._bytes_of(packed)[4] & 0xC0, 0xC0, "a list, deflated")
	assert_eq(ChallengeCode.read(packed)["handicaps"], long)


# ------------------------------------------------ the bug campaign (rules) --

func test_the_astral_cards_are_no_commons() -> void:
	for card_name in ["Prismatic Dragon", "Gem Bazaar", "Aswan Jaguar"]:
		if CardRegistry.has_card(card_name):
			assert_ne(Handicaps.refusal({Handicaps.PAUPER: true}, card_name), "", card_name + " under Pauper")
			assert_ne(Handicaps.refusal({Handicaps.PEASANT: true}, card_name), "", card_name + " under Peasant")


func test_the_first_deck_is_made_up_to_the_size_dealt() -> void:
	for level in 4:
		var dealt := StarterDeck.deal("white", level, MsvcRandom.new(11 + level), false, "",
			{Handicaps.PAUPER: true, Handicaps.ONE_COPY: true})
		assert_eq(dealt.size(), StarterDeck.DEALT[level], "level %d" % level)
	assert_eq(AdventureSetup.starting_resources(2)["deck_cards"], StarterDeck.DEALT[2], "the Embark's note")


func test_a_barred_seat_takes_none_in_a_shahrazad_subgame() -> void:
	var game := MtgGame.new()
	var deck: Array = []
	for i in 30:
		deck.append("Plains" if i % 2 == 0 else "Grizzly Bears")
	game.setup(deck, deck.duplicate(), "Hero", "Creature", 20, 20, 7)
	game.mulligans_barred = [true, false]
	game.deal_opening_hands()
	for pid in 2:
		game.decline_mulligan(pid)
	game.start_duel(0)
	var sub := Subgame.begin(game, 0)
	assert_not_null(sub)
	assert_eq(sub.child.mulligans_barred, [true, false] as Array[bool], "the hero keeps the sub-game's hand too")
	sub.child.deal_opening_hands()
	assert_false(sub.child.may_mulligan(0))


# ------------------------------------------- the second bug campaign --

func test_a_kept_count_of_none_stays_none() -> void:
	var out := {}
	HallOfFame._read_handicaps({"handicaps": "3 cards barred", "handicap_count": 0}, out)
	assert_eq(out["handicap_count"], 0, "a count kept as 0 is not raised again")
	assert_eq(Handicaps.counted({Handicaps.PAUPER: true, Handicaps.NO_POWER_NINE: true}), {Handicaps.PAUPER: true})


func test_a_first_deck_without_a_deck_color_is_made_up_with_its_own_land() -> void:
	for level in 4:
		var dealt := StarterDeck.deal("white", level, MsvcRandom.new(31 + level), false, "", {Handicaps.PAUPER: true})
		if level == 0:
			for card_name in dealt:
				if CardShop.is_basic_land(card_name):
					assert_eq(card_name, "Plains", "an Apprentice's one color: white's own land")
		assert_eq(dealt.size(), StarterDeck.DEALT[level])
