extends GameTest
## ONE BOARD, ONE READING (smoothness campaign 2026-12-16, sai-1 and sai-2;
## engine/ai/ai_player.gd, [member AiPlayer.reads_once]).
##
##  * sai-1: an X sweeper in hand was sized at every X the mana pays, and
##    every size asked their attack twice through [method
##    AiPlayer._damage_through_blocks] — the board as it stands (the same
##    every time) and what the sweep leaves (the same for every X that kills
##    the same bodies) — each answer a studied exchange of combat models.
##    One Hurricane beside a Giant Growth made a main-phase decision 0.4 to
##    2 s on an ordinary Big Green board; two sweepers 4 to 7 s. Now each
##    answer is read once a ranking, and the models a pump instant adds skip
##    the values their caller overwrites.
##  * sai-2: with a pump instant in hand every priority of the computer's
##    turn read each creature's pump reach once per pair ([method
##    AiPlayer._dies_to]): 0.8 s at 60 creatures a side, 5 s at 120. Now
##    once per creature in each scan.
## Pinned: the same decisions and the same states with the readings once and
## afresh, far fewer readings, a forecast inside a scope asks afresh, and
## whole seeded duels that play the same move for move.

const GREEN := ["Llanowar Elves", "Grizzly Bears", "Giant Spider", "War Mammoth", "Ironroot Treefolk", "Craw Wurm", "Elvish Archers"]
const WHITE := ["White Knight", "Serra Angel", "Savannah Lions", "Mesa Pegasus", "Pearled Unicorn", "Benalish Hero", "Northern Paladin"]
const BOARD := ["Grizzly Bears", "Hill Giant", "Serra Angel", "Wall of Stone", "Goblin King"]
const BODIES := ["Grizzly Bears", "Llanowar Elves", "Serra Angel", "Wall of Stone",
	"Craw Wurm", "Benalish Hero", "Mesa Pegasus", "Timber Wolves", "Goblin King",
	"Shivan Dragon", "Sengir Vampire", "Two-Headed Giant of Foriys"]
## Seeded duels of the sweeper decks (decks/), Wizard against Wizard.
const DUELS := [["1997/ancients/summoner", "white_knights", 91007],
	["1997/ancients/war_mage", "1997/ancients/centaur_warchief", 92011],
	["big_green", "1997/ancients/goblin_warlord", 93003]]


class CountingAi extends AiPlayer:
	var cur_exchanges := 0
	var cur_breaths := 0

	func _init(p_pid: int, p_profile: AiProfile = null) -> void:
		super(p_pid, p_profile)

	func _studied_exchange(game: MtgGame, attackers: Array[CardInstance],
			blockers: Array[CardInstance], defender: int, minimum_damage := false) -> Dictionary:
		cur_exchanges += 1
		return super(game, attackers, blockers, defender, minimum_damage)

	func _cheapest_pump_of(game: MtgGame, inst: CardInstance) -> Dictionary:
		cur_breaths += 1
		return super(game, inst)


class CountingGame extends MtgGame:
	var cur_forecasts := 0

	func value_without_permanent(inst: CardInstance, reader: Callable) -> float:
		cur_forecasts += 1
		return super(inst, reader)


func after_each() -> void:
	g = null


func _fresh(game: MtgGame, seed_value := 424242) -> void:
	g = game
	var filler: Array = []
	for i in 40:
		filler.append(["Forest", "Mountain", "Swamp", "Plains"][i % 4])
	g.setup(filler, filler, "P0", "P1", 20, 20, seed_value)
	g.rules.set_preset("fifth")
	g.start(0)


func _state() -> String:
	var parts := PackedStringArray()
	parts.append("%d|%d|%d" % [g.turn_number, g.current_step(), g.stack.size()])
	for p in g.players:
		parts.append("%d|%d|%d|%d" % [p.life, p.hand.size(), p.graveyard.size(), p.mana_pool.total()])
		for c in p.battlefield:
			parts.append("%d%s" % [c.id, "T" if c.tapped else ""])
	for item in g.stack:
		parts.append("s%d:%d" % [item.card.id if item.card != null else -1, item.x_value])
	return ",".join(parts)


## One act of the seat with priority, the readings once ([param once]) or
## afresh: [the result, the state it left, the pilot].
func _one(once: bool, search := false) -> Array:
	var seat := g.priority_player
	var profile := AiProfile.wizard()
	if not search:
		profile.turn_search_nodes = 0
	var ai := CountingAi.new(seat, profile)
	ai.set(&"reads_once", once)
	g.set_agent(seat, ai)
	g.set_agent(1 - seat, AiPlayer.new(1 - seat, AiProfile.wizard()))
	var r := ai.act(g)
	return [r, _state(), ai]


# ------------------------------------------------------------ sai-1 --

func _big_green(mine: int, lands: int, hand: Array) -> void:
	_fresh(MtgGame.new())
	advance_to_step(Mtg.Step.MAIN1)
	var me := g.active_player
	for i in lands:
		put_battlefield(me, "Forest")
		put_battlefield(1 - me, "Plains")
	for i in mine:
		put_battlefield(me, GREEN[i % GREEN.size()])
		put_battlefield(1 - me, WHITE[i % WHITE.size()])
	for c in hand:
		give_hand(me, c)


func test_a_the_sweeper_ranking_reads_each_attack_once() -> void:
	var seen: Array = []
	for once in [false, true]:
		_big_green(6, 7, ["Hurricane", "Giant Growth", "Craw Wurm"])
		seen.append(_one(once))
	var fresh: CountingAi = seen[0][2]
	var memo: CountingAi = seen[1][2]
	gut.p("Hurricane beside a Giant Growth, six a side: %d studied exchanges afresh, %d read once ('%s')" % [
		fresh.cur_exchanges, memo.cur_exchanges, seen[1][0]])
	assert_eq(seen[1][0], seen[0][0], "the same decision")
	assert_eq(seen[1][1], seen[0][1], "the same state")
	assert_gt(fresh.cur_exchanges, 0, "the sweeper's sizing studies their attack")
	assert_lte(memo.cur_exchanges * 3, fresh.cur_exchanges, "each attack read once, not once an X")


func test_b_two_sweepers_and_a_pump_decide_alike() -> void:
	# The hunter's board (sweep1.log): Earthquake, Hurricane and a Giant
	# Growth among seven cards, six a side, both lords and fliers.
	var seen: Array = []
	for once in [false, true]:
		_fresh(MtgGame.new())
		advance_to_step(Mtg.Step.MAIN1)
		for pid in 2:
			for i in 6:
				put_battlefield(pid, ["Plains", "Island", "Swamp", "Mountain", "Forest"][i % 5])
				put_battlefield(pid, BOARD[i % BOARD.size()])
		for c in ["Earthquake", "Hurricane", "Lightning Bolt", "Hill Giant", "Giant Growth", "Terror", "Serra Angel"]:
			give_hand(g.active_player, c)
		seen.append(_one(once))
	var fresh: CountingAi = seen[0][2]
	var memo: CountingAi = seen[1][2]
	gut.p("two sweepers, six a side: %d exchanges afresh, %d once ('%s')" % [
		fresh.cur_exchanges, memo.cur_exchanges, seen[1][0]])
	assert_eq(seen[1][0], seen[0][0], "the same decision")
	assert_eq(seen[1][1], seen[0][1], "the same state")
	assert_lte(memo.cur_exchanges * 3, fresh.cur_exchanges)


## Every field of a combat model, as text.
func _model_text(model: CombatSearch) -> String:
	var parts := PackedStringArray()
	for p in model.get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			parts.append("%s=%s" % [p["name"], var_to_str(model.get(p["name"]))])
	return "\n".join(parts)


func test_c_the_pump_variants_skip_the_values_they_overwrite() -> void:
	# Lords on both sides (Goblin King: each one's value is a forecast of
	# the board without it) and a Giant Growth in hand with the mana open.
	var seen: Array = []
	for once in [false, true]:
		var game := CountingGame.new()
		_fresh(game)
		advance_to_step(Mtg.Step.MAIN1)
		var me := g.active_player
		for pid in 2:
			for i in 4:
				put_battlefield(pid, "Forest" if i % 2 == 0 else "Mountain")
			for n in ["Goblin King", "Goblin King", "Hill Giant", "Grizzly Bears", "Gray Ogre"]:
				put_battlefield(pid, n)
		give_hand(me, "Giant Growth")
		var ai := CountingAi.new(me, AiProfile.wizard())
		ai.set(&"reads_once", once)
		g.set_agent(me, ai)
		var mine: Array[CardInstance] = []
		var theirs: Array[CardInstance] = []
		for c in g.players[me].battlefield:
			if c.is_creature(): mine.append(c)
		for c in g.players[1 - me].battlefield:
			if c.is_creature(): theirs.append(c)
		var base := ai._build_combat_model(g, mine, theirs, mine, 1 - me)
		game.cur_forecasts = 0
		var variants := ai._study_responses(g, mine, theirs, mine, 1 - me, base)
		var texts := PackedStringArray()
		for v in variants:
			texts.append("%d %s\n%s" % [int(v["target"]), str(v["cost"]), _model_text(v["model"])])
		seen.append([texts, game.cur_forecasts, _state()])
	gut.p("five pump variants: %d lord forecasts afresh, %d with the values skipped" % [seen[0][1], seen[1][1]])
	assert_eq((seen[0][0] as PackedStringArray).size(), 5, "one variant a body")
	assert_eq(seen[1][0], seen[0][0], "the very same models, value for value")
	assert_eq(seen[1][2], seen[0][2], "the board handed back")
	assert_gt(int(seen[0][1]), 0, "the old variants forecast every lord")
	assert_eq(int(seen[1][1]), 0, "the variants forecast nothing")


func test_d_a_forecast_inside_the_ranking_asks_afresh() -> void:
	_big_green(4, 6, [])
	var me := g.active_player
	var ai := AiPlayer.new(me, AiProfile.wizard())
	g.set_agent(me, ai)
	var attackers: Array[CardInstance] = []
	var blockers: Array[CardInstance] = []
	for c in g.players[me].battlefield:
		if c.is_creature(): attackers.append(c)
	for c in g.players[1 - me].battlefield:
		if c.is_creature() and blockers.size() < 2: blockers.append(c)
	var scope: int = ai.call(&"_open_scope", ai.get(&"_through_scopes"), g)
	var first := ai._damage_through_blocks(g, attackers, blockers, 1 - me)
	var mark := g.make_mark()
	for c in attackers:
		g.continuous.add_until_eot_pump(c.id, 5, 5)
	g.recalculate()
	var grown := ai._damage_through_blocks(g, attackers, blockers, 1 - me)
	g.unmake_to(mark)
	g.end_search()
	var again := ai._damage_through_blocks(g, attackers, blockers, 1 - me)
	ai.call(&"_close_scope", ai.get(&"_through_scopes"), scope)
	gut.p("through the blocks: %d, grown on the journal %d, back %d" % [first, grown, again])
	assert_gt(grown, first, "the forecast's board is read afresh")
	assert_eq(again, first, "and the scope's own answer stands")
	assert_true((ai.get(&"_through_scopes") as Array).is_empty(), "the scope closed")


# ------------------------------------------------------------ sai-2 --

func _wide(n: int) -> void:
	_fresh(MtgGame.new(), 5)
	for pid in 2:
		for i in 6:
			put_battlefield(pid, "Forest")
			put_battlefield(pid, "Mountain")
		for i in n:
			put_battlefield(pid, BODIES[(i * 7 + pid) % BODIES.size()])
		give_hand(pid, "Giant Growth")
	g.recalculate()
	advance_to_step(Mtg.Step.UPKEEP)


func test_e_a_wide_upkeep_reads_each_pump_reach_once() -> void:
	var seen: Array = []
	for once in [false, true]:
		_wide(30)
		var t0 := Time.get_ticks_usec()
		var res := _one(once, true)
		res.append((Time.get_ticks_usec() - t0) / 1000.0)
		seen.append(res)
	var fresh: CountingAi = seen[0][2]
	var memo: CountingAi = seen[1][2]
	gut.p("upkeep, thirty a side, Giant Growth in hand: %d breath readings afresh (%.0f ms), %d once (%.0f ms)" % [
		fresh.cur_breaths, seen[0][3], memo.cur_breaths, seen[1][3]])
	assert_eq(seen[1][0], seen[0][0], "the same decision")
	assert_eq(seen[1][1], seen[0][1], "the same state")
	assert_lte(memo.cur_breaths * 10, fresh.cur_breaths, "once a creature, not once a pair")


func test_f_a_forecast_inside_a_scan_asks_afresh() -> void:
	_fresh(MtgGame.new())
	advance_to_step(Mtg.Step.MAIN1)
	var me := g.active_player
	var dragon := put_battlefield(1 - me, "Shivan Dragon")
	var mountains: Array[CardInstance] = []
	for i in 3:
		mountains.append(put_battlefield(1 - me, "Mountain"))
	var ai := AiPlayer.new(me, AiProfile.wizard())
	g.set_agent(me, ai)
	var scope: int = ai.call(&"_open_scope", ai.get(&"_reach_scopes"), g)
	var first := ai._pump_reach(g, dragon, false)
	var mark := g.make_mark()
	g._rec(mountains[0], &"tapped")
	mountains[0].tapped = true
	var tapped := ai._pump_reach(g, dragon, false)
	g.unmake_to(mark)
	g.end_search()
	var again := ai._pump_reach(g, dragon, false)
	ai.call(&"_close_scope", ai.get(&"_reach_scopes"), scope)
	assert_eq(first, Vector2i(3, 0), "three breaths behind three Mountains")
	assert_eq(tapped, Vector2i(2, 0), "a Mountain tapped on the journal: read afresh")
	assert_eq(again, first, "and the scan's own answer stands")
	assert_true((ai.get(&"_reach_scopes") as Array).is_empty(), "the scope closed")


# ------------------------------------------------------- whole duels --

func _cards(path: String) -> Array:
	return Array(DeckList.load_file("res://decks/%s.deck" % path, false, true).cards)


func _duel(spec: Array, once: bool) -> Array:
	var game := MtgGame.new()
	game.setup(_cards(spec[0]), _cards(spec[1]), "A", "B", 20, 20, int(spec[2]))
	var seats: Array[CountingAi] = [CountingAi.new(0, AiProfile.wizard()), CountingAi.new(1, AiProfile.wizard())]
	for seat in 2:
		seats[seat].set(&"reads_once", once)
		game.set_agent(seat, seats[seat])
	game.deal_opening_hands(7)
	game.start_duel(0)
	for _s in 20000:
		if game.game_over:
			break
		var acted := seats[0].act(game) != ""
		acted = seats[1].act(game) != "" or acted
		if not acted and not game.game_over:
			break
	return ["\n".join(game.log_lines), game.game_over, game.turn_number,
		seats[0].cur_exchanges + seats[1].cur_exchanges, seats[0].cur_breaths + seats[1].cur_breaths]


func test_g_seeded_duels_play_the_same_move_for_move() -> void:
	for spec in DUELS:
		var fresh := _duel(spec, false)
		var memo := _duel(spec, true)
		gut.p("%s v %s seed %d: %d turns; exchanges %d -> %d, breath readings %d -> %d" % [spec[0], spec[1], spec[2],
			int(memo[2]), int(fresh[3]), int(memo[3]), int(fresh[4]), int(memo[4])])
		assert_true(bool(fresh[1]), "the duel ends")
		assert_eq(String(memo[0]).hash(), String(fresh[0]).hash(), "the same duel log: %s" % [spec])
		assert_lte(int(memo[3]), int(fresh[3]))
		assert_lte(int(memo[4]), int(fresh[4]))
