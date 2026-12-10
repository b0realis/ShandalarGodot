class_name CombatSearch
extends RefCounted
## THE CRACK-BACK SEARCH (M4 phase 3's first landing, 2026-09-05) — an
## alpha-beta minimax over the two combats that decide whether an attack
## kills us, run at declare-attackers.
##
## WHY IT EXISTS. An attacker is tapped through the opponent's whole turn,
## so at low life a swing can hand them a lethal counter-swing. Two
## approximations of that were built and both were REJECTED on measurement
## (docs/ROADMAP.md): a heuristic brake (50.9% against a 50.5% null,
## Mountain Artillery 2.3 points worse) and a one-ply lookahead running
## `_damage_through_blocks` with the roles swapped (+0.3 over 5,000 games,
## Big Green 1.1 points worse). Both fail the same way: they are
## PESSIMISTIC. They assume the opponent attacks with everything and that
## we block it greedily, and they price the danger with a threshold rather
## than against what the attack was worth — so they hold bodies home in
## positions that were survivable, which is exactly what costs a deck that
## wants to attack. The standing conclusion was that the gap is not the
## approximation's fault and the answer is search.
##
## WHAT IS SEARCHED, AND WHAT IS NOT. Four decision layers, of which three
## are enumerated and backed up:
##
##   1. OUR attack (MAX)   — enumerated: every subset of the cohort
##      [AiPlayer._choose_attack_cohort] already chose, so the search can
##      only ever hold bodies BACK, never send one the cohort rejected.
##   2. THEIR blocks (min) — NOT searched: the shipped one-blocker-per-
##      attacker greedy model, the same one `_cohort_value` and
##      `_damage_through_blocks` use. Deliberate. The search's job is the
##      crack-back; if it re-litigated the forward combat with a second
##      model the two halves would disagree about the same board and the
##      measurement would be of two changes, not one.
##   3. THEIR crack-back attack (max, theirs) — enumerated over their
##      SURVIVORS, all of which untap before their combat, tapped ones
##      included. That is the whole premise of the problem.
##   4. OUR blocks (min, theirs) — enumerated over the bodies this attack
##      would leave us: our untapped creatures that did NOT attack, plus
##      the vigilant ones that did. Searched rather than assumed, and this
##      is the half both rejected approximations got wrong. Since
##      2026-09-05 a body may join a GANG on one attacker rather than
##      taking it alone ([method resolve_block]), which is the half of the
##      one-blocker-per-attacker ledger row that measured its way out.
##
## The leaf is the position DELTA in [AiPlayer]'s own currency — the
## clock-scaled face damage of `_face_damage_value` plus
## `Evaluator.permanent_value` for every body that dies on either side —
## so a value the search backs up is comparable with the one
## `_cohort_value` produced, and holding a creature home is PRICED against
## what its attack was worth rather than tested against a threshold. Our
## own death is -[constant LOSS] and theirs is +[constant LOSS], which is
## what makes "survive" dominate everything else without a special case.
##
## NO ENGINE MUTATION, NO RNG, NO HIDDEN INFORMATION. The whole tree runs
## over a MODEL built once per decision out of the engine's own
## predicates: `CombatState.block_illegality` for every legality, and
## [AiPlayer]'s own `_dies_to` for every kill, precomputed into matrices
## (see [method AiPlayer._build_combat_model]). Nothing in here reads the
## opponent's hand or library, nothing rolls, and nothing is written back
## — so a seeded duel replays identically and `results.json` cannot move
## with `--jobs`.
##
## WHY A MODEL RATHER THAN `MtgGame.make_mark()`, and the answer is no
## longer the one this file was written with. The journal's boundary WAS
## the turn machinery; since 2026-09-05 it covers that too
## (`MtgGame._rec_turn`), and a search node may cross a step boundary. It
## still cannot carry THIS search, and the reason is a cost rather than a
## gap: the journal is proportional to the MOVE, and this search's move is
## a whole turn — our combat, their untap, their combat. Measured
## (`tools/bench_undo.gd` section I): ONE boundary is 11-19x cheaper than
## a `GameSnapshot`, a whole TURN is 0.8-1.1x, i.e. no cheaper at all,
## because untap writes seven fields on every permanent and cleanup
## twenty-six. At ~4 ms a node a 3,000-node budget would be twelve seconds
## per declaration. So the model stays, and what the journal opened is a
## search whose node is one step or a few (docs/ROADMAP.md, "The journal
## across a step boundary").
##
## SIMPLIFIED (docs/ROADMAP.md, "the AI's combat maths blocks ONE creature
## per attacker"), NARROWED 2026-09-05: the model now lets US put several
## bodies on one of their attackers when it answers the crack-back (ply 4,
## [method resolve_block] and `gang_defence`). What is still flat is the
## FORWARD combat — ply 2 here, and `AiPlayer._cohort_value` /
## `_damage_through_blocks` before it — where the defender still answers
## one blocker per attacker. That half was built and rejected on
## measurement rather than left undone; the numbers are in the ledger row
## and in docs/ROADMAP.md, "The gang block".
##
## SIMPLIFIED (docs/ROADMAP.md, "The crack-back search"): neither player's
## hand is modelled. Deliberate, and it is a fairness rule rather than a
## shortcut — the AI does not look at cards it may not see. What the
## search DOES read is the model in [method AiPlayer._build_combat_model]
## and nothing else: both battlefields, both life totals, which permanents
## are tapped, and the engine's own predicates over those. Pinned from
## both ends by `tests/ai/test_ai_crack_back_2026_09_05.gd` — replace every
## card in the opponent's hand, or reverse their whole library, and the
## declaration does not move by a body; and every field of this class is a
## flat array of numbers sized one per creature or one per pair, so there
## is nowhere in it to put a card nobody has seen.

## The value of losing the game, in stat points. Large enough to dominate
## any board, small enough that arithmetic on it stays exact in a float.
const LOSS := 1.0e6

## Full powerset up to this many bodies; above it the move list is the
## strongest-first CHAIN (attack with the top k, k = 0..n), which is the
## axis the crack-back question actually lives on.
const FULL_SUBSET_LIMIT := 5

## Hard stop on leaf evaluations for ONE decision. The tree is enumerated
## in a fixed order, so hitting the budget is deterministic: the same board
## always explores the same nodes and returns the same move.
const DEFAULT_BUDGET := 3000

## No candidate attack is ever given less than this, however many there
## are: a slice too thin to see the crack-back at all would compare two
## moves on noise.
const MIN_SLICE := 96

## GANG BLOCKS (2026-09-05). How many bodies may be put on one attacker.
## [method AiPlayer.order_blockers]' own note — the agent that announces
## the damage order for the live game — says a gang block is two or three
## bodies; three is where the enumeration stops.
const GANG_LIMIT := 3

## ...and a gang is only ever formed out of the best few blockers on the
## board, so a wide board cannot make the move list exponential. The
## blocker list is already sorted best-first, and a SINGLE block is still
## considered for every legal body — only the gangs are drawn from the
## head of it.
const GANG_POOL := 6

## The two numbers above as THIS model uses them (campaign 2026-12-09):
## [method dress] copies [member AiProfile.gang_limit] and [member
## AiProfile.gang_pool] here, so the Deck Lab can sweep them; a model built
## by hand keeps the constants.
var gang_limit := GANG_LIMIT
var gang_pool := GANG_POOL

## THE 1997 BOARD TERMS (campaign 2026-12-09, A5; [method
## Evaluator.weighted_life]): the three weights the combat study's
## exchange adds ([method AiCombatStudy._board_terms]), copied from the
## profile by [method dress] — all 0.0, the null, on a model built by
## hand — and what they read: each side's whole creature count and, per
## body, the colour mana it makes ([method Evaluator.mana_share]).
var life_by_creatures := 0.0
var empty_board_penalty := 0.0
var mana_by_color := 0.0
var my_creatures := 0
var their_creatures := 0
var a_mana: PackedFloat32Array = PackedFloat32Array()
var d_mana: PackedFloat32Array = PackedFloat32Array()


## Does OUR side get to put several bodies on one of THEIR attackers when
## it answers the crack-back (ply 4)? `false` is the model as it stood
## before 2026-09-05 — one blocker per attacker — and it is how
## `tests/ai/test_ai_gang_blocks_2026_09_05.gd` states the change and how
## the Deck Lab's null arm was run.
##
## THE OTHER HALF IS NOT HERE, and that is a measurement rather than an
## omission (docs/ROADMAP.md, "The gang block"). Widening the DEFENDER's
## answer to our forward attack — ply 2 — was built and measured on the
## same instrument: it changed 19.0% of searched declarations against this
## half's 15.1%, but it changed them the wrong way (120 narrower against
## 92 wider, where this half is 134 wider against 47), which is the
## pessimism the 2026-09-04 attack audit had just spent a pass removing.
## Both measured +0.1 on the win rate, so the direction is what decides.
var gang_defence := true


# ------------------------------------------------------------- the model --
#
# Everything the tree needs, flat and precomputed. `a_` is us, `d_` is
# them; the matrices are row-major over (ours x theirs).

var a_pow: PackedInt32Array = PackedInt32Array()
var a_val: PackedFloat32Array = PackedFloat32Array()
var a_id: PackedInt32Array = PackedInt32Array()
## Our creature may be declared an attacker this turn (the cohort said so).
var a_can_attack: PackedByteArray = PackedByteArray()
## Our creature is FORCED to attack (CR 508.1d) — in every move list.
var a_forced: PackedByteArray = PackedByteArray()
## Our creature is untapped now, so it can block during their turn unless
## this attack taps it.
var a_free: PackedByteArray = PackedByteArray()
## Our creature has vigilance: attacking does not cost us its block.
var a_vigilant: PackedByteArray = PackedByteArray()
## Our creature has trample: what a blocker cannot soak goes to the face.
var a_trample: PackedByteArray = PackedByteArray()
var a_bypass: PackedByteArray = PackedByteArray()
## Toughness left on our creature, for the trample arithmetic.
var a_soak: PackedInt32Array = PackedInt32Array()

var d_pow: PackedInt32Array = PackedInt32Array()
var d_val: PackedFloat32Array = PackedFloat32Array()
## Their creature is untapped NOW, so it can block our attack this turn.
var d_free: PackedByteArray = PackedByteArray()
## Their creature could attack US next turn: they untap first, so this is
## the durable half of `CombatState.attack_illegality` only.
var d_can_attack: PackedByteArray = PackedByteArray()
var d_trample: PackedByteArray = PackedByteArray()
var d_bypass: PackedByteArray = PackedByteArray()
var d_soak: PackedInt32Array = PackedInt32Array()

# --- the GANG-BLOCK arithmetic (2026-09-05) --------------------------------
#
# A gang divides one attacker's power between several blockers, so the two
# pair matrices below are not enough on their own: `we_kill` asks "does a
# kill d with its WHOLE power", and inside a gang it rarely gets to spend
# all of it on one body. These carry the pieces the division needs — the
# raw damage each side lands (prevention applied,
# [method AiPlayer._damage_after_prevention]), who strikes first, and who
# cannot be killed by damage at all — and [method resolve_block] puts them
# back together. For a gang of ONE the answer it gives is `we_kill` /
# `they_kill` exactly, which is what pins it to the engine's own
# [method AiPlayer._dies_to].

## Our creature has first strike (CR 510.4).
var a_first: PackedByteArray = PackedByteArray()
var d_first: PackedByteArray = PackedByteArray()
## RAMPAGE N (CR 702.23, 2026-09-10, [member AiProfile.reads_gaze]): the
## +N/+N this creature takes for each blocker past the first, applied by
## the engine as the blockers are declared. Zero at every rung the knob is
## off at, and zero for every creature in this pool that does not print it
## — which is why a gang of one is the number it always was and the null
## arm of every published sweep replays.
var a_rampage: PackedInt32Array = PackedInt32Array()
var d_rampage: PackedInt32Array = PackedInt32Array()
## GROWTH WHEN BLOCKED (Pack 9 bug pass, 2026-10-06, [member
## AiProfile.forecasts_tactics]): the +N/+N this creature takes for EACH
## creature blocking it, counted from the FIRST — Spined Sliver's trigger
## ([method AiPlayer._blocked_growth]). Applied with rampage, before any
## damage ([method resolve_block]). Zero except for a declared attacker
## before blocks, zero with the gate off, and arrays shorter than the side
## read as zero, so the null arm's model is unmoved.
var a_growth: PackedInt32Array = PackedInt32Array()
var d_growth: PackedInt32Array = PackedInt32Array()
## FLANKING (CR 702.25, 2026-10-03, [member AiProfile.reads_gaze]): how many
## instances this creature has. As an ATTACKER it shrinks every blocker
## whose own count is zero by that many, before any damage
## ([method resolve_block]); a direction the pair matrices cannot hold,
## since our attack and their crack-back are the same pair both ways.
## Zero at every rung the knob is off at — and arrays shorter than the
## side read as zero — so the null arm's model is unmoved.
var a_flanking: PackedInt32Array = PackedInt32Array()
var d_flanking: PackedInt32Array = PackedInt32Array()
## ...and the TOUGHNESS a shrink is measured against: a body flanking takes
## to 0 toughness is put into the graveyard however indestructible or
## shielded it is (CR 704.5f), which [member a_soak] alone cannot tell.
## Filled only beside a non-empty flanking array; shorter reads as soak.
var a_tough: PackedInt32Array = PackedInt32Array()
var d_tough: PackedInt32Array = PackedInt32Array()
## Damage cannot finish this creature: indestructible, or a regeneration
## shield its controller can still pay for.
var a_immune: PackedByteArray = PackedByteArray()
var d_immune: PackedByteArray = PackedByteArray()
## ...and of those, the ones whose immunity is a REGENERATION shield and
## not indestructibility (2026-10-03). A regenerated creature is removed
## from combat (CR 701.15a): lethal first-strike damage leaves it alive
## but it deals no regular damage afterwards. Empty arrays read as 0.
var a_regen: PackedByteArray = PackedByteArray()
var d_regen: PackedByteArray = PackedByteArray()
## What their d lands on our a, and our a on their d, if it strikes at all
## (row a, column d).
var hit_ours: PackedInt32Array = PackedInt32Array()
var hit_theirs: PackedInt32Array = PackedInt32Array()

## d blocks a legally, this turn (row a, column d).
var block_ours: PackedByteArray = PackedByteArray()
## a blocks d legally, next turn (row a, column d).
var block_theirs: PackedByteArray = PackedByteArray()
## our a kills their d in combat (row a, column d).
var we_kill: PackedByteArray = PackedByteArray()
## their d kills our a in combat (row a, column d).
var they_kill: PackedByteArray = PackedByteArray()

## THE BLOCK COUNT (bug hunt 2026-10-21): the fewest and the most creatures
## that may block each attacker, 0 for no bound — its
## [member CardInstance.cur_min_blockers] ("can't be blocked except by two
## or more"), its [member CardInstance.cur_max_blockers] (Stalking Tiger's
## "by more than one") and the table's [member MtgGame.max_blockers]
## (Caverns of Despair). A gang was drawn from per-pair legality alone, so
## two Grizzly Bears were planned onto a Stalking Tiger and the
## declaration's repair ([method CombatDeclaration.repair_blocks]) trimmed
## it to the lone chump block the plan had priced worst. Empty arrays (a
## model built by hand) bound nothing: [method gang_bounds].
var a_min_blockers: PackedInt32Array = PackedInt32Array()
var a_max_blockers: PackedInt32Array = PackedInt32Array()
var d_min_blockers: PackedInt32Array = PackedInt32Array()
var d_max_blockers: PackedInt32Array = PackedInt32Array()

var my_life := 20
var their_life := 20

## Leaf evaluations spent on the CURRENT candidate attack, the ceiling for
## the whole decision, and what the last decision actually cost (for the
## cost measurement — nothing reads it in play).
var nodes := 0
var budget := DEFAULT_BUDGET
var total_nodes := 0

var _n := 0   # our creatures
var _m := 0   # theirs


func size_ours() -> int:
	return _n


## `(fewest, most)` creatures that may block [param attacker] — ours when
## [param ours_attacks], theirs otherwise; 0 for no bound (see
## [member a_min_blockers]).
func gang_bounds(attacker: int, ours_attacks: bool) -> Vector2i:
	var lows := a_min_blockers if ours_attacks else d_min_blockers
	var highs := a_max_blockers if ours_attacks else d_max_blockers
	return Vector2i(lows[attacker] if attacker < lows.size() else 0,
		highs[attacker] if attacker < highs.size() else 0)


func size_theirs() -> int:
	return _m


## Called by [method AiPlayer._build_combat_model] once the arrays are
## filled: caches the two counts the tree indexes with.
func seal() -> void:
	_n = a_pow.size()
	_m = d_pow.size()


## The profile's numbers this model carries (campaign 2026-12-09): the
## gang's width and pool, and the 1997 board terms with what they read —
## both sides' creature counts (seat [param pid] is `a`, [param defender]
## `d`) and the colour mana of each body in [param mine] / [param theirs]
## (the `a` / `d` rows). Public battlefield only. Called by
## [method AiPlayer._build_combat_model_with] once the arrays are filled.
func dress(game: MtgGame, pid: int, defender: int, profile: AiProfile,
		mine: Array[CardInstance], theirs: Array[CardInstance]) -> void:
	gang_limit = maxi(profile.gang_limit, 1)
	gang_pool = maxi(profile.gang_pool, 1)
	life_by_creatures = profile.life_by_creatures
	empty_board_penalty = profile.empty_board_penalty
	mana_by_color = profile.mana_by_color
	# One row a body on each side, as every other array here — zeros
	# unless the colour weight reads them.
	a_mana.resize(mine.size())
	d_mana.resize(theirs.size())
	if not board_terms():
		return
	my_creatures = Evaluator.creature_count(game, pid)
	their_creatures = Evaluator.creature_count(game, defender)
	if mana_by_color == 0.0:
		return
	for i in mine.size():
		a_mana[i] = Evaluator.mana_share(game, mine[i])
	for j in theirs.size():
		d_mana[j] = Evaluator.mana_share(game, theirs[j])


## Does any 1997 board term weigh on this model?
func board_terms() -> bool:
	return life_by_creatures != 0.0 or empty_board_penalty != 0.0 \
		or mana_by_color != 0.0


# ------------------------------------------------------- one blocked body --

## ONE ATTACKER against the whole GANG blocking it, resolved the way the
## live game resolves it (CR 509.2 damage order, CR 510.1c lethal-first
## assignment, CR 702.19b trample spill). Returns
## `[attacker dies, bitmask of blockers that die, damage that gets past]`.
##
## THE ORDER IS [method AiPlayer.order_blockers]' OWN, restated over the
## model: the attacking player announces it, and that agent picks the
## max-WORTH subset of blockers whose lethal damage fits inside the power
## on offer, puts those first (worth-descending) and the rest after. A
## body nothing can be gained from — one damage cannot kill — is worth
## zero and sorts to the back, so damage is never spent burying something
## that gets up again. Modelling any other order would be modelling an
## attacker this AI does not play.
##
## [param attacker] indexes OUR side and [param blockers] THEIRS when
## [param ours_attacks] is true; the two sides are mirror images, so the
## same routine serves our combat and their crack-back.
func resolve_block(attacker: int, blockers: Array, ours_attacks: bool) -> Array:
	var atk_pow := a_pow[attacker] if ours_attacks else d_pow[attacker]
	var atk_soak := a_soak[attacker] if ours_attacks else d_soak[attacker]
	var atk_first := a_first[attacker] if ours_attacks else d_first[attacker]
	var atk_immune := a_immune[attacker] if ours_attacks else d_immune[attacker]
	var atk_trample := a_trample[attacker] if ours_attacks else d_trample[attacker]
	if blockers.is_empty():
		return [false, 0, atk_pow]
	# RAMPAGE, before anything is assigned (CR 702.23): the body the gang
	# meets is bigger than the body it chose to gang, in power and in
	# toughness both. Applied here rather than in the pair matrices because
	# it is a property of the BLOCK, not of either creature — `we_kill` and
	# `they_kill` are still exactly [method AiPlayer._dies_to] for a gang
	# of one, which is what pins this model to the engine's own predicate.
	var ramp := (a_rampage[attacker] if ours_attacks else d_rampage[attacker]) \
		* (blockers.size() - 1)
	# GROWTH WHEN BLOCKED (Pack 9 bug pass): from the first blocker.
	ramp += _growth_of(attacker, ours_attacks) * blockers.size()
	atk_pow += ramp
	atk_soak += ramp
	# FLANKING, before anything is assigned too (CR 702.25): every blocker
	# WITHOUT flanking is N smaller. One that shrinks to nothing is gone at
	# once (CR 704.5f) — dead, striking and soaking nothing — and the
	# attacker stays blocked (CR 509.1h): if every blocker went, a
	# trampler's whole power goes through (702.19e) and anything else's
	# goes nowhere. Toughness 0 kills whatever shields it (704.5f); damage
	# already marked up to the new toughness kills what has none.
	var shrink := {}
	var gone := 0
	var flank := _flank_count(attacker, ours_attacks)
	if flank > 0:
		var standing: Array = []
		for b in blockers:
			if _flank_count(b, not ours_attacks) == 0:
				shrink[b] = flank
				if _tough_of(b, ours_attacks) <= flank \
						or (_soak_of(b, ours_attacks) <= flank and _immune_of(b, ours_attacks) == 0):
					gone |= 1 << b
					continue
			standing.append(b)
		if standing.is_empty():
			var unblocked_damage := a_bypass if ours_attacks else d_bypass
			var bypassing := attacker < unblocked_damage.size() and unblocked_damage[attacker] != 0
			return [false, gone, atk_pow if atk_trample != 0 or bypassing else 0]
		blockers = standing
	# --- 1. does the attacker even live to strike? A blocker with first
	# strike that it does not share kills it before it assigns anything
	# (CR 510.4), which is exactly what `_damage_from`'s own first clause
	# says for a gang of one.
	var pre := 0
	var total := 0
	for b in blockers:
		var raw := _raw_back(attacker, b, ours_attacks, shrink)
		total += raw
		if _blocker_first(b, ours_attacks) != 0 and atk_first == 0:
			pre += raw
	var struck_down := atk_immune == 0 and pre > 0 and pre >= atk_soak
	if struck_down:
		return [true, 0, 0]
	# ...and a body that REGENERATES from that first strike lives, but
	# leaves combat having dealt nothing (CR 701.15a, 2026-10-03): the
	# shield used to count as immunity alone, and a Drudge Skeletons
	# struck down by Tundra Wolves still killed them afterwards.
	if pre > 0 and pre >= atk_soak and _regen_of_attacker(attacker, ours_attacks) != 0:
		return [false, 0, 0]
	# --- 2. the damage order, then lethal-first down it (CR 510.1c).
	var order := _damage_order(attacker, blockers, atk_pow, ours_attacks, shrink)
	var remaining := atk_pow
	var dead := gone
	var knocked := 0   # regenerated out of combat by this damage (CR 701.15a)
	for b in order:
		var need: int = _soak_of(b, ours_attacks) - int(shrink.get(b, 0))
		var give := mini(remaining, maxi(need, 0))
		remaining -= give
		if _raw_onto_blocker(attacker, b, ours_attacks) <= 0:
			continue      # protection or a prevention shield: the damage lands as 0
		if _immune_of(b, ours_attacks) != 0:
			if give >= maxi(need, 1) and _regen_of_blocker(b, ours_attacks) != 0:
				knocked |= 1 << b
			continue
		if give >= maxi(need, 1):
			dead |= 1 << b
	# --- 3. what the blockers land back. One killed by first strike never
	# strikes at all.
	var back := 0
	for b in blockers:
		if atk_first != 0 and _blocker_first(b, ours_attacks) == 0 \
				and ((dead | knocked) & (1 << b)) != 0:
			continue
		back += _raw_back(attacker, b, ours_attacks, shrink)
	var atk_dies := atk_immune == 0 and back > 0 and back >= atk_soak
	# --- 4. trample: only what is left after EVERY blocker has been
	# assigned lethal damage spills to the face (CR 702.19b).
	var through := remaining if atk_trample != 0 else 0
	var bypass := a_bypass if ours_attacks else d_bypass
	if attacker < bypass.size() and bypass[attacker] != 0:
		var killed_value := 0.0
		for b in blockers:
			if dead & (1 << b): killed_value += _value_of(b, ours_attacks)
		var life := their_life if ours_attacks else my_life
		if atk_pow >= life or float(atk_pow) > killed_value + through:
			return [atk_immune == 0 and total >= maxi(1, atk_soak), 0, atk_pow]
	return [atk_dies, dead, through]


## The CR 509.2 damage-assignment order for one gang — see
## [method resolve_block], and [method AiPlayer.order_blockers] for the
## agent whose answer this restates. Ties break on model index, which is
## battlefield order (CONTRIBUTING.md rule 7: no RNG anywhere in here).
func _damage_order(attacker: int, blockers: Array, budget: int,
		ours_attacks: bool, shrink: Dictionary = {}) -> Array[int]:
	var entries: Array[int] = []
	for b in blockers:
		entries.append(b)
	if entries.size() == 1:
		return entries
	var worth := {}
	for b in entries:
		var w := _value_of(b, ours_attacks)
		if _soak_of(b, ours_attacks) - int(shrink.get(b, 0)) <= 0 \
				or _immune_of(b, ours_attacks) != 0 \
				or _raw_onto_blocker(attacker, b, ours_attacks) <= 0:
			w = 0.0
		worth[b] = w
	var best_mask := 0
	var best_worth := -1.0
	var best_cost := 0
	if entries.size() <= 6:
		for mask in 1 << entries.size():
			var cost := 0
			var sum := 0.0
			for i in entries.size():
				if (mask & (1 << i)) != 0:
					cost += maxi(_soak_of(entries[i], ours_attacks) - int(shrink.get(entries[i], 0)), 0)
					sum += float(worth[entries[i]])
			if cost > budget:
				continue
			if sum > best_worth + 1e-9 \
					or (absf(sum - best_worth) <= 1e-9 and cost < best_cost):
				best_worth = sum
				best_mask = mask
				best_cost = cost
	var head: Array[int] = []
	var tail: Array[int] = []
	for i in entries.size():
		if (best_mask & (1 << i)) != 0:
			head.append(entries[i])
		else:
			tail.append(entries[i])
	var by_worth := func(x: int, y: int) -> bool:
		var wx := float(worth[x])
		var wy := float(worth[y])
		if absf(wx - wy) > 1e-9:
			return wx > wy
		return x < y
	head.sort_custom(by_worth)
	tail.sort_custom(by_worth)
	head.append_array(tail)
	return head


# The six accessors the mirror needs. `ours_attacks` picks the side, and
# nothing else in `resolve_block` has to know which combat it is in.

func _raw_onto(attacker: int, blocker: int, ours_attacks: bool) -> int:
	# damage the BLOCKER lands on the attacker
	return hit_ours[attacker * _m + blocker] if ours_attacks \
		else hit_theirs[blocker * _m + attacker]


func _raw_back(attacker: int, blocker: int, ours_attacks: bool, shrink: Dictionary) -> int:
	# ...after flanking took [param shrink]'s N off the blocker's power
	return maxi(_raw_onto(attacker, blocker, ours_attacks) - int(shrink.get(blocker, 0)), 0)


## FLANKING instances of creature [param index] on OUR side when
## [param ours] (else theirs) — zero past the end of a short array, which
## is what a model built before the field existed reads as.
func _flank_count(index: int, ours: bool) -> int:
	var counts := a_flanking if ours else d_flanking
	return counts[index] if index < counts.size() else 0


## The per-blocker growth of the ATTACKER [param attacker] (ours when
## [param ours_attacks]) — zero past the end of a short array.
func _growth_of(attacker: int, ours_attacks: bool) -> int:
	var growth := a_growth if ours_attacks else d_growth
	return growth[attacker] if attacker < growth.size() else 0


## The toughness of the BLOCKER [param blocker] (ours when [param
## ours_attacks] is false) — its soak where the model carries none.
func _tough_of(blocker: int, ours_attacks: bool) -> int:
	var tough := d_tough if ours_attacks else a_tough
	return tough[blocker] if blocker < tough.size() else _soak_of(blocker, ours_attacks)


## The shrink OUR attacker [param a] puts on THEIR blocker [param d] in our
## forward combat (CR 702.25): its count when [param d] has none.
func _flank_on_their_blocker(a: int, d: int) -> int:
	var n := _flank_count(a, true)
	return n if n > 0 and _flank_count(d, false) == 0 else 0


func _raw_onto_blocker(attacker: int, blocker: int, ours_attacks: bool) -> int:
	# damage the ATTACKER lands on that blocker
	return hit_theirs[attacker * _m + blocker] if ours_attacks \
		else hit_ours[blocker * _m + attacker]


func _soak_of(blocker: int, ours_attacks: bool) -> int:
	return d_soak[blocker] if ours_attacks else a_soak[blocker]


func _immune_of(blocker: int, ours_attacks: bool) -> int:
	return d_immune[blocker] if ours_attacks else a_immune[blocker]


func _regen_of_attacker(attacker: int, ours_attacks: bool) -> int:
	var flags := a_regen if ours_attacks else d_regen
	return flags[attacker] if attacker < flags.size() else 0


func _regen_of_blocker(blocker: int, ours_attacks: bool) -> int:
	var flags := d_regen if ours_attacks else a_regen
	return flags[blocker] if blocker < flags.size() else 0


func _blocker_first(blocker: int, ours_attacks: bool) -> int:
	return d_first[blocker] if ours_attacks else a_first[blocker]


func _value_of(blocker: int, ours_attacks: bool) -> float:
	return d_val[blocker] if ours_attacks else a_val[blocker]


# ------------------------------------------------------------- the entry --

## WHICH of our creatures should attack, as a bitmask over our model
## indices. [param cohort_mask] is what
## [method AiPlayer._choose_attack_cohort] chose; the search returns that
## mask or a SUBSET of it.
##
## The move list is the cohort's subsets, ordered so the widest attack is
## tried first — it is what the shipped policy would do, so alpha-beta
## gets its best bound immediately and a tie goes to attacking.
func best_attack(cohort_mask: int) -> int:
	nodes = 0
	total_nodes = 0
	_gang_memo = {}
	_resolve_memo = {}
	_gang_memo_ok = _blockers_strictly_ordered()
	_blockable.resize(_m)
	for d in _m:
		var bits := 0
		for a in _n:
			if block_theirs[a * _m + d] != 0:
				bits |= 1 << a
		_blockable[d] = bits
	var forced_mask := 0
	for i in _n:
		if a_forced[i] != 0:
			forced_mask |= 1 << i
	var moves := _subsets_of(cohort_mask, forced_mask)
	# THE BUDGET IS SHARED OUT, not spent first-come. A global counter
	# would give the widest attack the whole tree and leave the narrow ones
	# truncated, which is a bias in favour of attacking dressed up as a
	# result. Each candidate attack gets the same slice, so the comparison
	# between them is like for like — and the slice is a fixed function of
	# the move count, so it is as deterministic as the rest.
	var slice := maxi(MIN_SLICE, budget / maxi(moves.size(), 1))
	var best := cohort_mask
	var best_score := -INF
	for mask in moves:
		nodes = 0
		var score := _after_our_attack(mask, slice)
		total_nodes += nodes
		if score > best_score + 1e-9:
			best_score = score
			best = mask
	_gang_memo = {}
	_resolve_memo = {}
	_gang_memo_ok = false
	return best


## Every candidate attack, widest first. [param keep] is always included
## (the must-attackers). The full powerset while the optional bodies are
## few — that is a real enumeration, and the counts measured over gauntlet
## duels (mean 2 attackers, max 16) say it usually is the whole list — and
## the strongest-first chain above that, so the branching cannot blow up
## on a wide board.
func _subsets_of(mask: int, keep: int) -> Array[int]:
	var optional: Array[int] = []
	for i in _n:
		var bit := 1 << i
		if (mask & bit) != 0 and (keep & bit) == 0:
			optional.append(i)
	# Best DEFENDER last: the body whose block is worth most is the one the
	# chain should hold back first, and inside the powerset this ordering
	# only decides ties.
	optional.sort_custom(_defender_first)
	var out: Array[int] = []
	if optional.size() <= FULL_SUBSET_LIMIT:
		var count := 1 << optional.size()
		# Descending, so the FULL attack is move zero.
		for combo in range(count - 1, -1, -1):
			var m := keep
			for j in optional.size():
				if (combo & (1 << j)) != 0:
					m |= 1 << optional[j]
			out.append(m)
		return out
	var running := keep
	for i in optional.size():
		running |= 1 << optional[i]
	out.append(running)
	# ...and the chain drops them in that same order, BEST DEFENDER FIRST:
	# when a body has to stay home it is the one whose block is worth most,
	# which is the axis the crack-back question lives on.
	for i in optional.size():
		running &= ~(1 << optional[i])
		out.append(running)
	return out


## Sort helper: the creature whose defensive worth is HIGHEST comes first,
## so the chain drops it from the attack first. Ties break on model index,
## which is battlefield order — stable, and no RNG (CONTRIBUTING.md rule 7).
func _defender_first(x: int, y: int) -> bool:
	var vx := a_val[x] + float(a_pow[x])
	var vy := a_val[y] + float(a_pow[y])
	if absf(vx - vy) > 1e-6:
		return vx > vy
	return x < y


# --------------------------------------------------- ply 1 -> plies 2..4 --

## Play out OUR combat for [param attack_mask] under the shipped greedy
## defence, then hand the surviving board to the crack-back search and add
## the two halves up.
func _after_our_attack(attack_mask: int, slice: int) -> float:
	# --- ply 2: their blocks, the shipped one-blocker-per-attacker model.
	var pairs: Array = []
	for d in _m:
		if d_free[d] == 0:
			continue
		for a in _n:
			if (attack_mask & (1 << a)) == 0:
				continue
			if block_ours[a * _m + d] == 0:
				continue
			var soaked := a_pow[a]
			if a_trample[a] != 0:
				# (A flanked blocker soaks N less — CR 702.25.)
				soaked = mini(soaked, maxi(d_soak[d] - _flank_on_their_blocker(a, d), 0))
			var gain := _fdv(soaked, their_life)
			if they_kill[a * _m + d] != 0:
				gain += a_val[a]
			if we_kill[a * _m + d] != 0:
				gain -= d_val[d]
			if gain <= 0.0:
				continue   # they would rather take the hit
			pairs.append([gain, a, d])
	pairs.sort_custom(func(x: Array, y: Array) -> bool:
		if absf(float(x[0]) - float(y[0])) > 1e-6:
			return float(x[0]) > float(y[0])
		return int(x[1]) * 64 + int(x[2]) < int(y[1]) * 64 + int(y[2]))
	var blocked_by: Dictionary = {}   # our index -> Array[int] of theirs
	var spent: Dictionary = {}
	for pair in pairs:
		var a: int = pair[1]
		var d: int = pair[2]
		if spent.has(d) or blocked_by.has(a):
			continue
		spent[d] = true
		var solo: Array[int] = [d]
		blocked_by[a] = solo
	# ONE BLOCKER PER ATTACKER, still, on this side of the table — see
	# `gang_defence` for the measurement that keeps it here and
	# docs/ROADMAP.md's ledger row for what lifting it would take.
	# --- resolve our combat on the model.
	var value := 0.0
	var through := 0
	var my_dead := 0        # bitmask over our indices
	var their_dead := 0
	for a in _n:
		if (attack_mask & (1 << a)) == 0:
			continue
		if not blocked_by.has(a):
			through += a_pow[a]
			continue
		var gang: Array = blocked_by[a]
		var outcome := resolve_block(a, gang, true)
		if bool(outcome[0]):
			value -= a_val[a]
			my_dead |= 1 << a
		var dead: int = outcome[1]
		for d in gang:
			if (dead & (1 << d)) != 0:
				value += d_val[d]
				their_dead |= 1 << d
		through += int(outcome[2])
	value += _fdv(through, their_life)
	if through >= their_life:
		return LOSS     # they are dead before the crack-back happens
	# --- plies 3 and 4: the crack-back, over what is left.
	# Our blockers next turn: alive, untapped now, and either left home or
	# vigilant. Their attackers next turn: alive — they UNTAP first, which
	# is the whole point.
	var my_free := 0
	for a in _n:
		if (my_dead & (1 << a)) != 0 or a_free[a] == 0:
			continue
		if (attack_mask & (1 << a)) != 0 and a_vigilant[a] == 0:
			continue
		my_free |= 1 << a
	var their_live := 0
	for d in _m:
		if (their_dead & (1 << d)) == 0 and d_can_attack[d] != 0:
			their_live |= 1 << d
	return value + _crack_back(their_live, my_free, slice)


# ------------------------------------------- plies 3 and 4: the crack-back --

## Their best counter-swing against the blockers this attack would leave
## us, as a value from OUR side of the table (so it is normally negative).
## [param their_mask] is the board they will untap; [param my_mask] the
## bodies we can still block with.
func _crack_back(their_mask: int, my_mask: int, slice: int) -> float:
	var attackers: Array[int] = []
	for d in _m:
		if (their_mask & (1 << d)) != 0:
			attackers.append(d)
	if attackers.is_empty():
		return 0.0
	# Their move list: strongest first, so the alpha-beta bound comes from
	# the swing they are most likely to make.
	attackers.sort_custom(func(x: int, y: int) -> bool:
		if d_pow[x] != d_pow[y]:
			return d_pow[x] > d_pow[y]
		return x < y)
	var moves := _their_subsets(attackers)
	# DECLINING IS ALWAYS ON THEIR LIST and it is worth exactly nothing, so
	# it is the starting bound rather than a move: a swing that costs them
	# more than it gains is one they simply do not make, and both rejected
	# approximations went wrong by assuming they always attack anyway.
	var worst := 0.0
	var free := _blockers_of(my_mask)   # one order for every swing
	_free_mask = _mask_of(free)
	for swing in moves:
		if nodes >= slice:
			break
		# Alpha-beta: `worst` is the value they have already secured, so a
		# swing our blocks can push above it can be cut the moment they do.
		_suffix = _power_after(swing)
		var score := _assign(swing, 0, free, 0, 0.0, 0, worst, slice)
		if score < worst:
			worst = score
	return worst


## Their candidate swings: the powerset while they are few, the
## strongest-first chain when they are many.
func _their_subsets(attackers: Array[int]) -> Array[Array]:
	var out: Array[Array] = []
	if attackers.size() <= FULL_SUBSET_LIMIT:
		var count := 1 << attackers.size()
		for combo in range(count - 1, 0, -1):
			var swing: Array[int] = []
			for j in attackers.size():
				if (combo & (1 << j)) != 0:
					swing.append(attackers[j])
			out.append(swing)
		return out
	for k in range(attackers.size(), 0, -1):
		out.append(attackers.slice(0, k))
	return out


## OUR best block of [param swing], as a value from our side (higher is
## better for us). [param cutoff] is the alpha-beta bound: their caller
## already has a swing worth [param cutoff] to them, so the moment our
## defence pushes this one above it the branch cannot be their choice.
func _our_best_defence(swing: Array, my_mask: int, cutoff: float,
		slice: int) -> float:
	var free := _blockers_of(my_mask)
	_free_mask = _mask_of(free)
	_suffix = _power_after(swing)
	return _assign(swing, 0, free, 0, 0.0, 0, cutoff, slice)


## Per index of [param swing]: the power of its attackers from there on —
## what [method _assign] lets through when the budget is spent.
func _power_after(swing: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(swing.size() + 1)
	out[swing.size()] = 0
	for i in range(swing.size() - 1, -1, -1):
		out[i] = out[i + 1] + d_pow[int(swing[i])]
	return out


static func _mask_of(bodies: Array[int]) -> int:
	var mask := 0
	for a in bodies:
		mask |= 1 << a
	return mask


## The bodies of [param my_mask], our best blocker first: a body that kills
## what it blocks and lives is the move that most often produces the cut.
func _blockers_of(my_mask: int) -> Array[int]:
	var free: Array[int] = []
	for a in _n:
		if (my_mask & (1 << a)) != 0:
			free.append(a)
	free.sort_custom(func(x: int, y: int) -> bool:
		if absf(a_val[x] - a_val[y]) > 1e-6:
			return a_val[x] > a_val[y]
		return x < y)
	return free


# THE BLOCKS OF ONE ATTACKER, ONCE (smoothness campaign 2026-12-01: 60-190 ms
# a declaration). [method _assign] asked [method _gangs_of] and [method
# resolve_block] again at every node for the same attacker and the same
# bodies; both are pure functions of the sealed model. The table keeps, per
# `(their attacker, our legal bodies)`, the gangs in the order [method
# _gangs_of] gives them, each with its mask and its outcome (filled when first
# needed), for one [method best_attack]. The legal bodies of a set always come
# in the one order of [method _blockers_of] when that order is a total one
# ([method _blockers_strictly_ordered]); otherwise the key also names the
# blockers' set the order was made from. The same nodes are visited in the
# same order: the answer and the node count are the ones the walk without it
# gives.
var _gang_memo: Dictionary = {}
var _gang_memo_ok := false
var _resolve_memo: Dictionary = {}     # [method _resolved]
var _blockable := PackedInt64Array()   # per attacker of theirs: our bodies that may block it
var _free_mask := 0                    # the bodies of the [method _assign] walk's `free`
var _suffix := PackedInt32Array()      # [method _power_after] of the walk's swing


## Does [method _blockers_of]'s comparison order every pair of our bodies
## the same way in any company? Two values a hair apart (within its 1e-6
## but not equal) could sort differently beside a third.
func _blockers_strictly_ordered() -> bool:
	for x in _n:
		for y in range(x + 1, _n):
			var gap := absf(a_val[x] - a_val[y])
			if gap > 0.0 and gap <= 1e-6:
				return false
	return true


## [method resolve_block] of their attacker [param d] met by our [param gang],
## once per [method best_attack] (the same gang in the same order).
func _resolved(d: int, gang: Array) -> Array:
	var key := gang.size() * 64 + d
	for a in gang:
		key = key * 33 + int(a) + 1
	var known: Variant = _resolve_memo.get(key)
	if known == null:
		known = resolve_block(d, gang, false)
		_resolve_memo[key] = known
	return known


## [method _gangs_of] for their attacker [param d] and our bodies of
## [param legal_mask] (in [param free]'s order), each as
## `[gang, mask, outcome or null]` ([member _gang_memo]).
func _gang_options(d: int, free: Array, legal_mask: int) -> Array:
	# The bodies come in [param free]'s order, a function of its set: keyed
	# by that set too unless the order is a total one.
	var whose := 0 if _gang_memo_ok else _free_mask
	var key := (whose * 32 + d) * 16777216 + legal_mask
	var known: Variant = _gang_memo.get(key)
	if known != null:
		return known
	var legal: Array[int] = []
	for entry in free:
		var a: int = entry
		if (legal_mask & (1 << a)) != 0:
			legal.append(a)
	var out: Array = []
	for gang in _gangs_of(legal, gang_bounds(d, false)):
		var mask := 0
		for a in gang:
			mask |= 1 << a
		out.append([gang, mask, null])
	_gang_memo[key] = out
	return out


## Recursive block assignment: attacker [param index] of [param swing] is
## met by nobody, by one free body, or — since 2026-09-05 — by a GANG of
## up to [member gang_limit] of them. Returns the best value WE can get
## from here; [param acc] is the value already committed and
## [param damage] the face damage already let through. Cut as soon as the
## running best beats [param cutoff], which is a value THEY would never
## choose.
##
## THE MOVE ORDER IS NONE, THEN SINGLES, THEN GANGS, and that is
## load-bearing twice over. Alpha-beta wants its bound from the move the
## shipped policy would make, and a truncated line (the budget ran out
## mid-way) then degrades to exactly the one-blocker-per-attacker answer
## this used to give rather than to something arbitrary.
func _assign(swing: Array, index: int, free: Array, used: int,
		acc: float, damage: int, cutoff: float, slice: int) -> float:
	if index >= swing.size():
		nodes += 1
		if damage >= my_life:
			return -LOSS
		return acc - _fdv(damage, my_life)
	if nodes >= slice:
		# Budget spent: finish this line with everything unblocked rather
		# than half a plan. Deterministic, and the pessimistic direction.
		var rest := damage + _suffix[index]
		nodes += 1
		if rest >= my_life:
			return -LOSS
		return acc - _fdv(rest, my_life)
	var d: int = swing[index]
	var best := -INF
	# Option 1: let it through.
	best = _assign(swing, index + 1, free, used, acc, damage + d_pow[d],
		cutoff, slice)
	if best > cutoff:
		return best
	# Options 2..n: every legal block of it, narrowest first.
	var legal_mask := _free_mask & int(_blockable[d]) & ~used
	for option in _gang_options(d, free, legal_mask):
		var gang: Array = option[0]
		var mask: int = option[1]
		if option[2] == null:
			option[2] = _resolved(d, gang)
		var outcome: Array = option[2]
		var value := acc
		if bool(outcome[0]):
			value += d_val[d]           # the attacker dies to the block
		var dead: int = outcome[1]
		for a in gang:
			if (dead & (1 << a)) != 0:
				value -= a_val[a]
		var score := 0.0
		if nodes >= slice or index + 1 >= swing.size():
			# The call would end at once — a leaf, or the budget spent and the
			# rest let through — so its answer is taken here, node and all
			# (the 20-a-side declaration made a thousand such calls a swing).
			var rest := damage + int(outcome[2]) + _suffix[index + 1]
			nodes += 1
			score = -LOSS if rest >= my_life else value - _fdv(rest, my_life)
		else:
			score = _assign(swing, index + 1, free, used | mask, value,
				damage + int(outcome[2]), cutoff, slice)
		if score > best:
			best = score
		if best > cutoff:
			return best
	return best


## Every block that may be declared against one attacker, given the bodies
## [param legal] that could legally take it: each ONE of them first (which
## is the whole of the pre-2026-09-05 move list), then the gangs, smallest
## first. Deterministic — the pool is already in a fixed order and the
## masks are walked ascending. [param bounds] is the attacker's [method
## gang_bounds]: no block of fewer than `x` or more than `y` creatures.
func _gangs_of(legal: Array[int], bounds := Vector2i.ZERO) -> Array:
	var out: Array = []
	if bounds.x <= 1:
		for a in legal:
			var one: Array[int] = [a]
			out.append(one)
	if not gang_defence or legal.size() < 2:
		return out
	var pool: Array[int] = legal.slice(0, mini(legal.size(), gang_pool))
	var most := mini(gang_limit, pool.size())
	if bounds.y > 0:
		most = mini(most, bounds.y)
	for size in range(maxi(2, bounds.x), most + 1):
		if pool.size() < _COMBOS.size() and size < 4:
			for combo in _COMBOS[pool.size()][size]:   # the same masks, ascending
				var members: Array[int] = []
				for i in pool.size():
					if (int(combo) & (1 << i)) != 0:
						members.append(pool[i])
				out.append(members)
			continue
		for combo in 1 << pool.size():
			var members: Array[int] = []
			for i in pool.size():
				if (combo & (1 << i)) != 0:
					members.append(pool[i])
			if members.size() == size:
				out.append(members)
	return out


## Per pool size (0..6) and gang size (0..3): the masks of that many bits,
## ascending — the ones [method _gangs_of]'s walk over every mask keeps.
const _COMBOS := [[[0], [], [], []], [[0], [1], [], []], [[0], [1, 2], [3], []], [[0], [1, 2, 4], [3, 5, 6], [7]], [[0], [1, 2, 4, 8], [3, 5, 6, 9, 10, 12], [7, 11, 13, 14]], [[0], [1, 2, 4, 8, 16], [3, 5, 6, 9, 10, 12, 17, 18, 20, 24], [7, 11, 13, 14, 19, 21, 22, 25, 26, 28]], [[0], [1, 2, 4, 8, 16, 32], [3, 5, 6, 9, 10, 12, 17, 18, 20, 24, 33, 34, 36, 40, 48], [7, 11, 13, 14, 19, 21, 22, 25, 26, 28, 35, 37, 38, 41, 42, 44, 49, 50, 52, 56]]]


# ------------------------------------------------------------------ leaf --

## [method AiPlayer._face_damage_value] over the model: one point of life
## per point of damage, scaled up by the share of the REMAINING total the
## hit takes, so two damage is worth 2.2 against 20 life and 4.0 against 4.
static func _fdv(dmg: int, life: int) -> float:
	if dmg <= 0:
		return 0.0
	return float(dmg) * Evaluator.W_LIFE \
		* (1.0 + float(dmg) / float(maxi(life, 1)))
