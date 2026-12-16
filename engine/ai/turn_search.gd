extends RefCounted
## THE TURN SEARCH (AI campaign 2026-12-11, fsearch; [member
## AiProfile.turn_search_nodes]; docs/ROADMAP.md, "Phase 3 — SEARCH: a design
## note, not a start"). A bounded search of the computer's own MAIN PHASE,
## played on the real engine through the search journal
## ([method MtgGame.make_mark] / [method MtgGame.unmake_to]) — never on a copy
## of the game.
##
## WHAT IT DECIDES. Which of the casts the ranking would make
## ([method AiPlayer._try_cast_best]) — or the activation [method
## AiPlayer._try_activate] would make — comes FIRST, and so, under a mana
## budget, which ones are made at all and in what order. It does not decide
## WHETHER to cast: every move it tries is one the ranking already let through
## all of its gates (a second legend, the rent, a held instant's reserve, the
## counter kept open ...), and the heuristic's own pick is always the first
## move tried. ONE exception, and it is what a main phase is for before a
## combat: in the FIRST main phase a removal instant the ranking holds for
## their turn is tried NOW at the creatures that could block ([method
## _release_moves]) — credited back what it would do on its own later, so it
## is cast now only for the attack it opens. Where the ranking would cast
## nothing and there is no such instant, nothing is searched.
##
## HOW. At the root, and again one move deeper while the budget lasts, each
## candidate is PLAYED: the cast is announced, paid by the pilot's own tap
## plan and resolved with both seats passing ([method _settle]); then the
## pilot's own heuristic plays out the rest of the main phase from there (a
## ROLLOUT, [method _rollout]: its next cast, else its next activation, up to
## [constant ROLLOUT_CAP]). The position the line ends in is the LEAF
## ([method _leaf]): [method Evaluator.position_score] — the board as the
## engine actually left it, not as the ranking's readings guessed it — plus,
## in the FIRST main phase, the value of the attack the combat study
## ([AiCombatStudy], the declaration's own model) finds on that board, its
## crack-back included. The move whose best line ends highest is played; the
## heuristic's own pick stands unless another line beats it by
## [constant MARGIN].
##
## THE OPPONENT PASSES. The search asks what OUR main phase does, not what
## they would answer it with: their seat passes priority, and any question
## our spells put to them is answered by a plain [DecisionAgent] (the public
## default), never by their own pilot, which would read their hand.
##
## FAIR PLAY (docs/fair-play.md, CONTRIBUTING.md rule 8):
##  * a card the line DRAWS (or tutors, or finds on the library) is never
##    played by it — only the cards in our hand or otherwise playable at the
##    root ([member Walk.allowed]); the hook ([method steer]) keeps the
##    rollout's casts to them, and the land drop is not part of a line;
##  * the leaf reads the battlefield, life totals and hand SIZES only;
##  * a line that was SHOWN a hidden card ([member MtgGame._probe_reveals]:
##    Word of Command's look at their hand) is dropped, and when it is the
##    pick's own line the search stands down;
##  * so is a line that MOVED a hidden card where the seat can see it
##    ([method _shown], the bug campaign of 2026-12-16, hai-1): their hand
##    discarded (Mind Twist, and the rollout's Animate Dead raised the best
##    of it), their library milled, a face-down creature of theirs turned up
##    (damage turns an Illusionary Mask creature face up first), a card of
##    our library in a graveyard. Our own draws stay in a line (the drawn
##    card is never played by it, the leaf reads hand sizes), and so does a
##    card our own search puts onto the battlefield (Untamed Wilds): a search
##    reads the deck's contents, which are ours, never the library's order.
##    The check runs after every move, so a tainted line stops where it is;
##  * THE RANDOM STREAM: the search runs on a stream of its own, seeded from
##    public facts ([method _public_seed]), so a coin flip or a random
##    discard inside a line is never the real game's next roll. The journal
##    puts the real stream back ([method UndoLog.mark] records it).
##
## THE BUDGET IS A COUNT; THE CLOCK IS ONLY A FUSE. A node is one engine
## action made on the journal — a forced move or a rollout's action — with
## the stack settled behind it. The count decides how much is searched, so a
## seeded duel replays the same search on any machine. A started rollout runs
## to its end ([constant ROLLOUT_CAP] actions at most), so the count can
## overshoot by one rollout.
##
## THE WORK IS COUNTED TOO, and it is what bounds a wide board (robustness
## campaign 2026-12-16, rthreads-1). A node's cost is not fixed: every
## node asks the pilot's own ranking, and what one ranking costs grows with
## the cards in our hand and, roughly as the cube, with the creatures on the
## table — 14 ms with four creatures a side, half a second with forty. So
## before each call into the pilot (a capture, a forced move, a rollout's
## cast or activation) and each leaf's combat study the search charges that
## step's WORK ([method _call_work], [method _study_work]: read from the
## board as it stands and our own hand's size — public facts and ours), and
## a step that would take the total past [constant WORK_CAP] is not made:
## the search is CUT and ABANDONED, and the heuristic plays as if there had
## been none. Counted in work, not time, the cut falls at the same step on
## every machine and under any load (the 0.5 s clock it replaces blew under
## a Deck Lab run's own threads, so the same seed played differently with
## `--jobs`); sized from the shipped and pack decks' worst searches, it cuts
## none of them; a search it ends has spent at most about 0.7 s of the
## owner's desk, and a board on which even the smallest search would pass it
## (twenty-five creatures a side under a hand of seven, thirty under a hand
## of two) is not searched at all.
## [constant TIME_CAP_USEC] stays only as an emergency fuse for a board the
## work misjudges, far beyond anything the cap lets through; both are counted
## in the stats (`cut`, `blown`). An X SWEEPER in our hand is one such board
## no longer (smoothness campaign 2026-12-16, sai-4): a call that ranks the
## casts is charged its share too ([method _sweep_work]), so an Earthquake
## and a Hurricane beside a Giant Growth are cut by the count at eight
## creatures a side, where they blew the fuse on the owner's desk and
## finished or not by machine.
##
## THE PILOT'S OWN STATE goes back too. A rollout drives the pilot's own
## ranking, which keeps memos on the [AiPlayer] (the refusal memo, the action
## planner's cached line, the pump split) and on its metadata (helper files'
## plans). Every node records the pilot whole ([method
## UndoLog.record_object]) and its metadata is put back after every line
## ([method _metas]).
##
## LIMITS, written down so nobody mistakes them for bugs:
##  * one main phase: the land drop, the loop runner, the life-for-mana win
##    and the Lion's Eye stay the heuristic's and come before the search;
##  * no STOP move: the ranking decides whether a card is worth casting (a
##    leaf that prices a hand card at 1.5 would hold every Stone Rain);
##  * a loop piece the combo catalogue picked is not searched: its worth is
##    the loop's later rounds, which one main phase cannot see;
##  * the targets, X and payment row are the ranking's own for each card
##    (a released instant's aim excepted);
##  * the leaf sees no LATENT worth: an Ankh of Mishra the ranking ties with
##    an Atog, a Wheel of Fortune it rates above a Gray Ogre — the body wins
##    (their tests pin those readings with the search off);
##  * an until-end-of-turn pump cast in a main phase is counted at its pumped
##    size by the leaf;
##  * the attack term is the study's flat model, with no pump responses.

## Candidates tried at the root (the heuristic's pick and the next best).
const BRANCH_ROOT := 4
## Candidates tried one move deeper, after each root move.
const BRANCH_DEEP := 3
## How deep the forced moves go before the rollout takes over.
const DEPTH := 2
## The most actions one rollout makes after its forced moves.
const ROLLOUT_CAP := 8
## The most priority passes one settle makes.
const SETTLE_CAP := 40
## How much better (in position points) another line must end than the
## heuristic's own pick for the search to play it instead.
const MARGIN := 0.5
## A line that wins the game (lost: its negative).
const WIN := 10000.0
## The combat study's leaf budget for the attack term.
const ATTACK_NODES := 200
## PRE-COMBAT REMOVAL: in the first main phase a removal instant the
## ranking HOLDS for their turn is tried now as well, on the best few of
## their untapped creatures ([constant RELEASE_TARGETS] each, at most
## [constant RELEASE_MOVES] moves) — see [method _release_moves].
const RELEASE_TARGETS := 3
const RELEASE_MOVES := 4
## A release gives up the instant's flexibility on their turn, which no
## leaf prices: it must beat the line that holds it by this much.
const RELEASE_MARGIN := 1.0
## The emergency fuse (microseconds of one search) — see the class doc.
## Was the 0.5 s budget itself until the work cap (robustness campaign
## 2026-12-16, rthreads-1); now far beyond what [constant WORK_CAP] lets a
## search spend, so it blows only on a board the work misjudges.
const TIME_CAP_USEC := 5000000
## THE WORK CAP (robustness campaign 2026-12-16, rthreads-1): the most work
## one search may spend, in the units of [method _call_work] — see the class
## doc. Measured: the heaviest search of 1,700 in Wizard v Wizard games of
## every bundled deck folder (all packs on) spent 622 (The Deck, 48 nodes,
## 0.3 s); a unit is at most about 1 ms of the owner's desk, so a search the
## cap ends has spent at most about 0.7 s.
const WORK_CAP := 700.0
## The table's creature count at which a pilot call costs twice what it
## costs on an empty table ([method _call_work]).
const WORK_WIDTH := 20.0
## THE X SWEEPER'S SHARE (smoothness campaign 2026-12-16, sai-4; [method
## _sweep_work]): the work of one X the ranking sizes a sweeper at, per ten
## creatures on the table, and the share of one studied exchange it asks.
const SWEEP_STEP_WORK := 0.4
const SWEEP_READ_WORK := 0.08
## The pilot calls of the smallest search that compares two moves: the
## root's capture, then two lines of a move and a rollout's two calls. A
## board on which even that would pass [constant WORK_CAP] is not searched
## at all ([method choose]).
const SMALLEST_SEARCH := 7.0
## The pilot's metadata key for the search's running totals.
const STATS := &"turn_search_stats"
const CARD_COMBOS := preload("res://engine/ai/card_combos.gd")


## One search's state: nothing about it is static (the computer thinks on a
## thread of its own, and the Deck Lab runs several games at once).
class Walk extends RefCounted:
	var ai: AiPlayer
	var pid := 0
	var budget := 0
	var nodes := 0
	var branches := 0
	var deadline := 0
	var blown := false
	## The work spent so far, the most it may spend, and whether a step
	## was refused for it ([method _afford]).
	var work := 0.0
	var work_cap := WORK_CAP
	var cut := false
	var main1 := false
	## [member MtgGame._probe_reveals] at the root, and whether the line being
	## scored has been shown a hidden card since ([method _leaf]).
	var reveals_root := 0
	var tainted := false
	## Card ids the line may play: our hand and our playable cards at the root.
	var allowed: Dictionary = {}
	## The cards hidden from us at the root ([method _hidden_at]): id ->
	## true for a card of our own library (a draw or a fetch of it is ours
	## to see), false for any other (their hand and library, a face-down
	## card of theirs).
	var hidden: Dictionary = {}
	## The cards of our library this line has drawn ([method _shown]): one
	## of them on the battlefield later is no fetch. Journaled with the line.
	var drawn: Dictionary = {}
	## The pilot's metadata at the root, put back after every line.
	var metas: Dictionary = {}

	func spent() -> bool:
		return nodes >= budget or cut or blown

	## The search was stopped for good (the work cap or the fuse): every
	## loop unwinds and the heuristic plays.
	func stopped() -> bool:
		return cut or blown


## THE HOOK IN [method AiPlayer._main_phase_action]: search and play the
## move the search chose; "" when the search is off, has nothing to choose
## between, or agrees with the heuristic — which then plays as it always has.
static func main_action(g: MtgGame, ai: AiPlayer) -> String:
	if ai.profile.turn_search_nodes <= 0 or not ai._turn_steer.is_empty() \
			or g.undo_log != null or g.game_over:
		return ""
	var found := choose(g, ai)
	var move: Dictionary = found.get("move", {})
	if move.is_empty():
		return ""
	return _play(g, ai, move)


## Run the search from the position [param g] is in (our main phase, the
## stack empty) and leave the game exactly as it found it. Returns
## `{"move": the move to play instead of the heuristic's pick, or {} to let
## the pick stand, "nodes", "branches", "usec", "blown", "values", "work",
## "cut"}`.
static func choose(g: MtgGame, ai: AiPlayer) -> Dictionary:
	var started := Time.get_ticks_usec()
	var walk := Walk.new()
	walk.ai = ai
	walk.pid = ai.pid
	walk.budget = ai.profile.turn_search_nodes
	walk.deadline = started + TIME_CAP_USEC
	walk.main1 = g.current_step() == Mtg.Step.MAIN1
	for card in g.players[ai.pid].hand:
		walk.allowed[card.id] = true
	for card in g.playable_cards(ai.pid):
		walk.allowed[card.id] = true
	walk.hidden = _hidden_at(g, ai.pid)
	walk.metas = _metas(ai)
	var foe := g.opponent_of(ai.pid)
	var theirs: DecisionAgent = g.agents[foe]
	var root := g.make_mark()
	g.undo_log.record_object(ai)
	g.rng.state = _public_seed(g, ai.pid)
	g.agents[foe] = DecisionAgent.new()
	walk.reveals_root = g._probe_reveals
	var result := {"move": {}, "values": []}
	# A BOARD TOO WIDE TO SEARCH (rthreads-1): even the smallest search
	# would pass the cap, so it is cut before its first step rather than
	# after a capture that alone costs half a second (forty creatures a
	# side under a full hand).
	if _call_work(g, walk) * SMALLEST_SEARCH > walk.work_cap:
		walk.cut = true
	var moves := _moves(g, walk, true)
	var seen_hidden := false
	if moves.size() >= 2:
		var values: Array = []
		for move in moves:
			if walk.branches > 0 and walk.spent():
				break
			walk.tainted = false
			var value := _value_of(g, walk, move, DEPTH)
			# A LINE THAT WAS SHOWN A HIDDEN CARD is no line (docs/fair-play.md):
			# its score would hang on their hand or a library. Another move's
			# is dropped; the pick's own drops the search — the ranking decided
			# it from what the table knows.
			if walk.tainted:
				if values.is_empty():
					seen_hidden = true
					break
				value = -INF
			# A RELEASED instant is credited back what it does on its own: the
			# line that holds it still casts it on their turn, so what a
			# release must buy is what casting it NOW adds — the attack. Never
			# less than nothing: a Bolt that kills nothing alone is not cast
			# later either, and the card it spends now is a real cost (with a
			# negative credit a Bolt-then-Fireball chain looked a card better
			# than the same chain Fireball-first).
			if String(move["kind"]) == "release" and value > -INF:
				value -= maxf(_standalone(g, walk, move), 0.0)
			values.append(value)
		result["values"] = values
		if not walk.stopped() and not seen_hidden and not values.is_empty():
			var best := 0
			for i in values.size():
				if float(values[i]) > float(values[best]) + 0.000001:
					best = i
			var margin := RELEASE_MARGIN if String(moves[best]["kind"]) == "release" else MARGIN
			if best != 0 and float(values[best]) > float(values[0]) + margin:
				result["move"] = moves[best]
	g.agents[foe] = theirs
	g.unmake_to(root)
	g.end_search()
	_restore_metas(ai, walk.metas)
	if walk.stopped():
		result["move"] = {}
	result["nodes"] = walk.nodes
	result["branches"] = walk.branches
	result["usec"] = Time.get_ticks_usec() - started
	result["blown"] = walk.blown
	result["work"] = walk.work
	result["cut"] = walk.cut
	_count(ai, result, moves.size() >= 2)
	return result


## The moves worth trying at this node: the ranking's own pick first, then
## its next best casts by value (one per card, X and row), then — at the
## root — the activation the pilot would make. Captured through the hook
## ([method steer]) with the journal on, so the ranking changes nothing.
static func _moves(g: MtgGame, walk: Walk, root: bool) -> Array:
	var ai := walk.ai
	var out: Array = []
	if not _afford(walk, _call_work(g, walk)):
		return []
	var mark := g.make_mark()
	g.undo_log.record_object(ai)
	ai._turn_steer = {"capture": true, "allowed": walk.allowed}
	ai._try_cast_best(g)
	var captured: Dictionary = ai._turn_steer
	g.unmake_to(mark)
	var pick: Dictionary = captured.get("pick", {})
	var ranked: Array = captured.get("ranked", [])
	var kept: Dictionary = captured.get("kept", {})   # what its forced moves read back (sai-3)
	# A PIECE OF A LOOP the catalogue chose (card_combos.gd `spell_choice`)
	# stands: what it is worth is the rounds the loop will run, which no
	# leaf of one main phase sees — a Heartstone beside a Sliver Queen and an
	# Altar scores below a Hill Giant there.
	if not pick.is_empty() and ai.profile.plays_combos \
			and CARD_COMBOS.spell_choice(g, ai, pick["card"]) != null:
		return []
	var seen: Dictionary = {}
	if not pick.is_empty():
		# The pick's own ranking value is its entry's (the action planner may
		# have picked other than the top of the ranking).
		pick = pick.duplicate()
		for entry in ranked:
			if (entry["card"] as CardInstance).id == (pick["card"] as CardInstance).id:
				pick["value"] = entry["value"]
				break
		out.append(_cast_move(pick, kept))
		seen[_signature(pick)] = true
	ranked = ranked.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["value"]) > float(b["value"]))
	var width := BRANCH_ROOT if root else BRANCH_DEEP
	for entry in ranked:
		if out.size() >= width:
			break
		var sig := _signature(entry)
		if seen.has(sig):
			continue
		seen[sig] = true
		out.append(_cast_move(entry, kept))
	# THE HEURISTIC'S OWN LINE comes first: its pick, or — with nothing to
	# cast but a removal to release — its own continuation ("none").
	if root and out.is_empty():
		out = [{"kind": "none", "card": ""}]
		out.append_array(_release_moves(g, walk))
		return out if out.size() >= 2 else []
	if root:
		out.append_array(_release_moves(g, walk))
	if root and not out.is_empty() and _afford(walk, _call_work(g, walk, false)):
		var probe := g.make_mark()
		g.undo_log.record_object(ai)
		var activated := ai._try_activate(g)
		g.unmake_to(probe)
		_restore_metas(ai, walk.metas)
		if activated != "":
			out.append({"kind": "activate", "card": activated})
	return out


## PRE-COMBAT REMOVAL (first main phase only, and only for a pilot that
## holds its instants): each removal instant the ranking holds for their
## turn — one target, at a creature — tried now at the best few of their
## UNTAPPED creatures (a tapped one blocks nothing), the ranking's own aim
## first. Its X and row are the ranking's, read with the hold lifted
## ([method releases]).
static func _release_moves(g: MtgGame, walk: Walk) -> Array:
	var ai := walk.ai
	var out: Array = []
	if not walk.main1 or not ai.profile.holds_instants:
		return out
	var foe := g.opponent_of(walk.pid)
	var names: Dictionary = {}
	for card in g.players[walk.pid].hand:
		if out.size() >= RELEASE_MOVES:
			break
		if not walk.allowed.has(card.id) or names.has(card.data.card_name) \
				or not card.is_type(Mtg.CardType.INSTANT) or card.data.spell_effects.is_empty():
			continue
		var intent := EffectIntent.read(card.data.spell_effects, card.data.card_name)
		if intent.target_spec == null or not intent.answers_creatures() \
				or not ai._is_held_instant(card, intent) \
				or (intent.target_spec.kind != TargetSpec.Kind.ANY
					and intent.target_spec.kind != TargetSpec.Kind.CREATURE):
			continue
		names[card.data.card_name] = true
		if not _afford(walk, _call_work(g, walk)):
			break
		var mark := g.make_mark()
		g.undo_log.record_object(ai)
		ai._turn_steer = {"capture": true, "allowed": walk.allowed, "release": {card.id: true}}
		ai._try_cast_best(g)
		var captured: Dictionary = ai._turn_steer
		g.unmake_to(mark)
		var entry: Dictionary = {}
		for ranked in captured.get("ranked", []):
			if (ranked["card"] as CardInstance).id == card.id:
				entry = ranked
				break
		if entry.is_empty() or (entry["targets"] as Array).size() != 1:
			continue
		var bodies: Array[CardInstance] = []
		for ref in g.legal_targets_at(intent.target_spec, card, int(entry["x"])):
			var inst := g.find_instance(ref.instance_id) if not ref.is_player else null
			if inst != null and inst.controller_id == foe and inst.is_creature() and not inst.tapped:
				bodies.append(inst)
		var profile := ai.profile
		bodies.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
			return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
		var own: TargetRef = (entry["targets"] as Array)[0]
		var aims: Array = []
		for inst in bodies:
			if not own.is_player and own.instance_id == inst.id:
				aims.push_front(inst.id)
			elif aims.size() < RELEASE_TARGETS:
				aims.append(inst.id)
		for id in aims.slice(0, RELEASE_TARGETS):
			if out.size() >= RELEASE_MOVES:
				break
			out.append({"kind": "release", "id": card.id, "card": card.data.card_name,
				"x": int(entry["x"]), "mode": int(entry["mode"]),
				"targets": [TargetRef.card(g.find_instance(int(id)))],
				"value": float(entry.get("value", 0.0)), "kept": captured.get("kept", {})})
	return out


## Is [param inst] a held instant the search has lifted the hold on — the
## gate in [method AiPlayer._try_cast_best] asks this.
static func releases(ai: AiPlayer, inst: CardInstance) -> bool:
	if ai._turn_steer.is_empty():
		return false
	var held: Variant = ai._turn_steer.get("release")
	return held is Dictionary and (held as Dictionary).has(inst.id)


## What [param move] alone does to the position (no rollout, no attack):
## the credit a released instant is given back, when it is a gain
## ([method choose]).
static func _standalone(g: MtgGame, walk: Walk, move: Dictionary) -> float:
	var mark := g.make_mark()
	g.undo_log.record_object(walk.ai)
	var before := Evaluator.position_score(g, walk.pid, walk.ai.profile)
	var after := before
	var was_tainted := walk.tainted
	if _make(g, walk, move) and not walk.tainted:
		after = Evaluator.position_score(g, walk.pid, walk.ai.profile)
	walk.tainted = was_tainted
	g.unmake_to(mark)
	_restore_metas(walk.ai, walk.metas)
	return after - before


static func _cast_move(entry: Dictionary, kept: Dictionary = {}) -> Dictionary:
	var card: CardInstance = entry["card"]
	return {"kind": "cast", "id": card.id, "card": card.data.card_name,
		"x": int(entry["x"]), "mode": int(entry["mode"]), "targets": entry["targets"],
		"value": float(entry.get("value", 0.0)), "kept": kept}


## Two casts of the same name, X, row and targets are the same move.
static func _signature(entry: Dictionary) -> String:
	var card: CardInstance = entry["card"]
	var aims := PackedStringArray()
	for t in entry["targets"]:
		var ref: TargetRef = t
		aims.append("p%d" % ref.player_id if ref.is_player else "c%d" % ref.instance_id)
	return "%s|%d|%d|%s" % [card.data.card_name, int(entry["x"]), int(entry["mode"]),
		",".join(aims)]


## The best leaf a line that starts with [param move] reaches: the move
## played, then (with [param depth] left and the budget not spent) each
## next move tried in turn, else the rollout. -INF when the move could not
## be made. The game is left as it was.
static func _value_of(g: MtgGame, walk: Walk, move: Dictionary, depth: int) -> float:
	var mark := g.make_mark()
	g.undo_log.record_object(walk.ai)
	walk.branches += 1
	var value := -INF
	# A move that made a hidden card public ([method _shown], in [method
	# _make]) ends its line: nothing is played on from what it showed.
	if _make(g, walk, move) and not walk.tainted:
		if depth > 1 and _our_main(g, walk.pid):
			var replies := _moves(g, walk, false)
			if replies.size() >= 2:
				for reply in replies:
					if walk.spent() or walk.tainted:
						break
					value = maxf(value, _value_of(g, walk, reply, depth - 1))
		if value == -INF and not walk.tainted and not walk.stopped():
			_rollout(g, walk)
			value = _leaf(g, walk)
	g.unmake_to(mark)
	_restore_metas(walk.ai, walk.metas)
	return value


## Make [param move] on the journal and settle the stack behind it.
static func _make(g: MtgGame, walk: Walk, move: Dictionary) -> bool:
	var ai := walk.ai
	if String(move["kind"]) != "none" \
			and not _afford(walk, _call_work(g, walk, String(move["kind"]) != "activate")):
		return false
	walk.nodes += 1
	var did := ""
	match String(move["kind"]):
		"none":
			ai._turn_steer = {"allowed": walk.allowed}
			return true
		"activate":
			ai._turn_steer = {"allowed": walk.allowed}
			did = ai._try_activate(g)
		"release":
			ai._turn_steer = {"force": move, "allowed": walk.allowed,
				"release": {int(move["id"]): true}, "kept": move.get("kept", {})}
			did = ai._try_cast_best(g)
		_:
			ai._turn_steer = {"force": move, "allowed": walk.allowed, "kept": move.get("kept", {})}
			did = ai._try_cast_best(g)
	ai._turn_steer = {"allowed": walk.allowed}
	if did == "":
		return false
	_settle(g)
	_shown(g, walk)
	return true


## The pilot's own heuristic plays on: its next cast (kept to the cards the
## root could see), else its next activation, until it has nothing to do,
## the main phase is no longer ours with an empty stack, or the cap.
static func _rollout(g: MtgGame, walk: Walk) -> void:
	var ai := walk.ai
	for _i in ROLLOUT_CAP:
		if g.game_over or not _our_main(g, walk.pid):
			return
		ai._turn_steer = {"allowed": walk.allowed}
		if not _afford(walk, _call_work(g, walk)):
			return
		var did := ai._try_cast_best(g)
		if did == "":
			if not _afford(walk, _call_work(g, walk, false)):
				return
			did = ai._try_activate(g)
		if did == "":
			return
		walk.nodes += 1
		_settle(g)
		if _shown(g, walk):
			return


## Both seats pass until the stack is empty (the opponent never answers in a
## search: see the class doc).
static func _settle(g: MtgGame) -> void:
	var guard := 0
	while not g.stack.is_empty() and not g.game_over and guard < SETTLE_CAP:
		if g.pass_priority(g.priority_player) != "":
			return
		guard += 1


## THE WORK CAP (robustness campaign 2026-12-16, rthreads-1): may the
## search take a step that costs [param work]? Charged when it may; when it
## would pass [member Walk.work_cap] the search is CUT — the same step on
## every machine — and every later step is refused. The emergency fuse
## ([constant TIME_CAP_USEC]) is read here too, so a board the work
## misjudges still stops between two steps.
static func _afford(walk: Walk, work: float) -> bool:
	if walk.stopped():
		return false
	if walk.work + work > walk.work_cap:
		walk.cut = true
		return false
	if Time.get_ticks_usec() > walk.deadline:
		walk.blown = true
		return false
	walk.work += work
	return true


## What one call into the pilot (its ranking's capture, a forced cast, a
## rollout's cast or activation) costs on the board as it stands: two units
## and one per card in our hand, times one plus the cube of the creatures on
## the table over [constant WORK_WIDTH] — what the ranking's cost was
## measured to follow (14 / 21 / 59 / 210 ms with 4 / 10 / 20 / 30
## creatures a side under a hand of seven; 3 / 4 / 6 / 11 ms under one
## Fireball). Over the searches of real games and of boards up to twenty
## creatures a side a unit came to 0.1–1.0 ms of the owner's desk. Our hand
## is ours to read; the creatures are on the table. A call that may cast
## ([param casts]; an activation may not) adds an X sweeper's share
## ([method _sweep_work]).
static func _call_work(g: MtgGame, walk: Walk, casts := true) -> float:
	var creatures := 0
	for p in g.players:
		for card in p.battlefield:
			if card.is_creature():
				creatures += 1
	var wide := float(creatures) / WORK_WIDTH
	var work := (2.0 + g.players[walk.pid].hand.size()) * (1.0 + wide * wide * wide)
	if casts:
		work += _sweep_work(g, walk)
	return work


## THE X SWEEPER'S SHARE of a call that ranks the casts (smoothness campaign
## 2026-12-16, sai-4). The ranking sizes an X sweeper in our hand at every X
## the mana pays ([method AiPlayer._size_and_aim], [method
## AiPlayer._sweep_value]: a pass over the table for each), and each X that
## kills another set of bodies asks their next attack afresh ([method
## AiPlayer._sweep_relief]): a studied exchange of combat models ([method
## _study_work]), and one more model for each of our untapped creatures (at
## most six) that a pump instant in hand could grow ([method
## AiPlayer._study_responses]); the board as it stands is asked once. Read
## from our hand, our untapped mana and the table — the toughnesses left on
## the creatures each sweeper hits that its X could reach — never from their
## hand. Measured with the pilot's readings once ([member
## AiPlayer.reads_once]): a unit came to 0.4–1.0 ms of the owner's desk on
## the hunter's boards (three to twelve creatures a side, one or two X
## sweepers, with and without a Giant Growth), where the old count alone said
## 1.3–3.9 ms; the searches of the sweeper decks' Wizard games stay far below
## [constant WORK_CAP]. 0 with no X sweeper in hand.
static func _sweep_work(g: MtgGame, walk: Walk) -> float:
	var me: MtgPlayer = g.players[walk.pid]
	var sweepers: Array = []
	var pump := false
	for card in me.hand:
		for effect in card.data.spell_effects:
			if effect is DamageAllEffect and (effect as DamageAllEffect).use_x:
				sweepers.append([card, effect])
		if card.is_type(Mtg.CardType.INSTANT) and card.data.spell_effects.size() == 1 \
				and card.data.spell_effects[0] is PumpEffect \
				and not (card.data.spell_effects[0] as PumpEffect).self_mode \
				and (card.data.spell_effects[0] as PumpEffect).toughness > 0:
			pump = true   # [method AiPlayer._find_pump_instant]'s shape
	if sweepers.is_empty():
		return 0.0
	var creatures := 0
	var mine := 0
	var theirs := 0
	for p in g.players:
		for card in p.battlefield:
			if not card.is_creature():
				continue
			creatures += 1
			if p.id != walk.pid:
				theirs += 1
			elif not card.tapped:
				mine += 1
	var mana := me.mana_pool.total()
	for card in me.battlefield:
		if not card.tapped and not card.cur_mana_abilities.is_empty() \
				and not (card.is_creature() and card.summoning_sick):
			mana += 1
	var steps := 0
	var reads := 1
	for pair in sweepers:
		var effect: DamageAllEffect = pair[1]
		var reach := mana - (pair[0] as CardInstance).data.cost.mana_value()
		if reach <= 0:
			continue
		steps += reach
		var lefts: Dictionary = {}
		for p in g.players:
			for card in p.battlefield:
				if not card.is_creature() \
						or (effect.creature_filter.is_valid() and not bool(effect.creature_filter.call(card))):
					continue
				var left := card.cur_toughness - card.damage
				if left >= 1 and left <= reach:
					lefts[left] = true
		reads += lefts.size()
	var work := SWEEP_STEP_WORK * float(steps) * (1.0 + float(creatures) / 10.0)
	# The study reads at most twelve a side ([method AiPlayer._study_supported]);
	# past it an exchange is a plain matching.
	if steps > 0 and mine <= 12 and theirs <= 12:
		work += SWEEP_READ_WORK * float(reads) * _study_work(mine, theirs) \
			* (1.0 + (float(mini(mine, 6)) if pump else 0.0))
	return work


## What the leaf's combat study ([method _attack_value]) costs: it pairs
## our untapped creatures with theirs (at most twelve a side, [method
## AiPlayer._study_supported]) — 0.4 / 6 / 33 ms at 2 / 6 / 12 a side.
static func _study_work(mine: int, theirs: int) -> float:
	return 1.0 + float(mine * theirs) / 4.0


static func _our_main(g: MtgGame, pid: int) -> bool:
	return not g.game_over and g.active_player == pid and Mtg.is_main_step(g.current_step()) \
		and g.stack.is_empty() and g.priority_player == pid \
		and not g.awaiting_attackers and not g.awaiting_blockers


## Where the line ended, from our seat: a won game, a lost one, else the
## position as the evaluator scores it, plus the first main phase's attack.
static func _leaf(g: MtgGame, walk: Walk) -> float:
	if _shown(g, walk):
		return -INF   # not scored: [method choose] drops the line
	if walk.stopped():
		return -INF   # not scored: the search is abandoned
	if g.game_over:
		if g.is_draw:
			return 0.0
		return WIN if g.winner == walk.pid else -WIN
	var value := Evaluator.position_score(g, walk.pid, walk.ai.profile)
	if walk.main1:
		value += _attack_value(g, walk)
	return value


## THE CARDS HIDDEN FROM [param pid] (bug campaign 2026-12-16, hai-1): id
## -> true for a card of its own library, false for any other — the other
## seat's library and its hand (a card revealed there excepted), every
## face-down permanent the seat does not control, every face-down card in
## exile it may not look at. A library's top that is public already (a
## Lantern's reveal, [method MtgGame.revealed_top_card]) is no secret.
static func _hidden_at(g: MtgGame, pid: int) -> Dictionary:
	var out: Dictionary = {}
	for p in g.players:
		var top := g.revealed_top_card(p.id)
		for card in p.library:
			if card != top:
				out[card.id] = p.id == pid
		if p.id != pid and not p.hand_revealed:
			for card in p.hand:
				if not card.revealed_in_hand:
					out[card.id] = false
		for card in p.battlefield:
			if card.face_down and card.controller_id != pid:
				out[card.id] = false
		for card in p.exile:
			if card.face_down and card.exile_visible_to != pid:
				out[card.id] = false
	return out


## HAS THE LINE MADE A HIDDEN CARD PUBLIC? (bug campaign 2026-12-16, hai-1.)
## True, and the line tainted, once it was shown one ([member
## MtgGame._probe_reveals]) or a card hidden at the root ([member
## Walk.hidden]) stands where the seat can see it: in a graveyard, exile
## face up, the ante, on the stack, face up (or ours) on the battlefield,
## in our hand, in their hand revealed, on a library's public top. A card of
## our own library may be DRAWN (it is never played by the line, [member
## Walk.allowed]) and may be put onto the battlefield by a search of ours
## (a search reads our deck's contents, never the order); drawn first and
## then anywhere public, it taints. Asked after every move: a tainted line
## is played no further.
static func _shown(g: MtgGame, walk: Walk) -> bool:
	if walk.tainted:
		return true
	if g._probe_reveals != walk.reveals_root:
		walk.tainted = true
		return true
	if walk.hidden.is_empty():
		return false
	var hidden := walk.hidden
	for p in g.players:
		var ours: bool = p.id == walk.pid
		for card in p.hand:
			if not hidden.has(card.id):
				continue
			if ours and bool(hidden[card.id]):
				_note_drawn(g, walk, card.id)   # our draw: ours to see
			elif ours or p.hand_revealed or card.revealed_in_hand:
				walk.tainted = true
				return true
		for card in p.battlefield:
			if not hidden.has(card.id) or (card.face_down and card.controller_id != walk.pid):
				continue
			if bool(hidden[card.id]) and not walk.drawn.has(card.id):
				continue   # fetched from our library: the deck's contents, ours
			walk.tainted = true
			return true
		for card in p.exile:
			if hidden.has(card.id) and not (card.face_down and card.exile_visible_to != walk.pid):
				walk.tainted = true
				return true
		for card in p.graveyard:
			if hidden.has(card.id):
				walk.tainted = true
				return true
		for card in p.ante:
			if hidden.has(card.id):
				walk.tainted = true
				return true
		var top := g.revealed_top_card(p.id)
		if top != null and hidden.has(top.id):
			walk.tainted = true
			return true
	for item in g.stack:
		if item.card != null and hidden.has(item.card.id):
			walk.tainted = true
			return true
	return false


## Note card [param id] of our library as drawn in this line — on the
## journal, so the next line starts without it.
static func _note_drawn(g: MtgGame, walk: Walk, id: int) -> void:
	if walk.drawn.has(id):
		return
	if g.undo_log != null:
		g.undo_log.record(walk, &"drawn", walk.drawn)
	walk.drawn[id] = true


## The value of the attack the combat study finds on this board — the
## declaration's own model ([method AiPlayer._build_combat_model]) with a
## small budget and no pump responses; 0 when there is nothing to attack
## with or the board is one the study leaves to the specialised policy. A
## lethal attack is worth half a won game.
static func _attack_value(g: MtgGame, walk: Walk) -> float:
	var ai := walk.ai
	var defender := g.opponent_of(walk.pid)
	var candidates := ai._attack_candidates(g, defender)
	if candidates.is_empty():
		return 0.0
	var mine: Array[CardInstance] = []
	var theirs: Array[CardInstance] = []
	for card in g.players[walk.pid].battlefield:
		if card.is_creature() and not card.tapped:
			mine.append(card)
	for card in g.players[defender].battlefield:
		if card.is_creature():
			theirs.append(card)
	if not ai._study_supported(g, mine, theirs, defender):
		return 0.0
	if not _afford(walk, _study_work(mine.size(), theirs.size())):
		return 0.0
	var model := ai._build_combat_model(g, mine, theirs, candidates, defender)
	var study := AiCombatStudy.new(model)
	study.budget = ATTACK_NODES
	study.chump_threshold = ai.profile.chump_threshold
	var reach := 0
	for i in model.size_theirs():
		if model.d_can_attack[i] != 0:
			reach += model.d_pow[i]
	study.counterattack = reach >= model.my_life - ai.profile.crack_back_margin
	study.several = ai.profile.reads_several_blocks
	var mask := study.best_attack()
	if mask == 0:
		return 0.0
	var value := float(study.blocks(mask)["value"])
	if value >= CombatSearch.LOSS * 0.5:
		return WIN * 0.5
	if value <= -CombatSearch.LOSS * 0.5:
		return -WIN * 0.5
	return maxf(value, 0.0)


## Play [param move] for real, through the same hook.
static func _play(g: MtgGame, ai: AiPlayer, move: Dictionary) -> String:
	if String(move["kind"]) == "activate":
		return ai._try_activate(g)
	if String(move["kind"]) == "none":
		return ""
	ai._turn_steer = {"force": move}
	if String(move["kind"]) == "release":
		ai._turn_steer["release"] = {int(move["id"]): true}
	var did := ai._try_cast_best(g)
	ai._turn_steer = {}
	return did


## THE HOOK IN [method AiPlayer._try_cast_best], after the ranking and the
## action planner have made their pick ([param pick]: `card`, `x`, `mode`,
## `targets`) out of [param ranked]. Returns the cast to make, `{}` for none:
##  * capturing ([method _moves]): the ranking and the pick are written into
##    the pilot's steer and nothing is cast;
##  * forced ([method _make], [method _play]): the ranked entry of the move's
##    card, X and row, at the move's targets;
##  * otherwise (a rollout): the pick, unless the line may not play its card
##    (drawn during the line), then the best ranked card it may.
static func steer(ai: AiPlayer, ranked: Array, pick: Dictionary) -> Dictionary:
	var s: Dictionary = ai._turn_steer
	var allowed: Dictionary = s.get("allowed", {})
	var may := func(entry: Dictionary) -> bool:
		return allowed.is_empty() or allowed.has((entry["card"] as CardInstance).id)
	if bool(s.get("capture", false)):
		s["ranked"] = ranked.filter(may)
		s["pick"] = pick if may.call(pick) else {}
		return {}
	if s.has("force"):
		var forced: Dictionary = s["force"]
		for entry in ranked:
			if (entry["card"] as CardInstance).id == int(forced["id"]) \
					and int(entry["x"]) == int(forced["x"]) \
					and int(entry["mode"]) == int(forced["mode"]):
				return {"card": entry["card"], "x": entry["x"], "mode": entry["mode"],
					"targets": forced["targets"]}
		return {}
	if may.call(pick):
		return pick
	var best: Dictionary = {}
	for entry in ranked:
		if may.call(entry) and (best.is_empty() or float(entry["value"]) > float(best["value"])):
			best = entry
	return best


## THE RANKING KEPT FOR ITS FORCED MOVES (smoothness campaign 2026-12-16,
## sai-3). A capture ([method _moves], [method _release_moves]) runs the
## pilot's whole ranking, and each move made from it ([method _make]) ran
## the very same ranking again on the very same board — the journal puts
## the board and the pilot back between them — to look up one entry: 45–56%
## of a search. The capture now keeps the ranking loop's outputs ([method
## keep_ranking]); its moves carry them (`kept`), a forced move hands them
## back through the hook, and [method AiPlayer._try_cast_best] skips its loop
## and runs everything after it as before: the sweeper's order, the action
## planner, [method steer], the plan and the cast. Only at the recursion
## level the capture's loop ran at (the pool pass, the lent untaps), only
## inside a line (the real cast, [method _play], ranks afresh), and only with
## [member AiPlayer.reads_once]. A forced move is charged the work it always
## was, so every search is cut where it was: the same moves, the same games
## (tests/ai/test_c1216s_zai_kept_ranking.gd; seeded Lab sweeps).
static func capturing(ai: AiPlayer) -> bool:
	return ai.reads_once and bool(ai._turn_steer.get("capture", false))


## Keep [param ranking] (the loop's outputs) in the capture, copied.
static func keep_ranking(ai: AiPlayer, ranking: Dictionary) -> void:
	ranking["level"] = [ai._pool_pass, ai._lent_units.size()]
	ai._turn_steer["kept"] = ranking.duplicate(true)


## The kept ranking a forced move hands back, copied — {} when there is
## none, or it was kept at another recursion level.
static func kept_ranking(ai: AiPlayer) -> Dictionary:
	var kept: Variant = ai._turn_steer.get("kept")
	if not ai.reads_once or not ai._turn_steer.has("force") or not (kept is Dictionary) \
			or (kept as Dictionary).is_empty():
		return {}
	if (kept as Dictionary)["level"] != [ai._pool_pass, ai._lent_units.size()]:
		return {}
	return (kept as Dictionary).duplicate(true)


## A seed for the search's own random stream, from public facts only.
static func _public_seed(g: MtgGame, pid: int) -> int:
	return hash([g.turn_number, g.current_step(), pid, g.players[0].life, g.players[1].life,
		g.players[0].hand.size(), g.players[1].hand.size()])


## The pilot's metadata, copied deep enough that a line writing into one of
## its dictionaries cannot reach the copy.
static func _metas(ai: AiPlayer) -> Dictionary:
	var out: Dictionary = {}
	for key in ai.get_meta_list():
		var value: Variant = ai.get_meta(key)
		if value is Dictionary:
			value = (value as Dictionary).duplicate(true)
		elif value is Array:
			value = (value as Array).duplicate(true)
		out[key] = value
	return out


static func _restore_metas(ai: AiPlayer, saved: Dictionary) -> void:
	for key in ai.get_meta_list():
		if not saved.has(key):
			ai.remove_meta(key)
	for key in saved:
		var value: Variant = saved[key]
		if value is Dictionary:
			value = (value as Dictionary).duplicate(true)
		elif value is Array:
			value = (value as Array).duplicate(true)
		ai.set_meta(key, value)


## The running totals on the pilot (its metadata [constant STATS]): how many
## decisions were searched, nodes, branches, microseconds, searches cut by
## the work cap and fuses blown, picks changed — read by the tests, the
## measurement probe and the Deck Lab's report. A search cut before it had
## two moves to compare is counted as cut too.
static func _count(ai: AiPlayer, result: Dictionary, searched: bool) -> void:
	var stats: Dictionary = ai.get_meta(STATS) if ai.has_meta(STATS) else {
		"asked": 0, "searched": 0, "nodes": 0, "branches": 0, "usec": 0, "blown": 0,
		"changed": 0, "max_usec": 0, "max_nodes": 0, "cut": 0, "work": 0.0, "max_work": 0.0}
	stats["asked"] += 1
	if bool(result.get("cut", false)):
		stats["cut"] = int(stats.get("cut", 0)) + 1
	if searched or bool(result.get("cut", false)):
		stats["work"] = float(stats.get("work", 0.0)) + float(result.get("work", 0.0))
		stats["max_work"] = maxf(float(stats.get("max_work", 0.0)), float(result.get("work", 0.0)))
	if searched:
		stats["searched"] += 1
		stats["nodes"] += int(result["nodes"])
		stats["branches"] += int(result["branches"])
		stats["usec"] += int(result["usec"])
		stats["max_usec"] = maxi(int(stats["max_usec"]), int(result["usec"]))
		stats["max_nodes"] = maxi(int(stats.get("max_nodes", 0)), int(result["nodes"]))
		if bool(result["blown"]):
			stats["blown"] += 1
		if not (result["move"] as Dictionary).is_empty():
			stats["changed"] += 1
	ai.set_meta(STATS, stats)
