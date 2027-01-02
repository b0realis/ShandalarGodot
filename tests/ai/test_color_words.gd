extends GameTest
## THE COMPUTER CHANGES A COLOR WORD FOR WHAT IT DOES (2027-01-02, left over
## from GitHub issue #74): Sleight of Mind and Mind Bend on a creature with
## protection from a color. engine/ai/text_words.gd, [member
## AiProfile.names_color_words]. Seat 0 is the computer; the OFF arm is the
## computer as it was.

const TEXT_WORDS := preload("res://engine/ai/text_words.gd")
const PRESETS := ["apprentice", "magician", "sorcerer", "wizard"]
const COLORS: Array[String] = ["color_word"]


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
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
	profile.names_color_words = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _play(ai: AiPlayer) -> void:
	advance_to_step(Mtg.Step.MAIN1)
	for i in 30:
		if g.current_step() != Mtg.Step.MAIN1 or g.game_over or g.awaiting_choice != null:
			return
		if g.priority_player == 0:
			ai.act(g)
		else:
			g.pass_priority(1)


func _lands(card_name: String, count: int) -> void:
	for i in count:
		put_battlefield(0, card_name)


func _best(ai: AiPlayer, inst: CardInstance) -> Dictionary:
	return TEXT_WORDS.best(g, ai, inst, COLORS)


## Our white hand against their Black Knight.
func _their_knight() -> CardInstance:
	_lands("Island", 1)
	_lands("Plains", 1)
	var knight := put_battlefield(1, "Black Knight")
	give_hand(0, "Swords to Plowshares")
	return knight


func test_their_knight_loses_white_before_our_white_removal() -> void:
	for preset in PRESETS:
		before_each()
		var knight := _their_knight()
		var sleight := give_hand(0, "Sleight of Mind")
		_play(_pilot(preset))
		assert_eq(sleight.zone, Mtg.Zone.GRAVEYARD, preset)
		# The easier presets cast the Swords at once; the others hold it, ready.
		if knight.zone == Mtg.Zone.BATTLEFIELD:
			assert_eq(knight.text_changes.size(), 1, preset)
			assert_eq(knight.text_protection() & (Mtg.ManaColor.W | Mtg.ManaColor.U), 0,
				"%s: not white, and not blue, which we play too" % preset)
		else:
			assert_eq(knight.zone, Mtg.Zone.EXILE, preset)


func test_their_knight_keeps_its_word_when_nothing_of_ours_is_stopped() -> void:
	_lands("Island", 2)
	put_battlefield(1, "Black Knight")
	var sleight := give_hand(0, "Sleight of Mind")
	_play(_pilot())
	assert_eq(sleight.zone, Mtg.Zone.HAND, "a blue hand has no use for it")


func test_our_knight_takes_the_color_of_its_blockers() -> void:
	_lands("Island", 1)
	var knight := put_battlefield(0, "White Knight")
	put_battlefield(1, "Hill Giant")
	put_battlefield(1, "Hurloon Minotaur")
	var sleight := give_hand(0, "Sleight of Mind")
	_play(_pilot())
	assert_eq(sleight.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(knight.text_protection(), Mtg.ManaColor.R, "no red creature blocks it")


func test_our_knight_keeps_the_word_that_works() -> void:
	_lands("Island", 1)
	var knight := put_battlefield(0, "White Knight")
	put_battlefield(1, "Scathe Zombies")
	var sleight := give_hand(0, "Sleight of Mind")
	_play(_pilot())
	assert_eq(sleight.zone, Mtg.Zone.HAND)
	assert_eq(knight.text_protection(), Mtg.ManaColor.B)


func test_an_aura_that_holds_our_knight_falls_off() -> void:
	_lands("Island", 1)
	var knight := put_battlefield(0, "White Knight")
	var pacifism := give_hand(1, "Pacifism")
	g.attach_aura_from_anywhere(pacifism, knight, 1)
	assert_eq(pacifism.attached_to, knight.id, "control")
	give_hand(0, "Sleight of Mind")
	_play(_pilot())
	assert_eq(knight.text_protection(), Mtg.ManaColor.W)
	assert_eq(pacifism.zone, Mtg.Zone.GRAVEYARD)


func test_our_own_aura_weighs_against_its_color() -> void:
	var knight := put_battlefield(0, "White Knight")
	put_battlefield(1, "Savannah Lions")
	var ai := _pilot()
	var bare := _best(ai, knight)
	assert_eq(bare.to, "white", "control: their only creature is white")
	g.attach_aura_from_anywhere(give_hand(0, "Holy Strength"), knight, 0)
	var worn: float = TEXT_WORDS.protection(g, ai, knight, Mtg.ManaColor.W)
	knight.attachments.clear()
	assert_gt(TEXT_WORDS.protection(g, ai, knight, Mtg.ManaColor.W), worn, "the Strength would fall off")


func test_ground_blockers_are_nothing_to_a_flier() -> void:
	var ai := _pilot()
	put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	var angel := put_battlefield(0, "Serra Angel")
	assert_gt(TEXT_WORDS.protection(g, ai, giant, Mtg.ManaColor.G), TEXT_WORDS.protection(g, ai, angel, Mtg.ManaColor.G),
		"the Giant gets past the Bears; the Angel did already")
	assert_gt(TEXT_WORDS.protection(g, ai, angel, Mtg.ManaColor.G), 0.0, "they can't hurt it, still")


func test_mind_bend_takes_the_better_of_the_two_kinds() -> void:
	_lands("Island", 1)
	put_battlefield(1, "Swamp")
	var knight := put_battlefield(0, "White Knight")
	put_battlefield(1, "Hill Giant")
	put_battlefield(1, "Hurloon Minotaur")
	var bend := give_hand(0, "Mind Bend")
	_play(_pilot())
	assert_eq(bend.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(knight.text_protection(), Mtg.ManaColor.R, "the color word")
	before_each()
	_lands("Island", 1)
	put_battlefield(0, "Segovian Leviathan")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Grizzly Bears")
	bend = give_hand(0, "Mind Bend")
	_play(_pilot())
	assert_eq(bend.zone, Mtg.Zone.GRAVEYARD)
	var changed := g.all_battlefield().filter(func(i: CardInstance) -> bool: return not i.text_changes.is_empty())
	assert_eq(changed.size(), 1)
	if changed.size() == 1:
		assert_eq(String(changed[0].text_changes[0]["kind"]), "land_type", "the land type's word")


func test_a_granted_protection_is_no_word_of_the_text() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	g.attach_aura_from_anywhere(give_hand(0, "Black Ward"), bears, 0)
	assert_ne(bears.cur_protection, 0, "control")
	assert_eq(_best(_pilot(), bears).from, "")
	for card_name in ["Mind Bend", "Sleight of Mind"]:
		var spell := give_hand(0, card_name)
		assert_false(g.target_legal_at(spell.data.spell_effects[0].target_spec, TargetRef.card(bears), spell, 0, []), card_name)


func test_off_it_throws_the_spell_at_the_first_knight() -> void:
	_lands("Island", 2)
	put_battlefield(1, "Black Knight")
	var sleight := give_hand(0, "Sleight of Mind")
	_play(_pilot("wizard", false))
	assert_eq(sleight.zone, Mtg.Zone.GRAVEYARD, "as it was: for nothing")


func test_every_preset_has_it() -> void:
	for preset in PRESETS:
		assert_true(_preset(preset).names_color_words, preset)
	assert_false(AiProfile.new().names_color_words)
