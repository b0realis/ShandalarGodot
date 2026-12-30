extends GameTest
## GitHub issue #35 (2026-12-30): a player aimed a Heat Ray at the
## computer's Will-o'-the-Wisp and it regenerated three times, once for
## every Swamp. The shield bought for a spell resolves while that spell is
## still on the stack, and the computer asked "does it kill my creature?"
## again without looking at the shield. One answer to one threat: a
## regeneration shield, and shroud (Giant Crab, Morphling), which had the
## same mistake.

const BOTH_MODERN := ["modern", "modern_mana_burn"]


func after_each() -> void:
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, false)


func _pilots() -> Array[AiProfile]:
	return [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]


## Seat 1 is the computer, over [param lands]; seat 0 is the player, in
## its main phase with mana to spare.
func _table(profile: AiProfile, rules: String, lands: Dictionary) -> AiPlayer:
	before_each()
	g.rules.set_preset(rules)
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(1, profile)
	g.set_agent(1, ai)
	for land in lands:
		for _i in int(lands[land]):
			put_battlefield(1, land)
	return ai


func _cast(card_name: String, at: CardInstance, x := 0) -> void:
	var card := give_hand(0, card_name)
	add_mana(0, Mtg.ManaColor.R, 8)
	add_mana(0, Mtg.ManaColor.B, 4)
	assert_ok(g.cast_spell(0, card, [TargetRef.card(at)], x))


## Both seats play on until the stack is empty: the player passes, the
## computer does what it wants. What it did, passes left out.
func _play_the_stack(ai: AiPlayer) -> Array[String]:
	var did: Array[String] = []
	var guard := 0
	while not g.stack.is_empty() and guard < 60:
		guard += 1
		if g.priority_player == 0:
			g.pass_priority(0)
			continue
		var act := ai.act(g)
		if act != "pass":
			did.append(act)
	assert_lt(guard, 60, "the stack emptied")
	return did


func _tapped(land: String) -> int:
	var n := 0
	for inst in g.players[1].battlefield:
		if inst.data.card_name == land and inst.tapped:
			n += 1
	return n


func test_one_burn_spell_is_answered_with_one_shield() -> void:
	for rules in BOTH_MODERN:
		for profile in _pilots():
			var ai := _table(profile, rules, {"Swamp": 3})
			var wisp := put_battlefield(1, "Will-o'-the-Wisp")
			advance_to_step(Mtg.Step.MAIN1)
			_cast("Fireball", wisp, 1)
			assert_eq(_play_the_stack(ai), ["shields Will-o'-the-Wisp"] as Array[String], rules)
			assert_eq(_tapped("Swamp"), 1, "one Swamp, not three (%s)" % rules)
			assert_eq(wisp.zone, Mtg.Zone.BATTLEFIELD, "and it lives (%s)" % rules)


func test_a_spell_at_a_blocker_is_answered_once_too() -> void:
	for profile in _pilots():
		var ai := _table(profile, "modern", {"Swamp": 4})
		var wisp := put_battlefield(1, "Will-o'-the-Wisp")
		var bears := put_battlefield(0, "Grizzly Bears")
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(0, [bears.id]))
		advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
		assert_ok(g.declare_blockers(1, {wisp.id: bears.id}))
		_cast("Lightning Bolt", wisp)
		_play_the_stack(ai)
		advance_to_step(Mtg.Step.MAIN2)
		assert_eq(_tapped("Swamp"), 1, "the Bolt's shield took it out of the combat as well")
		assert_eq(wisp.zone, Mtg.Zone.BATTLEFIELD)


func test_a_second_spell_gets_a_second_shield() -> void:
	var ai := _table(AiProfile.wizard(), "modern", {"Swamp": 4})
	var wisp := put_battlefield(1, "Will-o'-the-Wisp")
	advance_to_step(Mtg.Step.MAIN1)
	_cast("Lightning Bolt", wisp)
	_play_the_stack(ai)
	_cast("Lightning Bolt", wisp)
	_play_the_stack(ai)
	assert_eq(_tapped("Swamp"), 2, "the first shield is used up")
	assert_eq(wisp.zone, Mtg.Zone.BATTLEFIELD)


func test_a_spell_cast_over_the_shield_gets_its_own() -> void:
	# The shield still waiting UNDER the second Bolt comes too late for it.
	var ai := _table(AiProfile.wizard(), "modern", {"Swamp": 4})
	var wisp := put_battlefield(1, "Will-o'-the-Wisp")
	advance_to_step(Mtg.Step.MAIN1)
	_cast("Lightning Bolt", wisp)
	assert_ok(g.pass_priority(0))
	assert_eq(ai.act(g), "shields Will-o'-the-Wisp")
	if g.priority_player == 1:
		ai.act(g)
	_cast("Lightning Bolt", wisp)
	_play_the_stack(ai)
	assert_eq(wisp.zone, Mtg.Zone.BATTLEFIELD, "both Bolts survived")
	assert_eq(_tapped("Swamp"), 2, "one Swamp each")


func test_no_shield_is_bought_against_terror() -> void:
	var ai := _table(AiProfile.wizard(), "modern", {"Swamp": 3})
	var trolls := put_battlefield(1, "Uthden Troll")
	for _i in 3:
		put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	_cast("Terror", trolls)
	_play_the_stack(ai)
	assert_eq(_tapped("Mountain"), 0, "it can't be regenerated: no mana spent")


func test_shroud_is_paid_for_once() -> void:
	for card_name in ["Giant Crab", "Morphling"]:
		for id in CardPacks.available_ids():
			CardPacks.set_enabled(id, true)
		var ai := _table(AiProfile.wizard(), "modern", {"Island": 3})
		var body := put_battlefield(1, card_name)
		advance_to_step(Mtg.Step.MAIN1)
		_cast("Fireball", body, 3)
		assert_eq(_play_the_stack(ai).size(), 1, "%s answers once" % card_name)
		assert_eq(_tapped("Island"), 1, "%s: one Island, not three" % card_name)
		assert_eq(body.zone, Mtg.Zone.BATTLEFIELD, "%s lives" % card_name)


func test_the_engine_says_when_a_spell_has_lost_its_target() -> void:
	_table(AiProfile.wizard(), "modern", {})
	var bears := put_battlefield(1, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	_cast("Lightning Bolt", bears)
	var bolt: StackItem = g.stack.back()
	var ref: TargetRef = bolt.targets[0]
	assert_false(g.target_is_lost(bolt, ref), "still in reach")
	bears.cur_shroud = true
	assert_true(g.target_is_lost(bolt, ref), "shroud: out of reach")
	bears.cur_shroud = false
	assert_false(g.target_is_lost(bolt, ref), "and back in reach")
	assert_false(g.target_is_lost(bolt, TargetRef.player(1)), "no target of this spell")
	assert_false(g.target_is_lost(null, ref))
