extends GameTest
## THE TEMPEST CARDS PLAYED PLAINLY (AI campaign 2026-12-11, ftmp; [member
## AiProfile.wakes_tempest_cards], engine/ai/tempest_idle.gd). Each card the
## 2026-12-09 idle-cards entry left — the pump discards (Vampire Hounds,
## Skyshroud Vampire, Canyon Drake), Flowstone Sculpture, Amok, Mind Over
## Matter, Volrath's Dungeon (ours and theirs), Mana Leech, Carrion Beetles,
## Tempting Licid — used in the plain position that wants it, with its null
## arm (the switch off: the pilot as at 5aac7d0e), the decisions a hidden
## zone could sway replayed with that zone changed (docs/fair-play.md), and
## the look-aheads leaving the board as they found it.

const TEMPEST_IDLE := preload("res://engine/ai/tempest_idle.gd")


func before_each() -> void:
	for id in ["pack-8", "pack-9", "pack-10"]: CardPacks.set_enabled(id, true)
	super()


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _ai(on := true, seat := 0) -> AiPlayer:
	var p := AiProfile.wizard()
	p.develops_late = false
	p.mistake_chance = 0.0
	p.wakes_tempest_cards = on
	var ai := AiPlayer.new(seat, p)
	g.set_agent(seat, ai)
	return ai


func _lands(pid: int, card_name: String, n: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for _i in n: out.append(put_battlefield(pid, card_name))
	return out


func _to_graveyard(pid: int, card_name: String) -> CardInstance:
	var inst := _make_instance(pid, card_name)
	inst.zone = Mtg.Zone.GRAVEYARD
	g.players[pid].graveyard.append(inst)
	return inst


## Act for [param ai] until [param needle] appears in a line or it passes;
## the line, or "".
func _act_until(ai: AiPlayer, needle: String) -> String:
	for _i in 10:
		var line := ai.act(g)
		if line.contains(needle) or line == "pass" or line == "":
			return line
		resolve_stack()
	return ""


## Seat 0 attacks with [param attacker]; seat 1 blocks with [param blocker]
## (null: no block); seat 0 holds priority in the declare-blockers step.
func _blocked(attacker: CardInstance, blocker: CardInstance) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {blocker.id: attacker.id} if blocker != null else {}))
	assert_eq(g.priority_player, 0)


## Until [param step] of seat [param active]'s turn, seat 0 holding priority
## with the stack empty.
func _to(active: int, step: int) -> void:
	var guard := 0
	while not (g.active_player == active and g.current_step() == step \
			and g.priority_player == 0 and g.stack.is_empty()) and guard < 600:
		_advance_once()
		guard += 1
	assert_lt(guard, 600, "reached %s of seat %d" % [Mtg.step_name(step), active])


func _lands_in_hand(pid: int) -> int:
	return g.players[pid].hand.filter(func(c: CardInstance) -> bool: return c.is_land()).size()


# ------------------------------------------------------------- the switch --

func test_every_preset_wakes_the_tempest_cards() -> void:
	# Measured: four Tempest decks against the five starters, Wizard against
	# Wizard, 200 games a pairing an arm, no pairing worse; of the 606 games
	# the switch changed, 67 won and 8 lost.
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(p.wakes_tempest_cards, p.profile_name)


func test_a_bare_profile_keeps_it_off() -> void:
	assert_false(AiProfile.new().wakes_tempest_cards)


# ------------------------------------------------------- the pump discards --

func test_vampire_hounds_throws_a_creature_card_to_win_the_block() -> void:
	var ai := _ai()
	var hounds := put_battlefield(0, "Vampire Hounds")
	var bears := give_hand(0, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	_blocked(hounds, giant)
	assert_eq(ai.act(g), "activated Vampire Hounds")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "the creature card paid for it")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(hounds.zone, Mtg.Zone.BATTLEFIELD, "4/4 lives through three")
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)


func test_null_arm_hounds_die_in_the_block() -> void:
	var ai := _ai(false)
	var hounds := put_battlefield(0, "Vampire Hounds")
	give_hand(0, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	_blocked(hounds, giant)
	assert_eq(ai.act(g), "pass")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(hounds.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)


func test_hounds_keep_the_card_for_two_points_at_the_face() -> void:
	var ai := _ai()
	var hounds := put_battlefield(0, "Vampire Hounds")
	give_hand(0, "Grizzly Bears")
	_blocked(hounds, null)
	assert_eq(ai.act(g), "pass", "two more damage at 20 life is not a card")
	assert_eq(g.players[0].hand.size(), 1)


func test_hounds_throw_the_card_for_the_lethal_point() -> void:
	var ai := _ai()
	var hounds := put_battlefield(0, "Vampire Hounds")
	give_hand(0, "Grizzly Bears")
	g.players[1].life = 4
	_blocked(hounds, null)
	assert_eq(ai.act(g), "activated Vampire Hounds")
	resolve_stack()
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(g.game_over)


func test_skyshroud_vampire_blocks_and_pumps() -> void:
	var ai := _ai(true, 1)
	var vampire := put_battlefield(1, "Skyshroud Vampire")   # 3/3 flier
	var fodder := give_hand(1, "Grizzly Bears")
	var angel := put_battlefield(0, "Serra Angel")           # 4/4 flier
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [angel.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {vampire.id: angel.id}))
	if g.priority_player == 0:
		assert_ok(g.pass_priority(0))
	assert_eq(ai.act(g), "activated Skyshroud Vampire")
	resolve_stack()
	assert_eq(fodder.zone, Mtg.Zone.GRAVEYARD)
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(vampire.zone, Mtg.Zone.BATTLEFIELD, "5/5 lives through four")
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD)


func test_canyon_drake_throws_a_random_card_to_kill_its_blocker() -> void:
	var ai := _ai()
	_lands(0, "Mountain", 3)
	var drake := put_battlefield(0, "Canyon Drake")   # 1/2 flier
	give_hand(0, "Mountain")
	give_hand(0, "Mountain")
	var wind := put_battlefield(1, "Wind Drake")      # 2/2 flier
	_blocked(drake, wind)
	assert_eq(ai.act(g), "activated Canyon Drake")
	resolve_stack()
	assert_eq(g.players[0].hand.size(), 1, "one card thrown at random")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(wind.zone, Mtg.Zone.GRAVEYARD)


func test_null_arm_canyon_drake_stays_plain() -> void:
	var ai := _ai(false)
	_lands(0, "Mountain", 3)
	var drake := put_battlefield(0, "Canyon Drake")
	give_hand(0, "Mountain")
	give_hand(0, "Mountain")
	var wind := put_battlefield(1, "Wind Drake")
	_blocked(drake, wind)
	assert_eq(ai.act(g), "pass")


# ------------------------------------------------- the Sculpture and Amok --

func test_flowstone_sculpture_grows_from_a_spare_land_at_their_end_step() -> void:
	var ai := _ai()
	_lands(0, "Island", 6)
	var sculpture := put_battlefield(0, "Flowstone Sculpture")
	var spare := give_hand(0, "Island")
	put_battlefield(1, "Hill Giant")
	_to(1, Mtg.Step.END)
	assert_eq(_act_until(ai, "Flowstone Sculpture"), "activated Flowstone Sculpture")
	resolve_stack()
	assert_eq(spare.zone, Mtg.Zone.GRAVEYARD)
	assert_true(sculpture.has_keyword(Mtg.Keyword.FLYING), "nothing of theirs flies: flying first")


func test_flowstone_sculpture_takes_the_counter_against_a_flier() -> void:
	var ai := _ai()
	_lands(0, "Island", 6)
	var sculpture := put_battlefield(0, "Flowstone Sculpture")
	give_hand(0, "Island")
	put_battlefield(1, "Wind Drake")
	_to(1, Mtg.Step.END)
	assert_eq(_act_until(ai, "Flowstone Sculpture"), "activated Flowstone Sculpture")
	resolve_stack()
	assert_false(sculpture.has_keyword(Mtg.Keyword.FLYING))
	assert_eq(int(sculpture.counters.get("+1/+1", 0)), 1)


func test_flowstone_sculpture_keeps_a_real_card() -> void:
	var ai := _ai()
	_lands(0, "Island", 6)
	put_battlefield(0, "Flowstone Sculpture")
	give_hand(0, "Counterspell")
	put_battlefield(1, "Hill Giant")
	_to(1, Mtg.Step.END)
	assert_ne(_act_until(ai, "Flowstone Sculpture"), "activated Flowstone Sculpture")
	assert_eq(g.players[0].hand.size(), 1)


func test_flowstone_sculpture_takes_the_counter_to_win_its_block() -> void:
	var ai := _ai()
	_lands(0, "Island", 6)
	var sculpture := put_battlefield(0, "Flowstone Sculpture")   # 4/4
	give_hand(0, "Island")
	var treefolk := put_battlefield(1, "Ironroot Treefolk")    # 3/5
	_blocked(sculpture, treefolk)
	assert_eq(ai.act(g), "activated Flowstone Sculpture")
	resolve_stack()
	assert_eq(int(sculpture.counters.get("+1/+1", 0)), 1, "the counter, not a keyword, in the fight")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(treefolk.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(sculpture.zone, Mtg.Zone.BATTLEFIELD)


func test_null_arm_sculpture_stays_idle() -> void:
	var ai := _ai(false)
	_lands(0, "Island", 6)
	put_battlefield(0, "Flowstone Sculpture")
	give_hand(0, "Island")
	put_battlefield(1, "Hill Giant")
	_to(1, Mtg.Step.END)
	assert_ne(_act_until(ai, "Flowstone Sculpture"), "activated Flowstone Sculpture")


func test_amok_feeds_a_hand_of_spare_lands_to_our_best_creature() -> void:
	var ai := _ai()
	_lands(0, "Mountain", 6)
	put_battlefield(0, "Amok")
	var giant := put_battlefield(0, "Hill Giant")
	give_hand(0, "Mountain")
	give_hand(0, "Mountain")
	_to(1, Mtg.Step.END)
	assert_eq(_act_until(ai, "Amok"), "activated Amok")
	resolve_stack()
	assert_eq(int(giant.counters.get("+1/+1", 0)), 1)


func test_amok_never_gambles_a_real_card() -> void:
	var ai := _ai()
	_lands(0, "Mountain", 6)
	put_battlefield(0, "Amok")
	put_battlefield(0, "Hill Giant")
	give_hand(0, "Mountain")
	give_hand(0, "Lightning Bolt")
	_to(1, Mtg.Step.END)
	assert_ne(_act_until(ai, "Amok"), "activated Amok")


func test_null_arm_amok_stays_idle() -> void:
	var ai := _ai(false)
	_lands(0, "Mountain", 6)
	put_battlefield(0, "Amok")
	put_battlefield(0, "Hill Giant")
	give_hand(0, "Mountain")
	give_hand(0, "Mountain")
	_to(1, Mtg.Step.END)
	assert_ne(_act_until(ai, "Amok"), "activated Amok")


# ------------------------------------------------------- Mind Over Matter --

func test_mind_over_matter_taps_the_blocker_in_the_way_of_lethal() -> void:
	# Six Islands down (a land-light pilot keeps its lands: idle_cards.gd
	# `pays_discard`).
	var ai := _ai()
	_lands(0, "Island", 6)
	put_battlefield(0, "Mind Over Matter")
	put_battlefield(0, "Craw Wurm")   # 6/4
	for _i in 3: give_hand(0, "Island")
	var giant := put_battlefield(1, "Hill Giant")
	g.players[1].life = 6
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(_act_until(ai, "Mind Over Matter"), "activated Mind Over Matter")
	resolve_stack()
	assert_true(giant.tapped)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_string_contains(ai.act(g), "declared 1 attacker")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(g.game_over)


func test_mind_over_matter_keeps_the_card_when_the_swing_is_lethal_anyway() -> void:
	var ai := _ai()
	_lands(0, "Island", 6)
	put_battlefield(0, "Mind Over Matter")
	put_battlefield(0, "Craw Wurm")
	put_battlefield(0, "Craw Wurm")
	for _i in 3: give_hand(0, "Island")
	var giant := put_battlefield(1, "Hill Giant")
	g.players[1].life = 6
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Mind Over Matter"), "activated Mind Over Matter")
	assert_false(giant.tapped)


func test_null_arm_mind_over_matter_stays_idle() -> void:
	var ai := _ai(false)
	_lands(0, "Island", 6)
	put_battlefield(0, "Mind Over Matter")
	put_battlefield(0, "Craw Wurm")
	for _i in 3: give_hand(0, "Island")
	var giant := put_battlefield(1, "Hill Giant")
	g.players[1].life = 6
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Mind Over Matter"), "activated Mind Over Matter")
	assert_false(giant.tapped)


# ------------------------------------------------------ Volrath's Dungeon --

func test_volraths_dungeon_puts_their_card_back_for_a_spare_land() -> void:
	var ai := _ai()
	_lands(0, "Swamp", 7)
	put_battlefield(0, "Volrath's Dungeon")
	for _i in 2: give_hand(0, "Swamp")
	var specter := give_hand(0, "Shivan Dragon")   # not castable from Swamps
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Shivan Dragon")
	var library_before := g.players[1].library.size()
	advance_to_step(Mtg.Step.MAIN1)
	var used := 0
	for _i in 10:
		var line := ai.act(g)
		if line == "activated Volrath's Dungeon":
			used += 1
		elif line == "pass" or line == "":
			break
		resolve_stack()
	assert_gt(used, 0)
	assert_eq(g.players[1].hand.size(), 2 - used)
	assert_eq(g.players[1].library.size(), library_before + used, "on top of their library")
	assert_eq(specter.zone, Mtg.Zone.HAND, "a real card is never thrown to it")


func test_volraths_dungeon_reads_their_hand_size_not_its_cards() -> void:
	# The same public position with their two cards changed: the same answer.
	for variant in 2:
		before_each()
		var ai := _ai()
		_lands(0, "Swamp", 7)
		var dungeon := put_battlefield(0, "Volrath's Dungeon")
		for _i in 2: give_hand(0, "Swamp")
		for card_name in (["Lightning Bolt", "Shivan Dragon"] if variant == 0 else ["Forest", "Forest"]):
			give_hand(1, card_name)
		advance_to_step(Mtg.Step.MAIN1)
		var opt: Variant = TEMPEST_IDLE.option(g, ai, dungeon, 1, "MAIN")
		assert_false((opt as Dictionary).is_empty(), "variant %d" % variant)
		assert_eq(((opt as Dictionary)["targets"] as Array)[0].player_id, 1)
		after_each()


func test_volraths_dungeon_waits_for_a_land_light_table() -> void:
	var ai := _ai()
	_lands(0, "Swamp", 4)
	put_battlefield(0, "Volrath's Dungeon")
	for _i in 2: give_hand(0, "Swamp")
	give_hand(1, "Lightning Bolt")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Volrath's Dungeon"), "activated Volrath's Dungeon")
	assert_eq(g.players[1].hand.size(), 1)


func test_null_arm_dungeon_stays_idle() -> void:
	var ai := _ai(false)
	_lands(0, "Swamp", 7)
	put_battlefield(0, "Volrath's Dungeon")
	for _i in 2: give_hand(0, "Swamp")
	give_hand(1, "Lightning Bolt")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Volrath's Dungeon"), "activated Volrath's Dungeon")


func test_their_dungeon_is_paid_off_at_high_life() -> void:
	var ai := _ai(true, 1)
	var dungeon := put_battlefield(0, "Volrath's Dungeon")
	give_hand(0, "Swamp")
	for _i in 2: give_hand(1, "Craw Wurm")
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	assert_eq(_act_until(ai, "Volrath's Dungeon"), "activated Volrath's Dungeon")
	resolve_stack()
	assert_eq(dungeon.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[1].life, 15)


func test_their_dungeon_stays_at_twelve_life() -> void:
	var ai := _ai(true, 1)
	var dungeon := put_battlefield(0, "Volrath's Dungeon")
	give_hand(0, "Swamp")
	for _i in 2: give_hand(1, "Craw Wurm")
	g.players[1].life = 12
	advance_to_next_turn()
	assert_ne(_act_until(ai, "Volrath's Dungeon"), "activated Volrath's Dungeon")
	assert_eq(dungeon.zone, Mtg.Zone.BATTLEFIELD)


func test_their_dungeon_stays_while_they_hold_nothing_to_feed_it() -> void:
	var ai := _ai(true, 1)
	var dungeon := put_battlefield(0, "Volrath's Dungeon")
	for _i in 2: give_hand(1, "Craw Wurm")
	advance_to_next_turn()
	assert_ne(_act_until(ai, "Volrath's Dungeon"), "activated Volrath's Dungeon")
	assert_eq(dungeon.zone, Mtg.Zone.BATTLEFIELD)


func test_null_arm_their_dungeon_is_never_paid() -> void:
	var ai := _ai(false, 1)
	var dungeon := put_battlefield(0, "Volrath's Dungeon")
	give_hand(0, "Swamp")
	for _i in 2: give_hand(1, "Craw Wurm")
	advance_to_next_turn()
	assert_ne(_act_until(ai, "Volrath's Dungeon"), "activated Volrath's Dungeon")
	assert_eq(dungeon.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------------------ Mana Leech --

func test_mana_leech_holds_their_only_red_source() -> void:
	var ai := _ai()
	_lands(0, "Swamp", 3)
	var leech := put_battlefield(0, "Mana Leech")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Forest")
	var mountain := put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(_act_until(ai, "Mana Leech"), "activated Mana Leech")
	resolve_stack()
	assert_true(mountain.tapped)
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	assert_true(mountain.tapped, "it did not untap in their untap step")
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_true(leech.tapped, "the Leech stays tapped to hold it")
	assert_true(mountain.tapped)


func test_mana_leech_leaves_a_big_table_alone() -> void:
	# Seven Plains: no land of theirs is worth the Leech's body (the Magician
	# study, 2026-12-11).
	var ai := _ai()
	_lands(0, "Swamp", 3)
	put_battlefield(0, "Mana Leech")
	_lands(1, "Plains", 7)
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Mana Leech"), "activated Mana Leech")


func test_mana_leech_lets_the_land_go_when_its_body_must_block() -> void:
	var ai := _ai()
	_lands(0, "Swamp", 3)
	var leech := put_battlefield(0, "Mana Leech")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Forest")
	var mountain := put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(_act_until(ai, "Mana Leech"), "activated Mana Leech")
	resolve_stack()
	assert_true(mountain.tapped)
	put_battlefield(1, "Hill Giant")
	g.players[0].life = 3
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_false(leech.tapped, "untapped at our untap step: it blocks now")


func test_null_arm_mana_leech_stays_idle() -> void:
	var ai := _ai(false)
	_lands(0, "Swamp", 3)
	put_battlefield(0, "Mana Leech")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Mana Leech"), "activated Mana Leech")


# -------------------------------------------------------- Carrion Beetles --

func test_carrion_beetles_exile_their_graveyard_at_their_end_step() -> void:
	var ai := _ai()
	_lands(0, "Swamp", 3)
	put_battlefield(0, "Carrion Beetles")
	var theirs: Array[CardInstance] = []
	for card_name in ["Shivan Dragon", "Serra Angel", "Lightning Bolt"]:
		theirs.append(_to_graveyard(1, card_name))
	var ours := _to_graveyard(0, "Sengir Vampire")
	_to(1, Mtg.Step.END)
	assert_eq(_act_until(ai, "Carrion Beetles"), "activated Carrion Beetles")
	resolve_stack()
	for card in theirs:
		assert_eq(card.zone, Mtg.Zone.EXILE, card.data.card_name)
	assert_eq(ours.zone, Mtg.Zone.GRAVEYARD, "never our own")


func test_null_arm_carrion_beetles_stay_idle() -> void:
	var ai := _ai(false)
	_lands(0, "Swamp", 3)
	put_battlefield(0, "Carrion Beetles")
	for card_name in ["Shivan Dragon", "Serra Angel", "Lightning Bolt"]:
		_to_graveyard(1, card_name)
	_to(1, Mtg.Step.END)
	assert_ne(_act_until(ai, "Carrion Beetles"), "activated Carrion Beetles")


# --------------------------------------------------------- the lure licid --

func _lure_board() -> Dictionary:
	_lands(0, "Forest", 3)
	var licid := put_battlefield(0, "Tempting Licid")
	put_battlefield(0, "Craw Wurm")
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Grizzly Bears")
	var giants: Array[CardInstance] = [put_battlefield(1, "Hill Giant"), put_battlefield(1, "Hill Giant")]
	g.players[1].life = 8
	return {"licid": licid, "bears": bears, "giants": giants}


func test_tempting_licid_lures_their_blockers_for_lethal() -> void:
	var ai := _ai()
	var board := _lure_board()
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(_act_until(ai, "Tempting Licid"), "activated Tempting Licid")
	resolve_stack()
	var bears: CardInstance = board["bears"]
	assert_eq((board["licid"] as CardInstance).attached_to, bears.id, "the lure is on a Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(ai.act(g), "declared 3 attacker(s)")
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	var block := {}
	for giant in board["giants"]:
		block[(giant as CardInstance).id] = bears.id
	assert_ok(g.declare_blockers(1, block))
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(g.game_over)
	assert_eq(g.players[1].life, 0)


func test_null_arm_licid_stays_a_creature() -> void:
	var ai := _ai(false)
	var board := _lure_board()
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Tempting Licid"), "activated Tempting Licid")
	assert_true((board["licid"] as CardInstance).is_creature())


func test_a_lure_already_worn_sends_everyone_for_lethal() -> void:
	var ai := _ai()
	put_battlefield(0, "Craw Wurm")
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Hill Giant")
	put_battlefield(1, "Hill Giant")
	g.players[1].life = 8
	advance_to_step(Mtg.Step.MAIN1)
	var lure := give_hand(0, "Lure")
	add_mana(0, Mtg.ManaColor.G, 2)
	add_mana(0, Mtg.ManaColor.C)
	assert_ok(g.cast_spell(0, lure, [TargetRef.card(bears)]))
	resolve_stack()
	assert_true(bears.cur_must_be_blocked)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(ai.act(g), "declared 3 attacker(s)")


func test_the_lure_reading_leaves_the_board_as_it_found_it() -> void:
	var ai := _ai()
	var board := _lure_board()
	advance_to_step(Mtg.Step.MAIN1)
	var licid: CardInstance = board["licid"]
	var index := -1
	for i in licid.cur_activated_abilities.size():
		if licid.cur_activated_abilities[i].effects[0].ai_role == &"licid":
			index = i
	assert_gt(index, -1)
	var opt: Variant = TEMPEST_IDLE.option(g, ai, licid, index, "MAIN")
	assert_false((opt as Dictionary).is_empty())
	assert_true(licid.is_creature(), "unmade")
	assert_eq(licid.attached_to, -1)
	assert_null(g.undo_log, "the search ended")


func test_the_combat_reading_leaves_the_board_as_it_found_it() -> void:
	var ai := _ai()
	var hounds := put_battlefield(0, "Vampire Hounds")
	give_hand(0, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	_blocked(hounds, giant)
	var opt: Variant = TEMPEST_IDLE.option(g, ai, hounds, 0, "RESPONSE")
	assert_false((opt as Dictionary).is_empty())
	assert_eq(hounds.cur_power, 2)
	assert_eq(hounds.cur_toughness, 2)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].hand.size(), 1)
	assert_null(g.undo_log)


# ------------------------------------------ Crazed Armodon and Mogg Cannon --

func test_crazed_armodon_charges_for_the_lethal_point() -> void:
	var ai := _ai()
	_lands(0, "Forest", 2)
	var armodon := put_battlefield(0, "Crazed Armodon")   # 3/3
	g.players[1].life = 6
	_blocked(armodon, null)
	assert_eq(ai.act(g), "activated Crazed Armodon")
	resolve_stack()
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(g.game_over)


func test_crazed_armodon_is_not_thrown_away_for_three_damage() -> void:
	var ai := _ai()
	_lands(0, "Forest", 2)
	var armodon := put_battlefield(0, "Crazed Armodon")
	_blocked(armodon, null)
	assert_eq(ai.act(g), "pass", "three more at 20 life is not the Armodon")
	assert_eq(armodon.cur_power, 3)


func test_null_arm_crazed_armodon_misses_the_lethal_point() -> void:
	var ai := _ai(false)
	_lands(0, "Forest", 2)
	var armodon := put_battlefield(0, "Crazed Armodon")
	g.players[1].life = 6
	_blocked(armodon, null)
	assert_eq(ai.act(g), "pass")


func test_mogg_cannon_lends_the_flight_that_wins() -> void:
	var ai := _ai()
	put_battlefield(0, "Mogg Cannon")
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Wall of Stone")
	g.players[1].life = 3
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(_act_until(ai, "Mogg Cannon"), "activated Mogg Cannon")
	resolve_stack()
	assert_true(bears.has_keyword(Mtg.Keyword.FLYING))
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_string_contains(ai.act(g), "declared 1 attacker")
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(g.game_over)


func test_mogg_cannon_keeps_the_creature_short_of_lethal() -> void:
	var ai := _ai()
	put_battlefield(0, "Mogg Cannon")
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Wall of Stone")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Mogg Cannon"), "activated Mogg Cannon")
	assert_false(bears.has_keyword(Mtg.Keyword.FLYING))


func test_null_arm_mogg_cannon_stays_idle() -> void:
	var ai := _ai(false)
	put_battlefield(0, "Mogg Cannon")
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Wall of Stone")
	g.players[1].life = 3
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(_act_until(ai, "Mogg Cannon"), "activated Mogg Cannon")
