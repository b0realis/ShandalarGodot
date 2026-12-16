extends RefCounted
## THE WISH (2026-12-09). Ring of Ma'rûf, the 1997 way, puts any card of the
## 1997 game into its controller's hand instead of a draw. The owner, on what
## the computer should take: *"ai should use it to pull a winning card for
## them at the time - fireball or a powerful Creature they can cast, or mox if
## mana is needed... a little ai decision engine should be here!"*
##
## The 1997 computer took a copy of the best card in its own library
## (`choose_best_card_from_library`, sota.c), else a City of Brass. Ours
## reads the moment and picks from the list the player picks from
## ([method CardRegistry.original_names]). The first rung that answers:
##
##  1. LETHAL: burn that kills them now. A spell aimed at a player (any
##     target, or a player), whose damage at its biggest X (Fireball,
##     Disintegrate, Drain Life) plus its life loss reaches their life, may
##     legally target them, does not kill us with its own recoil, and can be
##     paid with the mana left in time (an instant at any time, anything else
##     while a main phase of ours is still to come). The cheapest wins.
##  2. SURVIVE: their next swing ([method AiPlayer._next_swing]) kills us.
##     If their creatures outweigh ours, a sweeper. Otherwise, the cheapest
##     spell that can remove their biggest attacker (destroy, exile, or
##     enough damage) when the rest of the swing then leaves us alive.
##  3. MANA or 4. CREATURE, whichever is worth more. MANA: the mana source
##     that makes the best card in hand castable now — a Mox of the color it
##     lacks, a Sol Ring, a Black Lotus. It is read off the card's mana
##     abilities, never its name, and a creature (summoning sick) is never
##     one. CREATURE: the strongest creature castable now ([method
##     AiPlayer._card_value]), priced down when it has a drawback its size
##     does not show ([method drawback]: an upkeep trigger, as Lord of the
##     Pit's and Force of Nature's, or its own words — it does not untap,
##     cannot attack or block, sacrifices itself, hurts us), and never a
##     legend we already control.
##  5. LATER: nothing above can be cast this turn, or what can is worth
##     less than half of the strongest creature castable next turn on the
##     mana our table makes (plus a land in hand): that creature.
##  6. 1997's own pick (`RING.best_for`).
##
## THE QUESTION BEFORE IT, "Use Ring of Ma'rûf?" ([method use_now]), is
## asked with the Ring's {5} still unpaid, so every rung is read with that
## {5} spent. Yes when the wish wins or saves the game. Yes when it brings a
## card castable this turn worth at least what the {5} would keep in hand.
## Yes when the {5} would keep nothing in hand. Otherwise the Ring waits
## for a later draw (1997 always said yes; a Ring that eats the mana for
## the card in hand is worse than one used a turn later).
##
## Read-only: every reading is of the board as it stands. [method
## AiPlayer._next_swing] marks and unmakes the board itself. Nothing here
## is cached (Deck Lab games run on worker threads).

const RING := preload("res://cards/sets/arn/ring_of_ma_ruf.gd")

## The Ring's two questions, as the card asks them.
const USE_PROMPT: String = RING.USE_PROMPT
const PICK_PROMPT: String = RING.PICK_PROMPT
## What the Ring itself costs, spent before its pick.
const RING_COST := 5

## The rungs, in the order they are tried.
const LETHAL := "lethal"
const SURVIVE := "survive"
const MANA := "mana"
const CREATURE := "creature"
const LATER := "later"
const FALLBACK := "1997"
## The rungs whose card is cast this turn.
const NOW: Array[String] = [LETHAL, SURVIVE, MANA, CREATURE]

## A creature with an upkeep trigger is worth this share of its size: the
## base set's are nearly all prices (Lord of the Pit's 7 damage with no
## other creature, Force of Nature's {G}{G}{G}{G}, cumulative upkeep).
const UPKEEP_DRAWBACK := 0.4
## The words of a creature's own text that price it down as a wish
## ([method drawback]).
const DRAWBACK_WORDS: Array[String] = ["doesn't untap", "can't attack", "can't block",
	"defender", "upkeep", "sacrifice it", "sacrifice this creature", "damage to you"]
## A mana source that stays (a Mox, a Sol Ring) is worth a little more
## than one that is sacrificed (a Black Lotus)...
const STAYS := 0.5
## ...one whose color the card in hand asks for a little more again (Mox
## Ruby for a Shivan Dragon), and one with an upkeep price (Mana Crypt's
## coin) less.
const FITS := 0.25
const UPKEEP_PRICE := 1.0
## What castable now must be worth against the best creature castable next
## turn ([constant LATER]) to be taken instead.
const LATER_SHARE := 0.5


## The INDEX in [param options] of the card to wish for (the Ring's pick
## question), or -1 to leave the question to the hint.
static func answer(game: MtgGame, ai, options: Array[String]) -> int:
	var wish := pick(game, ai, options, 0)
	return options.find(String(wish.get("name", "")))


## "Use Ring of Ma'rûf?" — see the class doc.
static func use_now(game: MtgGame, ai) -> bool:
	var wish := pick(game, ai, CardRegistry.original_names(), RING_COST)
	var rung := String(wish.get("rung", ""))
	if rung == LETHAL or rung == SURVIVE:
		return true
	var kept := held_by_the_ring(game, ai)
	if rung == MANA or rung == CREATURE:
		return float(wish.get("value", 0.0)) >= kept
	return kept <= 0.0


## The worth of the best card in hand that could be cast this turn without
## paying the Ring's {5} but not after it: what using the Ring now costs.
## 0.0 when it keeps nothing in hand. A card held for a reaction
## ([method AiPlayer._is_reactive]) is not counted; it waits anyway.
static func held_by_the_ring(game: MtgGame, ai) -> float:
	var free := Reading.new(game, ai, 0)
	var paid := Reading.new(game, ai, RING_COST)
	var kept := 0.0
	for inst in game.players[ai.pid].hand:
		var data := inst.data
		if data.is_land() or ai._is_reactive(data):
			continue
		if free.castable(data) and not paid.castable(data):
			kept = maxf(kept, ai._card_value(data))
	return kept


## The wish for this moment, out of [param names], read with [param spent]
## mana already gone: `{name, rung, value}`, with `rung` one of the
## constants above.
static func pick(game: MtgGame, ai, names: Array[String],
		spent: int) -> Dictionary:
	var at := Reading.new(game, ai, spent)
	var lethal := _lethal(at, names)
	if lethal != "":
		return {"name": lethal, "rung": LETHAL, "value": INF}
	var survive := _survive(at, names)
	if survive != "":
		return {"name": survive, "rung": SURVIVE, "value": INF}
	var mana := _mana(at, names)
	var creature := _creature(at, names)
	var later := _later(at, names)
	var now := {}
	if not mana.is_empty() or not creature.is_empty():
		if float(mana.get("value", -INF)) > float(creature.get("value", -INF)):
			now = {"name": mana["name"], "rung": MANA, "value": mana["value"]}
		else:
			now = {"name": creature["name"], "rung": CREATURE, "value": creature["value"]}
	# A small body now does not beat a big one next turn (an Ornithopter
	# with the mana all spent, a Craw Wurm on the next turn's six lands).
	if not now.is_empty() and float(now["value"]) >= LATER_SHARE * float(later.get("value", 0.0)):
		return now
	if not later.is_empty():
		return {"name": later["name"], "rung": LATER, "value": later["value"]}
	return {"name": RING.best_for(game, ai.pid, names), "rung": FALLBACK, "value": 0.0}


# ------------------------------------------------------------------ rungs --

static func _lethal(at: Reading, names: Array[String]) -> String:
	var game := at.game
	var them := game.opponent_of(at.pid)
	var life := game.players[them].life
	var best := ""
	var best_cost := 1 << 30
	for card_name in names:
		var data := CardRegistry.get_card(card_name)
		if data == null or data.spell_effects.is_empty() or data.is_permanent_type():
			continue
		if not at.in_time(data) or data.cost.mana_value() > at.total:
			continue
		var intent := EffectIntent.read(data.spell_effects, card_name)
		if intent.target_spec == null or (intent.target_spec.kind != TargetSpec.Kind.ANY
				and intent.target_spec.kind != TargetSpec.Kind.PLAYER):
			continue
		if intent.self_damage >= game.players[at.pid].life:
			continue
		var x := 0
		if data.cost.has_x:
			x = at.max_x(data)
			if x <= 0:
				continue
		elif not at.castable(data):
			continue
		if intent.damage_at(x) + intent.life_loss < life:
			continue
		if not intent.target_spec.is_legal(game, TargetRef.player(them),
				at.probe(data), [], at.pid):
			continue
		if data.cost.mana_value() < best_cost:
			best = card_name
			best_cost = data.cost.mana_value()
	return best


static func _survive(at: Reading, names: Array[String]) -> String:
	var game := at.game
	var swing: Dictionary = at.ai._next_swing(game)
	var power := 0
	var biggest: CardInstance = null
	for id in swing:
		power += int(swing[id])
		var inst := game.find_instance(int(id))
		if inst != null and (biggest == null or int(swing[id]) > int(swing.get(biggest.id, 0))):
			biggest = inst
	if power < game.players[at.pid].life or biggest == null:
		return ""
	var ours := _creature_worth(game, at.ai, at.pid)
	var theirs := _creature_worth(game, at.ai, game.opponent_of(at.pid))
	var rest_kills := power - int(swing.get(biggest.id, 0)) >= game.players[at.pid].life
	var best := ""
	var best_cost := 1 << 30
	for card_name in names:
		var data := CardRegistry.get_card(card_name)
		if data == null or data.spell_effects.is_empty() or data.is_permanent_type():
			continue
		if data.cost.mana_value() >= best_cost or not at.castable(data):
			continue
		var intent := EffectIntent.read(data.spell_effects, card_name)
		var answers := false
		if intent.sweeper != null:
			answers = theirs > ours
		elif not rest_kills and intent.target_spec != null:
			var hits := intent.removes or (intent.damage > 0
				and intent.damage >= biggest.cur_toughness and not intent.damage_uses_x)
			if not hits and intent.damage_uses_x:
				hits = intent.damage_at(at.max_x(data)) >= biggest.cur_toughness
			answers = hits and intent.target_spec.is_legal(game, TargetRef.card(biggest),
				at.probe(data), [], at.pid)
		if answers:
			best = card_name
			best_cost = data.cost.mana_value()
	return best


static func _mana(at: Reading, names: Array[String]) -> Dictionary:
	var game := at.game
	var wanted: Array[CardData] = []
	for inst in game.players[at.pid].hand:
		var data := inst.data
		if data.is_land() or at.ai._is_reactive(data) or not at.in_time(data) \
				or at.castable(data):
			continue
		wanted.append(data)
	if wanted.is_empty():
		return {}
	var best := {}
	for card_name in names:
		var data := CardRegistry.get_card(card_name)
		if data == null or data.is_creature() or data.is_land():
			continue
		var rows := quick_mana(data)
		if rows.is_empty():
			continue
		var own := data.cost.mana_value() + game.spell_surcharge(at.pid, data)
		for row in rows:
			for card in wanted:
				var cost := reduced(card.cost, int(row[0]), int(row[1]))
				if not at.payable(cost, own + game.spell_surcharge(at.pid, card)):
					continue
				var value: float = at.ai._card_value(card) + (0.0 if bool(row[2]) else STAYS)
				if card.cost.colored.has(int(row[0])):
					value += FITS
				if _upkeep_trigger(data):
					value -= UPKEEP_PRICE
				if value > float(best.get("value", -INF)):
					best = {"name": card_name, "value": value}
	return best


static func _creature(at: Reading, names: Array[String]) -> Dictionary:
	var best := {}
	for card_name in names:
		var data := CardRegistry.get_card(card_name)
		if data == null or not data.is_creature() or _legend_kept(at, data) \
				or not at.castable(data):
			continue
		var value := worth(at.ai, data)
		if value > float(best.get("value", -INF)):
			best = {"name": card_name, "value": value}
	return best


static func _later(at: Reading, names: Array[String]) -> Dictionary:
	var game := at.game
	var mana := 0
	var colors := 0
	for inst in game.players[at.pid].battlefield:
		if inst.data.mana_abilities.is_empty():
			continue
		mana += made_amount(inst.data)
		colors |= made_colors(inst.data)
	for inst in game.players[at.pid].hand:
		if inst.is_land():
			mana += 1
			colors |= made_colors(inst.data)
			break
	var best := {}
	for card_name in names:
		var data := CardRegistry.get_card(card_name)
		if data == null or not data.is_creature() or _legend_kept(at, data):
			continue
		if data.cost.mana_value() > mana:
			continue
		var colored_ok := true
		for c in data.cost.colored:
			if int(c) != Mtg.ManaColor.C and (colors & int(c)) == 0:
				colored_ok = false
		if not colored_ok:
			continue
		var value := worth(at.ai, data)
		if value > float(best.get("value", -INF)):
			best = {"name": card_name, "value": value}
	return best


# ---------------------------------------------------------------- readings --

## A creature's worth as a wish: its size ([method AiPlayer._card_value]),
## priced down by a drawback ([method drawback], [constant UPKEEP_DRAWBACK]).
static func worth(ai, data: CardData) -> float:
	var value: float = ai._card_value(data)
	return value * UPKEEP_DRAWBACK if drawback(data) else value


## Does the creature carry a price its size does not show? An upkeep
## trigger, or its own words saying so ([constant DRAWBACK_WORDS]): the
## evaluator reads power, toughness and keywords only, and a pick out of
## nine hundred cards finds every body that is bigger than it plays — a
## 9/9 Colossus of Sardia that does not untap, a Sea Serpent that cannot
## attack, a Mold Demon that eats two Swamps or itself.
static func drawback(data: CardData) -> bool:
	if _upkeep_trigger(data):
		return true
	var words := data.oracle_text.to_lower()
	for phrase in DRAWBACK_WORDS:
		if words.contains(phrase):
			return true
	return words.contains("sacrifice " + data.card_name.to_lower())


## Does [param data] trigger at its controller's upkeep?
static func _upkeep_trigger(data: CardData) -> bool:
	for trig in data.triggered_abilities:
		if trig.event_type == Mtg.EventType.UPKEEP_START:
			return true
	return false


## What [param pid]'s creatures on the table are worth together.
static func _creature_worth(game: MtgGame, ai, pid: int) -> float:
	var total := 0.0
	for inst in game.players[pid].battlefield:
		if inst.is_creature():
			total += Evaluator.permanent_value(inst, ai.profile)
	return total


## A legend of this name already ours would be buried by the legend rule.
static func _legend_kept(at: Reading, data: CardData) -> bool:
	if (data.supertypes & Mtg.Supertype.LEGENDARY) == 0:
		return false
	for inst in at.game.players[at.pid].battlefield:
		if inst.data.card_name == data.card_name:
			return true
	return false


## The mana [param data] adds the turn it arrives, one row per way:
## `[color, amount, sacrificed]`. Only a plain tap ability with nothing
## else to pay (a Mox, Sol Ring, the five rows of a Black Lotus); a
## creature is never one (it arrives summoning sick).
static func quick_mana(data: CardData) -> Array:
	var rows: Array = []
	if data.is_creature():
		return rows
	for ab in data.mana_abilities:
		if not ab.taps_source or ab.cost != null or ab.life_cost > 0 \
				or ab.dynamic_amount.is_valid() or ab.dynamic_color.is_valid() \
				or ab.color_options.is_valid() or ab.counter_cost_kind != "" \
				or not ab.object_costs.is_empty() or ab.produces.size() != 1:
			continue
		rows.append([int(ab.produces[0][0]), int(ab.produces[0][1]), ab.sacrifice_source])
	return rows


## Every color [param data]'s mana abilities can make (a mask of
## Mtg.ManaColor flags; dynamic and chosen colors read as any).
static func made_colors(data: CardData) -> int:
	var mask := 0
	for ab in data.mana_abilities:
		if ab.dynamic_color.is_valid() or ab.color_options.is_valid():
			return Mtg.ManaColor.W | Mtg.ManaColor.U | Mtg.ManaColor.B \
				| Mtg.ManaColor.R | Mtg.ManaColor.G
		for pair in ab.produces:
			mask |= int(pair[0])
	return mask


## The most mana one activation of [param data]'s abilities makes (Sol
## Ring 2, a land 1).
static func made_amount(data: CardData) -> int:
	var most := 0
	for ab in data.mana_abilities:
		var made := 0
		for pair in ab.produces:
			made += int(pair[1])
		most = maxi(most, made)
	return maxi(most, 1)


## [param cost] with [param amount] mana of [param color] already paid:
## its pips of that color first, then its generic part.
static func reduced(cost: ManaCost, color: int, amount: int) -> ManaCost:
	var out := cost.minus_generic(0)
	var left := amount
	if color != Mtg.ManaColor.C and out.colored.has(color):
		var pips := int(out.colored[color])
		var used := mini(pips, left)
		if used >= pips:
			out.colored.erase(color)
		else:
			out.colored[color] = pips - used
		left -= used
	return out.minus_generic(left) if left > 0 else out


## One reading of this seat's mana and timing, with [member spent] mana
## already gone.
class Reading:
	var game: MtgGame
	var ai
	var pid: int
	var spent: int
	## The seat's untapped mana sources ([method ManaPlanner.sources]; a
	## charged battery priced with its counters, [member
	## AiProfile.counts_stored_mana]).
	var src: Array
	## Is a main phase of ours still to come this turn?
	var main_left: bool
	## The mana those sources make, less [member spent].
	var total: int

	func _init(p_game: MtgGame, p_ai, p_spent: int) -> void:
		game = p_game
		ai = p_ai
		pid = p_ai.pid
		spent = p_spent
		# A charged battery with its counters, as a spell's payment spends
		# them (AiProfile.counts_stored_mana, mana_stores.gd).
		src = p_ai.MANA_STORES.judged_rows(game, p_ai, ManaPlanner.sources(game, pid))
		main_left = game.active_player == pid \
			and Mtg.STEP_ORDER.find(game.current_step()) <= Mtg.STEP_ORDER.find(Mtg.Step.MAIN2)
		total = ManaPlanner.max_affordable_x(game, pid, ManaCost.parse("{X}"), spent, src)

	## Can [param data] be cast at this moment of the turn? An instant
	## always; anything else in a main phase still to come.
	func in_time(data: CardData) -> bool:
		return data.is_type(Mtg.CardType.INSTANT) or main_left

	## Can [param cost] be paid, plus [param extra] generic, out of what
	## is left?
	func payable(cost: ManaCost, extra: int) -> bool:
		if cost.mana_value() + extra > total:
			return false
		if cost.mana_value() + extra + spent <= 0:
			return true
		return not ManaPlanner.plan_from(src, cost, extra + spent).is_empty()

	## Can [param data] be cast now, at X = 0?
	func castable(data: CardData) -> bool:
		if data.is_land() or not in_time(data):
			return false
		return payable(data.cost, game.spell_surcharge(pid, data))

	## The biggest X [param data] can be cast with.
	func max_x(data: CardData) -> int:
		if data.cost.mana_value() > total:
			return 0
		return ManaPlanner.max_affordable_x(game, pid, data.cost,
			game.spell_surcharge(pid, data) + spent, src, data.x_color)

	## A card of [param data] that does not exist, to ask a target's
	## legality from (protection reads the source's colors).
	func probe(data: CardData) -> CardInstance:
		return CardInstance.new(data, -1, pid)
