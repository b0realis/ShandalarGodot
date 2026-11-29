extends GameTest
## ROUND 5 OF THE PLAYER REPORT 2026-11-26, the spell timing's leftovers
## (engine/ai/spell_timing.gd, [method SpellTiming.ward_of]): two classes of
## one-creature instants the pilot held and never cast.
##  1. THE SHIELD OF SO MUCH ("Prevent the next 3 damage that would be dealt
##     to target creature this turn", "Prevent the next X damage …"): on our
##     own creature, in answer to burn that names it or in a declared combat
##     once the blocks are known, when the creature lives (or wins) by it;
##     the buyback paid when the mana is there; the X what is prevented.
##  2. THE ONE REGENERATION ("Regenerate target creature."): on our creature
##     in answer to a destruction regeneration answers, to lethal burn, or in
##     a declared combat it would die in — and "You gain control of that
##     creature if it regenerates this way" on THEIR creature that dies too.
## Each beside the gate's null arm ([member AiProfile.forecasts_tactics]
## off) or a control where the card is kept.

const TIMING := preload("res://engine/ai/spell_timing.gd")

const LANDS := ["Plains", "Plains", "Plains", "Plains", "Plains", "Plains", "Plains",
	"Plains", "Plains"]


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


func _lands(count := 9) -> void:
	for i in count: put_battlefield(0, LANDS[i])


## Our main phase, until the pilot passes.
func _main(ai: AiPlayer) -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	var lines: Array = []
	for _i in 8:
		if g.game_over or g.priority_player != 0 or g.current_step() != Mtg.Step.MAIN1:
			break
		var line := ai.act(g)
		lines.append(line)
		if not g.stack.is_empty(): resolve_stack()
		if line == "" or line == "pass": break
	return lines


## Their turn: [param attackers] attack, the pilot answers every priority
## it gets until the turn's end; [param blocks] is declared for it.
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


## Their main phase: they cast [param spell_name] at [param victim] and the
## pilot answers until the stack is empty.
func _their_spell(ai: AiPlayer, spell_name: String, victim: CardInstance) -> Array:
	var spell := give_hand(1, spell_name)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	for color in [Mtg.ManaColor.R, Mtg.ManaColor.B, Mtg.ManaColor.W, Mtg.ManaColor.U,
			Mtg.ManaColor.G]:
		add_mana(1, color, 6)
	assert_ok(g.cast_spell(1, spell, [TargetRef.card(victim)]))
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

func test_the_ward_is_read_off_the_printed_line() -> void:
	var rows := {"Anoint": TIMING.WARD_PREVENT, "Temper": TIMING.WARD_PREVENT,
		"Death Ward": TIMING.WARD_REGEN, "Debt of Loyalty": TIMING.WARD_STEAL,
		"Silhouette": 0, "Indestructible Aura": 0, "Reincarnation": 0, "Giant Growth": 0,
		"Lightning Bolt": 0, "Terror": 0, "Healing Salve": 0, "Guardian Angel": 0,
		"Bandage": 0, "Remedy": 0, "Regeneration": 0, "Drudge Skeletons": 0}
	for card_name in rows:
		assert_eq(TIMING.ward_of(CardRegistry.get_card(card_name)), rows[card_name], card_name)
	for card_name in ["Anoint", "Temper", "Death Ward"]:
		assert_true(TIMING.aims_home(CardRegistry.get_card(card_name)), card_name)
	assert_eq(TIMING._read_ward(TIMING.plain("Buyback {3}\nPrevent the next 3 damage that would be dealt to target creature this turn.")), TIMING.WARD_PREVENT)
	assert_eq(TIMING._read_ward(TIMING.plain("Prevent the next 2 damage that would be dealt to target white creature this turn.")), TIMING.WARD_PREVENT)
	assert_eq(TIMING._read_ward(TIMING.plain("Prevent the next 2 combat damage that would be dealt by target creature this turn.")), 0)
	assert_eq(TIMING._read_ward(TIMING.plain("Regenerate target black creature.")), TIMING.WARD_REGEN)
	assert_eq(TIMING._read_ward(TIMING.plain("Destroy target creature. It can't be regenerated.")), 0)


func test_none_of_them_is_cast_in_the_main_phase() -> void:
	for card_name in ["Anoint", "Temper", "Death Ward", "Debt of Loyalty"]:
		before_each()
		var ai := _ai()
		_lands()
		put_battlefield(0, "Grizzly Bears")
		put_battlefield(1, "Hill Giant")
		var card := give_hand(0, card_name)
		var lines := _main(ai)
		assert_eq(card.zone, Mtg.Zone.HAND, "%s: %s" % [card_name, lines])


# -------------------------------------------------- 1 the shield of so much --

func test_anoint_answers_the_bolt_and_pays_its_buyback() -> void:
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_lands(4)
		var ours := put_battlefield(0, "Hill Giant")
		var card := give_hand(0, "Anoint")
		var lines := _their_spell(ai, "Lightning Bolt", ours)
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(card.zone, Mtg.Zone.HAND, "bought back, %s: %s" % [profile.profile_name, lines])
		assert_eq(g.players[0].graveyard.size(), 0)
		# One Plains: the printed row, and the card is spent.
		before_each()
		ai = _ai(profile)
		_lands(1)
		ours = put_battlefield(0, "Hill Giant")
		card = give_hand(0, "Anoint")
		lines = _their_spell(ai, "Lightning Bolt", ours)
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])


func test_anoint_wins_the_declared_fight() -> void:
	# Giant against Giant: both die; with the next 3 prevented, theirs alone.
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_lands(1)
		var ours := put_battlefield(0, "Hill Giant")
		var theirs := put_battlefield(1, "Hill Giant")
		var card := give_hand(0, "Anoint")
		var lines := _their_attack(ai, [theirs], {ours.id: theirs.id})
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)


func test_anoint_is_kept_where_it_saves_nothing() -> void:
	# Three of a Craw Wurm's six still kill the Bears; a Terror is no
	# damage; a Bolt the Wurm survives needs no answer; an unblocked attack
	# has no creature of ours in it.
	var ai := _ai()
	_lands()
	var bears := put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(1, "Craw Wurm")
	var card := give_hand(0, "Anoint")
	var lines := _their_attack(ai, [wurm], {bears.id: wurm.id})
	assert_eq(card.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(g.players[0].graveyard.size(), 1, "the Bears alone")
	before_each()
	ai = _ai()
	_lands()
	var ours := put_battlefield(0, "Hill Giant")
	card = give_hand(0, "Anoint")
	lines = _their_spell(ai, "Terror", ours)
	assert_eq(card.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(g.players[0].graveyard.size(), 1)
	before_each()
	ai = _ai()
	_lands()
	ours = put_battlefield(0, "Craw Wurm")
	card = give_hand(0, "Anoint")
	lines = _their_spell(ai, "Lightning Bolt", ours)
	assert_eq(card.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(g.players[0].graveyard.size(), 0)
	before_each()
	ai = _ai()
	_lands()
	put_battlefield(0, "Hill Giant")
	wurm = put_battlefield(1, "Craw Wurm")
	card = give_hand(0, "Anoint")
	lines = _their_attack(ai, [wurm], {})
	assert_eq(card.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(g.players[0].graveyard.size(), 0)


func test_temper_is_sized_to_what_it_prevents() -> void:
	# The Bolt's three, with nine Plains open: X is 3, not 7.
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_lands()
		var ours := put_battlefield(0, "Hill Giant")
		var card := give_hand(0, "Temper")
		var lines := _their_spell(ai, "Lightning Bolt", ours)
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(int(ours.counters.get("+1/+1", 0)), 3, "%s: %s" % [profile.profile_name, lines])
		# In the fight: the Wurm's six, and the Giant that grew kills it.
		before_each()
		ai = _ai(profile)
		_lands()
		ours = put_battlefield(0, "Hill Giant")
		var wurm := put_battlefield(1, "Craw Wurm")
		card = give_hand(0, "Temper")
		lines = _their_attack(ai, [wurm], {ours.id: wurm.id})
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(int(ours.counters.get("+1/+1", 0)), 6, "%s: %s" % [profile.profile_name, lines])


func test_temper_with_little_mana() -> void:
	# Three Plains buy X=1, and one point prevented keeps the Giant alive.
	var ai := _ai()
	_lands(3)
	var ours := put_battlefield(0, "Hill Giant")
	var card := give_hand(0, "Temper")
	var lines := _their_spell(ai, "Lightning Bolt", ours)
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(int(ours.counters.get("+1/+1", 0)), 1, str(lines))
	# Two Plains buy nothing: kept.
	before_each()
	ai = _ai()
	_lands(2)
	ours = put_battlefield(0, "Hill Giant")
	card = give_hand(0, "Temper")
	lines = _their_spell(ai, "Lightning Bolt", ours)
	assert_eq(card.zone, Mtg.Zone.HAND, str(lines))


# ------------------------------------------------- 2 the one regeneration --

func test_death_ward_answers_what_regeneration_answers() -> void:
	for profile in _holders():
		for spell_name in ["Lightning Bolt", "Desert Twister"]:
			before_each()
			var ai := _ai(profile)
			_lands()
			var ours := put_battlefield(0, "Hill Giant")
			var card := give_hand(0, "Death Ward")
			var lines := _their_spell(ai, spell_name, ours)
			assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s, %s: %s" % [profile.profile_name, spell_name, lines])
			assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s, %s: %s" % [profile.profile_name, spell_name, lines])


func test_death_ward_is_kept_against_what_it_does_not_answer() -> void:
	# "It can't be regenerated", an exile, a bounce; a Bolt that does not kill.
	for spell_name in ["Terror", "Swords to Plowshares", "Unsummon"]:
		before_each()
		var ai := _ai()
		_lands()
		var ours := put_battlefield(0, "Hill Giant")
		var card := give_hand(0, "Death Ward")
		var lines := _their_spell(ai, spell_name, ours)
		assert_eq(card.zone, Mtg.Zone.HAND, "%s: %s" % [spell_name, lines])
	before_each()
	var pilot := _ai()
	_lands()
	var wurm := put_battlefield(0, "Craw Wurm")
	var ward := give_hand(0, "Death Ward")
	var passes := _their_spell(pilot, "Lightning Bolt", wurm)
	assert_eq(ward.zone, Mtg.Zone.HAND, str(passes))


func test_death_ward_saves_the_blocker_that_dies() -> void:
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_lands()
		var ours := put_battlefield(0, "Hill Giant")
		var wurm := put_battlefield(1, "Craw Wurm")
		var card := give_hand(0, "Death Ward")
		var lines := _their_attack(ai, [wurm], {ours.id: wurm.id})
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
	# Nothing of ours dies: kept.
	before_each()
	var pilot := _ai()
	_lands()
	var giant := put_battlefield(0, "Hill Giant")
	var bears := put_battlefield(1, "Grizzly Bears")
	var ward := give_hand(0, "Death Ward")
	var passes := _their_attack(pilot, [bears], {giant.id: bears.id})
	assert_eq(ward.zone, Mtg.Zone.HAND, str(passes))


func test_null_arm_has_no_answer() -> void:
	for card_name in ["Anoint", "Death Ward", "Debt of Loyalty"]:
		before_each()
		var ai := _ai(_null())
		_lands()
		var ours := put_battlefield(0, "Hill Giant")
		var card := give_hand(0, card_name)
		_their_spell(ai, "Lightning Bolt", ours)
		assert_eq(card.zone, Mtg.Zone.HAND, card_name)
		assert_eq(ours.zone, Mtg.Zone.GRAVEYARD, card_name)


func test_debt_of_loyalty_saves_ours_like_a_death_ward() -> void:
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_lands()
		var ours := put_battlefield(0, "Hill Giant")
		var card := give_hand(0, "Debt of Loyalty")
		var lines := _their_spell(ai, "Desert Twister", ours)
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(ours.controller_id, 0)


func test_debt_of_loyalty_takes_their_creature_that_dies_in_the_fight() -> void:
	# Their Hill Giant runs into our Craw Wurm and dies: it regenerates this
	# way, and is ours.
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_lands()
		var wurm := put_battlefield(0, "Craw Wurm")
		var theirs := put_battlefield(1, "Hill Giant")
		var card := give_hand(0, "Debt of Loyalty")
		var lines := _their_attack(ai, [theirs], {wurm.id: theirs.id})
		assert_eq(card.zone, Mtg.Zone.GRAVEYARD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(theirs.zone, Mtg.Zone.BATTLEFIELD, "%s: %s" % [profile.profile_name, lines])
		assert_eq(theirs.controller_id, 0, "%s: %s" % [profile.profile_name, lines])


func test_debt_of_loyalty_is_kept_for_a_creature_that_lives() -> void:
	# Their Craw Wurm kills our blocking Bears and lives: nothing regenerates
	# across the table (the Bears are not worth three mana and the card —
	# the forecast says; whichever, the Wurm is never named).
	var ai := _ai()
	_lands()
	var bears := put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(1, "Craw Wurm")
	give_hand(0, "Debt of Loyalty")
	var lines := _their_attack(ai, [wurm], {bears.id: wurm.id})
	assert_eq(wurm.controller_id, 1, str(lines))
	assert_eq(wurm.regeneration_shields, 0, str(lines))


func test_debt_of_loyalty_takes_the_creature_our_own_bolt_kills() -> void:
	# Our Lightning Bolt at their Hill Giant, and the Debt in answer to it.
	var ai := _ai()
	_lands()
	var theirs := put_battlefield(1, "Hill Giant")
	var bolt := give_hand(0, "Lightning Bolt")
	var card := give_hand(0, "Debt of Loyalty")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.cast_spell(0, bolt, [TargetRef.card(theirs)]))
	var lines: Array = []
	var guard := 0
	while not g.stack.is_empty() and not g.game_over and guard < 30:
		guard += 1
		if g.priority_player == 0:
			lines.append(ai.act(g))
		else:
			g.pass_priority(1)
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(theirs.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(theirs.controller_id, 0, str(lines))
