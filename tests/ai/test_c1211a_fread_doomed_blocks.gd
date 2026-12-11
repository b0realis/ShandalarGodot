extends GameTest
## THIS BODY DIES EITHER WAY, SO SPEND THEIR MANA, NOT MY LIFE (AI campaign
## 2026-12-11, fread R2; [member AiProfile.spends_their_mana];
## engine/ai/doomed_blocks.gd).
##
## Reproduced before a line was written, both on the Wizard's ladder:
##
##     their Frozen Shade 0/1 behind four Swamps attacks; ours a Grizzly
##     Bears. _best_block_for -> [] — the safe block asks `cur_power >= 2`,
##     and the Shade is pumped four times into our face.
##
##     their Pestilence behind two Swamps, their Hill Giant attacks; ours a
##     Grizzly Bears their next two {B} kill whenever they like.
##     _best_block_for -> [] — the Bears is kept for a sweep, and three
##     damage lands.
##
## Every behaviour is pinned with the switch on and off; off is the pilot as
## it was.


func _ai(on: bool, studies := false, seat := 0) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.spends_their_mana = on
	profile.studies_combat = studies
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


func _lands(seat: int, land_name: String, count: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for _i in count:
		out.append(put_battlefield(seat, land_name))
	return out


## The ladder's answer for one attacker, as a plain Array of blocker ids.
func _block(ai: AiPlayer, attacker: CardInstance, legal: Array,
		desperate := false) -> Array:
	var bodies: Array[CardInstance] = []
	bodies.assign(legal)
	var used: Array[int] = []
	var out: Array = []
	out.assign(ai._best_block_for(g, attacker, bodies, used, desperate))
	return out


func _choice(ai: AiPlayer, attacker: CardInstance, legal: Array) -> Dictionary:
	var attackers: Array[CardInstance] = [attacker]
	var bodies: Array[CardInstance] = []
	bodies.assign(legal)
	var used: Array[int] = []
	return ai._block_choice(g, attackers, bodies, used)


# ------------------------------------------------------------ the breath --

func test_the_shade_is_a_four_point_hit() -> void:
	var ai := _ai(true)
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	assert_eq(DOOMED.face_reach(g, ai, shade), 4, "every breath their Swamps pay for")
	put_battlefield(0, "Grizzly Bears")
	assert_eq(ai._pump_reach(g, shade), Vector2i(2, 2),
		"the kill-or-survive reading keeps its cap")
	assert_eq(DOOMED.face_reach(g, ai, shade), 4, "the face one does not")


func test_a_body_that_lives_through_the_printed_hit_stands_in_front_of_it() -> void:
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	assert_eq(_block(ai, shade, [bears]), [bears.id],
		"blocked, the Shade's breath kills a Bears and not our life")


func test_a_body_their_breath_cannot_kill_blocks_for_nothing() -> void:
	var ai := _ai(true)
	var treefolk := put_battlefield(0, "Ironroot Treefolk")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	assert_eq(_block(ai, shade, [treefolk]), [treefolk.id], "four breaths do not kill a 3/5")


func test_a_dear_body_is_not_spent_on_a_small_breath() -> void:
	# Two Swamps: a two-point hit at twenty life is not worth a Specter.
	var ai := _ai(true)
	var specter := put_battlefield(0, "Hypnotic Specter")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 2)
	assert_gt(Evaluator.permanent_value(specter, ai.profile), ai._face_damage_value(g, 2, 0))
	assert_eq(_block(ai, shade, [specter]), [])


func test_off_the_shade_walks_past_the_bears() -> void:
	var ai := _ai(false)
	var bears := put_battlefield(0, "Grizzly Bears")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	assert_eq(_block(ai, shade, [bears]), [])


func test_no_breath_and_the_bears_kills_it_either_way() -> void:
	# The Swamps tapped: the Shade is the 0/1 it looks like, and the Bears
	# kills it and lives on both arms (the ladder's first rung).
	var shade := put_battlefield(1, "Frozen Shade")
	for land in _lands(1, "Swamp", 4):
		land.tapped = true
	var bears := put_battlefield(0, "Grizzly Bears")
	var on := _ai(true)
	assert_eq(DOOMED.face_reach(g, on, shade), 0)
	var with_it := _block(on, shade, [bears])
	assert_eq(with_it, _block(_ai(false), shade, [bears]))
	assert_eq(with_it, [bears.id])


func test_without_reads_pumps_there_is_no_breath_to_read() -> void:
	var ai := _ai(true)
	ai.profile.reads_pumps = false
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	assert_eq(DOOMED.face_reach(g, ai, shade), 0)


func test_the_panic_line_counts_the_breath() -> void:
	# What the value blocks let through, plus the breath of every attacker
	# they leave unblocked ([method AiPlayer._block_choice]).
	var ai := _ai(true)
	var elves := put_battlefield(0, "Llanowar Elves")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	var attackers: Array[CardInstance] = [shade]
	assert_eq(DOOMED.unblocked_reach(g, ai, attackers, {}), 4)
	assert_eq(DOOMED.unblocked_reach(g, ai, attackers, {elves.id: shade.id}), 0,
		"a blocked Shade breathes at the blocker")
	assert_eq(DOOMED.unblocked_reach(g, _ai(false), attackers, {}), 0, "off: nothing added")


func test_at_eight_life_the_elves_stands_in_the_way() -> void:
	g.players[0].life = 8
	var ai := _ai(true)
	var elves := put_battlefield(0, "Llanowar Elves")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	assert_eq(_choice(ai, shade, [elves]).get(elves.id, -1), shade.id)


func test_off_at_eight_life_the_shade_breathes_at_our_face() -> void:
	g.players[0].life = 8
	var ai := _ai(false)
	var elves := put_battlefield(0, "Llanowar Elves")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	assert_true(_choice(ai, shade, [elves]).is_empty(), "nothing declared, four to the face")


func test_their_hand_is_not_read() -> void:
	# Hidden-hand substitution: what they hold changes nothing.
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	var shade := put_battlefield(1, "Frozen Shade")
	_lands(1, "Swamp", 4)
	var first := _block(ai, shade, [bears])
	give_hand(1, "Giant Growth")
	give_hand(1, "Dark Ritual")
	assert_eq(_block(ai, shade, [bears]), first)
	for card in g.players[1].hand.duplicate():
		g.players[1].hand.erase(card)
	give_hand(1, "Swamp")
	assert_eq(_block(ai, shade, [bears]), first)


# --------------------------------------------- the body swept anyway --

func _pestilence(swamps: int) -> CardInstance:
	put_battlefield(1, "Pestilence")
	_lands(1, "Swamp", swamps)
	return put_battlefield(1, "Hill Giant")


func test_a_bears_under_pestilence_and_two_swamps_is_swept_anyway() -> void:
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	_pestilence(2)
	assert_true(DOOMED.swept_anyway(g, ai, bears), "two {B} kill a 2/2")
	assert_false(DOOMED.swept_anyway(g, ai, giant), "and not a 3/3")


func test_one_swamp_does_not_doom_a_bears() -> void:
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	_pestilence(1)
	assert_false(DOOMED.swept_anyway(g, ai, bears))


func test_tapped_swamps_doom_nothing() -> void:
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Pestilence")
	for land in _lands(1, "Swamp", 3):
		land.tapped = true
	assert_false(DOOMED.swept_anyway(g, ai, bears))


func test_protection_from_black_is_not_swept() -> void:
	var ai := _ai(true)
	var knight := put_battlefield(0, "White Knight")
	_pestilence(3)
	assert_false(DOOMED.swept_anyway(g, ai, knight), "the damage is prevented")


func test_a_sweep_that_kills_their_own_bodies_too_is_no_doom() -> void:
	# Found in the Lab (Centaur Shaman): the Pestilence beside their 0/1
	# Carrion Ants costs them the Ants, so it is not a doom they hand out.
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	_pestilence(2)
	put_battlefield(1, "Carrion Ants")
	assert_false(DOOMED.swept_anyway(g, ai, bears))


func test_off_nothing_is_swept() -> void:
	var ai := _ai(false)
	var bears := put_battlefield(0, "Grizzly Bears")
	_pestilence(2)
	assert_false(DOOMED.swept_anyway(g, ai, bears))


func test_the_doomed_bears_blocks_for_nothing() -> void:
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	var attacker := _pestilence(2)
	assert_eq(_block(ai, attacker, [bears]), [bears.id], "three damage stopped for free")


func test_off_the_bears_is_kept_for_the_sweep() -> void:
	var ai := _ai(false)
	var bears := put_battlefield(0, "Grizzly Bears")
	var attacker := _pestilence(2)
	assert_eq(_block(ai, attacker, [bears]), [])


func test_the_study_prices_the_doomed_body_at_nothing() -> void:
	# The Sorcerer and the Wizard block through the combat study.
	var ai := _ai(true, true)
	var bears := put_battlefield(0, "Grizzly Bears")
	var attacker := _pestilence(2)
	assert_eq(_choice(ai, attacker, [bears]).get(bears.id, -1), attacker.id)


func test_off_the_study_keeps_the_bears_home() -> void:
	var ai := _ai(false, true)
	var bears := put_battlefield(0, "Grizzly Bears")
	var attacker := _pestilence(2)
	assert_false(_choice(ai, attacker, [bears]).has(bears.id))


func test_a_flier_sweep_does_not_doom_a_ground_body() -> void:
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Ifh-Bíff Efreet")
	_lands(1, "Forest", 3)
	assert_false(DOOMED.swept_anyway(g, ai, bears), "each creature WITH FLYING")


func test_the_lab_can_null_it() -> void:
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("spends_their_mana=off"), "")
	assert_false(profile.spends_their_mana)
	assert_eq(profile.apply_overrides("spends_their_mana=on"), "")
	assert_true(profile.spends_their_mana)
	assert_false(AiProfile.new().spends_their_mana, "a bare profile is the null")


const DOOMED := preload("res://engine/ai/doomed_blocks.gd")
