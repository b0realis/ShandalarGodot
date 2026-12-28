class_name HumanAgent
extends DecisionAgent
## The human seat's DecisionAgent: the MAILBOX between the DuelScreen and
## the engine's mid-resolution choice points (docs/duel-todo.md §1.3).
##
## The engine is fully synchronous — when Demonic Tutor resolves it calls
## choose_card RIGHT THEN and needs an answer before returning. A UI can't
## pop a dialog mid-call, so the answer is always parked HERE first and the
## resolution then reads it. Three ways an answer gets here, because the
## three kinds of foresight are different:
##
## - [method accept_answer] is the main one and the engine's own door. The
##   engine PRE-FLIGHTS every resolution (MtgGame._preflight: it resolves
##   the item once over a rewind point purely to learn what it asks), holds
##   the resolution open on `awaiting_choice`, and hands the player's answer
##   here through `MtgGame.answer_choice`. Then it resolves the item for
##   real and this mailbox serves the answer. That covers every question a
##   resolution asks, from the FIRST time a card asks it.
## - [method preselect] parks the ONE card choice a cast is going to make
##   (a SearchLibraryEffect spotted in the spell being cast). It has to
##   survive from the click that casts the spell until the spell resolves,
##   which can be several priority rounds later, so nothing clears it but
##   the answer being served or the cast being abandoned.
## - [method park] is the raw form both of the above use. The engine calls
##   [method begin_resolution] / [method end_resolution] around each
##   resolution, and anything left parked is dropped at the end so an
##   unused answer can never leak into the next card's question.
##
## Answers are matched by KIND and by the CARD that asked, and served in the
## order they were parked, so a card that asks twice gets its two answers
## the right way round.
##
## Whatever is not parked falls through to DecisionAgent's heuristics —
## never a crash, but the question is filed in MtgGame.unanswered_choices
## and written into the log, so a decision made on the player's behalf is
## visible instead of invisible. That is now only the handful of asks made
## OUTSIDE a resolution — cost payments, mana abilities, the as-enters copy
## replacement — listed in docs/duel-todo.md §1.3.
##
## A probe is invisible from here: it consumes this mailbox exactly as the
## real resolution will, and [GameSnapshot] hands it back untouched.
##
## Pure logic, no Node — lives in game/ because only the UI uses it.

## Parked card choice for the pending CAST, served once by answer_card. The
## card NAME is parked rather than the instance: the picker browses the
## library, but by the time the engine searches, a shuffle may have
## replaced instances.
var _preselected_name := ""

## Answers parked for the resolution currently running, consumed in order.
## Entries are `{"kind": PlayerChoice.Kind, "value": Variant}`.
var _parked: Array = []

## "KEEP THIS ORDER" (Pack 8): the card whose "in any order" sequence the
## player has finished in one click ([method keep_order_for]); "" when none.
var _keep_order_source := ""


## Park the next answer_card answer for the pending cast ("" clears).
func preselect(card_name: String) -> void:
	_preselected_name = card_name


## What [method decline_search] parks: no card is named this, so the
## search it answers finds nothing. Plain text (campaign 2026-10-12,
## r1-4): it was "\u0000declined", and Godot strings cannot hold a NUL —
## every launch that compiled this printed three "Unexpected NUL
## character" lines and the mark became U+FFFD + "declined".
const DECLINED_PICK := "<declined>"


## The player looked at the library picker and chose NOTHING — "fail to
## find", which the engine allows for every search it runs
## (`MtgGame.search_library` asks with the decline open). Parked like a
## pick (campaign w5-3): until then OK on an empty selection parked
## nothing, the screen read "no pick yet" and opened the picker again,
## so a Nature's Lore with no Forest left in the library could only be
## cancelled. The resolution's question is answered with no card.
func decline_search() -> void:
	_preselected_name = DECLINED_PICK


func has_preselection() -> bool:
	return _preselected_name != ""


## Park one answer for a resolution that has not started yet.
## [param kind] is a [enum PlayerChoice.Kind]; several may be parked and are
## served in order. [param source] names the CARD the answer is for — the
## UI knows it from MtgGame.choice_history, and naming it is what stops an
## answer meant for the upkeep trigger being served to whatever the
## opponent casts in response. "" means "the very next question".
func park(kind: int, value: Variant, source := "") -> void:
	_parked.append({"kind": kind, "value": value, "source": source})


## The engine held a resolution open on [param choice] and the player has
## answered it (MtgGame.answer_choice). Park the answer under the card that
## asked, so the re-run of that resolution serves it instead of asking again.
func accept_answer(choice: PlayerChoice, value: Variant) -> void:
	park(choice.kind, value, choice.source)


## THE REST IN THE ORDER OFFERED (Pack 8 — Teferi's Puzzle Box). The
## player answered one pick of an "in any order" sequence
## ([member PlayerChoice.in_order], [method DecisionAgent
## .choose_card_in_order]) with the screen's `Done — keep this order.`:
## every further pick of [param source]'s sequence in this resolution is
## answered with its FIRST candidate — the order the card offers them in —
## and counted as the player's own answer, so the engine holds no more
## questions for it (MtgGame._preflight). Any order is legal and the cards
## go where nobody can see them, so this is a complete answer. Dropped
## when the resolution ends ([method end_resolution]); a probe's use of it
## is rewound with the rest of this mailbox (GameSnapshot).
func keep_order_for(source: String) -> void:
	_keep_order_source = source


## Is anything parked?
func has_parked() -> bool:
	return not _parked.is_empty()


## Is an answer already parked for [param source]? (The UI asks before it
## offers the question again.)
func has_parked_for(source: String) -> bool:
	for entry in _parked:
		if String(entry["source"]) == source:
			return true
	return false


## Take the parked answer for [param kind] if the next one matches — and,
## when it names a card, only while THAT card is the one asking. The
## question is marked as the player's own here unless [param mark] is
## off, for a caller that still has to find out whether the parked answer
## is USABLE (answer_discard) and marks it itself once it is.
func _take(kind: int, mark := true) -> Variant:
	if _parked.is_empty() or int(_parked[0]["kind"]) != kind:
		return null
	var wanted := String(_parked[0]["source"])
	if wanted != "":
		var asking := current_choice()
		if asking == null or asking.source != wanted:
			return null
	if mark:
		mark_answered_by_player()
	return _parked.pop_front()["value"]


func begin_resolution(_source: String) -> void:
	_said_by_hand = false   # answers are parked BEFORE the resolution starts


func end_resolution(source: String) -> void:
	# A "keep this order" lasts for the one resolution it was given in.
	_keep_order_source = ""
	_said_by_hand = false
	# Anything this resolution did not ask for is dropped: an unnamed
	# answer is good for exactly one resolution, and a named one only
	# until its own card has resolved.
	for i in range(_parked.size() - 1, -1, -1):
		var named := String(_parked[i]["source"])
		if named == "" or named == source:
			_parked.remove_at(i)


## The human picks their OWN cleanup discard: the engine holds the turn at
## the discard phase and waits for MtgGame.discard_to_hand_size instead of
## calling choose_discard (docs/duel-todo.md §1.1). The 1997 game named
## that pause outright — `@PROMPT_DISCARD` is "Paused: Discard phase".
func wants_to_choose_discard() -> bool:
	return true


## The human divides their attackers' combat damage themselves — the
## original's `%s: Assign damage to blockers, %d points left` loop
## (docs/duel-todo.md §1.4).
func wants_to_assign_combat_damage() -> bool:
	return true


## The human gets the 1997 DAMAGE-PREVENTION WINDOW (§6.8) — the step
## `Duel.hlp` puts after every damage-dealing step, where prevention,
## healing and redirection are the only legal plays, and then the
## regeneration step after that. Saying yes here only ARMS it: the window
## still opens solely under `RulesOptions.damage_prevention_window`, which
## defaults to the modern answer of no step at all.
func wants_damage_prevention_window() -> bool:
	return true


## The human takes the 1997 POTENTIAL DRAWS (manual p.130) — the draws its
## draw step owes wait in the hand as `Draw a card` and are drawn with a
## click, or as the step would end. Arms it only: the draws wait solely
## under `RulesOptions.potential_draws`, whose modern answer draws as the
## step begins. A LAN guest's seat on the referee is this agent too.
func wants_potential_draws() -> bool:
	return true


## Everything else the engine asks mid-resolution is a question the player
## should have seen: saying so is what puts an unparked one on the record.
func wants_to_be_asked() -> bool:
	return true


## THE "CHOOSE THE MANA FOR ITS PAYMENTS" MARKS (the owner, 2026-11-30:
## "the player should be able to right-click on the card and select
## automatic/manual payment"): instance ids, `{id: true}`, of the cards
## whose payments this seat taps by hand. The duel screen keeps the marks
## (`DuelScreen._choose_mana`, beside `Don't auto tap this card`) and hands
## this seat a copy whenever they change ([method set_mana_marks]): a copy,
## because a pre-flight probe rewinds this agent's variables to copies of
## their own (GameSnapshot), and a shared dictionary would come back a
## stranger to the screen's.
var mana_marks: Dictionary = {}


func set_mana_marks(marks: Dictionary) -> void:
	mana_marks = marks.duplicate()


## THE HAND-PAYING MODE FOR THE COMBAT TAXES (campaign 2026-12-09 r, fask
## R4): the duel screen sets it as the seat declares attackers or blockers
## — Options' `Choose mana by hand`, or Shift held on Done (GitHub issue
## #24's switch, [method DuelScreen._wants_mana_by_hand]) — and the
## engine then has the seat name the mana of every attack or block tax it
## agrees to pay, marked card or not ([method DecisionAgent
## .wants_mana_by_hand]). An SGManalink table's ops do not carry it.
var mana_by_hand := false


func wants_mana_by_hand() -> bool:
	return mana_by_hand


## THE SAME SWITCH FOR A RESOLUTION'S PAYMENTS (campaign 2026-12-10, fpay
## P1(a)): the duel screen sets it from Options' `Choose mana by hand` when
## it seats its people (DuelScreen._arm_payments_by_hand), and the engine
## then has the seat name the mana of every payment a resolution asks of it
## — Mana Vault's {4}, a Nether Void's toll — marked card or not ([method
## DecisionAgent.wants_payments_by_hand]). Shift is no part of it: it
## belongs to a click. An SGManalink table's ops do not carry the switch
## (a LAN guest marks the cards instead), so a referee's seat keeps false.
var payments_by_hand := false


func wants_payments_by_hand() -> bool:
	return payments_by_hand


func wants_to_choose_mana(_game: MtgGame, _pid: int, source: CardInstance) -> bool:
	return source != null and mana_marks.has(source.id)


## Does [param inst]'s text ask for a MANA payment — "you may pay {4}",
## "unless that player pays {3}", echo, cumulative upkeep — so that the
## mark has something to mean? A face-up permanent only: the mark is set
## before the payment comes. One test for both tables: the duel screen's
## menu ([method DuelScreen.asks_for_mana]) and the LAN referee's
## `mana_mark` op (SgPracticeMatch.set_mana_mark), which must not name a
## screen class. Compiled per call: no static state on an agent class,
## whose variables a pre-flight snapshot copies.
static func asks_for_mana(inst: CardInstance) -> bool:
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD or inst.face_down or inst.data == null:
		return false
	return RegEx.create_from_string(MANA_PAYMENT_TEXT).search(inst.data.oracle_text.to_lower()) != null


const MANA_PAYMENT_TEXT := "\\bpays?\\s+\\{|\\b(echo|cumulative upkeep)\\s*(—|-)?\\s*\\{"


func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
		prompt: String) -> CardInstance:
	var parked: Variant = _take(PlayerChoice.Kind.CARD)
	if parked != null:
		# A permanent or hand copy is answered by instance id (the overlay
		# tells namesakes apart — DuelScreen.choice_card_lines). A library
		# search answers by name, since a shuffle may replace instances.
		for inst in candidates:
			if (inst.id == int(parked)) if parked is int \
					else (inst.data.card_name == String(parked)):
				return inst
		# The player answered and their answer is not among the candidates —
		# "" is the overlay's own "fail to find", and a stale name is not a
		# licence to grab a card they did not pick. Either way: decline.
		return null
	var asking := current_choice()
	if _keep_order_source != "" and asking != null and asking.in_order \
			and asking.source == _keep_order_source and not candidates.is_empty():
		mark_answered_by_player()
		return candidates[0]
	if _preselected_name != "":
		var wanted := _preselected_name
		_preselected_name = ""
		mark_answered_by_player()
		for inst in candidates:
			if inst.data.card_name == wanted:
				return inst
		# Parked name not among candidates (shouldn't happen — the picker
		# listed the same library): fail to find rather than grab a random card.
		return null
	return super.answer_card(game, pid, candidates, prompt)


func answer_yes_no(game: MtgGame, pid: int, prompt: String, hint: bool) -> bool:
	_said_by_hand = false
	var parked: Variant = _take(PlayerChoice.Kind.YES_NO)
	if parked is String:
		# "Yes, choose the mana" ([constant PlayerChoice.YES_BY_HAND]).
		_said_by_hand = parked == PlayerChoice.YES_BY_HAND
		return _said_by_hand
	if parked != null:
		return bool(parked)
	return super.answer_yes_no(game, pid, prompt, hint)


## "YES, CHOOSE THE MANA" (GitHub issue #32): the last yes/no question was
## answered so, and the payment it was about is tapped by hand ([method
## PlayerCommand.chooses_payment]) — that one alone: the next yes/no answer,
## or the end of the resolution, ends it. A pre-flight probe rewinds it with
## the rest of this seat (GameSnapshot).
var _said_by_hand := false


func said_by_hand() -> bool:
	return _said_by_hand


func answer_color(game: MtgGame, pid: int, prompt: String, hint: int) -> int:
	var parked: Variant = _take(PlayerChoice.Kind.COLOR)
	if parked != null:
		return int(parked)
	return super.answer_color(game, pid, prompt, hint)


## "Choose one of these labelled things", answered by INDEX — Shapeshifter's
## number, Gabriel Angelfire's ability, Petra Sphinx's card name
## (DecisionAgent.choose_option). Same shape as answer_color: the overlay
## parks the index it was clicked on. `choose_option` clamps whatever comes
## back into range, so a stale index cannot reach a card.
func answer_option(game: MtgGame, pid: int, prompt: String,
		options: Array[String], hint: int) -> int:
	var parked: Variant = _take(PlayerChoice.Kind.OPTION)
	if parked != null:
		return int(parked)
	return super.answer_option(game, pid, prompt, options, hint)


## The human seat can be shown all FIVE kinds: the duel overlay grew its
## OPTION case on 2026-09-01 (docs/duel-todo.md §1.3), so an OPTION question
## no longer has to fall through to the heuristic to avoid a buttonless
## dialog. Any front end WITHOUT that case must not widen this.
func can_answer(choice: PlayerChoice) -> bool:
	return choice.kind == PlayerChoice.Kind.OPTION or super.can_answer(choice)


## An EFFECT's discard (Hypnotic Specter's random pick, Bazaar of Baghdad's
## discard to library) — not the cleanup discard, which holds the turn open
## instead (wants_to_choose_discard). The overlay hands back the whole set of
## cards, by name, and they are matched against the hand as it stands now.
func answer_discard(game: MtgGame, pid: int, count: int) -> Array[CardInstance]:
	# Not marked as the player's yet: a stale pick below falls through to
	# the heuristic, and an answer the referee gave belongs on the
	# unanswered ledger, whatever the player had parked (2026-09-02).
	var parked: Variant = _take(PlayerChoice.Kind.DISCARD, false)
	if parked == null:
		return super.answer_discard(game, pid, count)
	var wanted: Array = parked if parked is Array else []
	var hand: Array[CardInstance] = game.players[pid].hand.duplicate()
	var out: Array[CardInstance] = []
	for name in wanted:
		for inst in hand:
			if inst.data.card_name == String(name):
				out.append(inst)
				hand.erase(inst)
				break
	if out.size() < mini(count, game.players[pid].hand.size()):
		return super.answer_discard(game, pid, count)   # stale pick
	mark_answered_by_player()
	return out
