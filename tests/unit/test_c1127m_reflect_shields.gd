extends GameTest
## PLAYER REPORT 2026-11-30 (engine/ai/spell_timing.gd, [method
## SpellTiming.reflect_of]): "On the Magician difficulty level, the AI
## wizards regularly cast 'Eye for an Eye' and 'Reverse Damage' with no
## targets on their turn, which do nothing … they should still be able to
## make better use of these cards." The class: an instant whose printed line
## is "The next time a source of your choice would deal damage to you this
## turn, …" — prevent that damage (Reverse Damage, Invulnerability,
## Shadowbane, Honorable Passage), deal it back too (Eye for an Eye), or
## send it to the source's controller instead (Reflect Damage).
##  1. THE READING, off the printed line.
##  2. NEVER WITH NOTHING COMING: our own main phase, our own combat, their
##     turn with nothing at us — on every rung; the gate's null arm is the
##     pilot as it was (it cast them in its own main phase).
##  3. IN ANSWER TO BURN on the stack that names us: cast, naming the spell.
##  4. IN THEIR DECLARED COMBAT, blocks known: cast on the hit worth a
##     card, naming the creature that deals it (a trampler over a blocker
##     before a smaller unblocked one), never on a small hit or a blocked
##     one; the game saved, the game won.
##  5. THE APPRENTICE (no held instants) has these moments too; the 1997
##     damage window keeps the prevention cards it already answers.
## Seat 0 is the pilot throughout.

const TIMING := preload("res://engine/ai/spell_timing.gd")


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _ai(profile: AiProfile = null) -> AiPlayer:
	var p := profile if profile != null else AiProfile.wizard()
	p.develops_late = false
	p.mistake_chance = 0.0
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	return ai


func _null() -> AiProfile:
	var p := AiProfile.magician()
	p.forecasts_tactics = false
	return p


func _rungs() -> Array:
	return [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(),
		AiProfile.wizard()]


func _plains(count := 4) -> void:
	for i in count: put_battlefield(0, "Plains")


## Our own first main phase, until the pilot passes on an empty stack.
func _main(ai: AiPlayer) -> Array:
	advance_to_next_turn()
	if g.active_player != 0:
		advance_to_next_turn()
	var lines: Array = []
	var guard := 0
	while guard < 30 and g.active_player == 0 and g.current_step() == Mtg.Step.MAIN1:
		guard += 1
		if g.priority_player == 0:
			var line := ai.act(g)
			if line == "pass" and g.stack.is_empty():
				break
			if line != "pass": lines.append(line)
		else:
			g.pass_priority(1)
	return lines


## Our own turn: [param attackers] attack, they block with [param blocks];
## the pilot answers every priority until the turn's end.
func _our_attack(ai: AiPlayer, attackers: Array, blocks: Dictionary = {}) -> Array:
	advance_to_next_turn()
	if g.active_player != 0:
		advance_to_next_turn()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var ids: Array = []
	for a in attackers: ids.append(a.id)
	assert_ok(g.declare_attackers(0, ids))
	var lines: Array = []
	var guard := 0
	while not g.game_over and guard < 80 and g.active_player == 0 \
			and g.current_step() <= Mtg.Step.END:
		guard += 1
		if g.awaiting_blockers:
			assert_ok(g.declare_blockers(1, blocks))
		elif g.priority_player == 0:
			var line := ai.act(g)
			if line != "pass": lines.append("%s: %s" % [Mtg.step_name(g.current_step()), line])
		else:
			g.pass_priority(1)
	return lines


## Their turn: [param attackers] attack, the pilot's [param blocks] are
## declared for it, and it answers every priority until the turn's end.
## [param ranked]: the source the engine's own ranking names first once
## the blocks are known (checked, when given).
func _their_attack(ai: AiPlayer, attackers: Array, blocks: Dictionary = {},
		ranked: CardInstance = null) -> Array:
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var ids: Array = []
	for a in attackers: ids.append(a.id)
	assert_ok(g.declare_attackers(1, ids))
	var lines: Array = []
	var guard := 0
	while not g.game_over and guard < 80 and g.active_player == 1 \
			and g.current_step() <= Mtg.Step.END:
		guard += 1
		if g.awaiting_blockers:
			assert_ok(g.declare_blockers(0, blocks))
			if ranked != null:
				assert_eq(g.damage_sources(Callable(), TargetRef.player(0))[0], ranked,
					"the engine's own first choice")
		elif g.priority_player == 0:
			var line := ai.act(g)
			if line != "pass": lines.append("%s: %s" % [Mtg.step_name(g.current_step()), line])
		else:
			g.pass_priority(1)
	return lines


## Their main phase: they cast [param spell_name] at [param target] (X
## [param x]) and the pilot answers until the stack is empty.
func _their_spell(ai: AiPlayer, spell_name: String, target: TargetRef, x := 0) -> Array:
	var spell := give_hand(1, spell_name)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(1, Mtg.ManaColor.R, 8)
	add_mana(1, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(1, spell, [target], x))
	var lines: Array = []
	var guard := 0
	while not g.stack.is_empty() and not g.game_over and guard < 30:
		guard += 1
		if g.priority_player == 0:
			var line := ai.act(g)
			if line != "pass": lines.append(line)
		else:
			g.pass_priority(1)
	return lines


func _watched(source: CardInstance) -> bool:
	for line in g.log_lines:
		if line.ends_with("watches %s" % source.data.card_name) \
				or line.contains("turn %s's damage into life" % source.data.card_name):
			return true
	return false


# ------------------------------------------------------------ 1 the reading --

func test_the_source_of_your_choice_is_read_off_the_printed_line() -> void:
	var rows := {"Eye for an Eye": TIMING.REFLECT_MIRROR,
		"Reverse Damage": TIMING.REFLECT_PREVENT, "Invulnerability": TIMING.REFLECT_PREVENT,
		"Shadowbane": TIMING.REFLECT_PREVENT, "Honorable Passage": TIMING.REFLECT_PREVENT,
		"Reflect Damage": TIMING.REFLECT_REDIRECT,
		"Circle of Protection: Red": 0, "Healing Salve": 0, "Jade Monolith": 0,
		"Kor Chant": 0, "Deflection": 0, "Holy Day": 0, "Lightning Bolt": 0,
		"Reverse Polarity": 0, "Righteous Aura": 0}
	for card_name in rows:
		assert_eq(TIMING.reflect_of(CardRegistry.get_card(card_name)), rows[card_name], card_name)


# ------------------------------------------------- 2 nothing coming, no cast --

func test_never_cast_in_our_own_main_phase() -> void:
	for card_name in ["Eye for an Eye", "Reverse Damage"]:
		for profile in _rungs():
			before_each()
			var ai := _ai(profile)
			_plains()
			put_battlefield(1, "Craw Wurm")
			put_battlefield(1, "Mountain")
			var card := give_hand(0, card_name)
			var lines := _main(ai)
			assert_eq(card.zone, Mtg.Zone.HAND, "%s %s: %s" % [card_name, profile.profile_name, lines])


func test_the_null_arm_casts_it_into_nothing_as_before() -> void:
	# The report, as the pilot played it before the reading: "cast Eye for
	# an Eye" in its own main phase, watching a creature that never attacks.
	for card_name in ["Eye for an Eye", "Reverse Damage"]:
		before_each()
		var ai := _ai(_null())
		_plains()
		put_battlefield(1, "Craw Wurm")
		var card := give_hand(0, card_name)
		var lines := _main(ai)
		assert_ne(card.zone, Mtg.Zone.HAND, "%s: %s" % [card_name, lines])


func test_never_cast_in_our_own_combat() -> void:
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		var giant := put_battlefield(0, "Hill Giant")
		put_battlefield(1, "Grizzly Bears")
		var eye := give_hand(0, "Eye for an Eye")
		var reverse := give_hand(0, "Reverse Damage")
		var lines := _our_attack(ai, [giant])
		assert_eq(eye.zone, Mtg.Zone.HAND, "%s: %s" % [profile.profile_name, lines])
		assert_eq(reverse.zone, Mtg.Zone.HAND, "%s: %s" % [profile.profile_name, lines])


func test_never_cast_when_their_attack_hits_nothing_of_ours() -> void:
	# Blocked by a wall: nothing gets through to us.
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		var wall := put_battlefield(0, "Wall of Stone")
		var wurm := put_battlefield(1, "Craw Wurm")
		var eye := give_hand(0, "Eye for an Eye")
		var reverse := give_hand(0, "Reverse Damage")
		var lines := _their_attack(ai, [wurm], {wall.id: wurm.id})
		assert_eq(eye.zone, Mtg.Zone.HAND, "%s: %s" % [profile.profile_name, lines])
		assert_eq(reverse.zone, Mtg.Zone.HAND, "%s: %s" % [profile.profile_name, lines])
		assert_eq(g.players[0].life, 20)


func test_a_small_hit_keeps_the_eye() -> void:
	# Two back at their face is not a card.
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		var bears := put_battlefield(1, "Grizzly Bears")
		var eye := give_hand(0, "Eye for an Eye")
		var lines := _their_attack(ai, [bears])
		assert_eq(eye.zone, Mtg.Zone.HAND, "%s: %s" % [profile.profile_name, lines])
		assert_eq(g.players[0].life, 18)


func test_burn_at_our_creature_is_not_theirs() -> void:
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		var lions := put_battlefield(0, "Savannah Lions")
		var eye := give_hand(0, "Eye for an Eye")
		var reverse := give_hand(0, "Reverse Damage")
		var lines := _their_spell(ai, "Lightning Bolt", TargetRef.card(lions))
		assert_eq(eye.zone, Mtg.Zone.HAND, "%s: %s" % [profile.profile_name, lines])
		assert_eq(reverse.zone, Mtg.Zone.HAND, "%s: %s" % [profile.profile_name, lines])


# -------------------------------------------------------- 3 burn at our face --

func test_eye_for_an_eye_answers_a_fireball_at_us() -> void:
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		put_battlefield(1, "Craw Wurm")   # the biggest body is not the source
		var eye := give_hand(0, "Eye for an Eye")
		var lines := _their_spell(ai, "Fireball", TargetRef.player(0), 4)
		assert_eq(eye.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(g.players[0].life, 16, profile.profile_name)
		assert_eq(g.players[1].life, 16, "%s: the Fireball's four come back" % profile.profile_name)


func test_reverse_damage_answers_a_bolt_at_us() -> void:
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		put_battlefield(1, "Craw Wurm")
		var reverse := give_hand(0, "Reverse Damage")
		var lines := _their_spell(ai, "Lightning Bolt", TargetRef.player(0))
		assert_eq(reverse.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(g.players[0].life, 23, "%s: the Bolt's three as life" % profile.profile_name)


# ------------------------------------------------------- 4 their declared combat --

func test_eye_for_an_eye_answers_the_big_unblocked_attacker() -> void:
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		var wurm := put_battlefield(1, "Craw Wurm")
		var bears := put_battlefield(1, "Grizzly Bears")
		var eye := give_hand(0, "Eye for an Eye")
		var lines := _their_attack(ai, [bears, wurm])
		assert_eq(eye.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_true(_watched(wurm), "%s: it names the Wurm" % profile.profile_name)
		assert_eq(g.players[1].life, 14, profile.profile_name)
		assert_eq(g.players[0].life, 12, profile.profile_name)


func test_reverse_damage_answers_the_big_unblocked_attacker() -> void:
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		var wurm := put_battlefield(1, "Craw Wurm")
		var bears := put_battlefield(1, "Grizzly Bears")
		var reverse := give_hand(0, "Reverse Damage")
		var lines := _their_attack(ai, [bears, wurm])
		assert_eq(reverse.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(g.players[0].life, 24, "%s: six as life, the Bears' two taken" % profile.profile_name)


func test_the_trampler_over_a_blocker_is_the_source_named() -> void:
	# The engine's own ranking puts an unblocked attacker first; the Giant's
	# five over our Lions is the bigger hit, and the one the cast was for.
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		var lions := put_battlefield(0, "Savannah Lions")
		var giant := put_battlefield(1, "Craw Giant")
		var bears := put_battlefield(1, "Grizzly Bears")
		var eye := give_hand(0, "Eye for an Eye")
		var lines := _their_attack(ai, [giant, bears], {lions.id: giant.id}, bears)
		assert_eq(eye.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_true(_watched(giant), "%s: it names the Giant" % profile.profile_name)
		assert_eq(g.players[1].life, 15, "%s: the five over the Lions come back" % profile.profile_name)


func test_the_eye_that_wins_and_the_reverse_that_saves() -> void:
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		g.players[1].life = 3
		var bears := put_battlefield(1, "Grizzly Bears")
		var hill := put_battlefield(1, "Hill Giant")
		give_hand(0, "Eye for an Eye")
		var lines := _their_attack(ai, [bears, hill])
		assert_true(g.game_over and g.winner == 0, "%s: %s" % [profile.profile_name, lines])
	for profile in _rungs():
		before_each()
		var ai := _ai(profile)
		_plains()
		g.players[0].life = 5
		var wurm := put_battlefield(1, "Craw Wurm")
		give_hand(0, "Reverse Damage")
		var lines := _their_attack(ai, [wurm])
		assert_false(g.game_over, "%s: %s" % [profile.profile_name, lines])
		assert_eq(g.players[0].life, 11, profile.profile_name)


func test_the_null_arm_lets_the_attack_through() -> void:
	var ai := _ai(_null())
	_plains()
	var wurm := put_battlefield(1, "Craw Wurm")
	var eye := give_hand(0, "Eye for an Eye")
	var lines := _their_attack(ai, [wurm])
	assert_eq(eye.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(g.players[0].life, 14)


# ---------------------------------------------- 5 the Apprentice, the 1997 window --

func test_the_apprentice_raises_the_other_shields_of_the_class() -> void:
	# Pack 8 and 9's spells are the Mirage reading's for a pilot that holds
	# instants (it casts them as before); the Apprentice reads them here.
	for card_name in ["Invulnerability", "Shadowbane", "Reflect Damage"]:
		before_each()
		var ai := _ai(AiProfile.apprentice())
		for i in (5 if card_name == "Reflect Damage" else 2): put_battlefield(0, "Plateau")
		var wurm := put_battlefield(1, "Craw Wurm")
		var card := give_hand(0, card_name)
		var lines := _their_attack(ai, [wurm])
		assert_ne(card.zone, Mtg.Zone.HAND, "%s: %s" % [card_name, lines])
		assert_eq(g.players[0].life, 20, card_name)
	before_each()
	var magician := _ai(AiProfile.magician())
	_plains()
	var attacker := put_battlefield(1, "Craw Wurm")
	give_hand(0, "Invulnerability")
	var said := _their_attack(magician, [attacker])
	assert_eq(said, ["Declare Blockers: cast Invulnerability: shields us"], "the Mirage reading's line")


func test_the_1997_window_keeps_its_own_cards() -> void:
	# Under the damage-prevention window Reverse Damage is the window's
	# answer (at the panic line); the Eye, which the window never reads,
	# is cast in the declared combat.
	var ai := _ai(AiProfile.magician())
	g.rules.damage_prevention_window = true
	_plains(6)
	g.players[0].life = 5
	var wurm := put_battlefield(1, "Craw Wurm")
	give_hand(0, "Reverse Damage")
	var lines := _their_attack(ai, [wurm])
	assert_false(str(lines).contains("Declare Blockers"), str(lines))
	assert_string_contains(str(lines), "Combat Damage: answers 6 from Craw Wurm with Reverse Damage")
	assert_eq(g.players[0].life, 11)
	before_each()
	ai = _ai(AiProfile.magician())
	g.rules.damage_prevention_window = true
	_plains()
	wurm = put_battlefield(1, "Craw Wurm")
	var eye := give_hand(0, "Eye for an Eye")
	lines = _their_attack(ai, [wurm])
	assert_eq(eye.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(g.players[1].life, 14)
