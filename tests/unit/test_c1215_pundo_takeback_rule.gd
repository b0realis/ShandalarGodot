extends GameTest
## TAKING A MANA TAP BACK — THE RULE (campaign 1215, U1; [ManaTakeback],
## [method MtgGame.take_back_mana_tap], Options' `Take back mana`).
##
## The one honest undo: a tap that did nothing but add mana, taken back
## while that mana is still in the pool and nothing else has happened.
## Pinned here, on the engine alone: a plain tap goes back and leaves the
## game as it was (the whole-state differ of `tests/ai/test_undo_log.gd`);
## the stamp's refusals — City of Brass, a pain source, Manabarbs, a mana
## trigger (Mana Flare, Wild Growth), Psychic Venom, a spent pool, a pass,
## a draw, a random result, the step's end; the abilities refused before
## the tap; each seat its own; the search journal untouched and the
## computer never a user; no trigger hears the take-back; and a sweep over
## every mana source in the pool.

var takeback: ManaTakeback


func before_each() -> void:
	super.before_each()
	takeback = ManaTakeback.new()
	advance_to_step(Mtg.Step.MAIN1)


## Tap through the take-back's own door, as the duel screen does.
func _tap(pid: int, inst: CardInstance, index := 0) -> String:
	return takeback.tap(g, pid, inst, index, g.tap_for_mana.bind(pid, inst, index))


func _pool(pid := 0) -> ManaPool:
	return g.players[pid].mana_pool


# ------------------------------------------------- the whole-state differ --

## Every mutable field of the game, as [GameSnapshot] defines "mutable"
## (`tests/ai/test_undo_log.gd`'s differ).
func _capture(game: MtgGame) -> Array:
	var snap := GameSnapshot.take(game)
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
	out.append([game.rng, &"state", game.rng.state])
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


static func _same(a: Variant, b: Variant) -> bool:
	var ta := typeof(a)
	if ta != typeof(b):
		return false
	if ta == TYPE_ARRAY:
		var aa := a as Array
		var bb := b as Array
		if aa.size() != bb.size():
			return false
		for i in aa.size():
			if not _same(aa[i], bb[i]):
				return false
		return true
	if ta == TYPE_DICTIONARY:
		var ad := a as Dictionary
		var bd := b as Dictionary
		if ad.size() != bd.size():
			return false
		for k in ad:
			if not bd.has(k) or not _same(ad[k], bd[k]):
				return false
		return true
	return a == b


## WHAT A TAP AND ITS TAKE-BACK MAY LEAVE BEHIND — bookkeeping no rule
## reads as game state: the runaway guard's count of actions (a tap is
## one, and a thousand taps and take-backs are still a loop), and the cost
## questions' counters, which every action resets as it begins.
const LEFT_BEHIND: Array[String] = ["MtgGame.loop_steps", "MtgGame._cost_asked",
	"MtgGame._cost_answers", "MtgGame._cost_values", "MtgGame._replaying_cost"]


## The fields that differ from [param before] now, by name, but
## [constant LEFT_BEHIND].
func _drift(before: Array) -> Array:
	var bad: Array = []
	for row in before:
		var obj: Object = row[0]
		var name: StringName = row[1]
		var label := "%s.%s" % [obj.get_script().get_global_name() if obj.get_script() != null else obj.get_class(), name]
		if not _same(obj.get(name), row[2]) and not LEFT_BEHIND.has(label) and not bad.has(label):
			bad.append(label)
	return bad


# --------------------------------------------------------- a plain tap --

func test_a_plain_tap_goes_back_and_leaves_the_game_as_it_was() -> void:
	var forest := put_battlefield(0, "Forest")
	g.recalculate()
	var before := _capture(g)
	var log_before := g.log_lines.size()
	assert_ok(_tap(0, forest))
	assert_true(forest.tapped, "control: it tapped")
	assert_eq(_pool().total_of(Mtg.ManaColor.G), 1, "control: one green")
	assert_true(g.players[0].tapped_land_for_mana_this_turn, "control: the land mark")
	assert_eq(takeback.offers(g, 0), [forest.id], "the tap is offered back")
	assert_eq(takeback.take_back(g, 0, forest), "")
	assert_false(forest.tapped, "untapped")
	assert_eq(_pool().total(), 0, "its mana left the pool")
	assert_false(g.players[0].tapped_land_for_mana_this_turn, "Desolation's mark went back")
	assert_eq(g.log_lines.size(), log_before, "nothing was written to the duel log")
	assert_eq(_drift(before), [], "the game is as it was before the tap")
	assert_eq(takeback.offers(g, 0), [], "and nothing is left to take back")
	assert_true(takeback.notes.is_empty())


func test_taps_go_back_in_any_order_and_the_land_mark_follows_the_lands() -> void:
	var forest := put_battlefield(0, "Forest")
	var elves := put_battlefield(0, "Llanowar Elves")
	var mountain := put_battlefield(0, "Mountain")
	g.recalculate()
	var before := _capture(g)
	for source in [forest, elves, mountain]:
		assert_ok(_tap(0, source))
	assert_eq(_pool().total(), 3)
	assert_eq(takeback.take_back(g, 0, forest), "", "the first, out of turn")
	assert_true(g.players[0].tapped_land_for_mana_this_turn, "the Mountain still stands tapped")
	assert_eq(_pool().total_of(Mtg.ManaColor.G), 1, "the Elves' green stays")
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1)
	assert_eq(takeback.take_back(g, 0, mountain), "")
	assert_false(g.players[0].tapped_land_for_mana_this_turn,
		"no land's tap stands: an Elf is no land")
	assert_true(elves.tapped)
	assert_eq(takeback.take_back(g, 0, elves), "")
	assert_eq(_drift(before), [])


func test_a_land_mark_set_before_the_taps_stays() -> void:
	var forest := put_battlefield(0, "Forest")
	g.players[0].tapped_land_for_mana_this_turn = true
	assert_ok(_tap(0, forest))
	assert_eq(takeback.take_back(g, 0, forest), "")
	assert_true(g.players[0].tapped_land_for_mana_this_turn, "an earlier land's tap still counts")


func test_the_mana_of_a_restricted_source_goes_back_too() -> void:
	var workshop := put_battlefield(0, "Mishra's Workshop")
	g.recalculate()
	assert_ok(_tap(0, workshop))
	assert_eq(_pool().total(), 3, "control: three for artifacts")
	assert_eq(takeback.offers(g, 0), [workshop.id])
	assert_eq(takeback.take_back(g, 0, workshop), "")
	assert_eq(_pool().total(), 0)
	assert_true(_pool()._restricted.is_empty(), "no empty bucket left behind")


func test_mana_set_aside_for_a_cast_paid_by_hand_is_still_the_taps() -> void:
	var forest := put_battlefield(0, "Forest")
	assert_ok(_tap(0, forest))
	_pool().set_aside_all()
	assert_eq(takeback.offers(g, 0), [forest.id], "set aside, it is still in the pool")
	assert_eq(takeback.take_back(g, 0, forest), "")
	assert_eq(_pool().total(), 0)
	assert_true(_pool()._restricted.is_empty())


# ------------------------------------------------- the stamp's refusals --

func _stands(inst: CardInstance, what: String) -> void:
	assert_true(inst.tapped, "%s: control, it tapped" % what)
	assert_eq(takeback.offers(g, 0), [], "%s: nothing is offered back" % what)
	assert_true(takeback.stands(g, 0, inst), "%s: the click can say why" % what)
	var pool_before := _pool().total()
	assert_eq(takeback.take_back(g, 0, inst), ManaTakeback.NOT_PLAIN % inst.data.card_name)
	assert_true(inst.tapped, "%s: it stays tapped" % what)
	assert_eq(_pool().total(), pool_before, "%s: the pool is untouched" % what)


func test_city_of_brass_stands_its_trigger_is_on_the_stack() -> void:
	var city := put_battlefield(0, "City of Brass")
	g.recalculate()
	assert_ok(_tap(0, city))
	assert_eq(g.stack.size(), 1, "control: the damage trigger")
	_stands(city, "City of Brass")


func test_a_pain_source_stands() -> void:
	var elves := put_battlefield(0, "Elves of Deep Shadow")
	g.recalculate()
	assert_true(ManaTakeback.pays_more_than_a_tap(elves.cur_mana_abilities[0]),
		"its mana comes with a sting: refused before the tap")
	assert_ok(_tap(0, elves))
	assert_eq(g.players[0].life, 19, "control: the sting")
	_stands(elves, "Elves of Deep Shadow")


func test_manabarbs_makes_every_land_stand() -> void:
	put_battlefield(1, "Manabarbs")
	var forest := put_battlefield(0, "Forest")
	g.recalculate()
	assert_ok(_tap(0, forest))
	_stands(forest, "a Forest under Manabarbs")


func test_mana_flare_makes_every_land_stand_its_bonus_is_in_the_log() -> void:
	put_battlefield(1, "Mana Flare")
	var forest := put_battlefield(0, "Forest")
	g.recalculate()
	var log_before := g.log_lines.size()
	assert_ok(_tap(0, forest))
	assert_eq(_pool().total(), 2, "control: the Flare's bonus")
	assert_gt(g.log_lines.size(), log_before, "control: the bonus wrote a log line")
	_stands(forest, "a Forest under Mana Flare")
	assert_eq(_pool().total(), 2, "both mana stay")


## THE OWNER'S EDGE, PINNED: a land wearing Wild Growth stays tapped (its
## bonus is said in the duel log, and a log line cannot be unwritten); the
## Forest beside it, which wears none, goes back.
func test_a_forest_wearing_wild_growth_stands_and_its_neighbor_does_not() -> void:
	var forest := put_battlefield(0, "Forest")
	var plain := put_battlefield(0, "Forest")
	var growth := put_battlefield(0, "Wild Growth")
	growth.attached_to = forest.id
	forest.attachments.append(growth.id)
	g.recalculate()
	assert_ok(_tap(0, plain))
	assert_eq(takeback.take_back(g, 0, plain), "", "the Forest without it goes back")
	assert_ok(_tap(0, forest))
	assert_eq(_pool().total(), 2, "control: Wild Growth's green")
	_stands(forest, "a Forest wearing Wild Growth")


func test_psychic_venom_makes_its_land_stand() -> void:
	var forest := put_battlefield(0, "Forest")
	var venom := put_battlefield(1, "Psychic Venom")
	venom.attached_to = forest.id
	forest.attachments.append(venom.id)
	g.recalculate()
	assert_ok(_tap(0, forest))
	_stands(forest, "a Forest under Psychic Venom")


func test_a_tap_that_is_not_plain_makes_the_taps_before_it_stand() -> void:
	var forest := put_battlefield(0, "Forest")
	var city := put_battlefield(0, "City of Brass")
	g.recalculate()
	assert_ok(_tap(0, forest))
	assert_ok(_tap(0, city))
	assert_eq(takeback.offers(g, 0), [], "the City's trigger is something happening")
	assert_true(forest.tapped)


func test_a_spent_pool_refuses_in_the_players_words() -> void:
	var forest := put_battlefield(0, "Forest")
	var mountain := put_battlefield(0, "Mountain")
	assert_ok(_tap(0, forest))
	assert_ok(_tap(0, mountain))
	_pool().pay(ManaCost.parse("{G}"))   # the green is spent
	assert_eq(_pool().total(), 1, "control: one mana left")
	assert_eq(takeback.offers(g, 0), [])
	assert_eq(takeback.refusal(g, 0, mountain), ManaTakeback.SPENT)
	assert_eq(takeback.take_back(g, 0, mountain), ManaTakeback.SPENT,
		"the other tap too: the pool is not what it was")
	assert_true(mountain.tapped)
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1, "a refused take-back changes nothing")


func test_a_pass_in_between_is_too_late() -> void:
	var forest := put_battlefield(0, "Forest")
	assert_ok(_tap(0, forest))
	assert_ok(g.pass_priority(0))
	assert_eq(g.priority_player, 1, "control: the opponent holds priority")
	assert_eq(takeback.offers(g, 0), [], "nothing goes back while the other seat may act")
	assert_eq(takeback.refusal(g, 0, forest), ManaTakeback.TOO_LATE)
	assert_eq(takeback.take_back(g, 0, forest), ManaTakeback.TOO_LATE)
	assert_true(forest.tapped)
	assert_eq(_pool().total(), 1, "a refused take-back changes nothing")


func test_a_pass_that_comes_back_is_still_too_late() -> void:
	var forest := put_battlefield(0, "Forest")
	var bolt := give_hand(1, "Lightning Bolt")
	assert_ok(_tap(0, forest))
	assert_ok(g.pass_priority(0))
	add_mana(1, Mtg.ManaColor.R)
	assert_ok(g.cast_spell(1, bolt, [TargetRef.player(0)]))
	assert_ok(g.pass_priority(1))
	assert_eq(g.priority_player, 0, "control: priority is back, the Bolt on the stack")
	assert_eq(_pool().total(), 1, "control: the green still floats")
	assert_eq(takeback.take_back(g, 0, forest), ManaTakeback.TOO_LATE)
	assert_true(forest.tapped)


func test_the_steps_end_is_too_late() -> void:
	var forest := put_battlefield(0, "Forest")
	assert_ok(_tap(0, forest))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_ne(g.current_step(), Mtg.Step.MAIN1, "control: the phase ended")
	assert_eq(takeback.refusal(g, 0, forest), ManaTakeback.TOO_LATE,
		"the pool emptied with the phase: too late, not spent")
	assert_true(forest.tapped)


func test_a_draw_a_random_result_and_a_log_line_are_each_too_late() -> void:
	for what in ["draw", "random", "log", "life", "damage"]:
		takeback = ManaTakeback.new()
		var forest := put_battlefield(0, "Forest")
		assert_ok(_tap(0, forest))
		match what:
			"draw": g.draw_cards(0, 1)
			"random": g.rng.randi()
			"log": g.log_line("something happened")
			"life": g.adjust_life(1, -1)
			"damage": put_battlefield(1, "Grizzly Bears").damage = 1
		assert_eq(takeback.offers(g, 0), [], "%s: nothing is offered back" % what)
		assert_eq(takeback.take_back(g, 0, forest), ManaTakeback.TOO_LATE, what)
		assert_true(forest.tapped, what)
		_pool().clear()


# -------------------------------------- abilities refused before the tap --

func test_an_ability_that_pays_more_than_a_tap_is_never_noted() -> void:
	var lotus := put_battlefield(0, "Black Lotus")
	g.recalculate()
	assert_true(ManaTakeback.pays_more_than_a_tap(lotus.cur_mana_abilities[0]), "a sacrifice")
	assert_ok(_tap(0, lotus))
	assert_eq(lotus.zone, Mtg.Zone.GRAVEYARD, "control: it is gone")
	assert_eq(takeback.offers(g, 0), [])
	assert_eq(_pool().total(), 3, "its mana stays")
	assert_false(ManaTakeback.pays_more_than_a_tap(
		CardRegistry.get_card("Forest").mana_abilities[0]), "a plain {T}")
	assert_false(ManaTakeback.pays_more_than_a_tap(
		CardRegistry.get_card("Sol Ring").mana_abilities[0]))


func test_a_refused_tap_notes_nothing() -> void:
	var forest := put_battlefield(0, "Forest")
	forest.tapped = true
	assert_ne(_tap(0, forest), "", "control: already tapped")
	assert_true(takeback.notes.is_empty())
	assert_true(takeback.stood.is_empty())


# ----------------------------------------------------- each seat its own --

func test_each_seat_takes_back_its_own_taps_only() -> void:
	var mine := put_battlefield(0, "Forest")
	var theirs := put_battlefield(1, "Swamp")
	assert_ok(_tap(1, theirs))
	assert_eq(takeback.offers(g, 1), [theirs.id])
	assert_eq(takeback.offers(g, 0), [], "seat 0 has nothing of its own")
	assert_eq(takeback.take_back(g, 0, theirs), ManaTakeback.NOT_PLAIN % "Swamp",
		"and may not take the other seat's back")
	assert_true(theirs.tapped)
	assert_eq(takeback.take_back(g, 1, theirs), "")
	assert_false(theirs.tapped)
	assert_eq(_pool(1).total(), 0)
	# The other seat's tap in between is something happening.
	assert_ok(_tap(0, mine))
	assert_ok(_tap(1, theirs))
	assert_eq(takeback.offers(g, 0), [], "seat 1 tapped since")
	assert_eq(takeback.offers(g, 1), [theirs.id], "seat 1's own is still good")


# ------------------------------------ the search journal and the computer --

func test_inside_a_search_nothing_is_noted_and_nothing_goes_back() -> void:
	var forest := put_battlefield(0, "Forest")
	var other := put_battlefield(0, "Forest")
	assert_ok(_tap(0, forest))
	var before := _capture(g)
	var mark := g.make_mark()
	assert_eq(takeback.offers(g, 0), [], "nothing is offered while a search is open")
	assert_ne(g.take_back_mana_tap(0, forest, [["", Mtg.ManaColor.G, 1]], false), "",
		"the engine refuses inside a search")
	assert_true(forest.tapped)
	assert_ok(_tap(0, other))
	assert_eq(takeback.sources(0), [forest.id], "a search's own tap is not noted")
	g.unmake_to(mark)
	g.end_search()
	assert_eq(_drift(before), [], "the journal put the search's tap back")
	assert_eq(takeback.offers(g, 0), [forest.id], "and the person's tap is still good")
	assert_eq(takeback.take_back(g, 0, forest), "")


func test_the_journal_round_trips_a_move_made_after_a_take_back() -> void:
	var forest := put_battlefield(0, "Forest")
	assert_ok(_tap(0, forest))
	assert_eq(takeback.take_back(g, 0, forest), "")
	var before := _capture(g)
	var mark := g.make_mark()
	assert_ok(g.tap_for_mana(0, forest))
	g.unmake_to(mark)
	g.end_search()
	assert_eq(_drift(before), [], "the search journal is as whole as ever")
	assert_null(g.undo_log)


func test_no_computer_player_reads_the_take_back() -> void:
	var found: Array[String] = []
	_scan("res://engine/ai", found)
	for extra in ["res://engine/decision_agent.gd", "res://engine/mana_planner.gd"]:
		var text := FileAccess.get_file_as_string(extra)
		if text.contains("ManaTakeback") or text.contains("take_back_mana_tap"):
			found.append(extra)
	assert_eq(found, [] as Array[String], "the computer plans its taps and never takes one back")


func _scan(folder: String, found: Array[String]) -> void:
	for name in DirAccess.get_files_at(folder):
		if not name.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string(folder.path_join(name))
		if text.contains("ManaTakeback") or text.contains("take_back_mana_tap"):
			found.append(folder.path_join(name))
	for sub in DirAccess.get_directories_at(folder):
		_scan(folder.path_join(sub), found)


# --------------------------------------------- told, but no rule hears it --

func test_the_take_back_is_told_as_an_untap_and_no_trigger_hears_it() -> void:
	var watcher_data := CardData.new("Untap Watcher", "", Mtg.CardType.ENCHANTMENT)
	watcher_data.triggered(TriggeredAbility.new(Mtg.EventType.BECAME_UNTAPPED,
		func(game: MtgGame, _source: CardInstance, _event: GameEvent) -> void:
			game.adjust_life(0, -1), "Whenever a permanent becomes untapped, you lose 1 life."))
	put_synthetic(0, watcher_data)
	var forest := put_battlefield(0, "Forest")
	g.recalculate()
	var heard: Array = []
	g.event_occurred.connect(func(event: GameEvent) -> void:
		if event.type == Mtg.EventType.BECAME_UNTAPPED:
			heard.append(event.data))
	assert_ok(_tap(0, forest))
	assert_eq(takeback.take_back(g, 0, forest), "")
	assert_eq(heard.size(), 1, "the record and the screen are told one untap")
	assert_eq(heard[0].get("instance"), forest)
	assert_true(bool(heard[0].get("taken_back", false)), "marked as a tap taken back")
	assert_eq(g.stack.size(), 0, "no trigger went on the stack")
	assert_eq(g.players[0].life, 20)
	# Control: a real untap is heard by the same watcher.
	forest.tapped = true
	g.untap_permanent(forest)
	assert_eq(g.stack.size(), 1, "control: the watcher hears a rules untap")


func test_the_engine_helper_refuses_what_is_not_there() -> void:
	var forest := put_battlefield(0, "Forest")
	assert_ne(g.take_back_mana_tap(0, forest, [["", Mtg.ManaColor.G, 1]], false), "",
		"an untapped card")
	forest.tapped = true
	assert_eq(g.take_back_mana_tap(0, forest, [["", Mtg.ManaColor.G, 1]], false),
		ManaTakeback.SPENT, "mana the pool does not hold")
	assert_true(forest.tapped, "nothing changed")
	assert_ne(g.take_back_mana_tap(0, forest, [], false), "", "no mana named")


# -------------------------------------------------------------- the pool --

func test_the_pool_reads_and_gives_back_by_home() -> void:
	var pool := ManaPool.new()
	pool.add(Mtg.ManaColor.G, 2)
	pool.add_restricted(Mtg.ManaColor.C, 3, "artifact")
	var whole := pool.by_home()
	pool.set_aside_all()
	assert_eq(pool.by_home(), whole, "set aside, the mana counts under its home")
	assert_true(pool.holds_rows([["", Mtg.ManaColor.G, 2], ["artifact", Mtg.ManaColor.C, 3]]))
	assert_false(pool.holds_rows([["", Mtg.ManaColor.G, 3]]))
	assert_false(pool.holds_rows([["artifact", Mtg.ManaColor.G, 1]]))
	pool.take_back(Mtg.ManaColor.G, [])   # one green given back to a cast
	pool.withdraw_rows([["", Mtg.ManaColor.G, 2], ["artifact", Mtg.ManaColor.C, 1]])
	assert_eq(pool.total_of(Mtg.ManaColor.G), 0, "both greens: the one aside and the one given")
	assert_eq(pool.total(), 2, "two of the artifact mana stay")
	pool.return_aside()
	assert_eq(pool.by_home(), {"artifact": {Mtg.ManaColor.C: 2}})


# ---------------------------------------- a sweep over every mana source --

## EVERY MANA ABILITY OF EVERY CARD IN THE POOL, tapped through the
## take-back's door on a fresh table: where the tap is offered back, taking
## it back must leave the game exactly as it was; where it is not, the tap
## stands with its mana. The stamp errs to refusing, never to allowing —
## this is the proof for the cards nobody listed.
func test_every_mana_source_either_goes_back_whole_or_stands() -> void:
	var plain: Array[String] = []
	var standing: Array[String] = []
	var broken: Array[String] = []
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(String(card_name))
		if data == null or data.mana_abilities.is_empty() or not data.is_permanent_type():
			continue
		for index in data.mana_abilities.size():
			if data.mana_abilities[index].activation_zone != Mtg.Zone.BATTLEFIELD:
				continue
			var game := MtgGame.new()
			var filler: Array = []
			for i in 30:
				filler.append("Forest")
			game.setup(filler, filler, "P0", "P1", 20, 20, 424242)
			game.start(0)
			var inst := CardInstance.new(data, game._next_instance_id, 0)
			game._next_instance_id += 1
			game._instances[inst.id] = inst
			game._put_on_battlefield(inst, 0)
			inst.summoning_sick = false
			game.recalculate()
			if index >= inst.cur_mana_abilities.size():
				continue
			var notes := ManaTakeback.new()
			var before := _capture(game)
			var why := notes.tap(game, 0, inst, index, game.tap_for_mana.bind(0, inst, index))
			if why != "" or game.awaiting_choice != null:
				continue
			var label := "%s #%d" % [card_name, index]
			if notes.offers(game, 0).is_empty():
				standing.append(label)
				continue
			if notes.take_back(game, 0, inst) != "":
				broken.append(label + " (offered, then refused)")
				continue
			var left := _drift(before)
			if left.is_empty():
				plain.append(label)
			else:
				broken.append("%s left %s" % [label, left])
	assert_eq(broken, [] as Array[String], "a tap taken back leaves nothing behind")
	gut.p("mana abilities taken back whole: %d; standing: %d" % [plain.size(), standing.size()])
	assert_gt(plain.size(), 30, "the sweep really tapped the pool's sources")
	for must in ["Forest #0", "Sol Ring #0", "Llanowar Elves #0", "Mox Emerald #0"]:
		assert_has(plain, must)
	for must in ["City of Brass #0", "Black Lotus #0", "Elves of Deep Shadow #0"]:
		assert_has(standing, must)
