extends GameTest
## ROUND 7, THE HEALER (engine/ai/spell_timing.gd `heal_of`, `_heal_stack`,
## `_heal_combat`, `forecast_heal`): damage prevention from an ACTIVATED
## ability of a creature or an artifact of ours ("{T}: Prevent the next 1
## damage that would be dealt to any target this turn", "… to target
## creature …", "… to you …", "… to this creature …"). Outside the 1997
## damage window the pilot never used one: the ability scorer has no arm
## for a prevention, and the wards read only spells.
##  1. THE SHAPE, read off the ability's effects and printed line.
##  2. IN ANSWER to burn on the stack that kills a creature of ours, or our
##     life — two healers together when one is not enough.
##  3. IN A DECLARED COMBAT, blocks known: the creature saved, the fight
##     turned, the game saved.
##  4. KEPT where it saves nothing; the null arm, the Apprentice; nothing
##     of the forecast left behind.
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
	var p := AiProfile.wizard()
	p.forecasts_tactics = false
	return p


func _holders() -> Array:
	return [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]


## Their main phase: they cast [param spell_name] at [param victim] and the
## pilot answers until the stack is empty. [param hurt]: damage already on
## that creature as they cast it.
func _their_spell(ai: AiPlayer, spell_name: String, victim: TargetRef, hurt := 0) -> Array:
	var spell := give_hand(1, spell_name)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	if hurt > 0:
		g.find_instance(victim.instance_id).damage = hurt
	add_mana(1, Mtg.ManaColor.R, 3)
	add_mana(1, Mtg.ManaColor.B, 3)
	assert_ok(g.cast_spell(1, spell, [victim]))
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


## Their turn: [param attackers] attack, [param blocks] is declared for the
## pilot, which answers every priority until the turn's end.
func _their_attack(ai: AiPlayer, attackers: Array, blocks: Dictionary = {}) -> Array:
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
		elif g.priority_player == 0:
			var line := ai.act(g)
			if line != "pass": lines.append("%s: %s" % [Mtg.step_name(g.current_step()), line])
		else:
			g.pass_priority(1)
	return lines


## The first activated ability [param card_name] has on the battlefield
## (a prevention's index where the card has two), null for none.
func _ability(card_name: String) -> ActivatedAbility:
	var inst := put_battlefield(0, card_name)
	for ability in inst.cur_activated_abilities:
		for e in ability.effects:
			if e.is_damage_prevention:
				return ability
	return inst.cur_activated_abilities[0] if not inst.cur_activated_abilities.is_empty() else null


# ------------------------------------------------------------- 1 the shape --

func test_the_healer_is_read_off_the_ability() -> void:
	var rows := {"Samite Healer": TIMING.HEAL_ANY, "Master Healer": TIMING.HEAL_ANY,
		"Orim, Samite Healer": TIMING.HEAL_ANY, "Amulet of Kroog": TIMING.HEAL_ANY,
		"Kei Takahashi": TIMING.HEAL_CREATURE, "Squee's Toy": TIMING.HEAL_CREATURE,
		"Conservator": TIMING.HEAL_YOU, "Shield of the Ages": TIMING.HEAL_YOU,
		"Rock Hydra": TIMING.HEAL_SELF, "Ethereal Champion": TIMING.HEAL_SELF,
		"Circle of Protection: Red": 0, "Serra's Hymn": 0, "Jade Monolith": 0,
		"Daughter of Autumn": 0, "Soldevi Heretic": 0, "Ivory Cup": 0,
		"Prodigal Sorcerer": 0, "Drudge Skeletons": 0}
	for card_name in rows:
		assert_eq(TIMING.heal_of(_ability(card_name)), rows[card_name], card_name)


# ------------------------------------------------------------ 2 the stack --

func test_samite_healer_answers_the_shock() -> void:
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		var healer := put_battlefield(0, "Samite Healer")
		var bears := put_battlefield(0, "Grizzly Bears")
		var lines := _their_spell(ai, "Shock", TargetRef.card(bears))
		assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_true(healer.tapped, profile.profile_name)
		assert_eq(lines, ["activated Samite Healer: shields Grizzly Bears"], profile.profile_name)


func test_the_null_arm_and_the_apprentice_let_the_shock_kill() -> void:
	for profile in [_null(), AiProfile.apprentice()]:
		before_each()
		var ai := _ai(profile)
		var healer := put_battlefield(0, "Samite Healer")
		var bears := put_battlefield(0, "Grizzly Bears")
		_their_spell(ai, "Shock", TargetRef.card(bears))
		assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)
		assert_false(healer.tapped, profile.profile_name)


func test_the_healer_comes_before_the_card() -> void:
	# A free tap saves the Bears: the Giant Growth stays in hand.
	var ai := _ai()
	put_battlefield(0, "Forest")
	var growth := give_hand(0, "Giant Growth")
	var healer := put_battlefield(0, "Samite Healer")
	var bears := put_battlefield(0, "Grizzly Bears")
	var lines := _their_spell(ai, "Shock", TargetRef.card(bears))
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_true(healer.tapped, str(lines))
	assert_eq(growth.zone, Mtg.Zone.HAND, str(lines))


func test_two_healers_answer_the_bolt_together() -> void:
	# Three points at a 2/2: one point prevented is not enough, two are.
	var ai := _ai()
	var first := put_battlefield(0, "Samite Healer")
	var second := put_battlefield(0, "Samite Healer")
	var bears := put_battlefield(0, "Grizzly Bears")
	var lines := _their_spell(ai, "Lightning Bolt", TargetRef.card(bears))
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_true(first.tapped and second.tapped, str(lines))


func test_the_healer_saves_our_last_life() -> void:
	var ai := _ai()
	var healer := put_battlefield(0, "Samite Healer")
	g.players[0].life = 2
	var lines := _their_spell(ai, "Shock", TargetRef.player(0))
	assert_false(g.game_over, str(lines))
	assert_eq(g.players[0].life, 1)
	assert_true(healer.tapped)


func test_a_healer_for_its_controller_and_one_for_itself() -> void:
	# "{3}, {T}: Prevent the next 2 damage that would be dealt to you"; "{R}:
	# Prevent the next 1 damage that would be dealt to this creature".
	var ai := _ai()
	for i in 3: put_battlefield(0, "Plains")
	var conservator := put_battlefield(0, "Conservator")
	g.players[0].life = 3
	_their_spell(ai, "Lightning Bolt", TargetRef.player(0))
	assert_false(g.game_over)
	assert_eq(g.players[0].life, 2)
	assert_true(conservator.tapped)
	before_each()
	ai = _ai()
	var champion := put_battlefield(0, "Ethereal Champion")   # "Pay 1 life: …"
	var lines := _their_spell(ai, "Shock", TargetRef.card(champion), 2)
	assert_eq(champion.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(g.players[0].life, 19, "one life paid")


# ----------------------------------------------------------- 3 the combat --

func test_the_healer_turns_the_fight() -> void:
	# Bears against Bears: both die; one point off ours, theirs alone.
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		var healer := put_battlefield(0, "Samite Healer")
		var ours := put_battlefield(0, "Grizzly Bears")
		var theirs := put_battlefield(1, "Grizzly Bears")
		var lines := _their_attack(ai, [theirs], {ours.id: theirs.id})
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)
		assert_eq(lines, ["Declare Blockers: activated Samite Healer: shields Grizzly Bears"],
			profile.profile_name)
		assert_not_null(healer)


func test_the_healer_saves_the_game_in_combat() -> void:
	var ai := _ai()
	var healer := put_battlefield(0, "Master Healer")
	var giant := put_battlefield(1, "Hill Giant")
	g.players[0].life = 3
	var lines := _their_attack(ai, [giant])
	assert_false(g.game_over, str(lines))
	assert_eq(g.players[0].life, 3, "four prevented of three")
	assert_eq(lines, ["Declare Blockers: activated Master Healer: shields us"])
	assert_not_null(healer)


# ------------------------------------------------------ 4 kept, and clean --

func test_the_healer_is_kept_where_it_saves_nothing() -> void:
	# A Shock the Wurm lives through; a Bolt one point does not stop; a
	# Terror that is no damage; a Shock at twenty life.
	var ai := _ai()
	var healer := put_battlefield(0, "Samite Healer")
	var wurm := put_battlefield(0, "Craw Wurm")
	var lines := _their_spell(ai, "Shock", TargetRef.card(wurm))
	assert_false(healer.tapped, str(lines))
	before_each()
	ai = _ai()
	healer = put_battlefield(0, "Samite Healer")
	var bears := put_battlefield(0, "Grizzly Bears")
	lines = _their_spell(ai, "Lightning Bolt", TargetRef.card(bears))
	assert_false(healer.tapped, str(lines))
	before_each()
	ai = _ai()
	healer = put_battlefield(0, "Samite Healer")
	bears = put_battlefield(0, "Grizzly Bears")
	lines = _their_spell(ai, "Terror", TargetRef.card(bears))
	assert_false(healer.tapped, str(lines))
	before_each()
	ai = _ai()
	healer = put_battlefield(0, "Samite Healer")
	lines = _their_spell(ai, "Shock", TargetRef.player(0))
	assert_false(healer.tapped, str(lines))
	assert_eq(g.players[0].life, 18)


func test_the_forecast_leaves_nothing_behind() -> void:
	var ai := _ai()
	var healer := put_battlefield(0, "Samite Healer")
	var bears := put_battlefield(0, "Grizzly Bears")
	var shock := give_hand(1, "Shock")
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(1, Mtg.ManaColor.R, 1)
	assert_ok(g.cast_spell(1, shock, [TargetRef.card(bears)]))
	g.pass_priority(1)
	assert_eq(g.priority_player, 0)
	var state := g.rng.state
	var seen := TIMING.forecast_heal(g, ai,
		[[{"src": healer, "index": 0, "kind": TIMING.HEAL_ANY, "price": 0.0},
			[TargetRef.card(bears)]]], false)
	assert_false(seen.is_empty())
	assert_eq(int(seen["ours_lost"]), 0, "the Bears live in the forecast")
	assert_eq(g.rng.state, state)
	assert_null(g.undo_log)
	assert_false(healer.tapped)
	assert_eq(bears.prevention, 0)
	assert_eq(g.stack.size(), 1)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_the_circle_still_answers_by_its_own_reading() -> void:
	# A "source of your choice" shield is the Mirage reading's
	# (mirage_tactics.gd `shield_response`), and stays so.
	var ai := _ai()
	var circle := put_battlefield(0, "Circle of Protection: Red")
	put_battlefield(0, "Plains")
	g.players[0].life = 3
	var lines := _their_spell(ai, "Lightning Bolt", TargetRef.player(0))
	assert_false(g.game_over, str(lines))
	assert_eq(g.players[0].life, 3)
	assert_not_null(circle)
