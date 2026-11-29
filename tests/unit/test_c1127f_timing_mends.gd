extends GameTest
## ROUND 6 OF THE PLAYER REPORT 2026-11-26, the spell timing's leftovers
## (engine/ai/spell_timing.gd):
##  1. THE MEND ([method SpellTiming.mend_of]: "Prevent the next 1 damage that
##     would be dealt to any target this turn", "Prevent the next X damage
##     …", "… to any number of targets, divided as you choose"): held and
##     never cast. Now on our creature a spell of theirs or the declared
##     combat kills, and on the pilot itself when that saves its life.
##  2. THE SWITCH THAT KILLS at their end step, or in answer to their spell
##     — it waited for the pilot's own main phase.
##  3. THE X OF A RESPONSE under a toll on every cast ("counter it unless
##     that player pays {3}").
## Each beside the gate's null arm ([member AiProfile.forecasts_tactics]
## off) or a control where the card is kept.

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


func _lands(count: int, card_name := "Plains") -> void:
	for i in count: put_battlefield(0, card_name)


## Their turn: [param attackers] attack, the pilot answers every priority
## it gets until the turn's end; [param blocks] is declared for it.
func _their_attack(ai: AiPlayer, attackers: Array, blocks: Dictionary = {}) -> Array:
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var ids: Array = []
	for a in attackers: ids.append(a.id)
	if not ids.is_empty():
		assert_ok(g.declare_attackers(1, ids))
	var lines: Array = []
	var guard := 0
	while not g.game_over and guard < 80 and g.active_player == 1 \
			and g.current_step() <= Mtg.Step.END:
		guard += 1
		if g.awaiting_attackers:
			assert_ok(g.declare_attackers(1, []))
		elif g.awaiting_blockers:
			assert_ok(g.declare_blockers(0, blocks))
		elif g.priority_player == 0:
			var line := ai.act(g)
			if line != "pass": lines.append("%s: %s" % [Mtg.step_name(g.current_step()), line])
		else:
			g.pass_priority(1)
	return lines


## Their main phase: they cast [param spell_name] at [param target] and the
## pilot answers until the stack is empty.
func _their_spell(ai: AiPlayer, spell_name: String, target: TargetRef, x := 0) -> Array:
	var spell := give_hand(1, spell_name)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	for color in [Mtg.ManaColor.R, Mtg.ManaColor.B, Mtg.ManaColor.W, Mtg.ManaColor.U,
			Mtg.ManaColor.G]:
		add_mana(1, color, 8)
	assert_ok(g.cast_spell(1, spell, [target], x))
	var lines: Array = []
	var guard := 0
	while not g.stack.is_empty() and not g.game_over and guard < 30:
		guard += 1
		if g.priority_player == 0:
			lines.append(ai.act(g))
		else:
			g.pass_priority(1)
	return lines


# ----------------------------------------------------- the printed shape --

func test_the_mend_is_read_off_the_printed_line() -> void:
	var rows := {"Guardian Angel": TIMING.MEND_ANY, "Bandage": TIMING.MEND_ANY,
		"Heal": TIMING.MEND_ANY, "Scars of the Veteran": TIMING.MEND_ANY,
		"Healing Salve": TIMING.MEND_ANY, "Alabaster Potion": TIMING.MEND_ANY,
		"Remedy": TIMING.MEND_DIVIDED,
		"Anoint": 0, "Temper": 0, "Death Ward": 0, "Reverse Damage": 0, "Giant Growth": 0,
		"Lightning Bolt": 0, "Fireball": 0, "Samite Healer": 0, "Stream of Life": 0}
	for card_name in rows:
		assert_eq(TIMING.mend_of(CardRegistry.get_card(card_name)), rows[card_name], card_name)
	assert_eq(int(TIMING.shape_of(CardRegistry.get_card("Healing Salve"))["mend_mode"]), 1)
	assert_eq(int(TIMING.shape_of(CardRegistry.get_card("Guardian Angel"))["mend_mode"]), 0)
	assert_eq(TIMING._mend_line("prevent the next 2 damage that would be dealt to any target this turn"), TIMING.MEND_ANY)
	assert_eq(TIMING._mend_line("prevent the next 3 damage that would be dealt to target creature this turn"), 0)
	assert_eq(TIMING._mend_line("prevent the next 2 combat damage that would be dealt to any target this turn"), 0)
	# The wards of last round read as they did.
	assert_eq(TIMING.ward_of(CardRegistry.get_card("Guardian Angel")), 0)
	assert_eq(TIMING.ward_of(CardRegistry.get_card("Anoint")), TIMING.WARD_PREVENT)


# --------------------------------------------------------------- 1 the mend --

func test_a_mend_answers_the_bolt_at_our_creature() -> void:
	for card_name in ["Guardian Angel", "Healing Salve", "Scars of the Veteran", "Remedy"]:
		before_each()
		var ai := _ai()
		_lands(6)
		var ours := put_battlefield(0, "Hill Giant")
		var card := give_hand(0, card_name)
		var lines := _their_spell(ai, "Lightning Bolt", TargetRef.card(ours))
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [card_name, lines])
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [card_name, lines])
		assert_eq(g.players[0].life, 20)


func test_the_null_arm_keeps_the_mend() -> void:
	var ai := _ai(_null())
	_lands(6)
	var ours := put_battlefield(0, "Hill Giant")
	var card := give_hand(0, "Guardian Angel")
	var lines := _their_spell(ai, "Lightning Bolt", TargetRef.card(ours))
	assert_eq(card.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(ours.zone, Mtg.Zone.GRAVEYARD)


func test_the_x_of_a_mend_is_what_keeps_the_creature() -> void:
	# The Bolt's three at a 3/3: one point prevented is enough, with six
	# Plains open — {1}{W}, and four stay untapped.
	var ai := _ai()
	_lands(6)
	var ours := put_battlefield(0, "Hill Giant")
	give_hand(0, "Guardian Angel")
	var lines := _their_spell(ai, "Lightning Bolt", TargetRef.card(ours))
	assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	var open := 0
	for land in g.players[0].battlefield:
		if land.is_land() and not land.tapped: open += 1
	assert_eq(open, 4, str(lines))


func test_a_mend_saves_the_pilots_life_from_a_spell() -> void:
	for card_name in ["Guardian Angel", "Healing Salve", "Remedy", "Bandage"]:
		before_each()
		var ai := _ai()
		_lands(6)
		g.players[0].life = 3
		var card := give_hand(0, card_name)
		var lines := _their_spell(ai, "Lightning Bolt", TargetRef.player(0))
		assert_false(g.game_over, "%s: %s" % [card_name, lines])
		assert_gt(g.players[0].life, 0, "%s: %s" % [card_name, lines])
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [card_name, lines])


func test_a_mend_saves_the_pilots_life_in_a_combat() -> void:
	for card_name in ["Guardian Angel", "Healing Salve", "Remedy"]:
		before_each()
		var ai := _ai()
		_lands(6)
		g.players[0].life = 3
		var giant := put_battlefield(1, "Hill Giant")
		var card := give_hand(0, card_name)
		var lines := _their_attack(ai, [giant])
		assert_false(g.game_over, "%s: %s" % [card_name, lines])
		assert_gt(g.players[0].life, 0, "%s: %s" % [card_name, lines])
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [card_name, lines])


func test_a_mend_is_kept_for_a_point_of_life_or_nothing() -> void:
	# A Bolt at a healthy pilot; a Bolt at a Wurm that lives; a Terror.
	for card_name in ["Guardian Angel", "Remedy", "Healing Salve"]:
		before_each()
		var ai := _ai()
		_lands(6)
		var card := give_hand(0, card_name)
		var lines := _their_spell(ai, "Lightning Bolt", TargetRef.player(0))
		assert_eq(card.zone, Mtg.Zone.HAND, "%s: %s" % [card_name, lines])
		before_each()
		ai = _ai()
		_lands(6)
		var wurm := put_battlefield(0, "Craw Wurm")
		card = give_hand(0, card_name)
		lines = _their_spell(ai, "Lightning Bolt", TargetRef.card(wurm))
		assert_eq(card.zone, Mtg.Zone.HAND, "%s: %s" % [card_name, lines])
		before_each()
		ai = _ai()
		_lands(6)
		var giant := put_battlefield(0, "Hill Giant")
		card = give_hand(0, card_name)
		lines = _their_spell(ai, "Terror", TargetRef.card(giant))
		assert_eq(card.zone, Mtg.Zone.HAND, "%s: %s" % [card_name, lines])


func test_a_mend_wins_the_declared_fight() -> void:
	# Giant against Giant: both die; with one point prevented, theirs alone.
	var ai := _ai()
	_lands(6)
	var ours := put_battlefield(0, "Hill Giant")
	var theirs := put_battlefield(1, "Hill Giant")
	var card := give_hand(0, "Guardian Angel")
	var lines := _their_attack(ai, [theirs], {ours.id: theirs.id})
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD)


func test_a_division_goes_where_it_saves_the_most() -> void:
	# Our Angel blocks a Wurm (six at a 4/4: three to prevent), our Giant a
	# Giant (three at a 3/3: one): five cover both.
	var ai := _ai()
	_lands(2)
	var angel := put_battlefield(0, "Serra Angel")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(1, "Craw Wurm")
	var theirs := put_battlefield(1, "Hill Giant")
	var card := give_hand(0, "Remedy")
	var lines := _their_attack(ai, [wurm, theirs], {angel.id: wurm.id, giant.id: theirs.id})
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, str(lines))


func test_a_division_saves_the_life_first() -> void:
	# At two life, an unblocked Giant's three and a Wurm on our Bears: the
	# pilot's life comes first — two of the five — and three do not save the
	# Bears from six, so the rest goes to the life as well.
	var ai := _ai()
	_lands(2)
	g.players[0].life = 2
	var bears := put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(1, "Craw Wurm")
	var theirs := put_battlefield(1, "Hill Giant")
	var card := give_hand(0, "Remedy")
	var lines := _their_attack(ai, [wurm, theirs], {bears.id: wurm.id})
	assert_false(g.game_over, str(lines))
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(g.players[0].life, 2, str(lines))


# ------------------------------------------------- 2 the switch that kills --

func test_the_switch_kills_at_their_end_step() -> void:
	for card_name in ["Transmutation", "About Face"]:
		for profile in [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
			before_each()
			var ai := _ai(profile)
			_lands(2, "Swamp" if card_name == "Transmutation" else "Mountain")
			var wall := put_battlefield(1, "Wall of Stone")
			var card := give_hand(0, card_name)
			var lines := _their_attack(ai, [])
			assert_eq(wall.zone, Mtg.Zone.GRAVEYARD, "%s %s: %s" % [card_name, profile.profile_name, lines])
			assert_eq(card.zone, Mtg.Zone.GRAVEYARD)
			assert_true(lines.size() == 1 and String(lines[0]).begins_with("End"), str(lines))


func test_the_switch_is_kept_at_their_end_step_where_it_kills_nothing() -> void:
	var ai := _ai()
	_lands(2, "Swamp")
	var bears := put_battlefield(1, "Grizzly Bears")
	var card := give_hand(0, "Transmutation")
	var lines := _their_attack(ai, [])
	assert_eq(card.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	# The null arm keeps it even with the Wall there.
	before_each()
	ai = _ai(_null())
	_lands(2, "Swamp")
	var wall := put_battlefield(1, "Wall of Stone")
	card = give_hand(0, "Transmutation")
	lines = _their_attack(ai, [])
	assert_eq(wall.zone, Mtg.Zone.BATTLEFIELD, str(lines))


func test_the_switch_kills_in_answer_to_their_spell() -> void:
	# Their Holy Strength on their Wall of Stone: the Wall dies first.
	var ai := _ai()
	_lands(2, "Swamp")
	var wall := put_battlefield(1, "Wall of Stone")
	var card := give_hand(0, "Transmutation")
	var lines := _their_spell(ai, "Holy Strength", TargetRef.card(wall))
	assert_eq(wall.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD, str(lines))


# ------------------------------------------------------ 3 the X under a toll --

func test_the_x_of_a_response_leaves_the_toll() -> void:
	# Nether Void: "counter it unless that player pays {3}". Guardian Angel
	# for one is {1}{W} and the three: five Plains cast it, four do not.
	var ai := _ai()
	_lands(5)
	put_battlefield(1, "Nether Void")
	var ours := put_battlefield(0, "Hill Giant")
	var card := give_hand(0, "Guardian Angel")
	var lines := _their_spell(ai, "Lightning Bolt", TargetRef.card(ours))
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	before_each()
	ai = _ai()
	_lands(4)
	put_battlefield(1, "Nether Void")
	ours = put_battlefield(0, "Hill Giant")
	card = give_hand(0, "Guardian Angel")
	lines = _their_spell(ai, "Lightning Bolt", TargetRef.card(ours))
	assert_eq(card.zone, Mtg.Zone.HAND, "the X would be cast into the Void unpaid: %s" % [lines])
