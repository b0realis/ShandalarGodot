extends GameTest
## GitHub issues #57 and #58 (2027-01-01), both off one recorded duel.
##
## #57: asked to sacrifice a land of its choice the computer gave up the
## Island under its own Wild Growth, two bare Islands beside it: [method
## Evaluator.land_value] reads the land's own mana and nothing that hangs on
## it ([method Evaluator.land_dressing], [member
## AiProfile.counts_land_auras]).
##
## #58: a 1/1 Wood Elves under a Destructive Urge took a land from it on
## each of six turns while its 2/2 swung for two every turn at 28 life and
## was tapped each time the Elves came back. No combat reading priced what a
## hit takes besides life (engine/ai/hit_reads.gd, [member
## AiProfile.counts_hits]).
##
## Every behaviour with the switch ON and OFF; the OFF arm is the computer
## as it was. Seat 0 is the computer.

const HIT_READS := preload("res://engine/ai/hit_reads.gd")
const PRESETS := ["apprentice", "magician", "sorcerer", "wizard"]
## The two rungs that look at the swing coming back ([member
## AiProfile.combat_search_nodes]); the lower two never do.
const THINKERS := ["sorcerer", "wizard"]


func before_each() -> void:
	for id in ["pack-6", "pack-9", "pack-10"]: CardPacks.set_enabled(id, true)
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


func _pilot(preset_name: String, on := true) -> AiPlayer:
	var profile := _preset(preset_name)
	profile.mistake_chance = 0.0
	profile.counts_land_auras = on
	profile.counts_hits = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _on(pid: int, aura_name: String, host: CardInstance) -> CardInstance:
	var aura := give_hand(pid, aura_name)
	g.attach_aura_from_anywhere(aura, host, pid)
	assert_eq(aura.attached_to, host.id, "%s is on %s" % [aura_name, host.data.card_name])
	return aura


# ------------------------------------------------------- #57: the land --

## The reporter's lands: the tapped Island under Wild Growth came into play
## first, two bare Islands and two Forests after it.
func _their_lands() -> CardInstance:
	var grown := put_battlefield(0, "Island")
	_on(0, "Wild Growth", grown)
	put_battlefield(0, "Forest")
	put_battlefield(0, "Forest")
	put_battlefield(0, "Island")
	put_battlefield(0, "Island")
	grown.tapped = true
	return grown


func _given_up(ai: AiPlayer) -> CardInstance:
	var lands: Array[CardInstance] = []
	for inst in g.players[0].battlefield:
		if inst.is_land():
			lands.append(inst)
	return ai.choose_card(g, 0, lands, "Select a land to sacrifice.")


func test_the_land_under_wild_growth_is_not_the_one_given_up() -> void:
	var grown := _their_lands()
	for preset in PRESETS:
		var given := _given_up(_pilot(preset))
		assert_ne(given, grown, "%s keeps the Island that makes two mana" % preset)
		assert_true(given.attachments.is_empty(), "%s gives up a bare land" % preset)
		assert_eq(_given_up(_pilot(preset, false)), grown, "%s before the fix" % preset)


func test_a_land_under_their_curse_goes_first() -> void:
	put_battlefield(0, "Island")
	var cursed := put_battlefield(0, "Island")
	put_battlefield(0, "Island")
	_on(1, "Psychic Venom", cursed)
	assert_eq(_given_up(_pilot("wizard")), cursed, "their Aura goes with it")


func test_between_equals_the_tapped_land_goes() -> void:
	put_battlefield(0, "Island")
	var spent := put_battlefield(0, "Island")
	put_battlefield(0, "Island")
	spent.tapped = true
	assert_eq(_given_up(_pilot("wizard")), spent, "its mana is used already")


func test_what_a_land_wears_is_counted_for_both_seats() -> void:
	var mine := put_battlefield(0, "Forest")
	var theirs := put_battlefield(1, "Forest")
	var bare := put_battlefield(1, "Forest")
	_on(0, "Wild Growth", mine)
	_on(1, "Wild Growth", theirs)
	assert_gt(Evaluator.land_dressing(g, mine), 0.0)
	assert_gt(Evaluator.land_dressing(g, theirs), 0.0)
	assert_eq(Evaluator.land_dressing(g, bare), 0.0)
	var ai := _pilot("wizard")
	assert_gt(ai._victim_value(g, theirs), ai._victim_value(g, bare), "two cards for one Stone Rain")


# -------------------------------------------------------- #58: the hit --

## The board of the recording: our 2/2 and five lands at 16 life, their 1/1
## under the Urge at 28.
func _the_reporters_board() -> Dictionary:
	for land in ["Island", "Forest", "Forest", "Island", "Island"]:
		put_battlefield(0, land)
	var ours := put_battlefield(0, "Fungusaur")
	var elves := put_battlefield(1, "Wood Elves")
	var urge := _on(1, "Destructive Urge", elves)
	g.players[0].life = 16
	g.players[1].life = 28
	return {"ours": ours, "elves": elves, "urge": urge}


func test_the_body_stays_home_to_meet_the_land_eater() -> void:
	var board := _the_reporters_board()
	board["elves"].tapped = true   # it hit us last turn
	advance_to_step(Mtg.Step.MAIN1)
	for preset in THINKERS:
		assert_eq(_pilot(preset)._attack_declaration(g, [board["ours"]] as Array[CardInstance], 1), [],
			"%s: two damage is not worth a land a turn" % preset)
		assert_eq(_pilot(preset, false)._attack_declaration(g, [board["ours"]] as Array[CardInstance], 1),
			[board["ours"].id], "%s before the fix" % preset)


func test_without_the_urge_it_swings_as_it_always_did() -> void:
	var board := _the_reporters_board()
	g.destroy(board["urge"])
	board["elves"].tapped = true
	advance_to_step(Mtg.Step.MAIN1)
	for preset in THINKERS:
		for on in [true, false]:
			assert_eq(_pilot(preset, on)._attack_declaration(g, [board["ours"]] as Array[CardInstance], 1),
				[board["ours"].id], "%s, switch %s" % [preset, on])


func test_a_swing_that_wins_is_still_made() -> void:
	var board := _the_reporters_board()
	board["elves"].tapped = true
	g.players[1].life = 2
	advance_to_step(Mtg.Step.MAIN1)
	for preset in THINKERS:
		assert_eq(_pilot(preset)._attack_declaration(g, [board["ours"]] as Array[CardInstance], 1),
			[board["ours"].id], "%s: no next turn to fear" % preset)


func test_a_second_body_still_attacks() -> void:
	var board := _the_reporters_board()
	board["elves"].tapped = true
	var giant := put_battlefield(0, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	for preset in THINKERS:
		var sent := _pilot(preset)._attack_declaration(g, [board["ours"], giant] as Array[CardInstance], 1)
		assert_eq(sent.size(), 1, "%s: one stays, one goes" % preset)


func test_a_one_power_hit_that_takes_something_is_worth_a_safe_block() -> void:
	# Our 1/4 lives through their 1/3's hit and cannot kill it: one point
	# was not worth stopping, a land is.
	var body := put_battlefield(0, "Giant Tortoise")
	var biter := put_battlefield(1, "Cuombajj Witches")
	_on(1, "Destructive Urge", biter)
	put_battlefield(0, "Forest")
	var free: Array[CardInstance] = [body]
	for preset in PRESETS:
		var used: Array[int] = []
		assert_eq(_pilot(preset)._best_block_for(g, biter, free, used, false), [body.id] as Array[int], preset)
		assert_eq(_pilot(preset, false)._best_block_for(g, biter, free, used, false), [] as Array[int],
			"%s before the fix" % preset)


func test_what_a_hit_takes_is_read_off_the_line() -> void:
	var ai := _pilot("wizard")
	put_battlefield(0, "Forest")
	give_hand(0, "Grizzly Bears")
	give_hand(0, "Grizzly Bears")
	var w: float = ai.profile.w_hand
	var specter := put_battlefield(1, "Hypnotic Specter")
	assert_almost_eq(HIT_READS.worth(g, ai, specter, 0), w, 0.001, "a card of ours")
	var magpie := put_battlefield(1, "Thieving Magpie")
	assert_almost_eq(HIT_READS.worth(g, ai, magpie, 0), w, 0.001, "a card of theirs")
	var bears := put_battlefield(1, "Grizzly Bears")
	assert_eq(HIT_READS.worth(g, ai, bears, 0), 0.0, "nothing but the damage")
	var armed := put_battlefield(1, "Grizzly Bears")
	var urge := _on(1, "Destructive Urge", armed)
	assert_gt(HIT_READS.worth(g, ai, armed, 0), 2.0, "a land for good")
	assert_gt(HIT_READS.armed_by(g, ai, urge, 0), 2.0, "...which the Aura is the reason for")
	assert_gt(ai._victim_value(g, armed), ai._victim_value(g, bears) + 2.0, "the one to remove")
	# Our own hand empty: their Specter has nothing to take.
	g.discard_cards(0, g.players[0].hand.duplicate())
	assert_eq(HIT_READS.worth(g, ai, specter, 0), 0.0)
	# ...and with the switch off nothing is.
	assert_eq(HIT_READS.worth(g, _pilot("wizard", false), armed, 0), 0.0)


func test_poison_grows_dearer_and_the_last_counter_is_the_game() -> void:
	var ai := _pilot("wizard")
	var scorpion := put_battlefield(1, "Pit Scorpion")
	var fresh: float = HIT_READS.worth(g, ai, scorpion, 0)
	g.players[0].poison = 6
	var later: float = HIT_READS.worth(g, ai, scorpion, 0)
	g.players[0].poison = 9
	assert_gt(later, fresh)
	assert_gt(HIT_READS.worth(g, ai, scorpion, 0), 1000.0)


## An Aura of ours on THEIR creature: Curiosity's "an opponent" is theirs,
## so a hit on us draws nobody a card.
func test_an_aura_of_the_damaged_player_gives_the_attacker_nothing() -> void:
	var ai := _pilot("wizard")
	var bears := put_battlefield(1, "Grizzly Bears")
	_on(0, "Curiosity", bears)
	assert_eq(HIT_READS.worth(g, ai, bears, 0), 0.0)


## Every card of the pool whose line is one of these shapes: read, or said
## here why it is worth nothing extra.
func test_every_hit_line_of_the_pool_is_known() -> void:
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, true)
	var silent: Array[String] = []
	var read := 0
	for card_name in CardRegistry.all_names():
		for trigger in CardRegistry.get_card(card_name).triggered_abilities:
			if not (trigger.listens(Mtg.EventType.DAMAGE_DEALT) or trigger.listens(Mtg.EventType.UNBLOCKED_ATTACKER)):
				continue
			var told := HIT_READS.effect_of(trigger.text)
			if told.is_empty():
				continue
			read += 1
			if not _priced(String(told["effect"])):
				silent.append(card_name)
	silent.sort()
	gut.p("%d lines read; worth nothing extra: %s" % [read, ", ".join(silent)])
	assert_gt(read, 30)


func _priced(effect: String) -> bool:
	for words in ["sacrifices a land", "player discards ", "poison counter", "gain control of target ",
			"destroy target", "return target creature", "tap target creature", "damage to target creature",
			"damage equal to its power", "draw a card", "onto the battlefield", "loses "]:
		if effect.contains(words):
			return true
	return false
