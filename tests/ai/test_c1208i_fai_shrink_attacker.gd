extends GameTest
## THE SHRINK IN THEIR COMBAT (campaign 2026-12-08, the owner's photo;
## engine/ai/shrink_reads.gd). Seat 0 is the computer; seat 1 attacks.
##
## The photo: the computer, low on life, holds an Air Elemental raised by
## Animate Dead (3/4), an untapped Sorceress Queen, a Nettling Imp, a
## tapped Sengir Vampire and two Swamps; the player's 4/4 Air Elemental
## attacks alone, an untapped Sengir Vampire beside it. Before the fix the
## computer took the hit at 5 life and up (5 → 1) and never tapped the
## Queen. The Sorcerer and the Wizard now make the 4/4 a 0/2 before blocks
## and kill it with the 3/4; the bottom two rungs have no such moment
## ([member AiProfile.casts_timed_spells], the Maze of Ith's gate).


func before_each() -> void:
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, true)
	super()


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, false)


func _pilot(profile: AiProfile) -> AiPlayer:
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## Seat 1 attacks with [param attackers] on its first turn; [param ai]
## (seat 0) responds and blocks — or [param blocks] is declared for it
## when given. Runs to the end of combat; returns the blocks declared.
func _defend(ai: AiPlayer, attackers: Array, blocks: Variant = null) -> Dictionary:
	var guard := 0
	while not (g.active_player == 1 and g.awaiting_attackers) and guard < 400:
		_advance_once()
		guard += 1
	assert_ok(g.declare_attackers(1, attackers))
	var declared := {}
	guard = 0
	while not g.game_over and guard < 300:
		guard += 1
		if g.current_step() >= Mtg.Step.COMBAT_END and g.stack.is_empty() \
				and not g.awaiting_blockers:
			break
		if g.awaiting_blockers and g.block_chooser() == 0:
			if blocks is Dictionary:
				assert_ok(g.declare_blockers(0, blocks))
			else:
				ai.act(g)
			declared = g.combat.blocks.duplicate()
			continue
		if g.priority_player == 0:
			if ai.act(g) == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return declared


## The photo's board at [param life], set up in the computer's first main
## phase (it casts the Animate Dead); returns [their attacker, our raised
## Air Elemental, our Queen].
func _photo(life: int, queen_too := true) -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Nettling Imp")
	put_battlefield(0, "Sengir Vampire").tapped = true
	var queen: CardInstance = put_battlefield(0, "Sorceress Queen") if queen_too else null
	var raised := put_battlefield(1, "Air Elemental")
	g.destroy(raised, false)
	var animate := give_hand(0, "Animate Dead")
	add_mana(0, Mtg.ManaColor.B)
	add_mana(0, Mtg.ManaColor.C)
	assert_ok(g.cast_spell(0, animate, [TargetRef.card(raised)]))
	resolve_stack()
	var attacker := put_battlefield(1, "Air Elemental")
	put_battlefield(1, "Sengir Vampire")
	for _i in 4:
		put_battlefield(1, "Island")
	g.players[0].life = life
	return [attacker, raised, queen]


func test_the_reading_names_the_shape() -> void:
	var queen := EffectIntent.read(CardRegistry.get_card("Sorceress Queen").activated_abilities[0].effects,
		"Sorceress Queen")
	assert_true(queen.sets_base)
	assert_eq([queen.base_power, queen.base_toughness], [0, 2])
	assert_true(queen.weakens())
	assert_true(queen.is_harmful(), "the harm reading the pickers rely on stays")
	assert_true(queen.unknown, "every other reader keeps the reading it had")
	for name in ["Singing Tree", "Island of Wak-Wak"]:
		var tree := EffectIntent.read(CardRegistry.get_card(name).activated_abilities[0].effects, name)
		assert_true(tree.sets_base, name)
		assert_eq([tree.base_power, tree.base_toughness], [0, -1], name)
		assert_true(tree.weakens(), name)
	var gypsies := EffectIntent.read(CardRegistry.get_card("Pradesh Gypsies").activated_abilities[0].effects)
	assert_true(gypsies.weakens(), "a pump that takes")
	assert_true(EffectIntent.read(CardRegistry.get_card("Shrink").spell_effects).weakens())
	assert_false(EffectIntent.read(CardRegistry.get_card("Giant Growth").spell_effects).weakens())
	var humble := EffectIntent.read(CardRegistry.get_card("Humble").spell_effects, "Humble")
	assert_false(humble.sets_base, "a role of its own: its own reader (urza_spells.gd)")


func test_the_photo_queen_makes_the_block_that_kills() -> void:
	for profile in [AiProfile.sorcerer(), AiProfile.wizard()]:
		for life in [5, 12, 20]:
			before_each()
			var board := _photo(life)
			var ai := _pilot(profile)
			var blocks := _defend(ai, [board[0].id])
			var who := "%s at %d" % [(profile as AiProfile).profile_name, life]
			assert_true(board[2].tapped, who + ": the Queen is used")
			assert_eq(blocks.get(board[1].id), board[0].id, who + ": the 3/4 blocks the 0/2")
			assert_eq(board[0].zone, Mtg.Zone.GRAVEYARD, who + ": and kills it")
			assert_eq(board[1].zone, Mtg.Zone.BATTLEFIELD, who + ": and lives")
			assert_eq(g.players[0].life, life, who)


func test_the_bottom_rungs_have_no_such_moment() -> void:
	for profile in [AiProfile.apprentice(), AiProfile.magician()]:
		before_each()
		var board := _photo(20)
		_defend(_pilot(profile), [board[0].id])
		assert_false(board[2].tapped, (profile as AiProfile).profile_name)


## BLOCKS KNOWN: an unblocked flier whose damage matters — Island of
## Wak-Wak sets its power to 0 once nothing of ours can block it.
func test_wak_wak_grounds_the_unblocked_flier() -> void:
	for profile in [AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var island := put_battlefield(0, "Island of Wak-Wak")
		put_battlefield(0, "Grizzly Bears")
		var angel := put_battlefield(1, "Serra Angel")
		g.players[0].life = 10
		_defend(_pilot(profile), [angel.id])
		assert_true(island.tapped, (profile as AiProfile).profile_name)
		assert_eq(g.players[0].life, 10, (profile as AiProfile).profile_name)


## BLOCKS KNOWN: a blocked attacker about to kill our blocker and live —
## Pradesh Gypsies' -2/-0 on the Hill Giant saves the Bears.
func test_gypsies_save_the_blocker() -> void:
	for profile in [AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var gypsies := put_battlefield(0, "Pradesh Gypsies")
		var bears := put_battlefield(0, "Grizzly Bears")
		put_battlefield(0, "Forest")
		put_battlefield(0, "Forest")
		var giant := put_battlefield(1, "Hill Giant")
		_defend(_pilot(profile), [giant.id], {bears.id: giant.id})
		var who: String = (profile as AiProfile).profile_name
		assert_true(gypsies.tapped, who)
		assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, who + ": the Bears live")
		assert_eq(giant.cur_power, 1, who)


## THE INSTANT: Shrink's -5/-0 on the Craw Wurm before blocks, so the Air
## Elemental kills it and lives instead of trading with it.
func test_shrink_lets_the_flier_win_the_fight() -> void:
	for profile in [AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var flier := put_battlefield(0, "Air Elemental")
		put_battlefield(0, "Forest")
		var shrink := give_hand(0, "Shrink")
		var wurm := put_battlefield(1, "Craw Wurm")
		var blocks := _defend(_pilot(profile), [wurm.id])
		var who: String = (profile as AiProfile).profile_name
		assert_eq(shrink.zone, Mtg.Zone.GRAVEYARD, who + ": Shrink is cast")
		assert_eq(blocks.get(flier.id), wurm.id, who)
		assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD, who)
		assert_eq(flier.zone, Mtg.Zone.BATTLEFIELD, who)


## THE BAR: a hit that does not matter at 20 is not worth Wak-Wak's tap
## before a block could use it, and a 1/1 at 20 is not worth it after.
func test_a_point_at_twenty_is_left_alone() -> void:
	var island := put_battlefield(0, "Island of Wak-Wak")
	var bird := put_battlefield(1, "Mesa Pegasus")
	_defend(_pilot(AiProfile.wizard()), [bird.id])
	assert_false(island.tapped)
	assert_eq(g.players[0].life, 19)


## A -N/-N THAT KILLS NOTHING OUTRIGHT (the Urza arm's removal reading,
## urza_tactics.gd `shrink_kill_option`, lets the shared reading speak in
## their combat): Skyshroud Archer's -1/-1 makes the Serra Angel a 3/3 the
## Air Elemental kills and lives through, instead of trading with it.
func test_skyshroud_archer_lets_the_flier_win_the_fight() -> void:
	for profile in [AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var archer := put_battlefield(0, "Skyshroud Archer")
		var flier := put_battlefield(0, "Air Elemental")
		var angel := put_battlefield(1, "Serra Angel")
		var blocks := _defend(_pilot(profile), [angel.id])
		var who: String = (profile as AiProfile).profile_name
		assert_true(archer.tapped, who)
		assert_eq(blocks.get(flier.id), angel.id, who)
		assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, who)
		assert_eq(flier.zone, Mtg.Zone.BATTLEFIELD, who)
