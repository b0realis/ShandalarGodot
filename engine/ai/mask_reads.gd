extends RefCounted
## THE MASK (round 6, 2026-11-28) — "{X}: You may choose a creature card in
## your hand whose mana cost could be paid by … the mana you spent on {X}.
## If you do, … put it onto the battlefield face down as a 2/2"
## (Illusionary Mask). Read by its shape ([method is_mask]): an {X}
## ability that keeps the record of the mana that paid it and prints "a
## creature card in your hand" and "face down". No card is named.
##
## WHAT THE MASK IS FOR, in this engine: the creature is PUT onto the
## battlefield, never cast — so no counterspell has a say, and nothing the
## table takes for a cast is taken (own_goal.gd, "the cast taxes": the
## life, the card, the mana, the land, the counter by name or by kind).
## What it costs: face down the creature is a 2/2 with no abilities until
## it deals or is dealt damage or becomes tapped — it has no arrival (no
## "when this enters", no counters it enters with, no copy), no haste on
## the turn it lands, and the pilot's own combat reads it as the 2/2.
##
## SO THE RULE: the cast is the default, and the cast pass comes first.
## A creature goes through the Mask instead
##   * when the table would take something for its cast, or counter it
##     ([method OwnGoal.cast_toll_on]) — whether or not the cast would
##     have been made; or
##   * when the other side shows a counter ([method counter_shows]): two
##     open blue sources, or one and the mana for a counterspell that lies
##     in their graveyard. Open mana is a public threat, not proof
##     (docs/fair-play.md) — and the Mask costs the same mana;
## and only a creature that loses nothing by it ([method plain]), that
## nothing but the cast itself objects to ([method _wanted]), and that the
## Mask's own bill covers: X is its mana value, and [method
## MtgGame.ability_payment] must quote its coloured mana (a colourless
## cost needs none) and be payable. The cast of such a creature is then
## refused ([method refusal]) so the Mask gets it; the resolution's
## question — which creature — is answered with the dearest one offered
## ([method pick]).
##
## FAIR PLAY: the bill at X > 0 reads the payer's hand, and is asked here
## about the pilot's own Mask alone. The counter is read off their open
## mana (through our seat) and their graveyard.
##
## Behind [member AiProfile.forecasts_tactics]: the gate off never
## activates a Mask, as before.

const REASON := "the Mask puts it onto the battlefield instead"
const QUESTION := "face down"


## Is [param ability] the Mask's shape?
static func is_mask(ability: ActivatedAbility) -> bool:
	if not ability.cost.has_x or not ability.record_mana_spent \
			or not ability.x_payment_shapes.is_valid():
		return false
	var line := String(ability.text).to_lower()
	return line.contains("creature card in your hand") and line.contains("face down")


## May the pilot size this ability's X ([method AiPlayer._ability_available])?
static func sizes_x(pilot, ability: ActivatedAbility) -> bool:
	return pilot.profile.forecasts_tactics and is_mask(ability)


## `[permanent, ability index]` of a Mask the pilot can activate now, or [].
static func usable(g: MtgGame, pilot) -> Array:
	var pid: int = pilot.pid
	if g.active_player != pid or not g.stack.is_empty() \
			or not Mtg.is_main_step(g.current_step()):
		return []
	var bans := g.has_activation_bans()
	for perm in g.players[pid].battlefield:
		if perm.phased_out or perm.face_down:
			continue
		for index in perm.cur_activated_abilities.size():
			var ability: ActivatedAbility = perm.cur_activated_abilities[index]
			if not is_mask(ability):
				continue
			if ability.activation_condition.is_valid() \
					and String(ability.activation_condition.call(g, perm)) != "":
				continue
			if bans and g.activation_ban_reason(pid, perm, ability, false) != "":
				continue
			if pilot._ability_available(g, perm, index, true):
				return [perm, index]
	return []


## Does [param data], a creature card, lose nothing by landing face down?
static func plain(data: CardData) -> bool:
	if not data.is_creature() or data.cost.has_x \
			or not data.enters_with_counters.is_empty() or data.enters_tapped \
			or not data.enters_as_copy.is_empty() or data.as_enters.is_valid() \
			or data.entry_condition.is_valid() or data.entry_payment.is_valid() \
			or data.keywords.has(Mtg.Keyword.HASTE):
		return false
	for trig in data.triggered_abilities:
		if trig.listens(Mtg.EventType.ENTERS_BATTLEFIELD):
			return false
	return true


## The X that puts [param card] through [param mask]'s ability
## [param index], or 0 when the Mask's bill would not cover it or cannot
## be paid.
static func bill_x(g: MtgGame, pilot, mask: CardInstance, index: int, card: CardInstance) -> int:
	var pid: int = pilot.pid
	var cost: ManaCost = card.data.cost
	var x := cost.mana_value()
	if x <= 0 or g.not_for_ante_refusal(card) != "":
		return 0
	var ability: ActivatedAbility = mask.cur_activated_abilities[index]
	if ability.x_condition.is_valid() and ability.x_condition.call(g, mask, x, []) != "":
		return 0
	var bill: Dictionary = g.ability_payment(pid, mask, index, x)
	var quoted: ManaCost = bill["cost"]
	for color in cost.colored:
		if int(quoted.colored.get(color, 0)) < int(cost.colored[color]):
			return 0
	if ManaPlanner.plan(g, pid, quoted, int(bill["extra"]), bill["usage"],
			pilot._tap_spared(mask, ability)).is_empty() \
			and not g.players[pid].mana_pool.can_pay(quoted, int(bill["extra"]), bill["usage"]):
		return 0
	return x


## Does the other side show a counter (the head's second case)?
static func counter_shows(g: MtgGame, pilot) -> bool:
	var foe: int = g.opponent_of(pilot.pid)
	if pilot.profile.counts_their_mana:
		return _counter_paid(g, pilot, foe)
	var open := {}
	var blue := {}
	var floating := 0
	var floating_blue := 0
	for row in ManaPlanner.sources(g, foe, {}, true, pilot.pid):
		var source: CardInstance = row[0]
		if source == null:
			floating += 1
			if int(row[2]) == Mtg.ManaColor.U:
				floating_blue += 1
			continue
		open[source.id] = true
		if int(row[2]) == Mtg.ManaColor.U:
			blue[source.id] = true
	var blues := blue.size() + floating_blue
	if blues >= 2:
		return true
	if blues < 1:
		return false
	var mana := open.size() + floating
	for card in g.players[foe].graveyard:
		if pilot._is_counterspell(card.data) and card.data.cost.mana_value() <= mana:
			return true
	return false


## [method counter_shows] read as their payment makes it (campaign
## 2026-12-16, fopp; [member AiProfile.counts_their_mana]): the same two
## cases asked of the spell's own payment over their priced rows ([method
## AiPlayer._their_payable], stored) — they could pay {U}{U}, or they could
## pay {U} and the cost of a counterspell in their graveyard (its X at 0).
## A Blue Mana Battery with a counter is {U}{U} by itself.
static func _counter_paid(g: MtgGame, pilot, foe: int) -> bool:
	if pilot._their_payable(g, foe, ManaCost.parse("{U}{U}"), 0, {}, true):
		return true
	if not pilot._their_payable(g, foe, ManaCost.parse("{U}"), 0, {}, true):
		return false
	for card in g.players[foe].graveyard:
		if pilot._is_counterspell(card.data) \
				and pilot._their_payable(g, foe, card.data.cost, 0, {}, true):
			return true
	return false


## "" when nothing but the cast itself objects to [param card] landing:
## [method AiPlayer._cast_gate] with the toll on the cast and the Mask's
## own refusal left out.
static func _wanted(g: MtgGame, pilot, card: CardInstance) -> String:
	var why: String = g.hand_lock_reason(card)
	if why != "":
		return why
	why = g.play_banned(pilot.pid, card.data)
	if why != "":
		return why
	if card.data.cast_condition.is_valid():
		why = String(card.data.cast_condition.call(g, pilot.pid))
		if why != "":
			return why
	why = pilot.SPELL_TIMING.cast_refusal(g, pilot, card)
	if why != "":
		return why
	why = pilot.COMBAT_READS.cast_refusal(g, pilot, card)
	if why != "":
		return why
	return pilot.OWN_GOAL.cast_refusal(g, pilot, card, false, true)


## Would the table take something for casting [param card], or counter it?
static func _cast_is_charged(g: MtgGame, pilot, card: CardInstance) -> bool:
	var toll: Dictionary = pilot.OWN_GOAL.cast_toll_on(g, pilot.pid, card)
	if toll.is_empty():
		return false
	return int(toll["land"]) > 0 or int(toll["life"]) > 0 or int(toll["card"]) > 0 \
		or int(toll["mana"]) > 0 or int(toll["by_value"]) > 0 or bool(toll["counter"])


## The X at which [param card] goes through the Mask rather than being
## cast (the head's rule); 0 when it is cast as ever.
static func masked_x(g: MtgGame, pilot, mask: CardInstance, index: int, card: CardInstance) -> int:
	if card.zone != Mtg.Zone.HAND or not plain(card.data):
		return 0
	if not _cast_is_charged(g, pilot, card) and not counter_shows(g, pilot):
		return 0
	var x := bill_x(g, pilot, mask, index, card)
	if x <= 0 or _wanted(g, pilot, card) != "":
		return 0
	return x


## Why [param inst], a creature card in the pilot's hand, is not CAST: a
## Mask of ours takes it ([constant REASON]); "" otherwise.
static func refusal(g: MtgGame, pilot, inst: CardInstance) -> String:
	if not inst.data.is_creature() or inst.zone != Mtg.Zone.HAND \
			or not g.untap_caps.is_empty():
		return ""
	var mask := usable(g, pilot)
	if mask.is_empty():
		return ""
	return REASON if masked_x(g, pilot, mask[0], int(mask[1]), inst) > 0 else ""


## [method AiPlayer._ability_option]'s arm: null for any other ability,
## `{}` for a Mask with nothing to hide now, else `{targets, value, x,
## bar}` — the creature's own worth (the X is its price either way), at
## the sink's bar: the cast pass has had its turn.
static func option(g: MtgGame, pilot, inst: CardInstance, index: int, moment: String) -> Variant:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	if not is_mask(ability):
		return null
	if not pilot.profile.forecasts_tactics or moment != "MAIN" \
			or inst.controller_id != pilot.pid:
		return {}
	var best := _best(g, pilot, inst, index)
	if best.is_empty():
		return {}
	var x := int(best["x"])
	return {"targets": [], "x": x, "bar": pilot.ABILITY_BAR_SINK,
		"value": float(best["value"]) + float(x) * 0.5}


## `{card, x, value}` of the dearest creature in hand the Mask takes now.
static func _best(g: MtgGame, pilot, mask: CardInstance, index: int) -> Dictionary:
	var out := {}
	for card in g.players[pilot.pid].hand:
		if not card.data.is_creature():
			continue
		var x := masked_x(g, pilot, mask, index, card)
		if x <= 0:
			continue
		var value := float(pilot._card_value(card.data))
		if out.is_empty() or value > float(out["value"]):
			out = {"card": card, "x": x, "value": value}
	return out


## The resolution's question — which of [param candidates] lands face
## down: the dearest that loses nothing by it, the dearest of all when
## every one loses something (the mana is spent). Null for any other
## question.
static func pick(g: MtgGame, pilot, candidates: Array[CardInstance], prompt: String) -> CardInstance:
	if candidates.is_empty() or not prompt.contains(QUESTION):
		return null
	var best: CardInstance = null
	var best_value := -INF
	for card in candidates:
		if card.zone != Mtg.Zone.HAND or card.owner_id != pilot.pid or not card.data.is_creature():
			return null
		var value := float(pilot._card_value(card.data)) + (1000.0 if plain(card.data) else 0.0)
		if value > best_value:
			best = card
			best_value = value
	return best
