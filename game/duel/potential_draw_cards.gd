class_name PotentialDrawCards
extends RefCounted
## THE 1997 POTENTIAL DRAWS IN THE HAND WINDOW (RulesOptions.potential_draws;
## docs/duel-todo.md §6.20d). Manual p.130: *"the single card that you would
## normally draw is represented in your hand by a face-down 'potential
## draw.' The card itself is still in your library."* The hand window titles
## it `Draw a card` (`@CARDTITLES`, UIStrings.txt:255), and `Duel.hlp`,
## topic **Draw Phase**: *"The Draw a Card card in your hand represents the
## card you draw. Clicking on this to draw the card is considered a fast
## effect."*
##
## The engine keeps a COUNT ([member MtgPlayer.potential_draws]); a hand
## window lists, rings and clicks CARDS. These are those cards: stand-ins of
## one definition titled [constant TITLE], wearing the card back as their
## picture ([method MiniCard.table_art]), made here and owned by the screen
## that shows them — never in any zone of a game, never registered with it,
## numbered below [constant FIRST_ID] so no game id can meet one. The same
## objects come back from one refresh to the next, so a hand window that
## keeps its rows keeps these too. A click on one is
## [method MtgGame.draw_potential] for its seat ([method DuelScreen
## ._on_potential_draw_clicked]); nothing else in the screen acts on one.
##
## A potential draw is public: the opponent's bar-only hand window lists
## them under its title bar while it lists none of the cards
## ([method StackHand.populate]).

## The title the 1997 hand window gives it (`@CARDTITLES`).
const TITLE := "Draw a card"
## Its text, read on the enlarged card and the tooltip.
const TEXT := "A potential draw: the card itself is still in your library. Click to draw it."
## Every stand-in's id is at or below this one.
const FIRST_ID := -900000
## The most rows a seat's window lists — a guard, not a rule.
const MOST := 64

## The one definition, made on first use (a CardData is never held in a
## static, CONTRIBUTING.md).
var _data: CardData = null
## Per local seat, the stand-ins made so far, reused in order.
var _made: Array = [[], []]


## [param pid]'s potential draws in [param game] as hand rows, after the
## hand's own cards. Empty when the seat has none.
func rows(game: MtgGame, pid: int) -> Array:
	var out: Array = []
	if game == null or pid < 0 or pid >= mini(game.players.size(), _made.size()):
		return out
	var wanted := clampi(game.players[pid].potential_draws, 0, MOST)
	var made: Array = _made[pid]
	while made.size() < wanted:
		made.append(_make(pid, made.size()))
	for i in wanted:
		var inst: CardInstance = made[i]
		inst.owner_id = pid
		inst.controller_id = pid
		out.append(inst)
	return out


## Is [param inst] one of these stand-ins?
static func is_potential_draw(inst: Variant) -> bool:
	return inst is CardInstance and (inst as CardInstance).id <= FIRST_ID \
		and (inst as CardInstance).data != null and (inst as CardInstance).data.card_name == TITLE


## [param cards] with only the stand-ins kept.
static func only_potential_draws(cards: Array) -> Array:
	return cards.filter(func(card: Variant) -> bool: return is_potential_draw(card))


func _make(pid: int, index: int) -> CardInstance:
	if _data == null:
		_data = CardData.new(TITLE, "", 0)
		_data.oracle_text = TEXT
	var inst := CardInstance.new(_data, FIRST_ID - pid * 1000 - index, pid)
	inst.zone = Mtg.Zone.HAND
	return inst
