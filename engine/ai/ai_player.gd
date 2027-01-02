class_name AiPlayer
extends DecisionAgent
## The AI opponent: drives one seat entirely through MtgGame's PUBLIC API —
## the same calls the human's clicks make — and answers that seat's
## DecisionAgent choices. Pure engine code: no Node, no UI, headless.
##
## Architecture (mage-go's heuristic layer, adapted — see its
## interactive/ai/heuristic for the reference: creature evaluation,
## favorable-trade combat logic, and an adaptive posture read off a
## position score):
## - [method act] performs ONE action per call and returns a short
##   description ("" = nothing to do / passed). The UI calls it on a
##   pacing timer so humans can watch; tests loop it to play whole games.
## - Heuristic proposals are refined by own-deck study, bounded shared-mana
##   action lines, reversible tactical forecasts and coordinated combat
##   study. Specialised card policies remain in place where a flat model
##   cannot express the interaction (docs/planning-study-2026-09-13.md).
## - Fair information is mandatory: no opponent hidden-hand identities,
##   secret library order or RNG state in evaluation, planning or cache
##   keys. Actual reveals/authorised choices are permitted (docs/fair-play.md).
## - Difficulty lives ENTIRELY in AiProfile: mistake injection degrades
##   chosen actions; aggression tilts combat risk. All randomness uses
##   game.rng — a seeded game with AI seats replays identically.
##
## What it does (2026-09-02, the card-capabilities pass — every item has a
## test in tests/ai/test_ai_capabilities.gd): reads every spell and
## activated ability through [EffectIntent] and scores it by what it DOES,
## so a Rod of Ruin, an Icy Manipulator, a Jayemdae Tome or an Orcish
## Artillery is used without a special case (`_try_activate`, three
## moments: our main, their upkeep, their end step as the mana sink);
## sizes X to the job (`_size_x_burn`); casts a sweeper only when the
## board it clears beats ours (`_sweep_value`); casts Dark Ritual only for
## a spell it enables; HOLDS removal, draw and tricks for their combat and
## their end step and reserves the mana for them (`_held_reserve`,
## `_fire_held_instant`); reads first strike, regeneration shields and
## trample into every combat question (`_dies_to`,
## `_damage_through_blocks`) on both sides of the table; and picks the
## land drop by the colour the hand is short of. The ATTACK is chosen as
## a GROUP (`_choose_attack_cohort`, 2026-09-04): the per-creature risk
## read is the floor, then the bodies it rejected are offered back and
## the longest prefix whose whole-group exchange pays is kept, so one
## blocker no longer blanks a team it can only eat one of.
##
## Known limits: short action lines model independent development, not
## arbitrary future turns or unknown draws. Combat is bounded and retains
## specialised fallbacks; tutors are heuristic, with own-deck preferences.
## Instant-speed responses (counterspells, Fog, removal on
## attackers and on blockers) and attack BANDS are implemented — see
## `_respond_action` and the band grouping in `_declare_attacks` — as are
## the two 1997 DAMAGE WINDOWS when the fork is on (`_window_action`,
## §6.8). Further whole-turn modelling remains M4.x in the roadmap.

var pid: int
var profile: AiProfile

var deck_study: AiDeckStudy = null
var _prepared_game := 0
var _action_line: Array = []
var _action_ignored: Array = []
var _action_completed: Array = []
var _action_context := ""
var last_action_nodes := 0
var last_combat_nodes := 0
## WHAT THE OPPONENT HAS SHOWN (AI campaign 2026-12-11, fread R1): the names
## of the instant-speed creature answers the other seat has CAST in this
## duel (name -> true), kept from the game's public event stream ([method
## _note_shown]) and cleared when a new game is prepared
## (engine/ai/shown_answers.gd). Events are not raised during a search, so
## a look-ahead never writes here.
var shown_answers: Dictionary = {}
## The creature cards held one turn by [member AiProfile.holds_for_shown_answers]:
## instance id -> the turn it was held (fread R1).
var shown_holds: Dictionary = {}
## A match's record of what the opponent showed in its earlier duels, handed
## to the seat by the match (the Deck Lab's matches, [MatchScreen]); null in
## free play (fread R1).
var match_memory: AiMatchMemory = null
var _shown_game := 0


func prepare(game: MtgGame, seat: int) -> void:
	if seat != pid: return
	_prepared_game = game.get_instance_id()
	deck_study = AiDeckStudy.analyze(game.players[pid].deck_names)
	_action_line.clear()
	_action_ignored.clear()
	_action_completed.clear()
	_action_context = ""
	# A new game starts with no breath allotment and no refusals
	# (2026-10-03): both are keyed by instance id and turn, and a pilot
	# reused for the next game could read the last one's.
	_pump_plan = {}
	_pump_plan_turn = -1
	_refused.clear()
	_refused_stamp = ""
	# ...nor a loop half run, a board remembered or a loop spent (CARD-COMBOS,
	# 2026-10-19): all three are keyed by turn number.
	_combo_run.clear()
	_combo_memo.clear()
	_combo_spent.clear()
	_cast_after.clear()
	_guard_stamp = ""
	_guard_seen.clear()
	# WHAT THE OPPONENT HAS SHOWN (fread R1): a new game starts with nothing
	# shown; the seat listens to the game's public events from here on.
	if _shown_game != game.get_instance_id():
		_shown_game = game.get_instance_id()
		shown_answers.clear()
		shown_holds.clear()
	if not game.event_occurred.is_connected(_note_shown):
		game.event_occurred.connect(_note_shown)


## The game's public event stream, heard for [member shown_answers] (fread
## R1): a spell the other seat casts that answers a creature at instant
## speed. A spell on the stack is seen by both seats (CR 601.2a).
func _note_shown(event: GameEvent) -> void:
	if event.type != Mtg.EventType.SPELL_CAST:
		return
	SHOWN_ANSWERS.note(shown_answers, pid, event.data.get("instance"),
		int(event.data.get("controller", -1)))


func _study_cast_bonus(game: MtgGame, inst: CardInstance, value: float) -> float:
	if not profile.studies_deck or value <= 0.0 or value >= 900.0:
		return 0.0
	if deck_study == null or _prepared_game != game.get_instance_id():
		prepare(game, pid)
	var available: Array = []
	for card in game.players[pid].hand + game.players[pid].battlefield:
		available.append(card.data.card_name)
	return deck_study.cast_bonus(inst.data.card_name, available)

## THE REFUSAL MEMO. The planner taps its lands BEFORE the engine gives
## its final answer, so a cast or activation the engine refuses for a
## reason the planner did not mirror leaves mana floating — and a second
## priority pass in the same step used to plan, tap and lose it again.
## What was refused is remembered for the rest of the step (keyed
## "<instance id>" for a spell, "<instance id>:<ability index>" for an
## ability) and skipped by the ranking loops. Transient by design: wiped
## at the top of [method act] when the turn or step changes, never
## consulted by the engine, and a Dictionary — which a GameSnapshot
## copies — so a search that unwinds the seat cannot see it stale.
var _refused: Dictionary = {}
var _refused_stamp: String = ""

## THE SPLIT THE DECLARATION WAS MADE ON (2026-09-09,
## [member AiProfile.pumps_to_attack]), `{instance id: activations}` —
## how many breaths each of our bodies was priced with when the attack or
## the block was declared, and the number [method _combat_self_pumps]
## then has to deliver.
##
## WHY IT HAS TO BE REMEMBERED RATHER THAN ASKED AGAIN. [method
## _pump_shares] divides ONE mana pool among several bodies, in a fixed
## order — the body with no power at all first, then by what the
## evaluator thinks each is worth. Re-deriving that split after the first
## breath has resolved gives a DIFFERENT split, because the body that
## just bought a breath is no longer the mute one and drops down the
## order; the pool would then be re-allotted mid-combat to whichever body
## happens to be smallest, which is not the block that was declared. So
## the split is written down once, where the declaration is made, and
## spent down one activation at a time.
##
## Stamped with the turn it was made on ([method _pump_plan_for]): a plan
## older than that is no plan, and the recovery falls back to the reading
## it had before this knob existed. A stale plan can only ever hold a
## breath BACK — [method _pumps_in_reach] still prices every activation
## against the mana actually on the table — so being wrong here costs a
## pump and never an illegal one.
##
## AND IT IS DELIVERED BEFORE ANYTHING ELSE OF OURS SPENDS THE POOL
## (2026-09-10): [method _combat_planned_pumps] runs ahead of the
## pre-emptive regeneration shield, which is the one spender that was
## measurably breaking it. See that method for the reproduction and for
## what an opponent can still take away.
var _pump_plan: Dictionary = {}
var _pump_plan_turn := -1

## CARD-COMBOS (2026-10-19, [member AiProfile.plays_combos],
## `engine/ai/card_combos.gd`): the loop being RUN — its line, the round
## it is on, how many rounds its purpose asked for, and the names its
## costs eat and its cards choose themselves by ([method
## CARD_COMBOS.steer]); `{}` when none is. Dictionaries, like
## [member _refused], so a snapshot that unwinds the seat cannot see them
## stale.
var _combo_run: Dictionary = {}
## The loop each board of this turn holds (or `{}`), by the board's
## signature — the search runs once per board, not once per action.
var _combo_memo: Dictionary = {}
## `{"turn": n}` — the turn a loop last ran on: one run a turn.
var _combo_spent: Dictionary = {}
## attack_first.gd's own: its answers by position this turn, and the flag
## that keeps the declaration it asks from asking it again.
var _cast_after: Dictionary = {}

## THE RUNAWAY GUARD (2026-10-19). The Deck Lab found it on 0.50.38 and in
## the published 0.50.34 alike: with Aluren on the table and a Shrieking
## Drake in hand the pilot cast the Drake for nothing, its arrival
## returned the only creature it had — itself — and the pilot cast it
## again, for ever: 90 of 200 games stalled, and on the duel screen an AI
## turn that never ends. Aluren lets ANY player cast free, so a human's
## Aluren does it to the computer too, and a Man-o'-War has the same shape.
## Two rules, on every profile and outside every reading:
##  * THE POSITION ([member _guard_seen]): the public position — both
##    tables, the stack, the pools, the life totals, the zone sizes, the
##    floating effects ([method _public_signature]) — this seat has acted
##    FROM is written down for the step; met again, the seat passes. An
##    action that changes nothing, or a cycle that comes back where it
##    started, is never made twice. A legitimate line never comes back:
##    every cast, tap, payment or pump moves something in the signature.
##  * THE COUNT ([constant GUARD_CAST_CAP], [constant GUARD_ABILITY_CAP]):
##    the backstop for a cycle that DOES move something each time — the
##    same Drake under a Soul Warden is a life a round. A card name cast
##    eight times in a turn, or one ability activated thirty times, is
##    left alone for the rest of the turn ([method _cast_gate], [method
##    _ability_available]). Eight buyback casts or thirty breaths of
##    firebreathing are more mana than any table in this pool makes. The
##    loop runner (`card_combos.gd`) casts and activates through its own
##    funnel and has its own cap.
const GUARD_CAST_CAP := 8
const GUARD_ABILITY_CAP := 30
## The guard's own switch — ON for every pilot. A test turns it off to show
## the engine's loop limit ([constant MtgGame.LOOP_LIMIT]) under it.
var runaway_guard := true
var _guard_stamp := ""
var _guard_seen: Dictionary = {}


func _init(p_pid: int, p_profile: AiProfile = null) -> void:
	pid = p_pid
	profile = p_profile if p_profile != null else AiProfile.sorcerer()


# ================================================================== driving --

## Perform one action if any part of the game is waiting on this seat.
## Returns what happened for logs/UI ("" when it wasn't our moment).
func act(game: MtgGame) -> String:
	if game.game_over:
		return ""
	_through_scopes.clear()   # no reading outlives a decision (sai-1, sai-2: [member reads_once])
	_reach_scopes.clear()
	if _prepared_game != game.get_instance_id(): prepare(game, pid)
	if game.stack.any(func(item: StackItem) -> bool: return item.controller != pid):
		_action_line.clear()
	var stamp := "%d:%d" % [game.turn_number, game.current_step()]
	if stamp != _refused_stamp:
		_refused_stamp = stamp
		_refused.clear()
	if game.awaiting_attackers and game.active_player == pid:
		return _declare_attacks(game)
	if game.awaiting_blockers and game.block_chooser() == pid:
		if game.active_player == pid: return _declare_melee_blocks(game)
		return _declare_blocks(game)
	if game.awaiting_attackers or game.awaiting_blockers:
		return ""
	if game.priority_player != pid:
		return ""
	# THE TWO 1997 DAMAGE WINDOWS (§6.8). Answered first, because while one
	# is open it is the ONLY thing this seat may legally do.
	if game.awaiting_damage_prevention or game.awaiting_regeneration:
		var answered := _window_action(game)
		if answered != "":
			return answered
		# `@PROMPT_ENDHEALING` (`promptsX1.txt:1`) — the original's own verb
		# for leaving the step.
		game.end_damage_prevention(pid)
		return "ends damage prevention"
	# A LOOP OF OURS ON THE CHAIN (2026-10-19, CARD-COMBOS): the round's
	# item resolves before anything else is weighed — the response reading
	# would otherwise price our own Sliver ability as something to answer.
	if profile.plays_combos and CARD_COMBOS.holds_the_chain(game, self):
		game.pass_priority(pid)
		return "pass"
	# THE RUNAWAY GUARD (2026-10-19, [member _guard_seen]): a position this
	# seat has already acted from this step is passed from.
	if stamp != _guard_stamp:   # the step's stamp, as the refusal memo reads it
		_guard_stamp = stamp
		_guard_seen.clear()
	var position := _public_signature(game)
	if runaway_guard and _guard_seen.has(position):
		if not bool(_guard_seen.get("said", false)):
			_guard_seen["said"] = true
			game.log_line("(AI: the same position again — it moves on)")
		game.pass_priority(pid)
		return "pass"
	# Sorcery-speed development in our own main with an empty stack...
	if game.active_player == pid and Mtg.is_main_step(game.current_step()) \
			and game.stack.is_empty():
		var did := _main_phase_action(game)
		if did != "":
			_guard_seen[position] = true
			return did
	# ...and PHASE 2: instant-speed responses everywhere else — counters,
	# Fog, removal on attackers, combat tricks, firebreathing.
	elif profile.holds_instants:
		var response := _respond_action(game)
		if response != "":
			_guard_seen[position] = true
			return response
	# ...and the pilot that holds none still has the spell whose only moment
	# is a combat (spell_timing.gd `respond`; "" off forecasts_tactics).
	else:
		var timed := ""
		if profile.pumps_before_spells and game.stack.is_empty():
			timed = _combat_planned_pumps(game)   # the plan's breaths before the spells (campaign 1211a, fplay P3)
		if timed == "": timed = SPELL_TIMING.respond(game, self)
		if timed == "": timed = COMBAT_READS.ambush(game, self)   # bodies made for one block (combat_reads.gd)
		if timed == "": timed = COMBAT_READS.breathe(game, self)   # the breaths of a declared combat (combat_reads.gd)
		if timed == "": timed = HEAD_SHIELDS.respond(game, self, true)   # a Rock Hydra's shields in the fight (head_shields.gd)
		if timed != "":
			_guard_seen[position] = true
			return timed
	game.pass_priority(pid)
	return "pass"


## The PUBLIC position, as one string, for the runaway guard: the turn,
## the step and the stack; per player life, pool, the sizes of hand,
## library, graveyard and exile; per permanent its id, tapped state,
## damage, live power and toughness, counters, attachment, shields; how
## many floating effects stand; and the engine's damage shields, delayed
## triggers and the counters that move when one (or a token) is made. Nothing hidden is read (a hand is a
## size), and nothing here decides a play — it only says "been here".
func _public_signature(game: MtgGame) -> String:
	var parts := PackedStringArray()
	parts.append("%d|%d|%d" % [game.turn_number, game.current_step(), game.stack.size()])
	for item in game.stack:
		parts.append("s%d:%d" % [item.card.id if item.card != null else -1, item.targets.size()])
	for p in game.players:
		parts.append("p%d|%d|%d|%d|%d|%d|%d" % [p.life, p.hand.size(), p.library.size(),
			p.graveyard.size(), p.exile.size(), p.mana_pool.total(), p.damage_prevention])
		for color in p.mana_pool._mana:
			parts.append("m%d:%d" % [int(color), int(p.mana_pool._mana[color])])
		for inst in p.battlefield:
			parts.append("%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [inst.id, int(inst.tapped), inst.damage,
				inst.cur_power, inst.cur_toughness, inst.counters.hash(), inst.attached_to,
				inst.regeneration_shields, inst.prevention, inst.memory.size()])
	var floating := 0
	for list_name in [&"_floating", &"_animations", &"_base_pt", &"_keyword_grants",
			&"_protection_grants", &"_ability_grants", &"_floating_statics", &"_losses",
			&"_damage_immunities", &"_combat_prevention", &"_color_changes", &"_switches",
			&"_landwalk_grants", &"_rampage_grants", &"_block_restrictions", &"_silence_strips"]:
		var list: Variant = game.continuous.get(list_name)
		if list is Array:
			floating += (list as Array).size()
	parts.append("f%d" % floating)
	# The engine's own shields and promises: an en-Kor's redirected point,
	# a metered prevention, a delayed trigger, damage waiting in the 1997
	# window — and the counters that only ever move when one is made (or a
	# token is), so a line that MAKES something is never a position come
	# back. The layer timestamp is left out: a card that enters takes a new
	# one, and the Drake that returns itself must look the same each time.
	var points := 0
	for e in game.damage_effects:
		points += int(e.get("points", 0))
	parts.append("d%d:%d:%d:%d:%d|%d:%d|i%d" % [game.damage_effects.size(), points,
		game.static_damage_effects.size(), game.damage_pending.size(),
		game._next_damage_effect_id, game.delayed_triggers.size(), game._next_delayed_id,
		game._next_instance_id])
	return "/".join(parts)


## Test/soak convenience: alternate both AIs until the game ends.
static func play_out(game: MtgGame, ai0: AiPlayer, ai1: AiPlayer,
		max_steps := 20000) -> bool:
	for _i in max_steps:
		if game.game_over:
			return true
		if ai0.act(game) == "" and ai1.act(game) == "" and not game.game_over:
			# Neither seat had anything to do — should be impossible while
			# the game runs; bail rather than spin.
			push_error("AiPlayer.play_out: stalled at %s, turn %d" % [
				Mtg.step_name(game.current_step()), game.turn_number])
			return false
	return game.game_over


# ============================================================== main phase --

## THE TURN SEARCH (AI campaign 2026-12-11, fsearch; [member
## AiProfile.turn_search_nodes]; engine/ai/turn_search.gd): the main phase's
## casts and activations tried on the search journal before one is made.
const TURN_SEARCH := preload("res://engine/ai/turn_search.gd")
## Its hook into [method _try_cast_best] (turn_search.gd `steer`): `{}` while
## no search runs — then the ranking casts its own pick, as it always has.
var _turn_steer: Dictionary = {}


func _main_phase_action(game: MtgGame) -> String:
	if _try_play_land(game):
		return "played a land"
	# A LOOP, run with a purpose (2026-10-19, CARD-COMBOS): before the cast
	# ranking, which then spends whatever mana the loop made for it.
	if profile.plays_combos:
		var looped := CARD_COMBOS.main_action(game, self)
		if looped != "":
			return looped
	# Mistake injection: a fumbled turn just stops developing (the classic
	# weak-AI look) — rolled once per potential cast. Never into mana
	# already tapped, never over the burn that wins ([method
	# _fumble_spares_the_pool], [method _fumble_spares_lethal]; campaign
	# fix-ai-c).
	if profile.mistake_chance > 0.0 \
			and game.rng.randf() < profile.mistake_chance \
			and not _fumble_spares_the_pool(game) and not _fumble_spares_lethal(game) \
			and not OWN_GOAL.fumble_spared(game, self):   # over a Vise's limit (own_goal.gd, 2026-11-27)
		return ""
	# THE LIFE ALREADY SOLD (2026-09-10, AiProfile.reads_lethal_x): a
	# life-for-mana grant is open and the burn in hand ends the game with
	# it. Asked before the ranking, because no ranking prices a win.
	var channelled := _lethal_life_mana(game)
	if channelled != "":
		return channelled
	var starred: String = MANA_STORES.star_first(game, self)   # North Star for the card only it pays (mana_stores.gd)
	if starred != "":
		return starred
	var searched: String = TURN_SEARCH.main_action(game, self)   # "" off, or nothing to choose (turn_search.gd)
	if searched != "":
		return searched
	var cast := _try_cast_best(game)
	if cast != "":
		return cast
	# The Lion's Eye Diamond, cracked only into an empty hand for an
	# ability its mana pays for (Pack 8, forecasts_tactics).
	var diamond := MIRAGE_TACTICS.lion_eye_action(game, self, Moment.MAIN)
	if diamond != "":
		return diamond
	return _try_activate(game)


# --- Campaign fix-ai-c: the mistake model's exemptions ---
#
# THE FUMBLE IS A TURN THAT STOPS DEVELOPING, NOT A GAME THROWN AWAY
# (whole-game campaign, 2026-10-07; [member AiProfile.forecasts_tactics];
# docs/ai-difficulty.md §1). [member AiProfile.mistake_chance] is still
# rolled at every site exactly as before — a seeded duel keeps its random
# stream — and the roll is then IGNORED in three places where the mistake
# is not a weak player's mistake at all:
#  * mana already floating (w6-6): a cast held while a tap trigger
#    resolved (City of Brass, Psychic Venom), a resolved Dark Ritual's
#    three black. "Just stops developing" there is the pool burning at the
#    end of the step (CR 500.4 under mana burn) — 419 points of Apprentice
#    burn in 400 seeded fifth-rules duels;
#  * an attack that is LETHAL through their best blocks, or a body gone at
#    end of turn anyway (Ball Lightning, an animated land) (w6-14): the
#    Apprentice left a lethal Ball Lightning home in 13 of 40 seeds — and
#    the main phase's own LETHAL_WORTH line, payable burn that ends the
#    game now;
#  * the block without which the declared swing kills us (w6-14).
# Every other fumble is untouched; off, the old rolls.


## w6-6: is mana already in our pool? Then the main-phase fumble is not
## taken — the mana was tapped for a cast this step already decided on.
func _fumble_spares_the_pool(game: MtgGame) -> bool:
	return profile.forecasts_tactics and game.players[pid].mana_pool.total() > 0


## w6-14, the main phase's half: is a card in hand, payable now, burn that
## ends the game ([method _lethal_burn] at the X the mana reaches)? Then
## the main-phase fumble is not taken: that line is LETHAL_WORTH, and a
## weak player still casts the Fireball that wins.
func _fumble_spares_lethal(game: MtgGame) -> bool:
	if not profile.forecasts_tactics:
		return false
	var sources := _spell_sources(game)
	for inst in game.playable_cards(pid):
		if inst.is_land() or inst.data.spell_effects.is_empty() \
				or _cast_gate(game, inst) != "":
			continue
		var intent := _intent_of(inst)
		if intent.target_spec == null:
			continue
		var surcharge := game.spell_surcharge(pid, inst.data)
		var keys: Array = game.mana_usage_keys(inst.data, inst)
		var max_x := 0
		if inst.data.cost.has_x:
			max_x = _max_affordable_x(game, inst.data.cost, surcharge, sources,
				inst.data.x_color, keys)
			if max_x <= 0:
				continue
		elif not _free_at(inst.data.cost, surcharge) \
				and _plan_taps_from(sources, inst.data.cost, surcharge, keys).is_empty():
			continue
		if _lethal_burn(game, intent, max_x):
			return true
	return false


## w6-14: is [param dropped], fumbled out of [param attackers], kept in?
## Yes when the declaration is lethal through [param defender]'s best
## blocks ([method _damage_through_blocks], the lethal push's own count),
## or when the body is gone at end of turn whatever it does
## ([method _gone_at_end_of_turn]).
func _fumble_spares_attack(game: MtgGame, attackers: Array, dropped: CardInstance,
		defender: int) -> bool:
	if not profile.forecasts_tactics or dropped == null:
		return false
	if _gone_at_end_of_turn(game, dropped):
		return true
	var bodies: Array[CardInstance] = []
	for id in attackers:
		var inst := game.find_instance(id)
		if inst != null:
			bodies.append(inst)
	var blockers: Array[CardInstance] = []
	for inst in game.players[defender].battlefield:
		if inst.is_creature() and not inst.tapped:
			blockers.append(inst)
	return _damage_through_blocks(game, bodies, blockers, defender) \
		>= _life_to_deal(game, defender)


## A creature this turn and not the next: animated until end of turn
## ([method _creature_until_end_of_turn]), or one whose own unconditional
## end-step trigger sacrifices it or returns it to the hand — read off the
## printed line (Ball Lightning's "sacrifice Ball Lightning", Viashino
## Sandstalker's "return this creature to its owner's hand"), the way
## [method _card_freezes] reads a static.
func _gone_at_end_of_turn(game: MtgGame, inst: CardInstance) -> bool:
	if inst == null:
		return false
	if _creature_until_end_of_turn(game, inst):
		return true
	var own := inst.data.card_name.to_lower()
	for trigger in inst.cur_triggered_abilities:
		if trigger.event_type != Mtg.EventType.END_STEP_START or trigger.condition.is_valid():
			continue
		var lower: String = trigger.text.to_lower()
		if lower.contains("sacrifice " + own) or lower.contains("sacrifice this creature") \
				or lower.contains("return this creature to its owner's hand"):
			return true
	return false


## w6-14: is the fumbled assignment of [param blocker_id] kept in
## [param block_map]? Yes when the declared attack's unblocked power reaches
## our life without it and not with it.
func _fumble_spares_block(game: MtgGame, block_map: Dictionary, blocker_id: Variant) -> bool:
	if not profile.forecasts_tactics:
		return false
	var life := game.players[pid].life
	var kept := block_map.duplicate()
	kept.erase(blocker_id)
	return _unblocked_power(game, kept) >= life and _unblocked_power(game, block_map) < life


## The power of the declared attackers no entry of [param block_map]
## (blocker id -> attacker id, or an Array of them) blocks.
func _unblocked_power(game: MtgGame, block_map: Dictionary) -> int:
	var blocked: Dictionary = {}
	for blocker_id in block_map:
		var reach: Variant = block_map[blocker_id]
		for attacker_id in (reach if reach is Array else [reach]):
			blocked[int(attacker_id)] = true
	var total := 0
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD \
				or blocked.has(int(attacker_id)):
			continue
		total += maxi(attacker.cur_power, 0)
	return total

# --- end Campaign fix-ai-c: the mistake model's exemptions ---


# --- Campaign fix-ai-c: combat prices ---


## w6-7: [param free] without the bodies that pay for blocking at all
## ([member CardData.combat_price] — Time Elemental: sacrificed, and five
## damage to us, at end of combat) unless the block is what keeps us alive:
## the swing through the other bodies' blocks is lethal, and through every
## body's — the desperate ladder, chumps allowed — plus the price, it is
## not. A 0/2 that soaked a 1/1 for free on the ladder's free-absorb rung
## cost the Elemental and five life for one. forecasts_tactics; off, [param
## free] unchanged.
func _priced_blockers_out(game: MtgGame, free: Array[CardInstance],
		attackers: Array[CardInstance]) -> Array[CardInstance]:
	if not profile.forecasts_tactics or attackers.is_empty():
		return free
	var plain: Array[CardInstance] = []
	var price := 0
	for inst in free:
		if inst.data.combat_price.is_empty():
			plain.append(inst)
		else:
			price = maxi(price, int(inst.data.combat_price.get("life", 0)))
	if plain.size() == free.size():
		return free
	var life := game.players[pid].life
	if _damage_after_value_blocks(game, attackers, plain, {}, true) < life:
		return plain   # we live without them
	if _damage_after_value_blocks(game, attackers, free, {}, true) + price >= life:
		return plain   # and die with them anyway
	return free


## w2-4: would FIRST STRIKE, bought now, save [param inst] in the combat it
## is in? It dies to [param opposite] as things stand ([param bonus] the
## pumps already on their way), and with first strike it kills every
## opposing body that would otherwise hit it before that body deals its
## damage — a body with first strike of its own still strikes with it.
## The Knight of Stromgald's {B} turned a Bears trade into a free kill and
## was never once activated: only power and toughness were priced.
func _first_strike_saves(game: MtgGame, inst: CardInstance, opposite: Array[int],
		bonus: Vector2i) -> bool:
	if not profile.forecasts_tactics or inst.has_keyword(Mtg.Keyword.FIRST_STRIKE):
		return false
	var incoming := _incoming_combat_damage(game, inst, opposite)
	if incoming <= 0 or inst.damage + incoming < inst.cur_toughness + bonus.y:
		return false   # it lives already
	var after := 0
	for other_id in opposite:
		var other := game.find_instance(other_id)
		if other == null or other.zone != Mtg.Zone.BATTLEFIELD:
			continue
		if other.has_keyword(Mtg.Keyword.FIRST_STRIKE) or opposite.size() > 1 \
				or not _dies_to(game, other, inst, Vector2i.ZERO, bonus):
			after += _damage_from(other, inst)
	return inst.damage + after < inst.cur_toughness + bonus.y


## w1-7: would [param inst] deal nothing the moment it attacks? A body with
## power now that a static of the table's — "Attacking creatures get
## -1/-0." (Weakstone), read off the printed line by [method
## _attacking_power_shift] — takes to zero is no attacker: a Prodigal
## Sorcerer swung as a 0/1 every turn and never pinged. A body with no
## power to begin with is the pump planner's and the cohort's (they
## already drop it unpumped). Never a conscript. forecasts_tactics.
func _attacks_for_nothing(game: MtgGame, inst: CardInstance) -> bool:
	if not profile.forecasts_tactics or inst.cur_power <= 0 or _conscripted(game, inst) \
			or not _attack_sizes.is_empty():   # the shift already hangs on the board
		return false
	var shift := _attacking_power_shift(game, inst)
	return shift < 0 and inst.cur_power + shift <= 0


var _attacking_shift_re: RegEx = null   # [method _attacking_power_shift]'s, compiled once


## The power a static on the battlefield gives [param inst] while it is
## attacking: the sum of every "Attacking creatures get +N/+M." line, and
## of every "Attacking creatures you control get ..." line its controller
## also controls. Read off the static's printed text — the whole line, so
## an "until end of turn" effect is never mistaken for one.
func _attacking_power_shift(game: MtgGame, inst: CardInstance) -> int:
	var shift := 0
	for perm in game.all_battlefield():
		if perm.face_down:
			continue
		for ability in perm.data.static_abilities:
			var line := String(ability.text).strip_edges().to_lower()
			if not line.begins_with("attacking creatures"):
				continue
			if _attacking_shift_re == null:
				_attacking_shift_re = RegEx.new()
				_attacking_shift_re.compile(
					"^attacking creatures( you control)? get ([+-]\\d+)/[+-]\\d+\\.?$")
			var m := _attacking_shift_re.search(line)
			if m == null:
				continue
			if m.get_string(1) != "" and perm.controller_id != inst.controller_id:
				continue
			shift += int(m.get_string(2))
	return shift


## w2-4: is a first-strike grant from [param inst] already on the stack?
func _first_strike_pending(game: MtgGame, inst: CardInstance) -> bool:
	for item in game.stack:
		if item.kind == Mtg.StackKind.ABILITY and item.card == inst \
				and EffectIntent.read(item.effects, inst.data.card_name).pump_keywords \
					.has(Mtg.Keyword.FIRST_STRIKE):
			return true
	return false

# --- end Campaign fix-ai-c: combat prices ---


# ------------------------------------------------- develop after combat --
#
# DEVELOP AFTER COMBAT (2026-09-10, [member AiProfile.develops_late];
# `docs/forge/casting.md` P1). The four functions below are the whole of
# the row: when the hold is on, what Main 1 may still do, whether one
# cast or activation changes the combat that is about to happen, and
# whether the LAND stays in hand.


## Is this the main phase whose development waits? True only in OUR OWN
## first main step, under the knob — everything here is a question about
## the combat that has not happened yet, and after it there is none.
func _develops_late(game: MtgGame) -> bool:
	return profile.develops_late and game.active_player == pid \
		and game.current_step() == Mtg.Step.MAIN1


## FORGE'S MAIN-1 LIST, read off the reader instead of off a card's
## `SVar:PlayMain1`. Would this cast lose something by waiting for the
## second main phase?
##
## [forge] `ComputerUtil.castPermanentInMain1`
## (`forge-ai/src/main/java/forge/ai/ComputerUtil.java:1141-1297`, commit
## `b09a3d3f`) and its parallel `castSpellInMain1` (`:1299-1361`). Five
## sentences, and the reasoning for each is in
## [member AiProfile.develops_late].
func _main1_worthy(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		targets: Array, value: float) -> bool:
	# A WIN IS NEVER POSTPONED. Main 2 would end the game just as well and
	# a pilot that holds a won game is one bad interaction away from
	# losing it; `_lethal_life_mana` is asked before this function is
	# reached for the same reason.
	if value >= LETHAL_WORTH:
		return true
	# FLOATING MANA IS LOST AT THE STEP BOUNDARY (CR 500.4), and
	# [method ManaPlanner.sources] offers the pool before it offers a
	# land, so the cast that spends it is made now (`:1191-1205`).
	if game.players[pid].mana_pool.total() > 0:
		return true
	# A HASTE CREATURE ATTACKS THIS TURN (`:1217-1220`).
	if inst.data.is_creature() and inst.data.keywords.has(Mtg.Keyword.HASTE):
		return true
	# A MANA SOURCE HELD IS MANA HELD (`:1181`, where Forge's own line is
	# the zero cost the Moxen are scripted with). A mana CREATURE is
	# summoning sick and makes nothing this turn, so it waits.
	if not inst.data.is_creature() and not inst.data.mana_abilities.is_empty():
		return true
	return _changes_this_combat(game, targets)


## Does what this spell or ability POINTS AT change the combat that is
## about to happen? Forge's Main-1 interrupts, in one sentence for both
## paths: a permanent of THEIRS answered is a blocker that will not be
## there (`ComputerUtil.java:1246-1259` — "removing a blocker lets more
## attackers through in own Main 1"), and a permanent of OURS aimed at is
## the aura or the pump that makes the attack bigger
## (`castSpellInMain1`'s pump clause).
##
## Both want an attack to be coming — Forge's `PlayMain1:TRUE` is
## literally "when the AI has creatures" — and [method _has_attackers]
## is the same question the animation probe asks.
func _changes_this_combat(game: MtgGame, targets: Array) -> bool:
	if targets.is_empty():
		return false
	if not _has_attackers(game):
		return false
	for t in targets:
		if not (t is TargetRef) or t.is_player:
			continue
		var victim := game.find_instance(t.instance_id)
		if victim == null or victim.zone != Mtg.Zone.BATTLEFIELD:
			continue
		return true
	return false


## The activation half of the same question. An ability that ANIMATES its
## own source is a body that attacks this turn and nothing else
## ([method _animation_value] already answers 0.0 outside our own first
## main step); everything else is judged by what it points at.
func _activation_changes_combat(game: MtgGame, inst: CardInstance,
		index: int, option: Dictionary) -> bool:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var intent := EffectIntent.read(ability.effects, inst.data.card_name)
	if intent.animates != null:
		return true
	return _changes_this_combat(game, option.get("targets", []))


## THE LAND DROP HELD FOR MAIN 2 (`AiController.isSafeToHoldLandDropForMain2`,
## `AiController.java:1404-1516`). A land that changes nothing castable
## this turn is worth more in hand than on the table, because it is the
## one card the opponent can be certain of.
##
## Forge's own four guards, and the fourth is the one that matters here.
## THIS PILOT SIZES ITS OWN COMBAT BY THE MANA IT IS HOLDING — a Carrion
## Ants behind four Swamps is a 4/5 to [method _pump_reach], a Factory is
## a blocker to [member AiProfile.reads_manlands] — so a land kept in hand
## is a body that reads one point smaller at the declaration. Forge's
## `hasRelevantAbsOTB` (`:1504-1512`) is exactly that guard and it is
## kept: with an ability on our own table the mana could pay for, the land
## is played.
func _land_drop_waits(game: MtgGame, land: CardInstance) -> bool:
	if not _develops_late(game):
		return false
	# `:1415-1418` — on turn 1 or 2 the bluff fools nobody.
	if game.turn_number <= 2:
		return false
	var me := game.players[pid]
	# `HOLD_LAND_DROP_ONLY_IF_HAVE_OTHER_PERMS` (`:1423`): an empty board
	# has nothing to be coy about.
	if me.battlefield.is_empty():
		return false
	if _has_ability_wanting_mana(game):
		return false
	if _land_unlocks_a_cast(game, _spell_sources(game), land):
		return false
	return true


## An ability on OUR OWN battlefield the extra mana could pay for —
## Forge's `hasRelevantAbsOTB`. A firebreather, a Factory's animation, an
## Icy Manipulator, a Tome: every one of them is a reason for the land to
## be on the table where the combat maths can see it.
func _has_ability_wanting_mana(game: MtgGame) -> bool:
	for inst in game.players[pid].battlefield:
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if ability.cost == null or ability.cost.mana_value() <= 0:
				continue
			if not _ability_available(game, inst, index):
				continue
			return true
	return false


## Does the drop change what the hand can cast this turn? Forge's
## `canCastWithLandDrop` / `cantCastAnythingNow` arithmetic (`:1443-1444`),
## asked of the mana planner itself rather than of a cheapest-CMC number:
## for every colour the land could make, is there a card in hand that goes
## from unplannable to plannable?
##
## An X spell says yes on sight: its X is what the land is FOR, and a
## plan at X = 0 would answer "castable already" for a Fireball on one
## Mountain.
func _land_unlocks_a_cast(game: MtgGame, sources: Array,
		land: CardInstance) -> bool:
	var colours: Dictionary = {}
	for ability in land.data.mana_abilities:
		# The same riders [method ManaPlanner.sources] refuses to model.
		if ability.cost != null or ability.life_cost > 0 \
				or ability.counter_cost_kind != "" \
				or ability.sacrifice_filter.is_valid():
			continue
		for pair in ability.produces:
			colours[int(pair[0])] = maxi(int(colours.get(int(pair[0]), 0)),
				int(pair[1]))
	if colours.is_empty():
		return false   # a Maze of Ith makes no mana: no cast is waiting on it
	for inst in game.players[pid].hand:
		if inst.is_land():
			continue
		if _cast_gate(game, inst) != "":
			continue   # "Cast this spell only ..." — not this turn, whatever we play
		if inst.data.cost.has_x:
			return true
		var surcharge := game.spell_surcharge(pid, inst.data)
		var keys: Array = game.mana_usage_keys(inst.data, inst)
		if _free_at(inst.data.cost, surcharge):
			continue
		if not _plan_taps_from(sources, inst.data.cost, surcharge, keys).is_empty():
			continue   # castable already: the drop changes nothing for it
		for colour in colours:
			var with_land: Array = sources.duplicate()
			# One entry per unit, shaped the way the planner's own
			# floating-mana rows are ([method ManaPlanner.sources]) — each
			# with its OWN unit index (2026-10-03): the planner keys a
			# floating row by it ([method ManaPlanner.source_key]), so a
			# land making two was read as making one, and a unit 0 shared
			# the key of the pool's own first floating unit of that colour.
			for unit in int(colours[colour]):
				with_land.append([null, MIRAGE_TACTICS.LAND_UNIT_BASE + unit,
					int(colour), 1, false, "", 0, 0])
			if not _plan_taps_from(with_land, inst.data.cost, surcharge,
					keys).is_empty():
				return true
	return false


## THE MANA THE SECOND MAIN PHASE IS WAITING ON (2026-09-10, [member
## AiProfile.develops_late]), as `{instance id: true}` — the bodies of
## ours that must not be sent to attack, because attacking taps them and
## the cast after combat needs what they make.
##
## THIS IS THE ROW'S OWN HAZARD, AND THE LAB FOUND IT BEFORE THE ARGUMENT
## DID. A cast held for Main 2 is mana that looks open in between, and the
## attack declaration is what spends it: Big Green's Llanowar Elves is
## tapped for mana in Main 1 at HEAD and therefore never attacks, while
## with the hold on it stands untapped at the declaration and is sent.
## Measured over 200 games of Big Green against White Knights, mana
## sources sent to attack per game went 1.49 -> 3.00 and the pilot cast a
## whole spell FEWER each game (7.89 -> 6.84), with its creature count at
## turn six down from 1.60 to 1.39. That is the whole of the −4.7 the
## first sweep measured.
##
## [forge] `AiController.reserveManaSourcesForMain2` /
## `HELD_MANA_SOURCES_FOR_MAIN2` (`AiController.java:722-757`, commit
## `b09a3d3f`, `docs/forge/casting.md` §2.2) marks the sources
## `predictSpellToCastInMain2` will want so nothing else spends them; ours
## is the same mark, put where this pilot spends mana that Forge does not
## — its own attack.
##
## THE LANDS ARE ASKED FIRST, so a body is held only when it is actually
## needed: if the cast plans out of the non-creature sources alone, every
## creature attacks as it always did. A body under an attack REQUIREMENT
## (Juggernaut) is never held — the engine refuses that declaration.
## Same shape as [method _attackers_excluded], which is the mirror of this
## sentence for a Factory animated to attack.
func _main2_mana_held(game: MtgGame) -> Dictionary:
	var out: Dictionary = {}
	if not profile.develops_late or game.active_player != pid \
			or game.current_step() > Mtg.Step.DECLARE_ATTACKERS:
		return out
	var sources := _spell_sources(game)
	var main2 := _main2_reserve(game, sources)
	if main2.is_empty():
		return out
	var cost: ManaCost = main2["cost"]
	var surcharge := int(main2.get("surcharge", 0))
	var keys: Array = main2.get("keys", [])
	var landbound: Array = []
	for row in sources:
		var src: CardInstance = row[0]
		if src == null or not src.is_creature():
			landbound.append(row)
	if not _plan_taps_from(landbound, cost, surcharge, keys).is_empty():
		return out   # the lands pay for it: no body is spoken for
	for step in _plan_taps_from(sources, cost, surcharge, keys):
		var src: CardInstance = step[0]
		if src != null and src.is_creature():
			out[src.id] = true
	return out


## Play the land whose colour the hand is shortest of — mage-go's
## `chooseBestLand` (`heuristic.go`, "land that produces the most needed
## colour"). Ties keep hand order, so a seeded duel replays the same.
func _try_play_land(game: MtgGame) -> bool:
	if not game.land_drop_available(pid):
		return false
	var shortfall := _colour_shortfall(game)
	var best: CardInstance = null
	var best_score := -1.0
	for inst in game.playable_cards(pid):
		if not inst.is_land():
			continue
		if _arrival_wasted(game, inst.data):
			continue   # a second Karakas is buried on arrival: the drop is worth more
		# WHAT THE LAND COSTS TO KEEP (Pack 8, 2026-10-03,
		# AiProfile.forecasts_tactics): a Lotus Vale with one land to
		# sacrifice, a Karoo with no Plains to return, a Soldevi Excavations
		# with no untapped Island went down and were lost — the card and
		# the land drop ([method MirageTactics.land_entry]).
		var entry: Dictionary = {}
		if profile.forecasts_tactics:
			entry = MIRAGE_TACTICS.land_entry(game, self, inst)
			if not bool(entry["ok"]):
				continue
			# ...and what it costs to PLAY (Pack 9 bug pass, 2026-10-06): a
			# City of Traitors of ours sacrificed for a Mountain.
			if _drop_costs_mana(game, inst):
				continue
			# ...and what it costs in LIFE (player report 2026-11-26): a
			# land played into an Ankh of Mishra at one life.
			if _land_toll_refuses(game, inst):
				continue
			if ATTACK_FIRST.land_waits(game, self, inst):
				continue   # its arrival would cost our attack (attack_first.gd, 2026-11-30)
		var score := 0.0
		for ability in inst.data.mana_abilities:
			for pair in ability.produces:
				score = maxf(score, float(shortfall.get(int(pair[0]), 0)))
		if inst.data.mana_abilities.is_empty():
			score = -0.5   # a land that makes no mana (Maze of Ith) comes last
		# Two lands for one is a trade the hand has to want: only when the
		# mana it makes unlocks a cast this turn, and after every free land.
		if not entry.is_empty() and int(entry["eats"]) >= 2:
			if not MIRAGE_TACTICS.entry_unlocks(game, self, inst, entry["eaten"]):
				continue
			score = -0.75
		if score > best_score:
			best = inst
			best_score = score
	if best == null:
		return false
	if _land_drop_waits(game, best):
		return false
	return game.play_land(pid, best) == ""


## THE LAND THAT COSTS LIFE (player report 2026-11-26, [member
## AiProfile.forecasts_tactics]; own_goal.gd, "the toll on a routine
## action"): is playing [param land] refused for the life the table
## charges for it ([method OWN_GOAL.land_drop_cost] — 0, and nothing run,
## with no such permanent in play)? THE RULE: a drop that costs our last
## life is never made; one that costs a quarter of our life or more
## ([constant OWN_GOAL.TOLL_SHARE]) is made only for a land that unlocks a
## cast this turn ([method _land_unlocks_a_cast]; a land that enters tapped
## unlocks none); a lighter toll is the price of the land and is paid.
## Player report 2 of the same day added the affordable step to a cast in
## hand, the drop made rather than a discard at the cleanup, and the land
## nothing will use ([method OWN_GOAL.drop_refused], the rule in full).
func _land_toll_refuses(game: MtgGame, land: CardInstance) -> bool:
	if OWN_GOAL.land_kept_in_hand(game, self, land):
		return true   # a hand paid for its size keeps the land nothing will use (2026-11-27)
	var cost: int = OWN_GOAL.land_drop_cost(game, self, land)
	if cost <= 0:
		return false
	if cost >= game.players[pid].life:
		return true
	return OWN_GOAL.drop_refused(game, self, land, cost)


## THE LAND THAT EATS ANOTHER (Pack 9 bug pass, 2026-10-06, [member
## AiProfile.forecasts_tactics]): does playing [param land] cost more mana
## than it makes? A permanent of ours that a land PLAYED sacrifices
## ([method _drop_sacrifices] — City of Traitors) is priced as the mana it
## makes a turn, and the drop is made only when the land makes at least as
## much, when the swap turns a card in hand castable now that is not
## castable without it (the colour the City cannot make), or when the
## lands in hand make more than the City between them (the switch pays
## back within the hand). Otherwise the land waits: the Wizard played a
## Mountain beside its City and two Mountains, lost the City, and with it
## the Hill Giant the four mana were for. Only mana sources are priced
## here; a permanent that makes none and dies to the drop is left to the
## reading every other land drop gets.
func _drop_costs_mana(game: MtgGame, land: CardInstance) -> bool:
	var lost := _drop_sacrifices(game, land)
	if lost.is_empty():
		return false
	var gone := 0
	for inst in lost:
		gone += _mana_per_tap(inst.cur_mana_abilities)
	var made := _mana_per_tap(land.data.mana_abilities)
	if gone <= 0 or made >= gone:
		return false
	var in_hand := 0
	for card in game.players[pid].hand:
		if card.is_land():
			in_hand += _mana_per_tap(card.data.mana_abilities)
	if in_hand > gone:
		return false
	return not _swap_unlocks_a_cast(game, land, lost)


## The permanents of ours a play of [param land] would sacrifice: every
## trigger that hears a land PLAYED ([constant Mtg.EventType.LAND_PLAYED]),
## whose own condition is asked of this very play, and whose printed line
## sacrifices its source ([method EffectIntent.sacrifices_its_source]).
func _drop_sacrifices(game: MtgGame, land: CardInstance) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	var event := GameEvent.new(Mtg.EventType.LAND_PLAYED,
		{"instance": land, "controller": pid})
	for inst in game.players[pid].battlefield:
		if inst == land or inst.phased_out:
			continue
		for trig in inst.cur_triggered_abilities:
			if trig.listens(Mtg.EventType.LAND_PLAYED) \
					and EffectIntent.sacrifices_its_source(trig.text) \
					and trig.matches(game, inst, event):
				out.append(inst)
				break
	return out


## The most mana one activation of any of [param abilities] makes.
static func _mana_per_tap(abilities: Array) -> int:
	var most := 0
	for ability in abilities:
		var made := 0
		for pair in ability.produces:
			made += int(pair[1])
		most = maxi(most, made)
	return most


## Does trading [param lost] for [param land] turn a card in hand castable
## that the board cannot cast now? [method _land_unlocks_a_cast]'s question
## asked of the board AFTER the swap: the sacrificed rows gone, the land's
## units in.
func _swap_unlocks_a_cast(game: MtgGame, land: CardInstance,
		lost: Array[CardInstance]) -> bool:
	var sources := _spell_sources(game)
	var kept: Array = sources.filter(func(row: Array) -> bool:
		return row[0] == null or not lost.has(row[0]))
	var colours: Dictionary = {}
	for ability in land.data.mana_abilities:
		if ability.cost != null or ability.life_cost > 0 \
				or ability.counter_cost_kind != "" \
				or ability.sacrifice_filter.is_valid():
			continue
		for pair in ability.produces:
			colours[int(pair[0])] = maxi(int(colours.get(int(pair[0]), 0)),
				int(pair[1]))
	for inst in game.players[pid].hand:
		if inst.is_land() or _cast_gate(game, inst) != "" or inst.data.cost.has_x:
			continue
		var surcharge := game.spell_surcharge(pid, inst.data)
		var keys: Array = game.mana_usage_keys(inst.data, inst)
		if _free_at(inst.data.cost, surcharge) \
				or not _plan_taps_from(sources, inst.data.cost, surcharge, keys).is_empty():
			continue   # castable already: the swap gains it nothing
		for colour in colours:
			var with_land: Array = kept.duplicate()
			for unit in int(colours[colour]):
				with_land.append([null, MIRAGE_TACTICS.LAND_UNIT_BASE + unit,
					int(colour), 1, false, "", 0, 0])
			if not _plan_taps_from(with_land, inst.data.cost, surcharge, keys).is_empty():
				return true
	return false


## Per colour: pips the hand's spells want beyond what our lands make.
## The want is the deepest single card (a {B}{B} card wants two Swamps,
## not one Swamp per black card).
func _colour_shortfall(game: MtgGame) -> Dictionary:
	var me := game.players[pid]
	var want: Dictionary = {}
	for inst in me.hand:
		if inst.is_land():
			continue
		for color in inst.data.cost.colored:
			want[color] = maxi(int(want.get(color, 0)), int(inst.data.cost.colored[color]))
	var have: Dictionary = {}
	for inst in me.battlefield:
		for ability in inst.cur_mana_abilities:
			for pair in ability.produces:
				have[int(pair[0])] = int(have.get(int(pair[0]), 0)) + 1
	var out: Dictionary = {}
	for color in want:
		out[color] = maxi(int(want[color]) - int(have.get(color, 0)), 0)
	return out


## Short of lands: fewer on the battlefield than the hand's biggest spell
## needs, or fewer than a working four.
func _land_light(game: MtgGame) -> bool:
	var me := game.players[pid]
	var lands := 0
	for inst in me.battlefield:
		if inst.is_land():
			lands += 1
	if lands < 4:
		return true
	for inst in me.hand:
		if not inst.is_land() and inst.data.cost.mana_value() > lands:
			return true
	return false


## Rank castable hand cards by value and cast the best one.
func _planned_cast(game: MtgGame, proposals: Array, sources: Array,
		reserve: Dictionary) -> Dictionary:
	last_action_nodes = 0
	var intact := _action_completed.all(func(id: int) -> bool:
		return game.players[pid].battlefield.any(func(c: CardInstance) -> bool:
			return c.id == id))
	if intact and not _action_line.is_empty() \
			and _action_context == _planning_key(game, _action_ignored, true):
		for option in proposals:
			if int(option["id"]) == int(_action_line[0]):
				_action_completed.append(_action_line.pop_front())
				return option
	_action_line.clear()
	_action_ignored.clear()
	_action_completed.clear()
	var planner := AiActionPlanner.new()
	planner.budget = profile.action_search_nodes
	# ONE BOARD, EACH ANSWER ONCE (smoothness campaign 2026-12-01): the
	# planner asks this for every ordering of the same cards. What one card
	# adds (its targets, cost, surcharge, mana keys) is read once per card,
	# and the tap plan once per distinct bill — the bill as it is built
	# (the colors in the order they were added, the keys in theirs), so
	# every answer is the one the plan itself gives.
	var parts := {}   # proposal id -> [spared ids, cost, extra, mana keys]
	var bills := {}   # the plan's inputs -> payable
	var line := planner.choose(proposals, func(cards: Array) -> bool:
		var cost := ManaCost.new()
		var extra := 0
		var keys: Array = []
		var spared: Dictionary = {}
		for i in cards.size():
			var part: Array = parts.get(int(cards[i]["id"]), [])
			if part.is_empty():
				var card: CardInstance = cards[i]["card"]
				var x: int = cards[i]["x"]
				part = [_own_target_ids(game, cards[i]["targets"]),
					game.spell_cost_for(pid, card.data, x, int(cards[i].get("mode", 0))),
					_generic_x(card.data, x) + game.spell_surcharge(pid, card.data),
					game.mana_usage_keys(card.data, card)]
				parts[int(cards[i]["id"])] = part
			spared.merge(part[0])
			cost = _combined_cost(cost, part[1])
			extra += int(part[2])
			var card_keys: Array = part[3]
			if i == 0: keys = card_keys.duplicate()
			else: keys = keys.filter(func(k: Variant) -> bool: return card_keys.has(k))
		# Different spells must share the same finite sources. Restricted mana
		# is used only if it is legal for every spell in this conservative line.
		if cards.size() > 1 and not reserve.is_empty():
			cost = _combined_cost(cost, reserve["cost"])
		if _free_at(cost, extra):
			return true
		var spared_ids: Array = spared.keys()
		spared_ids.sort()
		var bill := [cost.generic, cost.colored.keys(), cost.colored.values(), extra, keys, spared_ids]
		var known: Variant = bills.get(bill)
		if known != null:
			return bool(known)
		var line_plan := _plan_taps_from(_sources_sparing(sources, spared), cost, extra, keys)
		var payable := not line_plan.is_empty() and not _pain_kills(game, sources, line_plan)
		bills[bill] = payable
		return payable)
	last_action_nodes = planner.nodes
	var picked: Dictionary = line[0]
	# Only independent creature development has a predictable cache context.
	# Targeted/unknown effects may finish a plan, but always trigger replanning.
	if line.size() > 1 and line.all(func(p: Dictionary) -> bool: return p["independent"]):
		for option in line:
			_action_ignored.append(option["id"])
			_action_line.append(option["id"])
		_action_context = _planning_key(game, _action_ignored, true)
		_action_completed.append(_action_line.pop_front())
	return picked


func _planning_key(game: MtgGame, ignored: Array = [], resources := false) -> String:
	return AiObservation.key(game, pid, ignored, resources)


func _try_cast_best(game: MtgGame) -> String:
	var special := ALLIANCES_TACTICS.special_spell(game, self) if _lent_units.is_empty() else ""
	if special != "": return special
	# THE LAND AN UNTAPPER STANDS BACK UP (campaign 1210, ftricks T1,
	# [member AiProfile.untaps_lands_for_mana]): the ranking is run with each
	# untap on offer lent as one more tap of a land, and the untap is bought
	# below only when the chosen cast needs it ([code]land_untaps.gd[/code]).
	# Off, or with nothing to lend, the ranking as it was.
	if _lent_units.is_empty() and not _pool_pass:
		var lent: Array = LAND_UNTAPS.lend(game, self)
		if not lent.is_empty():
			_lent_units = lent
			var with_lent := _try_cast_best(game)
			_lent_units = []
			return with_lent
	var proposals: Array = []
	var best: CardInstance = null
	var best_value := 0.0
	var best_targets: Array = []
	var best_x := 0
	var best_mode := 0
	# THE RANKING THE TURN SEARCH CAPTURED ON THIS VERY BOARD, handed back
	# with its forced move ({} otherwise; sai-3, turn_search.gd
	# `kept_ranking`): the loop below is skipped and its outputs read back.
	var kept: Dictionary = TURN_SEARCH.kept_ranking(self)
	# Nothing in this ranking loop taps a land, so the available mana
	# sources are the same for every candidate: build them once.
	var sources: Array = MANA_STORES.spell_rows(game, self, _mana_sources(game)) \
		if kept.is_empty() else kept["sources"]   # a charged battery's store, for spells (mana_stores.gd)
	# Mana kept open for the held instant that has a job tonight (mage-go's
	# `canCastWhileReserving`, `heuristic.go`): a sorcery-speed cast that
	# would tap us out of it must be worth half again as much.
	var reserve: Dictionary = _held_reserve(game) if kept.is_empty() else kept["reserve"]
	# The counter the gate below keeps payable (campaign 2026-10-12 f-aiA,
	# b5-1/b5-2): read once, like the reserve. Unused with the gate off.
	var counter_kept: Dictionary = kept["counter_kept"] if not kept.is_empty() \
		else (_counter_to_keep(game, sources) if profile.holds_instants and profile.forecasts_tactics else {})
	var volley: Dictionary = _burn_volley(game, sources) if kept.is_empty() else {}   # campaign fix-ai-a (w6-3)
	var ranked: Array = []   # campaign fix-ai-c (w6-9): every ranked cast, for the sweeper's order
	var counter_spared: Dictionary = {}   # campaign 2026-10-12 f-aiA: ids paid around the counter
	var through_scope := _open_scope(_through_scopes, game)   # one board, one reading of its combat (sai-1)
	var playable: Array[CardInstance] = []
	if kept.is_empty():
		playable = game.playable_cards(pid)
	for inst in playable:
		if inst.is_land():
			continue
		if _is_reactive(inst.data) and not (profile.plans_modes and inst.data.is_modal()):
			continue   # counterspells/Fog wait for the response framework
		if _refused.has(str(inst.id)):
			continue   # refused this step already — do not tap for it twice
		if _cast_gate(game, inst) != "":
			continue   # locked, banned, or "Cast this spell only ..." — not now
		if _arrival_wasted(game, inst.data):
			continue   # a second legend, a second world: a card thrown away
		if _arrival_refused(game, inst):
			continue   # campaign fix-ai-c: a freeze in force, our creature the Drop's meal, nothing to discard
		if MIRAGE_TACTICS.dies_on_arrival(game, self, inst):
			continue   # a 2/0 with nothing to count, a Dreadnought with nothing to feed it (Pack 8)
		if _forced_arrival_harm(game, inst):
			continue   # campaign fix-ai-a (w6-4): its forced "target" arrival can only hit ours
		if _returns_itself(game, inst):
			continue   # review 2026-10-21 (ai-3): a Shrieking Drake cast to return itself
		if profile.holds_repeats and EffectIntent.permanent_repeats(inst.data, game, pid):
			continue   # a second Kismet, a second Winter Orb: the same card thrown away
		if not _sacrifice_fodder_ok(game, inst):
			continue   # "As an additional cost, sacrifice ..." with nothing worth giving
		if MIRAGE_TACTICS.flash_creature_waits(game, self, inst):
			continue   # a flash creature is their turn's (Pack 8)
		if MIRAGE_TACTICS.trick_aura_waits(game, self, inst):
			continue   # a trick aura is the combat's, then main 2's (Pack 8)
		# Cost modifiers (Gloom) are part of the real price — plan them in,
		# or the cast bounces off the engine and the AI stalls.
		var surcharge := game.spell_surcharge(pid, inst.data)
		# Restricted mana (Mishra's Workshop) pays only for what its key
		# names — the same answer the engine's pool gives.
		var keys: Array = game.mana_usage_keys(inst.data, inst)
		# THE PAYMENT ROW (Pack 8, 2026-10-03, forecasts_tactics): the
		# row the card's own picker pays with — Fireblast's two Mountains,
		# Spinning Darkness's three black cards — is what is checked, not
		# the printed cost it replaces ([method _paying_mode]).
		var row := _paying_mode(game, inst.data, inst)
		var row_cost: ManaCost = inst.data.cost if row < 0 \
			else game.spell_cost_for(pid, inst.data, 0, row, inst)
		var plan := _plan_taps_from(sources, row_cost, surcharge, keys)
		# A COST THAT IS ONLY {X} (Pack 9, 2026-10-06, forecasts_tactics):
		# Shifting Wall's printed cost plans as nothing at X = 0 and is not
		# "free" either, so it was never cast; its X is sized and planned
		# below like every other X.
		var x_only := profile.forecasts_tactics and row_cost.has_x \
			and row_cost.mana_value() == 0 and surcharge <= 0
		if plan.is_empty() and not _free_at(row_cost, surcharge) and not x_only:
			continue
		if SHOWN_ANSWERS.holds(game, self, inst):
			continue   # fragile to a shown answer, held one turn (fread R1, holds_for_shown_answers)
		if _pain_kills(game, sources, plan):
			continue   # the plan's taps together are the last life (2026-10-03)
		if not inst.data.cost.has_x \
				and _burn_kills(game, sources, plan, row_cost.mana_value() + surcharge):
			continue   # the mana it leaves floating burns our last life (Pack 8 bug pass)
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		# THE RENT (2026-09-26, AiProfile.pays_the_rent): a permanent that
		# charges its own upkeep is cast only when the mana to keep it
		# will be there — and a freezer only when the freeze favours us.
		if profile.pays_the_rent and not _rent_affordable(game, inst, sources, surcharge, keys):
			continue
		# THE PRECONDITION (2026-09-26, AiProfile.holds_duplicates): a
		# spell that does nothing without a permanent of ours to act on
		# is a card thrown away, like the second legend.
		if profile.holds_duplicates and intent.needs_own.is_valid() \
				and not _has_own_passing(game, intent.needs_own):
			continue
		var max_x := 0
		if inst.data.cost.has_x:
			max_x = _max_affordable_x(game, inst.data.cost,
				surcharge + OWN_GOAL.cast_mana_toll(game, self, inst), sources,   # tolls: an X leaves the Void's {3} (own_goal.gd)
				inst.data.x_color, keys)
			if inst.data.additional_life_is_x: max_x = _life_x_cap(game)
			# An X paid in OBJECTS (Infernal Harvest's X Swamps, Firestorm's
			# X discards — Pack 8): the objects bound X, and with no {X}
			# printed they are its only bound.
			var object_x: int = game.OBJECT_COSTS.max_x(game, pid, inst.data.object_costs, inst)
			if object_x >= 0:
				max_x = object_x if inst.data.cost.x_count == 0 else mini(max_x, object_x)
			if max_x <= 0:
				continue
		# A held instant waits for its moment (their combat, their end
		# step) — unless it wins the game right now, or unless it is the
		# second half of a chain and the damage it borrows is wiped in
		# this turn's cleanup (2026-09-10, AiProfile.holds_x_burn; CR
		# 514.2, [method _finishes_damaged]).
		# ...or unless mana floating under a mana-burn rule would burn with
		# nothing else ranked, and this card's plan spends it (campaign
		# 2026-10-12 f-aiA, b5-4: [method _spending_the_pool]).
		if _is_held_instant(inst, intent) \
				and not _lethal_burn(game, intent, max_x) \
				and not volley.has(inst.id) \
				and not _finishes_damaged(game, inst, intent) \
				and not _opens_the_win(game, inst, intent, max_x) \
				and not (_pool_pass and _plan_spends_pool(plan)) \
				and not TURN_SEARCH.releases(self, inst):   # the turn search's pre-combat removal (turn_search.gd)
			continue
		# Dark Ritual is worth exactly what it lets us cast this turn.
		if inst.data.card_name == "High Tide" and not FALLEN_EMPIRES_TACTICS.high_tide_enables(game, self, inst, sources):
			continue
		if intent.adds_mana and not _mana_spell_enables(game, inst, sources):
			continue
		# ...and CHANNEL is worth exactly the game it ends (2026-09-10,
		# AiProfile.reads_lethal_x). Off, it is the plain 3.00 spell the
		# pilot has always cast into an empty board.
		if intent.mana_for_life and profile.reads_lethal_x \
				and not _life_mana_enables(game, inst, sources):
			continue
		var sized := _volley_choice(game, inst, volley) if volley.has(inst.id) \
			else _plan_spell_choice(game, inst, max_x)   # {} = wait
		if sized.is_empty():
			continue
		if OWN_GOAL.x_permanent_refused(game, self, inst, sized): continue   # tolls: an X permanent sized to the stock under a land cap or a freeze (own_goal.gd)
		if SPELL_TIMING.sized_refusal(game, self, inst, sized) != "":
			continue   # an X too small, a cast that changes nothing (spell_timing.gd)
		var mode: int = sized["mode"]
		intent = _mode_intent(inst.data, mode)
		var x: int = sized["x"]
		var targets: Array = sized["targets"]
		var value: float = sized["value"]
		# THE URZA BLOCK'S PRICE OF A CAST (Pack 10, forecasts_tactics; 0.0
		# off): the lands an untap hands back for the next cast, their
		# dormant Opals our spell wakes, the echo it commits next upkeep to
		# (urza_spells.gd `cast_adjustment`).
		value += URZA_SPELLS.cast_adjustment(game, self, inst, sources)
		value += IDLE_CARDS.cast_adjustment(game, self, inst)   # a Sliver lord's grant to both tables (A6)
		value -= OWN_GOAL.stretch_charge(game, self, inst)   # a rung that does not mind the Rack (own_goal.gd, 2026-11-27)
		value -= SHOWN_ANSWERS.exposure(game, self, inst, value)   # the shown answer behind their open mana (fread R1)
		if profile.forecasts_tactics and _aims_at_own_fragile(game, targets):
			continue   # our own Skulking Ghost would be sacrificed (Pack 8)
		if not _cost_spares_targets(game, inst, targets, mode, x):
			continue   # campaign fix-ai-a (w6-12): the cost would eat the target
		# THE TARGET IS NOT THE PAYMENT (2026-10-03): with the targets
		# known, the plan is made again without any permanent of ours
		# among them — a Firebreathing aimed at a Tinder Wall was paid for
		# by sacrificing the Wall, and the engine refused the cast with
		# the Wall already gone.
		var spared := _own_target_ids(game, targets)
		if not spared.is_empty():
			plan = _plan_taps_from(_sources_sparing(sources, spared),
				game.spell_cost_for(pid, inst.data, x, mode, inst),
				_generic_x(inst.data, x) + surcharge, keys)
			# A BUYBACK ROW THE TARGET STARVES (Pack 9, 2026-10-06,
			# forecasts_tactics): Verdant Touch on one of our five lands has
			# four left for its buyback's five — the printed row, the same
			# spell, may still fit.
			if plan.is_empty() and profile.forecasts_tactics and mode > 0 \
					and inst.data.has_buyback() \
					and bool(game.payment_option_for(pid, inst.data, mode, inst).get("buyback", false)):
				var printed_plan := _plan_taps_from(_sources_sparing(sources, spared),
					game.spell_cost_for(pid, inst.data, x, 0, inst),
					_generic_x(inst.data, x) + surcharge, keys)
				if not printed_plan.is_empty():
					mode = 0
					plan = printed_plan
			if plan.is_empty() and not _free_at(game.spell_cost_for(pid, inst.data, x, mode, inst),
					surcharge):
				continue
			if _pain_kills(game, sources, plan):
				continue
		value -= _black_symbol_price(game, inst.data.cost)
		# OBJECT COSTS ARE PART OF THE PRICE (Pack 8, 2026-10-03): what an
		# additional or alternative cost eats — Kaervek's Spite's whole
		# board and hand, Infernal Harvest's X Swamps — on the same own-value
		# scale as a sacrifice. Unpayable at this X: not this card.
		var object_groups: Array = game.spell_object_costs(inst.data, mode, pid, inst)
		if not object_groups.is_empty():
			var object_cost: float = ALLIANCES_TACTICS.object_price(game, self, inst, object_groups, x)
			if is_inf(object_cost):
				continue
			# No board is too dear for the game itself: burn aimed at the
			# opponent that is lethal now is cast whatever it eats.
			var aimed_at_them := false
			for t in targets:
				if t.is_player and t.player_id != pid: aimed_at_them = true
			if not (aimed_at_them and _lethal_burn(game, intent, x)):
				value -= object_cost
		# DEVELOP AFTER COMBAT (2026-09-10, AiProfile.develops_late). In
		# our FIRST main phase only what Forge's `castPermanentInMain1`
		# would cast is cast; everything else has a whole second main
		# phase to be cast in, and the opponent declares its blocks
		# without it.
		if _develops_late(game) \
				and not _main1_worthy(game, inst, intent, targets, value):
			continue
		# THE RESERVE IS NEVER KEPT FROM THE CARD IT IS KEPT FOR
		# (2026-09-10): `for` names the instance [method _held_reserve]
		# is holding the mana for, and until the chain's second half
		# ([method _finishes_damaged]) no held instant ever reached this
		# line, so the card could not reserve against itself. Now it can:
		# a Lightning Bolt released to finish a creature the Fireball
		# damaged is exactly the card the reserve is about, and 1 R plus
		# 1 R is two mana it does not have.
		if not reserve.is_empty() and int(reserve.get("for", -1)) != inst.id \
				and value < float(reserve["value"]) * 1.5 \
				and _plan_taps_from(sources, _combined_cost(game.spell_cost_for(pid, inst.data, x, mode, inst), reserve["cost"]),
					_generic_x(inst.data, x) + surcharge).is_empty():
			continue
		# Phase 2: hold counterspell mana open. A marginal main-phase cast
		# that would tap us below {U}{U} while we hold a counter waits —
		# below the CHEAPEST PAYABLE counter's own cost, with the gate on
		# (campaign 2026-10-12 f-aiA, b5-1: [method _counter_gate_holds]).
		if profile.holds_instants and value < 6.0 \
				and _counter_gate_holds(game, plan, sources, counter_kept):
			# ...unless another plan pays for it AROUND the counter's own
			# sources (the planner's first plan may tap the one Island a
			# Remove Soul needs while three Mountains stand idle); the cast
			# then pays that way ([method _plan_around_counter]).
			var around := _plan_around_counter(counter_kept, sources,
				game.spell_cost_for(pid, inst.data, x, mode, inst),
				_generic_x(inst.data, x) + surcharge, keys)
			if around.is_empty():
				continue
			plan = around
			counter_spared[inst.id] = true
		# THE PLAN IS PUT TO THE ENGINE BEFORE A LAND IS TAPPED. Everything
		# above mirrors a rule; this asks the rule itself, with the FINAL
		# X, the player filter, the arity a rolled slot demands and the
		# divided arithmetic. Anything the mirror missed used to be paid
		# for and then refused, and the floating mana emptied at the next
		# step boundary (docs/ROADMAP.md, the dead-card sweep's class 4).
		if game.cast_refusal(pid, inst, targets, x, mode) != "":
			continue
		# THE ONE-PLY VETO (2026-09-10, AiProfile.checks_before_casting):
		# the engine has cleared the cast; this asks whether the POSITION
		# it leaves us in is worse than the one we are in.
		if _cast_veto(game, inst, intent, targets, x):
			continue
		value += _study_cast_bonus(game, inst, value)
		if not inst.data.cost.has_x:   # campaign fix-ai-c (w6-1): the burn it leaves, priced
			value -= _burn_price(game, sources, plan,
				game.spell_cost_for(pid, inst.data, x, mode, inst).mana_value() + surcharge)
		value -= _tap_toll_price(game, sources, plan)   # campaign fix-ai-c (fix-mana handover, w1-2)
		if profile.action_search_nodes > 0:
			proposals.append({"id": inst.id, "card": inst, "value": value,
				"x": x, "mode": mode, "targets": targets,
				"independent": inst.data.is_creature() and targets.is_empty()
					and not inst.data.is_modal()
					and inst.data.spell_effects.is_empty()
					and inst.data.triggered_abilities.is_empty()
					and inst.data.static_abilities.is_empty()
					and not inst.data.sacrifice_condition.is_valid()
					and inst.data.additional_sacrifice.is_empty()})
		ranked.append({"card": inst, "value": value, "x": x, "mode": mode,
			"targets": targets})   # campaign fix-ai-c (w6-9)
		if value > best_value:
			best = inst
			best_value = value
			best_targets = targets
			best_x = x
			best_mode = mode
	_close_scope(_through_scopes, through_scope)
	if not kept.is_empty():   # the captured ranking's outputs (sai-3)
		proposals = kept["proposals"]
		ranked = kept["ranked"]
		counter_spared = kept["counter_spared"]
		best = kept["best"]
		best_value = kept["best_value"]
		best_targets = kept["best_targets"]
		best_x = kept["best_x"]
		best_mode = kept["best_mode"]
	elif TURN_SEARCH.capturing(self):
		TURN_SEARCH.keep_ranking(self, {"sources": sources, "reserve": reserve,
			"counter_kept": counter_kept, "proposals": proposals, "ranked": ranked,
			"counter_spared": counter_spared, "best": best, "best_value": best_value,
			"best_targets": best_targets, "best_x": best_x, "best_mode": best_mode})
	# --- Campaign fix-ai-c (w6-9): THE SWEEPER GOES FIRST ---
	# A permanent our own sweep in hand would kill waits until the sweep
	# has been cast ([method _swept_by_our_sweeper]); the best of the rest
	# is chosen again from the same ranking.
	var swept := _swept_by_our_sweeper(game, ranked)
	if not swept.is_empty():
		proposals = proposals.filter(func(p: Dictionary) -> bool:
			return not swept.has(int(p["id"])))
		best = null
		best_value = 0.0
		for r in ranked:
			if swept.has((r["card"] as CardInstance).id) or float(r["value"]) <= best_value:
				continue
			best = r["card"]
			best_value = r["value"]
			best_targets = r["targets"]
			best_x = r["x"]
			best_mode = r["mode"]
	# --- end Campaign fix-ai-c (w6-9) ---
	if best == null:
		# THE POOL THAT WOULD BURN (campaign 2026-10-12 f-aiA, b5-4): one
		# more pass, a held instant the floating mana pays for let in.
		if _spending_the_pool(game):
			_pool_pass = true
			var spent := _try_cast_best(game)
			_pool_pass = false
			return spent
		return ""
	if profile.action_search_nodes > 0 and not proposals.is_empty():
		var picked := _planned_cast(game, proposals, sources, reserve)
		best = picked["card"]
		best_x = picked["x"]
		best_mode = picked["mode"]
		best_targets = picked["targets"]
	# THE TURN SEARCH (campaign 2026-12-11, fsearch): the ranking handed to the
	# search, or the search's move made in place of the pick (turn_search.gd).
	if not _turn_steer.is_empty():
		var steered: Dictionary = TURN_SEARCH.steer(self, ranked,
			{"card": best, "x": best_x, "mode": best_mode, "targets": best_targets})
		if steered.is_empty():
			return ""
		best = steered["card"]
		best_x = int(steered["x"])
		best_mode = int(steered["mode"])
		best_targets = steered["targets"]
	# The sources the kept counter pays with stay untapped when the ranking
	# priced this cast around them (campaign 2026-10-12 f-aiA, b5-1).
	best_x = OWN_GOAL.x_under_toll(game, self, best, best_x)   # tolls: no X into the Void unpaid (own_goal.gd)
	var spared_now := _own_target_ids(game, best_targets)
	if counter_spared.has(best.id):
		spared_now.merge(_counter_plan_ids(counter_kept, sources))
	var lent_units := _lent_units   # campaign 1210, ftricks T1: the plan that pays is the real one
	_lent_units = []
	var plan := _plan_taps(game, game.spell_cost_for(pid, best.data, best_x, best_mode, best),
		_generic_x(best.data, best_x) + game.spell_surcharge(pid, best.data),
		game.mana_usage_keys(best.data, best), spared_now)
	if plan.is_empty() and not lent_units.is_empty() \
			and game.cast_refusal(pid, best, best_targets, best_x, best_mode) == "" \
			and not _free_at(game.spell_cost_for(pid, best.data, best_x, best_mode, best),
				_generic_x(best.data, best_x) + game.spell_surcharge(pid, best.data)):
		_action_line.clear()
		return LAND_UNTAPS.buy(game, self, lent_units, best,
			game.spell_cost_for(pid, best.data, best_x, best_mode, best),
			_generic_x(best.data, best_x) + game.spell_surcharge(pid, best.data),
			game.mana_usage_keys(best.data, best), spared_now)
	# Revalidate the entire selected choice before spending any source.
	if game.cast_refusal(pid, best, best_targets, best_x, best_mode) != "" \
			or (plan.is_empty() and not _free_at(game.spell_cost_for(pid, best.data, best_x, best_mode, best),
				_generic_x(best.data, best_x) + game.spell_surcharge(pid, best.data))) \
			or _pain_kills(game, sources, plan) \
			or _burn_kills(game, sources, plan,
				game.spell_cost_for(pid, best.data, best_x, best_mode, best).mana_value() \
					+ _generic_x(best.data, best_x) + game.spell_surcharge(pid, best.data)):
		_action_line.clear()
		return ""
	# THE ANNOUNCEMENT (campaign fix-ai-c, the fix-engine handover of w7-5,
	# CR 601.2a-i): the cast is announced before a land is tapped, so a tap
	# trigger raised while paying (City of Brass, Psychic Venom, Manabarbs)
	# waits and goes on the stack ABOVE the spell — the cast is no longer
	# refused and held with the mana floating ([method _wait_out]). The
	# cast closes the bracket; a refusal closes it below.
	var announced := game.begin_announcement(pid) == ""
	# Floating mana is already in the pool; the run stops tapping once the
	# pool covers the bill (campaign fix-mana, w1-1: a Mana Flare's bonus).
	ManaPlanner.run_plan(game, pid, plan, game.spell_cost_for(pid, best.data, best_x, best_mode, best),
		_generic_x(best.data, best_x) + game.spell_surcharge(pid, best.data), game.mana_usage_keys(best.data, best))
	_cost_spares = _own_target_ids(game, best_targets)   # campaign fix-ai-a (w6-12)
	var err := game.cast_spell(pid, best, best_targets, best_x, best_mode)
	_cost_spares = {}
	if err != "":
		if announced:
			game.end_announcement(pid)   # campaign fix-ai-c (w7-5): the payment's triggers go on now
		if _wait_out(game, best):
			return "holds %s until the stack clears" % best.data.card_name
		# A plan/engine disagreement is an AI bug worth hearing about, but
		# never worth crashing a duel: log, remember, fall through to pass.
		# The card is still in its hand: the line is the computer's own,
		# and the table reads it without the card (bug campaign 2026-12-16,
		# xface; the refusal may name the card too).
		game.log_line("(AI cast of %s refused: %s)" % [best.data.card_name, err], null, "", pid,
			"(AI cast refused)")
		_refused[str(best.id)] = true
		return ""
	if _intent_of(best).wheels > 0:
		_wheel_turn = _turn_key(game)   # campaign fix-ai-c (w6-15): one wheel a turn
	return "cast %s" % best.data.card_name


## THE REFUSAL THE PLANNER CAN WAIT OUT — and the whole reason the memo
## needs to tell one from the other (docs/ROADMAP.md, "The tap-trigger
## refusal", 2026-09-05).
##
## `cast_refusal` cleared this exact cast a few lines above, with the
## stack EMPTY, because [method act] only reaches the main-phase planner
## with an empty stack. So if the stack is no longer empty the only thing
## that can have filled it is OUR OWN TAPS: a tap-triggered ability —
## Manabarbs, Psychic Venom, Blight — went on the stack in the middle of
## paying, and CR 601.2a's sorcery timing then refuses the spell it was
## being paid for. Nothing about the DECISION was wrong and nothing about
## it will be wrong one priority round from now: the mana stays in the
## pool until the step ends (CR 500.4), the trigger resolves, and the
## same cast is made from the floating mana without tapping a second
## land ([method ManaPlanner.sources] sorts the pool first, so the retry
## has nothing left to tap for).
##
## Memoing it is what threw the turn away — 1,143 of the 1,271 refused
## casts in the X-seam pass's 258-deck census, and every one of them cost
## the AI both the card and the life the trigger charged for it.
##
## STRUCTURAL, not a string match: the test is "did the stack fill up
## while we were paying", which is a fact about the game rather than
## about the wording of a message, and it cannot mistake a refusal that
## really does stand — a retry with an empty stack IS memoed, because
## this returns false there.
func _wait_out(game: MtgGame, inst: CardInstance) -> bool:
	if game.stack.is_empty():
		return false
	game.log_line("(AI holds %s: the stack filled up while it was paying)"
		% inst.data.card_name, null, "", pid,
		"(AI holds a card: the stack filled up while it was paying)")   # the card is still in its hand
	return true


# --- Campaign fix-ai-c: casting policy ---
#
# Readings the cast ranking ([method _try_cast_best]) asks before it
# prices a card (whole-game campaign, 2026-10-07; all under [member
# AiProfile.forecasts_tactics], off = the old ranking). Every shape is read
# off the board and off the card's PRINTED lines — the channel [method
# _card_freezes] and [method _rent_of_data] already read — never off a
# card's name.


## The turn this seat last cast a wheel (w6-15): one wheel a turn. "" none.
var _wheel_turn := ""


## This game's turn, as a key a memo can hold across games.
static func _turn_key(game: MtgGame) -> String:
	return "%d:%d" % [game.get_instance_id(), game.turn_number]


## Is [param inst] a card whose arrival does nothing but harm right now?
## Four readings, each a card thrown away:
##  * w1-5 a FREEZER while the freeze is already in force, and any rent
##    card whose only text is statics that do not stack, beside a copy of
##    our own ([method _freeze_in_force], [method _rent_copy_in_play]) —
##    a second Stasis doubles the rent and changes nothing;
##  * a second copy of an engine one copy already repeats (Pestilence,
##    [method _repeatable_copy_in_play]);
##  * w6-13 a permanent whose upkeep destroys THE CREATURE WITH THE LEAST
##    POWER while that creature is ours, or while there is none at all
##    ([method _least_power_meal_is_ours]) — Drop of Honey beside our own
##    Llanowar Elves ate our board one upkeep at a time;
##  * w2-5 a creature sacrificed on arrival unless we discard a card we do
##    not hold ([method _arrival_discard_unpaid]) — Balduvian Horde into an
##    empty hand, Thundering Wurm with no land card;
##  * k5-2 a permanent that ENTERS AS A COPY with no shape on the table its
##    copy lives as ([method _copy_shape_missing]) — a Clone onto an empty
##    board, a Copy Artifact with no artifact in play.
func _arrival_refused(game: MtgGame, inst: CardInstance) -> bool:
	if not profile.forecasts_tactics:
		return false
	return _freeze_in_force(game, inst.data) or _rent_copy_in_play(game, inst.data) \
		or _repeatable_copy_in_play(game, inst.data) \
		or _least_power_meal_is_ours(game, inst) or _arrival_discard_unpaid(game, inst) \
		or _copy_shape_missing(game, inst) \
		or OWN_GOAL.is_rescue(self, inst)   # campaign 2026-11-26: a response's card


## w1-5: does [param data] freeze the untap step ([method _card_freezes])
## while every land on both sides of the table already skips it? The freeze
## is global, so one in force — ours or theirs — is the whole of it.
func _freeze_in_force(game: MtgGame, data: CardData) -> bool:
	if not _card_freezes(data):
		return false
	var lands := 0
	for inst in game.all_battlefield():
		if not inst.is_land():
			continue
		if not inst.cur_skips_untap:
			return false
		lands += 1
	return lands > 0


## w1-5, generalised: a rent card ([method _rent_of_data]) whose only other
## text is statics that do not stack ([method EffectIntent.stacks]), with a
## face-up copy already on our battlefield. The copy's statics already
## apply; the second adds only its rent.
func _rent_copy_in_play(game: MtgGame, data: CardData) -> bool:
	if not data.is_permanent_type() or data.is_creature() or data.is_land() \
			or data.is_aura() or data.static_abilities.is_empty():
		return false
	if _rent_of_data(data) == "" or data.triggered_abilities.size() != 1 \
			or not data.activated_abilities.is_empty() or not data.mana_abilities.is_empty():
		return false
	if EffectIntent.stacks(data):
		return false
	for perm in game.players[pid].battlefield:
		if not perm.face_down and perm.data.card_name == data.card_name:
			return true
	return false


## Pestilence (w3, seen outside its area): a permanent whose whole worth
## is activated abilities ONE copy already repeats — no {T}, no limit a
## turn, no sacrifice or counter in the cost, no static, and no trigger
## but its own sacrifice clause — with a face-up copy on our battlefield.
## The second Pestilence adds no activation the first does not have, and
## one more card for the empty board to take at end of turn; in hand it is
## the backup a Disenchant cannot reach. The Wizard cast three.
##
## A MANA ABILITY ONE COPY REPEATS counts the same way (the polish pass,
## 2026-10-28; review of 2026-10-21: "with combos off, the Wizard casts a
## second, useless Ashnod's Altar ahead of a Hill Giant"): no {T}, no
## limit a turn, nothing of the source's own given up — "Sacrifice a
## creature: Add {C}{C}" runs out of creatures, never out of Altars
## ([method _mana_ability_repeats]).
func _repeatable_copy_in_play(game: MtgGame, data: CardData) -> bool:
	if not data.is_permanent_type() or data.is_creature() or data.is_land() \
			or data.is_aura() or not data.static_abilities.is_empty() \
			or (data.activated_abilities.is_empty() and data.mana_abilities.is_empty()):
		return false
	for mana in data.mana_abilities:
		if not _mana_ability_repeats(mana):
			return false
	for ability in data.activated_abilities:
		if ability.tap_cost or ability.sacrifice_cost or ability.max_per_turn > 0 \
				or ability.turn_restriction != 0 or ability.counter_cost_kind != "" \
				or ability.sacrifice_filter.is_valid() or ability.exile_cost \
				or ability.return_cost:
			return false
	var own := data.card_name.to_lower()
	for trigger in data.triggered_abilities:
		var lower: String = trigger.text.to_lower()
		if not (lower.contains("sacrifice " + own) or lower.contains("sacrifice this")):
			return false
	for perm in game.players[pid].battlefield:
		if not perm.face_down and perm.data.card_name == data.card_name:
			return true
	return false


## Does ONE copy of a permanent already make every mana [param mana] could
## make — no {T}, no once a turn, no counter put on it, nothing of the
## source itself sacrificed or exiled, no other object as a price? Then a
## second copy is no second source: what limits it is the bodies or the
## mana or the life it eats, and the first copy eats those as well.
static func _mana_ability_repeats(mana: ManaAbility) -> bool:
	return not mana.taps_source and not mana.sacrifice_source \
		and not mana.exile_source and mana.max_per_turn == 0 \
		and mana.put_counter_kind == "" and mana.counter_cost_kind == "" \
		and mana.object_costs.is_empty() \
		and mana.activation_zone == Mtg.Zone.BATTLEFIELD


## Pestilence: what a sweep that leaves NO creature on the battlefield costs
## in the permanents that are sacrificed for it — every one whose end-step
## trigger reads "if there are no creatures on the battlefield, sacrifice"
## (Pestilence's own clause), ours at minus its worth and theirs at plus,
## on [method _sweep_value]'s own scale (before W_BOARD). 0.0 when a
## creature survives [param effect] at [param n] in [param scope], when no
## creature dies at all, and off [member AiProfile.forecasts_tactics]. Two
## activations that took a Dauthi Slayer of ours with their last creature
## took all three of our Pestilences at the end step.
func _empty_board_toll(game: MtgGame, effect: EffectBase, n: int, scope: int) -> float:
	if not profile.forecasts_tactics:
		return 0.0
	var died := false
	for inst in game.all_battlefield():
		if not inst.is_creature():
			continue
		if not _sweep_kills(effect, inst, n, scope):
			return 0.0   # a creature is left: nothing is sacrificed
		died = true
	if not died:
		return 0.0
	var toll := 0.0
	for perm in game.all_battlefield():
		for trigger in perm.cur_triggered_abilities:
			if trigger.event_type == Mtg.EventType.END_STEP_START \
					and trigger.text.to_lower().contains("if there are no creatures on the battlefield, sacrifice"):
				var worth := Evaluator.permanent_value(perm, profile)
				toll += -worth if perm.controller_id == pid else worth
				break
	return toll


## A cumulative upkeep paid in bodies for THEM (Varchild's War-Riders,
## w3, seen outside its area): "Give an opponent N Survivors for cumulative
## upkeep?" The gift is N creatures on their side for good, each a 1/1 that
## attacks us and blocks for them; the body kept is its power on our side.
## Kept while its power is more than the bodies it hands over — the hint
## (N <= 3) paid three upkeeps, handed over six Survivors and lost the race
## they ran. Returns 1 (pay), 0 (let it go), or -1 when [param prompt] is
## not this question. forecasts_tactics.
func _upkeep_gift_answer(game: MtgGame, prompt: String) -> int:
	if not profile.forecasts_tactics or game.current_step() != Mtg.Step.UPKEEP:
		return -1
	var lower := prompt.to_lower()
	if not lower.begins_with("give an opponent ") or not lower.contains("for cumulative upkeep"):
		return -1
	var count := lower.trim_prefix("give an opponent ").get_slice(" ", 0).to_int()
	if count <= 0:
		return -1
	var source: CardInstance = null
	for inst in game.players[pid].battlefield:
		if inst.data.card_name == game.current_resolution_source():
			source = inst
			break
	if source == null:
		return -1
	return 1 if source.cur_power > count else 0


## w6-13: does one of the upkeep [param triggers] destroy "the creature
## with the least power"? Read off the printed line (Drop of Honey).
static func _destroys_least_power(triggers: Array) -> bool:
	for trigger in triggers:
		if trigger.event_type == Mtg.EventType.UPKEEP_START \
				and trigger.text.to_lower().contains("destroy the creature with the least power"):
			return true
	return false


## The creature a least-power feeder controlled by [param chooser] takes
## from [param bodies] (skipping [param skip]): the least power on the
## table, and of a tie the one NOT the chooser's — the choice is the
## feeder's controller's (Drop of Honey's "you choose one of them"), and
## nobody feeds their own board. Null with no creature at all.
static func _least_power_meal(bodies: Array, chooser: int, skip: Array = []) -> CardInstance:
	var meal: CardInstance = null
	for inst in bodies:
		if not inst.is_creature() or skip.has(inst):
			continue
		if meal == null or inst.cur_power < meal.cur_power \
				or (inst.cur_power == meal.cur_power and meal.controller_id == chooser
					and inst.controller_id != chooser):
			meal = inst
	return meal


## w6-13: would [param inst], cast now, eat a creature of OURS at our next
## upkeep — or find nothing to eat (it then sacrifices itself)?
func _least_power_meal_is_ours(game: MtgGame, inst: CardInstance) -> bool:
	if not _destroys_least_power(inst.data.triggered_abilities):
		return false
	var meal := _least_power_meal(game.all_battlefield(), pid)
	return meal == null or meal.controller_id == pid


## w2-5: is [param inst] a creature whose arrival trigger sacrifices it
## "unless you discard a card" (Balduvian Horde: "a card at random";
## Thundering Wurm, Fallow Wurm: "a land card"; Mercenary Knight: "a
## creature card") with no such card in our hand besides itself?
func _arrival_discard_unpaid(game: MtgGame, inst: CardInstance) -> bool:
	if not inst.data.is_creature():
		return false
	for trigger in inst.data.triggered_abilities:
		if trigger.event_type != Mtg.EventType.ENTERS_BATTLEFIELD:
			continue
		var lower: String = trigger.text.to_lower()
		var at := lower.find("unless you discard a ")
		if at < 0:
			continue
		var wanted := lower.substr(at + "unless you discard a ".length())
		var paid := false
		for card in game.players[pid].hand:
			if card == inst:
				continue
			if wanted.begins_with("land card") and not card.data.is_land():
				continue
			if wanted.begins_with("creature card") and not card.data.is_creature():
				continue
			paid = true
			break
		if not paid:
			return true
	return false


## k5-2: does [param inst] ENTER AS A COPY ([member CardData.enters_as_copy]
## — Clone, Vesuvan Doppelganger, Copy Artifact) with no shape on the
## battlefield that its copy lives as? (0.50.65 bug campaign, k5-2.) The
## arrival declines a shape the 1997 legend rule buries ([method
## answer_card], [method MtgGame.legend_copy_is_buried]), so with no
## permanent its own filter takes, or only legends already in play, the
## card enters as printed: a 0/0 that dies at once, an enchantment with no
## text. The Lab saw 3 of 125 copy arrivals die so — a Doppelganger with
## only an opposing Sir Shandlar to copy, a Clone onto an empty board — and
## the adventure's Shapeshifter plays four Clones and two Doppelgangers.
## The shapes are gathered the way the arrival gathers them ([method
## MtgGame._apply_enters_as_copy]), off the public battlefield; a
## face-down permanent copies as a nameless 2/2 and is a shape that lives.
func _copy_shape_missing(game: MtgGame, inst: CardInstance) -> bool:
	var spec: Dictionary = inst.data.enters_as_copy
	if spec.is_empty():
		return false
	var filter: Callable = spec.get("filter", Callable())
	for other in game.all_battlefield():
		if other == inst or (filter.is_valid() and not bool(filter.call(other))):
			continue
		if not game.legend_copy_is_buried(other):
			return false
	return true


## w6-9: the ids of the permanents in [param ranked] (the cast ranking's
## rows) that a SWEEPER in the same ranking, worth casting now, would kill
## if it were cast after them — Wrath of God after the White Knight it then
## destroys. Read with the sweep's own death rule ([method _sweep_kills])
## on the card as it would arrive, at the X the sweep is ranked at, and the
## sweep's scope (a sweep of their side alone kills nothing of ours).
func _swept_by_our_sweeper(game: MtgGame, ranked: Array) -> Dictionary:
	var out: Dictionary = {}
	if not profile.forecasts_tactics or ranked.size() < 2:
		return out
	for row in ranked:
		var sweeper: CardInstance = row["card"]
		if float(row["value"]) <= 0.0 or sweeper.data.is_modal():
			continue
		for effect in sweeper.data.spell_effects:
			if not (effect is DestroyAllEffect or effect is DamageAllEffect):
				continue
			var n := 0
			if effect is DamageAllEffect:
				n = int(row["x"]) if effect.use_x else effect.amount
			var scope := MIRAGE_TACTICS.sweep_scope(game, effect, pid)
			for other in ranked:
				var card: CardInstance = other["card"]
				if card != sweeper and card.data.is_permanent_type() \
						and _sweep_kills(effect, card, n, scope):
					out[card.id] = true
	return out


## w6-10: does [param ritual]'s mana make a card in hand castable AND worth
## casting — the ranking's own question ([method _size_and_aim]: targets,
## X, value; the engine's [method MtgGame.cast_refusal]) asked with the
## Ritual's mana in place of the source that paid for it? The old reading
## summed mana and printed worth, and three black mana for a Contagion
## with no creature to hit burned (Mishra's Factory animated, the source
## the sum still counted).
func _ritual_has_a_use(game: MtgGame, ritual: CardInstance, sources: Array) -> bool:
	var surcharge := game.spell_surcharge(pid, ritual.data)
	var keys: Array = game.mana_usage_keys(ritual.data, ritual)
	var paid := _plan_taps_from(sources, ritual.data.cost, surcharge, keys)
	if paid.is_empty() and not _free_at(ritual.data.cost, surcharge):
		return false
	var rows: Array = sources.filter(func(s: Array) -> bool:
		for step in paid:
			if step[0] == s[0] and int(step[1]) == int(s[1]):
				return false
		return true)
	var unit := 0
	for e in ritual.data.spell_effects:
		if e is AddManaEffect:
			for pair in e.produces:
				for k in int(pair[1]):
					rows.append([null, MIRAGE_TACTICS.LAND_UNIT_BASE + unit, int(pair[0]),
						1, false, "", 0, 0])
					unit += 1
	for other in game.players[pid].hand:
		if other == ritual or other.is_land() or _is_reactive(other.data):
			continue
		if _refused.has(str(other.id)) or _cast_gate(game, other) != "" \
				or _arrival_wasted(game, other.data) or _arrival_refused(game, other):
			continue
		if Evaluator.card_value(other.data) < 3.0:
			continue   # the old bar: a Ritual is a card too
		var extra := game.spell_surcharge(pid, other.data)
		var other_keys: Array = game.mana_usage_keys(other.data, other)
		if _free_at(other.data.cost, extra):
			continue
		var max_x := 0
		if other.data.cost.has_x:
			if _max_affordable_x(game, other.data.cost, extra, sources,
					other.data.x_color, other_keys) >= 1:
				continue   # castable already
			max_x = _max_affordable_x(game, other.data.cost, extra, rows,
				other.data.x_color, other_keys)
			if max_x < 1:
				continue
		else:
			if not _plan_taps_from(sources, other.data.cost, extra, other_keys).is_empty():
				continue   # castable already: the Ritual is not what it waits for
			if _plan_taps_from(rows, other.data.cost, extra, other_keys).is_empty():
				continue   # still short, colours included
		var mode := _pick_mode(game, other.data)
		var choice := _size_and_aim(game, other, _mode_intent(other.data, mode), max_x, mode)
		if choice.is_empty() or float(choice.get("value", 0.0)) <= 0.0:
			continue   # nothing to aim at, nothing worth doing
		if game.cast_refusal(pid, other, choice.get("targets", []),
				int(choice.get("x", 0)), mode) != "":
			continue
		# ...AND THE RANKING WOULD THEN CAST IT (campaign 2026-10-12 f-aiA,
		# b5-4): a Terror held for their turn licensed the Ritual and was
		# then held, and the three black mana burned.
		if _ranking_would_wait(game, other, choice, mode, rows):
			continue
		return true
	return false


## THE RANKING'S OWN GATES, asked of [param inst] in hand before any
## payment (review of 2026-10-21, finding ai-1): the cards [method
## _try_cast_best] passes over before it asks what they cost, in its own
## order. For a reader that makes mana for the hand (CARD-COMBOS' "mana
## for the hand", `card_combos.gd` `_hand_casts`) and must not make it for
## a card the ranking will never cast — a Counterspell held for a response
## burned the loop's mana.
func _ranking_gates_refuse(game: MtgGame, inst: CardInstance) -> bool:
	if inst.is_land():
		return true
	if _is_reactive(inst.data) and not (profile.plans_modes and inst.data.is_modal()):
		return true
	if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
		return true
	if _arrival_wasted(game, inst.data) or _arrival_refused(game, inst) \
			or MIRAGE_TACTICS.dies_on_arrival(game, self, inst) \
			or _forced_arrival_harm(game, inst) or _returns_itself(game, inst):
		return true
	if profile.holds_repeats and EffectIntent.permanent_repeats(inst.data, game, pid):
		return true
	if not _sacrifice_fodder_ok(game, inst):
		return true
	return MIRAGE_TACTICS.flash_creature_waits(game, self, inst) \
		or MIRAGE_TACTICS.trick_aura_waits(game, self, inst) \
		or SHOWN_ANSWERS.holds(game, self, inst)   # fread R1


## w1-6: would [param aura], hung on [param host], animate a non-creature
## into a body of no size — a static that sets the host's power and
## toughness "equal to its mana value" (Animate Artifact), on a host whose
## mana value is 0 (a Mox, a token)? It dies to the state-based check the
## moment it is a creature (CR 704.5f). Read off the printed line.
func _animates_to_nothing(aura: CardData, host: CardInstance) -> bool:
	if not profile.forecasts_tactics or not aura.is_aura() or host.is_creature() \
			or host.data.cost.mana_value() > 0:
		return false
	for ability in aura.static_abilities:
		var lower: String = ability.text.to_lower()
		if lower.contains("equal to its mana value") \
				or lower.contains("equal to its converted mana cost"):
			return true
	return false

# --- end Campaign fix-ai-c: casting policy ---


## THE ONE-PLY VETO (2026-09-10, [member AiProfile.checks_before_casting];
## `docs/forge/casting.md` P8). Would this cast leave us WORSE OFF than
## simply passing — once the spell has resolved and the one answer the
## table is already showing has been taken?
##
## [forge] `forge-ai/src/main/java/forge/ai/simulation/OnePlaySafetyChecker.java:23-31`
## (commit `b09a3d3f`) runs the heuristic picker, COPIES the game, replays
## that one play and refuses it when the score drops. We cannot copy the
## game and do not have to (`docs/forge/casting.md` §6.4):
## [method Evaluator.position_score] is a sum of four counted quantities,
## so the position after a cast is ARITHMETIC — the card leaves the hand,
## the victim leaves their board, the life totals move, our permanent
## arrives. That is [method _cast_projection], and it costs one pass over
## the targets.
##
## THE ANSWER IS THE ONE THE TABLE IS ALREADY SHOWING, AND NO OTHER. The
## note asks for "the opponent's obvious answer"; the only answer a seat
## may READ is the one it can see, so it is an activated ability on THEIR
## battlefield that they can pay for right now and that would take the
## body straight off again ([method _answered_on_arrival]) — a Prodigal
## Sorcerer's ping, a Rod of Ruin, an Orcish Artillery. Their hand is not
## looked at. The note's other clause — a guessed Lightning Bolt behind
## open red mana — is not a veto here. Since 2026-12-11 (AI campaign,
## fread R1) it is a HEDGE in the cast ranking, read from the answers the
## opponent has SHOWN (the seat's own per-duel memory, [member
## shown_answers], and a match's [AiMatchMemory]) and the mana they have
## open: it prices a fragile creature's cast down and never refuses one
## (engine/ai/shown_answers.gd, [member AiProfile.reads_shown_answers]).
##
## AND THE SWING THEIR CREATURES MAKE NEXT TURN IS NOT COUNTED, because
## the body is not on the table to block it: with no instance to hand,
## [method _damage_after_value_blocks] answers the same number on both
## sides of the comparison and the term cancels.
##
## IT ABSTAINS UNLESS THE ANSWER IS THERE. A cast nothing on the table
## answers is never vetoed whatever the projection says — a veto with no
## answer in it is exactly the "pessimistic projection that never casts
## into open red mana" the note's own risk paragraph names. And a
## DESPERATE PLAY IS ALLOWED TO BE DESPERATE: [method _in_danger] — the
## panic line read against the damage their board would actually land —
## lifts it, which is Forge's own escape ("desperate plays are ok if next
## combat was already likely to kill AI").
func _cast_veto(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		targets: Array, x_value: int) -> bool:
	if not profile.checks_before_casting:
		return false
	if intent.unknown or not intent.makes_token.is_empty():
		return false   # a payoff the projection cannot price: no opinion
	# THE FINISHER (2026-09-10, this knob's own sentence with a TRIGGER in
	# place of an activated ability, and — behind [member
	# AiProfile.holds_the_closer], which every preset ships at its null —
	# with a RACE in place of a ping): a body the table's own appetite
	# eats at the next upkeep is answered before it has blocked once, and
	# a closer committed into a board that out-runs it is the card this
	# deck wins with, spent. Both are lifted by [method _in_danger]
	# exactly as the ping is.
	if _fed_on_arrival(game, inst) or _holds_the_closer(game, inst):
		return not _in_danger(game)
	if not _answered_on_arrival(game, inst.data):
		return false
	if _in_danger(game):
		return false
	return _cast_projection(game, inst, intent, targets, x_value) < 0.0


## THE APPETITE ALREADY ON THE TABLE (2026-09-10, [member
## AiProfile.checks_before_casting]). Would the creature this cast puts on
## the battlefield be the NEXT MEAL of a feeder already in play — a
## permanent whose upkeep trigger declares an appetite the body satisfies,
## with nothing cheaper of ours to be fed in its place?
##
## THE MALFUNCTION IT CLOSES, reproduced on HEAD before a line was
## written. The Deck's own list plays three copies of the pool's one
## feeder, and the feeder eats at EVERY player's upkeep — its controller's
## included. Fifty games of `decks/variants/the_deck_serra.deck` against
## White Knights: 56 Serra Angels cast, 33 of them destroyed at OUR OWN
## upkeep with OUR OWN enchantment on the table, and the two Angels
## attacked 29 times in fifty games between them. Five mana for a body
## that is summoning-sick (CR 302.6) until the very upkeep that eats it
## can only ever BLOCK once, which is why [method _in_danger] — where a
## block once is exactly what is wanted — is the escape and the whole of
## it.
##
## IT IS THE VETO'S OWN SENTENCE, not a second idea: "the answer the table
## is already showing" ([method _answered_on_arrival]) reads an ACTIVATED
## ability on THEIR battlefield, and a printed appetite is the same answer
## written as a trigger. It is read on BOTH sides of the table, because
## the feeder in this pool is symmetric — theirs eats our body at our
## upkeep just as ours does.
##
## The reading is [method _is_next_meal]'s, unchanged and asked of our own
## side: the card is still in hand, so the spec's zone check cannot be put
## to it; its own filter and printed protection can, and a creature of
## ours already on the table worth no more than the newcomer shelters it.
func _fed_on_arrival(game: MtgGame, inst: CardInstance) -> bool:
	if not inst.data.is_creature():
		return false
	return _is_next_meal(game, inst, pid)


## THE CLOSER HELD UNTIL THE BOARD IS LOCKED (2026-09-10, [member
## AiProfile.holds_the_closer]; docs/ROADMAP.md, "THE DECK, THIRD PASS"
## §6). The finisher of a control deck is not a blocker and not
## development: it is the card the game ends with, and committing it into
## a board that still out-runs it spends the win condition to buy one
## combat.
##
## BUILT WHOLE, MEASURED AND REFUSED: every preset ships the field at its
## null, so what follows is dead on the shipped pilot and alive from one
## Deck Lab command. −0.4 ±2.9 on the very pair it was written for with 6
## games flipped to a win against 14 away, and about fifty games of four
## thousand taken off Blue Skies — the one starter that holds a
## counterspell beside its creatures — across the starter matrix. A flier
## deck's Mahamoti Djinn is its clock, not its finisher, and this reading
## cannot tell the two apart from the hand alone
## (`docs/ai-difficulty.md` §4).
##
## THE FOUR READINGS, all of them the pilot's own and none of them a card
## name. A COUNTER IN HAND ([method _holding_counter]) — a hand with no
## answer in it has nothing to wait for, and that one line is what keeps
## this off every aggro deck in the pool: an attacker held back by a hand
## that cannot follow it up is not a finisher waiting for its moment, it
## is a blocker sulking. [method _is_the_closer]: this body is the fastest
## clock we have and our table has no other. [method _out_raced]: the
## crack-back search's own gate — their attackers' power against our life
## over the turns this body needs. [method _board_is_locked]: their attack
## grounded by a static of ours or eaten by a feeder. Held while they can
## race it and the board is not locked — which is the article's sentence
## exactly, since "a Moat or an Abyss on the table with a counter in hand"
## is this conjunction turning over — and cast whatever any of it says
## when [method _in_danger] wants the block.
func _holds_the_closer(game: MtgGame, inst: CardInstance) -> bool:
	if not profile.holds_the_closer:
		return false
	if not inst.data.is_creature():
		return false
	if not _holding_counter(game):
		return false
	if not _is_the_closer(game, inst):
		return false
	if _board_is_locked(game):
		return false
	return _out_raced(game, inst)


## Is [param inst] the body this deck's game ends with? Two counted facts
## and no card name: nothing we control is worth as much (so casting it
## commits the best body we have), and our own table cannot already close
## faster than it can (the attackers we control put through less power
## than this one body would). A deck whose board is already the clock has
## no finisher to hold — it has an attack.
func _is_the_closer(game: MtgGame, inst: CardInstance) -> bool:
	if inst.cur_power <= 0:
		return false
	var worth := Evaluator.permanent_value(inst, profile)
	var ours := 0
	for other in game.players[pid].battlefield:
		if not other.is_creature():
			continue
		if Evaluator.permanent_value(other, profile) >= worth:
			return false
		if not other.has_keyword(Mtg.Keyword.DEFENDER) and not other.cur_cant_attack:
			ours += maxi(other.cur_power, 0)
	return ours < inst.cur_power


## Can their board still out-run [param inst]? The turns the closer needs
## is their life over its power; their reach is the power of every
## creature of theirs that could attack us next turn
## ([method _could_attack_next_turn], the crack-back model's own
## `d_can_attack`, which is what makes a Moat answer this without knowing
## the card). They out-race the closer when that reach, taken for those
## turns, reaches our life.
func _out_raced(game: MtgGame, inst: CardInstance) -> bool:
	var them := game.opponent_of(pid)
	var reach := 0
	for other in game.players[them].battlefield:
		if other.is_creature() and _could_attack_next_turn(game, other):
			reach += maxi(other.cur_power, 0)
	if reach <= 0:
		return false
	var turns := int(ceil(float(game.players[them].life) / float(inst.cur_power)))
	return reach * turns >= game.players[pid].life


## Is their board LOCKED — the half of the article's moment that is on the
## table rather than in the hand? An attack that cannot come: every
## creature of theirs either cannot attack us at all (a static of ours:
## Moat, read through [method _could_attack_next_turn]) or is the meal a
## feeder on the table takes at their own upkeep ([method _upkeep_meals],
## the Abyss read as a shape). The counter in hand is the other half and
## its caller's ([method _holds_the_closer]).
func _board_is_locked(game: MtgGame) -> bool:
	var them := game.opponent_of(pid)
	var alive: Array[CardInstance] = []
	for inst in game.all_battlefield():
		alive.append(inst)
	var eaten := _upkeep_meals(game, them, alive)
	for other in game.players[them].battlefield:
		if not other.is_creature():
			continue
		if not _could_attack_next_turn(game, other):
			continue
		if not eaten.has(other):
			return false
	return true


## The position this cast would leave us in, as a delta on
## [method Evaluator.position_score]'s own terms — with the arriving
## permanent already struck out, because this is only ever asked once
## [method _answered_on_arrival] has said the table takes it back. Every
## term is one of the four quantities that score counts, and nothing that
## is not one of them is guessed at.
func _cast_projection(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		targets: Array, x_value: int) -> float:
	var delta := -profile.w_hand   # the card leaves our hand
	var drawn := intent.draws + (x_value if intent.draws_use_x else 0)
	delta += float(drawn) * profile.w_hand
	delta += float(intent.life_gain - intent.self_damage) * Evaluator.W_LIFE
	for t in targets:
		if not (t is TargetRef):
			continue
		var ref: TargetRef = t
		if ref.is_player:
			var dmg := intent.damage_at(x_value)
			if dmg > 0:
				delta += float(dmg) * Evaluator.W_LIFE \
					* (1.0 if ref.player_id != pid else -1.0)
			continue
		var victim := game.find_instance(ref.instance_id)
		if victim == null or not intent.kills(victim, x_value):
			continue
		var worth := Evaluator.permanent_value(victim, profile) * Evaluator.W_BOARD
		delta += worth if victim.controller_id != pid else -worth
	return delta


## THE ANSWER THE TABLE IS ALREADY SHOWING (2026-09-10, [member
## AiProfile.checks_before_casting]): would the creature this cast puts on
## the battlefield be taken off it again by an activated ability the
## opponent can pay for RIGHT NOW?
##
## The same reading [method _taps_into_execution] makes for the Royal
## Assassin and [method _shieldable] for their regeneration shield, asked
## of a body that does not exist yet: their open sources counted the way
## both of those count them (untapped permanents with a mana ability,
## public to both seats), the ability's own tap cost paid by an untapped,
## un-sick source, and the effect read as a SHAPE ([EffectIntent]) rather
## than as a card name.
##
## THREE THINGS IT REFUSES TO GUESS AT, each in the safe direction —
## fewer vetoes, never more. A cost that is not mana (a sacrifice, a life
## payment, an exile, a discard) is a board or a card and nothing here
## prices either, which is the answer [method _cheapest_pump_of] gives the
## same question. A target spec with a FILTER on it is one this reading
## cannot put an unbuilt body to — a Royal Assassin's *target TAPPED
## creature* is no answer to a creature that has not arrived — so it is
## passed over. And only a CREATURE is asked about: nothing in this pool
## answers an artifact or an enchantment at will.
##
## EVERY COST THAT IS NOT MANA (review of 2026-10-21, finding ai-2). The
## list was read as "sacrifice THIS": a Goblin Bombardment's "Sacrifice a
## creature:" and an Orcish Mechanics' "{T}, Sacrifice an artifact:" (a
## sacrifice FILTER) were counted as removal their owner could fire with
## nothing on the table to feed them, and a Deck Lab Wizard held its Soul
## Warden from turn 5 to turn 21 against a Bombardment with no creature
## beside it. Every non-mana cost [method _cheapest_pump_of] passes over
## is passed over here too: the sacrifice filter, the exile filter, a
## discard, a counter removed, an object cost.
func _answered_on_arrival(game: MtgGame, data: CardData) -> bool:
	if not data.is_creature():
		return false
	var them := game.opponent_of(pid)
	for source in game.players[them].battlefield:
		if (data.protection_from & source.cur_colors) != 0:
			continue
		for index in source.cur_activated_abilities.size():
			var ability: ActivatedAbility = source.cur_activated_abilities[index]
			if ability.effects.is_empty() or ability.only_opponents_may_activate:
				continue
			if ability.sacrifice_cost or ability.exile_cost \
					or ability.has_life_cost() or ability.random_discard_cost > 0:
				continue
			if ability.sacrifice_filter.is_valid() or ability.exile_filter.is_valid() \
					or ability.discard_cost > 0 or ability.counter_cost_kind != "" \
					or not ability.object_costs.is_empty():
				continue
			if ability.tap_cost and (source.tapped
					or (source.is_creature() and source.summoning_sick)):
				continue
			if ability.cost != null and not _their_payable(game, them, ability.cost,
					_ability_extra(game, them, source, ability), _tap_spared(source, ability)):
				continue
			var intent := EffectIntent.read(ability.effects, source.data.card_name)
			var spec := intent.target_spec
			if spec == null or spec.filter.is_valid() or spec.game_filter.is_valid():
				continue
			if spec.kind != TargetSpec.Kind.CREATURE \
					and spec.kind != TargetSpec.Kind.ANY:
				continue
			if intent.removes:
				return true
			# The body as it ARRIVES (2026-10-19, [method
			# Evaluator.arrival_toughness]): a pinger is no answer to the
			# Workhorse its four counters make a 4/4.
			if intent.damage > 0 and intent.damage >= Evaluator.arrival_toughness(data):
				return true
	return false


## The engine's own pre-cast gates the planner can read WITHOUT paying:
## the hand lock (Firestorm Phoenix), the play ban (City in a Bottle) and
## the "Cast this spell only ..." rider (Reset, Teleport). "" when
## [param inst] may be cast now, else the refusal the engine would give.
## Before the 2026-09-02 sweep the first two were not mirrored, and the
## lands were tapped for a cast the engine then bounced.
func _cast_gate(game: MtgGame, inst: CardInstance) -> String:
	var why := game.hand_lock_reason(inst)
	if why != "":
		return why
	# THE RUNAWAY GUARD's count ([constant GUARD_CAST_CAP]).
	var cast := 0
	for data in game.spells_cast_this_turn[pid]:
		if (data as CardData).card_name == inst.data.card_name:
			cast += 1
	if runaway_guard and cast >= GUARD_CAST_CAP:
		return "cast %d times this turn" % cast
	why = game.play_banned(pid, inst.data)
	if why != "":
		return why
	if inst.data.cast_condition.is_valid():
		why = String(inst.data.cast_condition.call(game, pid))
		if why != "":
			return why
	# THE OWN GOAL (campaign 2026-11-26): a card whose own text loses us
	# the game or our own board in this position (own_goal.gd).
	var untimely: String = SPELL_TIMING.cast_refusal(game, self, inst)   # no combat for a combat spell
	if untimely != "":
		return untimely
	var fleeting: String = COMBAT_READS.cast_refusal(game, self, inst)   # gone at end of turn, and no attack for it
	if fleeting != "":
		return fleeting
	var goal: String = OWN_GOAL.cast_refusal(game, self, inst)
	if goal != "":
		return goal
	return ATTACK_FIRST.cast_refusal(game, self, inst)   # it would cost our attack: after combat (attack_first.gd)


## THE SECOND LEGEND (2026-09-07, [member AiProfile.holds_duplicates]):
## would this permanent's arrival be a card thrown away? A legend whose
## name is already on the battlefield — either side's — is buried the
## moment it lands (the legend rule as 1997 played it, the newcomer
## loses: MtgGame._newest_duplicate_legend), and a world enchantment
## buries every other world on arrival (CR 704.5k,
## MtgGame._superseded_world_permanents) — a world of OURS with it, which
## is the same card twice or a world traded for a world; a world of
## THEIRS is what ours is for. The pilot that never asked cast its
## second and third The Abyss over the first, four mana and a card each.
## The supertype bits and the names on the battlefield: nothing here
## names a card.
## Does a permanent of ours pass [param filter] — the precondition a
## spell declares through [member EffectIntent.needs_own] (2026-09-26,
## [member AiProfile.holds_duplicates])?
func _has_own_passing(game: MtgGame, filter: Callable) -> bool:
	for perm in game.players[pid].battlefield:
		if filter.call(perm):
			return true
	return false


func _arrival_wasted(game: MtgGame, data: CardData) -> bool:
	if not profile.holds_duplicates:
		return false
	var legend := (data.supertypes & Mtg.Supertype.LEGENDARY) != 0
	var world := (data.supertypes & Mtg.Supertype.WORLD) != 0
	if not legend and not world:
		return false
	for seat in [pid, game.opponent_of(pid)]:
		for perm in game.players[seat].battlefield:
			# A FACE-DOWN PERMANENT HAS NO NAME AND NO SUPERTYPES (CR
			# 708.2) — and its printed card is hidden information (rule 8
			# of CONTRIBUTING.md): the name below was read off the
			# opponent's masked card until 2026-10-03, so whether the
			# Wizard held its legend moved with a card nobody had shown.
			if perm.face_down:
				continue
			# Under the modern legend rule (the Options switch, 2026-11-30)
			# only our own copy makes a new one go: theirs is theirs.
			if legend and (seat == pid or not game.rules.modern_legend_rule) \
					and perm.data.card_name == data.card_name \
					and (perm.cur_supertypes & Mtg.Supertype.LEGENDARY) != 0:
				return true
			if world and seat == pid \
					and (perm.cur_supertypes & Mtg.Supertype.WORLD) != 0:
				return true
	return false


## "As an additional cost to cast this spell, sacrifice a creature"
## (Sacrifice, Metamorphosis): castable only with a body to give — the
## engine refuses otherwise, after the taps — and worth casting only when
## the CHEAPEST such body is worth no more than the card it buys.
func _sacrifice_fodder_ok(game: MtgGame, inst: CardInstance) -> bool:
	if inst.data.additional_sacrifice.is_empty():
		return true
	var want: Dictionary = inst.data.additional_sacrifice
	# THE ONE PICK (campaign 2026-12-18, [member AiProfile.picks_outlet_fodder]):
	# the body the picker would give, at its price — a doomed one is free, a
	# blocker their next swing needs is not (outlet_picks.gd).
	if profile.picks_outlet_fodder:
		var legal: Array[CardInstance] = []
		for perm in game.players[pid].battlefield:
			if bool(want["filter"].call(perm)):
				legal.append(perm)
		if legal.is_empty():
			return false
		var table: Dictionary = OUTLET_PICKS.prices(game, self, legal)
		var least := INF
		for id in table:
			least = minf(least, float(table[id]))
		return least <= Evaluator.card_value(inst.data)
	var cheapest := -1.0
	for perm in game.players[pid].battlefield:
		if not bool(want["filter"].call(perm)):
			continue
		var worth := Evaluator.permanent_value(perm, profile)
		if cheapest < 0.0 or worth < cheapest:
			cheapest = worth
	return cheapest >= 0.0 and cheapest <= Evaluator.card_value(inst.data)


## The held instant with a job right now — removal for a creature of
## theirs worth a card, a draw into a thin hand — as
## `{cost, value, for}`, or `{}` when nothing in hand is waiting for
## anything. `for` is the instance id the mana is being kept for, so a
## caller ranking that very card can tell the reserve is its own.
func _held_reserve(game: MtgGame) -> Dictionary:
	if not profile.holds_instants:
		return {}
	var me := game.players[pid]
	var out: Dictionary = {}
	# THE CHAIN'S SECOND HALF BOOKS ITS OWN MANA (2026-09-10, [member
	# AiProfile.holds_x_burn]): a burn that kills nothing on its own still
	# has a job tonight when an X burn in the same hand is about to leave
	# a creature one shot short of dead — Forge's
	# `reserveManaSourcesForNextSpell` at the same seam. Without it the
	# turn's next cast may tap the partner's mana away and the X spell is
	# spent for a point of damage.
	var chain := _best_burn_chain(game)
	var row_sources: Array = []
	for inst in me.hand:
		if not inst.is_type(Mtg.CardType.INSTANT):
			continue
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if not _is_held_instant(inst, intent) or intent.pumps:
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # what cannot be cast tonight reserves nothing
		if TEMPEST_SPELLS.held_veto(game, self, inst) or URZA_SPELLS.held_veto(game, self, inst):
			continue   # nor a card its Pack 9 or Pack 10 reading would not fire
		if intent.self_damage >= me.life:
			continue   # _fire_held_instant would never fire it either
		# THE ROW IT PAYS WITH (the Mirage bug pass, 2026-10-04,
		# forecasts_tactics): a held Spinning Darkness booked its PRINTED
		# {4}{B}{B} from four lands and an empty graveyard — payable
		# neither way — and every cast worth less than half again its
		# value waited behind it (a Python kept in hand three turns while
		# the Costs deck died). The row [method _paying_mode] names is the
		# one booked, and a row nothing can pay tonight books nothing:
		# the same refusals [method _fire_held_instant] makes.
		var held_cost: ManaCost = inst.data.cost
		var row := _paying_mode(game, inst.data, inst)
		if row >= 0:
			held_cost = game.spell_cost_for(pid, inst.data, 0, row, inst)
			if row_sources.is_empty():
				row_sources = _spell_sources(game)
			var surcharge := game.spell_surcharge(pid, inst.data)
			if game.object_costs_refusal(pid, game.spell_object_costs(inst.data, row, pid, inst), inst) != "":
				continue
			if not _free_at(held_cost, surcharge) \
					and _plan_taps_from(row_sources, held_cost, surcharge).is_empty():
				continue
		var value := 0.0
		if intent.draws > 0:
			if _decking_draw(game, inst, intent, intent.draws, 0) >= 0:
				value = LETHAL_WORTH
			elif intent.draws > _hand_room(game, Moment.SINK, inst):
				continue   # _fire_held_instant would not draw it either
			else:
				value = 3.0 + _draw_need(me.hand.size())
		elif intent.answers_creatures():
			var victim := _best_victim(game, inst, intent, 0)
			if victim != null:
				var worth := Evaluator.permanent_value(victim, profile)
				if worth >= 3.0 and not (intent.bounces and not intent.removes
						and intent.damage == 0 and worth < 6.0):
					value = worth + 1.0
		if value <= 0.0 and not chain.is_empty() and chain["partner"] == inst:
			value = float(chain["worth"])
		# The recoil (a spell that hurts us too) is part of the price, the
		# way _ability_option charges it: dear when life is short.
		if intent.self_damage > 0:
			value -= intent.self_damage * (0.5 if me.life > 12 else (1.0 if me.life > 6 else 2.0))
		if value > float(out.get("value", 0.0)):
			out = {"cost": held_cost, "value": value, "for": inst.id}
	# A COUNTERSPELL RESERVES TOO, though it is not a "held instant".
	#
	# [method _is_held_instant] excludes anything that counters, and it is
	# right to: a held instant is one [method _fire_held_instant] may cast
	# at the opponent's end step, and a counterspell fired at an empty
	# stack is a card thrown away. But the two questions are different —
	# "would I cast this unprompted?" and "must the mana still be there
	# when the moment comes?" — and the reserve was only ever asking the
	# first. So the AI would tap out over a Counterspell for any creature
	# worth casting, and the counter it was holding could not be paid for
	# (found 2026-09-06 by asking it to choose between a Counterspell and
	# a 3/3 flier: it cast the flier).
	#
	# ITS VALUE IS THE THRESHOLD IT ANSWERS AT. We cannot know what the
	# opponent will cast, but we know what this AI would bother countering
	# — [member AiProfile.counter_threshold] — so that is what the open
	# mana is worth. The 1.5x rule in [method _try_cast_best] then does
	# the rest: something clearly better than the thing we would counter
	# still gets cast.
	#
	# ONLY A COUNTER THAT CAN BE PAID, AND NOT UNDER THE PANIC LINE
	# (robustness campaign 2026-10-12, b5-1 and b5-2, forecasts_tactics):
	# the counter booked is the cheapest one the mana still there on their
	# turn can pay ([method _counter_to_keep]) — a Counterspell on one
	# Island booked {U}{U} and kept a Merfolk in hand for three turns — and
	# none while their board already puts us on the panic line. Off, any
	# counterspell in hand, as before.
	if profile.holds_instants and profile.forecasts_tactics:
		var counter := _counter_to_keep(game, row_sources)
		if not counter.is_empty() and profile.counter_threshold > float(out.get("value", 0.0)):
			out = {"cost": counter["cost"], "value": profile.counter_threshold,
				"for": (counter["inst"] as CardInstance).id}
	elif profile.holds_instants:
		for inst in me.hand:
			if not _is_counterspell(inst.data):
				continue
			if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
				continue
			if profile.counter_threshold > float(out.get("value", 0.0)):
				out = {"cost": inst.data.cost, "value": profile.counter_threshold,
					"for": inst.id}
	# AND SO DOES THE COMBAT TRICK (2026-09-10, [member
	# AiProfile.holds_tricks]). The loop above refuses a pump on purpose —
	# [method _fire_held_instant] would never cast one at their end step —
	# but "would I cast this unprompted?" and "must the mana still be
	# there when the moment comes?" are the two different questions the
	# counterspell clause above was written for, and a Giant Growth held
	# for a bait attacker of ours answers the second one too. [method
	# _trick_reserve] is that reading, and it books nothing at all unless
	# the bait exists.
	var trick := _trick_reserve(game)
	if not trick.is_empty() and float(trick["value"]) > float(out.get("value", 0.0)):
		out = {"cost": trick["cost"], "value": trick["value"]}
	# AND SO DOES THE TRICK AURA (Pack 8, 2026-10-03, forecasts_tactics)
	# that waits out our first main phase for the blocks: the mana it needs
	# then is mana a main-phase cast must be worth half again as much to
	# spend. (A waiting flash creature books nothing: it waits only when
	# nothing else in hand wants the mana — the Deck Lab's lesson.)
	if profile.forecasts_tactics and game.active_player == pid:
		for inst in me.hand:
			if not MIRAGE_TACTICS.trick_aura_waits(game, self, inst) \
					or _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
				continue
			var worth := _card_value(inst.data)
			if worth > float(out.get("value", 0.0)):
				out = {"cost": inst.data.cost, "value": worth, "for": inst.id}
	# AND SO DOES THE RENT, UNDER A FREEZE (2026-09-26, [member
	# AiProfile.pays_the_rent]): the {U} a Stasis charges at our upkeep is
	# mana that must still be there when the moment comes, and with the
	# untap step gone nothing refills it — see [method _rent_reserve],
	# which books nothing at all while our lands untap.
	if profile.pays_the_rent:
		var rent := _rent_reserve(game)
		if not rent.is_empty() and float(rent["value"]) > float(out.get("value", 0.0)):
			out = {"cost": rent["cost"], "value": rent["value"]}
	return out


## The GENERIC mana a spell's X adds at [param x_value]: X per printed
## {X}, or nothing when the card pays X in colour ([member CardData.x_color]
## — CardData.cost_for has spelled those pips out already).
static func _generic_x(data: CardData, x_value: int) -> int:
	if data.x_color != 0:
		return 0
	return x_value * data.cost.x_count


## One cost that pays for both — the planner's way of asking "can we
## afford [param a] and still have [param b] open?".
static func _combined_cost(a: ManaCost, b: ManaCost) -> ManaCost:
	var out := ManaCost.new()
	out.generic = a.generic + b.generic
	out.text = "%s+%s" % [a.text, b.text]
	for c in a.colored:
		out.colored[c] = int(out.colored.get(c, 0)) + int(a.colored[c])
	for c in b.colored:
		out.colored[c] = int(out.colored.get(c, 0)) + int(b.colored[c])
	return out


# ================================================================= the rent --
#
# THE PRISON, READ (2026-09-26, docs/ROADMAP.md): the readings that let
# the pilot keep a Stasis, spend a land for the life that survives a
# swing, trade life totals through a Mirror Universe, tap a Time Vault
# and answer an attack with a Maze of Ith. Each is a knob of its own
# ([member AiProfile.pays_the_rent], [member AiProfile.buys_life],
# [member AiProfile.swaps_life], [member AiProfile.takes_the_turn]; the
# Maze rides [member AiProfile.casts_timed_spells]), each is read off a
# printed line or a shape the card declares ([member EffectBase.ai_role]),
# and nothing below names a card.

## The mana [param inst], on our battlefield, charges us at our upkeep to
## keep it — "" when it charges none. Every upkeep trigger the permanent
## actually has, its own condition asked with a probe event the way
## [method _own_toll] asks it, its line read by [method
## EffectIntent.rent_of_line].
func _rent_of(game: MtgGame, inst: CardInstance) -> String:
	for trig in inst.cur_triggered_abilities:
		if trig.event_type != Mtg.EventType.UPKEEP_START:
			continue
		if trig.condition.is_valid():
			var probe := GameEvent.new(trig.event_type, {"player": pid})
			if not trig.condition.call(game, inst, probe):
				continue
		var rent := EffectIntent.rent_of_line(trig.text)
		if rent != "":
			return rent
	return ""


## The rent a card still in hand prints, read off its printed triggers —
## the card is not on the battlefield, so there is no condition to probe.
static func _rent_of_data(data: CardData) -> String:
	for trig in data.triggered_abilities:
		if trig.event_type != Mtg.EventType.UPKEEP_START:
			continue
		var rent := EffectIntent.rent_of_line(trig.text)
		if rent != "":
			return rent
	return ""


## Does a static of [param data] take the untap step away — "Players
## skip their untap steps"? The one shape in the pool is Stasis's, and
## it is read as words, not as a name.
static func _card_freezes(data: CardData) -> bool:
	for ability in data.static_abilities:
		var lower: String = ability.text.to_lower()
		if lower.contains("skip their untap step") or lower.contains("skip your untap step"):
			return true
	return false


## Is our mana frozen — a LAND of ours that will not untap ([member
## CardInstance.cur_skips_untap], set by a Stasis of either side's or an
## island lock)? A mana rock that never untaps on its own (a Basalt
## Monolith, a Mana Vault) is not a freeze: it is the rock's own price.
func _mana_frozen(game: MtgGame) -> bool:
	for perm in game.players[pid].battlefield:
		if perm.is_land() and perm.cur_skips_untap:
			return true
	return false


## THE RENT RESERVE ([member AiProfile.pays_the_rent]): the mana every
## rent permanent of ours charges at our next upkeep, as one cost, and
## what keeping them is worth — `{"cost", "value"}` in [method
## _held_reserve]'s shape, or `{}`.
##
## Booked ONLY UNDER A FREEZE ([method _mana_frozen]): while our lands
## untap, a rent is paid out of a full untap step whatever we tapped
## today, and a reserve would refuse casts for nothing. The worth is each
## permanent's own ([method _own_value], and never less than the card's
## printed worth, because a rent permanent is on the table for a reason
## the snapshot may not see) plus, for the freezer itself, what the
## freeze is holding for us ([method _lock_worth]) — which can be
## negative, and then the rent books nothing: a freeze that is against us
## is not one to keep the mana for.
func _rent_reserve(game: MtgGame) -> Dictionary:
	if not _mana_frozen(game):
		return {}
	var cost: ManaCost = null
	var value := 0.0
	var freezer := false
	for perm in game.players[pid].battlefield:
		var rent := _rent_of(game, perm)
		if rent == "":
			continue
		var price := ManaCost.parse(rent)
		cost = price if cost == null else _combined_cost(cost, price)
		value += maxf(_own_value(game, perm), Evaluator.card_value(perm.data))
		if _card_freezes(perm.data):
			freezer = true
	if cost == null:
		return {}
	if freezer:
		value += _lock_worth(game, [])
	if value <= 0.0:
		return {}
	return {"cost": cost, "value": value}


## WHAT A FREEZE IS WORTH TO US ([member AiProfile.pays_the_rent]): the
## board read as a Stasis holds it. Everything of THEIRS that is tapped
## stays tapped — a creature that attacked neither attacks nor blocks
## again, a land tapped for a spell makes no more mana — and counts for
## us at its worth; everything of OURS that is tapped is lost the same
## way, [param plan]'s sources included (the taps a cast under
## consideration would make, [method _plan_taps_from]'s steps). Their
## UNTAPPED attackers are the freeze's hole: a vigilance creature attacks
## every turn and never taps, and is charged twice its worth; any other
## attacks once and is then held, and is charged the one hit at the
## reaper's rate ([method _life_price]). Their untapped lands are one
## more round of spells and are not priced, no more than ours are.
## Positive is a lock worth keeping; at or below zero a Stasis is not
## cast, and one on the table is let go at its upkeep.
func _lock_worth(game: MtgGame, plan: Array) -> float:
	var me := game.players[pid]
	var them := game.players[game.opponent_of(pid)]
	var worth := 0.0
	for inst in them.battlefield:
		if inst.tapped:
			worth += Evaluator.permanent_value(inst, profile)
		elif inst.is_creature() and inst.cur_power > 0 \
				and not inst.has_keyword(Mtg.Keyword.DEFENDER):
			if inst.has_keyword(Mtg.Keyword.VIGILANCE):
				worth -= 2.0 * Evaluator.permanent_value(inst, profile)
			else:
				worth -= float(inst.cur_power) * _life_price(me.life)
	var planned: Dictionary = {}
	for step in plan:
		if step[0] != null:
			planned[step[0].id] = true
	for inst in me.battlefield:
		if inst.tapped or planned.has(inst.id):
			worth -= Evaluator.permanent_value(inst, profile)
	return worth


## THE RENT AT CAST TIME ([member AiProfile.pays_the_rent]): may [param
## inst], a card in hand that charges its own upkeep, be cast now? True
## for a card that charges none. A card that FREEZES the untap step, or
## any rent card cast while our mana is already frozen, needs the spell
## and its first rent both payable from what is untapped now, and the
## freezer needs the freeze to be worth having with those sources gone
## ([method _lock_worth]); any other rent card needs a full untap to
## reach its price ([method _mana_reach] — generic reach, the colours
## unchecked, which overstates what we can pay: the safe direction for a
## gate whose wrong answer is a card never cast).
func _rent_affordable(game: MtgGame, inst: CardInstance, sources: Array,
		surcharge: int, keys: Array) -> bool:
	var rent := _rent_of_data(inst.data)
	if rent == "":
		return true
	var price := ManaCost.parse(rent)
	var freezes := _card_freezes(inst.data)
	if freezes or _mana_frozen(game):
		var plan := _plan_taps_from(sources, _combined_cost(inst.data.cost, price),
			surcharge, keys)
		if plan.is_empty():
			return false
		return not freezes or _lock_worth(game, plan) > 0.0
	return _mana_reach(game, null) >= price.mana_value()


## THE DAMAGE THAT IS COMING ([member AiProfile.buys_life]): what their
## combat, as it stands, will deal us. Once blocks are known, what the
## declared combat lands on us ([method _declared_damage] — the unblocked
## power and every blocked trampler's spill); once attackers are declared
## and before the blocks, the declared attack through our value blocks
## ([method _damage_after_value_blocks]); outside their combat, nothing —
## a life bought before the attack is a land spent on a swing that may
## not come, and the reading that prices a whole board is [method
## _in_danger]'s.
func _incoming_damage(game: MtgGame) -> int:
	if game.active_player == pid or game.combat.attackers.is_empty() \
			or game.combat_damage_prevented:
		return 0
	var me := game.players[pid]
	var attackers: Array[CardInstance] = []
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD:
			attackers.append(attacker)
	if game.current_step() >= Mtg.Step.DECLARE_BLOCKERS and not game.awaiting_blockers:
		var through := 0
		for landed in _declared_damage(game).values():
			through += int(landed)
		return through
	var mine: Array[CardInstance] = []
	for inst in me.battlefield:
		if inst.is_creature():
			mine.append(inst)
	return _damage_after_value_blocks(game, attackers, mine)


## WHAT THE DECLARED COMBAT LANDS ON US, blocks in: attacker id → the
## damage that attacker deals US and not a blocker, for every attacker
## that lands any. An unblocked attacker lands its power. A BLOCKED
## attacker lands nothing — unless it tramples, and then it lands what is
## left once every blocker still standing has been assigned its lethal
## (CR 702.19b), which is the engine's own division ([method
## MtgGame.default_damage_split]) run over the band in the engine's own
## order, so this reading and the damage step cannot disagree: a
## trampler whose blockers all died lands the whole of its power (CR
## 702.19c), a band-mate without trample fills the blockers' lethal
## ahead of it, and a DEFENSIVE band denies the spill outright (CR
## 702.22f-h — the defender divides the damage and none of it is ours).
## Rampage is already on `cur_power` here; the engine applied it as the
## blockers were declared. The first cut summed the unblocked power and
## nothing else, and a Force of Nature through a chump was six damage
## the life reading never saw (2026-09-26).
func _declared_damage(game: MtgGame) -> Dictionary:
	var out: Dictionary = {}
	for band in game.combat.all_bands():
		var members: Array[CardInstance] = []
		for id in band:
			var member := game.find_instance(int(id))
			if member != null and member.zone == Mtg.Zone.BATTLEFIELD:
				members.append(member)
		if members.is_empty():
			continue
		var blocked := game.combat.was_blocked(band)
		var blockers: Array[CardInstance] = []
		var blocker_ids: Array = []
		if blocked:
			for blocker_id in game.combat.ordered_blockers_of_band(band):
				var blocker := game.find_instance(int(blocker_id))
				if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD:
					blockers.append(blocker)
					blocker_ids.append(blocker.id)
		var free_order := blocked and CombatState.bands_with_among(blockers)
		for blocker in blockers:
			if blocker.has_keyword(Mtg.Keyword.BANDING):
				free_order = true
				break
		# Pack 10 E6: Defensive Formation hands the division to the
		# defender too, as MtgGame._collect_damage_requests does.
		if blocked and game.players[game.opponent_of(game.active_player)].assigns_attackers_damage:
			free_order = true
		var already: Dictionary = {}
		for member in members:
			if member.cur_assigns_no_combat_damage:
				continue
			var power := maxi(member.cur_power, 0)
			if power <= 0:
				continue
			# Pack 10 E6: Outmaneuver's forced form lands it all as well.
			if not blocked or member.cur_damage_as_unblocked or member.cur_damage_as_unblocked_forced:
				out[member.id] = power
				continue
			var split := game.default_damage_split(member, blocker_ids, power,
				member.has_keyword(Mtg.Keyword.TRAMPLE), already, free_order)
			for key in split:
				if int(key) == MtgGame.DAMAGE_TO_PLAYER:
					out[member.id] = int(split[key])
				else:
					already[key] = int(already.get(key, 0)) + int(split[key])
	return out


## THE MAZE'S PICK ([member AiProfile.casts_timed_spells], [member
## EffectIntent.fogs_attacker]): which declared attacker, blocks known,
## is worth untapping out of the combat — `{"target", "value"}` or `{}`.
## An attacker that LANDS damage on us ([method _declared_damage] — an
## unblocked one, or a blocked trampler's spill) is worth that damage at
## the reaper's rate, plus one; and the whole game when the swing is
## lethal and taking this one out of it makes it not. A BLOCKED attacker
## is worth the blocker of ours it would kill and not die to, and a
## blocked trampler is worth the larger of the two.
func _maze_pick(game: MtgGame, source: CardInstance, spec: TargetSpec) -> Dictionary:
	var me := game.players[pid]
	var landing := _declared_damage(game)
	var total := 0
	for landed in landing.values():
		total += int(landed)
	var out: Dictionary = {}
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD:
			continue
		if spec != null and not spec.is_legal(game, TargetRef.card(attacker), source):
			continue
		var worth := 0.0
		var landed := int(landing.get(attacker.id, 0))
		if landed > 0:
			worth = float(landed) * _life_price(me.life) + 1.0
			if total >= me.life and total - landed < me.life:
				worth = LETHAL_WORTH
		if game.combat.was_blocked(game.combat.band_of(attacker_id)):
			for blocker_id in game.combat.blockers_of(attacker.id):
				var blocker := game.find_instance(blocker_id)
				if blocker == null or blocker.controller_id != pid:
					continue
				if _dies_to(game, blocker, attacker) and not _dies_to(game, attacker, blocker):
					worth = maxf(worth, Evaluator.permanent_value(blocker, profile))
		if worth > float(out.get("value", 0.0)):
			out = {"target": attacker, "value": worth}
	return out


## A TURN WORTH SKIPPING ([member AiProfile.takes_the_turn]): nothing to
## cast, nothing to attack with, and no danger to answer — the turn a
## Time Vault's question is answered "skip" on, banked for the extra one
## its untap buys.
func _turn_is_dead(game: MtgGame) -> bool:
	if _in_danger(game):
		return false
	var me := game.players[pid]
	for inst in me.hand:
		if not inst.is_land():
			return false
	for inst in me.battlefield:
		if inst.is_creature() and inst.cur_power > 0 and not inst.cur_cant_attack:
			return false
	return true


# ===================================================== activated abilities --
#
# One scorer for every activated ability, by what its effects DO — the
# port of mage-go's `considerAbilityActivation` / `intrinsicAbilityQuality`
# (`heuristic.go:1074-1232`): an ability is read into an [EffectIntent],
# given targets the way the spell picker gives them, and priced in the
# same stat points [Evaluator] uses. Three MOMENTS ask the scorer, and the
# moment sets the bar:
#
#  * MAIN — our own main phase, after the casts: quality >= 3 fires, which
#    is mage-go's own threshold. A Tome with a thin hand, a Rod at a X/1,
#    a Disk against a board that beats ours.
#  * UPKEEP — the opponent's upkeep, tap effects only: an Icy Manipulator
#    on their best creature HERE keeps it tapped through their turn (no
#    attack) and ours (no block), the classic play. Quality >= 2.
#  * SINK — the opponent's end step, the last moment before our untap:
#    every point of mana still open is about to be wasted, so anything
#    with positive value fires (a Rod ping at the face, a Tome draw). This
#    is the "unused mana at the end of the opponent's turn" pass.
#
# Costs the planner cannot model (discard/exile riders) are skipped, as
# they always were; a life cost is priced, not skipped, and since
# 2026-09-06 so is a SACRIFICE ([method _sacrifice_price]) — for the
# profiles that [member AiProfile.pays_sacrifices] says may pay one.

const ABILITY_BAR_MAIN := 3.0
## The most an object cost may price at
## ([method AlliancesTactics.object_price]) and still be spent by a caller
## that does not price it — graveyard fuel (Pack 8, 2026-10-03; see
## [method _ability_available]).
const OBJECT_FUEL_PRICE := 0.5
const ABILITY_BAR_UPKEEP := 2.0
const ABILITY_BAR_SINK := 0.5
## The power from which trample is worth an aura that destroys its host
## if it stays home — the owner's "4 and above" ([method _conscription_host]).
const CONSCRIPTION_POWER := 4

## COMBAT is THEIR combat with the attackers declared and the damage not
## yet dealt (2026-09-08, [member AiProfile.times_sweeps]): the one
## moment at which only a sweeper is offered, at the upkeep's bar.
## PRE_ATTACK is THEIR beginning of combat (2026-09-26), the last moment
## before they declare: the conscription's moment, and the moment an
## untap stands a blocker of ours back up ([method _pre_attack_option]).
enum Moment { MAIN, UPKEEP, SINK, COMBAT, RESPONSE, PRE_ATTACK }
const FALLEN_EMPIRES_TACTICS := preload("res://engine/ai/fallen_empires_tactics.gd")
const ICE_AGE_TACTICS := preload("res://engine/ai/ice_age_tactics.gd")
const HOMELANDS_TACTICS := preload("res://engine/ai/homelands_tactics.gd")
const ALLIANCES_TACTICS := preload("res://engine/ai/alliances_tactics.gd")
const PORTAL_TACTICS := preload("res://engine/ai/portal_tactics.gd")
const MIRAGE_TACTICS := preload("res://engine/ai/mirage_tactics.gd")
const TEMPEST_SPELLS := preload("res://engine/ai/tempest_spells.gd")
const URZA_SPELLS := preload("res://engine/ai/urza_spells.gd")
const IDLE_CARDS := preload("res://engine/ai/idle_cards.gd")
const TEMPEST_IDLE := preload("res://engine/ai/tempest_idle.gd")
const URZA_CARDS := preload("res://engine/ai/urza_cards.gd")
const CARD_COMBOS := preload("res://engine/ai/card_combos.gd")
const OWN_GOAL := preload("res://engine/ai/own_goal.gd")
const SPELL_TIMING := preload("res://engine/ai/spell_timing.gd")
const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const ATTACK_FIRST := preload("res://engine/ai/attack_first.gd")
const SHRINK_READS := preload("res://engine/ai/shrink_reads.gd")
const WISH_READS := preload("res://engine/ai/wish_reads.gd")
const DOOM_READS := preload("res://engine/ai/doom_reads.gd")
const MANA_STORES := preload("res://engine/ai/mana_stores.gd")
const HEAD_SHIELDS := preload("res://engine/ai/head_shields.gd")
const DOOMED_BLOCKS := preload("res://engine/ai/doomed_blocks.gd")   # fread R2 (spends_their_mana)
const SHOWN_ANSWERS := preload("res://engine/ai/shown_answers.gd")   # fread R1 (reads_shown_answers)
const HUSH_READS := preload("res://engine/ai/hush_reads.gd")
const NEGATOR_READS := preload("res://engine/ai/negator_reads.gd")
const URZA_ENGINES := preload("res://engine/ai/urza_engines.gd")
const URZA_TACTICS := preload("res://engine/ai/urza_tactics.gd")   # fopp (counts_their_mana): rows_mana
const OUTLET_PICKS := preload("res://engine/ai/outlet_picks.gd")   # campaign 2026-12-18 (picks_outlet_fodder, feeds_extruders)
const FORMATION_READS := preload("res://engine/ai/formation_reads.gd")   # campaign 2026-12-18 (reads_formations, reads_their_formations)
const GAZE_READS := preload("res://engine/ai/gaze_reads.gd")   # campaign 2026-12-19, hgaze (counts_the_gaze)
const TAPPED_BLOCKS := preload("res://engine/ai/tapped_blocks.gd")   # 1997: a tapped blocker deals nothing
const FIGHT_SIZES := preload("res://engine/ai/fight_sizes.gd")   # issues #40, #43: the size a creature fights at
const BAND_ATTACKS := preload("res://engine/ai/band_attacks.gd")   # issue #68 (bands_to_shield)
const LIFE_FLOORS := preload("res://engine/ai/life_floors.gd")   # issue #44: an Ali from Cairo of theirs
const LAND_TYPES := preload("res://engine/ai/land_types.gd")   # issues #71, #74: which land type, on which land (names_land_types)
const TEXT_WORDS := preload("res://engine/ai/text_words.gd")   # which word a Magical Hack, a Sleight of Mind, a Mind Bend changes (names_color_words)
const HIT_READS := preload("res://engine/ai/hit_reads.gd")   # issue #58: what a hit takes besides life (counts_hits)


## Activate the best-scoring ability that clears the bar for [param moment],
## or "" when nothing does. One activation per call, like every other action.
## [param only] (campaign 2026-10-13 f-sac): look at that permanent's
## abilities alone, and only at those whose effect outlasts it
## ([method _c2s_last_use]); null is every ability, as before.
func _try_activate(game: MtgGame, moment: int = Moment.MAIN,
		only: CardInstance = null) -> String:
	var bar: float = ABILITY_BAR_MAIN
	if moment == Moment.UPKEEP or moment == Moment.COMBAT or moment == Moment.RESPONSE \
			or moment == Moment.PRE_ATTACK:
		bar = ABILITY_BAR_UPKEEP
	elif moment == Moment.SINK:
		bar = ABILITY_BAR_SINK
	var best: Dictionary = {}
	var sources := _mana_sources(game)
	# Mana kept open for the held instant with a job tonight — the same
	# reserve _try_cast_best keeps (mage-go's `canCastWhileReserving`). At
	# the mana sink the instant has had its moment, and every open point
	# is about to be lost anyway.
	# ...unless our mana is FROZEN (2026-09-26, [member
	# AiProfile.pays_the_rent]): with the untap step gone, the point a
	# Rod would ping with at their end step is the {U} the Stasis asks
	# for at our upkeep, and the sink is no sink at all.
	var reserve: Dictionary = {} if moment == Moment.SINK \
			and not (profile.pays_the_rent and _mana_frozen(game)) \
		else _held_reserve(game)
	for inst in _activation_sources(game):
		if only != null and inst != only:
			continue
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if not _ability_available(game, inst, index, true):
				continue
			if only != null and not _c2s_outlasts(ability, inst):
				continue
			var surcharge := game.ability_surcharge(pid, inst)
			# THE FLOORED REDUCTION (Pack 9 E7, 2026-10-06, forecasts_tactics):
			# Heartstone's "{1} less" is in the ability's own payment, not in
			# the surcharge every other caller reads — the activation below
			# pays the reduced price, so the affordability check asks it too.
			if profile.forecasts_tactics:
				surcharge = int(game.ability_payment(pid, inst, index, 0)["extra"])
			var usage := game.ability_mana_usage_keys(inst)
			# A {T} ability is never paid for by tapping its own source
			# (2026-10-03): the plan that taps the Kjeldoran Outpost for
			# the {W} of its own Soldier leaves it tapped for the {T}, and
			# the engine refuses the activation with the mana floating.
			# The same exclusion [method _animation_payable] makes.
			var own_sources := sources
			if ability.tap_cost:
				own_sources = sources.filter(func(row: Array) -> bool: return row[0] != inst)
			var plan := _plan_taps_from(own_sources, ability.cost, surcharge, usage)
			if not (_cost_is_free(ability.cost) and surcharge == 0) \
					and plan.is_empty() \
					and not game.players[pid].mana_pool.can_pay(ability.cost, surcharge, usage):
				continue
			if _pain_kills(game, own_sources, plan):
				continue   # the taps together are the last life (2026-10-03)
			if moment == Moment.SINK and OWN_GOAL.sink_refused(game, self, plan):
				continue   # under a land cap the sink is no sink (own_goal.gd, 2026-11-27)
			var option := _ability_option(game, inst, index, moment)
			if not option.is_empty() and ability.cost.has_x:
				var x := int(option.get("x", 0))
				if ability.x_condition.is_valid() and ability.x_condition.call(game, inst, x, option.targets) != "": continue
				var payment := game.ability_payment(pid, inst, index, x)
				if ManaPlanner.plan(game, pid, payment.cost, int(payment.extra), payment.usage, _tap_spared(inst, ability)).is_empty() and not game.players[pid].mana_pool.can_pay(payment.cost, int(payment.extra), payment.usage): continue
			# DEVELOP AFTER COMBAT (2026-09-10,
			# AiProfile.develops_late): the mana sink is a Main 2 action
			# like every other one. Without this the knob defeats itself
			# — with the hand held, `_try_cast_best` returns "" in Main 1
			# and a Jayemdae Tome would spend on a card the mana the
			# whole point was to keep open.
			if not option.is_empty() and only == null and _develops_late(game) \
					and not _activation_changes_combat(game, inst, index, option):
				continue
			if only != null and _c2s_aims_at(option, only):
				continue   # the doomed permanent itself is no target worth one more use
			if not option.is_empty() and profile.minds_pain:
				# THE LIFE THE TAPS COST. A Rod ping at their end step is
				# "mana about to be wasted" only from a Mountain; from a
				# City of Brass it is a life, and a life is not wasted by
				# untapping. Priced as the reaper's own recoil is
				# ([method _life_price]): a Tome draw pays it at any life
				# above the last, a ping for a life is no trade at all.
				var pain := ManaPlanner.plan_pain(own_sources, plan)
				if pain > 0:
					option["value"] = float(option["value"]) \
						- pain * _life_price(game.players[pid].life)
			# AN ARM MAY STATE ITS OWN BAR. The moment's bar asks "is this
			# worth the mana a SPELL might want"; an ability with no other
			# moment to be used at is not competing with a spell, because
			# `_try_cast_best` has already declined every card in hand by
			# the time this runs. Such an arm answers with the sink bar,
			# for the sink's own stated reason — mana that would otherwise
			# be lost (see [method _animation_value]).
			if option.is_empty() \
					or float(option["value"]) < float(option.get("bar", bar)):
				continue
			if moment == Moment.MAIN and OWN_GOAL.main_sink_refused(game, self, plan, float(option["value"])):
				continue   # under a land cap the stock is kept for the better card (own_goal.gd, 2026-11-27)
			if profile.forecasts_tactics and _aims_at_own_fragile(game, option.get("targets", [])):
				continue   # our own Skulking Ghost would be sacrificed (Pack 8)
			if not reserve.is_empty() and float(option["value"]) < float(reserve["value"]) * 1.5 \
					and _plan_taps_from(own_sources,
						_combined_cost(ability.cost, reserve["cost"]), surcharge).is_empty():
				continue   # a Tome draw that taps us out of the Terror waits
			if best.is_empty() or float(option["value"]) > float(best["value"]):
				best = option
	if best.is_empty():
		return ""
	var source: CardInstance = best["inst"]
	var ability: ActivatedAbility = source.cur_activated_abilities[int(best["index"])]
	var chosen_x := int(best.get("x", 0))
	var chosen_payment := game.ability_payment(pid, source, int(best.index), chosen_x)
	var paid := _pay_without_source(game, source, ability) \
		if bool(best.get("keep_source_untapped", false)) \
		else _plan_and_pay(game, chosen_payment.cost, int(chosen_payment.extra),
			chosen_payment.usage, _spared_for(game, source, ability, best["targets"]))
	if not paid:
		return ""
	# THE OUTLET IN FLIGHT (campaign 2026-12-18, outlet_picks.gd): the cost
	# question that follows knows which outlet asks, its targets and the
	# body an arm chose.
	var flight: bool = best.has("fodder") or (profile.picks_outlet_fodder and ability.sacrifice_filter.is_valid())
	if flight:
		set_meta(OUTLET_PICKS.FLIGHT, {"turn": game.turn_number, "step": game.current_step(),
			"id": source.id, "index": int(best["index"]), "targets": best["targets"],
			"fodder": int(best.get("fodder", -1))})
	var err := game.activate_ability(pid, source, int(best["index"]), best["targets"], chosen_x)
	if flight:
		remove_meta(OUTLET_PICKS.FLIGHT)
	if err != "":
		game.log_line("(AI activation of %s refused: %s)" % [source.data.card_name, err], null, "", pid,
			"(AI activation refused)")   # the source may be a card in its hand
		_refused["%d:%d" % [source.id, int(best["index"])]] = true
		return ""
	return "activated %s" % source.data.card_name


## Merseine's escape belongs to its HOST'S controller, including when
## the Aura belongs to the opponent. Never borrow other hostile abilities.
func _activation_sources(game: MtgGame) -> Array[CardInstance]:
	var out: Array[CardInstance] = game.players[pid].battlefield.duplicate()
	for inst in game.players[pid].graveyard:
		for ability in inst.cur_activated_abilities:
			if ability.activation_zone == Mtg.Zone.GRAVEYARD:
				out.append(inst)
				break
	for inst in game.players[game.opponent_of(pid)].battlefield:
		if inst.data.card_name in ["Merseine", "Mercenaries"]:
			out.append(inst)
		elif profile.forecasts_tactics:
			for ability in inst.cur_activated_abilities:
				if ability.any_player_may_activate and not ability.effects.is_empty() and ability.effects[0].ai_role != &"":
					out.append(inst)
					break
	# Pack 10 E2 — OUR HAND'S ABILITIES (cycling, CR 702.29a), behind
	# [member AiProfile.forecasts_tactics], and only where a card is not
	# worth more held: THEIR end step with the stack empty (the mana sink,
	# where open mana is lost to our untap anyway), for a card DEAD on the
	# public board — a land beyond a working mana base ([method _land_light]),
	# or a spell or Aura whose every permanent or graveyard target is missing
	# (Scrap with no artifact, Clear with no enchantment). The Urza AI's
	# deeper reading (urza_spells.gd `cycling_sources`, Pack 10 stage 4)
	# adds a Rune of Protection whose colour they never showed, what a free
	# cycle (Fluctuator) is worth, the discard our own Energy Field or their
	# Megrim punishes, and the order — the card we miss least first.
	out.append_array(URZA_SPELLS.cycling_sources(game, self))
	return out


## The cheap half of [method MtgGame.activate_ability]'s legality check —
## everything that can be known without paying. Mirrors the engine's order
## so a refusal never costs a tapped land.
##
## [param priced_sacrifice]: the caller PRICES a sacrifice rider — charges
## the body that goes against the effect it buys — and may therefore see
## an ability the other callers may not. Only [method _try_activate]
## does, through [method _sacrifice_price]; every other path (the combat
## pump, the shield, the attack-time pump) reads an ability's effect and
## not its cost, and for those a pump whose price is a BODY (Fallen
## Angel, Atog) must stay invisible or it eats the board one Serra at a
## time — which is what it did before the gate existed.
func _ability_available(game: MtgGame, inst: CardInstance, index: int,
		priced_sacrifice := false) -> bool:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	if inst.zone != ability.activation_zone: return false
	if not game.BLACK_SYMBOL_COST.can_pay(game, pid, ability.cost): return false
	if ability.only_opponents_may_activate:
		return false
	if ability.only_owner_may_activate and inst.owner_id != pid:
		return false   # Personal Incarnation answers to its OWNER (a stolen one refuses)
	if ability.activator_condition.is_valid() and ability.activator_condition.call(game, inst, pid) != "":
		return false
	if _refused.has("%d:%d" % [inst.id, index]):
		return false   # refused this step already — do not pay for it twice
	if runaway_guard and inst.ability_uses_at(index) >= GUARD_ABILITY_CAP:
		return false   # THE RUNAWAY GUARD's count (2026-10-19)
	if ability.cost.has_x and (not priced_sacrifice or (inst.data.card_name not in ["Ice Cauldron", "Chromatic Armor", "Runed Arch"] and not HOMELANDS_TACTICS.sizes_x(self, ability) and not ALLIANCES_TACTICS.sizes_x(self, ability) and not OWN_GOAL.sizes_x(self, ability) and not IDLE_CARDS.sizes_x(self, ability))):
		return false   # Only explicitly sized X policies may spend mana.
	if ability.library_exile_cost > game.players[pid].library.size(): return false
	if profile.forecasts_tactics and ability.library_exile_cost > 0 and game.players[pid].library.size() <= ability.library_exile_cost + 3: return false
	if not ability.object_costs.is_empty():
		if not profile.forecasts_tactics: return false
		if game.OBJECT_COSTS.refusal(game, pid, ability.object_costs, inst) != "": return false
		# THE FUEL (Pack 8, 2026-10-03). A caller that does not price the
		# cost — the shield read, the breath — may still spend what costs
		# next to nothing: the top creature card of our graveyard (Zombie
		# Scavengers' regeneration, Necratog's +2/+2), priced by the one
		# object pricer at a quarter-point a card. Anything dearer stays
		# the priced scorer's.
		if not priced_sacrifice and ALLIANCES_TACTICS.object_price(
				game, self, inst, ability.object_costs) > OBJECT_FUEL_PRICE:
			return false
	# A SACRIFICE IS A PRICE, NOT A REFUSAL (2026-09-06). Until this
	# landed every sacrifice rider was refused here outright, and 2,733
	# battlefield-turns of Strip Mine produced zero activations — the
	# last big dead card in the control sweep's list. The cost is the
	# body; [method _sacrifice_price] says what the body is worth, and
	# the scorer's bar says whether the effect is worth more. Gated by
	# [member AiProfile.pays_sacrifices] like every other capability.
	# "Sacrifice any number" (Sword of the Ages) is a different question
	# — one optional ask per body — and stays outside the model.
	var sacrifices := ability.sacrifice_cost or ability.sacrifice_filter.is_valid()
	if sacrifices:
		if not priced_sacrifice or not profile.pays_sacrifices \
				or ability.sacrifice_any_number:
			return false
		if ability.sacrifice_filter.is_valid() \
				and not _has_sacrifice_body(game, inst, ability):
			return false   # the engine would refuse it AFTER the mana was paid
		if ability.sacrifice_count > 1:
			var legal := 0
			for body in game.players[pid].battlefield:
				if (body != inst or ability.sacrifice_may_be_source) and ability.sacrifice_filter.call(body):
					legal += 1
			if legal < ability.sacrifice_count:
				return false
	if ability.tap_permanent_count > 0:
		var legal := 0
		for body in game.players[pid].battlefield:
			if not body.tapped and (body != inst or not ability.tap_cost) and ability.tap_permanent_filter.call(body):
				legal += 1
		if legal < ability.tap_permanent_count:
			return false
		# The tap consumes another creature's combat participation. Only
		# the price-aware main scorer may spend it, never a free pump probe.
		if not priced_sacrifice:
			return false
	# Cost riders the mana planner does not model.
	if ability.exile_cost or ability.exile_filter.is_valid():
		return false
	if ability.random_discard_cost > 0 or ability.discard_cost > 0:
		# ...and a Pack 8–10 card's under [member AiProfile.wakes_idle_cards]
		# (idle_cards.gd `pays_discard`, A6 2026-12-09).
		if (inst.data.script_set not in ["fem", "ice"] and not IDLE_CARDS.pays_discard(game, self, inst, ability)) \
				or not priced_sacrifice or not profile.plays_engines \
				or game.players[pid].hand.size() < ability.random_discard_cost + ability.discard_cost:
			return false
		if ability.discard_filter.is_valid():
			var eligible := 0
			for card in game.players[pid].hand:
				if ability.discard_filter.call(card): eligible += 1
			if eligible < ability.discard_cost: return false
	if ability.graveyard_exile_filter.is_valid():
		if not priced_sacrifice or not profile.plays_engines:
			return false
		var enough := false
		for owner in game.players.size():
			if owner != pid and not ability.graveyard_exile_any_player:
				continue
			var count := 0
			for buried in game.players[owner].graveyard:
				if ability.graveyard_exile_filter.call(buried):
					count += 1
			enough = enough or count >= ability.graveyard_exile_count
		if not enough:
			return false
	# A COUNTER IS A PRICE TOO (2026-09-09, [member
	# AiProfile.spends_counters]) — it used to sit on the line above and
	# no counter had ever been removed as a cost in this AI's life.
	if ability.counter_cost_kind != "" \
			and not _counter_cost_spendable(inst, ability):
		return false
	if ability.discard_last_drawn_cost:
		# "Discard the last card you drew this turn" (Jandor's Ring) names
		# ONE card: none drawn, or drawn and gone, and the engine refuses.
		var drawn: Array = game.players[pid].drawn_this_turn
		if drawn.is_empty() or not game.players[pid].hand.has(drawn[-1]):
			return false
	# An ability that costs NOTHING the turn can run out of — no tap, no
	# mana, no life, no per-turn cap — scores the same after every
	# activation, and the one-action-per-call loop would fire it forever
	# at the mana sink. Cards whose free abilities matter (Personal
	# Incarnation's redirect, Dream Coat) are card-local; the general
	# scorer leaves them to their moment.
	if not ability.tap_cost and ability.cost.mana_value() == 0 and not ability.cost.has_x \
			and not ability.has_life_cost() and ability.max_per_turn <= 0 \
			and not sacrifices and ability.object_costs.is_empty() \
			and ability.counter_cost_kind == "" and ability.tap_permanent_count == 0 \
			and not IDLE_CARDS.spends_cards(game, self, inst, ability) \
			and inst.data.card_name != "Blinking Spirit" \
			and not (profile.forecasts_tactics and not ability.effects.is_empty() and ability.effects[0].ai_role == &"attack_once" and not inst.cur_can_attack_with_defender) \
			and not (profile.forecasts_tactics and COMBAT_READS.evasion_line(ability.text)) \
			and not (inst.data.card_name == "Merseine" and int(inst.counters.get("net", 0)) > 0):
		# A body is a thing the turn runs out of, and since 2026-09-09 so
		# is a counter: Osai Vultures' `+1/+1 for two carrion` is free of
		# mana, free of the tap and capped by nothing but the birds it has
		# eaten, and without this line the sink would offer it forever.
		return false
	# The life it costs NOW (Pack 10 E2: fixed, or Lurking Evil's half).
	var life_due := game.ability_life_cost(pid, inst, ability)
	if life_due > 0 and game.players[pid].life - life_due <= 3:
		return false   # never pay life down to the last few points
	if ability.tap_cost and (inst.tapped
			or (inst.is_creature() and inst.summoning_sick
				and not inst.has_keyword(Mtg.Keyword.HASTE))):
		return false
	# The printed timing riders, the engine's own reading of them — a
	# "before X" that knows about the extra combat a Relentless Assault
	# inserted, the card's `only_if`, the turn the rider names.
	if game.ability_timing_refusal(pid, inst, ability) != "":
		return false
	if ability.max_per_turn > 0 \
			and inst.ability_uses_at(index) >= ability.max_per_turn:
		return false
	return true


## THE COUNTER THAT WAS NEVER SPENT (2026-09-09, [member
## AiProfile.spends_counters]). May the pilot pay [param ability]'s
## "remove N <kind> counters from this permanent" cost off [param inst]?
##
## Until this existed [method _ability_available] refused every counter
## cost in the pool outright — they sat on the same line as the exile and
## discard riders the mana planner cannot model — so no counter had ever
## been removed as a cost in this AI's life. The report that surfaced it
## was Osai Vultures: *"Remove two carrion counters from this creature: it
## gets +1/+1 until end of turn"*, a bird that eats at every end step a
## creature died and blocks at 1/1 with four counters on it.
##
## "ALLOW ALL COUNTER COSTS" IS THE WRONG RULE, and the reason is the same
## one [member AiProfile.pays_sacrifices] is gated for: every reader
## downstream prices the EFFECT and not the cost, and a counter is not
## free the way tapping a land is. A Triskelion's three +1/+1 counters ARE
## the 4/4 body; a pilot that shoots three times has bought three damage
## and sold six points of creature without ever seeing the second half of
## the trade.
##
## SO THE RULE IS: NOTHING BUT THE COST MAY READ THE COUNTER. A permanent's
## counters can be read by exactly three things here, and two of them can
## be asked from outside the card:
##
##  * THE NAME, read by the characteristics pipeline itself. A kind that
##    parses as a P/T delta ([method ContinuousEffects.parse_pt_counter] —
##    "+1/+1", "-0/-2", "+1/+0", "any P/T counter a card invents just
##    works") is part of the creature's size, so removing it shrinks the
##    body. Refused.
##  * THE LIVE FIELD, read by the damage replacement. [member
##    CardInstance.damage_eats_counters] names the kind a permanent sheds
##    point for point instead of taking damage — a Rock Hydra's heads are
##    its life (CR 615.1, a prevention effect that replaces the damage).
##    Refused, whatever the kind is called.
##  * THE CARD'S OWN SCRIPT, which cannot be read from outside it. That is
##    where a CLOCK would live — a doom counter, a turn counter — and the
##    ruling stops there and says so. Nothing in this pool makes a clock's
##    counter a COST: Armageddon Clock removes its doom counter as an
##    EFFECT, and the Oracle Time Vault this engine implements carries no
##    counters at all.
##
## What is left is FUEL, and every counter cost the pool actually ships is
## one: carrion, corpse and husk counters a trigger of the card's own puts
## back, Life Matrix's matrix counter whose only printed use is the
## regeneration it buys, Rasputin's dream counters refilled each upkeep.
## Fuel needs no price of its own — to the evaluator, the combat maths and
## the damage replacement it is worth zero until it is spent — so the
## effect the existing readers already price is the whole of the trade.
##
## The count is checked here as well as in the engine so the refusal costs
## no mana: [method MtgGame.activate_ability] would refuse an empty
## permanent AFTER [method _plan_and_pay] had tapped the lands.
func _counter_cost_spendable(inst: CardInstance, ability: ActivatedAbility) -> bool:
	if not profile.spends_counters:
		return false
	var kind: String = ability.counter_cost_kind
	if int(inst.counters.get(kind, 0)) < maxi(ability.counter_cost_count, 1):
		return false
	# THE SPIKES (Pack 9) stay refused here: their counter is the body, and
	# the moments that price it are engine/ai/tempest_tactics.gd's own
	# (`spike_save`, `spike_shift`), which ask their own gate.
	if ContinuousEffects.parse_pt_counter(kind) != Vector2i.ZERO:
		return false   # the counter IS the body
	if inst.damage_eats_counters == kind:
		return false   # the counter IS the armour
	return true


## Score one ability for [param moment]: `{inst, index, targets, value}`,
## or `{}` when it has no worthwhile use right now. The numbers are
## mage-go's `intrinsicAbilityQuality` scale (draw 5, damage 4, tap 4,
## lifegain 3...) adjusted by hand size, life cost and mana price the way
## `cardDrawNeedAdjustment` and `lifeCost*15/life` adjust them.
func _ability_option(game: MtgGame, inst: CardInstance, index: int, moment: int) -> Dictionary:
	if moment == Moment.PRE_ATTACK:
		return _pre_attack_option(game, inst, index)   # theirs before attackers: two shapes, nothing else
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var intent := EffectIntent.read(ability.effects, inst.data.card_name)
	var tactical := EffectIntent.tactical_effect(ability.effects) if profile.uses_tactical_effects else null
	var expansion: Variant = OUTLET_PICKS.extrude_option(game, self, inst, index, Moment.keys()[moment])   # Extruder (outlet_picks.gd, feeds_extruders)
	if expansion == null:
		expansion = IDLE_CARDS.option(game, self, inst, index, Moment.keys()[moment])   # Pack 8–10 idle cards (A6)
	if expansion == null:
		expansion = TEMPEST_IDLE.option(game, self, inst, index, Moment.keys()[moment])   # the Tempest cards played plainly (tempest_idle.gd)
	if expansion == null:
		expansion = FALLEN_EMPIRES_TACTICS.option(game, self, inst, index, Moment.keys()[moment])
	if expansion == null:
		expansion = ICE_AGE_TACTICS.option(game, self, inst, index, Moment.keys()[moment])
	if expansion == null:
		expansion = HOMELANDS_TACTICS.option(game, self, inst, index, Moment.keys()[moment])
	if expansion == null:
		expansion = ALLIANCES_TACTICS.option(game, self, inst, index, Moment.keys()[moment])
	if expansion == null:
		expansion = TEMPEST_SPELLS.option(game, self, inst, index, Moment.keys()[moment])
	if expansion == null:
		expansion = URZA_SPELLS.option(game, self, inst, index, Moment.keys()[moment])   # Pack 10
	if expansion == null:
		expansion = MIRAGE_TACTICS.option(game, self, inst, index, Moment.keys()[moment])
	if expansion == null:
		expansion = MANA_STORES.option(game, self, inst, index, Moment.keys()[moment])   # a battery's charge, North Star (mana_stores.gd)
	if expansion == null:
		expansion = preload("res://engine/ai/second_age_tactics.gd").option(game, self, inst, index)
	if expansion == null and ability.record_mana_spent:
		expansion = OWN_GOAL.mask_option(game, self, inst, index, Moment.keys()[moment])   # a creature through the Mask (mask_reads.gd)
	expansion = COMBAT_READS.one_turn_option(game, self, inst, index, Moment.keys()[moment], expansion)   # a body for one turn, when it can be used (combat_reads.gd)
	# THE RESPONSE MOMENT admits an expansion reading and, since 2026-09-26,
	# the two prison readings whose only moment it is: the life that keeps
	# us alive as their attack is declared ([member AiProfile.buys_life])
	# and the swap at our own upkeep ([member AiProfile.swaps_life]),
	# which [method act] reaches through [method _respond_action] alone.
	if moment == Moment.RESPONSE and expansion == null \
			and not (profile.buys_life and intent.life_gain > 0 and intent.target_spec == null) \
			and not (profile.swaps_life and intent.swaps_life):
		return {}
	# Their combat is a sweeper's moment ([member AiProfile.times_sweeps],
	# which used to gate the whole call and now gates the shapes it
	# brought), the Maze's ([member AiProfile.casts_timed_spells]), and
	# nobody else's.
	if moment == Moment.COMBAT \
			and not (profile.times_sweeps
				and (intent.sweeper != null or tactical != null or expansion != null)) \
			and not (profile.casts_timed_spells and intent.fogs_attacker) \
			and not (profile.casts_timed_spells and intent.weakens()):
		return {}
	var me := game.players[pid]
	var opponent := game.opponent_of(pid)
	var them := game.players[opponent]
	var value := 0.0
	var targets: Array = []
	# The bar this option answers to, or -1.0 for "the moment's own".
	var own_bar := -1.0
	# Whether the ability must be paid for WITHOUT tapping its own source.
	var keep_source_untapped := false
	# Mana is the price of everything else this turn: a point per mana
	# above the first, halved — a 4-mana Tome draw still clears the bar with
	# a thin hand, a 3-mana Rod ping at the face does not.
	var price: float = maxf(ability.cost.mana_value() - 1, 0) * 0.5
	if intent.self_damage > 0:
		if intent.self_damage >= me.life:
			return {}
		price += intent.self_damage * _life_price(me.life)
	if expansion != null:
		if expansion.is_empty(): return {}
		targets = expansion["targets"]
		value = float(expansion["value"])
		price += float(expansion.get("x", 0)) * 0.5
		# An arm may state its own bar (Pack 8: a Magma Mine's pressure
		# counter is bought at the mana sink's, for the sink's reason).
		if expansion.has("bar"): own_bar = float(expansion["bar"])
	elif tactical != null:
		var option := _tactical_option(game, inst, tactical)
		if option.is_empty():
			return {}
		targets = option["targets"]
		value = float(option["value"])
	elif intent.random_destroy != null and intent.target_spec != null:
		var option := _random_destroy_option(game, inst, intent.random_destroy)
		if option.is_empty():
			return {}
		targets = option["targets"]
		value = float(option["value"])
	elif intent.damage > 0 and intent.target_spec != null:
		# Kill the best creature it can; failing that, the face.
		var victim := _best_victim(game, inst, intent, 0)
		if victim != null:
			value = Evaluator.permanent_value(victim, profile) + 1.0
			if profile.reads_negators and not _kills_by_damage(game, inst, intent, victim, 0):
				value = NEGATOR_READS.toll(game, self, intent.damage, victim, false, inst) + 1.0   # it lives: their Negator's toll (negator_reads.gd)
			targets = [TargetRef.card(victim)]
		elif _spec_allows_player(intent.target_spec, game, inst, opponent):
			targets = [TargetRef.player(opponent)]
			if intent.damage >= _life_to_deal(game, opponent):
				value = LETHAL_WORTH
			elif profile.forecasts_tactics and game.damage_life_loss(opponent, intent.damage) <= 0:
				return {}   # not a point of it costs them life (issue #44)
			else:
				# A recoil that costs more than it deals (Orcish Artillery:
				# 2 to them, 3 to us) is a race we lose — a creature is
				# what that gun waits for, unless they are in burn range.
				if intent.self_damage > intent.damage and them.life > intent.damage * 3:
					return {}
				value = intent.damage * 0.75
				if them.life <= intent.damage * 3:
					value += 2.0   # burn range: every point counts now
				if moment == Moment.SINK:
					value += 1.0   # mana that would otherwise be lost
		else:
			return {}
	elif intent.taps and intent.target_spec != null:
		if moment == Moment.SINK:
			return {}   # it untaps before it matters
		var mark := _best_tap_victim(game, inst, intent.target_spec)
		if mark == null:
			return {}
		targets = [TargetRef.card(mark)]
		if mark.is_creature():
			# At their upkeep the tap holds through both turns; on our own
			# turn it only clears a blocker, and only if we mean to attack.
			if moment == Moment.UPKEEP:
				value = Evaluator.permanent_value(mark, profile) * 0.6 + 1.0
			elif game.current_step() == Mtg.Step.MAIN1 and _has_attackers(game):
				value = Evaluator.permanent_value(mark, profile) * 0.4 + 1.0
			else:
				return {}
		else:
			value = 1.0 if moment == Moment.UPKEEP else 0.0
	elif intent.removes and intent.target_spec != null:
		var victim := _best_victim(game, inst, intent, 0)
		if victim == null:
			return {}
		targets = [TargetRef.card(victim)]
		value = _victim_value(game, victim) + 1.0
	elif intent.draws > 0 and intent.target_spec == null:
		if me.library.size() <= intent.draws:
			return {}
		# THE COUNT (2026-09-07): a draw the hand cannot hold or the
		# library cannot spare is not a draw, it is a card thrown away.
		if intent.draws > _hand_room(game, moment):
			return {}
		value = 5.0 if ability.cost.mana_value() <= 2 else 3.0
		value += _draw_need(me.hand.size())
		var life_due := game.ability_life_cost(pid, inst, ability)   # Pack 10 E2
		if life_due > 0:
			value -= life_due * 15.0 / maxf(me.life, 1.0)
		if moment == Moment.SINK:
			value += 1.0
	elif intent.life_gain > 0 and intent.target_spec == null:
		value = 1.0 + (2.0 if me.life <= 10 else 0.0)
		# THE LIFE THAT KEEPS US ALIVE (2026-09-26, [member
		# AiProfile.buys_life]): against the damage their combat is about
		# to deal ([method _incoming_damage]), the gain that puts our life
		# back above it is the game, once per activation — the ability
		# resolves, the next act reads the new total, and a Zuran Orb
		# with six Islands under it spends exactly as many as it must.
		# A sacrifice rider's price and bar still apply below; against
		# LETHAL_WORTH they decide nothing, which is the point.
		if profile.buys_life:
			var incoming := _incoming_damage(game)
			var repeats := 1
			if ability.sacrifice_filter.is_valid():
				repeats = 0
				for body in me.battlefield:
					if (body != inst or ability.sacrifice_may_be_source) \
							and ability.sacrifice_filter.call(body):
						repeats += 1
			if incoming >= me.life and me.life + intent.life_gain * repeats > incoming:
				value = LETHAL_WORTH
		if moment == Moment.RESPONSE and value < LETHAL_WORTH:
			return {}   # the response moment is for the life that survives, not for a point
	elif intent.sweeper != null:
		# THE DEFERRAL (2026-09-10, [member AiProfile.times_sweeps]): their
		# combat is the better moment for the same activation, so a sweeper
		# offered in OUR main phase waits for it. See [method _defers_sweep].
		if _defers_sweep(game, inst, ability, intent.sweeper, moment):
			return {}
		value = _sweep_value(game, intent.sweeper, 0)
	elif intent.animates != null and profile.plays_engines:
		# THE CLOCK A PERMANENT CAN BECOME (2026-09-06, the control sweep).
		value = _animation_value(game, inst, intent.animates, moment)
		if value <= 0.0:
			return {}
		if not _animation_payable(game, inst, ability):
			return {}
		own_bar = ABILITY_BAR_SINK
		keep_source_untapped = true
	elif intent.discards != 0 and profile.plays_engines \
			and intent.target_spec != null:
		# THE REPEATABLE DISCARD (2026-09-06, the control sweep). Weissman
		# named the principle this arm encodes: "taking cards away from
		# your opponent is card advantage just as much as drawing cards of
		# your own" — and a Disrupting Scepter that ticks a card off the
		# hand every turn is the whole soft lock The Deck wins with. In
		# 100 instrumented games the AI had one on the battlefield 1,706
		# times and activated it ZERO times, because the scorer had no arm
		# for an effect whose payoff is a card the opponent no longer has.
		if them.hand.is_empty():
			return {}   # nothing to take
		if not _spec_allows_player(intent.target_spec, game, inst, opponent):
			return {}
		targets = [TargetRef.player(opponent)]
		# A card denied is a card, priced on this function's own scale for
		# one (the draw arm's 5.0 cheap / 3.0 dear). The last cards in a
		# hand are worth more than the first: that is the difference
		# between a plan and a topdeck.
		value = 3.0
		if them.hand.size() <= 2:
			value += 1.0
		# "Activate only during your turn" (the Scepter's own rider) means
		# there is no later moment to spend this mana at — the same
		# argument the animation makes, so the same bar.
		if ability.turn_restriction > 0:
			own_bar = ABILITY_BAR_SINK
	elif not intent.makes_token.is_empty() and profile.plays_engines:
		# THE BODY THE SCORER COULD NOT SEE (2026-09-10). Five permanents
		# in this pool turn mana into a creature TOKEN through an activated
		# ability — The Hive, Boris Devilboon, Master of the Hunt, Serpent
		# Generator, Necropolis of Azar — and not one of them had ever made
		# a token. The cost was never the gate ([method
		# _ability_available] says yes to all five, the Necropolis's husk
		# counter included since [member AiProfile.spends_counters]); the
		# gate was this function, which had no arm for an effect whose
		# whole payload is a permanent that did not exist a moment ago, so
		# every one of them fell through to the `else` below.
		#
		# It is the same knob as the animation and the repeatable discard,
		# and the knob's own words say why: a Hive turns "mana it has
		# nothing else to do with" into a body every turn, which is what a
		# Tome does with cards. A pilot that cannot read a permanent as a
		# thing that pays over time simply owns an artifact.
		value = _token_value(intent.makes_token)
		if moment == Moment.SINK:
			value += 1.0   # mana that would otherwise be lost
		# AND NO BAR OF ITS OWN, unlike the animation. An animation lasts
		# until end of turn, so the moment it is not bought is the moment
		# it is lost; a TOKEN is permanent, so the ability that makes one
		# has every later moment to be used at and the main phase's bar —
		# "is this worth the mana a SPELL might want" — is the right one
		# for it to fail. What it fails into is the mana sink at their end
		# step, where the mana is about to be wasted anyway and the body
		# arrives in time to attack on our next turn.
	elif intent.mills > 0 and profile.counts_the_race \
			and intent.target_spec != null:
		# THE CARD OFF A LIBRARY (2026-09-10, [member
		# AiProfile.counts_the_race]). A mill fell out of the `else` below
		# for the same reason the token did: the scorer had no arm for an
		# effect whose payload is neither a board nor a hand. So the pool's
		# one Millstone had never milled a card — not on an open board with
		# three Islands untapped, and not with the opponent's library at
		# TWO, where the activation is the game.
		if them.library.is_empty():
			return {}   # nothing left to take; their draw step has this
		if not _spec_allows_player(intent.target_spec, game, inst, opponent):
			return {}
		targets = [TargetRef.player(opponent)]
		if intent.mills >= them.library.size():
			value = LETHAL_WORTH   # they draw from nothing (CR 704.5b)
		else:
			if _deck_clock(game, opponent) > PACE_HORIZON:
				return {}   # PACE_HORIZON: the libraries decide nothing yet
			# A card off a library is a CARD, on the price this seat puts
			# on one everywhere else — and the last cards are the game, so
			# it rises with the share of what is left that it takes. That
			# is [method _face_damage_value]'s own shape ([constant
			# CLOCK_WEIGHT]) said about a library instead of a life total.
			value = float(intent.mills) * profile.w_hand * (1.0 + CLOCK_WEIGHT \
				* float(intent.mills) / float(them.library.size()))
			if moment == Moment.SINK:
				value += 1.0   # mana that would otherwise be lost
		# AND NO BAR OF ITS OWN, for the token's reason rather than the
		# animation's: the library will still be there next turn, so the
		# ability that empties it has every later moment to be used at and
		# the main phase's bar is the right one for it to fail. What it
		# fails into is the mana sink, which is where a Millstone belongs.
	elif intent.swaps_life and profile.swaps_life:
		# THE MIRROR (2026-09-26, [member AiProfile.swaps_life]): the two
		# life totals trade places. Worth the damage the swing deals them
		# plus the life it hands us at the reaper's rate; the artifact the
		# activation sacrifices is charged below like any other rider, so
		# a two-point swap loses to it and a twenty-seven-point one is
		# the game. Reached at our own upkeep through the RESPONSE moment.
		var gain := them.life - me.life
		if gain <= 0:
			return {}
		if intent.target_spec != null:
			if not _spec_allows_player(intent.target_spec, game, inst, opponent):
				return {}
			targets = [TargetRef.player(opponent)]
		value = _face_damage_value(game, gain, opponent) + float(gain) * _life_price(me.life)
	elif intent.extra_turns > 0 and profile.takes_the_turn:
		# THE EXTRA TURN OFF THE TABLE (2026-09-26, [member
		# AiProfile.takes_the_turn]): priced the way the spell is
		# ([method _extra_turn_value]), refused the way the spell is when
		# the draw step it adds loses the race to deck, and answering to
		# the sink's bar — a {T} that costs no mana competes with no spell.
		if _library_slack(game) < intent.extra_turns:
			return {}
		value = _extra_turn_value(game, intent.extra_turns)
		if value <= 0.0:
			return {}
		own_bar = ABILITY_BAR_SINK
	elif intent.fogs_attacker and profile.casts_timed_spells:
		# THE MAZE (2026-09-26, [member EffectIntent.fogs_attacker]): one
		# attacker untapped out of their combat, blocks known — see
		# [method _maze_pick]. A {T} land with no other moment answers to
		# the sink's bar.
		if moment != Moment.COMBAT or game.active_player == pid \
				or game.current_step() != Mtg.Step.DECLARE_BLOCKERS \
				or game.awaiting_blockers or game.combat_damage_prevented:
			return {}
		var pick := _maze_pick(game, inst, intent.target_spec)
		if pick.is_empty():
			return {}
		targets = [TargetRef.card(pick["target"])]
		value = float(pick["value"])
		own_bar = ABILITY_BAR_SINK
	elif intent.weakens() and profile.casts_timed_spells:
		# THE SHRINK IN THEIR COMBAT (campaign 2026-12-08, the owner's
		# photo): Sorceress Queen's 0/2, Singing Tree's power 0, a Pradesh
		# Gypsies' -2/-0 on their attacker — before blocks when a block of
		# ours then kills it, once blocks are known when it keeps damage
		# off us or a blocker of ours alive (shrink_reads.gd). A source
		# the payment taps or sacrifices blocks nothing afterwards. The
		# moment's own bar.
		if moment != Moment.COMBAT:
			return {}
		var spared: CardInstance = inst if inst.is_creature() \
			and (ability.tap_cost or ability.sacrifice_cost) else null
		var shrink := SHRINK_READS.pick(game, self, inst, intent, intent.target_spec, spared)
		if shrink.is_empty():
			return {}
		targets = [TargetRef.card(shrink["target"])]
		value = float(shrink["value"])
	else:
		return {}   # pumps, regeneration, mana, untaps, unknowns: not here
	# An arm that chose the body its sacrifice eats priced it itself
	# (outlet_picks.gd `extrude_option`, feeds_extruders) and states its bar.
	var self_priced: bool = expansion != null and bool(expansion.get("sacrifice_priced", false))
	var sacrifice := 0.0 if self_priced else _sacrifice_price(game, inst, ability, targets)
	if sacrifice > 0.0:
		# A BODY IS NOT MANA ABOUT TO BE LOST. The sink's low bar is for
		# mana the untap step would waste; a Strip Mine costs the same
		# land at their end step as in our main phase, so a sacrifice
		# rider answers to the main bar at every moment — the sink must
		# not turn "trade my Mine for their fourth Plains" into a bargain.
		own_bar = maxf(own_bar, ABILITY_BAR_MAIN)
	price += sacrifice
	price += _discard_price(game, ability)
	price += TAPPED_BLOCKS.price(game, self, inst, index, targets)   # 1997: the blow our tapped blocker does not strike
	value -= price
	var out := {"inst": inst, "index": index, "targets": targets, "value": value}
	if expansion != null and expansion.has("x"): out["x"] = int(expansion.x)
	if self_priced: out["fodder"] = int(expansion.get("fodder", -1))
	if own_bar >= 0.0:
		out["bar"] = own_bar
	if keep_source_untapped:
		out["keep_source_untapped"] = true
	return out


## Costs consume cards, not just mana. Random discard uses the average
## visible own-hand value, never a peek at the future random selection.
func _discard_price(game: MtgGame, ability: ActivatedAbility) -> float:
	if ability.discard_cost == 0 and ability.random_discard_cost == 0: return 0.0
	var values: Array[float] = []
	for card in game.players[pid].hand:
		if ability.discard_filter.is_valid() and not ability.discard_filter.call(card): continue
		values.append(Evaluator.card_value(card.data))
	if values.is_empty(): return INF
	values.sort()
	var total := 0.0
	for i in mini(ability.discard_cost, values.size()): total += values[i]
	var average := 0.0
	for value in values: average += value
	return total + average / values.size() * ability.random_discard_cost


## WHAT A TOKEN IS WORTH ON THE BOARD (2026-09-10, [member
## AiProfile.plays_engines]) — [param row] is a row of [constant
## EffectIntent.TOKEN_MAKERS], the body one activation GUARANTEES.
##
## Priced as [method Evaluator.permanent_value] prices the creature it is
## about to become, and deliberately NOT as a constant: the whole point of
## reading the body is that a 1/1 flier off a Hive and a 1/1 off a Boris
## Devilboon cost the same five-ish mana and are not the same purchase,
## and the Spawn of Azar's swampwalk is worth the same half point on the
## table as any other landwalker's. A token is a creature that cost no
## card, so nothing is subtracted for the card it did not spend; the mana
## is charged by [method _ability_option]'s own price term, like every
## other arm's.
##
## The row is a body, not a permanent, so the three terms
## [method Evaluator.permanent_value] reads off a live instance and this
## cannot — protection, regeneration shields, and any size a static
## ability would add — are simply absent. All three understate, which is
## the direction a purchase should err in.
func _token_value(row: Dictionary) -> float:
	var value := float(int(row.get("power", 0)) + int(row.get("toughness", 0)))
	for keyword in row.get("keywords", []):
		value += float(Evaluator.KEYWORD_VALUE.get(keyword, 0.0))
	if bool(row.get("landwalk", false)):
		value += 0.5
	return maxf(value, 0.5)   # permanent_value's own floor


## CAN THE ANIMATION BE PAID FOR WITHOUT TAPPING THE THING IT ANIMATES?
##
## The one seam an animation has that no other ability has: the permanent
## being animated is itself a MANA SOURCE, and [ManaPlanner] sorts the
## least flexible source first — so a Mishra's Factory, which makes
## exactly one colour, is the first land the planner reaches for and it
## would happily tap the Factory to pay for the Factory's own animation.
## The body that comes out of that cannot attack and cannot block (CR
## 508.1a, 509.1a both want an untapped creature), so the {1} buys
## nothing at all. Asked BEFORE the option is offered, so an animation
## that can only be paid for this way is simply not one of the choices.
func _animation_payable(game: MtgGame, inst: CardInstance,
		ability: ActivatedAbility) -> bool:
	var surcharge := _ability_extra(game, pid, inst, ability)
	if _cost_is_free(ability.cost) and surcharge == 0:
		return true
	var excluded := _excluded_sources(game)
	excluded[inst.id] = true
	var src := ManaPlanner.sources(game, pid, excluded, profile.minds_pain)
	var plan := _plan_taps_from(src, ability.cost, surcharge)
	return not plan.is_empty() and not _pain_kills(game, src, plan)


## Pay [param ability]'s cost from everything EXCEPT [param inst] itself.
## See [method _animation_payable] for why that exception exists.
func _pay_without_source(game: MtgGame, inst: CardInstance,
		ability: ActivatedAbility) -> bool:
	var surcharge := _ability_extra(game, pid, inst, ability)
	if _cost_is_free(ability.cost) and surcharge == 0:
		return true
	var excluded := _excluded_sources(game)
	excluded[inst.id] = true
	var src := ManaPlanner.sources(game, pid, excluded, profile.minds_pain)
	var plan := _plan_taps_from(src, ability.cost, surcharge, game.ability_mana_usage_keys(inst))
	if plan.is_empty() or _pain_kills(game, src, plan):
		return false
	# The run stops tapping once the pool covers the bill (campaign
	# fix-mana handover, w1-1: a Mana Flare's bonus is mana no plan priced).
	ManaPlanner.run_plan(game, pid, plan, ability.cost, surcharge,
		game.ability_mana_usage_keys(inst))
	return true


## `{id: true}` for the permanent a {T} ability taps — kept out of the
## payment for that same ability (2026-10-03), the exclusion
## [method _pay_without_source] makes for an animation. Empty for an
## ability that does not tap.
func _tap_spared(source: CardInstance, ability: ActivatedAbility) -> Dictionary:
	return {source.id: true} if ability.tap_cost else {}


## Everything a payment for [param ability] of [param source] aimed at
## [param targets] must leave alone: its own {T} source ([method
## _tap_spared]) and every permanent of ours among the targets — a
## sacrifice-for-mana source (Tinder Wall) paid away is a target gone.
func _spared_for(game: MtgGame, source: CardInstance, ability: ActivatedAbility,
		targets: Array) -> Dictionary:
	var out := _tap_spared(source, ability) if ability != null else {}
	out.merge(_own_target_ids(game, targets))
	return out


## `{id: true}` for every permanent of ours [param targets] names
## (2026-10-03): the spell's own target is never the thing sacrificed or
## tapped to pay for it.
func _own_target_ids(game: MtgGame, targets: Array) -> Dictionary:
	var out: Dictionary = {}
	for ref in targets:
		if ref == null or ref.is_player:
			continue
		var inst := game.find_instance(ref.instance_id)
		if inst != null and inst.controller_id == pid \
				and inst.zone == Mtg.Zone.BATTLEFIELD:
			out[inst.id] = true
	return out


## WHAT A PERMANENT THAT BECOMES A CREATURE IS WORTH THIS TURN.
##
## THE WIN CONDITION THIS AI COULD NOT SEE. Every other arm of
## [method _ability_option] prices an ability by the board it changes;
## an animation changes nothing until the attack it enables, so the
## reader had no model for it and [method _ability_option] fell through
## to its final `return {}`. In 100 instrumented games of Weissman's The
## Deck the AI put a Mishra's Factory on the battlefield 2,339 times and
## animated one ZERO times — and since that list runs no other threat,
## a deck of fifty-nine answers had literally no way to end a game it
## had already stabilised (docs/ROADMAP.md, "the control sweep").
##
## Priced as the ATTACK it enables, in the currency the attack code
## already uses ([method _face_damage_value]), so the ability scorer and
## [method _declare_attacks] agree about the same swing. The refusals are
## the interesting half:
##
##  * ALREADY A CREATURE — the animation is until end of turn and has no
##    per-turn cap, so without this the mana sink would re-animate the
##    same Factory every priority round for as long as the mana lasted.
##  * NOT OUR PRECOMBAT MAIN, TAPPED, OR SUMMONING SICK — the three ways
##    a body cannot swing this turn (CR 302.6 is the famous Factory judge
##    call: a land played this turn may animate and may not attack).
##  * A BLOCKER THAT EATS IT. What animates here is almost always a LAND,
##    and a land traded for nothing is a mana source the control deck
##    needed. So the body goes only when the damage actually arrives:
##    every untapped creature they could block with has to die to it
##    without killing it back. That is also Weissman's own order of
##    operations — clear the board first, attack with the Factory
##    afterwards — arrived at from the numbers rather than written in.
func _animation_value(game: MtgGame, inst: CardInstance,
		anim: AnimateSelfEffect, moment: int) -> float:
	if inst.is_creature():
		return 0.0
	if (anim.add_types & Mtg.CardType.CREATURE) == 0 or anim.set_power <= 0:
		return 0.0
	if moment != Moment.MAIN or game.active_player != pid \
			or game.current_step() != Mtg.Step.MAIN1 \
			or inst.tapped or inst.summoning_sick:
		return 0.0
	var defender := game.opponent_of(pid)
	for blocker in game.players[defender].battlefield:
		if not blocker.is_creature() or blocker.tapped:
			continue
		if blocker.cur_power >= anim.set_toughness \
				or anim.set_power < blocker.cur_toughness:
			return 0.0   # it survives the block, or kills us for free
	if profile.animates_to_attack \
			and not _would_attack_once_animated(game, inst, anim, defender):
		return 0.0   # the declaration would leave it home: nothing to pay for
	return _face_damage_value(game, anim.set_power, defender)


## THE FACTORY ANIMATED FOR NOTHING (2026-09-08,
## [member AiProfile.animates_to_attack]). Would the attack declaration
## send [param inst] once [param anim] has made it a creature? The
## blocker count above is [method _animation_value]'s own reading; the
## DECLARATION is made by [method _attack_choice] over the whole board —
## the attack legality of every ban in play (our own Moat stops a
## Factory as surely as theirs), the cohort, the crack-back search — and
## the two disagreed often enough that the pilot paid a mana a turn for
## a 2/2 that then declared nothing (docs/ROADMAP.md, "The Deck, third
## pass"). So the question is put to the declaration itself, under the
## journal: the body is animated the way the ability would animate it,
## the deterministic half of the declaration is asked, and both are
## unmade. No random stream is consumed ([method _attack_choice] has no
## mistake roll), no log line is written (a search node is a probe), and
## a search already in progress keeps its journal.
func _would_attack_once_animated(game: MtgGame, inst: CardInstance,
		anim: AnimateSelfEffect, defender: int) -> bool:
	var owned := game.undo_log == null
	var mark := game.make_mark()
	game.continuous.add_until_eot_animation(inst.id, anim.add_types,
		anim.set_power, anim.set_toughness, anim.add_subtypes, anim.combat_duration)
	game.recalculate()
	var would := false
	if inst.is_creature():
		var candidates := _attack_candidates(game, defender)
		if candidates.has(inst):
			would = _attack_choice(game, candidates, defender).has(inst.id)
	game.unmake_to(mark)
	if owned:
		game.end_search()
	return would


## Is [param inst] a creature only until this turn ends — not by its
## printed types, and by no animation that outlasts cleanup? See
## [method ContinuousEffects.creature_until_end_of_turn].
func _creature_until_end_of_turn(game: MtgGame, inst: CardInstance) -> bool:
	return not inst.data.is_creature() \
		and game.continuous.creature_until_end_of_turn(inst.id)


## mage-go's `cardDrawNeedAdjustment`: a thin hand wants cards, a full one
## would discard them.
func _draw_need(hand_size: int) -> float:
	if hand_size <= 2:
		return 2.0
	if hand_size <= 4:
		return 1.0
	if hand_size >= 9:
		return -4.0
	if hand_size >= 7:
		return -3.0
	return 0.0


## THE COUNT (2026-09-07, [member AiProfile.counts_cards]): how many more
## cards this seat can draw at [param moment] and still USE — the room
## under its maximum hand size, plus the cards its next turn will play. A
## card drawn into a full hand is discarded at cleanup (CR 514.1), which
## is a card off the library for nothing; the pilot that never counted
## this drew with a Tome into hands of fifteen and drew itself out. At
## THEIR end step our own draw step still adds one before we play
## anything; in our main phase what is drawn can be played on the spot.
## Every seat that does not count has all the room in the world. A
## [param source] cast from the hand counts itself out. The room is then
## capped by THE PACE ([method _library_slack]): a card the hand could
## hold but the library race cannot spare is not drawn either.
func _hand_room(game: MtgGame, moment: int, source: CardInstance = null) -> int:
	var room := 1 << 20
	if profile.counts_cards:
		var me := game.players[pid]
		var allowance := 2 if moment == Moment.MAIN else 1
		room = me.max_hand_size + allowance - me.hand.size()
		if source != null and source.zone == Mtg.Zone.HAND:
			room += 1   # the spell itself leaves the hand before its cards arrive
	# ...and by THE SQUEEZE (2026-09-10, [member AiProfile.minds_the_vise]):
	# a card the hand could hold and the race could spare is still not
	# drawn when the Black Vise across the table is counting it.
	return mini(mini(room, _library_slack(game)), _vise_room(game))


## THE PACE (2026-09-07, [member AiProfile.paces_draws]): the end of a
## library is this near — in cards of our own — before the race to it
## is allowed to refuse a draw. Twenty turns of draw steps: a game that
## has not ended by then is being decided by the libraries.
const PACE_HORIZON := 20


## THE RATE A LIBRARY EMPTIES AT (2026-09-10, [member
## AiProfile.counts_the_race]): how many cards a turn come off
## [param victim]'s library from repeatable MILLS on the table, on top of
## the one its draw step takes. 0 with no such permanent in the game, which
## is the null and is also every board this pool can currently put up.
##
## A TAP IS WHAT MAKES A RATE. Only an activated ability whose cost taps
## its own source is counted, and it is counted ONCE: the {T} is what says
## "once between untap steps", and an ability that could be paid for twice
## in a turn has a rate this reading cannot bound — the same ruling
## [constant EffectIntent.TOLL_UNKNOWABLE] makes about a count the reader
## will not do. Whether the controller has the mana on a given turn is
## deliberately not asked: the clock is a question about many turns and the
## mana is a question about one, so what is read is the rate the PERMANENT
## prints.
##
## AIMED BY CONTROL AND NOT BY A TARGET LIST. A mill points at a player and
## nobody mills themselves, so the seat a mill is aimed at is the seat its
## controller is not — the same way [method _hand_toll_of] asks the toll's
## own condition rather than guessing.
func _mill_rate(game: MtgGame, victim: int) -> int:
	if not profile.counts_the_race:
		return 0
	var rate := 0
	for inst in game.all_battlefield():
		rate += _mill_rate_of(game, inst, victim)
	return rate


## The same question of ONE permanent — what [param inst] alone takes off
## [param victim]'s library every turn.
func _mill_rate_of(game: MtgGame, inst: CardInstance, victim: int) -> int:
	if inst.controller_id == victim:
		return 0
	var rate := 0
	for ability in inst.cur_activated_abilities:
		if not ability.tap_cost:
			continue
		var intent := EffectIntent.read(ability.effects, inst.data.card_name)
		if intent.mills <= 0 or intent.target_spec == null \
				or intent.target_spec.kind != TargetSpec.Kind.PLAYER:
			continue
		if not _spec_allows_player(intent.target_spec, game, inst, victim):
			continue
		rate += intent.mills
	return rate


## TURNS UNTIL [param seat] HAS TO DRAW FROM AN EMPTY LIBRARY (2026-09-10,
## [member AiProfile.counts_the_race]) — the cards it has left over the
## rate they come off at, the draw step included.
##
## THIS IS THE ONE CLOCK IN THIS ENGINE THAT COUNTS FORWARD HONESTLY, and
## saying why is the whole of what this knob brings. A library is MONOTONE:
## it only ever shrinks, its draw step is a rule rather than a choice, and
## a mill on the table mills again next turn unless somebody takes it off.
## Every other rate a seat can see here is revisable inside a turn — a
## combat clock moves the moment a creature is cast or dies, which is why
## [constant RACE_HORIZON] refuses to read one more than four turns out —
## so a number of turns taken off THIS one is a fact and a number of turns
## taken off any other is a guess.
func _deck_clock(game: MtgGame, seat: int) -> int:
	return _clock_of(game.players[seat].library.size(), _mill_rate(game, seat))


## [method _deck_clock] for a library of [param cards] emptying at one card
## a turn plus [param mill] — the arithmetic on its own, so the wheel can
## ask it about a library that does not exist yet.
func _clock_of(cards: int, mill: int) -> int:
	var rate := 1 + maxi(mill, 0)
	@warning_ignore("integer_division")
	return (maxi(cards, 0) + rate - 1) / rate


## THE PACE (2026-09-07, [member AiProfile.paces_draws]): how many cards
## this seat can take off its library and still win the race to deck.
## The loss is the draw from the empty library (CR 704.5b), and each
## draw step takes one card from each library in turn, so the race is
## the two counts and WHOSE draw step comes next: when theirs does, they
## draw from nothing first as long as our library is no smaller than
## theirs; when ours does, ours has to be strictly larger. A seat that
## holds the race may spend its lead down to nothing and no further; a
## seat that has already lost it has nothing left to protect, and draws
## for value; and while the library is beyond [constant PACE_HORIZON]
## the game is not being decided by the libraries at all. The pilot that
## never counted this drew with two Tomes into a race it then lost from
## twenty life. Every seat that does not pace has all the slack in the
## world.
##
## TIME WALK'S DRAW STEP (2026-09-08): an extra turn already queued
## ([member MtgGame.extra_turns]) is a draw step off its taker's library
## before the other's comes round — ours counted against the lead,
## theirs for it. The pilot that never counted this cast a Time Walk
## into a race it led by nothing.
##
## THE MILL (2026-09-10, [member AiProfile.counts_the_race]): every count
## below is a count of TURNS wearing a card's clothes, and the two are the
## same number only while each library loses exactly one a turn. A mill
## breaks that, and then their library has to be read as the turns it
## buys them ([method _deck_clock]) and every card of ours as the fraction
## of a turn it really is. Our library at 12 against their 30 with a
## Millstone of ours on the table is a race we hold by two turns, and the
## card count called it lost. With no mill on either battlefield
## [method _mill_rate] is 0, `ours_rate` is 1, and this is the integer
## expression it has been since 2026-09-07.
func _library_slack(game: MtgGame) -> int:
	if not profile.paces_draws:
		return 1 << 20
	var them := game.opponent_of(pid)
	var mine := game.players[pid].library.size()
	var ours_rate := 1 + _mill_rate(game, pid)
	var their_turns := _deck_clock(game, them)
	var step := game.current_step()
	var ours_next := (game.active_player == pid and step < Mtg.Step.DRAW) \
		or (game.active_player != pid and step >= Mtg.Step.DRAW)
	var lead := mine - their_turns * ours_rate - (ours_rate if ours_next else 0)
	for taker in game.extra_turns:
		lead += -ours_rate if taker == pid else ours_rate
	if lead < 0:
		# --- Campaign fix-ai-c (w6-5): THE LOST RACE STILL NEEDS A LIBRARY ---
		# Lost, the race is not ours to protect — but the game is still
		# ours to win, and it is won by the turns our board needs, each of
		# which starts with a draw. So the cards kept are those turns: our
		# clock on them ([method _race_clocks]), never read past
		# [constant RACE_HORIZON] (no clock at all reads as the horizon).
		# Braingeyser for 7 of the last 8 decked the pilot two draw steps
		# later with the opponent at 6. Off: unbounded, as before.
		if profile.forecasts_tactics:
			var need := mini(_race_clocks(game, them).x, RACE_HORIZON)
			return maxi(mine - ours_rate * need, 0)
		return 1 << 20   # the race is lost already: not ours to protect
	return maxi(lead, mine - ours_rate * (PACE_HORIZON + 1))


## THE DRAW THAT WINS (2026-09-07, [member AiProfile.counts_cards]): a
## draw effect that may target a player and can draw the OPPONENT'S whole
## library. They lose the game at their next draw step (CR 704.5b), and
## nothing they draw on the way changes that. [param draws] is the number
## the spell would draw at the X it can afford; returns the X to cast it
## for, or -1 when the play is not there.
func _decking_draw(game: MtgGame, source: CardInstance, intent: EffectIntent,
		draws: int, max_x: int) -> int:
	if not profile.counts_cards or intent.target_spec == null \
			or intent.target_spec.kind != TargetSpec.Kind.PLAYER:
		return -1
	var opponent := game.opponent_of(pid)
	var theirs := game.players[opponent].library.size()
	if theirs <= 0 or draws < theirs:
		return -1
	var x := theirs if intent.draws_use_x else 0
	if not game.target_legal_at(intent.target_spec, TargetRef.player(opponent),
			source, x):
		return -1
	return mini(x, max_x)


## The most valuable enemy creature [param intent] would actually finish
## at X = [param x_value], legal for the spec, or null.
##
## A creature is "finished" by damage or removal; a LAND, an artifact or
## an enchantment only by removal — damage does nothing to a Tundra — so
## those are shopped only when [member EffectIntent.removes] is set, and
## priced by [method _victim_value], which is what lets a Strip Mine pick
## the dual over the basic and a Scavenger Folk the Disk over the Ring.
## Would [param intent]'s damage from [param source] at X = [param
## x_value] kill [param inst]? [method EffectIntent.kills] — toughness
## against the printed number — unless the table can change the number
## (Pack 8, 2026-10-03, forecasts_tactics: Benevolent Unicorn's "minus 1",
## a prevention shield, Lichenthrope's counters, protection): then the
## engine's own prediction, from OUR seat ([method MtgGame.predict_damage]
## with this seat as the viewer — a face-down creature is the 2/2 it
## shows). A creature of theirs that dies to being named is killed by any
## of it (mirage_tactics.gd `dies_when_targeted`).
func _kills_by_damage(game: MtgGame, source: CardInstance, intent: EffectIntent,
		inst: CardInstance, x_value: int) -> bool:
	if intent.removes or intent.bounces:
		return intent.kills(inst, x_value) and not _regenerates_from(game, intent, inst)
	if profile.forecasts_tactics:
		if inst.controller_id != pid and MIRAGE_TACTICS.dies_when_targeted(inst, game):
			return true
		var dmg := intent.damage_at(x_value)
		if dmg > 0 and MIRAGE_TACTICS.damage_is_shaped(game, inst):
			return bool(game.predict_damage(source, TargetRef.card(inst), dmg,
				false, -1, pid)["dies"]) and not _regenerates_from(game, intent, inst)
	return intent.kills(inst, x_value) and not _regenerates_from(game, intent, inst)


func _best_victim(game: MtgGame, source: CardInstance, intent: EffectIntent,
		x_value: int) -> CardInstance:
	var best: CardInstance = null
	var best_value := 0.0
	for inst in game.players[game.opponent_of(pid)].battlefield:
		var toll := 0.0   # their Negator's sacrifices for the damage (negator_reads.gd, reads_negators)
		if inst.is_creature():
			var killed := _kills_by_damage(game, source, intent, inst, x_value)
			if intent.damage_at(x_value) > 0 and not (intent.removes or intent.bounces):
				toll = NEGATOR_READS.toll(game, self, intent.damage_at(x_value), inst, killed, source)
			if not killed and toll <= 0.0:
				continue
			if not killed:
				toll -= _victim_value(game, inst)   # it lives: only the toll is taken
		elif not (intent.removes or intent.bounces):
			continue
		if inst.cur_indestructible and intent.removes:
			continue
		if not intent.target_spec.is_legal(game, TargetRef.card(inst), source):
			continue
		if _escapes_on_demand(game, inst):
			continue   # campaign fix-ai-a (w6-11): Blinking Spirit bounces in response
		var value := _victim_value(game, inst) + toll
		if value > best_value:
			best = inst
			best_value = value
	return best


## What taking [param inst] off the OPPONENT's board is worth: a
## creature by its live stats ([method Evaluator.permanent_value]), a land
## by what it does for them ([method Evaluator.land_value]), and any other
## permanent by its cost, plus a point when it has an activated ability —
## an Icy Manipulator or a Jayemdae Tome is on the table to be USED, and
## the ability is the reason to take it.
## THE SQUEEZE AND THE PRISON (2026-09-10, [member
## AiProfile.minds_the_vise]) are added on top and never folded in, for
## the reason [method _own_value]'s liability is not folded into
## [method Evaluator.permanent_value]: this asks what taking a permanent
## AWAY is worth, and the board score asks what it IS. Off, and with
## neither shape on the table, the term is 0.0 and this is the method it
## has always been. It is added on the LAST branch and not on the first
## two because every card of either shape in this pool is a noncreature
## permanent: the three hand tolls are two artifacts and an enchantment,
## and a creature whose static grounds anything (Akron Legionnaire, the
## Evil Eye) grounds its OWN controller's board and never ours.
##
## THE MILL (2026-09-10, [member AiProfile.counts_the_race]) is a third
## such term on the same branch and for the same reasons — the pool's one
## mill is an artifact, the reading is what taking it AWAY is worth, and
## with no mill on the table it is 0.0. See [method _mill_relief].
func _victim_value(game: MtgGame, inst: CardInstance) -> float:
	# THEIR LOOP'S PIECES (2026-10-19, CARD-COMBOS): an Ashnod's Altar
	# beside their Sliver Queen and Heartstone is the card to take.
	var loop_threat := CARD_COMBOS.threat_value(game, self, inst)
	if inst.is_creature():
		return AiContextValue.of(game, inst, profile) + loop_threat \
			+ HIT_READS.worth(game, self, inst, pid)   # ...and what each hit of it takes (issue #58)
	if inst.is_land():
		return _land_worth(game, inst) + loop_threat
	var value := Evaluator.permanent_value(inst, profile) + LIFE_FLOORS.worth(game, inst, profile)
	if not inst.cur_activated_abilities.is_empty():
		value += 1.0
	value += HIT_READS.armed_by(game, self, inst, pid)   # the Aura that arms their creature (issue #58)
	return value + _prison_relief(game, inst) + _mill_relief(game, inst) + loop_threat


## [method Evaluator.land_value] with the Auras on the land ([method
## Evaluator.land_dressing], issue #57, [member AiProfile.counts_land_auras]).
func _land_worth(game: MtgGame, inst: CardInstance, lands_in_hand := 0) -> float:
	var worth := Evaluator.land_value(game, inst, lands_in_hand)
	if profile.counts_land_auras and not inst.attachments.is_empty():
		worth += Evaluator.land_dressing(game, inst)
	return worth


## THE SQUEEZE, READ OFF THEIR TABLE (2026-09-10, [member
## AiProfile.minds_the_vise]): what every hand-size toll aimed at
## [param of_pid] would deal at a hand of [param hand_size], at its next
## beat and never over a stream of them (see [method
## EffectIntent.hand_toll_of_line]).
##
## THE TOLL IS ASKED THE WAY [method _own_toll] ASKS ITS OWN, and that is
## what makes a STOLEN Black Vise come out right: the trigger's printed
## condition is put a probe event naming the player, and the Vise's
## condition reads the opponent it chose AS IT ENTERED (CR 614.1c,
## `cards/sets/2ed/black_vise.gd`) rather than whoever controls it now.
## Storm World, whose line names each player's upkeep and carries no
## condition at all, answers true for either seat — which is the truth
## about the card.
func _hand_toll_beat(game: MtgGame, of_pid: int, hand_size: int) -> int:
	var total := 0
	for inst in game.all_battlefield():
		total += _hand_toll_of(game, inst, of_pid, hand_size)
	return total


## The same question of ONE permanent — what [param inst] alone charges
## [param of_pid] for a hand of [param hand_size].
func _hand_toll_of(game: MtgGame, inst: CardInstance, of_pid: int,
		hand_size: int) -> int:
	var total := 0
	for trig in inst.cur_triggered_abilities:
		if not EffectIntent.TOLL_BEATS.has(trig.event_type):
			continue
		var toll := EffectIntent.hand_toll_of_line(trig.text)
		if toll.is_empty():
			continue
		if trig.condition.is_valid():
			var probe := GameEvent.new(trig.event_type, {"player": of_pid})
			if not trig.condition.call(game, inst, probe):
				continue
		total += EffectIntent.hand_toll_damage(toll, hand_size)
	return total


## Is any hand-size toll on the table at all? The cheap gate in front of
## every reading below, so a board with no such card pays for none of
## this and answers exactly what it answered before the knob existed.
func _table_has_hand_toll(game: MtgGame) -> bool:
	if not profile.minds_the_vise:
		return false
	for inst in game.all_battlefield():
		for trig in inst.cur_triggered_abilities:
			if EffectIntent.TOLL_BEATS.has(trig.event_type) \
					and not EffectIntent.hand_toll_of_line(trig.text).is_empty():
				return true
	return false


## THE ROOM A SQUEEZE LEAVES (2026-09-10, [member AiProfile.minds_the_vise]):
## how many more cards this hand can take before the toll starts charging
## for them — under a Black Vise, the room up to four and no further.
##
## Counted by asking the toll itself rather than by reading its threshold
## out, so the answer is right for a card of either slope and for two of
## them at once: the first card whose arrival raises the next beat ends
## the room. A Rack, whose damage FALLS as the hand fills, never shortens
## it, which is the one-directional shape [member AiProfile.mulligans]'
## own escape has — this may refuse a draw and can never demand one.
func _vise_room(game: MtgGame) -> int:
	if not _table_has_hand_toll(game):
		return 1 << 20
	var me := game.players[pid]
	var base := _hand_toll_beat(game, pid, me.hand.size())
	for room in range(me.max_hand_size + 2):
		if _hand_toll_beat(game, pid, me.hand.size() + room + 1) > base:
			return room
	return 1 << 20   # nothing on the table charges for a fuller hand


## THE RELIEF A CAST BUYS (2026-09-10, [member AiProfile.minds_the_vise]):
## the damage our next upkeep no longer takes because this card left the
## hand, at the reaper's own rate for a point of our life ([method
## _life_price] — the rate [method _liability_price] charges its own toll
## at). 0.0 with no such card on the table.
##
## THE HAND THE CARD ACTUALLY LEAVES US WITH is what is read, and it is
## not always one card fewer: a WHEEL refills both seats to a printed
## count ([member EffectIntent.wheels]), so under a Vise it is charged for
## the seven cards it deals us and never credited for the one it spent —
## `docs/arzakon.strategy` §4's *"never Wheel or Twister into one"*, as
## arithmetic instead of as a rule.
##
## AND IT IS SIGNED. Under a Rack the same subtraction comes out negative
## and the cast is charged, which is the half `docs/forge/casting.md` P4
## has backwards (see [method EffectIntent.hand_toll_of_line]).
func _vise_relief(game: MtgGame, inst: CardInstance) -> float:
	if inst.zone != Mtg.Zone.HAND or not _table_has_hand_toll(game):
		return 0.0
	var me := game.players[pid]
	var after := me.hand.size() - 1
	var wheels := _intent_of(inst).wheels
	if wheels > 0:
		after = wheels
	var saved := _hand_toll_beat(game, pid, me.hand.size()) \
		- _hand_toll_beat(game, pid, after)
	return float(saved) * _life_price(me.life)


## WHAT TAKING THEIR PRISON OFF THE TABLE IS WORTH (2026-09-10, [member
## AiProfile.minds_the_vise]) — the term [method _victim_value] adds for a
## permanent of THEIRS that is charging our hand or holding our board.
##
## THE SQUEEZE is its next beat against us MINUS its next beat against
## them, so a SYMMETRIC toll is worth only the difference — Storm World
## stretches both seats and destroying it relieves both. That subtraction
## is the whole of what [constant EffectIntent.TOLL_BEATS]' census said it
## did not have, and it has it here because both halves are one beat: no
## horizon is needed to compare two numbers taken at the same moment.
## Priced by [method _face_damage_value], the scale every other reading of
## damage at a face uses.
##
## THE PRISON is the attack the permanent is holding at home: our own
## creatures carrying [member CardInstance.cur_cant_attack], and the
## damage they would put through their blocks if the card were gone. The
## bound is [method _ground_the_sweep_opens]' own and is borrowed
## deliberately — `cur_cant_attack` is set by a static and by nothing
## else, so with exactly ONE static source on the table (this one) taking
## it can be said to free them, and with more than one the reading stands
## down rather than guess which static was doing the work. Under a Moat
## that is the common case: a Moat is usually the only static in the game.
##
## Never below zero: this method is a REASON TO TAKE a permanent, and a
## card that is quietly helping us is not a reason to leave a better
## target alone — [method _victim_value]'s other callers price that.
func _prison_relief(game: MtgGame, inst: CardInstance) -> float:
	if not profile.minds_the_vise or inst.controller_id == pid:
		return 0.0
	var them := game.opponent_of(pid)
	var relief := 0.0
	if _table_has_hand_toll(game):
		var ours := _hand_toll_of(game, inst, pid, game.players[pid].hand.size())
		var theirs := _hand_toll_of(game, inst, them, game.players[them].hand.size())
		relief += _face_damage_value(game, ours, pid) \
			- _face_damage_value(game, theirs, them)
	relief += _prison_attack(game, inst)
	return maxf(relief, 0.0)


## The attack [param inst]'s static is holding at home, priced by what it
## would put through their blocks ([method _damage_through_blocks], the
## same one-blocker-per-attacker model the cohort maths uses).
func _prison_attack(game: MtgGame, inst: CardInstance) -> float:
	var statics := game.battlefield_with_statics()
	if statics.size() != 1 or statics[0] != inst:
		return 0.0
	var freed: Array[CardInstance] = []
	for mine in game.players[pid].battlefield:
		if not mine.is_creature() or mine.cur_power <= 0 or not mine.cur_cant_attack:
			continue
		if mine.has_keyword(Mtg.Keyword.DEFENDER):
			continue   # a Wall stays home whatever happens to their card
		var needs := mine.data.attack_needs_defender_land
		if needs != "" and not CombatState._controls_land_of_type(game, game.opponent_of(pid), needs):
			continue
		freed.append(mine)
	if freed.is_empty():
		return 0.0
	var them := game.opponent_of(pid)
	var blockers: Array[CardInstance] = []
	for theirs in game.players[them].battlefield:
		if theirs.is_creature():
			blockers.append(theirs)
	return _face_damage_value(game,
		_damage_through_blocks(game, freed, blockers, them), them)


## WHAT TAKING THEIR MILL OFF THE TABLE IS WORTH (2026-09-10, [member
## AiProfile.counts_the_race]) — the term [method _victim_value] adds for a
## permanent of THEIRS that is emptying our library, and 0 for every other
## permanent and on every board with no mill on it.
##
## It sits beside [method _prison_relief] and is not folded into it for the
## same reason that one is not folded into [method Evaluator.permanent_value]:
## this asks what taking a permanent AWAY is worth and the board score asks
## what it IS. Before it, one Disenchant against a Millstone and a Jayemdae
## Tome went to the TOME — 4.20 against 1.00 — with our library at six and
## the Millstone taking two a turn off it.
##
## THE PRICE IS THE CARDS IT HANDS BACK, on the scale this seat puts on a
## card everywhere else ([member AiProfile.w_hand]), rising with the share
## of what is left that it takes: that is exactly the sentence
## [method _face_damage_value] makes about a life total ([constant
## CLOCK_WEIGHT] — "the LAST points of life are the game"), said about a
## library. When one more activation would empty it the card IS the game
## and it is worth [constant LETHAL_WORTH], the same number
## [method _decking_draw] puts on the same fact from the other side.
## Beyond [constant PACE_HORIZON] turns the libraries are not deciding the
## game and the term is 0.
func _mill_relief(game: MtgGame, inst: CardInstance) -> float:
	if not profile.counts_the_race or inst.controller_id == pid:
		return 0.0
	var rate := _mill_rate_of(game, inst, pid)
	if rate <= 0:
		return 0.0
	var mine := game.players[pid].library.size()
	if mine <= 0:
		return 0.0
	if rate >= mine:
		return LETHAL_WORTH   # one more activation and we draw from nothing
	if _deck_clock(game, pid) > PACE_HORIZON:
		return 0.0
	return float(rate) * profile.w_hand \
		* (1.0 + CLOCK_WEIGHT * float(rate) / float(mine))


## What giving up [param inst] of OUR OWN costs — the other side of the
## same ledger. A land counts the lands still in hand (information a seat
## may use about itself) and, when losing it would leave the hand's
## biggest spell uncastable even after every land in hand is played,
## carries a surcharge: that is a source we cannot spare, whatever it
## buys. [param as_source] prices a permanent whose OWN ability is being
## paid for — a Strip Mine's strip is the thing being bought, not a
## reason to keep the Mine.
##
## THE LIABILITY (2026-09-09, [member AiProfile.prices_liabilities]) is
## read here and only here, and the reason is a count: [method
## Evaluator.permanent_value] has 76 callers and every one of them is a
## BOARD reading — what an attacker is worth, what a block trades, what a
## sweep takes, which creature a tutor wants, whether a spell clears the
## counter threshold. A permanent allowed to price below zero there moves
## all of them at once and the knob's null stops being the null. The
## question this method asks is a different one — *what is giving this
## permanent up worth to us* — and every caller asks exactly that: the
## slots of a harmful spell and its single target ([method
## _extra_targets], [method _pick_for_spec], both through [method
## _worth_giving_up]), what that cast is worth ([method _cast_value]),
## what an activation's sacrifice costs ([method _sacrifice_price]), and
## the body a cost eats or a tribute takes ([method answer_card], [method
## _tribute_value]). The floor of zero stays on the board score.
func _own_value(game: MtgGame, inst: CardInstance, as_source := false) -> float:
	# THE RECKONING outranks every other reading, including the land maths
	# below: a permanent whose departure loses the game has no price.
	var priced := profile.prices_liabilities and inst.zone == Mtg.Zone.BATTLEFIELD
	if priced and EffectIntent.loses_the_game_on_leaving(inst.data):
		return LETHAL_WORTH
	var toll := _liability_price(game, inst) if priced else 0.0
	# A FLASH-RIDER AURA cast at instant speed is sacrificed at the next
	# cleanup step (Pack 8, E3's `memory["flash_cast"]`): worth nothing to
	# keep, and the first thing to give up.
	if profile.forecasts_tactics and inst.zone == Mtg.Zone.BATTLEFIELD \
			and bool(inst.memory.get("flash_cast", false)):
		return 0.0
	# ...and so is one whose forced sacrifice already waits on the stack
	# (campaign 2026-10-13 f-sac, RulesOptions.sacrifice_clauses_wait): the
	# same 0 the clause gives it at once when the rule is off.
	if profile.forecasts_tactics and game.sacrifice_clause_pending(inst):
		return 0.0
	# ...and so is one a doom trigger on the stack takes whatever we do
	# (AI campaign 2026-12-10, fdoom; doom_reads.gd `lost_anyway`).
	if profile.answers_dooms and inst.zone == Mtg.Zone.BATTLEFIELD \
			and DOOM_READS.lost_anyway(game, self, inst):
		return 0.0
	if not inst.is_land():
		if priced and _dead_weight(game, inst):
			return 0.0 - toll   # nothing it does is ours until it untaps
		# A PIECE OF A LOOP IN REACH (2026-10-19, CARD-COMBOS) is not the
		# body a cost eats while anything else can pay.
		return AiContextValue.of(game, inst, profile) - toll \
			+ CARD_COMBOS.keep_value(game, self, inst)
	var me := game.players[pid]
	var in_hand := 0
	var biggest := 0
	for card in me.hand:
		if card.is_land():
			in_hand += 1
		else:
			biggest = maxi(biggest, card.data.cost.mana_value())
	var on_table := 0
	for perm in me.battlefield:
		if perm.is_land():
			on_table += 1
	var value := _land_worth(game, inst, in_hand)
	if profile.counts_land_auras and inst.tapped:
		value -= TAPPED_LAND   # between equals, the one whose mana is spent (issue #57)
	if as_source and not inst.cur_activated_abilities.is_empty():
		value -= 1.5   # the ability's bonus, which is what we are spending
	if on_table - 1 + in_hand < biggest:
		value += 2.0
	return value - toll


## What a tapped land is worth less to its owner than the same land
## untapped: enough to settle a tie, never more.
const TAPPED_LAND := 0.05


## THE DEAD WEIGHT (2026-09-09, [member AiProfile.prices_liabilities]):
## is nothing this permanent does available to us at all?
##
## [method Evaluator.permanent_value] prices an artifact or an enchantment
## by what it cost — "it earned its slot" — which is the right guess for a
## permanent that is working. A Mana Vault that is tapped, that does not
## untap in our untap step, and whose one ability is "{T}: Add {C}{C}{C}"
## is not working: it is a card face-down on the table, and it is worth 1.0
## all the same. The three tests are all live fields, and a permanent that
## has anything left to give fails one of them:
##
##  * it is TAPPED and [member CardInstance.cur_skips_untap] — the untap
##    step will not give it back (Mana Vault's own static, a Paralyze, a
##    Meekstone, an Arena of the Ancients);
##  * every activated and mana ability it has needs the {T} it cannot pay
##    — a Basalt Monolith's "{3}: untap this artifact" and a Colossus of
##    Sardia's {9} both fail this and keep their worth, which is right:
##    they can free themselves;
##  * it has no STATIC ability except the untap lock itself, read off the
##    printed line ([constant UNTAP_LOCK_WORDS]) — a static keeps working
##    while its source is tapped, so a Lord under a Paralyze is still
##    pumping the board and is no dead weight, while the Vault's one
##    static IS the thing that killed it.
##
## What it deliberately does not reach: a permanent held down by something
## on the OTHER side of the table asks the same question (a Paralyze the
## opponent controls offers ITS controller nothing). The untap price
## printed on the AURA rather than on the host WAS the second such gap
## and is one no longer ([method _untap_prices], 2026-09-10).
const UNTAP_LOCK_WORDS := "doesn't untap"


func _dead_weight(game: MtgGame, inst: CardInstance) -> bool:
	if not inst.tapped or not inst.cur_skips_untap or inst.is_land():
		return false
	for ability in inst.cur_mana_abilities:
		if not ability.taps_source:
			return false
	for ability in inst.cur_activated_abilities:
		if not ability.tap_cost:
			return false
	for static_ability in inst.data.static_abilities:
		if not static_ability.text.to_lower().contains(UNTAP_LOCK_WORDS):
			return false
	# ...and only while EVERY price printed to free it is out of reach: its
	# own line and, since 2026-09-10, the lines of what is attached to it.
	for escape in _untap_prices(game, inst):
		if _can_reach(game, inst, ManaCost.parse(escape)):
			return false
	return true


## THE UNTAP PRICE, WHEREVER IT IS PRINTED (2026-09-10, [member
## AiProfile.prices_liabilities]): every mana price on the table that
## would hand [param inst] back to us at the next beat of our own turn.
##
## The permanent's own line is the first of them ([method _own_toll]: a
## Mana Vault's {4}, a Brass Man's {1}, an Island Fish Jasconius's
## {U}{U}{U}). The rest are printed on what is ATTACHED to it, which is
## where this pool actually puts them — Paralyze locks the creature's
## untap step and offers "that player may pay {4}" on the AURA, and the
## host's own [member CardInstance.cur_triggered_abilities] never sees it.
##
## WHY IT WAS NOT HARMLESS. The liability pass called this understatement
## safe because [member AiProfile.spares_own]'s door needs a price BELOW
## zero and dead weight is only worth zero, so no harmful spell of ours
## could be pointed at the creature. That is true of THAT door and of no
## other caller: [method answer_card] gives up the LEAST valuable of ours
## when the giving is no cost we chose ([member AiProfile.feeds_worst]),
## and zero is the least there is. A Serra Angel under a Paralyze with
## four mana open was therefore fed to a Lord of the Pit's upkeep ahead of
## a Grizzly Bears, on a turn the {4} would have given the Angel back.
##
## STRUCTURAL, NOT CARD-NAMED. The link is [member
## CardInstance.attachments], the beat is [constant
## EffectIntent.TOLL_BEATS], the price is what [method
## EffectIntent.toll_of_line] already reads off a permanent's own line,
## and the line has to say UNTAP or it is some other bargain
## ([constant UNTAP_ESCAPE_WORD]). WHO CONTROLS the attachment is not
## asked, because the printed line does not ask it — "that player may pay
## {4}" is addressed to the creature's controller, and an enemy Paralyze
## is the copy of the card this pool actually plays. The trigger's own
## condition is put to it with a probe event (CR 603.4), exactly as
## [method _own_toll] does, so an offer that is not ours to take answers
## for itself.
##
## WHAT IT STILL DOES NOT REACH: a price printed on a permanent with NO
## structural link to the host — Magnetic Mountain's "{4} for each tapped
## blue creature" is offered to us by an enchantment that is attached to
## nothing, and tying it to THIS creature means reading the card's own
## filter. That one still understates, and still cannot give a permanent
## away through `spares_own`'s door.
const UNTAP_ESCAPE_WORD := "untap"


func _untap_prices(game: MtgGame, inst: CardInstance) -> Array[String]:
	var out: Array[String] = []
	var own := String(_own_toll(game, inst)["escape"])
	if own != "":
		out.append(own)
	for attached_id in inst.attachments:
		var attached := game.find_instance(attached_id)
		if attached == null or attached.zone != Mtg.Zone.BATTLEFIELD:
			continue
		for trig in attached.cur_triggered_abilities:
			if not EffectIntent.TOLL_BEATS.has(trig.event_type):
				continue
			if not trig.text.to_lower().contains(UNTAP_ESCAPE_WORD):
				continue
			if trig.condition.is_valid():
				var probe := GameEvent.new(trig.event_type, {"player": pid})
				if not trig.condition.call(game, attached, probe):
					continue
			var price := String(EffectIntent.toll_of_line(trig.text)["escape"])
			if price != "":
				out.append(price)
	return out


## THE TOLL (2026-09-09, [member AiProfile.prices_liabilities]): what this
## permanent of ours takes from us at the next beat of our own turn, and
## the mana price it prints to stop it — `{"damage": n, "escape": "{4}"}`.
##
## Every trigger the permanent actually has ([member
## CardInstance.cur_triggered_abilities], so a silenced or granted one is
## counted as the board has it) whose event is one of the beats that come
## round whether we like them or not ([constant EffectIntent.TOLL_BEATS]),
## and whose OWN condition says it would fire — the card's intervening
## "if" asked with a probe event, CR 603.4, which is the whole reason an
## UNTAPPED Mana Vault reads as no liability at all: its draw-step line
## tests `source.tapped` and answers for itself.
func _own_toll(game: MtgGame, inst: CardInstance) -> Dictionary:
	var out := {"damage": 0, "escape": ""}
	for trig in inst.cur_triggered_abilities:
		if not EffectIntent.TOLL_BEATS.has(trig.event_type):
			continue
		if trig.condition.is_valid():
			var probe := GameEvent.new(trig.event_type, {"player": pid})
			if not trig.condition.call(game, inst, probe):
				continue
		var line := EffectIntent.toll_of_line(trig.text)
		out["damage"] = int(out["damage"]) + int(line["damage"])
		if String(out["escape"]) == "":
			out["escape"] = line["escape"]
	return out


## What KEEPING [param inst] will cost us, on the evaluator's scale — the
## other half of [method _own_value] and the half that can push it below
## zero.
##
## THE PRICE IS THE TOLL TIMES THE TURNS IT STILL GETS, and neither number
## is chosen. The toll is what the card's own line says it takes
## ([method _own_toll]), charged at the reaper's rate for a point of our
## own life ([method _life_price] — half a point at twenty, two under
## seven), which is the same rate the sweep's relief is charged at
## ([method _sweep_relief]). The turns are the ones our mana still needs to
## reach the price the card itself prints to stop it, one source a turn,
## which is the rate a game of this pool actually develops at: a War Mage
## on one Mountain is three turns from the Vault's {4} and pays three
## points for them; on four Mountains it is none, and the Vault is not a
## liability at all because it will untap at the next upkeep.
##
## AND A TOLL WITH NO PRINTED PRICE IS NOT READ. A Serendib Efreet's point
## a turn and an Erg Raiders' two have no end but the game's, and [method
## Evaluator.permanent_value] is a SNAPSHOT — a 5/5 is worth ten whether
## the game lasts three turns or thirty — so a stream with no end cannot
## be subtracted from it without pricing every drawback creature in the
## pool out of its own deck. What this reading can price honestly is a
## toll we are paying only because we cannot yet afford to stop it, and
## that is the case the owner reported.
##
## RULED AND NOT BUILT, 2026-09-10. The honest price of an endless stream
## is the stream times a HORIZON — how long the game has left, or how long
## we expect to keep the permanent — and this engine has no such number
## and never has. Everything that looks like one was read and is not:
## [method _face_damage_value] scales a single hit by the share of a life
## total it takes and counts no turns; [method Evaluator.position_score]
## is a snapshot of life, board, hand and lands; [constant PACE_HORIZON]
## is twenty DRAW STEPS of a library race under [member
## AiProfile.paces_draws], a decking clock and not a game clock; the
## `turns` above are the turns our MANA needs to reach a printed price,
## which is a development rate, not an ending; and [CombatSearch] looks
## exactly one turn ahead. The only horizon that could be derived from
## what is here is the toll's own — our life divided by its rate, which is
## the cap on the line below — and taking it prices a Serendib Efreet at
## 8.5 minus the whole of our life: −1.5 at twenty, and every drawback
## creature in the pool out of its own deck. An invented constant would be
## worse than the silence, so the silence stands and the item closes:
## a toll with no printed escape is worth its printed worth.
##
## AND [member AiProfile.counts_the_race] LANDED ON 2026-09-10 AND
## ANSWERED NO. The horizon it brought is the DECKING clock and nothing
## else ([method _deck_clock]), because a library is the one quantity in
## this game that never grows back — a rate taken off it is a fact, and a
## rate taken off a life total under a toll is a guess about how long the
## toll's own permanent stays on the table. So the silence here is the
## answer and not a placeholder for one.
##
## The whole price is capped at what our life is worth, because a toll can
## never take more than the life it has to take.
func _liability_price(game: MtgGame, inst: CardInstance) -> float:
	var toll := _own_toll(game, inst)
	var damage := int(toll["damage"])
	var escape := String(toll["escape"])
	if damage <= 0 or escape == "":
		return 0.0
	var cost := ManaCost.parse(escape)
	if _can_reach(game, inst, cost):
		return 0.0   # we stop it at the next beat
	var life := game.players[pid].life
	var turns := maxi(cost.mana_value() - _mana_reach(game, inst), 1)
	return minf(float(damage * turns), float(life)) * _life_price(life)


## Can a full untap pay [param cost]? [method MtgGame.can_afford_cost]
## asks what is untapped NOW, which says "no" on a turn we have already
## tapped out and would say it about a price we will comfortably pay at
## the next upkeep. The liability reading wants the seat's REACH, so the
## sources are counted as if they had all untapped — [param exclude] left
## out, because a permanent cannot pay for its own release.
func _can_reach(game: MtgGame, exclude: CardInstance, cost: ManaCost) -> bool:
	return _mana_reach(game, exclude) >= cost.mana_value()


## The mana a full untap would give us: every permanent's best mana
## ability, [param exclude] left out. Generic reach only — the colours of
## an escape price are not checked, which overstates what we can pay and
## therefore understates the liability, the safe direction.
func _mana_reach(game: MtgGame, exclude: CardInstance) -> int:
	var reach := 0
	for perm in game.players[pid].battlefield:
		if perm == exclude:
			continue
		var best := 0
		for ability in perm.cur_mana_abilities:
			var made := 0
			for pair in ability.produces:
				made += int(pair[1])
			best = maxi(best, made)
		reach += best
	return reach


## Has [param ability] of [param inst] a body to sacrifice at all? The
## legality half of [method _sacrifice_fodder] — the same answer, without the
## pick (campaign 2026-12-18: the picker reads forecasts, legality needs none).
func _has_sacrifice_body(game: MtgGame, inst: CardInstance,
		ability: ActivatedAbility) -> bool:
	for perm in game.players[pid].battlefield:
		if (perm != inst or ability.sacrifice_may_be_source) and ability.sacrifice_filter.call(perm):
			return true
	return false


## The body a "sacrifice a <desc>" rider would eat: the least valuable
## permanent of ours the filter accepts — the same list the engine
## builds ([method MtgGame.activate_ability]) and the same choice
## [method answer_card] makes when the cost is actually asked, so the
## price the scorer charges is the body that goes. Null = no legal body.
func _sacrifice_fodder(game: MtgGame, inst: CardInstance,
		ability: ActivatedAbility) -> CardInstance:
	if profile.picks_outlet_fodder:   # the one pick (outlet_picks.gd)
		var legal: Array[CardInstance] = []
		for perm in game.players[pid].battlefield:
			if (perm != inst or ability.sacrifice_may_be_source) and ability.sacrifice_filter.call(perm):
				legal.append(perm)
		return OUTLET_PICKS.pick(game, self, legal, inst, {}, OUTLET_PICKS.outlet_surcharge(game, self, inst, ability))
	var best: CardInstance = null
	var best_value := 0.0
	for perm in game.players[pid].battlefield:
		if perm == inst and not ability.sacrifice_may_be_source:
			continue
		if not ability.sacrifice_filter.call(perm):
			continue
		var value := _own_value(game, perm)
		if best == null or value < best_value:
			best = perm
			best_value = value
	return best


## What [param ability]'s sacrifice riders cost in board: the source
## itself for "Sacrifice this", the cheapest legal body for "Sacrifice a
## <desc>", both on [method _own_value]'s scale. Zero for an ability with
## no such rider, which is nearly all of them.
func _black_symbol_price(game: MtgGame, cost: ManaCost) -> float:
	var needed: int = game.BLACK_SYMBOL_COST.amount(game, cost)
	if needed == 0: return 0.0
	var prices: Array[float] = []
	for i in game.BLACK_SYMBOL_COST.swamps(game, pid): prices.append(_own_value(game, i))
	if prices.size() < needed: return INF
	prices.sort()
	var total := 0.0
	for n in needed: total += prices[n]
	return total

func _sacrifice_price(game: MtgGame, inst: CardInstance,
		ability: ActivatedAbility, targets: Array = []) -> float:
	var price := _black_symbol_price(game, ability.cost)
	if not ability.object_costs.is_empty(): price += ALLIANCES_TACTICS.object_price(game, self, inst, ability.object_costs)
	if ability.sacrifice_cost:
		price += _own_value(game, inst, true)
	# "Return this permanent to its owner's hand" (Pack 8): the tempo of
	# casting it again — what a returned nonland permanent costs anywhere.
	if ability.return_cost:
		price += maxf(1.0, inst.data.cost.mana_value() * 0.75)
	# THE ONE PICK (campaign 2026-12-18, [member AiProfile.picks_outlet_fodder]):
	# the bodies the picker eats, at the picker's prices (outlet_picks.gd).
	if ability.sacrifice_filter.is_valid() and profile.picks_outlet_fodder:
		price += OUTLET_PICKS.price(game, self, inst, ability, targets)
	elif ability.sacrifice_filter.is_valid():
		var prices: Array[float] = []
		for body in game.players[pid].battlefield:
			if (body != inst or ability.sacrifice_may_be_source) and ability.sacrifice_filter.call(body):
				prices.append(_own_value(game, body))
		prices.sort()
		if prices.size() < ability.sacrifice_count:
			return INF
		for i in ability.sacrifice_count:
			price += prices[i]
	if ability.tap_permanent_count > 0:
		price += ability.tap_permanent_count * 0.75
	return price


## The reaper's price for a point of our own life: cheap at 20, dear
## under 8. What an ability's recoil (Orcish Artillery) and the life its
## taps cost (City of Brass) are both charged at.
func _life_price(life: int) -> float:
	return 0.5 if life > 12 else (1.0 if life > 6 else 2.0)


## What to hold down with a tap ability: their best untapped creature,
## else their best mana artifact (a Sol Ring at their upkeep costs them the
## turn's spare mana).
func _best_tap_victim(game: MtgGame, source: CardInstance, spec: TargetSpec) -> CardInstance:
	var best: CardInstance = null
	var best_value := 0.0
	for inst in game.players[game.opponent_of(pid)].battlefield:
		if inst.tapped or inst.is_land():
			continue
		if not spec.is_legal(game, TargetRef.card(inst), source):
			continue
		var value := 0.0
		if inst.is_creature():
			value = Evaluator.permanent_value(inst, profile)
		elif not inst.cur_mana_abilities.is_empty():
			value = 0.5
		if value > best_value:
			best = inst
			best_value = value
	return best


func _spec_allows_player(spec: TargetSpec, game: MtgGame, source: CardInstance,
		player_id: int) -> bool:
	return spec.is_legal(game, TargetRef.player(player_id), source)


## Do we have a creature that could attack this turn?
func _has_attackers(game: MtgGame) -> bool:
	var defender := game.opponent_of(pid)
	for inst in game.players[pid].battlefield:
		if inst.is_creature() and inst.cur_power > 0 \
				and CombatState.attack_illegality(game, inst, defender) == "":
			return true
	return false


## Net worth of resolving a sweeper right now at X = [param x_value] —
## what dies on their side minus what dies on ours, life included for the
## Earthquake shapes, with a lethal sweep priced like any other lethal and
## a suicidal one refused. The board wipe in a creature deck's own hand
## (White Knights' Wrath of God) is the case this exists for: it used to be
## cast the turn it was affordable, whatever was on the table.
##
## Under [member AiProfile.times_sweeps] the sum also carries THE RELIEF
## ([method _sweep_relief], the damage the sweep keeps off our life), so
## a control deck's own engines no longer price the board that is killing
## it as one not worth sweeping. The sweeper's own body, when it is a
## permanent (a Nevinyrral's Disk), COUNTS as a loss: the first cut of
## this left it out as "the activation's price" and the measurement
## showed the Disk going off at twenty life to kill a lone 3/3
## (2026-09-08, THE DECK, THIRD PASS).
##
## Under [member AiProfile.levels_boards] a sweep whose every kill is a
## LAND is read as the leveller it is — [method _land_sweep] for the two
## readings and why they belong to that knob.
##
## [param source], when given, is the sweeper card itself: with [member
## AiProfile.forecasts_tactics] a damage sweep's kill is then asked of
## [method MtgGame.predict_damage] wherever the table can change it
## (Pack 8, 2026-10-03 — protection, a prevention shield, a damage
## replacement; mirage_tactics.gd `damage_is_shaped`), and the sweep's
## SCOPE — Simoon's "each creature target opponent controls" — is read
## off its spec (`sweep_scope`).
func _sweep_value(game: MtgGame, effect: EffectBase, x_value: int,
		source: CardInstance = null) -> float:
	var me := game.players[pid]
	var them := game.players[game.opponent_of(pid)]
	var swing := 0.0
	var n := 0   # a DamageAllEffect's amount; unused by a DestroyAllEffect
	if effect is DamageAllEffect:
		n = x_value if effect.use_x else effect.amount
		if n <= 0:
			return 0.0
	elif not (effect is DestroyAllEffect):
		return 0.0
	var scope := MIRAGE_TACTICS.sweep_scope(game, effect, pid) \
		if profile.forecasts_tactics else -1
	var levels_lands := profile.levels_boards and _land_sweep(game, effect, n)
	# THE SHIELD THE SWEEP GRANTS (the Mirage bug pass, 2026-10-04,
	# forecasts_tactics): while Torrent of Lava is on the stack each
	# creature has "{T}: Prevent the next 1 damage ... by Torrent of Lava"
	# (CR 611.3), and every creature that can pay the {T} takes that much
	# less — the X that only matched their toughness killed nothing.
	var shield := 0
	if source != null and profile.forecasts_tactics and effect is DamageAllEffect:
		shield = MIRAGE_TACTICS.granted_tap_shield(source)
	for inst in game.all_battlefield():
		var hit := n
		if shield > 0 and MIRAGE_TACTICS.can_tap_now(inst):
			hit = maxi(n - shield, 0)
		if not _sweep_kills(effect, inst, hit, scope):
			continue
		if source != null and profile.forecasts_tactics and effect is DamageAllEffect \
				and inst.is_creature() and MIRAGE_TACTICS.damage_is_shaped(game, inst) \
				and not bool(game.predict_damage(source, TargetRef.card(inst), hit,
					false, 1, pid)["dies"]):
			continue   # the damage it would actually deal does not kill
		var worth := _land_worth(game, inst) if levels_lands \
			else Evaluator.permanent_value(inst, profile)
		swing += -worth if inst.controller_id == pid else worth
	swing += _empty_board_toll(game, effect, n, scope)   # campaign fix-ai-c (Pestilence)
	swing *= Evaluator.W_BOARD
	# THE DROUGHT IS WON BY WHOEVER STILL HAS A CLOCK (2026-09-10,
	# AiProfile.levels_boards). An all-lands sweep kills nothing on the
	# table, so both boards go on hitting each other with no mana to
	# answer with, and whatever theirs gets through ours does not is a
	# toll the sweep hands them — charged at the reaper's rate ([method
	# _life_price]), the same currency the relief credits damage in, and
	# for one turn of it, because how many turns a drought lasts is the
	# horizon this engine does not have (docs/ai-difficulty.md §5). So a
	# Serra Angel across the table is four points of price against the
	# land swing and two Grizzly Bears are one, which is the difference
	# between a blunder and a close call.
	if levels_lands:
		var toll := _drought_clock(game, them.id) - _drought_clock(game, me.id)
		if toll > 0:
			swing -= float(toll) * _life_price(me.life)
	if effect is DamageAllEffect and effect.hit_players:
		if n >= me.life:
			return -LETHAL_WORTH   # never
		if n >= _life_to_deal(game, them.id):
			return LETHAL_WORTH
		swing += n * Evaluator.W_LIFE           # their life
		# Our life is dearer the lower we are.
		var life_price := 1.0 if me.life - n > 10 else 2.0
		swing -= n * life_price
	if profile.times_sweeps:
		swing += _sweep_relief(game, effect, n, scope)
	return swing


## Would [param effect] (a DestroyAllEffect, or a DamageAllEffect dealing
## [param n]) kill [param inst] as it stands? The one death rule
## [method _sweep_value] and [method _sweep_relief] share. [param scope]
## is the one seat a targeted sweep reaches (-1 every seat; see
## mirage_tactics.gd `sweep_scope`).
func _sweep_kills(effect: EffectBase, inst: CardInstance, n: int, scope := -1) -> bool:
	if scope >= 0 and inst.controller_id != scope:
		return false
	if effect is DestroyAllEffect:
		var hit: bool = effect.filter.call(inst) if effect.filter.is_valid() \
			else inst.is_creature()
		if not hit or inst.cur_indestructible:
			return false
		if effect.can_regenerate and inst.regeneration_shields > 0:
			return false
		return true
	if effect is DamageAllEffect:
		if not inst.is_creature():
			return false
		if effect.creature_filter.is_valid() and not effect.creature_filter.call(inst):
			return false
		return inst.damage + n >= inst.cur_toughness
	return false


## THE LAND SWEEP (2026-09-10, AiProfile.levels_boards): is [param effect]
## a sweeper that takes LANDS AND NOTHING ELSE off this board?
##
## Read off the board rather than off a name: every permanent the sweep
## would kill is a land, and it would kill at least one. Armageddon is the
## card that asks it in this pool's shipped decks (four in Armies of
## Light, in High Priest, in Sainted One); the one-sided land sweepers —
## Flashfires, Tsunami, Acid Rain — answer it the same way and are
## sideboard cards in every list that holds them. A Wrath, an Earthquake
## or a Nevinyrral's Disk fails at the first non-land it kills, and a Disk
## on a board of nothing but lands kills nothing at all, so neither reads
## as one.
##
## WHY IT BELONGS TO THE LEVELLER and not to a knob of its own: [member
## AiProfile.levels_boards] is "price a spell that levels both sides by
## what each side would lose", and an all-lands sweep is that sentence
## with only the land clause — the same reading [method _level_value]
## already makes about a Balance's lands, made in the sweeper's own
## function because that is where an all-lands sweeper is priced. Two
## knobs for one idea would be the second difficulty concept
## docs/ai-difficulty.md §1 forbids.
##
## [forge] The shape of the rule is `DestroyAllAi.java:146-163` (commit
## `b09a3d3f`, docs/forge/casting.md §3.3): an all-lands branch, a
## creature comparison and a land-value comparison. Neither of its numbers
## is taken — the creature comparison is a CLOCK here (see [method
## _drought_clock], which is why), and its land test is the swing itself
## once the lands are priced by [method Evaluator.land_value]. Its third
## clause, a Crucible of Worlds, names a card this pool does not have.
func _land_sweep(game: MtgGame, effect: EffectBase, n: int) -> bool:
	var any := false
	for inst in game.all_battlefield():
		if not _sweep_kills(effect, inst, n):
			continue
		if not inst.is_land():
			return false
		any = true
	return any


## THE CLOCK a land sweep would leave [param of_pid] holding: the damage
## their board puts through the other's best blocks, [method
## _damage_through_blocks] — the same reading [method _sweep_relief] asks
## their next attack with, so the two agree about what a board does.
##
## WHY A CLOCK AND NOT A SUM. The first cut of this test compared the two
## sides on [method Evaluator.permanent_value] (Forge's own
## `evaluateCreatureList` comparison) and MEASURED WORSE where it mattered
## most: that scale is power plus toughness, so an Ironroot Treefolk
## outweighs two Savannah Lions and a white weenie deck reads as behind
## against the wall that cannot catch it. Armies of Light vs Big Green
## lost 15 of the 17 games that turned on it. What decides a game with no
## mana in it is not what the boards are WORTH but what they get THROUGH.
##
## Two things are deliberately not asked. A creature that has not shed its
## summoning sickness still counts: the drought lasts turns, not one step.
## And "can't attack unless defending player controls a <type>" is not
## read, because a sweep that takes every land takes that land too.
func _drought_clock(game: MtgGame, of_pid: int) -> int:
	var against := game.opponent_of(of_pid)
	var attackers: Array[CardInstance] = []
	for inst in game.players[of_pid].battlefield:
		if not inst.is_creature() or inst.cur_power <= 0:
			continue
		if inst.has_keyword(Mtg.Keyword.DEFENDER) or inst.cur_cant_attack:
			continue
		attackers.append(inst)
	var blockers: Array[CardInstance] = []
	for inst in game.players[against].battlefield:
		if inst.is_creature():
			blockers.append(inst)
	return _damage_through_blocks(game, attackers, blockers, against)


## THE RELIEF (2026-09-08, AiProfile.times_sweeps): what the sweep keeps
## off our life, on the Evaluator's scale. Their attack is read twice
## through [method _damage_through_blocks] — the same one-blocker-per-
## attacker maths the attack code prices its own swings by — once with
## the board as it stands and once with what the sweep leaves, and the
## difference is charged at the reaper's rate ([method _life_price]:
## half a point a life at twenty, two under seven). When the attack as
## it stands is lethal and the sweep's remainder is not, the sweep is
## the out and worth [constant LETHAL_WORTH], the way every other lethal
## is priced. The attack is the DECLARED one when we are in their combat
## with the damage still to come (the attackers named, our untapped
## bodies the blockers, or only the unblocked ones once blocks are in),
## and otherwise the next-turn model the crack-back read uses: every
## creature of theirs that could attack ([method _could_attack_next_turn]
## — Defender, "can't attack" and our Moat honoured), our untapped
## creatures the blockers. A Fog already cast leaves nothing to relieve.
##
## The next-turn model honours THE APPETITE ([method _upkeep_meals]): a
## creature of theirs an Abyss takes at their upkeep never attacks, on
## the board as it stands and on what the sweep leaves of it alike — a
## Disk that takes the Abyss with the board takes its appetite too. The
## first cut of this read the board without it and fired a Disk at one
## life into a lone Llanowar Elves our own Abyss was about to eat, losing
## two Tomes, two Scepters and the mana that went with them.
func _sweep_relief(game: MtgGame, effect: EffectBase, n: int, scope := -1) -> float:
	var me := game.players[pid]
	var them := game.players[game.opponent_of(pid)]
	var attackers: Array[CardInstance] = []
	var survivors: Array[CardInstance] = []
	var blockers: Array[CardInstance] = []
	var left: Array[CardInstance] = []
	var declared := game.active_player != pid and not game.combat.attackers.is_empty() \
		and game.current_step() <= Mtg.Step.DECLARE_BLOCKERS
	if declared:
		if game.combat_damage_prevented:
			return 0.0
		var blocks_in := game.current_step() == Mtg.Step.DECLARE_BLOCKERS \
			and not game.awaiting_blockers
		for attacker_id in game.combat.attackers:
			var attacker := game.find_instance(attacker_id)
			if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD \
					or attacker.cur_power <= 0:
				continue
			if blocks_in and game.combat.was_blocked(game.combat.band_of(attacker_id)):
				continue   # a blocked attacker lands nothing on us (trample aside)
			attackers.append(attacker)
			if not _sweep_kills(effect, attacker, n, scope):
				survivors.append(attacker)
		if not blocks_in:
			for inst in me.battlefield:
				if inst.is_creature() and not inst.tapped:
					blockers.append(inst)
					if not _sweep_kills(effect, inst, n, scope):
						left.append(inst)
	else:
		var board := game.all_battlefield()
		var remains: Array[CardInstance] = []
		for inst in board:
			if not _sweep_kills(effect, inst, n, scope):
				remains.append(inst)
		var eaten := _upkeep_meals(game, them.id, board)
		var eaten_after := _upkeep_meals(game, them.id, remains)
		# THE STATICS THE SWEEP REMOVES (2026-09-10, AiProfile.times_sweeps):
		# the ground a Moat holds is ground the sweep that takes the Moat
		# hands back. See [method _ground_the_sweep_opens].
		var freed := _ground_the_sweep_opens(game, effect, n)
		for inst in them.battlefield:
			if inst.cur_power <= 0:
				continue
			var attacks_now := _could_attack_next_turn(game, inst)
			if attacks_now and not eaten.has(inst):
				attackers.append(inst)
			if not remains.has(inst) or eaten_after.has(inst):
				continue
			if attacks_now or freed.has(inst):
				survivors.append(inst)
		for inst in me.battlefield:
			if inst.is_creature() and not inst.tapped:
				blockers.append(inst)
				if not _sweep_kills(effect, inst, n, scope):
					left.append(inst)
	if attackers.is_empty():
		return 0.0
	var before := _damage_through_blocks(game, attackers, blockers, pid)
	var after := _damage_through_blocks(game, survivors, left, pid)
	var relief := before - after
	if relief <= 0:
		return 0.0
	var value := relief * _life_price(me.life)
	if before >= me.life and after < me.life:
		value += LETHAL_WORTH   # the sweep is the out
	return value


## THE GROUND THE SWEEP OPENS (2026-09-10, [member
## AiProfile.times_sweeps]): the creatures of theirs that survive
## [param effect] and could attack us once the STATICS the sweep itself
## takes off the table are gone.
##
## WHAT WAS WRONG. [method _sweep_relief] builds its "after" board out of
## the sweep's survivors and then asks [method _could_attack_next_turn]
## of them — a question answered off [member CardInstance.cur_cant_attack],
## which is the board as it stands, Moat and all. So a Moat of ours went
## on holding the ground in a reading of the very board the sweep had
## just destroyed the Moat on. Probed at HEAD: at two life, with a Moat
## and a Nevinyrral's Disk of ours against a Serra Angel and a
## regenerating 2/2 of theirs, [method _sweep_relief] answered
## 1008.00 — the four the Angel deals priced as lethal, plus
## [constant LETHAL_WORTH] for a sweep that "is the out" — while the 2/2
## the Disk does not kill (the Disk lets a creature regenerate: its
## printed line carries no clause against it) walks in for two the moment
## the Moat is gone, and the seat dies anyway.
##
## HOW IT IS ASKED WITHOUT REPLAYING THE GAME. Nothing can say which
## permanent grounds which creature without running the statics again,
## and this is called inside a per-X loop. What CAN be said exactly is
## the case that matters: [member CardInstance.cur_cant_attack] is set by
## a static and by nothing else, so a creature carrying it is grounded by
## some permanent on the table — and if the sweep takes EVERY permanent
## that carries a static ([method MtgGame.battlefield_with_statics]),
## there is nothing left that could be grounding it. A permanent's own
## static is not what grounds it (Moat is symmetric, the Evil Eye and the
## Akron Legionnaire ground everything BUT themselves), so the creature
## being asked about is not counted against itself.
##
## Where a static source survives, the old reading stands: that is the
## conservative direction — the sweep looks no better than it did — and
## the one thing this must never do is talk a seat into a sweep. The two
## readings it does NOT make are named rather than hidden: a floating
## static whose source has already left the battlefield, and the other
## faces of the same question — an anthem the sweep takes, a keyword an
## aura granted — which want a real recalculation of the layers and are
## left open in docs/ai-difficulty.md §5.
func _ground_the_sweep_opens(game: MtgGame, effect: EffectBase,
		n: int) -> Array[CardInstance]:
	var freed: Array[CardInstance] = []
	var standing: Array[CardInstance] = []
	for src in game.battlefield_with_statics():
		if not _sweep_kills(effect, src, n):
			standing.append(src)
	if standing.size() > 1:
		return freed   # something that could be grounding them is still there
	for inst in game.players[game.opponent_of(pid)].battlefield:
		if not inst.is_creature() or inst.cur_power <= 0 or not inst.cur_cant_attack:
			continue
		if inst.has_keyword(Mtg.Keyword.DEFENDER) or _sweep_kills(effect, inst, n):
			continue
		if standing.size() == 1 and standing[0] != inst:
			continue
		var needs := inst.data.attack_needs_defender_land
		if needs != "" and not CombatState._controls_land_of_type(game, pid, needs):
			continue
		freed.append(inst)
	return freed


## THE SWEEP THAT WAITS FOR THE COMBAT IT ANSWERS (2026-09-10, [member
## AiProfile.times_sweeps]).
##
## WHAT WAS WRONG. The knob's own sentence is that a sweeper this seat can
## ACTIVATE is offered in the opponent's combat, with the attackers
## declared and the damage still to come — the Disk as a Fog. But that
## offering was only ever an ADDITION: our own main phase went on offering
## the same activation at its own bar, and [method _sweep_value] carries
## the relief of an attack that has not happened, so a Disk worth firing
## in our main phase still fired there. Probed at HEAD: a Disk and two
## Jayemdae Tomes of ours against three Grizzly Bears, nothing else on the
## table — `activated Nevinyrral's Disk` in our own first main phase, both
## Tomes in the graveyard, on a turn where waiting costs nothing at all.
## Everything the Disk would kill now it kills in their combat too, plus
## whatever their own main phase puts on the table in between, and there
## it is priced against a declared attack instead of a guessed one.
##
## THE RELIEF READ ONE PHASE EARLIER is what decides it, and it is also
## what bounds it: the sweeper waits only while a creature of theirs COULD
## attack us next turn ([method _could_attack_next_turn], the reading
## [method _sweep_relief] models their swing with). A board that cannot
## attack is a board whose combat never comes — there is no
## [method _defensive_combat_response] without attackers — so a sweeper
## deferred against one would be waiting on a moment that is never
## offered. Under our own Moat, with three Craw Wurms across the table,
## that is the right answer for the opposite reason: the ground is
## already held, the wait would be a wait for a combat the Moat itself
## has refused, so the Disk goes off in the main phase or not at all.
##
## IT IS THE SAME REFUSAL AT THEIR UPKEEP, and the first cut of this
## learned it from a probe rather than from the design: deferred out of
## our own main phase, the Disk simply went off at [constant
## Moment.UPKEEP] instead — one step earlier than their draw, before they
## had cast a card, with the attack still unguessed. Their upkeep is one
## phase EARLIER than their combat, not later, so the same wait applies
## there. Their END step is not deferred, because by then their combat
## has been and gone and every point of open mana is about to be lost —
## which is what [constant Moment.SINK] is for, and which is also why no
## deferred sweeper can be stranded: a combat that never came still ends
## in a mana sink that will fire it.
##
## Two more things end the wait, and neither is a constant of its own: a
## sweep that WINS ([constant LETHAL_WORTH] — an Earthquake that reaches
## their last life) is never deferred, and neither is an ability whose
## printed timing rider means their combat is not a moment it may be
## activated at. What is NOT read is their hand: a Disenchant on the
## deferred Disk is the price of the wait, and this seat does not look at
## hands (docs/forge/README.md, "what is not to be copied").
##
## [forge] Forge has no equivalent and the difference is structural:
## `DestroyAllAi`/`DamageAllAi` are asked at every priority its
## `chooseSpellAbilityToPlay` runs at (docs/forge/casting.md §1.1, §3.3),
## so its sweeper is offered in the opponent's combat by the shape of the
## loop rather than by a decision. Ours is asked at named moments
## ([enum Moment]), which is what makes the moment a thing that has to be
## chosen — and chosen here.
func _defers_sweep(game: MtgGame, inst: CardInstance, ability: ActivatedAbility,
		effect: EffectBase, moment: int) -> bool:
	if not profile.times_sweeps or game.combat_damage_prevented:
		return false
	if moment != Moment.MAIN and moment != Moment.UPKEEP:
		return false
	if moment == Moment.MAIN and game.active_player != pid:
		return false
	# A rider that names a turn or a step may not admit their combat.
	if ability.turn_restriction != 0 or ability.only_during_step >= 0 \
			or ability.only_before_step >= 0:
		return false
	if inst.data.is_modal():
		return false
	if _sweep_value(game, effect, 0) >= LETHAL_WORTH:
		return false
	for other in game.players[game.opponent_of(pid)].battlefield:
		if other.cur_power > 0 and _could_attack_next_turn(game, other):
			return true
	return false



## THE APPETITE (2026-09-08, AiProfile.times_sweeps): the creatures
## [param who]'s next upkeep takes from them before they can attack — one
## per permanent whose trigger declares
## [member TriggeredAbility.kills_each_upkeep] (The Abyss, whoever
## controls it), the least valuable legal one each time, the choice being
## theirs ([member AiProfile.feeds_worst] is what they answer with; a
## human is assumed no more generous). [param alive] is the board the
## count is made on: the battlefield as it stands, or what a sweep leaves
## of it, so a sweep that kills the feeder kills its appetite.
func _upkeep_meals(game: MtgGame, who: int,
		alive: Array[CardInstance]) -> Array[CardInstance]:
	var eaten: Array[CardInstance] = []
	for feeder in alive:
		for ability in feeder.cur_triggered_abilities:
			var spec: TargetSpec = ability.kills_each_upkeep
			if spec == null:
				continue
			var meal: CardInstance = null
			for inst in alive:
				if inst.controller_id != who or eaten.has(inst):
					continue
				if not spec.is_legal(game, TargetRef.card(inst), feeder):
					continue
				if meal == null or Evaluator.permanent_value(inst, profile) \
						< Evaluator.permanent_value(meal, profile):
					meal = inst
			if meal != null:
				eaten.append(meal)
	# --- Campaign fix-ai-c (w6-13): THE LEAST-POWER APPETITE ---
	# A feeder of [param who]'s whose upkeep destroys "the creature with
	# the least power" (Drop of Honey) eats from the WHOLE table, ties the
	# other side's ([method _least_power_meal]); a meal of who's is one of
	# the creatures their upkeep takes from them. forecasts_tactics.
	if profile.forecasts_tactics:
		for feeder in alive:
			if feeder.controller_id != who \
					or not _destroys_least_power(feeder.cur_triggered_abilities):
				continue
			var least := _least_power_meal(alive, who, eaten)
			if least != null and least.controller_id == who:
				eaten.append(least)
	return eaten


## THE ABYSS AS AN ANSWER (2026-09-08, [member AiProfile.trusts_abyss]):
## would [param card], resolved onto [param who]'s battlefield as
## printed, be the NEXT MEAL of a feeder on the table — a permanent
## whose upkeep trigger declares an appetite ([member
## TriggeredAbility.kills_each_upkeep]) that the body satisfies, with no
## legal creature of theirs worth less to be fed first? The card is
## still on the stack, so the spec's zone check cannot be asked; its
## own filter (nonartifact, for the Abyss) and printed protection are.
## The meal is the least valuable legal creature, the same reading
## [method _upkeep_meals] makes of a board.
func _is_next_meal(game: MtgGame, card: CardInstance, who: int) -> bool:
	var worth := Evaluator.permanent_value(card, profile)
	for feeder in game.all_battlefield():
		for ability in feeder.cur_triggered_abilities:
			var spec: TargetSpec = ability.kills_each_upkeep
			if spec == null:
				continue
			if spec.filter.is_valid() and not spec.filter.call(card):
				continue
			if (card.cur_protection & feeder.cur_colors) != 0:
				continue
			var sheltered := false
			for inst in game.players[who].battlefield:
				if not spec.is_legal(game, TargetRef.card(inst), feeder):
					continue
				# THE TWIN (2026-09-10): a creature already on the table
				# that is worth NO MORE than the newcomer shelters it just
				# as surely as a cheaper one does — the feeder takes one
				# body a turn, so a second Sengir Vampire beside the first
				# leaves a Sengir Vampire standing whichever of the two is
				# eaten. The test was `<`, so the pilot read the newcomer
				# as the next meal, kept its Counterspell, and the pair
				# traded one copy for nothing (reproduced 2026-09-10:
				# `_is_next_meal(second Sengir) = true`).
				if Evaluator.permanent_value(inst, profile) <= worth:
					sheltered = true
					break
			if not sheltered:
				return true
	return false


## THE SHELTER CAST (2026-09-10, [member AiProfile.trusts_abyss]): what
## letting [param card] resolve onto [param who]'s battlefield would SAVE
## from the feeder's next meal, on the Evaluator's scale — 0.0 when it
## saves nothing.
##
## [method _is_next_meal] reads the table as it stands, and the table does
## not stand still. The counter is kept because The Abyss will eat their
## Serra Angel at their upkeep; they then cast a Mesa Pegasus, which is
## cheaper, and the Abyss eats THAT instead — one Counterspell saved, one
## Serra Angel on the table, which is the trade the knob was built to
## avoid (reproduced 2026-09-10: the meal goes from `Serra Angel(10.0)`
## to `Mesa Pegasus(3.8)` the moment the one-drop lands, and the Pegasus's
## own printed worth of 3.8 is below [member AiProfile.counter_threshold],
## so [method _try_counter] returned before it ever asked about the
## Abyss).
##
## THE READING IS THE "AFTER" BOARD, ASKED ONCE MORE. The meal a feeder
## takes today is the cheapest legal creature of theirs ([method
## _upkeep_meals]'s own rule, and the choice is theirs — [member
## AiProfile.feeds_worst] is what they answer with). A newcomer worth less
## than that displaces it, and what the displacement buys them is exactly
## the difference: the dear body lives, the cheap one dies in its place.
## That number is what the spell is worth countering for, and it is
## nothing whatever to do with what the spell is worth on the board — a
## Mesa Pegasus that saves a Serra Angel is a Serra Angel.
##
## ONE FEEDER AT A TIME, taking the largest displacement. Two feeders
## would each take a meal and the second one's is a board this reader
## would have to simulate; the pool has one card of the shape and the
## honest single-feeder number is the one that can be read off the table.
func _shelter_swing(game: MtgGame, card: CardInstance, who: int) -> float:
	var worth := Evaluator.permanent_value(card, profile)
	var best := 0.0
	for feeder in game.all_battlefield():
		for ability in feeder.cur_triggered_abilities:
			var spec: TargetSpec = ability.kills_each_upkeep
			if spec == null:
				continue
			# The card is on the stack, so the spec's zone check cannot be
			# asked; its own filter and printed protection are — the same
			# reading [method _is_next_meal] makes of a spell.
			if spec.filter.is_valid() and not spec.filter.call(card):
				continue
			if (card.cur_protection & feeder.cur_colors) != 0:
				continue
			var meal: CardInstance = null
			for inst in game.players[who].battlefield:
				if not spec.is_legal(game, TargetRef.card(inst), feeder):
					continue
				if meal == null or Evaluator.permanent_value(inst, profile) \
						< Evaluator.permanent_value(meal, profile):
					meal = inst
			if meal == null:
				continue
			var saved := Evaluator.permanent_value(meal, profile)
			if worth < saved:
				best = maxf(best, saved - worth)
	return best


## What a leveller (Balance: [member EffectIntent.levels]) would move,
## on the Evaluator's scale — theirs counting for us, ours against. Each
## pass measures the fewest across the two seats and every card over it
## goes: a land at what one more is worth to the player left with the
## fewest ([method Evaluator.land_value]'s curve, W_LANDS), a card in
## hand at the pilot's own [member AiProfile.w_hand] (the sweep of
## 2026-09-10 moves this reading with [method Evaluator.position_score]'s,
## so that one number is being measured and not two), a creature at its
## permanent value times W_BOARD. The
## choices being each player's own, the CHEAPEST creatures are the ones
## assumed to go (the order the card's own default takes,
## BalanceEffect._cheapest_first), and the leveller itself is on the
## stack by the time the hands are counted (CR 601.2a).
func _level_value(game: MtgGame, source: CardInstance) -> float:
	var me := game.players[pid]
	var them := game.players[game.opponent_of(pid)]
	var swing := 0.0
	# Lands.
	var my_lands := 0
	var their_lands := 0
	for inst in me.battlefield:
		if inst.is_land():
			my_lands += 1
	for inst in them.battlefield:
		if inst.is_land():
			their_lands += 1
	var fewest := mini(my_lands, their_lands)
	var land_price := Evaluator.W_LANDS * (1.0 + 3.0 / float(maxi(fewest, 1)))
	swing += float(their_lands - fewest) * land_price
	swing -= float(my_lands - fewest) * land_price
	# Hands.
	var my_hand := me.hand.size() - (1 if source.zone == Mtg.Zone.HAND else 0)
	var their_hand := them.hand.size()
	fewest = mini(my_hand, their_hand)
	swing += float(their_hand - fewest) * profile.w_hand
	swing -= float(my_hand - fewest) * profile.w_hand
	# Creatures: each side gives up its cheapest, however big the rest.
	var mine: Array[float] = []
	var theirs: Array[float] = []
	for inst in me.battlefield:
		if inst.is_creature():
			mine.append(Evaluator.permanent_value(inst, profile))
	for inst in them.battlefield:
		if inst.is_creature():
			theirs.append(Evaluator.permanent_value(inst, profile))
	mine.sort()
	theirs.sort()
	fewest = mini(mine.size(), theirs.size())
	for i in theirs.size() - fewest:
		swing += theirs[i] * Evaluator.W_BOARD
	for i in mine.size() - fewest:
		swing -= mine[i] * Evaluator.W_BOARD
	return swing


func _board_value(game: MtgGame, of_pid: int) -> float:
	var total := 0.0
	for inst in game.players[of_pid].battlefield:
		if not inst.is_land():
			total += Evaluator.permanent_value(inst, profile)
	return total


func _holding_counter(game: MtgGame) -> bool:
	for inst in game.players[pid].hand:
		if _has_effect(inst.data, "CounterEffect"):
			return true
	return false


## Untapped blue-capable sources that a candidate tap plan would leave us.
func _blue_after_plan(game: MtgGame, plan: Array) -> int:
	var planned_ids: Array[int] = []
	for step in plan:
		if step[0] != null:
			planned_ids.append(step[0].id)
	var blue := 0
	for inst in game.players[pid].battlefield:
		if inst.tapped or planned_ids.has(inst.id):
			continue
		# LIVE abilities (cur_mana_abilities), as the planner reads them: a
		# Blood Mooned Island makes {R}, whatever its printed list says.
		for ability in inst.cur_mana_abilities:
			if ability.produces[0][0] == Mtg.ManaColor.U:
				blue += 1
				break
	return blue


## Worth of resolving this cast right now: base card value; X spells scale
## with the X actually paid; removal pointed at an enemy adds a share of
## the victim's worth (a Terror on a Serra outranks a fresh Gray Ogre).
##
## THE STING ON THE END OF A PUNISHER'S REMOVAL ([member
## EffectIntent.damage_to_target_controller]) is priced on BOTH sides of
## the table since 2026-09-10, under the same knob that read the first
## half of it ([member AiProfile.prices_liabilities]). The field was born
## with that knob and only its own-side half was charged — the price we
## pay to relieve ourselves of a liability — so the sentence the reader
## could say was half a sentence: a Detonate that costs us X to our own
## face gained the same X against theirs for nothing. Two things follow
## from finishing it, and the second is the one a table sees: their life
## is priced on the AI's own clock ([method _face_damage_value], the
## currency every point of combat damage to a face is already read in),
## and a sting that is LETHAL is worth [constant LETHAL_WORTH] like every
## other lethal line in this file — a Detonate on their Nevinyrral's Disk
## with the opponent at four is a kill the pilot could not see.
func _cast_value(game: MtgGame, inst: CardInstance, targets: Array, x_value: int) -> float:
	# LIFE GAIN IS WORTH WHAT IT IS NEEDED FOR (campaign 2026-10-12 f-aiA,
	# b5-6, forecasts_tactics): a spell that only gains us life is priced
	# at the life it gains ([method _life_gain_worth]), not at its printed
	# worth or X x 1.5 — Stream of Life went for one life at twenty.
	if profile.forecasts_tactics:
		var gain := _own_life_gain(inst.data.spell_effects, targets, x_value)
		if gain >= 0:
			return _life_gain_worth(game, gain) + _vise_relief(game, inst)
		var recall := _player_artifact_bounce_worth(game, inst, targets)
		if not is_nan(recall):
			return recall
		var roll := _random_reanimation_worth(game, inst)
		if not is_nan(roll):
			return roll
	var value := _card_value(inst.data)
	if inst.data.cost.has_x:
		value = maxf(value, float(x_value) * 1.5)
	# THE SQUEEZE (2026-09-10, [member AiProfile.minds_the_vise]): a card
	# played is a point the Black Vise across the table no longer deals at
	# our upkeep — and, under a Rack, a point it starts dealing. 0.0 with
	# no such permanent on the table, which is every board this pilot
	# played before the knob existed.
	value += _vise_relief(game, inst)
	# ...and the lands it taps are lands a Power Surge does not count
	# (player report 2, 2026-11-26; own_goal.gd, "the idle lands").
	value += OWN_GOAL.cast_relief(game, self, inst)   # ...and a hand reward of ours (2026-11-27)
	var intent: EffectIntent = null
	for t in targets:
		if t is TargetRef and not t.is_player:
			var victim := game.find_instance(t.instance_id)
			if victim == null:
				continue
			if victim.controller_id != pid:
				value += (AiContextValue.of(game, victim, profile) if victim.is_creature() \
					else Evaluator.permanent_value(victim, profile)
						+ LIFE_FLOORS.worth(game, victim, profile)) * 0.5
				# ONE OF THEIRS, and the sting it carries (2026-09-10).
				if not profile.prices_liabilities:
					continue
				if intent == null:
					intent = _intent_of(inst)
				var theirs := _controller_sting(intent, x_value)
				if theirs <= 0:
					continue
				if theirs >= _life_to_deal(game, victim.controller_id):
					return LETHAL_WORTH
				value += _face_damage_value(game, theirs, victim.controller_id)
				continue
			# ONE OF OUR OWN (2026-09-09, AiProfile.prices_liabilities).
			# Until this landed, [method _extra_targets]'s note was
			# literally true: an own-side victim was charged NOTHING, the
			# picker being the only gate. It is charged now — and CREDITED
			# when it is a liability, on the same half-share an enemy
			# victim is credited at, so a Detonate on our own dead Mana
			# Vault is worth what the Vault was costing us and no more.
			if not profile.prices_liabilities:
				continue
			value += maxf(-_own_value(game, victim), 0.0) * 0.5
			# ...and the sting the card puts on its own target's
			# controller is OURS to pay when the target is ours (Detonate's
			# X, [member EffectIntent.damage_to_target_controller]),
			# charged at the reaper's rate like every other self-damage.
			if intent == null:
				intent = _intent_of(inst)
			var sting := _controller_sting(intent, x_value)
			if sting > 0:
				value -= float(sting) * _life_price(game.players[pid].life)
	# A LIFE LOSS AT THEIR FACE (Pack 8, 2026-10-03, forecasts_tactics) is
	# priced the way a burn at it is: the game when it is lethal.
	if profile.forecasts_tactics:
		for t in targets:
			if not (t is TargetRef) or not t.is_player or t.player_id == pid:
				continue
			if intent == null:
				intent = _intent_of(inst)
			if intent.life_loss <= 0:
				break
			if intent.life_loss >= game.players[t.player_id].life:
				return LETHAL_WORTH
			value += _face_damage_value(game, intent.life_loss, t.player_id)
	return value


## "RETURN ALL ARTIFACTS TARGET PLAYER OWNS TO THEIR HAND" (Hurkyl's
## Recall, `player_artifact_bounce`; the owner's report of 2026-11-06,
## forecasts_tactics): worth the artifacts it sends home, half each one's
## worth on the table as a bounce is, credited for the ones we do not
## control and charged for the ones we do — so with nothing of theirs to
## send home it is worth nothing and stays in hand. Until this the card was
## priced at its printed worth like any spell nobody had described, and was
## cast in our main phase at a player who owned no artifact at all. Reads
## the battlefield only. NAN when [param inst] is no such card.
func _player_artifact_bounce_worth(game: MtgGame, inst: CardInstance,
		targets: Array) -> float:
	if inst.data.spell_effects.is_empty() \
			or inst.data.spell_effects[0].ai_role != &"player_artifact_bounce":
		return NAN
	var worth := 0.0
	for t in targets:
		if not (t is TargetRef) or not t.is_player:
			continue
		for body in game.all_battlefield():
			if body.owner_id != t.player_id or not body.is_type(Mtg.CardType.ARTIFACT):
				continue
			var lost := Evaluator.permanent_value(body, profile) * 0.5
			worth += lost if body.controller_id != pid else -lost
	return worth


## "PUT A RANDOM CREATURE FROM A RANDOM GRAVEYARD INTO PLAY UNDER YOUR
## CONTROL" (Call from the Grave, `random_reanimation`; GitHub issue #42,
## 2026-12-31, forecasts_tactics): the average of what the roll brings, each
## graveyard half of it and every creature card in one as likely as the
## next. A creature is worth itself less the damage it deals us at the price
## of our life; an empty graveyard is worth nothing; and a roll that would
## kill us is no price at all. Until this the card was priced at its printed
## worth, and cast on turn three with nothing in either graveyard. Public
## zones only. NAN when [param inst] is no such card.
func _random_reanimation_worth(game: MtgGame, inst: CardInstance) -> float:
	if inst.data.spell_effects.is_empty() \
			or inst.data.spell_effects[0].ai_role != &"random_reanimation":
		return NAN
	var life := game.players[pid].life
	var worth := 0.0
	for p in game.players:
		var bodies := 0
		var total := 0.0
		for card in p.graveyard:
			if not card.is_creature():
				continue
			var toll := card.data.cost.mana_value()
			if toll >= life:
				return -LETHAL_WORTH
			bodies += 1
			total += Evaluator.card_value(card.data) - float(toll) * _life_price(life - toll)
		if bodies > 0:
			worth += total / float(bodies) / float(game.players.size())
	return worth


## How much [param intent]'s "damage to that permanent's controller"
## actually deals at X = [param x_value]. The field carries -1 for "the
## amount is the spell's X" ([member
## EffectIntent.damage_to_target_controller]); everything else is the
## printed number. One line, so the two sides of the table cannot read the
## same field differently.
static func _controller_sting(intent: EffectIntent, x_value: int) -> int:
	var sting := intent.damage_to_target_controller
	if sting < 0:
		return maxi(x_value, 0)
	return sting


## The reader's summary of what [param inst] does as a SPELL — the whole
## card, not one mode. One line, so the readings that want it can share a
## sentence about where it comes from.
func _intent_of(inst: CardInstance) -> EffectIntent:
	return EffectIntent.read(inst.data.spell_effects, inst.data.card_name)


## The worth of a card in hand, with the pool's `*/*` CREATURES priced by
## what they cost rather than by a printed power and toughness they do not
## have.
##
## [method Evaluator.card_value] reads the PRINTED numbers, and a creature
## whose size comes from a static ability prints as 0/0 — Clone, Keldon
## Warlord, Plague Rats, Shapeshifter, Vesuvan Doppelganger, Gaea's Liege,
## Dakkon Blackblade, Wood Elemental, Necropolis and the three `0/*` Walls,
## twelve cards in all. Their value came out at exactly 0.0 (or NEGATIVE,
## for a Wall: Defender is priced at -1.0), and [method _try_cast_best]
## keeps the best card found with `value > best_value` from a floor of
## 0.0 — so not one of them could ever become the best card in hand, and
## none had ever been cast in a logged game.
##
## The mana value is the honest stand-in: we do not know how big it will
## be, but we know what it cost.
func _card_value(data: CardData) -> float:
	var value := Evaluator.card_value(data)
	if data.is_creature() and value <= 0.0:
		return maxf(data.cost.mana_value() + 1.0, 2.5)
	return value


## THE EXTRA TURN, PRICED AS A TURN (2026-09-10, [member
## AiProfile.runs_loops]; `docs/forge/casting.md` P5,
## `docs/arzakon.strategy` §5).
##
## [method Evaluator.card_value] reads a printed card, and an extra turn
## prints nothing: Time Walk came out at a flat 3.00 with three Serra
## Angels on our table and an empty board across it. What a turn actually
## buys is three things the seat can count, and all three are counted:
##
##  * A DRAW STEP, worth what a card in hand is worth to the position
##    ([member AiProfile.w_hand], the same weight [method
##    Evaluator.position_score] gives a hand lead).
##  * A LAND DROP, worth [constant Evaluator.W_LANDS] — and only when a
##    land is actually in hand to play, because a drop with nothing to
##    drop is worth nothing.
##  * THE ATTACK THE BOARD MAKES AGAIN, read through the blocks they would
##    actually make ([method _damage_through_blocks]) and priced by
##    [method _face_damage_value], the scale every other reading of damage
##    at a face uses.
##
## It is deliberately NOT read as lethal. An extra turn that swings for
## more than their life is only lethal if this turn's attack has already
## happened or is about to, and this method is asked in a main phase where
## neither is decided; [method _lethal_burn] and the cohort maths own that
## question and answer it with the attack itself.
func _extra_turn_value(game: MtgGame, turns: int) -> float:
	if turns <= 0:
		return 0.0
	var them := game.opponent_of(pid)
	var value := (profile.w_hand + (Evaluator.W_LANDS if _holding_a_land(game) else 0.0)) \
		* float(turns)
	var mine: Array[CardInstance] = []
	for inst in game.players[pid].battlefield:
		if inst.is_creature() and inst.cur_power > 0 and not inst.cur_cant_attack:
			mine.append(inst)
	if mine.is_empty():
		return value
	var blockers: Array[CardInstance] = []
	for inst in game.players[them].battlefield:
		if inst.is_creature():
			blockers.append(inst)
	return value + _face_damage_value(game,
		_damage_through_blocks(game, mine, blockers, them) * turns, them)


## THE WHEEL'S SWING (2026-09-10, [member AiProfile.runs_loops]): the
## cards a fixed-count wheel MOVES — `their hand − ours` — or 0 for a
## reroll and for a line this is not.
##
## THE COUNT CANCELS, which is why [member EffectIntent.wheels] carries a
## number and not a flag: each seat ends on N, so the swing is
## `(N − theirs) − (N − ours)` and N drops out — but only while N is
## FIXED. Winds of Change gives each player back exactly what it took
## ([constant EffectIntent.WHEEL_REDRAW]) and moves nothing whatever the
## hands hold, so it keeps its printed worth and is not read here at all.
##
## OUR HAND IS ONE SMALLER THAN IT LOOKS. The wheel is on the stack while
## it resolves and is not among the cards it deals back (CR 608.2m — the
## reason `docs/arzakon.strategy` §3C's loop has to Regrow the Timetwister
## at all), so the card being cast has already left the hand it is
## counting.
func _wheel_swing(game: MtgGame, inst: CardInstance, intent: EffectIntent) -> int:
	if intent.wheels <= 0:
		return 0
	var ours := game.players[pid].hand.size()
	if inst.zone == Mtg.Zone.HAND:
		ours -= 1
	return game.players[game.opponent_of(pid)].hand.size() - ours


## WHAT A CARD IN OUR OWN GRAVEYARD IS WORTH TO A "RETURN A CARD" SPELL
## (2026-09-10, [member AiProfile.runs_loops]).
##
## The pick was [method Evaluator.card_value] and nothing else, so a
## Regrowth with Time Walk and a Serra Angel in the graveyard took the
## Angel every time — 10.00 against 3.00 — and `docs/arzakon.strategy`
## §3C's loop could not start. On, a card whose worth is a fact about the
## BOARD is offered at what casting it on THIS board would be worth, and
## everything else keeps the printed number it always had.
##
## Two shapes have such a worth and both are the loop's own: an EXTRA TURN
## ([method _extra_turn_value]) and a WHEEL, worth the cards it would move
## at the hands in front of us. Neither is a card's name.
func _graveyard_worth(game: MtgGame, dead: CardInstance) -> float:
	var base := Evaluator.card_value(dead.data)
	if not profile.runs_loops or dead.data.spell_effects.is_empty():
		return base
	var intent := _intent_of(dead)
	# A turn that ends in our own loss (Final Fortune) is no loop's turn.
	if intent.extra_turns > 0 and profile.forecasts_tactics \
			and PORTAL_TACTICS.loses_after_extra_turn(dead.data):
		return base
	if intent.extra_turns > 0:
		return maxf(base, _extra_turn_value(game, intent.extra_turns))
	if intent.wheels > 0:
		return maxf(base, base + float(_wheel_swing(game, dead, intent)) * profile.w_hand)
	return base


## IS THERE A CARD IN HAND THAT COULD TAKE THIS ONE BACK? (2026-09-10,
## [member AiProfile.runs_loops]) — the whole of the three-card loop's
## ORDER, and the reason it is a value and not a fourth rule.
##
## A spell that returns a card from OUR graveyard to our hand means the
## card we are about to cast is not spent, so it is worth the card again
## ([member AiProfile.w_hand]) — which is what puts Time Walk ahead of the
## Regrowth beside it in the same main step. The Walk resolves, goes to
## the graveyard, and the Regrowth cast after it finds it there
## ([method _graveyard_worth]).
##
## Read as a shape and never as a name: a [ReturnFromGraveyardEffect]
## whose spec admits any card of ours rather than creatures alone, which
## is the difference between Regrowth and Raise Dead — and Raise Dead
## cannot take a Time Walk back.
func _returner_in_hand(game: MtgGame, except_inst: CardInstance) -> bool:
	for other in game.players[pid].hand:
		if other == except_inst:
			continue
		for e in other.data.spell_effects:
			if not (e is ReturnFromGraveyardEffect):
				continue
			if e.to_battlefield_mode or e.target_spec == null:
				continue
			if e.target_spec.kind == TargetSpec.Kind.CARD_IN_YOUR_GRAVEYARD:
				return true
	return false


## WOULD THIS WHEEL HAND BACK A DECKING RACE WE HOLD? (2026-09-10, [member
## AiProfile.counts_the_race]; `docs/arzakon.strategy` §4 item 4, *"don't
## put the opponent's graveyard back with a Timetwister when it is their
## loop"*.)
##
## A wheel that DISCARDS takes the same seven off each library and leaves
## the race where it found it; a wheel that SHUFFLES THE GRAVEYARDS BACK
## ([member EffectIntent.wheel_recycles]) hands each player their hand and
## their graveyard again, which can undo a race one seat has spent the
## whole game winning. Reproduced at HEAD: our library at 40, theirs at 3
## with twenty cards in their graveyard, and the Timetwister priced at
## 11.50 and cast — their library came back at 21.
##
## ONE-DIRECTIONAL, like [method _vise_room]: it can refuse a wheel and can
## never ask for one. It says nothing at all unless we hold the race NOW
## (a race we are LOSING has nothing to hand back — a Timetwister is then
## the card that saves us, and the hand reading that already prices it is
## left alone) and unless the nearer of the two clocks is inside
## [constant PACE_HORIZON], which is where the libraries stop deciding
## anything.
##
## WHAT IT ASKS IS WHETHER THE LOSER'S CLOCK GETS LONGER, and not whether
## the winner changes. Their library at three against our forty is a game
## we win in three turns; a Timetwister that gives it back at twenty-one
## leaves us still "winning" and has thrown the win away, so a test on who
## is ahead after would pass the very board the row was written about. A
## wheel that only DEALS cards out shortens both libraries and can never
## fail this, whatever the hands hold.
func _hands_back_the_race(game: MtgGame, inst: CardInstance,
		intent: EffectIntent) -> bool:
	if not profile.counts_the_race or intent.wheels <= 0:
		return false
	var them := game.opponent_of(pid)
	var ours_now := _deck_clock(game, pid)
	var theirs_now := _deck_clock(game, them)
	if mini(ours_now, theirs_now) > PACE_HORIZON:
		return false   # PACE_HORIZON: the libraries are not deciding this
	if theirs_now >= ours_now:
		return false   # not a race we hold
	var theirs_after := _clock_of(_library_after_wheel(game, them, inst, intent),
		_mill_rate(game, them))
	return theirs_after > theirs_now


## The library [param seat] would be left with once [param inst]'s wheel
## resolved: the cards it deals out come off, and the cards it shuffles
## back go on. OUR OWN HAND IS ONE SMALLER THAN IT LOOKS — the wheel is on
## the stack while it resolves and is not among the cards it puts back (CR
## 608.2m), which is the same subtraction [method _wheel_swing] makes and
## the reason `docs/arzakon.strategy` §3C's loop has to Regrow the
## Timetwister at all.
func _library_after_wheel(game: MtgGame, seat: int, inst: CardInstance,
		intent: EffectIntent) -> int:
	var player := game.players[seat]
	var after := player.library.size() - intent.wheels
	if intent.wheel_recycles:
		var held := player.hand.size()
		if seat == pid and inst.zone == Mtg.Zone.HAND:
			held -= 1
		after += maxi(held, 0) + player.graveyard.size()
	return maxi(after, 0)


## A sweeper is cast when the swing clears this (a 2/2's worth of board).
const SWEEP_BAR := 3.0


## Size X and aim the spell: `{x, targets, value}`, or `{}` to wait. The
## port of mage-go's `bestXValue` (`heuristic.go:365-500`): lethal to the
## face when X reaches their life, exactly the toughness of the best
## creature otherwise, a sweeper at the X with the best board swing, and a
## draw-X never for one card.
func _size_and_aim(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		max_x: int, mode: int) -> Dictionary:
	var data := inst.data
	# A PIECE OF A LOOP (2026-10-19, CARD-COMBOS) is read first: the card
	# that completes one is cast ahead of the rest, and the card a loop
	# casts each round is held for it — above the Tempest reading that
	# holds an Aluren serving both sides.
	if profile.plays_combos:
		var combo: Variant = CARD_COMBOS.spell_choice(game, self, inst)
		if combo != null: return combo
	# THE SORCERY KEYWORD PUMP (campaign 1210, ftricks T2, [member
	# AiProfile.times_sorcery_pumps]): cast for the attack it changes, in our
	# first main phase, or held (keyword_pumps.gd `main_pump`); null for any
	# other card and with the knob off.
	var sorcery_pump: Variant = KEYWORD_PUMPS.main_pump(game, self, inst, intent)
	if sorcery_pump != null: return sorcery_pump
	var portal: Variant = PORTAL_TACTICS.spell_choice(game, self, inst, max_x)
	if portal != null: return portal
	var alliances: Variant = ALLIANCES_TACTICS.spell_choice(game, self, inst)
	if alliances != null: return alliances
	var homelands: Variant = HOMELANDS_TACTICS.spell_choice(game, self, inst)
	if homelands != null: return homelands
	var ice: Variant = ICE_AGE_TACTICS.spell_choice(game, self, inst, max_x, mode)
	if ice != null: return ice
	var mirage: Variant = MIRAGE_TACTICS.spell_choice(game, self, inst, mode)
	if mirage != null: return mirage
	var tempest: Variant = TEMPEST_SPELLS.spell_choice(game, self, inst, max_x, mode)
	if tempest != null: return tempest
	var urza: Variant = URZA_SPELLS.spell_choice(game, self, inst, max_x, mode)   # Pack 10
	if urza != null: return urza
	var held: Variant = URZA_CARDS.discard_hold(game, self, inst)   # Hymn to Tourach (holds_empty_discards)
	if held != null: return held
	if data.card_name == "Dwarven Catapult":
		return FALLEN_EMPIRES_TACTICS.catapult_choice(game, self, inst, max_x)
	# ...and worth nothing while they control no land to walk past (bug
	# hunt 2026-10-21): Part Water is cast at our own creatures only then.
	if not _landwalk_finds_land(game, data.spell_effects):
		return {}
	if profile.uses_tactical_effects and not _choice_modal(data):
		var tactical := EffectIntent.tactical_effect(data.spell_effects)
		if tactical != null:
			return _tactical_option(game, inst, tactical)
	if intent.sweeper != null and not _choice_modal(data):
		# THE TARGETED SWEEP (Pack 8, 2026-10-03, forecasts_tactics):
		# Simoon names the opponent whose creatures it sweeps; the cast
		# carries that target, and the price reads only their side.
		var sweep_targets: Array = []
		var source: CardInstance = null
		if profile.forecasts_tactics:
			source = inst
			if intent.sweeper.target_spec != null:
				var seat := MIRAGE_TACTICS.sweep_scope(game, intent.sweeper, pid)
				var aim := TargetRef.player(seat if seat >= 0 else game.opponent_of(pid))
				if not game.target_legal_at(intent.sweeper.target_spec, aim, inst, 0):
					return {}
				sweep_targets = [aim]
		var best_x := 0
		var best_value := 0.0
		if data.cost.has_x:
			for x in range(1, max_x + 1):
				var swing := _sweep_value(game, intent.sweeper, x, source)
				if swing > best_value:
					best_value = swing
					best_x = x
		else:
			best_value = _sweep_value(game, intent.sweeper, 0, source)
		if best_value < SWEEP_BAR:
			return {}
		# ...and not while most of what it would take is PHASED OUT
		# (Pack 8): it comes back at their untap step.
		if profile.forecasts_tactics and MIRAGE_TACTICS.sweep_waits_for_phasers(game, self,
				intent.sweeper, best_x if data.cost.has_x \
					else (intent.sweeper.amount if intent.sweeper is DamageAllEffect else 0)):
			return {}
		return {"x": best_x, "targets": sweep_targets, "value": best_value}
	# THE LEVELLER (2026-09-07, AiProfile.levels_boards): a spell that
	# levels lands, hands and creatures down to the fewest is priced the
	# way a sweeper is — by what each side would lose — and waits below
	# the sweeper's bar. Off, it is cast for its printed worth, below.
	if intent.levels and profile.levels_boards and not _choice_modal(data):
		var swing := _level_value(game, inst)
		if swing < SWEEP_BAR:
			return {}
		return {"x": 0, "targets": [], "value": swing}
	# THE FALLOUT (2026-09-09, AiProfile.prices_fallout): a spell that
	# destroys what it targets and then blasts EVERY creature and BOTH
	# players is sized and priced by [method _size_blast]. Off, it falls
	# through to the plain targeted path below, which reads the victims it
	# names and nothing else — the pilot that Erupted itself to death.
	if intent.blasts and profile.prices_fallout and not _choice_modal(data):
		return _size_blast(game, inst, max_x, mode)
	if intent.coin_damage != null and not _choice_modal(data):
		return _coin_damage_option(game, inst, intent.coin_damage)
	if intent.coin_life_loss != null and not _choice_modal(data):
		return _coin_life_option(game, inst, intent.coin_life_loss)
	if intent.chosen_discard != null and not _choice_modal(data):
		return _chosen_discard_option(game, inst, intent.chosen_discard)
	if intent.damage_uses_x and intent.target_spec != null and not _choice_modal(data):
		return _size_x_burn(game, inst, intent, max_x)
	# A tap is worth nothing by itself: it has a POLICY, not a value.
	if intent.is_tap_utility() and not _choice_modal(data):
		return _size_tap(game, inst, intent, max_x, mode)
	if intent.draws_use_x and max_x < 2 and game.players[pid].hand.size() > 1:
		return {}   # Braingeyser for one is a bad Ancestral
	# THE PACE (2026-09-07, AiProfile.paces_draws): a search is a card off
	# the library as much as a draw is, and the race counts it the same.
	if intent.searches and not _choice_modal(data) and _library_slack(game) < 1:
		return {}
	# TIME WALK'S DRAW STEP (2026-09-08, AiProfile.paces_draws): an extra
	# turn is a draw step off our library before theirs comes round, and
	# the race counts it the way it counts a Tome.
	if intent.extra_turns > 0 and not _choice_modal(data) \
			and _library_slack(game) < intent.extra_turns:
		return {}
	# THE WHEEL THAT HANDS A RACE BACK (2026-09-10, AiProfile.counts_the_race;
	# docs/arzakon.strategy §4 item 4). Above the runs_loops arm and above
	# the printed path, so it guards both rungs: this is a refusal about
	# the LIBRARIES and not a re-pricing of the hands.
	if intent.wheels > 0 and not _choice_modal(data) \
			and _hands_back_the_race(game, inst, intent):
		return {}
	# THE OLD LOOPS (2026-09-10, AiProfile.runs_loops; casting P5). Two
	# cards whose worth is a fact about the BOARD and the two HANDS, and
	# which Evaluator.card_value — a reading of the printed card — has no
	# way to see. Both arms sit UNDER the pace guards above, which are
	# paces_draws' and stay in front of them.
	# THE TURN PRICED BELOW THE WIZARD (AI campaign 2026-12-11, fread R3,
	# AiProfile.prices_extra_turns): the extra-turn arm alone, at any rung;
	# the wheel and the returner's premium stay the loop's.
	if (profile.runs_loops or profile.prices_extra_turns) and not _choice_modal(data):
		if intent.extra_turns > 0:
			# A TARGETED turn (Time Warp) is aimed at our own seat (the same
			# switch): with no target the engine refused the cast and the
			# Wizard never cast a Time Warp.
			var aimed: Array = []
			if profile.prices_extra_turns and intent.target_spec != null:
				aimed = [TargetRef.player(pid)]
				if not game.target_legal_at(intent.target_spec, aimed[0], inst, 0):
					return {}
			var worth := maxf(_cast_value(game, inst, aimed, max_x),
				_extra_turn_value(game, intent.extra_turns))
			# ...and a turn taken with a Regrowth in hand is a card that
			# comes BACK rather than a card spent, which is added to
			# whatever the turn is worth rather than compared with it —
			# the premium is about the CARD and the maximum above is about
			# the TURN. It is also the whole of the loop's order: it is
			# what puts the Walk ahead of the Regrowth beside it in the
			# same main step, on a board where the turn alone would not.
			if profile.runs_loops and _returner_in_hand(game, inst):
				worth += profile.w_hand
			return {"x": max_x, "targets": aimed, "value": worth}
	if profile.runs_loops and not _choice_modal(data):
		if intent.wheels > 0:
			# A wheel our own library cannot pay for is the draw from an
			# empty library (CR 704.5b) and loses the game on the spot.
			if game.players[pid].library.size() <= intent.wheels:
				return {}
			var swing := _wheel_swing(game, inst, intent)
			if swing < 0:
				return {}   # a gift of cards, refused (casting P5)
			# A WHEEL THAT MOVES NOTHING (campaign fix-ai-c, w6-15,
			# forecasts_tactics): both hands end where they began, and the
			# card and its mana are spent for nothing — a Black Lotus into a
			# Timetwister, shuffled back and redrawn, 190 times in one main.
			# And ONE WHEEL A TURN: a second re-deals the hands the first
			# just dealt, and the "swing" it reads is only the cards we
			# spent in between (the Lotus, the wheel itself).
			if profile.forecasts_tactics and (swing == 0 or _wheel_turn == _turn_key(game)):
				return {}
			return {"x": max_x, "targets": [],
				"value": _cast_value(game, inst, [], max_x)
					+ float(swing) * profile.w_hand}
	# THE COUNT (2026-09-07, AiProfile.counts_cards): an X that draws or
	# discards is sized to the cards it acts on, not to the mana at hand.
	if profile.counts_cards and not _choice_modal(data):
		if intent.discards > 0 and intent.target_spec != null \
				and intent.target_spec.kind == TargetSpec.Kind.PLAYER:
			var count := mini(intent.discards, game.players[game.opponent_of(pid)].hand.size())
			if count <= 0:
				return {}
			var discard_targets = _choose_targets(game, inst, 0, mode)
			if discard_targets == null:
				return {}
			return {"x": 0, "targets": discard_targets, "value": float(count) * profile.w_hand}
		if intent.draws_use_x:
			var win_x := _decking_draw(game, inst, intent, max_x, max_x)
			if win_x >= 0:
				return {"x": win_x, "targets": [TargetRef.player(game.opponent_of(pid))],
					"value": LETHAL_WORTH}
			# Our own draw: the room in the hand, and never the library's
			# last card.
			var x := mini(max_x, _hand_room(game, Moment.MAIN, inst))
			x = mini(x, game.players[pid].library.size() - 1)
			if x < 1 or (x < 2 and game.players[pid].hand.size() > 1):
				return {}
			var targets = _choose_targets(game, inst, x, mode)
			if targets == null:
				return {}
			return {"x": x, "targets": targets, "value": _cast_value(game, inst, targets, x)}
		if intent.discards < 0 and intent.target_spec != null \
				and intent.target_spec.kind == TargetSpec.Kind.PLAYER:
			# An X discard at a player: their hand is the ceiling, an empty
			# hand is a reason to wait, and a Twist for one that leaves them
			# holding more is the deck's one Twist wasted.
			var their_hand := game.players[game.opponent_of(pid)].hand.size()
			var x := mini(max_x, their_hand)
			if x <= 0 or (x < 2 and x < their_hand):
				return {}
			var targets = _choose_targets(game, inst, x, mode)
			if targets == null:
				return {}
			return {"x": x, "targets": targets, "value": _cast_value(game, inst, targets, x)}
	# A SPELL WHOSE TARGETS MOVE WITH ITS X has to be sized to the thing it
	# wants, not to the mana it has: a Detonate for 6 may not name a Sol
	# Ring at all (CR 115.4). Try each affordable X on — cheapest first, so
	# a tie is settled by the cheaper cast — and keep the best aim.
	if _targets_depend_on_x(inst.data, mode):
		var best_x := -1
		var best_targets: Array = []
		var best_value := 0.0
		for x in range(0, max_x + 1):
			var aim = _choose_targets(game, inst, x, mode)   # Array or null
			if aim == null:
				continue
			var worth := _cast_value(game, inst, aim, x)
			if worth > best_value:
				best_x = x
				best_targets = aim
				best_value = worth
		if best_x < 0:
			return {}
		return {"x": best_x, "targets": best_targets, "value": best_value}
	var targets = _choose_targets(game, inst, max_x, mode)   # Array or null
	if targets == null:
		return {}
	return {"x": max_x, "targets": targets, "value": _cast_value(game, inst, targets, max_x)}


## Expected payoff of a random-destruction ability. The effect exposes the
## exact pool it will roll, so lands and bombs are averaged rather than the AI
## quietly valuing the ability as though it could choose the bomb. Destroying
## the source on resolution is a real board price even though it is not an
## activation-cost rider.
func _random_destroy_option(game: MtgGame, source: CardInstance,
		effect: RandomDestroyEffect) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var target := TargetRef.player(opponent)
	if not game.target_legal_at(effect.target_spec, target, source, 0):
		return {}
	var pool := effect.candidates(game, opponent)
	if pool.is_empty() or effect.count <= 0:
		return {}
	var expected := 0.0
	for victim in pool:
		if not victim.cur_indestructible:
			expected += _victim_value(game, victim)
	expected *= float(mini(effect.count, pool.size())) / float(pool.size())
	expected += 1.0   # the standard removal premium used by _ability_option
	if effect.requires_won_coin_flip:
		expected *= 0.5
	if effect.destroy_source_after:
		expected -= _own_value(game, source, true)
	return {"targets": [target], "value": expected}


## Falling-Star-shaped effects have no downside to naming another opposing
## creature, but each individual result is only a 50% hit. Rank profitable
## enemy creatures and respect the effect's target cap, pricing each at the
## real probability instead of treating a won flip as certain.
func _coin_damage_option(game: MtgGame, source: CardInstance,
		effect: CoinFlipDamageEffect) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var ranked: Array[Dictionary] = []
	for victim in game.players[opponent].battlefield:
		if not victim.is_creature():
			continue
		var ref := TargetRef.card(victim)
		if not game.target_legal_at(effect.target_spec, ref, source, 0):
			continue
		var needed: int = victim.cur_toughness - victim.damage
		var hit_value := 0.0
		if effect.amount >= needed and needed > 0 and not victim.cur_indestructible:
			hit_value = _victim_value(game, victim) + 1.0
		elif effect.tap_survivors and not victim.tapped \
				and game.current_step() == Mtg.Step.MAIN1 and _has_attackers(game):
			hit_value = Evaluator.permanent_value(victim, profile) * 0.4 + 1.0
		if hit_value <= 0.0:
			continue
		ranked.append({"target": ref, "value": hit_value * 0.5})
	if ranked.is_empty():
		return {}
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["value"]) != float(b["value"]):
			return float(a["value"]) > float(b["value"])
		return int(a["target"].instance_id) < int(b["target"].instance_id))
	var limit := ranked.size() if effect.target_max < 0 \
		else mini(effect.target_max, ranked.size())
	var targets: Array = []
	var expected := 0.0
	for i in limit:
		targets.append(ranked[i]["target"])
		expected += float(ranked[i]["value"])
	return {"x": 0, "targets": targets,
		"value": _card_value(source.data) + expected}


## Expected position swing of a two-player life wager. Linear life changes
## cancel at equal totals, so the AI waits rather than spending a card on a
## fair zero-sum flip; when behind it may embrace the variance. A flip that
## can end the game is priced at the same lethal scale as every deterministic
## line in this pilot.
func _coin_life_option(game: MtgGame, _source: CardInstance,
		effect: CoinFlipLifeLossEffect) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var our_loss := effect.loss_at(game.players[pid].life)
	var their_loss := effect.loss_at(game.players[opponent].life)
	var gain := LETHAL_WORTH if their_loss >= game.players[opponent].life \
		else float(their_loss) * Evaluator.W_LIFE
	var risk := LETHAL_WORTH if our_loss >= game.players[pid].life \
		else float(our_loss) * Evaluator.W_LIFE
	var expected := (gain - risk) * 0.5
	if expected <= 0.0:
		return {}
	return {"x": 0, "targets": [], "value": expected}


## A fixed chosen discard waits against an empty hand. It deliberately does
## NOT ask the effect for its eligible cards here: their identities are hidden
## information until the spell resolves. After the reveal, DecisionAgent may
## choose the best eligible card legitimately.
func _chosen_discard_option(game: MtgGame, source: CardInstance,
		effect: ChosenDiscardEffect) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var target := TargetRef.player(opponent)
	if not game.target_legal_at(effect.target_spec, target, source, 0):
		return {}
	var available := game.players[opponent].hand.size()
	if available <= 0 or effect.count <= 0:
		return {}
	return {"x": 0, "targets": [target],
		"value": _cast_value(game, source, [target], 0)
			+ float(mini(effect.count, available)) * profile.w_hand}


## Does this card's TARGETING move with its X? "Target artifact with mana
## value X" (Detonate), "target spell with mana value X" (Spell Blast): a
## spec that reads its own source cannot be judged until an X is chosen,
## so the planner has to try one on ([method MtgGame.target_legal_at]).
static func _targets_depend_on_x(data: CardData, mode := 0) -> bool:
	if not data.cost.has_x:
		return false
	var effects: Array = data.spell_effects
	if data.is_modal():
		effects = data.modes[clampi(mode, 0, data.modes.size() - 1)]["effects"]
	for e in effects:
		if e.target_spec != null and e.target_spec.source_filter.is_valid():
			return true
	return false


## The cheapest X, up to [param max_x], at which [param ref] is a legal
## target for [param spec] — or -1 when none is. What a spell sized to the
## thing it answers needs (Spell Blast for exactly the mana value on the
## stack).
func _x_that_makes_legal(game: MtgGame, source: CardInstance, spec: TargetSpec,
		ref: TargetRef, max_x: int) -> int:
	for x in range(0, max_x + 1):
		if game.target_legal_at(spec, ref, source, x):
			return x
	return -1


## X burn: the face when lethal; the best creature at exactly the X it
## takes; the face again when they are within two of these; else wait —
## a Fireball for 2 at a Bears on turn six is a Fireball wasted.
func _size_x_burn(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		max_x: int) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var them := game.players[opponent]
	# (No damage at their face finishes them under an Ali from Cairo of
	# theirs, issue #44: the burn is for Ali, life_floors.gd.)
	var floored: bool = profile.forecasts_tactics and LIFE_FLOORS.holds(game, opponent)
	var face_ok := not floored and game.target_legal_at(intent.target_spec,
		TargetRef.player(opponent), inst, max_x)
	if face_ok and intent.damage_at(max_x) >= them.life:
		return {"x": maxi(them.life - intent.damage, 1),
			"targets": [TargetRef.player(opponent)], "value": LETHAL_WORTH}
	var victim := _best_victim(game, inst, intent, max_x)
	if victim != null:
		var held: float = LIFE_FLOORS.worth(game, victim, profile)
		var worth := Evaluator.permanent_value(victim, profile) + held
		if worth >= 3.0:
			var need: int = victim.cur_toughness - victim.damage - intent.damage
			# THE HOLD (2026-09-10, [member AiProfile.holds_x_burn]): a
			# burn whose whole reach is small, pointed at a creature while
			# the game is young, is the finisher thrown away. See [method
			# _holds_x_burn]. The face arm below still gets its say, so a
			# burn worth throwing at a player within range of it is still
			# thrown.
			if held > 0.0 or not _holds_x_burn(game, max_x):
				return {"x": clampi(need, 1, max_x),
					"targets": [TargetRef.card(victim)], "value": worth + 1.0}
	# THE CHAIN (2026-09-10, [member AiProfile.holds_x_burn]): nothing on
	# their board dies to this spell alone, and something does die to this
	# spell AND one more burn in hand. Asked UNDER the hold, which is the
	# same refusal for the same reason: see [method _burn_chain].
	if not _holds_x_burn(game, max_x):
		var chain := _burn_chain(game, inst, intent, max_x)
		if not chain.is_empty():
			return {"x": int(chain["x"]),
				"targets": [TargetRef.card(chain["victim"])],
				"value": float(chain["worth"])}
	if face_ok and max_x >= 4 and them.life <= intent.damage_at(max_x) * 2:
		return {"x": max_x, "targets": [TargetRef.player(opponent)],
			"value": intent.damage_at(max_x) * 0.75 + 2.0}
	if not face_ok or not profile.forecasts_tactics:
		return {}
	# THE HAND'S REACH (campaign 1202): the X burns in hand finish them
	# between them, one a turn at this mana — three Drain Life for five
	# against fifteen life were held all game, the face shot asking only
	# whether ONE copy reached within two casts.
	if max_x >= 4 and them.life <= intent.damage_at(max_x) * (1 + _x_burns_beside(game, inst, max_x)):
		return {"x": max_x, "targets": [TargetRef.player(opponent)],
			"value": intent.damage_at(max_x) * 0.75 + 2.0}
	# THE DRAIN AT LOW LIFE (campaign 1202): a drain gives back what it
	# deals, and the life was never priced — the Warlock died at seven life
	# with three Drain Life in hand against a burn deck's small creatures.
	if intent.drains and max_x >= 3 and not _holds_x_burn(game, max_x) \
			and (game.players[pid].life * 2 <= FULL_LIFE or _in_danger(game)):
		var dealt: int = mini(intent.damage_at(max_x), them.life)
		var gained := _life_gain_worth(game, dealt)
		if gained > 0.0:
			return {"x": max_x, "targets": [TargetRef.player(opponent)],
				"value": float(dealt) * 0.75 + gained}
	return {}


## The other X burns in hand that could hit the opponent's face at [param
## max_x] — [method _size_x_burn]'s count of the hand's reach (campaign
## 1202). Printed data and the targeting rule only.
func _x_burns_beside(game: MtgGame, inst: CardInstance, max_x: int) -> int:
	var face := TargetRef.player(game.opponent_of(pid))
	var count := 0
	for other in game.players[pid].hand:
		if other == inst or other.is_land() or not other.data.cost.has_x \
				or _choice_modal(other.data):
			continue
		var shot := EffectIntent.read(other.data.spell_effects, other.data.card_name)
		if not shot.damage_uses_x or shot.target_spec == null or shot.sweeper != null:
			continue
		if game.target_legal_at(shot.target_spec, face, other, max_x):
			count += 1
	return count


## THE X BURN HELD FOR A BIGGER ONE (2026-09-10, [member
## AiProfile.holds_x_burn]).
##
## An X burn spell is the only card in a hand whose worth GROWS with the
## turn: a Fireball is two damage on turn three and eight on turn nine,
## and the deck holds it because it is the reach. [method _size_x_burn]
## sizes the X to the victim, which is right, and then fired a two-point
## Disintegrate at a Grizzly Bears on turn three — one of the deck's two
## finishers spent on a bear, on a board a Lightning Bolt answers for one
## mana.
##
## The knob is a NUMBER and not a switch because what is held is a SIZE:
## the burn waits while the LARGEST X the mana can reach is under the
## number AND the game is younger than twice that in turns, so the hold
## expires on its own and a Fireball is never held for a game that has
## stopped being young. [member MtgGame.turn_number] counts a PLAYER's
## turn, so twice the threshold is the Wizard's ninth and the Sorcerer's
## fifth.
##
## THE REACH AND NOT THE SHOT, and the difference was measured rather
## than argued. [param max_x] is what the mana can pay; the X this
## routine would actually spend on the victim is smaller. Gating on the
## SHOT was built first and refuses a Fireball for four at a Serra Angel
## — a play `tests/ai/test_ai_capabilities.gd` has pinned as correct
## since the Fireball was first sized, and one no human would decline —
## because four is under the Wizard's five for the whole of a game's
## first nine turns. Gating on the REACH says the honest thing instead:
## while the card can only be small it is not yet the answer to anything,
## and once it is big the sizing that was already right takes over. It is
## also what Forge does, `dmg` there being its own maximum X.
##
## Two things end it early, and each is a reading this pilot already
## makes rather than a constant:
##
##  * LETHAL is not asked here at all. [method _size_x_burn] returns the
##    FACE before it ever looks for a creature, so reaching this line
##    means the burn does not win the game on the spot.
##  * THEIR CLOCK ([method _in_danger]): a pilot the board in front of it
##    is about to kill spends the card it was keeping for turn nine.
##
## [forge] `DamageDealAi.canPlayAI`
## (forge-ai/src/main/java/forge/ai/ability/DamageDealAi.java:97-160),
## commit b09a3d3f: `dmg < HOLD_X_DAMAGE_SPELLS_THRESHOLD && turn / 2 <
## threshold && !inDanger && !isLethal` refuses the play, with the
## threshold 5 in the Default profile and 3 in Reckless — which is where
## the two rungs come from (docs/forge/casting.md, P7). The ROLL that
## gates it there (`HOLD_X_DAMAGE_SPELLS_FOR_MORE_DAMAGE_CHANCE`, 100 and
## 85) is not ported: nothing in this AI is decided by a coin
## (docs/forge/README.md, "what is not to be copied").
func _holds_x_burn(game: MtgGame, max_x: int) -> bool:
	if profile.holds_x_burn <= 0:
		return false
	if max_x >= profile.holds_x_burn:
		return false
	if game.turn_number >= profile.holds_x_burn * 2:
		return false
	# THE DECK'S OWN X SPELLS (campaign 1209r, fai A1, [member
	# AiProfile.counts_own_x_burn]): a deck whose X burn is the majority of
	# its ways to kill a creature has nothing else coming for the small
	# bodies, so it holds nothing ([code]x_burn_reads.gd[/code]).
	if profile.counts_own_x_burn and _x_burn_is_the_removal(game):
		return false
	return not _in_danger(game)


const X_BURN_READS := preload("res://engine/ai/x_burn_reads.gd")

## [method _x_burn_is_the_removal]'s census of our own list, and the
## list's hash it was taken of (the list grows only when a card comes in
## from outside the game). Ints only — never a CardData.
var _x_census: Dictionary = {}
var _x_census_key := 0


## Are the X burn spells of OUR OWN registered list the majority of its
## creature answers ([code]x_burn_reads.gd[/code])? Our decklist only —
## public to this seat, never the library's order (docs/fair-play.md).
func _x_burn_is_the_removal(game: MtgGame) -> bool:
	var names: Array = game.players[pid].deck_names
	var key := names.hash()
	if _x_census.is_empty() or key != _x_census_key:
		_x_census = X_BURN_READS.census(names)
		_x_census_key = key
	return X_BURN_READS.x_is_the_removal(_x_census)


## THE TWO BURN SPELLS THAT KILL TOGETHER (2026-09-10, [member
## AiProfile.holds_x_burn], the CHAIN half of its row) — the creature
## neither card answers alone, the SHARE the X spell pays for it, and the
## partner whose cost the rest of the turn has to keep. `{}` when this
## hand and this board make no such pair.
##
## WHAT WAS WRONG. [method _size_x_burn] asks [method _best_victim], which
## asks [method EffectIntent.kills] — *does THIS card finish it* — so a
## Fireball on four Mountains and a Lightning Bolt in the same hand looked
## at a Serra Angel and both said no: three is not four and three is not
## four. The pilot passed with two burn spells in hand and four mana up
## while a 4/4 flier it can kill for three mana stood across the table
## (probed at HEAD, `docs/AI-next-wave.md` wave 3).
##
## WHAT IS ASKED, and every clause of it is arithmetic off the table:
##
##  * THE PARTNER is any other card in hand whose damage is PRINTED — a
##    fixed shot, [member EffectIntent.damage] with no X of its own. A
##    second X spell is refused on arithmetic and not on taste: each X
##    spell pays a coloured pip of overhead, so one X spell for the whole
##    of the mana always reaches FURTHER than two sharing it, and a chain
##    of two is a strictly worse Fireball.
##  * THE VICTIM is a creature of theirs that neither card kills on its
##    own and the two kill together, worth the same 3.0 the single-card
##    arm demands, legal for BOTH specs (the partner's read now, the X
##    spell's read at the X it will actually be cast for — CR 115.4).
##  * THE SHARE is the smallest X that closes the gap, so the mana left
##    over is the mana the partner needs; and the pair is refused unless
##    ONE plan pays for both ([method _combined_cost], the same
##    arithmetic the held reserve's 1.5x rule uses).
##
## THE ORDER IS THE X SPELL FIRST, and it is not a preference. The partner
## is a Lightning Bolt, which is to say a held instant: cast the Bolt
## first and the reach the hold reads shrinks with the mana it spent, so
## the Fireball that was to finish the job is held instead and the Bolt is
## thrown away. Sized first, the X spell is priced against the reach it
## has NOW, and the partner is released by [method _finishes_damaged] on
## the very next action because the damage is already on the creature.
##
## IT IS ASKED UNDER THE HOLD ([method _holds_x_burn]) and that is the
## composition the row wanted: a reach the hold refuses to point at a
## creature is a reach it refuses to point at a creature TWICE OVER, since
## a chain spends the finisher AND the card beside it. [method
## _in_danger] lifts both together, which is Forge's own arrangement —
## its chain chance is forced to 100 exactly where its hold stops
## refusing.
##
## [forge] `DamageDealAi.getDamagingSAToChain`
## (forge-ai/src/main/java/forge/ai/ability/DamageDealAi.java:1027-1110),
## commit b09a3d3f: a second numeric-damage spell with a pure mana cost
## and the same target class, `canPayManaCost` for the combined cost, and
## `reserveManaSourcesForNextSpell` for the second (`:272`) — which is
## [method _held_reserve] here. Its `CHANCE_TO_CHAIN_TWO_DAMAGE_SPELLS`
## roll (90/75/25/100) is not ported: nothing in this AI is decided by a
## coin (docs/forge/README.md, "what is not to be copied").
func _burn_chain(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		max_x: int, from_sources: Array = []) -> Dictionary:
	if profile.holds_x_burn <= 0 or intent.target_spec == null:
		return {}
	if not intent.damage_uses_x or intent.sweeper != null:
		return {}
	var me := game.players[pid]
	var them := game.players[game.opponent_of(pid)]
	# THE CHEAP GATE FIRST: a board with nothing on it that this spell
	# cannot already finish has no chain to make, and neither the hand nor
	# the mana is walked at all. This runs on every X burn the ranking
	# looks at, so what is above the gate has to stay arithmetic.
	var reachable := false
	for victim in them.battlefield:
		if not victim.is_creature():
			continue
		var gap: int = victim.cur_toughness - victim.damage - intent.damage_at(max_x)
		if gap > 0 and _victim_value(game, victim) >= 3.0:
			reachable = true
			break
	if not reachable:
		return {}
	var sources: Array = from_sources if not from_sources.is_empty() \
		else _spell_sources(game)
	var surcharge := game.spell_surcharge(pid, inst.data)
	var best: Dictionary = {}
	var best_worth := 0.0
	for partner in me.hand:
		if partner == inst or partner.is_land() or _choice_modal(partner.data):
			continue
		if partner.data.cost.has_x:
			continue   # one X spell reaches further alone than two do
		if _refused.has(str(partner.id)) or _cast_gate(game, partner) != "":
			continue
		var shot := EffectIntent.read(partner.data.spell_effects, partner.data.card_name)
		if shot.damage <= 0 or shot.damage_uses_x or shot.sweeper != null:
			continue
		if shot.target_spec == null or shot.self_damage >= me.life:
			continue
		for victim in them.battlefield:
			if not victim.is_creature():
				continue
			var need: int = victim.cur_toughness - victim.damage
			if need <= 0 or shot.damage >= need or intent.damage_at(max_x) >= need:
				continue   # one of the two does it alone: no chain to make
			if intent.damage_at(max_x) + shot.damage < need:
				continue
			var worth := _victim_value(game, victim)
			if worth < 3.0 or worth <= best_worth:
				continue
			var ref := TargetRef.card(victim)
			if not shot.target_spec.is_legal(game, ref, partner):
				continue
			var share := clampi(need - shot.damage - intent.damage, 1, max_x)
			if not game.target_legal_at(intent.target_spec, ref, inst, share):
				continue
			if _plan_taps_from(sources,
					_combined_cost(game.spell_cost_for(pid, inst.data, share), game.spell_cost_for(pid, partner.data)),
					_generic_x(inst.data, share) + surcharge
					+ game.spell_surcharge(pid, partner.data)).is_empty():
				continue
			best = {"victim": victim, "x": share, "partner": partner,
				"worth": worth + 1.0}
			best_worth = worth
	return best


## The chain this hand and this board would make with ANY X burn in hand,
## for the callers that ask about the PARTNER rather than about the X
## spell ([method _held_reserve], which has to keep the partner's mana).
## `{}` when there is none.
func _best_burn_chain(game: MtgGame) -> Dictionary:
	if profile.holds_x_burn <= 0:
		return {}
	# THE TWO CHEAPEST QUESTIONS FIRST, both off printed data: is there a
	# creature to point a chain at, and is there an X card to point?
	# [method _held_reserve] runs on every ranking and most hands hold
	# neither, so nothing below is reached in the ordinary game.
	var candidates: Array[CardInstance] = []
	for inst in game.players[pid].hand:
		if not inst.is_land() and inst.data.cost.has_x and not _choice_modal(inst.data):
			candidates.append(inst)
	if candidates.is_empty():
		return {}
	var any_creature := false
	for perm in game.players[game.opponent_of(pid)].battlefield:
		if perm.is_creature():
			any_creature = true
			break
	if not any_creature:
		return {}
	var sources := _spell_sources(game)
	for inst in candidates:
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if not intent.damage_uses_x or intent.target_spec == null:
			continue
		var surcharge := game.spell_surcharge(pid, inst.data)
		var max_x := _max_affordable_x(game, inst.data.cost, surcharge, sources,
			inst.data.x_color, game.mana_usage_keys(inst.data, inst))
		if max_x <= 0 or _holds_x_burn(game, max_x):
			continue
		var chain := _burn_chain(game, inst, intent, max_x, sources)
		if not chain.is_empty():
			return chain
	return {}


## THE CHAIN'S SECOND HALF (2026-09-10, [member AiProfile.holds_x_burn]):
## is [param inst] a burn spell that kills a creature of theirs ONLY
## because of the damage already marked on it?
##
## Such a card cannot wait. [method _is_held_instant] keeps removal back
## for the opponent's end step, which is right for a Bolt that kills the
## same creature whenever it is cast — and wrong for one whose kill is
## borrowed from marked damage, because marked damage is wiped in the
## cleanup step of the turn it was dealt (CR 514.2). Held to their end
## step the shot is a shot at a whole creature again, and the Fireball
## that put the first points on it was spent for nothing.
##
## It is asked in our own main phase and nowhere else — [method
## _try_cast_best] is a main-phase caller — so the damage it reads is
## damage this turn of OURS put there: the chain's own first half, or a
## body that came back from a block. Nothing here remembers a card being
## cast; the marked damage on the table IS the memory, and it is public
## to both seats.
func _finishes_damaged(game: MtgGame, inst: CardInstance,
		intent: EffectIntent) -> bool:
	if profile.holds_x_burn <= 0 or intent.damage <= 0 or intent.damage_uses_x:
		return false
	if intent.target_spec == null or intent.sweeper != null:
		return false
	for victim in game.players[game.opponent_of(pid)].battlefield:
		if not victim.is_creature() or victim.damage <= 0:
			continue
		if intent.damage >= victim.cur_toughness:
			continue   # it would kill this creature undamaged too: no hurry
		if not intent.kills(victim, 0):
			continue
		if _victim_value(game, victim) < 3.0:
			continue
		if intent.target_spec.is_legal(game, TargetRef.card(victim), inst):
			return true
	return false


## THEIR CLOCK: would the attack the board in front of us can declare put
## this seat on the panic line?
##
## [member AiProfile.chump_threshold] read a fourth time — the chump
## block, the prevention window and the blast's own X are the other three
## — and asked of the damage that would ACTUALLY land, through the block
## plan this seat would make ([method _damage_after_value_blocks]), not
## of the total power standing on the table.
##
## Every creature of theirs counts, tapped ones included: they untap
## before they swing, which is the reading [method _search_hold_back]
## already makes. Ours are offered as blockers and the block predicate
## refuses the tapped ones itself, so a swing reads as slightly more
## dangerous than it is — the safe direction for a question whose wrong
## answer is a card held while the game ends.
func _in_danger(game: MtgGame) -> bool:
	var me := game.players[pid]
	var theirs: Array[CardInstance] = []
	for inst in game.players[game.opponent_of(pid)].battlefield:
		if inst.is_creature() and inst.cur_power > 0 \
				and not inst.has_keyword(Mtg.Keyword.DEFENDER):
			theirs.append(inst)
	if theirs.is_empty():
		return me.life <= profile.chump_threshold
	var mine: Array[CardInstance] = []
	for inst in me.battlefield:
		if inst.is_creature():
			mine.append(inst)
	return me.life - _damage_after_value_blocks(game, theirs, mine) \
		<= profile.chump_threshold


# ================================================================ the blast --
#
# A SPELL THAT ANSWERS TO BOTH SIDES OF THE TABLE (2026-09-09,
# [member AiProfile.prices_fallout]). Volcanic Eruption destroys X target
# Mountains and then deals that many damage to each creature and each
# player — the pool's one card whose targeted half points across the table
# and whose untargeted half lands on ours as hard as on theirs
# ([constant EffectIntent.BLASTS]).
#
# Two things had to be answered and the generic path answered neither.
# WHAT IT IS WORTH: [method _cast_value] credits the victims a spell names
# and knows nothing about what it does on the way past, so the blast was
# free — the Serra Angels it burned to take four lands cost the planner
# nothing, and neither did the last five points of its own life. WHAT X TO
# PAY: the X here buys TARGETS, not damage (the Detonate reading, CR
# 601.2b), so an X past the Mountains on the table is mana paid for
# nothing, and the fall-through simply spent every point it could afford.
#
# The answer to both is one loop: try each affordable X, price the whole
# resolution, and keep the best — a strict `>` from a floor of zero, so a
# tie goes to the CHEAPEST X and a board where the spell is not worth
# casting leaves it in hand.
#
# THE PANIC LINE, READ THE OTHER WAY ROUND. [method _sweep_value]'s life
# guard is "never a sweep that is lethal to us", which is the right rule
# for a sweeper whose size is printed on it and the wrong one for a spell
# whose size we are choosing: it let the Eruption at five life step back
# from X=6 and take X=4 instead, which is one life and an opponent at
# fourteen. [member AiProfile.chump_threshold] is already the life total
# at which this seat starts spending resources purely to survive, in both
# of its readings — the chump block and the prevention window — so it is
# the same question a third time, asked of our own spell: an X that would
# put US on that line or below it is not paid, unless the blast wins the
# game outright. It needs no number of its own, and it gives the rule a
# per-rung shape for free: an Apprentice (3) walks closer to the edge
# than a Wizard (6), which is what the lower rungs are.


## Size and aim a blast, or `{}` to hold it. See the note above.
func _size_blast(game: MtgGame, inst: CardInstance, max_x: int,
		mode: int) -> Dictionary:
	var me := game.players[pid]
	var them := game.players[game.opponent_of(pid)]
	var best_x := -1
	var best_targets: Array = []
	var best_value := 0.0
	for x in range(1, max_x + 1):
		var aim = _choose_targets(game, inst, x, mode)   # Array or null
		if aim == null or aim.is_empty():
			continue
		# What the X actually BOUGHT: the picker fills as many slots as the
		# board can (CR 601.2c), so the blast is the count it came back
		# with, and so is the X worth paying for.
		var bought: int = mini(x, aim.size())
		if bought < them.life and me.life - bought <= profile.chump_threshold:
			continue   # the panic line, read the other way round
		var worth := _cast_value(game, inst, aim, bought) + _blast_price(game, bought)
		if worth > best_value:
			best_x = bought
			best_targets = aim
			best_value = worth
	if best_x < 0:
		return {}
	return {"x": best_x, "targets": best_targets, "value": best_value}


## What the blast half is worth once [param n] permanents are buried: the
## sweeper reading, whole. [method _sweep_value] already prices "damage to
## each creature and each player" from both boards and both life totals —
## what dies on their side minus what dies on ours, their life at the
## board scale and ours at the reaper's, a lethal blast at [constant
## LETHAL_WORTH] and one that is lethal to US at minus the same, which is
## the line the Eruption at five life walked over. The [DamageAllEffect]
## built here is the sentence the shared vocabulary would have carried had
## the card been able to use it; nothing is added to the game with it.
func _blast_price(game: MtgGame, n: int) -> float:
	if n <= 0:
		return 0.0
	return _sweep_value(game, DamageAllEffect.new(n).and_each_player(), n)


# ============================================================ the tap policy --
#
# WHAT A TAP IS WORTH, and why a tap SPELL needed its own answer.
#
# Every other targeted card the AI casts can be priced by its victim: a
# Terror is worth what it kills. A tap is worth nothing on its own — the
# same Twiddle is a blow-out or a wasted card depending on WHOSE permanent
# it hits and WHAT STATE that permanent is in. The AI has always known
# this for repeatable ABILITIES (`_ability_option`'s `intent.taps` arm and
# `_best_tap_victim`: their best untapped creature, at their upkeep or
# before our own attack, never at the mana sink because it untaps before it
# matters). It knew none of it for a tap SPELL, which went through the
# generic picker and so aimed at the enemy's most valuable permanent —
# tapped or not, land or not, at whatever moment the spell became
# affordable. That is what "using Twiddle randomly" looked like from the
# outside (owner's playtest, 2026-09-04).
#
# THE POLICY, and it is deliberately two readings and not four:
#
#  1. THEIR UPKEEP (instants only, `_fire_tap_instant`): tap their best
#     untapped creature. It cannot attack this turn and, still tapped,
#     cannot block on ours — the Icy Manipulator play, bought once with a
#     card, and the strongest thing a Twiddle does.
#  2. OUR PRECOMBAT MAIN with an attack ready (`_size_tap`): tap the
#     blocker in the way. Cheaper than the first because it only buys one
#     turn's worth, so it wants a bigger prize to be worth the card.
#
# Everything else is left OUT, on purpose, with the reason:
#  * Tapping their LAND to deny mana. One land is not worth a card, and
#    tapping it on our turn denies nothing at all — it untaps before their
#    main phase. `_tap_denies_something` refuses lands outright.
#  * UNTAPPING our own land as a mana burst. Twiddle costs {U} to untap
#    one land: net zero mana and a card gone. It is only a ritual on a
#    permanent that makes two or more (a Sol Ring, a Mana Vault) — and
#    since campaign 1209r (fai A3, [member AiProfile.casts_keyword_tricks])
#    that one IS read: `keyword_pumps.gd` `mana_burst`, asked first in
#    [method _size_tap], when the mana pays for a spell in hand. An untap
#    that costs no card at all — Ley Druid's {T} — is one more land's mana,
#    and since campaign 1210 ([member AiProfile.untaps_lands_for_mana])
#    the cast ranking counts it so (`land_untaps.gd`).
#  * UNTAPPING our own creature for a surprise block — since campaign
#    1209r (the same knob) read in THEIR declare-attackers step, once the
#    attack is on the table and before blocks: `keyword_pumps.gd` `_meet`.

## The worth a tap has to clear to be worth a whole CARD: a 2/2's board
## value ([method Evaluator.permanent_value] of a 2/2 is 4.0). A Twiddle
## on a Merfolk of the Pearl Trident is a Twiddle thrown away.
const TAP_CARD_BAR := 4.0

## The keyword pumps and the untap tricks (campaign 1209r, fai A3).
const KEYWORD_PUMPS := preload("res://engine/ai/keyword_pumps.gd")
## A land stood back up for its mana (campaign 1210, ftricks T1).
const LAND_UNTAPS := preload("res://engine/ai/land_untaps.gd")
## The untaps [method _try_cast_best]'s ranking counts as mana while it
## runs ([code]land_untaps.gd[/code] `lend`), read by [method _mana_sources]
## and [method _plan_taps]; empty at every other moment.
var _lent_units: Array = []
## The lands picked so far in this "untap up to N lands" resolution
## (`land_untaps.gd` `pick`): `{"stamp": String, "picked": [[id, color], ...]}`.
var _untap_picks: Dictionary = {}


## Would tapping [param inst] actually cost its controller something this
## AI can name? Their untapped creature — and nothing else. A permanent
## that is already tapped loses nothing; a land untaps before it could have
## denied a main phase; one of OUR OWN permanents is never a tap target.
func _tap_denies_something(game: MtgGame, inst: CardInstance) -> bool:
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
		return false
	if inst.controller_id == pid or inst.tapped or inst.is_land():
		return false
	return inst.is_creature()


## Aim a tap SPELL (Twiddle, Word of Binding), or `{}` to hold it. The
## sorcery-speed half of the tap policy above: only in our PRECOMBAT main,
## only with an attack to clear the way for, and only for a prize worth the
## card. Instants that find no use here survive to their upkeep, where
## [method _fire_tap_instant] has the stronger reading.
func _size_tap(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		max_x: int, mode: int) -> Dictionary:
	# THE MANA BURST (campaign 1209r, fai A3, [member
	# AiProfile.casts_keyword_tricks]): an untap on our own tapped Sol Ring
	# or Mana Vault is a ritual when it pays for a spell in hand
	# ([code]keyword_pumps.gd[/code] `mana_burst`); `{}` with the knob off.
	var burst: Dictionary = KEYWORD_PUMPS.mana_burst(game, self, inst, intent)
	if not burst.is_empty():
		return burst
	if game.current_step() != Mtg.Step.MAIN1 or not _has_attackers(game):
		return {}
	# "Tap X target creatures": buy exactly as many as there are blockers
	# worth tapping, never more (CR 601.2c lets the count fall short, but
	# the extra mana would be paid for nothing).
	var x := max_x
	if _tap_count_is_x(inst.data):
		var eligible := 0
		for candidate in game.players[game.opponent_of(pid)].battlefield:
			if _tap_denies_something(game, candidate) \
					and game.target_legal_at(intent.target_spec,
						TargetRef.card(candidate), inst, max_x):
				eligible += 1
		if eligible <= 0:
			return {}
		x = clampi(eligible, 1, max_x)
	var targets = _choose_targets(game, inst, x, mode)   # Array or null
	if targets == null or targets.is_empty():
		return {}
	var worth := 0.0
	for t in targets:
		if t == null or t.is_player:
			continue
		var mark := game.find_instance(t.instance_id)
		if mark != null:
			worth += Evaluator.permanent_value(mark, profile)
	if worth < TAP_CARD_BAR:
		return {}
	# The same 0.4 share `_ability_option` puts on a tap taken on our own
	# turn: it clears a blocker for one attack, no more.
	return {"x": x, "targets": targets, "value": worth * 0.4 + 1.0}


## Does this card's first targeting effect take "X target ..."?
static func _tap_count_is_x(data: CardData) -> bool:
	for e in data.spell_effects:
		if e.target_spec != null:
			return e.target_count_is_x
	return false


## Their upkeep: spend a tap INSTANT on their best untapped creature — it
## cannot attack now and cannot block on our turn. The card-priced twin of
## `_ability_option`'s [constant Moment.UPKEEP] arm.
func _fire_tap_instant(game: MtgGame) -> String:
	if not profile.holds_instants:
		return ""
	var sources := _spell_sources(game)
	var best: CardInstance = null
	var best_mark: CardInstance = null
	var best_worth := TAP_CARD_BAR
	for inst in game.players[pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT) or _choice_modal(inst.data):
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue
		if inst.data.cost.has_x:
			continue   # no sizing model for an X tap at instant speed
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if not intent.is_tap_utility():
			continue
		var surcharge := game.spell_surcharge(pid, inst.data)
		if _plan_taps_from(sources, inst.data.cost, surcharge).is_empty() \
				and not _free_at(inst.data.cost, surcharge):
			continue
		var mark := _best_tap_victim(game, inst, intent.target_spec)
		if mark == null or not _tap_denies_something(game, mark):
			continue
		var worth := Evaluator.permanent_value(mark, profile)
		if worth < best_worth:
			continue
		best = inst
		best_mark = mark
		best_worth = worth
	if best == null:
		return ""
	return _cast_response(game, best, [TargetRef.card(best_mark)], 0,
		"taps %s with %s" % [best_mark.data.card_name, best.data.card_name])


## Would this spell, at its biggest X, kill the opponent outright?
func _lethal_burn(game: MtgGame, intent: EffectIntent, max_x: int) -> bool:
	if intent.target_spec == null:
		return false
	if intent.target_spec.kind != TargetSpec.Kind.ANY \
			and intent.target_spec.kind != TargetSpec.Kind.PLAYER:
		return false
	var life := game.players[game.opponent_of(pid)].life
	# THE LIFE LOSS (Pack 8, 2026-10-03, forecasts_tactics): Kaervek's
	# Spite's five is as lethal as five damage, and nothing prevents it.
	if profile.forecasts_tactics and intent.life_loss > 0 \
			and intent.damage_at(max_x) + intent.life_loss >= life:
		return true
	return intent.damage_at(max_x) >= _life_to_deal(game, game.opponent_of(pid))


## Is this held removal the turn's win (issue #44)? Their life is held up
## by a creature this card takes off the table — an Ali from Cairo — and
## with it gone the attack at hand is lethal: our first main phase then, not
## their end step.
func _opens_the_win(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		max_x: int) -> bool:
	var foe := game.opponent_of(pid)
	if not profile.forecasts_tactics or game.active_player != pid \
			or game.current_step() != Mtg.Step.MAIN1 or not LIFE_FLOORS.holds(game, foe) \
			or not intent.answers_creatures() or intent.target_spec == null:
		return false
	var victim := _best_victim(game, inst, intent, max_x)
	if victim == null or victim.controller_id != foe:
		return false
	var them := game.players[foe]
	if game.value_without_permanent(victim,
			func() -> float: return float(them.min_life_from_damage)) > 0.0:
		return false   # another one still holds it
	var blockers: Array[CardInstance] = []
	for body in _untapped_creatures(game, foe):
		if body != victim:
			blockers.append(body)
	return _damage_through_blocks(game, _attack_candidates(game, foe), blockers, foe) >= them.life


## An instant this seat keeps in hand for a better moment — mage-go's
## `instantToHold` (`heuristic.go:1074-1232`): combat tricks for combat,
## creature removal for their attackers or their end step, card draw for
## their end step. Sorcery-speed profiles (the Apprentice) hold nothing.
func _is_held_instant(inst: CardInstance, intent: EffectIntent) -> bool:
	if not profile.holds_instants or not inst.is_type(Mtg.CardType.INSTANT):
		return false
	# A card whose "modes" are only PAYMENT ROWS is one spell (Pack 8,
	# Spinning Darkness): held like any other of its shape.
	if inst.data.is_modal() and not (profile.forecasts_tactics
			and _payment_rows_only(inst.data)):
		return false
	if intent.sweeper != null or intent.adds_mana or intent.counters or intent.fogs:
		return false
	# A PACK 9 SHAPE WHOSE MOMENT IS OUR FIRST MAIN PHASE (2026-10-06,
	# forecasts_tactics): Stun's "can't block" draws a card, and was held
	# for their end step like a draw — where it stops no block at all.
	if profile.forecasts_tactics and (TEMPEST_SPELLS.main_phase_card(inst.data)
			or URZA_SPELLS.main_phase_card(inst.data)):   # Pack 10: Falter
		return false
	if intent.pumps and not intent.pump_self:
		return true
	# THE IMPULSE (the Mirage bug pass, 2026-10-04, forecasts_tactics):
	# Three Wishes' three cards are playable only until our next turn —
	# fired at their end step, they expire at our upkeep unplayed. Our own
	# main phase casts it (mirage_tactics.gd `role_choice`, `impulse_exile`).
	if profile.forecasts_tactics \
			and MIRAGE_TACTICS.carries_role(inst.data, &"impulse_exile"):
		return false
	if intent.draws > 0 or intent.draws_use_x:
		return true
	if intent.answers_creatures() and intent.target_spec != null \
			and (intent.target_spec.kind == TargetSpec.Kind.ANY
				or intent.target_spec.kind == TargetSpec.Kind.CREATURE):
		return true
	return false


## Dark Ritual's worth: does the mana it makes turn a card in hand from
## unaffordable into affordable this turn?
func _mana_spell_enables(game: MtgGame, ritual: CardInstance, sources: Array) -> bool:
	var net := -ritual.data.cost.mana_value()
	for e in ritual.data.spell_effects:
		if e is AddManaEffect:
			for pair in e.produces:
				net += int(pair[1])
	if net > 0 and profile.forecasts_tactics:
		return _ritual_has_a_use(game, ritual, sources)   # campaign fix-ai-c (w6-10)
	if net <= 0:
		return false
	var available := 0
	for s in sources:
		available += int(s[3])
	for other in game.players[pid].hand:
		if other == ritual or other.is_land() or _is_reactive(other.data):
			continue
		var mv := other.data.cost.mana_value()
		if mv > available and mv <= available + net \
				and Evaluator.card_value(other.data) >= 3.0:
			return true
	return false


## CHANNEL-FIREBALL (2026-09-10, [member AiProfile.reads_lethal_x];
## `docs/forge/casting.md` P6). The gate [method _mana_spell_enables] is
## for Dark Ritual, applied to the spell that sells mana for LIFE: cast it
## only in a step where the life it opens makes an X burn in hand LETHAL.
##
## The bar is deliberately higher than the Ritual's. Dark Ritual is worth
## casting whenever it turns an unaffordable card into an affordable one,
## because the mana costs nothing but the card; this costs LIFE, and life
## spent on a Fireball that does not finish them is life they finish us
## with. Probed at HEAD the pilot cast Channel into an empty board on turn
## three for a card's worth of 3.00 and never paid a point — the card was
## simply thrown away — so with the knob off nothing here runs and that is
## still what happens.
##
## [param sources] is the seat's own list; the life is capped by
## [method _life_for_mana_budget].
func _life_mana_enables(game: MtgGame, spell: CardInstance,
		sources: Array) -> bool:
	return not _lethal_x_off_life(game, spell, sources).is_empty()


## THE X BURN THE LIFE WOULD FINISH THEM WITH, as
## `{inst, x, life}` — or `{}`.
##
## [param spending] is the spell that OPENS the life-for-mana source when
## it is still in hand (Channel on the stack has not resolved, so its own
## cost is charged and it is not itself a candidate), and null once the
## source is open and the only question left is how much life to pay.
##
## Their life is the X to find, and the reach is what the board pays plus
## the life we may spend. Two printed shapes reach a player's life with an
## X and the pool holds one of each behind a Channel: the AIMED burn
## (Fireball, Disintegrate — [method _lethal_burn]'s own test) and the
## SWEEPER THAT HITS PLAYERS (Hurricane, Earthquake), whose X lands on us
## as well and must therefore leave us alive. The only new arithmetic is
## the budget.
func _lethal_x_off_life(game: MtgGame, spending: CardInstance,
		sources: Array) -> Dictionary:
	var budget := _life_for_mana_budget(game)
	if budget <= 0:
		return {}
	var opening := 0
	if spending != null:
		# Channel's own cost is paid out of the same board, so the mana it
		# takes is not there for the burn.
		var plan := _plan_taps_from(sources, spending.data.cost,
			game.spell_surcharge(pid, spending.data),
			game.mana_usage_keys(spending.data, spending))
		if plan.is_empty() and not _cost_is_free(spending.data.cost):
			return {}
		opening = spending.data.cost.mana_value() \
			+ game.spell_surcharge(pid, spending.data)
	var me := game.players[pid]
	var opponent := game.opponent_of(pid)
	var their_life := _life_to_deal(game, opponent)
	if their_life == LIFE_FLOORS.NEVER:
		return {}   # no X reaches it (issue #44)
	for inst in me.hand:
		if inst == spending or inst.is_land() or _choice_modal(inst.data):
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # locked, banned, "cast only ...", or refused this step
		if not inst.data.cost.has_x or inst.data.x_color != 0:
			continue   # "spend only black mana on X": life buys none of it
		var intent := _intent_of(inst)
		# TWO SHAPES REACH A PLAYER'S LIFE WITH AN X, and the pool holds one
		# of each behind a Channel: the AIMED burn (Fireball, Disintegrate)
		# and the SWEEPER THAT HITS PLAYERS (Hurricane, Earthquake), whose
		# damage lands on us as well and therefore has to be survived.
		var aimed := intent.damage_uses_x and intent.target_spec != null \
			and (intent.target_spec.kind == TargetSpec.Kind.ANY
				or intent.target_spec.kind == TargetSpec.Kind.PLAYER) \
			and intent.target_spec.is_legal(game, TargetRef.player(opponent), inst)
		var swept: bool = intent.sweeper is DamageAllEffect \
			and intent.sweeper.hit_players and intent.sweeper.use_x
		if not (aimed or swept):
			continue
		if aimed and intent.self_damage >= me.life - budget:
			continue   # a Psionic Blast that kills us on the way is no win
		var surcharge := game.spell_surcharge(pid, inst.data)
		var keys: Array = game.mana_usage_keys(inst.data, inst)
		# The board's own reach, with Channel's cost already spent out of
		# it, and then the life on top: one life is one colourless mana.
		var reach := _max_affordable_x(game, inst.data.cost,
			surcharge + opening, sources, inst.data.x_color, keys)
		var need: int = their_life - (intent.damage if aimed else 0)
		if need <= reach:
			return {}   # the board already pays for it; no life is owed
		var life := (need - reach) * maxi(inst.data.cost.x_count, 1)
		if life > budget:
			continue
		if swept and me.life - life - need < 1:
			continue   # a Hurricane that kills us with them is not a win
		return {"inst": inst, "x": need, "life": life,
			"targets": [TargetRef.player(opponent)] if aimed else []}
	return {}


## THE LIFE THIS SEAT MAY SELL FOR MANA: everything down to one point,
## less what their board would land on us if we spend the turn on this and
## the spell does not end the game — `life − 1 − their attack`, the cap
## P6 names. [method _damage_after_value_blocks] is the same reading
## [method _in_danger] makes of their clock, so a Fireball is not paid for
## with the life a Serra Angel is about to take.
func _life_for_mana_budget(game: MtgGame) -> int:
	var me := game.players[pid]
	var theirs: Array[CardInstance] = []
	for inst in game.players[game.opponent_of(pid)].battlefield:
		if inst.is_creature() and inst.cur_power > 0 \
				and not inst.has_keyword(Mtg.Keyword.DEFENDER):
			theirs.append(inst)
	var mine: Array[CardInstance] = []
	for inst in me.battlefield:
		if inst.is_creature():
			mine.append(inst)
	var swing := 0
	if not theirs.is_empty():
		swing = _damage_after_value_blocks(game, theirs, mine)
	return maxi(me.life - 1 - swing, 0)


## THE LIFE PAID AND THE BURN FIRED, IN ONE ACTION (2026-09-10,
## [member AiProfile.reads_lethal_x]).
##
## [method MtgGame.pay_life_for_mana] had never been called by any seat in
## this AI's life. It is not a mana ability the planner can model — it is
## an action on the game, taken by the player, with no permanent to tap —
## so the pilot pays it here, itself, and casts in the same call: a seat
## that paid the life and then failed to cast would have burned its own
## life for nothing, and there is no rung at which that is a weakness
## rather than a malfunction.
##
## Everything is checked before a point is paid: the burn is in hand, its
## X reaches their life with the life added, the target is legal, and the
## cast itself is refused-checked the way every other cast in this file is.
func _lethal_life_mana(game: MtgGame) -> String:
	if not profile.reads_lethal_x or not game.players[pid].life_for_mana:
		return ""
	var found := _lethal_x_off_life(game, null, _spell_sources(game))
	if found.is_empty():
		return ""
	var inst: CardInstance = found["inst"]
	var x := int(found["x"])
	var life := int(found["life"])
	var targets: Array = found["targets"]
	if game.cast_refusal(pid, inst, targets, x, 0) != "":
		_refused[str(inst.id)] = true
		return ""
	# THE PLAN BEFORE THE LIFE (review 2026-11-21): the taps are planned
	# with the life's mana counted as floating, and only a plan that covers
	# the spell lets a point be paid. Paid first, a plan that then failed
	# left the life gone and its mana floating to burn.
	if not _plan_covers_with_floating(game, game.spell_cost_for(pid, inst.data, x),
			_generic_x(inst.data, x) + game.spell_surcharge(pid, inst.data),
			game.mana_usage_keys(inst.data, inst), life):
		_refused[str(inst.id)] = true
		return ""
	if game.pay_life_for_mana(pid, life) != "":
		return ""
	if not _plan_and_pay(game, game.spell_cost_for(pid, inst.data, x),
			_generic_x(inst.data, x) + game.spell_surcharge(pid, inst.data),
			game.mana_usage_keys(inst.data, inst)):
		return ""
	if game.cast_spell(pid, inst, targets, x) != "":
		_refused[str(inst.id)] = true
		return ""
	return "paid %d life and cast %s for %d" % [life, inst.data.card_name, x]


## Is the first target [param inst]'s spell asks for the target of an
## effect that harms what it is aimed at ([method _is_harmful]) — the
## damage of a Flare, the mill of a Ray of Erasure — and not of its draw?
func _harm_owns_the_target(inst: CardInstance) -> bool:
	for e in inst.data.spell_effects:
		if e.target_spec != null:
			return _is_harmful(inst, e)
	return false


## The opponent's end step: cast the held instant with the best use, or
## "" to keep holding. Removal at their best creature worth a card, a
## bounce only at something big or dressed in auras, a draw into a thin
## hand, burn at the face when it finishes them or nearly does.
func _fire_held_instant(game: MtgGame) -> String:
	var opponent := game.opponent_of(pid)
	var them := game.players[opponent]
	var me := game.players[pid]
	var sources := _spell_sources(game)
	var best: CardInstance = null
	var best_targets: Array = []
	var best_value := 0.0
	# THE RENT UNDER A FREEZE (2026-09-26, [member AiProfile.pays_the_rent]):
	# their end step is the last call for a held instant because our
	# untap is next — and with the untap step gone it is not, so the Bolt
	# that would tap the Stasis's {U} away waits like a main-phase cast.
	var rent: Dictionary = _rent_reserve(game) if profile.pays_the_rent else {}
	var volley := _burn_volley(game, sources)   # campaign fix-ai-a (w6-3)
	for inst in me.hand:
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if not _is_held_instant(inst, intent) or intent.pumps:
			continue
		if intent.self_damage >= me.life:
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # locked, banned, "cast only ...", or refused this step
		if TEMPEST_SPELLS.held_veto(game, self, inst) or URZA_SPELLS.held_veto(game, self, inst):
			continue   # a Pack 9/10 response, or a draw that skips a turn we cannot spare
		var surcharge := game.spell_surcharge(pid, inst.data)
		# The row the card pays with (Pack 8 — Spinning Darkness's
		# graveyard), the printed cost otherwise.
		var row := _paying_mode(game, inst.data, inst)
		var row_cost: ManaCost = inst.data.cost if row < 0 \
			else game.spell_cost_for(pid, inst.data, 0, row, inst)
		if _plan_taps_from(sources, row_cost, surcharge).is_empty() \
				and not _free_at(row_cost, surcharge):
			continue
		if row >= 0 and game.object_costs_refusal(pid,
				game.spell_object_costs(inst.data, row, pid, inst), inst) != "":
			continue
		var targets: Array = []
		var value := 0.0
		if volley.has(inst.id):
			# THE VOLLEY ([method _burn_volley]): lethal together, at the face.
			targets = [TargetRef.player(opponent)]
			value = LETHAL_WORTH
		elif intent.draws > 0:
			# THE DRAW THAT WINS (2026-09-07): an Ancestral at a library
			# of three is lethal at their next draw step.
			if _decking_draw(game, inst, intent, intent.draws, 0) >= 0:
				targets = [TargetRef.player(opponent)]
				value = LETHAL_WORTH
			elif me.library.size() <= intent.draws \
					or intent.draws > _hand_room(game, Moment.SINK, inst):
				continue
			else:
				if intent.target_spec != null:
					targets = [TargetRef.player(pid)]
					# THE DRAW IS THE RIDER (campaign 2026-11-26): Flare's
					# 1 damage, with "draw a card at the next upkeep" after
					# it, was aimed at our own face by the line above. A
					# target that belongs to a HARMFUL effect is picked the
					# way every other cast picks it.
					if profile.forecasts_tactics and _harm_owns_the_target(inst):
						var picked = _choose_targets(game, inst, 0)
						if picked == null or (picked as Array).is_empty():
							continue
						targets = picked
				value = 3.0 + _draw_need(me.hand.size())
		elif intent.answers_creatures():
			var victim := _best_victim(game, inst, intent, 0)
			if victim != null:
				var worth := Evaluator.permanent_value(victim, profile) \
					+ LIFE_FLOORS.worth(game, victim, profile)
				var bar := 3.0
				if intent.bounces and not intent.removes and intent.damage == 0 \
						and victim.attachments.is_empty():
					bar = 6.0
				if worth >= bar:
					targets = [TargetRef.card(victim)]
					value = worth + 1.0
			if targets.is_empty() and intent.damage > 0 \
					and intent.target_spec.is_legal(game, TargetRef.player(opponent), inst):
				var to_win := _life_to_deal(game, opponent)
				if intent.damage >= to_win:
					targets = [TargetRef.player(opponent)]
					value = LETHAL_WORTH
				elif to_win <= intent.damage * 2:
					targets = [TargetRef.player(opponent)]
					value = intent.damage * 0.75 + 2.0
		if targets.is_empty() and value <= 0.0:
			continue
		value -= intent.self_damage * 0.5
		if not rent.is_empty() and value < float(rent["value"]) * 1.5 \
				and _plan_taps_from(sources, _combined_cost(inst.data.cost, rent["cost"]),
					surcharge).is_empty():
			continue   # the Stasis's {U} is not mana about to be wasted
		if row >= 0:
			value -= ALLIANCES_TACTICS.object_price(game, self, inst,
				game.spell_object_costs(inst.data, row, pid, inst))
		if value > best_value:
			best = inst
			best_targets = targets
			best_value = value
	if best == null:
		return ""
	return _cast_response(game, best, best_targets, maxi(_paying_mode(game, best.data, best), 0),
		"cast %s at end of turn" % best.data.card_name)


# ====================================================== phase 2: responses --

## One instant-speed response, or "" to pass. The structural guard: if the
## TOP of the stack is our own object, we always wait for it to resolve —
## which both prevents response loops (state hasn't changed yet, so the
## same response would fire again) and is simply correct Magic.
func _respond_action(game: MtgGame) -> String:
	if not game.stack.is_empty() and game.stack.back().controller == pid:
		# ...but a forced sacrifice of our own waiting there is our doomed
		# permanent's last chance to act (campaign 2026-10-13 f-sac,
		# [method _c2s_last_use]); "" with the gate off.
		var last := _c2s_last_use(game)
		if last == "" and profile.forecasts_tactics: last = SPELL_TIMING.respond_own(game, self)   # the regeneration that takes their dying creature (spell_timing.gd)
		if last == "" and profile.answers_dooms: last = _save_from_the_stack(game, true)   # our own doom on our own permanent (doom_reads.gd)
		if last == "" and profile.feeds_extruders: last = OUTLET_PICKS.feed_echo(game, self)   # the echo we let go, fed to Extruder (outlet_picks.gd)
		return last
	if profile.mistake_chance > 0.0 and game.rng.randf() < profile.mistake_chance \
			and not _fumble_spares_the_pool(game):   # campaign fix-ai-c (w6-6)
		return ""   # a fumbled reaction is no reaction
	# THE PLAN'S BREATHS BEFORE THE SPELLS (campaign 2026-12-11, fplay P3;
	# [member AiProfile.pumps_before_spells]). A block or an attack was
	# declared on breaths; with the stack empty they are bought before any
	# arm below may cast a spell with their mana (0.70.18 put them ahead of
	# our abilities only). The spells then judge the board the breaths
	# made. With their spell on the stack, the answers to it come first.
	if profile.pumps_before_spells and game.stack.is_empty() \
			and not game.combat.attackers.is_empty():
		var owed_first := _combat_planned_pumps(game)
		if owed_first != "":
			return owed_first
	# THE COUNTER FIRST (gap review 2026-11-10, r1b-1; forecasts_tactics):
	# ahead of EVERY per-set special-spell arm below — Portal / Second Age,
	# Alliances, Ice Age and Homelands alike. Each arm ran first and spent
	# what it liked in response to anything, so a Diabolic Edict at their
	# Bears ate the Island a Counterspell held for their Fireball for 20,
	# and a Ray of Command or a Broken Visage did the same to a lethal Bolt.
	# A spell the counter does not answer (under the bar, nothing in hand
	# to counter it, the mana not there) falls through to the arms as
	# before. Ahead of the counter only THE REDIRECT THAT WINS (the lead's
	# ruling: a response that wins beats one that only saves — a Deflection
	# that sends their lethal spell into their own face, ice_age_tactics.gd
	# `winning_redirect`). The gate off keeps the null arm's order: the arms
	# (of which only Ice Age's answers there), then the counter.
	var counter_first := profile.forecasts_tactics
	if counter_first:
		var winning: String = ICE_AGE_TACTICS.winning_redirect(game, self)
		if winning != "":
			return winning
		var countered := _try_counter(game)
		if countered != "":
			return countered
	var portal_response := PORTAL_TACTICS.special_spell(game, self)
	if portal_response != "": return portal_response
	var alliances_response := ALLIANCES_TACTICS.special_spell(game, self, true)
	if alliances_response != "": return alliances_response
	var ice_response: String = ICE_AGE_TACTICS.respond(game, self)
	if ice_response != "": return ice_response
	var homelands_response: String = HOMELANDS_TACTICS.respond(game, self)
	if homelands_response != "": return homelands_response
	if not counter_first:
		var counter := _try_counter(game)
		if counter != "":
			return counter
	# THE MIRAGE BLOCK'S MOMENTS (Pack 8, 2026-10-03): phasing out of a
	# removal spell or a lost combat, their attacker before blocks, their
	# blocker at our beginning of combat (mirage_tactics.gd `respond`).
	var mirage := MIRAGE_TACTICS.respond(game, self)
	if mirage != "":
		return mirage
	# THE TEMPEST BLOCK'S SPELL MOMENTS (Pack 9, 2026-10-06): a redirect,
	# a team regeneration, a coin fog, a doomed pump or a growing shield in
	# a declared combat; a growing shield or a player-spell retarget on the
	# stack; "can't attack" at their beginning of combat
	# (tempest_spells.gd `respond`).
	var tempest := TEMPEST_SPELLS.respond(game, self)
	if tempest != "":
		return tempest
	# THE URZA BLOCK'S (Pack 10): Humble and Redeem in a declared combat
	# (urza_spells.gd `respond`).
	var urza := URZA_SPELLS.respond(game, self)
	if urza != "":
		return urza
	# THE COMBAT SPELL IN ITS COMBAT (player report 2026-11-26,
	# spell_timing.gd `respond`): "each attacking creature" once they attack.
	var timed: String = SPELL_TIMING.respond(game, self)
	if timed == "": timed = COMBAT_READS.ambush(game, self)   # bodies made for one block (combat_reads.gd)
	if timed != "":
		return timed
	# The block's planned breaths before any ability of ours in combat
	# spends their mana (0.70.18, combat_reads.gd; see _combat_planned_pumps).
	if profile.forecasts_tactics and not game.combat.attackers.is_empty():
		var planned := _combat_planned_pumps(game)
		if planned != "": return planned
	var heads := HEAD_SHIELDS.respond(game, self)   # a Rock Hydra's shields (head_shields.gd)
	if heads != "": return heads
	var expansion := _try_activate(game, Moment.RESPONSE)
	if expansion != "": return expansion
	if profile.uses_tactical_effects:
		var tactical := _tactical_response(game)
		if tactical != "":
			return tactical
	# Something of theirs on the stack aimed at one of ours: a regeneration
	# shield or a pump in response (mage-go's "opponent stack threat" arm).
	var saved := _save_from_the_stack(game)
	if saved != "":
		return saved
	var response := ""
	if not game.combat.attackers.is_empty():
		# THE BLOCK THAT WAS DECLARED IS PAID FOR BEFORE ANYTHING ELSE OF
		# OURS SPENDS THE MANA (2026-09-10) — see [method
		# _combat_planned_pumps]. Below Sorcerer there is no plan and this
		# returns "" without looking at the board, so the null is the null.
		var owed := _combat_planned_pumps(game)
		if owed != "":
			return owed
		var shield := _combat_regeneration(game)
		if shield == "" and profile.answers_dooms: shield = DOOM_READS.shield_ahead(game, self)   # the 1997 answer's doom, shielded before its step (doom_reads.gd)
		if shield != "":
			return shield
		var pumped := _combat_self_pumps(game)
		if pumped != "":
			return pumped
		response = TAPPED_BLOCKS.respond(game, self)   # 1997: a ping or a fight, their blocker tapped (tapped_blocks.gd)
		if response != "":
			return response
		if game.active_player != pid:
			response = _defensive_combat_response(game)
		else:
			response = _offensive_combat_response(game)
		# JUMP, FIRST STRIKE, TRAMPLE, AND THE UNTAP THAT STANDS A BLOCKER
		# UP (campaign 1209r, fai A3, [member AiProfile.casts_keyword_tricks];
		# keyword_pumps.gd): "" with the knob off.
		if response == "":
			response = KEYWORD_PUMPS.respond(game, self)
	# THE OPPONENT'S TURN, empty stack: the two moments the ability scorer
	# keys on (their upkeep, their end step) and the last call for a held
	# instant before our own untap.
	elif game.active_player != pid and game.stack.is_empty():
		match game.current_step():
			Mtg.Step.UPKEEP:
				# The tap policy's strongest reading (see "the tap policy"):
				# a tap laid down HERE holds through their turn and ours.
				response = _fire_tap_instant(game)
				# The floating bans (Pack 8: Solfatara, Abeyance) — their
				# turn's lands and instants, as it begins.
				if response == "" and profile.forecasts_tactics:
					response = MIRAGE_TACTICS.upkeep_ban(game, self)
				if response == "":
					response = _try_activate(game, Moment.UPKEEP)
			Mtg.Step.COMBAT_BEGIN:
				# THE LAST MOMENT BEFORE THEY DECLARE (2026-09-26): the
				# conscription's, and the untap's — see
				# [method _pre_attack_option].
				response = _try_activate(game, Moment.PRE_ATTACK)
			Mtg.Step.END:
				response = _end_of_their_turn(game)
	# OUR OWN END STEP over the hand size (campaign fix-ai-a, w2-8): the
	# instant the cleanup would discard is fired first.
	elif game.active_player == pid and game.stack.is_empty() \
			and game.current_step() == Mtg.Step.END:
		response = _fire_surplus_instants(game)
	if response != "":
		return response
	# LAST, after every responder above has had its say and declined: the
	# spell whose only legal moment is one of these (see "the window
	# caster" below). Last because each responder above HOLDS what it is
	# for — the counter for the threat, the Fog for the lethal swing, the
	# Bolt for the end step — and a general caster that ran first would
	# spend the mana they are waiting on.
	var window := _cast_in_window(game)
	if window == "" and profile.commands_last_answer:
		window = SPELL_TIMING.command_last(game, self)   # the last answer, after every other (spell_timing.gd)
	return window


## The opponent's end step: everything still in hand or open that would
## be wasted by our untap step. Held instants first (a Bolt at their best
## creature, an Ancestral into a thin hand), then the mana sinks.
func _end_of_their_turn(game: MtgGame) -> String:
	var fired := _fire_held_instant(game)
	if fired != "":
		return fired
	# A ransom due before our upkeep (Pack 8, Sabertooth Cobra).
	var ransom := MIRAGE_TACTICS.pay_ransom(game, self)
	if ransom != "":
		return ransom
	# The flash creature that waited out our main phase (Pack 8).
	var flashed := MIRAGE_TACTICS.end_step_flash(game, self)
	if flashed != "":
		return flashed
	var diamond := MIRAGE_TACTICS.lion_eye_action(game, self, Moment.SINK)
	if diamond != "":
		return diamond
	var banked: String = MANA_STORES.bank(game, self)   # a storage land left standing banks again (mana_stores.gd)
	if banked != "":
		return banked
	var sunk := _try_activate(game, Moment.SINK)
	if sunk != "":
		return sunk
	# Lands a Power Surge would count at our untap, tapped for nothing
	# where that is free (player report 2, 2026-11-26; own_goal.gd).
	return OWN_GOAL.idle_dump(game, self)


# ==================================================== the window caster --
#
# THE CARDS WITH A MOMENT (2026-09-06). Twelve cards in this pool carry a
# "Cast this spell only ..." rider that keeps them out of their caster's
# own main phase altogether — Festival at an opponent's upkeep, Siren's
# Call before they declare attackers, Reset once they are past their
# upkeep, Teleport in a declare-attackers step, Blaze of Glory and
# Disharmony before blockers, False Orders in the declare-blockers step —
# and until this landed every one of them sat in hand for the whole duel:
# [method _try_cast_best] runs only in our own main phase, where the
# rider refuses them, and nothing outside it asked (docs/ROADMAP.md, the
# dead-card sweep's class 1).
#
# THE GATE IS THE CLASS ITSELF, and it is the safest one there is. A card
# is this arm's only if [method MtgGame.rider_admits_own_main] says its
# rider would refuse it in BOTH of our main phases — so Berserk and Rapid
# Fire, which the planner may cast in our first main, stay the planner's,
# and nothing an existing responder holds can be reached at all: a
# counterspell, a Fog, a Bolt, a Giant Growth has no rider. The second
# fence, [method _claimed_by_a_responder], says the same thing
# structurally, so a rider added to a removal spell some day still could
# not be fired from here out of turn.
#
# THE PRICE IS THE BOARD'S. Every card the gate admits is a card-local
# effect the intent reader cannot express, and what it does is done to
# THE COMBAT it is cast into rather than to a target; so
# [constant EffectIntent.WINDOW_SHAPES] names the shape and
# [method _window_worth] prices the shape from the board, with the
# primitives the attack and block planners already use (one blocker per
# attacker, [method _dies_to], [method _face_damage_value]). A shape it
# has no reading for is not cast — risk first. The bar is the card's own
# worth ([method Evaluator.card_value]): a Siren's Call that kills a 2/2
# is a card for a card, and a Festival that stops two damage at twenty
# life is a card for nothing.
#
# THE 1997 GAME had no policy for these beyond legality. The Manalink AI
# speculates every card whose EVENT_CAN_CAST handler admits the phase
# (`functions/ai.c`, ai_decision_phase: dispatch EVENT_SHOULD_AI_PLAY,
# keep the line with the better ai_opinion_of_gamestate), and the card
# functions answer only "may this be cast now" (unlimited.c,
# card_sirens_call: `current_turn != player && current_phase <
# PHASE_DECLARE_ATTACKERS`; the_dark.c, card_festival; legends.c,
# card_reset). Legality from the card, the decision from a whole-state
# opinion after trying it — which is this arm's shape too, with the
# engine's own [method MtgGame.cast_refusal] as the card's answer and a
# one-ply reading of the board in place of the speculation.

## One window cast, or "" — the last arm of [method _respond_action].
func _cast_in_window(game: MtgGame) -> String:
	if not profile.casts_timed_spells:
		return ""
	var me := game.players[pid]
	var sources: Array = []
	var reserve: Dictionary = {}
	var looked := false
	var best: CardInstance = null
	var best_targets: Array = []
	var best_value := 0.0
	for inst in me.hand:
		if not inst.is_type(Mtg.CardType.INSTANT) \
				or not inst.data.cast_condition.is_valid():
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # refused this step, locked, banned, or the rider says not now
		if game.rider_admits_own_main(pid, inst):
			continue   # the main-phase planner's card, whatever the rider allows tonight
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if _claimed_by_a_responder(inst.data, intent):
			continue
		# Nothing below taps a land, so the sources and the reserve are the
		# same for every candidate — and most priority rounds never get
		# this far, so neither is built until one does.
		if not looked:
			sources = _spell_sources(game)
			reserve = _held_reserve(game)
			looked = true
		var surcharge := game.spell_surcharge(pid, inst.data)
		if _plan_taps_from(sources, inst.data.cost, surcharge,
				game.mana_usage_keys(inst.data, inst)).is_empty() \
				and not _free_at(inst.data.cost, surcharge):
			continue
		var worth := _window_worth(game, inst, intent, reserve)   # {} = no reading, or not tonight
		if worth.is_empty():
			continue
		var value: float = worth["value"]
		if value < Evaluator.card_value(inst.data):
			continue
		# Mana kept open for a held instant or a counter — the 1.5x rule of
		# [method _try_cast_best]: a window cast that would tap us out of
		# it must be worth half again as much. Except the one shape whose
		# whole worth is that reserve: a Reset is cast BECAUSE the held
		# card cannot be paid for tonight, and untapping the lands is what
		# pays for it.
		if not reserve.is_empty() and value < float(reserve["value"]) * 1.5 \
				and intent.window != EffectIntent.Shape.UNTAPS_LANDS \
				and _plan_taps_from(sources, _combined_cost(inst.data.cost, reserve["cost"]),
					surcharge).is_empty():
			continue
		var targets: Array = worth["targets"]
		if game.cast_refusal(pid, inst, targets) != "":
			continue
		if value > best_value:
			best = inst
			best_targets = targets
			best_value = value
	if best == null:
		return ""
	return _cast_response(game, best, best_targets, 0,
		"cast %s in its window" % best.data.card_name)


## Does an existing responder HOLD this instant for a moment of its own?
## The counter and the Fog ([method _is_reactive]), the shield, the
## ritual, the sweeper and the animation ([method _try_cast_best]'s), the
## removal, the draw and the face burn ([method _fire_held_instant],
## [method _find_instant_removal_for]), the tap ([method
## _fire_tap_instant]), the stat pump and the X pump ([method
## _find_pump_instant], [method _find_x_power_pump], [method
## _combat_self_pumps]). Structural, like the readers it names: the
## window caster fires nothing that any of them could.
func _claimed_by_a_responder(data: CardData, intent: EffectIntent) -> bool:
	if _is_reactive(data) or _choice_modal(data):
		return true
	if intent.counters or intent.fogs or intent.regenerates or intent.adds_mana:
		return true
	if intent.sweeper != null or intent.animates != null:
		return true
	if intent.answers_creatures() or intent.draws > 0 or intent.draws_use_x:
		return true
	if intent.taps or intent.untaps:
		return true
	if intent.pumps and (intent.pump_toughness > 0 or intent.pump_uses_x
			or intent.pump_self):
		return true
	return false


## What [param inst] is worth cast into THIS moment: `{targets, value}`,
## or `{}` when the arm has no reading for its shape or the board gives
## the shape nothing to do. [param reserve] is [method _held_reserve]'s
## answer, already built by the caller. The value is on [Evaluator]'s
## stat scale, the way every other price in this file is.
func _window_worth(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		reserve: Dictionary) -> Dictionary:
	var theirs := game.active_player != pid
	match intent.window:
		EffectIntent.Shape.STOPS_ATTACKS:
			return _worth_stopping_attacks(game) if theirs else {}
		EffectIntent.Shape.FORCES_ATTACKS:
			return _worth_forcing_attacks(game) if theirs else {}
		EffectIntent.Shape.UNTAPS_LANDS:
			return _worth_untapping_lands(game, reserve) if theirs else {}
		EffectIntent.Shape.STEALS_ATTACKER:
			return _worth_stealing_an_attacker(game) if theirs else {}
		EffectIntent.Shape.CONSCRIPTS_BLOCKER:
			return _worth_conscripting_a_blocker(game) if theirs else {}
		EffectIntent.Shape.PULLS_BLOCKER:
			return {} if theirs else _worth_pulling_a_blocker(game)
	# Teleport's shape is read from the effect rather than from a row: a
	# pump that grants UNBLOCKABLE and nothing else.
	if intent.pumps and intent.pump_keywords.has(Mtg.Keyword.UNBLOCKABLE) \
			and intent.pump_power == 0 and intent.pump_toughness == 0:
		return {} if theirs else _worth_unblockable(game, inst)
	return {}


## Untapped creatures [param of_pid] controls — the bodies that could
## attack or block this turn, before any legality question.
func _untapped_creatures(game: MtgGame, of_pid: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for inst in game.players[of_pid].battlefield:
		if inst.is_creature() and not inst.tapped:
			out.append(inst)
	return out


## The declared attackers still on the battlefield.
func _declared_attackers(game: MtgGame) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD:
			out.append(attacker)
	return out


## STOPS_ATTACKS (Festival, their upkeep): a Fog cast before the swing,
## priced by the Fog's own rule — what their whole attack would land on
## us after our best one-blocker-per-attacker answer, worth casting at
## the same seven-or-lethal bar [method _defensive_combat_response] holds
## the Fog to, and the game itself when the swing is lethal.
func _worth_stopping_attacks(game: MtgGame) -> Dictionary:
	var me := game.players[pid]
	var opponent := game.opponent_of(pid)
	var could_attack: Array[CardInstance] = []
	for inst in _untapped_creatures(game, opponent):
		if CombatState.attack_illegality(game, inst, pid) == "":
			could_attack.append(inst)
	var through := _damage_through_blocks(game, could_attack,
		_untapped_creatures(game, pid), pid)
	if through < mini(me.life, 7):
		return {}
	var value: float = LETHAL_WORTH if through >= me.life \
		else _face_damage_value(game, through, pid)
	return {"targets": [], "value": value}


## FORCES_ATTACKS (Siren's Call, their turn before attackers): every
## non-Wall creature they held since the turn began attacks or dies at
## the end step. What we gain is what the forced swing costs them — the
## bodies that cannot attack at all (tapped, defender, a Serpent with no
## Island to swim to), and the ones our blockers kill and survive or
## trade up against, one blocker each — less what lands on us through
## the rest. Never when the rest is lethal: a card that forces the
## attack that kills us is not a card.
func _worth_forcing_attacks(game: MtgGame) -> Dictionary:
	var me := game.players[pid]
	var opponent := game.opponent_of(pid)
	var gain := 0.0
	var forced: Array[CardInstance] = []
	for inst in game.players[opponent].battlefield:
		if not inst.is_creature() or inst.has_subtype("wall") or inst.summoning_sick:
			continue
		if CombatState.attack_illegality(game, inst, pid) != "":
			gain += Evaluator.permanent_value(inst, profile)   # dies at the end step
		else:
			forced.append(inst)
	forced.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
	var free := _untapped_creatures(game, pid)
	var used: Dictionary = {}
	var through := 0
	for attacker in forced:
		var worth := Evaluator.permanent_value(attacker, profile)
		var best_gain := 0.0
		var best_blocker: CardInstance = null
		for blocker in free:
			if used.has(blocker.id) \
					or CombatState.block_illegality(game, blocker, attacker, pid) != "":
				continue
			if not _dies_to(game, attacker, blocker):
				continue
			var trade := worth
			if _dies_to(game, blocker, attacker):
				trade -= Evaluator.permanent_value(blocker, profile)
			if trade > best_gain:
				best_gain = trade
				best_blocker = blocker
		if best_blocker != null:
			used[best_blocker.id] = true
			gain += best_gain
		else:
			through += attacker.cur_power
	if through >= me.life:
		return {}
	var value := gain - _face_damage_value(game, through, pid)
	if value <= 0.0:
		return {}
	return {"targets": [], "value": value}


## THE MOMENT BEFORE THEY DECLARE (2026-09-26). Their beginning of
## combat is the last priority before attackers are declared, and until
## today nothing of ours was asked anything there: the Nettling Imp,
## Norritt and Arcum's Whistle sat untapped through every duel because
## the only windows the ability scorer knew were their upkeep and their
## end step, and "activate only before attackers are declared" is
## neither. So, like their combat is a sweeper's moment and nobody
## else's, this moment offers exactly two shapes and prices each from
## the board in front of it: a CONSCRIPTION ([member
## EffectIntent.conscripts_attacker], [method _conscription_option]),
## and an UNTAP aimed at a creature ([method _untap_blocker_option]) —
## the Norritt's other ability, standing back up a blocker of ours that
## their Icy Manipulator laid down. Gated by [member
## AiProfile.casts_timed_spells], the capability that knows a moment on
## the other side of the table exists at all.
func _pre_attack_option(game: MtgGame, inst: CardInstance, index: int) -> Dictionary:
	if not profile.casts_timed_spells or game.active_player == pid \
			or game.current_step() != Mtg.Step.COMBAT_BEGIN \
			or not game.combat.attackers.is_empty():
		return {}
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var intent := EffectIntent.read(ability.effects, inst.data.card_name)
	if intent.target_spec == null:
		return {}
	if intent.conscripts_attacker:
		return _conscription_option(game, inst, index, intent)
	if intent.untaps and not intent.unknown and ability.effects.size() == 1:
		return _untap_blocker_option(game, inst, index, intent)
	return {}


## THE CONSCRIPTION, priced the way a Siren's Call is ([method
## _worth_forcing_attacks]) for ONE body of theirs, the one it is worth
## most against. Two readings, the Imp's own two clauses:
##
## (a) A creature that CANNOT attack this turn — tapped for mana or an
##     ability in their first main phase, a defender, a "can't attack" —
##     is destroyed at their end step. Gain: the body, unless it is
##     indestructible or a shield is in reach ([method _shieldable]).
## (b) A creature that can attack MUST, or is destroyed: gain is the
##     Siren's Call arithmetic for that one body — the best untapped
##     blocker of ours that kills it, less the blocker if it dies too.
##     A body no blocker of ours can punish is never conscripted: a swing
##     we cannot answer is a swing we did not want to order.
##
## And the RANSOM (Arcum's Whistle: "unless that creature's controller
## pays {X}"): read through [method _their_open_mana], our fair public
## seat — a Whistle they can pay to ignore is a Whistle they will ignore,
## so it waits for a turn they are tapped low. Never while their whole
## board attacking would be lethal (forcing one more body into a swing
## that already kills us buys nothing), never on our own turn (the
## card's own rider, and the summoning-sick body they just cast is not
## a legal target anyway — CR: "controlled continuously since the
## beginning of the turn").
##
## The price is the moment's own bar plus the standard mana price; a
## {T} on a creature source is a blocker fewer this combat, half a
## point. Public information only: their battlefield, their open mana
## through our seat, our own board.
func _conscription_option(game: MtgGame, inst: CardInstance, index: int,
		intent: EffectIntent) -> Dictionary:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var me := game.players[pid]
	var opponent := game.opponent_of(pid)
	var open := _their_open_mana(game, opponent)
	var through := 0
	for theirs in game.players[opponent].battlefield:
		if theirs.is_creature() and CombatState.attack_illegality(game, theirs, pid) == "":
			through += maxi(theirs.cur_power, 0)
	if through >= me.life:
		return {}
	var free := _untapped_creatures(game, pid)
	var best: CardInstance = null
	var best_gain := 0.0
	var best_ref: TargetRef = null
	for ref in intent.target_spec.legal_targets(game, inst):
		var victim := game.find_instance(ref.instance_id)
		if victim == null or victim.controller_id != opponent or not victim.is_creature():
			continue
		# The ransom is its public mana value: a face-down creature's is 0
		# (CR 708.2), and the printed cost under a mask is hidden (rule 8).
		if intent.conscription_ransom == "mana_value" \
				and open >= game.mana_value_of(victim):
			continue
		var gain := 0.0
		if CombatState.attack_illegality(game, victim, pid) != "":
			if victim.cur_indestructible or _shieldable(game, victim):
				continue
			gain = Evaluator.permanent_value(victim, profile)
		else:
			var worth := Evaluator.permanent_value(victim, profile)
			for blocker in free:
				if blocker == inst and ability.tap_cost:
					continue   # the source taps to order the attack; it blocks nothing
				if CombatState.block_illegality(game, blocker, victim, pid) != "" \
						or not _dies_to(game, victim, blocker):
					continue
				var trade := worth
				if _dies_to(game, blocker, victim):
					trade -= Evaluator.permanent_value(blocker, profile)
				gain = maxf(gain, trade)
		if gain > best_gain:
			best_gain = gain
			best = victim
			best_ref = ref
	if best == null:
		return {}
	var price: float = maxf(ability.cost.mana_value() - 1, 0) * 0.5
	if ability.tap_cost and inst.is_creature() and not inst.tapped:
		price += 0.5   # a blocker fewer this combat
	return {"inst": inst, "index": index, "targets": [best_ref],
		"value": best_gain - price, "bar": ABILITY_BAR_UPKEEP}


## AN UNTAP AIMED AT A CREATURE, before they declare: worth what the
## body of ours it stands back up would do as a blocker — a share of its
## worth ([method Evaluator.permanent_value]), when they have an
## attacker for it to meet. Ours only, and only a tapped one: an untap
## aimed at THEIR creature hands them an attacker. The Norritt's second
## ability, and any other "untap target creature" the pool prints; the
## conscription wins the Norritt's tap when both are on offer, because
## the body it destroys is worth more than the block it enables.
func _untap_blocker_option(game: MtgGame, inst: CardInstance, index: int,
		intent: EffectIntent) -> Dictionary:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var opponent := game.opponent_of(pid)
	var attackers := 0
	for theirs in game.players[opponent].battlefield:
		if theirs.is_creature() and CombatState.attack_illegality(game, theirs, pid) == "":
			attackers += 1
	if attackers == 0:
		return {}
	var best: CardInstance = null
	var best_ref: TargetRef = null
	for ref in intent.target_spec.legal_targets(game, inst):
		var ours := game.find_instance(ref.instance_id)
		if ours == null or ours.controller_id != pid or not ours.is_creature() \
				or not ours.tapped or ours == inst:
			continue
		if best == null or Evaluator.permanent_value(ours, profile) \
				> Evaluator.permanent_value(best, profile):
			best = ours
			best_ref = ref
	if best == null:
		return {}
	var price: float = maxf(ability.cost.mana_value() - 1, 0) * 0.5
	if ability.tap_cost and inst.is_creature() and not inst.tapped:
		price += 0.5
	return {"inst": inst, "index": index, "targets": [best_ref],
		"value": Evaluator.permanent_value(best, profile) * 0.4 - price,
		"bar": ABILITY_BAR_UPKEEP}


## UNTAPS_LANDS (Reset, their turn past their upkeep): every land we
## control untaps, the two that paid for it included, so the mana it
## returns is exactly the lands that were tapped — and mana is worth
## what it lets us cast ([method _mana_spell_enables]' rule for the
## ritual). Worth a card only when something in hand is WAITING for it:
## the held instant or the counter [method _held_reserve] names.
func _worth_untapping_lands(game: MtgGame, reserve: Dictionary) -> Dictionary:
	if reserve.is_empty():
		return {}
	var tapped := 0
	for inst in game.players[pid].battlefield:
		if inst.is_land() and inst.tapped:
			tapped += 1
	if tapped == 0:
		return {}
	return {"targets": [], "value": float(tapped)}


## STEALS_ATTACKER (Disharmony, their declare-attackers step): their
## attacker leaves combat untapped and is ours until the end of the turn
## — half a body's worth of it (it cannot attack for us, but it can
## block) plus the damage it was bringing, priced the way [method
## _defensive_combat_response] prices an attacker worth killing, and
## the game itself when it is the one that makes the swing lethal.
func _worth_stealing_an_attacker(game: MtgGame) -> Dictionary:
	var me := game.players[pid]
	var attackers := _declared_attackers(game)
	var blockers := _untapped_creatures(game, pid)
	var through := _damage_through_blocks(game, attackers, blockers, pid)
	var incoming := 0
	for attacker in attackers:
		incoming += attacker.cur_power
	var best: CardInstance = null
	var best_value := 0.0
	for attacker in attackers:
		var value := Evaluator.permanent_value(attacker, profile) * 0.5
		if through >= me.life:
			var rest: Array[CardInstance] = attackers.duplicate()
			rest.erase(attacker)
			var stolen_blockers: Array[CardInstance] = blockers.duplicate()
			stolen_blockers.append(attacker)
			if _damage_through_blocks(game, rest, stolen_blockers, pid) < me.life:
				value += LETHAL_WORTH
		else:
			value += attacker.cur_power * (1.0 if me.life - incoming <= 10 else 0.34)
		if value > best_value:
			best = attacker
			best_value = value
	if best == null:
		return {}
	return {"targets": [TargetRef.card(best)], "value": best_value}


## CONSCRIPTS_BLOCKER (Blaze of Glory, their declare-attackers step): one
## creature of ours blocks every attacker it can reach. Its worth is what
## it stops beyond what our ordinary one-blocker-per-attacker answer
## already stopped, plus the attackers its power kills (dealt biggest
## first, the way [method order_blockers] orders damage), less the body
## itself when the sum of their power gets through its toughness. Two
## attackers in reach at least — a single block needs no Blaze.
func _worth_conscripting_a_blocker(game: MtgGame) -> Dictionary:
	var attackers := _declared_attackers(game)
	var blockers := _untapped_creatures(game, pid)
	var through_now := _damage_through_blocks(game, attackers, blockers, pid)
	var best: CardInstance = null
	var best_value := 0.0
	for conscript in blockers:
		var reach: Array[CardInstance] = []
		var rest: Array[CardInstance] = []
		var taken := 0
		for attacker in attackers:
			if CombatState.block_illegality(game, conscript, attacker, pid) == "":
				reach.append(attacker)
				taken += attacker.cur_power
			else:
				rest.append(attacker)
		if reach.size() < 2:
			continue
		var others: Array[CardInstance] = blockers.duplicate()
		others.erase(conscript)
		var stopped := through_now - _damage_through_blocks(game, rest, others, pid)
		var value := _face_damage_value(game, stopped, pid)
		reach.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
			return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
		var power_left := conscript.cur_power
		for attacker in reach:
			var needed := attacker.cur_toughness - attacker.damage
			if needed <= 0 or needed > power_left or attacker.cur_indestructible \
					or _shieldable(game, attacker):
				continue
			power_left -= needed
			value += Evaluator.permanent_value(attacker, profile)
		if taken >= conscript.cur_toughness - conscript.damage \
				and not conscript.cur_indestructible and not _shieldable(game, conscript):
			value -= Evaluator.permanent_value(conscript, profile)
		if value > best_value:
			best = conscript
			best_value = value
	if best == null:
		return {}
	return {"targets": [TargetRef.card(best)], "value": best_value}


## PULLS_BLOCKER (False Orders, our declare-blockers step): the one
## creature blocking one of our attackers alone leaves the block, and
## the attacker connects. "You may have it block an attacking creature
## of your choice" is answered through the option funnel with the card's
## own hint — our smallest attacker that is not being blocked, the freed
## one included — so the price is the whole exchange: the freed
## attacker's damage and its life, less the attacker the blocker lands
## on instead. A pull whose hint would put the blocker straight back
## where it was is worth nothing and is not made.
func _worth_pulling_a_blocker(game: MtgGame) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var them := game.players[opponent]
	var attackers := _declared_attackers(game)
	var unblocked: Array[CardInstance] = []
	var landing_total := 0
	for attacker in attackers:
		if not game.combat.was_blocked(game.combat.band_of(attacker.id)):
			unblocked.append(attacker)
			landing_total += attacker.cur_power
	var best: CardInstance = null
	var best_value := 0.0
	for attacker in attackers:
		var blockers := game.combat.blockers_of(attacker.id)
		if blockers.size() != 1:
			continue
		var blocker := game.find_instance(blockers[0])
		if blocker == null or blocker.zone != Mtg.Zone.BATTLEFIELD \
				or blocker.controller_id != opponent:
			continue
		# Where the hint sends it once the freed attacker is unblocked too.
		var landing: CardInstance = attacker
		for other in unblocked:
			if other.cur_power < landing.cur_power:
				landing = other
		if landing == attacker:
			continue
		var value := _face_damage_value(game, attacker.cur_power, opponent) \
			- _face_damage_value(game, landing.cur_power, opponent)
		if _dies_to(game, attacker, blocker):
			value += Evaluator.permanent_value(attacker, profile)
		if _dies_to(game, blocker, attacker):
			value -= Evaluator.permanent_value(blocker, profile)
		if _dies_to(game, landing, blocker):
			value -= Evaluator.permanent_value(landing, profile)
		if _dies_to(game, blocker, landing):
			value += Evaluator.permanent_value(blocker, profile)
		var to_win := _life_to_deal(game, opponent)
		if landing_total + attacker.cur_power - landing.cur_power >= to_win \
				and landing_total < to_win:
			value += LETHAL_WORTH
		if value > best_value:
			best = blocker
			best_value = value
	if best == null:
		return {}
	return {"targets": [TargetRef.card(best)], "value": best_value}


## UNBLOCKABLE for the turn (Teleport, our declare-attackers step): the
## attacker of ours whose connecting matters most — the damage it adds
## to what our swing already gets through their best blocks, plus the
## worst a block could have done to it ([method _attack_risk]), and the
## game itself when it is the one that makes the swing lethal. An
## attacker nothing of theirs may block gains nothing from it.
func _worth_unblockable(game: MtgGame, _inst: CardInstance) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var them := game.players[opponent]
	var attackers: Array[CardInstance] = []
	for attacker in _declared_attackers(game):
		if attacker.controller_id == pid:
			attackers.append(attacker)
	var blockers := _untapped_creatures(game, opponent)
	var through_now := _damage_through_blocks(game, attackers, blockers, opponent)
	var best: CardInstance = null
	var best_value := 0.0
	for attacker in attackers:
		var risk := _attack_risk(game, attacker, blockers, opponent)
		if risk < 0.0:
			continue   # nothing they have may block it anyway
		var rest: Array[CardInstance] = attackers.duplicate()
		rest.erase(attacker)
		var through_with := _damage_through_blocks(game, rest, blockers, opponent) \
			+ attacker.cur_power
		var value := _face_damage_value(game, through_with - through_now, opponent) + risk
		var to_win := _life_to_deal(game, opponent)
		if through_with >= to_win and through_now < to_win:
			value += LETHAL_WORTH
		if value > best_value:
			best = attacker
			best_value = value
	if best == null:
		return {}
	return {"targets": [TargetRef.card(best)], "value": best_value}


# ---------------------------------------- regeneration under modern rules --
#
# CR 701.15: a regeneration shield has to be up BEFORE the destruction it
# replaces — the exact opposite of the 1997 window, where `Duel.hlp` lets
# you regenerate "at the time when a creature is about to go to the
# graveyard". With the fork OFF, a Drudge Skeletons that never shields
# itself in advance is a 1/1 that dies to a Grizzly Bears; these two
# functions are the modern-rules half of what `_regeneration_action` does
# inside the window. Both stand down while the fork is on, so the same
# mana is never spent twice on one death.


## Shield one of ours that the top of the stack is about to destroy or
## burn (Terror says "can't be regenerated" — the intent knows, so no
## shield is wasted on it), or pump it out of the burn's reach.
##
## A DOOM TRIGGER (AI campaign 2026-12-10, fdoom, [member
## AiProfile.answers_dooms]; engine/ai/doom_reads.gd) is read as the
## destroy — or the sacrifice — it is, aimed at the objects it names, and
## answered by the same arms; [param own_doom] is [method _respond_action]
## asking about OUR OWN doom on top (Berserk on our attacker). Off, the
## item is read as before: a trigger has no effects and no targets.
func _save_from_the_stack(game: MtgGame, own_doom := false) -> String:
	if game.stack.is_empty():
		return ""
	var top: StackItem = game.stack.back()
	if top.controller == pid and not own_doom:
		return ""
	var card_name: String = top.card.data.card_name if top.card != null else ""
	var intent := EffectIntent.read(top.effects, card_name)
	var aimed: Array = top.targets
	var doom: Dictionary = DOOM_READS.read(game, top) if profile.answers_dooms else {}
	if not doom.is_empty():
		intent = doom["intent"]
		aimed = doom["refs"]
	elif own_doom:
		return ""
	if not intent.answers_creatures():
		return ""
	for t in aimed:
		if t == null or t.is_player:
			continue
		var victim := game.find_instance(t.instance_id)
		if victim == null or victim.controller_id != pid \
				or victim.zone != Mtg.Zone.BATTLEFIELD or not victim.is_creature():
			continue
		if not doom.is_empty() and _doom_answered(game, victim, intent):
			continue   # a shield is up, or on its way, for this one
		if doom.is_empty() and game.target_is_lost(top, t):
			continue   # shroud or protection has it out of reach already
		# A DIVIDED spell lands its announced share here (bug hunt
		# 2026-10-21, [method EffectIntent.damage_on]), not its total —
		# and Fireball its even share (gap review 2026-11-10, r1b-2).
		var dealt := intent.damage_from(top, t) - (mini(victim.prevention, intent.damage_from(top, t)) if profile.forecasts_tactics else 0)   # a shield already up: a healer, a ward (spell_timing.gd)
		if not intent.removes and not intent.bounces \
				and dealt < victim.cur_toughness - victim.damage:
			continue
		if not intent.kills_from(top, victim, t):
			continue
		if intent.bounces:
			continue   # a shield does nothing against Unsummon
		# ONE SHIELD IS ENOUGH (GitHub issue #35, 2026-12-30): the shield
		# bought for this very spell has resolved and the spell is still on
		# top. Unasked, a Will-o'-the-Wisp shielded itself once a priority
		# until its Swamps were gone. A shield still on the stack BELOW the
		# spell does not count: it would come too late.
		if _shield_saves(victim, intent):
			continue
		# A doom's shield is raised under the 1997 damage window fork too:
		# that window opens for lethal damage, never for a doom.
		if not intent.removal_ignores_regeneration \
				and (not game.rules.damage_prevention_window or not doom.is_empty()) \
				and (doom.is_empty() or not DOOM_READS.curse_outweighs(game, self, victim)):
			var shielded := _shield(game, victim)
			if shielded != "":
				return shielded
			# ...and a doom is no guess: a regeneration instant in hand is
			# the shield of last resort, a card for a creature worth one
			# ([method _regenerate]'s own price).
			if not doom.is_empty():
				var warded := _regenerate(game, victim)
				if warded != "":
					return warded
		# Burn: a breath of the creature's own, or a Giant Growth that
		# lifts toughness past the damage.
		if dealt > 0 and not intent.removes:
			# ITS OWN BREATH FIRST (2026-09-09) — the mana untaps and the
			# card does not come back, so the Shade that can grow out of
			# the Bolt is asked before the Giant Growth in hand is, and
			# no worth bar stands in front of it: there is no card to
			# lose, and a body whose own ability makes it bigger is one
			# the evaluator's snapshot under-reads by construction.
			var grown := _pump_out_of_reach(game, victim, dealt)
			if grown != "":
				return grown
			# ...and then the card, which is only worth a creature worth
			# a card.
			if Evaluator.permanent_value(victim, profile) >= 3.0:
				var pump := _find_pump_instant(game)
				if pump != null:
					var lift: int = pump.data.spell_effects[0].toughness
					if victim.cur_toughness - victim.damage + lift > dealt:
						return _cast_response(game, pump, [TargetRef.card(victim)])
		# Unsummon our own Djinn out from under the Terror: the card is
		# kept, the tempo is lost — worth it for a creature worth two.
		if Evaluator.permanent_value(victim, profile) >= 5.0 \
				and (doom.is_empty() or not victim.is_token):
			var bounce := _find_bounce_for(game, victim)
			if bounce != null:
				return _cast_response(game, bounce, [TargetRef.card(victim)])
	# What nothing saved still has a last use, or an outlet's worth.
	if not doom.is_empty():
		return DOOM_READS.spend(game, self, doom["victims"])
	return ""


## A doom's victim of ours that needs no answer: a shield already up or
## on its way, against a destruction a shield answers.
func _doom_answered(game: MtgGame, victim: CardInstance, intent: EffectIntent) -> bool:
	return _shield_saves(victim, intent) or (not intent.removal_ignores_regeneration \
		and not victim.regeneration_banned_this_turn and _shield_pending(game, victim))


## Does a regeneration shield [param victim] already has answer [param
## intent]?
func _shield_saves(victim: CardInstance, intent: EffectIntent) -> bool:
	return victim.regeneration_shields > 0 and not intent.removal_ignores_regeneration \
		and not victim.regeneration_banned_this_turn


## THE SHADE THAT DIED WITH FOUR SWAMPS UP (2026-09-09, [member
## AiProfile.pumps_to_attack]'s fourth reading). One activation of
## [param victim]'s own self-pump, when the burn spell on the stack would
## deal [param damage] to it and the breaths in reach would carry it past
## that; "" when there is no such breath, when the mana is spoken for, or
## when everything in reach still is not enough.
##
## [method _save_from_the_stack] knew exactly one answer to a burn spell
## aimed at one of ours — a pump INSTANT in hand ([method
## _find_pump_instant]) — so a Frozen Shade with four Swamps untapped, a
## 4/5 for the asking and three Swamps enough to walk out of a Lightning
## Bolt, died to the Bolt with the mana still on the table. Every part of
## the machinery this needs was built by the pump passes and none of it
## had ever been asked here.
##
## THE THREE THINGS THOSE PASSES LEARNED, and all three are kept:
##
##  * the mana may be SPOKEN FOR. [method _pump_reserve] books the second
##    main phase's best cast (on our own turn) and the held instant, so a
##    Counterspell's {U}{U} is never spent on a point of toughness. A
##    breath whose whole cost is counters takes none of it and is bounded
##    by the counters alone ([method _pumps_in_reach]).
##  * a per-turn CAP is counted, not the mana ([method
##    _activations_left]): a body whose breath is once a turn is one
##    point bigger, however many lands are open.
##  * an ability whose cost is a BODY stays invisible, and one whose cost
##    is a COUNTER is [member AiProfile.spends_counters]'s ruling — both
##    through [method _ability_available], which [method _self_pump_of]
##    asks.
##
## ONE ACTIVATION PER CALL, like [method _combat_self_pumps]: the pilot
## acts once, our own object goes on top of the stack, [method
## _respond_action] waits for it to resolve, and the burn spell is still
## there to be answered again. The pumps ALREADY on the stack are counted
## ([method _pending_pumps]) so a second is not bought for a job the first
## has done.
##
## WHAT IT DELIBERATELY DOES NOT REACH: a spell that kills by shrinking
## rather than by burning (a Dwarven Warriors' `-2/-2` shape has no
## [member EffectIntent.damage_at]), which is the same arm [method
## _find_pump_instant] has never answered either.
func _pump_out_of_reach(game: MtgGame, victim: CardInstance,
		damage: int) -> String:
	if not profile.pumps_to_attack:
		return ""
	var pump := _self_pump_of(game, victim, true)
	if pump.is_empty():
		return ""
	var index := int(pump["index"])
	var ability: ActivatedAbility = pump["ability"]
	var bonus: Vector2i = pump["bonus"]
	var source: CardInstance = pump["source"]   # the body, or the aura it wears
	var live := maxi(victim.cur_toughness - victim.damage, 0)
	var pending := _pending_pumps(game, victim)
	if live + bonus.y * pending > damage:
		return ""   # what is already on the stack saves it
	var sources := _mana_sources(game)
	var reach := _pumps_in_reach(game, source, ability, sources,
		_pump_reserve(game, sources), _activations_left(game, source, index)) \
		+ pending
	if live + bonus.y * reach <= damage:
		return ""   # every breath it can reach still leaves it dead
	if not _plan_and_pay(game, ability.cost, _ability_extra(game, pid, source, ability)):
		return ""
	if game.activate_ability(pid, source, index, []) != "":
		return ""
	return "pumps %s out of the burn" % victim.data.card_name


## An affordable bounce instant in hand that can take [param victim].
func _find_bounce_for(game: MtgGame, victim: CardInstance) -> CardInstance:
	for inst in game.players[pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT) or _choice_modal(inst.data):
			continue
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if not intent.bounces or intent.target_spec == null \
				or not intent.target_spec.is_legal(game, TargetRef.card(victim), inst):
			continue
		if _plan_taps(game, inst.data.cost, game.spell_surcharge(pid, inst.data)).is_empty() \
				and not game.players[pid].mana_pool.can_pay(inst.data.cost):
			continue
		return inst
	return null


## THE PLAN IS DELIVERED BEFORE THE PILOT'S OWN NEXT PURCHASE (2026-09-10,
## [member AiProfile.pumps_to_attack]'s fifth reading, and the last thing
## the fourth pass left standing on [member _pump_plan]).
##
## WHAT WAS OPEN. The gang pass made the declaration and the recovery agree
## by construction — the mates are priced at what the plan still owes them
## ([method _owed_bonuses]), and the trampler's residue ([method
## _absorbed_by]) reads the same number — with one exposure named at the
## site and in `docs/ai-difficulty.md` §5: *mana spent between the
## declaration and the recovery by something else leaves a body short of
## the reach its plan promised, and the residue then over-reads by that
## much.* That is the dangerous direction: the panic line
## ([method _damage_after_value_blocks]) reads less through than will land,
## the chump rung stays shut, and the pilot declines to chump and dies.
##
## SOMETHING CAN. It is not an opponent's trick or a Time Walk-ish extra
## beat — it is the routine on the next line of [method _respond_action]
## itself, which ran [method _combat_regeneration] BEFORE [method
## _combat_self_pumps], and a pre-emptive regeneration shield is paid for
## out of the same open mana the declaration had already allotted to the
## breaths. Worse, the two were double-booked at the declaration itself:
## the block ladder asks [method _dies_to], which asks [method _shieldable]
## → [method _can_shield], which plans the shield's cost against the WHOLE
## open pool — the same pool [method _pump_shares] was dividing among the
## bodies.
##
## Reproduced 2026-09-10 on the gang pass's own board plus one Drudge
## Skeletons: six Swamps, a Carrion Ants and a Scathe Zombies in front of a
## Force of Nature (8/8 trample) and the Skeletons in front of a Hill
## Giant, us at 12. The plan allotted the swarm six breaths and the ladder
## declared the gang on the eight damage an 8/8 needs; the shield then took
## a Swamp for the 1/1, the swarm could reach only five, [method
## _band_kills] said no — correctly, of the mana that was left — and the
## recovery bought NOTHING. Both blockers died at 0/1 and 2/2, five
## trampled through, the trampler walked away and five Swamps were still
## untapped. Without the Skeletons on the board the same pilot buys all six
## and kills the 8/8 for nothing through.
##
## THE FIX IS THE ORDER, and it is the smallest one that closes it: the
## breaths the declaration was priced with are bought BEFORE the pilot's
## own next discretionary purchase. A block is a commitment already made —
## the bodies are standing where they are because of the plan — and the
## shield is a fresh option; when the pool cannot pay for both, the
## commitment wins and the declaration stops being a blunder in retrospect.
## The counterspell and the answer to removal on the stack still come
## first, and they always could: [method _pump_reserve] books
## [method _held_reserve] out of every share, so the plan never owned that
## mana to begin with.
##
## WHAT IS STILL NOT GUARANTEED, and it is now only THEIRS: an opponent's
## effect that taps one of our lands between the two moments (an Icy
## Manipulator, a Winter Orb turn) still leaves the body short. The residue
## over-reads by that much, and the recovery's mates keep the plan's
## number — [method _owed_bonuses] is deliberately not re-read, because
## over-crediting a mate errs on the harmless side: the breaths it buys are
## toughness as well as power, so against a trampler — the case this
## reading exists for — they still absorb the assignment they were bought
## for, and on the opponent's turn that mana has nothing else to buy. Ruled
## 2026-09-10, `docs/ai-difficulty.md` §5.
##
## Gated by [member AiProfile.pumps_to_attack], which is what the plan
## itself is gated by: below Sorcerer [method _remember_pump_plan] is never
## called, so this returns "" before it reads the board and the null is
## reproduced exactly.
func _combat_planned_pumps(game: MtgGame) -> String:
	if not COMBAT_READS.breathes(profile):   # or the plain breath (combat_reads.gd, 2026-11-30)
		return ""
	if game.current_step() != Mtg.Step.DECLARE_BLOCKERS:
		return ""
	return _self_pump_once(game, true)


## Self-pumps once blocks are known (Granite Gargoyle's {R}: +0/+1,
## firebreathing on a BLOCKED Shivan): one activation per call, for a
## creature of ours the declared combat would kill and the pumps in reach
## would save, or one the pumps would let kill its opposite number.
## Unblocked attackers get their firebreathing in
## _offensive_combat_response. Bounded: each call spends mana, and the
## pump already on the stack counts as if it had resolved.
##
## THE PLAN'S SHARE FIRST, THE LEFTOVERS AFTER (2026-09-09,
## [member AiProfile.pumps_to_attack]). The declaration probes divide ONE
## mana pool among several bodies ([method _pump_shares]) and then declare
## the attack — or the block — on the sizes that division bought. This
## routine priced every body against the WHOLE remaining pool and bought
## one activation at a time, so the first body down the battlefield could
## spend the mana the second was priced with, and the block that happened
## was not the block that was planned. Measured on 2026-09-09: a Carrion
## Ants and a Vampire Bats behind four Swamps, the probe splitting them
## two and two, the Ants blocking a 3/2 and the Bats a 2/2 flier — the
## Ants took three of the four Swamps to save ITSELF (a save the plan had
## never priced and the ladder had not blocked for), the Bats stayed a
## 0/1, killed nothing, and died for nothing.
##
## So the plan is delivered first: one pass in which every body may buy
## only what it was allotted ([member _pump_plan]), and — because mana a
## body declines is mana wasted, which is what this routine would have
## spent it on before — a second, uncapped pass that runs only when the
## first found nothing left to buy. With the knob off there is no plan
## and the second pass is the only one, which is the null exactly.
##
## AND THE QUESTION IT ASKS A BLOCKER IS THE GANG'S, NOT THE BODY'S OWN
## (2026-09-09, the fourth pass, and the last thing the third one left
## standing). "Does this breath win the trade?" used to mean "does this
## body kill the attacker ALONE?" — but the block ladder's third rung
## declares a GANG on the probe's sizes, where no single body has to. So
## the pilot declared the gang and then bought nothing for it. Measured
## on 2026-09-09, on the third pass's own board: a Carrion Ants and a
## Scathe Zombies in front of a Force of Nature, six Swamps open, the
## declaration priced the swarm at six breaths and the gang at exactly
## the eight damage an 8/8 needs — and the recovery bought NOTHING, both
## bodies died at 0/1 and 2/2, five trampled through and the Force of
## Nature walked away with all six Swamps still untapped. Asked as the
## gang's question ([method _band_kills], the ladder's own rung), the six
## breaths are bought, the 8/8 dies and nothing comes through.
##
## The mates are priced at what the PLAN still owes them, which is the
## size the block was declared on, so every body of the gang reaches the
## same verdict and they buy together. The one way they could disagree was
## the one [member _pump_plan] documented — mana spent between the
## declaration and the recovery by something else — and the spender turned
## out to be the pilot's own pre-emptive shield running one line above this
## one in [method _respond_action]. Closed 2026-09-10 by
## [method _combat_planned_pumps], which delivers the plan first; what an
## OPPONENT can still take away is ruled at that method and in
## `docs/ai-difficulty.md` §5.
func _combat_self_pumps(game: MtgGame) -> String:
	if game.current_step() != Mtg.Step.DECLARE_BLOCKERS:
		return ""
	if not COMBAT_READS.breathes(profile):   # or the plain breath (combat_reads.gd, 2026-11-30)
		return _self_pump_once(game, false)
	var planned := _self_pump_once(game, true)
	return planned if planned != "" else _self_pump_once(game, false)


## One activation of [method _combat_self_pumps]'s search. With
## [param honour_plan] the pass serves only the bodies the declaration
## allotted breaths to, and only up to the allotment; without it, every
## body against every point of open mana — the reading this had before
## [member AiProfile.pumps_to_attack] existed.
func _self_pump_once(game: MtgGame, honour_plan: bool) -> String:
	var sources := _mana_sources(game)
	for inst in game.players[pid].battlefield:
		if not inst.is_creature():
			continue
		var opposite: Array[int] = []
		if game.combat.attackers.has(inst.id):
			opposite = game.combat.blockers_of(inst.id)
		elif game.combat.blocks.has(inst.id):
			opposite = game.combat.attackers_blocked_by(inst.id)
		if opposite.is_empty():
			continue
		# The body's own breaths and — since 2026-09-30, under the same
		# knob — the ones the auras it wears sell ([method
		# _breath_sources]): `source` is where the ability lives and is
		# what gets activated; `inst` is the body it grows.
		for pair in _breath_sources(game, inst):
			var source: CardInstance = pair[0]
			var index: int = pair[1]
			var ability: ActivatedAbility = source.cur_activated_abilities[index]
			if ability.tap_cost or ability.cost == null:
				continue
			var intent := EffectIntent.read(ability.effects, source.data.card_name)
			var bonus := Vector2i(intent.pump_power, intent.pump_toughness)
			if source != inst:
				pass   # a worn breath: [method _worn_breaths] read it whole
			elif not intent.pump_self:
				# The card-local breath the reader cannot see (2026-09-09,
				# gated by [member AiProfile.pumps_to_attack]): Dragon
				# Whelp and Nalathni Dragon pump through an EffectBase of
				# their own, so this loop had never seen either of them.
				var breath := _card_local_breath(inst, index, intent)
				if breath.is_empty():
					continue
				bonus = Vector2i(int(breath["power"]), int(breath["toughness"]))
			if not _ability_available(game, source, index):
				continue
			var pending := _pending_pumps(game, inst)
			# The allotment this body was declared on, spent down as the
			# breaths are bought. -1 is "no cap of its own" — the leftover
			# pass, and every rung below Sorcerer.
			var cap := _activations_left(game, source, index)
			if honour_plan:
				var allotted := _pump_plan_for(game, inst)
				if allotted <= 0:
					continue
				cap = allotted if cap < 0 else mini(cap, allotted)
			# Activations in reach: planned pump by pump against the REAL
			# cost, colour included (as _pumps_are_lethal counts them) — a
			# Frozen Shade with one Swamp and three Forests open has one
			# {B} in reach, not four, and the count used to say four.
			var reach: int = _pumps_in_reach(game, source, ability, sources, null,
				cap) + pending
			# A BREATH THAT TAKES TOUGHNESS (2026-10-03): Yavimaya
			# Ancients' +1/-2, Phantasmal Fiend's +1/-1. Only the power
			# was priced, so an Ancients that survived a Deep Spawn bought
			# four breaths for the kill and died at 6/-1 — and a Fiend
			# that survived a Treefolk pumped into the trade. The reach is
			# cut to the breaths the body outlives: never to toughness 0
			# (it dies before damage, CR 704.5f), and never past the hit
			# it would otherwise survive.
			if bonus.y < 0:
				var incoming := _incoming_combat_damage(game, inst, opposite)
				var survives := inst.damage + incoming \
					< inst.cur_toughness + bonus.y * pending
				var floor_damage := inst.damage + (incoming if survives else 0)
				while reach > pending \
						and inst.cur_toughness + bonus.y * reach - floor_damage <= 0:
					reach -= 1
			if reach <= pending:
				continue
			var pending_bonus := bonus * pending
			var reach_bonus := bonus * reach
			var worth := false
			if bonus.y > 0:
				var incoming := _incoming_combat_damage(game, inst, opposite)
				var dies := incoming > 0 \
					and inst.damage + incoming >= inst.cur_toughness + pending_bonus.y
				var saved := inst.damage + incoming < inst.cur_toughness + reach_bonus.y
				worth = dies and saved
			if not worth and bonus.x > 0:
				for other_id in opposite:
					var other := game.find_instance(other_id)
					if other == null or other.zone != Mtg.Zone.BATTLEFIELD:
						continue
					if not _dies_to(game, other, inst, Vector2i.ZERO, pending_bonus) \
							and _dies_to(game, other, inst, Vector2i.ZERO, reach_bonus):
						worth = true
						break
					# THE GANG'S QUESTION (2026-09-09) — see the note above.
					# Only in the plan's own pass: the gang is priced with
					# every mate at the size the DECLARATION allotted it,
					# and outside that pass there is no allotment to hold
					# the pool for them.
					if not honour_plan or not game.combat.blocks.has(inst.id):
						continue
					var band := _gang_on(game, other)
					if band.size() < 2:
						continue
					var owed := _owed_bonuses(game, band, inst)
					owed[inst.id] = pending_bonus
					if _band_kills(game, other, band, owed):
						continue   # the gang finishes it without this breath
					owed[inst.id] = reach_bonus
					if _band_kills(game, other, band, owed):
						worth = true
						break
			# THE FIRST STRIKE (campaign fix-ai-c, w2-4): a granted keyword
			# is priced too — bought when striking first is what lets the
			# body live ([method _first_strike_saves]).
			if not worth and source == inst \
					and intent.pump_keywords.has(Mtg.Keyword.FIRST_STRIKE) \
					and not _first_strike_pending(game, inst):
				worth = _first_strike_saves(game, inst, opposite, pending_bonus)
			if not worth:
				continue
			if not _plan_and_pay(game, ability.cost, _ability_extra(game, pid, source, ability)):
				continue
			if game.activate_ability(pid, source, index, []) == "":
				if _pump_plan.has(inst.id):
					_pump_plan[inst.id] = maxi(int(_pump_plan[inst.id]) - 1, 0)
				return "pumps %s" % inst.data.card_name
	return ""


## How many times [param ability] of [param inst] the open mana in
## [param sources] can pay for, planning the combined cost each time so
## every coloured pip is counted. Capped at 20 — a Shade with twenty
## Swamps needs no finer answer.
##
## [param kept] is a cost the pumps must leave payable ([method
## _pump_reserve]: the second main phase's cast, the held instant), null
## for "every point of it is the pump's"; [param cap] is the ability's
## own remaining activations this turn ([method _activations_left]), -1
## for uncapped. Both default to the reading this had before
## [member AiProfile.pumps_to_attack] existed, which is the null.
func _pumps_in_reach(game: MtgGame, inst: CardInstance, ability: ActivatedAbility,
		sources: Array, kept: ManaCost = null, cap := -1) -> int:
	var surcharge := _ability_extra(game, pid, inst, ability)
	var limit := cap
	# THE COUNTERS ARE PART OF THE COST TOO (2026-09-09, [member
	# AiProfile.spends_counters]). A reach counted in mana alone would
	# read an Osai Vultures with two carrion counters as +20/+20, because
	# its breath asks for no mana at all — the counters on the permanent
	# now are the bound, exactly as the per-turn cap is, and the smaller
	# of the two wins. With the knob off no counter-cost ability ever
	# reaches this function: [method _ability_available] refuses it.
	if ability.counter_cost_kind != "":
		var budget: int = int(inst.counters.get(ability.counter_cost_kind, 0)) \
			/ maxi(ability.counter_cost_count, 1)
		limit = budget if limit < 0 else mini(limit, budget)
		if _cost_is_free(ability.cost) and surcharge == 0:
			# Counters and nothing else: there is no plan to make, and no
			# reserve to keep whole either — this breath cannot take a
			# single point of mana away from the Counterspell.
			return maxi(limit, 0)
	var cost: ManaCost = ability.cost if kept == null \
		else _combined_cost(ability.cost, kept)
	var pumps := 0
	while pumps < 20 and (limit < 0 or pumps < limit) \
			and not _plan_taps_from(sources, cost, surcharge * (pumps + 1)).is_empty():
		pumps += 1
		cost = _combined_cost(cost, ability.cost)
	return pumps


## Combat damage [param inst] is about to take from [param opposite].
func _incoming_combat_damage(game: MtgGame, inst: CardInstance, opposite: Array[int]) -> int:
	var incoming := 0
	for other_id in opposite:
		var other := game.find_instance(other_id)
		if other != null and other.zone == Mtg.Zone.BATTLEFIELD \
				and not game.blocker_sits_out(other):   # tapped, 1997
			incoming += _damage_from(other, inst)
	return incoming


## Self-pump activations of [param inst] already waiting on the stack.
func _pending_pumps(game: MtgGame, inst: CardInstance) -> int:
	var n := 0
	for item in game.stack:
		if item.kind != Mtg.StackKind.ABILITY:
			continue
		if item.card == inst:
			n += 1
		elif item.card != null and item.card.attached_to == inst.id \
				and EffectIntent.read(item.effects, item.card.data.card_name).pump_host:
			n += 1   # THE BREATH A BODY WEARS (2026-09-30): the aura's, for the body
	return n


## THE BREATH A BODY WEARS (2026-09-30). Every pump path in this file
## walked [param inst]'s OWN activated abilities and nothing else, so an
## aura whose ability pumps the creature it enchants — Firebreathing,
## Blessing, Holy Armor: the ability lives on the aura, its controller
## pays, the pump lands on the host — was invisible to all of them. A
## Hill Giant wearing Firebreathing attacked unblocked into four open
## Mountains and hit for three; blocked by a Giant Spider it traded
## nothing and took two, when one {R} would have killed the Spider; and
## the declaration sent it at 3/3 whatever the Mountains said. The
## aura's effect declares its shape ([member EffectIntent.pump_host], by
## role and never by name), and this is where the body finds it.
##
## The pairs `[source, ability index]` a pump path should walk for
## [param inst]: its own abilities first, in their order, then the
## host-pumping abilities of every aura on it that its controller also
## controls (the aura's controller is who pays; an enemy's Firebreathing
## on our body is theirs to breathe with, not ours). Gated by [member
## AiProfile.pumps_to_attack] for OUR bodies, the way the card-local
## firebreathers are ([method _card_local_breath]): an ungated reading
## would have moved the null the Deck Lab measures the knob against, and
## it is the same story — a breath the reader could not see. THEIR
## bodies are read by [member AiProfile.reads_pumps] through [method
## _cheapest_pump_of], which gates itself.
func _breath_sources(game: MtgGame, inst: CardInstance) -> Array:
	var out: Array = []
	for index in inst.cur_activated_abilities.size():
		out.append([inst, index])
	if inst.controller_id == pid and not profile.pumps_to_attack:
		return out
	out.append_array(_worn_breaths(game, inst))
	return out


## The host-pumping abilities of the auras [param inst] wears, as
## `[aura, ability index]` pairs — only auras its own controller controls,
## only abilities the reader prices whole (a `pump_host` effect and
## nothing unknown beside it), never a {T}.
func _worn_breaths(game: MtgGame, inst: CardInstance) -> Array:
	var out: Array = []
	for id in inst.attachments:
		var aura := game.find_instance(id)
		if aura == null or aura.zone != Mtg.Zone.BATTLEFIELD \
				or aura.controller_id != inst.controller_id or not aura.data.is_aura():
			continue
		for index in aura.cur_activated_abilities.size():
			var ability: ActivatedAbility = aura.cur_activated_abilities[index]
			if ability.tap_cost or ability.cost == null:
				continue
			var intent := EffectIntent.read(ability.effects, aura.data.card_name)
			if intent.pump_host and not intent.unknown:
				out.append([aura, index])
	return out


## Pre-emptive shields for our creatures that the declared combat would
## kill — attackers that are blocked by enough power, blockers in front of
## enough power. Runs once blocks are known, and never inside the 1997
## window (see the section note).
func _combat_regeneration(game: MtgGame) -> String:
	if game.rules.damage_prevention_window:
		return ""
	if game.current_step() != Mtg.Step.DECLARE_BLOCKERS:
		return ""
	if profile.forecasts_tactics:
		var can_spend := not game.players[pid].paid_prevention.is_empty()
		for source in game.players[pid].battlefield:
			for ability in source.cur_activated_abilities:
				for effect in ability.effects:
					if effect.is_regeneration:
						can_spend = true
		if not can_spend:
			return ""  # do not forecast a defense this board cannot buy
	var future := game.forecast_damage(true) if profile.forecasts_tactics else {}
	for inst in game.players[pid].battlefield:
		if not inst.is_creature() or inst.regeneration_shields > 0:
			continue
		if _shield_pending(game, inst):
			continue   # one is on the stack already — a second would be mana burnt
		var dies: bool = not future["alive"].has(inst.id) if profile.forecasts_tactics \
			else _dies_in_combat(game, inst)
		if not dies:
			continue
		var shielded := _shield(game, inst)
		if shielded != "":
			return shielded
		# Guardian Angel's rider on this creature: {1} a point, and only
		# the points that turn "dies" into "lives".
		var need: int = inst.damage + _combat_damage_to(game, inst) \
			- inst.prevention - inst.cur_toughness + 1
		if profile.forecasts_tactics:
			need = inst.damage + int(future["incoming"].get(inst.id, 0)) - inst.cur_toughness + 1
		var bought := _buy_prevention(game, TargetRef.card(inst), need)
		if bought != "":
			return bought
	return ""


## "Until end of turn, you may pay {1} any time you could cast an instant.
## If you do, prevent the next 1 damage that would be dealt to that
## permanent or player this turn" — Guardian Angel's rider, held on the
## seat ([member MtgPlayer.paid_prevention]). Buy [param points] of
## prevention for [param victim], {1} at a time, ALL of it or none: a
## partial cover that still lets the creature die (or us) is mana thrown
## away, which is the same all-or-nothing the window's Circle spend makes.
func _buy_prevention(game: MtgGame, victim: TargetRef, points: int) -> String:
	if points <= 0 or game.paid_prevention_for(pid, victim).is_empty():
		return ""
	if profile.forecasts_tactics and not victim.is_player:
		var inst := game.find_instance(victim.instance_id)
		if inst != null and inst.damage_unpreventable_this_turn:
			return ""
	# Everything [method MtgGame.pay_for_prevention] refuses for, asked
	# before the mana is tapped (review 2026-11-21).
	if game.priority_player != pid or game.awaiting_regeneration \
			or game._act_precheck(pid) != "":
		return ""
	if not victim.is_player:
		var body := game.find_instance(victim.instance_id)
		if body == null or body.zone != Mtg.Zone.BATTLEFIELD:
			return ""
	if not _plan_and_pay(game, ManaCost.parse("{%d}" % points)):
		return ""
	for _i in points:
		if game.pay_for_prevention(pid, victim) != "":
			return ""
	return "pays {%d} to Guardian Angel for %s" % [points, game.target_label(victim)]


## Combat damage the declared blocks would deal to [param inst] — the
## sum [method _dies_in_combat] compares against its toughness.
func _combat_damage_to(game: MtgGame, inst: CardInstance) -> int:
	var shared: int = BAND_ATTACKS.share_of(game, self, inst)   # our own band: as we will divide it (issue #68)
	if shared >= 0:
		return shared
	var incoming := 0
	if game.combat.attackers.has(inst.id):
		for blocker_id in game.combat.blockers_of(inst.id):
			var blocker := game.find_instance(blocker_id)
			if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD \
					and not game.blocker_sits_out(blocker):   # tapped, 1997
				# A blocker its pending flanking triggers shrink to nothing
				# is gone before damage (Pack 8, reads_gaze).
				var shrink := MIRAGE_TACTICS.pending_flank(game, blocker) \
					if profile.reads_gaze else 0
				incoming += _damage_from(blocker, inst, Vector2i(-shrink, -shrink))
	elif game.combat.blocks.has(inst.id):
		for attacker_id in game.combat.attackers_blocked_by(inst.id):
			var attacker := game.find_instance(attacker_id)
			if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD:
				incoming += _damage_from(attacker, inst)
	return incoming


## Would [param inst] be destroyed by the combat damage now declared?
## First strike is honoured both ways: a first striker that kills its
## opposite number takes nothing back.
func _dies_in_combat(game: MtgGame, inst: CardInstance) -> bool:
	if not game.combat.attackers.has(inst.id) and not game.combat.blocks.has(inst.id):
		return false
	var incoming := _combat_damage_to(game, inst)
	# Its own pending flanking shrink (Pack 8, reads_gaze): the -N/-N lands
	# before the damage, and a body it takes to nothing dies with no hit.
	var shrink := MIRAGE_TACTICS.pending_flank(game, inst) if profile.reads_gaze else 0
	if shrink > 0 and inst.cur_toughness - shrink <= 0:
		return true
	# A prevention pool already on it (Healing Salve, a Guardian Angel
	# point bought earlier) soaks the first points.
	return incoming > 0 \
		and inst.damage + maxi(incoming - inst.prevention, 0) >= inst.cur_toughness - shrink


## Combat damage [param hitter] deals to [param victim], zero when the
## victim's first strike kills the hitter before it strikes (CR 510.2).
## The bonuses are "what if" pumps (a Giant Growth in hand) as +power/
## +toughness, applied to the hitter and the victim respectively.
##
## The first strike is the damage that LANDS (2026-10-03): Tundra Wolves'
## one point on an Order of the Ebon Hand (protection from white) is
## prevented, and the Ebon Hand strikes back whole — the raw power read
## it as dead before it struck. An indestructible hitter survives the
## first strike and strikes too; a regenerating one does not (CR
## 701.15a removes it from combat), so only the first is spared here.
##
## [param firsts] (campaign 2026-10-12 f-aiA, b5-5): who strikes first, as
## bits — 1 the hitter, 2 the victim — when the caller has read more than
## the keyword ([method _strikes_first]: their PAID first strike); -1, the
## default, reads the keyword as before.
func _damage_from(hitter: CardInstance, victim: CardInstance,
		hitter_bonus := Vector2i.ZERO, victim_bonus := Vector2i.ZERO, firsts := -1) -> int:
	# A hitter its own NEGATIVE bonus leaves without toughness — a blocker
	# flanking shrank ([method _flank_pair]) — is gone before combat damage
	# (CR 704.5f), or destroyed by the damage already marked on it
	# (indestructible aside): it deals none. Unreachable for every bonus
	# that is a pump.
	if hitter_bonus.y < 0:
		var left := hitter.cur_toughness + hitter_bonus.y
		if left <= 0 or (left <= hitter.damage and not hitter.cur_indestructible):
			return 0
	var hitter_first := hitter.has_keyword(Mtg.Keyword.FIRST_STRIKE) if firsts < 0 \
		else (firsts & 1) != 0
	var victim_first := victim.has_keyword(Mtg.Keyword.FIRST_STRIKE) if firsts < 0 \
		else (firsts & 2) != 0
	if victim_first and not hitter_first \
			and not hitter.cur_indestructible \
			and _damage_after_prevention(victim, hitter, victim_bonus) \
				>= hitter.cur_toughness + hitter_bonus.y - hitter.damage:
		return 0
	return _damage_after_prevention(hitter, victim, hitter_bonus)


## The PREVENTION half of [method _damage_from], without its first-strike
## clause: what [param hitter] would land on [param victim] if it gets to
## strike at all.
##
## Split out for the GANG-BLOCK maths (2026-09-05). The first-strike
## clause above asks whether the victim's power reaches the hitter's whole
## toughness, which is the right question when they are alone together and
## the WRONG one inside a gang: an attacker facing three blockers divides
## its power between them, so which of them it kills before they strike
## depends on the assignment, not on the pair. [CombatSearch] therefore
## takes the raw number here and applies first strike per assignment —
## and for a gang of one the two agree by construction, which
## `tests/ai/test_ai_gang_blocks_2026_09_05.gd` pins against
## [method _dies_to] itself.
func _damage_after_prevention(hitter: CardInstance, victim: CardInstance,
		hitter_bonus := Vector2i.ZERO) -> int:
	# PREVENTION the engine applies to every combat hit (its deal_damage
	# gates, in the same order): protection from the hitter's colour (CR
	# 702.16e), "prevent all damage dealt to this creature by creatures"
	# (Uncle Istvan), "prevent all combat damage" and "prevent all damage"
	# shields — unless the damage is unpreventable this turn (Whippoorwill).
	# A pro-black White Knight used to be scored as dying to Erg Raiders.
	if not victim.damage_unpreventable_this_turn:
		if (victim.cur_protection & hitter.cur_colors) != 0 \
				or victim.cur_prevent_damage_from_creatures \
				or victim.cur_prevent_combat_damage_taken \
				or victim.cur_prevent_all_damage_taken:
			return 0
		if HUSH_READS.silenced(self, hitter):
			return 0   # its combat damage prevented this turn (hush_reads.gd, hushes_combat_damage)
	return maxi(hitter.cur_power + hitter_bonus.x, 0)


## Would [param hitter]'s combat damage finish [param victim] — and would
## it STAY finished (no shield in reach, not indestructible)? The one
## predicate the attack and block maths share, so a Drudge Skeletons
## with {B} open is a wall to both.
func _dies_to(game: MtgGame, victim: CardInstance, hitter: CardInstance,
		victim_bonus := Vector2i.ZERO, hitter_bonus := Vector2i.ZERO) -> bool:
	# FLANKING (CR 702.25, 2026-10-03, [member AiProfile.reads_gaze]): the
	# blocker of the pair is N smaller when the other is an attacker with N
	# instances and it has none — on whichever side of the pair it is
	# ([method _flank_pair]). A body that shrinks to nothing is put into the
	# graveyard before any damage, which neither indestructibility nor a
	# shield prevents (CR 704.5f), so this comes first.
	var flank := _flank_pair(game, victim, hitter)
	if flank != Vector2i.ZERO:
		victim_bonus -= Vector2i(flank.x, flank.x)
		hitter_bonus -= Vector2i(flank.y, flank.y)
		if victim.cur_toughness + victim_bonus.y <= 0:
			return true
	# THE SIZE IT FIGHTS AT (issue #43, 2026-12-31; fight_sizes.gd): a Giant
	# Badger blocks as a 4/4, a Goblin Elite Infantry fights as a 1/1.
	var fight: Array = FIGHT_SIZES.of_fight(game, self, victim, hitter)
	var grown_firsts := 0
	if not fight.is_empty():
		victim_bonus += fight[0]
		hitter_bonus += fight[1]
		grown_firsts = fight[2]
		if victim.cur_toughness + victim_bonus.y <= 0:
			return true
	if victim.cur_indestructible:
		return false
	# THE GAZE (2026-09-10, [member AiProfile.reads_gaze]): a Cockatrice
	# destroys what it blocks or is blocked by WHATEVER the numbers say,
	# so the reading comes before the arithmetic and not after it. It is
	# still a DESTRUCTION, which is why the two clauses this predicate
	# already ends on — indestructible above, a shield in reach below —
	# are exactly the right ones and are simply shared.
	if profile.reads_gaze and _gaze_kills(game, hitter, victim):
		return not _shieldable(game, victim)
	# ...AND ITS KIN (campaign 2026-12-19, hgaze, [member
	# AiProfile.counts_the_gaze]; gaze_reads.gd): the gaze wherever the
	# switch is on, a Venom or an Infinite Authority on the hitter, a
	# Venomous Breath's mark on it; a Kjeldoran Frostbeast that lives
	# through the victim sweeps it; and what destroys by dealing any damage
	# at all (Lowland Basilisk, Venomous Fangs) is read below, once the
	# damage that lands is known. 0 with the switch off.
	var venom := false
	if profile.counts_the_gaze:
		var kinds: int = GAZE_READS.read(game, self, hitter, victim)
		if (kinds & GAZE_READS.GAZE) != 0:
			return not _shieldable(game, victim)
		if (kinds & GAZE_READS.SWEEP) != 0 \
				and GAZE_READS.outlives(game, self, hitter, victim, victim_bonus):
			return not _shieldable(game, victim)
		venom = (kinds & GAZE_READS.VENOM) != 0
	# A BLOCKER THAT IS TAPPED deals no damage under the 1997 rules
	# ([method MtgGame.blocker_sits_out]); its gaze above is no damage.
	if game.blocker_sits_out(hitter):
		return false
	# THEIR PUMPS ARE PUBLIC (2026-09-10, [member AiProfile.reads_pumps]):
	# a creature THEY control does not die at its printed toughness, it
	# dies at the toughness their open mana can pay for — the way [method
	# _shieldable] has read their regeneration since the block audit. It
	# goes in HERE rather than at the two dozen call sites because the
	# bonus is already the right channel, so every reader of this
	# predicate — the attack risk, the block ladder, the gang, the
	# crack-back matrices — asks one question and gets one answer.
	# [method _pump_reach] answers zero for a body of OURS ([member
	# AiProfile.pumps_to_attack] is that half) and for every creature with
	# no activated ability at all, which is nearly the whole pool; the
	# bonus the caller already passed is ADDED to, never replaced.
	#
	# WHAT IS NOT HERE IS THE OTHER DIRECTION, and it is the measurement
	# of 2026-09-10 that put it where it is rather than an argument. Their
	# pump also KILLS a body of ours, and read here that reading took a
	# whole block declaration away: the ladder's first rung stopped
	# claiming the kill, no later rung caught a printed 0/1, and three
	# Carrion Ants behind six Swamps walked past three Hill Giants for six
	# damage a turn. Mountain Artillery against Vampire Lord measured
	# -2.4 +-2.8 on that half alone and -0.2 on the other. So the power
	# half is asked where we are choosing to SEND a body into it — the two
	# halves of the attack declaration, [method _attack_risk] and [method
	# _cohort_value] — and not where we are choosing to put one in FRONT
	# of it: a blocker of ours that dies to their breath has spent their
	# mana, and mana spent killing a blocker is mana that did not reach
	# our face (this engine firebreathes an unblocked attacker at the
	# player, on both sides of the table — [method
	# _offensive_combat_response]). An attacker of ours that dies to it
	# has bought nothing at all.
	#
	# It sits AFTER the gaze on purpose: a Cockatrice kills what the
	# numbers say it does not, and a pump that changes the numbers changes
	# nothing about a gaze.
	if profile.reads_pumps:
		victim_bonus += _pump_reach(game, victim)
	# THEIR FIRST STRIKE IS PUBLIC TOO (campaign 2026-10-12 f-aiA, b5-5):
	# Burning Shield Askari's {R}{R} with two Mountains open is a first
	# striker to this predicate ([method _first_strike_bits]).
	var firsts := _first_strike_bits(game, hitter, victim)
	if grown_firsts != 0:
		if firsts < 0:
			firsts = (1 if hitter.has_keyword(Mtg.Keyword.FIRST_STRIKE) else 0) \
				| (2 if victim.has_keyword(Mtg.Keyword.FIRST_STRIKE) else 0)
		firsts |= grown_firsts
	var hit := _damage_from(hitter, victim, hitter_bonus, victim_bonus, firsts)
	# THE DAMAGE SUITE (Pack 8, 2026-10-03, forecasts_tactics): where the
	# table changes combat damage — Blind Fury's double, a damage-to-
	# counters creature, Ogre Enforcer's single source — the engine's own
	# prediction, from our seat, says what the hit does.
	if hit > 0 and profile.forecasts_tactics \
			and MIRAGE_TACTICS.combat_damage_is_shaped(game, victim, hitter):
		var told := game.predict_damage(hitter, TargetRef.card(victim), hit, true, 0, pid)
		if venom and int(told["dealt"]) > 0:
			return not _shieldable(game, victim)   # any damage destroys (hgaze)
		if victim_bonus == Vector2i.ZERO:
			return bool(told["dies"]) and not _shieldable(game, victim)
		hit = int(told["dealt"])
	if venom and hit > 0:
		return not _shieldable(game, victim)   # any damage destroys (hgaze)
	if hit <= 0 or hit < victim.cur_toughness + victim_bonus.y - victim.damage:
		return false
	return not _shieldable(game, victim)


## Would [param gazer]'s own printed line destroy [param victim] for
## meeting it in combat (2026-09-10, [member AiProfile.reads_gaze])?
##
## [method _dies_to] is asked about a PAIR and is deliberately blind to
## which of the two is attacking — the crack-back matrix asks both ways
## about the same two bodies — and the gaze does not care either: its
## trigger fires on "blocks or becomes blocked". So the pair is put to
## the trigger's own condition in both roles ([constant
## Mtg.EventType.BLOCKED] carries `{attacker, blocker}`, which is what
## Cockatrice's "non-Wall" rider reads), and either answer is taken. A
## card that gazed in one direction only would be over-read by that, and
## this pool prints none; the alternative — demanding both — would
## under-read the two it does print the moment they attack.
##
## The empty-trigger bail on the first line is what keeps this off the
## cost of the matrix: nearly every creature in the pool has no triggered
## ability at all, and [method _dies_to] is asked n x m times per
## declaration.
func _gaze_kills(game: MtgGame, gazer: CardInstance, victim: CardInstance) -> bool:
	if gazer == null or victim == null or gazer == victim:
		return false
	if gazer.cur_triggered_abilities.is_empty():
		return false
	if not victim.is_creature() or victim.zone != Mtg.Zone.BATTLEFIELD:
		return false
	if not gazer.is_creature() or gazer.zone != Mtg.Zone.BATTLEFIELD:
		return false
	for trig in gazer.cur_triggered_abilities:
		if not EffectIntent.is_gaze(trig):
			continue
		if not trig.condition.is_valid():
			return true
		var as_blocker := GameEvent.new(Mtg.EventType.BLOCKED,
			{"attacker": victim, "blocker": gazer})
		if trig.condition.call(game, gazer, as_blocker):
			return true
		var as_attacker := GameEvent.new(Mtg.EventType.BLOCKED,
			{"attacker": gazer, "blocker": victim})
		if trig.condition.call(game, gazer, as_attacker):
			return true
	return false


## RAMPAGE (CR 702.23, 2026-09-10, [member AiProfile.reads_gaze]): the
## +N/+N [param attacker] takes for each of [param blockers] past the
## first. The engine applies it as the blockers are declared
## ([method MtgGame.declare_blockers]); every reading of ours that prices
## a GANG has to apply it a moment earlier, or the gang is declared on an
## attacker that is two sizes smaller than the one it meets.
##
## Zero for a gang of one, which is what makes this safe to put in every
## band predicate: a single block is the number it always was.
##
## [param game], where a caller passes it, adds what the attacker GROWS by
## once blocked ([method _blocked_growth] — Spined Sliver's +1/+1 for each
## creature blocking it), counted from the first blocker; zero with the
## gate off and outside the pre-block window, so every caller without it,
## and the null arm, reads the number it always did.
func _rampage_bonus(attacker: CardInstance, blockers: int,
		game: MtgGame = null) -> int:
	var growth := 0
	if game != null and blockers > 0:
		growth = _blocked_growth(game, attacker) * blockers
	if not profile.reads_gaze or attacker == null or blockers <= 1:
		return growth
	return maxi(attacker.cur_rampage, 0) * (blockers - 1) + growth


## THE BODY THAT GROWS WHEN IT IS BLOCKED (Pack 9 bug pass, 2026-10-06,
## [member AiProfile.forecasts_tactics]): the +N/+N for EACH blocker that
## [param attacker] takes once it is blocked — every "becomes blocked"
## trigger on the battlefield, either side's, whose own condition hears
## this attacker becoming blocked and whose printed line grows that
## creature "for each creature blocking it" ([method
## EffectIntent.growth_per_blocker]). Two Spined Slivers make a 2/2 Sliver
## blocked by one Hill Giant a 4/4: the block planner read only printed
## rampage ([member CardInstance.cur_rampage]), declared the Giant on a
## 2/2 and lost it. Counted from the FIRST blocker, unlike rampage, and
## only while the attacker is declared and the blocks are not — once they
## are, the triggers have fired and the body is the size it is.
func _blocked_growth(game: MtgGame, attacker: CardInstance) -> int:
	if not profile.forecasts_tactics or game == null or attacker == null \
			or not game.combat.attackers.has(attacker.id):
		return 0
	var step := game.current_step()
	if step != Mtg.Step.DECLARE_ATTACKERS \
			and not (step == Mtg.Step.DECLARE_BLOCKERS and game.awaiting_blockers):
		return 0
	var event := GameEvent.new(Mtg.EventType.BECOMES_BLOCKED,
		{"instance": attacker, "controller": attacker.controller_id})
	var total := 0
	for source in game.all_battlefield():
		if source.phased_out:
			continue
		for trig in source.cur_triggered_abilities:
			if not trig.listens(Mtg.EventType.BECOMES_BLOCKED):
				continue
			var per := EffectIntent.growth_per_blocker(trig.text)
			if per > 0 and trig.matches(game, source, event):
				total += per
	return total


## [method _blocked_growth] for a band of [param blockers], as the
## [Vector2i] the damage predicates read — the single-block rungs of the
## ladder, which never asked [method _rampage_vector] (rampage starts at
## the second blocker), pass it for the attacker.
func _growth_vector(game: MtgGame, attacker: CardInstance, blockers := 1) -> Vector2i:
	var growth := _blocked_growth(game, attacker) * maxi(blockers, 0)
	return Vector2i(growth, growth)


## FLANKING (CR 702.25, 2026-10-03, [member AiProfile.reads_gaze]) for the
## combat pair [param a] / [param b]: the shrink each of them takes,
## `Vector2i(on a, on b)` — N on the BLOCKER when the ATTACKER has N
## instances ([method Flanking.instances]) and the blocker none, zero
## otherwise. Applied as a -N/-N before damage by [method _dies_to] and by
## the gang rung; the crack-back model carries it per side
## ([member CombatSearch.a_flanking]).
##
## WHICH IS THE ATTACKER: the one in the live combat if either is,
## otherwise the active player's — attack planning happens on our turn
## and block planning on theirs, so the seat whose combat it is owns the
## attacker. (The crack-back's NEXT-turn combat is the model's own
## resolution, which knows its direction.) A block already declared is
## not read again: its trigger has fired and, resolved, the -1/-1 is in
## the live numbers — counting it twice would see a ghost.
func _flank_pair(game: MtgGame, a: CardInstance, b: CardInstance) -> Vector2i:
	if not profile.reads_gaze or a == null or b == null:
		return Vector2i.ZERO
	var na := Flanking.instances(a)
	var nb := Flanking.instances(b)
	if na == nb:
		return Vector2i.ZERO   # neither, or both: no blocker without it
	var attacker: CardInstance = null
	if game.combat.attackers.has(a.id):
		attacker = a
	elif game.combat.attackers.has(b.id):
		attacker = b
	elif a.controller_id == game.active_player and b.controller_id != game.active_player:
		attacker = a
	elif b.controller_id == game.active_player and a.controller_id != game.active_player:
		attacker = b
	if attacker == null:
		return Vector2i.ZERO
	var blocker := b if attacker == a else a
	var n := Flanking.instances(attacker)
	if n <= 0 or Flanking.instances(blocker) > 0:
		return Vector2i.ZERO
	if game.combat.blocks.has(blocker.id):
		# Declared: a resolved trigger is in the live numbers, but one
		# still ON THE STACK is not (Pack 8, 2026-10-03) — count those.
		n = MIRAGE_TACTICS.pending_flank(game, blocker)
		if n <= 0:
			return Vector2i.ZERO
	return Vector2i(n, 0) if blocker == a else Vector2i(0, n)


## Would attacking TAP [param inst] into an execution (2026-09-10,
## [member AiProfile.reads_gaze])? An untapped Royal Assassin with its
## mana open is why a non-vigilant body stays home, and the shape is
## Forge's `canBeKilledByRoyalAssassin` — an opposing Destroy ability,
## payable now, that can be aimed at the creature only once it is tapped.
##
## Three things have to hold and each rules a real case out. The body
## must TAP to attack (vigilance keeps a Serra Angel out of this
## entirely). The ability's line must name the tapped state and destroy a
## creature ([method EffectIntent.destroys_the_tapped]). And the spec
## must REFUSE the body as it stands: an ability that can already take it
## standing still is a threat the attack did not create — Tetsuo
## Umezawa's "target tapped or blocking creature" carries no filter at
## all in this engine, so it may aim at our body either way and is no
## reason to hold it back.
##
## Their mana is counted the way [method _shieldable] already counts it —
## untapped permanents with a mana ability, which is public to both seats
## — and their protection is read off the body the way [method
## _is_next_meal] reads a feeder's.
func _taps_into_execution(game: MtgGame, inst: CardInstance, defender: int) -> bool:
	if inst.tapped or inst.has_keyword(Mtg.Keyword.VIGILANCE):
		return false
	if not inst.is_creature() or inst.zone != Mtg.Zone.BATTLEFIELD:
		return false
	var open := 0
	for p in game.players[defender].battlefield:
		if not p.tapped and not p.cur_mana_abilities.is_empty() \
				and not (p.is_creature() and p.summoning_sick):
			open += 1
	var ref := TargetRef.card(inst)
	for source in game.players[defender].battlefield:
		if (inst.cur_protection & source.cur_colors) != 0:
			continue
		for index in source.cur_activated_abilities.size():
			var ability: ActivatedAbility = source.cur_activated_abilities[index]
			if not EffectIntent.destroys_the_tapped(ability):
				continue
			if ability.tap_cost and (source.tapped
					or (source.is_creature() and source.summoning_sick)):
				continue
			if ability.cost.mana_value() > open:
				continue
			var spec: TargetSpec = ability.effects[0].target_spec
			if spec.is_legal(game, ref, source):
				continue   # it can take the body standing still
			if not spec.filter.is_valid() or spec.filter.call(inst):
				continue   # something other than the tap is refusing
			return true
	return false


## WHAT THEIR BODY CAN GROW TO RIGHT NOW (2026-09-10, [member
## AiProfile.reads_pumps]; `docs/forge/combat.md` P2), as a +power/
## +toughness [Vector2i] — [constant Vector2i.ZERO] when it can grow no
## further.
##
## [method _shieldable] already counts their open sources against their
## cheapest regeneration shield, so a Drudge Skeletons with {B} up is a
## wall to every kill this file predicts. This is the same sentence about
## the other printed line their mana buys: the cheapest self-targeting
## [PumpEffect] ability with NO tap cost (a body that taps to pump cannot
## also block), times the activations their open sources pay for.
##
## THREE CAPS, and each one is a real card. The printed "activate only N
## times each turn" ([member ActivatedAbility.max_per_turn], read against
## the instance's own tally) is why a Fire Drake behind five Mountains is
## a 3/2 and a Vampire Bats a 4/2 — the same fact [method
## _activations_left] keeps for our own breath, read here off the ability
## because the reading is of THEIR permanent and asks nobody to pay for
## anything. Their OPEN SOURCES are the second, counted the way [method
## _shieldable] counts them (untapped permanents with a mana ability,
## public to both seats) and never from their hand, which is not. And the
## third is [method _pump_cap]: the smallest activation count past which
## no kill-or-survive answer on THIS board could still change.
##
## THE THIRD CAP IS WHY THIS IS A READING AND NOT A FANTASY. [forge]
## `ComputerUtilCombat.predictPowerBonusOfBlocker` (`ComputerUtilCombat.java:955-991`,
## the attacker twin at 1138-1322, commit `b09a3d3f`,
## docs/forge/combat.md P2) adds ONE activation per pump ability, gated by
## `ComputerUtilCost.canPayCost`, which under-reads a Frozen Shade behind
## four Swamps by three points; counting every activation the mana pays
## for is the honest read of public information. But the number that comes
## out of that has to stay a COMBAT number: a Shade behind ten Swamps
## facing one Grizzly Bears is read at +2/+2, because +3/+3 and +10/+10
## answer every question on that board exactly the same way, and a reading
## that prints 10 invites some later caller to believe it.
##
## OURS ANSWERS ZERO, deliberately. [member AiProfile.pumps_to_attack] is
## the half of this that sizes our OWN body by our OWN open mana, and it
## does it through the real planner with the second main phase and the
## held instant booked out of the pool. Two readers for one side would be
## two answers.
##
## The empty-ability bail on the second line is what keeps this off the
## cost of the crack-back matrix, exactly as [method _gaze_kills]'s is:
## [method _dies_to] is asked n x m times per declaration and nearly every
## creature in the pool has no activated ability at all.
## [param capped] false (AI campaign 2026-12-11, fread R2, [member
## AiProfile.spends_their_mana]) drops the third cap only: the breath an
## UNBLOCKED attacker puts into our face is not a kill-or-survive answer
## (doomed_blocks.gd `face_reach`).
func _pump_reach_read(game: MtgGame, inst: CardInstance, capped := true) -> Vector2i:
	# ONE GATE, ONE STORY. Every reader of this reaches it through here,
	# so the null cannot be moved by a caller that forgot its own check —
	# and [method _dies_to] keeps one anyway, because it asks this once
	# per pair and the crack-back matrix asks it n x m times.
	if not profile.reads_pumps:
		return Vector2i.ZERO
	if inst == null or (inst.cur_activated_abilities.is_empty() and inst.attachments.is_empty()):
		return Vector2i.ZERO
	if inst.controller_id == pid:
		return Vector2i.ZERO   # ours is [member AiProfile.pumps_to_attack]'s question
	if not inst.is_creature() or inst.zone != Mtg.Zone.BATTLEFIELD:
		return Vector2i.ZERO
	var who := inst.controller_id
	var best := _cheapest_pump_of(game, inst)
	if best.is_empty():
		return Vector2i.ZERO
	var bonus: Vector2i = best["bonus"]
	var index := int(best["index"])
	var source: CardInstance = best["source"]   # the body, or the aura it wears
	var ability: ActivatedAbility = source.cur_activated_abilities[index]
	var open := 0
	for p in game.players[who].battlefield:
		if not p.tapped and not p.cur_mana_abilities.is_empty() \
				and not (p.is_creature() and p.summoning_sick):
			open += 1
	# ...and of those, the activations their COLOURS pay for (2026-10-03,
	# [method _their_payable]): a Frozen Shade behind Forests breathes
	# no {B} at all. Never more than the count above, which stays the
	# ceiling it always was.
	var payable := 0
	var bound := open / int(best["price"])
	if bound > 0:
		var src := ManaPlanner.sources(game, who, {}, true, pid)
		var surcharge := _ability_extra(game, who, source, ability)
		var total: ManaCost = ability.cost
		while payable < bound and not ManaPlanner.plan_from(src, total,
				surcharge * (payable + 1)).is_empty():
			payable += 1
			total = _combined_cost(total, ability.cost)
	# ONE POOL, SHARED (2026-09-10). Their mana is spent ONCE, and until
	# this line every body of theirs was read as if the whole of it were
	# waiting for that body alone: three Carrion Ants attacking behind six
	# Swamps were three 6/7s to the block ladder, which declared no block
	# at all and took six, where the truth is six mana between three
	# bodies. It is [member AiProfile.pumps_to_attack]'s own fifth-pass
	# sentence read from the other side of the table — the split of the
	# one pool is spent as it was allotted — and the bodies it is split
	# among are the ones THIS combat can ask it of ([method
	# _pump_claimants]).
	var times := payable / _pump_claimants(game, inst)
	if ability.max_per_turn > 0:
		times = mini(times,
			maxi(ability.max_per_turn - source.ability_uses_at(index), 0))
	if capped:
		times = mini(times, _pump_cap(game, inst, bonus))
	return bonus * maxi(times, 0)


## [method _pump_reach_read], asked once per creature within one pure-read
## scan of the board ([member reads_once]; smoothness campaign 2026-12-16,
## sai-2): [method _dies_to] asks it of the victim for every pair, and a
## pumper's reading prices every other body of theirs and their mana.
func _pump_reach(game: MtgGame, inst: CardInstance, capped := true) -> Vector2i:
	var memo: Variant = _scope_memo(_reach_scopes, game) if inst != null else null
	if memo == null:
		return _pump_reach_read(game, inst, capped)
	var key := Vector2i(inst.id, 1 if capped else 0)
	var known: Variant = (memo as Dictionary).get(key)
	if known == null:
		known = _pump_reach_read(game, inst, capped)
		memo[key] = known
	return known


## The cheapest self-pump of [param inst] that its controller could
## actually activate right now, as `{index, bonus, price}` — `{}` when it
## has none (2026-09-10, [member AiProfile.reads_pumps]).
##
## The gates are the ones the pilot's own pump paths keep, read for a seat
## that is not ours and so without asking the engine to pay for anything:
## no tap cost (a body that taps to pump cannot also block), the printed
## timing riders ([method _animation_timing_open]), and a cost that is
## MANA. An Atog eats an artifact and a Fallen Angel a creature; what
## those cost is a board, not a Swamp, and nothing here prices a board —
## the same answer [method _ability_available] gives them on our own side
## of the table until a knob rules otherwise.
func _cheapest_pump_of(game: MtgGame, inst: CardInstance) -> Dictionary:
	var who := inst.controller_id
	var best: Dictionary = {}
	# Their body's own breaths and the ones the auras it wears sell
	# (2026-09-30, [method _worn_breaths]): a Grizzly Bears of theirs in
	# Firebreathing behind two Mountains is a 4/2 to the block ladder.
	for pair in _breath_sources(game, inst):
		var source: CardInstance = pair[0]
		var index: int = pair[1]
		var ability: ActivatedAbility = source.cur_activated_abilities[index]
		if ability.tap_cost or ability.cost == null:
			continue
		if not _animation_timing_open(game, source, ability, who):
			continue   # the printed timing riders, read for THEIR seat
		if ability.only_owner_may_activate and source.owner_id != who:
			continue   # a stolen Personal Incarnation answers to its owner
		if ability.cost.has_x or ability.sacrifice_cost \
				or ability.sacrifice_filter.is_valid() or ability.exile_cost \
				or ability.exile_filter.is_valid() or ability.discard_cost > 0 \
				or ability.random_discard_cost > 0 or ability.has_life_cost() \
				or ability.counter_cost_kind != "":
			continue
		var intent := EffectIntent.read(ability.effects, source.data.card_name)
		if not (intent.pump_self or (source != inst and intent.pump_host)) \
				or intent.unknown:
			continue
		var bonus := Vector2i(intent.pump_power, intent.pump_toughness)
		if bonus.x < 0 or bonus.y < 0 or (bonus.x <= 0 and bonus.y <= 0):
			continue   # a Wall of Wonder's +4/-4 is a different card
		var price := ability.cost.mana_value()
		if price <= 0:
			continue   # a free pump has no mana to read; this pool prints none
		if best.is_empty() or price < int(best["price"]):
			best = {"price": price, "bonus": bonus, "index": index, "source": source}
	return best


## HOW MANY BODIES OF THEIRS ARE ASKING THE SAME POOL FOR THE SAME COMBAT
## (2026-09-10, [member AiProfile.reads_pumps]) — never fewer than one,
## and [param inst] is always one of them.
##
## The set is the combat's own. When THEY are attacking, it is their
## attacking pumpers: those are the bodies a block can put the question
## to, and the ones left at home want nothing. When we are the seat
## declaring, it is their UNTAPPED pumpers: those are the bodies that
## could block, and a tapped one is no blocker at all (CR 509.1a).
##
## THE DIRECTION OF THE ERROR IS CHOSEN. Splitting the pool evenly
## under-reads the case where only one of their several bodies ends up in
## the combat and takes the whole of it, and that under-read pushes the
## pilot back toward the null it is measured against; reading the pool
## whole for each of them over-read a whole block declaration away, which
## is the wall this knob's own risk note is about (`docs/forge/combat.md`
## P2). Measured both ways on 2026-09-10 and the split is what the Lab
## kept.
func _pump_claimants(game: MtgGame, inst: CardInstance) -> int:
	var who := inst.controller_id
	var they_attack := game.active_player == who and not game.combat.attackers.is_empty()
	var claimants := 0
	for other in game.players[who].battlefield:
		if not other.is_creature() \
				or (other.cur_activated_abilities.is_empty() and other.attachments.is_empty()):
			continue
		if other != inst:
			if they_attack:
				if not game.combat.attackers.has(other.id):
					continue
			elif other.tapped:
				continue
			if _cheapest_pump_of(game, other).is_empty():
				continue
		claimants += 1
	return maxi(claimants, 1)


## THE CAP ON [method _pump_reach]: the smallest number of activations
## past which NO kill-or-survive answer on this board could still change
## (2026-09-10, [member AiProfile.reads_pumps]).
##
## Two questions and no third. How much power would [param inst] need to
## finish every body we have (the sum of their toughness — an attacker
## divides its power among its blockers, so the sum is the ceiling), and
## how much toughness would it need to live through every body we have
## (the sum of their power, and one more). Whichever wants more
## activations is the cap; a board with no creature of ours on it wants
## none, and the reach is zero.
##
## It is a CEILING and not a target: the predicate it feeds is binary, so
## the answers at the cap and above it are identical by construction —
## which is exactly why the number may be capped without changing a
## single decision, and why it must be, so that no reading downstream ever
## inherits a +10/+10 that means +2/+2.
func _pump_cap(game: MtgGame, inst: CardInstance, bonus: Vector2i) -> int:
	var our_power := 0
	var our_toughness := 0
	for body in game.players[pid].battlefield:
		if not body.is_creature():
			continue
		our_power += maxi(body.cur_power, 0)
		our_toughness += maxi(body.cur_toughness - body.damage, 0)
	var need := 0
	if bonus.x > 0:
		var short_power := maxi(our_toughness - maxi(inst.cur_power, 0), 0)
		need = maxi(need, ceili(float(short_power) / float(bonus.x)))
	if bonus.y > 0:
		var alive := maxi(inst.cur_toughness - inst.damage, 0)
		var short_toughness := maxi(our_power + 1 - alive, 0)
		need = maxi(need, ceili(float(short_toughness) / float(bonus.y)))
	return need


## THE SAME QUESTION ASKED OF A WHOLE BAND (2026-09-09,
## [member AiProfile.pumps_to_attack]): would [param band] TOGETHER finish
## [param victim], with [param extra] naming a what-if bonus for any of
## the bodies in it (`{instance id: Vector2i}`)?
##
## It is the "gang up" rung of [method _best_block_for] written down as a
## predicate, for the two readings that had been asking each body whether
## it kills the attacker ALONE — the recovery ([method _self_pump_once])
## and the trampler's residue ([method _absorbed_by]) — so that all three
## ask one question. For a band of ONE it is [method _dies_to] exactly,
## which is what both readings fall back to when there is no gang.
func _band_kills(game: MtgGame, victim: CardInstance,
		band: Array[CardInstance], extra: Dictionary = {}) -> bool:
	if victim.cur_indestructible or _shieldable(game, victim):
		return false
	# THEIR PUMPS ARE PUBLIC (2026-09-10, [member AiProfile.reads_pumps]):
	# a gang is a kill test, and this one does not go through
	# [method _dies_to], so the reading is put to it here in the same
	# words. Zero for a body of ours and for a creature with no ability.
	var grows := _pump_reach(game, victim)
	# A BAND WITH A GAZER IN IT KILLS whatever its damage adds up to
	# (campaign 2026-12-19, hgaze, [member AiProfile.counts_the_gaze]):
	# our own Cockatrice beside a Wall of Wood finishes a Craw Wurm.
	if profile.counts_the_gaze \
			and GAZE_READS.band_touch_kills(game, self, victim, band, grows, extra):
		return true
	var total := 0
	var bodies := 0
	for body in band:
		if body == null or body.zone != Mtg.Zone.BATTLEFIELD:
			continue
		bodies += 1
		var bonus: Vector2i = extra.get(body.id, Vector2i.ZERO)
		bonus += FIGHT_SIZES.on_blocker(game, self, victim, body)
		total += _damage_from(body, victim, bonus, grows)
	# RAMPAGE (CR 702.23, 2026-09-10, [member AiProfile.reads_gaze]): the
	# body a gang meets is not the body it was declared against — a Craw
	# Giant blocked by two is +2/+2 before any damage is assigned. Zero
	# for a gang of one, so this predicate still IS [method _dies_to]
	# there, which is what `tests/ai/test_ai_gang_blocks_2026_09_05.gd`
	# pins.
	return total > 0 and total >= victim.cur_toughness - victim.damage \
		+ _rampage_bonus(victim, bodies, game) + grows.y \
		+ FIGHT_SIZES.on_attacker(game, self, victim, band).y


## Every body of ours blocking [param victim], as the band [method
## _band_kills] asks about.
func _gang_on(game: MtgGame, victim: CardInstance) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for blocker_id in game.combat.blockers_of(victim.id):
		var body := game.find_instance(blocker_id)
		if body != null and body.zone == Mtg.Zone.BATTLEFIELD:
			out.append(body)
	return out


## The breaths the plan still owes every body of [param band] except
## [param inst], as `{instance id: Vector2i}` — the size the block was
## DECLARED on, less whatever the recovery has bought so far. A body with
## no plan, or one that has had everything it was allotted, contributes
## the printed damage it already deals and no entry here.
func _owed_bonuses(game: MtgGame, band: Array[CardInstance],
		inst: CardInstance) -> Dictionary:
	var out: Dictionary = {}
	for body in band:
		if body == inst:
			continue
		var owed := _pump_plan_for(game, body) + _pending_pumps(game, body)
		if owed <= 0:
			continue
		var pump := _self_pump_of(game, body)
		if pump.is_empty():
			continue
		out[body.id] = Vector2i(pump["bonus"]) * owed
	return out


## Can [param inst]'s controller put a regeneration shield on it right
## now? Our own creatures through the real planner; theirs by counting
## their open mana against the cheapest shield they have.
func _shieldable(game: MtgGame, inst: CardInstance) -> bool:
	if inst.controller_id == pid:
		return _can_shield(game, inst)
	if inst.regeneration_shields > 0:
		return true
	if inst.regeneration_banned_this_turn:
		return false
	var who := inst.controller_id
	for index in inst.cur_activated_abilities.size():
		var ability: ActivatedAbility = inst.cur_activated_abilities[index]
		if not _effects_regenerate(game, ability.effects, inst, inst):
			continue
		if ability.tap_cost and inst.tapped:
			continue
		if _their_payable(game, who, ability.cost, _ability_extra(game, who, inst, ability),
				_tap_spared(inst, ability)):
			return true
	return false


## Could seat [param who] pay [param cost] plus [param extra] generic from
## what is open on its side right now, COLOURS INCLUDED — read through
## OUR seat ([method ManaPlanner.plan]'s viewer), so a Spirit Guide hidden
## in their hand is not mana we may know about (rule 8). [param spared]
## is `{id: true}` left out of the payment (the {T} source itself).
##
## THE COLOUR-BLIND COUNT IT REPLACES (2026-10-03): their untapped mana
## sources were counted and compared with the mana VALUE, so a Drudge
## Skeletons behind a lone Forest was read as regenerating ({B}) and a
## Hill Giant would never kill it — in [method _shieldable], [method
## _pump_reach], [method _answered_on_arrival] and [method
## _animatable_bodies] alike.
##
## [param stored] (campaign 2026-12-16, fopp; [member
## AiProfile.counts_their_mana]): the cost is paid the way a SPELL or an
## "unless they pay" TAX is — over the payment's own rows, a charged battery
## or storage land with every counter ([method MtgGame._payment_rows], our
## seat the viewer). Off (the default: an ability of theirs, whose payment
## keeps the plain rows) or with the switch off, the plain rows as before.
func _their_payable(game: MtgGame, who: int, cost: ManaCost, extra := 0,
		spared: Dictionary = {}, stored := false) -> bool:
	if cost == null or (_cost_is_free(cost) and extra == 0):
		return true
	if stored and profile.counts_their_mana:
		return not ManaPlanner.plan_from(game._payment_rows(who, pid, spared),
			cost, extra, []).is_empty()
	return not ManaPlanner.plan(game, who, cost, extra, [], spared, pid).is_empty()


## Put a regeneration shield on [param victim] from its own ability or
## another permanent's targeted one, cheapest first; "" when none is
## affordable. Spells (Death Ward) are left to the window path — a card is
## a card, and a pre-emptive one on a guess is usually a card wasted.
func _shield(game: MtgGame, victim: CardInstance) -> String:
	var best: Dictionary = {}
	for inst in game.players[pid].battlefield:
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if not _effects_regenerate(game, ability.effects, victim, inst):
				continue
			if not _ability_available(game, inst, index, true):
				continue
			var rider := _sacrifice_price(game, inst, ability) + _discard_price(game, ability)
			if rider > 0.0 and rider >= _own_value(game, victim): continue
			var price: float = ability.cost.mana_value() + rider
			if not best.is_empty() and float(best["price"]) <= price:
				continue
			best = {"price": price, "inst": inst, "index": index}
	if best.is_empty():
		return ""
	var source: CardInstance = best["inst"]
	var ability: ActivatedAbility = source.cur_activated_abilities[int(best["index"])]
	if not _plan_and_pay(game, ability.cost, _ability_extra(game, pid, source, ability),
			[], _tap_spared(source, ability)):
		return ""
	var targets: Array = [] if ability.effects[0].target_spec == null \
		else [TargetRef.card(victim)]
	if game.activate_ability(pid, source, int(best["index"]), targets) != "":
		return ""
	return "shields %s" % victim.data.card_name


## Is a regeneration shield for [param inst] already waiting on the stack
## — its own ability, or another permanent's aimed at it? The shield
## counter only rises when that resolves; until then the "no shield yet"
## read would buy a second one.
func _shield_pending(game: MtgGame, inst: CardInstance) -> bool:
	for item in game.stack:
		if item.kind != Mtg.StackKind.ABILITY or item.controller != pid:
			continue
		if item.effects.size() != 1 or not item.effects[0].is_regeneration:
			continue
		if item.effects[0].target_spec == null:
			if item.card == inst:
				return true
			continue
		for ref in item.targets:
			if not ref.is_player and ref.instance_id == inst.id:
				return true
	return false


## Can [param inst] put up a regeneration shield right now (its own
## ability, mana in reach)? Read by the combat maths, so a Drudge Skeletons
## with {B} open blocks like the wall it is.
func _can_shield(game: MtgGame, inst: CardInstance) -> bool:
	if inst.regeneration_shields > 0:
		return true
	if inst.regeneration_banned_this_turn:
		return false
	for index in inst.cur_activated_abilities.size():
		var ability: ActivatedAbility = inst.cur_activated_abilities[index]
		if not _effects_regenerate(game, ability.effects, inst, inst):
			continue
		if not _ability_available(game, inst, index):
			continue
		if _cost_is_free(ability.cost) \
				or not _plan_taps(game, ability.cost, _ability_extra(game, pid, inst, ability)).is_empty() \
				or game.players[pid].mana_pool.can_pay(ability.cost):
			return true
	return false


## Does [param data] COUNTER the spell it targets?
##
## The effect-class reader cannot tell: four of this pool's counterspells
## are built from a CARD-LOCAL `class X extends EffectBase` (Power Sink,
## Mana Drain, Spell Blast, Force Spike — 33, 29, 7 and 1 deck files
## between them), so `e is CounterEffect` was false for all of them. They
## were therefore neither filtered out of the main phase by [method
## _is_reactive] nor offered to [method _try_counter]: dead cards in hand
## for the whole game, in a third of the shipped deck pool.
##
## The card's own ORACLE LINE is the reading that does not care how the
## effect was built, and it separates the counterspells from the two cards
## that COPY a spell instead (Fork, Reverberation — "Copy target ..."),
## which must not be fired as answers.
static func _is_counterspell(data: CardData) -> bool:
	for e in data.spell_effects:
		if e is CounterEffect:
			return true
	for effect in data.spell_effects:
		if effect.target_spec != null \
				and effect.target_spec.kind == TargetSpec.Kind.SPELL \
				and data.oracle_text.begins_with("Counter target "):
			return true
	return false


## THE PRICE A SOFT COUNTER LETS ITS VICTIM WALK THROUGH FOR: the `{N}`
## of *"Counter target spell unless its controller pays {N}"*, read off
## the card's own oracle line exactly as [method _is_counterspell] reads
## the first one, and for the same reason — the effect class cannot say
## it (CR 701.5a: the spell is countered only if the price goes unpaid).
##
## [constant UNLESS_NONE] for a HARD counter, one that prints no such
## line; [constant UNLESS_X] when the price is the {X} we ourselves name,
## which is the one price this seat controls. A line this reader cannot
## parse is read as no price at all, which prices the card as the hard
## counter it is not — the mild direction, and the pool holds exactly two
## of the shape (Power Sink's {X}, Force Spike's {1}) and both parse.
const UNLESS_NONE := -1
const UNLESS_X := -2


static func _unless_price(data: CardData) -> int:
	var at := data.oracle_text.find("unless its controller pays {")
	if at < 0:
		return UNLESS_NONE
	var opened := data.oracle_text.find("{", at)
	var closed := data.oracle_text.find("}", opened)
	if closed < 0:
		return UNLESS_NONE
	var body := data.oracle_text.substr(opened + 1, closed - opened - 1)
	if body == "X":
		return UNLESS_X
	return int(body) if body.is_valid_int() else UNLESS_NONE


## The mana [param who] can still reach: what is floating in their pool
## plus every untapped permanent of theirs the planner would tap — the
## same list this seat builds for itself ([method _mana_sources]), asked
## of the other seat. All of it is public: an untapped permanent and the
## ability printed on it are on the table, and nothing here reads a hand,
## a library or a decision.
##
## It is the PLANNER's list and therefore slightly short: a source whose
## ability carries a rider the planner does not model (a life cost, a
## sacrifice, a counter to remove) is left out of it, so a seat holding
## one can pay a little more than this says. Short is the direction that
## costs a counter rather than a game — the price we name is one they
## might just cover — and the alternative is a second mana model beside
## the one this whole file already shares.
##
## It is read through OUR seat ([method ManaPlanner.sources]'s viewer): a
## Spirit Guide hidden in their hand is not open mana we may know about.
##
## AS THEIR PAYMENT MAKES IT (campaign 2026-12-16, fopp; [member
## AiProfile.counts_their_mana]): the row sum (the switch off) reads a charged mana battery
## as the one mana it makes with no counter spent, a dual land once per
## color it makes (two Tundras are four, a City of Brass five) and the
## artifact-only mana of Mishra's Workshop as tax money. A counter's tax, a
## ransom, a Refrain's X is ONE payment made as the spell resolves ([method
## EffectBase.unless_paid] — CR 118.12a), over the payment's own rows: each
## source tapped once, a charged battery or storage land with every counter
## ([method MtgGame._payment_rows]), restricted mana only where its key
## allows. So with the switch on this is the engine's own reach of such a
## payment ([method EffectBase.most_payable]), our seat the viewer: the
## count cannot drift from what they can pay. [param cap] bounds the probe
## for a question that has a ceiling (a Power Sink's largest X); off, it is
## not read.
func _their_open_mana(game: MtgGame, who: int, cap := -1) -> int:
	if profile.counts_their_mana:
		return EffectBase.most_payable(game, who, cap, pid)
	var total := 0
	for source in ManaPlanner.sources(game, who, {}, true, pid):
		total += int(source[3])
	return total


## [param who]'s mana for SEPARATE payments of {1} (Fade Away's "for each
## creature ... unless they pay {1}"; fopp): each source once, a charged
## battery at the one mana it makes alone — each of those payments spends
## the fewest counters, so a battery pays one {1} and is tapped — plus what
## floats. Read through our seat ([method URZA_TACTICS.rows_mana]).
func _their_separate_mana(game: MtgGame, who: int) -> int:
	return URZA_TACTICS.rows_mana(ManaPlanner.sources(game, who, {}, true, pid), true)


## A SOFT COUNTER THEY PAY THROUGH (campaign 2026-12-16, fopp; [member
## AiProfile.counts_their_mana]): is [param inst]'s "counter target spell
## unless its controller pays {N}" ([method _unless_price]) a price the
## caster of [param top] can pay right now ([method _their_open_mana]) —
## Power Sink's at the largest X we could name? Then the card is no counter
## here: they pay, the spell resolves, and the card and our mana are gone
## for a few of their mana that come back at their untap. [method
## _try_counter] keeps it for a turn they are tapped low and asks the next
## answer in the order. [forge] the same decision, `CounterAi.canPlayAI`
## (forge-ai/src/main/java/forge/ai/ability/CounterAi.java:94-120, commit
## b09a3d3f: `toPay <= usableManaSources` is CantAfford unless the card is
## reusable). False with the switch off, for a hard counter, and when we
## cannot name an X at all (the cast reads that itself).
func _paid_through(game: MtgGame, inst: CardInstance, top: StackItem) -> bool:
	if not profile.counts_their_mana:
		return false
	var price := _unless_price(inst.data)
	if price == UNLESS_NONE:
		return false
	if price == UNLESS_X:
		price = _max_affordable_x(game, inst.data.cost,
			game.spell_surcharge(pid, inst.data) + OWN_GOAL.cast_mana_toll(game, self, inst),
			_spell_sources(game), inst.data.x_color, game.mana_usage_keys(inst.data, inst))
		if price <= 0:
			return false
	return _their_open_mana(game, top.controller, price) >= price


## The spec [method _try_counter] would fire [param inst] at this spell
## with, or null when the card is no answer to it. The three shapes that
## loop knows, in its own order: the shared [CounterEffect], a card-local
## counterspell ([method _is_counterspell]) and a modal card one of whose
## modes is a counter.
func _counter_spec(game: MtgGame, inst: CardInstance,
		top_ref: TargetRef) -> TargetSpec:
	for effect in inst.data.spell_effects:
		if effect is CounterEffect \
				and effect.affects_spell(game.find_instance(top_ref.instance_id)) \
				and effect.target_spec.is_legal(game, top_ref, inst):
			return effect.target_spec
	if _is_counterspell(inst.data) and not _uncounterable(game, top_ref):
		for effect in inst.data.spell_effects:
			if effect.target_spec != null \
					and effect.target_spec.kind == TargetSpec.Kind.SPELL:
				return effect.target_spec
	for mode in inst.data.modes:
		var m_effects: Array = mode["effects"]
		if m_effects.size() == 1 and m_effects[0] is CounterEffect \
				and m_effects[0].affects_spell(game.find_instance(top_ref.instance_id)) \
				and m_effects[0].target_spec.is_legal(game, top_ref, inst):
			return m_effects[0].target_spec
	return null


## THE COUNTERS IN HAND, THE BEST ANSWER TO THIS SPELL FIRST (2026-09-10,
## [member AiProfile.ranks_counters]).
##
## [method _try_counter] walked the hand in the order the cards sit in it
## and cast the first one that could legally answer, so WHICH counter
## answered a Serra Angel was the shuffle's business. A Mana Drain and a
## Power Sink in the same hand meant the Drain went on whatever came
## first — and against a tapped-out caster the Sink is the card that
## stops that spell for two mana, while the Drain is the one that stops
## anything.
##
## Five keys, and every one is read off the board and the cards' own
## lines:
##
##  1. CAN WE PAY FOR IT. A counter the mana on the table does not cover
##     is not an answer, and it sorts last so the loop reaches one that
##     is. This is a fix as much as an ordering: the loop RETURNS what
##     [method _cast_response] gives it, so a legal counter it could not
##     afford used to end the search with a pass.
##  2. DOES IT STOP THE SPELL. A soft counter is a counter only while the
##     price it prints is out of the caster's reach: a Force Spike into
##     an untapped land, or a Power Sink whose unpayable X we cannot
##     afford, is a card thrown away. This is the "hard before
##     unless-cost" half of the rule, and it is also why a Sink is not
##     cast at all when they can pay it and something else in hand
##     answers — that card is simply ahead of it.
##  3. WHAT IT COSTS US NOW, the X included: cheap before dear.
##  4. THE NARROW CARD BEFORE THE WIDE ONE — a spec carrying a filter of
##     its own (Remove Soul's creature spells, an Elemental Blast's
##     colour) is spent before the one that answers anything.
##  5. THE CARD WE WOULD RATHER KEEP, kept. A Power Sink for one and a
##     Mana Drain both cost two mana against a tapped-out caster; the
##     Sink is the lesser card, so the Sink is what a Grizzly Bears gets
##     and the Drain is still in hand when the Serra Angel comes.
##
## The hand's own index is the last key, so the order is total and a
## seeded duel replays it ([method Array.sort_custom] is not stable).
## With the knob off the hand is returned untouched, which is the null.
##
## [forge] the shape is `ComputerUtil.counterSpellRestriction`
## (forge-ai/src/main/java/forge/ai/ComputerUtil.java:160-214), chosen by
## `AiController.chooseCounterSpell` (:691-717), commit b09a3d3f: its
## unless-cost arm scores a counter the caster cannot pay through far
## above one they can, and its `validTgts` arm puts the narrow card
## first. The scores themselves are not ported — there they are a sum of
## magic numbers, here they are a sort.
func _counter_order(game: MtgGame, top: StackItem, top_ref: TargetRef) -> Array:
	var hand: Array = game.playable_cards(pid)
	if not profile.ranks_counters:
		return hand
	var open_mana := _their_open_mana(game, top.controller)
	var sources := _spell_sources(game)
	var rows: Array = []
	for i in hand.size():
		rows.append(_counter_key(game, hand[i], top_ref, open_mana, sources, i))
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		for k in 6:
			if a[k] != b[k]:
				return a[k] < b[k]
		return false)
	var out: Array = []
	for row in rows:
		out.append(row[6])
	return out


## One row of [method _counter_order]'s sort: the five readings, the
## hand's index and the card. A card that answers nothing here sorts
## behind every card that does — the loop skips it either way, so its
## place among its own kind does not matter.
func _counter_key(game: MtgGame, inst: CardInstance, top_ref: TargetRef,
		open_mana: int, sources: Array, index: int) -> Array:
	var no_answer := [1, 1, 99, 1, 99.0, index, inst]
	var spec := _counter_spec(game, inst, top_ref)
	if spec == null:
		return no_answer
	var data := inst.data
	# ...and the "{2} more" for naming a Kaervek's Torch (Pack 8): the
	# spell this counter would answer is the one it is priced against.
	var surcharge := game.spell_surcharge(pid, data) + game.targets_surcharge([top_ref], inst)
	var keys: Array = game.mana_usage_keys(data, inst)
	var unless := _unless_price(data)
	var unpayable := 0   # 1 = the mana on the table does not cover it
	var walks := 0       # 1 = the caster can simply pay past it
	var x := 0
	if data.cost.has_x:
		var max_x := _max_affordable_x(game, data.cost, surcharge + OWN_GOAL.cast_mana_toll(game, self, inst), sources,   # the X leaves a toll on the cast
			data.x_color, keys)
		if spec.source_filter.is_valid():
			# Spell Blast: the X is the mana value on the stack, and the
			# spec is the only thing that knows which.
			x = _x_that_makes_legal(game, inst, spec, top_ref, max_x)
			if x < 0:
				return no_answer
		elif unless == UNLESS_X:
			x = open_mana + 1
			if x > max_x:
				x = max_x
				walks = 1
		else:
			x = max_x
		if max_x <= 0:
			unpayable = 1
	elif _plan_taps_from(sources, data.cost, surcharge, keys).is_empty() \
			and not _free_at(data.cost, surcharge):
		unpayable = 1
	if unless >= 0 and open_mana >= unless:
		walks = 1
	return [unpayable, walks, data.cost.mana_value() + surcharge + maxi(x, 0),
		0 if spec.filter.is_valid() else 1, Evaluator.card_value(data),
		index, inst]


## THE SHAPE OF THE SPELL, not its price (2026-09-10,
## [member AiProfile.counters_by_shape]; wave 2, `docs/forge/casting.md`
## P2). [constant SHAPE_ALWAYS], [constant SHAPE_NEVER] or
## [constant SHAPE_BAR] — "ask [member AiProfile.counter_threshold], as
## this seat always did".
##
## WHY A PRINTED WORTH IS THE WRONG INSTRUMENT. [method
## Evaluator.card_value] reads a card's cost and its printed numbers, and
## the spells that decide a game have neither: probed at HEAD, Wrath of
## God prices at 5.00, Fireball at 2.50, Time Walk at 3.00 and Wheel of
## Fortune at 4.00, so a Sorcerer (bar 5.5) watched a Wrath take four
## Serra Angels off its own table and every rung let a Fireball for eight
## resolve at eight life. Meanwhile a Serra Angel at 10.00 ate the
## Counterspell with a Swords to Plowshares in hand and a Plains untapped.
##
## THE FIVE ALWAYS CLAUSES, each a shape and none a name:
##
##  1. A SWEEPER that takes more off our board than off theirs by a 2/2's
##     worth ([constant SWEEP_BAR] — the bar our own sweeps have to clear
##     to be worth casting, read from the other side of the table).
##  2. DAMAGE AT OUR FACE that is lethal, or that puts us on the panic
##     line — the same reading [method _packet_worth] makes of a waiting
##     packet one step later, so the counter and the Circle answer the
##     same Fireball with the same number. The X is the one on the STACK,
##     which is public. A sweeper that hits PLAYERS is read here as well
##     as at clause 1: against a control deck with two creatures on the
##     table, an Earthquake for eight is not a board sweep at all.
##  3. A DRAW AT OUR LIBRARY that empties it: they win at our next draw
##     step (CR 704.5b) and nothing we draw on the way changes it — the
##     mirror of [method _decking_draw], which reads it in our favour.
##  4. AN EXTRA TURN ([member EffectIntent.extra_turns]). An untap, a
##     draw, a land drop and a whole attack, and no bar prices it.
##  5. A WHEEL ([member EffectIntent.wheels]) while OUR hand is the
##     fuller. The swing is `their hand − our hand` (P5's arithmetic: the
##     refill count cancels), measured against the hand the counter leaves
##     us. A REROLL that gives each player back what it took nets nobody
##     anything and is not a clause.
##
## THE STEAL IS NOT A CLAUSE, and P2's list names it. It DID NOT REPRODUCE:
## [method _try_counter] has raised the threat to the worth of any card of
## OURS the top spell targets since long before this knob — the line
## written for a counter-war — and a Control Magic names our Serra Angel,
## so the Angel's 10.00 is already the number the bar is asked. A second
## copy of that reading would fire only where the first refuses, which is a
## steal on a creature the bar itself would not spend a counter for.
## `tests/ai/test_ai_counters_by_shape_2026_09_10.gd` pins the board on
## both arms so nobody builds it twice.
##
## THE COUNTER-WAR is not a clause either, and for the same reason: that
## reading predates this knob and stands unchanged.
##
## NEVER is asked last and only when no ALWAYS clause fired, so a lethal
## Fireball is never let through because we hold an answer to it.
const SHAPE_NEVER := -1
const SHAPE_BAR := 0
const SHAPE_ALWAYS := 1


func _counter_shape(game: MtgGame, top: StackItem) -> int:
	var me := game.players[pid]
	var them := game.players[top.controller]
	var intent := _intent_of(top.card)
	# 1. THE SWEEPER.
	if intent.sweeper != null and _their_sweep_loss(game, intent.sweeper,
			top.x_value) >= SWEEP_BAR:
		return SHAPE_ALWAYS
	# 2. THE BURN AT OUR FACE.
	var at_us := _damage_at_us(game, top, intent)
	if at_us > 0:
		if at_us >= me.life:
			return SHAPE_ALWAYS
		if float(me.life - at_us) \
				<= profile.chump_threshold * (1.5 - profile.aggression):
			return SHAPE_ALWAYS
	# 3. THE DRAW THAT DECKS US.
	if _draw_at_us(game, top, intent) >= me.library.size() \
			and me.library.size() > 0:
		return SHAPE_ALWAYS
	# 4. THE EXTRA TURN — unless it is the LAST one (the Mirage bug pass,
	# 2026-10-04, forecasts_tactics): Final Fortune and Last Chance end in
	# their caster's own loss, and a counter saves them from it. Countered
	# only when the turn kills us first — their unblockable damage, counted
	# twice for the attack of the turn it is cast in.
	if intent.extra_turns > 0:
		if profile.forecasts_tactics and PORTAL_TACTICS.loses_after_extra_turn(top.card.data):
			return SHAPE_ALWAYS if 2 * PORTAL_TACTICS.extra_turn_damage(game, top.controller) \
				>= me.life else SHAPE_NEVER
		return SHAPE_ALWAYS
	# 5. THE WHEEL. `me.hand.size() - 1` is the hand the counter leaves us,
	# which is the hand the refill would have to fill.
	if intent.wheels > 0 and me.hand.size() - 1 > them.hand.size():
		return SHAPE_ALWAYS
	if _answered_later(game, top, intent):
		return SHAPE_NEVER
	return SHAPE_BAR


## What THEIR sweeper would take off our board net of theirs, on the
## evaluator's own board scale — [method _sweep_value] read from the other
## side of the table, and deliberately not that function: its relief, its
## land reading and its life terms are all about a sweep WE cast, and the
## question here is only whose board it clears.
func _their_sweep_loss(game: MtgGame, effect: EffectBase, x_value: int) -> float:
	var n := 0
	if effect is DamageAllEffect:
		n = x_value if effect.use_x else effect.amount
		if n <= 0:
			return 0.0
	elif not (effect is DestroyAllEffect):
		return 0.0
	var loss := 0.0
	# THEIR targeted sweep reaches OUR side alone (Pack 8, Simoon).
	var scope := MIRAGE_TACTICS.sweep_scope(game, effect, game.opponent_of(pid)) \
		if profile.forecasts_tactics else -1
	for inst in game.all_battlefield():
		if not _sweep_kills(effect, inst, n, scope):
			continue
		var worth := Evaluator.permanent_value(inst, profile)
		loss += worth if inst.controller_id == pid else -worth
	return loss * Evaluator.W_BOARD


## The damage [param top] would deal to THIS SEAT'S FACE at the X it was
## cast for, or 0.
##
## A DIVIDED spell (Fireball at several targets) splits its damage, and
## the split is the caster's; the honest floor is what is left after every
## other target has taken the one point it must — CR 601.2d, "each target
## must be assigned at least one".
func _damage_at_us(game: MtgGame, top: StackItem, intent: EffectIntent) -> int:
	# A SWEEPER THAT HITS PLAYERS (Earthquake, Hurricane) lands the same
	# points on our face with no target list to read them off. The board
	# half of it is clause 1's; this is the face half, and against a
	# control deck with two creatures the face half is the whole spell.
	if intent.sweeper is DamageAllEffect and intent.sweeper.hit_players:
		var n: int = top.x_value if intent.sweeper.use_x else intent.sweeper.amount
		return maxi(n, 0)
	var total := intent.damage_at(top.x_value)
	if total <= 0:
		return 0
	var at_us: TargetRef = null
	var others := 0
	for t in top.targets:
		if t == null:
			continue
		if t.is_player and t.player_id == pid:
			at_us = t
		else:
			others += 1
	if at_us == null:
		return 0
	# "Divided AS YOU CHOOSE" announces each share as it is cast (CR
	# 601.2d): ours is on our target (bug hunt 2026-10-21) — and
	# "divided EVENLY" is the X over the targets chosen (Fireball; gap
	# review 2026-11-10, r1b-2: X=20 at us and three others is 5, not 17).
	if (intent.divided_shares and at_us.amount > 0) or intent.divided_evenly:
		return intent.damage_from(top, at_us)
	if intent.damage_divided and others > 0:
		return maxi(total - others, 0)
	return total


## The cards [param top] would draw off OUR library at the X it was cast
## for, or 0 — the mirror of [method _decking_draw], which asks the same
## question in our favour.
func _draw_at_us(game: MtgGame, top: StackItem, intent: EffectIntent) -> int:
	if not (intent.draws > 0 or intent.draws_use_x):
		return 0
	for t in top.targets:
		if t != null and t.is_player and t.player_id == pid:
			return intent.draws + (top.x_value if intent.draws_use_x else 0)
	return 0


## WEISSMAN'S RULE (2026-09-10): is there a card in hand that answers
## [param top] AFTER it resolves, for less than the counter costs?
##
## *"A capability of a different kind"* (`docs/ROADMAP.md`): the counter is
## the answer to what nothing else in the hand can touch, so a creature we
## hold a Terror for is let through and the Counterspell is still there
## when the Wrath comes. It cannot apply to a sorcery or an instant —
## there is nothing left to answer — nor while our own hand is down to the
## counter itself, which is the moment the discipline becomes a loss.
##
## THE RISK THE NOTE NAMED, and it is the whole of the second half: *"the
## rule must check [method _plan_taps] for the answer at the opponent's
## next end step, not just its presence"*. A Hypnotic Specter let through
## because a Terror sits in hand is a card in hand and a Specter on the
## table when the black mana is not there, so the answer is planned
## against this seat's own sources ([method _plan_taps_from]) and refused
## when the plan comes back empty. The list is the one standing NOW rather
## than a modelled untap, and it is the same list either way: this seat is
## looking at a spell on THEIR turn with a counter in hand, which is a
## turn its lands have been untapped for since its own untap step.
##
## The answer's legality is read as far as a spell on the STACK can be
## read: the spec's kind and its own filter put to the card, and the
## printed protection put to the answer's colours the way [method
## TargetSpec.refusal_reason] puts it. A creature that will be legal only
## once something else has happened is not counted.
func _answered_later(game: MtgGame, top: StackItem, intent: EffectIntent) -> bool:
	var me := game.players[pid]
	if me.hand.size() <= 1:
		return false          # the counter is all we have: cast it
	var host := top.card
	if not (host.is_creature() or host.is_type(Mtg.CardType.ENCHANTMENT)
			or host.is_type(Mtg.CardType.ARTIFACT)):
		return false
	if intent.counters:
		return false          # a counter-war is settled by the prize, not by this
	var sources := _spell_sources(game)
	var counter_price := 99
	for inst in me.hand:
		if _is_counterspell(inst.data):
			counter_price = mini(counter_price, inst.data.cost.mana_value())
	var answers := 0
	for inst in me.hand:
		if inst.is_land() or _is_counterspell(inst.data):
			continue
		if _refused.has(str(inst.id)):
			continue
		var answer := _intent_of(inst)
		if not _answers_the_host(game, inst, answer, host):
			continue
		if inst.data.cost.mana_value() >= counter_price:
			continue          # not cheaper: the counter is the better card here
		if _plan_taps_from(sources, inst.data.cost,
				game.spell_surcharge(pid, inst.data),
				game.mana_usage_keys(inst.data, inst)).is_empty():
			continue          # the Terror in hand with no Swamp is no answer
		answers += 1
	# THE ANSWER MUST BE SPARE, and this clause is what the Lab put here
	# (see the method's own note). Every permanent already on their side
	# has a claim on the removal in our hand, so one Swords to Plowshares
	# against a Savannah Lions on the table is not a reason to let a White
	# Knight resolve — it is a reason to counter one and Swords the other.
	var claims := 0
	for inst in game.players[top.controller].battlefield:
		if inst.is_creature() and not inst.has_keyword(Mtg.Keyword.DEFENDER):
			claims += 1
	return answers > claims


## Would [param answer] in hand deal with [param host] once it is on the
## battlefield? The reading a spell on the STACK allows: the shape, the
## spec's kind, the spec's own filter and the printed protection.
func _answers_the_host(game: MtgGame, inst: CardInstance,
		answer: EffectIntent, host: CardInstance) -> bool:
	if _choice_modal(inst.data) or answer.target_spec == null:
		return false
	if answer.damage_uses_x or answer.sweeper != null:
		return false          # sized on a board we cannot see yet
	var spec := answer.target_spec
	if host.is_creature():
		if not answer.answers_creatures():
			return false
		if spec.kind != TargetSpec.Kind.CREATURE \
				and spec.kind != TargetSpec.Kind.ANY \
				and spec.kind != TargetSpec.Kind.PERMANENT:
			return false
		if answer.damage > 0 and not answer.removes \
				and answer.damage < host.cur_toughness:
			return false      # a Bolt is no answer to a Serra Angel
	else:
		if not answer.removes:
			return false
		if spec.kind != TargetSpec.Kind.PERMANENT:
			return false
	if spec.filter.is_valid() and not spec.filter.call(host):
		return false
	if spec.game_filter.is_valid() and not spec.game_filter.call(game, host):
		return false
	if (host.cur_protection & inst.cur_colors) != 0:
		return false
	return true


## Counter the top opposing spell when the threat clears the profile bar.
func _try_counter(game: MtgGame) -> String:
	if game.stack.is_empty():
		return ""
	var top: StackItem = game.stack.back()
	if top.kind != Mtg.StackKind.SPELL or top.controller == pid:
		return ""
	if not _counter_clears_bar(game, top):
		return ""
	var top_ref := TargetRef.card(top.card)
	# THE ORDER (2026-09-10, [member AiProfile.ranks_counters]): the hand's
	# own, until this landed — and still, with the knob off.
	# THE SEARCH GOES ON PAST A REFUSAL (campaign 1209r, fai A2): each cast
	# below used to be `return`ed even when it came back "" — the engine
	# refused it (Withering Boon's three life at two), the planner found no
	# taps, a toll — so the next counter in hand was never asked and the
	# refused card led the order for the rest of the step. A card the
	# refusal memo names is skipped, and a refusal hands on to the next.
	for inst in _counter_order(game, top, top_ref):
		if _refused.has(str(inst.id)):
			continue
		if _payout_burns(game, inst, top):
			continue   # review 2026-10-21 (ai-4): a Mana Drain whose payout would only burn
		if _paid_through(game, inst, top):
			continue   # fopp (counts_their_mana): a price they can pay is no counter; kept
		var tried := false   # this card's cast came back refused: never ask it twice
		# Plain counterspells — but only when the spell CAN be countered by
		# this card (Remove Soul only stops creature spells).
		for effect in inst.data.spell_effects:
			if effect is CounterEffect \
					and effect.affects_spell(top.card) \
					and effect.target_spec.is_legal(game, top_ref, inst):
				var plain := _cast_response(game, inst, [top_ref])
				if plain != "":
					return plain
				tried = true
				break   # refused: the next card in the order
		# Counterspells the effect-class reader cannot see (card-local
		# effects — see [method _is_counterspell]) — and never at a spell
		# that "can't be countered" (Pack 9 E6, [method _uncounterable]).
		if not tried and _is_counterspell(inst.data) and not _uncounterable(game, top_ref):
			for effect in inst.data.spell_effects:
				if effect.target_spec == null \
						or effect.target_spec.kind != TargetSpec.Kind.SPELL:
					continue
				var x := 0
				if inst.data.cost.has_x:
					var max_x := _max_affordable_x(game, inst.data.cost,
						game.spell_surcharge(pid, inst.data) + OWN_GOAL.cast_mana_toll(game, self, inst), _spell_sources(game),   # the X leaves a toll on the cast
						inst.data.x_color, game.mana_usage_keys(inst.data, inst))
					if effect.target_spec.source_filter.is_valid():
						# "COUNTER TARGET SPELL WITH MANA VALUE X" (Spell
						# Blast): the X is not "as deep as the mana goes",
						# it is exactly the mana value on the stack, and
						# the SPEC is the only thing that knows which — so
						# try each affordable X on until one names the
						# spell (CR 115.4). Nothing could do that until
						# `MtgGame.casting_x` learned to answer for a
						# PROPOSED X, which is why the 2026-09-04 sweep
						# recognised this card as a counterspell and it
						# still never fired.
						x = _x_that_makes_legal(game, inst, effect.target_spec,
							top_ref, max_x)
						if x < 0:
							continue
					else:
						# THE UNLESS-COST'S X (2026-09-10, [member
						# AiProfile.ranks_counters]): the smallest X the
						# caster cannot pay, which is the mana they can
						# still reach plus one — not "as deep as the mana
						# goes", which spent eight Islands making a
						# one-mana price unpayable. Whenever that X is out
						# of our own reach the old maximum stands, and so
						# does the card's own resolution: a price they CAN
						# pay is a counter that does not counter, which is
						# why the ranking above has already put anything
						# else in hand that answers ahead of it.
						x = max_x
						if profile.ranks_counters:
							var beyond := _their_open_mana(game, top.controller, max_x) + 1
							if beyond <= max_x:
								x = beyond
						if x <= 0:
							continue
				if not game.target_legal_at(effect.target_spec, top_ref, inst, x):
					continue
				var local := _cast_response(game, inst, [top_ref], 0, "", x)
				if local != "":
					return local
				tried = true
				break   # refused: the next card in the order
		# Modal cards with a counter mode (Blue/Red Elemental Blast).
		for mode_i in (0 if tried else inst.data.modes.size()):
			var m_effects: Array = inst.data.modes[mode_i]["effects"]
			if m_effects.size() == 1 and m_effects[0] is CounterEffect \
					and m_effects[0].affects_spell(top.card) \
					and m_effects[0].target_spec.is_legal(game, top_ref, inst):
				var modal := _cast_response(game, inst, [top_ref], mode_i)
				if modal != "":
					return modal
				break   # refused: the next card in the order
	# THE DELAY (Pack 9 E6, 2026-10-06, forecasts_tactics): no counter in
	# hand answered — a spell exiled with delay counters ([method _try_delay]).
	return _try_delay(game, top_ref)


## Is [param top] — an opposing spell on the stack — worth a counter at
## all? The threat against [member AiProfile.counter_threshold], the
## shape before the bar ([method _counter_shape]) and the Abyss's trust.
## Lifted out of [method _try_counter] on 2026-10-03 so the tactics
## readers ask the SAME question: Force of Will's branch in
## `alliances_tactics.gd` countered anything over a flat 2.0, so a
## Magician (bar 7.0) Forced a Llanowar Elves. [param raise] lifts the bar
## by what the counter itself costs beyond its mana (review of 2026-10-21,
## ai-4: the burn a Mana Drain's payout leaves, [method _payout_burns]);
## a spell whose shape is countered at any bar is countered still.
func _counter_clears_bar(game: MtgGame, top: StackItem, raise := 0.0) -> bool:
	# THE THREAT, NOT THE PRINT (campaign 1209r, fai A2, [member
	# AiProfile.prices_threats]): what the spell would DO to this seat —
	# a wall that only blocks, an unanswered flier's clock, the live worth
	# of the permanent a removal takes ([code]counter_threat.gd[/code]).
	# Off, its printed worth, as it always was.
	var threat := COUNTER_THREAT.price(game, self, top) if profile.prices_threats \
		else Evaluator.card_value(top.card.data)
	# THE LAST PIECE OF THEIR LOOP (2026-10-19, CARD-COMBOS) is countered
	# at any bar; one that leaves the loop a piece short at most bars.
	threat = maxf(threat, CARD_COMBOS.counter_threat(game, self, top.card, top.controller))
	# An opposing counterspell aimed at OUR spell threatens that spell's
	# whole value — counter-wars are judged by the contested prize.
	for t in top.targets:
		if t != null and not t.is_player:
			var target := game.find_instance(t.instance_id)
			if target != null and target.controller_id == pid:
				threat = maxf(threat, Evaluator.card_value(target.data))
	# THE SHELTER CAST (2026-09-10, AiProfile.trusts_abyss): a creature
	# spell is sometimes worth far more than it prints, because what it
	# does on that board is take the feeder's next meal away from a body
	# twice its size (_shelter_swing). It is read BEFORE the bar, because
	# the whole point of it is a one-drop the bar would never look at.
	var shelter := 0.0
	if profile.trusts_abyss and top.card.is_creature():
		shelter = _shelter_swing(game, top.card, top.controller)
		threat = maxf(threat, shelter)
	# THE SHAPE BEFORE THE BAR (2026-09-10, AiProfile.counters_by_shape):
	# what the spell DOES and what our own hand can answer, asked before
	# the one number. ALWAYS skips the bar, NEVER skips the counter, and
	# between them the bar is exactly what it was — which is the null.
	var shape := SHAPE_BAR
	if profile.counters_by_shape:
		shape = _counter_shape(game, top)
	if shape == SHAPE_NEVER:
		return false
	if shape != SHAPE_ALWAYS and threat < profile.counter_threshold + raise:
		return false
	# THE ABYSS AS AN ANSWER (2026-09-08, AiProfile.trusts_abyss): a
	# creature that will be the next meal of a feeder on the table dies
	# at their upkeep having blocked once at most; the counter is saved
	# for what the feeder cannot eat. A body that is the next meal ONLY
	# because it shelters a dearer one is not that body: the feeder eats
	# it and the threat we were trusting the feeder to answer walks away,
	# so the trust is withheld exactly where the swing says it should be.
	if profile.trusts_abyss and top.card.is_creature() and shelter <= 0.0 \
			and shape != SHAPE_ALWAYS \
			and _is_next_meal(game, top.card, top.controller):
		return false
	return true


## [method _counter_clears_bar]'s threat reader (campaign 1209r, fai A2).
const COUNTER_THREAT := preload("res://engine/ai/counter_threat.gd")


## THE PAYOUT THAT BURNS (review of 2026-10-21, finding ai-4; [member
## AiProfile.forecasts_tactics]). Mana Drain counters a spell and adds {C}
## equal to its mana value at the beginning of our next main phase, and
## neither the bar nor the order ([method _counter_clears_bar], [method
## _counter_order]) priced that mana. Under a mana-burn rule — the
## player's default preset — a six-mana Book of Rass drained into a hand
## that could spend none of it cost 6 life at that main phase; in the
## Deck Lab The Deck went from 18 to 12 that way.
##
## So the payout is priced as the burn it leaves: the {C} the cards in
## hand cannot spend ([method _payout_spend]), at the rate [method
## _burn_price] charges a point of burn, and the counter must clear its
## bar by that much more — or the next counter in the order answers, or
## the spell resolves. A spell countered at any bar (its shape, the last
## piece of their loop) is drained still; a burn that is our last life is
## never paid. Read off the card's own printed line ([constant
## PAYOUT_WORDS]), as [method _unless_price] reads a soft counter's.
func _payout_burns(game: MtgGame, inst: CardInstance, top: StackItem) -> bool:
	if not profile.forecasts_tactics or not game.rules.mana_burn:
		return false
	if not inst.data.oracle_text.contains(PAYOUT_WORDS):
		return false
	var payout := top.card.data.cost.mana_value()
	if top.card.data.cost.has_x:
		payout += top.x_value * top.card.data.cost.x_count
	var burn := payout - _payout_spend(game, inst)
	if burn <= 0:
		return false
	var life := game.players[pid].life
	if burn >= life:
		return true
	return not _counter_clears_bar(game, top,
		float(burn) * minf(_life_price(life), Evaluator.W_LIFE))


## The printed words of a counter that pays the countered spell's mana
## value back as {C} (Mana Drain).
const PAYOUT_WORDS := "add an amount of {C} equal to that spell's mana value"


## The {C} of a payout the cards in our hand could spend at our next main
## phase: the generic part of each card the ranking casts in a main phase
## — not a land, not one held for a response, not [param spent] itself,
## past the gates that hold whatever the turn ([method _cast_gate]) — whose
## coloured pips our own permanents make, tapped or not (they untap
## first). An X spell spends whatever is left. Their turn's draw and our
## next one are not guessed at.
func _payout_spend(game: MtgGame, spent: CardInstance) -> int:
	var spend := 0
	for card in game.players[pid].hand:
		if card == spent or card.is_land() or _is_reactive(card.data):
			continue
		if _cast_gate(game, card) != "" or not _pips_made(game, card.data.cost):
			continue
		if card.data.cost.has_x:
			return LETHAL_SPEND
		var coloured := 0
		for color in card.data.cost.colored:
			if int(color) != Mtg.ManaColor.C:
				coloured += int(card.data.cost.colored[color])
		spend += maxi(card.data.cost.mana_value() + game.spell_surcharge(pid, card.data) - coloured, 0)
	return spend


## "Any amount" to [method _payout_spend]: an X spell in hand.
const LETHAL_SPEND := 1 << 20


## Do our permanents make every coloured pip of [param cost] — as many
## sources of each colour as it has pips of it, tapped or not?
func _pips_made(game: MtgGame, cost: ManaCost) -> bool:
	for color in cost.colored:
		if int(color) == Mtg.ManaColor.C:
			continue
		var makers := 0
		for perm in game.players[pid].battlefield:
			for m in perm.cur_mana_abilities:
				if m.produces.any(func(pair: Array) -> bool: return int(pair[0]) == int(color)):
					makers += 1
					break
		if makers < int(cost.colored[color]):
			return false
	return true


## We are DEFENDING and attackers are on the table.
func _defensive_combat_response(game: MtgGame) -> String:
	var me := game.players[pid]
	# Fog once blocks are known and real damage is coming through.
	if game.current_step() == Mtg.Step.DECLARE_BLOCKERS \
			and not game.combat_damage_prevented:
		var unblocked := 0
		for attacker_id in game.combat.attackers:
			var attacker := game.find_instance(attacker_id)
			if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD \
					and not game.combat.was_blocked(game.combat.band_of(attacker_id)):
				unblocked += attacker.cur_power
		if unblocked >= mini(me.life, 7):
			for inst in me.hand:
				if EffectIntent.read(inst.data.spell_effects, inst.data.card_name).fogs:
					# Only a Fog that WENT is the answer (2026-10-03): an
					# unaffordable one answers "", and returning that
					# skipped the removal, the Berserk and the pump below.
					var fogged := _cast_response(game, inst, [])
					if fogged != "":
						return fogged
	# THE SWEEP THAT ANSWERS AN ATTACK (2026-09-08, AiProfile.times_sweeps):
	# a wipe we can activate, offered once the attackers are declared and
	# before the damage — the moment it is also a Fog. Priced by
	# _sweep_value with the declared attack as its relief; the upkeep's
	# bar, because their turn is the moment's own.
	# ...and, since 2026-09-26, the Maze's moment too (AiProfile.casts_timed_spells,
	# EffectIntent.fogs_attacker): an attacker untapped out of the combat once
	# the blocks are known. The scorer's COMBAT gate admits the two shapes
	# and nothing else.
	if (profile.times_sweeps or profile.casts_timed_spells) and not game.combat_damage_prevented \
			and game.current_step() <= Mtg.Step.DECLARE_BLOCKERS:
		var swept := _try_activate(game, Moment.COMBAT)
		if swept != "":
			return swept
	# Instant removal: attackers worth killing, the biggest GAIN first —
	# but keep going down the list (the biggest may be unkillable; the
	# specter beside it may not be — a lesson a test taught this function).
	# The gain is the attacker's worth, plus the blocker of ours it would
	# otherwise kill, plus the damage it would land on us — priced by how
	# much that damage matters (a third of a life point at twenty, the
	# whole game when the swing is lethal).
	var worth_killing: Array[CardInstance] = []
	var gains: Dictionary = {}
	var unblocked_total := 0
	var blocks_known := game.current_step() != Mtg.Step.DECLARE_ATTACKERS \
		and game.current_step() != Mtg.Step.COMBAT_BEGIN
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD and blocks_known \
				and not game.combat.was_blocked(game.combat.band_of(attacker_id)):
			unblocked_total += attacker.cur_power
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD:
			continue
		var gain := Evaluator.permanent_value(attacker, profile)
		if blocks_known:
			if game.combat.was_blocked(game.combat.band_of(attacker_id)):
				for blocker_id in game.combat.blockers_of(attacker_id):
					var blocker := game.find_instance(blocker_id)
					if blocker != null and blocker.controller_id == pid \
							and _dies_to(game, blocker, attacker) \
							and not _dies_to(game, attacker, blocker):
						gain += Evaluator.permanent_value(blocker, profile)
			elif unblocked_total >= me.life:
				gain += LETHAL_WORTH
			else:
				gain += attacker.cur_power * (1.0 if me.life - unblocked_total <= 10 else 0.34)
		gains[attacker_id] = gain
		if gain >= 5.0:
			worth_killing.append(attacker)
	worth_killing.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return gains[a.id] > gains[b.id])
	# Campaign fix-ai-a (forecasts_tactics): an attacker our removal on the
	# stack already kills (w6-8) is not answered twice, nor — short of the
	# game — one that leaves in response for free (w6-11).
	if profile.forecasts_tactics:
		var still: Array[CardInstance] = []
		for victim in worth_killing:
			if _answered_on_stack(game, victim):
				continue
			if float(gains[victim.id]) < LETHAL_WORTH and _escapes_on_demand(game, victim):
				continue
			still.append(victim)
		worth_killing = still
	for victim in worth_killing:
		# The row it pays with (w3-4): Fireblast's two Mountains — any
		# payable row when this attacker's swing is the game.
		var lethal := float(gains[victim.id]) >= LETHAL_WORTH
		var killer := _find_instant_removal_for(game, victim, true, lethal)
		if killer != null:
			return _cast_response(game, killer, [TargetRef.card(victim)],
				maxi(_response_row(game, killer, lethal), 0))
	# Activated removal (Royal Assassin executing a tapped attacker):
	# battlefield tap-abilities with a targeted DestroyEffect, aimed down
	# the same most-valuable-first list.
	for victim in worth_killing:
		for inst in game.players[pid].battlefield:
			if inst.tapped or (inst.is_creature() and inst.summoning_sick):
				continue
			for index in inst.cur_activated_abilities.size():
				var ability: ActivatedAbility = inst.cur_activated_abilities[index]
				if not ability.tap_cost or ability.sacrifice_cost:
					continue
				if ability.effects.size() != 1 or not (ability.effects[0] is DestroyEffect):
					continue
				# THE GATE EVERY OTHER ACTIVATION IN THIS FILE ASKS FIRST
				# (2026-09-17). This arm read an ability's SHAPE and never
				# its price, so a rider the shape does not mention was
				# spent for nothing: Hand of Justice tapped three white
				# creatures before blocks were declared, and Viscerid
				# Drone ate a creature and a Swamp on a seat whose
				# [member AiProfile.pays_sacrifices] is off. No
				# `priced_sacrifice` here — nothing below charges one, so
				# a body-priced ability must stay invisible exactly as it
				# does to the pump probes.
				if not _ability_available(game, inst, index):
					continue
				var spec: TargetSpec = ability.effects[0].target_spec
				if spec == null or not spec.is_legal(game, TargetRef.card(victim), inst):
					continue
				if not _plan_and_pay(game, ability.cost, _ability_extra(game, pid, inst, ability),
						[], _tap_spared(inst, ability)):
					continue
				if game.activate_ability(pid, inst, index, [TargetRef.card(victim)]) == "":
					return "executed %s with %s" % [victim.data.card_name, inst.data.card_name]
	# THE SHRINK IN HAND (campaign 2026-12-08, [member
	# AiProfile.casts_timed_spells]): an instant whose whole job is to make
	# one creature weaker — Shrink's -5/-0 — on their attacker, at the two
	# moments the shrink abilities answer at (shrink_reads.gd `cast`).
	var shrunk: String = SHRINK_READS.cast(game, self)
	if shrunk != "":
		return shrunk
	# THE DOUBLING PUMP AS REMOVAL (2026-09-27, Berserk — the owner's ear:
	# *"beserk can be removal in certain cases!"*): their attacker, blocks
	# in, destroyed at the end step for the damage it lands doubled in
	# the meantime. See [method _berserk_their_attacker].
	if game.current_step() == Mtg.Step.DECLARE_BLOCKERS:
		var doomed := _berserk_their_attacker(game)
		if doomed != "":
			return doomed
	# Giant Growth to flip a losing block into a surviving one.
	if game.current_step() == Mtg.Step.DECLARE_BLOCKERS:
		var pump := _find_pump_instant(game)
		if pump != null:
			var bonus := Vector2i(pump.data.spell_effects[0].power,
				pump.data.spell_effects[0].toughness)
			for blocker_id in game.combat.blocks:
				var blocker := game.find_instance(blocker_id)
				var attacker := game.find_instance(game.combat.blocks[blocker_id])
				if blocker == null or attacker == null \
						or blocker.controller_id != pid \
						or blocker.zone != Mtg.Zone.BATTLEFIELD \
						or attacker.zone != Mtg.Zone.BATTLEFIELD:
					continue
				var dies_now := _dies_to(game, blocker, attacker)
				var saved_by_pump := not _dies_to(game, blocker, attacker, bonus)
				if dies_now and saved_by_pump \
						and Evaluator.permanent_value(blocker, profile) >= 3.0:
					return _cast_response(game, pump, [TargetRef.card(blocker)])
	# THE FACTORY ANIMATED TO BLOCK (2026-09-10, AiProfile.reads_manlands)
	# — last, because every responder above holds a CARD this mana might
	# be wanted for, and an animation's whole worth is spent in this
	# combat. Below the rung it returns before it reads the board.
	return _combat_animation(game)


## THE FACTORY ANIMATED TO BLOCK (2026-09-10, [member
## AiProfile.reads_manlands], the other half of the read; the third
## pass's own open row, `docs/ai-difficulty.md` §5: *"no rung animates a
## Factory to BLOCK on the opponent's turn"*).
##
## [method _animation_value] prices an animation by the ATTACK it enables
## and returns 0.0 at every moment but our own precombat main — the body,
## the mana and the whole reading are simply absent on their turn. So
## three untapped lands watched a Grizzly Bears hit us for two
## (reproduced 2026-09-10: `declared 0 block(s)`, life 20 → 18, three
## lands still untapped).
##
## THE MOMENT IS THE ONE THIS ROUTINE ALREADY OWNS — their declare-
## attackers, after the attack is declared and before we are asked for
## blocks. It is the only window there is: an animation bought at their
## upkeep is a body that has to survive their whole main phase, and one
## bought after the blockers are declared is a body that did not block.
##
## THE PROBE IS [method _would_attack_once_animated] MIRRORED, which is
## the same reason that one exists: the price and the declaration must be
## read by ONE reader, or the two disagree and the pilot pays a mana a
## turn for nothing. The body is animated under the journal, the block
## declaration's deterministic half is asked over the attackers actually
## on the table, and both are unmade.
##
## AND IT COMES LAST IN THIS ROUTINE, after every responder above has
## declined. The argument is the mana sink's ([method _try_activate]):
## the Fog, the sweep, the removal and the trick are all cards or
## answers this mana might be wanted for, and an animation is the one
## purchase whose whole value is spent inside this combat. Nothing above
## it changes behaviour.
func _combat_animation(game: MtgGame) -> String:
	if not profile.reads_manlands or game.active_player == pid:
		return ""
	if game.current_step() != Mtg.Step.DECLARE_ATTACKERS or game.awaiting_blockers:
		return ""
	var attackers: Array[CardInstance] = []
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD:
			attackers.append(attacker)
	if attackers.is_empty():
		return ""
	# The order the block ladder itself reads them in.
	attackers.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.cur_power > b.cur_power)
	for inst in game.players[pid].battlefield:
		if inst.is_creature() or inst.tapped:
			continue
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if not _ability_available(game, inst, index):
				continue
			if not _animation_timing_open(game, inst, ability, pid):
				continue
			var anim := EffectIntent.read(ability.effects,
				inst.data.card_name).animates
			if anim == null or (anim.add_types & Mtg.CardType.CREATURE) == 0 \
					or anim.set_power <= 0:
				continue
			if not _animation_payable(game, inst, ability):
				continue
			if not _would_block_once_animated(game, inst, anim, attackers):
				continue
			if not _pay_without_source(game, inst, ability):
				continue
			if game.activate_ability(pid, inst, index, []) != "":
				game.log_line("(AI animation of %s refused)" % inst.data.card_name)
				_refused["%d:%d" % [inst.id, index]] = true
				return ""
			return "animates %s to block" % inst.data.card_name
	return ""


## Would the block declaration put [param inst] in front of something,
## once [param anim] has made it a creature — and would it come back?
##
## The first half is [method _would_attack_once_animated]'s question with
## the roles swapped, and it is asked of the same declaration code the
## step after this one will run ([method _block_choice], or the pumped
## probe when the knob for that is on), so the animation is never bought
## for a block the ladder was not going to make.
##
## THE SECOND HALF IS [method _animation_value]'S OWN REFUSAL, mirrored.
## What animates here is almost always a LAND, and a land traded for
## nothing is a mana source a control deck needed — so the body steps out
## only when it LIVES through the block, or takes the attacker with it. A
## chump block by a Mishra's Factory is a mana source spent on two points
## of life, and the block ladder's panic rung cannot know it is spending
## a land.
##
## AND THE PROBE LEAVES NO PLAN BEHIND. [method _block_choice_once_pumped]
## writes the breath allotment down ([member _pump_plan]) for [method
## _combat_planned_pumps] to spend, and that member is NOT journaled —
## a probe that left its own allotment there would have the pilot paying
## for a block on a board that never existed. It is saved and put back
## around the call, the way the journal puts the board back.
func _would_block_once_animated(game: MtgGame, inst: CardInstance,
		anim: AnimateSelfEffect, attackers: Array[CardInstance]) -> bool:
	var saved_plan := _pump_plan.duplicate()
	var saved_turn := _pump_plan_turn
	var owned := game.undo_log == null
	var mark := game.make_mark()
	game.continuous.add_until_eot_animation(inst.id, anim.add_types,
		anim.set_power, anim.set_toughness, anim.add_subtypes, anim.combat_duration)
	game.recalculate()
	var would := false
	if inst.is_creature() and not inst.tapped:
		var free: Array[CardInstance] = []
		for body in game.players[pid].battlefield:
			if body.is_creature() and not body.tapped:
				free.append(body)
		var used: Array[int] = []
		var plan := _block_choice_once_pumped(game, attackers, free, used) \
			if profile.pumps_to_attack else _block_choice(game, attackers, free, used)
		var against: Variant = plan.get(inst.id)
		if against != null:
			var first: int = int(against[0]) if against is Array else int(against)
			var attacker := game.find_instance(first)
			would = attacker != null \
				and (not _dies_to(game, inst, attacker) or _dies_to(game, attacker, inst))
	game.unmake_to(mark)
	if owned:
		game.end_search()
	_pump_plan = saved_plan
	_pump_plan_turn = saved_turn
	return would


## We are ATTACKING; blocks are (being) declared.
##
## AND THE PUMP PLAN IS NOT CONSULTED HERE, BY RULING (2026-09-09, the
## fourth pass at [member AiProfile.pumps_to_attack]). The note this
## routine carried said it "spends the leftovers off-plan", and it does:
## measured on that date, two unblocked firebreathers behind four Swamps,
## the declaration's split two and two ([method _pump_shares]), and this
## loop poured all four into the first body it met — a 4/5 Carrion Ants
## beside a 0/1 Vampire Bats where the plan had priced a 2/3 and a 2/1.
##
## It costs NOTHING, and the reason is structural rather than lucky. The
## plan is a DECLARATION's split: which body has to be big enough to be
## worth sending. By the time this runs the blocks are in, the bodies it
## serves are UNBLOCKED, and every point they buy is face damage — which
## is fungible between them, so any split of the same pool lands the same
## total (16 life either way, on that board). Two things then argue
## against honouring it: a breath that is dearer per point of power would
## be handed mana a cheaper one could spend better, and an allotment made
## out to a body that stayed home, died, or was blocked would simply go
## unspent. [method _combat_self_pumps] always has its say BEFORE this
## routine does ([method _respond_action]'s order), so the mana reaching
## here is mana the plan's own recovery has already declined.
func _offensive_combat_response(game: MtgGame) -> String:
	if game.current_step() != Mtg.Step.DECLARE_BLOCKERS:
		return ""
	var them := game.players[game.opponent_of(pid)]
	var pump := _find_pump_instant(game)
	var bonus := Vector2i.ZERO
	if pump != null:
		bonus = Vector2i(pump.data.spell_effects[0].power, pump.data.spell_effects[0].toughness)
	# The pump on an unblocked attacker when that is the game.
	var to_win := _life_to_deal(game, game.opponent_of(pid))
	var unblocked_total := 0
	var unblocked: Array[CardInstance] = []
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD \
				or attacker.controller_id != pid:
			continue
		if not game.combat.was_blocked(game.combat.band_of(attacker_id)):
			unblocked_total += attacker.cur_power
			unblocked.append(attacker)
	if pump != null and not unblocked.is_empty() and not game.combat_damage_prevented \
			and unblocked_total < to_win and unblocked_total + bonus.x >= to_win:
		return _cast_response(game, pump, [TargetRef.card(unblocked[0])])
	# THE +X/+0 FINISHER (Howl from Beyond, 12 deck files, never fired in a
	# logged game — class 6 of the 2026-09-04 sweep). It is offered HERE
	# and nowhere else, and only for the kill: a pump with no toughness
	# buys no block and no board, so an X sized to whatever mana happens to
	# be open is a card thrown away — but mana is worth nothing at all if
	# the game ends on this attack. X is the shortfall exactly, never the
	# maximum.
	if not unblocked.is_empty() and not game.combat_damage_prevented \
			and unblocked_total < to_win:
		var finisher := _find_x_power_pump(game)
		if not finisher.is_empty() \
				and unblocked_total + int(finisher["x"]) >= to_win:
			var need: int = to_win - unblocked_total
			return _cast_response(game, finisher["inst"],
				[TargetRef.card(unblocked[0])], 0, "", need)
	# THE DOUBLING FINISHER (2026-09-27, Berserk — ten deck files, three
	# of them 1997 originals). *"Target creature gains trample and gets
	# +X/+0 until end of turn, where X is its power. At the beginning of
	# the next end step, destroy that creature if it attacked this turn."*
	# Its X is read at resolution, so the effect is card-local and the
	# reader called it `unknown` — removal-shaped — and the main-phase
	# planner threw it at the enemy's best creature on our own turn, where
	# nothing of theirs has attacked and the doom can never fall: the
	# playtest's *"ai casts it sometimes in first turn"*, a card given
	# away. The effect now declares its shape ([member EffectBase.ai_role]
	# `double_power_doomed`), [method _is_reactive] keeps it out of every
	# main phase, and it is offered HERE, like the +X/+0 finisher above
	# and for the same reason: the creature it doubles is destroyed at
	# the end step, which costs a creature in every game but the one that
	# ends on this attack. Unblocked, it adds the attacker's own power to
	# what already lands; blocked, the trample it grants carries what is
	# left after lethal to each blocker over to the player (CR 702.19b) —
	# and a blocked attacker was adding nothing at all. Its other moment
	# is THEIR attack — [method _berserk_their_attacker], where the same
	# doom is the removal.
	if not unblocked.is_empty() or not game.combat.blocks.is_empty():
		var doubling := _find_doubling_pump(game)
		if doubling != null and not game.combat_damage_prevented \
				and unblocked_total < to_win:
			for attacker_id in game.combat.attackers:
				var attacker := game.find_instance(attacker_id)
				if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD \
						or attacker.controller_id != pid or attacker.cur_power <= 0:
					continue
				var through := attacker.cur_power
				if not unblocked.has(attacker):
					# Doubled, less lethal to every body in its way.
					through = attacker.cur_power * 2
					for blocker_id in game.combat.blockers_of(attacker_id):
						var blocker := game.find_instance(blocker_id)
						if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD:
							through -= maxi(0, blocker.cur_toughness - blocker.damage)
				if through > 0 and unblocked_total + through >= to_win:
					return _cast_response(game, doubling, [TargetRef.card(attacker)])
	# Removal on the blocker that would kill our attacker and live: the
	# blocker dies, the attacker lives, and its damage lands (CR 509.1h —
	# a creature stays "blocked", so no damage to the player; it is the
	# creature we keep). Worth it when the two bodies together are worth
	# a card.
	for blocker_id in game.combat.blocks:
		var blocker := game.find_instance(blocker_id)
		var attacker := game.find_instance(game.combat.blocks[blocker_id])
		if blocker == null or attacker == null \
				or attacker.controller_id != pid \
				or blocker.zone != Mtg.Zone.BATTLEFIELD \
				or attacker.zone != Mtg.Zone.BATTLEFIELD:
			continue
		var loses_now := _dies_to(game, attacker, blocker) \
			and not _dies_to(game, blocker, attacker)
		if not loses_now:
			continue
		# Giant Growth to win the block instead, when it does.
		if pump != null and not _dies_to(game, attacker, blocker, bonus) \
				and _dies_to(game, blocker, attacker, Vector2i.ZERO, bonus):
			return _cast_response(game, pump, [TargetRef.card(attacker)])
		if Evaluator.permanent_value(blocker, profile) + Evaluator.permanent_value(attacker, profile) >= 5.0:
			var killer := _find_instant_removal_for(game, blocker)
			if killer != null:
				return _cast_response(game, killer, [TargetRef.card(blocker)])
	# Firebreathing on an UNBLOCKED attacker: every extra red is a hit —
	# but only a POWER pump is (a Gargoyle's +0/+1 at an open lane used to
	# eat the mana of the second main phase for nothing), and only with
	# mana the second main phase does not need for its best cast, unless
	# the pumps themselves are the lethal (mage-go's `canCastWhileReserving`
	# again, with the main-phase spell as the thing reserved for).
	if game.combat_damage_prevented:
		return ""
	var sources := _mana_sources(game)
	# ONE RESERVE, AND IT IS THE DECLARATION'S OWN (2026-09-09,
	# [member AiProfile.pumps_to_attack]). This loop booked the second
	# main phase and nothing else, so it would spend a Counterspell's
	# {U}{U} on two points of face damage — the asymmetry the note of
	# 36058fc named and the fourth pass closed. [method _pump_reserve] is
	# the cost every OTHER breath in this file is already priced against
	# (both declaration probes and [method _combat_self_pumps] reach it
	# through [method _pumps_in_reach]), and it books the same second main
	# phase plus the held instant or counter the reactive game is waiting
	# on. Measured on 2026-09-09: a Carrion Ants unblocked behind four
	# Swamps and two Islands with a Counterspell in hand — the
	# declaration priced it at FOUR breaths and the recovery bought SIX,
	# tapping every land, and the counter could not be paid for.
	var kept: ManaCost = null
	if COMBAT_READS.breathes(profile):   # or the plain breath (combat_reads.gd, 2026-11-30)
		kept = _pump_reserve(game, sources)
	else:
		var main2 := _main2_reserve(game, sources)
		if not main2.is_empty():
			kept = main2["cost"]
	for attacker in unblocked:
		# The attacker's own breaths and — since 2026-09-30, under
		# [member AiProfile.pumps_to_attack] — the ones the auras it wears
		# sell ([method _breath_sources]): the Firebreathing this loop is
		# named for lives on the aura, and until then it never bought one.
		for pair in _breath_sources(game, attacker):
			var source: CardInstance = pair[0]
			var index: int = pair[1]
			var ability: ActivatedAbility = source.cur_activated_abilities[index]
			if ability.tap_cost or ability.effects.size() != 1:
				continue
			# What ONE activation adds to the power: the PumpEffect the
			# reader can see, or — since 2026-09-09, under [member
			# AiProfile.pumps_to_attack] — the card-local breath the table
			# names for it. A Dragon Whelp with six Mountains and its
			# opponent at 5 life used to swing for 2 and leave every
			# Mountain untapped, because this loop tested `is PumpEffect`
			# and its breath is a class inside its own card file.
			var per_pump := 0
			var per_toughness := 0
			if source != attacker:
				var worn := EffectIntent.read(ability.effects, source.data.card_name)
				per_pump = worn.pump_power
				per_toughness = worn.pump_toughness
			elif ability.effects[0] is PumpEffect and ability.effects[0].self_mode:
				per_pump = int(ability.effects[0].power)
				per_toughness = int(ability.effects[0].toughness)
			else:
				var breath := _card_local_breath(attacker, index,
					EffectIntent.read(ability.effects, attacker.data.card_name))
				per_pump = int(breath.get("power", 0))
				per_toughness = int(breath.get("toughness", 0))
			if per_pump <= 0:
				continue
			# A breath that takes toughness (2026-10-03) stops before it
			# kills its own body: a Wizard's Phantasmal Fiend with five
			# Swamps breathed to 6/0 and died before damage. The breaths
			# already on the stack count.
			if per_toughness < 0 and attacker.cur_toughness - attacker.damage \
					+ per_toughness * (_pending_pumps(game, attacker) + 1) <= 0:
				continue
			# The same gate every other activation passes: a pump whose
			# price is a BODY (Fallen Angel, Atog) is not firebreathing,
			# and used to eat the board one Serra at a time.
			if not _ability_available(game, source, index):
				continue
			# THE FUSE, and the one place it may be lit. Dragon Whelp's
			# fourth breath sacrifices the dragon at the next end step
			# (CR 701.17 — the delayed sacrifice regeneration cannot
			# stop), so [method _activations_left] hands this loop three
			# and no more. A dragon is worth spending on the attack that
			# ENDS THE GAME and on nothing else — and only while the game
			# is not already ending: the damage on the table is read
			# FIRST (`unblocked_total` carries the breaths already
			# bought), so a Whelp that has reached exactly lethal at
			# three stops there and keeps itself. Buying past lethal is
			# free for every other firebreather and costs a dragon here.
			if _activations_left(game, source, index) == 0 \
					and not (unblocked_total < to_win
						and _pumps_are_lethal(game, source, ability, sources,
							unblocked_total, per_pump)):
				continue
			var surcharge := _ability_extra(game, pid, source, ability)
			if kept != null \
					and _plan_taps_from(sources,
						_combined_cost(ability.cost, kept), surcharge).is_empty() \
					and not _pumps_are_lethal(game, source, ability, sources,
						unblocked_total, per_pump):
				continue
			if not _plan_and_pay(game, ability.cost, surcharge):
				continue
			if game.activate_ability(pid, source, index, []) == "":
				return "firebreathing on %s" % attacker.data.card_name
	return ""


## The most valuable sorcery-speed cast the second main phase could make
## from what is open now, as `{cost, value}` — `{}` when there is none.
## What firebreathing must leave alone.
func _main2_reserve(game: MtgGame, sources: Array) -> Dictionary:
	var out: Dictionary = {}
	for inst in game.players[pid].hand:
		if inst.is_land() or inst.is_type(Mtg.CardType.INSTANT):
			continue
		if inst.data.cost.has_x:
			continue   # sized at cast time; a burn spell waits for its X
		if _cast_gate(game, inst) != "":
			continue   # what cannot be cast needs no mana kept for it
		var surcharge := game.spell_surcharge(pid, inst.data)
		var keys: Array = game.mana_usage_keys(inst.data, inst)
		if _plan_taps_from(sources, inst.data.cost, surcharge, keys).is_empty():
			continue
		var value := Evaluator.card_value(inst.data)
		if value >= 3.0 and value > float(out.get("value", 0.0)):
			# `surcharge` and `keys` are the same two the plan above was
			# made with, carried so a second caller ([method
			# _main2_mana_held]) can re-plan the identical cost without
			# guessing at them. Every older reader takes `cost` and
			# `value` and is unaffected.
			out = {"cost": inst.data.cost, "value": value,
				"surcharge": surcharge, "keys": keys}
	return out


## Would firebreathing [param attacker] with everything open finish them?
## The one case where the second main phase does not matter.
##
## [param per_pump] is what ONE activation adds to the power, 0 for "read
## it off the effect" — the card-local breaths (2026-09-09) have no
## [PumpEffect] to read it from, and asking `effects[0].power` of a
## [WhelpBreathEffect] is a script error, not a zero.
##
## [param attacker] is where [param ability] LIVES — the attacking body,
## or since 2026-09-30 the aura on it whose breath this is ([method
## _breath_sources]); the surcharge, the index and the cap are all read
## off that instance.
func _pumps_are_lethal(game: MtgGame, attacker: CardInstance,
		ability: ActivatedAbility, sources: Array, unblocked_total: int,
		per_pump := 0) -> bool:
	var them := game.players[game.opponent_of(pid)]
	var power := per_pump
	if power <= 0:
		if not (ability.effects[0] is PumpEffect):
			return false
		power = int(ability.effects[0].power)
	if power <= 0:
		return false
	# Bounded by the mana open, and — since 2026-09-09 — by the ability's
	# own per-turn cap: a Fire Drake with five Mountains breathes once.
	# The FUSE is not a bound here and nowhere else it is not: a dragon
	# sacrificed at the next end step of a game that ended this turn cost
	# nothing at all, which is the whole of "worth a dragon".
	var index := attacker.cur_activated_abilities.find(ability)
	var pumps := _pumps_in_reach(game, attacker, ability, sources, null,
		_activations_left(game, attacker, index, true) if index >= 0 else -1)
	return unblocked_total + pumps * power >= _life_to_deal(game, game.opponent_of(pid))


## Visible-board tactical effects (playtest 2026-09-13). Resolve just the
## supported effect under the engine journal, measure the difference, then
## undo it before returning. No payment, random choice, opposing hand or
## library is explored. Scope, duration, color-sensitive statics and state
## actions are the engine's own, not a second card implementation.
func _tactical_option(game: MtgGame, source: CardInstance, effect: EffectBase) -> Dictionary:
	var in_combat := not game.combat.attackers.is_empty() and not game.awaiting_blockers \
		and game.current_step() in [Mtg.Step.DECLARE_BLOCKERS, Mtg.Step.FIRST_STRIKE_DAMAGE]
	if effect is MassPumpEffect and not in_combat \
			and not (profile.forecasts_tactics and _has_forecast_damage(game)):
		return {}  # a temporary combat modifier waits for actual combat
	var targets: Array = [null]
	if effect.target_spec != null:
		targets = effect.target_spec.legal_targets(game, source)
	var values := {}
	for card in game.all_battlefield():
		values[card.id] = Evaluator.permanent_value(card, profile)
	var fixed_values := effect is MassPumpEffect
	var before := _tactical_score(game, in_combat, values, fixed_values)
	var best := {}
	var best_gain := profile.w_hand  # spend a card only for more than a card's weight
	for target in targets:
		var nested := game.undo_log != null
		var mark := game.make_mark()
		effect.resolve(game, source, pid, target)
		var gain := _tactical_score(game, in_combat, values, fixed_values) - before
		game.unmake_to(mark)
		if not nested:
			game.end_search()
		if gain > best_gain:
			best_gain = gain
			best = {"x": 0, "targets": [] if target == null else [target], "value": gain}
	return best


## Reuse the pilot's declared-combat damage/prevention model. Temporary
## stats themselves earn nothing: only a changed casualty or life result
## does. Permanent color changes can also earn a lasting static bonus.
func _tactical_score(game: MtgGame, in_combat: bool, values: Dictionary,
		fixed_values: bool) -> float:
	if profile.forecasts_tactics:
		return _forecast_tactical_score(game, in_combat, values, fixed_values)
	var score := 0.0
	for card in game.all_battlefield():
		var worth: float = float(values.get(card.id, 0.0)) if fixed_values \
			else Evaluator.permanent_value(card, profile)
		var sign_value := 1.0 if card.controller_id == pid else -1.0
		score += sign_value * worth * Evaluator.W_BOARD
		if in_combat and _dies_in_combat(game, card) and card.regeneration_shields == 0:
			score -= sign_value * float(values.get(card.id, worth)) * Evaluator.W_BOARD
	if in_combat:
		var damage := 0
		for band in game.combat.all_bands():
			if game.combat.was_blocked(band):
				continue
			for id in band:
				var attacker := game.find_instance(id)
				if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD \
						and not attacker.cur_prevent_combat_damage_dealt:
					damage += maxi(attacker.cur_power, 0)
		var defender := game.opponent_of(game.active_player)
		var value := LETHAL_WORTH if damage >= _life_to_deal(game, defender) \
			else _face_damage_value(game, damage, defender)
		score += value if defender != pid else -value
	return score


## A bounded, public threat: the top item only, and only composable damage
## effects. Do not simulate arbitrary spells that draw/search hidden zones.
## Inspired by Forge PumpAllAi's shared threatened-object read (b09a3d3f).
func _has_forecast_damage(game: MtgGame) -> bool:
	if game.stack.is_empty() or game.stack.back().controller == pid:
		return false
	return game.can_forecast_damage_top()


func _forecast_tactical_score(game: MtgGame, in_combat: bool,
		values: Dictionary, fixed_values: bool) -> float:
	var future := game.forecast_damage(in_combat, _has_forecast_damage(game),
		profile.forecasts_aftermath)
	if not future["aftermath"]["complete"]:
		future = game.forecast_damage(in_combat, _has_forecast_damage(game))
	var score := 0.0
	for card in game.all_battlefield():
		if not future["alive"].has(card.id):
			continue
		var worth := float(values.get(card.id, 0.0)) if fixed_values \
			else Evaluator.permanent_value(card, profile)
		if profile.forecasts_aftermath and card.is_creature():
			var stats: Vector2i = future["stats"][card.id]
			worth += float(stats.x + stats.y - card.cur_power - card.cur_toughness)
		score += (1.0 if card.controller_id == pid else -1.0) * worth * Evaluator.W_BOARD
	for seat in game.players.size():
		var damage := maxi(game.players[seat].life - int(future["life"][seat]), 0)
		var value := LETHAL_WORTH if int(future["life"][seat]) <= 0 \
			else _face_damage_value(game, damage, seat)
		score += -value if seat == pid else value
	return score


func _tactical_response(game: MtgGame) -> String:
	var best := {}
	var chosen: CardInstance = null
	for inst in game.players[pid].hand:
		if not inst.data.is_type(Mtg.CardType.INSTANT) or _choice_modal(inst.data) \
				or not _could_afford_spell(game, inst.data):
			continue
		var effect := EffectIntent.tactical_effect(inst.data.spell_effects)
		if effect == null:
			continue
		var option := _tactical_option(game, inst, effect)
		if profile.forecasts_tactics and not option.is_empty():
			# Keep the same 1.5x held-mana contract as ordinary casts.
			# A lifesaving response outweighs a reserve; a minor improvement
			# must leave enough mana for the more valuable held answer.
			var reserve := _held_reserve(game)
			if not reserve.is_empty() and int(reserve.get("for", -1)) != inst.id \
					and float(option["value"]) < float(reserve["value"]) * 1.5 \
					and _plan_taps_from(_spell_sources(game),
						_combined_cost(inst.data.cost, reserve["cost"]),
						game.spell_surcharge(pid, inst.data)).is_empty():
				continue
		if not option.is_empty() and (best.is_empty() or float(option["value"]) > float(best["value"])):
			best = option
			chosen = inst
	if chosen != null:
		return _cast_response(game, chosen, best["targets"])
	return ""


## Cast an instant-speed response from hand (plans mana, taps, casts).
func _cast_response(game: MtgGame, inst: CardInstance, targets: Array,
		mode := 0, verb := "", x_value := 0) -> String:
	# An instant — or, under forecasts_tactics, any spell with flash in one
	# of its three forms (Pack 8: the flash creature, the flash-rider aura).
	if not inst.is_type(Mtg.CardType.INSTANT) \
			and not (profile.forecasts_tactics and game.casts_at_instant_speed(pid, inst)):
		return ""
	# The same question `_try_cast_best` asks, for the same reason: every
	# instant-speed cast in this file goes through here, and a refusal
	# after `_plan_and_pay` is mana the turn never gets back.
	# BUYBACK IN A RESPONSE (Pack 9, 2026-10-06, forecasts_tactics): every
	# responder of this file hands a buyback card its printed row 0 — the
	# counter loop its Forbid, the end step its Searing Touch, the combat
	# its Elvish Fury. The buyback row is the same spell, so the pilot's own
	# rule chooses between the two here, once, for all of them: payable
	# now, starving no other card castable now, objects and life worth less
	# than the card ([method _buyback_row]; an X spell at the X it was
	# handed, [method _x_buyback_row]).
	if mode == 0 and profile.forecasts_tactics and inst.data.has_buyback():
		var bought := _x_buyback_row(game, inst, x_value) if inst.data.cost.has_x \
			else _buyback_row(game, inst.data)
		if bought >= 0 and game.cast_refusal(pid, inst, targets, x_value, bought) == "":
			mode = bought
	# THE ROW A PAYMENT-ROW CARD PAYS WITH (campaign fix-ai-a, w3-4): a
	# responder that hands Fireblast or Spinning Darkness row 0 is given
	# the row the card's own picker names ([method _paying_mode]).
	elif mode == 0 and profile.forecasts_tactics and _payment_rows_only(inst.data):
		var row := _response_row(game, inst)
		if row > 0 and game.cast_refusal(pid, inst, targets, x_value, row) == "":
			mode = row
	if game.cast_refusal(pid, inst, targets, x_value, mode) != "":
		_refused[str(inst.id)] = true
		return ""
	if x_value > 0 and OWN_GOAL.x_under_toll(game, self, inst, x_value) < x_value:
		return ""   # the X would not leave a toll on the cast (spell_timing.gd, own_goal.gd)
	if profile.forecasts_tactics and _aims_at_own_fragile(game, targets):
		return ""   # our own Skulking Ghost would be sacrificed (Pack 8)
	if not _cost_spares_targets(game, inst, targets, mode, x_value):
		return ""   # campaign fix-ai-a (w6-12): the cost would eat the target
	# THE ROW IT WAS HANDED (Pack 9 E2, 2026-10-06): the cost of row
	# [param mode] — a buyback row, or a row a permanent grants (Dream
	# Halls) past the card's own — read through the engine's own helper;
	# priced as row 0 it found no mana for a free row and passed.
	var response_cost := game.spell_cost_for(pid, inst.data, x_value, mode, inst)
	# The targets are known here, so a Kaervek's Torch's "{2} more" for
	# naming it is part of the plan (Pack 8, 2026-10-03): planned without
	# it, the taps were made and the cast refused "plus {2} more".
	var response_extra := _generic_x(inst.data, x_value) + game.spell_surcharge(pid, inst.data) \
		+ game.targets_surcharge(targets, inst)
	if not game.payment_option_for(pid, inst.data, mode, inst).is_empty():
		var payment := game.spell_payment(pid, inst.data, x_value, maxi(1, targets.size()), inst, mode, targets)
		response_cost = payment.cost
		response_extra = payment.extra
	if not _plan_and_pay(game, response_cost, response_extra, game.mana_usage_keys(inst.data, inst),
			_own_target_ids(game, targets)):
		return ""
	_cost_spares = _own_target_ids(game, targets)   # campaign fix-ai-a (w6-12)
	var err := game.cast_spell(pid, inst, targets, x_value, mode)
	_cost_spares = {}
	if err != "":
		game.log_line("(AI response %s refused: %s)" % [inst.data.card_name, err], null, "", pid,
			"(AI response refused)")   # its hand card stays its own (xface)
		_refused[str(inst.id)] = true
		return ""
	if verb != "":
		return verb
	return "responded with %s" % inst.data.card_name


## An instant in hand that answers [param victim] right now — kills it
## outright, exiles it, or bounces it ([param allow_bounce]) — and that
## this seat can pay for.
func _find_instant_removal_for(game: MtgGame, victim: CardInstance,
		allow_bounce := true, any_row := false) -> CardInstance:
	var sources := _spell_sources(game)
	for inst in game.players[pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT) or _choice_modal(inst.data):
			continue
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if intent.target_spec == null or intent.damage_uses_x or intent.self_damage >= game.players[pid].life:
			continue
		if intent.bounces and not allow_bounce:
			continue
		if not intent.kills(victim, 0):
			continue
		if not intent.target_spec.is_legal(game, TargetRef.card(victim), inst):
			continue
		if intent.removes and victim.cur_indestructible:
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # locked, banned, "cast only ...", or refused this step
		# THE ROW IT PAYS WITH (campaign fix-ai-a, w3-4; the printed cost
		# with the gate off): Fireblast's two Mountains, Spinning
		# Darkness's graveyard — [method _response_row].
		if _response_row(game, inst, any_row, sources) == NO_ROW:
			continue
		return inst
	return null


## The +X/+0 pump instant in hand and the biggest X it can pay for, as
## `{inst, x}` — or `{}`. Kept APART from [method _find_pump_instant] on
## purpose: that one serves three callers who all read a fixed
## `power`/`toughness` straight off the effect, and a pump whose size is
## chosen at cast time has neither. Its one caller is the lethal push in
## [method _offensive_combat_response].
func _find_x_power_pump(game: MtgGame) -> Dictionary:
	for inst in game.players[pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT) or _choice_modal(inst.data):
			continue
		if not inst.data.cost.has_x:
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # locked, banned, "cast only ...", or refused this step
		if inst.data.spell_effects.size() != 1:
			continue
		var effect: EffectBase = inst.data.spell_effects[0]
		if not (effect is PumpEffect) or effect.self_mode or not effect.use_x_power:
			continue
		var max_x := _max_affordable_x(game, inst.data.cost,
			game.spell_surcharge(pid, inst.data), _spell_sources(game),
			inst.data.x_color, game.mana_usage_keys(inst.data, inst))
		# An X paid in LIFE (Pack 9, Hatred) is bounded by the life, not
		# the mana ([method _life_x_cap]).
		if profile.forecasts_tactics and inst.data.additional_life_is_x:
			max_x = mini(max_x, _life_x_cap(game))
		if max_x <= 0:
			continue
		return {"inst": inst, "x": max_x}
	return {}


## A +3/+3-style creature pump instant in hand (Giant Growth shape).
func _find_pump_instant(game: MtgGame) -> CardInstance:
	for inst in game.players[pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT):
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # locked, banned, "cast only ...", or refused this step
		if inst.data.spell_effects.size() == 1 \
				and inst.data.spell_effects[0] is PumpEffect \
				and not inst.data.spell_effects[0].self_mode \
				and inst.data.spell_effects[0].toughness > 0:
			if not _plan_taps(game, inst.data.cost, 0).is_empty() \
					or game.players[pid].mana_pool.can_pay(inst.data.cost):
				return inst
	return null


## The doubling pump with a doom in hand (Berserk's shape, declared by the
## effect's [member EffectBase.ai_role]), affordable and castable now — or
## null. Read in two places: the finisher in [method
## _offensive_combat_response] and the removal in [method
## _berserk_their_attacker].
func _find_doubling_pump(game: MtgGame) -> CardInstance:
	for inst in game.players[pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT) or inst.data.spell_effects.size() != 1 \
				or inst.data.spell_effects[0].ai_role != &"double_power_doomed":
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue   # locked, banned, "cast only ...", or refused this step
		if not _plan_taps(game, inst.data.cost, 0).is_empty() \
				or game.players[pid].mana_pool.can_pay(inst.data.cost):
			return inst
	return null


## THE DOUBLING PUMP AS REMOVAL (2026-09-27, Berserk — the other half of
## the shape the finisher reads, and the owner's own ear: *"beserk can be
## removal in certain cases!"*). Berserk on an attacker of THEIRS, blocks
## in, is a destroy at the end step — *"destroy that creature if it
## attacked this turn"*, and it has — paid for in what the doubling and
## the trample it grants land on us and on our blockers in the meantime.
## The classic is the Giant held by a Wall it cannot get through even
## doubled, which then dies for one green mana; the honest one is six
## from a Hill Giant instead of three at twenty life.
##
## Each attacker is priced the way the removal arm above prices its
## victims: its worth, less the blockers of ours the doubling newly kills
## (the engine's own division, [method MtgGame.default_damage_split],
## run twice over the band — at the power it has and at double with
## trample — so the reading and the damage step cannot disagree), less
## the extra damage at the reaper's rate (a third of a life point while
## we stay above ten, the whole point below). The best margin is taken
## when it is worth the card — the removal arm's own bar, four here
## because nothing is prevented, only bought. Never when the doubled
## swing would leave us under seven; never on a body that dies in this
## combat anyway, that they can regenerate (the doom is a destroy), that
## is already doomed, that bands (the band divides its own damage), or
## that Berserk cannot target. Returns the response string, or "".
func _berserk_their_attacker(game: MtgGame) -> String:
	if game.combat_damage_prevented:
		return ""
	var berserk := _find_doubling_pump(game)
	if berserk == null:
		return ""
	var spec: TargetSpec = berserk.data.spell_effects[0].target_spec
	if spec == null:
		return ""
	var me := game.players[pid]
	var landing := _declared_damage(game)
	var total := 0
	for landed in landing.values():
		total += int(landed)
	var best: CardInstance = null
	var best_worth := 0.0
	for attacker_id in game.combat.attackers:
		var attacker := game.find_instance(attacker_id)
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD \
				or attacker.controller_id == pid or attacker.cur_power <= 0 \
				or attacker.cur_indestructible or attacker.cur_assigns_no_combat_damage \
				or game.is_doomed_at_end_step(attacker) or _shieldable(game, attacker):
			continue
		var band := game.combat.band_of(attacker_id)
		if band.size() != 1:
			continue
		if not spec.is_legal(game, TargetRef.card(attacker), berserk):
			continue
		var blockers: Array[CardInstance] = []
		var blocker_ids: Array = []
		if game.combat.was_blocked(band) and not attacker.cur_damage_as_unblocked \
				and not attacker.cur_damage_as_unblocked_forced:   # Pack 10 E6
			for blocker_id in game.combat.ordered_blockers_of_band(band):
				var blocker := game.find_instance(int(blocker_id))
				if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD:
					blockers.append(blocker)
					blocker_ids.append(blocker.id)
		# A body that dies to its blockers needs no doom.
		var punch := 0
		var dies_anyway := false
		for blocker in blockers:
			if not game.blocker_sits_out(blocker):   # tapped, 1997
				punch += maxi(blocker.cur_power, 0)
			if _dies_to(game, attacker, blocker):
				dies_anyway = true
		if dies_anyway or (blockers.size() > 1 and not attacker.cur_indestructible \
				and punch >= attacker.cur_toughness - attacker.damage):
			continue
		# What it lands doubled and trampling, against what it lands now.
		var doubled := attacker.cur_power * 2
		var lands_after := doubled
		var lost := 0.0
		if not blockers.is_empty():
			var before := game.default_damage_split(attacker, blocker_ids,
				attacker.cur_power, attacker.has_keyword(Mtg.Keyword.TRAMPLE), {}, false)
			var after := game.default_damage_split(attacker, blocker_ids, doubled,
				true, {}, false)
			lands_after = int(after.get(MtgGame.DAMAGE_TO_PLAYER, 0))
			for blocker in blockers:
				if blocker.cur_indestructible:
					continue
				var lethal := blocker.cur_toughness - blocker.damage
				if int(after.get(blocker.id, 0)) >= lethal \
						and int(before.get(blocker.id, 0)) < lethal:
					lost += Evaluator.permanent_value(blocker, profile)
		var extra := lands_after - int(landing.get(attacker.id, 0))
		var left := me.life - total - extra
		if left < 7:
			continue
		var rate := 1.0 if left <= 10 else 0.34
		var worth := Evaluator.permanent_value(attacker, profile) - lost \
			- float(maxi(extra, 0)) * rate
		if worth >= 4.0 and worth > best_worth:
			best = attacker
			best_worth = worth
	if best == null:
		return ""
	return _cast_response(game, berserk, [TargetRef.card(best)])


## THE TRICK'S OWN BOOKING (2026-09-10, [member AiProfile.holds_tricks];
## `docs/forge/combat.md` P5, `docs/forge/casting.md` P13) — `{cost,
## value, bait}` for a pump instant in hand that has a body to send, `{}`
## otherwise. [method _held_reserve] merges it with the removal, the draw
## and the counterspell it already books.
##
## THE HOLE IT FILLS. [method _attack_choice] already sends one extra body
## on the strength of a pump in hand, and [method
## _offensive_combat_response] already spends the pump to win that body's
## block. What neither of them can do is stop the FIRST MAIN PHASE from
## spending the mana: [method _held_reserve] skips a pump outright (`or
## intent.pumps`), so the {G} of a Giant Growth pays for a Grizzly Bears
## and the trick is a dead card for the turn. Measured over 200 games of
## Big Green against White Knights on the tree before this existed: the
## pilot reached declare-blockers holding a pump 2,051 times and could no
## longer pay for it in 531 of them.
##
## THE BOOKING IS THE RIDER'S OWN QUESTION, ASKED ONE PHASE EARLIER, and
## it is deliberately narrow. Only on our own turn and only before the
## blocks are in, because a bait attacker is a thing our combat does.
## Only when there is a body of ours that the pump makes a sound attacker
## AND that is not one without it — the exact pair of readings the rider
## makes ([method _attack_is_reasonable] with and without the bonus) — so
## an empty board on the other side books nothing at all, every attack
## being sound already when nothing may block it. Its worth is the bait's
## own worth, which puts it in the same currency as the rest of the
## reserve and lets [method _try_cast_best]'s 1.5x rule send a clearly
## better cast ahead of it.
func _trick_reserve_read(game: MtgGame) -> Dictionary:
	if not profile.holds_tricks:
		return {}
	if pid != game.active_player or game.current_step() > Mtg.Step.DECLARE_BLOCKERS:
		return {}   # a trick held on their turn is not a bait attacker
	var defender := game.opponent_of(pid)
	var blockers: Array[CardInstance] = []
	for inst in game.players[defender].battlefield:
		if inst.is_creature() and not inst.tapped:
			blockers.append(inst)
	if blockers.is_empty():
		return {}   # nothing may block us: no attack of ours needs a trick
	var pump := _find_pump_instant(game)
	if pump == null:
		return {}
	var bonus := Vector2i(pump.data.spell_effects[0].power,
		pump.data.spell_effects[0].toughness)
	var bait: CardInstance = null
	var best := 0.0
	for inst in _attack_candidates(game, defender):
		if inst.cur_power <= 0:
			continue
		if _attack_is_reasonable(game, inst, blockers, defender):
			continue   # sound without the trick — the trick is not for it
		if not _attack_is_reasonable(game, inst, blockers, defender, bonus):
			continue
		var worth := Evaluator.permanent_value(inst, profile)
		if bait == null or worth > best:
			bait = inst
			best = worth
	if bait == null:
		return {}
	return {"cost": pump.data.cost, "value": best, "bait": bait}


## [method _trick_reserve_read] as one scan of the board: each creature's
## pump reach is read once in it (sai-2, [member reads_once]).
func _trick_reserve(game: MtgGame) -> Dictionary:
	var scope := _open_scope(_reach_scopes, game)
	var out := _trick_reserve_read(game)
	_close_scope(_reach_scopes, scope)
	return out


static func _has_effect(data: CardData, effect_class: String) -> bool:
	for effect in data.spell_effects:
		if effect.get_script().get_global_name() == effect_class:
			return true
	return false


# ================================================================== combat --

## The bodies that may be declared this turn: creatures, legal to attack
## [param defender] under every ban on the board (our own Moat stops a
## Factory as surely as theirs), whose attack cost is payable.
func _attack_candidates(game: MtgGame, defender: int) -> Array[CardInstance]:
	var candidates: Array[CardInstance] = []
	# THE MANA THE SECOND MAIN PHASE IS WAITING ON (2026-09-10,
	# AiProfile.develops_late): a Llanowar Elves that attacks is a Llanowar
	# Elves that cannot be tapped after combat.
	var held := _main2_mana_held(game)
	for inst in game.players[pid].battlefield:
		if inst.is_creature() \
				and CombatState.attack_illegality(game, inst, defender) == "" \
				and _attack_costs_payable(game, inst):
			if held.has(inst.id) and not _conscripted(game, inst):
				continue
			if _attacks_for_nothing(game, inst):
				continue   # campaign fix-ai-c (w1-7): Weakstone makes it a 0/x the moment it attacks
			candidates.append(inst)
	return candidates


## THE DECLARATION ITSELF, deterministic: the lethal push or the cohort,
## the pump rider, the crack-back search, the must-attackers. Everything
## [method _declare_attacks] then does to it — the mistake roll, the
## bans and the cap, the band — is either random or a restriction the
## engine enforces, so this is the half a PROBE may ask without moving
## the game's random stream ([method _would_attack_once_animated]).
func _attack_choice_read(game: MtgGame, candidates: Array[CardInstance],
		defender: int) -> Array:
	if profile.studies_combat:
		var studied := _studied_attack(game, candidates, defender)
		if not studied.is_empty(): return studied["attackers"]
	var blockers: Array[CardInstance] = []
	for inst in game.players[defender].battlefield:
		if inst.is_creature() and not inst.tapped:
			blockers.append(inst)
	# Lethal push: if what gets past their best blocks would win, send
	# everything. Counted THROUGH the blocks, not as raw power — the old
	# "sum of power >= life" sent the whole board into a wall of blockers
	# and lost it (mage-go combat.go, "lethal through blockers").
	var lethal_push := _damage_through_blocks(game, candidates, blockers, defender) \
		>= _life_to_deal(game, defender)
	var attackers: Array = []
	# ONE DECLARATION, ONE PAIR TABLE (smoothness campaign 2026-12-01): the
	# cohort and the crack-back model below ask [method _dies_to] of the
	# same pairs on the same board ([method _dies_memo]).
	var pairs := {"dies": {}, "reach": {}}
	if lethal_push:
		for inst in candidates:
			if inst.cur_power <= 0 and not _conscripted(game, inst):
				continue
			attackers.append(inst.id)
	else:
		attackers = _choose_attack_cohort_with(game, candidates, blockers, defender, pairs)
	# A pump in hand (Giant Growth) with the mana open turns ONE more
	# doubtful attack into a sound one — the most valuable such body goes
	# too, since the trick will be there for it. One, not every: a single
	# card saves a single creature.
	if not lethal_push:
		var pump := _find_pump_instant(game)
		var trick := Vector2i.ZERO
		if pump != null:
			trick = Vector2i(pump.data.spell_effects[0].power,
				pump.data.spell_effects[0].toughness)
		elif profile.forecasts_tactics:
			# ...or a flash-rider Aura held for the combat (Pack 8): the
			# same one-turn pump, cast after the blocks.
			trick = MIRAGE_TACTICS.trick_aura_bonus(game, self)
		if trick != Vector2i.ZERO:
			var bonus := trick
			var extra: CardInstance = null
			for inst in candidates:
				if inst.cur_power <= 0 or attackers.has(inst.id) \
						or inst.cur_attack_land_sacrifices > 0:
					continue   # a land-taxed body is priced by the cohort alone
				if _attack_is_reasonable(game, inst, blockers, defender, bonus) \
						and (extra == null
							or Evaluator.permanent_value(inst, profile) > Evaluator.permanent_value(extra, profile)):
					extra = inst
			if extra != null:
				attackers.append(extra.id)
	# THE CRACK-BACK (M4 phase 3, 2026-09-05). Everything above prices
	# THIS combat; an attacker is tapped through the opponent's whole turn,
	# so the swing that wins the exchange can still lose the game.
	# [CombatSearch] takes the declaration as it now stands and searches
	# whether some SUBSET of it survives their counter-swing better — it
	# can only ever hold a body back, never send one the analysis above
	# rejected, and it runs after the pump rider so the body that rider
	# added is on the table it searches. A lethal push never reaches here:
	# a swing that wins the game has no next turn to survive.
	if not lethal_push:
		attackers = _search_hold_back_with(game, candidates, attackers, defender, pairs)
	# Must-attackers are non-optional whatever the analysis said — the
	# printed "attacks each combat if able" (Juggernaut) and the ORDER of
	# the turn (Nettling Imp, Siren's Call — `must_attack_this_turn`).
	# Both are requirements the engine refuses to see broken (CR 508.1d);
	# before the 2026-09-02 sweep the AI knew only the keyword and an
	# ordered Bears wedged the declare-attackers step for good. A body
	# that ATTACKS OR DIES (Aggression, 2026-09-25) goes with them: the
	# engine would let it stay home, and destroy it at our end step for
	# it, before it could block anything ([method _conscripted]).
	for inst in candidates:
		if _conscripted(game, inst) and not attackers.has(inst.id):
			attackers.append(inst.id)
	return attackers


## [method _attack_choice_read] as one scan of the board: each creature's
## pump reach is read once in it (sai-2, [member reads_once]).
func _attack_choice(game: MtgGame, candidates: Array[CardInstance],
		defender: int) -> Array:
	# AT THE SIZE THE ATTACK LEAVES THEM (issue #40, 2026-12-31;
	# fight_sizes.gd): a Giant Tortoise taps into a 1/1. Nothing to hang on
	# nearly every board, and never twice.
	var shifts: Dictionary = {} if not _attack_sizes.is_empty() \
		else FIGHT_SIZES.attack_shifts(game, self, candidates)
	if shifts.is_empty():
		return _attack_choice_scoped(game, candidates, defender)
	var owned := game.undo_log == null
	var mark := game.make_mark()
	FIGHT_SIZES.hang(game, shifts)
	_attack_sizes = shifts
	# (A body attacking would leave with no toughness is not sent.)
	var fit: Array[CardInstance] = []
	for inst in candidates:
		if inst.cur_toughness > inst.damage or _conscripted(game, inst):
			fit.append(inst)
	var out := _attack_choice_scoped(game, fit, defender)
	_attack_sizes = {}
	game.unmake_to(mark)
	if owned:
		game.end_search()
	return out


## The damage that ends the game for [param seat]: its life, or no damage at
## all while an Ali from Cairo of the opponent's stands (life_floors.gd).
func _life_to_deal(game: MtgGame, seat: int) -> int:
	return LIFE_FLOORS.damage_to_win(game, self, seat)


## What attacking does to each candidate of the declaration being weighed,
## while it hangs on the board ([method FIGHT_SIZES.attack_shifts]).
var _attack_sizes: Dictionary = {}
## The fights of the step already asked ([method FIGHT_SIZES.pair]): the
## step, its answers, and the triggers on the table that change a size.
var _fight_when := 0
var _fight_memo: Dictionary = {}
var _fight_rows: Array = []


func _attack_choice_scoped(game: MtgGame, candidates: Array[CardInstance],
		defender: int) -> Array:
	var scope := _open_scope(_reach_scopes, game)
	var out := _attack_choice_read(game, candidates, defender)
	_close_scope(_reach_scopes, scope)
	return out


## THE FIREBREATHER THAT NEVER SWUNG (2026-09-09,
## [member AiProfile.pumps_to_attack]). The owner's playtest: *"when
## creatures can have greater power or defense by some action (like
## paying mana), the ai opponent does not use this before attack for
## example (even if opponent has free mana available). In other words:
## Opponent does not pump Carrion Ants :)"*.
##
## Everything AFTER the declaration was already right — an unblocked
## attacker breathes fire for the damage ([method
## _offensive_combat_response]), a blocked one pumps to win or survive
## its trade ([method _combat_self_pumps]) — and neither had ever been
## given an attacker to work with, because the declaration reads
## [member CardInstance.cur_power] and nothing else: [method
## _choose_attack_cohort] drops a body with no power before it prices
## anything, so a Carrion Ants with four Swamps untapped (a 4/5 for the
## asking) was a 0/1 that could not be worth sending, and a Frozen Shade
## or a Killer Bees stayed home for the whole duel.
##
## So the question is put to the declaration itself, under the journal,
## exactly as [method _would_attack_once_animated] puts the Factory's:
## every candidate is grown to the size its share of the open mana can
## reach, the deterministic half of the declaration is asked, and the
## pumps are unmade. No mana is tapped here — the pump is bought later,
## one activation at a time, by the two routines above, and against the
## real board each time. No random stream is consumed ([method
## _attack_choice] has no mistake roll), and a search already in
## progress keeps its journal.
##
## ONE DIFFERENCE FROM THE FACTORY, and it runs the other way. An
## animated Factory is a land again at cleanup, so the crack-back model
## had to stop counting it as a blocker on their turn; a pumped body is
## a creature either way and our lands untap before they swing, so the
## search reading it at its reach size on their turn is the truth, not
## an over-count. Nothing here is excluded from it.
func _attack_choice_once_pumped(game: MtgGame, candidates: Array[CardInstance],
		defender: int) -> Array:
	var shares := _pump_shares(game, candidates)
	# THE SPLIT IS WRITTEN DOWN HERE (2026-09-09), before anything is
	# hung on the board: what the declaration is about to be made on is
	# what [method _combat_self_pumps] has to buy once the blocks are in.
	_remember_pump_plan(game, shares)
	if shares.is_empty():
		return _attack_choice(game, candidates, defender)
	var owned := game.undo_log == null
	var mark := game.make_mark()
	for id in shares:
		var bonus: Vector2i = Vector2i(shares[id]["bonus"]) * int(shares[id]["count"])
		game.continuous.add_until_eot_pump(int(id), bonus.x, bonus.y)
	game.recalculate()
	var chosen := _attack_choice(game, _attack_candidates(game, defender), defender)
	game.unmake_to(mark)
	if owned:
		game.end_search()
	return chosen


## The bonus each of [param candidates] could pay its way to right now,
## `{instance id: Vector2i}` — the empty dictionary when none of them can.
##
## ONE POOL, spent once. Two Frozen Shades in front of four Swamps are
## not both a 4/5, so the mana a body is priced with comes off the table
## before the next body is priced. The body that cannot swing AT ALL
## without the mana is served first — that is the attack the knob exists
## to create — and the rest in the order the evaluator values them.
##
## ONE PRICING PATH FOR BOTH DECLARATIONS (2026-09-09). [param candidates]
## is our attackers-to-be on our turn ([method _attack_choice_once_pumped])
## and our untapped bodies on theirs ([method _block_choice_once_pumped]),
## and the pricing does not care which: the question is the same question,
## and asking it twice in two places is how the two halves drift apart.
## The order is the same too — the body with no power at all is the body
## the mana transforms, blocking as much as attacking (a 0/1 blocks
## anything and kills nothing).
##
## The totals are all the two probes ever wanted; the split behind them —
## which body was allotted how many breaths — is [method _pump_shares],
## and it is what [method _combat_self_pumps] has to spend and what
## [method _absorbed_by] has to price a trampler against.
func _reachable_pumps(game: MtgGame, candidates: Array[CardInstance]) -> Dictionary:
	var out: Dictionary = {}
	var shares := _pump_shares(game, candidates)
	for id in shares:
		var share: Dictionary = shares[id]
		out[id] = Vector2i(share["bonus"]) * int(share["count"])
	return out


## THE SAME SPLIT, BREATH BY BREATH (2026-09-09) — `{instance id:
## {index, ability, bonus, count}}`, where `bonus` is what ONE activation
## grants and `count` is how many of them that body was allotted.
##
## [method _reachable_pumps] is the total this hands the two declaration
## probes, and it was all anybody needed while the split was read once and
## thrown away. Two readings want the pieces instead:
##
##  * [method _combat_self_pumps], which has to SPEND the allotment
##    ([member _pump_plan]) rather than the whole pool — the split is a
##    plan, and a plan the recovery ignores is a block declared on a lie;
##  * [method _absorbed_by], which has to know how many of the breaths
##    the recovery will actually buy before it prices a TRAMPLER's
##    overflow against them.
##
## Everything the old routine did, it still does, in the same order and
## against the same reserve.
func _pump_shares(game: MtgGame, candidates: Array[CardInstance]) -> Dictionary:
	var out: Dictionary = {}
	# The bodies FIRST, and the mana only if there are any: most boards
	# hold no firebreather at all, and this runs on every declaration a
	# Sorcerer or a Wizard makes.
	var breathers: Array = []
	for inst in candidates:
		var pump := _self_pump_of(game, inst)
		if not pump.is_empty():
			pump["inst"] = inst
			breathers.append(pump)
	if breathers.is_empty():
		return out
	var sources := _mana_sources(game)
	if sources.is_empty():
		return out
	var kept := _pump_reserve(game, sources)
	breathers.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var a: CardInstance = x["inst"]
		var b: CardInstance = y["inst"]
		var a_mute := a.cur_power <= 0
		var b_mute := b.cur_power <= 0
		if a_mute != b_mute:
			return a_mute
		return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
	for pump in breathers:
		var inst: CardInstance = pump["inst"]
		var ability: ActivatedAbility = pump["ability"]
		var source: CardInstance = pump["source"]   # the body, or the aura it wears
		var reach := _pumps_in_reach(game, source, ability, sources, kept,
			_activations_left(game, source, int(pump["index"])))
		if reach <= 0:
			continue
		out[inst.id] = {"index": int(pump["index"]), "ability": ability,
			"bonus": Vector2i(pump["bonus"]), "count": reach, "source": source}
		var cost: ManaCost = ability.cost
		for _i in reach - 1:
			cost = _combined_cost(cost, ability.cost)
		sources = _sources_after(sources, _plan_taps_from(sources, cost,
			_ability_extra(game, pid, source, ability) * reach))
	return out


## Write [param shares] down as the plan this combat's breaths are to be
## bought against ([member _pump_plan]).
func _remember_pump_plan(game: MtgGame, shares: Dictionary) -> void:
	_pump_plan = {}
	for id in shares:
		_pump_plan[id] = int(shares[id]["count"])
	_pump_plan_turn = game.turn_number


## Activations of [param inst] still owed by the plan — 0 when the plan is
## from another turn, when the body was priced at nothing, or when it has
## already had everything it was allotted.
func _pump_plan_for(game: MtgGame, inst: CardInstance) -> int:
	if _pump_plan_turn != game.turn_number:
		return 0
	return int(_pump_plan.get(inst.id, 0))


## The self-pump [param inst] would breathe with, as
## `{index, ability, bonus}` — `{}` when it has none the pilot may use.
##
## The gates are the ones the other pump paths already keep. No tap cost
## (a body that taps to pump cannot also attack), the ability available
## on its own terms ([method _ability_available], which is what keeps a
## pump priced in BODIES — Atog, Fallen Angel — invisible here as
## everywhere else, and one priced in COUNTERS invisible too until
## [member AiProfile.spends_counters] rules on it), a POWER bonus (a
## Granite Gargoyle's +0/+1 buys no attack), no
## toughness LOSS (Wall of Wonder's +4/-4 is a different card and a
## Defender besides), and nothing in the effect list the reader cannot
## price beside the pump — an Electric Eel's {R}{R} also shocks its
## controller, and a shape [EffectIntent] reads as `unknown` is not
## firebreathing. The FIRST such ability, not the best: a body with
## several breaths (Vaevictis Asmadi's three colours) is counted at one
## of them, which under-counts and never over-counts.
##
## THE ONE EXCEPTION TO `unknown` (2026-09-09) is an ability whose WHOLE
## effect list is a card-local breath the reader has a row for ([method
## _card_local_breath], [constant EffectIntent.CARD_LOCAL_PUMPS]): the
## row says what the effect does, so nothing unpriced is left standing
## beside it. That is the difference between Dragon Whelp — one effect,
## one row, read — and an Electric Eel, whose pump IS a [PumpEffect] and
## has an unpriced second effect next to it, and stays refused.
##
## [param for_toughness] turns the power gate around (2026-09-09,
## [member AiProfile.pumps_to_attack]'s fourth reading): the burn on the
## stack is answered with TOUGHNESS, so [method _pump_out_of_reach] wants
## the Granite Gargoyle's `{R}: +0/+1` this function exists to refuse, and
## does not care whether the breath grants power at all. Every other gate
## is the same one, and the default is the reading this had before.
##
## AND THE BREATH MAY BE WORN (2026-09-30): the pairs come from [method
## _breath_sources], so the answer names its `source` — the body itself,
## or the aura on it whose ability is the breath — and every caller
## activates, prices and caps the ability on THAT instance.
func _self_pump_of(game: MtgGame, inst: CardInstance,
		for_toughness := false) -> Dictionary:
	for pair in _breath_sources(game, inst):
		var source: CardInstance = pair[0]
		var index: int = pair[1]
		var ability: ActivatedAbility = source.cur_activated_abilities[index]
		if ability.tap_cost or ability.cost == null:
			continue
		var intent := EffectIntent.read(ability.effects, source.data.card_name)
		var bonus := Vector2i(intent.pump_power, intent.pump_toughness)
		if source != inst:
			pass   # a worn breath: [method _worn_breaths] read it whole
		elif not intent.pump_self or intent.unknown:
			# ...or a breath the shared vocabulary cannot express and the
			# table names instead (2026-09-09: Dragon Whelp, Nalathni
			# Dragon). Same gates, same price, same cap.
			var breath := _card_local_breath(inst, index, intent)
			if breath.is_empty():
				continue
			bonus = Vector2i(int(breath["power"]), int(breath["toughness"]))
		if bonus.x < 0 or bonus.y < 0:
			continue
		if (bonus.y <= 0) if for_toughness else (bonus.x <= 0):
			continue
		if not _ability_available(game, source, index):
			continue
		return {"index": index, "ability": ability, "bonus": bonus, "source": source}
	return {}


## WHAT THE MANA IS OTHERWISE FOR, as one cost the pump must leave
## payable — null when nothing is spoken for. Two bookings, and both are
## the pilot's own: the second main phase's best sorcery-speed cast, the
## reserve the firebreathing itself already keeps ([method
## _main2_reserve]), and the held instant or counterspell the reactive
## game is waiting on ([method _held_reserve], the reserve every
## activation respects). A pump that spends the Counterspell's mana on
## two points of damage is a bad trade, and this is where it is refused.
##
## A booking that cannot be paid for out of what is open books nothing:
## [method _held_reserve] reserves a Counterspell's {U}{U} from the
## moment the card is in hand, Islands or no Islands, and a reserve like
## that would silently zero every pump in the deck.
##
## AND ONE OF THE TWO IS OUR TURN'S ONLY (2026-09-09, the block half).
## The second main phase is a phase of OUR turn: on theirs there is no
## sorcery-speed cast this mana is being kept for, and our lands untap
## before the phase that wants it. Booking it while blocking would keep
## a Hypnotic Specter's four Swamps back from the block that saves the
## body they were kept from — mana spent on nothing at all. The held
## instant books on both turns, and on theirs it is the more real of the
## two.
func _pump_reserve(game: MtgGame, sources: Array) -> ManaCost:
	var kept: ManaCost = null
	var main2 := _main2_reserve(game, sources) if pid == game.active_player else {}
	if not main2.is_empty():
		kept = main2["cost"]
	var held := _held_reserve(game)
	if not held.is_empty():
		var cost: ManaCost = held["cost"]
		if not _plan_taps_from(sources, cost, 0).is_empty():
			kept = cost if kept == null else _combined_cost(kept, cost)
	return kept


## How many more times ability [param index] of [param inst] may be
## activated this turn, or -1 for "as often as the mana lasts".
##
## THE CAP (2026-09-09). A reach counted in mana alone promises what the
## card will not deliver: a Fire Drake with five Mountains open is a 2/2
## and not a 6/2, because its breath is `{R}: +1/+0` ONCE a turn, and a
## Vampire Bats is a 2/1 at most. [method _ability_available] refuses the
## activation itself once the cap is spent, so the mana was never lost —
## but the reading that sent the attacker was wrong, and a body sent on a
## size it cannot reach is exactly what this knob exists to stop. Gated
## by [member AiProfile.pumps_to_attack] so the Deck Lab can run the
## null: without it every reach in this file counts the mana only, as it
## did before.
##
## THE FUSE (2026-09-09, the second half). Dragon Whelp and Nalathni
## Dragon carry a cap of a different kind: *"if this ability has been
## activated four or more times this turn, sacrifice this creature at the
## beginning of the next end step"*. It is not a restriction — the engine
## will happily sell the fourth breath — it is a PRICE, and the price is
## the dragon. So three is what this hands every reader, and the fourth
## is available only to a caller that passes [param may_light_fuse],
## which is the lethal probe and nothing else: a dragon sacrificed at the
## end step of a game that ended in this combat cost nothing.
##
## The count is the card's own ([member CardInstance.memory], keyed by
## the row in [constant EffectIntent.CARD_LOCAL_PUMPS]):
## [member CardInstance.ability_uses] counts every activation this turn;
## the fuse lives in memory because it is a price, not a cap. The
## activations already on the stack count too — they have paid their mana
## and not yet written their tally.
func _activations_left(game: MtgGame, inst: CardInstance, index: int,
		may_light_fuse := false) -> int:
	if not COMBAT_READS.breathes(profile):   # or the plain breath (combat_reads.gd, 2026-11-30)
		return -1
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var left := -1
	if ability.max_per_turn > 0:
		left = maxi(ability.max_per_turn - inst.ability_uses_at(index), 0)
	if may_light_fuse:
		return left
	var breath := _card_local_breath(inst, index,
		EffectIntent.read(ability.effects, inst.data.card_name))
	var fuse := int(breath.get("fuse", 0))
	if fuse <= 0:
		return left
	var spent := _breaths_this_turn(game, inst, breath) + _pending_pumps(game, inst)
	var safe := maxi(fuse - 1 - spent, 0)
	return safe if left < 0 else mini(left, safe)


## THE FIREBREATHERS THE READER CANNOT SEE (2026-09-09,
## [member AiProfile.pumps_to_attack]). The breath ability [param index]
## of [param inst] grants, as a row of
## [constant EffectIntent.CARD_LOCAL_PUMPS] — `{}` when there is none.
##
## Dragon Whelp and Nalathni Dragon pump themselves through a `class X
## extends EffectBase` written inside their own card file, because the
## breath carries a fuse the shared [PumpEffect] cannot express. So
## [member EffectIntent.pump_self] is false for both, and until this
## existed NO pump path in this file had ever seen either of them: not
## the attack declaration, not the block declaration, not the
## firebreathing on an unblocked attacker, not the pump that wins a
## blocked trade. A Whelp with six Mountains open swung for 2 into an
## empty board with its opponent at 5 life and left every Mountain
## untapped.
##
## GATED, and deliberately. A reading in the reader's own tables is
## ungated — every profile gets it — and an ungated Whelp row would have
## changed [method _combat_self_pumps] with the knob OFF, which is to say
## it would have moved the null the Deck Lab measures this knob against.
## Worse than untidy: the FUSE reading above is itself gated, so an
## ungated row would have sold the fourth breath with no cap read at all
## and doomed the dragon for a trade. One gate, one story.
##
## The row is the card's ONE breath: it is offered only for an ability
## whose whole effect list is the single card-local effect the reader
## called `unknown`, so a second ability of the same card (Rainbow
## Knights' `{1}`: first strike, a real [PumpEffect]) can never pick it
## up by name.
func _card_local_breath(inst: CardInstance, index: int,
		intent: EffectIntent) -> Dictionary:
	if not COMBAT_READS.breathes(profile):   # or the plain breath (combat_reads.gd, 2026-11-30)
		return {}
	if intent.pump_self or not intent.unknown:
		return {}
	if inst.cur_activated_abilities[index].effects.size() != 1:
		return {}
	return EffectIntent.card_local_pump(inst.data.card_name)


## How many breaths of THIS turn [param inst] has already taken, read out
## of the card's own memory through [param breath]'s key names. The turn
## number travels with the count because nothing clears card memory
## between turns, and "four or more times THIS TURN" resets.
func _breaths_this_turn(game: MtgGame, inst: CardInstance,
		breath: Dictionary) -> int:
	var turn_key := String(breath.get("fuse_turn", ""))
	if turn_key != "" and int(inst.memory.get(turn_key, -1)) != game.turn_number:
		return 0
	return int(inst.memory.get(String(breath.get("fuse_count", "")), 0))


## [param sources] with everything [param plan] would tap taken out of
## it — the planner's list minus the planner's own answer, so the next
## body is priced against what is actually left. A plan entry is
## `[instance, ability_index]` and a null instance is mana already
## floating, which is keyed apart from every permanent.
func _sources_after(sources: Array, plan: Array) -> Array:
	if plan.is_empty():
		return sources
	# A PERMANENT THE PLAN TOUCHED IS SPENT WHOLE (2026-10-03). The rows
	# were dropped by "id:ability index", so a Bayou tapped for its {G}
	# kept its {B} row and two Bayous were four breaths between two
	# Carrion Ants — every dual, Birds of Paradise and City of Brass
	# counted again. A tap is the whole permanent; only floating mana
	# (a null instance, one row per unit) is spent row by row.
	var spent: Dictionary = {}
	var floating: Dictionary = {}
	for pair in plan:
		if pair[0] == null:
			floating[int(pair[1])] = int(floating.get(int(pair[1]), 0)) + 1
		else:
			spent[int(pair[0].id)] = true
	var out: Array = []
	for src in sources:
		if src[0] == null:
			if int(floating.get(int(src[1]), 0)) > 0:
				# A unit listed widened is one unit in several colours
				# (ManaPlanner._widened_floating, fcpay C2): all its rows go.
				if int(src[1]) > ManaPlanner.WIDE_UNIT_BASE:
					floating[int(src[1])] = int(floating[int(src[1])]) - 1
				continue
		elif spent.has(int(src[0].id)):
			continue
		out.append(src)
	return out


## THE DECLARATION, WITH THEIR MANLANDS ON THE TABLE (2026-09-10,
## [member AiProfile.reads_manlands]). One line, so that [method
## _declare_attacks] keeps reading as the ladder it is, and so that the
## two halves of the declaration — the pumped one and the plain one —
## stay one call for every reader that follows.
func _attack_declaration(game: MtgGame, candidates: Array[CardInstance],
		defender: int) -> Array:
	if profile.reads_manlands:
		return _attack_choice_reading_manlands(game, candidates, defender)
	return _attack_choice_once_pumped(game, candidates, defender) \
		if COMBAT_READS.breathes(profile) else _attack_choice(game, candidates, defender)   # or the plain breath (combat_reads.gd)


## THE MANLAND IS A BLOCKER (2026-09-10, [member
## AiProfile.reads_manlands]; `docs/forge/combat.md` P7). [method
## _attack_choice] prices the attack against their untapped CREATURES, so
## a Mishra's Factory with {1} open is invisible to the cohort, to the
## pump rider and to the crack-back model alike — and the Grizzly Bears
## that walks into it trades a card for a mana (reproduced 2026-09-10:
## `blockers the attack reading sees: 0`, `_attack_risk -1.0`, the Bears
## sent).
##
## The question is put to the declaration itself with their affordable
## animations HUNG ON, under the journal, exactly as [method
## _would_attack_once_animated] puts our own Factory's and [method
## _attack_choice_once_pumped] puts our own breath's: the bodies are
## animated the way their abilities would animate them, the deterministic
## half of the declaration is asked, and the animations are unmade. No
## mana is tapped, no random stream is consumed ([method _attack_choice]
## has no mistake roll), and a search already in progress keeps its
## journal.
##
## WHY IT IS THE WHOLE DECLARATION AND NOT ONE LIST. The blockers a
## cohort is priced against, the bodies the pump rider looks past and the
## `theirs` side of [method _build_combat_model] are three readings of the
## same battlefield taken in three places; hanging the animation on the
## BOARD is what makes all three agree, and it is the only way the
## crack-back model — which builds itself out of `is_creature()` — can
## see the body at all.
##
## AND IT IS AN OVER-COUNT ON THEIR NEXT TURN, in the safe direction and
## on purpose. An animation lasts until end of turn, so the Factory the
## model treats as a creature that could swing at us next turn is one
## they would have to pay for again. That is the same judgement [method
## _build_combat_model] already records about its own defensive reads —
## over-including a body that might block or swing is the safe way to be
## wrong — and it is the mirror of [member AiProfile.animates_to_attack]'s ruling
## about OUR animated body, which is excluded because holding it home
## buys nothing.
func _attack_choice_reading_manlands(game: MtgGame,
		candidates: Array[CardInstance], defender: int) -> Array:
	var manlands := _animatable_bodies(game, defender)
	if manlands.is_empty():
		return _attack_choice_once_pumped(game, candidates, defender) \
			if profile.pumps_to_attack else _attack_choice(game, candidates, defender)
	var owned := game.undo_log == null
	var mark := game.make_mark()
	for row in manlands:
		var anim: AnimateSelfEffect = row["anim"]
		game.continuous.add_until_eot_animation(int(row["id"]), anim.add_types,
			anim.set_power, anim.set_toughness, anim.add_subtypes,
			anim.combat_duration)
	game.recalculate()
	var fresh := _attack_candidates(game, defender)
	var chosen := _attack_choice_once_pumped(game, fresh, defender) \
		if profile.pumps_to_attack else _attack_choice(game, fresh, defender)
	game.unmake_to(mark)
	if owned:
		game.end_search()
	# AND THE DECLARATION IS FILTERED BACK TO THE REAL BOARD. Attack
	# legality can read the DEFENDER's permanents ("can't attack unless
	# the defending player controls a ..." — CombatState.attack_illegality),
	# so a body animated inside the probe could make an attack legal that
	# the engine refuses the moment the probe is unmade. The declaration
	# ladder would survive it — a refusal falls back to the conscripts —
	# but a fallback is a worse attack than the one we meant, and the
	# candidates the caller handed us are the ones the board really has.
	var legal: Array = []
	for id in chosen:
		for inst in candidates:
			if inst.id == id:
				legal.append(id)
				break
	return legal


## Every permanent of [param who]'s that could make ITSELF a creature
## right now, as `[{id, anim}]` — the bodies [method
## _attack_choice_reading_manlands] hangs on the board and nothing else.
##
## THE COST IS PAID FROM THEIR OTHER SOURCES, which is [method
## _animation_payable]'s rule read from the other side of the table: a
## Factory that taps for its own {1} is a tapped body and no blocker at
## all (CR 509.1a). Their mana is counted the way [method _shieldable]
## counts it — untapped permanents that make mana, which is public
## information both seats can see — and never from their hand, which is
## not.
##
## The timing riders that could refuse the activation are honoured
## because they are printed on the ability and cost nothing to read: an
## "activate only during your turn" ability is not one they may use in
## OUR combat, and a combat-only one (Jade Statue) is one they may. What
## is deliberately not modelled is [member ActivatedAbility.max_per_turn]
## and an [member ActivatedAbility.activation_condition], both of which
## would need a per-instance count or the card's own predicate; both
## over-include, which on a read of what may BLOCK us is the safe way to
## be wrong.
func _animatable_bodies(game: MtgGame, who: int) -> Array:
	var out: Array = []
	for inst in game.players[who].battlefield:
		if inst.is_creature() or inst.tapped:
			continue
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if not _animation_timing_open(game, inst, ability, who):
				continue
			var anim := EffectIntent.read(ability.effects,
				inst.data.card_name).animates
			if anim == null or (anim.add_types & Mtg.CardType.CREATURE) == 0 \
					or anim.set_power <= 0:
				continue
			# Paid from everything BUT the body itself, colours included
			# (2026-10-03, [method _their_payable]).
			if not _their_payable(game, who, ability.cost,
					_ability_extra(game, who, inst, ability), {inst.id: true}):
				continue
			out.append({"id": inst.id, "anim": anim})
			break
	return out


## The printed timing riders on [param ability] of [param inst], asked of
## the step we are actually in for the seat [param who] — [method
## MtgGame.ability_timing_refusal], the engine's own reading, which pays
## for nothing, so the reading of THEIR permanent costs nothing to make.
func _animation_timing_open(game: MtgGame, inst: CardInstance,
		ability: ActivatedAbility, who: int) -> bool:
	if ability.only_opponents_may_activate or ability.cost.has_x:
		return false
	return game.ability_timing_refusal(who, inst, ability) == ""


## Attack declaration: per-attacker favorable-trade analysis (mage-go's
## combat heuristic, simplified), plus a lethal-push override and the
## aggression/mistake tilts from the profile.
func _declare_attacks(game: MtgGame) -> String:
	var defender := game.opponent_of(pid)
	var candidates := _attack_candidates(game, defender)
	var attackers := _attack_declaration(game, candidates, defender)
	attackers = TEMPEST_IDLE.lured_attack(game, self, attackers, candidates, defender)   # a lure that makes the swing lethal (tempest_idle.gd)
	attackers = COMBAT_READS.under_locks(game, self, attackers, defender)   # the one attack a body held tapped has (combat_reads.gd)
	attackers = COMBAT_READS.reflect_attacks(game, self, attackers, defender)   # no attack whose own damage comes back lethal (combat_reads.gd)
	# Mistake injection: a fumbling AI leaves a good attacker home.
	if attackers.size() > 0 and profile.mistake_chance > 0.0 \
			and game.rng.randf() < profile.mistake_chance:
		var drop_index := game.rng.randi_range(0, attackers.size() - 1)
		var dropped := game.find_instance(attackers[drop_index])
		if not _conscripted(game, dropped) \
				and not _fumble_spares_attack(game, attackers, dropped, defender):
			attackers.remove_at(drop_index)
	# RESTRICTIONS beat requirements (CR 508.1d): a blanket ban (Festival)
	# empties the declaration; an attacker cap (Caverns of Despair) trims
	# it, optional bodies first.
	if game.no_attacks_this_turn:
		attackers = []
	# THE FORCED COMPANION (Pack 8, reads_gaze): an Ekundu Cyclops joins any
	# attack — priced before the repair below brings it along.
	attackers = MIRAGE_TACTICS.price_forced_attackers(game, self, attackers, defender)
	attackers = _trim_attackers_to_cap(game, attackers)
	attackers = _trim_attackers_to_lands(game, attackers)
	attackers = load("res://engine/core/combat_declaration.gd").repair_attacks(game, pid, attackers)
	if profile.forecasts_tactics: attackers = HOMELANDS_TACTICS.affordable_attackers(game, self, attackers)
	# Phase 2: declare a band when two-plus banders attack — plus one big
	# non-bander riding along (banding's whole point: the group is blocked
	# as one and WE spread the blocker's damage).
	var band_list: Array = []
	# One creature with banding is enough to walk beside the body a block
	# could kill (issue #68, band_attacks.gd); else the rule below.
	if profile.bands_to_shield:
		band_list = BAND_ATTACKS.bands(game, self, attackers, defender)
	if profile.holds_instants and band_list.is_empty():
		# A BAND IS BLOCKED AS ONE (CR 702.22h), so a body nothing over
		# there can block LOSES by joining a band that can be blocked
		# (2026-10-03): a Serra Angel banded with two Benalish Heroes was
		# blocked the moment a Wall of Wood blocked a Hero. So a band is
		# drawn from ONE side of that line — the bodies some untapped
		# defender can block (where banding earns its keep), else the
		# ones none can (where it costs nothing: an empty board) — and
		# never mixes them. One band, each body once (the engine refuses
		# a creature in two bands or twice in one).
		var sides := {true: {"banders": [], "rider": null},
			false: {"banders": [], "rider": null}}
		var seen: Dictionary = {}
		for id in attackers:
			if seen.has(id):
				continue
			seen[id] = true
			var inst := game.find_instance(id)
			var side: Dictionary = sides[_blockable_by_any(game, inst, defender)]
			if inst.has_keyword(Mtg.Keyword.BANDING):
				side["banders"].append(id)
			elif side["rider"] == null or Evaluator.permanent_value(inst, profile) \
					> Evaluator.permanent_value(side["rider"], profile):
				side["rider"] = inst
		for blockable in [true, false]:
			var side: Dictionary = sides[blockable]
			if side["banders"].size() >= 2:
				var band: Array = side["banders"].duplicate()
				if side["rider"] != null:
					band.append(side["rider"].id)
				band_list = [band]
				break
	# THE DECLARATION LADDER. A refused declaration leaves the step open,
	# and a step that never closes is a duel that never ends — so every
	# rung is simpler than the one above, and the last one leaves the
	# GAME rather than the step (an AI/engine mismatch is a bug worth
	# hearing about, never worth a frozen table).
	var err := game.declare_attackers(pid, attackers, band_list)
	if err != "" and not band_list.is_empty():
		# Band refused for any reason: attack unbanded rather than not at all.
		err = game.declare_attackers(pid, attackers)
		if err == "":
			band_list = []
	if err != "":
		game.log_line("(AI attack declaration refused: %s)" % err)
		var conscripts: Array = []
		for inst in candidates:
			if _must_attack(inst):
				conscripts.append(inst.id)
		attackers = _trim_attackers_to_cap(game, conscripts)
		attackers = load("res://engine/core/combat_declaration.gd").repair_attacks(game, pid, attackers)
		band_list = []
		err = game.declare_attackers(pid, attackers)
	if err != "":
		attackers = []
		err = game.declare_attackers(pid, attackers)
	if err != "":
		push_error("AiPlayer: no legal attack declaration for seat %d (%s)" % [pid, err])
		game.log_line("(AI has no legal attack declaration: %s — concedes)" % err)
		game.concede(pid)
		return ""
	return "declared %d attacker(s)%s" % [attackers.size(),
		"" if band_list.is_empty() else " (banded)"]


## Could any untapped creature of [param defender] legally block
## [param inst]? The band's question ([method _declare_attacks]).
func _blockable_by_any(game: MtgGame, inst: CardInstance, defender: int) -> bool:
	for blocker in game.players[defender].battlefield:
		if blocker.is_creature() and not blocker.tapped \
				and CombatState.block_illegality(game, blocker, inst, defender, true, pid) == "":
			return true
	return false


## Is [param inst] under an attack REQUIREMENT — "attacks each combat if
## able" (Juggernaut) or "attacks this turn if able" (Nettling Imp)?
## The engine's question: a declaration that leaves such a body home is
## refused (CR 508.1d). The planner's wider one is [method _conscripted].
static func _must_attack(inst: CardInstance) -> bool:
	return inst.has_keyword(Mtg.Keyword.MUST_ATTACK) or inst.must_attack_this_turn


## THE CONSCRIPTION (2026-09-25). Is [param inst] a body this planner
## sends whatever the analysis said — under an attack requirement
## ([method _must_attack]), or under an aura that destroys it at its
## controller's end step if it did not attack (Aggression,
## [method EffectIntent.aura_conscripts])? The second is no requirement
## — the engine accepts the declaration without it — but it is the same
## decision: the creature that stays home is destroyed before the
## opponent's turn, so it blocks nothing by staying, and attacking it can
## lose no more than staying already has. Every site that once asked
## [method _must_attack] asks this instead, except the refusal-repair rung
## of [method _declare_attacks], which is about what the ENGINE demands.
func _conscripted(game: MtgGame, inst: CardInstance) -> bool:
	return _must_attack(inst) or _attacks_or_dies(game, inst) \
		or (profile.forecasts_tactics and COMBAT_READS.sent_regardless(game, self, inst))


## Is [param inst] enchanted by an aura that destroys it if it does not
## attack this turn? Read off the attachments, so it is true for our own
## Aggression and for one the opponent hung on us alike.
func _attacks_or_dies(game: MtgGame, inst: CardInstance) -> bool:
	if inst == null:
		return false
	for id in inst.attachments:
		var aura := game.find_instance(id)
		if aura != null and EffectIntent.aura_conscripts(aura.data):
			return true
	return false


## Can every attack cost on [param inst] (Brainwash's "{3}") be paid right
## now? The engine refuses the whole declaration otherwise.
func _attack_costs_payable(game: MtgGame, inst: CardInstance) -> bool:
	for cost in inst.cur_attack_costs:
		if not bool(cost["can_pay"].call(game, pid)):
			return false
	return true


## [param ids] cut down to [member MtgGame.max_attackers] (Caverns of
## Despair): the must-attackers stay, the most valuable optional bodies
## fill what is left. Unchanged when there is no cap or it is not reached.
func _trim_attackers_to_cap(game: MtgGame, ids: Array) -> Array:
	var cap: int = game.max_attackers
	if cap <= 0 or ids.size() <= cap:
		return ids
	var keep: Array = []
	var optional: Array[CardInstance] = []
	for id in ids:
		var inst := game.find_instance(id)
		if inst == null:
			continue
		if _conscripted(game, inst):
			keep.append(id)
		else:
			optional.append(inst)
	optional.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
	for inst in optional:
		if keep.size() >= cap:
			break
		keep.append(inst.id)
	return keep.slice(0, cap)


## Shared eligibility for all three combat questions. Repeatable pumps
## and tap-to-kill actions retain the specialised, shared-mana policy:
## the flat study must not treat a mana promise as permanent toughness.
func _study_supported(game: MtgGame, mine: Array[CardInstance],
		theirs: Array[CardInstance], defender: int) -> bool:
	if mine.size() > 12 or theirs.size() > 12: return false
	if _pump_plan_turn == game.turn_number and not _pump_plan.is_empty(): return false
	for card in mine:
		if _taps_into_execution(game, card, defender): return false
		# The study has no land in it: a taxed attack is priced by the
		# cohort ([method _add_taxed_attackers], 2026-10-03).
		if card.cur_attack_land_sacrifices > 0: return false
		if not _self_pump_of(game, card).is_empty() \
				or not _self_pump_of(game, card, true).is_empty(): return false
	for card in theirs:
		if _pump_reach(game, card) != Vector2i.ZERO: return false
	for card in mine + theirs:
		for trigger in card.cur_triggered_abilities:
			if EffectIntent.is_gaze(trigger): return false
	return true


## Build one-card responses through the engine's reversible continuous
## effects, never by guessing at hidden cards. Every alternative spends
## the SAME single spell, not one copy per creature. No mana is paid here.
func _study_responses(game: MtgGame, mine: Array[CardInstance],
		theirs: Array[CardInstance], candidates: Array[CardInstance],
		defender: int, base: CombatSearch) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pump := _find_pump_instant(game)
	var spec: TargetSpec = null
	var power := 0
	var toughness := 0
	var granted: Array[int] = []
	if pump != null:
		if pump.data.cost.has_x: return out
		var effect: PumpEffect = pump.data.spell_effects[0]
		spec = effect.target_spec
		power = effect.power
		toughness = effect.toughness
		granted = effect.granted_keywords
	elif profile.forecasts_tactics:
		# A flash-rider Aura held for the combat (Pack 8) is the same
		# one-turn pump: the study may count on it as on a Giant Growth.
		pump = MIRAGE_TACTICS.trick_aura_in_hand(game, self)
		if pump == null: return out
		spec = pump.data.aura_target
		var bonus := MIRAGE_TACTICS.aura_pump(pump.data)
		power = bonus.x
		toughness = bonus.y
	else:
		return out
	var extra := game.spell_surcharge(pid, pump.data)
	if not _free_at(pump.data.cost, extra) and _plan_taps_from(
		_spell_sources(game), pump.data.cost, extra, game.mana_usage_keys(pump.data, pump)).is_empty():
		return out
	for index in mini(mine.size(), 6):
		if not game.target_legal_at(spec, TargetRef.card(mine[index]), pump, 0):
			continue
		var owned := game.undo_log == null
		var mark := game.make_mark()
		game.continuous.add_until_eot_pump(mine[index].id, power, toughness, granted)
		game.recalculate()
		var variant := _build_combat_model_with(game, mine, theirs, candidates, defender, null,
			not reads_once)   # its values are the base's, below (sai-1)
		# Temporary stats do not make the card itself more costly to lose.
		variant.a_val = base.a_val.duplicate()
		variant.d_val = base.d_val.duplicate()
		game.unmake_to(mark)
		if owned: game.end_search()
		out.append({"target": index, "model": variant, "cost": 0.6})
	return out


func _studied_exchange(game: MtgGame, attackers: Array[CardInstance],
		blockers: Array[CardInstance], defender: int, minimum_damage := false) -> Dictionary:
	# The caller may be forecasting THEIR attack (sweep relief, land-lock
	# clocks). Keep model.a as our seat in both directions, particularly
	# when the only combat trick known is in our own hand.
	var own_attack := defender != pid
	var mine := attackers if own_attack else blockers
	var theirs := blockers if own_attack else attackers
	var candidates: Array[CardInstance] = []
	if own_attack: candidates = attackers
	var opponent := game.opponent_of(pid)
	if not _study_supported(game, mine, theirs, opponent): return {}
	var model := _build_combat_model(game, mine, theirs, candidates, opponent)
	if not own_attack:
		for i in mine.size(): model.a_free[i] = 1
	var study := AiCombatStudy.new(model)
	study.ours_attacks = own_attack
	study.budget = 128
	study.counterattack = false
	study.damage_only = minimum_damage
	study.several = profile.reads_several_blocks   # their / our extra blocks (combat_study.gd)
	study.chump_threshold = profile.chump_threshold
	study.responses = _study_responses(game, mine, theirs, candidates, opponent, model)
	return study.blocks((1 << attackers.size()) - 1)


func _studied_attack(game: MtgGame, candidates: Array[CardInstance],
		defender: int) -> Dictionary:
	last_combat_nodes = 0
	var mine: Array[CardInstance] = []
	var theirs: Array[CardInstance] = []
	for card in game.players[pid].battlefield:
		if card.is_creature() and not card.tapped: mine.append(card)
	for card in game.players[defender].battlefield:
		if card.is_creature(): theirs.append(card)
	if not _study_supported(game, mine, theirs, defender): return {}
	# Their pumpers' breaths on their turn are the crack-back search's to read
	# (campaign 2026-12-11, fplay P4): the flat study would grow them now too.
	if not _crack_back_breaths(game, theirs).is_empty(): return {}
	var model := _build_combat_model(game, mine, theirs, candidates, defender)
	var study := AiCombatStudy.new(model)
	study.budget = maxi(1, profile.combat_search_nodes)
	study.chump_threshold = profile.chump_threshold
	var reach := 0
	for i in model.size_theirs():
		if model.d_can_attack[i] != 0: reach += model.d_pow[i]
	study.counterattack = reach >= model.my_life - profile.crack_back_margin \
		or model.their_hits_matter()   # a hit that takes a land or a card (issue #58)
	study.several = profile.reads_several_blocks   # their / our extra blocks (combat_study.gd)
	study.responses = _study_responses(game, mine, theirs, candidates, defender, model)
	var mask := study.best_attack()
	last_combat_nodes = study.nodes
	var chosen: Array = []
	for i in mine.size():
		if mask & (1 << i): chosen.append(mine[i].id)
	return {"attackers": chosen}


## ONE BOARD, ONE READING (smoothness campaign 2026-12-16, sai-1 and sai-2).
## Two readings were asked again and again of a board that had not moved:
##  * [method _damage_through_blocks] within one cast ranking ([method
##    _try_cast_best]'s loop): an X sweeper is sized at every X the mana
##    pays, and each size asks their attack twice ([method _sweep_relief])
##    — the board as it stands, the same for every X and every sweeper, and
##    what the sweep leaves, the same for every X that kills the same
##    bodies. With studied combat each answer builds combat models, one more
##    for each of our creatures a pump instant in hand could grow: an
##    Earthquake and a Hurricane beside a Giant Growth cost 4 to 7 s a
##    decision at six to twelve creatures a side;
##  * [method _pump_reach] within one pure-read scan of a combat ([method
##    _trick_reserve], [method _attack_choice], [method _block_choice]):
##    [method _dies_to] asks it of the victim for every pair, and with a
##    pump instant in hand every priority of our turn paid a whole pair
##    scan (5 s at 120 creatures a side).
## Each is a stack of scopes (`{"depth", "memo"}`), opened and closed around
## the ranking or the scan. An answer is used only while the search journal
## stands where its scope was opened ([method _journal_depth]): a forecast
## inside the scope plays on the journal, reads another board and asks
## afresh. The same answers, once each; the same decisions and the same
## games (tests/ai/test_c1216s_zai_reads_once.gd). Per seat and per thread:
## nothing static. The turn search's forced moves read back the ranking it
## captured on the same board the same way (sai-3, turn_search.gd
## `kept_ranking`). [member reads_once] off asks every reading afresh, as
## before.
var reads_once := true
var _through_scopes: Array = []
var _reach_scopes: Array = []


## Where the search journal stands — -1 with none.
static func _journal_depth(game: MtgGame) -> int:
	return game.undo_log.size() if game.undo_log != null else -1


## Open a scope on [param scopes] (nothing with [member reads_once] off);
## the size to hand back to [method _close_scope].
func _open_scope(scopes: Array, game: MtgGame) -> int:
	var before := scopes.size()
	if reads_once:
		scopes.append({"depth": _journal_depth(game), "memo": {}})
	return before


func _close_scope(scopes: Array, before: int) -> void:
	scopes.resize(before)


## The innermost scope's memo while the journal stands where it was opened,
## else null.
func _scope_memo(scopes: Array, game: MtgGame) -> Variant:
	if scopes.is_empty():
		return null
	var top: Dictionary = scopes.back()
	if int(top["depth"]) != _journal_depth(game):
		return null
	return top["memo"]


## [method _damage_through_blocks_read], asked once per attackers, blockers
## and defender within one cast ranking (sai-1, [member reads_once]).
func _damage_through_blocks(game: MtgGame, candidates: Array[CardInstance],
		blockers: Array[CardInstance], defender: int) -> int:
	var memo: Variant = _scope_memo(_through_scopes, game)
	if memo == null:
		return _damage_through_blocks_read(game, candidates, blockers, defender)
	var key: Array = [defender, candidates.size()]
	for inst in candidates:
		key.append(inst.id)
	for inst in blockers:
		key.append(inst.id)
	var known: Variant = (memo as Dictionary).get(key)
	if known == null:
		known = _damage_through_blocks_read(game, candidates, blockers, defender)
		memo[key] = known
	return int(known)


func _damage_through_blocks_read(game: MtgGame, candidates: Array[CardInstance],
		blockers: Array[CardInstance], defender: int) -> int:
	if profile.studies_combat:
		# A clock asks what the defender CAN stop, not whether it would
		# prefer preserving a body. Same assignments/resolver, damage-first.
		var result := _studied_exchange(game, candidates, blockers, defender, true)
		if not result.is_empty(): return int(result["damage"])
	# THE DEFENDER'S BEST MATCHING (2026-10-03). This was a greedy — the
	# hardest hitter took the first blocker that could legally take it —
	# and a greedy can spend the one body that stops a flier on a Craw
	# Wurm a Wall could have held: Birds on the Wurm, the Serra Angel
	# unblockable, "4 through" at 4 life and a lethal push into a board
	# that stops all of it (Birds on the Angel, Wall on the Wurm, Bears on
	# the Elves). Still one blocker per attacker, as the model always was;
	# within it the defender's answer is now the assignment that stops
	# the MOST damage, found exactly ([method _max_weight_matching]) — a
	# body that may block several attackers once per attacker it may take
	# (campaign 2026-12-10, [method _several_columns]).
	var hitters: Array[CardInstance] = []
	var total := 0
	for inst in candidates:
		if inst.cur_power > 0:
			hitters.append(inst)
			total += inst.cur_power
	if hitters.is_empty() or blockers.is_empty():
		return total
	# The defender's Formation holds a trampler on its blocker (reads_formations / reads_their_formations).
	var spill_held: bool = FORMATION_READS.divides(game, self, defender)
	var stopped: Array = []
	for inst in hitters:
		var row: Array[int] = []
		for blocker in blockers:
			var held := 0
			if CombatState.block_illegality(game, blocker, inst, defender, true, pid) == "":
				held = inst.cur_power
				if inst.has_keyword(Mtg.Keyword.TRAMPLE) and not spill_held:
					held = mini(held, maxi(blocker.cur_toughness - blocker.damage, 0))
			row.append(held)
		stopped.append(row)
	var through := total - _max_weight_matching(_several_columns(game, hitters, blockers, stopped, defender))
	if profile.forecasts_tactics:   # a "lethal" count, re-asked of a gang on a trampler (combat_reads.gd)
		through = COMBAT_READS.through_gangs(game, self, hitters, stopped, total, through, defender)
	return through


## THE MATCHING WITH CAPACITIES (campaign 2026-12-10, [member
## AiProfile.reads_several_blocks]): [param stopped] (attacker rows x
## blocker columns) with a copy of a blocker's column for each further
## attacker it may block ([method _several_allowed], at most one fewer than
## the attackers), so [method _max_weight_matching] answers the defender's
## best b-matching of damage stopped. A copy stops a non-trampler's whole
## power and nothing of a trampler (the body's toughness soaks once) or of
## a blow dealt as though unblocked. [param stopped] itself with the switch
## off or no such body.
func _several_columns(game: MtgGame, hitters: Array[CardInstance],
		blockers: Array[CardInstance], stopped: Array, defender: int) -> Array:
	if not profile.reads_several_blocks or hitters.size() < 2:
		return stopped
	# The blocks are this turn's when the defender is not the active player.
	var durable := (game.active_player == pid) == (defender == pid)
	var copies: Array[int] = []   # the column each copy repeats
	for j in blockers.size():
		var allowed := _several_allowed(game, blockers[j], durable)
		if allowed == 1:
			continue
		var extra := allowed - 1 if allowed > 0 else hitters.size() - 1
		for _c in mini(extra, hitters.size() - 1):
			copies.append(j)
	if copies.is_empty():
		return stopped
	var out: Array = []
	for i in hitters.size():
		var hitter := hitters[i]
		var whole := not hitter.has_keyword(Mtg.Keyword.TRAMPLE) \
			and not (hitter.cur_damage_as_unblocked or hitter.cur_damage_as_unblocked_forced)
		var row: Array[int] = []
		for held in stopped[i]:
			row.append(int(held))
		for j in copies:
			row.append(int(stopped[i][j]) if whole else 0)
		out.append(row)
	return out


## The largest total weight of a matching in the bipartite [param weights]
## (rows x columns, non-negative ints; each row and each column used at
## most once) — the Hungarian algorithm, O(n^2 m) over a board of a dozen
## bodies a side. Rows that match nothing are allowed: every row also
## gets a private zero-weight column.
static func _max_weight_matching(weights: Array) -> int:
	var n := weights.size()
	if n == 0:
		return 0
	var cols: int = (weights[0] as Array).size()
	var m := cols + n
	var top := 0
	for row in weights:
		for w in row:
			top = maxi(top, int(w))
	# Minimise (top - w) on a padded n x m matrix (1-indexed, e-maxx form).
	var cost := func(i: int, j: int) -> int:
		return top - (int(weights[i - 1][j - 1]) if j <= cols else 0)
	var big := 1 << 40
	var u := PackedInt64Array(); u.resize(n + 1); u.fill(0)
	var v := PackedInt64Array(); v.resize(m + 1); v.fill(0)
	var p := PackedInt64Array(); p.resize(m + 1); p.fill(0)
	var way := PackedInt64Array(); way.resize(m + 1); way.fill(0)
	for i in range(1, n + 1):
		p[0] = i
		var j0 := 0
		var minv := PackedInt64Array(); minv.resize(m + 1); minv.fill(big)
		var used := PackedByteArray(); used.resize(m + 1); used.fill(0)
		while true:
			used[j0] = 1
			var i0 := int(p[j0])
			var delta := big
			var j1 := 0
			for j in range(1, m + 1):
				if used[j] != 0:
					continue
				var cur := int(cost.call(i0, j)) - u[i0] - v[j]
				if cur < minv[j]:
					minv[j] = cur
					way[j] = j0
				if minv[j] < delta:
					delta = minv[j]
					j1 = j
			for j in range(0, m + 1):
				if used[j] != 0:
					u[p[j]] += delta
					v[j] -= delta
				else:
					minv[j] -= delta
			j0 = j1
			if p[j0] == 0:
				break
		while j0 != 0:
			var j1 := int(way[j0])
			p[j0] = p[j1]
			j0 = j1
	var best := 0
	for j in range(1, cols + 1):
		if p[j] != 0:
			best += int(weights[p[j] - 1][j - 1])
	return best


## The worst ONE blocker can do to [param inst], in Evaluator stat points
## and ignoring the damage the block prevents: [method
## Evaluator.permanent_value] when their best answer kills it and lives,
## the size of the trade-DOWN when both die, 0.0 when nothing over there
## beats it. Returns -1.0 when nothing they control may legally block it
## at all — the one answer the cohort maths must tell apart from "0".
func _attack_risk(game: MtgGame, inst: CardInstance,
		blockers: Array[CardInstance], defender: int, bonus := Vector2i.ZERO,
		memo: Variant = null) -> float:
	var my_value := Evaluator.permanent_value(inst, profile)
	var worst_loss := -1.0   # < 0 = unblockable by anything they have
	# TAPPING INTO AN EXECUTION (2026-09-10, [member
	# AiProfile.reads_gaze]). The whole of this function below is about
	# BLOCKERS, and an assassin is not one: the body is lost for having
	# tapped, before a blocker is declared and whether or not anything
	# over there could have blocked it. So it is priced first, at the
	# body's own worth, and it deliberately overwrites the "nothing may
	# block this" answer — a Hypnotic Specter no 1/1 can stop is exactly
	# the body the {T} was waiting for.
	if profile.reads_gaze and _taps_into_execution(game, inst, defender):
		worst_loss = my_value
	for blocker in blockers:
		if CombatState.block_illegality(game, blocker, inst, defender, true, pid) != "":
			continue
		worst_loss = maxf(worst_loss, 0.0)
		# THEIR PUMPS ARE PUBLIC (2026-09-10, [member
		# AiProfile.reads_pumps]). This is where a body of ours is being
		# SENT into theirs, so the breath their open mana pays for is
		# asked of the blocker as well: a Grizzly Bears into a 0/1 Frozen
		# Shade behind four Swamps read 0.00 here — "we kill it and live"
		# — and was in the graveyard with their life still twenty.
		# [method _dies_to] carries the other direction (their body
		# surviving ours) for every reader.
		var grows := _reach_memo(game, memo, blocker)
		var kills_me := _dies_memo(game, memo, inst, blocker, bonus, grows)
		var survives_me := not _dies_memo(game, memo, blocker, inst, Vector2i.ZERO, bonus)
		if kills_me and survives_me:
			worst_loss = maxf(worst_loss, my_value)          # pure loss
		elif kills_me:
			var trade := my_value - Evaluator.permanent_value(blocker, profile)
			worst_loss = maxf(worst_loss, maxf(trade, 0.0))  # trade-down risk
	return worst_loss


## THE CRACK-BACK SEARCH's entry from the attack declaration
## (docs/ROADMAP.md, "The crack-back search", 2026-09-05).
##
## [param chosen] is the cohort's declaration. Returns it unchanged, or
## the SUBSET of it that survives the opponent's counter-swing best. Two
## prior approximations of this were built and rejected on measurement,
## and both went wrong the same way — they held bodies home on a
## pessimistic reading of a swing the opponent might not even make. The
## search enumerates instead: their swing is a choice they take only if it
## pays them, and our blocks are a choice we make as well as we can.
##
## THE GATE, and it is exact rather than a tuning constant: if every
## creature they control connecting still leaves us alive, no attack we
## could declare loses the game to the counter-swing, so there is nothing
## here for this search to find and the cohort's answer stands untouched.
## That is what keeps the cost off the combats this is not for — measured
## at [i]docs/ROADMAP.md[/i]'s cost table.
##
## AND IT IS ALSO THE ONLY QUESTION IT EVER ASKED (2026-09-10, [member
## AiProfile.crack_back_margin]). An exact gate on LOSING THE GAME never
## asks whether the swing costs us eight life for one point of damage,
## which is a bad attack at twenty life as much as at nine. The search has
## priced life since it was built ([method CombatSearch._fdv]), so the
## knob is the gate and nothing else: it lowers the bar by its own number
## of life points and lets the same search answer the same way. Zero is
## the gate exactly as it stood, which is the null; the Wizard carries
## [member AiProfile.chump_threshold]'s 6, so the two sides of the table
## agree about what "close to dead" means.
func _search_hold_back(game: MtgGame, candidates: Array[CardInstance],
		chosen: Array, defender: int) -> Array:
	return _search_hold_back_with(game, candidates, chosen, defender, null)


## [method _search_hold_back] with the declaration's pair table [param memo]
## ([method _dies_memo]; null: none).
func _search_hold_back_with(game: MtgGame, candidates: Array[CardInstance],
		chosen: Array, defender: int, memo: Variant) -> Array:
	if profile.combat_search_nodes <= 0:
		return chosen        # a capability the bottom of the ladder does not have
	if chosen.is_empty():
		return chosen
	# THEIR BREATHS ON THEIR TURN (campaign 2026-12-11, fplay P4): what their
	# pumpers add once every land of theirs has untapped ({} with the knob off).
	var breaths := _crack_back_breaths(game, game.players[defender].battlefield)
	var reach := 0
	for inst in game.players[defender].battlefield:
		if inst.is_creature() and not inst.has_keyword(Mtg.Keyword.DEFENDER) \
				and not (profile.forecasts_tactics
					and MIRAGE_TACTICS.phases_out_before_attacking(inst)):
			reach += maxi(inst.cur_power, 0) + int(breaths.get(inst.id, 0))
	# Their phased-out creatures swing too: back at their untap step
	# (Pack 8, forecasts_tactics).
	var returning: Array[CardInstance] = []
	if profile.forecasts_tactics:
		returning = MIRAGE_TACTICS.returning_creatures(game, defender)
		for inst in returning:
			if not inst.has_keyword(Mtg.Keyword.DEFENDER):
				reach += maxi(inst.cur_power, 0)
	# ...OR ONE THAT TAKES SOMETHING WITH A HIT (issue #58, [member
	# AiProfile.counts_hits]): a 1/1 that costs us a land a turn is worth a
	# body at home at any life, when that body's attack is worth less.
	if reach < game.players[pid].life - profile.crack_back_margin \
			and not _their_hits_take(game, defender):
		return chosen
	var mine: Array[CardInstance] = []
	for inst in game.players[pid].battlefield:
		if inst.is_creature() and not inst.tapped:
			mine.append(inst)   # tapped bodies neither attack now nor block later
	var theirs: Array[CardInstance] = []
	for inst in game.players[defender].battlefield:
		if inst.is_creature():
			theirs.append(inst)   # ALL of them: they untap before they swing
	theirs.append_array(returning)   # no blockers now, attackers then
	if mine.is_empty() or theirs.is_empty() \
			or mine.size() > 24 or theirs.size() > 24:
		return chosen        # the move mask is a 64-bit int; keep it honest
	var search := _build_combat_model_with(game, mine, theirs, candidates, defender, memo)
	search.budget = profile.combat_search_nodes
	if profile.breaths_in_crack_back:
		for j in theirs.size():
			search.d_pow[j] += int(breaths.get(theirs[j].id, 0))
		search.no_block_line = true
		for inst in candidates:
			if chosen.has(inst.id) and inst.cur_must_be_blocked:
				search.no_block_line = false   # a Lure: there is no unblocked line
	var cohort_mask := 0
	for i in mine.size():
		if chosen.has(mine[i].id):
			cohort_mask |= 1 << i
	var mask := search.best_attack(cohort_mask)
	if mask == cohort_mask:
		return chosen
	var out: Array = []
	for i in mine.size():
		if (mask & (1 << i)) != 0:
			out.append(mine[i].id)
	return out


## Has [param defender] a creature that could attack us next turn and take
## more than life with a hit (hit_reads.gd)?
func _their_hits_take(game: MtgGame, defender: int) -> bool:
	if not profile.counts_hits:
		return false
	for inst in game.players[defender].battlefield:
		if inst.is_creature() and HIT_READS.worth(game, self, inst, pid) > 0.0 \
				and _could_attack_next_turn(game, inst):
			return true
	return false


## THEIR BREATHS ON THEIR TURN (campaign 2026-12-11, fplay P4;
## [member AiProfile.breaths_in_crack_back]), `{instance id: power}` for the
## creatures of [param theirs] that pump themselves for mana: the power each
## can add when it swings back, with every mana source of theirs untapped
## (they untap first) and the activations their colours pay for split among
## their pumpers, as [method _pump_reach] splits one pool. Read under the
## journal and put back; their hand is not read. [method _pump_reach] reads
## the mana open NOW, for the fight in front of us — this is the next turn's.
func _crack_back_breaths(game: MtgGame, theirs: Array) -> Dictionary:
	var out := {}
	if not profile.breaths_in_crack_back:
		return out
	var rows: Array = []
	for inst: CardInstance in theirs:
		if not inst.is_creature() or inst.controller_id == pid or inst.phased_out \
				or (inst.cur_activated_abilities.is_empty() and inst.attachments.is_empty()):
			continue
		var best := _cheapest_pump_of(game, inst)
		if not best.is_empty() and Vector2i(best["bonus"]).x > 0:
			rows.append([inst, best])
	if rows.is_empty():
		return out
	var who: int = (rows[0][0] as CardInstance).controller_id
	var nested := game.undo_log != null
	var mark := game.make_mark()
	for perm in game.players[who].battlefield:
		if perm.tapped:
			game._rec(perm, &"tapped")
			perm.tapped = false
		if perm.summoning_sick:
			game._rec(perm, &"summoning_sick")
			perm.summoning_sick = false
	var src := ManaPlanner.sources(game, who, {}, true, pid)
	for row in rows:
		var inst: CardInstance = row[0]
		var best: Dictionary = row[1]
		var source: CardInstance = best["source"]
		var ability: ActivatedAbility = source.cur_activated_abilities[int(best["index"])]
		var surcharge := _ability_extra(game, who, source, ability)
		var payable := 0
		var total: ManaCost = ability.cost
		while payable < 20 and not ManaPlanner.plan_from(src, total,
				surcharge * (payable + 1)).is_empty():
			payable += 1
			total = _combined_cost(total, ability.cost)
		var times := payable / rows.size()
		if ability.max_per_turn > 0:
			times = mini(times, ability.max_per_turn)
		if times > 0:
			out[inst.id] = Vector2i(best["bonus"]).x * times
	game.unmake_to(mark)
	if not nested:
		game.end_search()
	return out


## Fill a [CombatSearch] from the engine's OWN predicates — nothing here
## is a second rules model. Every block legality is
## [method CombatState.block_illegality] and every kill is
## [method _dies_to], the two the rest of this file's combat maths already
## share, precomputed into matrices so the tree can index them instead of
## re-asking the engine at every node.
##
## The one place a predicate is decomposed rather than called:
## [method CombatState.attack_illegality] refuses a TAPPED or
## SUMMONING-SICK creature, and by their turn neither is true any more, so
## [member CombatSearch.d_can_attack] asks only its durable half —
## Defender, "can't attack", and the "unless the defending player controls
## a ..." rider. Over-including there is the SAFE direction for a
## defensive read.
func _build_combat_model(game: MtgGame, mine: Array[CardInstance],
		theirs: Array[CardInstance], candidates: Array[CardInstance],
		defender: int) -> CombatSearch:
	return _build_combat_model_with(game, mine, theirs, candidates, defender, null)


## [method _build_combat_model] reading its kills through [param memo], a
## pair table of [method _dies_memo] (null: none) that the caller keeps
## for one unchanged board. [param values] false leaves every
## [member CombatSearch.a_val] and [member CombatSearch.d_val] at 0.0, for a
## caller that overwrites them ([method _study_responses]; sai-1: each is a
## forecast for a lord, [method AiContextValue.of]).
func _build_combat_model_with(game: MtgGame, mine: Array[CardInstance],
		theirs: Array[CardInstance], candidates: Array[CardInstance],
		defender: int, memo: Variant, values := true) -> CombatSearch:
	var search := CombatSearch.new()
	var n := mine.size()
	var m := theirs.size()
	search.my_life = game.players[pid].life
	search.their_life = game.players[defender].life
	search.a_pow.resize(n)
	search.a_val.resize(n)
	search.a_id.resize(n)
	search.a_can_attack.resize(n)
	search.a_forced.resize(n)
	search.a_free.resize(n)
	search.a_vigilant.resize(n)
	search.a_trample.resize(n)
	search.a_bypass.resize(n)
	search.a_soak.resize(n)
	search.a_first.resize(n)
	search.a_immune.resize(n)
	search.a_regen.resize(n)
	search.a_rampage.resize(n)
	search.a_flanking.resize(n)
	for i in n:
		var inst := mine[i]
		search.a_pow[i] = maxi(inst.cur_power, 0)
		search.a_val[i] = AiContextValue.of(game, inst, profile) if values else 0.0
		search.a_id[i] = inst.id
		search.a_can_attack[i] = 1 if candidates.has(inst) else 0
		search.a_forced[i] = 1 if (candidates.has(inst) and _conscripted(game, inst)) else 0
		# THE FACTORY ANIMATED FOR NOTHING (2026-09-08,
		# [member AiProfile.animates_to_attack]): a body that is a creature
		# only until end of turn is a land again before they swing, so it
		# is no blocker on their turn and holding it home buys nothing.
		# The ply-4 read used to count it, and kept an animated Factory
		# home to block with a body that would not be there.
		search.a_free[i] = 0 if (profile.animates_to_attack
			and _creature_until_end_of_turn(game, inst)) else 1
		# GONE AT END OF TURN ANYWAY (player report 2026-11-26,
		# combat_reads.gd): no blocker on their turn, and — sacrificed —
		# worth nothing to lose.
		if profile.forecasts_tactics and COMBAT_READS.fleeting(game, inst) != COMBAT_READS.STAYS:
			search.a_free[i] = 0
			if values and COMBAT_READS.worthless_tomorrow(game, inst): search.a_val[i] = 0.0
		search.a_vigilant[i] = 1 if inst.has_keyword(Mtg.Keyword.VIGILANCE) else 0
		# Pack 10 E6 (reads_gaze): a trampler whose damage THEY divide
		# (Defensive Formation) spills nothing — they keep it on the gang.
		search.a_trample[i] = 1 if inst.has_keyword(Mtg.Keyword.TRAMPLE) \
			and not ((profile.reads_gaze or profile.reads_their_formations) and game.players[defender].assigns_attackers_damage) else 0
		search.a_bypass[i] = 1 if inst.cur_damage_as_unblocked or inst.cur_damage_as_unblocked_forced else 0
		search.a_soak[i] = maxi(inst.cur_toughness - inst.damage, 0)
		search.a_first[i] = 1 if inst.has_keyword(Mtg.Keyword.FIRST_STRIKE) else 0
		var a_shield := _shieldable(game, inst)
		search.a_immune[i] = 1 if (inst.cur_indestructible or a_shield) else 0
		search.a_regen[i] = 1 if (a_shield and not inst.cur_indestructible) else 0
		# RAMPAGE (CR 702.23, 2026-09-10, [member AiProfile.reads_gaze]):
		# zero unless the knob is on, so the model the null arm searches
		# is byte-identical to the one it always searched.
		search.a_rampage[i] = inst.cur_rampage if profile.reads_gaze else 0
		# FLANKING (CR 702.25, 2026-10-03, [member AiProfile.reads_gaze]):
		# the instance count, zero unless the knob is on — the model's own
		# resolution shrinks a blocker without it ([method
		# CombatSearch.resolve_block]), so the null arm is unmoved.
		search.a_flanking[i] = Flanking.instances(inst) if profile.reads_gaze else 0
		# GROWTH WHEN BLOCKED (Pack 9 bug pass, forecasts_tactics): zero
		# with the gate off and for every body not declared as an attacker.
		search.a_growth.append(_blocked_growth(game, inst))
		search.a_hit.append(HIT_READS.worth(game, self, inst, defender))
		search.a_tough.append(inst.cur_toughness)
		search.a_min_blockers.append(inst.cur_min_blockers)
		search.a_max_blockers.append(_blocker_cap(game, inst))
		search.a_blocks.append(_several_allowed(game, inst, game.active_player == pid))
	search.d_pow.resize(m)
	search.d_val.resize(m)
	search.d_free.resize(m)
	search.d_can_attack.resize(m)
	search.d_trample.resize(m)
	search.d_bypass.resize(m)
	search.d_soak.resize(m)
	search.d_first.resize(m)
	search.d_immune.resize(m)
	search.d_regen.resize(m)
	search.d_rampage.resize(m)
	search.d_flanking.resize(m)
	for j in m:
		var inst := theirs[j]
		search.d_pow[j] = maxi(inst.cur_power, 0)
		search.d_val[j] = AiContextValue.of(game, inst, profile) if values else 0.0
		if values and profile.forecasts_tactics and COMBAT_READS.worthless_tomorrow(game, inst):
			search.d_val[j] = 0.0   # killing it gains nothing: it is sacrificed anyway
		search.d_free[j] = 0 if (inst.tapped or inst.phased_out) else 1
		search.d_can_attack[j] = COMBAT_READS.swings_back(game, self, inst, 1 if _could_attack_next_turn(game, inst) else 0)   # who untaps under a flip or a lock (combat_reads.gd)
		search.d_trample[j] = 1 if inst.has_keyword(Mtg.Keyword.TRAMPLE) \
			and not ((profile.reads_gaze or profile.reads_formations) and game.players[pid].assigns_attackers_damage) else 0
		search.d_bypass[j] = 1 if inst.cur_damage_as_unblocked or inst.cur_damage_as_unblocked_forced else 0
		search.d_soak[j] = maxi(inst.cur_toughness - inst.damage, 0)
		# Their PAID first strike counts (campaign 2026-10-12 f-aiA, b5-5),
		# as it does in [method _dies_to], which fills we_kill below.
		search.d_first[j] = 1 if _strikes_first(game, inst) else 0
		var d_shield := _shieldable(game, inst)
		search.d_immune[j] = 1 if (inst.cur_indestructible or d_shield) else 0
		search.d_regen[j] = 1 if (d_shield and not inst.cur_indestructible) else 0
		search.d_rampage[j] = inst.cur_rampage if profile.reads_gaze else 0
		search.d_flanking[j] = Flanking.instances(inst) if profile.reads_gaze else 0
		search.d_growth.append(_blocked_growth(game, inst))
		search.d_hit.append(HIT_READS.worth(game, self, inst, pid))
		search.d_tough.append(inst.cur_toughness)
		search.d_min_blockers.append(inst.cur_min_blockers)
		search.d_max_blockers.append(_blocker_cap(game, inst))
		search.d_blocks.append(_several_allowed(game, inst, game.active_player != pid))
	var cells := n * m
	search.block_ours.resize(cells)
	search.block_theirs.resize(cells)
	search.we_kill.resize(cells)
	search.they_kill.resize(cells)
	search.hit_ours.resize(cells)
	search.hit_theirs.resize(cells)
	for i in n:
		for j in m:
			var cell := i * m + j
			search.block_ours[cell] = 1 if CombatState.block_illegality(
				game, theirs[j], mine[i], defender, true, pid) == "" else 0
			search.block_theirs[cell] = 1 if CombatState.block_illegality(
				game, mine[i], theirs[j], pid) == "" else 0
			search.we_kill[cell] = 1 if _dies_memo(game, memo, theirs[j], mine[i]) else 0
			search.they_kill[cell] = 1 if _dies_memo(game, memo, mine[i], theirs[j]) else 0
			# The GANG half (2026-09-05): the raw damage each side lands,
			# without the first-strike clause a gang has to decide per
			# assignment — see [method _damage_after_prevention].
			search.hit_ours[cell] = _damage_after_prevention(theirs[j], mine[i])
			search.hit_theirs[cell] = _damage_after_prevention(mine[i], theirs[j])
	# WHAT EACH FIGHT KILLS WHATEVER THE DAMAGE (campaign 2026-12-19,
	# hgaze, [member AiProfile.counts_the_gaze]; gaze_reads.gd): read into
	# every block the model resolves, a gang of one included. All zeros and
	# unread with the switch off, which is the model as it was.
	search.a_kills.resize(cells)
	search.a_kills.fill(0)
	search.d_kills.resize(cells)
	search.d_kills.fill(0)
	if profile.counts_the_gaze:
		search.set_kills(true)
		for i in n:
			for j in m:
				var cell := i * m + j
				search.a_kills[cell] = GAZE_READS.read(game, self, mine[i], theirs[j])
				search.d_kills[cell] = GAZE_READS.read(game, self, theirs[j], mine[i])
	search.dress(game, pid, defender, profile, mine, theirs)   # gang width, the 1997 board terms (combat_search.gd)
	FIGHT_SIZES.dress(game, self, search, mine, theirs)   # the sizes they fight at (fight_sizes.gd)
	if profile.forecasts_tactics and LIFE_FLOORS.holds(game, defender):
		search.their_floor = game.players[defender].min_life_from_damage   # life_floors.gd
	# Who divides a blocked attacker's damage: a Defensive Formation's side
	# (campaign 2026-12-18, formation_reads.gd, reads_formations / reads_their_formations).
	search.set_divides(FORMATION_READS.divides(game, self, pid),
		FORMATION_READS.divides(game, self, defender))
	search.seal()
	return search


## The most creatures that may block [param inst], 0 for no bound: its own
## "can't be blocked by more than N" and the table's cap (Caverns of
## Despair), the smaller of the two ([member CombatSearch.a_max_blockers]).
static func _blocker_cap(game: MtgGame, inst: CardInstance) -> int:
	var cap := inst.cur_max_blockers
	if game.max_blockers > 0 and (cap <= 0 or game.max_blockers < cap):
		cap = game.max_blockers
	return cap


## How many attackers [param inst] may block in the combat model (campaign
## 2026-12-10, [member AiProfile.reads_several_blocks]; [member
## CombatSearch.a_blocks]): [method MtgGame.blocks_allowed], -1 for any
## number — without this turn's grant when its blocks are a turn away
## ([param durable]: Mounted Archers' paid extra block ends with the turn).
## 1 with the switch off, and 1 for a body whose own damage comes back,
## which `MultiBlocks.extend` leaves to combat_reads.gd's reflection pricing.
func _several_allowed(game: MtgGame, inst: CardInstance, durable: bool) -> int:
	if not profile.reads_several_blocks or not COMBAT_READS.reflect_of(inst).is_empty():
		return 1
	var allowed := game.blocks_allowed(inst)
	if durable and inst.extra_blocks_this_turn != 0:
		allowed = -1 if inst.cur_extra_blocks < 0 else 1 + inst.cur_extra_blocks
	return allowed if allowed != 0 else 1


## The durable half of [method CombatState.attack_illegality]: could
## [param inst] attack [param defender] on its controller's next turn,
## once it has untapped and shed its summoning sickness and this turn's
## bans have expired? [param defender] is our own seat unless a caller
## says otherwise — the reading the crack-back model has always made of
## THEIR board — and [method _race_reach] passes the other seat to ask the
## same question of OURS (2026-09-10, [member AiProfile.reads_race]).
func _could_attack_next_turn(game: MtgGame, inst: CardInstance,
		defender := -1) -> bool:
	if not inst.is_creature():
		return false
	if inst.has_keyword(Mtg.Keyword.DEFENDER) or inst.cur_cant_attack:
		return false
	# A PHASER is gone before its controller's next combat (CR 702.26a,
	# Pack 8, forecasts_tactics) — the untap step phases it out first.
	if profile.forecasts_tactics and MIRAGE_TACTICS.phases_out_before_attacking(inst):
		return false
	if inst.face_down: return true
	var needs := inst.data.attack_needs_defender_land
	if needs != "" and not CombatState._controls_land_of_type(
			game, pid if defender < 0 else defender, needs):
		return false
	return true


## A clock of NEVER: what [method _race_clocks] answers for a side whose
## reach is zero. Large enough that the difference of two of them is still
## the honest 0 — neither side is killing anybody, so there is no race to
## read — and small enough to stay an int.
const RACE_NEVER := 99


## THE RACE'S OWN HORIZON (2026-09-10, [member AiProfile.reads_race]): the
## faster of the two clocks has to be this near before either of them is
## read at all. [constant PACE_HORIZON] is the same sentence about the
## LIBRARIES — a game that has not ended by then is not being decided by
## them — and this is it about the red zone.
##
## THE SUITE IS WHAT PUT IT HERE, and it is the difference between a race
## and a board. A first cut read the clocks whenever there were creatures
## on both sides, and on a 20-20 table two Grizzly Bears against one Hill
## Giant is five turns against seven — a saturating difference nobody will
## still be in by then. It refused a Rasputin Dreamweaver the 3/3 it was
## worth trading with, and (in the attack-side half these numbers went on
## to refuse) sent a bear into the Giant and walked a 1/2 Carrion Ants
## into a Grizzly Bears: three declarations this suite has pinned as right
## since the 2026-09-04 cohort audit, *"the fix is a CALCULATION, not a
## licence to swing"*. Four of somebody's turns is about a fifth of this
## pool's median duel (19 turns over the starter matrix); past that both
## boards will have been rebuilt before either clock runs out, and who is
## the beatdown is not yet a question the table is asking.
const RACE_HORIZON := 4


## THE REACH OF ONE SIDE (2026-09-10, [member AiProfile.reads_race]): the
## printed power [param seat] could put in the red zone against [param
## defender] once everything untaps, in damage per turn.
##
## It is the DURABLE reading on both sides of the table on purpose. A
## clock is a question about the turns ahead, so a body that is tapped
## right now still counts (it untaps before it swings) and a body that is
## summoning-sick this instant still counts (it is not next turn); what
## does NOT count is a Wall, a creature that cannot attack at all, and one
## whose printed rider the defender's lands do not satisfy. That is
## exactly [method _could_attack_next_turn], which the crack-back model
## has always asked of their board — asked here of ours as well. Its one
## consumer is [method _trade_margin].
func _race_reach(game: MtgGame, seat: int, defender: int) -> int:
	var reach := 0
	for inst in game.players[seat].battlefield:
		if _could_attack_next_turn(game, inst, defender):
			reach += maxi(inst.cur_power, 0)
	# ...and the creatures it phased out, which come back at its own untap
	# step before that combat (Pack 8, forecasts_tactics; public, CR 702.26).
	if profile.forecasts_tactics:
		for inst in MIRAGE_TACTICS.returning_creatures(game, seat):
			if _could_attack_next_turn(game, inst, defender):
				reach += maxi(inst.cur_power, 0)
	return reach


## THE TWO CLOCKS as `[our_clock, their_clock]`: the turns we need to take
## [param defender] from their life total to nothing, and the turns they
## need to do it to us. [constant RACE_NEVER] for a side with no reach.
func _race_clocks(game: MtgGame, defender: int) -> Vector2i:
	var ours := _race_reach(game, pid, defender)
	var theirs := _race_reach(game, defender, pid)
	var our_clock := RACE_NEVER if ours <= 0 else \
		ceili(float(maxi(game.players[defender].life, 0)) / float(ours))
	var their_clock := RACE_NEVER if theirs <= 0 else \
		ceili(float(maxi(game.players[pid].life, 0)) / float(theirs))
	return Vector2i(our_clock, their_clock)


## The profile's appetite for a bad exchange, in stat points. Aggression
## converts acceptable-loss into a threshold: 0.5 accepts even trades;
## higher accepts worse. Being ahead on board buys one more point — the
## Adaptive posture (mage-go's idea): press an advantage.
##
## AND THE RACE DOES NOT MOVE IT, WHICH IS A MEASUREMENT AND NOT AN
## OVERSIGHT (2026-09-10, [member AiProfile.reads_race]).
## `docs/forge/combat.md` P1 asks for exactly that — the bar a single body
## must clear moved by `clamp(their_clock - our_clock, -2, +2)` stat
## points, plus one for a clock they cannot block — and it was built here,
## with a floor at zero and a horizon on the clocks, and the Deck Lab
## refused it: over the eight starter matchups it moves most it turned
## 2,185 games and ended 42 of them in a win against 170 in a loss, with
## White Knights against Black-Red Raiders at -3.1 and Blue Skies against
## Mountain Artillery at -1.9. It is the third brake-or-licence on this
## one number to be measured and refused this month, and the second to
## move the deck it should have left alone. The clocks stayed for the
## BLOCK ladder, where the same reading measures a wash
## ([method _trade_margin]); `docs/ai-difficulty.md` §4 has the four arms.
func _combat_tolerance(game: MtgGame) -> float:
	var posture := 0.0
	if Evaluator.position_score(game, pid, profile) > 5.0:
		posture = 1.0
	return (profile.aggression - 0.5) * 6.0 + posture


## HOW MUCH A VOLUNTARY BLOCK TRADE MAY COST, on top of the attacker's own
## worth: rung 2 of [method _best_block_for] takes the trade when the body
## it spends is worth no more than `attacker_value + this`.
##
## 0.5 is the incumbent and the null, and it is the same number at twenty
## life as at four. Under [member AiProfile.reads_race] the race moves it,
## in the three states `docs/forge/combat.md` P1 writes rather than as a
## sliding scale: DEMAND A GAIN when their clock is more than a turn
## longer than ours — we are winning and the board we have is what wins
## it — and ALLOW A SMALL LOSS when ours is more than a turn longer than
## theirs, because a point of value is worth a turn of their clock when
## the clock is what is killing us. Inside a turn of each other nothing
## moves: two boards a turn apart at twenty life are not in a race, and a
## reading that saturated there refused a Rasputin Dreamweaver the 3/3 it
## was worth trading with.
##
## Forge says the same thing with `diff = life * 2 - 5`
## (`AiBlockController.java:1050`) — a voluntary trade must gain more the
## healthier you are — read as a race rather than as a life total, because
## twenty life in front of a board that kills in two is not health.
func _trade_margin(game: MtgGame) -> float:
	if not profile.reads_race:
		return 0.5
	var clocks := _race_clocks(game, game.opponent_of(pid))
	if mini(clocks.x, clocks.y) > RACE_HORIZON:
		return 0.5   # [constant RACE_HORIZON]: not a race yet
	if clocks.y > clocks.x + 1:
		return -0.5   # winning the race: the trade has to GAIN
	if clocks.x > clocks.y + 1:
		return 1.5    # losing it: a point of value buys a turn
	return 0.5


## Would attacking with [param inst] be sensible against these blockers,
## judged ON ITS OWN? [param bonus] is a pump in hand the attack may count
## on. This is the per-creature half of the decision; the group half —
## how many blockers there actually ARE — is [method _choose_attack_cohort].
func _attack_is_reasonable(game: MtgGame, inst: CardInstance,
		blockers: Array[CardInstance], defender: int, bonus := Vector2i.ZERO) -> bool:
	var risk := _attack_risk(game, inst, blockers, defender, bonus)
	if risk < 0.0:
		return true   # nothing they control can legally block it
	return risk <= _combat_tolerance(game)


## THE CLOCK. What [param dmg] points to the defender's FACE are worth in
## the stat points creatures are priced in. One point of life is one point
## ([constant Evaluator.W_LIFE]) — but the LAST points of life are the
## game, so the price rises with the share of their remaining total the
## hit takes away: 2 damage is worth 2.2 against 20 life and 4.0 against
## 4. Without a term like this the AI has no reason to attack with
## anything, ever: a 2/2 is worth four points and the two damage it deals
## would be worth two, so every attack it could be blocked for looks like
## a loss. That is exactly the passivity the owner reported.
const CLOCK_WEIGHT := 1.0


func _face_damage_value(game: MtgGame, dmg: int, defender: int) -> float:
	if defender != pid and profile.forecasts_tactics:
		dmg = game.damage_life_loss(defender, dmg)   # an Ali from Cairo of theirs (issue #44)
	if dmg <= 0:
		return 0.0
	var life := maxi(game.players[defender].life, 1)
	return float(dmg) * Evaluator.W_LIFE \
		* (1.0 + CLOCK_WEIGHT * float(dmg) / float(life))


## What the WHOLE declared attack [param group] is worth once the defender
## blocks it as well as it can: damage that lands (priced by [method
## _face_damage_value]) plus the blockers we kill, minus the attackers we
## lose. 0.0 is "not worth leaving home for".
##
## The defender is modelled the way a competent one plays: one blocker per
## attacker, each block taken in descending order of what it GAINS them —
## damage stopped, plus our creature when it dies, minus theirs when it
## does. Same one-blocker-per-attacker model `_damage_through_blocks`
## already uses for the lethal push, so the two agree; gang blocks and
## their combat tricks are outside it. A body of theirs that may block
## more than one attacker takes on more, as their declaration would
## ([method _several_in_cohort], [member AiProfile.reads_several_blocks]).
func _cohort_value(game: MtgGame, group: Array[CardInstance],
		blockers: Array[CardInstance], defender: int, memo: Variant = null) -> float:
	if profile.studies_combat:
		var result := _studied_exchange(game, group, blockers, defender)
		if not result.is_empty(): return float(result["value"])
	var spill_held: bool = FORMATION_READS.divides(game, self, defender)   # the defender's Formation (reads_formations / reads_their_formations)
	var pairs: Array = []
	for blocker in blockers:
		for attacker in group:
			if CombatState.block_illegality(game, blocker, attacker, defender, true, pid) != "":
				continue
			var soaked := attacker.cur_power
			if attacker.has_keyword(Mtg.Keyword.TRAMPLE) and not spill_held:
				soaked = mini(soaked, maxi(blocker.cur_toughness - blocker.damage, 0))
			var gain := _face_damage_value(game, soaked, defender)
			if soaked >= attacker.cur_power:
				gain += HIT_READS.worth(game, self, attacker, defender)
			# THEIR PUMPS ARE PUBLIC (2026-09-10, [member
			# AiProfile.reads_pumps]): the GROUP half of what [method
			# _attack_risk] asks per creature, and it has to be paid here
			# too or the cohort re-adds the body the per-creature filter
			# refused — the same place [member AiProfile.reads_gaze]'s
			# executioner had to be paid.
			if _dies_memo(game, memo, attacker, blocker, Vector2i.ZERO,
					_reach_memo(game, memo, blocker)):
				gain += Evaluator.permanent_value(attacker, profile)
			if _dies_memo(game, memo, blocker, attacker):
				gain -= Evaluator.permanent_value(blocker, profile)
			if gain <= 0.0:
				continue   # they would rather take the hit
			pairs.append({"gain": gain, "blocker": blocker, "attacker": attacker})
	pairs.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["gain"]) > float(y["gain"]))
	var blocked: Dictionary = {}
	var spent: Dictionary = {}
	for pair in pairs:
		var blocker: CardInstance = pair["blocker"]
		var attacker: CardInstance = pair["attacker"]
		if spent.has(blocker.id) or blocked.has(attacker.id):
			continue
		spent[blocker.id] = true
		blocked[attacker.id] = blocker
	# ONE BODY ON SEVERAL (campaign 2026-12-10, reads_several_blocks): a
	# body of theirs that may block more than one of ours takes on more.
	var extra := _several_in_cohort(game, group, blockers, blocked, defender)
	var covered: Dictionary = extra[0]
	var value: float = extra[1]
	var through: int = extra[2]
	for attacker in group:
		# TAPPING INTO AN EXECUTION (2026-09-10, [member
		# AiProfile.reads_gaze]). [method _attack_risk] is the per-creature
		# half of the decision and this is the GROUP half, so the loss has
		# to be paid here too or a flier no blocker can stop is sent for
		# its face damage and dies at the declaration — reproduced that
		# day, a Hypnotic Specter in the graveyard with their life still
		# twenty. The {T} answers before the damage step, so the body
		# lands nothing and trades with nobody: it is subtracted and the
		# loop moves on.
		if profile.reads_gaze and _taps_into_execution(game, attacker, defender):
			value -= Evaluator.permanent_value(attacker, profile)
			continue
		if covered.has(attacker.id):
			continue
		if not blocked.has(attacker.id):
			through += attacker.cur_power
			value += HIT_READS.worth(game, self, attacker, defender)
			continue
		var blocker: CardInstance = blocked[attacker.id]
		if attacker.has_keyword(Mtg.Keyword.TRAMPLE) and not spill_held:
			through += maxi(
				attacker.cur_power - maxi(blocker.cur_toughness - blocker.damage, 0), 0)
		if _dies_memo(game, memo, attacker, blocker, Vector2i.ZERO,
				_reach_memo(game, memo, blocker)):
			value -= Evaluator.permanent_value(attacker, profile)
		if _dies_memo(game, memo, blocker, attacker):
			value += Evaluator.permanent_value(blocker, profile)
	return value + _face_damage_value(game, through, defender)


## [method _cohort_value]'s extra blocks (campaign 2026-12-10, [member
## AiProfile.reads_several_blocks]): their bodies that may block more than
## one of [param group] take on further attackers over the pairing [param
## blocked], as `MultiBlocks.forecast` chooses them, and each such body is
## priced as one body on several (`MultiBlocks.fight_of`). Returns
## `[covered attacker ids, value, damage through]` — `[{}, 0.0, 0]` with
## the switch off or no such body.
func _several_in_cohort(game: MtgGame, group: Array[CardInstance],
		blockers: Array[CardInstance], blocked: Dictionary, defender: int) -> Array:
	var covered := {}
	var value := 0.0
	var through := 0
	if not profile.reads_several_blocks or group.size() < 2:
		return [covered, value, through]
	var live: Array[CardInstance] = []
	for attacker in group:
		if not (profile.reads_gaze and _taps_into_execution(game, attacker, defender)):
			live.append(attacker)   # an executed attacker is priced on its own
	var multi = load("res://engine/ai/multi_blocks.gd")
	var several: Dictionary = multi.forecast(game, self, defender, live, blockers, blocked)
	for id in several:
		var body := game.find_instance(int(id))
		var targets: Array[CardInstance] = several[id]
		for attacker in targets:
			covered[attacker.id] = true
		var fight: Dictionary = multi.fight_of(game, self, body, targets)
		for attacker in fight["killed"]:
			value -= Evaluator.permanent_value(attacker, profile)
		if bool(fight["dies"]):
			value += Evaluator.permanent_value(body, profile)
		through += int(fight["through"])
	return [covered, value, through]


## THE LAND TAX (2026-10-03; Flooded Woodlands, Reclamation —
## [member CardInstance.cur_attack_land_sacrifices]): the [method
## _own_value] of every land we hold, cheapest first — what the taxed
## attackers are charged in turn, one land per sacrifice, by [method
## _choose_attack_cohort].
func _land_prices(game: MtgGame) -> Array[float]:
	var prices: Array[float] = []
	for perm in game.players[pid].battlefield:
		if perm.is_land():
			prices.append(_own_value(game, perm))
	prices.sort()
	return prices


## [param ids] cut down to what our lands can pay for (2026-10-03): a
## declaration whose land sacrifices outnumber our lands is refused WHOLE
## by the engine, so taxed attackers are kept — conscripts first, then the
## most valuable — while the lands last; untaxed ones always stay.
## Unchanged when nothing is taxed or the lands suffice.
func _trim_attackers_to_lands(game: MtgGame, ids: Array) -> Array:
	ids = _trim_attackers_to_sacrifices(game, ids)
	var lands := 0
	for perm in game.players[pid].battlefield:
		if perm.is_land():
			lands += 1
	var need := 0
	var taxed: Array[CardInstance] = []
	var keep: Array = []
	for id in ids:
		var inst := game.find_instance(id)
		if inst == null:
			continue
		if inst.cur_attack_land_sacrifices > 0:
			need += inst.cur_attack_land_sacrifices
			taxed.append(inst)
		else:
			keep.append(id)
	if need <= lands:
		return ids
	taxed.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var ca := _conscripted(game, a)
		if ca != _conscripted(game, b):
			return ca
		return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
	var left := lands
	for inst in taxed:
		if inst.cur_attack_land_sacrifices <= left:
			left -= inst.cur_attack_land_sacrifices
			keep.append(inst.id)
	return keep


## [param ids] without the attackers whose named sacrifices can't all be
## made together (GitHub issue #53: two Leviathans, three Islands), for the
## same reason: the most valuable stay. Unchanged where they can.
func _trim_attackers_to_sacrifices(game: MtgGame, ids: Array) -> Array:
	var bodies: Array = ids.map(func(id: Variant) -> CardInstance: return game.find_instance(int(id))) \
		.filter(func(inst: CardInstance) -> bool: return inst != null)
	if game.attack_sacrifices_fit(pid, bodies):
		return ids
	bodies.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var ca := _conscripted(game, a)
		if ca != _conscripted(game, b):
			return ca
		return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
	var sent: Array = []
	for inst: CardInstance in bodies:
		if game.attack_sacrifices_fit(pid, sent + [inst]):
			sent.append(inst)
	return ids.filter(func(id: Variant) -> bool:
		return sent.any(func(inst: CardInstance) -> bool: return inst.id == int(id)))


## WHICH of [param candidates] to send, judged as a GROUP.
##
## THE BUG THIS FIXES (owner's playtest, 2026-09-04 — "it does not
## calculate when to attack; I have no defence"). Selection used to ask
## each creature on its own: "can anything over there block you and win?"
## Four 2/2s facing one 3/3 each heard yes, so all four stayed home —
## though that 3/3 eats exactly ONE of them and the other six damage is
## free. The number of blockers never entered the sum, so one Hill Giant
## blanked an arbitrarily large team, and an empty-handed defender behind
## a single body was never pressed.
##
## The shape: keep every attack the per-creature filter already likes —
## that read is sound and the difficulty ladder is calibrated on it —
## then offer it the bodies it rejected, cheapest risk first, and keep the
## longest prefix whose WHOLE-GROUP exchange ([method _cohort_value]) is
## worth making. Adding only ever widens the attack, so no attack this AI
## used to make is lost, and [method _combat_tolerance] stays the one
## difficulty knob: it is the slack a marginal extra body is allowed.
func _choose_attack_cohort(game: MtgGame, candidates: Array[CardInstance],
		blockers: Array[CardInstance], defender: int) -> Array:
	return _choose_attack_cohort_with(game, candidates, blockers, defender,
		{"dies": {}, "reach": {}})


## [method _choose_attack_cohort] filling the caller's pair table
## [param memo] ([method _dies_memo]) for one unchanged board.
func _choose_attack_cohort_with(game: MtgGame, candidates: Array[CardInstance],
		blockers: Array[CardInstance], defender: int, memo: Dictionary) -> Array:
	var tolerance := _combat_tolerance(game)
	var risk: Dictionary = {}
	var base: Array[CardInstance] = []
	var spare: Array[CardInstance] = []
	var taxed: Array[CardInstance] = []
	for inst in candidates:
		if inst.cur_power <= 0:
			continue   # must-attackers are conscripted by the caller
		# A body whose attack costs a LAND (2026-10-03) is offered last,
		# on its own terms — see the end of this function.
		if inst.cur_attack_land_sacrifices > 0:
			taxed.append(inst)
			continue
		var r := _attack_risk(game, inst, blockers, defender, Vector2i.ZERO, memo)
		risk[inst.id] = r
		if r < 0.0 or r <= tolerance:
			base.append(inst)
		else:
			spare.append(inst)
	var ids: Array = []
	for inst in base:
		ids.append(inst.id)
	if spare.is_empty():
		return _add_taxed_attackers(game, ids, base, taxed, blockers, defender, memo)
	# Cheapest risk first, hardest hitter breaking the tie: the defender
	# spends its blocks on the WORST of what we send, so the group grows
	# in the order the risk grows.
	spare.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var ra: float = risk[a.id]
		var rb: float = risk[b.id]
		if not is_equal_approx(ra, rb):
			return ra < rb
		return a.cur_power > b.cur_power)
	var group: Array[CardInstance] = base.duplicate()
	var best_score := _cohort_value(game, group, blockers, defender, memo)
	var slack := maxf(tolerance, 0.0)
	var best_len := 0
	for i in spare.size():
		group.append(spare[i])
		var score := _cohort_value(game, group, blockers, defender, memo)
		# Not a break: the reward is super-linear in the damage that
		# lands, so a group can be worth less at three bodies than at
		# five. Every prefix is priced and the best one wins.
		if score > best_score - slack:
			best_score = maxf(best_score, score)
			best_len = i + 1
	var chosen: Array[CardInstance] = base.duplicate()
	for i in best_len:
		ids.append(spare[i].id)
		chosen.append(spare[i])
	return _add_taxed_attackers(game, ids, chosen, taxed, blockers, defender, memo)


## THE LAND TAX, PAID ONE BODY AT A TIME (2026-10-03). The declaration
## read only [method _attack_costs_payable], which does not see a land
## sacrifice, so three Grizzly Bears under a Flooded Woodlands attacked
## and three of four Forests went with them — or, with fewer lands than
## bodies, the engine refused the declaration whole and nothing attacked.
## Here each taxed body ([param taxed], the hardest hitter first) joins
## the chosen [param group] only when what it adds to the exchange
## ([method _cohort_value]) beats the lands it costs — the cheapest ones
## still unsold ([method _land_prices]) — with no slack: the tolerance
## [method _choose_attack_cohort] allows a doubtful body is a price on
## RISK, and a land is not a risk but a certainty.
func _add_taxed_attackers(game: MtgGame, ids: Array, group: Array[CardInstance],
		taxed: Array[CardInstance], blockers: Array[CardInstance], defender: int,
		memo: Variant = null) -> Array:
	if taxed.is_empty():
		return ids
	var prices := _land_prices(game)
	var sold := 0
	taxed.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		if a.cur_power != b.cur_power:
			return a.cur_power > b.cur_power
		return Evaluator.permanent_value(a, profile) > Evaluator.permanent_value(b, profile))
	var current: Array[CardInstance] = group.duplicate()
	var worth := _cohort_value(game, current, blockers, defender, memo)
	for inst in taxed:
		var need := inst.cur_attack_land_sacrifices
		if sold + need > prices.size():
			continue
		var price := 0.0
		for i in need:
			price += prices[sold + i]
		current.append(inst)
		var with_it := _cohort_value(game, current, blockers, defender, memo)
		if with_it - worth > price:
			worth = with_it
			sold += need
			ids.append(inst.id)
		else:
			current.pop_back()
	return ids


## THE PAIR TABLE OF ONE DECLARATION (finding 2026-12-01: 6 s for one
## [method _choose_attack_cohort] with twenty creatures a side). [method
## _cohort_value] prices every prefix of the spare bodies, and each prefix
## asked [method _dies_to] (about 1 ms a pair on such a board) and [method
## _pump_reach] again for every pair it had already asked. [param memo]
## is `{"dies": {}, "reach": {}}`, made by [method _choose_attack_cohort]
## for one unchanged board and dropped with it; null asks the predicate
## itself. The same answers, once each.
func _dies_memo(game: MtgGame, memo: Variant, victim: CardInstance, hitter: CardInstance,
		victim_bonus := Vector2i.ZERO, hitter_bonus := Vector2i.ZERO) -> bool:
	if memo == null:
		return _dies_to(game, victim, hitter, victim_bonus, hitter_bonus)
	var table: Dictionary = memo["dies"]
	var key := Vector4i(victim.id, hitter.id,
		(victim_bonus.x + 4096) * 8192 + victim_bonus.y + 4096,
		(hitter_bonus.x + 4096) * 8192 + hitter_bonus.y + 4096)
	var known: Variant = table.get(key)
	if known == null:
		known = _dies_to(game, victim, hitter, victim_bonus, hitter_bonus)
		table[key] = known
	return bool(known)


## [method _pump_reach] through [method _dies_memo]'s table.
func _reach_memo(game: MtgGame, memo: Variant, inst: CardInstance) -> Vector2i:
	if memo == null:
		return _pump_reach(game, inst)
	var table: Dictionary = memo["reach"]
	var known: Variant = table.get(inst.id)
	if known == null:
		known = _pump_reach(game, inst)
		table[inst.id] = known
	return known


## Block declaration: kill-and-survive first, value trades second, chump
## blocks when life is on the line, multi-block gangs when profitable.
func _declare_melee_blocks(game: MtgGame) -> String:
	var defender := game.opponent_of(game.active_player)
	var free: Array[CardInstance] = []
	for i in game.players[defender].battlefield:
		if i.is_creature() and not i.tapped: free.append(i)
	var proposed: Dictionary = load("res://engine/ai/ice_age_tactics.gd").melee_blocks(game, self)
	# This public-board helper adds forced assignments, not a strategic
	# defending plan; neither opposing private zone is inspected.
	var referee := AiPlayer.new(defender, profile)
	proposed = referee._conscript_blocks(game, proposed, free)
	proposed = referee._minimum_blockers(game, proposed, free)
	proposed = load("res://engine/core/combat_declaration.gd").repair_blocks(game, defender, proposed)
	var why := game.declare_blockers(pid, proposed)
	if why != "":
		proposed = referee._minimum_blockers(game, referee._conscript_blocks(game, {}, free), free)
		proposed = load("res://engine/core/combat_declaration.gd").repair_blocks(game, defender, proposed)
		why = game.declare_blockers(pid, proposed)
	if why != "": why = game.declare_blockers(pid, {})
	if why != "":
		# THE LADDER'S LAST RUNG (2026-10-03), as [method _declare_blocks]
		# and [method _declare_attacks] have it: a refused declaration
		# leaves the step open, and "" here left the duel standing still
		# with nobody to move it. Leave the GAME, not the step.
		push_error("Melee AI could not declare legal blocks: " + why)
		game.log_line("(AI has no legal block declaration: %s — concedes)" % why)
		game.concede(pid)
		return ""
	return "chose opposing blockers with Melee"

func _declare_blocks(game: MtgGame) -> String:
	var me := game.players[pid]
	var block_map := {}
	var used: Array[int] = []
	var free: Array[CardInstance] = []
	for inst in me.battlefield:
		if inst.is_creature() and not inst.tapped:
			free.append(inst)
	var attackers: Array[CardInstance] = []
	for id in game.combat.attackers:
		var a := game.find_instance(id)
		if a != null and a.zone == Mtg.Zone.BATTLEFIELD:
			attackers.append(a)
	# Biggest threats first — by the damage and by what each hit takes
	# besides (issue #58, hit_reads.gd).
	var threat := {}
	for a in attackers:
		threat[a.id] = float(a.cur_power) + HIT_READS.worth(game, self, a, pid)
	attackers.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return float(threat[a.id]) > float(threat[b.id]))
	# THE BLOCKER THAT PAYS FOR BLOCKING (campaign fix-ai-c, w6-7): planned
	# only when the block is what keeps us alive ([method _priced_blockers_out]);
	# the requirement repairs below still see every body.
	var plan_free := _priced_blockers_out(game, free, attackers)
	block_map = _block_choice_once_pumped(game, attackers, plan_free, used) \
		if COMBAT_READS.breathes(profile) else _block_choice(game, attackers, plan_free, used)   # or the plain breath (combat_reads.gd)
	block_map = URZA_CARDS.settle_companions(game, self, attackers, plan_free, block_map)   # Okk's companion (blocks_with_companions)
	block_map = NEGATOR_READS.settle_blocks(game, self, attackers, plan_free, block_map)   # their Negator's toll (reads_negators)
	var planned: Array = block_map.keys()   # who the passes below may drop (multi_blocks.gd)
	# Mistake injection: drop one assignment — never the one that keeps us
	# alive ([method _fumble_spares_block], campaign fix-ai-c).
	if block_map.size() > 0 and profile.mistake_chance > 0.0 \
			and game.rng.randf() < profile.mistake_chance:
		var fumbled: Variant = block_map.keys()[game.rng.randi_range(0, block_map.size() - 1)]
		if not _fumble_spares_block(game, block_map, fumbled):
			block_map.erase(fumbled)
	# REQUIREMENTS and RESTRICTIONS (CR 509.1c): the creatures the rules
	# order into a block go where they are ordered — every able body onto
	# a lured attacker, a Blaze of Glory conscript onto every attacker it
	# can reach — and a blocker cap (Caverns of Despair) trims the rest.
	# The engine refuses a declaration that breaks either, and before the
	# 2026-09-02 sweep a refusal fell back to NO blocks, which the same
	# requirement refused again: the declare-blockers step never ended.
	# THE LIFE A BLOCK COSTS (Pack 8, Heat Wave; reads_gaze): a taxed block
	# that stops less than it costs and kills nothing is not made.
	block_map = MIRAGE_TACTICS.price_block_tax(game, self, block_map)
	block_map = COMBAT_READS.reflect_blocks(game, self, attackers, block_map)   # no block whose own damage comes back lethal (combat_reads.gd)
	# ONE BODY ON TWO ATTACKERS (campaign 2026-12-09, blocks_several): never
	# a body one of the passes above took out of the plan.
	block_map = load("res://engine/ai/multi_blocks.gd").extend(game, self, attackers, plan_free,
		block_map, planned.filter(func(id: Variant) -> bool: return not block_map.has(id)))
	block_map = _conscript_blocks(game, block_map, free)
	block_map = _minimum_blockers(game, block_map, free)
	block_map = load("res://engine/core/combat_declaration.gd").repair_blocks(game, pid, block_map)
	# THE DECLARATION LADDER (see _declare_attacks): the plan, then the
	# requirements alone, then nothing, then — an AI/engine mismatch, a
	# bug worth hearing about — leave the game rather than freeze it.
	var err := game.declare_blockers(pid, block_map)
	if err != "":
		game.log_line("(AI block declaration refused: %s)" % err)
		block_map = _conscript_blocks(game, {}, free)
		block_map = _minimum_blockers(game, block_map, free)
		block_map = load("res://engine/core/combat_declaration.gd").repair_blocks(game, pid, block_map)
		err = game.declare_blockers(pid, block_map)
	if err != "":
		block_map = {}
		err = game.declare_blockers(pid, block_map)
	if err != "":
		push_error("AiPlayer: no legal block declaration for seat %d (%s)" % [pid, err])
		game.log_line("(AI has no legal block declaration: %s — concedes)" % err)
		game.concede(pid)
		return ""
	return "declared %d block(s)" % block_map.size()


## Repair a public-board plan for menace. Never submit an orphan blocker:
## add an unused legal partner where possible, otherwise leave it unblocked.
func _minimum_blockers(game: MtgGame, original: Dictionary, free: Array[CardInstance]) -> Dictionary:
	var out := original.duplicate(true)
	for id in game.combat.attackers:
		var attacker := game.find_instance(id)
		if attacker == null or attacker.cur_min_blockers <= 1:
			continue
		var assigned: Array[int] = []
		for blocker_id in out:
			var reach: Array = out[blocker_id] if out[blocker_id] is Array else [out[blocker_id]]
			if reach.has(id):
				assigned.append(blocker_id)
		if assigned.is_empty():
			continue
		for blocker in free:
			if assigned.size() >= attacker.cur_min_blockers:
				break
			if out.has(blocker.id) or (game.max_blockers > 0 and out.size() >= game.max_blockers):
				continue
			if CombatState.block_illegality(game, blocker, attacker, pid) == "":
				out[blocker.id] = [id]
				assigned.append(blocker.id)
		if assigned.size() < attacker.cur_min_blockers:
			for blocker_id in assigned:
				var reach: Array = out[blocker_id] if out[blocker_id] is Array else [out[blocker_id]]
				reach.erase(id)
				if reach.is_empty():
					out.erase(blocker_id)
				else:
					out[blocker_id] = reach
	return out


## THE BLOCK IS DECLARED AT PRINTED SIZE TOO (2026-09-09,
## [member AiProfile.pumps_to_attack], the second half of the knob).
##
## [method _attack_choice_once_pumped] fixed the ATTACK: a Carrion Ants
## with four Swamps untapped is judged a 4/5 and sent. The BLOCK read
## [member CardInstance.cur_power] and [member CardInstance.cur_toughness]
## and nothing else, all the way down the ladder — so the same swarm,
## with SIX Swamps open and a Craw Wurm coming at it, declared no block
## at all and took six to the face, when a 6/7 eats a 6/4 and walks away.
## Measured before this landed, at 20 life: `declared 0 block(s)`, life
## 20 → 14, six Swamps still untapped. Lower the life to 8 and it was
## worse in the other direction: the panic rung opened, the swarm went
## under the Wurm as a 0/1 chump, and [method _combat_self_pumps] then
## paid four Swamps to rescue a body that had been thrown away — the
## block it would have MADE as a 4/5 was never planned.
##
## The probe is the attack's, mirrored, and deliberately the same code:
## [method _reachable_pumps] over our untapped bodies, the bonuses hung
## on under the journal, the deterministic half of the declaration asked,
## the pumps unmade. Nothing is tapped here — [method _combat_self_pumps]
## buys the breaths one at a time once the blocks are declared, against
## the real board, and it buys them for exactly the reasons the ladder
## planned the block for (the pump wins the trade, or the pump saves the
## body).
##
## THE PANIC LINE MOVES WITH IT, and that is the point rather than a side
## effect. [method _damage_after_value_blocks] runs the same ladder, so
## inside the probe it reads the damage that lands once the blocks we can
## AFFORD have been made: the Wurm above stops being six points through
## and the chump rung never opens. Reading the panic at printed size
## while planning the blocks at reach size is the one combination that
## would be wrong — it would chump AND value-block with the same bodies,
## spending two for one. So both readings are taken inside the probe, on
## one board, which is what [method _block_choice] exists to guarantee.
##
## THE TRAMPLER'S OVERFLOW WAS THE ONE OVER-COUNT THIS LEFT STANDING, and
## it is closed (2026-09-09). The residue used to be counted with
## [member CardInstance.cur_toughness] as the probe made it, so a
## trampler's surplus was measured against a toughness the pilot only
## buys when the pump saves the body — it read the swing as LESS
## dangerous than it turned out to be, which is the direction that gets a
## pilot killed. [method _absorbed_by] now asks the recovery's own
## question of every blocker the trial plans, and the panic line and the
## chump rung's price both go through it.
func _block_choice_once_pumped(game: MtgGame, attackers: Array[CardInstance],
		free: Array[CardInstance], used: Array[int]) -> Dictionary:
	var shares := _pump_shares(game, free)
	_remember_pump_plan(game, shares)
	if shares.is_empty():
		return _block_choice(game, attackers, free, used)
	var owned := game.undo_log == null
	var mark := game.make_mark()
	for id in shares:
		var bonus: Vector2i = Vector2i(shares[id]["bonus"]) * int(shares[id]["count"])
		game.continuous.add_until_eot_pump(int(id), bonus.x, bonus.y)
	game.recalculate()
	var chosen := _block_choice(game, attackers, free, used, shares)
	game.unmake_to(mark)
	if owned:
		game.end_search()
	return chosen


## THE NEXT SWING (campaign 2026-12-08, [member
## AiProfile.minds_the_next_swing]): every creature of theirs that could
## attack us on their next turn, by instance id, with the power it would
## swing with — the line [method _block_choice] sets our life after this
## combat against.
##
## WHO: every creature they control — tapped ones untap first, and this
## turn's attackers count (the caller takes out the ones its blocks kill) —
## that [method _could_attack_next_turn] lets attack then, less a body a
## lock keeps tapped (combat_reads.gd `swings_back`); plus, with
## [member AiProfile.forecasts_tactics], the phased-out ones that come back
## at their untap step.
##
## WITH WHAT POWER: as it will be next turn, not as it is now. An
## until-end-of-turn shrink or pump on their creature — our own Sorceress
## Queen's 0/2, their Giant Growth — is gone by then, and so is everything
## else that ends before their next combat: this turn's cleanup, our untap
## and upkeep, theirs. Those are expired on the board under the search
## journal ([method MtgGame.make_mark]), the characteristics are derived
## again, the powers are read, and the board is unmade. A land animated
## until end of turn is no creature then, and is not counted; counters,
## auras and statics stay, as they will.
func _next_swing(game: MtgGame) -> Dictionary:
	var opponent := game.opponent_of(pid)
	var nested := game.undo_log != null
	var mark := game.make_mark()
	game.continuous.expire_until_eot()
	for seat in [pid, opponent]:
		game.continuous.expire_untap_of(seat)
		game.continuous.expire_upkeep_of(seat)
	game.recalculate()
	var out: Dictionary = {}
	for inst in game.players[opponent].battlefield:
		if _could_attack_next_turn(game, inst) \
				and COMBAT_READS.swings_back(game, self, inst, 1) != 0:
			out[inst.id] = maxi(inst.cur_power, 0)
	if profile.forecasts_tactics:
		for inst in MIRAGE_TACTICS.returning_creatures(game, opponent):
			if _could_attack_next_turn(game, inst):
				out[inst.id] = maxi(inst.cur_power, 0)
	game.unmake_to(mark)
	if not nested:
		game.end_search()
	return out


## The deterministic half of the block declaration, read off the board as
## it stands: the panic line, then the ladder.
##
## THE PANIC LINE, and it is asked of what actually LANDS: the ladder is
## run once with no desperation, and the residue decides both whether the
## chump rung opens at all and whether the swing is lethal, which is the
## one case that buys a body at any price.
func _block_choice_read(game: MtgGame, attackers: Array[CardInstance],
		free: Array[CardInstance], used: Array[int],
		shares: Dictionary = {}) -> Dictionary:
	if profile.studies_combat and used.is_empty() and not attackers.is_empty() \
			and _study_supported(game, free, attackers, game.opponent_of(pid)):
		var model := _build_combat_model(game, free, attackers, [], game.opponent_of(pid))
		for i in free.size(): model.a_free[i] = 1
		# THE BODY THEIR TABLE SWEEPS ANYWAY (AI campaign 2026-12-11, fread
		# R2, [member AiProfile.spends_their_mana]): lost on defence for
		# nothing (doomed_blocks.gd).
		if profile.spends_their_mana:
			for i in free.size():
				if DOOMED_BLOCKS.swept_anyway(game, self, free[i]): model.a_val[i] = 0.0
		var study := AiCombatStudy.new(model)
		study.ours_attacks = false
		study.counterattack = false
		study.chump_threshold = profile.chump_threshold
		if profile.minds_the_next_swing:
			# THE NEXT SWING (campaign 2026-12-08): each attacker's share
			# of it, and the rest of their table's ([method _next_swing]).
			var swing := _next_swing(game)
			study.threat_rest = 0
			for attacker in attackers:
				study.threat_pow.append(int(swing.get(attacker.id, 0)))
				swing.erase(attacker.id)
			for id in swing:
				study.threat_rest += int(swing[id])
		study.budget = maxi(1, profile.combat_search_nodes)
		study.responses = _study_responses(game, free, attackers, [], game.opponent_of(pid), model)
		var result := study.blocks((1 << attackers.size()) - 1)
		last_combat_nodes = study.nodes
		var mapping: Dictionary = {}
		for index in result["blocks"]:
			mapping[free[int(index)].id] = attackers[int(result["blocks"][index])].id
			used.append(free[int(index)].id)
		return mapping
	var me := game.players[pid]
	var trial: Dictionary = {}
	var through := _damage_after_value_blocks(game, attackers, free, shares, false, trial)
	# THE PUMPED HIT (fread R2, [member AiProfile.spends_their_mana]): an
	# unblocked attacker lands its breath too (doomed_blocks.gd).
	through += DOOMED_BLOCKS.unblocked_reach(game, self, attackers, trial)
	var desperate: bool = me.life - through <= profile.chump_threshold
	var lethal_swing := through >= me.life
	# THE NEXT SWING (campaign 2026-12-08, [member
	# AiProfile.minds_the_next_swing]): the life the value blocks leave us
	# at or below what their table could swing with next turn — the
	# attackers those blocks kill taken out of it — is desperate too, and
	# its chump is made at any price, as a lethal swing's is: "a chump or a
	# losing block that keeps life is then worth it".
	if profile.minds_the_next_swing and not lethal_swing:
		var swing := _next_swing(game)
		for attacker in attackers:
			var band: Array[CardInstance] = []
			for blocker_id in trial:
				if int(trial[blocker_id]) == attacker.id:
					var body := game.find_instance(int(blocker_id))
					if body != null:
						band.append(body)
			if not band.is_empty() and _band_kills(game, attacker, band):
				swing.erase(attacker.id)
		var threat := 0
		for id in swing:
			threat += int(swing[id])
		if me.life - through <= threat:
			desperate = true
			lethal_swing = true   # the chump rung's price is not asked
	return COMBAT_READS.hold_the_line(game, self, attackers, free,
		_plan_blocks(game, attackers, free, desperate, used, lethal_swing, shares),
		used, shares)   # a trampler's spill, when the swing is lethal


## [method _block_choice_read] as one scan of the board: each creature's
## pump reach is read once in it (sai-2, [member reads_once]).
func _block_choice(game: MtgGame, attackers: Array[CardInstance],
		free: Array[CardInstance], used: Array[int],
		shares: Dictionary = {}) -> Dictionary:
	var scope := _open_scope(_reach_scopes, game)
	var out := _block_choice_read(game, attackers, free, used, shares)
	_close_scope(_reach_scopes, scope)
	return out


## The block plan the tier ladder makes for these attackers: blocker id ->
## attacker id, with the blockers it spent appended to [param used].
##
## SAFE BLOCK, THEN FINISH IT (2026-09-10, [member
## AiProfile.reinforces_blocks]): the ladder is walked once per attacker
## and returns on the first rung that answers, so the finished plan is
## revisited ONCE — [method _reinforce_blocks] — before it is handed back.
## It can only ever ADD a body to an attacker the plan already blocked,
## never move one and never take one away, so every caller of this with
## the knob off gets the declaration it always got.
func _plan_blocks(game: MtgGame, attackers: Array[CardInstance],
		free: Array[CardInstance], desperate: bool,
		used: Array[int], lethal_swing := false,
		shares: Dictionary = {}) -> Dictionary:
	var block_map := {}
	for attacker in attackers:
		var choice := _best_block_for(game, attacker, free, used, desperate,
			lethal_swing, shares)
		for blocker_id in choice:
			block_map[blocker_id] = attacker.id
			used.append(blocker_id)
	_reinforce_blocks(game, attackers, block_map, free, used)
	return block_map


## THE SECOND PASS OVER A FINISHED BLOCK PLAN (2026-09-10, [member
## AiProfile.reinforces_blocks]; `docs/forge/combat.md` P4): an attacker
## met by a band that SURVIVES it and does not KILL it gets more bodies
## until it dies, or gets none at all.
##
## [method _best_block_for] is a ladder that returns on its first
## answering rung, and the free absorb (rung 1.5 — a wall soaks the hit at
## zero cost) sits ABOVE the value trade and the gang. So a Wall of Stone
## on the table blocks alone every time and the rungs below it are never
## reached, however many bodies are standing at home. Reproduced
## 2026-09-10 on two boards:
##
## [codeblock]
## their Serra Angel 4/4    ours: Wall of Swords 3/5, Wall of Swords 3/5
##     _plan_blocks -> ["Wall of Swords"] ; band kills it: false
##       + Wall of Swords -> kills it: true ; that body dies: false
##
## their Craw Wurm 6/4      ours: Wall of Stone 0/8, Water Elemental 5/4
##     _plan_blocks -> ["Wall of Stone"] ; band kills it: false
##       + Water Elemental -> kills it: true ; that body dies: true
## [/codeblock]
##
## The first of those is FREE — two walls that both live through a Serra
## Angel and together deal it exactly four.
##
## THE ORDER IS FORGE'S: safe bodies first, then one that dies to finish
## the job.
## [forge] after fai/AiBlockController.java:795-858
## (reinforceBlockersToKill) at b09a3d3f — with one thing tightened. Forge
## adds its safe blockers whether or not the attacker ends up dead;
## nothing is written into the plan here unless the band it builds
## actually kills, because a body added for nothing is a body exposed to a
## combat trick for nothing (P4's own named risk: a Giant Growth on the
## Wurm).
##
## THE PRICE IS WHAT THE PAIR PUTS AT RISK, and it is rung 3's rule
## (`price <= attacker_value * 1.5`) read off the bodies that actually
## DIE. The survivor the ladder already committed is not spent, so it is
## not charged — but it is re-asked at the size the gang MAKES the
## attacker, so a rampage that turns the pair into two corpses is charged
## for both (CR 702.23, [method _rampage_bonus]). Forge's own bound is
## kept on top of it: the body that dies must be worth strictly less than
## the attacker it kills. That is the same currency the crack-back
## search's own gang defence spends ([member CombatSearch.gang_defence],
## which values a gang as the attacker gained less the bodies lost), so
## the declaration this makes and the declaration that search predicts of
## us do not disagree.
##
## NEVER AGAINST A BODY THAT CANNOT DIE: indestructible, a regeneration
## shield their open mana reaches ([method _shieldable]), or a band that
## already finishes it by a printed line rather than by the arithmetic
## ([member AiProfile.reads_gaze]) — all three are asked before a single
## candidate is looked at.
func _reinforce_blocks(game: MtgGame, attackers: Array[CardInstance],
		block_map: Dictionary, free: Array[CardInstance],
		used: Array[int]) -> void:
	if not profile.reinforces_blocks:
		return
	for attacker in attackers:
		var band := _planned_band(game, block_map, attacker)
		if band.is_empty():
			continue
		if attacker.cur_indestructible or _shieldable(game, attacker):
			continue
		var spent := false
		var finished := _band_kills(game, attacker, band)
		var formation: bool = FORMATION_READS.ours(game, self)   # reads_formations
		for body in band:
			# The chump and the trade are not what this is for: a band that
			# has already paid a body is not the "safe block" Forge records.
			if not formation and _dies_to(game, body, attacker, Vector2i.ZERO,
					_rampage_vector(attacker, band.size(), game)):
				spent = true
			# THE GAZE finishes it without the arithmetic ever agreeing
			# (2026-09-10, [member AiProfile.reads_gaze]): our own Cockatrice
			# is a band that kills, and [method _band_kills] cannot see it.
			if _dies_to(game, attacker, body, _growth_vector(game, attacker, band.size())):
				finished = true
		if spent or finished:
			continue
		var legal := _reinforcements_for(game, attacker, free, used)
		if legal.is_empty():
			continue
		for body in _reinforcement_band(game, attacker, band, legal):
			block_map[body.id] = attacker.id
			used.append(body.id)


## The bodies [param block_map] puts in front of [param attacker], in
## battlefield order.
func _planned_band(game: MtgGame, block_map: Dictionary,
		attacker: CardInstance) -> Array[CardInstance]:
	var band: Array[CardInstance] = []
	for blocker_id in block_map:
		if int(block_map[blocker_id]) != attacker.id:
			continue
		var body := game.find_instance(int(blocker_id))
		if body != null and body.zone == Mtg.Zone.BATTLEFIELD:
			band.append(body)
	return band


## RAMPAGE as a [Vector2i] the damage predicates already read (CR 702.23):
## what [param attacker] is wearing once [param blockers] bodies are on
## it. Zero at every rung [member AiProfile.reads_gaze] is off at, and for
## every creature in this pool that does not print the keyword.
## [param game] adds the growth ([method _rampage_bonus]).
func _rampage_vector(attacker: CardInstance, blockers: int,
		game: MtgGame = null) -> Vector2i:
	var bonus := _rampage_bonus(attacker, blockers, game)
	return Vector2i(bonus, bonus)


## The still-free bodies that may legally be added to [param attacker]'s
## block, cheapest first (ties by instance id, so the choice is
## deterministic).
func _reinforcements_for(game: MtgGame, attacker: CardInstance,
		free: Array[CardInstance], used: Array[int]) -> Array[CardInstance]:
	var legal: Array[CardInstance] = []
	for inst in free:
		if used.has(inst.id):
			continue
		if CombatState.block_illegality(game, inst, attacker, pid) != "":
			continue
		legal.append(inst)
	legal.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var av := Evaluator.permanent_value(a, profile)
		var bv := Evaluator.permanent_value(b, profile)
		if absf(av - bv) > 1e-6:
			return av < bv
		return a.id < b.id)
	return legal


## The bodies to ADD to [param band] so that it finishes [param attacker],
## or an empty array when no set of them is worth it.
##
## Safe bodies first and free of charge — they live through the attacker
## at the size the gang makes it, so nothing is spent — and then, only if
## the safe ones fall short, ONE body that dies to close the kill exactly.
## That last one is what the price rule is for.
func _reinforcement_band(game: MtgGame, attacker: CardInstance,
		band: Array[CardInstance],
		legal: Array[CardInstance]) -> Array[CardInstance]:
	var trial: Array[CardInstance] = band.duplicate()
	var added: Array[CardInstance] = []
	var spare: Array[CardInstance] = []
	# OUR FORMATION (campaign 2026-12-18, reads_formations): a body is safe in
	# the band when our division of the whole band loses nobody, alone or not.
	if FORMATION_READS.ours(game, self):
		var worth := Evaluator.permanent_value(attacker, profile)
		var now := _reinforcement_price(game, attacker, band)   # what the band alone gives up
		for body in legal:
			if _damage_from(body, attacker) <= 0:
				continue
			trial.append(body)
			added.append(body)
			if _band_kills(game, attacker, trial):
				var price := _reinforcement_price(game, attacker, trial)
				return added if price <= now or price <= worth * 1.5 else []
			if trial.size() >= CombatSearch.GANG_LIMIT:
				break
		return []
	for body in legal:
		var grown := _rampage_vector(attacker, trial.size() + 1, game)
		if _dies_to(game, body, attacker, Vector2i.ZERO, grown) \
				or _damage_from(body, attacker) <= 0:
			spare.append(body)
			continue
		trial.append(body)
		added.append(body)
		if _band_kills(game, attacker, trial):
			return added
	# THE ONE THAT DIES TO FINISH IT. Forge's own clause: the body has to
	# CLOSE the kill (the band without it does not, the band with it does)
	# and be worth strictly less than the prize. The safe bodies gathered
	# above ride along only because this one finishes what they started.
	var attacker_value := Evaluator.permanent_value(attacker, profile)
	for body in spare:
		if Evaluator.permanent_value(body, profile) >= attacker_value:
			continue
		var closed: Array[CardInstance] = trial.duplicate()
		closed.append(body)
		if not _band_kills(game, attacker, closed):
			continue
		if _reinforcement_price(game, attacker, closed) > attacker_value * 1.5:
			continue
		added.append(body)
		return added
	return []


## What a block by [param band] on [param attacker] would COST us: the
## worth of every body of the band the attacker kills, asked at the size
## the gang makes it (CR 702.23). The rung 3 price rule is read against
## this, so a survivor is free and a rampage that kills the survivor too
## is charged for both bodies.
func _reinforcement_price(game: MtgGame, attacker: CardInstance,
		band: Array[CardInstance]) -> float:
	var grown := _rampage_vector(attacker, band.size(), game)
	if FORMATION_READS.ours(game, self):   # our division's loss (formation_reads.gd)
		return FORMATION_READS.gang_price(game, self, attacker, band, grown)
	var price := 0.0
	for body in band:
		if _dies_to(game, body, attacker, Vector2i.ZERO, grown):
			price += Evaluator.permanent_value(body, profile)
	return price


## THE PANIC LINE, asked of the damage that would ACTUALLY land: what
## gets through once every block worth making on its own has been made.
##
## The old reading was `life - <total power of every attacker>`, taken
## before a single block was planned, and the chump rung it opened had no
## price at all. Measured over 120 logged AI-vs-AI games, 49 of the 92
## bodies this AI threw away died in a combat it would have survived
## untouched — 31 of them with four life or more to spare — and one of
## them was a Hypnotic Specter put under an Ironroot Treefolk at 7 life to
## stop 3 damage.
##
## [member AiProfile.chump_threshold] keeps its meaning and its direction:
## the larger number still panics earlier, so the ladder is unchanged.
##
## A blocker with no toughness left to spend counts as no block here,
## which reads the swing as more dangerous than it is — the safe way to
## be wrong about a body that is about to die anyway.
func _damage_after_value_blocks(game: MtgGame, attackers: Array[CardInstance],
		free: Array[CardInstance], shares: Dictionary = {}, desperate := false,
		plan_out: Variant = null) -> int:
	var trial_used: Array[int] = []
	# The default is unchanged. A declared-combat rescue can explicitly
	# include the chumps the same pilot would use to avoid lethal damage.
	var trial := _plan_blocks(game, attackers, free, desperate, trial_used, desperate,
		shares)
	if plan_out is Dictionary:
		(plan_out as Dictionary).merge(trial)   # the plan itself, for a caller that reads it
	var through := 0
	for attacker in attackers:
		# The whole band first, because what each body of a gang absorbs
		# depends on whether the gang KILLS (2026-09-09, [method
		# _absorbed_by]) and not on what it could do alone.
		var band: Array[CardInstance] = []
		for blocker_id in trial:
			if int(trial[blocker_id]) != attacker.id:
				continue
			var blocker := game.find_instance(int(blocker_id))
			if blocker != null:
				band.append(blocker)
		var stopped := 0
		for blocker in band:
			stopped += _absorbed_by(game, blocker, attacker, shares, band)
		if stopped == 0:
			through += attacker.cur_power
		elif attacker.has_keyword(Mtg.Keyword.TRAMPLE) and not FORMATION_READS.ours(game, self):
			# RAMPAGE feeds the trampler too (2026-09-10): the surplus is
			# measured against the size the gang MAKES it, which is the
			# same direction the trampler's overflow was fixed in — under-
			# reading lethal is what gets a pilot killed.
			through += maxi(attacker.cur_power
				+ _rampage_bonus(attacker, band.size(), game) - stopped, 0)
	return through


## THE TRAMPLER'S OVERFLOW, PRICED AGAINST THE TOUGHNESS THE PILOT WILL
## ACTUALLY HAVE BOUGHT (2026-09-09, [member AiProfile.pumps_to_attack]).
## Lethal damage [param blocker] takes off [param attacker]'s assignment
## before the rest of it tramples through (CR 702.19b: the attacker must
## assign lethal damage to each blocker, and lethal damage is toughness
## less damage already marked).
##
## WHY IT IS NOT SIMPLY THE BLOCKER'S TOUGHNESS ANY MORE. The block
## declaration is made inside [method _block_choice_once_pumped], on a
## board where every one of our bodies is already wearing the WHOLE
## bonus its share of the open mana could reach — that is the point of
## the probe. [method _combat_self_pumps] then buys the breaths for real,
## one at a time, and it buys a TOUGHNESS bonus only when the bonus saves
## the body and a POWER bonus only when it wins the trade. So the two do
## not have to agree, and against a trampler that disagreement is damage
## to the face: measured on 2026-09-09, a Carrion Ants behind six Swamps
## and a Scathe Zombies ganging a Force of Nature read the swing as ZERO
## through (a 6/7 and a 2/2 stop eight) and took FIVE, because neither
## body kills an 8/8 on its own, so the recovery bought nothing at all
## and the swarm blocked at 0/1 with six Swamps still untapped. The panic
## line ([method _damage_after_value_blocks]) and the chump rung's price
## ([method _best_block_for]) were both reading it, and under-reading
## lethal is the dangerous direction: the pilot declines to chump and
## dies.
##
## THE READING, and it is the recovery's own ladder asked one step early:
##
##  * no share, or a share with no toughness in it — the body is what it
##    looks like;
##  * the probe's size SAVES it (its live toughness beats what is coming)
##    — the recovery buys exactly enough to save it, and a body that
##    lives absorbs the whole assignment anyway, so the probe's number is
##    the honest one;
##  * otherwise the body dies whatever it does, so the recovery buys only
##    the breaths that KILL what it is in front of — the fewest that do,
##    counted here the way [method _combat_self_pumps] counts them — and
##    nothing at all when nothing it can reach kills.
##
## AND THE KILL IS THE GANG'S (2026-09-09, the fourth pass). The one
## thing this reading left standing was that a body in a GANG was asked
## whether it kills the attacker ALONE — so two bodies that finish a
## trampler between them were each priced at no breath. It errs safe as a
## READING, but it was mirroring a recovery that was itself wrong: the
## block ladder declares a gang on the probe's sizes and
## [method _combat_self_pumps] then bought nothing for it. Both now ask
## [method _band_kills] — do these bodies TOGETHER finish it — and the
## breaths this routine counts are the breaths the recovery buys.
##
## [param band] is the bodies blocking [param attacker] alongside
## [param blocker] in the block being priced, and it comes from the
## caller because the block is still a PLAN here and the engine has not
## been told of it: [method _damage_after_value_blocks] has the trial map,
## and the chump rung of [method _best_block_for] is throwing one body, so
## it passes none and the reading is the alone one it always was. Inside
## the probe every mate is already wearing its whole share, so only the
## body under test carries a delta.
func _absorbed_by(game: MtgGame, blocker: CardInstance,
		attacker: CardInstance, shares: Dictionary,
		band: Array[CardInstance] = []) -> int:
	var live := maxi(blocker.cur_toughness - blocker.damage, 0)
	var share: Dictionary = shares.get(blocker.id, {})
	if share.is_empty():
		return live
	var bonus: Vector2i = share["bonus"]
	var count: int = share["count"]
	if bonus.y <= 0 or count <= 0:
		return live
	if live > _damage_from(attacker, blocker):
		return live
	var gang: Array[CardInstance] = []
	gang.assign(band)
	if gang.is_empty():
		gang.append(blocker)
	# The breaths are counted DOWN from the probe's size, because the
	# probe's size is what the board is wearing right now: a body asked
	# about at `bought` breaths is the one in front of us less the rest.
	for bought in count + 1:
		if _band_kills(game, attacker, gang,
				{blocker.id: bonus * (bought - count)}):
			return maxi(live - bonus.y * (count - bought), 0)
	return maxi(live - bonus.y * count, 0)


## [param block_map] with every block REQUIREMENT written in and the
## blocker cap applied — the declaration the engine will accept, or as
## near to one as the rules allow. Values stay a single attacker id where
## a creature blocks one attacker and become an Array where it blocks
## more, the two shapes [method MtgGame.declare_blockers] reads.
func _conscript_blocks(game: MtgGame, block_map: Dictionary,
		free: Array[CardInstance]) -> Dictionary:
	var out := block_map.duplicate()
	var lured: Array[CardInstance] = []
	for id in game.combat.attackers:
		var a := game.find_instance(id)
		if a != null and a.zone == Mtg.Zone.BATTLEFIELD and a.cur_must_be_blocked:
			lured.append(a)
	# "All creatures able to block it do so" (Lure): blocking some OTHER
	# attacker does not satisfy it, so a planned block makes way — unless
	# it is itself a lure, which the rules cannot ask a creature to leave.
	# A NARROWED Lure (Trumpeting Armodon's chosen creature, Magnetic Web's
	# magnet creatures) asks only the creatures it names
	# (CombatDeclaration.lure_binds — the engine's own answer).
	var declaration := load("res://engine/core/combat_declaration.gd")
	for lure in lured:
		for inst in free:
			if not bool(declaration.lure_binds(lure, inst)):
				continue
			if CombatState.block_illegality(game, inst, lure, pid) != "":
				continue
			_add_block(game, out, inst, lure.id, lured)
	# "It blocks each attacking creature this turn if able" (Blaze of
	# Glory): every attacker it may legally block, up to its allowance.
	for inst in free:
		if not inst.must_block_this_turn:
			continue
		for id in game.combat.attackers:
			var a := game.find_instance(id)
			if a == null or a.zone != Mtg.Zone.BATTLEFIELD \
					or CombatState.block_illegality(game, inst, a, pid) != "":
				continue
			_add_block(game, out, inst, a.id, [])
	# The cap is a RESTRICTION and beats every requirement (CR 509.1c /
	# 508.1d): the ordered blockers stay first, the planned ones fill up.
	var cap: int = game.max_blockers
	if cap > 0 and out.size() > cap:
		var keep := {}
		for blocker_id in out:
			if keep.size() >= cap:
				break
			var inst := game.find_instance(int(blocker_id))
			if inst != null and (inst.must_block_this_turn
					or bool(declaration.must_block(inst))
					or _blocks_a_lure(out[blocker_id], lured, inst)):
				keep[blocker_id] = out[blocker_id]
		for blocker_id in out:
			if keep.size() >= cap:
				break
			if not keep.has(blocker_id):
				keep[blocker_id] = out[blocker_id]
		out = keep
	return out


## Write [param blocker] blocking [param attacker_id] into [param map]. At
## the blocker's allowance ([method MtgGame.blocks_allowed]) a planned
## block against an attacker that is NOT in [param lured] makes way; one
## that is stays, and the new block is dropped instead.
func _add_block(game: MtgGame, map: Dictionary, blocker: CardInstance,
		attacker_id: int, lured: Array[CardInstance]) -> void:
	var against: Array = []
	var cur: Variant = map.get(blocker.id)
	if cur is Array:
		against = (cur as Array).duplicate()
	elif cur != null:
		against = [int(cur)]
	if against.has(attacker_id):
		return
	var allowed := game.blocks_allowed(blocker)
	while allowed >= 0 and against.size() >= allowed:
		var made_way := false
		for i in against.size():
			if not _blocks_a_lure(against[i], lured, blocker):
				against.remove_at(i)
				made_way = true
				break
		if not made_way:
			return
	against.append(attacker_id)
	map[blocker.id] = against[0] if against.size() == 1 else against


## Does a block map value ([param value]: one attacker id or an Array of
## them) include a lured attacker — one whose Lure binds [param blocker]
## when it is given (a narrowed Lure asks only the creatures it names,
## CombatDeclaration.lure_binds)?
static func _blocks_a_lure(value: Variant, lured: Array[CardInstance],
		blocker: CardInstance = null) -> bool:
	var ids: Array = value if value is Array else [int(value)]
	for a in lured:
		if ids.has(a.id) and (blocker == null
				or bool(load("res://engine/core/combat_declaration.gd").lure_binds(a, blocker))):
			return true
	return false


## Blocker ids (0, 1, or 2 of them) to throw at one attacker.
func _best_block_for(game: MtgGame, attacker: CardInstance,
		free: Array[CardInstance], used: Array[int], desperate: bool,
		lethal_swing := false, shares: Dictionary = {}) -> Array[int]:
	var legal: Array[CardInstance] = []
	for inst in free:
		if used.has(inst.id):
			continue
		if CombatState.block_illegality(game, inst, attacker, pid) == "":
			legal.append(inst)
	if legal.is_empty():
		return []
	var attacker_value := Evaluator.permanent_value(attacker, profile)
	if profile.forecasts_tactics and COMBAT_READS.worthless_tomorrow(game, attacker):
		attacker_value = 0.0   # sacrificed at end of turn anyway (combat_reads.gd)
	# WHAT ITS HIT WOULD TAKE BESIDES LIFE (issue #58, hit_reads.gd): worth
	# stopping at one power, and a better trade for the body that stops it.
	var takes: float = HIT_READS.worth(game, self, attacker, pid)
	attacker_value += takes
	# OUR DEFENSIVE FORMATION (campaign 2026-12-18, [member
	# AiProfile.reads_formations]; formation_reads.gd): we divide its damage,
	# so nothing tramples over our blockers and a gang loses what OUR
	# division gives up.
	var formation: bool = FORMATION_READS.ours(game, self)
	var tramples := attacker.has_keyword(Mtg.Keyword.TRAMPLE) and not formation
	# THE SIZE IT WILL BE ONCE BLOCKED (Pack 9 bug pass, 2026-10-06,
	# forecasts_tactics): Spined Sliver's +1/+1 per blocker counts from the
	# first, so every single-block rung asks about the grown body
	# ([method _blocked_growth]; zero for nearly every attacker).
	var grown := _growth_vector(game, attacker)
	# 1) Kill it and live — always take it. First strike and shields are
	#    in _dies_to: a 2/2 first striker kills the 2/2 that blocks it and
	#    lives; a regenerator of theirs is not "killed" by anything.
	for blocker in legal:
		if _dies_to(game, attacker, blocker, grown) \
				and not _dies_to(game, blocker, attacker, Vector2i.ZERO, grown):
			return [blocker.id]
	# 1.1) Our Formation's gang: two that kill it and that our division
	#      leaves both alive (formation_reads.gd, reads_formations).
	if formation:
		var safe: Array[int] = FORMATION_READS.safe_gang(game, self, attacker, legal)
		if not safe.is_empty():
			return safe
	# 1.5) Free absorb: a wall (or other no-attack body) that survives the
	#      hit soaks the damage at zero cost — what walls are FOR. Only
	#      defenders/zero-power bodies volunteer; real attackers stay free.
	for blocker in legal:
		if not tramples and not _dies_to(game, blocker, attacker, Vector2i.ZERO, grown) \
				and (blocker.has_keyword(Mtg.Keyword.DEFENDER) or blocker.cur_power == 0):
			return [blocker.id]
	# 1.6) A regenerator of ours with the shield mana open soaks it for the
	#      price of the shield — the Drudge Skeletons play (mage-go
	#      combat.go: a blocker that can regenerate blocks freely).
	for blocker in legal:
		if not tramples and blocker.controller_id == pid \
				and _damage_from(attacker, blocker, grown) >= blocker.cur_toughness - blocker.damage \
				and blocker.cur_toughness > _flank_pair(game, attacker, blocker).y \
				and _can_shield(game, blocker):
			# (No shield saves a body flanking takes to 0 toughness — CR
			# 704.5f — so that one is not a free soak.)
			return [blocker.id]
	# 1.7) Safe block: the blocker lives through the hit and the hit was
	#      worth stopping (two or more, or we are in the red). Not for a
	#      trampler, whose surplus lands on us anyway.
	var breath := DOOMED_BLOCKS.face_reach(game, self, attacker)   # fread R2
	if attacker.cur_power >= 2 or desperate or takes > 0.0:
		for blocker in legal:
			if not tramples and not _dies_to(game, blocker, attacker, Vector2i.ZERO, grown):
				return [blocker.id]
	#      ...and (fread R2, [member AiProfile.spends_their_mana]) a hit the
	#      breath their open mana puts into our face unblocked makes worth
	#      stopping — a 0/1 Frozen Shade behind four Swamps is four — with a
	#      body that lives through the printed hit, priced as the chump is
	#      when their breath could kill it (doomed_blocks.gd).
	elif attacker.cur_power + breath >= 2 and not tramples:
		var spent: Array[int] = DOOMED_BLOCKS.breath_block(game, self, attacker, legal, breath, grown)
		if not spent.is_empty():
			return spent
	# 1.9) A blocker of ours gone at end of turn anyway blocks for nothing
	#      (combat_reads.gd `throwaway_block`; Waylay's Knights).
	if profile.forecasts_tactics:
		var thrown: Array[int] = COMBAT_READS.throwaway_block(game, self, attacker, legal)
		if not thrown.is_empty():
			return thrown
	# 1.95) ...and so does one their table sweeps whenever they like
	#      (fread R2, [member AiProfile.spends_their_mana]; doomed_blocks.gd).
	if profile.spends_their_mana:
		var doomed: Array[int] = DOOMED_BLOCKS.doomed_block(game, self, attacker, legal)
		if not doomed.is_empty():
			return doomed
	# 1.97) STRUCK DOWN FIRST (issue #50, 2026-12-31): first strikers that
	#      kill it between them before it strikes back lose nobody, and a
	#      regeneration shield does not change that — it leaves the combat
	#      (CR 701.15a). A White Knight blocked a Krakilin alone and died
	#      while the bigger one stood by.
	if profile.forecasts_tactics:
		var first: Array[int] = _first_strike_gang(game, attacker, legal)
		if not first.is_empty():
			return first
	# 2) Value trade: we both die, their creature was worth at least ours.
	var trade_margin := _trade_margin(game)
	for blocker in legal:
		if _dies_to(game, attacker, blocker, grown) \
				and Evaluator.permanent_value(blocker, profile) <= attacker_value + trade_margin:
			return [blocker.id]
	# 3) Gang up: two blockers whose combined damage kills it, if their
	#    combined worth isn't wildly above the prize.
	if not _shieldable(game, attacker) and not attacker.cur_indestructible:
		# THEIR PUMPS ARE PUBLIC (2026-09-10, [member
		# AiProfile.reads_pumps]): the gang rung asks its own kill
		# question rather than [method _dies_to]'s, so the body it prices
		# is the one their open mana can put in front of it.
		var grows := _pump_reach(game, attacker)
		for i in legal.size():
			for j in range(i + 1, legal.size()):
				# FLANKING ([method _flank_pair]): each flanked body lands
				# N less, or nothing once it is gone.
				var shrink_i := -_flank_pair(game, attacker, legal[i]).y
				var shrink_j := -_flank_pair(game, attacker, legal[j]).y
				# ...and a body that grows as it blocks lands more (fight_sizes.gd).
				if _damage_from(legal[i], attacker, Vector2i(shrink_i, shrink_i)
							+ FIGHT_SIZES.on_blocker(game, self, attacker, legal[i]), grows) \
						+ _damage_from(legal[j], attacker, Vector2i(shrink_j, shrink_j)
							+ FIGHT_SIZES.on_blocker(game, self, attacker, legal[j]), grows) \
						>= attacker.cur_toughness - attacker.damage \
							+ _rampage_bonus(attacker, 2, game) + grows.y \
							+ FIGHT_SIZES.on_attacker(game, self, attacker, [legal[i], legal[j]]).y:
					var price := Evaluator.permanent_value(legal[i], profile) \
						+ Evaluator.permanent_value(legal[j], profile)
					if formation:   # what our division gives up (formation_reads.gd)
						price = FORMATION_READS.gang_price(game, self, attacker, [legal[i], legal[j]],
							_rampage_vector(attacker, 2, game) + grows)
					var bound := attacker_value * 1.5
					# THE GAZE ON THE PAIR (campaign 2026-12-19, hgaze, [member
					# AiProfile.counts_the_gaze]; gaze_reads.gd): the half-again
					# allowance is for a gang that loses one body at most. A
					# Thicket Basilisk destroys both Bears whatever the damage,
					# so a pair its fight destroys a body of is priced at what it
					# certainly loses and bought only as a trade is (rung 2's
					# bound) — with our Formation too, its division's price.
					if profile.counts_the_gaze:
						var pair: Array[CardInstance] = [legal[i], legal[j]]
						var grown2 := _rampage_vector(attacker, 2, game) + grows
						var lost: float = GAZE_READS.gang_losses(game, self, attacker, pair, grown2)
						if lost >= 0.0:
							if not formation:
								price = lost
							bound = attacker_value + trade_margin
					if price <= bound or desperate:
						return [legal[i].id, legal[j].id]
	# 4) Chump: only when the race says so — throw the cheapest body, and
	#    (since the 2026-09-04 block audit) only when the life it buys is
	#    worth more than the body it spends. A chump that does not save
	#    the game is a trade of stat points for life points, and those
	#    have a shared price already: [method _face_damage_value], read
	#    from OUR side of the table. `lethal_swing` — the residue after
	#    the value blocks would finish us — buys anything at any price,
	#    because the alternative is losing.
	if desperate:
		var cheapest: CardInstance = legal[0]
		for blocker in legal:
			if Evaluator.permanent_value(blocker, profile) < Evaluator.permanent_value(cheapest, profile):
				cheapest = blocker
		if not lethal_swing:
			var stopped := attacker.cur_power + breath   # + its breath (fread R2)
			if tramples:
				stopped = mini(stopped,
					_absorbed_by(game, cheapest, attacker, shares))
			if _face_damage_value(game, stopped, pid) + (0.0 if tramples else takes) \
					< Evaluator.permanent_value(cheapest, profile):
				return []
		return [cheapest.id]
	return []


## The fewest of [param legal], up to [member AiProfile.gang_limit] and at
## least two, whose FIRST-STRIKE damage alone finishes [param attacker]
## (issue #50): the rung above asks it once no one body lives through the
## block. Empty when it strikes first too, cannot be destroyed, or would
## take a body with it whatever the damage (a gaze). The hardest blows
## first, so the rest stay free for the next attacker.
func _first_strike_gang(game: MtgGame, attacker: CardInstance,
		legal: Array[CardInstance]) -> Array[int]:
	var none: Array[int] = []
	if attacker.cur_indestructible or _strikes_first(game, attacker):
		return none
	var bodies: Array[CardInstance] = []
	var blows := {}
	for body in legal:
		var fight: Array = FIGHT_SIZES.pair(game, self, attacker, body)
		if not body.has_keyword(Mtg.Keyword.FIRST_STRIKE) \
				and (fight.is_empty() or fight[2].z <= 0):
			continue
		if not fight.is_empty() and fight[0].z > 0:
			return none   # blocked, it strikes first as well
		if game.blocker_sits_out(body) or _gaze_kills(game, attacker, body) \
				or (profile.counts_the_gaze and GAZE_READS.read(game, self, attacker, body) != 0):
			continue
		var shrink := -_flank_pair(game, attacker, body).y
		var bonus: Vector2i = Vector2i(shrink, shrink) \
			+ FIGHT_SIZES.on_blocker(game, self, attacker, body)
		if body.cur_toughness + bonus.y <= body.damage:
			continue
		var blow := _damage_after_prevention(body, attacker, bonus)
		if blow > 0:
			bodies.append(body)
			blows[body.id] = blow
	if bodies.size() < 2:
		return none
	bodies.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		if int(blows[a.id]) != int(blows[b.id]):
			return int(blows[a.id]) > int(blows[b.id])
		return a.id < b.id)
	var most := maxi(profile.gang_limit, 2)
	var cap := _blocker_cap(game, attacker)
	if cap > 0:
		most = mini(most, cap)
	var band: Array[CardInstance] = []
	var total := 0
	for body in bodies:
		if band.size() >= most:
			break
		band.append(body)
		total += int(blows[body.id])
		if band.size() < 2:
			continue
		var need: int = attacker.cur_toughness - attacker.damage + _pump_reach(game, attacker).y \
			+ _rampage_bonus(attacker, band.size(), game) \
			+ FIGHT_SIZES.on_attacker(game, self, attacker, band).y
		if total >= need:
			var ids: Array[int] = []
			for one in band:
				ids.append(one.id)
			return ids
	return none


# ============================================================ mana planning --

## Plan which sources to tap (and which ability index) to pay [param cost]
## with X = [param x_value]. Empty plan = unaffordable (a free cost returns
## an empty plan too — check _cost_is_free). Preference order: single-color
## sources before duals/any-color (save flexibility), plain producers
## before sacrifice ones (save the Lotus).
## Build a tap plan for [param cost]: [[permanent, ability_index], ...].
## Empty = the cost can't be covered right now.
##
## Reads LIVE mana abilities (cur_mana_abilities), because that is what
## MtgGame.tap_for_mana activates — a plan built from the printed list taps
## a Blood Mooned dual for {R} while believing it made {G}, and the cast
## then bounces off the engine with the lands already spent. Abilities the
## planner cannot pay for on the spot (a mana cost of their own, a life
## cost, a "sacrifice another X" rider) are skipped for the same reason;
## "sacrifice this permanent" (Black Lotus, Coal Golem) is kept but sorted
## last, since the plan CAN pay that.
##
## THE PLANNER ITSELF NOW LIVES IN [ManaPlanner] (`engine/mana_planner.gd`),
## moved there on 2026-09-03 so the HUMAN seat's auto-cast can use the same
## one — the 1997 double-click that *"takes the casting cost from your
## available mana sources automatically"* (`Duel.hlp`, topic **Spells**).
## Everything below is a thin seat-bound wrapper; the reasoning, and the
## decompilation evidence that 1997 auto-tapped at all, are in that file.
func _plan_taps(game: MtgGame, cost: ManaCost, x_value: int,
		usage_keys: Array = [], spared: Dictionary = {}) -> Array:
	var excluded := _excluded_sources(game)
	excluded.merge(spared)
	if not _lent_units.is_empty():   # the cast ranking's lent untaps (campaign 1210, ftricks T1)
		return ManaPlanner.plan_from(ManaPlanner.sources(game, pid, excluded)
			+ LAND_UNTAPS.rows(_lent_units), cost, x_value, usage_keys)
	if profile.banks_mana and usage_keys.has("spell"):   # a spell's plan spends the store, the fewest counters (mana_stores.gd)
		return MANA_STORES.spell_plan(game, self, cost, x_value, usage_keys, excluded)
	return ManaPlanner.plan(game, pid, cost, x_value, usage_keys, excluded)


## [param sources] without the rows of the permanents in [param spared]
## (`{id: true}`) — what a plan may draw on once those are kept out of it
## (a spell's own targets, [method _own_target_ids]).
func _sources_sparing(sources: Array, spared: Dictionary) -> Array:
	if spared.is_empty():
		return sources
	return sources.filter(func(row: Array) -> bool:
		return row[0] == null or not spared.has(row[0].id))


## The untapped mana sources available right now — [method
## ManaPlanner.sources] for this agent's seat. Built ONCE per decision and
## passed to [method _plan_taps_from], because one "what should I cast?"
## pass plans a cost for every card in hand.
func _mana_sources(game: MtgGame) -> Array:
	var rows := ManaPlanner.sources(game, pid, _excluded_sources(game),
		profile.minds_pain)
	if not _lent_units.is_empty():   # the cast ranking's lent untaps (campaign 1210, ftricks T1)
		rows.append_array(LAND_UNTAPS.rows(_lent_units))
	return rows


## [method MtgGame.could_afford] as the computer reads it: the castable
## mark's own answer, or — [member AiProfile.counts_stored_mana], a battery
## of ours charged — the same question over the rows a spell's payment
## spends ([method _spell_sources]). The mark itself is the owner's "X
## window only" pick of 2026-12-15 and reads as it did: a person's spell
## beside a charged battery is not marked castable until the battery is
## tapped, so the computer asks its own question beside it.
func _could_afford_spell(game: MtgGame, data: CardData) -> bool:
	if game.could_afford(pid, data):
		return true
	if not profile.counts_stored_mana or not profile.banks_mana \
			or not MANA_STORES.charged_store(game, pid):
		return false
	var surcharge: int = maxi(game.spell_surcharge(pid, data), -data.cost.generic) \
		+ game.targeting_surcharge_floor(pid, data, null)
	return not ManaPlanner.plan_from(MANA_STORES.judged_rows(game, self, ManaPlanner.sources(game, pid)),
		game.spell_cost_for(pid, data), surcharge, game.mana_usage_keys(data)).is_empty()


## [method _mana_sources] for a reading that judges a SPELL of ours — can it
## be paid now, how large can its X be: a charged mana battery priced with
## its counters, as the spell's payment spends them ([member
## AiProfile.counts_stored_mana], [method MANA_STORES.judged_rows]; the cast
## ranking reads them so since 2026-12-11). An ability's reading keeps
## [method _mana_sources], as its payment does. Off, or with no battery
## charged, the same rows.
func _spell_sources(game: MtgGame) -> Array:
	return MANA_STORES.judged_rows(game, self, _mana_sources(game))


## THE SOURCE THAT WOULD KILL US, left out of the plan — `{id: true}`,
## the same shape as the 1997 `Don't auto tap this card` mark.
##
## A City of Brass makes any colour for a life a tap ([member
## ManaAbility.pain]), and to the planner every point of mana was
## equally free. Most of those lives are the card's own trade — a colour
## the deck lacks, at a life — and the planner leaves them to the sort
## ([method ManaPlanner.cheapest_source_first]: the painless source
## first) and to the price [method _try_activate] charges an ability for
## them. The one it never pays is the LAST: a tap whose damage meets our
## life total is the game, whatever it buys, and the engine would let it
## happen. Gated by [member AiProfile.minds_pain], so the Deck Lab can
## run the null.
##
## MEASURED (2026-09-06, 2,000 games a pair, same seeds, the candidate
## on one seat against `wizard:minds_pain=off` on both): The Deck against
## White Knights 6.2% -> 7.1%, against Big Green 12.6% -> 13.1%; Saltrem
## Tor (four Cities) flat in the mirror and against Big Green. A first
## cut that REFUSED every painful source at the sink measured the same
## within noise (7.2% / 13.4%) but would not draw a card off a Jayemdae
## Tome through a City at 20 life, which is plainly the trade to make —
## so the sink prices the life instead. The instrumented run put The
## Deck's self-inflicted damage at 3.3 a game against 17 from the
## opponent: a tax, not the loss, and the 96% is the matchup (The Abyss
## cannot target a White Knight), not the mana.
func _pain_excluded(game: MtgGame) -> Dictionary:
	var out: Dictionary = {}
	if not profile.minds_pain:
		return out
	var life := game.players[pid].life
	for inst in game.players[pid].battlefield:
		if inst.tapped or inst.cur_mana_abilities.is_empty():
			continue
		for ability in inst.cur_mana_abilities:
			if int(ability.pain) > 0 and int(ability.pain) >= life:
				out[inst.id] = true
				break
	return out


## THE SUM OF THE PAIN (2026-10-03). [method _pain_excluded] leaves out
## the ONE source whose own tap would be the last life, and that is not
## the whole of it: at 2 life two Cities of Brass each hurt for one, so
## neither was excluded, both were planned for a Grizzly Bears and the
## Wizard dealt itself the game. Asked of the whole [param tap_plan]
## against the rows it was planned from ([param src]), at every place a
## plan is chosen to be paid: the cast ranking, its final plan and the
## line planner's payability test ([method _try_cast_best],
## [method _planned_cast]), the shared payer ([method _plan_and_pay]) and
## the ability ranking ([method _try_activate]). Gated by
## [member AiProfile.minds_pain] like the exclusion it completes.
func _pain_kills(game: MtgGame, src: Array, tap_plan: Array) -> bool:
	if not profile.minds_pain or tap_plan.is_empty():
		return false
	var pain := ManaPlanner.plan_pain(src, tap_plan)
	# ...and what the TABLE charges for each land tapped (player report
	# 2026-11-26, own_goal.gd: Manabarbs at one life).
	if profile.forecasts_tactics:
		pain += OWN_GOAL.tap_tolls(game, pid, src, tap_plan)
	return pain > 0 and pain >= game.players[pid].life


## THE MANA THAT BURNS (the Mirage bug pass, 2026-10-04, an H7 suspect
## proved; [member AiProfile.forecasts_tactics]). Under mana burn
## ([member RulesOptions.mana_burn], the 1997 rule — CR 500.4's empty
## pool once cost life) a source that makes more than the cost asks — a
## Karoo's {C}{U} for a one-mana spell — leaves the rest floating, and it
## burns at the end of the phase: at one life the Wizard cast a Merfolk of
## the Pearl Trident off a Coral Atoll and lost the game. True when what
## the TAPS of [param tap_plan] leave over, against [param paid] mana
## spent, is our last life; mana already floating burns whatever we cast,
## so it is not charged to this one.
func _burn_kills(game: MtgGame, src: Array, tap_plan: Array, paid: int) -> bool:
	if not profile.forecasts_tactics or not game.rules.mana_burn or tap_plan.is_empty():
		return false
	var left := _burn_left(src, tap_plan, paid, game)
	return left > 0 and left >= game.players[pid].life


## THE MANA THAT BURNS, PRICED (campaign fix-ai-c, w6-1): not only the
## burn that is our last life ([method _burn_kills]) but every point a
## plan's taps leave floating against [param paid], at the reaper's rate
## ([method _life_price]) and never dearer than the evaluator's own point
## of life ([constant Evaluator.W_LIFE]) — so the ranking prefers the cast
## that spends what it taps (the Sol Ring on the two-drop, not on the
## one-drop), while a point of burn at five life for a Merfolk off a Karoo
## stays the price the Mirage bug pass ruled it is, not a refusal. 0.0 off
## mana-burn rules, and off [member AiProfile.forecasts_tactics].
func _burn_price(game: MtgGame, src: Array, tap_plan: Array, paid: int) -> float:
	if not profile.forecasts_tactics or not game.rules.mana_burn or tap_plan.is_empty():
		return 0.0
	return float(_burn_left(src, tap_plan, paid, game)) \
		* minf(_life_price(game.players[pid].life), Evaluator.W_LIFE)


## THE TAP TOLL, PRICED (campaign fix-ai-c, the fix-mana handover of w1-2):
## the planner taps a source wearing a "becomes tapped" Aura
## ([constant ManaPlanner.RANK_TAP_TOLL] — Psychic Venom, Blight, Kudzu)
## only when nothing else pays, and then the toll is part of the cast's
## price. Read off the Aura's printed line, as a shape: "destroy it" costs
## the land ([method Evaluator.land_value]), "deals N damage" costs N at the
## reaper's rate — and N that is our last life is never paid
## ([constant LETHAL_WORTH]) — and any other toll a land's worth
## ([constant Evaluator.W_LANDS]). 0.0 off [member AiProfile.forecasts_tactics].
func _tap_toll_price(game: MtgGame, src: Array, tap_plan: Array) -> float:
	if not profile.forecasts_tactics or tap_plan.is_empty():
		return 0.0
	var life := game.players[pid].life
	var damage := 0
	var price := 0.0
	for step in tap_plan:
		if step[0] == null:
			continue
		var tolled := false
		for s in src:
			if s[0] == step[0] and int(s[1]) == int(step[1]):
				tolled = (ManaPlanner.source_rank(s) & ManaPlanner.RANK_TAP_TOLL) != 0
				break
		if not tolled:
			continue
		var land: CardInstance = step[0]
		for id in land.attachments:
			var aura := game.find_instance(id)
			if aura == null or aura.zone != Mtg.Zone.BATTLEFIELD:
				continue
			for trigger in aura.cur_triggered_abilities:
				if trigger.is_mana_trigger or not trigger.listens(Mtg.EventType.BECAME_TAPPED):
					continue
				var line: String = trigger.text.to_lower()
				if line.contains("destroy it"):
					price += Evaluator.land_value(game, land)
				else:
					var m := RegEx.create_from_string("deals (\\d+) damage").search(line)
					if m != null:
						damage += int(m.get_string(1))
					else:
						price += Evaluator.W_LANDS
	if damage > 0:
		if damage >= life:
			return LETHAL_WORTH
		price += float(damage) * _life_price(life)
	return price


## What the TAPS of [param tap_plan] (rows of [param src]) leave in the
## pool once [param paid] mana is spent — 0 when the plan taps nothing
## (mana already floating burns whatever we cast, so it is not charged to
## this one) or leaves nothing over. With [param game], a charged battery's
## row priced with its counters makes only what the bill needs, as the
## payment spends it ([member AiProfile.counts_stored_mana],
## [method MANA_STORES.store_slack]).
func _burn_left(src: Array, tap_plan: Array, paid: int, game: MtgGame = null) -> int:
	var made := 0
	var floating := 0
	var slack := 0   # a store's counters the payment would not spend (mana_stores.gd)
	for step in tap_plan:
		if step[0] == null:
			floating += 1
			continue
		for s in src:
			if s[0] == step[0] and int(s[1]) == int(step[1]):
				made += _row_output(s)
				if game != null:
					slack += MANA_STORES.store_slack(game, self, s)
				break
	if made <= 0:
		return 0
	return maxi(made + floating - slack - paid, 0)


## All the mana one tap of source row [param s] makes ([method
## ManaPlanner.sources]' rows; a coupled row lists each output).
static func _row_output(s: Array) -> int:
	if s.size() > 8 and s[8] is Dictionary and s[8].has("outputs"):
		var n := 0
		for output in s[8]["outputs"]:
			n += int(output[1])
		return n
	return int(s[3])


## THE ATTACKER THAT IS ALSO A LAND, left out of the plan
## ([member AiProfile.animates_to_attack], 2026-09-08). A Mishra's
## Factory animated in our first main phase was paid for as the attack
## it enables ([method _animation_value]) — and to the planner it was
## still a land, the cheapest source on the table, so the next thing the
## pilot paid for (a Disrupting Scepter, three mana) tapped the body it
## had just bought and the declaration found it tapped. Twenty-one of the
## twenty-nine animations that went nowhere in 150 instrumented games
## were this, not the attack code (docs/ROADMAP.md, "The Deck, third
## pass"). So until the attack is declared, a body that is a creature
## only until end of turn and could still attack is not a mana source;
## once combat is over it taps like any land, and on their turn nothing
## is animated. Same shape as [method _pain_excluded], and unioned with
## it by [method _excluded_sources].
func _attackers_excluded(game: MtgGame) -> Dictionary:
	var out: Dictionary = {}
	if not profile.animates_to_attack or game.active_player != pid \
			or game.current_step() > Mtg.Step.COMBAT_BEGIN:
		return out
	for inst in game.players[pid].battlefield:
		if inst.tapped or inst.summoning_sick or inst.cur_mana_abilities.is_empty():
			continue
		if inst.is_creature() and _creature_until_end_of_turn(game, inst):
			out[inst.id] = true
	return out


## Every source the planner is to leave alone for this seat: the tap that
## would kill us ([method _pain_excluded]) and the body animated to attack
## ([method _attackers_excluded]).
func _excluded_sources(game: MtgGame) -> Dictionary:
	var out := _pain_excluded(game)
	out.merge(_attackers_excluded(game))
	return out


## [method _plan_taps] against a pre-built source list.
func _plan_taps_from(sources: Array, cost: ManaCost, x_value: int,
		usage_keys: Array = []) -> Array:
	return ManaPlanner.plan_from(sources, cost, x_value, usage_keys)


## [param extra]: additional generic mana on top of the printed cost — the
## caller passes the current surcharge (game.spell_/ability_surcharge).
## [param usage_keys]: see [method ManaPlanner.plan_from].
##
## [param spared]: more `{id: true}` to leave untapped on top of
## [method _excluded_sources] — the spell's own targets (a Tinder Wall is
## not sacrificed to pay for the aura aimed at it) and the permanent whose
## {T} ability is being paid for (2026-10-03).
func _plan_and_pay(game: MtgGame, cost: ManaCost, extra := 0,
		usage_keys: Array = [], spared: Dictionary = {}) -> bool:
	var excluded := _excluded_sources(game)
	excluded.merge(spared)
	# THE SUM OF THE PAIN ([method _pain_kills]): the plan the payer is
	# about to run, asked first — the same plan, from the same rows.
	if profile.minds_pain and not (_cost_is_free(cost) and extra == 0) \
			and not game.players[pid].mana_pool.can_pay(cost, extra, usage_keys):
		var src := ManaPlanner.sources(game, pid, excluded)
		if _pain_kills(game, src, ManaPlanner.plan_from(src, cost, extra, usage_keys)):
			return false
	# ...and THE MANA THAT BURNS ([method _burn_kills]), the same way.
	if profile.forecasts_tactics and game.rules.mana_burn and not (_cost_is_free(cost) and extra == 0) \
			and not game.players[pid].mana_pool.can_pay(cost, extra, usage_keys):
		var rows := ManaPlanner.sources(game, pid, excluded)
		if _burn_kills(game, rows, ManaPlanner.plan_from(rows, cost, extra, usage_keys),
				cost.mana_value() + extra):
			return false
	if profile.banks_mana and MANA_STORES.charged_store(game, pid):   # the fewest counters (mana_stores.gd)
		return MANA_STORES.pay(game, self, cost, extra, usage_keys, excluded)
	return ManaPlanner.plan_and_pay(game, pid, cost, extra, usage_keys, excluded)


func _cost_is_free(cost: ManaCost) -> bool:
	return ManaPlanner.cost_is_free(cost)


## WOULD [method _plan_and_pay] pay [param cost] plus [param extra] if
## [param floating] more colorless mana were in the pool? The same sources
## and the same vetoes, nothing tapped and nothing paid — asked before a
## cost that buys that mana (Channel's life) is spent (review 2026-11-21).
func _plan_covers_with_floating(game: MtgGame, cost: ManaCost, extra: int,
		usage_keys: Array, floating: int) -> bool:
	if _cost_is_free(cost) and extra <= 0:
		return true
	var rows := ManaPlanner.sources(game, pid, _excluded_sources(game))
	if usage_keys.has("spell"):   # a charged battery's counters, as a spell's payment spends them (mana_stores.gd)
		rows = MANA_STORES.judged_rows(game, self, rows)
	for unit in maxi(floating, 0):
		# One unit of floating mana, in ManaPlanner.sources' own row shape.
		rows.append([null, unit, Mtg.ManaColor.C, 1, 0, "", 0, 0])
	var plan := ManaPlanner.plan_from(rows, cost, extra, usage_keys)
	if plan.is_empty():
		return false
	if profile.minds_pain and _pain_kills(game, rows, plan):
		return false
	if profile.forecasts_tactics and game.rules.mana_burn \
			and _burn_kills(game, rows, plan, cost.mana_value() + extra):
		return false
	return true


## A COST THE ENGINE CHARGES NOTHING FOR (Pack 9 bug pass, 2026-10-06,
## [member AiProfile.forecasts_tactics]): [param cost] free and [param extra]
## generic on top of it at most nothing. A reduction never takes a cost
## below nothing (CR 601.2f; [method MtgGame._spell_payment_base] clamps
## the surcharge at the cost's own generic), so our own Emerald Medallion's
## -1 on Aluren's or Dream Halls' free row, or Helm of Awakening's on a
## {0} spell, is still free. Asked `extra == 0`, the {0} cost with -1 on top
## planned as nothing and read as unpayable: the Bears through Aluren, the
## Wurm and the end-step Bolt through Dream Halls were never cast. Off, the
## old test.
func _free_at(cost: ManaCost, extra: int) -> bool:
	return _cost_is_free(cost) \
		and (extra == 0 or (extra < 0 and profile.forecasts_tactics))


## WHAT THE ENGINE CHARGES FOR AN ABILITY (Pack 9 bug pass, 2026-10-06,
## [member AiProfile.forecasts_tactics]): the generic mana on top of
## [param ability]'s printed cost when [param who] activates it from
## [param source] — [method MtgGame.ability_payment]'s `extra`, which has
## Heartstone's floored "{1} less" and a reduction's clamp at the cost's
## own generic in it (CR 601.2f, 602.2b). The pricing and paying sites
## read the plain surcharge and tapped the PRINTED price: a Screeching
## Harpy's {1}{B} regeneration took two Swamps under Heartstone where the
## engine charged {B}, and the spare {B} burned. Off (or an ability no
## longer on the source), the plain surcharge. X is not in it: a caller
## that pays an X adds it, as before.
func _ability_extra(game: MtgGame, who: int, source: CardInstance,
		ability: ActivatedAbility) -> int:
	if profile.forecasts_tactics and source != null:
		var index := source.cur_activated_abilities.find(ability)
		if index >= 0:
			return int(game.ability_payment(who, source, index, 0)["extra"])
	return game.ability_surcharge(who, source)


## [param sources]: a pre-built mana-source list (see [method _mana_sources]).
func _max_affordable_x(game: MtgGame, cost: ManaCost, extra := 0,
		sources: Array = [], x_color := 0, usage_keys: Array = []) -> int:
	var excluded := _excluded_sources(game)
	if sources.is_empty() and profile.counts_stored_mana and usage_keys.has("spell"):
		# A spell's X sized with no rows given: the rows the planner would
		# build, a charged battery priced with its counters (mana_stores.gd).
		sources = MANA_STORES.judged_rows(game, self, ManaPlanner.sources(game, pid, excluded))
	return ManaPlanner.max_affordable_x(game, pid, cost, extra, sources,
		x_color, usage_keys, excluded)


# =============================================================== targeting --

## Effects the v1 AI recognizes as reactive and never main-phase casts.
## A modal card with ANY counter mode (Blue/Red Elemental Blast) is held
## too — its reactive use is nearly always worth more than its sorcery use.
func _is_reactive(data: CardData) -> bool:
	if data.card_name == "Deflection": return true
	if _is_counterspell(data):
		return true
	for e in data.spell_effects:
		if e is CounterEffect:
			return true
	for m in data.modes:
		for e in m["effects"]:
			if e is CounterEffect:
				return true
	for effect in data.spell_effects:
		if effect is PreventCombatDamageEffect: return true
	# THE DOUBLING PUMP WITH A DOOM (2026-09-27, Berserk): a targeted
	# instant the reader cannot see inside is removal-shaped, and the
	# main-phase planner aimed this one across the table — at a creature
	# that, on OUR turn, has not attacked and cannot be doomed (the
	# playtest: *"ai casts it sometimes in first turn"*). The effect
	# declares its shape and the response framework alone may fire it:
	# [method _offensive_combat_response], the finisher, and [method
	# _berserk_their_attacker], the removal on their attacker.
	for effect in data.spell_effects:
		if effect.ai_role == &"double_power_doomed": return true
	return false


## The mode this AI would cast a modal card with right now: the card's own
## ai_mode_picker when it has one (clamped defensively), else mode 0.
func _pick_mode(game: MtgGame, data: CardData) -> int:
	if not data.is_modal():
		return 0
	if data.ai_mode_picker.is_valid():
		return clampi(int(data.ai_mode_picker.call(game, pid)), 0, data.modes.size() - 1)
	return 0


## THE PAYMENT ROW THE PILOT PAYS WITH (Pack 8, 2026-10-03,
## [member AiProfile.forecasts_tactics]): for a card whose modes are
## PAYMENT ROWS ([method CardData.with_alternative_cost] — Fireblast's
## "sacrifice two Mountains", Spinning Darkness's three black cards) and
## that ships its own picker ([method CardData.with_ai_mode]), the row the
## picker names; -1 for every other card, which pays its printed cost as
## it always did. The planner checked, planned and paid the PRINTED cost
## for such a card whatever row it then cast, so the alternative was
## never reached when mana was short — and with mana enough, a picked row
## would have been paid on top of the printed mana.
func _paying_mode(game: MtgGame, data: CardData, inst: CardInstance = null) -> int:
	if not profile.forecasts_tactics:
		return -1
	if not data.is_modal():
		# THE GRANTED ROW (Pack 9 E2): Dream Halls' discard, Aluren's free
		# creature — a row a PERMANENT offers past the card's own, paid
		# when it is worth it ([method _granted_row]); -1 otherwise.
		return _granted_row(game, data, inst)
	if not data.ai_mode_picker.is_valid():
		# BUYBACK (Pack 9 E2): a buyback card ships no picker; the pilot's
		# own rule pays the buyback row when it is worth it, else -1 (the
		# printed row) — [method _buyback_row].
		return _buyback_row(game, data)
	var has_rows := false
	for m in data.modes:
		if not Dictionary(m).get("payment", {}).is_empty():
			has_rows = true
			break
	if not has_rows:
		return -1
	return _pick_mode(game, data)


## Does [param data] offer a choice of EFFECTS — the question every
## "not data.is_modal()" guard of this file asks? A BUYBACK card is modal
## to the engine (its printed row and its buyback row, CardData.with_buyback)
## and is one spell all the same: under [member AiProfile.forecasts_tactics]
## (Pack 9, 2026-10-06) the burn, sweeper, tap, discard and instant
## readers take it as the plain spell it is — Fanning the Flames sized by
## the X-burn reader, Evincar's Justice priced as the sweeper it is,
## Searing Touch held and fired like a Shock — and [method _cast_response]
## pays its buyback row when it is worth it. With the gate off, and for
## every card without buyback, exactly [method CardData.is_modal].
## THE ALTERNATIVE COST IS ONE SPELL TOO (campaign fix-ai-a, w3-4): every
## card whose rows are only PAYMENT rows — Fireblast's two Mountains,
## Spinning Darkness's three black cards — not just buyback's. Skipped as
## "modal" by the combat responders, the pilot died holding a Fireblast
## at a lethal attacker; the row it pays with is the card's own picker's
## ([method _paying_mode]), handed to [method _cast_response].
func _choice_modal(data: CardData) -> bool:
	return data.is_modal() and not (profile.forecasts_tactics and _payment_rows_only(data))


## Are [param data]'s modes nothing but PAYMENT ROWS of one spell — every
## row the same effects ([method CardData.with_alternative_cost])?
static func _payment_rows_only(data: CardData) -> bool:
	if not data.is_modal():
		return false
	var rows := 0
	for m in data.modes:
		if m["effects"] != data.modes[0]["effects"]:
			return false
		if not Dictionary(m).get("payment", {}).is_empty():
			rows += 1
	return rows > 0


static func _mode_intent(data: CardData, mode: int) -> EffectIntent:
	return EffectIntent.read(data.modes[mode]["effects"] if data.is_modal() \
		else data.spell_effects, data.card_name)


## A mode, X, targets and payable cost form one choice. Unsupported effect
## shapes retain their authored hint; supported modes compete by payoff.
func _plan_spell_choice(game: MtgGame, inst: CardInstance, max_x: int) -> Dictionary:
	var hinted := _pick_mode(game, inst.data)
	var modes: Array = [hinted]
	# A card whose modes are PAYMENT ROWS pays with the row its own picker
	# names and no other (Pack 8, 2026-10-03): the value of every row is
	# the same spell, so the comparison below could only ever pick a row
	# the card's author ruled out — two Mountains thrown at a 2/2.
	var row := _paying_mode(game, inst.data, inst)
	if row >= 0:
		modes = [row]
	elif profile.plans_modes and inst.data.is_modal():
		for mode in inst.data.modes.size():
			if mode == hinted:
				continue
			# A COMBAT-TRICK MODE IS NOT THE MAIN PHASE'S (the Mirage bug
			# pass, 2026-10-04, forecasts_tactics): Hope Charm's "target
			# creature gains first strike" outbid its own picker's pick and
			# was cast in our first main phase with no combat to win. A
			# pump instant is held for the combat ([method
			# _is_held_instant]); the pump mode of a modal one is never
			# offered here over the card's own choice.
			if profile.forecasts_tactics and inst.is_type(Mtg.CardType.INSTANT):
				var trick := _mode_intent(inst.data, mode)
				if trick.pumps and not trick.pump_self:
					continue
			modes.append(mode)
	var best := {}
	for mode in modes:
		var intent := _mode_intent(inst.data, int(mode))
		var choice := _size_and_aim(game, inst, intent, max_x, int(mode))
		if choice.is_empty(): continue
		var x: int = choice["x"]
		if game.cast_refusal(pid, inst, choice["targets"], x, int(mode)) != "": continue
		var extra := _generic_x(inst.data, x) + game.spell_surcharge(pid, inst.data)
		if not _free_at(game.spell_cost_for(pid, inst.data, x, int(mode), inst), extra) \
				and _plan_taps(game, game.spell_cost_for(pid, inst.data, x, int(mode), inst), extra,
					game.mana_usage_keys(inst.data, inst)).is_empty(): continue
		if profile.plans_modes and inst.data.is_modal() and not intent.unknown:
			if intent.life_gain > 0:
				# ...and nothing at full life with no attacker across the
				# table (campaign 2026-10-12 f-aiA, b5-6: [method _life_gain_worth]).
				choice["value"] = _life_gain_worth(game, intent.life_gain) \
					if profile.forecasts_tactics \
					else float(intent.life_gain) * _life_price(game.players[pid].life)
			if intent.sweeper != null:
				choice["value"] = _sweep_value(game, intent.sweeper, x)
			if intent.damage > 0 or intent.damage_uses_x:
				for target in choice["targets"]:
					if target.is_player and target.player_id != pid \
							and intent.damage_at(x) >= _life_to_deal(game, target.player_id):
						choice["value"] = LETHAL_WORTH
		choice["mode"] = int(mode)
		choice["value"] = _information_cast_value(game, inst, choice, intent)
		choice["value"] = float(choice["value"]) - inst.data.life_payment(x) * _life_price(game.players[pid].life)
		if float(choice["value"]) > 0.0 and (best.is_empty() \
				or float(choice["value"]) > float(best["value"])):
			best = choice
	# BUYBACK ON AN X SPELL (Pack 9, 2026-10-06, forecasts_tactics): the X
	# is sized first, for what it must do, and the buyback is paid on top
	# when the mana left over covers it ([method _x_buyback_row]).
	if not best.is_empty() and row < 0 and int(best["mode"]) == 0 \
			and profile.forecasts_tactics and inst.data.cost.has_x:
		var bought := _x_buyback_row(game, inst, int(best["x"]))
		if bought >= 0:
			best["mode"] = bought
	return best


## Standard seats have no hidden-information adjustment. The separately
## constructed Unfair challenge overrides this without changing profiles.
func _information_cast_value(_game: MtgGame, _inst: CardInstance,
		choice: Dictionary, _intent: EffectIntent) -> float:
	return float(choice["value"])


## Does [param targets] name a creature of OURS that dies to being named
## — "When this creature becomes the target of a spell or ability,
## sacrifice it" (Pack 8, 2026-10-03; mirage_tactics.gd
## `dies_when_targeted`)? The central guard every cast and activation of
## this seat passes under [member AiProfile.forecasts_tactics]: whatever
## the effect was for, the creature is gone before it resolves.
func _aims_at_own_fragile(game: MtgGame, targets: Array) -> bool:
	for ref in targets:
		if not (ref is TargetRef) or ref.is_player or ref.is_damage or ref.is_ability:
			continue
		var inst := game.find_instance(ref.instance_id)
		if inst != null and inst.controller_id == pid \
				and inst.zone == Mtg.Zone.BATTLEFIELD \
				and MIRAGE_TACTICS.dies_when_targeted(inst, game):
			return true
	return false


## Pick targets for a cast, or null when a targeted card has no target
## worth spending it on. Harmful effects aim at the enemy's best; helpful
## ones at our own best (or ourselves).
func _choose_targets(game: MtgGame, inst: CardInstance, x_value: int, mode := 0):
	var effects: Array = inst.data.spell_effects
	if inst.data.is_modal():
		effects = inst.data.modes[mode]["effects"]
	var specs: Array[TargetSpec] = []
	if inst.data.is_aura():
		specs = [inst.data.aura_target]
	else:
		for e in effects:
			if e.target_spec != null:
				specs.append(e.target_spec)
	var targets: Array = []
	var effect_index := 0
	for spec in specs:
		var effect: EffectBase = null
		if not inst.data.is_aura():
			# Pair the spec back to its effect for intent classification.
			var seen := 0
			for e in effects:
				if e.target_spec != null:
					if seen == effect_index:
						effect = e
						break
					seen += 1
		# A SLOT THAT IS NOT OURS TO FILL. "… random target creatures"
		# (Orcish Catapult) is rolled by the game and "… of an opponent's
		# choice" is named by them, both AFTER every refusal (CR 601.2c) —
		# the caster supplies nothing, and TargetPlan refuses a caster who
		# supplies something anyway. This loop used to pick for them like
		# any other slot, which is how the Catapult tapped twenty lands
		# for a cast that could never be announced.
		#
		# It is also the one shape this AI cannot AIM, so a spell whose
		# only targets are rolled onto both sides of the table is left in
		# hand rather than fired blind. That is not a guess: 400 Orcish
		# Catapults for X=4 rolled over symmetric three-creature boards
		# put 794 of their 1,600 counters on OUR OWN creatures (49.6%),
		# and 35% of the volleys hurt us more than them. A one-ply
		# heuristic has no way to price a coin flip, and nothing in the
		# shipped deck pool holds one — the leak is what mattered.
		if spec.chosen_at_random or spec.chosen_by_opponent:
			if spec.chosen_at_random and _roll_can_hit_us(game, inst, spec, x_value):
				return null
			effect_index += 1
			continue
		# "Any number of target …" (Drafna's Restoration): take everything
		# that qualifies, and don't bother casting for nothing.
		if effect != null and effect.target_min == 0 and effect.target_max < 0 \
				and not effect.target_count_is_x:
			var all_of_them := _extra_targets(game, inst, spec, effect,
				game.legal_targets_at(spec, inst, x_value, targets).size(),
				targets, x_value)
			# A COUNT ANOTHER TARGET SETS (Pack 9 E7, 2026-10-06,
			# forecasts_tactics): Reap's "up to X, where X is the number of
			# black permanents target opponent controls" is "any number"
			# only to a reader that cannot see the earlier slot. Asked with
			# the refs already picked ([method EffectBase.target_range_at]),
			# it is the exact cap, and the best cards fill it.
			if profile.forecasts_tactics and effect.target_count_fn.is_valid():
				var span: Vector2i = effect.target_range_at(game, inst, x_value, targets)
				if span.y >= 0:
					all_of_them = _best_first(game, all_of_them).slice(0, span.y)
			if all_of_them.is_empty():
				return null
			targets.append_array(all_of_them)
			effect_index += 1
			continue
		var choice := _pick_for_spec(game, inst, spec, effect, x_value, targets)
		if choice == null:
			return null
		targets.append(choice)
		# VARIABLE-count effects (Word of Binding's X creatures) want more
		# than one ref; without them the engine refuses the cast and the AI
		# would keep re-picking the same dead-end card. Divided effects are
		# left at ONE target, which TargetPlan lets absorb the whole total.
		if effect != null:
			var span: Vector2i = effect.target_range(x_value)
			if span.x > 1 and effect.divided_amount_at(game, inst, x_value) <= 0:
				for extra in _extra_targets(game, inst, spec, effect,
						span.x - 1, targets, x_value):
					targets.append(extra)
		effect_index += 1
	return targets


## [param refs] best first, for a slot that takes fewer than qualify
## (Pack 9 E7, Reap): a card in a graveyard by [method _graveyard_worth],
## a permanent by [method Evaluator.permanent_value], a player last. A
## stable order: equal worths keep the order they came in.
func _best_first(game: MtgGame, refs: Array) -> Array:
	var rows: Array = []
	for i in refs.size():
		var ref: TargetRef = refs[i]
		var worth := -INF
		if not ref.is_player:
			var inst := game.find_instance(ref.instance_id)
			if inst != null:
				worth = _graveyard_worth(game, inst) if inst.zone == Mtg.Zone.GRAVEYARD \
					else Evaluator.permanent_value(inst, profile)
		rows.append([worth, i, ref])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var out: Array = []
	for row in rows:
		out.append(row[2])
	return out


## Could the roll behind a [member TargetSpec.chosen_at_random] slot land
## on one of OUR permanents? See the note in [method _choose_targets].
func _roll_can_hit_us(game: MtgGame, source: CardInstance, spec: TargetSpec,
		x_value: int) -> bool:
	for ref in game.legal_targets_at(spec, source, x_value):
		if ref.is_player:
			if ref.player_id == pid:
				return true
			continue
		var inst := game.find_instance(ref.instance_id)
		if inst != null and inst.controller_id == pid:
			return true
	return false


## Additional distinct targets for a variable-count effect, best first.
func _extra_targets(game: MtgGame, source: CardInstance, spec: TargetSpec,
		effect: EffectBase, want: int, chosen: Array, x_value := 0) -> Array:
	var out: Array = []
	if want <= 0:
		return out
	var harmful := _is_harmful(source, effect)
	var tap_only := effect != null \
		and EffectIntent.read([effect], source.data.card_name).is_tap_utility()
	# Harmful effects work down the opponent's board first, helpful ones
	# down our own — the same intent split _pick_for_spec uses.
	var wanted_pid := game.opponent_of(pid) if harmful else pid
	var preferred: Array = []
	var rest: Array = []
	for ref in game.legal_targets_at(spec, source, x_value, chosen):
		var already := false
		for c in chosen:
			if c.same_object(ref):   # the whole union, damage included (§6.8)
				already = true
		if already:
			continue
		var owner_pid := ref.player_id
		if not ref.is_player:
			var found := game.find_instance(ref.instance_id)
			owner_pid = -1 if found == null else found.controller_id
			# The tap policy applies to every slot of "tap X target
			# creatures", not just the first (Word of Binding).
			if tap_only and not _tap_denies_something(game, found):
				continue
			# THE WRONG SIDE OF THE TABLE (2026-09-08, AiProfile.spares_own).
			# `rest` is the other side's permanents, and for a harmful
			# effect the other side is OURS: once their board ran out of
			# creatures, a Winter Blast for four was filled out with our own
			# and priced as if that cost nothing ([method _cast_value]
			# credits an enemy victim and charges nothing for ours). A
			# permanent of ours is offered to a harmful slot only when
			# giving it up is worth less than nothing to us — a liability
			# by the evaluator's reading, never by a card's name — and
			# otherwise the slot stays empty, which the engine's refusal
			# turns into "not now" ([method MtgGame.cast_refusal] asks for
			# the count before a land is tapped).
			# THE LIABILITY (2026-09-09, AiProfile.prices_liabilities) is
			# what opens that door: _own_value may now answer below zero,
			# and a slot may take a permanent of ours when it does — but
			# only a slot that RELIEVES it. Tapping our own dead Mana
			# Vault leaves it dead and tapped ([method _worth_giving_up]).
			if harmful and found != null and owner_pid == pid \
					and profile.spares_own \
					and not _worth_giving_up(game, source, effect, found, x_value):
				continue
			# ...and never a creature of ours that dies to being named
			# (Pack 8, Skulking Ghost), whatever the slot is for.
			if found != null and owner_pid == pid and profile.forecasts_tactics \
					and MIRAGE_TACTICS.dies_when_targeted(found, game):
				continue
			# HELP IS NOT PADDED WITH THEIRS (bug hunt 2026-10-21) — the
			# mirror of the rule above: a helpful slot ran out of our
			# permanents and was filled from theirs, so Part Water for X=2
			# beside our one Hill Giant gave their Grizzly Bears islandwalk
			# too ([method _cast_value] even credited the Bears as a victim).
			# The slot stays empty instead, and the X is sized down to what
			# our side fills.
			if not harmful and not tap_only and found != null and owner_pid != pid \
					and found.zone == Mtg.Zone.BATTLEFIELD:
				continue
		if owner_pid == wanted_pid:
			preferred.append(ref)
		else:
			rest.append(ref)
	for ref in preferred + rest:
		if out.size() >= want:
			break
		out.append(ref)
	return out


## [param earlier] is the refs already picked for the slots before this
## one — a slot stated relative to them (TargetSpec.sibling_filter) is
## judged against them, the way the engine will judge the whole choice.
func _pick_for_spec(game: MtgGame, source: CardInstance, spec: TargetSpec,
		effect: EffectBase, x_value: int, earlier: Array = []) -> TargetRef:
	var harmful := _is_harmful(source, effect)
	var opponent := game.opponent_of(pid)
	if spec.kind == TargetSpec.Kind.PLAYER:
		# Harmful player effects hit them; draws/gains point home — but the
		# SEAT is only the preference. "Target player who attacked this
		# turn" (Fire and Brimstone, TargetSpec.player_filter) is a
		# targeting restriction like any other, and this line used to hand
		# the seat over without asking it: the planner tapped five lands
		# and the engine refused the cast.
		var seat := opponent if harmful else pid
		if not game.target_legal_at(spec, TargetRef.player(seat), source,
				x_value, earlier):
			return null
		return TargetRef.player(seat)
	if spec.kind == TargetSpec.Kind.CREATURE_IN_YOUR_GRAVEYARD \
			or spec.kind == TargetSpec.Kind.CARD_IN_YOUR_GRAVEYARD \
			or spec.kind == TargetSpec.Kind.CREATURE_IN_ANY_GRAVEYARD:
		# Any-graveyard reanimation shops BOTH graveyards — stealing the
		# opponent's dead dragon beats raising our own bear.
		var graveyards: Array = [game.players[pid].graveyard]
		if spec.kind == TargetSpec.Kind.CREATURE_IN_ANY_GRAVEYARD:
			graveyards.append(game.players[opponent].graveyard)
		var best_dead: CardInstance = null
		# THE OLD LOOPS (2026-09-10, AiProfile.runs_loops): the pick is
		# [method _graveyard_worth], which is Evaluator.card_value with the
		# knob off and on every card the knob has nothing to say about.
		for pile in graveyards:
			for dead in pile:
				if game.target_legal_at(spec, TargetRef.card(dead), source, x_value, earlier) \
						and (best_dead == null
							or _graveyard_worth(game, dead) > _graveyard_worth(game, best_dead)):
					best_dead = dead
		# A Regrowth for a Forest is a Regrowth wasted: wait for a card that
		# is worth the card (a land only when we are short of them).
		if best_dead != null and _graveyard_worth(game, best_dead) < 2.5 \
				and not (best_dead.is_land() and _land_light(game)):
			return null
		return null if best_dead == null else TargetRef.card(best_dead)
	if spec.kind == TargetSpec.Kind.SPELL \
			or spec.kind == TargetSpec.Kind.ABILITY:
		return null   # reactive — filtered out before this point
	# A LAND'S TYPE, or a word of a card's text: by what the change does
	# (land_types.gd, text_words.gd).
	if effect == null and profile.names_land_types and LAND_TYPES.is_type_aura(source.data):
		return LAND_TYPES.pick(game, self, source, spec, x_value, earlier)
	var words: Array[String] = TEXT_WORDS.kinds(effect, profile)
	if not words.is_empty():
		return TEXT_WORDS.pick(game, self, source, spec, x_value, earlier, words)
	# Battlefield targets: enemy best for harm, own best for help.
	var intent: EffectIntent = null
	if effect != null:
		intent = EffectIntent.read([effect], source.data.card_name)
	var pool_pid := opponent if harmful else pid
	var pools: Array = [pool_pid]
	# THE SIDE OF THE TABLE, WHEN THE READER ONLY GUESSED IT. A card-local
	# effect the reader has no model for is assumed removal-shaped
	# ([method EffectIntent.is_harmful]'s last line), so the picker shops
	# the opponent's battlefield — and a card whose SPEC says "creature you
	# control" then finds nothing there and is never cast at all
	# (Simulacrum, Energy Tap, Glyph of Destruction, none of them cast in
	# any logged game). When the guess comes up empty and the spec carries
	# its own source filter, the filter is the better authority: look at
	# our side before giving up. A KNOWN harmful effect never reaches this
	# — only one the reader could not classify.
	#
	# It is also a guess about the FILTER, and the filter can be about
	# something other than the side of the table: Detonate's "with mana
	# value X" (TargetSpec.source_filter reading [method MtgGame.casting_x])
	# emptied their side for want of an artifact of the right cost, this
	# fallback shopped ours, and the AI Detonated its own Mana Vault
	# (2026-09-08). The reader has a row for Detonate now; the general
	# rule — our permanents are not offered to a harmful reading unless
	# the evaluator prices them below zero, AiProfile.spares_own — lives
	# where slots are padded ([method _extra_targets]). Here it cannot,
	# because the harmful reading is the very thing this pool doubts, and
	# a filter that says "you control" is still the better authority.
	if harmful and intent != null and intent.unknown \
			and spec.source_filter.is_valid():
		pools.append(game.opponent_of(pool_pid))
	if spec.sibling_filter.is_valid() and not earlier.is_empty():
		# A slot bound to an earlier pick names that pick's PARTNER (the
		# Wall that blocked it, the permanent that shares its type), and
		# the partner may sit on either side of the table.
		pools.append(game.opponent_of(pool_pid))
	# THE CONSCRIPTION AURA (2026-09-25, Aggression — see
	# EffectIntent.AURA_HOSTILE's row): removal for a body that will not
	# attack into us, and only for one. Hung on a creature of theirs that
	# swings freely it is first strike and trample for them, so their loop
	# below keeps to the bodies [method _conscription_kills] answers for.
	# And with nothing of theirs worth it, the owner's exception: our own
	# big attacker that lacks trample, when the declaration itself says it
	# would swing with the gifts ([method _conscription_host]).
	var conscripts := harmful and profile.fits_auras and source.data.is_aura() \
		and EffectIntent.aura_conscripts(source.data)
	var best: CardInstance = null
	var best_value := -1.0
	for scan_pid in pools:
		for inst in game.players[scan_pid].battlefield:
			var ref := TargetRef.card(inst)
			if not game.target_legal_at(spec, ref, source, x_value, earlier):
				continue
			if _already_chosen(ref, earlier):
				continue   # "two target creatures" are two DIFFERENT ones (CR 601.2c)
			if conscripts and scan_pid != pid and not _conscription_kills(game, inst):
				continue
			# NAMED IS DEAD (Pack 8, 2026-10-03, forecasts_tactics): a
			# Skulking Ghost of ours is sacrificed by the aura or the pump
			# meant to help it — never offered; one of theirs dies to the
			# naming itself, whatever the damage.
			var fragile := profile.forecasts_tactics and inst.is_creature() \
				and MIRAGE_TACTICS.dies_when_targeted(inst, game)
			if fragile and inst.controller_id == pid:
				continue
			# Campaign fix-ai-a (forecasts_tactics). OUR OWN BODY IN A
			# PARTNER'S SLOT (w6-12): a KNOWN harmful slot bound to an
			# earlier pick shops our side too, and Cone of Flame's "another
			# target" and "a third target" took our Hill Giant and Gray Ogre
			# to deal one damage to an empty board's controller — ours only
			# when giving it up is worth it ([method _worth_giving_up]).
			# THE ESCAPE (w6-11): nor one of theirs that leaves in response.
			if harmful and profile.forecasts_tactics and intent != null and not intent.unknown \
					and inst.controller_id == pid \
					and not _worth_giving_up(game, source, effect, inst, x_value):
				continue
			if harmful and not fragile and _escapes_on_demand(game, inst):
				continue
			# Don't waste damage — fixed or X — on what it can't kill.
			# ...unless it costs them permanents (their Negator,
			# negator_reads.gd, reads_negators): then the toll is its worth.
			var toll := 0.0
			if harmful and intent != null and intent.damage_at(x_value) > 0 \
					and inst.is_creature() and not fragile:
				var killed := _kills_by_damage(game, source, intent, inst, x_value)
				if not (intent.removes or intent.bounces):
					toll = NEGATOR_READS.toll(game, self, intent.damage_at(x_value), inst, killed, source)
				if not killed and toll <= 0.0:
					continue
				if not killed:
					toll -= _victim_value(game, inst)   # it lives: only the toll is taken
			# ...and don't waste a TAP on what it costs nothing to tap.
			if intent != null and intent.is_tap_utility() \
					and not _tap_denies_something(game, inst):
				continue
			# ...and don't hang an aura on a creature it gives nothing
			# to — a keyword it has, or an attacker's gift (vigilance,
			# fear, landwalk) to a Wall: the owner's Eternal Warrior on
			# a Wall of Swords (2026-09-08). See EffectIntent.aura_fits.
			if not harmful and profile.fits_auras and source.data.is_aura() \
					and not EffectIntent.aura_fits(source.data, inst):
				continue
			# ...and never an aura whose OWN toughness loss kills the body
			# it is meant to help (the Mirage bug pass, 2026-10-04,
			# forecasts_tactics): Grave Servitude's +3/-1 and Coils of the
			# Medusa's +1/-1 on our Llanowar Elves (CR 704.5f).
			# The WORST clause of the aura is the one asked (Pack 9,
			# 2026-10-06): Tahngarth's Rage's "-2/-1" when not attacking,
			# not its "+3/+0" ([method EffectIntent.aura_worst_toughness]).
			if not harmful and profile.forecasts_tactics and source.data.is_aura() \
					and inst.is_creature() \
					and inst.cur_toughness + mini(MIRAGE_TACTICS.aura_pump(source.data).y,
						EffectIntent.aura_worst_toughness(source.data)) <= inst.damage:
				continue
			# ...and never an aura that ANIMATES its host at a size of
			# nothing (campaign fix-ai-c, w1-6): Animate Artifact on our
			# own Mox is a 0/0 that dies with it (CR 704.5f).
			if not harmful and _animates_to_nothing(source.data, inst):
				continue
			# ...and never the SAME aura twice on one host, ours or theirs:
			# the owner's second Regeneration on a creature already
			# wearing one (2026-09-28). A pump is a quantity and two are
			# twice as much; an ability, a keyword, a "can't" the host has
			# once it has it. See EffectIntent.aura_repeats.
			if profile.holds_repeats and source.data.is_aura() \
					and EffectIntent.aura_repeats(source.data, inst, game):
				continue
			# Their permanents by what taking them costs THEM (a Stone
			# Rain on the only Swamp, not the fourth Mountain); ours by
			# the flat board scale.
			var value := _victim_value(game, inst) + toll if harmful \
				else Evaluator.permanent_value(inst, profile)
			if value > best_value:
				best = inst
				best_value = value
		if best != null:
			break
	if best != null:
		return TargetRef.card(best)
	if conscripts:
		var host := _conscription_host(game, source, spec, x_value, earlier)
		if host != null:
			return TargetRef.card(host)
	# THE LIABILITY (2026-09-09, AiProfile.prices_liabilities), and the
	# LAST thing this picker tries, because their board comes first: with
	# nothing of theirs worth taking, is one of OURS worth giving up? A
	# permanent the evaluator prices below zero that this spell would
	# actually take off the table ([method _worth_giving_up]) — the tapped
	# Mana Vault we cannot pay {4} for, and the Detonate in hand. Off (and
	# before 2026-09-09) this block finds nothing, because nothing prices
	# below zero, so the picker could never name one of ours for a KNOWN
	# harmful effect and the owner's Detonate had to come through the
	# unknown-effect fallback above.
	if harmful and profile.prices_liabilities:
		var relief := 0.0
		for inst in game.players[pid].battlefield:
			var ref := TargetRef.card(inst)
			if not game.target_legal_at(spec, ref, source, x_value, earlier):
				continue
			if _already_chosen(ref, earlier):
				continue
			if not _worth_giving_up(game, source, effect, inst, x_value):
				continue
			var value := -_own_value(game, inst)
			if value > relief:
				best = inst
				relief = value
		if best != null:
			return TargetRef.card(best)
	# Harmful any-target with no creature worth hitting: go to the face if
	# the spec allows players.
	if harmful and spec.kind == TargetSpec.Kind.ANY \
			and game.target_legal_at(spec, TargetRef.player(opponent), source,
				x_value, earlier):
		return TargetRef.player(opponent)
	return null


## THE CONSCRIPTION AS REMOVAL (2026-09-25). Would an aura that destroys
## its host "if it didn't attack this turn" actually take [param theirs]
## off the table? Yes when it cannot attack at all — a Wall, a body under
## a "can't attack" — and otherwise only when some untapped creature of
## ours can block it, SURVIVE its hit (the aura gives it first strike, so
## the hit lands first and lands whole: a blocker that would trade with
## it today is a blocker that dies for nothing tomorrow) and kill it. A
## creature that walks through our board every turn is not a threat this
## card removes; it is a threat this card arms.
func _conscription_kills(game: MtgGame, theirs: CardInstance) -> bool:
	if not theirs.is_creature():
		return false
	if theirs.cur_cant_attack or theirs.has_keyword(Mtg.Keyword.DEFENDER):
		return true
	var grows := _pump_reach(game, theirs)
	for blocker in game.players[pid].battlefield:
		if not blocker.is_creature() or blocker.tapped:
			continue
		if CombatState.block_illegality(game, blocker, theirs, pid, true, pid) != "":
			continue
		if blocker.cur_toughness - blocker.damage \
				<= _damage_after_prevention(theirs, blocker, grows):
			continue
		if _dies_to(game, theirs, blocker):
			return true
	return false


## THE OWNER'S EXCEPTION (2026-09-25): the creature of our OWN a
## conscription aura may go on — *"only if trample and first strike would
## gain critical advantage (especially trample for creatures with large
## power, 4 and above lets say…)"*. So: our first main phase (the aura
## must have an attack to send its host into before the end step
## destroys it), a body of at least [constant CONSCRIPTION_POWER] power
## that lacks trample where the aura grants it, and the declaration
## itself — the aura's keywords granted under the journal and unmade,
## as [method _would_attack_once_animated] asks it — says it would
## attack. The most valuable such body; null when there is none, and the
## aura waits in hand for a turn that has one.
func _conscription_host(game: MtgGame, source: CardInstance, spec: TargetSpec,
		x_value: int, earlier: Array) -> CardInstance:
	if game.active_player != pid or game.current_step() != Mtg.Step.MAIN1:
		return null
	var keywords: Array = []
	for gift in EffectIntent.aura_gifts(source.data):
		if int(gift["keyword"]) >= 0:
			keywords.append(int(gift["keyword"]))
	if not keywords.has(Mtg.Keyword.TRAMPLE):
		return null
	var defender := game.opponent_of(pid)
	var best: CardInstance = null
	for inst in game.players[pid].battlefield:
		if not inst.is_creature() or inst.cur_power < CONSCRIPTION_POWER \
				or inst.has_keyword(Mtg.Keyword.TRAMPLE):
			continue
		var ref := TargetRef.card(inst)
		if not game.target_legal_at(spec, ref, source, x_value, earlier) \
				or _already_chosen(ref, earlier):
			continue
		if CombatState.attack_illegality(game, inst, defender) != "":
			continue
		if best != null and Evaluator.permanent_value(inst, profile) \
				<= Evaluator.permanent_value(best, profile):
			continue
		if _would_attack_with(game, inst, keywords, defender):
			best = inst
	return best


## Would the declaration send [param inst] once it has [param keywords]
## until end of turn? The deterministic half of the declaration under the
## journal, exactly as [method _would_attack_once_animated] asks it.
func _would_attack_with(game: MtgGame, inst: CardInstance, keywords: Array,
		defender: int) -> bool:
	var owned := game.undo_log == null
	var mark := game.make_mark()
	game.continuous.add_until_eot_keywords(inst.id, keywords)
	game.recalculate()
	var would := false
	var candidates := _attack_candidates(game, defender)
	if candidates.has(inst):
		would = _attack_choice(game, candidates, defender).has(inst.id)
	game.unmake_to(mark)
	if owned:
		game.end_search()
	return would


## THE ONE DOOR (2026-09-09, [member AiProfile.prices_liabilities] and
## [member AiProfile.spares_own]): may this harmful effect of ours be
## pointed at [param mine], a permanent of our OWN?
##
## Two things have to be true and neither is a card's name. The evaluator
## has to price giving it up BELOW ZERO ([method _own_value] — the
## liability reading, off before 2026-09-09 and off on the null arm, where
## nothing ever prices below zero and this answers false for everything).
## And the effect has to actually RELIEVE us of it: a destroy, an exile or
## a bounce takes the permanent off the table, and damage does when it
## kills; a TAP does not — our dead Mana Vault is already tapped, and
## tapping it again is the padding this rule was written against.
func _worth_giving_up(game: MtgGame, source: CardInstance, effect: EffectBase,
		mine: CardInstance, x_value := 0) -> bool:
	if mine == null or effect == null:
		return false
	if _own_value(game, mine) >= 0.0:
		return false
	var intent := EffectIntent.read([effect], source.data.card_name)
	if intent.removes or intent.bounces:
		return true
	return intent.damage_at(x_value) > 0 and mine.is_creature() \
		and intent.kills(mine, x_value)


## Is [param ref] already among the refs picked for the earlier slots?
static func _already_chosen(ref: TargetRef, earlier: Array) -> bool:
	for c in earlier:
		if c.same_object(ref):
			return true
	return false


## False when [param effects] are landwalk grants and nothing else (Part
## Water's "X target creatures gain islandwalk") and the opponent controls
## no land of any type they grant — the walk walks past nothing. True for
## every other spell.
func _landwalk_finds_land(game: MtgGame, effects: Array) -> bool:
	var types: Array[String] = []
	for e in effects:
		if not e is GrantLandwalkEffect:
			return true
		types.append_array((e as GrantLandwalkEffect).land_types)
	if types.is_empty():
		return true
	for land in game.players[game.opponent_of(pid)].battlefield:
		if not land.is_land():
			continue
		for kind in types:
			if land.has_subtype(kind):
				return true
	return false


func _is_harmful(source: CardInstance, effect: EffectBase) -> bool:
	return harms(source.data, effect, profile.forecasts_tactics)


## The same reading for any seat (2026-12-30: a controller's pointer starts on
## the opponent's side for a spell that harms, [PadTable]).
static func harms(data: CardData, effect: EffectBase, forecasts := true) -> bool:
	if effect != null and effect.ai_helpful:
		return false   # the card said so (EffectBase.helpful)
	if data.is_aura():
		# AN AURA HAS NO SPELL EFFECTS. Everything it does lives in
		# Callables this code cannot look inside, so which side of the
		# table it belongs on is stated as DATA, in one place, for the
		# whole pool: [method EffectIntent.aura_aim]. This used to be a
		# four-name list inlined right here, which made the other 73 auras
		# in the pool "helpful" and aimed every one of them at our own
		# board — Psychic Venom on our own Island included (2026-09-04).
		return EffectIntent.aura_aim(data) == EffectIntent.Aim.HOSTILE
	if effect is DamageEffect or effect is DestroyEffect or effect is TapEffect \
			or effect is MillEffect:
		return true
	# A pump is help only while it takes nothing (2026-10-03): Shrink's
	# PumpEffect(-5, 0) is a PumpEffect, and it was aimed at our own
	# Craw Wurm. The same line [method EffectIntent.shrinks] draws.
	if effect is PumpEffect:
		return effect.toughness < 0 or (effect.power < 0 and effect.toughness <= 0)
	# A LIFE LOSS AIMED AT A PLAYER is harm (Pack 8, 2026-10-03,
	# forecasts_tactics): Kaervek's Spite's GainLifeEffect(-5) was aimed
	# at its own caster. See [member EffectIntent.life_loss].
	if effect is GainLifeEffect and forecasts \
			and effect.amount < 0 and not effect.use_x and effect.target_spec != null:
		return true
	if effect is DrawEffect or effect is GainLifeEffect or effect is UntapEffect:
		return false
	# A LANDWALK IS A GIFT to the creature that gets it (bug hunt 2026-10-21):
	# the reader below has no arm for it and calls it removal-shaped, so
	# Part Water gave THEIR two Grizzly Bears islandwalk while we
	# controlled the Islands they walked past.
	if effect is GrantLandwalkEffect:
		return false
	# A PRINTED GIFT the reader has no model for ("Target creature gets
	# +0/+X …"; spell_timing.gd `trick_of`, forecasts_tactics).
	if forecasts and effect != null and SPELL_TIMING.aims_home(data):
		return false
	# Card-local custom effects: ask the READER, which knows the ones the
	# CARD_LOCAL table names (a Twiddle taps, so it points across the
	# table) and falls back to removal-shaped for the rest — the common
	# case in this pool (Swords, Psionic Blast, Drain Life...).
	return EffectIntent.read([effect], data.card_name).is_harmful()


# ================================================ the 1997 damage windows --
#
# `Duel.hlp`, topic **Damage Dealing**: *"any damage dealing step during
# which damage is dealt is followed by a damage prevention step, during
# which both players can use effects that prevent and redirect damage.
# also, creatures killed or destroyed during combat can be regenerated."*
# Two windows, two questions, and until this landed the AI answered both
# with "no" — which made the fork a one-sided buff rather than a ruleset
# (`docs/ROADMAP.md`, closed 2026-09-01).
#
# ALL of it scales off [AiProfile] and nothing else. There is no second
# difficulty concept and no knob of its own:
#   * `holds_instants` decides whether this seat uses the window AT ALL;
#   * `mistake_chance` fumbles a window the same way it fumbles a cast;
#   * `chump_threshold` is the life line at which damage to the face is
#     worth a card, because that is already what it means;
#   * `aggression` tilts that line, because it already tilts every other
#     risk this file takes.
# Every roll is on `game.rng`, so a seeded duel replays its windows.


## Does this seat want the 1997 damage-prevention window (§6.8)?
##
## [member AiProfile.holds_instants] and nothing else, because the window
## IS the reactive game: a priority round in the middle of damage whose
## only legal actions are fast effects. The Apprentice's whole feel is
## phase-1, my-turn-only Magic (`holds_instants = false`), so it plays on
## under the modern automatic prevention even with the fork on — a
## weakness, exactly like the counterspells it also never holds up, and
## not a different set of rules.
func wants_damage_prevention_window() -> bool:
	return profile.holds_instants


## ONE ANSWER AT A TIME. An answer this seat has already put on the chain
## has not resolved yet, so nothing it changes is visible: the packet still
## reads its full [method DamagePacket.remaining], and the creature still
## has no regeneration shield. Without this the AI would buy the same
## prevention over and over until its mana ran out — legal (*"you may use
## the Circle on the same damage more than once"*) and pure waste. Let it
## resolve; the window is still open on the other side, `_open_priority`
## runs again inside it, and the numbers will have moved.
func _answer_on_the_chain(game: MtgGame, prevention: bool) -> bool:
	for item in game.stack:
		if item.controller != pid or item.effects.is_empty():
			continue
		var all_of_the_family := true
		for e in item.effects:
			var fits: bool = e.is_damage_prevention if prevention \
				else e.is_regeneration
			if not fits:
				all_of_the_family = false
				break
		if all_of_the_family:
			return true
	return false


## One action inside whichever window is open, or "" to leave it.
func _window_action(game: MtgGame) -> String:
	# NOTHING TO DO IN IT, NOTHING ROLLED (campaign fix-engine handover,
	# w4-3): the 1997 steps now open on public information — any card in
	# any hand — and a seat with no window effect of its own (its own hand
	# and board, [method MtgGame._has_window_effect]) passes at once,
	# without spending the game's random stream on a fumble of nothing.
	if not game._has_window_effect(pid, not game.awaiting_regeneration):
		return ""
	# One mistake roll per priority round in the window. A fumbled window
	# is a window nobody used, which is what a weak player's damage step
	# actually looks like — the same shape as `_respond_action`'s roll.
	if profile.mistake_chance > 0.0 and game.rng.randf() < profile.mistake_chance \
			and not _fumble_spares_the_pool(game):   # campaign fix-ai-c (w6-6)
		return ""
	if game.awaiting_regeneration:
		return _regeneration_action(game)
	return _prevention_action(game)


# ------------------------------------------------------------ prevention --

## Answer the WORST waiting packet we can afford to answer, or "".
## Worst first, then down the list — the biggest packet may be one nothing
## in hand can touch (a Circle of Protection: Red against a green Wurm)
## while the one beside it is exactly answerable.
func _prevention_action(game: MtgGame) -> String:
	if _answer_on_the_chain(game, true):
		return ""
	var redirected := HOMELANDS_TACTICS.redirect_pending(game, self)
	if redirected != "": return redirected
	var ranked: Array = []
	for packet in game.damage_pending:
		var worth := _packet_worth(game, packet)
		if worth > 0.0:
			ranked.append({"packet": packet, "worth": worth})
	# The packet id breaks ties: `sort_custom` is not stable, and a
	# seeded duel has to replay its windows line for line.
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["worth"]), float(b["worth"])):
			return float(a["worth"]) > float(b["worth"])
		return (a["packet"] as DamagePacket).id < (b["packet"] as DamagePacket).id)
	for row in ranked:
		var did := _spend_on_packet(game, row["packet"], float(row["worth"]))
		if did != "":
			return did
	return ""


## What answering [param packet] is worth to this seat, in the same "stat
## points" [Evaluator] prices everything else in; 0 means "not ours, or not
## worth a card".
##
## The two victims are judged differently on purpose:
##  * DAMAGE TO US is worth answering when it takes us to the profile's own
##    panic line or below — [member AiProfile.chump_threshold] already
##    means *"how low before I start spending bodies to survive"*, and this
##    is the same question one step earlier. Above the line, 20 life can
##    afford three damage and a Circle is worth more next turn.
##  * DAMAGE TO OUR CREATURE is worth answering only when it would actually
##    KILL it. "Not speculatively" is the brief's word and `Duel.hlp`'s
##    sense: a 6/4 that takes 2 has lost nothing the prevention step could
##    have saved.
func _packet_worth(game: MtgGame, packet: DamagePacket) -> float:
	if packet == null or packet.target == null or packet.remaining() <= 0:
		return 0.0
	var uncovered := _uncovered(game, packet)
	if uncovered <= 0:
		return 0.0                # a pool already answers it
	if packet.target.is_player:
		if packet.target.player_id != pid:
			return 0.0            # the opponent's damage is their problem
		var after: int = game.players[pid].life - uncovered
		if after <= 0:
			return LETHAL_WORTH   # nothing else on the table matters
		# THE PANIC LINE, tilted by aggression. `1.5 - aggression` is 1.0 at
		# the balanced 0.5, so the Sorcerer and Wizard use their threshold
		# as printed; the Magician's 0.6 shaves it to 4 x 0.9 = 3.6 and a
		# recklessly high aggression would shave it further. The tilt runs
		# the same direction it does in combat: more aggression, less
		# defending.
		if after > profile.chump_threshold * (1.5 - profile.aggression):
			return 0.0
		return uncovered * Evaluator.W_LIFE + FACE_URGENCY
	var inst := game.find_instance(packet.target.instance_id)
	if inst == null or inst.controller_id != pid \
			or inst.zone != Mtg.Zone.BATTLEFIELD:
		return 0.0
	if inst.cur_indestructible or inst.cur_toughness <= 0:
		return 0.0
	if inst.damage + uncovered < inst.cur_toughness:
		return 0.0                # it survives: nothing to save
	return Evaluator.permanent_value(inst, profile)


## What a packet that KILLS US is worth. Bigger than anything
## [Evaluator] can price, because there is no next turn to spend the card
## in.
const LETHAL_WORTH := 1000.0

## What crossing the panic line is worth on top of the life itself — the
## value of one middling creature ([method Evaluator.permanent_value] of a
## 2/2 is 4.0), so a Circle activation clears the price of a card by the
## time we are that low.
const FACE_URGENCY := 4.0


## Spend the CHEAPEST effect that actually covers [param packet], or "".
##
## Two families reach a packet that is already on the table:
##  * one that TARGETS THE DAMAGE — the Circles of Protection, whose 1997
##    form names exactly one packet;
##  * a prevention POOL aimed at that packet's victim (Healing Salve's
##    second mode, Samite Healer), which `_land_damage` draws down when the
##    window closes.
##
## With `forecasts_tactics`, a whole-combat Fog also reaches pending combat
## packets: the engine rechecks global prevention when they land. The null
## arm preserves the earlier packet-family restriction.
##
## [param worth] is what answering this packet is worth (see
## [method _packet_worth]); a card out of HAND has to be worth less than
## that to be spent, and so does an ability's RIDER — the body, the
## counter, the discard a shield charges on top of its mana (2026-09-17).
## An ability that charges none of them costs no card and only has to be
## available and affordable, which is what it was read as before the
## riders were priced.
func _spend_on_packet(game: MtgGame, packet: DamagePacket, worth: float) -> String:
	var best: Dictionary = {}
	# Guardian Angel's rider on the victim: no card, {1} a point, so it is
	# priced at the points still uncovered and bought all at once.
	var victim := _victim_ref(packet)
	var rider_points := _points_to_save(game, packet)
	if rider_points > 0 and not game.paid_prevention_for(pid, victim).is_empty():
		best = {"price": float(rider_points), "inst": null, "index": -2,
			"effects": [], "mode": 0}
	for inst in game.players[pid].battlefield:
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if not _effects_answer(game, ability.effects, packet, inst):
				continue
			# THE GATE, AND THE RIDER'S PRICE (2026-09-17). [method
			# _regenerate] is this routine for the OTHER window and has
			# asked both since it was written; this one ranked a shield by
			# its MANA alone. A Pentagram of the Ages already tapped was
			# therefore bought — four lands tapped, then `activate_ability`
			# answering "is already tapped", and the mana left to burn —
			# and a Wandering Mage's `{B}` put a -1/-1 counter on one of
			# ours for a packet the body was worth more than.
			if not _ability_available(game, inst, index, true):
				continue
			var rider := _sacrifice_price(game, inst, ability) \
				+ _discard_price(game, ability)
			if rider > 0.0 and rider >= worth:
				continue
			var price: float = ability.cost.mana_value() + rider
			if not best.is_empty() and float(best["price"]) <= price:
				continue
			best = {"price": price, "inst": inst, "index": index,
				"effects": ability.effects, "mode": 0}
	for inst in game.players[pid].hand:
		# INSTANTS only, the same gate `_cast_response` uses: the window is
		# a priority round in the middle of a step, so anything else is
		# refused by `cast_spell` AFTER `_plan_and_pay` has already tapped
		# for it.
		if not inst.is_type(Mtg.CardType.INSTANT):
			continue
		# A card is a card: only spend one when the packet is worth more
		# than the card is (the same currency the discard picker uses).
		if Evaluator.card_value(inst.data) > worth:
			continue
		var shapes: Array = [{"effects": inst.data.spell_effects, "mode": 0}]
		if inst.data.is_modal():
			shapes = []
			for m in inst.data.modes.size():
				shapes.append({"effects": inst.data.modes[m]["effects"], "mode": m})
		for shape in shapes:
			if not _effects_answer(game, shape["effects"], packet, inst):
				continue
			var price: float = inst.data.cost.mana_value()
			if profile.forecasts_tactics and not inst.data.modes.is_empty() and not inst.data.modes.back().get("payment", {}).is_empty():
				var aim := _window_targets(game, shape.effects, packet, inst)
				if game.cast_refusal(pid, inst, aim, 0, int(shape.mode)) != "": continue
				var pay := game.spell_payment(pid, inst.data, 0, maxi(1, aim.size()), inst, int(shape.mode))
				if not ALLIANCES_TACTICS.affordable(game, pid, pay): continue
				price = float(pay.cost.mana_value() + pay.extra)
				var pitch := inst.data.payment_option(int(shape.mode))
				if int(pitch.get("exile_color", 0)) != 0:
					var card_price := INF
					for card in game.pitch_candidates(pid, inst, int(shape.mode)): card_price = minf(card_price, Evaluator.card_value(card.data))
					price += card_price
				if price > worth: continue
			if not best.is_empty() and float(best["price"]) <= price:
				continue
			best = {"price": price, "inst": inst, "index": -1,
				"effects": shape["effects"], "mode": shape["mode"]}
	if best.is_empty():
		return ""
	if int(best["index"]) == -2:
		return _buy_prevention(game, victim, rider_points)
	var source: CardInstance = best["inst"]
	var targets := _window_targets(game, best["effects"], packet, source)
	if int(best["index"]) >= 0:
		var ability: ActivatedAbility = source.cur_activated_abilities[best["index"]]
		# Asked before it pays, like the window's cast below (review
		# 2026-11-21): an activation the engine would refuse — its timing,
		# a ban, a spent once-a-turn — used to leave the mana floating.
		if game.ability_announce_refusal(pid, source, int(best["index"])) != "":
			return ""
		if not _plan_and_pay(game, ability.cost, _ability_extra(game, pid, source, ability),
				[], _spared_for(game, source, ability, targets)):
			return ""
		if game.activate_ability(pid, source, best["index"], targets) != "":
			return ""
		return "prevents %d from %s with %s" % [packet.remaining(),
			_packet_source_name(packet), source.data.card_name]
	# The window's own cast asks before it pays, like every other cast in
	# this file (the class-4 fix of 2026-09-05).
	if game.cast_refusal(pid, source, targets, 0, int(best["mode"])) != "":
		return ""
	var pay := game.spell_payment(pid, source.data, 0, maxi(1, targets.size()), source, int(best.mode))
	if not _plan_and_pay(game, pay.cost, pay.extra, pay.usage): return ""
	if game.cast_spell(pid, source, targets, 0, int(best["mode"])) != "":
		return ""
	return "answers %d from %s with %s" % [packet.remaining(),
		_packet_source_name(packet), source.data.card_name]


## Can these effects, as a set, actually reduce [param packet]?
##
## Every one of them must be of the window's family — `Duel.hlp` is a
## whitelist, *"No other kind of fast effects or spells are permitted"* —
## and at least one must REACH this packet. Limited to a single effect,
## because a two-effect prevention card would need a target list this
## routine does not build; no card in the 1997 pool is one.
func _effects_answer(game: MtgGame, effects: Array, packet: DamagePacket,
		source: CardInstance) -> bool:
	if effects.size() != 1:
		return false
	var e: EffectBase = effects[0]
	if not e.is_damage_prevention:
		return false
	# Reverse Damage names a source rather than targeting a packet. The
	# existing holds_instants/window policy may spend it to protect us,
	# never a creature; the shared ordered source chooser names the threat.
	if source.data.card_name == "Reverse Damage":
		return packet.target.is_player and packet.target.player_id == pid \
			and packet.source != null
	if source.data.card_name == "Reverse Polarity":
		return packet.target.is_player and packet.target.player_id == pid \
			and packet.source != null and packet.source.is_type(Mtg.CardType.ARTIFACT)
	if source.data.card_name == "Dark Sphere":
		return packet.target.is_player and packet.target.player_id == pid \
			and packet.remaining() >= 2 and packet.source != null
	if source.data.card_name == "Simulacrum":
		return packet.target.is_player and packet.target.player_id == pid \
			and not e.target_spec.legal_targets(game, source).is_empty()
	if source.data.card_name == "Jade Monolith":
		# A saved creature is not worth redirecting lethal damage to ourselves.
		return not packet.target.is_player and game.players[pid].life > _pending_player_risk(game) + packet.remaining() \
			and e.target_spec.is_legal(game, _victim_ref(packet), source)
	if profile.forecasts_tactics:
		if not packet.target.is_player:
			var victim := game.find_instance(packet.target.instance_id)
			if victim != null and victim.damage_unpreventable_this_turn:
				return false
		if e is PreventCombatDamageEffect and not e.targeted_mode:
			return packet.is_combat and not game.combat_damage_prevented
	# THE SOURCE SHIELD (Pack 8, forecasts_tactics): Circle of Despair,
	# Honorable Passage, Shadowbane — the Circle's answer for whatever
	# victim the shield covers (mirage_tactics.gd `shield_covers`).
	if profile.forecasts_tactics and e is SourceShieldEffect:
		return MIRAGE_TACTICS.shield_covers(game, e, source, _victim_ref(packet), pid)
	if e is PreventDamageShieldEffect:
		# The 1997 Circle: it names the packet, so the packet has to be one
		# it may name.
		return e.target_spec != null \
			and e.target_spec.is_legal(game, TargetRef.damage(packet), source)
	if e is PreventDamageEffect:
		# A pool on the victim. Untargeted "…dealt to you" reaches us only.
		if e.controller_mode:
			return packet.target.is_player and packet.target.player_id == pid
		return e.target_spec != null \
			and e.target_spec.is_legal(game, _victim_ref(packet), source)
	return false


## The target list for the effect chosen by [method _spend_on_packet]:
## the PACKET for a Circle, the packet's VICTIM for a pool, nothing for an
## untargeted one.
func _window_targets(game: MtgGame, effects: Array, packet: DamagePacket,
		source: CardInstance) -> Array:
	var e: EffectBase = effects[0]
	if e.target_spec == null:
		return []
	if source.data.card_name == "Simulacrum":
		var choices := e.target_spec.legal_targets(game, source)
		var incoming := game.players[pid].damage_taken_this_turn
		for pending in game.damage_pending:
			if pending.target.is_player and pending.target.player_id == pid:
				incoming += pending.remaining()
		choices.sort_custom(func(a: TargetRef, b: TargetRef) -> bool:
			var ca := game.find_instance(a.instance_id)
			var cb := game.find_instance(b.instance_id)
			# Prefer a survivor, then the least valuable loss, using public state.
			var va := 0.0 if ca.cur_toughness - ca.damage > incoming else Evaluator.permanent_value(ca, profile)
			var vb := 0.0 if cb.cur_toughness - cb.damage > incoming else Evaluator.permanent_value(cb, profile)
			return ca.id < cb.id if is_equal_approx(va, vb) else va < vb)
		return [] if choices.is_empty() else [choices[0]]
	if e.target_spec.kind == TargetSpec.Kind.DAMAGE:
		return [TargetRef.damage(packet)]
	var victim := _victim_ref(packet)
	if not e.target_spec.is_legal(game, victim, source):
		return []
	return [victim]


## A fresh ref for whatever the packet is aimed at. Fresh rather than the
## packet's own, because [member TargetRef.amount] rides on that one and a
## divided effect would read it.
func _victim_ref(packet: DamagePacket) -> TargetRef:
	if packet.target.is_player:
		return TargetRef.player(packet.target.player_id)
	var ref := TargetRef.new()
	ref.instance_id = packet.target.instance_id
	return ref


func _packet_source_name(packet: DamagePacket) -> String:
	return "?" if packet.source == null else packet.source.data.card_name


## What [param packet] would still deal once the prevention POOL already
## sitting on its victim is drawn down — a Healing Salve that resolved
## earlier in this window, a Guardian Angel point bought a moment ago.
## The packet itself still reads its full [method DamagePacket.remaining]
## (pools are spent when the damage LANDS), so without this the AI would
## answer the same packet twice.
## Conservative public total, including redirects already committed to us.
## Do not spend one prevention pool separately against every packet.
func _pending_player_risk(game: MtgGame) -> int:
	var total := 0
	for pending in game.damage_pending:
		if pending.target.is_player:
			if pending.target.player_id == pid:
				total += pending.remaining()
		else:
			var victim := game.find_instance(pending.target.instance_id)
			if victim != null and victim.damage_redirects > 0 \
					and victim.damage_redirect_sources.has(pending.source_id()) \
					and victim.damage_redirect_to_for(pending.source_id()) == pid:
				total += pending.remaining()
	return total


func _uncovered(game: MtgGame, packet: DamagePacket) -> int:
	if profile.forecasts_tactics and game._damage_prevented_before_gates(
			packet.source, packet.target, packet.is_combat):
		return 0
	var pool := 0
	if packet.target.is_player:
		var player := game.players[packet.target.player_id]
		if not packet.retroactive_heals.is_empty(): return 0
		if packet.source != null and player.reverse_damage_sources.has(packet.source.id):
			return 0 # the one-shot source shield is spent when damage lands
		pool = player.damage_prevention
	else:
		var inst := game.find_instance(packet.target.instance_id)
		if inst != null:
			if packet.source != null and inst.damage_redirects > 0 \
					and inst.damage_redirect_sources.has(packet.source.id): return 0
			if profile.forecasts_tactics and inst.damage_unpreventable_this_turn:
				return packet.remaining()
			pool = inst.prevention
	return maxi(packet.remaining() - pool, 0)


## How many points of a per-point prevention (Guardian Angel's rider)
## turn [param packet] from a loss into nothing lost: for a creature the
## points that keep it at less than lethal damage, for us the whole of
## what is uncovered — the same whole-packet answer a Circle gives, since
## the packet is only worth answering at the panic line or below.
func _points_to_save(game: MtgGame, packet: DamagePacket) -> int:
	var uncovered := _uncovered(game, packet)
	if uncovered <= 0:
		return 0
	if packet.target.is_player:
		return uncovered
	var inst := game.find_instance(packet.target.instance_id)
	if inst == null:
		return 0
	return clampi(inst.damage + uncovered - inst.cur_toughness + 1, 0, uncovered)


# ---------------------------------------------------------- regeneration --

## `Duel.hlp`, topic **Regeneration**: *"You can use regeneration ONLY at
## the time when a creature is about to go to the graveyard."* So this
## never shields speculatively — the engine has already worked out who is
## dying and put them in [member MtgGame.regeneration_candidates], and this
## saves the most valuable of ours that we can pay for.
func _regeneration_action(game: MtgGame) -> String:
	if _answer_on_the_chain(game, false):
		return ""
	var doomed: Array[CardInstance] = []
	for id in game.regeneration_candidates:
		var inst := game.find_instance(id)
		if inst == null or inst.controller_id != pid:
			continue
		if inst.regeneration_shields > 0:
			continue          # already saved this window
		doomed.append(inst)
	# Instance id breaks ties, for the reason `_prevention_action` gives.
	doomed.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var va := Evaluator.permanent_value(a, profile)
		var vb := Evaluator.permanent_value(b, profile)
		return a.id < b.id if is_equal_approx(va, vb) else va > vb)
	for victim in doomed:
		var did := _regenerate(game, victim)
		if did != "":
			return did
	return ""


## Shield [param victim] with the cheapest regeneration this seat holds —
## its own ability first (Drudge Skeletons), then somebody else's targeted
## one (Niall Silvain), then a spell (Death Ward, whose
## `Illegal target (not dying).` is only expressible inside this window).
func _regenerate(game: MtgGame, victim: CardInstance) -> String:
	var best: Dictionary = {}
	for inst in game.players[pid].battlefield:
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if not _effects_regenerate(game, ability.effects, victim, inst):
				continue
			if not _ability_available(game, inst, index, true): continue
			var rider := _sacrifice_price(game, inst, ability) + _discard_price(game, ability)
			if rider > 0.0 and rider >= _own_value(game, victim): continue
			var price: float = ability.cost.mana_value() + rider
			if not best.is_empty() and float(best["price"]) <= price:
				continue
			best = {"price": price, "inst": inst, "index": index,
				"effects": ability.effects}
	for inst in game.players[pid].hand:
		# Instants only, for the reason `_spend_on_packet` gives; modal
		# cards are skipped because no regeneration mode exists in the pool
		# and a mode index would have to be carried to the cast.
		if not inst.is_type(Mtg.CardType.INSTANT) or _choice_modal(inst.data):
			continue
		if not _effects_regenerate(game, inst.data.spell_effects, victim, inst):
			continue
		# A card for a creature: only if the creature is worth more.
		if Evaluator.card_value(inst.data) > Evaluator.permanent_value(victim, profile):
			continue
		var spell_price: float = inst.data.cost.mana_value()
		if not best.is_empty() and float(best["price"]) <= spell_price:
			continue
		best = {"price": spell_price, "inst": inst, "index": -1,
			"effects": inst.data.spell_effects}
	if best.is_empty():
		return ""
	var source: CardInstance = best["inst"]
	var effect: EffectBase = best["effects"][0]
	var targets: Array = [] if effect.target_spec == null \
		else [TargetRef.card(victim)]
	if int(best["index"]) >= 0:
		var ability: ActivatedAbility = source.cur_activated_abilities[best["index"]]
		if not _plan_and_pay(game, ability.cost, _ability_extra(game, pid, source, ability),
				[], _spared_for(game, source, ability, targets)):
			return ""
		if game.activate_ability(pid, source, best["index"], targets) != "":
			return ""
	else:
		if game.cast_refusal(pid, source, targets) != "":
			return ""
		if not _plan_and_pay(game, game.spell_cost_for(pid, source.data), game.spell_surcharge(pid, source.data)):
			return ""
		if game.cast_spell(pid, source, targets) != "":
			return ""
	return "regenerates %s" % victim.data.card_name


## Would this single effect shield [param victim]? Untargeted regeneration
## shields its own source, so it only helps when the source IS the victim.
func _effects_regenerate(game: MtgGame, effects: Array, victim: CardInstance,
		source: CardInstance) -> bool:
	if effects.size() != 1:
		return false
	var e: EffectBase = effects[0]
	if not e.is_regeneration:
		return false
	if e.target_spec == null:
		if source.data.card_name == "Thrull Retainer":
			return source.attached_to == victim.id
		# "REGENERATE ENCHANTED CREATURE" SHIELDS ITS HOST OR NOTHING (Pack 9
		# bug pass, 2026-10-06), at every rung: a Nurturing Licid that is
		# still a creature enchants nothing, and the null arm paid {G} for a
		# shield on no one. Off, an attached host stays unread as before.
		if e.ai_role == &"regenerate_host" and source.attached_to != victim.id:
			return false
		if profile.forecasts_tactics and e.ai_role == &"regenerate_host":
			var remaining := game.value_without_permanent(source, func() -> float: return float(victim.cur_toughness))
			return remaining > 0 and (game.awaiting_regeneration or victim.damage < remaining)
		return source == victim
	return e.target_spec.is_legal(game, TargetRef.card(victim), source)


# ======================================================= DecisionAgent side --

## THE OPENING HAND. Behind [member AiProfile.mulligans] the seat judges
## its hand — lands against a keep range, then whether those lands cast
## anything ([AiMulligan]); with the knob off it throws back only the
## hand with no land or nothing but land, the plain rule every agent has.
## Asked again after every redraw by whoever runs the opening (the
## OpeningWindow at the table, the Deck Lab's `--mulligan on`), and
## answering false is the keep.
func choose_mulligan(game: MtgGame, p_pid: int) -> bool:
	if profile.mulligans:
		return AiMulligan.wants_mulligan(game, p_pid)
	return super(game, p_pid)


## THE OFFER, PRICED (2026-09-11, [member AiProfile.prices_offers]) —
## the pilot's FIFTH answer, and the one it had never given.
##
## [method DecisionAgent.answer_yes_no] returns the card author's hint and
## nothing here overrode it, so every "you may pay" in the pool — 68 card
## files — was answered by whatever its author wrote as the default, which
## for a mana price is almost always "can we afford it". Four tapped Mana
## Vaults at one upkeep therefore ate a seven-mana board to untap ONE of
## them, and the seat reached its own first main phase with three mana and
## a Fireball it could no longer point anywhere (the knob's own docs carry
## the probe).
##
## THE ANSWER CAN ONLY EVER GO FROM YES TO NO, and that is a rule and not
## an accident. A hint of NO is the card author's own refusal — Island
## Sanctuary's `_worth_it`, Visions' `false`, Season of the Witch's life
## test — and reading a printed question is no reason to overturn one
## upward. It also makes the null trivial: with the knob off this method
## is [method DecisionAgent.answer_yes_no], byte for byte.
##
## WHAT IS PRICED IS ONE SHAPE, and [member AiProfile.prices_offers] says
## why the other four in the survey are not: an offer's two halves are
## comparable only in the SAME CURRENCY at the SAME BEAT, and a mana price
## against a MANA SOURCE is the one pair in the pool that is — whether the
## question is an untap (a Mana Vault's own {4} for the {C}{C}{C} it
## makes) or a rent (an Energy Flux's {2} a turn for a Mox that makes
## one). Everything else is a stock against a stream, which needs the
## horizon this engine has now refused four times.
##
## AND THE BEAT IS HALF OF THAT SENTENCE, not a detail of it ([constant
## OFFER_BEATS]). A price charged at a beat that comes round on its own is
## a RENT: pay {4} this upkeep, have {C}{C}{C} this upkeep, be asked again
## next upkeep, and the mana on both sides is the same turn's. A price
## asked anywhere else is a one-off that buys the permanent outright — a
## Scarwood Bandits offering {2} rather than take a Mox is the stock
## against the stream all over again, in the other direction, so it is
## left to its author's hint.
func cumulative_upkeep_hint(game: MtgGame, p_pid: int, source: CardInstance,
		cost: ManaCost, life: int, lands: int) -> bool:
	# THE MANA THAT BURNS (campaign 2026-10-12 f-aiA, b5-7, forecasts_tactics):
	# a payment whose taps leave mana floating loses that life at the end
	# of the upkeep under a mana-burn rule ([method _upkeep_burn]) — a
	# Karoo's {C} under seven green for an Uktabi Efreet. A burn that is our
	# last life is never paid, at any rung.
	var burn := _upkeep_burn(game, cost) if p_pid == pid else 0
	if burn > 0 and burn + life >= game.players[pid].life:
		return false
	if p_pid != pid or not profile.prices_offers:
		return super(game, p_pid, source, cost, life, lands)
	var me := game.players[pid]
	if me.life <= life: return false
	# Sacrificing Grandeur can itself lose the game. This is public rules
	# text, not a prediction of an unseen card or an opponent's decision.
	if source.data.card_name == "Illusions of Grandeur" and me.life <= 20: return true
	if source.data.card_name == "Glacial Chasm":
		var pressure := 0
		for enemy in game.players[1 - pid].battlefield:
			if enemy.is_creature() and not enemy.has_keyword(Mtg.Keyword.DEFENDER): pressure += maxi(0, enemy.cur_power)
		if pressure >= me.life: return true
	var value := _own_value(game, source)
	var price := cost.mana_value() * 0.75 + life * _life_price(me.life) + lands * Evaluator.W_LANDS
	price += float(burn) * minf(_life_price(me.life), Evaluator.W_LIFE)   # b5-7
	return value >= price


## ECHO, PAID OR LET GO (Pack 10, CR 702.30a; [member
## AiProfile.forecasts_tactics]): our permanent's worth to our side against
## the echo priced like a rent, the cast this turn it would cost us and the
## mana it would burn — a creature whose worth was its arrival is let go
## (urza_spells.gd `echo_choice`). Gate off: [method DecisionAgent.echo_hint],
## every affordable echo paid, as before Pack 10.
func echo_hint(game: MtgGame, p_pid: int, source: CardInstance, cost: ManaCost) -> bool:
	if p_pid == pid:
		var pay: Variant = URZA_SPELLS.echo_choice(game, self, source, cost)
		if pay != null:
			return bool(pay)
	return super(game, p_pid, source, cost)

func answer_option(game: MtgGame, p_pid: int, prompt: String, options: Array[String], hint: int) -> int:
	var commanded: int = SPELL_TIMING.command_option(game, self, p_pid, prompt, options)   # the play of a seat we command (command_reads.gd)
	if commanded >= 0: return commanded
	# THE WISH (2026-12-09, wish_reads.gd): Ring of Ma'rûf's card, the one
	# that wins, saves, pays for the hand or is the biggest body castable.
	if p_pid == pid and prompt == WISH_READS.PICK_PROMPT:
		var wished: int = WISH_READS.answer(game, self, options)
		if wished >= 0: return wished
	if p_pid == pid:   # Flowstone Sculpture's counter or keyword, Mana Leech let go (tempest_idle.gd)
		var sculpted: int = TEMPEST_IDLE.answer(game, self, prompt, options)
		if sculpted >= 0: return sculpted
	# THE VAULT'S QUESTION (2026-09-26, [member AiProfile.takes_the_turn]):
	# "Skip this turn to untap X?" is put by the engine's turn-based hold
	# ([method MtgGame._begin_turn]) with the 1997 one-in-five as its
	# hint. Answered off the board instead: a dead turn is banked, a live
	# one is played. The prompt is the engine's own line, not a card's.
	if p_pid == pid and profile.takes_the_turn and options.size() == 2 \
			and prompt.begins_with("Skip this turn to untap"):
		# An untap an earlier skip already owes (CR 614.10b — it waits for
		# a turn that occurs): a second skip banks nothing (2026-12-10).
		if game.untap_owed_after_skip(pid,
				prompt.trim_prefix("Skip this turn to untap ").trim_suffix("?")):
			return 0
		return 1 if _turn_is_dead(game) else 0
	# THE ORDER OF OUR DAMAGE EFFECTS (campaign 2026-10-12 f-order, CR
	# 616.1): [method _damage_order_pick]. Gate off, the hint — the fixed
	# order — exactly as before.
	if p_pid == pid and profile.forecasts_tactics:
		var order := _damage_order_pick(game, options, hint)
		if order >= 0:
			return order
		# The kind to untap under a Storage Matrix (own_goal.gd, 2026-11-27).
		var kind: int = -1 if game.untap_kind_choices.is_empty() \
			else OWN_GOAL.untap_kind(game, self, options, hint)
		if kind >= 0:
			return kind
		# The mode of the spell our opponent is casting (mode_reads.gd).
		var given: int = OWN_GOAL.opponent_mode(game, self, options, prompt, hint) \
			if prompt.ends_with(OWN_GOAL.MODE_QUESTION) else -1
		if given >= 0:
			return given
	if p_pid == pid and profile.forecasts_tactics and game.current_resolution_source() == "Deflection" \
			and prompt == "Deflection: choose the spell's new target":
		var refs := game.current_targets()
		if refs.size() == 1:
			var spell := game.find_instance(refs[0].instance_id)
			var candidates := game.single_spell_retargets(spell)
			var best := hint
			var value := -INF
			for n in candidates.size():
				var worth := ICE_AGE_TACTICS.retarget_value(game, self, spell, candidates[n])
				if worth > value:
					best = n
					value = worth
			if candidates.size() == options.size(): return best
	if p_pid == pid and profile.names_land_types:   # the type for a land we change (land_types.gd)
		var typed: int = LAND_TYPES.answer(game, self, prompt, options)
		if typed >= 0: return typed
	if p_pid == pid and prompt.contains("which "):   # the word a spell of ours changes (text_words.gd)
		var word: int = TEXT_WORDS.answer(game, self, prompt, options)
		if word >= 0: return word
	if p_pid == pid and profile.forecasts_tactics and prompt.contains("landwalk"):   # the land type they control (combat_reads.gd)
		var walk: int = COMBAT_READS.landwalk_pick(game, self, prompt, options)
		if walk >= 0: return walk
	if p_pid == pid and profile.forecasts_tactics:   # which shield is spent, a weapon kept tapped (combat_reads.gd)
		var read: int = COMBAT_READS.answer(game, self, prompt, options, hint)
		if read >= 0: return read
	if p_pid == pid and profile.banks_mana and prompt.begins_with("Untap "):   # a storage land banks or untaps (mana_stores.gd)
		var stored: int = MANA_STORES.untap_answer(game, self, options)
		if stored >= 0: return stored
	return super(game, p_pid, prompt, options, hint)


## WHICH OF OUR DAMAGE EFFECTS APPLIES FIRST (campaign 2026-10-12 f-order;
## [member AiProfile.forecasts_tactics]). Under the modern rules the
## engine asks the affected player, or the affected creature's controller,
## which replacement or prevention effect applies first (CR 616.1), with
## the fixed order's first as the hint — and the fixed order puts what
## helps the victim ahead of what hurts it, which is the wrong way round
## when a cap meets an increase: a Lightning Bolt into our Forethought
## Amulet under their Furnace of Rath lands 4 in that order and 2 with the
## Furnace first. So the question is answered from the engine's own
## look-ahead ([method MtgGame.damage_order_outcomes]): the first line
## whose best continuation leaves our creature on the battlefield and then
## lands the least damage ([method MtgGame.damage_order_better]); a tie
## keeps the hint. Everything it reads is on the table, so it is fair play
## (docs/fair-play.md). -1 when the question is not that one, or not ours.
func _damage_order_pick(game: MtgGame, options: Array[String], hint: int) -> int:
	var question := game.damage_order_question()
	if question.is_empty() or int(question["seat"]) != pid:
		return -1
	var labels: Array = question["labels"]
	if labels.size() != options.size():
		return -1
	for i in labels.size():
		if String(labels[i]) != options[i]:
			return -1
	var outcomes := game.damage_order_outcomes()
	if outcomes.size() != options.size():
		return -1
	var best := clampi(hint, 0, outcomes.size() - 1)
	for i in outcomes.size():
		if MtgGame.damage_order_better(outcomes[i], outcomes[best]):
			best = i
		# THE BIGGER BODY ON A TIE (campaign 2026-12-11, fplay P1;
		# [member AiProfile.shields_heads]): a Rock Hydra's shields before
		# its heads keep it a 3/3 where the hint leaves a 1/1 with shields
		# that end at the cleanup.
		elif profile.shields_heads and not MtgGame.damage_order_better(outcomes[best], outcomes[i]) \
				and int(outcomes[i].get("toughness", 0)) > int(outcomes[best].get("toughness", 0)):
			best = i
	return best


## Is [param prompt] "Pay N life to keep X?" for a card X of this seat's
## that is already exiled (Bronze Tablet's ransom)? See [method answer_yes_no].
func _ownership_ransom(game: MtgGame, prompt: String) -> bool:
	if not (prompt.begins_with("Pay ") and prompt.contains(" life to keep ") and prompt.ends_with("?")):
		return false
	var subject := prompt.get_slice(" life to keep ", 1).trim_suffix("?")
	for inst: CardInstance in game._instances.values():
		if inst.owner_id == pid and inst.zone == Mtg.Zone.EXILE and inst.data.card_name == subject:
			return true
	return false


func answer_yes_no(game: MtgGame, p_pid: int, prompt: String, hint: bool) -> bool:
	var commanded: int = SPELL_TIMING.command_yes_no(game, self, p_pid, hint)   # a seat we command (command_reads.gd)
	if commanded >= 0: return commanded == 1
	# Ring of Ma'rûf now, or at a later draw (wish_reads.gd).
	if p_pid == pid and prompt == WISH_READS.USE_PROMPT:
		return WISH_READS.use_now(game, self)
	# A RANSOM FOR A CARD ALREADY OUT OF THE GAME (players' reports,
	# 2026-11-29: "Bronze Tablet does not work in the adventure"): "Pay N
	# life to keep X?" asked while X lies exiled buys only its OWNERSHIP
	# after the duel, and the pilot keeps no collection; both cards stay out
	# of the game whatever it answers, so the life would be thrown away (it
	# paid at 11 life, down to 1). Declined, whatever the hint.
	if p_pid == pid and _ownership_ransom(game, prompt):
		return false
	if profile.forecasts_tactics and p_pid == pid and prompt == "Exile the targeted creature cards and gain life instead of assigning combat damage?":
		return HOMELANDS_TACTICS.trade_damage_for_life(game, self, hint)
	# A CARD THE WHEEL WILL THROW AWAY IS NOT BOUGHT (the polish pass,
	# 2026-10-28; review of 2026-10-21: "It paid 4 life to Sylvan Library
	# to keep a card, then cast Wheel of Fortune in the same main phase and
	# discarded it"). A drawn card put back on top is the first of the
	# wheel's seven, so with a wheel castable this turn the life buys
	# nothing ([method _keep_price_ask], [method _wheel_this_turn]).
	if hint and profile.forecasts_tactics and p_pid == pid \
			and _keep_price_ask(game, prompt) \
			and _wheel_this_turn(game, _keep_price_moves(game, prompt)):
		return false
	# A CUMULATIVE UPKEEP PAID IN BODIES FOR THEM (campaign fix-ai-c):
	# Varchild's War-Riders, [method _upkeep_gift_answer].
	# THE OWN GOAL (campaign 2026-11-26, own_goal.gd): the upkeep that
	# eats the library is paid, the peace that stops our attack is not.
	if p_pid == pid and game.current_step() == Mtg.Step.UPKEEP:
		var own_goal: int = OWN_GOAL.upkeep_answer(game, self, prompt,
			_offer_subject(game, prompt), hint)
		if own_goal >= 0:
			return own_goal == 1
	if hint and p_pid == pid:
		var gift := _upkeep_gift_answer(game, prompt)
		if gift >= 0:
			return gift == 1
		# "...: discard a card? (otherwise sacrifice ...)" (Pack 10:
		# Masticore, Body Snatcher, Endless Wurm): the payment's cheapest
		# object against the source's own worth (urza_spells.gd
		# `unless_objects_answer`; -1 with the gate off).
		var kept := URZA_SPELLS.unless_objects_answer(game, self, prompt)
		if kept >= 0:
			return kept == 1
	# THE FREEZE THAT IS AGAINST US (2026-09-26, [member
	# AiProfile.pays_the_rent]): a rent on a permanent that takes the
	# untap step away is paid while the freeze is worth having ([method
	# _lock_worth], the rent's own source counted as gone) and declined
	# once it is not — a Stasis holding two Islands of ours and a
	# vigilance Angel of theirs is let go, not paid for. Any other rent
	# keeps its author's hint: "can we afford it" is the right answer
	# for a permanent whose keeping costs us nothing else.
	if hint and profile.pays_the_rent and p_pid == pid \
			and game.current_step() == Mtg.Step.UPKEEP:
		var price := EffectIntent.offer_price(prompt)
		var subject := _offer_subject(game, prompt)
		if price != "" and subject != null and _card_freezes(subject.data) \
				and _rent_of(game, subject) == price:
			var worth := _lock_worth(game, []) \
				- float(ManaCost.parse(price).mana_value()) * Evaluator.W_LANDS
			return worth > 0.0
	if not hint or not profile.prices_offers or p_pid != pid:
		return hint
	if not OFFER_BEATS.has(game.current_step()):
		return hint                       # a one-off purchase, not a rent
	var price := EffectIntent.offer_price(prompt)
	if price == "":
		return hint                       # the price is not mana: not ours to read
	var subject := _offer_subject(game, prompt)
	if subject == null or not _makes_only_mana(subject):
		return hint                       # the purchase is not mana either
	var asked := ManaCost.parse(price).mana_value()
	var made := _offer_mana_back(game, subject, prompt)
	if made >= asked:
		return true
	# THE GAP IS MANA and the only thing on the table that can cover it is
	# the damage the offer escapes, at the reaper's own rate: half a point
	# at twenty and a whole one at twelve, against a mana priced the way
	# the evaluator prices one ([constant Evaluator.W_LANDS], "mana is what
	# turns the hand into board"). So the Vault stays tapped at twenty and
	# is bought back at twelve, where the point it saves is worth the mana.
	var gap := float(asked - made) * Evaluator.W_LANDS
	var saved := float(_own_toll(game, subject)["damage"]) \
		* _life_price(game.players[p_pid].life)
	return saved >= gap


## THE BEATS A RENT IS CHARGED AT (2026-09-11, [member
## AiProfile.prices_offers]) — [constant EffectIntent.TOLL_BEATS]'s three,
## written as STEPS rather than as events because the step is what the
## engine can tell us at the moment a question is put, and for exactly its
## reason: these come round whether the seat likes them or not, so a price
## charged at one of them will be charged again. Everywhere else a "you
## may pay" is a purchase made once.
const OFFER_BEATS: Array[int] = [Mtg.Step.UPKEEP, Mtg.Step.DRAW, Mtg.Step.END]


## THE PRICE OF KEEPING A DRAWN CARD (the polish pass, 2026-10-28): is the
## question in front of us a keep-price ([method _keep_price_in]) asked in
## OUR draw step by a permanent of ours whose draw-step trigger is
## resolving — Sylvan Library's `@SYLVAN_LIBRARY` entry, "pay 4 life or put
## the card on top of your library"? Read off the question's own source and
## step, never a card name.
func _keep_price_ask(game: MtgGame, prompt: String) -> bool:
	var asked := current_choice()
	if asked == null or asked.source == "" or game.active_player != pid \
			or game.current_step() != Mtg.Step.DRAW:
		return false
	if _keep_price_in(prompt) < 0:
		return false
	for perm in game.players[pid].battlefield:
		if perm.face_down or perm.data.card_name != asked.source:
			continue
		for trigger in perm.data.triggered_abilities:
			if trigger.listens(Mtg.EventType.DRAW_STEP):
				return true
	return false


## The life a keep-price asks — "Pay 4 life to keep Forest? If you don't, it
## goes on top of your library." — or -1 for any other question. The card it
## names changes with each ask (GitHub issue #33), the price does not.
static func _keep_price_in(prompt: String) -> int:
	if not prompt.begins_with("Pay ") \
			or not prompt.ends_with("? If you don't, it goes on top of your library."):
		return -1
	var life := prompt.trim_prefix("Pay ").get_slice(" life to keep ", 0)
	return life.to_int() if life.is_valid_int() else -1


## How many cards a KEEP-PRICE ([method _keep_price_ask]) can still put
## back on top of our library, the card the question in front of us is
## about included: the price's [constant KEEP_PRICE_CARDS] less the price
## questions of this resolution already answered, and never more than the
## cards drawn this turn that are still in our hand.
##
## NOT EVERY CARD DRAWN THIS TURN (0.50.65 bug campaign, k5-3): the cards
## drawn this turn include the turn's normal draw, which no price puts
## back. Counted whole, the hand the wheel was promised with read one card
## short of the hand it is cast with ([method _wheel_swing]): with their
## hand at two, the Wizard put both Library cards back for a Wheel of
## Fortune whose swing then read 0, and cast a Gray Ogre instead.
##
## The questions already answered are read off the game's record of OUR
## OWN answers ([member MtgGame.choice_log]): the run of this source's
## questions in this step, back to the first yes/no that is not this price
## (the trigger's own "draw two more?" opens each resolution, so a second
## Library starts its count afresh).
func _keep_price_moves(game: MtgGame, prompt: String) -> int:
	var drawn_held := 0
	for card in game.players[pid].drawn_this_turn:
		if card.zone == Mtg.Zone.HAND:
			drawn_held += 1
	var asked := current_choice()
	var settled := 0
	if asked != null:
		for i in range(game.choice_log.size() - 1, -1, -1):
			var earlier: PlayerChoice = game.choice_log[i]
			if earlier.pid != pid or earlier.source != asked.source \
					or earlier.step != asked.step:
				break
			if earlier.kind != PlayerChoice.Kind.YES_NO:
				continue   # the pick of the card the price is about
			if _keep_price_in(earlier.prompt) != _keep_price_in(prompt):
				break
			settled += 1
	return clampi(KEEP_PRICE_CARDS - settled, 0, drawn_held)


## The cards a keep-price chooses: "choose TWO cards in your hand drawn
## this turn" — Sylvan Library's, the one keep-price shape in the pool.
const KEEP_PRICE_CARDS := 2


## Do we hold a WHEEL ([member EffectIntent.wheels] — a spell that empties
## each hand and deals it back) that this turn's mana can pay for, and
## that this pilot would cast once [param moved] cards drawn this turn
## ([method _keep_price_moves]) are back on our library? Our own hand and
## our own mana producers only ([method _next_turn_reach], the land drop
## still to come counted).
##
## THE CAST'S OWN READING (0.50.65 bug campaign, k5-3): the wheel promised
## here is the wheel [method _size_and_aim] would cast — never one whose
## library it would empty, never one that hands a decking race back
## ([method _hands_back_the_race]); and for a pilot that prices a wheel by
## the cards it moves ([member AiProfile.runs_loops]), one that moves cards
## our way ([method _wheel_swing]: their hand less ours without the wheel)
## and is the turn's first. Our hand is read as it will be, the
## [param moved] cards gone; a land played before the wheel makes it one
## smaller still, so the swing promised here is never more than the swing
## the cast reads.
func _wheel_this_turn(game: MtgGame, moved: int) -> bool:
	var reach := _next_turn_reach(game)
	var me := game.players[pid]
	for card in me.hand:
		if card.is_land() or card.data.cost.mana_value() > reach:
			continue
		# A wheel drawn THIS turn may be the very card the price is asked
		# about ("choose two cards in your hand drawn this turn"): putting
		# it back to save the life would throw the wheel itself away.
		if me.drawn_this_turn.has(card):
			continue
		var intent := _intent_of(card)
		# ONLY A FIXED-COUNT WHEEL (0.50.65 bug campaign, k5-4): Winds of
		# Change ([constant EffectIntent.WHEEL_REDRAW], -1) deals each hand
		# back exactly what it held, so a card put back is a card fewer for
		# it to deal, not the first of seven — paid 0, put both back, then
		# redrew none.
		if intent.wheels <= 0:
			continue
		if me.library.size() + moved <= intent.wheels:
			continue
		if _hands_back_the_race(game, card, intent):
			continue
		if profile.runs_loops:
			var ours := me.hand.size() - moved - 1
			if game.players[game.opponent_of(pid)].hand.size() - ours <= 0 \
					or _wheel_turn == _turn_key(game):
				continue
		# Its COLOURS too: a Wheel of Fortune with Forests and Llanowar
		# Elves for sources is no wheel this turn (the probe of the polish
		# pass saw the put-back fire under exactly that). Our permanents
		# are untapped in our own draw step, so the plan is the real one.
		var cost := game.spell_cost_for(pid, card.data)
		var surcharge := game.spell_surcharge(pid, card.data)
		if not (_cost_is_free(cost) and surcharge <= 0) \
				and _plan_taps_from(_spell_sources(game), cost, surcharge,
					game.mana_usage_keys(card.data, card)).is_empty():
			continue
		return true
	return false


## THE OFFER'S SUBJECT (2026-09-11, [member AiProfile.prices_offers]):
## which permanent of OURS the question in front of us is about.
##
## Found by matching the question against the names on our own table — not
## against anything written in this file. FIFTY-EIGHT of the pool's SEVENTY
## offers put the permanent's own card name in the question, forty-one of
## them by interpolating it ("Pay {4} to untap %s?", "Pay {2} to keep %s?")
## and seventeen by writing it out ("Pay {3}{B}{B}{B} to keep Cosmic
## Horror?"), which is how a player at the table reads one: the box says
## which card it is talking about and you look at that card. The twelve
## that name none (`Pay {1} to gain 1 life?`, `Pay {3} to draw a card?`,
## `Pay {W}{W} for a life?`) find no subject and are left alone, and so is
## a question about a card that is not on the battlefield at all —
## Transmute Artifact's "Pay {%d} to keep %s?" names a card still in the
## library, and Eureka's and Chain Lightning's name a sorcery.
##
## THE LONGEST MATCH WINS, so a table holding both a card and another whose
## name contains it cannot answer for the wrong one, and the candidate has
## to be OURS: an offer put to us about a permanent across the table is not
## a purchase we are making.
func _offer_subject(game: MtgGame, prompt: String) -> CardInstance:
	var best: CardInstance = null
	for inst in game.players[pid].battlefield:
		var card_name := inst.data.card_name
		if card_name.is_empty() or prompt.find(card_name) < 0:
			continue
		if best == null or card_name.length() > best.data.card_name.length():
			best = inst
	return best


## IS THIS PERMANENT'S WHOLE WORTH THE MANA IT MAKES (2026-09-11,
## [member AiProfile.prices_offers])? The gate that keeps the reading in
## one currency.
##
## A near neighbour of [method _dead_weight], which asks a different
## question with three of the same tests — that one asks whether a
## permanent is giving us NOTHING, this one whether everything it gives us
## is mana — and the two are kept apart on purpose: [method _dead_weight]
## belongs to [member AiProfile.prices_liabilities] and its answer moves
## [method _own_value]'s 76 callers.
##
##  * A CREATURE is never this. Untapping a body buys a block and an
##    attack, which is the combat search's question and not a price —
##    Brass Man's {1} and Island Fish Jasconius's {U}{U}{U} are left to
##    their authors' hints, and so is a Llanowar Elves under a Paralyze.
##  * A LAND is never this either: [method Evaluator.land_value] already
##    prices one by four things that are not its mana.
##  * It has to MAKE mana at all, and everything else it does has to need
##    the {T} it would be spending anyway — a Jayemdae Tome under an
##    Energy Flux draws a card a turn and is no mana source.
##  * Its only static may be the untap lock that put the question there
##    ([constant UNTAP_LOCK_WORDS]); a permanent whose static works while
##    it is tapped is still working.
func _makes_only_mana(inst: CardInstance) -> bool:
	if inst.is_creature() or inst.is_land() or inst.cur_mana_abilities.is_empty():
		return false
	for ability in inst.cur_mana_abilities:
		if not ability.taps_source:
			return false
	for ability in inst.cur_activated_abilities:
		if not ability.tap_cost:
			return false
	for static_ability in inst.data.static_abilities:
		if not static_ability.text.to_lower().contains(UNTAP_LOCK_WORDS):
			return false
	return true


## WHAT THE OFFER HANDS BACK, in mana, at this beat — the purchase half.
##
## An UNTAP offer ([constant UNTAP_ESCAPE_WORD], the word
## [method _untap_prices] already reads a price by) hands us the source
## itself, so the purchase is its best mana ability. A KEEP offer hands us
## nothing the source was not already going to give: a permanent that is
## tapped and does not untap on its own is face-down on the table until
## something frees it, and renting one is renting the card back of it.
func _offer_mana_back(_game: MtgGame, inst: CardInstance, prompt: String) -> int:
	if not prompt.to_lower().contains(UNTAP_ESCAPE_WORD) \
			and inst.tapped and inst.cur_skips_untap:
		return 0
	var best := 0
	for ability in inst.cur_mana_abilities:
		var made := 0
		for pair in ability.produces:
			made += int(pair[1])
		best = maxi(best, made)
	return best


## Discard the least valuable cards. A land is the cheapest card in hand
## only once we have lands enough; short of them it outranks any spell
## we could not cast anyway.
## THE DAMAGE ASSIGNMENT ORDER (CR 509.2), which the ATTACKING player
## announces as blockers are declared. The base agent leaves it in the
## order the defender declared its blocks, which is arbitrary from this
## side of the table — and the order decides who dies whenever the
## attacker's power is short of every blocker's lethal put together.
##
## Measured over 120 logged AI-vs-AI games: 46 gang blocks, 24 of them
## order-sensitive (an Erg Raiders held by a Drudge Skeletons 1/1 and a
## Hypnotic Specter 2/2 kills whichever of them it is pointed at first).
##
## The pick is the small knapsack it looks like: choose the set of
## blockers whose lethal totals no more than the damage on offer and whose
## worth is greatest, put it first, and let [method
## MtgGame.default_damage_split]'s lethal-first walk do the rest. Bodies
## nothing can be gained from — a regenerator with its mana open, an
## indestructible one — are worth 0 here and sort to the back, so damage
## is never spent burying something that gets up again.
func assign_special_combat_damage(game: MtgGame, request: Dictionary) -> Dictionary:
	var source: CardInstance = request.source
	var amount := int(request.amount)
	var defender := int(request.defender)
	var forecast := preload("res://engine/ai/ice_age_tactics.gd")
	var face := forecast.damage_through(game, source, TargetRef.player(defender), amount)
	var best := {MtgGame.DAMAGE_TO_PLAYER: amount}
	var value := _face_damage_value(game, face, defender)
	if face >= _life_to_deal(game, defender): return best
	if request.special == "redirect":
		for id in request.targets:
			var body := game.find_instance(int(id))
			if body == null or body.cur_indestructible or _shieldable(game, body): continue
			if forecast.damage_through(game, source, TargetRef.card(body), amount) + body.damage >= body.cur_toughness:
				var gain := _victim_value(game, body)
				if gain > value:
					value = gain
					best = {body.id: amount}
	else:
		var split := game.default_damage_split(source, request.targets, amount, bool(request.trample), request.get("assigned", {}), bool(request.free_order))
		var gain := 0.0
		for id in split:
			if id == MtgGame.DAMAGE_TO_PLAYER: continue
			var body := game.find_instance(int(id))
			if body != null and not body.cur_indestructible and not _shieldable(game, body) and forecast.damage_through(game, source, TargetRef.card(body), int(split[id])) + body.damage >= body.cur_toughness:
				gain += _victim_value(game, body)
		if gain > value: best = split
	return best


func order_blockers(game: MtgGame, attacker: CardInstance,
		blocker_ids: Array) -> Array:
	if blocker_ids.size() < 2:
		return blocker_ids
	# The damage on offer is the whole BAND's (CR 702.22j — the engine
	# pools a band's strikes against the band's blockers and calls this
	# once, for the lead); a solo attacker is a band of one.
	var budget := 0
	var band: Array[CardInstance] = []
	for member_id in game.combat.band_of(attacker.id):
		var member := game.find_instance(int(member_id))
		if member != null and member.zone == Mtg.Zone.BATTLEFIELD:
			budget += maxi(member.cur_power, 0)
			band.append(member)
	var entries: Array = []
	for id in blocker_ids:
		var blocker := game.find_instance(int(id))
		if blocker == null:
			return blocker_ids
		var lethal := maxi(blocker.cur_toughness - blocker.damage, 0)
		var worth := Evaluator.permanent_value(blocker, profile)
		if lethal <= 0 or blocker.cur_indestructible or _shieldable(game, blocker):
			worth = 0.0
		# A BLOCKER THE BAND CANNOT HURT (2026-10-03): protection from its
		# colour, a "prevent all damage" — the White Knight in front of a
		# Bog Wraith. Its lethal must still be assigned before the next
		# body gets any (CR 510.1c ignores prevention), so first in the
		# order it swallows the damage and the Grizzly Bears behind it
		# lives. Worth nothing, it sorts to the back.
		if band.all(func(member: CardInstance) -> bool:
				return _damage_after_prevention(member, blocker) <= 0):
			worth = 0.0
		entries.append({"id": int(id), "lethal": lethal, "worth": worth})
	var best_mask := 0
	var best_worth := -1.0
	var best_cost := 0
	# 2^n over the blockers on one attacker: a gang block is two or three
	# bodies, and the engine caps what may be declared long before this
	# would matter. Anything larger falls back to worth-first, which is
	# the same answer whenever every blocker fits.
	if entries.size() <= 8:
		for mask in 1 << entries.size():
			var cost := 0
			var worth_sum := 0.0
			for i in entries.size():
				if mask & (1 << i):
					cost += int(entries[i]["lethal"])
					worth_sum += float(entries[i]["worth"])
			if cost > budget:
				continue
			if worth_sum > best_worth or (is_equal_approx(worth_sum, best_worth)
					and cost < best_cost):
				best_worth = worth_sum
				best_mask = mask
				best_cost = cost
	var head: Array = []
	var tail: Array = []
	for i in entries.size():
		if best_mask & (1 << i):
			head.append(entries[i])
		else:
			tail.append(entries[i])
	var by_worth := func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["worth"]) > float(y["worth"])
	head.sort_custom(by_worth)
	tail.sort_custom(by_worth)
	var out: Array = []
	for entry in head + tail:
		out.append(int(entry["id"]))
	return out


## THE BAND'S DAMAGE, DIVIDED (2026-10-03; CR 702.22j). With banding in
## the fight the owner of the bodies divides the damage they take, in
## any order — the defender an attacker's damage among a band of
## blockers, the attacker a blocker's damage among its band — and
## `free_order` says this is such a division. The AI had no answer of
## its own: the engine's default ([method MtgGame.default_damage_split])
## put all of a Hill Giant's three on a Shield Bearer (0/3), dead, where
## two on the Bearer and one on the Grizzly Bears beside it kill nobody.
##
## The division that loses the least: a body the damage cannot finish
## (already dying, indestructible, a regeneration shield up, the damage
## prevented) takes all of it; else, when everyone's room below lethal
## holds it, nobody dies; else ONE body has to — a dead body soaks any
## amount — and it is the one we mind losing least. Every other division
## (and every lethal-first one) is the engine's default, unchanged.
func assign_combat_damage(game: MtgGame, source: CardInstance,
		targets: Array, amount: int, trample: bool,
		already: Dictionary, free_order := false) -> Dictionary:
	# Our body blocking several attackers kills the most worth it can
	# (campaign 2026-12-09, blocks_several; multi_blocks.gd).
	var several: Dictionary = {} if free_order else load("res://engine/ai/multi_blocks.gd").split(
		game, self, source, targets, amount, already)
	if not several.is_empty():
		return several
	if not free_order or amount <= 0:
		return super(game, source, targets, amount, trample, already, free_order)
	var bodies: Array[CardInstance] = []
	for id in targets:
		var body := game.find_instance(int(id))
		if body != null and body.zone == Mtg.Zone.BATTLEFIELD:
			bodies.append(body)
	if bodies.is_empty():
		return super(game, source, targets, amount, trample, already, free_order)
	for body in bodies:
		if game.lethal_remaining(body, already) <= 0 or body.cur_indestructible \
				or body.regeneration_shields > 0 \
				or (source != null and _damage_after_prevention(source, body) <= 0):
			return {body.id: amount}
	var room := 0
	for body in bodies:
		room += maxi(game.lethal_remaining(body, already) - 1, 0)
	# One blocker's damage at a time is asked about: where the whole gang's
	# will not fit below lethal, the first of it goes on the lost body too
	# (issue #68: eight points on a Colossus, and its Wolves dead as well).
	if room >= maxi(amount, BAND_ATTACKS.still_coming(game, self, source, bodies, already)):
		var out: Dictionary = {}
		var left := amount
		for body in bodies:
			var give := mini(left, maxi(game.lethal_remaining(body, already) - 1, 0))
			if give > 0:
				out[body.id] = give
				left -= give
		return out
	var cheapest: CardInstance = null
	for body in bodies:
		if cheapest == null or _own_value(game, body) < _own_value(game, cheapest):
			cheapest = body
	return {cheapest.id: amount}


func answer_discard(game: MtgGame, p_pid: int, count: int) -> Array[CardInstance]:
	var commanded: Array[CardInstance] = SPELL_TIMING.command_discard(game, self, p_pid, count)   # a seat we command (command_reads.gd)
	if not commanded.is_empty(): return commanded
	var hand := game.players[p_pid].hand.duplicate()
	var keep_lands := p_pid == pid and _land_light(game)
	# Campaign fix-ai-a (w2-8, forecasts_tactics): our own card is kept by
	# how soon it can be cast ([method _discard_worth]).
	var reach := _next_turn_reach(game) if profile.forecasts_tactics and p_pid == pid else -1
	# A PIECE OF A LOOP IN REACH (2026-10-19, CARD-COMBOS) is the last to go.
	var keeps := p_pid == pid and profile.plays_combos
	var worth := func(inst: CardInstance) -> float:
		# A DEAD CARD GOES FIRST (bug hunt 2026-10-21): an ante card in a
		# duel not played for ante does nothing ([method
		# MtgGame.not_for_ante_refusal], the owner's ruling of that day),
		# and the cleanup kept Contract from Below over a Bog Wraith one
		# land from the table.
		if game.not_for_ante_refusal(inst) != "":
			return -1.0
		var piece := CARD_COMBOS.keep_value(game, self, inst) if keeps else 0.0
		# A land we will not play into the toll on the table goes first
		# (player report 2, 2026-11-26; own_goal.gd).
		if p_pid == pid and inst.is_land() and OWN_GOAL.land_never_safe(game, self, inst):
			return -0.5
		if keep_lands and inst.is_land():
			return 5.0   # above any bear, below any angel
		if reach >= 0:
			return _discard_worth(inst, reach) + piece
		return Evaluator.card_value(inst.data) + piece
	hand.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return worth.call(a) < worth.call(b))
	var out: Array[CardInstance] = []
	for i in mini(count, hand.size()):
		out.append(hand[i])
	return out


## Is this optional pick ([param candidates], all lands of ours in hand or
## library) a land for the BATTLEFIELD — the prompt or the asking card's
## text says so — whose arrival would cost our last life whichever is
## picked ([method OWN_GOAL.land_put_is_lethal])?
func _lethal_land_put(game: MtgGame, candidates: Array[CardInstance], prompt: String,
		source_name: String) -> bool:
	if not profile.forecasts_tactics or candidates.is_empty():
		return false
	for card in candidates:
		if not card.is_land() or card.owner_id != pid \
				or (card.zone != Mtg.Zone.HAND and card.zone != Mtg.Zone.LIBRARY):
			return false
	# Cheap first: with no toll on the table nothing below is read.
	if not OWN_GOAL.land_put_is_lethal(game, self, candidates[0]):
		return false
	var to_table := prompt.contains("onto the battlefield")
	if not to_table and source_name != "" and CardRegistry.has_card(source_name):
		to_table = CardRegistry.get_card(source_name).oracle_text.contains("onto the battlefield")
	if not to_table:
		return false
	for card in candidates:
		if not OWN_GOAL.land_put_is_lethal(game, self, card):
			return false
	return true


## Tutor targets: the most valuable candidate — unless the seat is choosing
## AGAINST itself ([member PlayerChoice.adverse]: which creature a Preacher
## takes, which body steps into the Arena) or the list came RANKED for it
## ([member PlayerChoice.ordered]: a targeted trigger's candidates, which
## the card sorted from its controller's point of view), when the first is
## the answer — or the list is what a COST eats ([member
## PlayerChoice.is_cost]: "sacrifice a creature" for a Fallen Angel pump
## or a Sacrifice spell), or a TRIBUTE ([method _tribute_ask]: The Abyss,
## a Lord of the Pit, a Mana Vortex — the same loss without the cost
## flag; [member AiProfile.feeds_worst]), when the LEAST valuable goes.
##
## And unless it is a LIBRARY SEARCH read for the turn it is made in
## ([member AiProfile.tutors_for_the_turn], [method _tutor_pick]), which
## is the one gain ask that has an order rather than a maximum.
func answer_card(game: MtgGame, p_pid: int, candidates: Array[CardInstance],
		prompt: String) -> CardInstance:
	var asked := current_choice()
	var commanded: Array = SPELL_TIMING.command_card(game, self, p_pid, candidates, prompt, asked)   # the card a seat we command plays, and what it then asks (command_reads.gd)
	if not commanded.is_empty(): return commanded[0]
	# A SHAPE THE LEGEND RULE BURIES IS NO SHAPE (the polish pass,
	# 2026-10-28; hunt of 2026-10-21): a Clone or a Doppelganger arriving
	# as a copy of a legend already in play is the newer legend and is
	# buried at once ([method MtgGame.legend_copy_is_buried]), so the most
	# valuable body on the table was the one shape that killed it. The best
	# shape that lives is taken, and none at all when every shape is one.
	if asked != null and asked.copying:
		var lives: Array[CardInstance] = []
		for inst in candidates:
			if not game.legend_copy_is_buried(inst):
				lives.append(inst)
		if lives.is_empty():
			return null
		candidates = lives
	# A LOOP'S OWN QUESTIONS (2026-10-19, CARD-COMBOS): the Sliver token the
	# Altar eats, the Man-o'-War that returns itself — answered as the
	# search that found the loop answered them.
	if profile.plays_combos and p_pid == pid:
		var steered := CARD_COMBOS.steer(game, self, candidates, asked)
		if steered != null:
			return steered
	# A LAND WHOSE ARRIVAL IS OUR LAST LIFE IS NOT FETCHED (player report
	# 2026-11-26, own_goal.gd): an optional pick of a land for the
	# battlefield is declined while a toll on the table makes it lethal.
	if p_pid == pid and asked != null and asked.optional and not asked.is_cost \
			and _lethal_land_put(game, candidates, prompt, asked.source):
		return null
	# The creature our Mask hides (mask_reads.gd).
	if p_pid == pid and profile.forecasts_tactics and asked != null and asked.optional \
			and prompt.contains(OWN_GOAL.MASK_QUESTION):
		var hidden: CardInstance = OWN_GOAL.mask_pick(game, self, candidates, prompt)
		if hidden != null:
			return hidden
	if prompt == "Choose a Plains to save":
		for land in candidates:
			if land.controller_id == p_pid: return land
		return null
	if prompt == "Tap a white creature to save up to two Plains?":
		var owns_plains := false
		for land in game.players[p_pid].battlefield:
			owns_plains = owns_plains or land.cur_subtypes.has("plains")
		if not owns_plains: return null
	var named: CardInstance = SPELL_TIMING.named_source(game, self, p_pid, candidates, asked)   # the source a shield was cast against (spell_timing.gd)
	if named != null: return named
	var fodder: CardInstance = URZA_ENGINES.fodder_pick(game, self, p_pid, candidates)   # the doomed body an outlet eats (urza_engines.gd)
	if fodder != null: return fodder
	# A "SOURCE OF YOUR CHOICE" (Pack 8's shields, the Circles): never a
	# source that cannot deal damage — the audit saw Reflect Damage name a
	# Mountain (mirage_tactics.gd `pick_damage_source`).
	if profile.forecasts_tactics and p_pid == pid and asked != null and asked.ordered \
			and prompt.contains(": Select ") and prompt.contains("source"):
		return MIRAGE_TACTICS.pick_damage_source(game, candidates)
	# THE BODY WORTH RETURNING (review of 2026-10-21, ai-3): a "return a
	# creature you control" arrival sends back the creature whose own
	# arrival is worth having again ([method _rebuy_pick]) before the
	# arriving body the heuristic's order puts first.
	if profile.forecasts_tactics and p_pid == pid and asked != null and asked.ordered \
			and not asked.is_cost and prompt.to_lower().contains(SELF_RETURN_WORDS):
		var rebuy := _rebuy_pick(game, candidates, null)
		if rebuy != null:
			return rebuy
	# "UNTAP UP TO N LANDS" (campaign 1210, ftricks T1, [member
	# AiProfile.untaps_lands_for_mana]): our land whose color the hand waits
	# for, ahead of the engine's biggest-first order (land_untaps.gd `pick`).
	if p_pid == pid and profile.untaps_lands_for_mana and asked != null and asked.ordered \
			and prompt.ends_with(LAND_UNTAPS.PICK_PROMPT):
		var stamp := "%d:%d:%s" % [game.turn_number, game.current_step(), prompt]
		if String(_untap_picks.get("stamp", "")) != stamp:
			_untap_picks = {"stamp": stamp, "picked": []}
		var land: CardInstance = LAND_UNTAPS.pick(game, self, candidates, _untap_picks["picked"])
		if land != null:
			return land
	if asked != null and (asked.adverse or asked.ordered) \
			and not candidates.is_empty():
		return candidates[0]
	var paying := asked != null and asked.is_cost
	var tribute := not paying and profile.feeds_worst \
		and _tribute_ask(p_pid, candidates, prompt)
	if not paying and not tribute and p_pid == pid \
			and profile.tutors_for_the_turn and _tutor_ask(p_pid, candidates):
		return _tutor_pick(game, candidates)
	# THE BODY THE COST FREES IS NOT ITS PRICE (Pack 9 bug pass, 2026-10-06,
	# forecasts_tactics): a sacrifice paid to ignore an Aura's effect
	# ([member CardData.ignore_effect_sacrifice] — Volrath's Curse) never
	# eats the creature that Aura holds while anything else can pay. The
	# cheapest body of all was the cursed 2/1 itself, and the lethal attack
	# the ignore was bought for died with it.
	var freed: CardInstance = _freed_by_cost(game, candidates, asked) \
		if paying and profile.forecasts_tactics and candidates.size() > 1 else null
	# ...nor the target of the spell being cast (campaign fix-ai-a, w6-12).
	var spare_targets := paying and p_pid == pid and not _cost_spares.is_empty() \
		and candidates.any(func(c: CardInstance) -> bool: return not _cost_spares.has(c.id))
	# THE ONE PICK (campaign 2026-12-18, outlet_picks.gd): a "Select <thing>
	# to sacrifice." cost of ours — the body an arm chose, else the picker
	# ([member AiProfile.picks_outlet_fodder]); null keeps the answer below.
	if paying and p_pid == pid:
		var picked: CardInstance = OUTLET_PICKS.answer(game, self, candidates, asked, prompt,
			freed, _cost_spares if spare_targets else {})
		if picked != null:
			return picked
	var best: CardInstance = null
	for inst in candidates:
		if inst == freed or (spare_targets and _cost_spares.has(inst.id)):
			continue
		if best == null:
			best = inst
		elif paying:
			# The body a cost eats is priced the way [method
			# _sacrifice_price] priced it when the activation was chosen,
			# so the two cannot disagree about which land goes.
			if _own_value(game, inst) < _own_value(game, best):
				best = inst
		elif tribute:
			if _tribute_value(game, inst) < _tribute_value(game, best):
				best = inst
		elif Evaluator.card_value(inst.data) > Evaluator.card_value(best.data):
			best = inst
	return best


## The candidate of a cost question [param asked] that the cost is paid to
## FREE: the creature an Aura named by the question's source holds, when
## that Aura's effect is one its host's controller may sacrifice to ignore
## ([member CardData.ignore_effect_sacrifice], CR 116.2d — Volrath's
## Curse). Null for every other cost. Read off the public board: the Aura
## attached to the candidate and the question's own source line.
func _freed_by_cost(game: MtgGame, candidates: Array[CardInstance],
		asked: PlayerChoice) -> CardInstance:
	if asked == null or asked.source == "":
		return null
	for inst in candidates:
		for aura_id in inst.attachments:
			var aura := game.find_instance(int(aura_id))
			if aura != null and aura.zone == Mtg.Zone.BATTLEFIELD \
					and aura.attached_to == inst.id \
					and not aura.data.ignore_effect_sacrifice.is_empty() \
					and aura.data.card_name == asked.source:
				return inst
	return null


## THE TRIBUTE (2026-09-08, AiProfile.feeds_worst): is this card ask a
## LOSS for the seat answering it — one of its own to sacrifice, to be
## destroyed, or to discard — rather than the gain every other card ask
## is (a tutor, a Regrowth, a Reanimate)? Read off the two things every
## such ask shares: the candidates are all the seat's own, and the line
## it is asked with says what happens to the one it names. The words are
## [constant TRIBUTE_WORDS], the vocabulary of the pool's own prompts
## ("Sacrifice a creature to Lord of the Pit", "The Abyss: choose a
## nonartifact creature to be destroyed", "Select card drawn this turn
## to discard."); an ask an OPPONENT answers about our cards (Demonic
## Hordes' "Choose a land for X's controller to sacrifice") fails the
## first test and stays the gain it is for them.
func _tribute_ask(p_pid: int, candidates: Array[CardInstance], prompt: String) -> bool:
	if candidates.is_empty():
		return false
	var loss := false
	for word in TRIBUTE_WORDS:
		if prompt.findn(word) >= 0:
			loss = true
			break
	if not loss:
		return false
	for inst in candidates:
		if inst.controller_id != p_pid:
			return false
	return true


## The words a card ask uses when the card named is lost by the seat
## naming it. Matched case-blind, anywhere in the prompt.
const TRIBUTE_WORDS: Array[String] = ["sacrifice", "destroy", "discard", "bury"]


## What a tribute costs the seat: a permanent by [method _own_value] (a
## land's scarcity and colour counted, the way a cost's sacrifice prices
## it), a card in hand by [method Evaluator.card_value].
func _tribute_value(game: MtgGame, inst: CardInstance) -> float:
	if inst.zone == Mtg.Zone.BATTLEFIELD:
		return _own_value(game, inst)
	return Evaluator.card_value(inst.data)


# ---------------------------------------------------------- the tutor's pick --

## THE TUTOR (2026-09-10, AiProfile.tutors_for_the_turn): is this card ask
## a search of OUR OWN LIBRARY — the one gain ask whose answer is an
## ORDER rather than a maximum?
##
## Structural, like [method _tribute_ask] and for the same reason: no card
## is named and no prompt is read. Every candidate sits in the library,
## which is true of a Demonic Tutor's whole deck, an Untamed Wilds' basic
## lands, a Land Tax's three, a Transmute Artifact's artifacts and an
## Aladdin's Lamp's top X — and of nothing else the pilot is asked. The
## graveyard's own gain asks (Regrowth, Recall) are not here: they go
## through [method _choose_targets], which has had its own land rule since
## the second pass. An ask ordered by the card ([member
## PlayerChoice.ordered] — Natural Selection's restack) never reaches this,
## having been answered above.
func _tutor_ask(p_pid: int, candidates: Array[CardInstance]) -> bool:
	if candidates.is_empty():
		return false
	for inst in candidates:
		if inst.zone != Mtg.Zone.LIBRARY or inst.controller_id != p_pid:
			return false
	return true


## What the tutor takes, in the order the casting note ranks it
## (docs/forge/casting.md P9; [forge] `ChangeZoneAi.java:1641-1645` and
## `:630-656`, commit `b09a3d3f`, read for the ORDER and not for its
## numbers — its key-card list is a deck resource file this project does
## not have and would not read, and step 3 stands in its place).
##
## 1. A LAND WHEN SHORT. [method _land_light] already says what short is —
##    fewer than a working four, or fewer than the hand's biggest spell
##    wants — and the fetch is only the answer when the land drop is not
##    already covered from hand and nothing we hold is castable at all.
##    Forge's three clauses exactly; the third is asked of the mana our
##    BOARD makes ([method _mana_permanents]) and not of what is untapped,
##    because at the moment a search resolves the lands that paid for it
##    are tapped and "nothing castable" would be true of every board.
##    Which land is [method _tutor_land]'s.
## 2. WHAT NEXT TURN CAN CAST — the board's sources plus the one land the
##    turn allows. The candidates that fit, if any: a Hypnotic Specter on
##    three lands rather than the Mahamoti Djinn four turns away. No turn
##    number gates it: late in a game the filter admits everything and the
##    step costs nothing, which is Forge's `turn <= 3` without the number.
## 3. THE CARD WORTH MOST ON THIS BOARD, [method _tutor_worth], which is
##    the whole difference between fetching for the game and fetching for
##    the turn.
func _tutor_pick(game: MtgGame, candidates: Array[CardInstance]) -> CardInstance:
	var sources := _mana_permanents(game)
	if _land_light(game) and not _holding_a_land(game) \
			and not _castable_within(game, sources):
		var land := _tutor_land(game, candidates)
		if land != null:
			return land
	var shortlist: Array[CardInstance] = []
	for inst in candidates:
		if inst.data.cost.mana_value() <= sources + 1:
			shortlist.append(inst)
	if shortlist.is_empty():
		shortlist = candidates
	var best: CardInstance = null
	var best_worth := 0.0
	for inst in shortlist:
		var worth := _tutor_worth(game, inst)
		worth += _study_cast_bonus(game, inst, worth)
		if best == null or worth > best_worth:
			best = inst
			best_worth = worth
	return best


## How many permanents of ours make mana — tapped ones counted, because
## they untap (CR 502.1) and this is a question about turns rather than
## about the pool. Forge's `manaSources`; next turn's reach is this plus
## the one land the turn allows.
func _mana_permanents(game: MtgGame) -> int:
	var sources := 0
	for inst in game.players[pid].battlefield:
		if not inst.cur_mana_abilities.is_empty():
			sources += 1
	return sources


## Is a land already in hand? The drop the fetch would buy is covered.
func _holding_a_land(game: MtgGame) -> bool:
	for inst in game.players[pid].hand:
		if inst.is_land():
			return true
	return false


## Does the hand hold a spell [param reach] mana can pay for? Read off the
## printed mana value alone — the colours are what [method _tutor_land]
## fixes, and a hand of coloured cards with no land to cast them is
## exactly the board the land fetch exists for.
func _castable_within(game: MtgGame, reach: int) -> bool:
	for inst in game.players[pid].hand:
		if not inst.is_land() and inst.data.cost.mana_value() <= reach:
			return true
	return false


## Which land the fetch takes: the one that makes the colour the hand is
## missing most ([method _colour_shortfall], the same reading [method
## _try_play_land] chooses the drop by), and among equals the one worth
## most to us ([method Evaluator.land_value]: scarcity, a dual, the only
## source of a colour, a land that does more than make mana). Null when
## the search offers no land at all.
func _tutor_land(game: MtgGame, candidates: Array[CardInstance]) -> CardInstance:
	var shortfall := _colour_shortfall(game)
	var best: CardInstance = null
	var best_fixes := 0.0
	var best_worth := 0.0
	for inst in candidates:
		if not inst.is_land():
			continue
		var fixes := 0.0
		for ability in inst.data.mana_abilities:
			for pair in ability.produces:
				fixes = maxf(fixes, float(shortfall.get(int(pair[0]), 0)))
		var worth := Evaluator.land_value(game, inst)
		if best == null or fixes > best_fixes \
				or (fixes == best_fixes and worth > best_worth):
			best = inst
			best_fixes = fixes
			best_worth = worth
	return best


## What a fetched card is worth ON THIS BOARD rather than on its own.
##
## Two shapes have a board reading in this file already and both are used
## here, which is why the third step of P9 costs nothing new: a SWEEPER is
## worth what the sweep would swing ([method _sweep_value] — a Wrath is
## the best card in the deck against four creatures and the worst against
## none), and a LEVELLER what each side would lose ([method _level_value],
## under the knob that owns it). Everything else keeps its printed worth
## ([method _card_value], which prices the pool's `*/*` creatures by what
## they cost). It is the same pair of readings [method _size_and_aim]
## opens with, so the tutor and the caster cannot disagree about which
## card the board wants.
##
## The leveller's reading is exact at this moment and not by luck: the
## search is resolving, so the tutor itself has left the hand and the
## fetched card has not arrived — which is the hand size [method
## _level_value] would see with the leveller in hand and its own copy
## discounted.
##
## WHAT IS NOT READ, and it is P9's own third line: "a Moat when their
## creatures are ground-bound" and "the finisher when the board is ours"
## have no reading in this engine to borrow, and inventing one for a
## fetch would be a card-shaped rule in the one place the ladder forbids
## it. Named in docs/ai-difficulty.md §5.
func _tutor_worth(game: MtgGame, inst: CardInstance) -> float:
	var intent := _intent_of(inst)
	if intent.sweeper != null and not _choice_modal(inst.data):
		return _sweep_value(game, intent.sweeper, 0)
	if intent.levels and profile.levels_boards and not _choice_modal(inst.data):
		return _level_value(game, inst)
	return _card_value(inst.data)


# --- Pack 9 E2: buyback rows ---

## The least life the pilot keeps after paying a LIFE buyback ("Buyback—
## Pay 4 life", Slaughter): the same line [member AiProfile.minds_pain] pilots draw
## for a pain land's last points, set high because the card it buys back
## is a repeat, not an answer the game needs now.
const BUYBACK_LIFE_FLOOR := 10


## THE BUYBACK ROW, OR THE PRINTED ONE (Pack 9 E2, 2026-10-06,
## [member AiProfile.forecasts_tactics]): the index of [param data]'s
## buyback row ([method CardData.with_buyback]) when paying it is worth it
## now, else -1 (the printed row, which is what the pilot paid before
## Pack 9 and what a profile with the gate off still pays). The minimum
## sense, read from the public board and the pilot's own hand only:
## - the row must be payable now ([method MtgGame.payment_row_refusal]:
##   its mana with Memory Crystal's discount, its life, its objects);
## - its mana must not starve another card castable at this moment — a
##   card both rows could not cast beside it is no loss, a card the printed
##   row leaves room for and the buyback row does not is;
## - a land it sacrifices leaves the pilot at or above its land floor
##   (the hand's dearest card + 1, at least three lands), and every object
##   it eats (a land, two cards from the hand) is worth less than the card
##   it buys back ([method AlliancesTactics.object_price]);
## - a life payment leaves [constant BUYBACK_LIFE_FLOOR] life or more.
## An {X} spell answers -1 here and is decided once its X is sized
## ([method _x_buyback_row], from [method _plan_spell_choice] and
## [method _cast_response]); a modal spell with buyback rows per mode pays
## its printed row (the pool has none).
func _buyback_row(game: MtgGame, data: CardData) -> int:
	var rows := data.buyback_rows()
	if rows.size() != 1 or data.cost.has_x or data.modes.size() != 2:
		return -1
	var row: int = rows[0]
	var spell: CardInstance = null
	for card in game.playable_cards(pid):
		if card.data == data:
			spell = card
			break
	if spell == null or game.payment_row_refusal(pid, spell, row) != "":
		return -1
	var pay: Dictionary = data.payment_option(row)
	var me := game.players[pid]
	var life := int(pay.get("life", 0))
	if life > 0 and me.life - life < BUYBACK_LIFE_FLOOR:
		return -1
	var groups: Array = pay.get("object_costs", [])
	if not groups.is_empty():
		if _buyback_breaks_land_floor(game, spell, groups):
			return -1
		if ALLIANCES_TACTICS.object_price(game, self, spell, groups) \
				>= Evaluator.card_value(data):
			return -1
	return row if not _buyback_starves(game, spell, row) else -1


## Would [param spell]'s buyback row [param row] take the mana another
## card castable NOW needs ([method _buyback_row])? Our own hand and our
## own untapped sources only. [param x] is the X both rows are cast at
## (an X spell's buyback, [method _x_buyback_row]).
func _buyback_starves(game: MtgGame, spell: CardInstance, row: int, x := 0) -> bool:
	var sources := _spell_sources(game)
	var surcharge := game.spell_surcharge(pid, spell.data) + _generic_x(spell.data, x)
	var printed := game.spell_cost_for(pid, spell.data, x, 0, spell)
	var bought := game.spell_cost_for(pid, spell.data, x, row, spell)
	for other in game.playable_cards(pid):
		if other == spell or other.is_land() or other.data == spell.data:
			continue
		if game.cast_timing_refusal(pid, other) != "":
			continue
		var other_cost := game.spell_cost_for(pid, other.data)
		var extra := surcharge + game.spell_surcharge(pid, other.data)
		if not _buyback_affordable(sources, _combined_cost(printed, other_cost), extra):
			continue   # they never both fit: the buyback costs that card nothing
		if not _buyback_affordable(sources, _combined_cost(bought, other_cost), extra):
			return true
	return false


func _buyback_affordable(sources: Array, cost: ManaCost, extra: int) -> bool:
	return (_cost_is_free(cost) and extra <= 0) \
		or not _plan_taps_from(sources, cost, extra).is_empty()


## Would the buyback's SACRIFICE of a land drop the pilot below its land
## floor — the dearest other card in hand + 1, and never under three lands?
func _buyback_breaks_land_floor(game: MtgGame, spell: CardInstance, groups: Array) -> bool:
	var lands := 0
	for perm in game.players[pid].battlefield:
		if perm.is_land():
			lands += 1
	var lost := 0
	for group in groups:
		if String(group.get("operation", "")) != "sacrifice":
			continue
		var filter: Callable = group.get("filter", Callable())
		var eats_land := false
		for perm in game.players[pid].battlefield:
			if perm.is_land() and (not filter.is_valid() or bool(filter.call(perm))):
				eats_land = true
				break
		if eats_land:
			lost += int(group.get("count", 1))
	if lost == 0:
		return false
	var dearest := 0
	for card in game.players[pid].hand:
		if card != spell and not card.is_land():
			dearest = maxi(dearest, card.data.cost.mana_value())
	return lands - lost < maxi(3, dearest + 1)


# --- Pack 9 stage 4 (p9-ai-1): payment rows a permanent grants, X buyback ---

## What a point of mana SAVED is worth when the printed row is payable too
## ([method _granted_row]): the price a granted row may charge in objects
## for each mana it leaves untapped. Half a card for two mana — a Dream
## Halls discard is never paid to save mana that would sit idle, while
## Aluren's free row (no objects at all) always is.
const GRANTED_ROW_MANA_PRICE := 0.5


## THE GRANTED ROW (Pack 9 E2, 2026-10-06, [member AiProfile.forecasts_tactics]):
## the index into [method MtgGame.payment_rows] of the row a PERMANENT
## grants [param data] (Dream Halls: "discard a card that shares a colour
## with it"; Aluren: a creature of mana value 3 or less for nothing) that
## the pilot pays with, or -1 for the printed row. A row is taken when it
## is payable now ([method MtgGame.payment_row_refusal]) and what it eats
## — the objects at the pilot's own prices ([method
## AlliancesTactics.object_price]), any life at the reaper's rate — is
## worth less than what it saves: the card itself when the printed row
## cannot be paid, else [constant GRANTED_ROW_MANA_PRICE] per mana left
## untapped. The cheapest such row. Only a non-modal spell with no {X}
## (an alternative cost makes X 0, CR 107.3b; the mode and target readers
## index a modal card's modes by row). Our hand and the public board only.
func _granted_row(game: MtgGame, data: CardData, inst: CardInstance = null) -> int:
	if data.is_modal() or data.cost.has_x or data.is_land():
		return -1
	var spell := inst
	if spell == null:
		for card in game.playable_cards(pid):
			if card.data == data:
				spell = card
				break
	if spell == null:
		return -1
	var rows := game.payment_rows(pid, spell)
	if rows.size() <= 1:
		return -1
	var surcharge := game.spell_surcharge(pid, data)
	var printed := game.spell_cost_for(pid, data, 0, 0, spell)
	var printed_payable := (_cost_is_free(printed) and surcharge <= 0) \
		or not _plan_taps_from(_spell_sources(game), printed, surcharge,
			game.mana_usage_keys(data, spell)).is_empty()
	var worth := _card_value(data)
	var me := game.players[pid]
	var best := -1
	var best_price := INF
	for i in range(1, rows.size()):
		var row: Dictionary = rows[i]
		if int(row.get("granted_by", -1)) < 0:
			continue
		if game.payment_row_refusal(pid, spell, i) != "":
			continue
		var pay: Dictionary = row.get("payment", {})
		var price := 0.0
		var groups: Array = pay.get("object_costs", [])
		if not groups.is_empty():
			price += ALLIANCES_TACTICS.object_price(game, self, spell, groups)
			if is_inf(price):
				continue
		var life := int(pay.get("life", 0))
		if life > 0:
			if life >= me.life:
				continue
			price += float(life) * _life_price(me.life)
		var saved := printed.mana_value() - game.spell_cost_for(pid, data, 0, i, spell).mana_value()
		if printed_payable:
			if saved <= 0 or price > float(saved) * GRANTED_ROW_MANA_PRICE:
				continue
		elif price >= worth:
			continue
		if price < best_price:
			best = i
			best_price = price
	return best


## BUYBACK ON AN X SPELL (Pack 9, 2026-10-06, [member AiProfile.forecasts_tactics]):
## [param spell]'s buyback row when it is a mana buyback that the sources
## still cover at the X [method _plan_spell_choice] sized ([param x]) and
## whose mana starves no other card castable now ([method _buyback_starves]);
## -1 for the printed row. Fanning the Flames is the pool's one such card:
## X for the creature it kills, then {3} more to keep it.
func _x_buyback_row(game: MtgGame, spell: CardInstance, x: int) -> int:
	var data := spell.data
	var rows := data.buyback_rows()
	if rows.size() != 1 or data.modes.size() != 2:
		return -1
	var row: int = rows[0]
	var pay: Dictionary = data.payment_option(row)
	if int(pay.get("life", 0)) > 0 or not Array(pay.get("object_costs", [])).is_empty():
		return -1
	if game.payment_row_refusal(pid, spell, row) != "":
		return -1
	var cost := game.spell_cost_for(pid, data, x, row, spell)
	var extra := _generic_x(data, x) + game.spell_surcharge(pid, data)
	if not (_cost_is_free(cost) and extra <= 0) \
			and _plan_taps_from(_spell_sources(game), cost, extra,
				game.mana_usage_keys(data, spell)).is_empty():
		return -1
	return row if not _buyback_starves(game, spell, row, x) else -1


## MEMORY CRYSTAL (Pack 9, 2026-10-06, [member AiProfile.forecasts_tactics]):
## what a permanent that makes BUYBACK cheaper ([method
## CardData.with_buyback_modifier]) is worth to this pilot — the buyback
## cards of its own hand, and a little for each of its own registered
## list's (deck_names: our list, never theirs, never the library order).
## 0.0 when we hold and run none: a discount on nothing.
func _buyback_modifier_value(game: MtgGame, inst: CardInstance) -> float:
	var in_hand := 0
	var seen := {}
	for card in game.players[pid].hand:
		if card != inst and card.data.has_buyback():
			in_hand += 1
			seen[card.data.card_name] = int(seen.get(card.data.card_name, 0)) + 1
	var listed := 0
	for card_name in game.players[pid].deck_names:
		var data := CardRegistry.get_card(String(card_name))
		if data != null and data.has_buyback():
			listed += 1
	listed = maxi(0, listed - in_hand)
	if in_hand == 0 and listed == 0:
		return 0.0
	return 1.5 * float(in_hand) + minf(0.25 * float(listed), 2.0)


## THE LIFE AN X PAID IN LIFE MAY TAKE ("As an additional cost to cast
## this spell, pay X life" — Hatred, Necrologia; Pack 9, 2026-10-06). The
## largest X that leaves the pilot four life — the line it always drew —
## and, under [member AiProfile.forecasts_tactics], also one more than the
## power their creatures can swing at us next turn: a Necrologia for five
## that leaves us dead to the board on the table is the game handed over.
## Their creatures are public; their hand is not read.
func _life_x_cap(game: MtgGame) -> int:
	var floor := 4
	if profile.forecasts_tactics:
		var power := 0
		for body in game.players[game.opponent_of(pid)].battlefield:
			if body.is_creature() and not body.has_keyword(Mtg.Keyword.DEFENDER) \
					and not body.cur_cant_attack:
				power += maxi(body.cur_power, 0)
		floor = maxi(floor, power + 1)
	return maxi(0, game.players[pid].life - floor)


# --- Pack 9 stage 4 (p9-ai-1): the stack (E6) ---

## "THIS SPELL CAN'T BE COUNTERED" (Pack 9 E6, Scragnoth;
## [member AiProfile.forecasts_tactics]): is the spell [param top_ref]
## names one [method MtgGame.counter_spell] would leave on the stack? The
## shared [CounterEffect] asks this itself ([method
## CounterEffect.affects_spell]); the card-local counters this file finds
## by their printed line (Power Sink, Mana Drain, Spell Blast, Force Spike)
## ask it here, or are thrown away. False with the gate off (the old
## reading).
func _uncounterable(game: MtgGame, top_ref: TargetRef) -> bool:
	if not profile.forecasts_tactics or top_ref == null or top_ref.is_player:
		return false
	var card := game.find_instance(top_ref.instance_id)
	return card != null and game.spell_cant_be_countered(card)


## ERTAI'S MEDDLING (Pack 9 E6, 2026-10-06, [member AiProfile.forecasts_tactics]):
## "Target spell's controller exiles it with X delay counters on it" — not
## a counter (CR 701.5a), so it works on a spell that can't be countered,
## and the spell comes back as a copy when the counters run out. Cast at
## the spell [method _try_counter] has already judged worth an answer
## ([method _counter_clears_bar]) when no counter in hand answered it, at
## the largest X the mana pays (X can't be 0): every turn of delay is a
## turn the threat is not on the table. Read by the effect's declared
## shape (`delay_spell`), never at our own spell (the caller's guard).
func _try_delay(game: MtgGame, top_ref: TargetRef) -> String:
	if not profile.forecasts_tactics:
		return ""
	var sources := _spell_sources(game)
	for inst in game.playable_cards(pid):
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue
		for effect in inst.data.spell_effects:
			if effect.ai_role != &"delay_spell" or effect.target_spec == null:
				continue
			var x := 1
			if inst.data.cost.has_x:
				x = _max_affordable_x(game, inst.data.cost, game.spell_surcharge(pid, inst.data)
					+ game.targets_surcharge([top_ref], inst) + OWN_GOAL.cast_mana_toll(game, self, inst), sources,   # the X leaves a toll on the cast
					inst.data.x_color, game.mana_usage_keys(inst.data, inst))
			if x < 1 or not game.target_legal_at(effect.target_spec, top_ref, inst, x):
				continue
			var cast := _cast_response(game, inst, [top_ref], 0, "", x)
			if cast != "":
				return cast
	return ""


# --- Campaign fix-ai-a: burn, removal and targeting (2026-10-07) ---
#
# The whole-game campaign's targeting pass. Every reading below is behind
# [member AiProfile.forecasts_tactics] (off: the pilot as it was) and reads
# the public table and this seat's own hand only (docs/fair-play.md).


## THE VOLLEY (campaign w6-3): the burn in hand that, cast now at the
## opponent's face, deals at least their life BETWEEN THEM, as `{instance
## id: X}` (X is 0 for a fixed spell) — or `{}`. [method _lethal_burn]
## asks one spell at a time, so two Lightning Bolts at six life were each
## "not lethal", were held for a creature, and the won game was passed.
##
## One mana plan pays the whole volley ([method _combined_cost] over the
## board's sources): the fixed spells biggest first, then at most one X
## spell sized by what that plan leaves — only in a main phase of ours,
## where [method _try_cast_best] casts it at that X. A spell's face damage
## is the engine's own public prediction ([method MtgGame.predict_damage],
## this seat the viewer): a prevention shield or Ali from Cairo's floor on
## the table is read, a card their hand may hold is not. The volley's
## recoil must leave us alive. A single spell that is lethal alone is a
## volley of one, and it is aimed at the face like the rest.
func _burn_volley(game: MtgGame, sources: Array) -> Dictionary:
	if not profile.forecasts_tactics:
		return {}
	var me := game.players[pid]
	var opponent := game.opponent_of(pid)
	var life := game.players[opponent].life
	if life <= 0:
		return {}
	var face := TargetRef.player(opponent)
	var main := game.sorcery_timing_open(pid)
	var fixed: Array = []   # [dealt, inst, intent]
	var xs: Array = []      # [inst, intent]
	for inst in me.hand:
		if inst.is_land() or _choice_modal(inst.data):
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "" \
				or game.cast_timing_refusal(pid, inst) != "":
			continue
		var intent := _intent_of(inst)
		if intent.target_spec == null or intent.sweeper != null or intent.unknown:
			continue
		if intent.damage <= 0 and not intent.damage_uses_x and intent.life_loss <= 0:
			continue
		if _target_slots(inst.data) != 1:
			continue   # Cone of Flame's 1-2-3 is not six at one face
		if not inst.data.additional_sacrifice.is_empty() or inst.data.life_payment(0) > 0 \
				or not game.spell_object_costs(inst.data, 0, pid, inst).is_empty():
			continue   # Kaervek's Spite discards the rest of the volley
		if not intent.target_spec.is_legal(game, face, inst):
			continue
		if inst.data.cost.has_x:
			if main and intent.damage_uses_x and inst.data.x_color == 0 \
					and not inst.data.additional_life_is_x:
				xs.append([inst, intent])
			continue
		var dealt := _face_dealt(game, inst, intent, 0, face)
		if dealt > 0:
			fixed.append([dealt, inst, intent])
	if fixed.is_empty() and xs.is_empty():
		return {}
	fixed.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	var out := {}
	var total := 0
	var recoil := 0
	var cost := ManaCost.new()
	var extra := 0
	for row in fixed:
		var inst: CardInstance = row[1]
		var intent: EffectIntent = row[2]
		if recoil + intent.self_damage >= me.life:
			continue
		var next_cost := _combined_cost(cost, inst.data.cost)
		var next_extra := extra + game.spell_surcharge(pid, inst.data)
		if not _volley_payable(game, sources, next_cost, next_extra):
			continue
		cost = next_cost
		extra = next_extra
		recoil += intent.self_damage
		total += int(row[0])
		out[inst.id] = 0
		if total >= life:
			return out
	for row in xs:
		var inst: CardInstance = row[0]
		var intent: EffectIntent = row[1]
		if recoil + intent.self_damage >= me.life:
			continue
		var surcharge := extra + game.spell_surcharge(pid, inst.data)
		var x := _max_affordable_x(game, inst.data.cost, surcharge + cost.mana_value(),
			sources, inst.data.x_color, game.mana_usage_keys(inst.data, inst))
		while x > 0 and not _volley_payable(game, sources,
				_combined_cost(cost, game.spell_cost_for(pid, inst.data, x)),
				surcharge + _generic_x(inst.data, x)):
			x -= 1
		if x > 0 and total + _face_dealt(game, inst, intent, x, face) >= life:
			out[inst.id] = x
			return out
	return {}


## [method _burn_volley]'s plan test: [param cost] plus [param extra]
## generic, paid from [param sources] without the taps' pain being our
## last life.
func _volley_payable(game: MtgGame, sources: Array, cost: ManaCost, extra: int) -> bool:
	if _free_at(cost, extra):
		return true
	var plan := _plan_taps_from(sources, cost, extra)
	return not plan.is_empty() and not _pain_kills(game, sources, plan)


## What [param inst] at X = [param x] would take off [param face]'s life:
## the damage the engine predicts lands (public prevention read, this
## seat the viewer) plus a life loss nothing prevents.
func _face_dealt(game: MtgGame, inst: CardInstance, intent: EffectIntent,
		x: int, face: TargetRef) -> int:
	var dealt := 0
	var dmg := intent.damage_at(x)
	if dmg > 0:
		dealt = int(game.predict_damage(inst, face, dmg, false, 1, pid)["dealt"])
	return dealt + maxi(intent.life_loss, 0)


## How many targets [param data]'s spell names — one per targeted effect,
## its minimum count where it asks for several.
static func _target_slots(data: CardData) -> int:
	var n := 0
	for e in data.spell_effects:
		if e.target_spec != null:
			n += maxi(e.target_min, 1)
	return n


## The ranking choice [method _try_cast_best] makes for a member of the
## volley: the face, the volley's X, the game's worth.
func _volley_choice(game: MtgGame, inst: CardInstance, volley: Dictionary) -> Dictionary:
	return {"mode": 0, "x": int(volley[inst.id]),
		"targets": [TargetRef.player(game.opponent_of(pid))], "value": LETHAL_WORTH}


## THE CLEANUP'S SURPLUS (campaign w2-8): at our own end step, with more
## cards than the hand may keep, an instant the discard would throw away
## ([method answer_discard]'s own pick) is cast first when it has any use
## at all — removal at their best victim, or burn at their face. A Bolt
## that goes to the graveyard unused is a card thrown away twice. A pump is
## not fired. "" when nothing qualifies.
##
## A DRAW IS FIRED TOO (bug hunt 2026-10-21): "it only grows the hand" was
## the reason it was not, and the hand it grows is the one the cleanup
## cuts anyway — an Ancestral Recall cast here is the best seven of ten
## cards kept, where discarded it is the same seven and the Recall gone.
## The Wizard threw it away with two Islands open. Aimed at our own seat,
## so a draw that also harms its target is left alone, and never into the
## end of a library ([method _library_slack]).
func _fire_surplus_instants(game: MtgGame) -> String:
	if not profile.forecasts_tactics:
		return ""
	var me := game.players[pid]
	var over := me.hand.size() - me.max_hand_size
	if over <= 0:
		return ""
	var opponent := game.opponent_of(pid)
	var sources := _spell_sources(game)
	for inst in answer_discard(game, pid, over):
		if not inst.is_type(Mtg.CardType.INSTANT) or _choice_modal(inst.data) \
				or inst.data.cost.has_x:
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue
		var intent := _intent_of(inst)
		if intent.pumps or intent.draws_use_x or intent.self_damage >= me.life:
			continue
		var surcharge := game.spell_surcharge(pid, inst.data)
		if intent.draws > 0:
			if me.library.size() <= intent.draws or intent.draws > _library_slack(game) \
					or intent.damage > 0 or intent.life_loss > 0 or intent.removes \
					or intent.bounces or intent.discards > 0 or intent.mills > 0 \
					or not _volley_payable(game, sources, inst.data.cost, surcharge):
				continue
			var aimed: Array = []
			if intent.target_spec != null:
				if not intent.target_spec.is_legal(game, TargetRef.player(pid), inst):
					continue
				aimed = [TargetRef.player(pid)]
			var drawn := _cast_response(game, inst, aimed, 0,
				"cast %s rather than discard it" % inst.data.card_name)
			if drawn != "":
				return drawn
			continue
		if intent.target_spec == null:
			continue
		if not _volley_payable(game, sources, inst.data.cost, surcharge):
			continue
		var targets: Array = []
		if intent.answers_creatures():
			var victim := _best_victim(game, inst, intent, 0)
			if victim != null:
				targets = [TargetRef.card(victim)]
		if targets.is_empty() and (intent.damage > 0 or intent.life_loss > 0) \
				and intent.target_spec.is_legal(game, TargetRef.player(opponent), inst):
			targets = [TargetRef.player(opponent)]
		if targets.is_empty():
			continue
		var cast := _cast_response(game, inst, targets, 0,
			"cast %s rather than discard it" % inst.data.card_name)
		if cast != "":
			return cast
	return ""


## What a card in our hand is worth KEEPING at a discard (campaign w2-8):
## its printed worth, divided by one plus the mana it is still short of —
## [param reach] is the mana our table makes and a land drop in hand adds
## ([method _next_turn_reach]). A Craw Wurm on two lands is four turns from
## being anything and goes before a Lightning Bolt castable tonight; a land
## is priced by the caller's own rule.
static func _discard_worth(inst: CardInstance, reach: int) -> float:
	var value := Evaluator.card_value(inst.data)
	if inst.is_land() or value <= 0.0:
		return value
	var gap := maxi(inst.data.cost.mana_value() - reach, 0)
	return value / float(1 + gap)


## The mana this seat's table makes (tapped or not: next turn's — [method
## _mana_reach]), plus one for a land in hand.
func _next_turn_reach(game: MtgGame) -> int:
	var reach := _mana_reach(game, null)
	for inst in game.players[pid].hand:
		if inst.is_land():
			reach += 1
			break
	return reach


## THE ARRIVAL THAT CAN ONLY HIT US (campaign w6-4): would casting
## [param inst] put a MANDATORY "when this enters, <harm> target …"
## trigger on the stack whose every legal target is ours? A target is
## chosen as the trigger goes on the stack (CR 603.3d) and a trigger with
## any legal target cannot be skipped, so with nothing of theirs to name
## Fire Imp kills our Bears, Nekrataal destroys our own creature,
## Oubliette phases ours out — and Man-o'-War, with no other creature on
## the table, names itself and was cast again in the same main phase,
## mana spent for nothing each time. Read off the card: the trigger's own
## target spec against the public board (the arriving body counted as a
## target of ours where the spec would take it), its harm from the effect
## it carries ([method _arrival_trigger_harms]). A target of theirs, no
## legal target at all (the trigger is removed), a "may" trigger or a
## liability of ours to name all leave the cast alone.
func _forced_arrival_harm(game: MtgGame, inst: CardInstance) -> bool:
	if not profile.forecasts_tactics or not inst.data.is_permanent_type():
		return false
	var entry := GameEvent.new(Mtg.EventType.ENTERS_BATTLEFIELD,
		{"instance": inst, "controller": pid})
	for trig in inst.data.triggered_abilities:
		if not trig.listens(Mtg.EventType.ENTERS_BATTLEFIELD) or trig.target_spec == null \
				or trig.target_min < 1:
			continue
		if trig.condition.is_valid() and not bool(trig.condition.call(game, inst, entry)):
			continue
		# A trigger that carries its own plan says, slot by slot, whether
		# it harms what it targets ([method _arrival_plan]): its printed
		# words are not read ("return target creature card from your
		# graveyard" is no bounce, "-1/-1 counters" is harm).
		var plan: Object = _arrival_plan(trig)
		if plan != null:
			if bool(plan.call(&"is_optional")):
				continue
			for slot in trig.target_slot_count():
				if bool(plan.call(&"slot_harms", slot)) \
						and _arrival_slot_forced(game, inst, trig.slot_spec(slot)):
					return true
			continue
		if not _arrival_trigger_harms(trig):
			continue
		if _arrival_slot_forced(game, inst, trig.target_spec):
			return true
	return false


## The plan an arrival trigger carries, bound to its resolution: an object
## that answers `is_optional()` and `slot_harms(slot)` for each of its
## target slots (the data-built cards bind one). Null for every trigger
## that carries none.
func _arrival_plan(trig: TriggeredAbility) -> Object:
	if not trig.on_resolve.is_valid():
		return null
	for arg in trig.on_resolve.get_bound_arguments():
		if arg is Object and arg != null and (arg as Object).has_method(&"slot_harms") \
				and (arg as Object).has_method(&"is_optional"):
			return arg
	return null


## Must a harmful arrival target of [param spec] land on one of ours —
## nothing of theirs to name, something of ours (the arriving body
## counted), and no liability of ours worth naming?
func _arrival_slot_forced(game: MtgGame, inst: CardInstance, spec: TargetSpec) -> bool:
	var theirs := false
	var ours: Array = []
	for ref in spec.legal_targets(game, inst):
		if ref.is_player:
			if ref.player_id != pid: theirs = true
			else: ours.append(null)
			continue
		var card := game.find_instance(ref.instance_id)
		if card == null:
			continue
		if card.controller_id != pid: theirs = true
		else: ours.append(card)
	if theirs:
		return false
	# The arriving body is a target of ours where the spec takes it.
	if inst.data.is_creature() and spec.kind in [TargetSpec.Kind.CREATURE,
			TargetSpec.Kind.PERMANENT, TargetSpec.Kind.ANY] \
			and (not spec.filter.is_valid() or bool(spec.filter.call(inst))):
		ours.append(inst)
	if ours.is_empty():
		return false   # no legal target: the trigger is removed (CR 603.3d)
	var relief := false
	for card in ours:
		if card is CardInstance and card != inst and _own_value(game, card) < 0.0:
			relief = true   # a liability of ours is worth naming
	return not relief


## THE ARRIVAL THAT RETURNS ITSELF (review of 2026-10-21, finding ai-3;
## [member AiProfile.forecasts_tactics], which every shipped rung carries).
## Shrieking Drake's "when this enters, return a creature you control to
## its owner's hand" is not targeted — the creature is chosen as it
## resolves, from a list its script orders with the Drake itself first —
## so [method _forced_arrival_harm], which reads target specs, never saw
## it, and [method answer_card] took the first of an ordered list. Every
## Drake the pilot cast came straight back: three Islands, three casts in
## one main phase, the Drake in hand at the end and the Islands tapped,
## on every rung with the loop runner on or off.
##
## So the cast is passed over when that arrival would return the arriving
## body and nothing better — unless the table pays for each arrival (a
## Soul Warden's life, a Pandemonium's damage: [method _arrival_paid_out]),
## which is the reason the Aluren loops cast it. A body of ours worth
## returning instead ([method _rebuy_pick]) makes the cast a good one: that
## body goes back and the Drake stays. The loop runner's own casts
## (CARD-COMBOS) never come through this ranking and are untouched. Read
## off the trigger's printed line ([constant SELF_RETURN_WORDS]).
func _returns_itself(game: MtgGame, inst: CardInstance) -> bool:
	if not profile.forecasts_tactics or not inst.data.is_creature():
		return false
	var entry := GameEvent.new(Mtg.EventType.ENTERS_BATTLEFIELD,
		{"instance": inst, "controller": pid})
	for trig in inst.data.triggered_abilities:
		if not trig.listens(Mtg.EventType.ENTERS_BATTLEFIELD) or trig.target_spec != null:
			continue
		if not trig.text.to_lower().contains(SELF_RETURN_WORDS):
			continue
		if trig.condition.is_valid() and not bool(trig.condition.call(game, inst, entry)):
			continue
		if _rebuy_pick(game, game.players[pid].battlefield, inst) != null:
			return false
		return not _arrival_paid_out(game, inst)
	return false


## The printed words of an untargeted arrival that returns one of its
## controller's own creatures (Shrieking Drake) — and the prompt its
## resolution asks with.
const SELF_RETURN_WORDS := "return a creature you control to its owner's hand"


## The creature of [param candidates] a "return a creature you control"
## arrival is better spent on than [param arriving] (the body that
## arrives; null when it is among the candidates as one more card): a
## creature of ours that is a liability ([method _own_value] below
## nothing), or one whose own arrival is worth having again — a "when this
## enters" that harms a target and has one of theirs to name (a Man-o'-War
## with a creature of theirs on the table). The cheapest to cast again
## first; null when there is none, and the arriving body goes back.
func _rebuy_pick(game: MtgGame, candidates: Array, arriving: CardInstance) -> CardInstance:
	var best: CardInstance = null
	for card in candidates:
		if not (card is CardInstance) or card == arriving or card.controller_id != pid \
				or card.zone != Mtg.Zone.BATTLEFIELD or not card.is_creature() or card.is_token:
			continue
		if _own_value(game, card) >= 0.0 and not _arrival_worth_repeating(game, card):
			continue
		if best == null or card.data.cost.mana_value() < best.data.cost.mana_value():
			best = card
	return best


## Does [param card] (ours, on the battlefield) carry a "when this enters"
## that would harm a target of THEIRS were it to arrive again?
func _arrival_worth_repeating(game: MtgGame, card: CardInstance) -> bool:
	for trig in card.data.triggered_abilities:
		if not trig.listens(Mtg.EventType.ENTERS_BATTLEFIELD) or trig.target_spec == null:
			continue
		if not _arrival_trigger_harms(trig):
			continue
		for ref in trig.target_spec.legal_targets(game, card):
			if ref.is_player:
				if ref.player_id != pid:
					return true
				continue
			var target := game.find_instance(ref.instance_id)
			if target != null and target != card and target.controller_id != pid:
				return true
	return false


## Does a permanent of ours trigger on [param inst] arriving — a Soul
## Warden's life, a Pandemonium's damage — so that the arrival is paid
## for whatever it returns?
func _arrival_paid_out(game: MtgGame, inst: CardInstance) -> bool:
	var entry := GameEvent.new(Mtg.EventType.ENTERS_BATTLEFIELD,
		{"instance": inst, "controller": pid})
	for perm in game.players[pid].battlefield:
		for trig in perm.cur_triggered_abilities:
			if trig.is_mana_trigger or not trig.listens(Mtg.EventType.ENTERS_BATTLEFIELD):
				continue
			if trig.condition.is_valid() and not bool(trig.condition.call(game, perm, entry)):
				continue
			return true
	return false


## Does an arrival trigger HARM what it targets, and must it? The effect
## the trigger carries when the card binds one (Portal's
## `enter(c, effect, optional)` shape: [method EffectIntent.is_harmful],
## and a bound `true` after it is "you may"); otherwise its printed line
## ([constant ARRIVAL_HARM_WORDS]), and never a line that says "you may".
func _arrival_trigger_harms(trig: TriggeredAbility) -> bool:
	var line := trig.text.to_lower()
	if line.contains("you may"):
		return false
	var args: Array = trig.on_resolve.get_bound_arguments() if trig.on_resolve.is_valid() else []
	for i in args.size():
		if not (args[i] is EffectBase):
			continue
		if i + 1 < args.size() and args[i + 1] is bool and bool(args[i + 1]):
			return false   # optional: the seat declines an own target
		var effect: EffectBase = args[i]
		if effect.ai_helpful:
			return false
		var intent := EffectIntent.read([effect])
		if not intent.unknown:
			return intent.is_harmful()
		line = effect.describe().to_lower()
		break
	for word in ARRIVAL_HARM_WORDS:
		if line.contains(word):
			return true
	return false


## The printed words of an arrival trigger that harms its target.
const ARRIVAL_HARM_WORDS: Array[String] = ["destroy target", "damage to target",
	"target creature phases out", "return target", "exile target", "tap target",
	"sacrifice target"]


## THE ESCAPE ON DEMAND (campaign w6-11, w2-3): can [param victim]'s
## controller take it out of reach of a spell or ability aimed at it, in
## response, right now — "{0}: Return this creature to its owner's hand"
## (Blinking Spirit), Foul Familiar's {B} and a life, Selenia's two life,
## Ephemeron's discard, a phase-out of its own (Rainbow Efreet), a gift of
## shroud? The regeneration shield is read before removal is spent
## ([method _shieldable]); this is the same reading for the escape, and
## for the same reason: every one of the 28 fizzles in 256 Deck Lab games
## was burn aimed at a Blinking Spirit that bounced in response. The
## ability is public, its costs are read the way [method _shieldable]
## reads theirs (open mana through our seat's eyes, a life above the
## price, a card in a hand for a discard — the hand's SIZE is public, its
## contents are not read), and its timing at this moment. Ours is never
## asked about: our own escapes are the responders' business.
func _escapes_on_demand(game: MtgGame, victim: CardInstance) -> bool:
	if not profile.forecasts_tactics or victim == null or victim.controller_id == pid:
		return false
	var who := victim.controller_id
	for ability in victim.cur_activated_abilities:
		if not _saves_itself(ability):
			continue
		if ability.tap_cost and not MIRAGE_TACTICS.can_tap_now(victim):
			continue
		if ability.sacrifice_cost or ability.exile_cost or ability.only_opponents_may_activate:
			continue
		var life_due := game.ability_life_cost(who, victim, ability)   # Pack 10 E2
		if life_due > 0 and game.players[who].life <= life_due:
			continue
		if ability.discard_cost + ability.random_discard_cost > game.players[who].hand.size():
			continue
		if game.ability_timing_refusal(who, victim, ability) != "":
			continue
		if ability.cost != null and not _their_payable(game, who, ability.cost,
				_ability_extra(game, who, victim, ability), _tap_spared(victim, ability)):
			continue
		return true
	return false


## Is [param ability] one that takes its own source out of reach — a
## return of itself to hand (an untargeted [ReturnToHandEffect], or the
## declared `self_bounce` / `self_bounce_gift` roles, which include the
## grant of shroud or protection) or a phase-out of itself
## (`phase_out_self`)?
static func _saves_itself(ability: ActivatedAbility) -> bool:
	for e in ability.effects:
		if e is ReturnToHandEffect and e.target_spec == null:
			return true
		if e.ai_role in [&"self_bounce", &"self_bounce_gift", &"phase_out_self"]:
			return true
	return false


## THE SHIELD THEY CAN STILL BUY (campaign w1-4): would [param inst], a
## creature of theirs that [param intent] kills, be regenerated — a shield
## already on it, or one its controller can pay for now ([method
## _shieldable], their open mana through our seat's eyes)? Never for an
## effect that ignores regeneration (Swords to Plowshares, Disintegrate,
## Terror), a bounce, or a creature of ours. Two Fireballs went into one
## Will-o'-the-Wisp with {B} open behind it.
func _regenerates_from(game: MtgGame, intent: EffectIntent, inst: CardInstance) -> bool:
	if not profile.forecasts_tactics or inst.controller_id == pid or not inst.is_creature():
		return false
	if intent.removal_ignores_regeneration or (intent.bounces and not intent.removes):
		return false
	return _shieldable(game, inst)


## THE ANSWER ALREADY ON THE STACK (campaign w6-8): does a spell or
## ability of OURS on the stack, aimed at [param victim], already take it
## off the table — at the size it will be when that item resolves? Every
## pump above the item resolves first (CR 608.1, last in first out), so
## their toughness is counted; a pump under it is not, and neither is a
## pump they have not yet cast (open mana is not a card — fair play). The
## defending pilot Bolted a pumping Killer Bees, saw a pump go on top of
## its Bolt, and Bolted again for nothing.
func _answered_on_stack(game: MtgGame, victim: CardInstance) -> bool:
	if not profile.forecasts_tactics:
		return false
	for i in game.stack.size():
		var item: StackItem = game.stack[i]
		if item.controller != pid or not _item_aims_at(item, victim):
			continue
		var intent := EffectIntent.read(item.effects,
			item.card.data.card_name if item.card != null else "")
		if victim.regeneration_shields > 0 and not intent.removal_ignores_regeneration:
			continue
		if intent.removes:
			if not victim.cur_indestructible:
				return true
			continue
		var grow := 0
		for j in range(i + 1, game.stack.size()):
			grow += _stack_toughness_bonus(game.stack[j], victim)
		# What the victim's own target takes: a divided spell's share, not
		# its total (gap review 2026-11-10, r1b-2).
		var dmg := 0
		for ref in item.targets:
			if ref != null and not ref.is_player and not ref.is_damage and not ref.is_ability \
					and ref.instance_id == victim.id:
				dmg = maxi(dmg, intent.damage_from(item, ref))
		if dmg > 0 and dmg >= victim.cur_toughness + grow - victim.damage:
			return true
	return false


## Does [param item] name [param victim] among its targets?
static func _item_aims_at(item: StackItem, victim: CardInstance) -> bool:
	for ref in item.targets:
		if ref != null and not ref.is_player and not ref.is_damage and not ref.is_ability \
				and ref.instance_id == victim.id:
			return true
	return false


## The toughness [param item] adds to [param victim] when it resolves: a
## pump aimed at it, or a pump of its own ability ("{G}: this creature
## gets +1/+1" — Killer Bees). 0 for anything else.
static func _stack_toughness_bonus(item: StackItem, victim: CardInstance) -> int:
	var intent := EffectIntent.read(item.effects,
		item.card.data.card_name if item.card != null else "")
	if not intent.pumps or intent.pump_toughness <= 0:
		return 0
	if (intent.pump_self and item.card == victim) or _item_aims_at(item, victim):
		return intent.pump_toughness
	return 0


## The permanents of ours the cast in progress names as targets
## (campaign w6-12), `{id: true}` — set by [method _cast_response] and
## [method _try_cast_best] around their `cast_spell` and read by
## [method answer_card], so a cost question never eats the creature the
## spell is for while anything else can pay it.
var _cost_spares: Dictionary = {}


## THE TARGET IS NOT THE FODDER (campaign w6-12): can [param inst]'s
## sacrifice-shaped costs at [param mode] and X = [param x] be paid with
## none of our own [param targets]? Wicked Reward ("as an additional cost,
## sacrifice a creature; target creature gets +4/+2") was cast to pump our
## only attacker, the cost ate that attacker, and the spell fizzled — two
## cards for nothing, six times in nine casts over the Pack 8 audit. The
## engine's own pools ([method AdditionalObjectCosts.pools]) with our
## targets taken out of every slot that removes a permanent, and its own
## matching. True with the gate off, or with no target of ours.
func _cost_spares_targets(game: MtgGame, inst: CardInstance, targets: Array,
		mode: int, x := 0) -> bool:
	if not profile.forecasts_tactics:
		return true
	var spared := _own_target_ids(game, targets)
	if spared.is_empty():
		return true
	if not inst.data.additional_sacrifice.is_empty():
		var left := 0
		for body in game.spell_cost_bodies(pid, inst)["bodies"]:
			if not spared.has(body.id):
				left += 1
		if left == 0:
			return false
	var groups: Array = game.spell_object_costs(inst.data, mode, pid, inst)
	if groups.is_empty():
		return true
	var slots: Array = game.OBJECT_COSTS.pools(game, pid, groups, inst, x)
	for slot in slots:
		var group: Dictionary = slot["group"]
		if int(group.get("zone", Mtg.Zone.BATTLEFIELD)) != Mtg.Zone.BATTLEFIELD \
				or not (String(group.get("operation", "")) in ["sacrifice", "return", "exile"]):
			continue
		slot["cards"] = slot["cards"].filter(func(card: CardInstance) -> bool:
			return not spared.has(card.id))
	return game.OBJECT_COSTS.can_assign(slots)


## [method _response_row]'s "no row of this card can be paid now".
const NO_ROW := -2


## THE ROW A RESPONSE PAYS WITH (campaign w3-4): the row [param inst] is
## cast with right now — the one its own picker names ([method
## _paying_mode]; -1, the printed cost, for every card without payment
## rows and for every card with the gate off) when that one can be paid;
## with [param any_row] (an answer to a LETHAL attack — the picker keeps
## Fireblast's Mountains for a 3-power body or the face, and the pilot
## died at one life with two Mountains and the card in hand) any other
## payment row of the same spell that can. [constant NO_ROW] when none.
func _response_row(game: MtgGame, inst: CardInstance, any_row := false,
		sources: Array = []) -> int:
	if sources.is_empty():
		sources = _spell_sources(game)
	var picked := _paying_mode(game, inst.data, inst)
	if _row_payable(game, inst, picked, sources):
		return picked
	if any_row and profile.forecasts_tactics and _payment_rows_only(inst.data):
		for row in inst.data.modes.size():
			if row != picked and _row_payable(game, inst, row, sources):
				return row
	return NO_ROW


## Can row [param row] of [param inst] (-1 = the printed cost) be paid
## from [param sources] now — its objects, its mana and the surcharge?
func _row_payable(game: MtgGame, inst: CardInstance, row: int, sources: Array) -> bool:
	var surcharge := game.spell_surcharge(pid, inst.data)
	var cost: ManaCost = inst.data.cost if row < 0 \
		else game.spell_cost_for(pid, inst.data, 0, row, inst)
	if row >= 0 and game.object_costs_refusal(pid,
			game.spell_object_costs(inst.data, row, pid, inst), inst) != "":
		return false
	return not _plan_taps_from(sources, cost, surcharge).is_empty() \
		or (profile.forecasts_tactics and _free_at(cost, surcharge)) \
		or game.players[pid].mana_pool.can_pay(cost)


# --- campaign 2026-10-12 f-aiA: the counter reserve, the Ritual, their paid first strike, life gain ---
#
# The robustness campaign of 2026-10-12 (hunter b5: the computer opponent's
# play, measured). Every reading here is under [member
# AiProfile.forecasts_tactics]; off, the callers keep the readings they had.
# Each reads the public board and this seat's own hand — never the
# opponent's hand, never a library (docs/fair-play.md).


## b5-1: [param sources] without the mana floating in the pool — the
## sources still there when the opponent's turn comes. A pool empties at the
## end of the step (CR 500.4), so a Dark Ritual's {B}{B}{B} keeps no
## counter open for their turn. [param sources] empty: built here.
func _lasting_sources(game: MtgGame, sources: Array = []) -> Array:
	if sources.is_empty():
		sources = _spell_sources(game)
	return sources.filter(func(row: Array) -> bool: return row[0] != null)


## b5-1: the CHEAPEST counterspell in hand ([method _is_counterspell]) the
## lasting sources ([method _lasting_sources]) can pay for, as
## `{inst, cost, extra, keys}` — `{}` when no counter in hand can be paid
## tonight. The reserve and the main-phase gate kept {U}{U} open for a
## Counterspell held with one Island: the Blue Skies starter held its
## Merfolk of the Pearl Trident for three turns, the Humility deck its Wall
## of Tears behind a Dismiss on two lands (274 such turn-ends in ~900 Lab
## duels). An {X} counter is booked at X = 0, its printed floor.
func _payable_counter(game: MtgGame, sources: Array = []) -> Dictionary:
	var lasting := _lasting_sources(game, sources)
	var best: Dictionary = {}
	var best_price := 0
	for inst in game.players[pid].hand:
		if not _is_counterspell(inst.data):
			continue
		if _refused.has(str(inst.id)) or _cast_gate(game, inst) != "":
			continue
		var extra := game.spell_surcharge(pid, inst.data)
		var keys: Array = game.mana_usage_keys(inst.data, inst)
		var cost: ManaCost = inst.data.cost
		if not _free_at(cost, extra) and _plan_taps_from(lasting, cost, extra, keys).is_empty():
			continue
		var price := cost.mana_value() + maxi(extra, 0)
		if best.is_empty() or price < best_price:
			best = {"inst": inst, "cost": cost, "extra": extra, "keys": keys}
			best_price = price
	return best


## b5-2: the counter whose mana a hold keeps open — [method
## _payable_counter] — or `{}` while their board puts us on the panic line
## ([method _board_pressure], the damage their creatures would land through
## our value blocks). The creatures already on the table are the threat
## then, and a counter answers only a spell that may never come: Jamuraa
## at 11 life held Warping Wurm, Striped Bears and Ophidian behind a
## Dissipate while two Stalking Tigers hit it each turn, and died with a
## full hand (of 1,582 Lab turn-ends holding a counter over a castable
## creature, 89% saw no counter cast in the opponent's next turn).
func _counter_to_keep(game: MtgGame, sources: Array = []) -> Dictionary:
	var counter := _payable_counter(game, sources)
	if counter.is_empty() or _board_pressure(game):
		return {}
	return counter


## b5-2: [method _in_danger]'s panic line, asked of their CREATURES only:
## true when the damage their board would land through our value blocks
## puts us on it. With no creature across the table it is false — at low
## life the counter is then the answer to the burn spell that would end
## the game, and it stays held.
func _board_pressure(game: MtgGame) -> bool:
	var theirs: Array[CardInstance] = []
	for inst in game.players[game.opponent_of(pid)].battlefield:
		if inst.is_creature() and inst.cur_power > 0 \
				and not inst.has_keyword(Mtg.Keyword.DEFENDER):
			theirs.append(inst)
	if theirs.is_empty():
		return false
	var mine: Array[CardInstance] = []
	for inst in game.players[pid].battlefield:
		if inst.is_creature():
			mine.append(inst)
	var through := _damage_after_value_blocks(game, theirs, mine)
	return through > 0 and game.players[pid].life - through <= profile.chump_threshold


## b5-1: could [param counter] (a [method _payable_counter] answer) still be
## paid from [param sources] once [param plan] has tapped what it taps?
## Floating mana never counts: it is gone by their turn.
func _counter_payable_after(counter: Dictionary, plan: Array, sources: Array) -> bool:
	if _free_at(counter["cost"], int(counter["extra"])):
		return true
	var tapped: Dictionary = {}
	for step in plan:
		if step[0] != null:
			tapped[(step[0] as CardInstance).id] = true
	var left := sources.filter(func(row: Array) -> bool:
		return row[0] != null and not tapped.has((row[0] as CardInstance).id))
	return not _plan_taps_from(left, counter["cost"], int(counter["extra"]),
		counter["keys"]).is_empty()


## The main-phase counter gate of [method _try_cast_best]: does a marginal
## cast paying with [param plan] tap the held counter out? With the gate on,
## the counter is [param kept] ([method _counter_to_keep], read once per
## ranking) and the question is whether IT can still be paid — a Mana Leak
## needs one blue source, not two, and an unpayable Counterspell keeps
## nothing open. Off, the old reading: any counter in hand, two blue sources.
func _counter_gate_holds(game: MtgGame, plan: Array, sources: Array,
		kept: Dictionary) -> bool:
	if not profile.forecasts_tactics:
		return _holding_counter(game) and _blue_after_plan(game, plan) < 2
	return not kept.is_empty() and not _counter_payable_after(kept, plan, sources)


## b5-1: the permanents (`{id: true}`) the counter [param counter] would be
## paid with — its own plan over the lasting sources in [param sources].
func _counter_plan_ids(counter: Dictionary, sources: Array) -> Dictionary:
	var out: Dictionary = {}
	if counter.is_empty():
		return out
	var lasting := sources.filter(func(row: Array) -> bool: return row[0] != null)
	for step in _plan_taps_from(lasting, counter["cost"], int(counter["extra"]), counter["keys"]):
		if step[0] != null:
			out[(step[0] as CardInstance).id] = true
	return out


## b5-1: a plan for [param cost] (+ [param extra] generic) that leaves
## [param counter] payable, drawn from [param sources] without the
## counter's own sources ([method _counter_plan_ids]) — `[]` when there is
## none. The planner's first plan for a Gray Ogre may tap the one Island a
## Remove Soul needs while a Mountain stands idle; this is the plan that
## pays with the Mountain.
func _plan_around_counter(counter: Dictionary, sources: Array, cost: ManaCost,
		extra: int, keys: Array) -> Array:
	var keep := _counter_plan_ids(counter, sources)
	if keep.is_empty():
		return []
	var plan := _plan_taps_from(_sources_sparing(sources, keep), cost, extra, keys)
	if plan.is_empty() or not _counter_payable_after(counter, plan, sources):
		return []
	return plan


## b5-4: true while [method _try_cast_best] makes its second pass — a held
## instant the floating mana pays for let into the ranking.
var _pool_pass := false


## b5-4: is mana floating that would BURN at the end of this step (a
## mana-burn rule — fifth, modern_mana_burn), with the ranking's first pass
## finding nothing to cast? Then a held instant the pool pays for is cast
## now rather than let three black mana cost three life: a Dark Ritual
## resolves, the card it was cast for goes away, and a Terror waiting for
## their turn is the only thing left that can spend it. Under the modern
## rules the pool empties for nothing and the instant keeps its moment.
func _spending_the_pool(game: MtgGame) -> bool:
	return profile.forecasts_tactics and not _pool_pass and game.rules.mana_burn \
		and game.players[pid].mana_pool.total() > 0


## b5-4: does [param plan] spend floating mana (a null-instance step)?
static func _plan_spends_pool(plan: Array) -> bool:
	for step in plan:
		if step[0] == null:
			return true
	return false


## b5-4: would the main-phase ranking ([method _try_cast_best]) still hold
## [param other] — sized as [param choice] at [param mode] — once the
## Ritual's mana is in [param rows]? [method _ritual_has_a_use] asked only
## whether the card became castable and worth aiming, and a Terror kept for
## the opponent's turn licensed the Ritual; the ranking then held that very
## Terror and the {B}{B}{B} burned (16 of 86 resolved Rituals in the Lab,
## three of them for all three). These are the ranking's own waits, asked
## in its own order: the held instant (unless it wins now or finishes a
## damaged creature), the reserve's 1.5x rule, the counter gate, the
## one-ply veto.
func _ranking_would_wait(game: MtgGame, other: CardInstance, choice: Dictionary,
		mode: int, rows: Array) -> bool:
	var intent := _mode_intent(other.data, mode)
	var x := int(choice.get("x", 0))
	var targets: Array = choice.get("targets", [])
	var value := float(choice.get("value", 0.0))
	if _is_held_instant(other, intent) and not _lethal_burn(game, intent, x) \
			and not _finishes_damaged(game, other, intent):
		return true
	var cost := game.spell_cost_for(pid, other.data, x, mode, other)
	var extra := _generic_x(other.data, x) + game.spell_surcharge(pid, other.data)
	var reserve := _held_reserve(game)
	if not reserve.is_empty() and int(reserve.get("for", -1)) != other.id \
			and value < float(reserve["value"]) * 1.5 \
			and _plan_taps_from(rows, _combined_cost(cost, reserve["cost"]), extra).is_empty():
		return true
	if profile.holds_instants and value < 6.0:
		var plan := _plan_taps_from(rows, cost, extra, game.mana_usage_keys(other.data, other))
		if _counter_gate_holds(game, plan, rows, _counter_to_keep(game, rows)):
			return true
	return _cast_veto(game, other, intent, targets, x)


## b5-5: does [param inst] strike first in this combat? The keyword — or,
## for a creature of THEIRS, an activated ability of its own that gives it
## first strike and that its controller's untapped permanents can pay for
## now ([method _paid_first_strike]). Burning Shield Askari's "{R}{R}: gains
## first strike" with two Mountains open: a Hill Giant blocking it is
## flanked to a 2/2 and struck down first, and the Askari lives (34 Lab
## blocks on such knights, a 5/4 Wildebeests lost at 16 life). Their open
## mana and the printed ability are on the table; their hand is not read.
## Ours is not this reading's: our own breaths are priced where we pay
## them. Under [member AiProfile.forecasts_tactics] with [member
## AiProfile.reads_pumps], the profiles that read their pumps at all.
func _strikes_first(game: MtgGame, inst: CardInstance) -> bool:
	if inst == null:
		return false
	if inst.has_keyword(Mtg.Keyword.FIRST_STRIKE):
		return true
	if not (profile.forecasts_tactics and profile.reads_pumps):
		return false
	if inst.controller_id == pid or inst.cur_activated_abilities.is_empty():
		return false
	return _paid_first_strike(game, inst)


## b5-5: an activated ability of [param inst] (theirs) that gives it first
## strike, with no tap and a cost that is mana alone — the gates [method
## _cheapest_pump_of] keeps for their power pumps — payable from its
## controller's sources as [method ManaPlanner.sources] lists them for OUR
## seat (a Spirit Guide hidden in their hand is not open mana).
func _paid_first_strike(game: MtgGame, inst: CardInstance) -> bool:
	if not inst.is_creature() or inst.zone != Mtg.Zone.BATTLEFIELD:
		return false
	var who := inst.controller_id
	var src: Array = []
	var listed := false
	for index in inst.cur_activated_abilities.size():
		var ability: ActivatedAbility = inst.cur_activated_abilities[index]
		if ability.tap_cost or ability.cost == null or ability.cost.has_x \
				or ability.sacrifice_cost or ability.sacrifice_filter.is_valid() \
				or ability.exile_cost or ability.exile_filter.is_valid() \
				or ability.discard_cost > 0 or ability.random_discard_cost > 0 \
				or ability.has_life_cost() or ability.counter_cost_kind != "":
			continue
		if ability.only_owner_may_activate and inst.owner_id != who:
			continue
		if ability.max_per_turn > 0 \
				and inst.ability_uses_at(index) >= ability.max_per_turn:
			continue
		var intent := EffectIntent.read(ability.effects, inst.data.card_name)
		if intent.unknown or not intent.pump_self \
				or not intent.pump_keywords.has(Mtg.Keyword.FIRST_STRIKE):
			continue
		if not _animation_timing_open(game, inst, ability, who):
			continue
		if not listed:
			src = ManaPlanner.sources(game, who, {}, true, pid)
			listed = true
		var extra := _ability_extra(game, who, inst, ability)
		if _free_at(ability.cost, extra) \
				or not ManaPlanner.plan_from(src, ability.cost, extra).is_empty():
			return true
	return false


## b5-5: [method _damage_from]'s `firsts` bits for the pair — 1 the hitter
## strikes first, 2 the victim — or -1 when the keywords already say it
## (nearly every pair, and every pair with the gate off).
func _first_strike_bits(game: MtgGame, hitter: CardInstance, victim: CardInstance) -> int:
	if not (profile.forecasts_tactics and profile.reads_pumps):
		return -1
	var h := _strikes_first(game, hitter)
	var v := _strikes_first(game, victim)
	if h == hitter.has_keyword(Mtg.Keyword.FIRST_STRIKE) \
			and v == victim.has_keyword(Mtg.Keyword.FIRST_STRIKE):
		return -1
	return (1 if h else 0) | (2 if v else 0)


## b5-6: the life total at and above which gained life buys nothing while
## no creature of theirs can attack — the duel's own starting life.
const FULL_LIFE := 20


## b5-6: what [param gain] life is worth to us now: [method _life_price] a
## point for the life it is gained at — the reaper's rate every other life
## reading here uses — and nothing at all at [constant FULL_LIFE] or more
## with no creature of theirs that could attack ([method
## _attackers_across]). The old price was the card's printed worth, or
## X x 1.5 for an X spell — a point of gained life dearer than this seat's
## own price of a point of life — and Stream of Life went for one life at
## twenty, Healing Salve's three at nineteen.
func _life_gain_worth(game: MtgGame, gain: int) -> float:
	if gain <= 0:
		return 0.0
	var life := game.players[pid].life
	if life >= FULL_LIFE and not _attackers_across(game):
		return 0.0
	return float(gain) * _life_price(life)


## b5-6: a creature of theirs with power that could attack us next turn
## ([method _could_attack_next_turn]) — the pressure that makes life worth
## having. Public board only.
func _attackers_across(game: MtgGame) -> bool:
	for inst in game.players[game.opponent_of(pid)].battlefield:
		if inst.is_creature() and inst.cur_power > 0 and _could_attack_next_turn(game, inst):
			return true
	return false


## b5-6: the life a spell made of nothing but "gain life" gives US at
## [param x_value] with [param targets] — every effect a gain (an amount, or
## the X), and a targeted one aimed at our own seat — or -1 for any other
## spell, which keeps its own price.
func _own_life_gain(effects: Array, targets: Array, x_value: int) -> int:
	if effects.is_empty():
		return -1
	var gain := 0
	for e in effects:
		if not (e is GainLifeEffect) or (not e.use_x and e.amount <= 0):
			return -1
		if e.target_spec != null:
			var ours := false
			for t in targets:
				if t is TargetRef and t.is_player and t.player_id == pid:
					ours = true
			if not ours:
				return -1
		gain += x_value if e.use_x else e.amount
	return gain


## b5-7: the mana the engine's payment of a cumulative upkeep [param cost]
## would leave floating — [method MtgGame.try_pay] plans it over the
## seat's sources, as here — and so burn at the end of the upkeep under a
## mana-burn rule: seven green for an Uktabi Efreet out of Karoos, each
## tapping for {C}{G}. 0 off [member AiProfile.forecasts_tactics], under
## the modern rules, or when nothing would be left over.
##
## THE PAYMENT'S OWN ROWS (campaign 2026-12-11, fcpay C1): the plan is
## made over the rows the payment pays from ([method MtgGame._priced_rows] —
## a charged battery or storage land priced with its counters, as [method
## MtgGame._payment_rows] prices it), and the burn counted with the counter
## source at the mana it always makes: the payment spends only the counters
## the bill still needs ([method MtgGame._counted_step]), so a battery adds
## no burn of its own. A board without one plans as it always did.
func _upkeep_burn(game: MtgGame, cost: ManaCost) -> int:
	if not profile.forecasts_tactics or not game.rules.mana_burn \
			or ManaPlanner.cost_is_free(cost):
		return 0
	var src := ManaPlanner.sources(game, pid)
	var plan := ManaPlanner.plan_from(game._priced_rows(pid, src), cost, 0,
		CumulativeUpkeep.USAGE)
	if plan.is_empty():
		return 0
	return _burn_left(src, plan, cost.mana_value())

# --- end campaign 2026-10-12 f-aiA ---


# --- campaign 2026-10-13 f-sac: one more use before a forced sacrifice ---
#
# With the rules option "Forced sacrifices wait on the chain" on
# (RulesOptions.sacrifice_clauses_wait), a "when you control no Islands,
# sacrifice this" clause is a trigger on the stack, and until it resolves the
# doomed permanent is still ours to use: a Pirate Ship pings once more, a
# Skeleton Ship shrinks one more creature. [method _respond_action] never
# answers our own object on top, so without this the pilot passed and let
# the permanent go unused. Priced as the mana sink is — whatever it could do
# is about to be lost anyway — and only for effects that outlast it: a
# pump, a regeneration shield, an untap, an animation of its own or a
# control effect that ends as it leaves buys nothing, and mana is not an
# activated ability here at all. Public information only: the stack, our
# own board and the targets on the table. [member AiProfile.forecasts_tactics];
# off, the old pass. With the option off the clause has already sacrificed
# the permanent and there is nothing to answer.

## Our doomed permanent's best activation in answer to its own forced
## sacrifice on top of the stack, or "".
func _c2s_last_use(game: MtgGame) -> String:
	if not profile.forecasts_tactics:
		return ""
	var doomed := game.sacrifice_clause_victim(game.stack.back())
	if doomed == null or doomed.controller_id != pid:
		return ""
	return _try_activate(game, Moment.SINK, doomed)


## Does [param ability]'s effect outlast its source? Read from the effect
## classes ([EffectIntent]), never from a card name.
static func _c2s_outlasts(ability: ActivatedAbility, source: CardInstance) -> bool:
	var intent := EffectIntent.read(ability.effects, source.data.card_name)
	if intent.unknown or intent.adds_mana or intent.pump_self or intent.pump_host \
			or intent.regenerates or intent.animates != null:
		return false
	return intent.damage > 0 or intent.removes or intent.shrinks() \
		or intent.draws > 0 or intent.bounces or intent.discards != 0 \
		or intent.counters or intent.mills > 0 or intent.life_gain > 0 \
		or intent.life_loss > 0 or not intent.makes_token.is_empty()


## Is the doomed permanent among [param option]'s targets?
static func _c2s_aims_at(option: Dictionary, doomed: CardInstance) -> bool:
	for ref in option.get("targets", []):
		if ref is TargetRef and not ref.is_player and ref.instance_id == doomed.id:
			return true
	return false
# --- end campaign 2026-10-13 f-sac ---
