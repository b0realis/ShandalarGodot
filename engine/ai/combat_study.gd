class_name AiCombatStudy
extends RefCounted
## [QoL] A bounded combat study over a public, precomputed CombatSearch model.
## Whole assignments compete: damage, casualties, gang blocks, first strike,
## trample and the survivors' counterattack. No hidden zones or game RNG.

var model: CombatSearch
var budget := 1500
var nodes := 0
var ours_attacks := true
var counterattack := true
var chump_threshold := 6
var damage_only := false
## At most one affordable, known pump from our own hand, on one body.
## Each alternative is a flat model; no game or hidden-card references.
var responses: Array[Dictionary] = []
## THE NEXT SWING (campaign 2026-12-08, [member
## AiProfile.minds_the_next_swing]) — read only while defending ([member
## ours_attacks] false). [member threat_rest] is the power their creatures
## OUTSIDE this combat could swing with on their next turn, -1 for the line
## switched off; [member threat_pow] is, per attacker of theirs in the
## model, the power it swings with then if it lives (0: it cannot attack).
## An answer that leaves our life, its throwaway blocks taken back, at or
## below what survives of that swing is a desperate one: its chumps are
## not surcharged, and every point of damage that lands at or under the
## line costs [constant THREAT_POINT].
var threat_rest := -1
var threat_pow := PackedInt32Array()
## ONE BODY ON SEVERAL ATTACKERS (campaign 2026-12-10, [member
## AiProfile.reads_several_blocks]): the defending side's bodies that may
## block more than one attacker take on further ones in every answer
## ([method CombatSearch.several_blocks]), as its declaration would. Set by
## [method AiPlayer._studied_attack] and [method AiPlayer._studied_exchange]
## (the counterattack's reply copies it); off for the block declaration's own
## study, which `MultiBlocks.extend` follows in the live declaration.
var several := false
## A point of life lost at or under the next swing's line, in stat points:
## more than any one body is worth, so a block that keeps such a point is
## made at any price (the owner: "ai should try to block!"), and far below
## [constant CombatSearch.LOSS], so losing the game still ranks last.
const THREAT_POINT := 100.0
var _limit := 0
var _best: Dictionary = {}
## Per model (instance id): exchange outcomes and gang orders by
## [method _key] (smoothness campaign 2026-12-01: an int key per model,
## not a formatted string per lookup — the same tables, the same answers).
var _outcomes: Dictionary = {}
var _orders: Dictionary = {}
var _otab: Dictionary = {}       # [member _outcomes] of [member model]
var _gtab: Dictionary = {}       # [member _orders] of [member model]
var _tab_id := 0                 # the model they are for
var _tab_ours := true            # ...and the side that attacks
var _can_block := PackedInt64Array()   # per attacker: who may block it
var _free_mask := 0              # who is free to block in this answer
var _reply: AiCombatStudy = null    # the counterattack's study, reused
var _swings: Dictionary = {}     # their attackers' mask -> moves
var _replies: Dictionary = {}    # (theirs, ours, allowance) -> [value, nodes]


func _init(p_model: CombatSearch) -> void:
	model = p_model


func best_attack() -> int:
	nodes = 0
	ours_attacks = true
	var eligible := 0
	var forced := 0
	for i in model.size_ours():
		if model.a_can_attack[i] != 0 and model.a_pow[i] > 0: eligible |= 1 << i
		if model.a_forced[i] != 0: forced |= 1 << i
	var moves := model._subsets_of(eligible, forced)
	var best_mask := forced
	var best_value := -INF
	var slice := maxi(1, budget / maxi(moves.size(), 1))
	for mask in moves:
		if nodes >= budget: break
		var result := blocks(mask, mini(slice, budget - nodes))
		if float(result["value"]) > best_value + 0.000001:
			best_value = float(result["value"])
			best_mask = mask
	return best_mask


## Block maps use model indices: defender -> attacker. Their best answer
## minimises the attacking side's gain, rather than ranking each body alone.
func blocks(attack_mask: int, allowance := -1) -> Dictionary:
	return _best_blocks(attack_mask, allowance).duplicate(true)


## [method blocks] without the copy: the study's own result, read at once.
func _best_blocks(attack_mask: int, allowance := -1) -> Dictionary:
	_use_model(model)
	# Who may block this time (a counterattack frees our survivors anew).
	_free_mask = 0
	var defenders := model.size_theirs() if ours_attacks else model.size_ours()
	for defender in defenders:
		if (model.d_free[defender] if ours_attacks else model.a_free[defender]) != 0:
			_free_mask |= 1 << defender
	_limit = mini(budget, nodes + (budget if allowance < 0 else allowance))
	# The answer with no blocks is fixed with the model: kept, read only.
	var fallbacks: Dictionary = _gtab[-3 if ours_attacks else -4]
	# (The extra blocks read who is free to block: their answer is keyed by it.)
	var fallback_key := Vector3i(attack_mask, chump_threshold, _free_mask if several else 0)
	var fallback: Dictionary = fallbacks.get(fallback_key, {})
	if fallback.is_empty():
		fallback = _exchange_result(attack_mask, {})
		fallbacks[fallback_key] = fallback
	_best = {"value": INF}
	var attackers: Array[int] = []
	var n := model.size_ours() if ours_attacks else model.size_theirs()
	for i in n:
		if attack_mask & (1 << i): attackers.append(i)
	_assign(attackers, 0, 0, {}, attack_mask)
	return fallback if is_inf(float(_best["value"])) else _best


## Make [param m] the model, with its tables.
func _use_model(m: CombatSearch) -> void:
	model = m
	var id := m.get_instance_id()
	if id == _tab_id and ours_attacks == _tab_ours:
		return
	_tab_id = id
	_tab_ours = ours_attacks
	if not _outcomes.has(id):
		_outcomes[id] = {}
		_orders[id] = {}
	_otab = _outcomes[id]
	_gtab = _orders[id]
	# Per attacker: the bodies that may legally block it — fixed with the
	# model (kept beside its gang orders under a key no gang uses).
	var side := -1 if ours_attacks else -2
	var known: Variant = _gtab.get(side)
	if known == null:
		var rows := PackedInt64Array()
		var attackers := m.size_ours() if ours_attacks else m.size_theirs()
		var defenders := m.size_theirs() if ours_attacks else m.size_ours()
		for attacker in attackers:
			var bits := 0
			for defender in defenders:
				var cell := attacker * m.size_theirs() + defender if ours_attacks \
					else defender * m.size_theirs() + attacker
				if (m.block_ours[cell] if ours_attacks else m.block_theirs[cell]) != 0:
					bits |= 1 << defender
			rows.append(bits)
		known = rows
		_gtab[side] = rows
		_gtab[side - 2] = {}   # [method _best_blocks]' answers with no blocks
	_can_block = known


## One exchange's key in this model's tables: who attacks, which side, and
## the mask of the bodies blocking it.
func _key(attacker: int, mask: int) -> int:
	return (attacker * 2 + (1 if ours_attacks else 0)) * 4294967296 + mask


func _assign(attackers: Array[int], index: int, used: int,
		assignments: Dictionary, mask: int) -> void:
	if nodes >= _limit: return
	if index >= attackers.size():
		var result := _evaluate(mask, assignments, true)
		if is_inf(float(_best["value"])) or _prefers(result, _best, false) \
				or (is_equal_approx(float(result["value"]), float(_best["value"]))
					and int(result["damage"]) == int(_best.get("damage", -1))
					and assignments.size() < _best.get("blocks", {}).size()):
			result["blocks"] = assignments.duplicate()   # kept: a copy of the walk's map
			_best = result
		return
	var attacker := attackers[index]
	# The free bodies that may legally block it and are not yet blocking.
	var legal_mask := _free_mask & int(_can_block[attacker]) & ~used
	var choices: Variant = _gtab.get(_key(attacker, legal_mask))
	if choices == null:
		var legal: Array[int] = []
		var count := model.size_theirs() if ours_attacks else model.size_ours()
		for defender in count:
			if legal_mask & (1 << defender): legal.append(defender)
		choices = _ordered_gangs(attacker, legal, legal_mask)
	# Visit promising exchanges first, but score complete assignments. Every
	# blocker has one shared bit: it cannot answer two attackers at once —
	# a body that may block several takes its extra attackers when the
	# complete assignment is scored ([method _several_of]).
	for gang in (choices as Array):
		if nodes >= _limit: break
		var taken := used
		for defender in gang:
			taken |= 1 << int(defender)
			assignments[int(defender)] = attacker
		_assign(attackers, index + 1, taken, assignments, mask)
		for defender in gang: assignments.erase(int(defender))


func _ordered_gangs(attacker: int, legal: Array[int], legal_mask: int) -> Array:
	var key := _key(attacker, legal_mask)
	var known: Variant = _gtab.get(key)
	if known != null: return known
	var choices: Array = [[]]
	choices.append_array(model._gangs_of(legal, model.gang_bounds(attacker, ours_attacks)))
	# Ranked by the exchange each gives, as positions over one value list:
	# the same comparisons as ranking the gangs themselves, so the same order.
	var values := PackedFloat64Array()
	var ranked: Array[int] = []
	for i in choices.size():
		values.append(_exchange(attacker, choices[i]))
		ranked.append(i)
	ranked.sort_custom(func(a: int, b: int) -> bool: return values[a] < values[b])
	var out: Array = []
	for i in ranked: out.append(choices[i])
	_gtab[key] = out
	return out


func _outcome(attacker: int, gang: Array) -> Array:
	var mask := 0
	for defender in gang: mask |= 1 << int(defender)
	return _outcome_of(attacker, gang, mask)


## [method _outcome] with the gang's [param mask] already known.
func _outcome_of(attacker: int, gang: Array, mask: int) -> Array:
	var key := _key(attacker, mask)
	var known: Variant = _otab.get(key)
	if known == null:
		known = model.resolve_block(attacker, gang, ours_attacks)
		_otab[key] = known
	return known


func _exchange(attacker: int, gang: Array) -> float:
	var outcome := _outcome(attacker, gang)
	var value := -_attacker_value(attacker) if bool(outcome[0]) else 0.0
	for defender in gang:
		if int(outcome[1]) & (1 << int(defender)):
			value += _defender_value(int(defender))
	return value + CombatSearch._fdv(model.lost(int(outcome[2]), ours_attacks), _defender_life()) \
		+ model.hit_of(attacker, int(outcome[2]), ours_attacks)


func _evaluate(mask: int, assignments: Dictionary, count_node: bool) -> Dictionary:
	if count_node: nodes += 1
	var result := _exchange_result(mask, assignments)
	var base := model
	for response in responses:
		if nodes >= _limit: break
		var target := int(response["target"])
		if ours_attacks and not (mask & (1 << target)): continue
		if not ours_attacks and not assignments.has(target): continue
		nodes += 1
		_use_model(response["model"])
		var alternative := _exchange_result(mask, assignments)
		# A card is spent only when it changes the exchange enough to pay
		# for it. Winning now outranks that opportunity cost.
		if absf(float(alternative["value"])) < CombatSearch.LOSS:
			alternative["value"] += -float(response["cost"]) if ours_attacks \
				else float(response["cost"])
		if _prefers(alternative, result, ours_attacks):
			result = alternative
			result["trick_target"] = target
	_use_model(base)
	# Pump spells expire before the reply. Only casualties carry forward;
	# the counterattack reads the unmodified public model.
	if ours_attacks and counterattack and count_node and nodes < _limit \
			and int(result["damage"]) < _defender_life():
		var ours := 0
		var theirs := 0
		for i in model.size_ours():
			if not (int(result["attacker_dead"]) & (1 << i)) and model.a_free[i] != 0 \
					and (not (mask & (1 << i)) or model.a_vigilant[i] != 0):
				ours |= 1 << i
		for i in model.size_theirs():
			if not (int(result["defender_dead"]) & (1 << i)) and model.d_can_attack[i] != 0:
				theirs |= 1 << i
		result["value"] += _counterattack_value(theirs, ours, mini(24, _limit - nodes))
	return result


func _prefers(a: Dictionary, b: Dictionary, maximize: bool) -> bool:
	if damage_only and int(a["damage"]) != int(b["damage"]):
		return int(a["damage"]) > int(b["damage"]) if maximize \
			else int(a["damage"]) < int(b["damage"])
	return float(a["value"]) > float(b["value"]) + 0.000001 if maximize \
		else float(a["value"]) < float(b["value"]) - 0.000001


func _exchange_result(mask: int, assignments: Dictionary) -> Dictionary:
	var value := 0.0
	var damage := 0
	var attacker_dead := 0
	var defender_dead := 0
	var chump_damage := 0
	var chump_value := 0.0
	var count := model.size_ours() if ours_attacks else model.size_theirs()
	var attacker_values := model.a_val if ours_attacks else model.d_val
	var defender_values := model.d_val if ours_attacks else model.a_val
	var life := _defender_life()
	# The extra blocks of the defending side's multi-blockers (campaign
	# 2026-12-10): each such body resolves as one body on several.
	var extra := _several_of(mask, assignments)
	var covered := 0
	for body in extra:
		covered |= int(extra[body])
		var fight := model.resolve_several(int(body), int(extra[body]), ours_attacks)
		var gone := int(fight[0])
		attacker_dead |= gone
		for i in count:
			if gone & (1 << i): value -= attacker_values[i]
		if bool(fight[1]): defender_dead |= 1 << int(body)
		damage += int(fight[2])
		if gone == 0 and bool(fight[1]):   # a throwaway block, as below
			var unblocked := 0
			for i in count:
				if int(extra[body]) & (1 << i): unblocked += int(_outcome_of(i, [], 0)[2])
			chump_damage += maxi(unblocked - int(fight[2]), 0)
			chump_value += defender_values[int(body)]
	for attacker in count:
		if not (mask & (1 << attacker)) or (covered & (1 << attacker)): continue
		var gang: Array[int] = []
		var gang_mask := 0
		for defender in assignments:
			if int(assignments[defender]) == attacker:
				gang.append(int(defender))
				gang_mask |= 1 << int(defender)
		var outcome := _outcome_of(attacker, gang, gang_mask)
		if bool(outcome[0]):
			attacker_dead |= 1 << attacker
			value -= attacker_values[attacker]
		defender_dead |= int(outcome[1])
		damage += int(outcome[2])
		value += model.hit_of(attacker, int(outcome[2]), ours_attacks)   # what the hit takes besides life (issue #58)
		# Throwaway blocks are a last resort, not a way to cash every
		# small body in for life while comfortably ahead of lethal.
		if not bool(outcome[0]) and gang_mask != 0 \
				and (int(outcome[1]) & gang_mask) == gang_mask:
			chump_damage += maxi(int(_outcome_of(attacker, [], 0)[2])
				- int(outcome[2]), 0)
			for d in gang: chump_value += defender_values[d]
	for defender in (model.size_theirs() if ours_attacks else model.size_ours()):
		if defender_dead & (1 << defender): value += defender_values[defender]
	if ours_attacks and model.their_floor > 0 and not damage_only:   # an Ali from Cairo of theirs (issue #44)
		chump_damage = model.lost(damage + chump_damage, true) - model.lost(damage, true)
		damage = model.lost(damage, true)
	value += CombatSearch._fdv(damage, life)
	# THE NEXT SWING (campaign 2026-12-08): see [member threat_rest].
	var threat := _threat_after(attacker_dead)
	var threatened := threat >= 0 and life - damage - chump_damage <= threat
	if threatened:
		value += THREAT_POINT * float(mini(damage, maxi(threat - (life - damage) + 1, 0)))
	if life - damage - chump_damage > chump_threshold and not threatened:
		value += chump_value * 2.0
		# ...AND THE LIFE IT SAVED IS NO SAVING up here (bug hunt
		# 2026-10-21): the surcharge alone left a small body cheaper than
		# a big hit — a Soul Warden (3 x 2.0) against a Craw Wurm's 6 at
		# 20 life (7.8) — and the Sorcerer and the Wizard chump-blocked
		# with it, "a way to cash every small body in for life" exactly.
		# Above the panic line the face damage a throwaway block stops is
		# counted as taken, so the block is never the better line.
		value += CombatSearch._fdv(damage + chump_damage, life) \
			- CombatSearch._fdv(damage, life)
	if model.board_terms():
		value += _board_terms(attacker_dead, defender_dead, damage)   # 1997's terms (A5)
	if damage >= life:
		value = CombatSearch.LOSS
	# "blocks" is the walk's own map: [method _assign] copies it into the
	# result it keeps; every other result is read and dropped at once.
	return {"value": value, "damage": damage, "blocks": assignments,
		"attacker_dead": attacker_dead, "defender_dead": defender_dead}


## [method CombatSearch.several_blocks] for the answer [param assignments]
## (defender -> attacker) to the attack [param mask], when [member several]
## is on and the defending side has such a body; the lethal count
## ([member damage_only]) asks what the body can stop.
func _several_of(mask: int, assignments: Dictionary) -> Dictionary:
	if not several or (model.several_bodies(ours_attacks) & _free_mask) == 0:
		return {}
	var gangs := PackedInt64Array()
	gangs.resize(model.size_ours() if ours_attacks else model.size_theirs())
	gangs.fill(0)
	for defender in assignments:
		gangs[int(assignments[defender])] |= 1 << int(defender)
	return model.several_blocks(mask, gangs, _free_mask, ours_attacks, damage_only)


## THE 1997 BOARD TERMS (campaign 2026-12-09, A5): what an exchange that
## kills [param attacker_dead] and [param defender_dead] (bit masks over
## each side's model rows) and lands [param damage] adds, from the
## attacking side's seat, under the model's three weights ([member
## CombatSearch.life_by_creatures], [member
## CombatSearch.empty_board_penalty], [member CombatSearch.mana_by_color]
## — [method Evaluator.board_terms_1997]'s, read per exchange):
##
##  * the defender's life weighted by its creature count, less the plain
##    points [method CombatSearch._fdv] already prices — and the
##    attacking side's own life, devalued by the attackers it loses;
##  * a side the exchange leaves with no creature is charged the penalty;
##  * a dying mana creature costs its side its colour mana share.
##
## The counts are the whole battlefield's at the model's making; a
## counterattack read inside the same study sees them unmoved.
func _board_terms(attacker_dead: int, defender_dead: int, damage: int) -> float:
	var n_att := model.my_creatures if ours_attacks else model.their_creatures
	var n_def := model.their_creatures if ours_attacks else model.my_creatures
	var l_att := model.my_life if ours_attacks else model.their_life
	var l_def := _defender_life()
	var k_att := _bits(attacker_dead)
	var k_def := _bits(defender_dead)
	var value := 0.0
	var w := model.life_by_creatures
	if w != 0.0:
		value += Evaluator.weighted_life(l_def, n_def, w) \
			- Evaluator.weighted_life(maxi(l_def - damage, 0), maxi(n_def - k_def, 0), w) \
			- float(mini(damage, maxi(l_def, 0)))
		value -= Evaluator.weighted_life(l_att, n_att, w) \
			- Evaluator.weighted_life(l_att, maxi(n_att - k_att, 0), w)
	if model.empty_board_penalty != 0.0:
		if n_def > 0 and n_def - k_def <= 0:
			value += model.empty_board_penalty
		if n_att > 0 and n_att - k_att <= 0:
			value -= model.empty_board_penalty
	if model.mana_by_color != 0.0:
		var att_mana := model.a_mana if ours_attacks else model.d_mana
		var def_mana := model.d_mana if ours_attacks else model.a_mana
		for i in att_mana.size():
			if attacker_dead & (1 << i):
				value -= model.mana_by_color * att_mana[i]
		for i in def_mana.size():
			if defender_dead & (1 << i):
				value += model.mana_by_color * def_mana[i]
	return value


static func _bits(mask: int) -> int:
	var n := 0
	while mask != 0:
		mask &= mask - 1
		n += 1
	return n


## What their next swing could deal once [param attacker_dead] (their
## attackers this combat kills) are gone: -1 with the line off, or when
## we are the attacker.
func _threat_after(attacker_dead: int) -> int:
	if ours_attacks or threat_rest < 0:
		return -1
	var threat := threat_rest
	for i in mini(threat_pow.size(), model.size_theirs()):
		if not (attacker_dead & (1 << i)):
			threat += threat_pow[i]
	return threat


func _counterattack_value(theirs: int, ours: int, allowance: int) -> float:
	var attackers: Array[int] = []
	for i in model.size_theirs():
		if theirs & (1 << i): attackers.append(i)
	if attackers.is_empty() or allowance <= 0: return 0.0
	# THE SAME REPLY, ONCE (smoothness campaign 2026-12-01): the reply is a
	# pure function of who swings back, who is left to block and the
	# allowance — many leaves of one study leave the same two boards — so
	# its value and the nodes it spent are kept and counted again.
	var memo_key := Vector3i(theirs, ours, allowance)
	var known: Variant = _replies.get(memo_key)
	if known != null:
		nodes += int(known[1])
		return float(known[0])
	var old_free := model.a_free.duplicate()
	for i in model.size_ours(): model.a_free[i] = 1 if ours & (1 << i) else 0
	# The model's damage characteristics are fixed for this study. Share
	# public exchange/order memo tables across reply searches, not across
	# real game decisions. Legality keys include the available blocker mask.
	# One reply study serves every leaf: fresh counters, the same tables.
	if _reply == null:
		_reply = AiCombatStudy.new(model)
		_reply._outcomes = _outcomes
		_reply._orders = _orders
		_reply.ours_attacks = false
		_reply.counterattack = false
	var reply := _reply
	reply.model = model
	reply.several = several
	reply.nodes = 0
	reply.chump_threshold = chump_threshold
	reply.budget = allowance
	var moves: Array = _swings.get(theirs, [])
	if moves.is_empty():
		moves = model._their_subsets(attackers)
		_swings[theirs] = moves
	var slice := maxi(1, allowance / maxi(moves.size(), 1))
	var worst := 0.0
	for move in moves:
		if reply.nodes >= allowance: break
		var mask := 0
		for i in move: mask |= 1 << int(i)
		var answer := reply._best_blocks(mask, slice)
		worst = maxf(worst, float(answer["value"]))
	model.a_free = old_free
	nodes += reply.nodes
	_replies[memo_key] = [-worst, reply.nodes]
	return -worst


func _attacker_value(index: int) -> float:
	return model.a_val[index] if ours_attacks else model.d_val[index]


func _defender_value(index: int) -> float:
	return model.d_val[index] if ours_attacks else model.a_val[index]


func _defender_life() -> int:
	return model.their_life if ours_attacks else model.my_life
