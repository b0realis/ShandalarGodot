class_name PlayerCommand
extends RefCounted
## CONTROLLING ANOTHER PLAYER (Word of Command, CR 720): while one stack
## object resolves, the decisions of one seat are made by the other.
##
## THE STATE is one key on the resolving [StackItem], nothing on the game:
## `cost_paid["_command"] = {"victim": seat, "by": seat}` (plus `"casting"`
## on Word of Command's own item, for the length of its resolution). It is
## put on the spell the controlled player was made to cast and stays there
## for that spell's life on the stack, so "you control the player while that
## spell is resolving" needs no clean-up: the command is read off
## `MtgGame._resolving_item` and ends with the resolution. A stack item is
## rewound by [GameSnapshot] and journaled like any other, so the pre-flight
## probe and a search node undo it with everything else.
##
## THE REDIRECT is in one place, the [DecisionAgent] funnel: every
## `choose_*` first asks [method boss], and a commanded seat's question is
## handed — with the seat's own pid, so the card asking reads the same
## hand, library and board as ever — to the controller's agent. The filed
## [PlayerChoice] is then re-stamped with the CONTROLLER's seat
## ([method restamp]): everything that decides who is asked (the pre-flight
## hold, [method MtgGame.answer_choice], the duel screen, a network table's
## referee) reads `PlayerChoice.pid` and so asks the controller, unchanged.
##
## THE FORCED PLAY is [method run]. Rulings: a spell cast while another
## resolves ignores the timing of its card type (CR 608.2g) and nothing
## else; a land is played only in the controlled player's own turn with a
## land drop left (CR 305.2, 305.3); the only mana abilities activated are
## those of lands the controlled player controls, each land and what it is
## tapped for named by the controller ([method _tap_lands]; the planner's
## plan for the cost is the default) until the cost is covered — what such
## a tap makes beyond the cost (a Mana Flare's share) is not kept, mana
## that was floating before is.

const KEY := "_command"

const OBJECT_COSTS := preload("res://engine/additional_object_costs.gd")

## The longest list of X values offered.
const MAX_X := 99

## The most taps one forced cast is asked for.
const MAX_TAPS := 64


## The command the object resolving right now carries, {} for none — and
## {} during the state-based sweep after it ([member MtgGame._sweeping]):
## the sweep comes once the spell has finished resolving (CR 704.3), so
## the legend rule's and a regeneration shield's questions are the
## permanent's own controller's again (campaign 2026-12-01).
static func current(game: MtgGame) -> Dictionary:
	if game == null or game._resolving_item == null or game._sweeping > 0:
		return {}
	var found: Variant = game._resolving_item.cost_paid.get(KEY)
	if not (found is Dictionary):
		return {}
	var item: StackItem = game._resolving_item
	var command: Dictionary = found
	# The record a COPY of the forced spell inherits (CR 707.10) is no
	# command: its controller cast nothing under anyone's control.
	if not bool(command.get("casting", false)) and (item.card == null
			or item.card.is_copy or item.controller != int(command.get("victim", -1))):
		return {}
	return command


## The seat that answers [param pid]'s questions right now: [param pid]
## itself, except while an object that commands it resolves.
static func decision_seat(game: MtgGame, pid: int) -> int:
	var command := current(game)
	if command.is_empty() or int(command.get("victim", -1)) != pid:
		return pid
	var by := int(command.get("by", pid))
	if by < 0 or by >= game.agents.size() or game.agents[by] == null:
		return pid
	return by


## The agent that answers [param pid]'s question in [param asker]'s place,
## or null when [param asker] answers it itself (the funnel's one question).
static func boss(game: MtgGame, pid: int, asker: DecisionAgent) -> DecisionAgent:
	if game == null or game._resolving_item == null:
		return null
	var seat := decision_seat(game, pid)
	if seat == pid:
		return null
	var agent: DecisionAgent = game.agents[seat]
	return null if agent == asker else agent


## A question about to be filed: one a controller answered is the
## CONTROLLER's question, and every question of the forced play itself is a
## question of Word of Command's resolution (so a cost the controlled
## player pays is held open by the pre-flight like any other).
static func restamp(game: MtgGame, choice: PlayerChoice) -> void:
	var command := current(game)
	if command.is_empty():
		return
	if bool(command.get("casting", false)):
		choice.is_cost = false
	choice.pid = decision_seat(game, choice.pid)


## Is Word of Command's own resolution making its player play a card right
## now? [method MtgGame.play_land] reads it: such a land is played with a
## spell resolving.
static func playing(game: MtgGame) -> bool:
	return bool(current(game).get("playing", false))


# ------------------------------------------------------------ the forced play --

## Word of Command resolving: [param by] looks at [param victim]'s hand,
## chooses a card, and [param victim] plays it if able, every decision
## [param by]'s.
static func run(game: MtgGame, by: int, victim: int) -> void:
	var them := game.players[victim].player_name
	var you := game.players[by].player_name
	var hand: Array[CardInstance] = game.players[victim].hand.duplicate()
	game.log_line("%s looks at %s's hand" % [you, them])
	if hand.is_empty():
		return
	var names: Array = []
	for inst in hand:
		names.append(inst.data.card_name)
	game.reveal_information(by, "%s's hand" % them, names)
	var item: StackItem = game._resolving_item
	var stamped := item != null and not item.cost_paid.has(KEY)
	if stamped:
		game._rec(item, &"cost_paid")
		item.cost_paid[KEY] = {"victim": victim, "by": by, "casting": true}
	# Best first for a seat that takes the first: a spell with a target the
	# controller will aim, any other instant or sorcery, a permanent, and
	# last what cannot be played at all.
	var ranked: Array[CardInstance] = hand.duplicate()
	var rank := {}
	for inst in hand:
		rank[inst.id] = _rank(game, victim, inst)
	ranked.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		if int(rank[a.id]) != int(rank[b.id]):
			return int(rank[a.id]) < int(rank[b.id])
		return a.id < b.id)
	var card := game.agents[by].choose_card(game, by, ranked,
		"Choose a card for %s to play." % them, false, false, true)
	if card == null or not hand.has(card):
		card = ranked[0]
	game.log_line("%s chooses %s" % [you, card.data.card_name], card)
	if not _play(game, victim, card):
		game.log_line("%s can't play %s" % [them, card.data.card_name], card)
	if stamped:
		game._rec(item, &"cost_paid")
		item.cost_paid.erase(KEY)


static func _rank(game: MtgGame, victim: int, inst: CardInstance) -> int:
	if inst.is_land():
		return 2 if game.active_player == victim and game.land_drop_available(victim) else 3
	if _open_rows(game, victim, inst).is_empty():
		return 3
	if inst.data.is_permanent_type():
		return 2
	return 0 if not game._spell_target_specs(inst.data, 0).is_empty() else 1


## Run [param action] with the controlled seat holding priority and
## [param card] free of its type's timing (CR 608.2g), with nothing held
## open on the way: every question it asks is one of the resolution's.
static func _as_player(game: MtgGame, victim: int, card: CardInstance,
		action: Callable) -> Variant:
	var item: StackItem = game._resolving_item
	var command: Variant = item.cost_paid.get(KEY) if item != null else null
	if command is Dictionary:
		game._rec(item, &"cost_paid")
		(command as Dictionary)["playing"] = true
	var was_priority := game.priority_player
	var was_passes := game._passes
	var was_interactive := game.interactive_choices
	game._rec(game, &"priority_player")
	game._rec(game, &"flash_permissions")
	game.priority_player = victim
	game.interactive_choices = false
	var grant := {"player": victim, "desc": "",
		"filter": func(_g: MtgGame, inst: CardInstance) -> bool: return inst == card}
	game.flash_permissions.append(grant)
	var result: Variant = action.call()
	game._rec(game, &"flash_permissions")
	game.flash_permissions.erase(grant)
	game.interactive_choices = was_interactive
	game._rec(game, &"priority_player")
	game._rec(game, &"_passes")
	game.priority_player = was_priority
	game._passes = was_passes
	if command is Dictionary and item.cost_paid.get(KEY) is Dictionary:
		game._rec(item, &"cost_paid")
		(item.cost_paid[KEY] as Dictionary).erase("playing")
	return result


static func _play(game: MtgGame, victim: int, card: CardInstance) -> bool:
	if card.is_land():
		if game.active_player != victim or not game.land_drop_available(victim):
			return false
		var refused: String = _as_player(game, victim, card,
			func() -> String: return game.play_land(victim, card))
		return refused == "" and card.zone != Mtg.Zone.HAND
	return bool(_as_player(game, victim, card,
		func() -> bool: return _cast(game, victim, card)))


## The payment rows of [param card] that can be announced and paid now.
static func _open_rows(game: MtgGame, victim: int, card: CardInstance) -> Array[int]:
	return _as_player(game, victim, card, func() -> Array[int]:
		var out: Array[int] = []
		for mode in maxi(1, game.payment_rows(victim, card).size()):
			if _x_values(game, victim, card, mode).is_empty():
				continue
			out.append(mode)
		return out)


## The printed row [param mode] casts (a granted row casts a printed one).
static func _effects_mode(game: MtgGame, victim: int, card: CardInstance, mode: int) -> int:
	var rows := game.payment_rows(victim, card)
	if mode >= 0 and mode < rows.size():
		return int(Dictionary(rows[mode]).get("effects_mode", mode))
	return mode


## The targeting effects of row [param mode] whose targets the caster names.
static func _targeting(game: MtgGame, victim: int, card: CardInstance, mode: int) -> Array:
	var out: Array = []
	if card.data.is_aura():
		return out
	var effects: Array = card.data.spell_effects
	if card.data.is_modal():
		var printed := clampi(_effects_mode(game, victim, card, mode), 0, card.data.modes.size() - 1)
		effects = card.data.modes[printed]["effects"]
	for e in effects:
		if e.target_spec != null:
			out.append(e)
	return out


## Can the cost of this announcement be paid, from the pool or by a plan?
static func _payable(game: MtgGame, victim: int, card: CardInstance, mode: int,
		x: int, count: int, targets: Array = []) -> bool:
	var due := game.spell_payment(victim, card.data, x, count, card, mode, targets)
	var p := game.players[victim]
	if p.mana_pool.can_pay(due["cost"], due["extra"], due["usage"], p.mana_substitutions):
		return true
	if p.any_color_spells > 0 and p.mana_pool.can_pay(due["cost"], due["extra"],
			due["usage"], p.mana_substitutions, true):
		return true
	return not _land_plan(game, victim, due).is_empty()


## The plan for [param due] out of what Word of Command allows: the mana
## already floating and the mana abilities of lands the player controls.
static func _land_plan(game: MtgGame, victim: int, due: Dictionary) -> Array:
	return ManaPlanner.plan_from(_land_rows(game, victim), due["cost"],
		int(due["extra"]), due["usage"])


## The source rows Word of Command allows: the mana already floating and
## the mana abilities of lands the player controls.
static func _land_rows(game: MtgGame, victim: int) -> Array:
	var allowed: Array = []
	for source in ManaPlanner.sources(game, victim):
		var inst: CardInstance = source[0]
		if inst == null or (inst.is_land() and inst.zone == Mtg.Zone.BATTLEFIELD
				and inst.controller_id == victim):
			allowed.append(source)
	return allowed


## THE LANDS THAT PAY ARE THE CONTROLLER'S TO CHOOSE, one tap at a time
## until the cost is covered. Each tap is the next step of the planner's
## plan unless the controller names another land ([method _choose_step]);
## a seat that takes the first line of every question taps exactly the
## plan, in its order. Once the controller leaves the plan the rest is
## planned again from what is then floating.
static func _tap_lands(game: MtgGame, victim: int, card: CardInstance, due: Dictionary) -> void:
	var p := game.players[victim]
	var cost: ManaCost = due["cost"]
	var extra := int(due["extra"])
	var usage: Array = due["usage"]
	var wild := p.any_color_spells > 0
	var plan: Array = []
	for tap in MAX_TAPS:
		if p.mana_pool.can_pay(cost, extra, usage, p.mana_substitutions, wild):
			return
		var rows := _land_rows(game, victim)
		if plan.is_empty():
			plan = ManaPlanner.plan_from(rows, cost, extra, usage)
		while not plan.is_empty() and plan[0][0] == null:
			plan.pop_front()   # mana already floating
		if plan.is_empty():
			return
		var step: Array = plan.pop_front()
		var chosen := _choose_step(game, victim, card.data.card_name, rows, step, cost, extra, usage)
		if chosen != step:
			plan = []
		game._engine_paying += 1
		var refused := ManaPlanner.run_step(game, victim, chosen)
		game._engine_paying -= 1
		if refused != "":
			return


## Is source row [param s] one the seat's wider spending listed again — the
## same tap counted as a colour it does not make (Sunglasses of Urza's white
## as red, a North Star charge; [method ManaPlanner._spent_as]), or as the
## colour a spending rule lets it pay (Celestial Dawn)? [method _choose_step]
## puts such rows after the source's own, so where two rows tap alike the
## line the seat reads names the mana the tap makes (fcpay C2).
static func _counted_as_other(game: MtgGame, pid: int, s: Array) -> bool:
	if s.size() > 8 or ManaPlanner.source_chooses_color(s):
		return false
	var ability := game.mana_ability_for(pid, s[0], int(s[1]))
	var own := int(ability.dynamic_color.call(game, s[0])) if ability.dynamic_color.is_valid() \
		else int(ability.produces[0][0])
	return int(s[2]) != own


## Is source row [param s] the one plan [param step] taps?
static func _is_step(s: Array, step: Array) -> bool:
	return s[0] == step[0] and int(s[1]) == int(step[1]) \
		and (step.size() < 3 or int(step[2]) < 0 or int(step[2]) == int(s[2]))


## Two lands no choice can tell apart: namesakes with nothing on them.
static func _alike(a: CardInstance, b: CardInstance) -> bool:
	return a.data.card_name == b.data.card_name and a.table_name() == b.table_name() \
		and a.attachments.is_empty() \
		and b.attachments.is_empty() and a.counters == b.counters \
		and a.is_creature() == b.is_creature()


## The line of a mana ability's row in the controller's list.
static func _row_label(s: Array) -> String:
	var parts := PackedStringArray()
	for output in ManaPlanner._row_outputs(s):
		var color_name := String(Mtg.COLOR_NAMES.get(int(output[0]), "Colorless"))
		parts.append(color_name if int(output[1]) == 1
			else "%s x%d" % [color_name, int(output[1])])
	var label := ", ".join(parts) + " mana"
	if ManaPlanner.source_pain(s) > 0:
		label += " (%d damage)" % ManaPlanner.source_pain(s)
	return label


## One tap of the payment, put to the controlled seat (so the controller
## answers): WHICH LAND, among the lands that pay something still owed and
## leave the rest of the cost payable — [param step]'s land, the planner's
## choice, first, so it is the hint — and, for a land with several mana
## abilities or colors that do, WHICH ONE, unless the choice is the clear
## one a click on the land makes in any payment ([method ManaPlanner
## .payment_pick]). Nothing is asked where nothing can be chosen: one land
## helps, every helping land is needed, or they are namesakes with nothing
## on them. Returns the step to run — [param step] itself when the
## controller kept to the plan.
##
## [param asking] names the card the payment is for. [param land_prompt]
## words the "which land" question ("" — Word of Command's own words);
## [param decline], when given, offers a way out of it under those words
## ([method DecisionAgent.choose_card_or_decline]) and an empty step is
## returned when the seat takes it ([method pay_by_hand]). [param serve],
## when valid, is called with the question's [enum PlayerChoice.Kind] just
## before each question is put — a payment outside a resolution parks the
## seat's answer there ([method pay_by_hand]). [param held]: the floating
## mana a held payment keeps aside for the seat's word, as usable floating
## rows ([method _held_rows]) — counted where a land must leave the rest
## payable, never as mana already given (bug-fix campaign 2026-12-18,
## hduel-1).
static func _choose_step(game: MtgGame, victim: int, asking: String, rows: Array,
		step: Array, cost: ManaCost, extra: int, usage: Array,
		land_prompt := "", decline := "", serve := Callable(), held: Array = []) -> Array:
	var planned: CardInstance = step[0]
	var ways := _step_ways(game, victim, rows, step, cost, extra, usage, held)
	var lands: Array[CardInstance] = ways["lands"]
	var helps: Dictionary = ways["helps"]
	if not lands.has(planned):
		return step
	var land := planned
	if lands.size() > 1 and bool(ways["spare"]) and not bool(ways["same"]):
		var prompt := land_prompt if land_prompt != "" \
			else "%s: choose a land of %s's to tap for mana." % [asking,
				game.players[victim].player_name]
		var picked: CardInstance = null
		if serve.is_valid():
			serve.call(PlayerChoice.Kind.CARD)
		if decline != "":
			picked = game.agents[victim].choose_card_or_decline(game, victim, lands,
				prompt, decline)
			if picked == null or not lands.has(picked):
				return []
		else:
			picked = game.agents[victim].choose_card(game, victim, lands, prompt,
				false, false, true)
		if picked != null and lands.has(picked):
			land = picked
	var good: Array = helps[land.id]
	var row: Array = good[0]
	for s: Array in good:
		if land == planned and _is_step(s, step):
			row = s
	if good.size() > 1:
		var clear := _makes_what(land, ways, rows, cost, extra, usage)
		if clear.is_empty():
			var labels: Array[String] = []
			for s: Array in good:
				labels.append(_row_label(s))
			if serve.is_valid():
				serve.call(PlayerChoice.Kind.OPTION)
			var index := game.agents[victim].choose_option(game, victim, labels,
				"%s: choose the mana %s makes." % [asking, land.table_name()],
				good.find(row))
			if index >= 0 and index < good.size():
				row = good[index]
		elif land != planned and good.has(clear):
			row = clear
	if land == planned and _is_step(row, step):
		return step
	return ManaPlanner.step_of(row)


## The one row of [param land]'s that is clearly the one to tap ([method
## ManaPlanner.payment_pick]) — [] where what it makes is a real choice.
static func _makes_what(land: CardInstance, ways: Dictionary, rows: Array, cost: ManaCost,
		extra: int, usage: Array) -> Array:
	var options: Array = ways["of_land"].get(land.id, [])
	var abilities: Array = []
	for s: Array in options:
		abilities.append(land.cur_mana_abilities[int(s[1])])
	var others := rows.filter(func(s: Array) -> bool: return s[0] != land)
	return ManaPlanner.payment_pick(options, others, cost, extra, usage, abilities)


## WHAT MAY BE TAPPED at [param step] of a payment ([method _choose_step]):
## `lands`, the sources that pay something still owed and leave the rest
## payable, the planned one first; `helps`, each one's rows that may be
## tapped now; `of_land`, all its rows; `spare`, whether one of them could
## stay untapped; `same`, whether they are all alike. Reads only.
static func _step_ways(game: MtgGame, victim: int, rows: Array, step: Array, cost: ManaCost,
		extra: int, usage: Array, held: Array = []) -> Dictionary:
	var planned: CardInstance = step[0]
	var owed := ManaPlanner._owed_after_floating(cost, extra, rows, usage)
	var of_land := {}   # land id -> its rows
	var order: Array[CardInstance] = [planned]
	var lent: Array = []   # rows counting a tap as a colour it does not make
	for s in rows:
		if s[0] == null:
			continue
		if not of_land.has(s[0].id):
			of_land[s[0].id] = []
			if s[0] != planned:
				order.append(s[0])
		if _counted_as_other(game, victim, s):
			lent.append(s)
		else:
			of_land[s[0].id].append(s)
	for s: Array in lent:
		of_land[s[0].id].append(s)
	var helps := {}     # land id -> its rows that may be tapped now
	var lands: Array[CardInstance] = []
	var spare := false  # can a helping land stay untapped?
	for land in order:
		var others := rows.filter(func(s: Array) -> bool: return s[0] != land)
		var good: Array = []
		var steps: Array = []
		for s: Array in of_land.get(land.id, []):
			var converter: bool = s.size() > 8 and s[8] is Dictionary and s[8].get("cost") != null
			var mine := land == planned and _is_step(s, step)
			if not mine and (converter or not ManaPlanner._row_pays(s, owed, usage, false)
					or ManaPlanner.plan_from(others + held + ManaPlanner._row_as_floating(s),
						cost, extra, usage).is_empty()):
				continue
			var as_step := step if mine else ManaPlanner.step_of(s)
			if not steps.has(as_step):
				steps.append(as_step)
				good.append(s)
		if good.is_empty():
			continue
		helps[land.id] = good
		lands.append(land)
		spare = spare or not ManaPlanner.plan_from(others + held, cost, extra, usage).is_empty()
	var same := true
	for other in lands:
		same = same and helps.has(planned.id) and _alike(other, planned) \
			and (helps[other.id] as Array).size() == (helps[planned.id] as Array).size()
	return {"lands": lands, "helps": helps, "of_land": of_land, "spare": spare, "same": same}


# ------------------------------------------------- a payment tapped by hand --
#
# THE SAME CHOOSER FOR ONE'S OWN MANA (a player's report, 2026-11-30: "Mana
# Vault on upkeep — does not let you choose the mana used to untap it"; the
# owner: "the player should be able to right-click on the card and select
# automatic/manual payment"). A mana payment a RESOLUTION asks of a seat —
# "you may pay {4}" (Mana Vault), "counter it unless that player pays {3}"
# (Nether Void), an echo, a cumulative upkeep — is the payer's to tap for: a
# player may activate mana abilities whenever an effect asks for a mana
# payment, even mid-resolution (CR 605.3a). [method MtgGame.try_pay] taps
# from its plan, as it always has, unless the seat marked the card asking
# ("Choose the mana for its payments", the duel screen's right-click menu —
# [method DecisionAgent.wants_to_choose_mana]): then the seat names the
# sources through the land-by-land questions Word of Command's controller
# is asked ([method _choose_step]), and the pre-flight holds each of them
# like any other question of the resolution.

## The way out of a source question ([method pay_by_hand]).
const TAP_THE_REST := "Tap the rest for me"


## Does [param pid]'s mana payment, asked right now, go to the seat to tap
## for ([method pay_by_hand])? Only inside a resolution — which the
## pre-flight probes, holding each question open (docs/duel-todo.md §1.3)
## — with interactive questions on, the engine not already paying, and the
## seat that answers [param pid]'s questions ([method decision_seat]) one
## that wants to be asked, can show a card question, and has either marked
## the card whose resolution asks ([method DecisionAgent.wants_to_choose_mana])
## or chooses the mana of every such payment — Options' `Choose mana by
## hand` at its own table (campaign 2026-12-10, fpay P1(a): [method
## DecisionAgent.wants_payments_by_hand]). Neither — the default — a
## computer seat's, and every payment outside a resolution (an attack or
## block tax, a special action) is planned exactly as before.
static func chooses_payment(game: MtgGame, pid: int) -> bool:
	if not _can_choose_payment(game, pid):
		return false
	var source: CardInstance = game._resolving_item.card
	var agent: DecisionAgent = game.agents[decision_seat(game, pid)]
	return agent.wants_payments_by_hand() or agent.said_by_hand() \
		or (source != null and agent.wants_to_choose_mana(game, pid, source))


static func _can_choose_payment(game: MtgGame, pid: int) -> bool:
	if not game.interactive_choices or game._resolving_item == null \
			or game._engine_paying > 0 or pid < 0 or pid >= game.agents.size():
		return false
	var seat := decision_seat(game, pid)
	var agent: DecisionAgent = game.agents[seat]
	return agent != null and agent.wants_to_be_asked() \
		and agent.can_answer(PlayerChoice.new(PlayerChoice.Kind.CARD, seat, ""))


## MAY A "MAY YOU PAY?" QUESTION OFFER "YES, CHOOSE THE MANA" ([method
## DecisionAgent.choose_to_pay], GitHub issue #32)? Where the payment could go
## to the seat ([method chooses_payment]) but would not by itself, and there
## is something to choose ([method has_payment_choice]).
static func offers_by_hand(game: MtgGame, pid: int, cost: ManaCost, usage: Array = []) -> bool:
	if not _can_choose_payment(game, pid):
		return false
	var source: CardInstance = game._resolving_item.card
	var agent: DecisionAgent = game.agents[decision_seat(game, pid)]
	if agent.wants_payments_by_hand() \
			or (source != null and agent.wants_to_choose_mana(game, pid, source)):
		return false
	return has_payment_choice(game, pid, cost, usage)


## COULD [param cost] BE PAID BY [param pid] IN MORE THAN ONE WAY — would
## [method pay_by_hand] have anything to ask at its first tap? By the same
## reading as [method _choose_step]'s: two sources that are not alike either
## of which may stay untapped, or one source that could make different mana.
## Mana already floating pays first and is no choice here. Reads only.
static func has_payment_choice(game: MtgGame, pid: int, cost: ManaCost, usage: Array = [],
		excluded: Dictionary = {}) -> bool:
	if ManaPlanner.pool_covers(game, pid, cost, 0, usage):
		return false
	var rows: Array = game._payment_rows(pid, -1, excluded)
	for step: Array in ManaPlanner.plan_from(rows, cost, 0, usage):
		if step[0] == null:
			continue   # mana already floating
		var ways := _step_ways(game, pid, rows, step, cost, 0, usage)
		if (ways["lands"] as Array).size() > 1 and bool(ways["spare"]) and not bool(ways["same"]):
			return true
		var land: CardInstance = step[0]
		return _makes_what(land, ways, rows, cost, 0, usage).is_empty() \
			and (ways["helps"].get(land.id, []) as Array).size() > 1
	return false


## WHAT A PLAIN YES TAPS (GitHub issue #70): "Paying taps Forest and Taiga,
## unless you choose the mana." — said on a question that offers the choice, so
## the lands it takes are no surprise. A player said yes to keep a Mana Vault
## and lost the last two lands beside the untapped Vault. "" when the plan
## taps nothing. Reads only.
static func payment_note(game: MtgGame, pid: int, cost: ManaCost, usage: Array = [],
		excluded: Dictionary = {}) -> String:
	var rows: Array = game._payment_rows(pid, -1, excluded)
	var tapped: Array[String] = []
	var spent: Array[String] = []
	var seen := {}
	for step: Array in ManaPlanner.plan_from(rows, cost, 0, usage):
		var source: CardInstance = step[0]
		if source == null or seen.has(source.id):
			continue   # mana already floating
		seen[source.id] = true
		var ability: ManaAbility = game.mana_ability_for(pid, source, int(step[1]))
		(spent if ability.sacrifice_source or ability.exile_source else tapped).append(source.table_name())
	var parts := PackedStringArray()
	if not tapped.is_empty():
		parts.append("taps " + _counted_names(tapped))
	if not spent.is_empty():
		parts.append("uses up " + _counted_names(spent))
	return "" if parts.is_empty() else "Paying %s, unless you choose the mana." % " and ".join(parts)


## "Forest x2, Taiga and Mana Vault".
static func _counted_names(names: Array[String]) -> String:
	var counts := {}
	for named in names:
		counts[named] = int(counts.get(named, 0)) + 1
	var out := PackedStringArray()
	for named: String in counts:
		out.append(named if counts[named] == 1 else "%s x%d" % [named, counts[named]])
	if out.size() == 1:
		return out[0]
	return ", ".join(out.slice(0, -1)) + " and " + out[-1]


## [param pid] pays [param cost] for the card resolving, naming the sources
## one tap at a time through Word of Command's chooser ([method
## _choose_step]): only sources that pay something still owed and leave the
## rest payable, the planner's next one first (the hint, so a seat that
## takes the first line taps the plan), a source with several mana
## abilities asked what it makes, and [constant TAP_THE_REST] handing what
## is left back to the plan. Mana already floating pays first, as it always
## has; each question says what is still to pay. Nothing is asked where
## nothing can be chosen (one source helps, every helping source is needed,
## or they are namesakes with nothing on them).
##
## True when it tapped anything — the caller then plans what is still owed
## afresh; false leaves [param plan] (the caller's) to run untouched. Every
## question is one of the resolution's, so the pre-flight holds them in
## turn and the real run is served the answers in the order given, tapping
## the same sources in the same order.
##
## OUTSIDE A RESOLUTION — an attack or block tax the seat agreed to pay
## ("Pay for attacker?", campaign 2026-12-09 r, fask R4) — there is no
## pre-flight: the engine probes the payment itself and [param serve] is
## called with each question's kind just before it is put, so the seat's
## answer can be parked for it ([method MtgGame._hold_tax_taps]).
##
## [param hold_pool] (campaign 2026-12-18, oduel D2 — [method holds_pool];
## an attack or block tax's since the bug-fix campaign, hduel-4 — [method
## holds_pool_for_tax]): the floating mana waits for the seat's word as
## well — what 1997 paid by itself is given at once ([method _hold_pool]),
## and before each card the seat is asked whether to spend a mana of the
## pool ([method _spend_step]); the card steps count the mana still held
## as the seat's to give, and never spend it ([method _card_hint]). The
## caller pays, then gives back what was not given ([method
## MtgGame.try_pay], [method MtgGame.declare_attackers]); a payment left
## short gives it all back here, so the caller's plan pays as it always
## did. True then as well: the floating mana moved, and the caller plans
## afresh.
static func pay_by_hand(game: MtgGame, pid: int, cost: ManaCost, usage: Array,
		excluded: Dictionary, plan: Array, serve := Callable(), hold_pool := false) -> bool:
	var asking := game.current_resolution_source()
	var tapped := false
	var walk: Array = plan.duplicate()
	if hold_pool:
		_hold_pool(game, pid, cost, usage)
		walk = []
	for tap in MAX_TAPS:
		# Covered, the way the payment then spends the pool — Sunglasses of
		# Urza's white as red included ([method ManaPlanner.pool_covers]).
		if ManaPlanner.pool_covers(game, pid, cost, 0, usage):
			break
		if hold_pool:
			var given := _spend_step(game, pid, asking, cost, usage, excluded, serve)
			if given == SPEND_REST:
				_release_pool(game, pid)
				break
			if given >= 0:
				walk = []
				continue
		var rows: Array = game._payment_rows(pid, -1, excluded)
		# THE HELD MANA IS STILL THE SEAT'S (bug-fix campaign 2026-12-18,
		# hduel-1): the card steps are planned with it counted, as mana the
		# seat may yet give, and none of it is spent here — planned without
		# it, a rest the cards alone could not pay found no card to ask, and
		# the pool was handed back and spent first ([method _card_hint]).
		var held: Array = _held_rows(game.players[pid].mana_pool) if hold_pool else []
		if hold_pool:
			walk = _card_hint(rows, held, cost, usage)
		elif walk.is_empty():
			walk = ManaPlanner.plan_from(rows, cost, 0, usage)
		while not walk.is_empty() and walk[0][0] == null:
			walk.pop_front()   # mana already floating
		if walk.is_empty():
			break
		var step: Array = walk.pop_front()
		var left := _owed_text(ManaPlanner._owed_after_floating(cost, 0, rows, usage))
		var prompt := ("%s: choose a card to tap for mana (%s left to pay)." % [asking, left]) \
			if asking != "" else "Choose a card to tap for mana (%s left to pay)." % left
		var chosen := _choose_step(game, pid, asking, rows, step, cost, 0, usage,
			prompt, TAP_THE_REST, serve, held)
		if chosen.is_empty():
			break   # "Tap the rest for me": the caller plans what is left
		if chosen != step:
			walk = []
		# A charged battery: how many counters (fpay P1(b), [method _count_step]).
		var counted := _count_step(game, pid, chosen, rows + held, cost, usage, serve)
		if not counted.is_empty():
			chosen = counted
			walk = []
		game._engine_paying += 1
		var refused := ManaPlanner.run_step(game, pid, chosen)
		game._engine_paying -= 1
		tapped = true
		if refused != "":
			break
	if hold_pool and not ManaPlanner.pool_covers(game, pid, cost, 0, usage):
		_release_pool(game, pid)   # short: the caller's plan pays, floating first
	return tapped or hold_pool


# -------------------------------- the pool's mana, by hand, in a resolution --
#
# SPEND 1 MANA IN A PAYMENT A CARD ASKS FOR AS IT RESOLVES (campaign
# 2026-12-18, oduel D2; the owner: "Yes, under the switch"). With Options'
# `Choose mana by hand` on, an echo, an upkeep, Mana Vault's {4} or an
# "unless you pay" toll spent the floating mana first, by itself; a cast
# paid by hand waits for the pool's mana to be given (issue #24). 1997 had
# ONE payment for all of them: `charge_mana` (magic.exe 0x00432f00) paid by
# itself only each colored pip from floating mana of its color and the
# generic from floating colorless (`auto_pay_colored_mana`), then waited
# for the player to give a source or a pool color — `Spend 1 mana: %s`,
# `@MENU_MANAPOOL`, live while it waited (0x00539550). So with the switch
# on the pool waits here too: the seat is asked, before each card, whether
# a mana of the pool goes in — the menu's own words, in its order — or a
# card is tapped, or the rest is left to the plan ("Tap the rest for me",
# which spends the floating mana first, as before). The question is one of
# the resolution's like the card question it stands beside, so the
# pre-flight holds it for a person at the screen, a hotseat's other seat
# and a LAN seat alike. Off — the default — nothing here runs.

## `@MENU_MANAPOOL`'s spends (UIStrings.txt:890), in its order. [1997]
const SPEND_ORDER: Array[int] = [Mtg.ManaColor.B, Mtg.ManaColor.U, Mtg.ManaColor.G,
	Mtg.ManaColor.R, Mtg.ManaColor.W, Mtg.ManaColor.C]
const SPEND_WORDS := {
	Mtg.ManaColor.B: "Spend 1 mana: black",
	Mtg.ManaColor.U: "Spend 1 mana: blue",
	Mtg.ManaColor.G: "Spend 1 mana: green",
	Mtg.ManaColor.R: "Spend 1 mana: red",
	Mtg.ManaColor.W: "Spend 1 mana: white",
	Mtg.ManaColor.C: "Spend 1 mana: colorless",
}
## The line that goes on to the card question.
const TAP_A_CARD := "Tap a card for mana"
## [method _spend_step]'s answers other than a colour given.
const SPEND_TAP := -1
const SPEND_REST := -2
const SPEND_NONE := -3


## Does [param pid]'s payment, asked right now inside a resolution, hold
## the floating mana for the seat's word? Only when the seat chooses this
## payment by hand ([method chooses_payment]) because Options' `Choose mana
## by hand` is on ([method DecisionAgent.wants_payments_by_hand]) — a card
## marked alone keeps today's payment — and mana floats with none set aside
## already.
static func holds_pool(game: MtgGame, pid: int) -> bool:
	if not chooses_payment(game, pid):
		return false
	var agent: DecisionAgent = game.agents[decision_seat(game, pid)]
	var pool: ManaPool = game.players[pid].mana_pool
	return agent != null and agent.wants_payments_by_hand() \
		and pool.total() > 0 and not pool.has_aside()


## Does [param pid]'s ATTACK OR BLOCK TAX, tapped by hand ("Pay for
## attacker?", [method MtgGame._tap_tax_by_hand]), hold the floating mana for
## the seat's word as a resolution's payment does (bug-fix campaign
## 2026-12-18, hduel-4)? When the seat's `Choose mana by hand` is on — the
## Options switch at its own table, the `payments_by_hand` op at a LAN table
## ([method DecisionAgent.wants_payments_by_hand]) — and mana floats with
## none set aside already. Shift on Done alone, a marked card alone, or the
## switch off: the floating mana pays first, as before.
static func holds_pool_for_tax(game: MtgGame, pid: int) -> bool:
	if pid < 0 or pid >= game.agents.size():
		return false
	var agent: DecisionAgent = game.agents[decision_seat(game, pid)]
	var pool: ManaPool = game.players[pid].mana_pool
	return agent != null and agent.wants_payments_by_hand() \
		and pool.total() > 0 and not pool.has_aside()


## Set [param pid]'s floating mana aside ([constant ManaPool.ASIDE]) and give
## back at once what 1997 paid by itself: each colored pip of [param cost]
## from floating mana of its color, the generic from floating colorless.
## Journaled.
static func _hold_pool(game: MtgGame, pid: int, cost: ManaCost, usage: Array) -> void:
	var pool: ManaPool = game.players[pid].mana_pool
	game._rec(pool, &"_mana")
	game._rec(pool, &"_restricted")
	pool.set_aside_all()
	for color in cost.colored:
		for unit in int(cost.colored[color]):
			if not pool.take_back(int(color), usage):
				break
	for unit in cost.generic:
		if not pool.take_back(Mtg.ManaColor.C, usage):
			break


## Everything [param pid]'s pool holds aside goes back. Journaled.
static func _release_pool(game: MtgGame, pid: int) -> void:
	var pool: ManaPool = game.players[pid].mana_pool
	if not pool.has_aside():
		return
	game._rec(pool, &"_mana")
	game._rec(pool, &"_restricted")
	pool.return_aside()


## Where [method _held_rows]' unit numbers start: clear of the pool's own,
## of [method ManaPlanner._row_as_floating]'s and of the duel screen's
## stand-ins for the same mana (SgDuelActions.aside_rows).
const HELD_UNIT_BASE := 300000


## The mana [param pool] holds aside, one unit a row, as floating rows of
## the key it came from — usable where the payment may spend that mana
## (the engine's twin of SgDuelActions.aside_rows). Reads only.
static func _held_rows(pool: ManaPool) -> Array:
	var rows: Array = []
	var buckets := pool.aside_buckets()
	for home in buckets:
		for color in buckets[home]:
			for unit in int(buckets[home][color]):
				rows.append([null, HELD_UNIT_BASE + rows.size(), int(color), 1, 0,
					String(home), 0, 0])
	return rows


## THE CARD "Tap a card for mana" GOES ON TO (bug-fix campaign 2026-12-18,
## hduel-1), as `[step]`, or `[]` when no card can be tapped: the first card
## step of a plan that counts the [param held] mana as the seat's to give,
## else of one over the cards alone, else the first card that pays
## something still owed and leaves the rest payable with the held mana — a
## card the seat may tap where the held mana alone would pay (BBB held, a
## {3} toll, one Island). [param rows]: the payment's ([method
## MtgGame._payment_rows]), the held mana among them unusable. Reads only.
static func _card_hint(rows: Array, held: Array, cost: ManaCost, usage: Array) -> Array:
	for planned: Array in [ManaPlanner.plan_from(rows + held, cost, 0, usage),
			ManaPlanner.plan_from(rows, cost, 0, usage)]:
		for step: Array in planned:
			if step[0] != null:
				return [step]
	var owed := ManaPlanner._owed_after_floating(cost, 0, rows, usage)
	for s: Array in rows:
		if s[0] == null or (s.size() > 8 and s[8] is Dictionary and s[8].get("cost") != null) \
				or not ManaPlanner._row_pays(s, owed, usage, false):
			continue
		var land: CardInstance = s[0]
		var others := rows.filter(func(o: Array) -> bool: return o[0] != land)
		if not ManaPlanner.plan_from(others + held + ManaPlanner._row_as_floating(s),
				cost, 0, usage).is_empty():
			return [ManaPlanner.step_of(s)]
	return []


## ONE MANA OF THE POOL, OR A CARD: the seat is asked, in the menu's words,
## for each color waiting aside that this payment may spend and that pays
## something still owed; then "Tap a card for mana" when a card can be
## tapped — planned with the held mana counted, so a card question always
## follows it ([method _card_hint], hduel-1) — and "Tap the rest for me".
## The color given (put back where
## the payment reaches it), or [constant SPEND_TAP], [constant SPEND_REST],
## [constant SPEND_NONE] (nothing in the pool to give). [param serve] as in
## [method _choose_step].
static func _spend_step(game: MtgGame, pid: int, asking: String, cost: ManaCost,
		usage: Array, excluded: Dictionary, serve := Callable()) -> int:
	var pool: ManaPool = game.players[pid].mana_pool
	var rows: Array = game._payment_rows(pid, -1, excluded)
	var owed := ManaPlanner._owed_after_floating(cost, 0, rows, usage)
	var buckets := pool.aside_buckets()
	var colors: Array[int] = []
	for color in SPEND_ORDER:
		if int(owed["generic"]) <= 0 and not (owed["pips"] as Dictionary).has(color):
			continue
		for home in buckets:
			if int((buckets[home] as Dictionary).get(color, 0)) > 0 \
					and ManaPool.key_usable(String(home), usage):
				colors.append(color)
				break
	if colors.is_empty():
		return SPEND_NONE
	var labels: Array[String] = []
	for color in colors:
		labels.append(String(SPEND_WORDS[color]))
	var tap_line := -1
	if not _card_hint(rows, _held_rows(pool), cost, usage).is_empty():
		tap_line = labels.size()
		labels.append(TAP_A_CARD)
	labels.append(TAP_THE_REST)
	var left := _owed_text(owed)
	var prompt := ("%s: spend mana from your mana pool, or tap a card (%s left to pay)." % [asking, left]) \
		if asking != "" else "Spend mana from your mana pool, or tap a card (%s left to pay)." % left
	if serve.is_valid():
		serve.call(PlayerChoice.Kind.OPTION)
	var picked := game.agents[pid].choose_option(game, pid, labels, prompt, 0)
	if picked >= 0 and picked < colors.size():
		game._rec(pool, &"_mana")
		game._rec(pool, &"_restricted")
		pool.take_back(colors[picked], usage)
		return colors[picked]
	if picked == tap_line:
		return SPEND_TAP
	return SPEND_REST


## HOW MANY COUNTERS, when the seat tapping by hand named a charged
## "remove any number of counters" source (a mana battery, a storage land —
## campaign 2026-12-10, fpay P1(b)): the counts that still leave the rest
## of the payment payable, the fewest first and the hint ([method
## MtgGame._fewest_counters]), asked in the 1997 game's own words
## (`@MANABATTERY`) as a question of the resolution, so the pre-flight holds
## it like the card it follows; nothing is asked when only one count will
## do. Returns the step with its count (`[inst, index, -1, amount]`, which
## the tap takes as the plan's — [method MtgGame._counter_step]), or `[]`
## for any other source. [param serve] as in [method _choose_step].
static func _count_step(game: MtgGame, pid: int, step: Array, rows: Array,
		cost: ManaCost, usage: Array, serve := Callable()) -> Array:
	if step.size() > 3 or step[0] == null or not game._counter_source(pid, step[0], int(step[1])):
		return []
	var inst: CardInstance = step[0]
	var index := int(step[1])
	var ability := game.mana_ability_for(pid, inst, index)
	var have := int(inst.counters.get(ability.any_number_counter_kind, 0))
	var count := game._fewest_counters(pid, inst, index, rows, cost, usage)
	if count < have:
		var labels: Array[String] = []
		for n in range(count, have + 1):
			labels.append(str(n))
		if serve.is_valid():
			serve.call(PlayerChoice.Kind.OPTION)
		var picked := game.agents[pid].choose_option(game, pid, labels,
			"%s: How many counters do you wish to spend for additional mana? (max: %d)"
			% [inst.data.card_name, have], 0)
		count += clampi(picked, 0, labels.size() - 1)
	return game._counter_step(pid, inst, index, count)


## [method ManaPlanner._owed_after_floating]'s sum in brace notation —
## the generic, then the pips in WUBRG order and {C} last; "{0}" for none.
static func _owed_text(owed: Dictionary) -> String:
	var out := ""
	if int(owed.get("generic", 0)) > 0:
		out += "{%d}" % int(owed["generic"])
	var pips: Dictionary = owed.get("pips", {})
	for pair in ManaCost._PIPS:
		out += ("{%s}" % pair[1]).repeat(int(pips.get(int(pair[0]), 0)))
	return out if out != "" else "{0}"


## The fewest targets row [param mode] takes at [param x], greedily named —
## null when it has no legal announcement at that X.
static func _least_targets(game: MtgGame, victim: int, card: CardInstance, mode: int,
		x: int) -> Variant:
	return _choose_targets(game, victim, card, mode, x, false)


## Every X row [param mode] can be cast for: announceable, with targets,
## and payable. One entry (0) for a spell without {X}; empty = not castable.
static func _x_values(game: MtgGame, victim: int, card: CardInstance, mode: int) -> Array[int]:
	var out: Array[int] = []
	var tops := 0
	if card.data.cost.has_x:
		tops = MAX_X
		var objects: int = OBJECT_COSTS.max_x(game, victim,
			game.spell_object_costs(card.data, mode, victim, card), card)
		if objects >= 0:
			tops = mini(tops, objects)
	var misses := 0
	for x in tops + 1:
		if game.spell_announce_refusal(victim, card, x, mode) != "" \
				or game.payment_row_refusal(victim, card, mode, true) != "":
			misses += 1
		else:
			var least: Variant = _least_targets(game, victim, card, mode, x)
			if least != null and game.cast_refusal(victim, card, least, x, mode) == "" \
					and _payable(game, victim, card, mode, x, (least as Array).size(), least):
				out.append(x)
				misses = 0
			else:
				misses += 1
		# Past what the mana pays nothing more opens.
		if misses > 12:
			break
	return out


## The label of [param ref] in a list of targets, namesakes told apart.
static func _labels(game: MtgGame, refs: Array) -> Array[String]:
	var labels: Array[String] = []
	var seen := {}
	for ref: TargetRef in refs:
		var label := game.target_label(ref)
		if not ref.is_player and not ref.is_damage and not ref.is_ability:
			var inst := game.find_instance(ref.instance_id)
			if inst != null and inst.zone == Mtg.Zone.BATTLEFIELD:
				label += " (%s's)" % game.players[inst.controller_id].player_name
			elif inst != null and inst.zone == Mtg.Zone.STACK:
				label += " (spell)"
		seen[label] = int(seen.get(label, 0)) + 1
		if int(seen[label]) > 1:
			label += " #%d" % int(seen[label])
		labels.append(label)
	return labels


## The controlled player's own things first: what a seat that takes the
## first line aims the spell at.
static func _order_refs(game: MtgGame, victim: int, refs: Array) -> Array:
	var mine: Array = []
	var others: Array = []
	for ref: TargetRef in refs:
		var theirs := false
		if ref.is_player:
			theirs = ref.player_id == victim
		elif not ref.is_damage and not ref.is_ability:
			var inst := game.find_instance(ref.instance_id)
			theirs = inst != null and inst.controller_id == victim
		if theirs:
			mine.append(ref)
		else:
			others.append(ref)
	return mine + others


## Name the targets of row [param mode] at [param x], effect by effect as
## [TargetPlan] groups them. [param ask] false takes the first legal target
## of every slot and the fewest a slot allows (a probe of "is there an
## announcement"); true puts each slot to the controlled seat — whose
## questions the controller answers. Null when a slot has no legal target.
static func _choose_targets(game: MtgGame, victim: int, card: CardInstance, mode: int,
		x: int, ask: bool) -> Variant:
	var chosen: Array = []
	if card.data.is_aura():
		var enchant: Array = _order_refs(game, victim,
			game.legal_targets_at(card.data.aura_target, card, x))
		if enchant.is_empty():
			return null
		chosen.append(_pick(game, victim, card, enchant, false, ask))
		return chosen
	for e: EffectBase in _targeting(game, victim, card, mode):
		var spec: TargetSpec = e.target_spec
		if not spec.is_supplied_by_caster():
			continue
		var span: Vector2i = e.target_range(x)
		if e.target_count_fn.is_valid():
			span = e.target_range_at(game, card, x, chosen.duplicate())
		var lo := span.x
		var hi := span.y
		var earlier: Array = chosen.duplicate()
		var group: Array = []
		var total := e.divided_amount_at(game, card, x) if e.is_divided() else 0
		if e.is_divided() and total <= 0:
			lo = 0
			hi = 0
		while hi < 0 or group.size() < hi:
			if e.is_divided() and group.size() >= total:
				break
			var legal: Array = []
			for ref: TargetRef in game.legal_targets_at(spec, card, x,
					earlier + group if spec.compare_within_group else earlier):
				var taken := false
				for had: TargetRef in group:
					taken = taken or had.same_object(ref)
				if not taken:
					legal.append(ref)
			var required := group.size() < lo and not e.target_count_is_x
			if e.target_count_is_x:
				required = true   # X targets, as many as exist (TargetPlan)
			if legal.is_empty():
				if required and not e.target_count_is_x:
					return null
				break
			if not required:
				# One more target is offered only while its cost can be paid.
				if not ask or not _payable(game, victim, card, mode, x,
						chosen.size() + group.size() + 1):
					break
			var picked: Variant = _pick(game, victim, card,
				_order_refs(game, victim, legal), not required, ask)
			if picked == null:
				break
			group.append(picked)
		if group.size() < lo and not e.target_count_is_x:
			return null
		if e.is_divided() and group.size() > 1:
			group = _divide(game, victim, card, group, total, ask)
		chosen.append_array(group)
	return chosen


static func _pick(game: MtgGame, victim: int, card: CardInstance, refs: Array,
		may_stop: bool, ask: bool) -> Variant:
	if not ask:
		return refs[0]
	var labels := _labels(game, refs)
	if may_stop:
		labels.append("No more targets")
	if labels.size() == 1:
		return refs[0]
	var index := game.agents[victim].choose_option(game, victim, labels,
		"%s: choose a target." % card.data.card_name, 0)
	if index < 0 or index >= refs.size():
		return null
	return refs[index]


static func _divide(game: MtgGame, victim: int, card: CardInstance, group: Array,
		total: int, ask: bool) -> Array:
	var out: Array = []
	var left := total
	for i in group.size():
		var ref: TargetRef = group[i]
		var after := group.size() - 1 - i
		var amount := left
		if after > 0:
			amount = 1
			if ask and left - after > 1:
				amount = game.agents[victim].choose_number(game, victim, 1, left - after,
					"%s: how much for %s?" % [card.data.card_name, game.target_label(ref)],
					left - after)
		out.append(ref.with_amount(amount))
		left -= amount
	return out


## The controlled player casts [param card] if able: the row, X and the
## targets asked of that seat (answered by the controller), their lands'
## mana abilities activated for the cost and no more. True when the spell
## went on the stack.
static func _cast(game: MtgGame, victim: int, card: CardInstance) -> bool:
	var rows: Array[int] = []
	var x_by_row := {}
	var all_rows := game.payment_rows(victim, card)
	for mode in maxi(1, all_rows.size()):
		var values := _x_values(game, victim, card, mode)
		if not values.is_empty():
			rows.append(mode)
			x_by_row[mode] = values
	if rows.is_empty():
		return false
	var mode := rows[0]
	if rows.size() > 1:
		var row_labels: Array[String] = []
		for m in rows:
			row_labels.append(String(Dictionary(all_rows[m]).get("label", "")) if m < all_rows.size() else "")
			if row_labels[-1] == "":
				row_labels[-1] = "Cast %s" % card.data.card_name
		mode = rows[game.agents[victim].choose_option(game, victim, row_labels,
			"%s: choose how it is cast." % card.data.card_name, 0)]
	var x := 0
	var values: Array[int] = x_by_row[mode]
	if values.size() > 1:
		var x_labels: Array[String] = []
		for value in values:
			x_labels.append(str(value))
		x = values[game.agents[victim].choose_option(game, victim, x_labels,
			"%s: choose X." % card.data.card_name, values.size() - 1)]
	else:
		x = values[0]
	var chosen: Variant = _choose_targets(game, victim, card, mode, x, true)
	if chosen == null or game.cast_refusal(victim, card, chosen, x, mode) != "":
		# What the controller named does not make a legal announcement
		# (a rule the lists above do not model): the plain one, then.
		chosen = _least_targets(game, victim, card, mode, x)
		if chosen == null or game.cast_refusal(victim, card, chosen, x, mode) != "":
			return false
	var targets: Array = chosen
	# MANA ABILITIES OF THEIR LANDS, ONLY FOR THIS CARD: tapped one by one,
	# each the controller's choice ([method _tap_lands]), until the cost is
	# covered.
	var due := game.spell_payment(victim, card.data, x, targets.size(), card, mode, targets)
	var p := game.players[victim]
	var wild := p.any_color_spells > 0
	var floating: Dictionary = p.mana_pool._mana.duplicate(true)
	var floating_restricted: Dictionary = p.mana_pool._restricted.duplicate(true)
	if not p.mana_pool.can_pay(due["cost"], due["extra"], due["usage"], p.mana_substitutions, wild):
		if _land_plan(game, victim, due).is_empty():
			return false
		_tap_lands(game, victim, card, due)
	var refused := game.cast_spell(victim, card, targets, x, mode)
	var cast := refused == "" and card.zone == Mtg.Zone.STACK
	# The mana those taps made is spent on this card or not at all: the pool
	# keeps no more of any kind than was floating before.
	var pool := p.mana_pool
	for color in pool._mana.keys():
		pool._mana[color] = mini(int(pool._mana[color]), int(floating.get(color, 0)))
	for key in pool._restricted.keys():
		var before: Dictionary = floating_restricted.get(key, {})
		for color in (pool._restricted[key] as Dictionary).keys():
			pool._restricted[key][color] = mini(int(pool._restricted[key][color]),
				int(before.get(color, 0)))
	if not cast:
		return false
	var made := game.find_stack_item(card)
	if made != null:
		var by := decision_seat(game, victim)
		game._rec(made, &"cost_paid")
		made.cost_paid[KEY] = {"victim": victim, "by": by}
	return true
