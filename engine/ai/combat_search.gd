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
##      measurement would be of two changes, not one. (A body of theirs
##      that may block several attackers takes on more, as their
##      declaration would — [method several_blocks], 2026-12-10, in all
##      three readings at once.)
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
## and in docs/ROADMAP.md, "The gang block". NARROWED AGAIN 2026-12-10
## ([member AiProfile.reads_several_blocks]): the OTHER direction — one
## body on several attackers, a body that may block more than one (CR
## 509.1b) — is read on both sides, in both plies, by the combat study and
## by the cohort and lethal readings ([method several_blocks], [method
## resolve_several]), as the live declaration (`MultiBlocks.extend`)
## chooses it: a greedy pass over the one-to-one answer, not a search of
## every many-to-many block, and a body in a gang never takes a second
## attacker. Ply 4 reads it at full leaves only (a budget-truncated line
## stays pessimistic), and two tramplers on one body spill as
## `MultiBlocks.fight_of` reads them, each against the others' damage.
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

const GAZE_READS := preload("res://engine/ai/gaze_reads.gd")   # campaign 2026-12-19, hgaze (counts_the_gaze)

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

## WHO DIVIDES A BLOCKED ATTACKER'S DAMAGE (campaign 2026-12-18, oai;
## [member AiProfile.reads_formations], [member
## AiProfile.reads_their_formations]): Defensive Formation — "Rather than
## the attacking player, you assign the combat damage of each creature
## attacking you" — on OUR side (`_a_divides`: their attacker's damage
## among our blockers is ours to divide) or on THEIRS (`_d_divides`:
## our attacker's among theirs). The defending side then spreads it to kill
## the fewest ([method _divided_dead]) and nothing tramples over its
## blockers. Both false — the attacker divides — on a model built by hand
## and with the switch off, which is the model as it always was. Two flags
## of the public board (a Formation in play), set by [method set_divides];
## private, so the model's public fields stay the flat per-creature arrays
## `tests/ai/test_ai_crack_back_2026_09_05.gd` pins.
var _a_divides := false
var _d_divides := false


## Who divides: [param ours] — we divide their attackers' damage among our
## blockers; [param theirs] — they divide ours among theirs.
func set_divides(ours: bool, theirs: bool) -> void:
	_a_divides = ours
	_d_divides = theirs


## Does [method resolve_block] read [member a_kills] and [member d_kills]
## ([member AiProfile.counts_the_gaze])?
func set_kills(on: bool) -> void:
	_reads_kills = on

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

## THE DEFENDER'S OTHER ANSWER (campaign 2026-12-11, fplay P4;
## [member AiProfile.breaths_in_crack_back]). Ply 2 is the greedy
## one-blocker model, and it may have a body chump our attacker where the
## defender would rather take the whole hit and swing back for the game:
## a Carrion Ants grown to 4/5 at our 3 life against two Grizzly Bears.
## With this on, the attack is also read with NO block at all, and where
## that line kills us on the swing back (and leaves them alive) it is the
## one priced. Only the line that loses the game is taken, so every other
## reading of ply 2 stands. The caller leaves it off when an attacker of ours
## must be blocked (a Lure): there is no such line. `false` is the model as
## it was.
var no_block_line := false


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
## THE SIZE A CREATURE FIGHTS AT (issues #40 and #43, 2026-12-31;
## engine/ai/fight_sizes.gd `dress`), by cell (row a, column d): what the
## block itself does to the two bodies before any damage, as
## `[on the attacker, once per blocker?, on the blocker]` of
## `Vector3i(power, toughness, 1: gains first strike)` — our attack in
## [member grow_ours], theirs in [member grow_theirs]: a direction the pair
## matrices cannot hold. [member a_home], by our index, is what our body has
## MORE at home than in the attack this model was read for (a Giant
## Tortoise). All three empty for nearly every board, and then unread.
var grow_ours: Dictionary = {}
var grow_theirs: Dictionary = {}
var a_home: Dictionary = {}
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
## WHAT A FIGHT KILLS WHATEVER THE DAMAGE (campaign 2026-12-19, hgaze;
## [member AiProfile.counts_the_gaze], engine/ai/gaze_reads.gd), row a,
## column d: the ways our a's fight destroys their d (`a_kills`) and their
## d's fight destroys our a (`d_kills`) — `GazeReads.GAZE` (the gaze: at end
## of combat, whatever happens after the blocks), `VENOM` (by any damage it
## lands), `SWEEP` (at end of combat, if it is still there). [method
## resolve_block] reads them for every block, a gang of one included, an
## immune body ([member a_immune]) living through them. Read only once
## [method set_kills] turns them on (all zeros with the switch off, sized
## one per pair as every other matrix here); a model built by hand reads
## none: the model as it was.
var a_kills: PackedByteArray = PackedByteArray()
var d_kills: PackedByteArray = PackedByteArray()
var _reads_kills := false
## WHAT EACH HIT TAKES BESIDES LIFE (issue #58, [member
## AiProfile.counts_hits], engine/ai/hit_reads.gd): in stat points, for a
## body of ours whose damage reaches them (`a_hit`) and one of theirs whose
## damage reaches us (`d_hit`) — a card, a land, a poison counter. All zeros
## with the switch off, and an empty array reads as none.
var a_hit: PackedFloat32Array = PackedFloat32Array()
var d_hit: PackedFloat32Array = PackedFloat32Array()
var _a_hits := false   # [method seal]: any of them above zero
var _d_hits := false
## [method _resolve_damage]'s by-products for [method _with_kills]: the
## blockers the attacker's damage landed on, and the blockers whose damage
## landed on the attacker, as bit masks over the gang's model indices.
var _given := 0
var _struck := 0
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

## ONE BODY ON SEVERAL ATTACKERS (campaign 2026-12-10, [member
## AiProfile.reads_several_blocks]; CR 509.1b): how many attackers each
## body may block — 1, N, or -1 for any number ([method
## MtgGame.blocks_allowed]: Two-Headed Giant of Foriys, Wall of Glare, High
## Ground...). All 1 with the switch off, and an empty array reads as 1, so
## the model is the one-attacker-a-body model it always was and [method
## several_blocks] never fires. Read by [method several_blocks].
var a_blocks: PackedInt32Array = PackedInt32Array()
var d_blocks: PackedInt32Array = PackedInt32Array()

var my_life := 20
var their_life := 20
## The life damage cannot take them below — an Ali from Cairo or a Worship
## of theirs (issue #44, engine/ai/life_floors.gd); 0 for none.
var their_floor := 0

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


## The life [param damage] costs the defending side: all of it, or what
## stands above [member their_floor] when they defend.
func lost(damage: int, ours_attacks: bool) -> int:
	if not ours_attacks or their_floor <= 0:
		return damage
	return mini(damage, maxi(their_life - their_floor, 0))


## Called by [method AiPlayer._build_combat_model] once the arrays are
## filled: caches the two counts the tree indexes with.
func seal() -> void:
	_n = a_pow.size()
	_m = d_pow.size()
	_a_several = _several_rows(a_blocks, _n)
	_d_several = _several_rows(d_blocks, _m)
	_a_hits = a_hit.size() == _n and _any_above_zero(a_hit)
	_d_hits = d_hit.size() == _m and _any_above_zero(d_hit)


static func _any_above_zero(row: PackedFloat32Array) -> bool:
	for value in row:
		if value > 0.0:
			return true
	return false


## What the hit of [param attacker] takes besides life once [param damage]
## of it gets through ([member a_hit], [member d_hit]).
func hit_of(attacker: int, damage: int, ours_attacks: bool) -> float:
	if damage <= 0 or not (_a_hits if ours_attacks else _d_hits):
		return 0.0
	return a_hit[attacker] if ours_attacks else d_hit[attacker]


## Could a body of theirs that may attack next turn take something with a
## hit? The crack-back is worth reading then whatever our life
## ([method AiPlayer._search_hold_back_with]).
func their_hits_matter() -> bool:
	if _d_hits:
		for d in _m:
			if d_hit[d] > 0.0 and d_can_attack[d] != 0:
				return true
	return false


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
func resolve_block(attacker: int, blockers: Array, ours_attacks: bool,
		their_swing := false) -> Array:
	var sized: Array = []
	if not blockers.is_empty() and (not a_home.is_empty() \
			or not (grow_ours if ours_attacks else grow_theirs).is_empty()):
		sized = _put_on_sizes(attacker, blockers, ours_attacks)
	var outcome := _resolve_damage(attacker, blockers, ours_attacks)
	if _reads_kills and not blockers.is_empty():
		outcome = _with_kills(attacker, blockers, ours_attacks, outcome, their_swing)
	if not sized.is_empty():
		_take_off_sizes(sized)
	return outcome


## The bodies of ONE block at the size they fight at ([member grow_ours],
## [member a_home]), written into the arrays for as long as
## [method resolve_block] reads them; returns what they held.
func _put_on_sizes(attacker: int, blockers: Array, ours_attacks: bool) -> Array:
	var kept: Array = []
	var table := grow_ours if ours_attacks else grow_theirs
	var on_attacker := Vector3i.ZERO
	var once := Vector3i.ZERO
	for b in blockers:
		var cell := attacker * _m + int(b) if ours_attacks else int(b) * _m + attacker
		var on_blocker: Vector3i = Vector3i.ZERO if ours_attacks else a_home.get(int(b), Vector3i.ZERO)
		var fight: Variant = table.get(cell)
		if fight != null:
			on_blocker += fight[2]
			if bool(fight[1]):
				on_attacker += fight[0]
			elif once == Vector3i.ZERO:
				once = fight[0]
		if on_blocker == Vector3i.ZERO:
			continue
		var hits := hit_ours if ours_attacks else hit_theirs
		var bare := d_pow[b] if ours_attacks else a_pow[b]
		kept.append([ours_attacks, int(b), cell, hits[cell]])
		# (A blow that is prevented stays prevented, however big.)
		if hits[cell] > 0 or bare <= 0:
			_set_hit(ours_attacks, cell, maxi(hits[cell] + on_blocker.x, 0))
		_resize(not ours_attacks, int(b), on_blocker, 1)
		kept.back().append(on_blocker)
	on_attacker += once
	if on_attacker != Vector3i.ZERO:
		_resize(ours_attacks, attacker, on_attacker, 1)
		kept.append([ours_attacks, attacker, -1, 0, on_attacker])
	return kept


func _take_off_sizes(kept: Array) -> void:
	for row in kept:
		if int(row[2]) < 0:
			_resize(bool(row[0]), int(row[1]), row[4], -1)
		else:
			_set_hit(bool(row[0]), int(row[2]), int(row[3]))
			_resize(not bool(row[0]), int(row[1]), row[4], -1)


func _set_hit(ours_attacks: bool, cell: int, value: int) -> void:
	if ours_attacks:
		hit_ours[cell] = value
	else:
		hit_theirs[cell] = value


## [param change] added to ([param by] 1) or taken from (-1) body [param
## index] of our side when [param ours]. First strike is counted up and
## down, so a body that has its own keeps it.
func _resize(ours: bool, index: int, change: Vector3i, by: int) -> void:
	if ours:
		a_pow[index] += change.x * by
		a_soak[index] += change.y * by
		if index < a_tough.size():
			a_tough[index] += change.y * by
		if change.z > 0:
			a_first[index] += by
	else:
		d_pow[index] += change.x * by
		d_soak[index] += change.y * by
		if index < d_tough.size():
			d_tough[index] += change.y * by
		if change.z > 0:
			d_first[index] += by


## [method resolve_block]'s damage, as it always was; it also leaves which
## bodies were hit, and which hit back, in [member _given] and [member _struck].
func _resolve_damage(attacker: int, blockers: Array, ours_attacks: bool) -> Array:
	_given = 0
	_struck = 0
	var atk_pow := maxi(a_pow[attacker] if ours_attacks else d_pow[attacker], 0)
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
		_struck = _first_strikers(attacker, blockers, atk_first, ours_attacks, shrink)
		return [true, 0, 0]
	# ...and a body that REGENERATES from that first strike lives, but
	# leaves combat having dealt nothing (CR 701.15a, 2026-10-03): the
	# shield used to count as immunity alone, and a Drudge Skeletons
	# struck down by Tundra Wolves still killed them afterwards.
	if pre > 0 and pre >= atk_soak and _regen_of_attacker(attacker, ours_attacks) != 0:
		_struck = _first_strikers(attacker, blockers, atk_first, ours_attacks, shrink)
		return [false, 0, 0]
	# --- 2. the damage order, then lethal-first down it (CR 510.1c).
	var remaining := atk_pow
	var dead := gone
	var knocked := 0   # regenerated out of combat by this damage (CR 701.15a)
	var order: Array[int] = []
	# ...unless the DEFENDING side divides it (Defensive Formation, [member
	# set_divides]): the fewest deaths, nothing through.
	if (_d_divides if ours_attacks else _a_divides):
		var divided := _divided_dead(attacker, blockers, atk_pow, ours_attacks, shrink)
		dead |= divided.x
		knocked |= divided.y
		remaining = 0
		if _reads_kills:
			_given = _divided_onto(attacker, blockers, atk_pow, ours_attacks, divided)
	else:
		order = _damage_order(attacker, blockers, atk_pow, ours_attacks, shrink)
	for b in order:
		var need: int = _soak_of(b, ours_attacks) - int(shrink.get(b, 0))
		var give := mini(remaining, maxi(need, 0))
		remaining -= give
		if _raw_onto_blocker(attacker, b, ours_attacks) <= 0:
			continue      # protection or a prevention shield: the damage lands as 0
		if give > 0:
			_given |= 1 << b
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
		var blow := _raw_back(attacker, b, ours_attacks, shrink)
		back += blow
		if blow > 0:
			_struck |= 1 << b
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
		var landed := lost(atk_pow, ours_attacks)
		if landed >= life or float(landed) > killed_value + through:
			_given = 0
			_struck = 0
			for b in blockers:
				if _raw_back(attacker, b, ours_attacks, shrink) > 0:
					_struck |= 1 << b
			return [atk_immune == 0 and total >= maxi(1, atk_soak), 0, atk_pow]
	return [atk_dies, dead, through]


## THE FIGHT'S OWN KILLS on top of [param outcome], [method _resolve_damage]'s
## `[attacker dies, dead blockers, through]` (campaign 2026-12-19, hgaze;
## [member a_kills]). The attacker's GAZE takes every blocker it touches, a
## blocker's takes the attacker — at end of combat, so a body struck down by
## first strike still gazed at the block; VENOM takes a body its damage
## landed on ([member _given], [member _struck]); a SWEEP takes the other
## side when its creature lives through the damage. An immune body (a shield
## in reach, indestructible) lives through all three. What gets through is
## the damage's.
##
## [param their_swing] — the crack-back's own ply ([method _resolved]: their
## survivors swinging at what our attack leaves home) — reads their
## attacker's fight on our bodies and NOT our blockers' fight on their
## attacker. Measured, not argued (campaign 2026-12-19, hgaze): credited
## there, our Cockatrice at home made every crack-back cost them a body, the
## search's opponent then "would not swing", and the Sorcerer and the Wizard
## sent their second Cockatrice in at 5 life and were swung down to 1 — the
## search prices life near the end as it always has, and a forecast of THEIR
## choice keeps the side of the doubt it always kept. The forward combat and
## the combat study read both directions.
func _with_kills(attacker: int, blockers: Array, ours_attacks: bool, outcome: Array,
		their_swing := false) -> Array:
	var atk_dies := bool(outcome[0])
	var dead := int(outcome[1])
	var atk_immune := a_immune[attacker] if ours_attacks else d_immune[attacker]
	for b in blockers:
		var bit := 1 << int(b)
		var on_blocker := _kinds_on(attacker, int(b), ours_attacks, true)
		if on_blocker != 0 and (dead & bit) == 0 and _immune_of(int(b), ours_attacks) == 0:
			if (on_blocker & GAZE_READS.GAZE) != 0 \
					or ((on_blocker & GAZE_READS.VENOM) != 0 and (_given & bit) != 0) \
					or ((on_blocker & GAZE_READS.SWEEP) != 0 and not bool(outcome[0])):
				dead |= bit
		var on_attacker := 0 if their_swing else _kinds_on(attacker, int(b), ours_attacks, false)
		if on_attacker != 0 and not atk_dies and atk_immune == 0:
			if (on_attacker & GAZE_READS.GAZE) != 0 \
					or ((on_attacker & GAZE_READS.VENOM) != 0 and (_struck & bit) != 0) \
					or ((on_attacker & GAZE_READS.SWEEP) != 0 and (int(outcome[1]) & bit) == 0):
				atk_dies = true
	return [atk_dies, dead, outcome[2]]


## [member a_kills] / [member d_kills] for one block: the attacker's kinds on
## [param blocker] when [param of_attacker], else the blocker's on the attacker.
func _kinds_on(attacker: int, blocker: int, ours_attacks: bool, of_attacker: bool) -> int:
	if ours_attacks:   # our attacker, their blocker: the cell (attacker, blocker)
		return a_kills[attacker * _m + blocker] if of_attacker else d_kills[attacker * _m + blocker]
	# their attacker, our blocker: the cell (blocker, attacker)
	return d_kills[blocker * _m + attacker] if of_attacker else a_kills[blocker * _m + attacker]


## The first strikers of the gang whose blow lands on the attacker before it
## strikes (CR 510.4), as a mask: what [member _struck] holds when the first
## strike decides the fight.
func _first_strikers(attacker: int, blockers: Array, atk_first: int, ours_attacks: bool,
		shrink: Dictionary) -> int:
	var mask := 0
	if atk_first != 0:
		return mask
	for b in blockers:
		if _blocker_first(b, ours_attacks) != 0 and _raw_back(attacker, b, ours_attacks, shrink) > 0:
			mask |= 1 << b
	return mask


## Where the DEFENDER'S division ([method _divided_dead]) puts [param power]:
## the body it gives up ([param divided] `.x`), or none when a body that
## cannot be finished takes it all; else — every body living through its
## share — the one its damage spreads over first, the least worth: what a
## VENOM attacker's damage lands on ([member _given]).
func _divided_onto(attacker: int, blockers: Array, power: int, ours_attacks: bool,
		divided: Vector2i) -> int:
	if power <= 0:
		return 0
	if divided.x != 0:
		return divided.x
	var cheapest := -1
	for b in blockers:
		if _raw_onto_blocker(attacker, b, ours_attacks) <= 0 or _immune_of(b, ours_attacks) != 0:
			return 0   # a body the damage cannot finish takes it all
		if cheapest < 0 or _value_of(b, ours_attacks) < _value_of(cheapest, ours_attacks) - 1e-9:
			cheapest = b
	return (1 << cheapest) if cheapest >= 0 else 0


## THE DEFENDER'S DIVISION of [param power] among [param blockers] (Defensive
## Formation; [method set_divides]): `(dead, knocked)` bitmasks, as the defending
## pilot divides it ([method AiPlayer.assign_combat_damage]'s free division)
## — a body the damage cannot finish (already dying, immune, the damage
## prevented) takes it all, nobody dies (a regenerator that takes lethal is
## knocked out of the combat, CR 701.15a); else nobody when every body's room
## below lethal holds it; else the ONE body worth least. Ties on model index.
func _divided_dead(attacker: int, blockers: Array, power: int, ours_attacks: bool,
		shrink: Dictionary) -> Vector2i:
	if power <= 0:
		return Vector2i.ZERO
	var room := 0
	for b in blockers:
		var left: int = _soak_of(b, ours_attacks) - int(shrink.get(b, 0))
		if left <= 0 or _raw_onto_blocker(attacker, b, ours_attacks) <= 0:
			return Vector2i.ZERO
		if _immune_of(b, ours_attacks) != 0:
			var regen := power >= left and _regen_of_blocker(b, ours_attacks) != 0
			return Vector2i(0, (1 << b) if regen else 0)
		room += left - 1
	if room >= power:
		return Vector2i.ZERO
	var cheapest := -1
	for b in blockers:
		if cheapest < 0 or _value_of(b, ours_attacks) < _value_of(cheapest, ours_attacks) - 1e-9:
			cheapest = b
	return Vector2i(1 << cheapest, 0)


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


# ------------------------------------------ one body on several attackers --
#
# Campaign 2026-12-10, [member AiProfile.reads_several_blocks] (CR 509.1b,
# CR 510.1a). The live declaration lets a body that may block more than one
# attacker take on several (engine/ai/multi_blocks.gd, `MultiBlocks.extend`)
# and divides its damage to kill the most worth (`MultiBlocks.split`). The
# two functions below are the same reading over this model, so the
# forward combat (ply 2, [AiCombatStudy]'s exchange) and our blocks of the
# crack-back (ply 4, the study's reply) see what the declaration would do.

## The least an extra block must add, as `MultiBlocks.MARGIN`.
const SEVERAL_MARGIN := 0.25
## A point of damage when the defender only asks what it can STOP (the
## study's `damage_only` lethal count): more than any board is worth.
const DAMAGE_POINT := 1000.0
## The kill set is enumerated up to this many attackers, as
## `MultiBlocks.SUBSET_LIMIT`; above it the body's damage goes by worth.
const SEVERAL_SUBSET_LIMIT := 8

var _a_several := 0          # our bodies that may block more than one attacker
var _d_several := 0          # ...and theirs ([method seal])
var _several_memo: Dictionary = {}   # [method resolve_several], per model


## The bodies of a side whose [param rows] say they may block more than one
## attacker, as a bit mask over [param count] bodies.
static func _several_rows(rows: PackedInt32Array, count: int) -> int:
	var mask := 0
	for i in mini(rows.size(), count):
		if rows[i] != 1 and rows[i] != 0:
			mask |= 1 << i
	return mask


static func _count_bits(mask: int) -> int:
	var n := 0
	while mask != 0:
		mask &= mask - 1
		n += 1
	return n


## The DEFENDING side's bodies that may block more than one attacker — theirs
## when [param ours_attacks], ours otherwise — as a bit mask (0: the reading
## cannot fire on this model).
func several_bodies(ours_attacks: bool) -> int:
	return _d_several if ours_attacks else _a_several


## [param body] — THEIRS when [param ours_attacks], ours otherwise — alone in
## front of every attacker in the bit mask [param attackers]. Returns `[bit
## mask of the attackers that die, body dies, damage that gets past]`: the
## model's restatement of `MultiBlocks.fight_of` and its kill set, so the
## model and the declaration agree. Each attacker lands its whole power on
## the body (prevention as [method _raw_onto_blocker] reads it); flanking
## shrinks the body first (CR 702.25, its toughness at 0 or below kills it
## whatever shields it, CR 704.5f); first strike both ways (CR 510.4: an
## attacker the body kills first never strikes; a body struck down first
## kills nothing, and one regenerated by that damage leaves combat having
## dealt none, CR 701.15a); the body divides its power to kill the most
## worth (CR 510.1a — its request spills freely), ties to the cheaper set;
## a trampler spills what is left over the body's toughness after the
## others' damage, at its worst for the defender (CR 702.19b). Growth when
## blocked counts once (one blocker each). Memoised for the model's life.
func resolve_several(body: int, attackers: int, ours_attacks: bool) -> Array:
	var key := (body * 2 + (1 if ours_attacks else 0)) * 4294967296 + attackers
	var known: Variant = _several_memo.get(key)
	if known != null:
		return known
	var pows := a_pow if ours_attacks else d_pow
	var soaks := a_soak if ours_attacks else d_soak
	var firsts := a_first if ours_attacks else d_first
	var immunes := a_immune if ours_attacks else d_immune
	var tramples := a_trample if ours_attacks else d_trample
	var targets: Array[int] = []
	for a in (_n if ours_attacks else _m):
		if (attackers & (1 << a)) != 0:
			targets.append(a)
	var shrink := 0
	if _flank_count(body, not ours_attacks) == 0:
		for a in targets:
			shrink += _flank_count(a, ours_attacks)
	var left := _soak_of(body, ours_attacks) - shrink
	var immune := _immune_of(body, ours_attacks) != 0
	var gone := shrink > 0 and (_tough_of(body, ours_attacks) <= shrink or (left <= 0 and not immune))
	var hits := PackedInt32Array()
	var powers := PackedInt32Array()
	var needs := PackedInt32Array()
	var assigned := 0
	var early := 0
	for a in targets:
		var grown := _growth_of(a, ours_attacks)
		var power := maxi(pows[a] + grown, 0)
		powers.append(power)
		var hit := power if _raw_onto_blocker(a, body, ours_attacks) > 0 else 0
		hits.append(hit)
		assigned += power
		if firsts[a] != 0:
			early += hit
		var need := soaks[a] + grown
		var finishable := need > 0 and immunes[a] == 0 and _raw_onto(a, body, ours_attacks) > 0
		needs.append(need if finishable else -1)
	var own_first := _blocker_first(body, ours_attacks) != 0
	var gone_early := gone or (not own_first and not immune and early > 0 and early >= left)
	var knocked := not gone and not own_first and immune and early > 0 and early >= left \
		and _regen_of_blocker(body, ours_attacks) != 0
	var killed := 0
	if not gone_early and not knocked:
		var points := maxi((d_pow[body] if ours_attacks else a_pow[body]) - shrink, 0)
		killed = _kill_set(targets, needs, points, ours_attacks)
	var incoming := early
	for i in targets.size():
		var a := targets[i]
		if firsts[a] != 0:
			continue
		if own_first and (killed & (1 << a)) != 0:
			continue   # dead in the first-strike step before it struck
		incoming += hits[i]
	var dies := gone or (not immune and incoming >= left)
	var through := 0
	for i in targets.size():
		var a := targets[i]
		if tramples[a] == 0:
			continue
		if own_first and (killed & (1 << a)) != 0 and firsts[a] == 0:
			continue
		if gone_early:
			through += powers[i]
			continue
		var rest := assigned - powers[i]
		through += maxi(powers[i] - maxi(left - rest, 0), 0)
	var out := [killed, dies, through]
	_several_memo[key] = out
	return out


## The attackers among [param targets] that [param points] of the body's
## damage kills when divided to kill the most worth ([param needs]: what
## each needs, -1 for one it cannot finish). Ties go to the set that spends
## fewer points; above [constant SEVERAL_SUBSET_LIMIT] targets, by worth.
func _kill_set(targets: Array[int], needs: PackedInt32Array, points: int,
		ours_attacks: bool) -> int:
	var vals := a_val if ours_attacks else d_val
	if targets.size() > SEVERAL_SUBSET_LIMIT:
		var order: Array[int] = []
		for i in targets.size():
			order.append(i)
		order.sort_custom(func(x: int, y: int) -> bool:
			var wx := vals[targets[x]] if needs[x] > 0 else 0.0
			var wy := vals[targets[y]] if needs[y] > 0 else 0.0
			if absf(wx - wy) > 1e-9:
				return wx > wy
			return x < y)
		var budget_left := points
		var greedy := 0
		for i in order:
			if needs[i] > 0 and needs[i] <= budget_left:
				greedy |= 1 << targets[i]
				budget_left -= needs[i]
		return greedy
	var best_mask := 0
	var best_worth := 0.0
	var best_cost := 0
	for mask in range(1, 1 << targets.size()):
		var cost := 0
		var worth := 0.0
		var ok := true
		for i in targets.size():
			if (mask & (1 << i)) == 0:
				continue
			if needs[i] <= 0:
				ok = false
				break
			cost += needs[i]
			worth += vals[targets[i]]
		if not ok or cost > points:
			continue
		if worth > best_worth + 0.000001 \
				or (is_equal_approx(worth, best_worth) and best_mask != 0 and cost < best_cost):
			best_worth = worth
			best_mask = mask
			best_cost = cost
	var out := 0
	for i in targets.size():
		if (best_mask & (1 << i)) != 0:
			out |= 1 << targets[i]
	return out


## THE EXTRA BLOCKS: the defending side's bodies that may block more than one
## attacker — theirs when [param ours_attacks], ours otherwise — take on
## further attackers of [param attack_mask] the way `MultiBlocks.extend`
## chooses them for the live declaration. [param gangs] holds, per attacker
## (the attacking side's index), the bit mask of the defending bodies
## already blocking it; [param free_mask] the defending bodies that may
## block at all. Bodies go in index order (battlefield order). A body in a
## gang, or on an attacker whose damage is dealt as though unblocked, is
## left alone. A body already on one attacker adds the open attacker that
## most improves its score ([method _several_score]) by more than [constant
## SEVERAL_MARGIN], up to its allowance; a body left home takes the best
## pair it LIVES through when that beats staying home (the plan's refusal of
## a single block stands). Open: nobody blocks it, the body may legally,
## no "two or more" minimum, not dealt as though unblocked. [param
## damage_first]: the defender asks only what it can stop (the lethal
## count). Returns `{body: bit mask of the attackers it blocks}` for every
## body that changed; [param gangs] is not written. Public information
## only, no RNG.
func several_blocks(attack_mask: int, gangs: PackedInt64Array, free_mask: int,
		ours_attacks: bool, damage_first := false) -> Dictionary:
	var out := {}
	var bodies := several_bodies(ours_attacks) & free_mask
	if bodies == 0 or _count_bits(attack_mask) < 2:
		return out
	var allow := d_blocks if ours_attacks else a_blocks
	var bypass := a_bypass if ours_attacks else d_bypass
	var count := _n if ours_attacks else _m
	var work := gangs.duplicate()
	for body in (_m if ours_attacks else _n):
		var bit := 1 << body
		if (bodies & bit) == 0:
			continue
		var cap: int = allow[body]
		if cap < 0:
			cap = _count_bits(attack_mask)
		var current := 0
		var skip := false
		for a in count:
			if (attack_mask & (1 << a)) == 0 or (int(work[a]) & bit) == 0:
				continue
			current |= 1 << a
			if int(work[a]) != bit or (a < bypass.size() and bypass[a] != 0):
				skip = true   # a gang's, or a blow no block soaks
		if skip or _count_bits(current) >= cap:
			continue
		var open: Array[int] = []
		for a in count:
			if (attack_mask & (1 << a)) == 0 or int(work[a]) != 0:
				continue
			if (a < bypass.size() and bypass[a] != 0) or gang_bounds(a, ours_attacks).x > 1:
				continue
			var legal := block_ours[a * _m + body] if ours_attacks else block_theirs[body * _m + a]
			if legal != 0:
				open.append(a)
		if open.is_empty():
			continue
		var chosen := current
		if chosen == 0:
			chosen = _several_pair(body, open, work, attack_mask, ours_attacks, damage_first)
			if chosen == 0:
				continue
		while _count_bits(chosen) < cap:
			var best := -1
			var best_value := _several_score(body, chosen, work, attack_mask, ours_attacks,
				damage_first) + SEVERAL_MARGIN
			for a in open:
				if (chosen & (1 << a)) != 0:
					continue
				var value := _several_score(body, chosen | (1 << a), work, attack_mask,
					ours_attacks, damage_first)
				if value > best_value:
					best_value = value
					best = a
			if best < 0:
				break
			chosen |= 1 << best
		if chosen == current:
			continue
		out[body] = chosen
		for a in count:
			if (chosen & (1 << a)) != 0:
				work[a] = bit
	return out


## A body left home: the best pair of [param open] attackers it lives through
## that beats staying home (`MultiBlocks._first_pair`), as a mask; 0 for none.
func _several_pair(body: int, open: Array[int], work: PackedInt64Array, attack_mask: int,
		ours_attacks: bool, damage_first: bool) -> int:
	var best := 0
	var best_value := _several_score(body, 0, work, attack_mask, ours_attacks, damage_first) \
		+ SEVERAL_MARGIN
	for i in open.size():
		for j in range(i + 1, open.size()):
			var pair := (1 << open[i]) | (1 << open[j])
			if bool(resolve_several(body, pair, ours_attacks)[1]):
				continue
			var value := _several_score(body, pair, work, attack_mask, ours_attacks, damage_first)
			if value > best_value:
				best_value = value
				best = pair
	return best


## What [param body] in front of [param targets] (nothing else in [param
## work] changing) is worth to its side (`MultiBlocks.score`): the attackers
## it kills, less the body if it dies, less the clock-scaled face damage the
## whole attack still lands — the body's spill plus every attacker nobody
## else blocks — and the game when that is lethal.
func _several_score(body: int, targets: int, work: PackedInt64Array, attack_mask: int,
		ours_attacks: bool, damage_first: bool) -> float:
	var fight := resolve_several(body, targets, ours_attacks)
	var vals := a_val if ours_attacks else d_val
	var pows := a_pow if ours_attacks else d_pow
	var value := 0.0
	var through := int(fight[2])
	for a in (_n if ours_attacks else _m):
		var bit := 1 << a
		if (int(fight[0]) & bit) != 0:
			value += vals[a]
		if (attack_mask & bit) == 0 or (targets & bit) != 0:
			continue
		if (int(work[a]) & ~(1 << body)) == 0:
			through += pows[a]
	through = lost(through, ours_attacks)
	if bool(fight[1]):
		value -= d_val[body] if ours_attacks else a_val[body]
	var life := their_life if ours_attacks else my_life
	if damage_first:
		value -= DAMAGE_POINT * float(through)
	if through >= life:
		return value - LOSS
	return value if damage_first else value - _fdv(through, life)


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
			var gain := _fdv(lost(soaked, true), their_life)
			if a_trample[a] == 0 or soaked >= a_pow[a]:
				gain += hit_of(a, soaked, true)   # ...and what the hit would take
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
	# docs/ROADMAP.md's ledger row for what lifting it would take — except
	# that a body of theirs that may block several of our attackers takes on
	# more, as their declaration would (campaign 2026-12-10, [method
	# several_blocks]).
	var several := _their_several(attack_mask, blocked_by)
	var covered := 0
	for body in several:
		covered |= int(several[body])
	# --- resolve our combat on the model.
	var value := 0.0
	var through := 0
	var my_dead := 0        # bitmask over our indices
	var their_dead := 0
	for body in several:
		var fight := resolve_several(int(body), int(several[body]), true)
		for a in _n:
			if (int(fight[0]) & (1 << a)) != 0:
				value -= a_val[a]
				my_dead |= 1 << a
		if bool(fight[1]):
			value += d_val[int(body)]
			their_dead |= 1 << int(body)
		through += int(fight[2])
	for a in _n:
		if (attack_mask & (1 << a)) == 0 or (covered & (1 << a)) != 0:
			continue
		if not blocked_by.has(a):
			through += a_pow[a]
			value += hit_of(a, a_pow[a], true)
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
		value += hit_of(a, int(outcome[2]), true)
	through = lost(through, true)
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
	var total := value + _crack_back(their_live, my_free, slice)
	if no_block_line and (not blocked_by.is_empty() or not several.is_empty()) \
			and total > -LOSS * 0.5:
		total = minf(total, _unblocked_line(attack_mask, slice))
	return total


## [member no_block_line]: [param attack_mask] with no block at all — every
## attacker's power to their face, nobody dead, and their whole board
## swinging back at the bodies left home. The value when that line kills
## us (and not them), INF otherwise.
func _unblocked_line(attack_mask: int, slice: int) -> float:
	var through := 0
	for a in _n:
		if (attack_mask & (1 << a)) == 0:
			continue
		through += a_pow[a]
	through = lost(through, true)
	if through >= their_life:
		return INF
	var my_free := 0
	for a in _n:
		if a_free[a] == 0 or ((attack_mask & (1 << a)) != 0 and a_vigilant[a] == 0):
			continue
		my_free |= 1 << a
	var their_live := 0
	for d in _m:
		if d_can_attack[d] != 0:
			their_live |= 1 << d
	var line := _fdv(through, their_life) + _crack_back(their_live, my_free, slice)
	return line if line <= -LOSS * 0.5 else INF


## Ply 2's extra blocks: [method several_blocks] over the one-to-one pairing
## [param blocked_by] (our index -> Array of theirs), their untapped bodies
## free. Empty when no body of theirs may block more than one attacker.
func _their_several(attack_mask: int, blocked_by: Dictionary) -> Dictionary:
	if _d_several == 0:
		return {}
	var gangs := PackedInt64Array()
	gangs.resize(_n)
	gangs.fill(0)
	for a in blocked_by:
		for d in blocked_by[a]:
			gangs[int(a)] |= 1 << int(d)
	var free := 0
	for d in _m:
		if d_free[d] != 0:
			free |= 1 << d
	return several_blocks(attack_mask, gangs, free, true)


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
		_hits_after = _hits_from(swing)
		_begin_several(swing)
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
	_hits_after = _hits_from(swing)
	_begin_several(swing)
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


## ...and what their hits would take besides life from there on
## ([member d_hit]).
func _hits_from(swing: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(swing.size() + 1)
	out.fill(0.0)
	if _d_hits:
		for i in range(swing.size() - 1, -1, -1):
			out[i] = out[i + 1] + hit_of(int(swing[i]), d_pow[int(swing[i])], false)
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
var _hits_after := PackedFloat32Array()   # ...and its [method _hits_from]
var _several_on := false               # ply 4 reads our extra blocks ([method _several_leaf])
var _swing_mask := 0                   # ...the swing as a mask over their bodies
var _leaf_gangs := PackedInt64Array()  # ...and, per attacker of theirs, our bodies on it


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
		known = resolve_block(d, gang, false, true)   # their swing (see _with_kills)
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
		if _several_on:
			return _several_leaf(acc, damage)   # our extra blocks (campaign 2026-12-10)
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
		return acc - _hits_after[index] - _fdv(rest, my_life)
	var d: int = swing[index]
	var best := -INF
	# Option 1: let it through.
	best = _assign(swing, index + 1, free, used, acc - hit_of(d, d_pow[d], false),
		damage + d_pow[d], cutoff, slice)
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
		var value := acc - hit_of(d, int(outcome[2]), false)
		if bool(outcome[0]):
			value += d_val[d]           # the attacker dies to the block
		var dead: int = outcome[1]
		for a in gang:
			if (dead & (1 << a)) != 0:
				value -= a_val[a]
		var score := 0.0
		if _several_on:
			_leaf_gangs[d] = mask   # the walk's block, for [method _several_leaf]
		if nodes >= slice or index + 1 >= swing.size():
			# The call would end at once — a leaf, or the budget spent and the
			# rest let through — so its answer is taken here, node and all
			# (the 20-a-side declaration made a thousand such calls a swing).
			var rest := damage + int(outcome[2]) + _suffix[index + 1]
			nodes += 1
			if _several_on and index + 1 >= swing.size():
				score = _several_leaf(value, damage + int(outcome[2]))
			else:
				score = -LOSS if rest >= my_life \
					else value - _hits_after[index + 1] - _fdv(rest, my_life)
		else:
			score = _assign(swing, index + 1, free, used | mask, value,
				damage + int(outcome[2]), cutoff, slice)
		if score > best:
			best = score
		if best > cutoff:
			if _several_on:
				_leaf_gangs[d] = 0
			return best
	if _several_on:
		_leaf_gangs[d] = 0
	return best


## Ready ply 4's extra-block reading for [param swing] (campaign 2026-12-10):
## on only when one of our free bodies may block more than one attacker and
## they swing with two or more.
func _begin_several(swing: Array) -> void:
	_several_on = (_a_several & _free_mask) != 0 and swing.size() >= 2
	if not _several_on:
		return
	_swing_mask = 0
	for d in swing:
		_swing_mask |= 1 << int(d)
	_leaf_gangs.resize(_m)
	_leaf_gangs.fill(0)


## A FULL leaf of ply 4 with our extra blocks read ([method several_blocks]):
## the walk's assignment is in [member _leaf_gangs], its value [param acc]
## and its face damage [param damage]. Each body of ours that takes on more
## gives back what the walk counted for it — its one block's outcome, the
## whole power of the attackers it now adds — and is resolved as one body
## on several ([method resolve_several]). A budget-truncated leaf is never
## read this way: it stays the pessimistic line.
func _several_leaf(acc: float, damage: int) -> float:
	var several := several_blocks(_swing_mask, _leaf_gangs, _free_mask, false)
	var value := acc
	var dmg := damage
	for body in several:
		var mask: int = several[body]
		for d in _m:
			if (mask & (1 << d)) == 0:
				continue
			if int(_leaf_gangs[d]) == 0:
				dmg -= d_pow[d]
				value += hit_of(d, d_pow[d], false)
				continue
			var gang: Array[int] = [int(body)]
			var old := _resolved(d, gang)
			if bool(old[0]):
				value -= d_val[d]
			if (int(old[1]) & (1 << int(body))) != 0:
				value += a_val[int(body)]
			dmg -= int(old[2])
		var fight := resolve_several(int(body), mask, false)
		for d in _m:
			if (int(fight[0]) & (1 << d)) != 0:
				value += d_val[d]
		if bool(fight[1]):
			value -= a_val[int(body)]
		dmg += int(fight[2])
	if dmg >= my_life:
		return -LOSS
	return value - _fdv(dmg, my_life)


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
