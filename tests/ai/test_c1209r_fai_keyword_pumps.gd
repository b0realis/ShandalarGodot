extends GameTest
## JUMP AND THE KEYWORD PUMPS; THE UNTAP TRICKS (campaign 1209r, fai A3,
## duel-042; [member AiProfile.casts_keyword_tricks],
## engine/ai/keyword_pumps.gd).
##
## Jump (target creature gains flying until end of turn) was held as a
## combat trick no responder ever fired: four dead cards in Sea Drake's
## hand. An evasion grant is worth casting BEFORE blocks (CR 509.1h — a
## body that gains flying after it is blocked stays blocked): on our
## attacker when it makes the swing lethal or frees a body a block would
## kill, on our blocker when it lets it meet a flier it kills and outlives.
## An untap stands a tapped body up to block; on our own Sol Ring it is a
## ritual when it pays for a spell in hand. Every behaviour is pinned with
## the knob ON and OFF; OFF is the pilot as it shipped. The base-set cards
## are here; the pack cards' first strike and trample are in
## test_c1209r_fai_keyword_pumps_packs.gd.


func _ai(on: bool, seat := 0) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.casts_keyword_tricks = on
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


## Seat 0 (the pilot) attacks with [param bodies]; the pilot has priority
## in its declare-attackers step, before blocks.
func _we_attack(bodies: Array) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var ids: Array = []
	for body in bodies:
		ids.append(body.id)
	assert_ok(g.declare_attackers(0, ids))


## Seat 0 attacks seat 1 (the pilot) with [param bodies] and passes: the
## pilot has priority in their declare-attackers step, before blocks.
func _they_attack(bodies: Array) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var ids: Array = []
	for body in bodies:
		ids.append(body.id)
	assert_ok(g.declare_attackers(0, ids))
	assert_ok(g.pass_priority(0))


# ------------------------------------------------------------- the attack --

func test_jump_makes_the_swing_lethal() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		var giant := put_battlefield(0, "Hill Giant")
		put_battlefield(0, "Island")
		var jump := give_hand(0, "Jump")
		put_battlefield(1, "Grizzly Bears")
		g.players[1].life = 3
		_we_attack([giant])
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Jump gives Hill Giant evasion")
			resolve_stack()
			assert_true(giant.has_keyword(Mtg.Keyword.FLYING))
		else:
			assert_eq(jump.zone, Mtg.Zone.HAND, "the null: Jump is a dead card")


func test_jump_frees_the_body_a_block_would_kill() -> void:
	# A Grizzly Bears into an untapped Hill Giant dies; flying, it connects.
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Island")
	give_hand(0, "Jump")
	put_battlefield(1, "Hill Giant")
	_we_attack([bears])
	assert_string_contains(ai.act(g), "Jump gives Grizzly Bears evasion")


func test_jump_is_kept_when_nothing_can_block() -> void:
	var ai := _ai(true)
	var giant := put_battlefield(0, "Hill Giant")
	put_battlefield(0, "Island")
	var jump := give_hand(0, "Jump")
	_we_attack([giant])
	ai.act(g)
	assert_eq(jump.zone, Mtg.Zone.HAND, "no blocker to evade")


func test_jump_is_kept_when_their_flier_blocks_anyway() -> void:
	# Their only blocker flies: a jumped bear meets it all the same.
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Island")
	var jump := give_hand(0, "Jump")
	put_battlefield(1, "Serra Angel")
	_we_attack([bears])
	ai.act(g)
	assert_eq(jump.zone, Mtg.Zone.HAND)


# -------------------------------------------------------------- the block --

func test_jump_lets_our_blocker_meet_their_flier() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on, 1)
		var wurm := put_battlefield(1, "Craw Wurm")       # 6/4
		put_battlefield(1, "Island")
		var jump := give_hand(1, "Jump")
		var monster := put_battlefield(0, "Phantom Monster")   # 3/3 flier
		_they_attack([monster])
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Jump readies Craw Wurm to block")
		else:
			assert_eq(jump.zone, Mtg.Zone.HAND)


func test_jump_is_kept_when_the_block_would_lose() -> void:
	# A jumped Grizzly Bears into a Serra Angel dies and kills nothing.
	var ai := _ai(true, 1)
	put_battlefield(1, "Grizzly Bears")
	put_battlefield(1, "Island")
	var jump := give_hand(1, "Jump")
	var angel := put_battlefield(0, "Serra Angel")
	_they_attack([angel])
	ai.act(g)
	assert_eq(jump.zone, Mtg.Zone.HAND)


func test_an_untap_stands_up_a_blocker() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on, 1)
		var wurm := put_battlefield(1, "Craw Wurm")
		g.tap_permanent(wurm)
		put_battlefield(1, "Island")
		var twiddle := give_hand(1, "Twiddle")
		var bears := put_battlefield(0, "Grizzly Bears")
		_they_attack([bears])
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Twiddle readies Craw Wurm to block")
			resolve_stack()
			assert_false(wurm.tapped, "the caster's own choice: untap")
		else:
			assert_eq(twiddle.zone, Mtg.Zone.HAND)


# ---------------------------------------------------------- the mana burst --

func test_twiddle_on_our_sol_ring_pays_for_the_spell() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		put_battlefield(0, "Island")
		put_battlefield(0, "Mountain")
		put_battlefield(0, "Mountain")
		var ring := put_battlefield(0, "Sol Ring")
		g.tap_permanent(ring)
		var twiddle := give_hand(0, "Twiddle")
		var juggernaut := give_hand(0, "Juggernaut")
		advance_to_step(Mtg.Step.MAIN1)
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Twiddle")
			resolve_stack()
			assert_false(ring.tapped, "the Sol Ring stands back up")
			assert_string_contains(ai.act(g), "Juggernaut", "and pays for the Juggernaut")
		else:
			assert_eq(twiddle.zone, Mtg.Zone.HAND)
			assert_eq(juggernaut.zone, Mtg.Zone.HAND)


func test_no_burst_for_a_land() -> void:
	# Untapping a Mountain for {U} is net nothing.
	var ai := _ai(true)
	put_battlefield(0, "Island")
	put_battlefield(0, "Mountain")
	var mountain := put_battlefield(0, "Mountain")
	g.tap_permanent(mountain)
	var twiddle := give_hand(0, "Twiddle")
	give_hand(0, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	ai.act(g)
	assert_eq(twiddle.zone, Mtg.Zone.HAND)


# ------------------------------------------- tapping an attacker (as built) --

func test_twiddle_still_taps_their_attacker_at_their_upkeep() -> void:
	# The tap policy's strongest reading, built before this campaign and on
	# either arm: their best untapped creature cannot attack this turn.
	for on in [false, true]:
		before_each()
		var ai := _ai(on, 1)
		put_battlefield(1, "Island")
		give_hand(1, "Twiddle")
		var giant := put_battlefield(0, "Hill Giant")
		advance_to_step(Mtg.Step.UPKEEP)
		assert_eq(g.active_player, 0)
		assert_ok(g.pass_priority(0))   # their upkeep, our priority
		assert_string_contains(ai.act(g), "taps Hill Giant with Twiddle")
