extends GutTest
## THE BUG CAMPAIGN OF 2026-12-07, HANDICAPS: the Hall's count of one rule
## chosen twice (a named card on the player's list as well: one stays,
## H1); No ante cards under the Classic MTG card rule, whose every ban list
## bans every ante card already (no free tick, H2) — and a ruled town's
## prize the Classic rule bans waiting in the bag, as a barred one does; a
## challenge code pasted with a chat's no-break spaces, long dashes or
## invisible spaces between its groups.

const HALL := "user://hall_tests_c1207_handicaps.json"


func before_all() -> void:
	CardRegistry.ensure_loaded()


func after_each() -> void:
	AdventureSetup.forget()
	for path in [HALL, HALL + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _won(handicaps: Dictionary, rule := AdventurePlayer.RULE_MEANT, bans := ClassicBans.DEFAULT) -> AdventurePlayer:
	var player := AdventurePlayer.new()
	player.name = "Kiri"
	player.adventure_id = "c1207-handicaps"
	player.difficulty = 1
	player.handicaps = Handicaps.cleaned(handicaps)
	player.card_rule = rule
	player.ban_list = bans
	player.ended = AdventurePlayer.ENDED_WON
	player.final = {"score": 700, "days": 50, "wins": 30, "date": "2026-12-07T10:00:00Z"}
	return player


func _ante_cards() -> Array:
	var ante: Array = []
	for card_name in CardRegistry.all_names():
		if MtgGame.is_ante_card(CardRegistry.get_card(String(card_name))):
			ante.append(String(card_name))
	return ante


# ------------------------------------------------- H1: one rule twice --

func test_a_named_card_on_the_list_too_counts_once() -> void:
	var cases := [
		[{Handicaps.NO_HYPNOTIC_SPECTER: true, Handicaps.EXCLUDED: ["Hypnotic Specter"]}, "No Specter"],
		[{Handicaps.NO_DARK_RITUAL: true, Handicaps.EXCLUDED: ["Dark Ritual"]}, "No Dark Ritual"],
		[{Handicaps.NO_POWER_NINE: true,
			Handicaps.EXCLUDED: Handicaps.BARRED_BY[Handicaps.NO_POWER_NINE].duplicate()}, "No Power Nine"],
		[{Handicaps.NO_ANTE_CARDS: true, Handicaps.EXCLUDED: _ante_cards()}, "No ante cards"],
	]
	for case in cases:
		var chosen := Handicaps.cleaned(case[0])
		assert_eq(Handicaps.count(chosen), 1, "one rule twice: %s" % [chosen.keys()])
		assert_eq(Handicaps.summary(Handicaps.counted(chosen)), String(case[1]), "the named one stays")
		var line := HallOfFame.entry_of(_won(chosen))
		assert_eq(line["handicap_count"], 1, "the Hall's line")
		assert_eq(line["handicaps"], String(case[1]))


func test_a_list_with_more_than_the_named_card_still_counts_once_each() -> void:
	# The list bars Serra Angel as well: the list counts; the flag adds
	# nothing the list does not bar.
	var chosen := Handicaps.cleaned({Handicaps.NO_HYPNOTIC_SPECTER: true,
		Handicaps.EXCLUDED: ["Hypnotic Specter", "Serra Angel"]})
	assert_eq(Handicaps.count(chosen), 1)
	# Two rules that bar different cards: both count, as before.
	assert_eq(Handicaps.count(Handicaps.cleaned({Handicaps.NO_HYPNOTIC_SPECTER: true,
		Handicaps.EXCLUDED: ["Serra Angel"]})), 2)
	assert_eq(Handicaps.count(Handicaps.cleaned({Handicaps.NO_HYPNOTIC_SPECTER: true,
		Handicaps.NO_DARK_RITUAL: true})), 2)
	# The earlier free ticks stay free.
	assert_eq(Handicaps.count({Handicaps.PAUPER: true, Handicaps.NO_POWER_NINE: true}), 1)
	assert_eq(Handicaps.counted({Handicaps.PAUPER: true, Handicaps.NO_POWER_NINE: true}), {Handicaps.PAUPER: true})


# --------------------------------------- H2: the Classic MTG card rule --

func test_no_ante_cards_under_the_classic_rule_is_no_handicap() -> void:
	var ante := {Handicaps.NO_ANTE_CARDS: true}
	for list in ClassicBans.LISTS:
		var player := _won(ante, AdventurePlayer.RULE_CLASSIC, list)
		assert_eq(Handicaps.classic_of(player), list)
		assert_eq(Handicaps.count(player.handicaps, Handicaps.classic_of(player)), 0,
			"the '%s' list bans every ante card already" % list)
		var line := HallOfFame.entry_of(player)
		assert_eq(line["handicap_count"], 0, "the Hall's line: none")
		assert_eq(line["handicaps"], "")
	for rule in [AdventurePlayer.RULE_MEANT, AdventurePlayer.RULE_SHIPPED]:
		var player := _won(ante, rule)
		assert_eq(Handicaps.classic_of(player), "", "another card rule bans nothing")
		assert_eq(HallOfFame.entry_of(player)["handicap_count"], 1, "under '%s' it bars them" % rule)
	assert_eq(Handicaps.count(ante), 1, "asked without a card rule: as before")
	assert_eq(Handicaps.classic_of(null), "")


func test_the_classic_rule_leaves_the_other_handicaps_counted() -> void:
	var player := _won({Handicaps.NO_ANTE_CARDS: true, Handicaps.NO_POWER_NINE: true,
		Handicaps.EXCLUDED: ["Chaos Orb", "Shivan Dragon"], Handicaps.PAUPER: true},
		AdventurePlayer.RULE_CLASSIC, ClassicBans.OLD)
	# Pauper counts; the Nine are rares (Pauper bars them); the list's Shivan
	# Dragon a rare, Chaos Orb banned: the list bars nothing more.
	assert_eq(Handicaps.count(player.handicaps, Handicaps.classic_of(player)), 1)
	var plain := _won({Handicaps.NO_POWER_NINE: true, Handicaps.EXCLUDED: ["Chaos Orb", "Serra Angel"]},
		AdventurePlayer.RULE_CLASSIC, ClassicBans.OLD)
	assert_eq(Handicaps.count(plain.handicaps, Handicaps.classic_of(plain)), 2,
		"the Nine are restricted, not banned; Serra Angel is allowed")


func test_a_fallen_line_counts_under_the_card_rule_too() -> void:
	var player := _won({Handicaps.NO_ANTE_CARDS: true, Handicaps.ONE_COPY: true},
		AdventurePlayer.RULE_CLASSIC, ClassicBans.MODERN)
	player.ended = ""
	assert_true(HallOfFame.mark_fallen(player, "left", HALL))
	var fallen := HallOfFame.fallen(HALL)
	assert_eq(fallen.size(), 1)
	assert_eq(fallen[0]["handicap_count"], 1)
	assert_eq(fallen[0]["handicaps"], "One of each")


func _town_hero(rule: String) -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "black"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.card_rule = rule
	player.ban_list = ClassicBans.OLD
	return player


func test_a_town_prize_the_classic_rule_bans_waits_in_the_bag() -> void:
	var player := _town_hero(AdventurePlayer.RULE_CLASSIC)
	player.cards.append({"card": "Darkpact", "decks": []})
	assert_false(RuledTowns._into_deck(player, "Darkpact"), "banned: not into the deck")
	assert_eq((player.cards[-1] as Dictionary)["decks"], [], "kept in the bag")
	assert_eq(RuledTowns._kept_out(player, "Darkpact"), RuledTowns.CLASSIC_KEPT_OUT % "Darkpact")
	player.cards.append({"card": "Sengir Vampire", "decks": []})
	assert_true(RuledTowns._into_deck(player, "Sengir Vampire"), "a card the rule allows")
	assert_eq((player.cards[-1] as Dictionary)["decks"], [player.current_deck])
	# Under the 1997 copy rule the prize goes in as 1997's adder put it.
	var plain := _town_hero(AdventurePlayer.RULE_MEANT)
	plain.cards.append({"card": "Darkpact", "decks": []})
	assert_true(RuledTowns._into_deck(plain, "Darkpact"))
	assert_eq(RuledTowns._kept_out(plain, "Darkpact"), "")
	# A barred card says the handicaps' words, as before.
	plain.handicaps = {Handicaps.NO_ANTE_CARDS: true}
	assert_eq(RuledTowns._kept_out(plain, "Contract from Below"), Handicaps.KEPT_OUT % "Contract from Below")


func test_a_freed_towns_prize_the_classic_rule_bans_is_bagged_and_said() -> void:
	var player := _town_hero(AdventurePlayer.RULE_CLASSIC)
	var slot := -1
	for i in player.world.sites.size():
		if int(player.world.sites[i]["type"]) == ShandalarWorld.TOWN:
			slot = i
			break
	TownStatus.take(player.world, slot, 2)
	var met := {"town": slot, "row": 1, "creature_ante": ["Darkpact"]}
	var report := DuelReport.new()
	report.finished = true
	report.result = RuledTowns.WON
	report.winner = 0
	var out := RuledTowns.settle(player, met, report)
	assert_true(bool(out["kept"]), "the hero's")
	assert_eq(player.cards[-1], {"card": "Darkpact", "decks": []}, "in the bag, not the deck")
	assert_true((out["words"] as Array).has(RuledTowns.CLASSIC_KEPT_OUT % "Darkpact"), "and said")


# ------------------------------------------- a code pasted from a chat --

func test_a_code_with_a_chats_separators_reads() -> void:
	var code := ChallengeCode.encode("143507", "red", 2, true, {Handicaps.PAUPER: true, Handicaps.COLORS: "red",
		Handicaps.EXCLUDED: ["Serra Angel", "Shivan Dragon"]})
	var read := ChallengeCode.read(code)
	assert_false(read.has("why"))
	for mark in [" ", " ", " ", " ", "‐", "‑", "‒", "–", "—",
			"―", "−", "­", "​", "‌", "‍", "⁠", "﻿"]:
		assert_eq(ChallengeCode.read(code.replace("-", mark)), read,
			"U+%04X between the groups" % mark.unicode_at(0))
	assert_eq(ChallengeCode.read("​" + code + " "), read, "before and after it")
	assert_eq(ChallengeCode.read(code.replace("-", "– ")), read, "a dash and a space")
	# Every other stranger's letter is still refused, and the bound kept.
	for bad in [code.replace("-", "_"), code.replace("-", "·"), code + "☃",
			" ".repeat(ChallengeCode.LONGEST + 1)]:
		assert_true(ChallengeCode.read(bad).has("why"), "refused: U+%04X" % String(bad).unicode_at(3))
	assert_true(ChallengeCode.read(code.replace("-", " ") + " ".repeat(ChallengeCode.LONGEST)).has("why"),
		"past the longest code: refused before it is read")
