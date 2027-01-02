class_name PlayerChoice
extends RefCounted
## ONE MID-RESOLUTION QUESTION — the object docs/duel-todo.md §1.3 is
## about. Every time the engine stops mid-resolution and asks a seat
## something it could not be told in advance ("Pay {U} to keep Stasis?",
## "Choose a color", "Sacrifice an Island", "which cards do you discard")
## the question is built here, answered, and filed on the game.
##
## Why it exists as an object rather than four bare method calls: the
## engine is fully synchronous, so a UI cannot open a dialog in the middle
## of a resolution (DecisionAgent's header explains). Making the question a
## first-class value means it can be
## - ANNOUNCED, on MtgGame.choice_requested, so nothing is decided silently;
## - LEDGERED, in MtgGame.choice_log and MtgGame.unanswered_choices, so a
##   heuristic answer given on a human's behalf is visible rather than
##   invisible; and
## - REMEMBERED, in MtgGame.choice_history, so the SECOND time a card asks
##   the same question — every upkeep, for most of this pool — the UI knows
##   it is coming and can park the player's own answer beforehand.
##
## Read-only for everyone but DecisionAgent, which fills [member answer].

enum Kind {
	YES_NO,    ## "you may pay" / "unless you pay" — answer is a bool
	CARD,      ## pick one CardInstance from candidates (null = decline)
	COLOR,     ## an Mtg.ManaColor bitmask
	DISCARD,   ## choose [member count] cards from your hand
	OPTION,    ## pick one of [member options] — answer is its INDEX
}

## Which of the primitives was asked.
var kind: int = Kind.YES_NO

## The seat being asked.
var pid: int = 0

## The question, in the caller's own words — the string a UI shows.
## `choose_discard` has no prompt parameter, so the engine writes one.
var prompt: String = ""

## The card whose resolution asked, "" when the question came from the turn
## machine rather than from a resolving spell or ability.
var source: String = ""

## The card that puts the question, when [member source] is not its name
## (GitHub issue #33): a replacement asks under the name of whatever is
## drawing — the draw step's questions all wear `Draw step`
## ([constant MtgGame.DRAW_STEP_SOURCE]), a draw spell's wear the spell's —
## and a parked answer is matched by that name, so it stays. This is who to
## SHOW: Island Sanctuary, Fasting, Chains of Mephistopheles. Null when
## [member source] says it already ([method MtgGame.asking_card]).
var asker: CardInstance = null

## Rule-authorized information seen BEFORE this question, captured by the
## preflight. Viewer -1 is public; other values name the sole allowed seat.
## Never an unrestricted log or library/hand snapshot.
var information: Array = []

## The Mtg.Step the question was asked in, -1 outside a game. It is what
## tells an UPKEEP COST ("Pay {B}{B} to keep Junún Efreet?") from any other
## "you may pay", and the two have different buttons in 1997
## (`@PROMPT_PAYUPKEEP`, docs/duel-todo.md §6.17).
var step: int = -1

## The heuristic's suggestion — what the base DecisionAgent would say.
var hint: Variant = null

## What was actually decided.
var answer: Variant = null

## True when the seat's own agent supplied the answer from something the
## player chose (a parked answer), false when a heuristic stood in.
var answered_by_player := false

## DISCARD: how many cards were wanted. COLOR: how many colours the answer
## may name — 0 for "a color" (one), 5 for "the color or colors of your
## choice" (Dream Coat, Prismatic Lace, Shyft:
## [method DecisionAgent.choose_color]'s `several`), answered as one
## Mtg.ManaColor mask.
var count := 0

## CARD and DISCARD: what there was to choose from — the searched library's
## matches, or the hand. Carried so the pre-flight can put the same list in
## front of the player that the engine put in front of the heuristic
## (docs/duel-todo.md §1.3). Empty for YES_NO and COLOR, whose options are
## fixed.
var candidates: Array[CardInstance] = []

## CARD: ids that were in hand when asked. Preflight can rewind newly drawn
## cards back into the library before the UI reads the question (Sylvan
## Library). Keep their role so the picker still offers each physical copy,
## rather than grouping their names as it would for a library search.
var hand_candidates: Array[int] = []

## OPTION only: the labelled things there are to choose between, in the
## order the answer INDEXES them. This is the one kind whose choices are
## neither fixed (YES_NO, COLOR) nor cards (CARD, DISCARD): "choose a
## number between 0 and 7" (Shapeshifter), "choose flying, first strike,
## trample, or rampage 3" (Gabriel Angelfire), "choose a card name"
## (Petra Sphinx). The caller writes the labels and reads the index back,
## so nothing here needs to know what an option MEANS.
var options: Array[String] = []

## OPTION only, and only to SHOW: the card each of [member options] stands
## for when they are a target's candidates ("target creature or player"), null
## for a player; empty for any other options. The labels are bare names, so two
## Grizzly Bears read the same (GitHub issue #67): a front end names each by its
## card ([method DuelScreen.choice_options]).
var option_cards: Array[CardInstance] = []

## To SHOW after the prompt: what the chosen target is in for, when the card
## only says how to count it ("Fire Dragon deals 3 damage.", issue #67; [member
## TriggeredAbility.damage_now]); what a plain Yes taps, where the mana could
## come from elsewhere (issue #70). Never part of [member prompt], which is
## matched by its words.
var note := ""

## CARD only: may the seat decline? A library search may "fail to find"
## (CR 701.19b); a cost's sacrifice pick may not.
var optional := false

## CARD, [member optional] only: the words of the line that declines, when
## declining means something other than "choose nothing" — a payment the
## seat taps by hand, where it means "tap the rest for me" ([method
## DecisionAgent.choose_card_or_decline], [method PlayerCommand.pay_by_hand]).
## "" leaves the front end's own words (`Cancel.`, `Choose none`).
var decline_label := ""

## CARD and OPTION: is the seat choosing AGAINST ITSELF — which of its own
## creatures a Preacher takes, which of its bodies steps into the Arena,
## where a Cuombajj Witches' second shot lands ("… of an opponent's
## choice")? The candidates then come ordered from the chooser's point of
## view, best first, and [member hint] is that first one; a heuristic
## seat takes it instead of the "most valuable" pick it makes when it is
## choosing FOR itself (a tutor, a Clone).
var adverse := false

## CARD and OPTION: do the candidates come ORDERED, best first from the
## chooser's own point of view, with [member hint] the first of them? A
## targeted TRIGGER's question does (TriggeredAbility.target_order): the
## card ranked the legal targets for its controller, so a heuristic seat
## takes the first rather than the "most valuable" pick it makes for a
## tutor — a Djinn's controller hands forestwalk to the WORST enemy body,
## not the best. [member adverse] implies the same ordering; this flag
## says so for a seat choosing FOR itself.
var ordered := false

## CARD only: is this ONE PICK OF AN "IN ANY ORDER" SEQUENCE — the card
## asks once per card, each answer going after the last (Teferi's Puzzle
## Box: "puts the cards in their hand on the bottom of their library in any
## order")? Set by [method DecisionAgent.choose_card_in_order]. A front end
## may then offer to keep the order the rest are offered in for the rest of
## the sequence (HumanAgent.keep_order_for) — any order is legal, so that
## is a complete answer, one click instead of one per card.
var in_order := false

## CARD only: are the candidates SHAPES the asking permanent will enter as
## a copy of (Clone, Copy Artifact, Vesuvan Doppelganger's arrival —
## [method MtgGame._apply_enters_as_copy])? Under the 1997 legend rule a
## copy of a legend already in play is buried at once ([method
## MtgGame.legend_copy_is_buried]): a legal answer the engine offers LAST
## and no heuristic gives (the polish pass, 2026-10-28).
var copying := false


## COLOR only: the Mtg.ManaColor flags on offer, in the order a UI should
## list them. Empty means "any of the five", which is what every colour
## question asked inside a resolution means (Alchor's Tomb, Dream Coat).
## Fellwar Stone is the one that narrows it: "any color that a land an
## opponent controls could produce" is a census, and offering a colour that
## census does not include would be offering something the rules do not.
var colors: Array[int] = []


## YES_NO only: does Yes pay MANA that could come from more than one place —
## so the seat may say "yes, and I choose the mana" (GitHub issue #32: Brass
## Man untapped with the first land played, of whatever color)? Set by
## [method DecisionAgent.choose_to_pay] and for "Pay for attacker?" / "Pay
## for blocker?"; the answer is then [constant YES_BY_HAND] instead of true,
## and the seat names the sources of that one payment ([method
## PlayerCommand.pay_by_hand]).
var by_hand := false

## The answer to a [member by_hand] question: yes, and the seat taps for it.
const YES_BY_HAND := "by hand"


## Was this asked while a COST was being assembled (CR 601.2h) rather than
## while a spell or ability RESOLVED (CR 608)? The distinction is the whole
## of docs/duel-todo.md §1.3's last four rows: a cost is paid before its
## spell is on the stack, and a mana ability never touches the stack at all
## (CR 605.3a), so the PRE-FLIGHT — which probes a stack resolution — cannot
## reach these questions. They are held open a different way (the action is
## simply re-issued, [method MtgGame.answer_choice]) and they wear different
## 1997 words, so the front end has to be able to tell them apart.
var is_cost := false


## The 1997 game's own words for "which one goes?".
## `@SACRIFICE_ARTIFACT` / `@SACRIFICE_CREATURE` / `@SACRIFICE_ENCHANTMENT`
## / `@SACRIFICE_LAND` (Program/Text.res:2645-2659) are all
## `Select <what> to sacrifice.`, and `@SACRIFICE_LANDS` (`:2661-2667`)
## spells the five basics in lower case (`Select swamp to sacrifice.`).
## Every per-card tag in the prompt tables says the same sentence —
## `@SACRIFICE` (promptsX1.txt:364), `@METAMORPHOSIS` (`:256`),
## `@ASHNODS_ALTAR` (`:45`), `@ATOG` (`:53`), `@PRIEST_OF_YAWGMOTH` (`:312`),
## `@ORCISH_MECHANICS` (`:291`), `@SAGE_OF_LAT_NAM` (`:368`),
## `@GATE_TO_PHYREXIA` (`:182`), `@FALLEN_ANGEL` (promptsX2.txt:46),
## `@LIFE_CHISEL` (`:81`) — so the wording is GENERIC in the original too,
## and this builds it from the cost's own description.
static func sacrifice_prompt(what: String) -> String:
	# `@SACRIFICE_LANDS` names the basics in lower case; every other
	# description is the cost's own noun phrase and keeps its capitals
	# ("other Orc or Goblin" — Orc General).
	var noun := what.to_lower() if BASIC_LAND_NAMES.has(what) else what
	return "Select %s to sacrifice." % noun


## The five the original spells out in `@SACRIFICE_LANDS`.
const BASIC_LAND_NAMES := ["Plains", "Island", "Swamp", "Mountain", "Forest"]


## `@MULTIMANA` (Program/Text.res:2057-2059) — `%s: What kind of mana?`,
## the original's line for every source whose colour you choose as you tap
## it (the duals, City of Brass, Birds of Paradise), and the exact sentence
## `@FELLWAR_STONE` (prompts.txt:372-374) spells out for the one such card
## our pool has: `Fellwar Stone: What kind of mana?`.
static func mana_color_prompt(source_name: String) -> String:
	return "%s: What kind of mana?" % source_name


## What declining this optional pick does, in the question's own last words —
## "Return an untapped Forest you control to its owner's hand, or sacrifice
## Jungle Basin" is declined by "Sacrifice Jungle Basin.", never by a line
## that says "Cancel." (GitHub issue #75: nothing is canceled, the land is
## lost). "" where the question doesn't say.
func way_out() -> String:
	if kind != Kind.CARD or not optional:
		return ""
	var said := _ways_out().search(prompt)
	if said == null:
		return ""
	var words := said.get_string(1)
	return words.left(1).to_upper() + words.substr(1) + "."


static func _ways_out() -> RegEx:
	return RegEx.create_from_string(", or ((?:sacrifice|put it) .+|.+ is countered|finish)$")


## The name of the card that asks, for the player to read: [member asker]'s,
## else [member source] ("" when nothing asked).
func asker_name() -> String:
	return asker.data.card_name if asker != null else source


func is_hand_candidate(card: CardInstance) -> bool:
	return card.zone == Mtg.Zone.HAND or card.id in hand_candidates


func _init(p_kind: int, p_pid: int, p_prompt: String, p_hint: Variant = null) -> void:
	kind = p_kind
	pid = p_pid
	prompt = p_prompt
	hint = p_hint


## One line for the game log and for the UI's "the referee decided this for
## you" notice.
func describe() -> String:
	var said := str(answer)
	match kind:
		Kind.YES_NO:
			said = "yes" if bool(answer) else "no"
		Kind.CARD:
			said = "nothing" if answer == null \
				else (answer as CardInstance).data.card_name
		Kind.COLOR:
			said = ChangeColorEffect.color_name(int(answer)) \
				if answer != null else "none"
		Kind.DISCARD:
			var names := PackedStringArray()
			for inst in (answer if answer is Array else []):
				names.append((inst as CardInstance).data.card_name)
			said = ", ".join(names) if names.size() > 0 else "nothing"
		Kind.OPTION:
			var picked := int(answer) if answer != null else -1
			said = options[picked] if picked >= 0 and picked < options.size() \
				else "nothing"
	return "%s — %s" % [prompt, said]
