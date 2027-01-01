class_name DecisionAgent
extends RefCounted
## The engine's interface for MID-RESOLUTION player decisions — choices
## that can't be supplied upfront like targets: what to discard, whether
## to pay an optional cost, which card to fetch from a searched zone.
##
## One agent per seat (MtgGame.agents, replaceable via set_agent). Three
## implementations exist:
## - THIS base class: sensible heuristic defaults, used for any seat
##   nobody claimed. Every method documents its default.
## - AiPlayer (engine/ai/): the AI opponent overrides these with real
##   evaluation.
## - HumanAgent (game/duel/): the human seat. The engine PRE-FLIGHTS each
##   resolution to find what it will ask and HOLDS it open until the player
##   answers (MtgGame.awaiting_choice → answer_choice → [method
##   accept_answer]); the few asks a pre-flight cannot reach fall through to
##   the heuristic — and are LEDGERED as such rather than decided invisibly
##   (docs/duel-todo.md §1.3).
##
## ══ THE EXTENSION POINTS ARE `answer_*`, `wants_*`, `prepare`, and `accept_answer`.
## OVERRIDE NOTHING ELSE. ══
##
## `answer_yes_no` · `answer_card` · `answer_color` · `answer_discard` ·
## `answer_option` · `order_blockers` · `assign_combat_damage` ·
## `choose_mulligan` · `wants_to_be_asked` · `wants_to_choose_discard` ·
## `wants_to_assign_combat_damage` · `wants_to_choose_mana` ·
## `wants_mana_by_hand` · `wants_payments_by_hand` ·
## `wants_potential_draws` · `can_answer` ·
## `accept_answer`. That is the list. A test agent, the AI and the human seat all subclass at exactly
## that layer.
##
## THE FIVE PRIMITIVES, and why each is two methods.
## `choose_yes_no` / `choose_card` / `choose_color` / `choose_discard` /
## `choose_option` are
## the FUNNEL the engine and the cards call: each builds a [PlayerChoice],
## asks this agent's `answer_*` for the decision, and files the question on
## the game (MtgGame.record_choice — the choice_requested signal, the
## choice_log, the unanswered ledger and the per-card choice_history).
## OVERRIDING A `choose_*` TAKES THE QUESTION OFF THE RECORD — the pre-flight
## then cannot see it coming, the ledger never learns it was asked, and the
## override silently stops matching the moment the funnel grows a parameter
## (`choose_card` grew `optional` on 2026-08-31, which is exactly how this
## paragraph earned its capitals). GDScript does not refuse a mismatched
## override; it fails at RUNTIME, inside whichever card happens to ask.
##
## Contract: agents read only information their seat may know — they return
## choices; the engine acts on them. Determinism: any randomness must use
## game.rng, never global RNG. And an `answer_*` may be called during a
## PROBE (MtgGame.is_probing) that is about to be rewound: keep no state
## outside your own script variables, which [GameSnapshot] restores for you.


## Called when a seat is attached, before its first decision. A player may
## study its own registered deck, but not another seat's hidden zones.
func prepare(_game: MtgGame, _seat: int) -> void:
	pass


# ------------------------------------------------------- the ask/answer --

## Does this seat expect to answer its own mid-resolution questions? The
## human seat says true, which is what turns a heuristic answer into an
## entry in MtgGame.unanswered_choices and a line in the game log; every
## other seat answers its own questions by definition.
func wants_to_be_asked() -> bool:
	return false


## Can this seat answer a question of [param choice]'s KIND for itself?
## The pre-flight only holds a resolution open for a kind that comes back
## true here (docs/duel-todo.md §1.3); any other kind falls through to the
## heuristic and is LEDGERED as such, exactly like the six call sites a
## probe cannot reach at all. Without this gate a front end that has no
## case for a kind would be handed a question it can render no buttons for
## and the duel would stop dead.
##
## The default is the FOUR kinds every front end has been able to show
## since §1.3 shipped. [constant PlayerChoice.Kind.OPTION] is deliberately
## NOT among them: it arrived later (Shapeshifter's "choose a number",
## Gabriel Angelfire's "choose an ability", Petra Sphinx's "choose a card
## name"), and a front end takes it on by OVERRIDING this — which the
## duel screen's [HumanAgent] does, since its overlay grew the OPTION
## case on 2026-09-01. The base stays at four so that any other front
## end without that case is never handed a buttonless question.
func can_answer(choice: PlayerChoice) -> bool:
	return choice.kind == PlayerChoice.Kind.YES_NO \
		or choice.kind == PlayerChoice.Kind.CARD \
		or choice.kind == PlayerChoice.Kind.COLOR \
		or choice.kind == PlayerChoice.Kind.DISCARD


## Take an answer the ENGINE collected for a question it held a resolution
## open on (MtgGame.awaiting_choice → MtgGame.answer_choice). The resolution
## is about to be re-run from the top, so the agent's job is to have this
## answer ready when the same question comes round again — see
## [method HumanAgent.park]. No-op in the base class and in the AI, neither
## of which is ever held open (both say no to
## [method wants_to_be_asked]).
func accept_answer(_choice: PlayerChoice, _value: Variant) -> void:
	pass


## Does this seat tap by hand for the mana payments [param source] asks of
## [param pid] while it resolves — "you may pay {4}" (Mana Vault), "unless
## that player pays {3}" (Nether Void), an echo? The duel screen's per-card
## mark "Choose the mana for its payments" says yes for the cards it is on
## ([member HumanAgent.mana_marks]); the engine then asks the seat which
## sources to tap ([method PlayerCommand.pay_by_hand]). Default false, and
## the computer never marks anything: its payments, like every unmarked
## card's, are tapped by the planner ([method MtgGame.try_pay]).
func wants_to_choose_mana(_game: MtgGame, _pid: int, _source: CardInstance) -> bool:
	return false


## Does this seat tap by hand for EVERY attack or block tax it agrees to
## pay ("Pay for attacker?" / "Pay for blocker?", [method MtgGame
## .declare_attackers]) — the duel screen's `Choose mana by hand`, or Shift
## on Done — whether or not it marked the card imposing the tax ([method
## wants_to_choose_mana])? Default false; the computer is never asked
## (campaign 2026-12-09 r, fask R4).
func wants_mana_by_hand() -> bool:
	return false


## Does this seat tap by hand for EVERY mana payment a resolution asks of
## it — "you may pay {4}" (Mana Vault), "unless that player pays {3}"
## (Nether Void), an echo — whether or not it marked the card asking
## ([method wants_to_choose_mana])? The duel screen's `Choose mana by hand`
## at its own table says yes ([member HumanAgent.payments_by_hand]); the
## engine then asks the seat which sources to tap ([method
## PlayerCommand.pay_by_hand]). Default false; the computer is never asked
## (campaign 2026-12-10, fpay P1(a)).
func wants_payments_by_hand() -> bool:
	return false


## Called around each stack resolution so an agent can scope answers the UI
## parked for exactly that resolution. [param source] is the resolving
## card's name, "" for an anonymous one. No-ops in the base class.
func begin_resolution(_source: String) -> void:
	pass


func end_resolution(_source: String) -> void:
	pass


## Does this seat want to be ASKED for the cleanup discard rather than have
## [method choose_discard] answer for it? A seat that says yes makes the
## turn machine stop at the discard phase (MtgGame.awaiting_discard) and
## wait for [method MtgGame.discard_to_hand_size], exactly as it already
## stops for attackers and blockers.
##
## Default false: the heuristic agent, the AI and every headless test
## answer their own discard and the turn never pauses. The human seat says
## true — the 1997 game had a named Discard Phase with its own prompt
## (`@PROMPT_DISCARD`, "Paused: Discard phase") and its own phase-bar icon,
## and the player, not the referee, picked the cards.
func wants_to_choose_discard() -> bool:
	return false


## Does this seat want the 1997 DAMAGE-PREVENTION WINDOW (§6.8) — the step
## `Duel.hlp` puts after every damage-dealing step, where the only legal
## actions are effects that "prevent, heal, or redirect damage", followed
## by the regeneration step where the only legal action is regenerating
## something about to die?
##
## Default FALSE, and that is load-bearing: with the window off, damage
## lands the moment it is dealt exactly as it always has, so an AI-only
## duel never pauses and the whole headless suite never sees the step.
## Only a seat that says true here — the human — makes the engine hold the
## damage. The RULES FORK (`RulesOptions.damage_prevention_window`) has to
## be on as well; both gates, or no window.
func wants_damage_prevention_window() -> bool:
	return false


## Does this seat draw its draw step's cards ITSELF, one at a time, as the
## 1997 POTENTIAL DRAWS (`RulesOptions.potential_draws`, manual p.130: *"the
## single card that you would normally draw is represented in your hand by
## a face-down 'potential draw'"*)? The seat then takes each with
## MtgGame.draw_potential while it holds priority, and any it leaves are
## drawn as the step would end.
##
## Default FALSE, load-bearing as [method wants_damage_prevention_window]'s
## is: the computer, the heuristic seat and every headless test draw as the
## step begins, exactly as before, so an AI-only duel never meets a
## potential draw. The human seat says true; the fork must be on as well.
func wants_potential_draws() -> bool:
	return false


## Choose [param count] cards to discard from [param pid]'s hand (cleanup
## discard, Disrupting Scepter...). Must return exactly count cards from
## the hand (fewer only if the hand is smaller).
## Default: highest mana value first — dump expensive uncastables.
func answer_discard(game: MtgGame, pid: int, count: int) -> Array[CardInstance]:
	var hand := game.players[pid].hand.duplicate()
	hand.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.data.cost.mana_value() > b.data.cost.mana_value())
	var out: Array[CardInstance] = []
	for i in mini(count, hand.size()):
		out.append(hand[i])
	return out


# ------------------------------------------------------ combat damage --
#
# CR 510.1c gives the ATTACKING player the division of an attacker's combat
# damage among its blockers, and CR 509.2 gives them the order. The 1997
# game ran the division as a click loop with a live counter —
# `@PROMPT_RESOLVECOMBAT`: "%s: Assign damage to blockers, %d points left"
# — and had no order at all (RulesOptions.free_damage_assignment).

## Does this seat want to be ASKED for each combat damage division rather
## than have [method assign_combat_damage] answer for it? A seat that says
## yes makes the damage step stop (MtgGame.awaiting_damage_assignment) and
## wait for [method MtgGame.assign_combat_damage]. Default false, so the
## AI, the heuristic agent and every headless test are unchanged.
func wants_to_assign_combat_damage() -> bool:
	return false


## Optional whole-damage assignment (Lone Wolf / Cunning Giant). Like
## assign_combat_damage, this is an agent extension point; only public
## battlefield information is supplied. The baseline chooses the player.
func assign_special_combat_damage(_game: MtgGame, request: Dictionary) -> Dictionary:
	return {MtgGame.DAMAGE_TO_PLAYER: int(request.amount)}


## The DAMAGE ASSIGNMENT ORDER (CR 509.2), announced as blockers are
## declared: return [param blocker_ids] permuted. Default: the order the
## defender declared them in, which is what the engine always did.
func order_blockers(_game: MtgGame, _attacker: CardInstance,
		blocker_ids: Array) -> Array:
	return blocker_ids


## Divide [param amount] of [param source]'s combat damage among
## [param targets] (blocker ids in assignment order, or the attackers a
## blocker is facing). Return id -> points; the key
## [constant MtgGame.DAMAGE_TO_PLAYER] is the defending player, legal only
## when [param trample] is true and every blocker already has lethal.
## [param already] is what this damage step has assigned to each creature
## so far, so "lethal" accounts for it.
##
## [param free_order] is true when BANDING has handed this division to
## the seat that owns the bodies: the DEFENDING player dividing an
## attacker's damage among banding blockers (CR 702.22f-h), or the
## ATTACKING player dividing a blocker's damage among their own band
## (CR 702.22j). The lethal-first order of CR 510.1c does not apply, so
## any distribution totalling [param amount] is legal.
##
## Default: the engine's own lethal-first spread — see
## [method MtgGame.default_damage_split], which switches to a
## defender-minded spread when [param free_order] is set. An answer the
## engine judges illegal is replaced by that same default rather than
## refused.
func assign_combat_damage(game: MtgGame, source: CardInstance,
		targets: Array, amount: int, trample: bool,
		already: Dictionary, free_order := false) -> Dictionary:
	return game.default_damage_split(source, targets, amount, trample, already,
		free_order)


## Throw this hand back? Asked by the opening (`OpeningHand.run`, the
## Deck Lab's `--mulligan on`) as often as [method MtgGame.may_mulligan]
## allows — the mulligan is the Paris one since 2026-09-08, one card fewer
## each time, so "yes" is asked again of the smaller hand until "no".
##
## Default, THE PLAIN RULE: redraw a hand with no land or nothing but land
## (the 1997 game's own two reasons, [method MtgGame.hand_is_a_mulligan_hand])
## while it still has more than [constant MULLIGAN_FLOOR] cards; keep
## anything else. [AiPlayer] judges the hand properly ([AiMulligan]).
func choose_mulligan(game: MtgGame, pid: int) -> bool:
	return game.hand_is_a_mulligan_hand(pid) \
		and game.players[pid].hand.size() > MULLIGAN_FLOOR


## The hand size below which no agent throws a hand back on the plain
## rule: a four-card no-lander is bad, and the three that would replace
## it are worse on average. [AiMulligan.FLOOR] is the same number for the
## same reason.
const MULLIGAN_FLOOR := 4


## Yes/no decision ("Pay {4} to untap?"). [param hint] is the caller's
## computed sensible answer (e.g. "can afford it"); the default agent
## simply follows the hint.
func answer_yes_no(_game: MtgGame, _pid: int, _prompt: String, hint: bool) -> bool:
	return hint

## Structured advice for the cumulative-upkeep offer. The actual decision
## still goes through choose_yes_no, so humans retain the complete choice.
func cumulative_upkeep_hint(game: MtgGame, pid: int, _source: CardInstance,
		_cost: ManaCost, life: int, _lands: int) -> bool:
	return game.players[pid].life > life

## Structured advice for the ECHO offer (CR 702.30a, [EchoAbility]): asked only
## when [param cost] is affordable, and the answer is the hint of a
## choose_yes_no, so a human keeps the whole choice. Default: pay — the
## permanent was cast to be kept. A strategy that lets an enters-the-
## battlefield creature go overrides this (public state only, rule 8).
func echo_hint(_game: MtgGame, _pid: int, _source: CardInstance,
		_cost: ManaCost) -> bool:
	return true


## Pick one card from [param candidates] (library search — Demonic Tutor).
## Returning null means "fail to find"/decline, legal where searches are.
## Default: the first candidate (callers pre-sort by desirability) — but
## never a SHAPE the 1997 legend rule buries the copy of ([member
## PlayerChoice.copying]): those come last, so a first candidate that is
## one means every shape is, and the optional copy is declined.
func answer_card(game: MtgGame, _pid: int, candidates: Array[CardInstance],
		_prompt: String) -> CardInstance:
	if candidates.is_empty():
		return null
	var asked := current_choice()
	if game != null and asked != null and asked.copying and asked.optional \
			and game.legend_copy_is_buried(candidates[0]):
		return null
	return candidates[0]


## Choose a COLOUR (or colours) — "becomes the color of your choice"
## (Alchor's Tomb, Dream Coat), "choose a color" (Jihad-style cards).
## Returns an Mtg.ManaColor bitmask. [param hint] is the caller's computed
## sensible answer; the default agent follows it, which keeps every card
## that asks playable without a UI prompt.
func answer_color(_game: MtgGame, _pid: int, _prompt: String, hint: int) -> int:
	return hint


## Pick ONE of [param options] by index — the kind of question whose
## choices are neither yes/no, a colour, nor a card: "choose a number
## between 0 and 7" (Shapeshifter), "choose flying, first strike, trample,
## or rampage 3" (Gabriel Angelfire), "choose a card name" (Petra Sphinx).
## [param hint] is the caller's computed sensible answer, already an index
## into [param options]; the default agent follows it, so every card that
## asks stays playable without a prompt. An override that wants the
## question's own context (a number's range, whose library the names came
## from) reads [method current_choice].
func answer_option(_game: MtgGame, _pid: int, _prompt: String,
		_options: Array[String], hint: int) -> int:
	return hint


# ------------------------------------------------------------ the funnel --
#
# Do not override these — override the answer_* above. Each one builds the
# question, takes this agent's answer, and files it on the game so that no
# mid-resolution decision is ever made off the record (docs/duel-todo.md
# §1.3). `answered_by_player` starts false and an agent that served a
# PARKED answer flips it in its answer_* override via
# [method mark_answered_by_player].

## True while the funnel is filling one PlayerChoice — an answer_* override
## that served a real player choice calls [method mark_answered_by_player].
var _current_choice: PlayerChoice = null


## The question being filled in right now — an answer_* override reads it
## to match a parked answer against the card that is asking.
func current_choice() -> PlayerChoice:
	return _current_choice


## An answer_* override calls this when the answer it is about to return
## came from the player rather than from a heuristic.
func mark_answered_by_player() -> void:
	if _current_choice != null:
		_current_choice.answered_by_player = true


func choose_discard(game: MtgGame, pid: int, count: int) -> Array[CardInstance]:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_discard(game, pid, count)
	# `@PROMPT_DISCARDACARD` entry 1, Program/UIStrings.txt:1106 — the
	# original's own words, and the only one of the four the caller does
	# not supply.
	var choice := PlayerChoice.new(PlayerChoice.Kind.DISCARD, pid,
		"Select card to discard.")
	choice.count = count
	choice.candidates = game.players[pid].hand.duplicate()
	choice.source = game.current_resolution_source()
	choice.asker = game.asking_card()
	choice.step = game.current_step()
	choice.is_cost = game.is_paying_cost()
	_current_choice = choice
	var picked := answer_discard(game, pid, count)
	choice.answer = picked
	_file(game, choice)
	return picked


func choose_yes_no(game: MtgGame, pid: int, prompt: String, hint: bool) -> bool:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_yes_no(game, pid, prompt, hint)
	var choice := PlayerChoice.new(PlayerChoice.Kind.YES_NO, pid, prompt, hint)
	choice.by_hand = _pay_ask
	choice.note = _pay_note
	choice.source = game.current_resolution_source()
	choice.asker = game.asking_card()
	choice.step = game.current_step()
	choice.is_cost = game.is_paying_cost()
	_current_choice = choice
	var said := answer_yes_no(game, pid, prompt, hint)
	choice.answer = said
	_file(game, choice)
	return said


## Set only while [method choose_to_pay] is asking about a payment whose mana
## could come from more than one place.
var _pay_ask := false


## ...and what its plain Yes would tap ([method PlayerCommand.payment_note]).
var _pay_note := ""


## "MAY [param pid] PAY [param cost]?" — [method choose_yes_no] for a question
## whose Yes pays that mana at once ([method MtgGame.try_pay] with the same
## [param usage]). Exactly the same question and answers, but a person's
## carries [member PlayerChoice.by_hand] where the mana could come from more
## than one place, so a front end may offer "yes, and I choose the mana"
## (GitHub issue #32). A seat that chooses it by hand anyway (the card's mark,
## Options' switch) is not offered it twice; a computer seat never.
func choose_to_pay(game: MtgGame, pid: int, prompt: String, hint: bool,
		cost: ManaCost, usage: Array = []) -> bool:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_to_pay(game, pid, prompt, hint, cost, usage)
	_pay_ask = PlayerCommand.offers_by_hand(game, pid, cost, usage)
	_pay_note = PlayerCommand.payment_note(game, pid, cost, usage) if _pay_ask else ""
	var said := choose_yes_no(game, pid, prompt, hint)
	_pay_ask = false
	_pay_note = ""
	return said


## Did this seat's last yes/no answer say "yes, and I choose the mana"
## ([constant PlayerChoice.YES_BY_HAND])? It holds for that one payment.
func said_by_hand() -> bool:
	return false


## Set only while [method choose_card_in_order] is asking.
var _in_order_ask := false


## ONE PICK OF AN "IN ANY ORDER" SEQUENCE (Pack 8 — Teferi's Puzzle Box:
## "puts the cards in their hand on the bottom of their library in any
## order"). The card asks once per card, each answer going after the last,
## and calls this instead of [method choose_card] so the question carries
## [member PlayerChoice.in_order]: a front end may offer "keep this order"
## for the rest of the sequence (the duel screen does, HumanAgent
## .keep_order_for). Otherwise exactly `choose_card(game, pid, candidates,
## prompt, false, false, true)` — not optional, the first candidate is the
## hint, and a null answer means the caller takes the first candidate.
func choose_card_in_order(game: MtgGame, pid: int, candidates: Array[CardInstance],
		prompt: String) -> CardInstance:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_card_in_order(game, pid, candidates, prompt)
	_in_order_ask = true
	var picked := choose_card(game, pid, candidates, prompt, false, false, true)
	_in_order_ask = false
	return picked


## Set only while [method choose_card_or_decline] is asking.
var _decline_ask := ""


## ONE CARD OR A NAMED WAY OUT (a payment tapped by hand, [method
## PlayerCommand.pay_by_hand]: "choose a card to tap for mana" or "Tap the
## rest for me"). Otherwise exactly `choose_card(game, pid, candidates,
## prompt, true, false, true)` — optional, the candidates ordered with the
## first as the hint — and the question carries [param decline] as the
## words of its declining line ([member PlayerChoice.decline_label]). Null
## is the way out.
func choose_card_or_decline(game: MtgGame, pid: int, candidates: Array[CardInstance],
		prompt: String, decline: String) -> CardInstance:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_card_or_decline(game, pid, candidates, prompt, decline)
	_decline_ask = decline
	var picked := choose_card(game, pid, candidates, prompt, true, false, true)
	_decline_ask = ""
	return picked


## [param optional] is true where declining is legal — a library search may
## "fail to find" (CR 701.19b). Where it is false the caller replaces a null
## answer with the first candidate, so the overlay must not offer a way out.
## [param ordered] says the candidates come ranked best-first for the seat
## (a targeted trigger's list, [member PlayerChoice.ordered]).
## [param copying] says they are shapes to enter as a copy of
## ([member PlayerChoice.copying]).
func choose_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
		prompt: String, optional := false, adverse := false,
		ordered := false, copying := false) -> CardInstance:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_card(game, pid, candidates, prompt, optional, adverse, ordered, copying)
	var choice := PlayerChoice.new(PlayerChoice.Kind.CARD, pid, prompt)
	choice.candidates = candidates.duplicate()
	for card in candidates:
		if card.zone == Mtg.Zone.HAND:
			choice.hand_candidates.append(card.id)
	choice.optional = optional
	choice.copying = copying
	# An ADVERSE ask ("… of an opponent's choice", see
	# [member PlayerChoice.adverse]) comes pre-sorted from the chooser's
	# point of view, so its hint is the first candidate — and so does an
	# ORDERED one.
	choice.adverse = adverse
	choice.ordered = ordered
	choice.in_order = _in_order_ask
	choice.decline_label = _decline_ask if optional else ""
	if (adverse or ordered) and not candidates.is_empty():
		choice.hint = candidates[0]
	choice.source = game.current_resolution_source()
	choice.asker = game.asking_card()
	choice.step = game.current_step()
	choice.is_cost = game.is_paying_cost()
	_current_choice = choice
	var picked := answer_card(game, pid, candidates, prompt)
	choice.answer = picked
	_file(game, choice)
	return picked


## [param several]: "the color OR COLORS of your choice" (Dream Coat,
## Prismatic Lace, Shyft) — the question's [member PlayerChoice.count] is
## then 5, and a front end may answer with several colours as one mask (the
## duel screen ticks them, `DuelScreen.COLORS_DONE`). Every other colour
## question names one colour. A seat answering for itself keeps its one
## hint colour, a legal answer to either (bug hunt 2026-10-21: the three
## cards asked for one colour, so no player could make a creature two).
func choose_color(game: MtgGame, pid: int, prompt: String, hint: int,
		several := false) -> int:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_color(game, pid, prompt, hint, several)
	var choice := PlayerChoice.new(PlayerChoice.Kind.COLOR, pid, prompt, hint)
	if several:
		choice.count = Mtg.WUBRG.size()
	choice.source = game.current_resolution_source()
	choice.asker = game.asking_card()
	choice.step = game.current_step()
	choice.is_cost = game.is_paying_cost()
	_current_choice = choice
	var picked := answer_color(game, pid, prompt, hint)
	choice.answer = picked
	_file(game, choice)
	return picked


## Choose one of [param options], returning its INDEX. [param hint] is an
## index too, and is clamped into range — a card that computes its own
## sensible default cannot make the funnel return something out of bounds.
## The labels are the card's business: this funnel never interprets them.
## [param cards]: what they stand for, to show ([member PlayerChoice.option_cards]).
func choose_option(game: MtgGame, pid: int, options: Array[String],
		prompt: String, hint := 0, adverse := false, ordered := false,
		cards: Array[CardInstance] = []) -> int:
	var commander := PlayerCommand.boss(game, pid, self)
	if commander != null:
		return commander.choose_option(game, pid, options, prompt, hint, adverse, ordered, cards)
	if options.is_empty():
		return -1
	var safe_hint: int = clampi(hint, 0, options.size() - 1)
	var choice := PlayerChoice.new(PlayerChoice.Kind.OPTION, pid, prompt,
		safe_hint)
	choice.options = options.duplicate()
	choice.option_cards = cards.duplicate()
	choice.adverse = adverse
	choice.ordered = ordered
	choice.source = game.current_resolution_source()
	choice.asker = game.asking_card()
	choice.step = game.current_step()
	choice.is_cost = game.is_paying_cost()
	_current_choice = choice
	var picked: int = clampi(
		answer_option(game, pid, prompt, options, safe_hint),
		0, options.size() - 1)
	choice.answer = picked
	_file(game, choice)
	return picked


## "Choose a number between [param minimum] and [param maximum]" — one
## OPTION question whose labels are the numbers themselves, answered with
## the NUMBER rather than its index. Sugar over [method choose_option], not
## a fifth primitive: there is nothing to override here.
func choose_number(game: MtgGame, pid: int, minimum: int, maximum: int,
		prompt: String, hint := 0) -> int:
	if maximum < minimum:
		return minimum
	var labels: Array[String] = []
	for n in range(minimum, maximum + 1):
		labels.append(str(n))
	var index := choose_option(game, pid, labels, prompt, hint - minimum)
	return minimum if index < 0 else minimum + index


func _file(game: MtgGame, choice: PlayerChoice) -> void:
	_current_choice = null
	if game != null:
		# A controlled seat's question is its controller's ([PlayerCommand]).
		PlayerCommand.restamp(game, choice)
		game.record_choice(choice, wants_to_be_asked())
