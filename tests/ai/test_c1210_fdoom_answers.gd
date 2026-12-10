extends GameTest
## THE COMPUTER ANSWERS A DOOM ON THE STACK (AI campaign 2026-12-10, fdoom;
## [member AiProfile.answers_dooms], engine/ai/doom_reads.gd).
##
## Under the modern answer of RulesOptions.delayed_effects_at_once (the
## engine default here) a gaze's "destroy that creature at end of combat"
## and an end step's "destroy / sacrifice it" are delayed triggers on the
## stack (CR 603.7). The responder read a stack item only through its
## effects and targets, of which such a trigger has none, so it never
## regenerated, bounced or used a doomed body against one. Every behaviour
## is pinned with the switch ON and OFF; OFF is the pilot as it shipped.


func after_each() -> void:
	g = null


func _ai(on: bool, seat: int) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.answers_dooms = on
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


## Seat 0's Thicket Basilisk (2/4) attacks and seat 1 blocks it with
## [param blocker], which lives through the damage: the gaze's doom waits
## on the stack as end of combat begins, seat 0 holding priority.
func _gazed(blocker: CardInstance) -> CardInstance:
	var basilisk := put_battlefield(0, "Thicket Basilisk")
	run_combat([basilisk.id], {blocker.id: basilisk.id})
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(g.stack.size(), 1, "the gaze waits on the stack")
	return basilisk


## Seat 0 passes on its own end of combat: seat 1 (the pilot) has priority
## with the gaze's doom on top.
func _attacker_passes() -> void:
	assert_ok(g.pass_priority(0))
	assert_eq(g.priority_player, 1)


# ------------------------------------------------------------- the reader --

func test_the_reader_names_the_gazes_victim() -> void:
	var troll := put_battlefield(1, "Sedge Troll")
	put_battlefield(1, "Swamp")
	_gazed(troll)
	var doom := g.delayed_doom(g.stack.back())
	assert_eq((doom["victims"] as Array).size(), 1)
	assert_eq(doom["victims"][0], troll)
	assert_false(bool(doom["sacrifice"]), "a gaze destroys")
	var other := StackItem.new()
	other.kind = Mtg.StackKind.SPELL
	assert_eq(g.delayed_doom(other), {}, "anything else reads as no doom")


func test_the_reader_reads_a_sacrifice_and_an_intervening_if() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	g.doom_at_next_end_step(bears, false, false, true)   # "sacrifice it"
	g.doom_at_next_end_step(giant, true)   # "if it attacked this turn": it did not
	advance_to_step(Mtg.Step.END)
	assert_eq(g.stack.size(), 1, "the false 'if' put nothing on the stack")
	var doom := g.delayed_doom(g.stack.back())
	assert_eq(doom["victims"], [bears])
	assert_true(bool(doom["sacrifice"]))


# ------------------------------------------------------ their doom, ours --

func test_regenerates_its_blocker_from_their_gaze() -> void:
	# Sedge Troll (3/3 with a Swamp) blocks the Basilisk and lives through
	# its two points; the gaze then destroys it — unless {B} shields it.
	for on in [false, true]:
		before_each()
		var ai := _ai(on, 1)
		var troll := put_battlefield(1, "Sedge Troll")
		var swamp := put_battlefield(1, "Swamp")
		_gazed(troll)
		_attacker_passes()
		var did := ai.act(g)
		resolve_stack()
		if on:
			assert_string_contains(did, "Sedge Troll")
			assert_eq(troll.zone, Mtg.Zone.BATTLEFIELD, "it regenerated")
			assert_true(swamp.tapped, "the {B} paid for the shield")
		else:
			assert_eq(did, "pass", "the null: the doom is invisible")
			assert_eq(troll.zone, Mtg.Zone.GRAVEYARD)
			assert_false(swamp.tapped)


func test_regenerates_its_attacker_from_their_cockatrice() -> void:
	# The pilot attacks with Sedge Troll into a Cockatrice: the gaze's doom
	# is THEIRS, and the pilot, the active player, answers it first.
	for on in [false, true]:
		before_each()
		var ai := _ai(on, 0)
		var troll := put_battlefield(0, "Sedge Troll")
		var swamp := put_battlefield(0, "Swamp")
		var cockatrice := put_battlefield(1, "Cockatrice")
		run_combat([troll.id], {cockatrice.id: troll.id})
		assert_eq(g.stack.size(), 1)
		assert_eq(g.stack.back().controller, 1)
		var did := ai.act(g)
		resolve_stack()
		assert_eq(troll.zone, Mtg.Zone.BATTLEFIELD if on else Mtg.Zone.GRAVEYARD)
		assert_eq(swamp.tapped, on)
		if not on:
			assert_eq(did, "pass")


func test_regenerates_from_their_sirens_call() -> void:
	# Their Siren's Call in our first main: our tapped Sedge Troll cannot
	# attack, so their doom takes it at OUR end step — the pilot, the
	# active player, answers it first.
	for on in [false, true]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var ai := _ai(on, 0)
		var troll := put_battlefield(0, "Sedge Troll")
		var swamp := put_battlefield(0, "Swamp")
		troll.tapped = true   # setup: it cannot attack this turn
		var call := give_hand(1, "Siren's Call")
		assert_ok(g.pass_priority(0))
		add_mana(1, Mtg.ManaColor.U, 1)
		assert_ok(g.cast_spell(1, call, []))
		resolve_stack()
		advance_to_step(Mtg.Step.END)
		assert_eq(g.stack.size(), 1, "Siren's Call's doom waits on the stack")
		assert_eq(g.stack.back().controller, 1)
		var did := ai.act(g)
		resolve_stack()
		assert_eq(troll.zone, Mtg.Zone.BATTLEFIELD if on else Mtg.Zone.GRAVEYARD)
		assert_eq(swamp.tapped, on)
		if not on:
			assert_eq(did, "pass")


func test_no_shield_keeps_their_curse_on_it() -> void:
	# Their Wanderlusts on our Sedge Troll deal us damage at every upkeep;
	# the gaze would take them away with the Troll. At three life the next
	# upkeep's damage outweighs the Troll, so it is let go; at twenty one
	# Wanderlust does not, and the Troll is shielded.
	for low in [true, false]:
		before_each()
		var ai := _ai(true, 1)
		var troll := put_battlefield(1, "Sedge Troll")
		var swamp := put_battlefield(1, "Swamp")
		var worth := Evaluator.permanent_value(troll, ai.profile)
		var curses := ceili(worth / 2.0) if low else 1   # 2.0: a point of life under seven
		for i in curses:
			var aura := give_hand(0, "Wanderlust")
			g.attach_aura_from_anywhere(aura, troll, 0)
		g.players[1].life = 3 if low else 20
		_gazed(troll)
		_attacker_passes()
		var did := ai.act(g)
		resolve_stack()
		if low:
			assert_eq(did, "pass", "the curse outweighs the Troll (%d Wanderlust, worth %.1f)" % [curses, worth])
			assert_eq(troll.zone, Mtg.Zone.GRAVEYARD)
			assert_false(swamp.tapped)
		else:
			assert_string_contains(did, "Sedge Troll")
			assert_eq(troll.zone, Mtg.Zone.BATTLEFIELD)


func test_bounces_a_creature_worth_a_card_out_of_the_gaze() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on, 1)
		var djinn := put_battlefield(1, "Mahamoti Djinn")
		put_battlefield(1, "Island")
		var unsummon := give_hand(1, "Unsummon")
		_gazed(djinn)
		_attacker_passes()
		var did := ai.act(g)
		resolve_stack()
		if on:
			assert_string_contains(did, "Unsummon")
			assert_eq(djinn.zone, Mtg.Zone.HAND, "the card is kept")
		else:
			assert_eq(did, "pass")
			assert_eq(unsummon.zone, Mtg.Zone.HAND)
			assert_eq(djinn.zone, Mtg.Zone.GRAVEYARD)


func test_a_regeneration_instant_is_the_last_resort() -> void:
	# No regeneration ability in reach: Death Ward from hand, a card for a
	# creature worth more than a card.
	for on in [false, true]:
		before_each()
		var ai := _ai(on, 1)
		var djinn := put_battlefield(1, "Mahamoti Djinn")
		put_battlefield(1, "Plains")
		var ward := give_hand(1, "Death Ward")
		_gazed(djinn)
		_attacker_passes()
		var did := ai.act(g)
		resolve_stack()
		if on:
			assert_string_contains(did, "Mahamoti Djinn")
			assert_eq(ward.zone, Mtg.Zone.GRAVEYARD)
			assert_eq(djinn.zone, Mtg.Zone.BATTLEFIELD)
		else:
			assert_eq(ward.zone, Mtg.Zone.HAND)
			assert_eq(djinn.zone, Mtg.Zone.GRAVEYARD)


func test_the_regeneration_aura_shields_its_host() -> void:
	# Regeneration ("{G}: Regenerate enchanted creature") on a Hill Giant
	# that blocked the Basilisk: the aura's ability is the shield.
	for on in [false, true]:
		before_each()
		var giant := put_battlefield(1, "Hill Giant")
		var aura := give_hand(1, "Regeneration")
		g.attach_aura_from_anywhere(aura, giant, 1)   # setup: it is already on
		assert_eq(aura.attached_to, giant.id)
		var forest := put_battlefield(1, "Forest")
		var ai := _ai(on, 1)
		_gazed(giant)
		_attacker_passes()
		ai.act(g)
		resolve_stack()
		assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD if on else Mtg.Zone.GRAVEYARD)
		assert_eq(forest.tapped, on)


func test_a_doomed_pinger_takes_its_last_shot() -> void:
	# Our own Prodigal Sorcerer is doomed at our end step: nothing saves
	# it, so it pings once more before it goes.
	for on in [false, true]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var ai := _ai(on, 0)
		var sorcerer := put_battlefield(0, "Prodigal Sorcerer")
		g.doom_at_next_end_step(sorcerer)
		advance_to_step(Mtg.Step.END)
		assert_eq(g.stack.size(), 1)
		var did := ai.act(g)
		resolve_stack()
		assert_eq(sorcerer.zone, Mtg.Zone.GRAVEYARD, "nothing saves it")
		if on:
			assert_string_contains(did, "Prodigal Sorcerer")
			assert_eq(g.players[1].life, 19, "one last point before it goes")
		else:
			assert_eq(did, "pass")
			assert_eq(g.players[1].life, 20)


func test_answers_are_read_from_public_information() -> void:
	# The pilot's answer does not move with what is in THEIR hand.
	var answers: Array = []
	for hand in [[], ["Terror", "Counterspell", "Lightning Bolt"]]:
		before_each()
		var ai := _ai(true, 1)
		var troll := put_battlefield(1, "Sedge Troll")
		put_battlefield(1, "Swamp")
		for card_name in hand:
			give_hand(0, card_name)
		_gazed(troll)
		_attacker_passes()
		answers.append(ai.act(g))
	assert_eq(answers[0], answers[1])
	assert_string_contains(String(answers[0]), "Sedge Troll")


# ------------------------------------------------------- our own doom ----

func test_regenerates_its_own_berserked_troll() -> void:
	for on in [false, true]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var ai := _ai(on, 0)
		var troll := put_battlefield(0, "Uthden Troll")
		var mountain := put_battlefield(0, "Mountain")
		var berserk := give_hand(0, "Berserk")
		add_mana(0, Mtg.ManaColor.G, 1)
		assert_ok(g.cast_spell(0, berserk, [TargetRef.card(troll)]))
		resolve_stack()
		run_combat([troll.id])
		advance_to_step(Mtg.Step.END)
		assert_eq(g.stack.size(), 1, "Berserk's doom waits on the stack")
		assert_eq(g.stack.back().controller, 0, "and it is ours (CR 603.7d)")
		var did := ai.act(g)
		resolve_stack()
		if on:
			assert_string_contains(did, "Uthden Troll")
			assert_eq(troll.zone, Mtg.Zone.BATTLEFIELD)
			assert_true(mountain.tapped)
		else:
			assert_eq(did, "pass")
			assert_eq(troll.zone, Mtg.Zone.GRAVEYARD)


func test_a_sacrifice_takes_no_shield() -> void:
	for on in [false, true]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var ai := _ai(on, 0)
		var skeletons := put_battlefield(0, "Drudge Skeletons")
		var swamp := put_battlefield(0, "Swamp")
		g.doom_at_next_end_step(skeletons, false, false, true)
		advance_to_step(Mtg.Step.END)
		assert_eq(g.stack.size(), 1)
		assert_eq(ai.act(g), "pass", "regeneration does not answer a sacrifice")
		resolve_stack()
		assert_false(swamp.tapped)
		assert_eq(skeletons.zone, Mtg.Zone.GRAVEYARD)


func test_an_outlet_eats_the_doomed_artifact() -> void:
	for on in [false, true]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var ai := _ai(on, 0)
		var launcher := put_battlefield(0, "Rocket Launcher")
		put_battlefield(0, "Orcish Mechanics")
		g.doom_at_next_end_step(launcher)
		advance_to_step(Mtg.Step.END)
		assert_eq(g.stack.size(), 1)
		var did := ai.act(g)
		resolve_stack()
		assert_eq(launcher.zone, Mtg.Zone.GRAVEYARD)
		if on:
			assert_string_contains(did, "Orcish Mechanics")
			assert_eq(g.players[1].life, 18, "the doomed artifact was worth two damage")
		else:
			assert_eq(did, "pass")
			assert_eq(g.players[1].life, 20)


# ------------------------------------------------- the end-step window --

func test_the_end_step_instant_still_fires_after_a_doom() -> void:
	for on in [false, true]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		var ai := _ai(on, 1)
		var bears := put_battlefield(0, "Grizzly Bears")
		put_battlefield(1, "Island")
		var recall := give_hand(1, "Ancestral Recall")
		g.doom_at_next_end_step(bears)   # their own doom, on their creature
		advance_to_step(Mtg.Step.END)
		assert_eq(g.stack.size(), 1)
		var guard := 0
		while g.current_step() == Mtg.Step.END and g.turn_number == 1 \
				and recall.zone == Mtg.Zone.HAND and guard < 20:
			guard += 1
			if g.priority_player == 1:
				ai.act(g)
			else:
				assert_ok(g.pass_priority(0))
		assert_ne(recall.zone, Mtg.Zone.HAND,
			"the held draw is cast in their end step once the doom resolves")
		assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


# ------------------------------------------------------ the 1997 answer --

func test_the_1997_answer_raises_the_shield_ahead() -> void:
	# The 1997 game (the "fifth" preset): the gaze happens as the end of
	# combat begins and nobody gets priority first, so the shield goes up
	# in the combat damage step, the last priority before it.
	for on in [false, true]:
		before_each()
		g.rules.set_preset("fifth")
		var ai := _ai(on, 1)
		var troll := put_battlefield(1, "Sedge Troll")
		var swamp := put_battlefield(1, "Swamp")
		var basilisk := put_battlefield(0, "Thicket Basilisk")
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(0, [basilisk.id]))
		advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
		assert_ok(g.declare_blockers(1, {troll.id: basilisk.id}))
		advance_to_step(Mtg.Step.COMBAT_DAMAGE)
		var guard := 0
		while g.current_step() == Mtg.Step.COMBAT_DAMAGE and guard < 20:
			guard += 1
			if g.priority_player == 1:
				ai.act(g)
			else:
				assert_ok(g.pass_priority(0))
		assert_true(g.stack.is_empty(), "the 1997 doom is no trigger")
		assert_eq(troll.zone, Mtg.Zone.BATTLEFIELD if on else Mtg.Zone.GRAVEYARD)
		assert_eq(swamp.tapped, on)


func test_the_1997_answer_uses_a_shield_already_up() -> void:
	# Under the 1997 answer the gaze happens as the step begins (Duel.hlp:
	# "Neither player can do anything during this step"): nothing is on
	# the stack, and only a shield raised before it saves the creature.
	for shielded in [false, true]:
		before_each()
		g.rules.delayed_effects_at_once = true
		_ai(true, 1)
		var troll := put_battlefield(1, "Sedge Troll")
		put_battlefield(1, "Swamp")
		var basilisk := put_battlefield(0, "Thicket Basilisk")
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(0, [basilisk.id]))
		advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
		assert_ok(g.declare_blockers(1, {troll.id: basilisk.id}))
		if shielded:
			assert_ok(g.pass_priority(0))
			add_mana(1, Mtg.ManaColor.B, 1)
			assert_ok(g.activate_ability(1, troll, 0, []))
			resolve_stack()
		advance_to_step(Mtg.Step.COMBAT_END)
		assert_true(g.stack.is_empty(), "the 1997 doom is no trigger")
		assert_eq(troll.zone,
			Mtg.Zone.BATTLEFIELD if shielded else Mtg.Zone.GRAVEYARD)
