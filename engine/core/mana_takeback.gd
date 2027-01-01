class_name ManaTakeback
extends RefCounted
## TAKING A MANA TAP BACK — `[QoL]`, 2026-12-15 (the owner: *"put on/off
## switch in options at the bottom"*; Options' `Take back mana`, off).
##
## 1997 had no undo. `Duel.hlp`, glossary, under Fizzle: *"In the computer
## game, you can change your mind before you finish paying the casting cost
## of a spell and decide not to use that spell after all; this is canceling
## the spell. The spell remains in your hand, but any mana in your mana
## pool is still there (since drawing mana from a mana source is a separate
## action from the casting of the spell). If this mana is not used before
## the end of the phase, it will cause mana burn."* So a land tapped by a
## slip of the hand cost a life, and a canceled spell as many as the lands
## tapped for it.
##
## THE ONE TAKE-BACK THAT LEAKS NOTHING AND CHEATS NO RULE: a tap that did
## NOTHING BUT ADD MANA, undone while that mana is still in the pool and
## nothing else has happened. Such a tap showed nobody a card, a draw or a
## random result; nothing was paid, no trigger fired and nobody received
## priority in between. Everything else in a duel stays final.
##
## HOW "NOTHING ELSE" IS KNOWN — by looking, not by a list of cards.
## [method stamp] reads every count a rule can move: the turn, the step,
## whose turn and whose priority, the stack, the object, packet and stack
## counters, the random stream, the duel log, the triggers waiting and the
## delayed ones, the questions asked, the damage waiting, the holds, each
## seat's life, poison and zone sizes, the other seat's pool, and every
## permanent's damage, counters, face, controller, sickness, attachment
## and (but for the sources being judged) tapped flag. It is read before
## and after the tap, and the tap is PLAIN only when the two are equal and
## the tapper's pool only grew — then the only things that moved are the
## source's tapped flag and that pool. Read again later, the same stamp
## says whether anything has happened since. So City of Brass (its trigger
## is on the stack), a pain land (life), Manabarbs (damage), a creature
## turned face up by its tap, and any card nobody thought of are refused
## without being named. An ability that gives up a card, mana or life, or
## hurts, is refused before the tap ([method pays_more_than_a_tap]), and a
## land lent by another seat is never noted.
##
## WHAT THE TAP DID TO THE SOURCE ITSELF GOES BACK WITH IT (GitHub issue
## #62: a Timberline Ridge tapped by mistake stayed tapped). Ice Age's
## depletion lands put a counter on themselves, Tempest's Mogg Hollows and
## its kind stay tapped through the next untap step, Gemstone Mine takes a
## mining counter off: a change of the tapped card alone, seen by all,
## which shows nobody anything and is undone whole. So the source's own
## counters and its untap steps to miss are read apart from the stamp
## ([method _own]) and kept with the record. Anything else beside them —
## the Mine's last counter sacrifices it, a Mana Flare's bonus — stands as
## ever, and so does a land that acts LATER: Undiscovered Paradise and
## Rainbow Vale leave an order with the game ([constant
## MtgGame.RESOLUTION_TABLES], which the stamp reads).
##
## A TAP THAT WROTE TO THE DUEL LOG STANDS, because a log line cannot be
## unwritten: that is why a Forest wearing Wild Growth, and every land
## under a Mana Flare, stay tapped (their bonus says so in the log) — the
## owner's campaign of 2026-12-15 pinned it. The one exception is the line
## of a counter put on the source itself: the take-back writes its own line
## after it, so the log tells both. A tap that first asked a
## question (Fellwar Stone's color) is not noted either: the engine
## finishes it when the answer comes, outside [method tap].
##
## ONE THING MAY HAPPEN IN BETWEEN: the other seat PASSING (GitHub issue
## #55). A player may draw mana while the computer still holds priority —
## it has just attacked and is about to pass — and its pass moved the
## priority to the player, which the stamp reads as anything else: `Too
## late`, for a Llanowar Elves tapped a moment ago. A pass shows nobody
## anything and leaves everything where it was, so the tap still goes back
## ([method _only_passed]). But the seat passed on a table that showed that
## mana, so it is ASKED AGAIN: the round of passes starts over ([method
## MtgGame.take_back_mana_tap]'s `ask_again`), and nobody is bluffed out of
## a window by a tap that was never meant.
##
## WHAT IS KEPT, per seat, in [member notes]: the stamp after the last
## plain tap, the pool as it stood then, the seat's "tapped a land for mana
## this turn" mark from before the first of them (Desolation reads it), and
## a record per tap — the source, the mana it added, whether it was a
## land's, what it did to the source itself. Records are undone in any order; the others stay good. [member stood] remembers, for the
## step, the sources whose tap was not plain, so a click can say why.
##
## WHO USES IT. The duel screen, for a person's own taps at a local table
## ([method DuelScreen._tap_noted]): it holds one of these for the duel.
## Never a computer seat — nothing in `engine/ai` reads this class — never
## inside a search or a probe ([method MtgGame.take_back_mana_tap] refuses
## there, and [method tap] notes nothing), and never at an SGManalink
## table, where the referee taps and the wire has no word for it. The
## mutation itself is [method MtgGame.take_back_mana_tap]'s (CONTRIBUTING.md
## rule 2); this class only decides whether it may be asked.

## Per seat: `{"stamp": Array, "pool": Dictionary, "when": [turn, step],
## "mark": bool, "passed": has the other seat passed since the first of them,
## "records": Array}`, each record `{"id": instance id, "added": [[home,
## color, amount]...], "land": bool, "own": what [method _own] read before
## a tap that changed it, with the "lines" that told it; else {}}`.
var notes: Dictionary = {}
## Per seat, the sources whose tap was NOT plain: instance id -> [turn,
## step] of the tap.
var stood: Dictionary = {}

## What the Situation Bar says: the take-back, and the three refusals.
const TAKEN := "%s untapped. Its mana is taken back."
const SPENT := "That mana is spent."
const TOO_LATE := "Too late: the game has moved on."
const NOT_PLAIN := "%s stays tapped: tapping it did more than add mana."


## Can [param ability] never be taken back, whatever the table: does it pay
## or do something a take-back cannot give back unseen? Its own counters
## and a side effect are looked at instead ([method _own], [method stamp]).
static func pays_more_than_a_tap(ability: ManaAbility) -> bool:
	return not ability.taps_source or ability.cost != null \
		or ability.sacrifice_source or ability.exile_source \
		or ability.sacrifice_filter.is_valid() or ability.life_cost > 0 \
		or ability.any_number_counter_kind != "" \
		or ability.reveal_filter.is_valid() or ability.put_counter_kind != "" \
		or ability.max_per_turn > 0 or ability.pain > 0 \
		or not ability.object_costs.is_empty() or ability.borrow_paid_land_type


## Everything a rule can move, but [param pid]'s pool and the tapped flags
## of [param sources] (instance ids) — what a plain tap is allowed to move.
## With [param own] (a record's) the source it names is read as it was
## before its tap, and the log without the lines that told the change.
static func stamp(game: MtgGame, pid: int, sources: Array, own := {}) -> Array:
	var s: Array = [game.turn_number, game._step_index, game.active_player,
		game.priority_player, game.stack.size(), game._next_stack_id,
		game._next_instance_id, game._next_packet_id, game.rng.state,
		game.log_lines.size() - int(own.get("lines", 0)), game._waiting_triggers.size(),
		game.delayed_triggers.size(), game._damage_event_serial,
		game.choice_log.size(), game.damage_pending.size(), game.game_over,
		game.awaiting_attackers, game.awaiting_blockers, game.awaiting_discard,
		game.awaiting_damage_assignment, game.awaiting_choice != null,
		game._target_announcements.size(), game.loop_stopped_by]
	for field in MtgGame.RESOLUTION_TABLES:
		s.append(_size_of(game.get(field)))
	for p in game.players:
		for field in MtgGame.PLAYER_RESOLUTION_FIELDS:
			s.append(_size_of(p.get(field)))
		s.append_array([p.life, p.poison, p.hand.size(), p.library.size(),
			p.graveyard.size(), p.exile.size(), p.ante.size(), p.phased_out.size(),
			p.battlefield.size()])
		if p.id != pid:
			s.append(p.mana_pool.total())
		for card in p.battlefield:
			var theirs: Dictionary = own if int(own.get("id", -1)) == card.id else _own(card)
			s.append_array([card.id, card.damage, (theirs["counters"] as Dictionary).hash(),
				(theirs["skips"] as Array).hash(), card.memory.hash(),
				card.face_down, card.controller_id, card.summoning_sick,
				card.attached_to])
			if not sources.has(card.id):
				s.append(card.tapped)
	return s


## A table's size, for the stamp (an order left with the game makes one
## longer); anything else as it is.
static func _size_of(value: Variant) -> Variant:
	return value.size() if value is Array or value is Dictionary else value


## What a tap may change of [param card] itself and still go back: its
## counters, and the untap steps it is to miss.
static func _own(card: CardInstance) -> Dictionary:
	return {"id": card.id, "counters": card.counters, "skips": card.skip_untap_for}


## [method _own] of [param card] as it was ([param was], copies), with the
## `lines` the duel log told its change in: one for each kind of counter
## put on it ([method MtgGame.add_counters]); a counter a cost took, and an
## untap step to miss, are not said. {} when the tap changed none of it.
static func _own_change(card: CardInstance, was: Dictionary) -> Dictionary:
	var counters: Dictionary = was["counters"]
	if card.counters == counters and card.skip_untap_for == was["skips"]:
		return {}
	var lines := 0
	for kind in card.counters:
		if int(card.counters[kind]) > int(counters.get(kind, 0)):
			lines += 1
	was["lines"] = lines
	return was


## Tap [param inst]'s mana ability [param index] for [param pid] through
## [param tap_call] (a Callable returning the engine's refusal) and note
## the tap when it was plain. Returns the engine's refusal.
func tap(game: MtgGame, pid: int, inst: CardInstance, index: int, tap_call: Callable) -> String:
	if game.undo_log != null or game.is_probing():
		return String(tap_call.call())
	var could := index >= 0 and index < inst.cur_mana_abilities.size() \
		and not pays_more_than_a_tap(game.mana_ability_for(pid, inst, index)) \
		and not game.may_tap_foreign_land(pid, inst, index) \
		and inst.controller_id == pid and not inst.tapped
	var judged := sources(pid)
	judged.append(inst.id)
	var before := stamp(game, pid, judged)
	var own := _own(inst).duplicate(true)
	var pool_before: Dictionary = game.players[pid].mana_pool.by_home()
	var mark_before := game.players[pid].tapped_land_for_mana_this_turn
	var still_good := could and _still_good(game, pid)
	var refusal := String(tap_call.call())
	if refusal != "" or not inst.tapped:
		return refusal
	own = _own_change(inst, own)
	var added := _added(pool_before, game.players[pid].mana_pool.by_home())
	if not could or before != stamp(game, pid, judged, own) or added.is_empty():
		# Not a plain tap: it stands, and so does everything tapped before it.
		notes.erase(pid)
		if not stood.has(pid):
			stood[pid] = {}
		stood[pid][inst.id] = [game.turn_number, game._step_index]
		return refusal
	if not still_good:
		notes.erase(pid)
	var note: Dictionary = notes.get(pid, {"records": [], "mark": mark_before, "passed": false})
	note["passed"] = bool(note["passed"]) \
		or (note.has("stamp") and _only_passed(game, pid, note["stamp"], before))
	(note["records"] as Array).append({"id": inst.id, "added": added,
		"land": game.players[pid].tapped_land_for_mana_this_turn and inst.is_land(), "own": own})
	note["stamp"] = stamp(game, pid, judged)
	note["pool"] = game.players[pid].mana_pool.by_home()
	note["when"] = [game.turn_number, game._step_index]
	notes[pid] = note
	return refusal


## `[[home, color, amount]...]` the pool gained between two
## [method ManaPool.by_home] readings, or empty when it gained nothing or
## lost anything.
static func _added(was: Dictionary, now: Dictionary) -> Array:
	var out: Array = []
	for home in was:
		for color in was[home]:
			if int((now.get(home, {}) as Dictionary).get(color, 0)) < int(was[home][color]):
				return []
	for home in now:
		for color in now[home]:
			var more := int(now[home][color]) - int((was.get(home, {}) as Dictionary).get(color, 0))
			if more > 0:
				out.append([home, color, more])
	return out


## The sources [param pid] has noted taps of (instance ids, oldest first).
func sources(pid: int) -> Array:
	var out: Array = []
	for record in (notes.get(pid, {}) as Dictionary).get("records", []):
		out.append(int(record["id"]))
	return out


## Has nothing happened since [param pid]'s last noted tap?
func _still_good(game: MtgGame, pid: int) -> bool:
	if not notes.has(pid):
		return true
	var note: Dictionary = notes[pid]
	return _unmoved(game, pid, note["stamp"], stamp(game, pid, sources(pid))) \
		and game.players[pid].mana_pool.by_home() == note["pool"]


## Where [method stamp] keeps the seat holding priority.
const STAMP_PRIORITY := 3


## Is [param now] the stamp [param was], or that with the other seat's pass
## in between?
static func _unmoved(game: MtgGame, pid: int, was: Array, now: Array) -> bool:
	return now == was or _only_passed(game, pid, was, now)


## Did nothing happen between two stamps but the other seat passing its
## priority to [param pid]? The step, the chain and every count are the
## same; a pass that ended the step or resolved something moved those.
static func _only_passed(game: MtgGame, pid: int, was: Array, now: Array) -> bool:
	if was.size() != now.size() or int(now[STAMP_PRIORITY]) != pid \
			or int(was[STAMP_PRIORITY]) != game.opponent_of(pid):
		return false
	var moved := was.duplicate()
	moved[STAMP_PRIORITY] = pid
	return moved == now


## The sources [param pid] may take back right now (instance ids, oldest
## first) — empty once anything else has happened.
func offers(game: MtgGame, pid: int) -> Array:
	if game.undo_log != null or game.is_probing() \
			or not notes.has(pid) or not _still_good(game, pid):
		return []
	return sources(pid)


## Why [param pid] can no longer take back its noted tap of [param inst],
## or "" when it can (or when the tap was never noted): [constant TOO_LATE]
## once the step has ended (the pool emptied with it) or anything else has
## happened, [constant SPENT] when, in the same step, the pool no longer
## holds what it held.
func refusal(game: MtgGame, pid: int, inst: CardInstance) -> String:
	if not sources(pid).has(inst.id):
		return ""
	var note: Dictionary = notes[pid]
	if note["when"] != [game.turn_number, game._step_index]:
		return TOO_LATE
	if game.players[pid].mana_pool.by_home() != note["pool"]:
		return SPENT
	if not _unmoved(game, pid, note["stamp"], stamp(game, pid, sources(pid))):
		return TOO_LATE
	return ""


## Did [param pid] tap [param inst] this step in a way that was not plain?
func stands(game: MtgGame, pid: int, inst: CardInstance) -> bool:
	var when: Variant = (stood.get(pid, {}) as Dictionary).get(inst.id)
	return inst.tapped and when is Array \
		and when == [game.turn_number, game._step_index]


## Untap [param inst] and take its mana out of [param pid]'s pool. "" or a
## refusal in the player's words; a refused one changes nothing in the
## game and forgets the seat's notes (they can no longer come good).
func take_back(game: MtgGame, pid: int, inst: CardInstance) -> String:
	if not sources(pid).has(inst.id):
		return NOT_PLAIN % inst.data.card_name
	var why := refusal(game, pid, inst)
	if why != "":
		notes.erase(pid)
		return why
	var note: Dictionary = notes[pid]
	var records: Array = note["records"]
	var at := 0
	while int(records[at]["id"]) != inst.id:
		at += 1
	var record: Dictionary = records[at]
	# The "tapped a land for mana this turn" mark is what it was before the
	# noted taps, or set by a land's tap still standing among them.
	var mark := bool(note["mark"])
	for i in records.size():
		if i != at and bool(records[i]["land"]):
			mark = true
	note["passed"] = bool(note["passed"]) \
		or _only_passed(game, pid, note["stamp"], stamp(game, pid, sources(pid)))
	why = game.take_back_mana_tap(pid, inst, record["added"], mark, bool(note["passed"]), record["own"])
	if why != "":
		notes.erase(pid)
		return why
	records.remove_at(at)
	if records.is_empty():
		notes.erase(pid)
		return ""
	note["stamp"] = stamp(game, pid, sources(pid))
	note["pool"] = game.players[pid].mana_pool.by_home()
	return ""
