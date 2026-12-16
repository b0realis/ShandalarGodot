extends RefCounted
## ATTACK FIRST, CAST AFTER (player report 2026-11-30, on 0.70.18:
## *"Sometimes the AI won't swing for damage even though it's wide open
## (no creatures on my side)"*). No card is named: every reading is a
## printed line, a trigger's own condition, or the engine's own cast run
## under the search journal.
##
## A card cast in OUR FIRST MAIN PHASE can take our own attackers out of
## the attack before it is declared:
##  * its arrival taps them ("When this creature enters, tap all other
##    creatures." — Thundermare);
##  * a static of it forbids them ("Non-Eye creatures you control can't
##    attack." — Evil Eye of Orms-by-Gore; "Creatures without flying can't
##    attack." — Moat; Akron Legionnaire, Ensnaring Bridge, Light of Day,
##    Peace Talks' "this turn and next turn");
##  * a permanent of OURS leaves when we cast it ("When you cast a spell,
##    return this creature to its owner's hand." — Jackalope Herd; "When
##    you cast a creature spell, sacrifice this creature." — Skittering
##    Skirge, Skittering Horror);
##  * and the land drop does the same ("Creatures you control can't
##    attack." — Glacial Chasm).
## The same card cast in the second main phase costs nothing of the kind:
## the attack has been made. So in the first main phase such a card WAITS
## ([method cast_refusal], a line of [method AiPlayer._cast_gate]; [method
## land_waits], a line of [method AiPlayer._try_play_land]) when the
## attack the pilot would declare with it ([method AiPlayer._attack_choice],
## the deterministic half of the declaration, priced through their best
## blocks by [method AiPlayer._damage_through_blocks]) is smaller than the
## one it would declare without it, and the mana for it is still there
## once that attack has tapped its bodies. A card whose arrival is the
## bigger attack — a Thundermare's five against a bear's two — comes first
## as before, and so does every card when the attack is not cut.
## A creature with haste that makes a body of ours leave is priced by the
## same cast, its own attack included — a Ball Lightning's six against a
## Skittering Skirge's three comes first; at the same damage a body that
## is gone (or back in hand) at the end step stays in hand and the body
## of ours attacks.
##
## A LAND WHOSE WHOLE PEACE IS OURS ("Creatures you control can't attack.",
## and no body to go with it) is own_goal.gd's Peacekeeper read from one
## side of the table: it is played only while their attack is the bigger
## one, or we have none ([method OwnGoal.peace_wanted]), in either main
## phase — after combat in the first.
##
## Behind [member AiProfile.forecasts_tactics], which every standard rung
## ships on: the gate off is the pilot as it was. Nothing runs on a table
## without the shape (no such line in the card, no such trigger on ours),
## and the forecast is the engine's own cast under the journal, which puts
## the random stream back with everything else.

## Our arrival or static that may take our attack: "tap all ..." (not
## "untap all ...") and "... can't attack".
const _ARRIVAL_SHAPE := "\\btap all\\b|can't attack"

const _COLORS := [1, 2, 4, 8, 16, 32]
## The one-sided peace: every attack of its controller's, and only theirs.
const _OURS_STOPPED := "creatures you control can't attack."

const OWN_GOAL := preload("res://engine/ai/own_goal.gd")
const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")

static var _arrival_rx: RegEx = null
static var _shaped: Dictionary = {}      # card name -> bool ([method _arrival_shaped])
static var _shape_lock := Mutex.new()


## Why [param inst], a card in the pilot's hand, waits for the second main
## phase ("" when nothing here objects) — [method AiPlayer._cast_gate]'s
## question.
static func cast_refusal(g: MtgGame, pilot, inst: CardInstance) -> String:
	if inst.is_land() or inst.data.cost.has_x:
		return ""   # a land is the drop's question; an X sized after combat is another card
	return _waits(g, pilot, inst)


## Does [param land], a land in the pilot's hand, wait — for the second
## main phase, or while our attack is the bigger one? [method
## AiPlayer._try_play_land]'s question.
static func land_waits(g: MtgGame, pilot, land: CardInstance) -> bool:
	if not pilot.profile.forecasts_tactics or not _arrival_shaped(land.data):
		return false
	var pid: int = pilot.pid
	if _stops_ours(land.data) and g.active_player == pid \
			and not OWN_GOAL.peace_wanted(g, pilot, null):
		return true   # a peace of our own while ours is the bigger attack
	return _waits(g, pilot, land) != ""


static func _waits(g: MtgGame, pilot, inst: CardInstance) -> String:
	if not pilot.profile.forecasts_tactics:
		return ""
	var pid: int = pilot.pid
	if g.active_player != pid or g.current_step() != Mtg.Step.MAIN1 \
			or g.no_attacks_this_turn or g.game_over:
		return ""
	var arrival := _arrival_shaped(inst.data) and _untargeted(inst.data)
	var leaving := _leaving_bodies(g, pid, inst)
	if not arrival and leaving.is_empty():
		return ""
	# The declaration asked below asks the gate again for a pump in hand
	# ([method AiPlayer._find_pump_instant]): that inner question is the
	# declaration's own, answered as at the declaration itself.
	var state: Dictionary = pilot._cast_after
	if bool(state.get("busy", false)):
		return ""
	# One answer per position: the gate is asked at every priority pass.
	var stamp := "%d:%d" % [g.get_instance_id(), g.turn_number]
	if String(state.get("stamp", "")) != stamp:
		state["stamp"] = stamp
		state["memo"] = {}
	var memo: Dictionary = state["memo"]
	var position: String = pilot._public_signature(g)
	var key := "%d|%s" % [inst.id, position]
	if memo.has(key):
		return String(memo[key])
	state["busy"] = true
	var why := _refusal(g, pilot, inst, arrival, leaving, memo, position)
	state["busy"] = false
	memo[key] = why
	return why


## [param memo] and [param position] are [method _waits]'s: the attack we
## would declare now is the same for every card in hand, so it is asked
## once per position and shared ("attack|" + position).
static func _refusal(g: MtgGame, pilot, inst: CardInstance, arrival: bool,
		leaving: Dictionary, memo: Dictionary = {}, position := "") -> String:
	var defender := g.opponent_of(pilot.pid)
	if pilot._attack_candidates(g, defender).is_empty():
		return ""   # no attack to cost
	var nodes: int = pilot.last_combat_nodes   # a stat of the real declaration's, not ours
	var shared := "attack|" + position
	var before: Dictionary = memo.get(shared, {}) if position != "" else {}
	if before.is_empty():
		before = _attack(g, pilot, defender, {})
		if position != "":
			memo[shared] = before
	var damage := int(before["damage"])
	var after := -1
	# A BODY THAT ATTACKS THE TURN IT IS CAST (finding 2026-12-01: a Ball
	# Lightning beside a Skittering Skirge): its own attack is part of the
	# attack after the cast, so the leaving path asks the engine's cast as
	# the arrival path does — the bodies that leave, and the one that comes.
	var hasty := not leaving.is_empty() and _attacks_at_once(inst.data)
	if damage > 0:
		after = _cast_forecast(g, pilot, inst, defender) if arrival or hasty \
			else int(_attack(g, pilot, defender, leaving)["damage"])
	pilot.last_combat_nodes = nodes
	if after < 0 or after > damage:
		return ""
	# The same damage either way: a card that is gone (or back in hand)
	# at the end step, cast at the price of a body of ours, buys nothing
	# — it is never cast after combat ([method CombatReads.cast_refusal]),
	# so the body stays and attacks.
	if after == damage and not (hasty
			and COMBAT_READS.printed_fleeting(inst.data) != COMBAT_READS.STAYS):
		return ""
	if not _payable_after(g, pilot, inst, before["ids"]):
		return ""   # its mana is in the attack: the old order stands
	return "it would cost our attack: cast after combat"


## The attack [param pilot] would declare now — [method
## AiPlayer._attack_choice] over its candidates, less the bodies in
## [param drop] — as `{ids, damage}`, the damage priced through their best
## blocks.
static func _attack(g: MtgGame, pilot, defender: int, drop: Dictionary) -> Dictionary:
	var candidates: Array[CardInstance] = []
	for body in pilot._attack_candidates(g, defender):
		if not drop.has(body.id):
			candidates.append(body)
	if candidates.is_empty():
		return {"ids": [], "damage": 0}
	var ids: Array = pilot._attack_choice(g, candidates, defender)
	var bodies: Array[CardInstance] = []
	for id in ids:
		var body := g.find_instance(int(id))
		if body != null:
			bodies.append(body)
	if bodies.is_empty():
		return {"ids": [], "damage": 0}
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, defender)
	return {"ids": ids, "damage": pilot._damage_through_blocks(g, bodies, blockers, defender)}


## The attack's damage once [param inst] is cast and everything it puts on
## the stack has resolved — the engine's own cast, paid from mana lent for
## the forecast, run under the search journal with nobody asked and put
## back. -1 when the engine refuses the cast or the stack does not settle.
static func _cast_forecast(g: MtgGame, pilot, inst: CardInstance, defender: int) -> int:
	var pid: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	# The public board: a masked creature its damage (an arrival's trigger)
	# reaches stays the nameless 2/2 (the bug campaign of 2026-12-16; see
	# SpellTiming.forecast). The journal puts the flag back.
	g._rec(g, &"_forecasting")
	g._forecasting = true
	g.agents = [DecisionAgent.new(), DecisionAgent.new()]   # nobody is asked
	for color in _COLORS:
		g.players[pid].mana_pool.add(color, 60)
	var after := -1
	var refused := g.play_land(pid, inst) if inst.is_land() else g.cast_spell(pid, inst, [])
	if refused == "":
		var guard := 0
		while not g.stack.is_empty() and not g.game_over and guard < 40:
			guard += 1
			if g.pass_priority(g.priority_player) != "":
				break
		if g.stack.is_empty() and not g.game_over and g.current_step() == Mtg.Step.MAIN1:
			after = int(_attack(g, pilot, defender, {})["damage"])
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return after


## Can [param inst] still be paid for once the bodies in [param attackers]
## have tapped to attack — from every other source we have?
static func _payable_after(g: MtgGame, pilot, inst: CardInstance, attackers: Array) -> bool:
	var pid: int = pilot.pid
	var data: CardData = inst.data
	if inst.is_land():
		return true
	var surcharge := g.spell_surcharge(pid, data)
	if pilot._free_at(data.cost, surcharge):
		return true
	var away := {}
	for id in attackers:
		away[int(id)] = true
	var rest: Array = []
	for row in pilot._spell_sources(g):
		var src: CardInstance = row[0]
		if src != null and away.has(src.id):
			continue
		rest.append(row)
	return not pilot._plan_taps_from(rest, data.cost, surcharge,
		g.mana_usage_keys(data, inst)).is_empty()


## Does [param data] print a line that may take our attackers — "tap all"
## or "can't attack" ([constant _ARRIVAL_SHAPE])? Read once per card.
## A "can't attack" that is the card's own — its Defender reminder "(This
## creature can't attack.)", "This creature can't attack unless ...",
## "Sea Serpent can't attack unless ..." — or that is about attacks on us
## ("Creatures can't attack you unless ...") touches none of our attackers
## and is not the shape (finding 2026-12-01: every Wall in the pool sent
## the attack planner round twice per main-phase action).
static func _arrival_shaped(data: CardData) -> bool:
	_shape_lock.lock()
	var known: Variant = _shaped.get(data.card_name)
	if known == null:
		if _arrival_rx == null:
			_arrival_rx = RegEx.create_from_string(_ARRIVAL_SHAPE)
		var text := data.oracle_text.to_lower().replace("’", "'")
		known = false
		for found in _arrival_rx.search_all(text):
			if found.get_string() != _CANT_ATTACK \
					or _stops_others(text, found.get_start(), data.card_name.to_lower()):
				known = true
				break
		_shaped[data.card_name] = known
	_shape_lock.unlock()
	return bool(known)


const _CANT_ATTACK := "can't attack"
## The subjects of a "can't attack" that is the card's own.
const _OWN_SUBJECTS := ["this creature", "this permanent", "this land"]


## Is the "can't attack" at [param at] of [param text] about creatures other
## than the card itself (named [param own]), attacking anyone but us? Its
## subject is the clause before it, back to the last stop.
static func _stops_others(text: String, at: int, own: String) -> bool:
	if text.substr(at + _CANT_ATTACK.length(), 4) == " you":
		return false   # "... can't attack you": attacks on us, not ours
	var head := text.substr(0, at)
	var cut := -1
	for stop in [".", "\n", "(", ";", ":", ",", "\""]:
		cut = maxi(cut, head.rfind(stop))
	var subject := head.substr(cut + 1).strip_edges()
	for name in [own, own.get_slice(",", 0)]:   # "Shauku, Endbringer" prints "Shauku"
		if subject == name or subject.ends_with(" " + name):
			return false
	for mine in _OWN_SUBJECTS:
		if subject == mine or subject.ends_with(" " + mine):
			return false
	return true


## Does the creature spell [param data] attack the turn it is cast — its
## printed haste, cast without a choice ([method _untargeted])? The
## reading [method CombatReads.cast_refusal] makes of the same body.
static func _attacks_at_once(data: CardData) -> bool:
	return data.is_creature() and data.keywords.has(Mtg.Keyword.HASTE) and _untargeted(data)


## Does [param data] print a line that stops every attack of its
## controller's — "Creatures you control can't attack." and nothing more
## (Evil Eye of Orms-by-Gore's "Non-Eye creatures ..." exempts itself)?
## The printed line, as own_goal.gd reads Peacekeeper's.
static func _stops_ours(data: CardData) -> bool:
	for line in data.oracle_text.split("\n"):
		if line.strip_edges().to_lower().replace("’", "'") == _OURS_STOPPED:
			return true
	return false


## A cast the forecast can make without choosing anything: a permanent
## that is no Aura, or a spell none of whose effects takes a target.
static func _untargeted(data: CardData) -> bool:
	if data.is_modal():
		return false
	if data.is_permanent_type():
		return data.aura_target == null
	for effect in data.spell_effects:
		if effect.target_spec != null:
			return false
	return true


## The permanents of [param pid] that leave when [param inst] is cast — a
## trigger of theirs that hears this cast (its own condition, asked of the
## cast's event) and returns or sacrifices its own source. `{id: true}`.
static func _leaving_bodies(g: MtgGame, pid: int, inst: CardInstance) -> Dictionary:
	var out := {}
	if inst.is_land() or not g.has_trigger_listener(Mtg.EventType.SPELL_CAST):
		return out
	var cast := GameEvent.new(Mtg.EventType.SPELL_CAST, {"instance": inst, "controller": pid})
	for perm in g.players[pid].battlefield:
		if not perm.is_creature() or perm.cur_abilities_silenced or perm.phased_out:
			continue
		for trig in perm.cur_triggered_abilities:
			if not trig.listens(Mtg.EventType.SPELL_CAST) or not _leaves_itself(trig.text, perm):
				continue
			if trig.condition.is_valid() and not bool(trig.condition.call(g, perm, cast)):
				continue
			out[perm.id] = true
	return out


## "return this creature to its owner's hand", "sacrifice this creature"
## (or the card's own name in either place).
static func _leaves_itself(text: String, perm: CardInstance) -> bool:
	var line := text.to_lower()
	for own in ["this creature", "this permanent", perm.data.card_name.to_lower()]:
		if line.contains("sacrifice " + own) \
				or line.contains("return %s to its owner's hand" % own):
			return true
	return false
