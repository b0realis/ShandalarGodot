extends GameTest
## THE IDLE CARDS (rules-and-AI campaign 2026-12-09, A6; [member
## AiProfile.wakes_idle_cards], engine/ai/idle_cards.gd). Pack 8–10 cards
## the fair AI held, cast for nothing or never used:
##  * a discard cost outside Fallen Empires and Ice Age — Thalakos Scout's
##    escape, Seismic Assault (a land kept for the land drop), Survival of
##    the Fittest (our own list, never the library), Tortured Existence;
##  * Energy Vortex's {X} at our upkeep (the opponent cannot pay the bill);
##  * Ventifact Bottle's {X} with spare mana, for a card it then casts;
##  * a Sliver lord weighed against the opponent's Slivers it arms;
##  * Temporal Adept's return at their end step, never of ours;
##  * Outmaneuver for a lethal attack, not for less.
## Each has its null arm (knob off: the pilot as before), and the decision a
## hidden zone could sway (Survival's search) replays with the opponent's
## hand and our library changed (docs/fair-play.md).

const IDLE := preload("res://engine/ai/idle_cards.gd")


func before_each() -> void:
	for id in ["pack-8", "pack-9", "pack-10"]: CardPacks.set_enabled(id, true)
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _ai(on := true, seat := 0) -> AiPlayer:
	var p := AiProfile.wizard()
	p.develops_late = false
	p.mistake_chance = 0.0
	p.wakes_idle_cards = on
	p.weighs_sliver_lords = on
	var ai := AiPlayer.new(seat, p)
	g.set_agent(seat, ai)
	return ai


func _lands(pid: int, card_name: String, n: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for _i in n: out.append(put_battlefield(pid, card_name))
	return out


func _to_zone(pid: int, card_name: String, zone: int) -> CardInstance:
	var inst := _make_instance(pid, card_name)
	inst.zone = zone
	match zone:
		Mtg.Zone.GRAVEYARD: g.players[pid].graveyard.append(inst)
		Mtg.Zone.LIBRARY: g.players[pid].library.push_front(inst)
	return inst


## Act for seat 0 until [param needle] appears in a line or it passes.
func _act_until(ai: AiPlayer, needle: String) -> String:
	for _i in 8:
		var line := ai.act(g)
		if line.contains(needle) or line == "pass" or line == "":
			return line
		resolve_stack()
	return ""


## P1 casts [param spell] at [param target] and passes: P0 holds priority.
func _aimed_at(target: CardInstance, spell: String, color: int) -> CardInstance:
	if g.priority_player != 1:
		assert_ok(g.pass_priority(g.priority_player))
	var card := give_hand(1, spell)
	add_mana(1, color)
	assert_ok(g.cast_spell(1, card, [TargetRef.card(target)]))
	assert_ok(g.pass_priority(1))
	assert_eq(g.priority_player, 0)
	return card


## Their end step, seat 0 holding priority, the stack empty.
func _their_end_step() -> void:
	var guard := 0
	while not (g.active_player == 1 and g.current_step() == Mtg.Step.END \
			and g.priority_player == 0 and g.stack.is_empty()) and guard < 400:
		_advance_once()
		guard += 1
	assert_eq(g.current_step(), Mtg.Step.END)


## Our next upkeep, its triggers resolved: seat 0 holds priority.
func _our_upkeep() -> void:
	var guard := 0
	while not (g.active_player == 0 and g.current_step() == Mtg.Step.UPKEEP \
			and g.turn_number > 1) and guard < 400:
		_advance_once()
		guard += 1
	resolve_stack()
	assert_eq(g.current_step(), Mtg.Step.UPKEEP)
	assert_eq(g.priority_player, 0)


# ------------------------------------------------------------- the presets --

func test_every_preset_wakes_the_idle_cards() -> void:
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(p.wakes_idle_cards, p.profile_name)
		# The Sliver lord's weighing measured a wash both ways (Slivers A v B
		# -1.1 +- 4.9, B v A +0.5 +- 4.9, 800 games an arm): it waits behind
		# its switch, off.
		assert_false(p.weighs_sliver_lords, p.profile_name)
	assert_false(AiProfile.new().wakes_idle_cards, "a bare profile keeps it off")
	assert_false(AiProfile.new().weighs_sliver_lords, "a bare profile keeps it off")


# ------------------------------------------------------------ discard costs --

func test_thalakos_scout_discards_to_escape_a_bolt() -> void:
	var ai := _ai()
	_lands(0, "Island", 4)
	var scout := put_battlefield(0, "Thalakos Scout")
	var fodder := give_hand(0, "Forest")
	_aimed_at(scout, "Lightning Bolt", Mtg.ManaColor.R)
	assert_eq(ai.act(g), "activated Thalakos Scout")
	resolve_stack()
	assert_eq(scout.zone, Mtg.Zone.HAND, "it went home, not to the graveyard")
	assert_eq(fodder.zone, Mtg.Zone.GRAVEYARD, "the discard paid for it")


func test_null_arm_scout_dies_to_the_bolt() -> void:
	var ai := _ai(false)
	_lands(0, "Island", 4)
	var scout := put_battlefield(0, "Thalakos Scout")
	give_hand(0, "Forest")
	_aimed_at(scout, "Lightning Bolt", Mtg.ManaColor.R)
	assert_ne(ai.act(g), "activated Thalakos Scout")
	resolve_stack()
	assert_eq(scout.zone, Mtg.Zone.GRAVEYARD)


func test_seismic_assault_throws_a_spare_land_at_a_creature() -> void:
	var ai := _ai()
	put_battlefield(0, "Seismic Assault")
	_lands(0, "Mountain", 3)
	for _i in 3: give_hand(0, "Mountain")
	var bears := put_battlefield(1, "Grizzly Bears")
	assert_eq(_act_until(ai, "Seismic Assault"), "activated Seismic Assault")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	var lands_in_hand := g.players[0].hand.filter(func(c: CardInstance) -> bool: return c.is_land()).size()
	assert_eq(lands_in_hand, 1, "one land played, one thrown, one kept for the next drop")


func test_seismic_assault_keeps_the_last_land_for_the_drop() -> void:
	var ai := _ai()
	put_battlefield(0, "Seismic Assault")
	_lands(0, "Mountain", 3)
	give_hand(0, "Mountain")
	give_hand(0, "Mountain")
	put_battlefield(1, "Grizzly Bears")
	assert_ne(_act_until(ai, "Seismic Assault"), "activated Seismic Assault")
	assert_eq(g.players[0].hand.size(), 1, "the land drop's land, and the next one's")


func test_survival_trades_a_small_creature_for_the_best_of_our_list() -> void:
	var ai := _ai()
	put_battlefield(0, "Survival of the Fittest")
	_lands(0, "Forest", 1)
	var bears := give_hand(0, "Grizzly Bears")   # {1}{G}: one Forest will not cast it
	var wurm := _to_zone(0, "Craw Wurm", Mtg.Zone.LIBRARY)
	g.players[0].deck_names.append("Craw Wurm")
	assert_eq(_act_until(ai, "Survival of the Fittest"), "activated Survival of the Fittest")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(wurm.zone, Mtg.Zone.HAND)


func test_survival_reads_our_list_not_the_library() -> void:
	# The same public position, the library's order and contents changed and
	# the opponent's hand changed: the same answer. A list holding nothing
	# better than the Bears: no search, whatever the library hides.
	for variant in 3:
		before_each()
		var ai := _ai()
		var survival := put_battlefield(0, "Survival of the Fittest")
		_lands(0, "Forest", 1)
		give_hand(0, "Grizzly Bears")
		if variant >= 1:
			_to_zone(0, "Craw Wurm", Mtg.Zone.LIBRARY)   # hidden: not on the list
			give_hand(1, "Lightning Bolt")
		if variant == 2:
			g.players[0].library.reverse()
		var opt: Variant = IDLE.option(g, ai, survival, 0, "MAIN")
		assert_eq(opt, {}, "variant %d: nothing better on our list" % variant)
		after_each()


func test_null_arm_survival_stays_idle() -> void:
	var ai := _ai(false)
	var survival := put_battlefield(0, "Survival of the Fittest")
	_lands(0, "Forest", 1)
	give_hand(0, "Grizzly Bears")
	_to_zone(0, "Craw Wurm", Mtg.Zone.LIBRARY)
	g.players[0].deck_names.append("Craw Wurm")
	assert_null(IDLE.option(g, ai, survival, 0, "MAIN"))
	assert_ne(_act_until(ai, "Survival of the Fittest"), "activated Survival of the Fittest")


func test_tortured_existence_swaps_up_from_the_graveyard() -> void:
	var ai := _ai()
	put_battlefield(0, "Tortured Existence")
	_lands(0, "Swamp", 1)
	var bears := give_hand(0, "Grizzly Bears")
	var wurm := _to_zone(0, "Craw Wurm", Mtg.Zone.GRAVEYARD)
	assert_eq(_act_until(ai, "Tortured Existence"), "activated Tortured Existence")
	resolve_stack()
	assert_eq(wurm.zone, Mtg.Zone.HAND)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_tortured_existence_never_swaps_down() -> void:
	var ai := _ai()
	var te := put_battlefield(0, "Tortured Existence")
	_lands(0, "Swamp", 1)
	give_hand(0, "Grizzly Bears")
	_to_zone(0, "Llanowar Elves", Mtg.Zone.GRAVEYARD)
	assert_eq(IDLE.option(g, ai, te, 0, "MAIN"), {})
	assert_ne(_act_until(ai, "Tortured Existence"), "activated Tortured Existence")


# ------------------------------------------------------------ Energy Vortex --

func _vortex_table(on: bool) -> CardInstance:
	_ai(on)
	var vortex := put_battlefield(0, "Energy Vortex")
	vortex.memory["chosen_player"] = 1
	_lands(0, "Island", 6)
	_lands(1, "Mountain", 3)
	return vortex


func test_energy_vortex_is_fed_past_what_they_can_pay() -> void:
	var vortex := _vortex_table(true)
	var ai: AiPlayer = g.agents[0]
	_our_upkeep()
	assert_eq(ai.act(g), "activated Energy Vortex")
	resolve_stack()
	assert_eq(int(vortex.counters.get("vortex", 0)), 4, "three Mountains + 1")
	# Their upkeep: {4} with three lands is not paid — 3 damage.
	var life := g.players[1].life
	var guard := 0
	while not (g.active_player == 1 and g.current_step() == Mtg.Step.DRAW) and guard < 200:
		_advance_once()
		guard += 1
	assert_eq(g.players[1].life, life - 3)


func test_energy_vortex_keeps_the_mana_the_hand_needs() -> void:
	var vortex := _vortex_table(true)
	var ai: AiPlayer = g.agents[0]
	give_hand(0, "Air Elemental")   # {3}{U}{U}: five of our six
	_our_upkeep()
	ai.act(g)
	resolve_stack()
	assert_lte(int(vortex.counters.get("vortex", 0)), 1, "at most the one spare land")


func test_null_arm_vortex_is_never_fed() -> void:
	var vortex := _vortex_table(false)
	var ai: AiPlayer = g.agents[0]
	_our_upkeep()
	assert_ne(ai.act(g), "activated Energy Vortex")
	assert_eq(int(vortex.counters.get("vortex", 0)), 0)


# ---------------------------------------------------------- Ventifact Bottle --

func test_ventifact_bottle_banks_spare_mana_for_a_bigger_card() -> void:
	var ai := _ai()
	var bottle := put_battlefield(0, "Ventifact Bottle")
	_lands(0, "Forest", 4)
	give_hand(0, "Craw Wurm")   # six: next turn's four lands and the Bottle's three
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(_act_until(ai, "Ventifact Bottle"), "activated Ventifact Bottle")
	resolve_stack()
	assert_eq(int(bottle.counters.get("charge", 0)), 3)


func test_ventifact_bottle_stays_empty_with_nothing_to_cast() -> void:
	var ai := _ai()
	var bottle := put_battlefield(0, "Ventifact Bottle")
	_lands(0, "Forest", 4)
	advance_to_step(Mtg.Step.MAIN2)
	assert_ne(_act_until(ai, "Ventifact Bottle"), "activated Ventifact Bottle")
	assert_eq(int(bottle.counters.get("charge", 0)), 0)


func test_null_arm_bottle_is_never_charged() -> void:
	var ai := _ai(false)
	var bottle := put_battlefield(0, "Ventifact Bottle")
	_lands(0, "Forest", 4)
	give_hand(0, "Craw Wurm")
	advance_to_step(Mtg.Step.MAIN2)
	assert_ne(_act_until(ai, "Ventifact Bottle"), "activated Ventifact Bottle")
	assert_eq(int(bottle.counters.get("charge", 0)), 0)


# --------------------------------------------------------------- the Slivers --

func test_a_sliver_lord_is_not_cast_to_arm_their_slivers() -> void:
	var ai := _ai()
	_lands(0, "Forest", 2)
	var muscle := give_hand(0, "Muscle Sliver")
	for _i in 3: put_battlefield(1, "Metallic Sliver")
	assert_lt(IDLE.cast_adjustment(g, ai, muscle), -2.0)
	assert_ne(_act_until(ai, "Muscle Sliver"), "cast Muscle Sliver")
	assert_eq(muscle.zone, Mtg.Zone.HAND)


func test_a_sliver_lord_is_cast_when_ours_outnumber_theirs() -> void:
	var ai := _ai()
	_lands(0, "Forest", 2)
	var muscle := give_hand(0, "Muscle Sliver")
	for _i in 3: put_battlefield(0, "Metallic Sliver")
	put_battlefield(1, "Metallic Sliver")
	assert_gt(IDLE.cast_adjustment(g, ai, muscle), 0.0)
	assert_eq(_act_until(ai, "Muscle Sliver"), "cast Muscle Sliver")
	resolve_stack()
	assert_eq(muscle.zone, Mtg.Zone.BATTLEFIELD)


func test_a_haste_lord_charges_nothing_for_their_slivers() -> void:
	var ai := _ai()
	var heart := give_hand(0, "Heart Sliver")
	for _i in 3: put_battlefield(1, "Metallic Sliver")
	assert_eq(IDLE.cast_adjustment(g, ai, heart), 0.0, "haste on a Sliver already out is nothing")


func test_a_sliver_with_no_sliver_across_the_table_is_priced_as_before() -> void:
	var ai := _ai()
	var muscle := give_hand(0, "Muscle Sliver")
	put_battlefield(0, "Metallic Sliver")
	assert_eq(IDLE.cast_adjustment(g, ai, muscle), 0.0)


func test_null_arm_casts_the_lord_into_their_slivers() -> void:
	var ai := _ai(false)
	_lands(0, "Forest", 2)
	var muscle := give_hand(0, "Muscle Sliver")
	for _i in 3: put_battlefield(1, "Metallic Sliver")
	assert_eq(IDLE.cast_adjustment(g, ai, muscle), 0.0)
	assert_eq(_act_until(ai, "Muscle Sliver"), "cast Muscle Sliver")
	resolve_stack()
	assert_eq(muscle.zone, Mtg.Zone.BATTLEFIELD)


# ---------------------------------------------------------- Temporal Adept --

func test_temporal_adept_returns_their_best_permanent_at_their_end_step() -> void:
	var ai := _ai()
	put_battlefield(0, "Temporal Adept")
	_lands(0, "Island", 3)
	var angel := put_battlefield(1, "Serra Angel")
	put_battlefield(1, "Grizzly Bears")
	_their_end_step()
	assert_eq(ai.act(g), "activated Temporal Adept")
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.HAND)


func test_temporal_adept_never_returns_ours() -> void:
	var ai := _ai()
	var adept := put_battlefield(0, "Temporal Adept")
	_lands(0, "Island", 3)
	put_battlefield(0, "Serra Angel")
	_their_end_step()
	assert_null(IDLE.option(g, ai, adept, 0, "SINK"), "nothing of theirs: the other readers' say")
	assert_ne(ai.act(g), "activated Temporal Adept")


func test_null_arm_adept_stays_idle() -> void:
	var ai := _ai(false)
	put_battlefield(0, "Temporal Adept")
	_lands(0, "Island", 3)
	var angel := put_battlefield(1, "Serra Angel")
	_their_end_step()
	assert_ne(ai.act(g), "activated Temporal Adept")
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------------------- Outmaneuver --

func _blocked_attack(on: bool, their_life: int) -> CardInstance:
	var ai := _ai(on)
	var giants := [put_battlefield(0, "Hill Giant"), put_battlefield(0, "Hill Giant")]
	_lands(0, "Mountain", 3)
	var trick := give_hand(0, "Outmaneuver")
	var walls := [put_battlefield(1, "Wall of Stone"), put_battlefield(1, "Wall of Stone")]
	g.players[1].life = their_life
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [giants[0].id, giants[1].id]))
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {walls[0].id: giants[0].id, walls[1].id: giants[1].id}))
	resolve_stack()
	assert_eq(g.priority_player, 0)
	assert_eq(g.agents[0], ai)
	return trick


func test_outmaneuver_frees_a_lethal_attack() -> void:
	var trick := _blocked_attack(true, 6)
	var ai: AiPlayer = g.agents[0]
	assert_eq(ai.act(g), "cast Outmaneuver")
	resolve_stack()
	assert_eq(trick.zone, Mtg.Zone.GRAVEYARD)
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(g.game_over, "six through two walls")


func test_outmaneuver_waits_when_it_is_not_lethal() -> void:
	var trick := _blocked_attack(true, 10)
	var ai: AiPlayer = g.agents[0]
	assert_ne(ai.act(g), "cast Outmaneuver")
	assert_eq(trick.zone, Mtg.Zone.HAND)


func test_null_arm_never_casts_outmaneuver() -> void:
	var trick := _blocked_attack(false, 6)
	var ai: AiPlayer = g.agents[0]
	assert_ne(ai.act(g), "cast Outmaneuver")
	assert_eq(trick.zone, Mtg.Zone.HAND)


# ------------------------------------------------------------- fair play --

## The Vortex's X and the Adept's target read the table only: the same
## position with the opponent's hand filled and both libraries reordered
## gives the same answer (docs/fair-play.md).
func test_hidden_zones_change_no_answer() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var vortex := _vortex_table(true)
		var ai: AiPlayer = g.agents[0]
		var adept := put_battlefield(0, "Temporal Adept")
		put_battlefield(1, "Serra Angel")
		if variant == 1:
			for n in ["Counterspell", "Lightning Bolt", "Shivan Dragon"]: give_hand(1, n)
			g.players[0].library.reverse()
			g.players[1].library.reverse()
		_our_upkeep()
		var fed: Variant = IDLE.option(g, ai, vortex, 0, "RESPONSE")
		var aimed: Variant = IDLE.return_option(g, ai, adept, adept.cur_activated_abilities[0],
			adept.cur_activated_abilities[0].effects[0], "SINK")
		answers.append([fed, (aimed as Dictionary)["targets"][0].instance_id if aimed is Dictionary else -1])
		after_each()
	assert_eq(int((answers[0][0] as Dictionary).get("x", 0)), 4)
	assert_eq(answers[0], answers[1])
