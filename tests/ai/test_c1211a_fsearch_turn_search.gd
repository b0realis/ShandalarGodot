extends GameTest
## THE TURN SEARCH (AI campaign 2026-12-11, fsearch; engine/ai/turn_search.gd,
## [member AiProfile.turn_search_nodes]): the computer's own main phase tried
## on the search journal before a cast is made. What is pinned here:
##  * off is nothing: the knob at 0 searches nothing and changes nothing;
##  * the search leaves the game exactly as it found it — every field
##    [GameSnapshot] calls mutable, the random stream, the seats' agents,
##    the pilot's own memos and metadata;
##  * it is fair: the opponent's hidden hand, both libraries' order and the
##    real random stream do not move its answer;
##  * the budget is a count and holds;
##  * on a board where the order matters it finds the line the ranking's
##    own pick misses, and plays it; where nothing differs it lets the pick
##    stand.

const TS := preload("res://engine/ai/turn_search.gd")


func _pilot(nodes := 48) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.turn_search_nodes = nodes
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	g.set_agent(1, AiPlayer.new(1, AiProfile.wizard()))
	return ai


## Two castable cards and something to attack with: a board the search
## searches (more than one move to try).
func _two_choices() -> void:
	put_battlefield(0, "Grizzly Bears")
	for i in 4: put_battlefield(0, "Forest")
	put_battlefield(1, "Grizzly Bears")
	give_hand(0, "War Mammoth")
	give_hand(0, "Giant Spider")
	give_hand(0, "Llanowar Elves")
	give_hand(1, "Giant Growth")
	give_hand(1, "Lightning Bolt")
	advance_to_step(Mtg.Step.MAIN1)


# ------------------------------------------------------------- the switch --

func test_the_wizard_searches_its_turn_and_no_other_rung_does() -> void:
	# Measured at the Wizard (Wizard v Wizard, two seeds, both ahead); not
	# measured below it, so off there.
	assert_eq(AiProfile.wizard().turn_search_nodes, 48)
	for profile in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer()]:
		assert_eq(profile.turn_search_nodes, 0, profile.profile_name)


func test_off_searches_nothing() -> void:
	var ai := _pilot(0)
	_two_choices()
	assert_eq(TS.main_action(g, ai), "")
	assert_false(ai.has_meta(TS.STATS), "no search was run")
	assert_null(g.undo_log)


func test_on_it_searches_a_board_with_a_choice() -> void:
	var ai := _pilot()
	_two_choices()
	var found := TS.choose(g, ai)
	assert_gte((found["values"] as Array).size(), 2, "every candidate tried")
	assert_gt(int(found["nodes"]), 0)
	assert_true(ai.has_meta(TS.STATS))


func test_a_board_with_one_cast_is_not_searched() -> void:
	var ai := _pilot()
	for i in 2: put_battlefield(0, "Forest")
	give_hand(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	var found := TS.choose(g, ai)
	assert_eq(int(found["nodes"]), 0, "one move is no choice")
	assert_true((found["move"] as Dictionary).is_empty())


# ------------------------------------------------------ the game unchanged --

func _capture() -> Array:
	var snap := GameSnapshot.take(g)
	var out: Array = []
	for i in snap._objects.size():
		var obj: Object = snap._objects[i]
		var props: Array = snap._props[i]
		var values: Array = snap._values[i]
		var k := 0
		for group in [props[0], props[1]]:
			for name in group:
				if name != &"undo_log" and name != &"journal":
					out.append([obj, name, _deep(values[k])])
				k += 1
	out.append([g.rng, &"state", g.rng.state])
	snap.restore()
	return out


static func _deep(value: Variant) -> Variant:
	var t := typeof(value)
	if t == TYPE_ARRAY:
		return (value as Array).duplicate(true)
	if t == TYPE_DICTIONARY:
		return (value as Dictionary).duplicate(true)
	if t >= TYPE_PACKED_BYTE_ARRAY:
		return value.duplicate()
	return value


func _drift(before: Array) -> Array:
	var bad: Array = []
	for row in before:
		var obj: Object = row[0]
		if not _same(obj.get(row[1]), row[2]):
			bad.append("%s.%s" % [obj.get_script().get_global_name(), row[1]])
	return bad


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for k in a:
			if not (b as Dictionary).has(k) or not _same(a[k], b[k]):
				return false
		return true
	return a == b


func test_the_search_leaves_the_game_as_it_found_it() -> void:
	var ai := _pilot()
	_two_choices()
	ai.set_meta(&"some_plan", {"kept": [1, 2]})
	var theirs: DecisionAgent = g.agents[1]
	var before := _capture()
	var rng := g.rng.state
	var log_size := g.log_lines.size()
	var found := TS.choose(g, ai)
	assert_gt(int(found["nodes"]), 0, "the search made moves")
	assert_eq(_drift(before), [], "the journal put everything back")
	assert_eq(g.rng.state, rng, "the random stream")
	assert_eq(g.log_lines.size(), log_size, "a search writes no log line")
	assert_eq(g.agents[0], ai)
	assert_eq(g.agents[1], theirs, "their seat is theirs again")
	assert_null(g.undo_log, "the search is closed")
	assert_false(g._probing)
	assert_true(ai._turn_steer.is_empty(), "no steer is left on the pilot")
	assert_eq(ai.get_meta(&"some_plan"), {"kept": [1, 2]}, "the pilot's own metadata")


func test_the_pilot_plays_on_exactly_as_without_it_when_it_agrees() -> void:
	# Off and on from the same position: a search that keeps the pick makes
	# the same first action as the ranking alone.
	_two_choices()
	var snap := GameSnapshot.take(g)
	var off := _pilot(0)
	var said_off := off.act(g)
	snap.restore()
	var on := _pilot()
	var found := TS.choose(g, on)
	if (found["move"] as Dictionary).is_empty():
		assert_eq(on.act(g), said_off)
	else:
		pass_test("the search changed this pick; its own test pins that case")


# ------------------------------------------------- pre-combat removal --

## Two Bears of ours ready to swing, their one Bears to block, four
## Mountains, a Hill Giant and a Lightning Bolt in hand.
func _blocker_board(their_life: int, step := Mtg.Step.MAIN1, ours := 2) -> CardInstance:
	for i in ours: put_battlefield(0, "Grizzly Bears")
	for i in 4: put_battlefield(0, "Mountain")
	var blocker := put_battlefield(1, "Grizzly Bears")
	g.players[1].life = their_life
	give_hand(0, "Hill Giant")
	give_hand(0, "Lightning Bolt")
	advance_to_step(step)
	return blocker


## What the pilot does first from here, with the search at [param nodes].
func _first_act(nodes: int) -> String:
	return _pilot(nodes).act(g)


func test_it_bolts_the_blocker_that_stands_between_it_and_the_win() -> void:
	var blocker := _blocker_board(4)
	var snap := GameSnapshot.take(g)
	assert_ne(_first_act(0), "cast Lightning Bolt", "off: the ranking holds the Bolt for their turn")
	snap.restore()
	assert_eq(_first_act(48), "cast Lightning Bolt", "on: the Bolt clears the way first")
	var item: StackItem = g.stack.back()
	assert_eq(item.targets[0].instance_id, blocker.id, "at the one creature that could block")
	resolve_stack()
	assert_eq(blocker.zone, Mtg.Zone.GRAVEYARD)


func test_a_removal_that_opens_no_attack_stays_held() -> void:
	# Nothing of ours can attack: casting the Bolt now buys nothing a held
	# Bolt would not buy on their turn.
	_blocker_board(4, Mtg.Step.MAIN1, 0)
	assert_ne(_first_act(48), "cast Lightning Bolt")


func test_after_combat_the_removal_stays_held() -> void:
	_blocker_board(4, Mtg.Step.MAIN2)
	assert_ne(_first_act(48), "cast Lightning Bolt", "the second main phase opens no attack")


# --------------------------------------------------------------- fair play --

func test_hidden_cards_and_the_random_stream_do_not_move_it() -> void:
	var ai := _pilot()
	_two_choices()
	var first := TS.choose(g, ai)
	# Their hand: other cards, the same count. Our library and theirs: another
	# order. The real random stream: moved on.
	for card in g.players[1].hand:
		card.data = CardRegistry.get_card("Shivan Dragon")
	g.players[0].library.reverse()
	g.players[1].library.reverse()
	g.rng.randf()
	g.rng.randf()
	var second := TS.choose(g, ai)
	assert_eq(second["values"], first["values"], "every line scores the same")
	assert_eq((second["move"] as Dictionary).get("card", ""), (first["move"] as Dictionary).get("card", ""))


func test_a_card_the_line_draws_is_never_cast_by_it() -> void:
	var ai := _pilot()
	for i in 5: put_battlefield(0, "Island")
	var recall := give_hand(0, "Ancestral Recall")
	# Our library's top three: cards the line would cast if it could see them.
	for i in 3:
		var hidden := _make_instance(0, "Prodigal Sorcerer")
		hidden.zone = Mtg.Zone.LIBRARY
		g.players[0].library.append(hidden)
	advance_to_step(Mtg.Step.MAIN2)
	var cast := {}
	for seen in [true, false]:
		var walk := TS.Walk.new()
		walk.ai = ai
		walk.pid = 0
		walk.budget = 48
		walk.deadline = Time.get_ticks_usec() + 60000000
		if seen:
			walk.allowed[recall.id] = true
		var mark := g.make_mark()
		g.undo_log.record_object(ai)
		add_mana(0, Mtg.ManaColor.U)
		assert_ok(g.cast_spell(0, recall, [TargetRef.player(0)]))
		TS._settle(g)
		assert_eq(g.players[0].hand.size(), 3, "three drawn")
		TS._rollout(g, walk)
		cast[seen] = g.players[0].battlefield.filter(func(c: CardInstance) -> bool:
			return c.data.card_name == "Prodigal Sorcerer").size()
		g.unmake_to(mark)
		g.end_search()
	assert_eq(cast[true], 0, "the drawn Sorcerers were hidden when the line began")
	assert_gt(cast[false], 0, "control: a pilot that may cast them does")
	assert_true(ai._turn_steer.is_empty())


func _command_board(theirs: String) -> AiPlayer:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	before_each()
	var ai := _pilot()
	for i in 2: put_battlefield(0, "Swamp")
	for i in 2: put_battlefield(0, "Forest")
	give_hand(0, "Word of Command")
	give_hand(0, "Grizzly Bears")
	for i in 2: put_battlefield(1, "Mountain")
	for i in 2: put_battlefield(1, "Forest")
	give_hand(1, theirs)
	give_hand(1, theirs)
	advance_to_step(Mtg.Step.MAIN1)
	return ai


func test_a_line_that_looks_at_their_hand_is_never_scored() -> void:
	# Word of Command shows the caster their hand as it resolves: a line
	# through it would be scored on cards the seat may not read before it
	# casts. Their hand differs, the search's answer does not.
	var answers: Array = []
	for theirs in ["Lightning Bolt", "Giant Growth"]:
		var ai := _command_board(theirs)
		var found := TS.choose(g, ai)
		answers.append([found["values"], (found["move"] as Dictionary).get("card", "")])
		assert_eq(g._probe_reveals, 0, "the count is the journal's, put back")
	assert_eq(answers[0], answers[1])
	assert_ne(answers[0][1], "Word of Command")
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


# ------------------------------------------------------------- the budget --

func test_the_budget_is_a_count_and_holds() -> void:
	for budget in [1, 3, 8]:
		before_each()
		var ai := _pilot(budget)
		_two_choices()
		var found := TS.choose(g, ai)
		# A started line runs its rollout out: the count may pass the budget
		# by one rollout, never more.
		assert_lte(int(found["nodes"]), budget + TS.ROLLOUT_CAP + TS.DEPTH,
			"budget %d" % budget)
		assert_false(bool(found["blown"]), "the fuse never blows on a small board")


func test_the_same_board_searches_the_same_way() -> void:
	var ai := _pilot()
	_two_choices()
	var a := TS.choose(g, ai)
	var b := TS.choose(g, ai)
	assert_eq(a["values"], b["values"])
	assert_eq(a["nodes"], b["nodes"])
