extends GameTest
## GitHub issues #71 and #74 (2027-01-02).
##
## #71: with a Segovian Leviathan (islandwalk) and an Island Fish Jasconius
## ("can't attack unless defending player controls an Island") on its side the
## computer's Phantasmal Terrain named Plains; the second one, a turn later,
## named Island.
##
## #74: it cast a Magical Hack on a land already under its own Phantasmal
## Terrain, and a Terrain on a land it had hacked.
##
## engine/ai/land_types.gd, [member AiProfile.names_land_types]. Seat 0 is the
## computer; the OFF arm is the computer as it was.

const LAND_TYPES := preload("res://engine/ai/land_types.gd")
const TEXT_WORDS := preload("res://engine/ai/text_words.gd")
const PRESETS := ["apprentice", "magician", "sorcerer", "wizard"]


func before_each() -> void:
	for id in ["pack-8", "pack-10"]: CardPacks.set_enabled(id, true)
	super()
	g.rules.set_edition("modern")


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _preset(preset_name: String) -> AiProfile:
	match preset_name:
		"apprentice": return AiProfile.apprentice()
		"magician": return AiProfile.magician()
		"sorcerer": return AiProfile.sorcerer()
	return AiProfile.wizard()


func _pilot(preset_name := "wizard", on := true) -> AiPlayer:
	var profile := _preset(preset_name)
	profile.mistake_chance = 0.0
	profile.names_land_types = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## The computer plays its first main phase out (the other seat only passes).
func _play(ai: AiPlayer) -> void:
	advance_to_step(Mtg.Step.MAIN1)
	for i in 30:
		if g.current_step() != Mtg.Step.MAIN1 or g.game_over:
			return
		if g.awaiting_choice != null:
			return
		if g.priority_player == 0:
			ai.act(g)
		else:
			g.pass_priority(1)


func _islands(count: int) -> void:
	for i in count:
		put_battlefield(0, "Island")


## The reporter's side: a red and green table, Hammerheim among its lands.
func _their_side() -> Dictionary:
	var out := {"hammerheim": put_battlefield(1, "Hammerheim")}
	for card_name in ["Mountain", "Forest", "Forest"]:
		put_battlefield(1, card_name)
	out["bears"] = put_battlefield(1, "Grizzly Bears")
	put_battlefield(1, "Hill Giant")
	return out


func _terrained() -> Array:
	var out: Array = []
	for land in g.players[1].battlefield:
		for id in land.attachments:
			if g.find_instance(id).data.card_name == "Phantasmal Terrain":
				out.append(land)
	return out


func _types(land: CardInstance) -> Array:
	return LAND_TYPES.TYPES.filter(func(t: String) -> bool: return land.has_subtype(t))


# ----------------------------------------------------------- #71: the type --

func test_the_report_names_island_the_first_time() -> void:
	for preset in PRESETS:
		before_each()
		_islands(4)
		put_battlefield(0, "Segovian Leviathan")
		put_battlefield(0, "Island Fish Jasconius")
		_their_side()
		give_hand(0, "Phantasmal Terrain")
		_play(_pilot(preset))
		var worn := _terrained()
		assert_eq(worn.size(), 1, preset)
		if not worn.is_empty():
			assert_eq(_types(worn[0]), ["island"], preset)
			assert_eq(worn[0].data.card_name, "Hammerheim", "and the land that does the most besides")


func test_off_it_names_the_type_they_have_least_of() -> void:
	_islands(4)
	put_battlefield(0, "Segovian Leviathan")
	_their_side()
	give_hand(0, "Phantasmal Terrain")
	_play(_pilot("wizard", false))
	assert_eq(_types(_terrained()[0]), ["plains"])


func test_the_type_follows_the_walk() -> void:
	_islands(2)
	put_battlefield(0, "Bog Wraith")
	_their_side()
	var ai := _pilot()
	var forest: CardInstance = g.players[1].battlefield[2]
	assert_eq(LAND_TYPES.best_type(g, ai, forest)[0], "swamp")
	put_battlefield(1, "Swamp")
	assert_ne(LAND_TYPES.best_type(g, ai, forest)[0], "swamp", "they have one: nothing more opens")


func test_a_creature_still_in_hand_counts_too() -> void:
	_their_side()
	var ai := _pilot()
	var forest: CardInstance = g.players[1].battlefield[2]
	assert_ne(LAND_TYPES.best_type(g, ai, forest)[0], "swamp")
	give_hand(0, "Bog Wraith")
	assert_eq(LAND_TYPES.best_type(g, ai, forest)[0], "swamp")


func test_the_only_island_our_creatures_need_is_left_alone() -> void:
	put_battlefield(0, "Sea Serpent")
	_their_side()
	var ai := _pilot()
	var island := put_battlefield(1, "Island")
	for type in ["plains", "swamp", "mountain", "forest"]:
		assert_lt(LAND_TYPES.worth(g, ai, island, [type]), 0.0, type)


func test_a_creature_that_lives_by_the_land_goes_with_it() -> void:
	_islands(2)
	_their_side()
	put_battlefield(1, "Island")
	var fish := put_battlefield(1, "Island Fish Jasconius")
	give_hand(0, "Phantasmal Terrain")
	_play(_pilot())
	assert_eq(_terrained().map(func(l: CardInstance) -> String: return l.data.card_name), ["Island"])
	assert_eq(fish.zone, Mtg.Zone.GRAVEYARD)


func test_no_color_they_are_short_of_is_handed_to_them() -> void:
	put_battlefield(1, "Forest")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Savannah Lions")
	put_battlefield(1, "Hill Giant")
	var ai := _pilot()
	var named: String = LAND_TYPES.best_type(g, ai, g.players[1].battlefield[0])[0]
	assert_true(named in ["island", "swamp"], "white and red they hold cards for: %s" % named)


func test_lifetap_wants_a_forest() -> void:
	put_battlefield(1, "Mountain")
	put_battlefield(1, "Mountain")
	var ai := _pilot()
	var mountain: CardInstance = g.players[1].battlefield[0]
	assert_ne(LAND_TYPES.best_type(g, ai, mountain)[0], "forest")
	put_battlefield(0, "Lifetap")
	assert_eq(LAND_TYPES.best_type(g, ai, mountain)[0], "forest")


func test_an_aura_of_one_type_is_kept_where_it_changes_nothing() -> void:
	put_battlefield(0, "Swamp")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	var held := give_hand(0, "Evil Presence")
	_play(_pilot())
	assert_eq(held.zone, Mtg.Zone.HAND)
	g.active_player = 0
	put_battlefield(1, "Forest")
	var aim := LAND_TYPES.pick(g, _pilot(), held, held.data.aura_target, 0, [])
	assert_eq(g.find_instance(aim.instance_id).data.card_name, "Forest")


func test_what_sets_a_type_is_read_off_the_card() -> void:
	assert_eq(LAND_TYPES.aura_types(CardRegistry.get_card("Evil Presence")), ["swamp"])
	assert_eq(LAND_TYPES.aura_types(CardRegistry.get_card("Lingering Mirage")), ["island"])
	assert_eq(LAND_TYPES.aura_types(CardRegistry.get_card("Phantasmal Terrain")).size(), 5)
	for other in ["Wild Growth", "Psychic Venom", "Blood Moon", "Conversion", "Island"]:
		assert_eq(LAND_TYPES.aura_types(CardRegistry.get_card(other)), [], other)
	var wizard := AiProfile.wizard()
	for row in [["Magical Hack", ["land_type"]], ["Sleight of Mind", ["color_word"]],
			["Mind Bend", ["land_type", "color_word"]], ["Lightning Bolt", []]]:
		assert_eq(TEXT_WORDS.kinds(CardRegistry.get_card(row[0]).spell_effects[0], wizard), row[1], row[0])


# ----------------------------------------------------- #74: one change each --

func _terrain_on(land: CardInstance, type: int) -> CardInstance:
	var aura := give_hand(0, "Phantasmal Terrain")
	aura.memory["type"] = type
	g.attach_aura_from_anywhere(aura, land, 0)
	aura.memory["type"] = type
	g.recalculate()
	return aura


func test_no_hack_on_a_land_under_a_terrain() -> void:
	_islands(2)
	var forest := put_battlefield(1, "Forest")
	_terrain_on(forest, 0)
	assert_eq(_types(forest), ["plains"])
	var hack := give_hand(0, "Magical Hack")
	var ai := _pilot()
	assert_true(LAND_TYPES.is_set(g, forest))
	_play(ai)
	assert_eq(hack.zone, Mtg.Zone.HAND, "it would change nothing")
	assert_eq(forest.text_changes, [])


func test_off_the_hack_is_thrown_away() -> void:
	_islands(2)
	var forest := put_battlefield(1, "Forest")
	_terrain_on(forest, 0)
	var hack := give_hand(0, "Magical Hack")
	_play(_pilot("wizard", false))
	assert_eq(hack.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(_types(forest), ["plains"], "the land is what the Terrain says")


func test_no_terrain_on_a_land_already_hacked() -> void:
	_islands(2)
	var forest := put_battlefield(1, "Forest")
	put_battlefield(1, "Grizzly Bears")
	g.change_text(forest, "land_type", "forest", "island")
	assert_false(LAND_TYPES.is_set(g, forest), "a word is not an Aura")
	var terrain := give_hand(0, "Phantasmal Terrain")
	_play(_pilot())
	assert_eq(terrain.zone, Mtg.Zone.HAND, "it makes no green already")


func test_the_second_change_goes_to_the_next_land() -> void:
	_islands(4)
	var first := put_battlefield(1, "Forest")
	var second := put_battlefield(1, "Forest")
	put_battlefield(1, "Grizzly Bears")
	give_hand(0, "Phantasmal Terrain")
	give_hand(0, "Magical Hack")
	_play(_pilot())
	assert_false(first.has_subtype("forest"))
	assert_false(second.has_subtype("forest"))


func test_a_second_change_that_opens_the_attack_is_made() -> void:
	_islands(2)
	put_battlefield(0, "Segovian Leviathan")
	var forest := put_battlefield(1, "Forest")
	put_battlefield(1, "Grizzly Bears")
	_terrain_on(forest, 0)
	give_hand(0, "Phantasmal Terrain")
	_play(_pilot())
	assert_eq(_types(forest), ["island"])


# --------------------------------------------------------------- the words --

func test_a_hack_names_what_it_is_for() -> void:
	_islands(1)
	put_battlefield(0, "Segovian Leviathan")
	_their_side()
	give_hand(0, "Magical Hack")
	_play(_pilot())
	var hacked := g.all_battlefield().filter(func(i: CardInstance) -> bool: return not i.text_changes.is_empty())
	assert_eq(hacked.size(), 1)
	if hacked.size() == 1:
		var change: Dictionary = hacked[0].text_changes[0]
		if hacked[0].is_land():
			assert_eq(change["to"], "island", "their land opens to the Leviathan")
		else:
			assert_eq([change["from"], change["to"]], ["island", "mountain"], "or the Leviathan walks their land")


func test_their_landwalk_is_turned_from_our_lands() -> void:
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Grizzly Bears")
	var wraith := put_battlefield(1, "Bog Wraith")
	var ai := _pilot()
	var word := LAND_TYPES.best_word(g, ai, wraith)
	assert_eq(word[0], "swamp")
	assert_ne(word[1], "swamp")
	assert_gt(float(word[2]), TEXT_WORDS.WORD_BAR)
	g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i.is_creature())[0].tapped = true
	assert_eq(LAND_TYPES.best_word(g, ai, wraith, "forest")[0], "", "it has no such word")


func test_a_question_of_another_card_is_left_alone() -> void:
	var ai := _pilot()
	assert_eq(LAND_TYPES.answer(g, ai, "Choose a basic land type for Giant Slug",
		["Plains", "Island", "Swamp", "Mountain", "Forest"]), -1)
	assert_eq(LAND_TYPES.answer(g, ai, "Choose a color", ["White", "Blue"]), -1)
	assert_eq(TEXT_WORDS.answer(g, ai, "Sleight of Mind: White becomes which color?", ["Blue", "Black"]), -1,
		"nothing is resolving")


func test_every_preset_has_it() -> void:
	for preset in PRESETS:
		assert_true(_preset(preset).names_land_types, preset)
	assert_false(AiProfile.new().names_land_types)
