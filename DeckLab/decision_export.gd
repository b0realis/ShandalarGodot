class_name DecisionExport
extends RefCounted
## THE DECISION RECORDS — Deck Lab `--export-decisions DIR` (the AI
## campaign of 2026-12-11, X2; ROADMAP "The decision-model training
## export"). Training data for a decision model: ONE JSON LINE PER
## DECISION a computer seat made, holding what that seat could see, every
## legal option it had, what it picked, and how the game ended for it —
## so a model learns from the shipped player (the Wizard by default: the
## Lab's seats are `--profile-a` / `--profile-b`, `wizard` unless told).
##
## ONE FILE A GAME, `DIR/pair{P}_seed{S}[_arm{A}][_duel{N}].jsonl` — the
## `--record` scheme's names — written once the game is over. Its first
## line is the HEADER: the format and version, [constant DOC] (every
## field below, in words) and the game (seed, decks, pilots, rules, who
## won, turns, how many records). Every later line is one decision.
##
## WHAT A DECISION IS. A seat that MUST act and has at least two things it
## may do:
##   * `priority` — the seat holds priority: pass, a land, a spell (each
##     payment row it can pay), an activated ability (mana abilities are
##     payment, not decisions). Only pass: no record.
##   * `attack` / `block` — the declaration, with the creatures that may
##     attack / every legal blocker-attacker pair; none: no record.
##   * `choice` — a question asked while something resolved or a cost was
##     paid ([PlayerChoice]: yes/no, a card, a color, a discard, an option).
##   * `mulligan` — keep or redraw, where the Lab offers it.
##
## THE OPTIONS ARE THE ENGINE'S OWN REFUSALS, asked without acting: a
## land's timing and land drop, a spell's announcement and payment row
## ([method MtgGame.spell_announce_refusal], [method
## MtgGame.payment_row_refusal]) and a slot to aim at, an ability's
## [method MtgGame.activation_refusal], [method CombatState.attack_illegality]
## and [method CombatState.block_illegality]. The pick says `listed: false`
## when the seat did something the list did not hold (a special action, a
## mode the reading missed) rather than bending the list after the fact.
##
## FAIR PLAY (docs/fair-play.md; CONTRIBUTING.md rule 8). The view is the
## DECIDING SEAT'S: its own hand, both battlefields, graveyards, exile and
## the stack, life, poison, mana pools, the sizes of the opponent's hand and
## both libraries, a hand card or library top only where it was revealed,
## a face-down card's name only where that seat may look at it. Never the
## opponent's hidden hand, either library's order, or the random stream.
## A card is named by a HANDLE that lives for one record (`c0`, `c1`, ... in
## a fixed public order; `s0`... for the stack, bottom first; `you` and
## `opponent` for the players) — never the engine's ids, which would link a
## card across hidden zones. The seed rides along to say WHICH game it was
## (to replay it); with the decks it decides every hidden card, so it is a
## key, never an input to the model ([constant DOC] says so too).
##
## IT CHANGES NOTHING. The play loop is [method AiPlayer.play_out]'s own,
## act for act; everything here only reads, listens to the game's signals
## and draws no random number, so a seeded game plays the same with the
## flag as without it (tests/tools/test_c1211a_fextra_decision_export.gd
## compares the engine's logs). Without the flag none of this is built.

const FORMAT := "shandalar-decisions"
const VERSION := 1
const EXTENSION := ".jsonl"

## The header's own documentation of every field, so a file explains itself.
const DOC := {
	"header": "First line of the file: {format, version, doc, game}. Every later line is one decision record.",
	"game": "seed, pair, duel (0 = single duel, else its number in a match), arm (sweeps), decks and profiles by seat (seat 0 plays first), rules, winner (seat, -1 none), finished (false = stalled), drawn, turns, records.",
	"v": "the record format's version, the header's `version`.",
	"i": "the decision's number in this game, in the order the decisions were met.",
	"seat": "the deciding seat; 0 played first.",
	"profile": "who decided: the computer player's profile (the teacher label's author), e.g. wizard.",
	"deck / opponent_deck": "the decks' names (public at the table).",
	"seed / pair / duel / arm": "which game this was, to replay it (Deck Lab --seed S --games 1 on the same pair). NOT a model input: with the decks, the seed decides every hidden card.",
	"outcome": "the game's end for the deciding seat: won, lost, drawn or stalled. turns: how many turns the game ran.",
	"kind": "priority, attack, block, choice or mulligan.",
	"view": "what the deciding seat may see: turn, step, active, priority, you{life, poison, hand, library (count), graveyard, exile, battlefield, pool, top}, opponent{life, poison, hand (count), shown (revealed hand cards), library (count), graveyard, exile, battlefield, pool, top}, stack. Cards: {h, name}; permanents add tapped, power/toughness, damage, counters, sick, attacking, blocking, attached, token, face_down. A face-down card it may not look at has no name.",
	"handles": "c<n>: a card in this record only. s<n>: a stack item, bottom first. you / opponent: the players.",
	"options": "every legal choice: priority {id: pass | land:<h> | cast:<h>:<row> | act:<h>:<index>, name}; attack: the creatures that may attack; block: {blocker, attackers: [...]} pairs; choice and mulligan: {id, ...}.",
	"pick": "what the seat did: priority {id, targets, x}; attack {attackers: [...], bands}; block {blocks: [[blocker, attacker], ...]}; choice {id} or {cards} or {colors}; mulligan {id}. listed: false when the options did not hold it; note: the computer's own word for an unlisted action.",
}

const KINDS := {
	PlayerChoice.Kind.YES_NO: "yes_no", PlayerChoice.Kind.CARD: "card",
	PlayerChoice.Kind.COLOR: "color", PlayerChoice.Kind.DISCARD: "discard",
	PlayerChoice.Kind.OPTION: "option",
}
const LETTERS := {
	Mtg.ManaColor.W: "W", Mtg.ManaColor.U: "U", Mtg.ManaColor.B: "B",
	Mtg.ManaColor.R: "R", Mtg.ManaColor.G: "G", Mtg.ManaColor.C: "C",
}

var game: MtgGame
## {seed, pair, duel, arm, decks: [seat0, seat1], profiles: [..], rules}.
var meta: Dictionary
## The records made so far, in the order they were completed.
var records: Array = []
var _next := 0
## While a seat's act() runs: the actions it took, as the game announced them.
var _capturing := false
var _actions: Array = []


func _init(p_game: MtgGame, p_meta: Dictionary) -> void:
	game = p_game
	meta = p_meta
	game.event_occurred.connect(_on_event)
	game.choice_requested.connect(_on_choice)


func detach() -> void:
	if game == null:
		return
	if game.event_occurred.is_connected(_on_event):
		game.event_occurred.disconnect(_on_event)
	if game.choice_requested.is_connected(_on_choice):
		game.choice_requested.disconnect(_on_choice)


# ------------------------------------------------------------- the loop --

## [method AiPlayer.play_out], act for act — the same calls in the same
## order, with each deciding seat's act() bracketed by its record.
func play_out(ai0: AiPlayer, ai1: AiPlayer, max_steps := 20000) -> bool:
	for _i in max_steps:
		if game.game_over:
			return true
		if _act(ai0) == "" and _act(ai1) == "" and not game.game_over:
			push_error("AiPlayer.play_out: stalled at %s, turn %d" % [
				Mtg.step_name(game.current_step()), game.turn_number])
			return false
	return game.game_over


## Who decides now, as [method AiPlayer.act] reads it: "" (not
## [param pid]), `attack`, `block` or `priority`.
static func decides(g: MtgGame, pid: int) -> String:
	if g.game_over:
		return ""
	if g.awaiting_attackers and g.active_player == pid:
		return "attack"
	if g.awaiting_blockers and g.block_chooser() == pid:
		return "block"
	if g.awaiting_attackers or g.awaiting_blockers or g.priority_player != pid:
		return ""
	return "priority"


func _act(ai: AiPlayer) -> String:
	var kind := decides(game, ai.pid)
	if kind == "":
		return ai.act(game)
	var opened := _open(kind, ai.pid)
	_actions.clear()
	_capturing = true
	var did := ai.act(game)
	_capturing = false
	if not opened.is_empty() and did != "":
		_close(opened, did)
	_actions.clear()
	return did


func _on_event(event: GameEvent) -> void:
	if not _capturing:
		return
	match event.type:
		Mtg.EventType.SPELL_CAST, Mtg.EventType.LAND_PLAYED:
			_actions.append({"type": event.type, "instance": event.data.get("instance"),
				"seat": int(event.data.get("controller", -1))})
		Mtg.EventType.ABILITY_ACTIVATED:
			if event.data.get("ability") is ActivatedAbility:
				_actions.append({"type": event.type, "instance": event.data.get("instance"),
					"seat": int(event.data.get("player", -1)), "index": int(event.data.get("index", -1))})


## The mulligan question, asked by the Lab's own opening loop: the seat
## kept ([param redraw] false) or drew again.
func note_mulligan(pid: int, redraw: bool) -> void:
	var handles := Handles.new(game, pid)
	records.append(_record("mulligan", pid, _view(pid, handles),
		[{"id": "keep"}, {"id": "mulligan"}], {"id": "mulligan" if redraw else "keep"}))


# ------------------------------------------------------- one decision --

func _open(kind: String, pid: int) -> Dictionary:
	var handles := Handles.new(game, pid)
	var options: Array = []
	match kind:
		"priority": options = _priority_options(pid, handles)
		"attack": options = _attack_options(pid, handles)
		"block": options = _block_options(pid, handles)
	if options.size() < (2 if kind == "priority" else 1):
		return {}
	var record := _record(kind, pid, _view(pid, handles), options, {})
	return {"record": record, "handles": handles, "kind": kind, "seat": pid}


func _close(opened: Dictionary, did: String) -> void:
	var record: Dictionary = opened["record"]
	var handles: Handles = opened["handles"]
	var pid := int(opened["seat"])
	match String(opened["kind"]):
		"priority": record["pick"] = _priority_pick(pid, handles, did)
		"attack": record["pick"] = _attack_pick(handles)
		"block": record["pick"] = _block_pick(handles, record["options"])
	var pick: Dictionary = record["pick"]
	if pick.has("id"):
		var listed := false
		for option: Dictionary in record["options"]:
			listed = listed or String(option.get("id", "")) == String(pick["id"])
		if not listed:
			pick["listed"] = false
	records.append(record)


func _record(kind: String, pid: int, view: Dictionary, options: Array, pick: Dictionary) -> Dictionary:
	var decks: Array = meta.get("decks", ["", ""])
	var profiles: Array = meta.get("profiles", ["", ""])
	var record := {"v": VERSION, "i": _next, "seat": pid, "kind": kind,
		"profile": String(profiles[pid]), "deck": String(decks[pid]),
		"opponent_deck": String(decks[1 - pid]),
		"seed": meta.get("seed", 0), "pair": int(meta.get("pair", 0)),
		"duel": int(meta.get("duel", 0)), "view": view, "options": options, "pick": pick}
	if int(meta.get("arm", -1)) >= 0:
		record["arm"] = int(meta["arm"])
	_next += 1
	return record


# --------------------------------------------------------- the options --

func _priority_options(pid: int, handles: Handles) -> Array:
	var out: Array = [{"id": "pass"}]
	for card in game.playable_cards(pid):
		var h := handles.of(card)
		if h == "":
			continue
		if card.is_land():
			if land_refusal(game, pid, card) == "":
				out.append({"id": "land:" + h, "name": handles.name_of(card)})
			continue
		for row in maxi(1, game.payment_rows(pid, card).size()):
			if spell_refusal(game, pid, card, row) == "":
				out.append({"id": "cast:%s:%d" % [h, row], "name": handles.name_of(card)})
	for source in _ability_sources(pid):
		var h := handles.of(source)
		if h == "":
			continue
		for index in source.cur_activated_abilities.size():
			if game.activation_refusal(pid, source, index) == "":
				out.append({"id": "act:%s:%d" % [h, index], "name": source.data.card_name,
					"text": str(source.cur_activated_abilities[index])})
	return out


## Where an activated ability [param pid] might use can be: both
## battlefields (an ability any player may activate, Land's Edge), and the
## seat's own hand and graveyard (cycling, Ashen Ghoul). The engine says
## who may activate what ([method MtgGame.ability_announce_refusal]).
func _ability_sources(pid: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for seat in [pid, 1 - pid]:
		for card in game.players[seat].battlefield:
			if not card.cur_activated_abilities.is_empty():
				out.append(card)
	for zone in [game.players[pid].hand, game.players[pid].graveyard]:
		for card: CardInstance in zone:
			if not card.cur_activated_abilities.is_empty():
				out.append(card)
	return out


## Why [param pid] could not play the land [param card] now — the checks
## [method MtgGame.play_land] makes before it moves anything — or "".
static func land_refusal(g: MtgGame, pid: int, card: CardInstance) -> String:
	if g.priority_player != pid or g.active_player != pid:
		return "not your priority in your turn"
	if not Mtg.is_main_step(g.current_step()) or not g.stack.is_empty():
		return "not a main phase with an empty stack"
	if g.awaiting_damage_prevention or g.awaiting_regeneration:
		return "a damage window"
	if not g.land_drop_available(pid):
		return "no land drop left"
	for why in [g.hand_lock_reason(card), g.play_banned(pid, card.data), g.entry_refused(card, pid)]:
		if String(why) != "":
			return String(why)
	return ""


## Why [param pid] could not cast [param card] in payment row [param row]
## now: the announcement ([method MtgGame.spell_announce_refusal] at X 0),
## the row's payment ([method MtgGame.payment_row_refusal], the pool and
## what the planner could tap), or no legal target for a slot that needs
## one. "" when it could.
static func spell_refusal(g: MtgGame, pid: int, card: CardInstance, row: int) -> String:
	var why := g.spell_announce_refusal(pid, card, 0, row)
	if why != "":
		return why
	why = g.payment_row_refusal(pid, card, row, true)
	if why != "":
		return why
	if card.data.is_aura():
		if card.data.aura_target != null and g.legal_targets_at(card.data.aura_target, card, 0).is_empty():
			return "nothing to enchant"
		return ""
	var effects: Array = card.data.spell_effects
	if card.data.is_modal() and row < card.data.modes.size():
		effects = card.data.modes[row].get("effects", [])
	for effect in effects:
		if not (effect is EffectBase):
			continue
		var each: EffectBase = effect
		if each.target_spec == null or each.target_min <= 0 or each.target_count_is_x:
			continue
		if g.legal_targets_at(each.target_spec, card, 0).is_empty():
			return "no legal target"
	return ""


func _attack_options(pid: int, handles: Handles) -> Array:
	var out: Array = []
	for card in game.players[pid].battlefield:
		if card.phased_out or not card.is_creature():
			continue
		if CombatState.attack_illegality(game, card, 1 - pid).is_empty():
			out.append({"id": handles.of(card), "name": card.data.card_name})
	return out


func _block_options(pid: int, handles: Handles) -> Array:
	var out: Array = []
	var defender := 1 - game.active_player
	for card in game.players[defender].battlefield:
		if card.phased_out or not card.is_creature():
			continue
		var legal: Array = []
		for attacker_id in game.combat.attackers:
			var attacker := game.find_instance(int(attacker_id))
			if attacker != null and CombatState.block_illegality(game, card, attacker,
					card.controller_id, true, pid).is_empty():
				legal.append(handles.of(attacker))
		if not legal.is_empty():
			out.append({"blocker": handles.of(card), "name": card.data.card_name, "attackers": legal})
	return out


# ------------------------------------------------------------ the picks --

func _priority_pick(pid: int, handles: Handles, did: String) -> Dictionary:
	if did == "pass" or did == "ends damage prevention":
		return {"id": "pass"}
	for action: Dictionary in _actions:
		if int(action["seat"]) != pid or not (action["instance"] is CardInstance):
			continue
		var card: CardInstance = action["instance"]
		var h := handles.of(card)
		match int(action["type"]):
			Mtg.EventType.LAND_PLAYED:
				return {"id": "land:" + h}
			Mtg.EventType.SPELL_CAST:
				var item := _stack_item_of(card, Mtg.StackKind.SPELL)
				var pick := {"id": "cast:%s:%d" % [h, item.mode if item != null else 0]}
				_aim(pick, item, handles)
				return pick
			Mtg.EventType.ABILITY_ACTIVATED:
				var pick := {"id": "act:%s:%d" % [h, int(action["index"])]}
				_aim(pick, _stack_item_of(card, Mtg.StackKind.ABILITY), handles)
				return pick
	return {"id": "other", "note": did}


func _stack_item_of(card: CardInstance, kind: int) -> StackItem:
	for i in range(game.stack.size() - 1, -1, -1):
		var item: StackItem = game.stack[i]
		if item.kind == kind and item.card == card:
			return item
	return null


## The targets and X of a pick's stack item, by the handles the seat saw
## before it acted.
func _aim(pick: Dictionary, item: StackItem, handles: Handles) -> void:
	if item == null:
		return
	if item.x_value != 0:
		pick["x"] = item.x_value
	var targets: Array = []
	for ref: TargetRef in item.targets:
		targets.append(handles.target(ref))
	if not targets.is_empty():
		pick["targets"] = targets


func _attack_pick(handles: Handles) -> Dictionary:
	var attackers: Array = []
	for id in game.combat.attackers:
		attackers.append(handles.of_id(int(id)))
	var pick := {"attackers": attackers}
	var bands: Array = []
	for band in game.combat.bands:
		if (band as Array).size() > 1:
			var named: Array = []
			for id in band:
				named.append(handles.of_id(int(id)))
			bands.append(named)
	if not bands.is_empty():
		pick["bands"] = bands
	return pick


func _block_pick(handles: Handles, options: Array) -> Dictionary:
	var blocks: Array = []
	for option: Dictionary in options:
		var blocker_id := handles.id_of(String(option["blocker"]))
		for attacker_id in game.combat.attackers_blocked_by(blocker_id):
			blocks.append([String(option["blocker"]), handles.of_id(attacker_id)])
	return {"blocks": blocks}


# ------------------------------------------------------------ choices --

func _on_choice(choice: PlayerChoice) -> void:
	if choice == null or choice.pid not in [0, 1]:
		return
	var pid := choice.pid
	var handles := Handles.new(game, pid)
	var options: Array = []
	var pick := {}
	match choice.kind:
		PlayerChoice.Kind.YES_NO:
			options = [{"id": "yes"}, {"id": "no"}]
			pick = {"id": "yes" if bool(choice.answer) else "no"}
		PlayerChoice.Kind.CARD:
			for card in choice.candidates:
				options.append({"id": handles.of(card, true), "name": handles.name_of(card)})
			if choice.optional:
				options.append({"id": "none"})
			pick = {"id": handles.of(choice.answer, true) if choice.answer is CardInstance else "none"}
		PlayerChoice.Kind.COLOR:
			var offered: Array = [Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B,
				Mtg.ManaColor.R, Mtg.ManaColor.G]
			if not choice.colors.is_empty():
				offered = Array(choice.colors)
			for color in offered:
				options.append({"id": LETTERS.get(int(color), str(color))})
			var chosen: Array = []
			var mask: int = int(choice.answer) if choice.answer is int else 0
			for color in LETTERS:
				if mask & int(color):
					chosen.append(LETTERS[color])
			pick = {"colors": chosen}
			if chosen.size() == 1:
				pick["id"] = chosen[0]
		PlayerChoice.Kind.DISCARD:
			if choice.candidates.size() <= choice.count:
				return
			for card in choice.candidates:
				options.append({"id": handles.of(card, true), "name": handles.name_of(card)})
			var cards: Array = []
			if choice.answer is Array:
				for card in choice.answer:
					if card is CardInstance:
						cards.append(handles.of(card, true))
			pick = {"cards": cards}
		PlayerChoice.Kind.OPTION:
			for i in choice.options.size():
				options.append({"id": str(i), "label": choice.options[i]})
			pick = {"id": str(int(choice.answer)) if choice.answer is int else "none"}
	if options.size() < 2:
		return
	var record := _record("choice", pid, _view(pid, handles), options, pick)
	record["choice"] = {"kind": KINDS.get(choice.kind, "?"), "prompt": choice.prompt,
		"source": choice.source, "count": choice.count}
	records.append(record)


# ------------------------------------------------------------- the view --

func _view(pid: int, handles: Handles) -> Dictionary:
	var view := {"turn": game.turn_number, "step": Mtg.step_name(game.current_step()),
		"active": _who(pid, game.active_player), "priority": _who(pid, game.priority_player)}
	for seat: int in [pid, 1 - pid]:
		var p: MtgPlayer = game.players[seat]
		var side := {"life": p.life, "library": p.library.size(),
			"graveyard": _cards(p.graveyard, handles), "exile": _cards(p.exile, handles),
			"battlefield": _permanents(p.battlefield, handles)}
		if p.poison > 0:
			side["poison"] = p.poison
		var pool := _pool(p.mana_pool)
		if not pool.is_empty():
			side["pool"] = pool
		if not p.phased_out.is_empty():
			side["phased_out"] = _cards(p.phased_out, handles)
		if not p.ante.is_empty():
			side["ante"] = _cards(p.ante, handles)
		var top := game.revealed_top_card(seat)
		if top != null:
			side["top"] = {"h": handles.of(top), "name": handles.name_of(top)}
		if seat == pid:
			side["hand"] = _cards(p.hand, handles)
			view["you"] = side
		else:
			side["hand"] = p.hand.size()
			var shown := handles.shown_hand(seat)
			if not shown.is_empty():
				side["shown"] = _cards(shown, handles)
			view["opponent"] = side
	var stack: Array = []
	for i in game.stack.size():
		var item: StackItem = game.stack[i]
		var row := {"h": "s%d" % i, "kind": ["spell", "ability", "trigger"][clampi(item.kind, 0, 2)],
			"controller": _who(pid, item.controller)}
		if item.card != null:
			row["card"] = handles.of(item.card)
			row["name"] = handles.name_of(item.card)
		var targets: Array = []
		for ref: TargetRef in item.targets:
			targets.append(handles.target(ref))
		if not targets.is_empty():
			row["targets"] = targets
		if item.x_value != 0:
			row["x"] = item.x_value
		stack.append(row)
	view["stack"] = stack
	return view


static func _who(pid: int, seat: int) -> String:
	if seat == pid:
		return "you"
	return "opponent" if seat == 1 - pid else ""


func _cards(list: Array, handles: Handles) -> Array:
	var out: Array = []
	for card: CardInstance in list:
		out.append({"h": handles.of(card), "name": handles.name_of(card)})
	return out


func _permanents(list: Array, handles: Handles) -> Array:
	var out: Array = []
	for card: CardInstance in list:
		var row := {"h": handles.of(card), "name": handles.name_of(card)}
		if card.tapped:
			row["tapped"] = true
		if card.is_creature():
			row["power"] = card.cur_power
			row["toughness"] = card.cur_toughness
			if card.summoning_sick:
				row["sick"] = true
		if card.damage > 0:
			row["damage"] = card.damage
		var counters := {}
		for kind in card.counters:
			if int(card.counters[kind]) != 0:
				counters[str(kind)] = int(card.counters[kind])
		if not counters.is_empty():
			row["counters"] = counters
		if game.combat.attackers.has(card.id):
			row["attacking"] = true
		var blocking := game.combat.attackers_blocked_by(card.id)
		if not blocking.is_empty():
			var named: Array = []
			for id in blocking:
				named.append(handles.of_id(id))
			row["blocking"] = named
		if card.attached_to >= 0:
			row["attached"] = handles.of_id(card.attached_to)
		if card.is_token:
			row["token"] = true
		if card.face_down:
			row["face_down"] = true
		out.append(row)
	return out


static func _pool(pool: ManaPool) -> Dictionary:
	var out := {}
	for color in LETTERS:
		var n := pool.total_of(int(color))
		if n > 0:
			out[LETTERS[color]] = n
	return out


# ------------------------------------------------------------ the file --

## The game is over (or stalled): each record learns how it ended for its
## seat, and the file is written. [param out] is the Lab's own result
## ({winner, turns, finished, drawn}). Returns the bytes written, -1 when
## the file could not be.
func finish(out: Dictionary, dir: String, file_stem: String) -> int:
	detach()
	var finished := bool(out.get("finished", false))
	var drawn := bool(out.get("drawn", false))
	var winner := int(out.get("winner", -1))
	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["i"]) < int(b["i"]))
	for record: Dictionary in records:
		var outcome := "stalled"
		if finished:
			outcome = "drawn" if drawn or winner < 0 else ("won" if winner == int(record["seat"]) else "lost")
		record["outcome"] = outcome
		record["turns"] = int(out.get("turns", 0))
	var header := {"format": FORMAT, "version": VERSION, "doc": DOC,
		"game": {"seed": meta.get("seed", 0), "pair": int(meta.get("pair", 0)),
			"duel": int(meta.get("duel", 0)), "arm": int(meta.get("arm", -1)),
			"decks": meta.get("decks", ["", ""]), "profiles": meta.get("profiles", ["", ""]),
			"rules": meta.get("rules", ""), "winner": winner if finished else -1,
			"finished": finished, "drawn": drawn, "turns": int(out.get("turns", 0)),
			"records": records.size()}}
	var lines := PackedStringArray([JSON.stringify(header, "", true, true)])
	for record: Dictionary in records:
		lines.append(JSON.stringify(record, "", true, true))
	var bytes := ("\n".join(lines) + "\n").to_utf8_buffer()
	# WHOLE OR NOT AT ALL (robustness campaign 2026-12-16, rsave-3): a
	# full disk took the open and dropped the bytes, and a torn file stood
	# in for the game with the run saying nothing. Written beside and moved
	# into place, checked; a failed write leaves no file and returns -1.
	if Settings.write_atomically(dir.path_join(file_stem + EXTENSION), bytes) != OK:
		return -1
	return bytes.size()


## The file a game's records are written as: the `--record` names'
## `pair{P}_seed{S}[_arm{A}][_duel{N}]`.
static func file_stem(context: Dictionary) -> String:
	var name := "pair%d_seed%d" % [int(context.get("pair", 0)), int(context.get("seed", 0))]
	if int(context.get("arm", -1)) >= 0:
		name += "_arm%d" % int(context["arm"])
	if int(context.get("duel", 0)) > 0:
		name += "_duel%d" % int(context["duel"])
	return name


## Is [param file_name] one of ours (a record file a run writes)?
static func is_record_file(file_name: String) -> bool:
	return file_name.begins_with("pair") and file_name.contains("_seed") and file_name.ends_with(EXTENSION)


## {files, bytes} of the record files in [param dir].
static func census(dir: String) -> Dictionary:
	var out := {"files": 0, "bytes": 0}
	var found := DirAccess.open(dir)
	if found == null:
		return out
	for file_name in found.get_files():
		if is_record_file(file_name):
			out["files"] = int(out["files"]) + 1
			var file := FileAccess.open(dir.path_join(file_name), FileAccess.READ)
			if file != null:
				out["bytes"] = int(out["bytes"]) + file.get_length()
				file.close()
	return out


## Empty [param dir] of record files before a run writes into it — ours
## alone ([method is_record_file]), nothing else a folder holds.
static func clear(dir: String) -> void:
	var found := DirAccess.open(dir)
	if found == null:
		return
	for file_name in found.get_files():
		if is_record_file(file_name):
			found.remove(file_name)


# ---------------------------------------------------------- the handles --

## ONE RECORD'S NAMES FOR THINGS, given in a fixed public order as the
## seat sees the table: its own hand, its own permanents, graveyard, exile,
## ante and revealed top; then the opponent's permanents, graveyard, exile,
## ante, revealed hand cards (by name, so the order says nothing of when
## they were drawn) and revealed top; then the spells on the stack. A card
## that enters the record later (a choice's library candidates) takes the
## next number. Nothing outside the seat's sight is walked.
class Handles:
	var game: MtgGame
	var pid: int
	var _by_id := {}
	var _ids := {}
	var _next := 0

	func _init(p_game: MtgGame, p_pid: int) -> void:
		game = p_game
		pid = p_pid
		var me := game.players[pid]
		var them := game.players[1 - pid]
		for zone in [me.hand, me.battlefield, me.phased_out, me.graveyard, me.exile, me.ante]:
			_walk(zone)
		_add(game.revealed_top_card(pid))
		for zone in [them.battlefield, them.phased_out, them.graveyard, them.exile, them.ante]:
			_walk(zone)
		_walk(shown_hand(1 - pid))
		_add(game.revealed_top_card(1 - pid))
		for item: StackItem in game.stack:
			if item.card != null and item.kind == Mtg.StackKind.SPELL:
				_add(item.card)

	func _walk(zone: Array) -> void:
		for card: CardInstance in zone:
			_add(card)

	func _add(card: CardInstance) -> void:
		if card == null or _by_id.has(card.id):
			return
		var h := "c%d" % _next
		_next += 1
		_by_id[card.id] = h
		_ids[h] = card.id

	## The opponent's hand cards this seat has been shown, by name.
	func shown_hand(seat: int) -> Array:
		var p := game.players[seat]
		var shown: Array = []
		for card in p.hand:
			if p.hand_revealed or card.revealed_in_hand:
				shown.append(card)
		shown.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
			return a.data.card_name < b.data.card_name)
		return shown

	## [param card]'s handle; "" for a card the seat cannot see. With
	## [param adding] a card a question put in front of the seat (a
	## library search's matches) takes the next handle.
	func of(card: Variant, adding := false) -> String:
		if not (card is CardInstance):
			return ""
		var inst: CardInstance = card
		if not _by_id.has(inst.id) and adding:
			_add(inst)
		return String(_by_id.get(inst.id, ""))

	func of_id(id: int) -> String:
		return String(_by_id.get(id, ""))

	func id_of(h: String) -> int:
		return int(_ids.get(h, -1))

	## The name this seat may read: a face-down card's only where it may
	## look at it (its own permanent, CR 708.5; an exiled card shown to it).
	func name_of(card: CardInstance) -> String:
		if card == null:
			return ""
		if card.face_down and not ((card.zone == Mtg.Zone.BATTLEFIELD and card.controller_id == pid)
				or (card.zone == Mtg.Zone.EXILE and card.exile_visible_to == pid)):
			return ""
		return card.data.card_name

	## A target as this record names it.
	func target(ref: TargetRef) -> String:
		if ref == null:
			return ""
		if ref.is_player:
			return "you" if ref.player_id == pid else ("opponent" if ref.player_id == 1 - pid else "")
		if ref.is_ability:
			for i in game.stack.size():
				if (game.stack[i] as StackItem).id == ref.ability_id:
					return "s%d" % i
			return ""
		if ref.instance_id >= 0:
			return of_id(ref.instance_id)
		return ""
