extends RefCounted
## THE IDLE CARDS (rules-and-AI campaign 2026-12-09, A6; [member
## AiProfile.wakes_idle_cards]). Pack 8–10 cards the fair AI held, cast for
## nothing or never used (docs/pack-8-mirage-block.md, pack-9-tempest-block.md
## and pack-10-urza-block.md, "AI review" and "Known AI limits"):
##  * A DISCARD COST outside Fallen Empires and Ice Age ([method
##    pays_discard]): [method AiPlayer._ability_available] refused every one,
##    so Survival of the Fittest, Tortured Existence, Seismic Assault, Mental
##    Discipline, Ephemeron's and Thalakos Scout's escape and the rest never
##    ran. The scorer already prices the card thrown ([method
##    AiPlayer._discard_price]); a land the land drop still wants is not
##    thrown. Two shapes had no arm: the creature tutor ([method
##    survival_option], our own registered list, never the library) and the
##    creature regrowth ([method regrowth_option], our graveyard).
##  * ENERGY VORTEX's {X} ([method vortex_option]): in our upkeep, the
##    counters set to one more than the opponent's mana — they cannot pay,
##    and take 3 at every upkeep of theirs — from mana our hand does not need.
##  * VENTIFACT BOTTLE's {X} ([method bottle_option]): charged in our main
##    phase with mana nothing else wants, when next turn's mana then casts a
##    card of our hand it could not.
##  * A SLIVER LORD ([method cast_adjustment], its own switch [member
##    AiProfile.weighs_sliver_lords]): its grant reaches both tables'
##    Slivers; it is weighed by ours against theirs.
##  * TEMPORAL ADEPT and KING CRAB ([method return_option]): a targeted
##    return of their nonland permanent — at their end step, or their best
##    blocker before our attack.
##  * OUTMANEUVER ([method outmaneuver]): cast once blocks are known when
##    the blocked attackers it frees make the attack lethal.
## Reads the public board, our own hand, graveyard and registered list only
## (docs/fair-play.md); no card is named — the roles are declared by the
## cards (`vortex_feed`, `bottle_charge`, `blocked_as_unblocked`) or read off
## the typed effect. Off, every function here answers as if it were absent.

## The Pack 8–10 sets: Mirage, Visions, Weatherlight; Tempest, Stronghold,
## Exodus; Urza's Saga, Legacy, Destiny.
const PACK_SETS: Array[String] = ["mir", "vis", "wth", "tmp", "sth", "exo", "usg", "ulg", "uds"]
## A tutor or regrowth is bought only for at least this much better a card
## than the one it throws (Evaluator points): no churning at the mana sink.
const SWAP_GAIN := 1.0
## Lands kept in hand for the next land drop while our table is below this.
const LAND_DROP_TABLE := 6


static func on(pilot) -> bool:
	return pilot.profile.wakes_idle_cards


# ------------------------------------------------------------ discard costs --

## May [param pilot] pay [param ability]'s discard cost? Only a Pack 8–10
## card's, under the knob; the hand must hold the cards (the gate's other
## checks stand); a "discard a land card" cost (Seismic Assault) keeps a
## land for the next land drop while the table is short of lands; and while the
## pilot is land-light ([method AiPlayer._land_light]) its discard keeps
## its lands, so a discard whose cheapest card is a land would throw a
## dearer card than the scorer priced — refused.
static func pays_discard(g: MtgGame, pilot, inst: CardInstance, ability: ActivatedAbility) -> bool:
	if not on(pilot) or inst.data.script_set not in PACK_SETS:
		return false
	var me := g.players[pilot.pid]
	var eligible: Array[CardInstance] = []
	for card in me.hand:
		if ability.discard_filter.is_valid() and not ability.discard_filter.call(card):
			continue
		eligible.append(card)
	if eligible.size() < ability.discard_cost + ability.random_discard_cost:
		return false
	var lands_in_hand := 0
	for card in me.hand:
		if card.is_land():
			lands_in_hand += 1
	if ability.discard_filter.is_valid() and not eligible.is_empty() \
			and eligible.all(func(c: CardInstance) -> bool: return c.is_land()):
		var table := 0
		for perm in me.battlefield:
			if perm.is_land():
				table += 1
		var keep := 1 if table < LAND_DROP_TABLE else 0
		return lands_in_hand - keep >= ability.discard_cost
	if ability.discard_cost > 0 and not ability.discard_filter.is_valid() and pilot._land_light(g):
		var cheapest: CardInstance = null
		for card in eligible:
			if cheapest == null or Evaluator.card_value(card.data) < Evaluator.card_value(cheapest.data):
				cheapest = card
		if cheapest != null and cheapest.is_land():
			return false
	return true


## Is [param ability]'s discard the thing the turn runs out of — a Pack 8–10
## card's free ability whose only cost is cards (Seismic Assault's land,
## Ephemeron's escape)? Then the gate's "costs nothing" refusal does not
## apply: the hand bounds it, and the scorer prices each card thrown.
static func spends_cards(g: MtgGame, pilot, inst: CardInstance, ability: ActivatedAbility) -> bool:
	return ability.discard_cost + ability.random_discard_cost > 0 \
		and pays_discard(g, pilot, inst, ability)


# ------------------------------------------------------------------- X sizes --

## Does an arm here size [param ability]'s {X}? (The gate in [method
## AiPlayer._ability_available] refuses every unsized X.)
static func sizes_x(pilot, ability: ActivatedAbility) -> bool:
	return on(pilot) and not ability.effects.is_empty() \
		and ability.effects[0].ai_role in [&"vortex_feed", &"bottle_charge"]


# ------------------------------------------------------------------ the arms --

## [method AiPlayer._ability_option]'s arm for these cards: null for any
## other ability (the other readers then answer), {} to refuse, or
## `{value, targets, x?, bar?}`.
static func option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Variant:
	if not on(pilot):
		return null
	var a: ActivatedAbility = s.cur_activated_abilities[index]
	if a.effects.is_empty():
		return null
	var e: EffectBase = a.effects[0]
	match e.ai_role:
		&"vortex_feed":
			return vortex_option(g, pilot, s, index, window)
		&"bottle_charge":
			return bottle_option(g, pilot, s, index, window)
	if s.data.script_set not in PACK_SETS:
		return null
	if a.discard_cost > 0 and e is SearchLibraryEffect and not (e as SearchLibraryEffect).battlefield \
			and (e as SearchLibraryEffect).description.contains("creature"):
		return survival_option(g, pilot, s, a, window)
	if a.discard_cost > 0 and e is ReturnFromGraveyardEffect:
		return regrowth_option(g, pilot, s, a, e, window)
	if e is ReturnToHandEffect and e.target_spec != null and a.effects.size() == 1 \
			and not a.sacrifice_cost and not a.sacrifice_filter.is_valid():
		return return_option(g, pilot, s, a, e, window)
	return null


## The mana [param who]'s permanents make when they untap — the reading of
## [method AiPlayer._mana_reach], for either seat. Public.
static func mana_of(g: MtgGame, who: int) -> int:
	var reach := 0
	for perm in g.players[who].battlefield:
		if perm.phased_out:
			continue
		var best := 0
		for ability in perm.cur_mana_abilities:
			var made := 0
			for pair in ability.produces:
				made += int(pair[1])
			best = maxi(best, made)
		reach += best
	return reach


## The mana [param who]'s charged counter sources keep beyond what [method
## mana_of] reads (campaign 2026-12-16, fopp; [member
## AiProfile.counts_their_mana]): a mana battery's charge counters and a
## storage land's, one mana each per [member ManaAbility.bonus_per_counter].
## Counters are public; a payment of theirs spends them (the payment's own
## pricing, [method MtgGame._counters_priced]).
static func stored_of(g: MtgGame, who: int) -> int:
	var stored := 0
	for perm in g.players[who].battlefield:
		if perm.phased_out:
			continue
		for ability in perm.cur_mana_abilities:
			if ability.any_number_counter_kind != "" and ability.bonus_per_counter > 0:
				stored += int(perm.counters.get(ability.any_number_counter_kind, 0)) \
					* ability.bonus_per_counter
				break
	return stored


## The mana our own hand asks of this turn: the dearest spell in it our
## table pays for (an X spell takes the lot).
static func hand_need(g: MtgGame, pilot, reach: int) -> int:
	var need := 0
	for card in g.players[pilot.pid].hand:
		if card.is_land():
			continue
		if card.data.cost.has_x:
			return reach
		var value := card.data.cost.mana_value()
		if value <= reach:
			need = maxi(need, value)
	return need


## ENERGY VORTEX: "{X}: Put X vortex counters on this. Activate only during
## your upkeep"; its own upkeep trigger has removed the old ones, and at the
## chosen player's upkeep it deals 3 unless they pay {1} a counter. Bought in
## our upkeep with the stack empty (the clear has resolved — counters put
## before it are lost): X = their mana + 1, which they cannot pay, when the
## mana our hand needs this turn is left; with less, the X the spare mana
## reaches (they pay it out of their own turn, or take 3); lethal whatever
## the hand wants.
static func vortex_option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Dictionary:
	var pid: int = pilot.pid
	if window != "RESPONSE" or g.active_player != pid or g.current_step() != Mtg.Step.UPKEEP \
			or not g.stack.is_empty():
		return {}
	var victim := int(s.memory.get("chosen_player", g.opponent_of(pid)))
	if victim == pid or victim < 0 or victim >= g.players.size():
		return {}
	if int(s.counters.get("vortex", 0)) > 0:
		return {}   # already fed this upkeep
	var lock := mana_of(g, victim) + 1
	if pilot.profile.counts_their_mana:
		lock += stored_of(g, victim)   # paid in one payment at their upkeep: the counters too (fopp)
	var reach: int = pilot._mana_reach(g, null)
	var lethal := g.players[victim].life <= 3
	var spare := reach if lethal else reach - hand_need(g, pilot, reach)
	var x := mini(lock, spare)
	while x > 0:
		var pay := g.ability_payment(pid, s, index, x)
		if not ManaPlanner.plan(g, pid, pay.cost, int(pay.extra), pay.usage).is_empty():
			break
		x -= 1
	if x <= 0:
		return {}
	if x >= lock:
		var worth: float = AiPlayer.LETHAL_WORTH if lethal \
			else 1.0 + float(pilot._face_damage_value(g, 3, victim))
		return {"value": worth + float(x) * 0.5, "targets": [], "x": x, "bar": AiPlayer.ABILITY_BAR_SINK}
	# A tax they may pay: the spare mana's worth, a little.
	return {"value": float(x) * 0.75 + 0.25, "targets": [], "x": x, "bar": AiPlayer.ABILITY_BAR_SINK}


## VENTIFACT BOTTLE: "{X}{1}, {T}: Put X charge counters on this. Activate
## only as a sorcery"; at our next first main phase the counters come back
## as {C} each. Charged once nothing else is cast (the main phase's last
## action), with X the most the spare mana pays — the held instant's mana
## kept — and only when that much more mana next turn casts a card of our
## hand our table could not.
static func bottle_option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Dictionary:
	var pid: int = pilot.pid
	if window != "MAIN" or g.active_player != pid or g.current_step() != Mtg.Step.MAIN2:
		return {}
	var keep := 0
	var reserve: Dictionary = pilot._held_reserve(g)
	if not reserve.is_empty():
		keep = (reserve["cost"] as ManaCost).mana_value()
	var untapped := 0
	for perm in g.players[pid].battlefield:
		if perm.tapped or perm == s:
			continue
		var best := 0
		for ability in perm.cur_mana_abilities:
			var made := 0
			for pair in ability.produces:
				made += int(pair[1])
			best = maxi(best, made)
		untapped += best
	var x := untapped - 1 - keep
	while x >= 2:
		var pay := g.ability_payment(pid, s, index, x)
		if not ManaPlanner.plan(g, pid, pay.cost, int(pay.extra), pay.usage, {s.id: true}).is_empty():
			break
		x -= 1
	if x < 2:
		return {}
	var reach: int = pilot._mana_reach(g, s)
	for card in g.players[pid].hand:
		if card.is_land():
			reach += 1
			break
	var enabled := 0.0
	for card in g.players[pid].hand:
		if card.is_land() or card.data.cost.has_x:
			continue
		var value := card.data.cost.mana_value()
		if value > reach and value <= reach + x:
			enabled = maxf(enabled, Evaluator.card_value(card.data))
	if enabled <= 0.0:
		return {}
	return {"value": 1.0 + float(x) * 0.5, "targets": [], "x": x, "bar": AiPlayer.ABILITY_BAR_SINK}


## The creature cards our OWN registered list still holds unseen: the list
## less every card of ours in hand, on the battlefield, in the graveyard and
## in exile. Never the library itself (docs/fair-play.md: the list is ours
## to read, the library's order and contents are not peeked at).
static func unseen_creature_worth(g: MtgGame, pid: int) -> float:
	var me := g.players[pid]
	var left := {}
	for card_name in me.deck_names:
		left[card_name] = int(left.get(card_name, 0)) + 1
	for zone in [me.hand, me.graveyard, me.exile]:
		for card in zone:
			if card.owner_id == pid and left.has(card.data.card_name):
				left[card.data.card_name] = int(left[card.data.card_name]) - 1
	for perm in g.all_battlefield():
		if perm.owner_id == pid and not perm.is_token and left.has(perm.data.card_name):
			left[perm.data.card_name] = int(left[perm.data.card_name]) - 1
	var best := 0.0
	for card_name in left:
		if int(left[card_name]) <= 0:
			continue
		var data := CardRegistry.get_card(String(card_name))
		if data == null or not data.is_creature():
			continue
		best = maxf(best, Evaluator.card_value(data))
	return best


## The cheapest card [param a]'s filtered discard can throw — the card the
## cost question answers with ([method AiPlayer.answer_card], the lowest
## worth) and [method AiPlayer._discard_price] charges.
static func cheapest_thrown(g: MtgGame, pid: int, a: ActivatedAbility) -> float:
	var low := INF
	for card in g.players[pid].hand:
		if a.discard_filter.is_valid() and not a.discard_filter.call(card):
			continue
		low = minf(low, Evaluator.card_value(card.data))
	return low


## SURVIVAL OF THE FITTEST ("Discard a creature card: search your library
## for a creature card"): worth the best creature card our list still holds
## unseen, bought only when that beats the creature card thrown by
## [constant SWAP_GAIN]; in our main phase or at their end step.
static func survival_option(g: MtgGame, pilot, _s: CardInstance, a: ActivatedAbility, window: String) -> Dictionary:
	if window not in ["MAIN", "SINK"]:
		return {}
	var pid: int = pilot.pid
	if g.players[pid].library.is_empty():
		return {}
	var thrown := cheapest_thrown(g, pid, a)
	var fetched := unseen_creature_worth(g, pid)
	if thrown == INF or fetched - thrown < SWAP_GAIN:
		return {}
	return {"value": fetched, "targets": []}


## TORTURED EXISTENCE ("Discard a creature card: return target creature
## card from your graveyard to your hand"): the best creature card of our
## graveyard, when it beats the creature card thrown by [constant
## SWAP_GAIN]; in our main phase or at their end step.
static func regrowth_option(g: MtgGame, pilot, s: CardInstance, a: ActivatedAbility,
		e: EffectBase, window: String) -> Dictionary:
	if window not in ["MAIN", "SINK"] or e.target_spec == null:
		return {}
	var pid: int = pilot.pid
	var thrown := cheapest_thrown(g, pid, a)
	if thrown == INF:
		return {}
	var best: CardInstance = null
	for ref in e.target_spec.legal_targets(g, s):
		if ref.is_player:
			continue
		var card := g.find_instance(ref.instance_id)
		if card == null or card.owner_id != pid or card.zone != Mtg.Zone.GRAVEYARD:
			continue
		if best == null or Evaluator.card_value(card.data) > Evaluator.card_value(best.data):
			best = card
	if best == null or Evaluator.card_value(best.data) - thrown < SWAP_GAIN:
		return {}
	return {"value": Evaluator.card_value(best.data), "targets": [TargetRef.card(best)]}


## A TARGETED RETURN of a permanent to its owner's hand (Temporal Adept) or
## to the top of its library (King Crab, a [ReturnToHandEffect] in the AI's
## eyes): never ours, never a land. At their end step, their dearest
## permanent — half its worth back in hand (a token: all of it; a card put
## on their library is also the draw it costs them); in our first main
## phase, their dearest untapped creature when we mean to attack, so it
## blocks nothing. Null — the other readers' say — at any other moment or
## with nothing of theirs to return.
static func return_option(g: MtgGame, pilot, s: CardInstance, _a: ActivatedAbility,
		e: EffectBase, window: String) -> Variant:
	var pid: int = pilot.pid
	var before_attack: bool = window == "MAIN" and g.active_player == pid \
		and g.current_step() == Mtg.Step.MAIN1 and pilot._has_attackers(g)
	if window != "SINK" and not before_attack:
		return null
	var to_library := e.describe().to_lower().contains("top of")
	var best := {}
	for ref in e.target_spec.legal_targets(g, s):
		if ref.is_player:
			continue
		var victim := g.find_instance(ref.instance_id)
		if victim == null or victim.controller_id == pid or victim.is_land() \
				or victim.zone != Mtg.Zone.BATTLEFIELD:
			continue
		if before_attack and (not victim.is_creature() or victim.tapped):
			continue
		var worth: float = pilot._victim_value(g, victim)
		var value := worth if victim.is_token else worth * (0.8 if to_library else 0.5)
		if before_attack:
			value += 1.0
		if best.is_empty() or value > float(best["value"]):
			best = {"value": value, "targets": [ref]}
	return null if best.is_empty() else best


# ------------------------------------------------------------------- casting --

## THE SLIVER LORD ([method AiPlayer._try_cast_best]'s price of a cast): a
## Sliver whose static reaches "All Sliver creatures" / "All Slivers" — or
## whose trigger watches "a Sliver" — hands its grant to every Sliver on the
## battlefield, the opponent's too (cards/sets/tmp/_slivers.gd). While they
## have a Sliver, the grant is counted for itself and each Sliver of ours
## and charged for each of theirs; a lord that arms more of theirs than ours
## comes out below its printed worth, at or under nothing it is not cast.
## 0.0 for every other card and with no Sliver of theirs on the table.
static func cast_adjustment(g: MtgGame, pilot, inst: CardInstance) -> float:
	if not pilot.profile.weighs_sliver_lords or not inst.data.is_creature() \
			or not inst.has_subtype("sliver"):
		return 0.0
	var pid: int = pilot.pid
	var total := 0.0
	for st in inst.data.static_abilities:
		total += _sliver_grant(g, pid, st.text)
	for trig in inst.data.triggered_abilities:
		if trig.text.contains("Whenever a Sliver"):
			total += _sliver_grant(g, pid, "All Sliver creatures have it.")
	return total


## One "All Sliver ..." line's worth to us: per Sliver it reaches, ours
## (and the new one) plus, theirs minus. 0.0 for any other line, and while
## they have no Sliver it reaches.
static func _sliver_grant(g: MtgGame, pid: int, text: String) -> float:
	var creatures_only := text.begins_with("All Sliver creatures")
	if not creatures_only and not text.begins_with("All Slivers"):
		return 0.0
	var ours := 1
	var theirs := 0
	for perm in g.all_battlefield():
		if perm.phased_out or not perm.has_subtype("sliver") \
				or (creatures_only and not perm.is_creature()):
			continue
		if perm.controller_id == pid:
			ours += 1
		else:
			theirs += 1
	if theirs == 0:
		return 0.0
	return _grant_worth(text) * float(ours - theirs)


## What one Sliver gains from a grant line: +1/+1 its two points, a keyword
## its [constant Evaluator.KEYWORD_VALUE], haste nothing (a Sliver already
## on the battlefield has no use for it), anything else (shroud, a granted
## ability, Spined Sliver's trigger) one point.
static func _grant_worth(text: String) -> float:
	var lower := text.to_lower()
	if lower.contains("get +1/+1"):
		return 2.0
	if lower.contains("have haste"):
		return 0.0
	for pair in [["flying", Mtg.Keyword.FLYING], ["first strike", Mtg.Keyword.FIRST_STRIKE],
			["trample", Mtg.Keyword.TRAMPLE]]:
		if lower.contains("have " + String(pair[0])):
			return float(Evaluator.KEYWORD_VALUE.get(pair[1], 1.0))
	return 1.0


# ---------------------------------------------------------------- Outmaneuver --

## OUTMANEUVER ("X target blocked creatures assign their combat damage this
## turn as though they weren't blocked", role `blocked_as_unblocked`): on
## our attack once blocks are known, cast with the smallest X whose freed
## attackers, with the unblocked ones, deal the defender's life — an
## attacker a first-striking blocker kills first frees nothing. "" when it
## is not lethal or not payable. Reached from [method
## UrzaSpells.respond].
static func outmaneuver(g: MtgGame, pilot, inst: CardInstance, e: EffectBase) -> String:
	if not on(pilot):
		return ""
	var pid: int = pilot.pid
	if g.active_player != pid or g.combat.attackers.is_empty():
		return ""
	var defender := g.opponent_of(pid)
	var unblocked := 0
	var freed: Array = []   # [power, ref]
	for id in g.combat.attackers:
		var attacker := g.find_instance(int(id))
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD or attacker.cur_power <= 0:
			continue
		if not g.combat.was_blocked(g.combat.band_of(attacker.id)):
			unblocked += attacker.cur_power
			continue
		if _struck_first(g, attacker):
			continue
		var ref := TargetRef.card(attacker)
		if not g.target_legal_at(e.target_spec, ref, inst, 0):
			continue
		freed.append([attacker.cur_power, ref])
	freed.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]))
	var life := g.players[defender].life
	var total := unblocked
	var targets: Array = []
	for row in freed:
		if total >= life:
			break
		total += int(row[0])
		targets.append(row[1])
	if targets.is_empty() or total < life:
		return ""
	var x := targets.size()
	# A charged battery's counters, as the spell's payment spends them (mana_stores.gd).
	if ManaPlanner.plan_from(pilot.MANA_STORES.judged_rows(g, pilot, ManaPlanner.sources(g, pid)),
			g.spell_cost_for(pid, inst.data, x), g.spell_surcharge(pid, inst.data),
			g.mana_usage_keys(inst.data, inst)).is_empty():
		return ""
	return pilot._cast_response(g, inst, targets, 0, "cast %s" % inst.data.card_name, x)


## Does a first-striking blocker of [param attacker] kill it before it
## deals its damage (it has no first strike of its own)?
static func _struck_first(g: MtgGame, attacker: CardInstance) -> bool:
	if attacker.has_keyword(Mtg.Keyword.FIRST_STRIKE):
		return false
	var first := 0
	for blocker_id in g.combat.blockers_of(attacker.id):
		var blocker := g.find_instance(int(blocker_id))
		if blocker != null and blocker.has_keyword(Mtg.Keyword.FIRST_STRIKE) \
				and not g.blocker_sits_out(blocker):   # tapped, 1997
			first += maxi(blocker.cur_power, 0)
	return first > 0 and first >= attacker.cur_toughness - attacker.damage
