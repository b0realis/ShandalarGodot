extends RefCounted
## AN OPPONENT'S MODE (round 6, 2026-11-28) — "An opponent chooses one —"
## ([member CardData.opponent_modes]: Misfortune, Library of Lat-Nam, Fatal
## Lore). The mode is the OTHER seat's, chosen as the spell is cast, so
##  * the computer as the OPPONENT answers with the mode that leaves it
##    better off ([method choice]) — the card's own hint only where this
##    cannot read the card;
##  * the computer as the CASTER prices the card by the mode that leaves it
##    WORSE off ([method worth]): that is the one it will be given. A card
##    whose worse mode gains it nothing is not cast ([method refusal]).
##
## THE READING is no list of cards: each mode is RESOLVED under the search
## journal ([method outcomes]) — the card's own printed effects, with a
## stand-in at each seat that answers the mode's question with the mode
## being tried, picks the dearest of the other side's permanents where the
## effect lets the caster pick, and takes the first card of a search — and
## the table is counted before and after in the Evaluator's own units
## ([method Evaluator.position_score]: life, permanents, the SIZES of the
## hands, lands). On top of the count:
##   a searched card   is the best card of a library, not one more card:
##                     [constant SEARCH_EDGE] cards on top of the one, and
##                     [constant DANGER_EDGE] times that while the pilot is
##                     in danger ([method AiPlayer._in_danger]);
##   a draw to come    (a delayed trigger the mode schedules, "draw three
##                     cards at the beginning of the next turn's upkeep")
##                     is counted now, a little short ([constant LATER]);
##   a library         that a mode's draws empty is the game.
## Everything is put back, the random stream included.
##
## FAIR PLAY: only counts are read — which cards a draw or a search moved
## never enters the number. The card being cast is announced.
##
## Behind [member AiProfile.forecasts_tactics]; the gate off is the card's
## own hint and its printed worth, as before.

## What a searched card is worth over a drawn one, in cards.
const SEARCH_EDGE := 1.0
## How much more a searched card is worth while the pilot is in danger.
const DANGER_EDGE := 2.0
## A card drawn at the next upkeep against a card drawn now.
const LATER := 0.9
## The game, in the count's units.
const END := 100000.0


## The stand-in seats of the forecast: nobody at the table is asked.
class Seat extends DecisionAgent:
	var modes: Array = []
	var mode := 0
	var caster := 0
	var profile: AiProfile = null
	var searched := 0

	func answer_option(_game: MtgGame, _pid: int, _prompt: String,
			options: Array[String], hint: int) -> int:
		if options.size() == modes.size():
			var same := true
			for n in modes.size():
				if String(options[n]) != String(modes[n]):
					same = false
					break
			if same:
				return mode
		return hint

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		if candidates.is_empty():
			return null
		var first: CardInstance = candidates[0]
		if first.zone == Mtg.Zone.LIBRARY:
			if pid == caster:
				searched += 1
			return first
		if first.zone == Mtg.Zone.BATTLEFIELD and first.controller_id != pid:
			var best: CardInstance = null
			var worth := -INF
			for card in candidates:
				var value := Evaluator.permanent_value(card, profile)
				if value > worth:
					best = card
					worth = value
			return best
		return super(game, pid, candidates, prompt)


## The card of [param card_name] that [param caster] is casting, or has on
## the stack: announced, so public.
static func announced(g: MtgGame, caster: int, card_name: String) -> CardInstance:
	for item in g.stack:
		if item.card != null and item.kind == Mtg.StackKind.SPELL \
				and item.controller == caster and item.card.data.card_name == card_name:
			return item.card
	for card in g.players[caster].hand:
		if card.data.card_name == card_name:
			return card
	return null


## What each mode of [param source], cast by [param caster], leaves the
## pilot with — one number a mode, in the pilot's favour — or [] for a card
## this cannot read (no modes of an opponent's, an effect with a target of
## its own, a mode already chosen).
static func outcomes(g: MtgGame, pilot, source: CardInstance, caster: int) -> Array:
	if source == null:
		return []
	var data: CardData = source.data
	if data.opponent_modes.size() < 2 or data.spell_effects.is_empty() \
			or int(g.cost_paid("_opponent_mode", -1)) >= 0:
		return []
	for effect in data.spell_effects:
		if effect.target_spec != null:
			return []
	var out: Array = []
	for mode in data.opponent_modes.size():
		out.append(_outcome(g, pilot, source, caster, mode))
	return out


static func _outcome(g: MtgGame, pilot, source: CardInstance, caster: int, mode: int) -> float:
	var us: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	var seats: Array[DecisionAgent] = []
	for _seat in g.players.size():
		var seat := Seat.new()
		seat.modes = Array(source.data.opponent_modes)
		seat.mode = mode
		seat.caster = caster
		seat.profile = pilot.profile
		seats.append(seat)
	g.agents = seats
	var before := Evaluator.position_score(g, us, pilot.profile)
	var pending := g.delayed_triggers.size()
	for effect in source.data.spell_effects:
		effect.resolve(g, source, caster, null, 0)
		if g.game_over:
			break
	if not g.game_over:
		g.check_state_based_actions()
	var card: float = pilot.profile.w_hand
	var out := 0.0
	var searched := 0
	if g.game_over:
		out = 0.0 if g.winner < 0 else (END if g.winner == us else -END)
	else:
		out = Evaluator.position_score(g, us, pilot.profile) - before
		searched = (seats[caster] as Seat).searched
		for index in range(pending, g.delayed_triggers.size()):
			var entry: Dictionary = g.delayed_triggers[index]
			var draws := _draws_of(entry)
			if draws <= 0:
				continue
			var who := int((entry.get("memory", {}) as Dictionary).get("recipient",
				entry.get("controller", caster)))
			var theirs := 1.0 if who == us else -1.0
			if draws >= g.players[who].library.size():
				out -= theirs * END   # the draws empty the library
			else:
				out += theirs * float(draws) * card * LATER
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	if searched > 0:
		# With our back to the wall the card they would find is the one
		# that ends it, and the card we would find the one that saves us.
		var edge := SEARCH_EDGE * (DANGER_EDGE if pilot._in_danger(g) else 1.0)
		out += (1.0 if caster == us else -1.0) * float(searched) * edge * card
	return out


static var _draw_line: RegEx = null
static var _lock := Mutex.new()


## The cards a delayed trigger says it will draw ("draw 3 card(s) at …",
## "draw three cards"); 0 for any other line.
static func _draws_of(entry: Dictionary) -> int:
	var line := String(entry.get("desc", "")).to_lower()
	if not line.contains("draw"):
		return 0
	_lock.lock()
	if _draw_line == null:
		_draw_line = RegEx.create_from_string("draws? (a|two|three|four|\\d+) card")
	var found := _draw_line.search(line)
	_lock.unlock()
	if found == null:
		return 0
	var word := found.get_string(1)
	match word:
		"a": return 1
		"two": return 2
		"three": return 3
		"four": return 4
	return int(word)


## The mode the pilot gives [param caster]'s spell [param source]: the one
## that leaves the pilot best off, the lower index on a tie with
## [param hint] kept when it is among the best. -1 for a card this cannot
## read.
static func choice(g: MtgGame, pilot, source: CardInstance, caster: int, hint: int) -> int:
	var counted := outcomes(g, pilot, source, caster)
	if counted.is_empty():
		return -1
	var best := 0
	for mode in counted.size():
		if float(counted[mode]) > float(counted[best]):
			best = mode
	if hint >= 0 and hint < counted.size() and float(counted[hint]) >= float(counted[best]):
		return hint
	return best


## What casting [param inst] leaves the pilot with once the opponent has
## chosen: the worse of its modes. NAN for a card with no opponent's mode,
## or one this cannot read.
static func worth(g: MtgGame, pilot, inst: CardInstance) -> float:
	if inst.data.opponent_modes.is_empty():
		return NAN
	var counted := outcomes(g, pilot, inst, pilot.pid)
	if counted.is_empty():
		return NAN
	var worst := INF
	for value in counted:
		worst = minf(worst, float(value))
	return worst
