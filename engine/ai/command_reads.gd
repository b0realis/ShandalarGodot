extends RefCounted
## THE PILOT IN COMMAND (0.70.17; Word of Command, [PlayerCommand]): "Look at
## target opponent's hand and choose a card from it. You control that player
## … The player plays that card if able." While such an object of the
## pilot's resolves, the questions of the commanded seat arrive at the
## pilot's own `answer_*` — and until this file they were answered by the
## hints, which are written FOR the seat asked: their Giant Growth went on
## their own creature. Nothing here names a card: the command is read off
## the resolving stack item, every card by its effects and a forecast.
##
##  * THE CARD ([method pick]): every card of the hand the pilot is looking
##    at is tried — each way it can be cast ([method PlayerCommand._x_values]:
##    their lands pay), at each thing it may name — as the forced play
##    itself, under the search journal, and counted as [SpellTiming] counts a
##    cast of the pilot's own. Their removal lands on their best creature,
##    their burn on their face or creature, their pump and their kind Aura
##    on ours; a permanent they wanted anyway is worth next to nothing, a
##    land less, a card that cannot be played nothing — and a play that
##    helps them is worth less than nothing.
##  * THE PLAY ([method option]): the row, the X, the targets and a division
##    the engine then asks of the commanded seat are answered from the plan
##    the card was chosen with.
##  * THE REST ([method card], [method yes_no], [method discard]): what the
##    forced spell asks while it resolves, and what its cost eats, is
##    answered AGAINST the commanded seat — the dearest thing is paid, the
##    worst is fetched, a "you may" that was worth taking is declined.
##
## FAIR PLAY: the hand is looked at by the card's own rule, at the moment it
## resolves. A play whose outcome hangs on chance or on a hidden zone
## ([method _blind]) is not forecast: the generator's state and a library's
## order stay unread. Before the cast, [method worth] reads only what the
## table knows: the size of the hand, the cards of it lying revealed, the
## lands open to pay.
##
## THE MOMENT (round 7): a forced play is forecast where it happens — on top
## of the stack as it stands, and through the declared combat once the
## blocks are known ([method _fight]): their Counterspell at their own
## spell, their Giant Growth on our blocked attacker. [method moment] sets
## what the revealed cards are worth NOW against what they are worth HELD —
## the stack resolved, their lands untapped, no combat: the quiet moment
## the command is otherwise kept for (their upkeep).
##
## Behind [member AiProfile.forecasts_tactics]; off, the hints as before.

## The pilot's meta that holds the plan between the card and its questions.
const PLAN := &"command_plan"
## A forecast that ends the game.
const GAME := 1000.0
## A permanent they would have cast anyway; a land they would have played.
const PERMANENT := 0.1
const LAND := 0.05
## The most things one card is tried on, and the most forecasts of one look.
const AIM_CAP := 6
const LOOK_CAP := 40

const _COLORS := [1, 2, 4, 8, 16, 32]
const _SELF := "res://engine/ai/command_reads.gd"


## Answers the questions of the forecast's commanded seat as the pilot
## would ([method card], [method yes_no], [method discard]).
class Hostile extends DecisionAgent:
	var victim := -1
	var profile: AiProfile = null

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		if pid == victim:
			var picked: Array = load(_SELF)._against_card(game, profile, victim, candidates,
				prompt, current_choice(), false)
			if not picked.is_empty():
				return picked[0]
		return super(game, pid, candidates, prompt)

	func answer_yes_no(game: MtgGame, pid: int, prompt: String, hint: bool) -> bool:
		if pid == victim and hint and not game.is_paying_cost():
			return false
		return super(game, pid, prompt, hint)

	func answer_discard(game: MtgGame, pid: int, count: int) -> Array[CardInstance]:
		if pid == victim:
			return load(_SELF)._against_discard(game, victim, count)
		return super(game, pid, count)


# ------------------------------------------------------------ the command --

## The command of [param pilot]'s that the object resolving now carries,
## {} for none (and with the gate off).
static func commanding(g: MtgGame, pilot) -> Dictionary:
	if g == null or g._resolving_item == null \
			or not g._resolving_item.cost_paid.has(PlayerCommand.KEY) \
			or not pilot.profile.forecasts_tactics:
		return {}
	var command := PlayerCommand.current(g)
	if command.is_empty() or int(command.get("by", -1)) != pilot.pid \
			or int(command.get("victim", -1)) == pilot.pid:
		return {}
	return command


## [method AiPlayer.answer_card]'s question, when it is the command's:
## [code][card][/code] (the card may be null: declined), [code][][/code]
## when the question is not the command's and the pilot answers as ever.
static func card(g: MtgGame, pilot, p_pid: int, candidates: Array[CardInstance],
		prompt: String, asked: PlayerChoice) -> Array:
	var command := commanding(g, pilot)
	if command.is_empty() or candidates.is_empty():
		return []
	var victim := int(command["victim"])
	var casting := bool(command.get("casting", false))
	if p_pid == pilot.pid:
		# The look itself: a card out of the hand of the commanded seat.
		if not casting or bool(command.get("playing", false)):
			return []
		for inst in candidates:
			if inst.zone != Mtg.Zone.HAND or inst.owner_id != victim:
				return []
		return [pick(g, pilot, victim, candidates)]
	if p_pid != victim:
		return []
	return _against_card(g, pilot.profile, victim, candidates, prompt, asked,
		bool(command.get("playing", false)))


## [method AiPlayer.answer_yes_no]'s: 0 or 1, -1 when the pilot answers as
## ever. A "you may" of the forced spell that was worth taking is declined;
## nothing is changed while the card is being cast (the cast stays legal).
static func yes_no(g: MtgGame, pilot, p_pid: int, hint: bool) -> int:
	var command := commanding(g, pilot)
	if command.is_empty() or p_pid != int(command["victim"]) \
			or bool(command.get("casting", false)) or g.is_paying_cost():
		return -1
	return 0 if hint else -1


## [method AiPlayer.answer_discard]'s: the cards, [] when the pilot answers
## as ever.
static func discard(g: MtgGame, pilot, p_pid: int, count: int) -> Array[CardInstance]:
	var none: Array[CardInstance] = []
	var command := commanding(g, pilot)
	if command.is_empty() or p_pid != int(command["victim"]):
		return none
	return _against_discard(g, p_pid, count)


## The dearest cards of the commanded seat's hand go.
static func _against_discard(g: MtgGame, victim: int, count: int) -> Array[CardInstance]:
	var hand: Array[CardInstance] = g.players[victim].hand.duplicate()
	var dear := {}
	for inst in hand:
		dear[inst.id] = Evaluator.card_value(inst.data)
	hand.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		if float(dear[a.id]) != float(dear[b.id]):
			return float(dear[a.id]) > float(dear[b.id])
		return a.id < b.id)
	var out: Array[CardInstance] = []
	for i in mini(count, hand.size()):
		out.append(hand[i])
	return out


## A card question of the commanded seat, answered against it: what the seat
## LOSES (a cost, a tribute, a choice against itself, a discard, a permanent
## of its own given up) is its dearest; what it GAINS (a card fetched, a
## thing of the pilot's it may take or break) is the least — and none at all
## where it may decline. [code][][/code] for a question left to the hint:
## the lands that pay for the forced cast.
static func _against_card(g: MtgGame, profile: AiProfile, victim: int,
		candidates: Array[CardInstance], prompt: String, asked: PlayerChoice,
		playing: bool) -> Array:
	if candidates.is_empty():
		return []
	var all_theirs := true
	var all_lands := true
	var in_hand := true
	for inst in candidates:
		var on_table := inst.zone == Mtg.Zone.BATTLEFIELD
		all_theirs = all_theirs and on_table and inst.controller_id == victim
		all_lands = all_lands and on_table and inst.is_land()
		in_hand = in_hand and inst.zone == Mtg.Zone.HAND and inst.owner_id == victim
	if playing and all_theirs and all_lands:
		return []   # which lands pay: the engine's own order
	var loss := all_theirs or (in_hand and prompt.to_lower().contains("discard"))
	if asked != null:
		loss = loss or asked.is_cost or asked.adverse
		if asked.copying or asked.in_order:
			return []
	if not loss and asked != null and asked.optional:
		return [null]
	var best: CardInstance = null
	var best_value := 0.0
	for inst in candidates:
		var value: float = Evaluator.permanent_value(inst, profile) \
			if inst.zone == Mtg.Zone.BATTLEFIELD else Evaluator.card_value(inst.data)
		if inst.zone == Mtg.Zone.BATTLEFIELD and inst.is_land():
			value = 1.0
		if best == null or (value > best_value if loss else value < best_value):
			best = inst
			best_value = value
	return [best]


# --------------------------------------------------------------- the card --

## The card of [param candidates] — the commanded hand — whose forced play
## leaves the pilot best off, and the plan of that play (kept on the pilot
## for [method option]). The first candidate when nothing is worth more.
static func pick(g: MtgGame, pilot, victim: int, candidates: Array[CardInstance]) -> CardInstance:
	var budget := [LOOK_CAP]
	var best := {}
	var base := 0.0
	var fight := _fight(g)
	if not g.stack.is_empty() or fight:
		var alone := _try(g, pilot, victim, null, 0, 0, [], fight)
		base = float(alone.get("value", 0.0))
	for inst in candidates:
		var plan := plan_for(g, pilot, victim, inst, budget, base, fight)
		if best.is_empty() or float(plan["value"]) > float(best["value"]):
			best = plan
	pilot.set_meta(PLAN, best)
	return g.find_instance(int(best["card"]))


## The best forced play of [param inst] and what it is worth to the pilot:
## card (id), mode, x, targets (as the engine will ask for them), specs (one
## per target: which of the row's aimed effects asked for it, -1 an Aura's
## own), rows, value. A card that cannot be played is worth nothing.
## [param base] is what the stack under the play leaves by itself (and the
## declared combat, with [param fight]).
static func plan_for(g: MtgGame, pilot, victim: int, inst: CardInstance,
		budget: Array = [LOOK_CAP], base := 0.0, fight := false) -> Dictionary:
	var plan := {"card": inst.id, "name": inst.data.card_name, "victim": victim,
		"mode": 0, "x": 0, "targets": [], "specs": [], "rows": [],
		"value": 0.0, "asked": 0, "shared": 0}
	if inst.is_land():
		if g.active_player == victim and g.land_drop_available(victim):
			plan["value"] = LAND
		return plan
	# The rows and the X of each that can be announced and paid: read as
	# the engine reads them, the commanded seat holding priority.
	var open: Dictionary = PlayerCommand._as_player(g, victim, inst, func() -> Dictionary:
		var rows := {}
		for mode in maxi(1, g.payment_rows(victim, inst).size()):
			var values := PlayerCommand._x_values(g, victim, inst, mode)
			if not values.is_empty():
				rows[mode] = values
		return rows)
	if open.is_empty():
		return plan
	plan["rows"] = open.keys()
	plan["mode"] = int(plan["rows"][0])
	var blind := _blind(inst.data)
	var found := false
	for mode in open:
		var values: Array = open[mode]
		var sizes: Array = [int(values[-1])]
		if values.size() > 1:
			sizes.append(int(values[0]))
		for x in sizes:
			for aim in _aims(g, pilot, victim, inst, int(mode), x):
				var value: float = 0.5 * float(pilot.profile.w_hand)
				if not blind and int(budget[0]) > 0:
					budget[0] = int(budget[0]) - 1
					var seen := _try(g, pilot, victim, inst, int(mode), x, aim["targets"], fight)
					if seen.is_empty():
						continue
					value = float(seen["value"]) - base
				elif found:
					continue   # unread: the first aim stands
				if not found or value > float(plan["value"]):
					found = true
					plan["mode"] = int(mode)
					plan["x"] = x
					plan["targets"] = aim["targets"]
					plan["specs"] = aim["specs"]
					plan["value"] = value
	return plan


## Are the blocks of a combat known — the moment a forced pump, shrink or
## kill lands in a fight whose end the table can read?
static func _fight(g: MtgGame) -> bool:
	if g.current_step() != Mtg.Step.DECLARE_BLOCKERS or g.awaiting_blockers \
			or g.combat_damage_prevented:
		return false
	for id in g.combat.attackers:
		var body := g.find_instance(id)
		if body != null and body.zone == Mtg.Zone.BATTLEFIELD:
			return true
	return false


## A play the pilot may not forecast: its outcome is chance's, or a hidden
## zone's to tell.
static func _blind(data: CardData) -> bool:
	var text := data.oracle_text.to_lower()
	for word in ["random", "flip", "coin", "reveal", "look at", "top card", "top of",
			"search", "shuffle", "subgame", "ante"]:
		if text.contains(word):
			return true
	return false


## Which side [param ref] is on: a seat, -1 for nobody's.
static func _side(g: MtgGame, ref: TargetRef) -> int:
	if ref.is_player:
		return ref.player_id
	if ref.is_damage or ref.is_ability:
		return -1
	var inst := g.find_instance(ref.instance_id)
	if inst == null:
		return -1
	if inst.zone == Mtg.Zone.STACK:
		var item := g.find_stack_item(inst)
		return item.controller if item != null else inst.owner_id
	return inst.controller_id if inst.zone == Mtg.Zone.BATTLEFIELD else inst.owner_id


## How much the pilot wants [param ref] named by an effect that is
## [param harmful] or kind: harm on the commanded seat's dearest, a gift on
## the pilot's own.
static func _wanted(g: MtgGame, pilot, victim: int, ref: TargetRef, harmful: bool) -> float:
	var side := _side(g, ref)
	var size := 3.0
	if not ref.is_player and not ref.is_damage and not ref.is_ability:
		var inst := g.find_instance(ref.instance_id)
		if inst != null and inst.zone == Mtg.Zone.BATTLEFIELD:
			size = 1.0 + float(Evaluator.permanent_value(inst, pilot.profile))
	if side < 0:
		return 0.0
	return size if (side == victim) == harmful else -size


static func _by_want(g: MtgGame, pilot, victim: int, refs: Array, harmful: bool) -> Array:
	var want := {}
	var order := {}
	for i in refs.size():
		want[refs[i]] = _wanted(g, pilot, victim, refs[i], harmful)
		order[refs[i]] = i
	var out := refs.duplicate()
	out.sort_custom(func(a: TargetRef, b: TargetRef) -> bool:
		if float(want[a]) != float(want[b]):
			return float(want[a]) > float(want[b])
		return int(order[a]) < int(order[b]))
	return out


## The ways row [param mode] may be aimed at [param x], the likeliest
## first: {targets, specs}. A spell that names one thing is offered on each
## of the [constant AIM_CAP] the pilot wants most; one that names more gets
## the one line it wants most (the fewest targets its text allows, a
## division all on the first).
static func _aims(g: MtgGame, pilot, victim: int, inst: CardInstance, mode: int,
		x: int) -> Array:
	var data: CardData = inst.data
	if data.is_aura():
		var hostile: bool = pilot._is_harmful(inst, null)
		var out: Array = []
		for ref in _by_want(g, pilot, victim,
				g.legal_targets_at(data.aura_target, inst, x), hostile):
			if out.size() < AIM_CAP:
				out.append({"targets": [ref], "specs": [-1]})
		return out
	var effects: Array = []
	for e: EffectBase in PlayerCommand._targeting(g, victim, inst, mode):
		if e.target_spec.is_supplied_by_caster():
			effects.append(e)
	if effects.is_empty():
		return [{"targets": [], "specs": []}]
	if effects.size() == 1:
		var only: EffectBase = effects[0]
		var span: Vector2i = only.target_range(x)
		if not only.is_divided() and not only.target_count_is_x \
				and not only.target_count_fn.is_valid() and span == Vector2i(1, 1):
			var each: Array = []
			for ref in _by_want(g, pilot, victim,
					g.legal_targets_at(only.target_spec, inst, x, []),
					pilot._is_harmful(inst, only)):
				if each.size() < AIM_CAP:
					each.append({"targets": [ref], "specs": [0]})
			return each
	var chosen: Array = []
	var specs: Array = []
	for slot in effects.size():
		var e: EffectBase = effects[slot]
		var spec: TargetSpec = e.target_spec
		var span: Vector2i = e.target_range(x)
		if e.target_count_fn.is_valid():
			span = e.target_range_at(g, inst, x, chosen.duplicate())
		var total: int = e.divided_amount_at(g, inst, x) if e.is_divided() else 0
		var count := maxi(span.x, 1)
		if e.target_count_is_x:
			count = x
		if span.y >= 0:
			count = mini(count, span.y)
		if e.is_divided():
			count = mini(count, total)
		var harmful: bool = pilot._is_harmful(inst, e)
		var group: Array = []
		while group.size() < count:
			var legal: Array = []
			for ref: TargetRef in g.legal_targets_at(spec, inst, x,
					chosen + group if spec.compare_within_group else chosen):
				var taken := false
				for had: TargetRef in group:
					taken = taken or had.same_object(ref)
				if not taken:
					legal.append(ref)
			if legal.is_empty():
				break
			var ranked := _by_want(g, pilot, victim, legal, harmful)
			# Past what its text demands, only where the pilot wants it.
			if group.size() >= span.x and not e.target_count_is_x \
					and _wanted(g, pilot, victim, ranked[0], harmful) <= 0.0:
				break
			group.append(ranked[0])
		if group.size() < span.x and not e.target_count_is_x:
			return []
		if e.is_divided() and group.size() > 1:
			for i in group.size():
				var share: int = total - (group.size() - 1) if i == 0 else 1
				group[i] = (group[i] as TargetRef).with_amount(share)
		for ref in group:
			chosen.append(ref)
			specs.append(slot)
	return [{"targets": chosen, "specs": specs}]


## The forced play itself — [param inst] cast by the commanded seat at
## [param targets], resolved with the pilot answering for that seat, and the
## stack under it resolved too — under the search journal, everything put
## back: {value}, or {} when the engine refuses the cast or it does not
## finish ([param inst] null: the stack alone, with no play). The card they spent is their loss; a permanent that stays is what
## they wanted (its own worth is not counted against the pilot), an Aura is
## counted by whose permanent it sits on. With [param fight] the declared
## combat is dealt after it and counted too.
static func _try(g: MtgGame, pilot, victim: int, inst: CardInstance, mode: int, x: int,
		targets: Array, fight := false) -> Dictionary:
	var timing = pilot.SPELL_TIMING
	var by: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	g._rec(g, &"_resolution_sba_hold")
	g._resolution_sba_hold = 0
	var answers := Hostile.new()
	answers.victim = victim
	answers.profile = pilot.profile
	var seats: Array[DecisionAgent] = [DecisionAgent.new(), DecisionAgent.new()]
	seats[by] = answers
	g.agents = seats
	var before: Dictionary = timing._census(g, pilot)
	for color in _COLORS:
		g.players[victim].mana_pool.add(color, 60)
	var result := {}
	var cast := true
	if inst != null:
		cast = PlayerCommand._as_player(g, victim, inst, func() -> bool:
			return g.cast_spell(victim, inst, targets, x, mode) == "") \
			and inst.zone == Mtg.Zone.STACK
	if cast:
		var made: StackItem = null
		if inst != null:
			made = g.find_stack_item(inst)
		if made != null:
			g._rec(made, &"cost_paid")
			made.cost_paid[PlayerCommand.KEY] = {"victim": victim, "by": by}
		var guard := 0
		var stuck := false
		while not g.stack.is_empty() and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and (g.game_over or g.stack.is_empty()):
			var combat := {}
			if fight and not g.game_over:
				combat = g.forecast_damage(true)
			var seen: Dictionary = timing._measure(g, pilot, before, combat)
			var value := float(seen["swing"])
			if inst != null and inst.zone == Mtg.Zone.BATTLEFIELD and inst.controller_id == victim \
					and (combat.is_empty() or combat["alive"].has(inst.id)):
				var body: float = timing._worth(inst, pilot)
				if inst.data.is_aura():
					var host := g.find_instance(inst.attached_to)
					var kind: bool = not pilot._is_harmful(inst, null)
					var ours: bool = host != null and host.controller_id == by
					var dear: float = Evaluator.card_value(inst.data)
					value += body + (dear if kind == ours else -dear)
				else:
					value += body - float(pilot.profile.w_hand) + PERMANENT
			if int(seen["end"]) > 0:
				value = GAME
			elif int(seen["end"]) < 0:
				value = -GAME
			result = {"value": value}
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return result


# --------------------------------------------------------------- the play --

## [method AiPlayer.answer_option]'s question, when it is one of the forced
## cast's ([method PlayerCommand._cast]: the row, the X, a target, a share)
## and the plan answers it: the index, -1 when the pilot answers as ever.
static func option(g: MtgGame, pilot, p_pid: int, prompt: String, options: Array[String]) -> int:
	var command := commanding(g, pilot)
	if command.is_empty() or not bool(command.get("playing", false)) \
			or p_pid != int(command["victim"]) or not pilot.has_meta(PLAN):
		return -1
	var plan: Dictionary = pilot.get_meta(PLAN)
	var title := String(plan.get("name", ""))
	if int(plan.get("victim", -1)) != p_pid or title == "" \
			or not prompt.begins_with(title + ": "):
		return -1
	var ask := prompt.substr(title.length() + 2)
	if ask == "choose how it is cast.":
		var rows: Array = plan["rows"]
		return rows.find(int(plan["mode"])) if rows.size() == options.size() else -1
	if ask == "choose X.":
		return options.find(str(int(plan["x"])))
	var targets: Array = plan["targets"]
	if ask == "choose a target.":
		var at := int(plan["asked"])
		plan["asked"] = at + 1
		if at >= targets.size():
			return options.size() - 1 if options[-1] == "No more targets" else -1
		return _option_of(g, p_pid, plan, at, options)
	if ask.begins_with("how much for "):
		var at := int(plan["shared"])
		plan["shared"] = at + 1
		if at >= targets.size():
			return -1
		return options.find(str(int((targets[at] as TargetRef).amount)))
	return -1


## The option that is target [param at] of the plan: by the engine's own
## labels of that slot's legal list, else by the target's own label.
static func _option_of(g: MtgGame, victim: int, plan: Dictionary, at: int,
		options: Array[String]) -> int:
	var ref: TargetRef = plan["targets"][at]
	var inst := g.find_instance(int(plan["card"]))
	var spec: TargetSpec = null
	if inst != null and at < (plan["specs"] as Array).size():
		var slot := int(plan["specs"][at])
		if slot < 0:
			spec = inst.data.aura_target
		else:
			var aimed: Array = []
			for e: EffectBase in PlayerCommand._targeting(g, victim, inst, int(plan["mode"])):
				if e.target_spec.is_supplied_by_caster():
					aimed.append(e)
			if slot < aimed.size():
				spec = (aimed[slot] as EffectBase).target_spec
	if inst != null and spec != null:
		var legal: Array = PlayerCommand._order_refs(g, victim,
			g.legal_targets_at(spec, inst, int(plan["x"]), []))
		var labels := PlayerCommand._labels(g, legal)
		for i in legal.size():
			if (legal[i] as TargetRef).same_object(ref):
				var exact := options.find(labels[i])
				if exact >= 0:
					return exact
	var plain := PlayerCommand._labels(g, [ref])[0]
	for i in options.size():
		if options[i] == plain or options[i].begins_with(plain + " #"):
			return i
	return -1


# ----------------------------------------------------- before it is cast --

## What the table knows of the hand [param inst] would look at: the best
## forced play among the cards of it lying revealed ([code]known[/code],
## [code]best[/code]), the cards unseen ([code]unseen[/code]), and the mana
## its owner could pay with — lands untapped and mana floating
## ([code]open[/code]) out of all their lands ([code]lands[/code]).
static func worth(g: MtgGame, pilot) -> Dictionary:
	var victim: int = g.opponent_of(pilot.pid)
	var them: MtgPlayer = g.players[victim]
	var open: int = them.mana_pool.total()
	var lands := 0
	for perm in them.battlefield:
		if perm.is_land() and not perm.phased_out and not perm.cur_mana_abilities.is_empty():
			lands += 1
			if not perm.tapped:
				open += 1
	var known := 0
	var best := 0.0
	var budget := [LOOK_CAP / 2]
	var fight := _fight(g)
	var base := 0.0
	for inst in them.hand:
		if not (them.hand_revealed or inst.revealed_in_hand):
			continue
		if known == 0 and (not g.stack.is_empty() or fight):
			base = float(_try(g, pilot, victim, null, 0, 0, [], fight).get("value", 0.0))
		known += 1
		best = maxf(best, float(plan_for(g, pilot, victim, inst, budget, base, fight)["value"]))
	return {"known": known, "unseen": them.hand.size() - known, "best": best,
		"open": open, "lands": lands}


## THE MOMENT, by what the table knows: the best forced play among the
## cards of their hand lying revealed NOW ([code]now[/code]: on top of the
## stack, through the declared combat) and HELD ([code]held[/code]: the
## stack resolved, their lands untapped, no combat — the quiet moment the
## command is otherwise kept for); each at least a card's price by how many
## cards are unseen and how much mana could pay for one (their open mana
## now, all their lands held). [code]known[/code]: how many are revealed.
## Nothing is read while none is ([code]known[/code] 0).
static func moment(g: MtgGame, pilot) -> Dictionary:
	var victim: int = g.opponent_of(pilot.pid)
	var them: MtgPlayer = g.players[victim]
	var shown: Array[CardInstance] = []
	for inst in them.hand:
		if them.hand_revealed or inst.revealed_in_hand:
			shown.append(inst)
	if shown.is_empty():
		return {"known": 0, "now": 0.0, "held": 0.0}
	var seen := worth(g, pilot)
	var card := float(pilot.profile.w_hand)
	var unseen := float(seen["unseen"])
	var now := maxf(float(seen["best"]),
		card * minf(1.0, unseen / 2.0) * minf(1.0, 0.5 + float(seen["open"]) / 4.0))
	var held := card * minf(1.0, unseen / 2.0) * minf(1.0, 0.5 + float(seen["lands"]) / 4.0)
	# The quiet moment, under the journal: the stack resolved by nobody's
	# choice, their lands untapped, and each revealed card forced there.
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	g.agents = [DecisionAgent.new(), DecisionAgent.new()]
	var guard := 0
	var settled := true
	while not g.stack.is_empty() and not g.game_over and guard < 60:
		if g.pass_priority(g.priority_player) != "":
			settled = false
			break
		guard += 1
	if settled and not g.game_over and g.stack.is_empty():
		for perm in them.battlefield:
			if perm.is_land() and perm.tapped:
				g._rec(perm, &"tapped")
				perm.tapped = false
		var budget := [LOOK_CAP / 2]
		for inst in shown:
			if inst.zone == Mtg.Zone.HAND:
				held = maxf(held, float(plan_for(g, pilot, victim, inst, budget)["value"]))
	else:
		held = INF   # a stack the table cannot settle: nothing is read now
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return {"known": shown.size(), "now": now, "held": held}
