extends GutTest
## ARCANE INK — DISCOVERY (campaign 2026-12-20, icore): the pool is every
## real card of the installed sets (Astral included, no community card),
## each card at its first printing's rarity and each drawn as often as any
## other of its rarity; "Reveal a card" spends 15 of one color for a card of
## that color, a land, an artifact or a gold card holding it, commons to
## uncommons to rares as a booster's 10/3/1; "Open a booster" spends 60 in
## any mix for SealedPool's booster (10 commons, a basic land, 3 uncommons,
## the rare last); cards join the collection at once, by name, and a card
## whose pack went stays there, listed as missing.

const SYNTHETIC := "Zzyzx Ink Test Card"

var _folder := ""
var _alice := ""


func before_each() -> void:
	_folder = "user://c1220i_icore_discovery_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 20261220
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])


func after_each() -> void:
	CardRegistry._cards.erase(SYNTHETIC)
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _ink(id: String) -> Dictionary:
	return ArcaneInk.of(id)["ink"]


# ------------------------------------------------------------- the pool --

func test_the_pool_is_the_installed_cards_astral_included_no_community_card() -> void:
	var pool := ArcaneInk.pool()
	var names: Dictionary = pool["rarity"]
	assert_gt(names.size(), 800, "the base sets")
	assert_true(names.has("Faerie Dragon"), "an Astral card")
	assert_true(names.has("Mana Crypt"), "a promotional card")
	assert_true(names.has("Lightning Bolt"))
	for card_name in names:
		assert_true(CardRegistry.has_card(card_name), "a real card: %s" % card_name)
		if not CardRegistry.has_card(card_name): break
	assert_false(ArcaneInk.admits("Lightning Bolt", {"Lightning Bolt": true}), "a community card never")
	assert_true(ArcaneInk.admits("Lightning Bolt", {}))
	assert_false(ArcaneInk.admits("Not A Real Card", {}), "a name the registry does not hold never")


func test_each_card_is_at_its_first_printings_rarity() -> void:
	assert_eq(ArcaneInk.rarity_of("Hurr Jackal"), "common", "Arabian Nights' common, not Fourth Edition's rare")
	assert_eq(ArcaneInk.rarity_of("Apprentice Wizard"), "rare", "The Dark's rare, not Fourth Edition's common")
	assert_eq(ArcaneInk.rarity_of("Ornithopter"), "common", "Antiquities' common")
	assert_eq(ArcaneInk.rarity_of("Wrath of God"), "rare")
	assert_eq(ArcaneInk.rarity_of("Faerie Dragon"), "common", "the Astral printing's")
	var pool := ArcaneInk.pool()
	assert_eq(String(pool["rarity"]["Hurr Jackal"]), "common")


func test_the_booster_sheets_hold_each_card_once_evenly() -> void:
	var sheets: Dictionary = ArcaneInk.pool()["sheets"]
	var seen := {}
	for slot in SealedPool.SLOT_ORDER:
		for card_name in sheets[slot]:
			assert_false(seen.has(card_name), "once: %s" % card_name)
			seen[card_name] = true
	assert_true((sheets["common"] as Array).has("Hurr Jackal"))
	assert_true((sheets["rare"] as Array).has("Apprentice Wizard"))
	assert_eq(sheets["land"], ["Plains", "Island", "Swamp", "Mountain", "Forest"])


# ------------------------------------------------------- reveal a card --

func test_a_colors_reveal_holds_its_color_lands_artifacts_and_gold_cards() -> void:
	var green: Array = ArcaneInk.reveal_list("G")
	assert_true(green.has("Grizzly Bears"))
	assert_true(green.has("Ornithopter"), "an artifact")
	assert_true(green.has("Mishra's Factory"), "a land")
	assert_false(green.has("Lightning Bolt"))
	assert_false(green.has("Forest"), "never a basic land")
	assert_false(ArcaneInk.reveal_list("W").has("Sol'kanar the Swamp King"))
	for color in ["U", "B", "R"]:
		assert_true(ArcaneInk.reveal_list(color).has("Sol'kanar the Swamp King"), "a gold card in each of its colors")
	for card_name in green:
		assert_true(ArcaneInk.eligible(card_name, "G"), card_name)


func test_a_reveal_draws_commons_uncommons_and_rares_as_ten_three_one() -> void:
	var tally := {"common": 0, "uncommon": 0, "rare": 0, "special": 0}
	for i in 2800:
		var drawn := ArcaneInk.draw_card("U", ArcaneInk.rng)
		tally[String(drawn["rarity"])] += 1
		assert_true(ArcaneInk.eligible(String(drawn["card"]), "U"))
		if not ArcaneInk.eligible(String(drawn["card"]), "U"): break
	assert_almost_eq(float(tally["common"]) / 2800.0, 10.0 / 14.0, 0.04)
	assert_almost_eq(float(tally["uncommon"]) / 2800.0, 3.0 / 14.0, 0.04)
	assert_almost_eq(float(tally["rare"] + tally["special"]) / 2800.0, 1.0 / 14.0, 0.03)


func test_reveal_a_card_spends_fifteen_of_one_color_and_keeps_the_card() -> void:
	ArcaneInk._give_ink(_alice, {"G": 29, "R": 40})
	var first := ArcaneInk.reveal_card(_alice, "G")
	assert_true(bool(first["ok"]), String(first["why"]))
	assert_true(ArcaneInk.eligible(String(first["card"]), "G"))
	assert_true(String(first["rarity"]) in ["common", "uncommon", "rare", "special"])
	assert_true(bool(first["new"]), "the first copy")
	assert_eq(_ink(_alice)["G"], 14)
	assert_eq(int(ArcaneInk.of(_alice)["collection"][String(first["card"])]), 1, "in the collection at once")
	var refused := ArcaneInk.reveal_card(_alice, "G")
	assert_false(bool(refused["ok"]))
	assert_eq(String(refused["why"]), "Not enough green ink.")
	assert_eq(_ink(_alice)["G"], 14, "nothing spent")
	assert_false(bool(ArcaneInk.reveal_card(_alice, "X")["ok"]), "no such color")
	assert_false(bool(ArcaneInk.reveal_card("", "R")["ok"]), "a guest has no ink")
	assert_eq(_ink(_alice)["R"], 40)


func test_a_second_copy_is_not_new() -> void:
	ArcaneInk._give_cards(_alice, ["Grizzly Bears"])
	assert_false(ArcaneInk._is_new(ArcaneInk.of(_alice)["collection"], "Grizzly Bears"))
	assert_true(ArcaneInk._is_new(ArcaneInk.of(_alice)["collection"], "Llanowar Elves"))


# ---------------------------------------------------- open a booster --

func test_a_booster_is_sealed_pools_shape_commons_first_the_rare_last() -> void:
	ArcaneInk._give_ink(_alice, {"W": 20, "U": 20, "G": 30})
	var opened := ArcaneInk.open_booster(_alice, {"W": 20, "U": 20, "G": 20})
	assert_true(bool(opened["ok"]), String(opened["why"]))
	var cards: Array = opened["cards"]
	assert_eq(cards.size(), 15)
	for i in 10: assert_eq(String(cards[i]["rarity"]), "common", "card %d" % i)
	assert_true(SealedPool.LAND_NAMES.has(String(cards[10]["card"])), "the basic land")
	for i in [11, 12, 13]: assert_eq(String(cards[i]["rarity"]), "uncommon", "card %d" % i)
	assert_true(String(cards[14]["rarity"]) in ["rare", "special"], "the rare last")
	assert_eq(_ink(_alice), {"W": 0, "U": 0, "B": 0, "R": 0, "G": 10})
	var collection: Dictionary = ArcaneInk.of(_alice)["collection"]
	var names := {}
	for each in cards:
		names[String(each["card"])] = int(names.get(String(each["card"]), 0)) + 1
		assert_true(bool(each["new"]) or names[String(each["card"])] > 1, "all new to a fresh collection")
	for card_name in names: assert_eq(int(collection[card_name]), int(names[card_name]))
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), 15)


func test_a_booster_refuses_a_wrong_mix_and_spends_nothing() -> void:
	ArcaneInk._give_ink(_alice, {"R": 70})
	for mix in [{"R": 59}, {"R": 61}, {"R": 70, "G": -10}, {"X": 60}, {"G": 60}, {"R": 30.5, "G": 29.5}, {}]:
		var refused := ArcaneInk.open_booster(_alice, mix)
		assert_false(bool(refused["ok"]), str(mix))
		assert_ne(String(refused["why"]), "", str(mix))
	assert_eq(String(ArcaneInk.open_booster(_alice, {"G": 60})["why"]), "Not enough green ink.")
	assert_eq(String(ArcaneInk.open_booster(_alice, {"R": 59})["why"]), "A booster takes 60 ink in all.")
	assert_eq(_ink(_alice)["R"], 70)
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), 0)
	assert_true(bool(ArcaneInk.open_booster(_alice, {"R": 60})["ok"]))
	assert_eq(_ink(_alice)["R"], 10, "ink never expires: what is left stays")


# --------------------------------------------- a card whose pack went --

func test_a_card_not_installed_stays_by_name_and_comes_back() -> void:
	ArcaneInk._give_cards(_alice, ["Grizzly Bears", SYNTHETIC, SYNTHETIC])
	var shown := ArcaneInk.of(_alice)
	assert_eq(shown["missing"], [SYNTHETIC])
	assert_eq(int(shown["collection"][SYNTHETIC]), 2, "kept by name with its count")
	assert_eq(int(shown["cards"]), 3)
	assert_eq(int(shown["unique"]), 2)
	assert_eq(ArcaneInk.owned_counts(_alice), {"Grizzly Bears": 1}, "the Deck Builder's cards: the installed ones")
	CardRegistry.register(CardData.new(SYNTHETIC, "{G}", Mtg.CardType.CREATURE))
	assert_eq(ArcaneInk.of(_alice)["missing"], [], "installed again: back")
	assert_eq(ArcaneInk.owned_counts(_alice), {"Grizzly Bears": 1, SYNTHETIC: 2})
	CardRegistry._cards.erase(SYNTHETIC)
	assert_eq(ArcaneInk.of(_alice)["missing"], [SYNTHETIC])


func test_no_cards_to_discover_refuses_kindly() -> void:
	assert_eq(ArcaneInk.draw_card("G", ArcaneInk.rng, {"common": [], "uncommon": [], "rare": []}), {})
	assert_eq(String(ArcaneInk.WHY_NO_CARDS), "There are no cards to discover.")
