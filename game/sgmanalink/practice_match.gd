class_name SgPracticeMatch
extends RefCounted
## [QoL] Server-side referee for the explicitly limited, unrated local playtest.
## The client component never receives this object. The local host is trusted;
## its process contains the referee. Never serialize the game, agents, logs or RNG.
## The historical class name is retained for local fixtures; live rooms accept
## validated decks from the whole registry. No client paths are loaded; the
## table's rules arrive as an [SgTableRules] dictionary the server validated.

const CREATURES := ["Grizzly Bears", "Giant Spider", "War Mammoth",
	"Ironroot Treefolk", "Craw Wurm", "Durkwood Boars"]
var game := MtgGame.new()
var _handles: Array = [{}, {}]
var _ids: Array = [{}, {}]
var _next_handle: Array[int] = [1, 1]
var first_player := 0
var toss_winner := 0
var order_chosen := false
var cues: Array = []
var visual_events: Array = [[], []]
var _cue_serial := 0
var _object_handles: Array = [{}, {}]
var _object_serial: Array[int] = [0, 0]
var _used_objects: Array = [{}, {}]
var actions: SgDuelActions
var deck_names: Array = ["Forest practice", "Forest practice"]
var panel_colors: Array[String] = ["green", "green"]
var journal: SgJournal
var public_archive: MpnArchive
var state_generation := 0
var bot_options: Array = [{}, {}]
var bots: Dictionary = {}
## THE SEATS' "CHOOSE THE MANA FOR ITS PAYMENTS" MARKS (protocol 33,
## 2026-11-30 — the owner: "should the mana mark work for a LAN guest? —
## yes, do it"). Per seat, `{instance id: layer timestamp}` of the cards
## whose payments that seat taps by hand, set and cleared by its own
## `mana_mark` op ([method set_mana_mark]). A seat marks only for itself:
## the op names no seat (the connection does), and a seat's marks decide
## only the questions put to that seat — PlayerCommand.chooses_payment asks
## the agent that answers the payer, so a mark on an opponent's Nether Void
## asks its marker, one on the opponent's own Mana Vault asks nobody. Each
## seat's agent is handed a COPY in its own shape, `{id: true}`
## ([method HumanAgent.set_mana_marks]), exactly as the local screen hands
## it: a pre-flight probe rewinds an agent's variables to copies of their
## own. A mark lives as long as its card (CR 400.7): one that left the
## battlefield, or came back stamped afresh, is dropped at the next op
## ([method _settle_mana_marks]). A seat's view names its own marks
## (`presentation.mana_marks`), never the other seat's.
var mana_marks: Array = [{}, {}]
var _marks_game: MtgGame = null
const MANA_MARK_MALFORMED := "That mark is not understood."
const MANA_MARK_NO_PAYMENT := "That card asks for no mana payment."
const MANA_MARK_COMPUTER := "The computer pays for this seat."
const MANA_MARK_FULL := "Too many cards are marked."
## THE SEATS' `CHOOSE MANA BY HAND` (protocol 41, campaign 2026-12-18, oduel
## D2 — the owner: "Yes, under the switch"). Per seat, the switch its own
## screen sends on the `payments_by_hand` op ([method set_payments_by_hand]):
## on, a payment a card asks of that seat as it resolves holds the seat's
## floating mana and asks it ([method PlayerCommand.holds_pool]), as at a
## local table. Kept here and handed to the seat's agent
## ([member HumanAgent.payments_by_hand]) at the next op no question holds a
## resolution open — the pre-flight's replays read the agent as it was —
## and again to the agent of a duel put on this table afresh. null: the seat
## has not said, and its agent is left as it is.
var payments_by_hand: Array = [null, null]
const PAYMENTS_BY_HAND_MALFORMED := "That switch is not understood."


func set_bot(pid: int, options: Dictionary) -> bool:
	if pid not in [0, 1] or not game.mulligan_open or not SgBotPlayer.valid(options): return false
	var pilot := SgBotPlayer.create(pid, options)
	bot_options[pid] = options.duplicate(true)
	bots[pid] = pilot
	game.set_agent(pid, pilot)
	return true


## THE PUBLIC RECORD STOPPED (2026-12-04): the archive's failure, kept as
## [member record_error] (the first one) and told by this signal, which the
## host's server passes to the host's own screen
## ([signal SgLocalServer.record_failed]). It reached only push_warning
## before, so the host player never heard of it. Nothing goes on the wire: a
## guest's Export MPN is simply not offered for a record the host lacks.
signal record_failed(message: String)
var record_error := ""


## Called only by the actual LAN host, never by a seat projection or lab.
func record_public() -> void:
	if public_archive != null or not MpnArchive.allowed(): return
	public_archive = MpnArchive.new()
	public_archive.failed.connect(_record_failed)
	public_archive.start(game, MpnArchive.metadata(game, "lan-host"))


func _record_failed(message: String) -> void:
	push_warning(message)
	if record_error == "": record_error = message
	record_failed.emit(message)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and public_archive != null:
		public_archive.close()


func _init(seed_value := -1, decks: Array = [{}, {}], names: Array = ["Player 1", "Player 2"], rules: Dictionary = {}) -> void:
	# THE TABLE RULES (2026-10-02): the host's starting life and forks; the
	# standard table (20 life, mana burn on, free damage assignment) when
	# the caller passes none, which is every table there was before.
	var table := SgTableRules.normalize(rules)
	var deck: Array = []
	for i in 16:
		deck.append("Forest")
	for card_name in CREATURES:
		for i in 4:
			deck.append(card_name)
	var selected: Array = [deck, deck]
	for pid in 2:
		if not decks[pid].is_empty() and SgDeckCatalog.validate(decks[pid].cards, decks[pid].sideboard).is_empty():
			selected[pid] = decks[pid].cards
			deck_names[pid] = decks[pid].name
		# Cosmetic, public match metadata, computed once from the registered
		# list just as local setup does; never infer it from a hidden hand.
		panel_colors[pid] = DuelConfig.dominant_color(selected[pid])
	var life := SgTableRules.life(table)
	game.setup(selected[0], selected[1], names[0], names[1], life, life, seed_value)
	LanUnsupported.mark(game)   # a network table: its unsupported cards are refused
	CardPrintings.apply_game(game, [decks[0].get("printings", {}), decks[1].get("printings", {})])
	actions = SgDuelActions.new(game)
	# The standard table keeps free assignment on: it avoids a silent
	# ordering decision by the base agent.
	SgTableRules.apply(game, table)
	game.interactive_choices = true
	game.set_agent(0, HumanAgent.new())
	game.set_agent(1, HumanAgent.new())
	first_player = game.rng.randi_range(0, 1)
	toss_winner = first_player
	game.deal_opening_hands()
	game.state_changed.connect(_on_state_changed)
	game.event_occurred.connect(_on_event)
	journal = SgJournal.new(game)


func _on_event(event: GameEvent) -> void:
	if game.is_probing(): return
	var cue := DuelAudio.cue_for(event)
	if not cue.is_empty():
		_cue_serial += 1
		cues.append({"serial": _cue_serial, "cue": cue})
		if cues.size() > 64: cues.pop_front()
	if event.type in [Mtg.EventType.DIES, Mtg.EventType.CARD_DRAWN]:
		var card: CardInstance = event.data.get("instance")
		for viewer in 2:
			if not _visible(viewer, card): continue
			visual_events[viewer].append({"serial": _cue_serial,
				"kind": "dies" if event.type == Mtg.EventType.DIES else "draw",
				"card": _handle(viewer, card), "sacrificed": bool(event.data.get("sacrificed", false))})
			if visual_events[viewer].size() > 64: visual_events[viewer].pop_front()
	_tell_table_notice(event, not cue.is_empty())
	_retire_hidden()


## A MANA BURN AND A CARD'S COIN FLIP REACH BOTH SEATS (campaign
## 2026-12-15): public facts each seat's screen may show in a window of its
## own ([SgDuelPresentation.table_notice]). A flip has no sound, so it
## takes a serial of its own — a seat tells a new event from an old one by
## its serial, and orders its sounds against its flips by them.
func _tell_table_notice(event: GameEvent, has_cue: bool) -> void:
	var notice := SgDuelPresentation.table_notice(event)
	if notice.is_empty(): return
	if not has_cue: _cue_serial += 1
	notice["serial"] = _cue_serial
	for viewer in 2:
		visual_events[viewer].append(notice.duplicate())
		if visual_events[viewer].size() > 64: visual_events[viewer].pop_front()


func _on_state_changed() -> void:
	if game.is_probing(): return
	state_generation += 1
	_retire_hidden()


## Can seat [param pid] see [param card] — and so be handed its handle?
## Only an object that STILL EXISTS (Pack 9 bug pass): a token that left
## the battlefield ceased to exist (CR 111.7) though its instance still
## says EXILE, and a spell copy off the stack, or a last-known snapshot of
## a departed permanent (CR 400.7), is no object a zone of the view
## carries. A row naming one (a token Sabertooth Cobra's ransom) failed
## the wire check (SgViewProtocol.linked_cards) and cut the seat off.
## A LIBRARY card only on top, as [method _library_top_seen] says (Pack 10).
func _visible(pid: int, card: CardInstance) -> bool:
	return card != null and game.find_instance(card.id) == card and (card.zone in [Mtg.Zone.BATTLEFIELD, Mtg.Zone.GRAVEYARD, Mtg.Zone.STACK, Mtg.Zone.EXILE, Mtg.Zone.ANTE] \
		or (card.zone == Mtg.Zone.HAND and (card.owner_id == pid or card.revealed_in_hand \
			or game.players[card.owner_id].hand_revealed)) \
		or (card.zone == Mtg.Zone.LIBRARY and _library_top_seen(pid, card)))


## THE TOP OF A LIBRARY A SEAT MAY SEE (Pack 10 — the Urza block, protocol
## 31): the card played with revealed (Field of Dreams; Temporal Aperture's
## "play with the top card of your library revealed" —
## MtgGame.revealed_top_card) by both seats, and the card a zone permission
## of its owner's names (the Aperture's "you may play that card" —
## MtgGame.can_play_from_zone; a library permission always names the card
## an effect revealed) by that owner. It is a card of the view
## (`library_top`), so the permitted seat can play it. Every other library
## card stays a count: the order is secret (rule 8).
func _library_top_seen(pid: int, card: CardInstance) -> bool:
	var library := game.players[card.owner_id].library
	if library.is_empty() or library.back() != card: return false
	return game.revealed_top_card(card.owner_id) == card or game.can_play_from_zone(pid, card)


## [param pid] sets ([param on] true) or clears its "Choose the mana for
## its payments" mark on the card its handle [param handle] names — UNTRUSTED
## input, typed here as well as on the wire: a handle of a card this seat
## can see, and to set, a face-up permanent whose text asks for a mana
## payment ([method HumanAgent.asks_for_mana], the local menu's own test),
## at a seat a person plays. Clearing a card that wears no mark is no
## error. "" or the refusal; a refusal changes nothing.
func set_mana_mark(pid: int, handle: Variant, on: Variant) -> String:
	if pid not in [0, 1]: return "No such seat."
	if not SgProtocol.short_text(handle, 16) or not on is bool: return MANA_MARK_MALFORMED
	_settle_mana_marks()
	var card := _card(pid, handle)
	if card == null: return "Card unavailable."
	var marks: Dictionary = mana_marks[pid]
	if not bool(on):
		marks.erase(card.id)
	else:
		var agent: DecisionAgent = game.agents[pid] if pid < game.agents.size() else null
		if agent == null or not agent.has_method("set_mana_marks"): return MANA_MARK_COMPUTER
		if not HumanAgent.asks_for_mana(card): return MANA_MARK_NO_PAYMENT
		if not marks.has(card.id) and marks.size() >= SgProtocol.MAX_CARDS: return MANA_MARK_FULL
		marks[card.id] = card.layer_timestamp
	_hand_mana_marks(pid)
	return ""


## [param pid]'s `Choose mana by hand` ([member payments_by_hand]) from its
## `payments_by_hand` op — UNTRUSTED input, typed here as well as on the
## wire. A person's seat only: a computer or a bot pays for itself. Taken
## at any moment, like a mana mark; handed to the agent once no question
## holds a resolution open ([method _hand_payments_by_hand]). "" or the
## refusal; a refusal changes nothing.
func set_payments_by_hand(pid: int, on: Variant) -> String:
	if pid not in [0, 1]: return "No such seat."
	if not on is bool: return PAYMENTS_BY_HAND_MALFORMED
	var agent: DecisionAgent = game.agents[pid] if pid < game.agents.size() else null
	if not agent is HumanAgent: return MANA_MARK_COMPUTER
	payments_by_hand[pid] = bool(on)
	return ""


## Each person's seat's agent wears its seat's switch — never while a
## question holds a resolution open or a probe runs.
func _hand_payments_by_hand() -> void:
	if game == null or game.awaiting_choice != null or game.is_probing(): return
	for pid in mini(2, game.agents.size()):
		var agent: DecisionAgent = game.agents[pid]
		if payments_by_hand[pid] != null and agent is HumanAgent \
				and (agent as HumanAgent).payments_by_hand != bool(payments_by_hand[pid]):
			(agent as HumanAgent).payments_by_hand = bool(payments_by_hand[pid])


## Is the card of instance [param id] still the object [param stamp] marked —
## on the battlefield (phased out too: CR 702.26 is no zone change) and not
## stamped afresh by a new arrival (CR 400.7)?
func _still_marked(id: Variant, stamp: Variant) -> bool:
	var card := game.find_instance(int(id))
	return card != null and card.zone == Mtg.Zone.BATTLEFIELD and card.layer_timestamp == int(stamp)


## Drop the marks of cards that have left play, and hand a seat whose marks
## changed its new copy — at every op, so the same ops settle the same
## marks (a replay is the same duel). Never while a question holds a
## resolution open: the pre-flight's replays of it read the agents' copies
## as they were. A game put on this table afresh (a fixture) starts
## unmarked.
func _settle_mana_marks() -> void:
	if _marks_game != game:
		_marks_game = game
		mana_marks = [{}, {}]
	if game.awaiting_choice != null or game.is_probing(): return
	for pid in 2:
		var marks: Dictionary = mana_marks[pid]
		var dropped := false
		for id: Variant in marks.keys():
			if not _still_marked(id, marks[id]):
				marks.erase(id)
				dropped = true
		if dropped: _hand_mana_marks(pid)


## Seat [param pid]'s agent gets a copy of its marks, `{id: true}`; a
## computer seat's agent has none to get.
func _hand_mana_marks(pid: int) -> void:
	var agent: DecisionAgent = game.agents[pid] if pid < game.agents.size() else null
	if agent == null or not agent.has_method("set_mana_marks"): return
	var copy := {}
	for id: Variant in mana_marks[pid]: copy[int(id)] = true
	agent.set_mana_marks(copy)


## The handles of [param pid]'s marks for its own view, `presentation.
## mana_marks`: cards still marked that this seat sees face up on the
## table. Read only — the marks are settled by the ops alone.
func mana_mark_handles(pid: int) -> Array:
	var out: Array = []
	if _marks_game != game or pid not in [0, 1]: return out
	var marks: Dictionary = mana_marks[pid]
	for id: Variant in marks:
		var card := game.find_instance(int(id))
		if _still_marked(id, marks[id]) and _visible(pid, card) and not card.face_down:
			out.append(_handle(pid, card))
	return out


func _retire_hidden() -> void:
	if game.is_probing(): return
	for pid in 2:
		for id in _handles[pid].keys():
			var card := game.find_instance(id)
			# Keep continuity across public moves for the shared spell flight.
			# Hidden moves retire the token, including a return to a library.
			if not _visible(pid, card):
				_ids[pid].erase(_handles[pid][id])
				_handles[pid].erase(id)


func _handle(pid: int, card: CardInstance) -> String:
	if not _handles[pid].has(card.id):
		var handle := "c%d" % _next_handle[pid]
		_next_handle[pid] += 1
		_handles[pid][card.id] = handle
		_ids[pid][handle] = card.id
	return _handles[pid][card.id]


func _card(pid: int, handle: String) -> CardInstance:
	var card := game.find_instance(int(_ids[pid].get(handle, -1)))
	return card if _visible(pid, card) else null


func _cards(pid: int, list: Array) -> Array:
	var out: Array = []
	for card: CardInstance in list:
		var blocked := game.find_instance(int(game.combat.blocks.get(card.id, -1)))
		# A blocker stays blocking after its attacker leaves combat. Never turn
		# that historical engine reference into a new hidden-zone card handle.
		var blocking := ""
		if blocked != null and blocked.zone == Mtg.Zone.BATTLEFIELD and game.combat.attackers.has(blocked.id):
			blocking = _handle(pid, blocked)
		var masked := card.face_down and not (card.zone == Mtg.Zone.EXILE and card.exile_visible_to == pid)
		# An attachment is a link between two cards THIS seat holds: the aura
		# gets no slot of its own and its host draws it again. Name a host only
		# while this seat can see it, exactly as the blocking link above does,
		# so a handle is never minted for a card outside this view.
		var host := game.find_instance(card.attached_to)
		var attached := _handle(pid, host) if host != null and _visible(pid, host) else ""
		var chosen := ""
		if not masked and card.data.chosen_type_key != "" and card.memory.has(card.data.chosen_type_key):
			chosen = String(card.memory[card.data.chosen_type_key]).capitalize()
			if chosen.is_empty(): chosen = "No creatures"
		out.append({"id": _handle(pid, card), "name": "Face-down creature" if masked else card.data.card_name,
			"rules": "" if masked else card.data.oracle_text, "land": card.is_land(),
			"printing": "" if masked else CardPrintings.of(card),
			"power": card.cur_power, "toughness": card.cur_toughness,
			# The PRINTED pair beside the live one. A guest reads a named
			# card's print off its own registry, but a TOKEN has no entry
			# there — so without this every token's P/T inked green
			# ("pumped") and its enlarged card read 0/0. A masked face
			# sends zeros: the print is exactly what the mask hides.
			"print_power": 0 if masked else card.data.power,
			"print_toughness": 0 if masked else card.data.toughness,
			"tapped": card.tapped, "sick": card.summoning_sick,
			"damage": card.damage, "attacking": game.combat.attackers.has(card.id),
			"blocking": blocking,
			"playable": _playable(pid, card), "creature": card.is_creature(),
			"owner": card.owner_id, "controller": card.controller_id, "masked": masked,
			# COPIES, NEVER THE CARD'S OWN ARRAYS (campaign 2026-12-20, flan):
			# `Array(x)` of an Array is x itself, so these rows were the
			# card's live lists, which every continuous-effects pass rewrites
			# in place — on a computer's thread too, while the host encoded
			# the snapshot of this view (SgLocalServer._think): a crash in
			# JSON.stringify (CI run 50593596936).
			"types": card.cur_types, "colors": card.cur_colors, "keywords": card.cur_keywords.duplicate(),
			"subtypes": card.cur_subtypes.duplicate(), "counters": card.counters.duplicate(),
			"protection": card.cur_protection, "landwalk": card.cur_landwalk.duplicate(),
			"rampage": card.cur_rampage, "prevention": card.prevention,
			"regeneration": card.regeneration_shields, "chosen": chosen,
			"warded": false if masked else _warded_from_artifacts(card),
			"shield": "" if card.prevention <= 0 or card.prevention_source == null \
				else card.prevention_source.card_name,
			"text_effects": [] if masked else _text_effects(card),
			# The effect cards' notes (`Show invisible effects`): what
			# lasts on this permanent, said in strings. Public; a masked
			# face carries none ([EffectNotes] names no face-down card).
			"effects": [] if masked else SgViewProtocol.effect_rows_of(game.effect_notes_on(card)),
			"attached": attached,
			"abilities": [] if masked else _abilities(card),
			"actions": [] if masked else SgDuelActions.options(card, pid, game),
			"exile_playable": game.can_play_from_exile(pid, card),
			# Pack 10 (protocol 31): a zone permission covers it — a land
			# in the graveyard under Yawgmoth's Will, the revealed library
			# top under Temporal Aperture (MtgGame.can_play_from_zone). The
			# permission, not the moment: `playable` says whether now.
			"zone_playable": false if masked else game.can_play_from_zone(pid, card)})
		# THE CONTROLLER'S LOOK (protocol 39, CR 708.5): only this row, in
		# this seat's view, names the card under the mask ([method _look]).
		var look := _look(pid, card)
		if look != "": out.back()["look"] = look
		if masked and card.zone != Mtg.Zone.BATTLEFIELD:
			var hidden: Dictionary = out.back()
			hidden.name = "Face-down card"
			for key in ["types", "colors", "power", "toughness", "print_power", "print_toughness", "protection", "rampage", "prevention", "regeneration", "damage"]: hidden[key] = 0
			for key in ["keywords", "subtypes", "landwalk", "abilities"]: hidden[key] = []
			hidden.counters = {}
			hidden.shield = ""
			hidden.land = false
			hidden.creature = false
	return out


## THE CONTROLLER'S LOOK (protocol 39; CR 708.5: "You may look at ...
## face-down permanents you control at any time"): the name of [param card]
## for seat [param pid]'s view, or "" — a face-down PERMANENT (phased out
## too: CR 702.26 is no zone change) that [param pid] controls now, whoever
## owns it, as the local screen has it ([method DuelScreen
## ._controller_may_look]). The name is all that crosses: the seat's own
## catalogue supplies the card, and its table keeps the card back. Every
## other seat's row of the same card is the nameless face it always was:
## the name under a mask is written to a view here and in that same seat's
## own labels ([method SgDuelActions.card_words]), nowhere else. A name
## the wire's check would refuse is not sent ([method SgViewProtocol
## .card_name]): a refused view cuts the seat off.
func _look(pid: int, card: CardInstance) -> String:
	if card == null or not card.face_down or card.zone != Mtg.Zone.BATTLEFIELD \
			or card.controller_id != pid or card.data == null:
		return ""
	var known := card.data.card_name
	return known if SgViewProtocol.card_name(known) else ""


## PROTECTION FROM ARTIFACTS, as the board's badge asks it: the two
## source-filtered clauses Artifact Ward raises (damage from artifact
## sources is prevented AND artifact sources may not target it), each a
## `desc` and a Callable on the live lists. One bool crosses — the
## filters never do — and the guest's [SgCardPresentation] rebuilds the
## same two descs for [method MiniCard.warded_from_artifacts] to find.
func _warded_from_artifacts(card: CardInstance) -> bool:
	return _names_artifacts(card.cur_damage_immunity) and _names_artifacts(card.cur_target_bans)


static func _names_artifacts(entries: Array) -> bool:
	for entry in entries:
		if String(entry.get("desc", "")).contains("artifact"): return true
	return false


## The LIVE activated abilities as the board badges them — a cost and
## whether it regenerates — so a grant (Zombie Master) or a silence
## (Titania's Song) shows at both seats. Nothing executable crosses.
func _abilities(card: CardInstance) -> Array:
	var out: Array = []
	for ability in card.cur_activated_abilities:
		var regen := false
		for effect in ability.effects:
			if effect is RegenerateEffect and effect.target_spec == null: regen = true
		out.append({"cost": ability.cost.text, "regen": regen})
	return out


func _text_effects(card: CardInstance) -> Array:
	if card.zone not in [Mtg.Zone.BATTLEFIELD, Mtg.Zone.STACK]:
		return []
	# Only public reminder facts, never the card's arbitrary private memory.
	# Since protocol 41 (campaign 2026-12-18, oduel D1) each says who made
	# it and whether it ends at end of turn ([method MtgGame.text_change_notes]),
	# so a seat's reminder names that card and its end as the host's does.
	var effects: Array = game.text_change_notes(card)
	if card.memory.has("shaman_circle_color"):
		effects.append({"kind": "circle_color", "to": card.memory.shaman_circle_color,
			"source": "Balduvian Shaman", "until_eot": false})
	return effects.slice(-SgProtocol.MAX_CARDS)


## Why this table cannot play [param card] at all — one of
## [LanUnsupported]'s — or "".
func _unsupported(card: CardInstance) -> String:
	LanUnsupported.mark(game)   # a game put on this table after it was built
	return "" if card == null else LanUnsupported.refusal(game, card.data.card_name)


func _playable(pid: int, card: CardInstance) -> bool:
	if not _unsupported(card).is_empty(): return false
	# Pack 10: a zone permission too (MtgGame.can_play_from_zone — a land
	# in the graveyard under Yawgmoth's Will, Temporal Aperture's top card).
	if not ((card.owner_id == pid and card.zone == Mtg.Zone.HAND) or game.can_play_from_exile(pid, card) \
		or game.can_cast_from_graveyard(pid, card) or game.can_play_from_zone(pid, card)) or game.game_over \
		or game.mulligan_open or game.priority_player != pid:
		return false
	if card.is_land():
		# The 1997 damage-prevention and regeneration windows admit their own
		# effects only (MtgGame.play_land's refusal; whole-game campaign
		# 2026-10-07: a hand land stayed `playable` in a main-phase window
		# and the referee then refused the play).
		return game.active_player == pid and Mtg.is_main_step(game.current_step()) \
			and not game.awaiting_damage_prevention and not game.awaiting_regeneration \
			and game.stack.is_empty() and game.land_drop_available(pid) \
			and game.hand_lock_reason(card).is_empty() and game.play_banned(pid, card.data).is_empty() and game.entry_refused(card, pid).is_empty()
	return game.cast_timing_refusal(pid, card).is_empty() and SgPayment.affordable(game, pid, card)


## A mana source tapped by hand while [param pid]'s announcement is open
## pays for it (CR 601.2g): the announcement bracket opens first (whole-game
## campaign 2026-10-07, w7-5 — MtgGame.begin_announcement), so a City of
## Brass's trigger waits for the spell instead of blocking its cast.
func _paying(pid: int) -> void:
	if not actions.draft.is_empty() and int(actions.draft.pid) == pid and actions.draft.kind != "mana":
		game.begin_announcement(pid)


func decision_state() -> Dictionary:
	if game.game_over: return {"mode": "finished", "actor": -1}
	if game.mulligan_open: return {"mode": "opening", "actor": first_player if not game.mulligan_kept[first_player] else 1 - first_player}
	if game.awaiting_choice != null: return {"mode": "choice", "actor": game.awaiting_choice.pid}
	if game.awaiting_attackers: return {"mode": "attack", "actor": game.active_player}
	if game.awaiting_blockers: return {"mode": "block", "actor": game.block_chooser()}
	if game.awaiting_discard: return {"mode": "discard", "actor": game.active_player}
	if game.awaiting_damage_assignment: return {"mode": "damage", "actor": int(game.damage_assignment_request().assigner)}
	return {"mode": "priority", "actor": game.priority_player}


func view(pid: int) -> Dictionary:
	if pid not in [0, 1]:
		return {}
	if actions.game != game: actions = SgDuelActions.new(game)
	if journal == null or journal.game != game: journal = SgJournal.new(game)
	journal.observe()
	if not game.state_changed.is_connected(_on_state_changed): game.state_changed.connect(_on_state_changed)
	if not game.event_occurred.is_connected(_on_event): game.event_occurred.connect(_on_event)
	_retire_hidden()
	_used_objects[pid].clear()
	var players: Array = []
	for seat in 2:
		var player := game.players[seat]
		var mana: Array = []
		for color in [Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B, Mtg.ManaColor.R, Mtg.ManaColor.G, Mtg.ManaColor.C]:
			mana.append(player.mana_pool.total_of(color))
		var revealed: Array = []
		for card in player.hand:
			if player.hand_revealed or card.revealed_in_hand: revealed.append(card)
		var top := game.revealed_top_card(seat)
		# The top card as a CARD (Pack 10, protocol 31) when this seat may
		# see it ([method _library_top_seen]); `top` keeps its name.
		var library_top: Array = []
		if not player.library.is_empty() and _visible(pid, player.library.back()):
			library_top.append(player.library.back())
		players.append({"seat": seat, "life": player.life, "deck_name": deck_names[seat],
			"hand_count": player.hand.size(), "library_count": player.library.size(),
			"mana": player.mana_pool.total(), "kept": game.mulligan_kept[seat],
			"mana_colors": mana, "revealed": _cards(pid, revealed),
			"top": "" if top == null else top.data.card_name,
			"library_top": _cards(pid, library_top),
			"exile": _cards(pid, player.exile), "ante": _cards(pid, player.ante),
			"battlefield": _cards(pid, player.battlefield),
			"graveyard": _cards(pid, player.graveyard),
			# Phased out under this seat's control (Pack 8, CR 702.26): off
			# the battlefield list every rule reads, still on the table and
			# public to both seats, drawn ghosted (DuelScreen._table_cards).
			"phased_out": _cards(pid, player.phased_out)})
	var stack: Array = []
	for item in game.stack:
		var details: String = ["Spell", "Activated ability", "Triggered ability"][item.kind]
		var targets: Array = []
		if not item.target_held:
			var divisions: Array = []
			var group := 0
			for effect in item.effects:
				if effect.target_spec == null: continue
				if effect.divided_amount_at(game, item.card, item.x_value) > 0 and group < item.target_groups.size():
					divisions.append_array(item.target_groups[group])
				group += 1
			for target in item.targets:
				targets.append(actions.target_label(target, pid) + (" — %d points" % target.amount if divisions.has(target) else ""))
			var modes: Array = item.card.data.modes if item.card != null and item.kind == Mtg.StackKind.SPELL \
				else (item.trigger.modes if item.trigger != null else [])
			if item.mode >= 0 and item.mode < modes.size():
				details += " — " + String(modes[item.mode].get("label", "Chosen mode"))
			# "An opponent chooses one —": the mode chosen as it was cast is
			# public (CardData.opponent_modes); the caster's seat reads it here.
			var chosen := int(item.cost_paid.get("_opponent_mode", -1))
			if item.kind == Mtg.StackKind.SPELL and item.card != null and chosen >= 0 \
					and chosen < item.card.data.opponent_modes.size():
				details += " — %s chose: %s" % [game.players[1 - item.controller].player_name,
					item.card.data.opponent_modes[chosen]]
		else: details += " — choosing mode or targets"
		stack.append({"name": "Effect" if item.card == null else ("Face-down creature" if item.card.face_down else item.card.data.card_name),
			"controller": item.controller, "details": details, "x": item.x_value, "targets": targets})
	var decision := decision_state()
	var mode: String = decision.mode
	var actor: int = decision.actor
	var damage: Dictionary = {}
	if mode == "damage":
		var request := game.damage_assignment_request()
		actor = int(request.assigner)
		if actor == pid:
			var targets: Array = []
			for id: int in request.targets:
				var card := game.find_instance(id)
				if card != null:
					targets.append({"id": _handle(pid, card), "name": "Face-down creature" if card.face_down else card.data.card_name,
						"lethal": maxi(0, card.cur_toughness - card.damage \
							- int(request.assigned.get(id, 0)))})
			if bool(request.trample) or not String(request.get("special", "")).is_empty():
				# The point is the DEFENDING player's (CR 702.19b), named from the
				# assigner's seat: "You" when the defender divides (Defensive
				# Formation, a banding block; 0.60.19 bug pass, h8-2).
				var defender := int(request.get("defender", game.opponent_of(game.active_player)))
				targets.append({"id": "player", "name": "You" if defender == pid else "Opponent", "lethal": 0})
			damage = {"source": "Face-down creature" if request.source.face_down else request.source.data.card_name,
				"amount": int(request.amount), "targets": targets}
	var result := {"players": players, "hand": _cards(pid, game.players[pid].hand),
		"stack": stack, "mode": mode, "actor": actor, "active": game.active_player,
		"turn": game.turn_number, "step": Mtg.Step.keys()[game.current_step()],
		"first": first_player, "winner": game.winner, "draw": game.is_draw,
		"discard_count": game.discard_count, "damage_request": damage,
		"choice": actions.choice_view(pid, func(card: CardInstance) -> String:
			return _handle(pid, card) if _visible(pid, card) else ""), "announcement": actions.request(pid),
		"information": actions.information[pid].duplicate(true), "specials": actions.specials(pid),
		"journal": journal.entries[pid].duplicate(true)}
	result.presentation = SgDuelPresentation.build(self, pid, result)
	for key in _object_handles[pid].keys():
		if not _used_objects[pid].has(key): _object_handles[pid].erase(key)
	return result


## Seat [param pid]'s op [param action]: "" or the refusal. Mana chosen by
## hand (protocol 34) is settled on both sides of the op ([method
## settle_aside]), and an op that moved a pool moves the state on even when
## it was refused — a cast paid by hand sets mana aside before it is tried
## — so the seats' views are sent again (SgLocalServer._command).
func act(pid: int, action: Dictionary) -> String:
	if actions.game != game: actions = SgDuelActions.new(game)
	var pools := _pool_state()
	settle_aside()
	var error := _act(pid, action)
	_hand_payments_by_hand()
	settle_aside()
	if _pool_state() != pools: state_generation += 1
	return error


## MANA SET ASIDE BELONGS TO AN OPEN ANNOUNCEMENT (issue #24, protocol 34;
## SgDuelActions' note): a seat's pool holds mana aside only while its own
## announcement paid by hand is open, or while the cast it became waits on
## a question (the answer replays it from the mana given). Any other aside
## — the announcement gone, the question answered by any road, a bot's
## included — goes back where it came from, before and after every op.
func settle_aside() -> void:
	if game.awaiting_choice != null or game.is_probing(): return
	for seat in mini(2, game.players.size()):
		if not actions.holds_aside(seat) and game.players[seat].mana_pool.has_aside():
			game.players[seat].mana_pool.return_aside()


## Both seats' pools as they stand: [method act] compares them.
func _pool_state() -> Array:
	var out: Array = []
	for player in game.players:
		out.append([player.mana_pool._mana.duplicate(), player.mana_pool._restricted.duplicate(true)])
	return out


func _act(pid: int, action: Dictionary) -> String:
	if pid not in [0, 1]:
		return "No such seat."
	var op := String(action.get("op", ""))
	# Every op first settles the marks: a card that left play since the
	# last one is unmarked before anything it does is judged.
	_settle_mana_marks()
	# A mark is the seat's preference, never a move of the duel: taken at
	# any moment, whoever decides now (the local menu is open then too).
	if op == "mana_mark":
		return set_mana_mark(pid, action.get("card"), action.get("on"))
	if op == "payments_by_hand":
		return set_payments_by_hand(pid, action.get("on"))
	if op == "concede":
		return game.concede(pid)
	var state := decision_state()
	if state.actor != pid:
		return "Wait for your decision."
	if game.mulligan_open:
		if op == "order":
			if order_chosen or pid != toss_winner: return "The opening order is already decided."
			first_player = pid if action.play else 1 - pid
			order_chosen = true
			return ""
		# Refuse everything else BEFORE the implied order below. Every op is a
		# legal wire command at any moment, and spending the toss winner's
		# play/draw choice on one the referee then refuses left the opening
		# offering neither the order nor a mulligan ever again.
		if op not in ["keep", "mulligan"]:
			return "Keep or redraw your opening hand."
		# Older scripted fixtures may keep directly; live UI always offers the order.
		if not order_chosen:
			order_chosen = true
		if op == "mulligan":
			var result := game.take_mulligan(pid)
			if result.is_empty():
				# Retire hidden-zone handles when the opening hand is shuffled.
				_handles[pid].clear()
				_ids[pid].clear()
			return result
		var kept := game.decline_mulligan(pid)
		if game.mulligan_kept[0] and game.mulligan_kept[1]:
			game.start_duel(first_player)
		return kept
	match op:
		"mana":
			var card := _card(pid, action.card)
			if card == null: return "Card unavailable."
			_paying(pid)
			# A colour the source does not offer is asked, as with none.
			return game.tap_for_mana(pid, card, int(action.index), int(action.get("color", -1)))
		"autopay", "autoprepare":
			var excluded := {}
			for handle in action.excluded:
				var card := _card(pid, handle)
				if card != null: excluded[card.id] = true
			if op == "autoprepare" and not _unsupported(_card(pid, action.card)).is_empty():
				return _unsupported(_card(pid, action.card))
			return actions.autopay(pid, excluded, int(action.count)) if op == "autopay" \
				else actions.auto_prepare(pid, _card(pid, action.card), action, excluded)
		"special":
			if state.mode != "priority": return "Wait for priority."
			return actions.special(pid, int(action.index))
		"discard_special":
			# A hand card's SPECIAL ACTION (Pack 8 — Circling Vultures: "You
			# may discard this card any time you could cast an instant"):
			# no stack, the seat keeps priority. The engine judges the rest.
			if state.mode != "priority": return "Wait for priority."
			var card := _card(pid, action.card)
			if card == null or not game.players[pid].hand.has(card): return "Card unavailable."
			# Not the card whose cast is being ANNOUNCED (bug pass
			# 2026-10-04): discarding it left the open announcement casting
			# a card in the graveyard. The seat cancels first (CR 601.2 —
			# casting is one process; the card is not the seat's to use
			# elsewhere midway), as the local screen offers no Discard then.
			if not actions.draft.is_empty() and actions.draft.card == card:
				return "Finish or cancel that card's announcement first."
			return game.discard_as_special_action(pid, card)
		"choice": return actions.answer(pid, action.picks)
		"cancel":
			if game.awaiting_choice != null:
				var error := game.cancel_choice()
				if not error.is_empty(): return error
			actions.clear()
			# A withdrawn announcement: what its payment triggered goes on
			# the stack now, the seat keeping priority (MtgGame
			# .end_announcement; a no-op when nothing was paid).
			game.end_announcement(pid)
			return ""
		"prepare":
			if not _unsupported(_card(pid, action.card)).is_empty():
				return _unsupported(_card(pid, action.card))
			return actions.prepare(pid, _card(pid, action.card), action)
		"submit": return actions.submit(pid, action.targets, action.get("hand", false) is bool and bool(action.get("hand", false)))
		# Protocol 34: the pool's mana given to a cast paid by hand.
		"spend": return actions.spend(pid, action.get("color"), action.get("count"))
		"pass":
			actions.clear()
			return game.pass_priority(pid)
		"draw":
			# THE 1997 POTENTIAL DRAW (RulesOptions.potential_draws): one of
			# the seat's own, drawn now — a fast effect the seat takes with
			# priority (MtgGame.draw_potential judges the rest). Not under an
			# open announcement, as the local screen offers none then.
			if state.mode != "priority": return "Wait for priority."
			if not actions.draft.is_empty(): return "Finish or cancel that card's announcement first."
			return game.draw_potential(pid)
		"play", "tap":
			var card := _card(pid, action.card)
			if card == null:
				return "Card unavailable."
			if op == "tap":
				if not game.players[pid].battlefield.has(card) or not card.is_land():
					return "Card unavailable."
				_paying(pid)
				return game.tap_for_mana(pid, card)
			# Pack 10: a zone permission's card too — a graveyard land under
			# Yawgmoth's Will, Temporal Aperture's top card. The engine
			# judges the play as from the hand (MtgGame.play_land).
			if not game.players[pid].hand.has(card) and not game.can_play_from_exile(pid, card) \
					and not game.can_play_from_zone(pid, card):
				return "Card unavailable."
			if not _unsupported(card).is_empty(): return _unsupported(card)
			return game.play_land(pid, card) if card.is_land() else game.cast_spell(pid, card)
		"attack", "attack_bands", "discard":
			var picked: Array = []
			for handle: String in action.cards:
				var card := _card(pid, handle)
				var zone: Array = game.players[pid].hand if op == "discard" \
					else game.players[pid].battlefield
				if card == null or not zone.has(card) or picked.has(card):
					return "Card unavailable or selected twice."
				picked.append(card)
			if op == "discard":
				return game.discard_to_hand_size(pid, picked)
			var ids: Array = []
			for card: CardInstance in picked:
				ids.append(card.id)
			var bands: Array = []
			for band in action.get("bands", []):
				var members: Array = []
				for handle in band:
					var card := _card(pid, handle)
					if card == null or not ids.has(card.id): return "Band member unavailable."
					members.append(card.id)
				bands.append(members)
			return game.declare_attackers(pid, ids, bands)
		"block":
			var blocks := {}
			for pair: Array in action.pairs:
				var blocker := _card(pid, pair[0])
				var attacker := _card(pid, pair[1])
				if blocker == null or attacker == null \
					or not game.players[1 - game.active_player].battlefield.has(blocker) \
					or not game.combat.attackers.has(attacker.id):
					return "Block unavailable or selected twice."
				if not blocks.has(blocker.id): blocks[blocker.id] = []
				if blocks[blocker.id].has(attacker.id): return "Block selected twice."
				blocks[blocker.id].append(attacker.id)
			# The whole lineup is answered before any cost is asked, in the
			# local screen's words ([method DuelScreen._block_check_stops_done];
			# campaign 2026-12-15, pblock B1): the seat keeps its lineup.
			var whole: String = SgDuelPresentation.DECLARATION.whole_block_refusal(game, pid, blocks)
			if whole != "": return "Illegal block. %s." % RefusalText.said(whole)
			return game.declare_blockers(pid, blocks)
		"damage":
			if not game.awaiting_damage_assignment:
				return "No damage assignment is waiting."
			var split := {}
			var request := game.damage_assignment_request()
			for pair: Array in action.points:
				var id := MtgGame.DAMAGE_TO_PLAYER
				if pair[0] != "player":
					var card := _card(pid, pair[0])
					if card == null or not request.targets.has(card.id):
						return "Damage target unavailable."
					id = card.id
				if split.has(id):
					return "Duplicate damage target."
				split[id] = int(pair[1])
			return game.assign_combat_damage(pid, split)
	return "Action unavailable in this duel."
