extends CardScript
## Ring of Ma'rûf — {5} — Artifact — (arn, rare)
## Oracle: {5}, {T}, Exile this artifact: The next time you would draw a
##         card this turn, instead put a card you own from outside the game
##         into your hand.
##
## Implementation: THE 1997 RING (the owner, 2026-12-09, on a player's
## report — "Ring of Ma'ruf doesn't do anything … In the base game when you
## drew a card, it'd trigger ring of ma'ruf as a potential replacement
## effect trigger … I'd prefer something along the lines of the original,
## so it can grab any card in the game"). The owner chose the 1997 way, and
## the 1997 base cards only.
##
## What the 1997 program does (`card_ring_of_ma_r_f`, the matching v1.3
## decompilation, sota.c): it answers `TRIGGER_REPLACE_CARD_DRAW`, which
## every draw raises before a card moves (`draw_card_for_player`), when the
## draw is its controller's on their own turn, the Ring is untapped and
## their mana can pay 5. The trigger is OPTIONAL for a player and taken
## every time by the computer. Taken: 5 is charged, the Ring taps, the
## player picks ANY card of the game's card list (the full-list picker,
## `pick_internal_card_from_list_dialog` with no filter, prompt
## `@RING_OF_MARUF`, Program/promptsX1.txt:353: *"Ring of Ma'ruf: Select
## target out of play card."*), that card goes into the hand, the Ring is
## removed from the game, and the draw does not happen. The computer takes a
## copy of the best card in its own library (`choose_best_card_from_library`),
## or a City of Brass when it has none. There is no button: the Ring is
## only ever used at a draw.
##
## So it is a STATIC draw replacement here (CardData.draw_replacement, the
## Island Sanctuary shape): the draw step's questions are held for a human
## seat ([method MtgGame._hold_draw_step]) and a resolution's by its
## pre-flight, so a Jeweled Bird's draw asks too. The list is the 1997
## game's own cards ([method CardRegistry.original_names]); the fetched card
## is a NEW card, the seat's for this duel only, as in 1997.
##
## THE COMPUTER WISHES BETTER THAN 1997 DID (the owner: "ai should use it to
## pull a winning card for them at the time - fireball or a powerful
## Creature they can cast, or mox if mana is needed... a little ai decision
## engine should be here!"): [AiPlayer] answers both questions through
## `engine/ai/wish_reads.gd` — burn that kills now, an answer to a swing
## that kills us, the Mox that pays for the hand or the biggest body
## castable now, else the biggest castable next turn — and may keep the
## Ring for a later draw when its {5} would strand a card in hand. The
## hint below ([method best_for], 1997's own pick) is what any other seat
## that answers by hint takes.
##
## Until 0.70.28 this was the Oracle card, activated first and then
## reaching into the "outside the game" zone — which nothing fills, so it
## replaced the draw with nothing at all.

## The question before anything is paid (ours: the 1997 game asked through
## its triggered-effects pause, which had no words of the card's own).
const USE_PROMPT := "Use Ring of Ma'rûf? Pay {5} and exile it to put any card of the 1997 game into your hand instead of this draw."
## `@RING_OF_MARUF`, Program/promptsX1.txt:353 — the original's own words.
const PICK_PROMPT := "Ring of Ma'ruf: Select target out of play card."
## The computer's pick when its library holds no card of the list (1997).
const FALLBACK := "City of Brass"
const TEXT := "If you would draw a card during your turn, you may instead pay {5}, tap and exile this artifact to put any card of the 1997 game into your hand."


func build() -> CardData:
	return CardData.new("Ring of Ma'rûf", "{5}", Mtg.CardType.ARTIFACT) \
		.replaces_draws(_wish, _offers) \
		.oracle(TEXT)


## The pure half (CR 616.1): may the Ring be used for this draw? Its
## controller's draw on their own turn — any draw, as in 1997, not only the
## draw step's — with the Ring untapped (and, should it have become a
## creature, free of summoning sickness) and {5} payable. Never while the
## opening hands are dealt.
static func _offers(game: MtgGame, source: CardInstance, pid: int,
		_ctx: Dictionary) -> bool:
	if pid != source.controller_id or game.active_player != pid:
		return false
	if game.turn_number < 1 or game.mulligan_open:
		return false
	if source.tapped or source.phased_out:
		return false
	if source.is_creature() and source.summoning_sick \
			and not source.has_keyword(Mtg.Keyword.HASTE):
		return false
	return game.can_afford_cost(pid, ManaCost.parse("{5}"))


## The replacement. True when the draw was replaced by the wish.
static func _wish(game: MtgGame, source: CardInstance, pid: int,
		ctx: Dictionary) -> bool:
	if not _offers(game, source, pid, ctx):
		return false
	if not game.agents[pid].choose_yes_no(game, pid, USE_PROMPT, true):
		return false
	if not game.try_pay(pid, ManaCost.parse("{5}")):
		return false
	game.tap_permanent(source)
	var names := CardRegistry.original_names()
	var picked := game.agents[pid].choose_option(game, pid, names, PICK_PROMPT,
		maxi(0, names.find(best_for(game, pid, names))))
	var card_name := names[picked] if picked >= 0 and picked < names.size() else FALLBACK
	game.put_new_card_into_hand(pid, card_name)
	game.log_line("%s uses Ring of Ma'rûf instead of drawing"
		% game.players[pid].player_name)
	game.exile_permanent(source)
	return true


## 1997's computer pick, the hint for every seat (our computer asks
## `engine/ai/wish_reads.gd` instead, and falls back on this): the best
## card of the list in [param pid]'s own library, else a City of Brass.
static func best_for(game: MtgGame, pid: int, names: Array[String]) -> String:
	var best := ""
	var best_value := -INF
	for inst in game.players[pid].library:
		var card_name := inst.data.card_name
		if not names.has(card_name):
			continue
		var value := Evaluator.card_value(inst.data)
		if value > best_value:
			best = card_name
			best_value = value
	return best if best != "" else FALLBACK
