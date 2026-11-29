extends GameTest
## ROUND 5, 2026-11-27 — the computer and the taxes a table takes for
## every cast "in other currencies" (own_goal.gd, "the cast taxes"):
##  1. two life a cast (Spellshock): its own is cast by the spells each
##     side still has to cast and the life they are paid from;
##  2. a card a cast (Oppression): its own is cast by the hands; under it
##     the worst card in hand is the discard, not the cast;
##  3. {3} a cast, or the spell is countered (Nether Void; In the Eye of
##     Chaos by the mana value): its own is cast when it stops more of
##     their casts than of ours; under it nothing is cast that the toll
##     could not be paid for, an X is sized to leave the toll, and the
##     toll is paid;
##  4. the counter by name (Bazaar of Wonders) and by kind (Presence of
##     the Master): nothing is cast that the table counters; its own is
##     cast when it shuts off more of theirs than of ours.

const OWN_GOAL := preload("res://engine/ai/own_goal.gd")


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
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	return ai


func _null(base: AiProfile = null) -> AiProfile:
	var p := base if base != null else AiProfile.wizard()
	p.forecasts_tactics = false
	return p


func _steady(p: AiProfile) -> AiProfile:
	p.mistake_chance = 0.0
	return p


func _rungs() -> Array:
	return [_steady(AiProfile.apprentice()), _steady(AiProfile.magician()),
		AiProfile.sorcerer(), AiProfile.wizard()]


func _drive(ai: AiPlayer, n := 8) -> void:
	for _i in n:
		var line := ai.act(g)
		if not g.stack.is_empty(): resolve_stack()
		if line == "" or line == "pass" or g.game_over: break


func _many(pid: int, card_name: String, n: int) -> void:
	for _i in n: put_battlefield(pid, card_name)


func _hand(pid: int, card_name: String, n: int) -> void:
	for _i in n: give_hand(pid, card_name)


func _board(lands: String, n: int, profile: AiProfile = null) -> AiPlayer:
	var ai := _ai(profile)
	advance_to_step(Mtg.Step.MAIN1)
	_many(0, lands, n)
	return ai


# ------------------------------------------------------------ the readers --

func test_the_cast_tax_reader() -> void:
	var lines := {"Spellshock": ["cast", 2, "life", 0], "Oppression": ["cast", 1, "card", 0],
		"Nether Void": ["cast", 3, "mana", 0], "In the Eye of Chaos": ["cast", -1, "mana", 0],
		"Bazaar of Wonders": ["cast", 0, "name", 1],
		"Presence of the Master": ["cast", 0, "all", 0]}
	for card_name in lines:
		assert_eq(OWN_GOAL.punisher_lines(CardRegistry.get_card(card_name)),
			[lines[card_name]], card_name)
	for card_name in ["Mana Breach", "Verduran Enchantress", "Throne of Bone",
			"Grizzly Bears", "Counterspell"]:
		assert_eq(OWN_GOAL.punisher_lines(CardRegistry.get_card(card_name)), [], card_name)
	assert_eq(OWN_GOAL.cast_toll_shape("Whenever a player casts a spell, that player discards a card."),
		{"land": 0, "life": 0, "card": 1, "mana": 0, "counter": ""})
	assert_eq(OWN_GOAL.cast_toll_shape("Whenever a player casts a black spell, you gain 1 life."), {})
	assert_eq(OWN_GOAL.cast_toll_shape("Whenever you cast a spell, counter it."), {})


func test_no_tax_no_reading() -> void:
	var ai := _board("Forest", 3)
	put_battlefield(1, "Verduran Enchantress")
	put_battlefield(1, "Throne of Bone")
	var bears := give_hand(0, "Grizzly Bears")
	assert_eq(OWN_GOAL.cast_toll_on(g, 0, bears), {})
	assert_eq(OWN_GOAL.cast_mana_toll(g, ai, bears), 0)
	assert_eq(ai._cast_gate(g, bears), "")


# --------------------------------------------------- 1 two life a cast --

func test_no_spellshock_over_our_own_full_hand() -> void:
	for profile in _rungs():
		before_each()
		var ai := _board("Mountain", 3, profile)
		g.players[0].life = 8
		var shock := give_hand(0, "Spellshock")
		_hand(0, "Grizzly Bears", 5)
		give_hand(1, "Forest")
		assert_ne(ai._cast_gate(g, shock), "", profile.profile_name)
		assert_eq(_ai(_null())._cast_gate(g, shock), "", "the gate off is the pilot as it was")


func test_spellshock_is_for_their_full_hand() -> void:
	var ai := _board("Mountain", 3)
	g.players[1].life = 10
	var shock := give_hand(0, "Spellshock")
	_hand(1, "Forest", 7)
	assert_eq(ai._cast_gate(g, shock), "")
	_drive(ai)
	assert_eq(shock.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------------ 2 a card a cast --

func test_no_oppression_at_a_topdecking_opponent() -> void:
	for profile in _rungs():
		before_each()
		var ai := _board("Swamp", 3, profile)
		var oppression := give_hand(0, "Oppression")
		_hand(0, "Grizzly Bears", 4)
		assert_ne(ai._cast_gate(g, oppression), "", profile.profile_name)
		assert_eq(_ai(_null())._cast_gate(g, oppression), "")


func test_oppression_is_for_the_emptier_hand() -> void:
	var ai := _board("Swamp", 3)
	var oppression := give_hand(0, "Oppression")
	_hand(1, "Forest", 6)
	assert_eq(ai._cast_gate(g, oppression), "")
	_drive(ai)
	assert_eq(oppression.zone, Mtg.Zone.BATTLEFIELD)


func test_oppression_with_the_fuller_hand_wants_the_table() -> void:
	# Three cards of ours to their two: a card more of ours, which the
	# side ahead on the table pays and the side level on it does not.
	var ai := _board("Swamp", 3)
	var oppression := give_hand(0, "Oppression")
	_hand(0, "Grizzly Bears", 4)
	_hand(1, "Forest", 2)
	assert_ne(ai._cast_gate(g, oppression), "")
	_many(0, "Craw Wurm", 2)
	assert_eq(ai._cast_gate(g, oppression), "")


func test_the_worst_card_is_the_discard_not_the_cast() -> void:
	for owner in 2:
		for profile in _rungs():
			before_each()
			var ai := _board("Plains", 3, profile)
			put_battlefield(owner, "Oppression")
			var salve := give_hand(0, "Healing Salve")
			var angel := give_hand(0, "Serra Angel")
			assert_ne(ai._cast_gate(g, salve), "", profile.profile_name)
			assert_eq(ai._cast_gate(g, angel), "", "the Angel is worth the Salve")
			_drive(ai)
			assert_eq(salve.zone, Mtg.Zone.HAND, profile.profile_name)
			assert_eq(angel.zone, Mtg.Zone.HAND)


func test_null_arm_throws_the_angel_away() -> void:
	var ai := _board("Plains", 3, _null())
	put_battlefield(1, "Oppression")
	give_hand(0, "Healing Salve")
	var angel := give_hand(0, "Serra Angel")
	_drive(ai)
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD)


func test_the_last_card_and_the_spare_land_cost_nothing() -> void:
	var ai := _board("Plains", 3)
	put_battlefield(1, "Oppression")
	var salve := give_hand(0, "Healing Salve")
	assert_eq(ai._cast_gate(g, salve), "", "the last card discards nothing")
	var bears := give_hand(0, "Grizzly Bears")
	assert_ne(ai._cast_gate(g, salve), "")
	assert_eq(ai._cast_gate(g, bears), "")
	_hand(0, "Plains", 2)
	assert_eq(ai._cast_gate(g, salve), "", "a second land in hand is the discard")


func test_two_of_a_kind_are_one_spell() -> void:
	var ai := _board("Forest", 3)
	put_battlefield(1, "Oppression")
	var bears := give_hand(0, "Grizzly Bears")
	give_hand(0, "Grizzly Bears")
	assert_eq(ai._cast_gate(g, bears), "")
	_drive(ai)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------- 3 three mana a cast --

func test_no_nether_void_over_our_own_dear_hand() -> void:
	for profile in _rungs():
		before_each()
		var ai := _board("Swamp", 4, profile)
		_many(1, "Forest", 8)
		give_hand(1, "Forest")
		var nether := give_hand(0, "Nether Void")
		_hand(0, "Craw Wurm", 3)
		assert_ne(ai._cast_gate(g, nether), "", profile.profile_name)
		assert_eq(_ai(_null())._cast_gate(g, nether), "")


func test_the_void_is_for_the_side_that_is_done_casting() -> void:
	var ai := _board("Swamp", 6)
	_many(0, "Grizzly Bears", 2)
	_many(1, "Forest", 3)
	_hand(1, "Forest", 5)
	var nether := give_hand(0, "Nether Void")
	assert_eq(ai._cast_gate(g, nether), "")
	_drive(ai)
	# Cast, and not taxed by itself from the stack (the engine's fix of
	# 2026-11-27, [member TriggeredAbility.hears_own_cast]).
	assert_true(nether.zone == Mtg.Zone.STACK or nether.zone == Mtg.Zone.BATTLEFIELD,
		"cast and not countered by its own toll (zone %d)" % nether.zone)


func test_nothing_is_thrown_into_the_void_unpaid() -> void:
	for owner in 2:
		for profile in _rungs():
			before_each()
			var ai := _board("Forest", 4, profile)
			put_battlefield(owner, "Nether Void")
			var bears := give_hand(0, "Grizzly Bears")
			assert_ne(ai._cast_gate(g, bears), "", profile.profile_name)
			_drive(ai)
			assert_eq(bears.zone, Mtg.Zone.HAND, profile.profile_name)


func test_null_arm_throws_the_bears_into_the_void() -> void:
	var ai := _board("Forest", 4, _null())
	put_battlefield(1, "Nether Void")
	var bears := give_hand(0, "Grizzly Bears")
	_drive(ai)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_the_toll_is_planned_and_paid() -> void:
	for profile in _rungs():
		before_each()
		var ai := _board("Forest", 5, profile)
		put_battlefield(1, "Nether Void")
		var bears := give_hand(0, "Grizzly Bears")
		assert_eq(ai._cast_gate(g, bears), "", profile.profile_name)
		_drive(ai)
		assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, profile.profile_name)


func test_an_x_leaves_the_toll() -> void:
	var ai := _board("Mountain", 6)
	put_battlefield(1, "Nether Void")
	g.players[1].life = 2
	var fireball := give_hand(0, "Fireball")
	assert_eq(OWN_GOAL.cast_mana_toll(g, ai, fireball), 3)
	assert_eq(OWN_GOAL.x_under_toll(g, ai, fireball, 5), 2)
	assert_eq(OWN_GOAL.x_under_toll(g, ai, fireball, 1), 1)
	_drive(ai)
	assert_eq(fireball.zone, Mtg.Zone.GRAVEYARD)
	assert_true(g.game_over or g.players[1].life <= 0, "the Fireball resolved for two")


func test_the_toll_by_mana_value() -> void:
	var ai := _board("Mountain", 1)
	put_battlefield(1, "In the Eye of Chaos")
	var bolt := give_hand(0, "Lightning Bolt")
	var goblin := give_hand(0, "Mons's Goblin Raiders")
	assert_ne(ai._cast_gate(g, bolt), "")
	assert_eq(ai._cast_gate(g, goblin), "", "a creature is no instant")
	put_battlefield(0, "Mountain")
	assert_eq(ai._cast_gate(g, bolt), "")


# ------------------------------------------ 4 the counter by name, by kind --

func test_no_cast_the_bazaar_counters() -> void:
	for owner in 2:
		for profile in _rungs():
			before_each()
			var ai := _board("Forest", 4, profile)
			put_battlefield(owner, "Bazaar of Wonders")
			resolve_stack()
			put_battlefield(1, "Grizzly Bears")
			var bears := give_hand(0, "Grizzly Bears")
			var elves := give_hand(0, "Llanowar Elves")
			assert_ne(ai._cast_gate(g, bears), "", profile.profile_name)
			assert_eq(ai._cast_gate(g, elves), "")
			_drive(ai)
			assert_eq(bears.zone, Mtg.Zone.HAND, profile.profile_name)
			assert_eq(elves.zone, Mtg.Zone.BATTLEFIELD, profile.profile_name)


func test_a_name_in_a_graveyard_counts() -> void:
	var ai := _board("Mountain", 2)
	put_battlefield(1, "Bazaar of Wonders")
	var bolt := give_hand(0, "Lightning Bolt")
	assert_eq(ai._cast_gate(g, bolt), "")
	var spent := give_hand(1, "Lightning Bolt")
	g.players[1].hand.erase(spent)
	spent.zone = Mtg.Zone.GRAVEYARD
	g.players[1].graveyard.append(spent)
	assert_ne(ai._cast_gate(g, bolt), "")
	assert_eq(_ai(_null())._cast_gate(g, bolt), "")


func test_no_bazaar_over_our_own_duplicates() -> void:
	for profile in _rungs():
		before_each()
		var ai := _board("Island", 5, profile)
		put_battlefield(0, "Grizzly Bears")
		put_battlefield(1, "Craw Wurm")
		var bazaar := give_hand(0, "Bazaar of Wonders")
		_hand(0, "Grizzly Bears", 2)
		_hand(1, "Forest", 3)
		assert_ne(ai._cast_gate(g, bazaar), "", profile.profile_name)
		assert_eq(_ai(_null())._cast_gate(g, bazaar), "")


func test_the_bazaar_is_for_their_names_on_the_table() -> void:
	var ai := _board("Island", 5)
	for card_name in ["Grizzly Bears", "Craw Wurm", "Llanowar Elves"]:
		put_battlefield(1, card_name)
	_hand(1, "Forest", 5)
	var bazaar := give_hand(0, "Bazaar of Wonders")
	assert_eq(ai._cast_gate(g, bazaar), "")
	_drive(ai)
	assert_eq(bazaar.zone, Mtg.Zone.BATTLEFIELD)


func test_the_counter_by_kind() -> void:
	var ai := _board("Plains", 4)
	put_battlefield(0, "Grizzly Bears")
	var presence := give_hand(0, "Presence of the Master")
	var strength := give_hand(0, "Holy Strength")
	assert_ne(ai._cast_gate(g, presence), "", "our enchantment in hand, none of theirs shown")
	g.players[0].hand.erase(strength)
	put_battlefield(1, "Castle")
	_hand(1, "Forest", 4)
	assert_eq(ai._cast_gate(g, presence), "")
	before_each()
	ai = _board("Plains", 4)
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Presence of the Master")
	strength = give_hand(0, "Holy Strength")
	assert_ne(ai._cast_gate(g, strength), "")
	assert_eq(ai._cast_gate(g, give_hand(0, "Savannah Lions")), "")
