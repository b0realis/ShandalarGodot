extends RefCounted
## THE COMPUTER'S OWN MANA STORES (AI campaign 2026-12-11, fmana; [member
## AiProfile.banks_mana], M1, and [member AiProfile.activates_north_star],
## M2). Three kinds of card keep mana for later or change what it pays, and
## the computer used none of them:
##
##  * A MANA BATTERY ("{2}, {T}: Put a charge counter on this artifact";
##    "{T}, Remove any number of charge counters: Add {C}, then one more for
##    each counter removed" — the five of Fourth Edition). It was never
##    charged: the charge is the card's own effect, which no reading knows
##    (it declares the role [constant CHARGE_ROLE] now). And a charged one
##    was a plain {1} to the planner ([method ManaPlanner.sources] counts a
##    battery at its base), tapped after the lands, asked how many counters
##    and answering the hint — all of them — so the rest floated.
##  * A STORAGE LAND (Fallen Empires: Bottomless Vault, Dwarven Hold, Hollow
##    Trees, Icatian Store, Sand Silos — "you may choose not to untap";
##    "at the beginning of your upkeep, if this land is tapped, put a storage
##    counter on it"; "{T}, Remove any number of storage counters: Add one
##    for each"). It banked on the engine's hint (stay tapped below two
##    counters, untap at two), then stood untapped, never banking again until
##    a plan happened to tap it — for every counter.
##  * NORTH STAR ("{4}, {T}: For one spell this turn, you may spend mana as
##    though it were mana of any type to pay that spell's mana cost"). Never
##    activated (role [constant STAR_ROLE] now).
##
## THE STORE IS FOR SPELLS ([method spell_rows], [method spell_plan],
## [method pay]). A counter is mana kept for a later turn. The cast ranking
## ([method AiPlayer._try_cast_best]) and a spell's plan see a charged
## battery at its base and its counters ([method MtgGame._priced_rows], the
## triggered payment's own pricing), so a spell only the store pays is cast;
## the plan is the plain one whenever the plain one pays, so the lands —
## whose mana is lost at the end of the turn — are spent first. Every step
## that taps a charged store spends THE FEWEST COUNTERS that let the rest of
## the plan pay ([method counted]: the rule `MtgGame._counted_step` gives a
## triggered payment), so nothing floats and the rest of the store waits —
## unless more counters leave a land untapped for the card of our hand that
## follows it this main phase. An ability's plan keeps the plain rows: a Rod
## ping at their end step does not drain the store.
##
## AND EVERY OTHER READING OF A SPELL ([member AiProfile.counts_stored_mana],
## campaign 2026-12-15b, fpool; [method judged_rows], [method store_slack]).
## The readings outside the ranking — the responses and the held instant at
## their end step, a counter's X, the fumble's lethal burn, the wish, the
## land-drop reads — asked the plain rows and saw a charged battery as one
## mana: a Spell Blast was sized at X = 1, a Terror read as unpayable, where
## the payment would have spent the counters. They read the priced rows now
## ([method AiPlayer._spell_sources]). And the mana a plan leaves to burn is
## read as the payment makes it: the counters' share of a priced row is made
## only as the bill needs it, so a lethal Bolt from the battery alone is no
## longer refused at three life under mana burn.
##
## WHEN TO BANK ([method charge_option], [method untap_answer],
## [method bank]). Mana left open at the opponent's end step is lost at our
## untap (CR 500.4, 106.4): a battery is charged then — it untaps in our own
## untap step, so the charge costs it nothing it could have done, where a
## charge in our second main phase would tap it through their turn for the
## same one counter. A pilot that never acts at their end step (one that
## holds no instants: [method AiPlayer.act] never reaches
## [method AiPlayer._end_of_their_turn]) charges in its second main phase
## with mana nothing else took. Never with a held instant's mana (the
## reserve [method AiPlayer._try_activate] keeps), never into mana burn.
## THE STORAGE LANDS have a switch of their own ([member
## AiProfile.banks_storage]; off, the engine's hint and every counter
## spent, as before): a storage land untaps in our untap step at the
## engine's own two counters only when the stock lets our hand spend more
## this turn than our other mana does, and otherwise stays tapped and
## banks at our upkeep; one left standing at their end step (its stock
## unspent) is tapped for nothing — "any number" of counters includes none
## (CR 107.1b) — so it can bank again; and its counters are counted like a
## battery's.
##
## NORTH STAR ([method star_card], [method star_first], [method
## star_option]): for a sorcery-speed card of our hand that only the charge
## pays — every source widened as the engine widens them while a charge
## waits ([method ManaPlanner._widened_spending]), tried under the search
## journal with a charge set and unmade, out of what is left once the Star's
## own {4} is planned — and priced by the pilot's own [method
## AiPlayer._plan_spell_choice]. Before the cast ranking when that card is
## worth more than every card the plain mana pays; else as an ability once
## the ranking cast nothing.
##
## Fair play (docs/fair-play.md): our own hand, board and counters; nothing
## of the opponent's but their life (a lethal X). Off, every function here
## answers as if it were absent and every caller runs as before.

## The role a battery's charge declares (cards/sets/4ed/*_mana_battery.gd).
const CHARGE_ROLE := &"battery_charge"
## The role North Star's effect declares (cards/sets/leg/north_star.gd).
const STAR_ROLE := &"spend_as_any_type"
## A battery's charge: a mana kept for later, at the sink's bar — a point
## and a half against the ability's own price of half a point.
const CHARGE_VALUE := 1.5
## The unit numbers [method counted] gives the mana a counted store makes,
## one block a store: clear of the planner's own stand-ins
## ([constant ManaPlanner.PICKED_UNIT_BASE]) and the lent rows.
const COUNTED_UNIT_BASE := 200000
const COUNTED_UNIT_SPAN := 1000
## The stock at which a storage land untaps when the hand can spend it: the
## engine's own hint (`MtgGame`'s untap step, "bank storage fuel") — below it
## a storage land banks.
const STORAGE_UNTAP_AT := 2


static func banks(pilot) -> bool:
	return pilot.profile.banks_mana


# ------------------------------------------------------------ the spending --

## The rows a SPELL's plan reads ([param rows] are [method
## AiPlayer._mana_sources]'): every charged battery priced with its counters
## ([method MtgGame._priced_rows] — the same Array when none is). Off, the
## rows as they are.
static func spell_rows(g: MtgGame, pilot, rows: Array) -> Array:
	if not banks(pilot):
		return rows
	return g._priced_rows(pilot.pid, rows)


## THE STORE COUNTED WHEREVER A SPELL IS JUDGED ([member
## AiProfile.counts_stored_mana], campaign 2026-12-15b, fpool): [param rows]
## (a reading's [method AiPlayer._mana_sources]) priced as [method
## spell_rows] prices them, for a reading outside the cast ranking that asks
## whether a spell of ours can be paid now or how large its X can be — the
## answer the payment itself gives ([method spell_plan]: the plain plan when
## it pays, else the counters). [method AiPlayer._spell_sources] is every
## such reading's. Off, the rows as they are.
static func judged_rows(g: MtgGame, pilot, rows: Array) -> Array:
	if not pilot.profile.counts_stored_mana:
		return rows
	return spell_rows(g, pilot, rows)


## THE MANA A STORE NEED NOT MAKE (the same switch): of what source row
## [param s] counts, the part a payment leaves in the store. A charged
## battery's row priced with its counters ([method MtgGame._priced_rows])
## makes only what the bill still needs — its own mana at least — since
## every payment spends the fewest counters ([method counted],
## `MtgGame._counted_step`), so the counters' share of the row never floats
## to burn ([method AiPlayer._burn_left]). 0 for a plain row, for a storage
## land (its stock is all it makes: the engine's hint spends it whole), for
## any other row and with the switch off.
static func store_slack(g: MtgGame, pilot, s: Array) -> int:
	if not pilot.profile.counts_stored_mana or not banks(pilot) \
			or s[0] == null or s.size() > 8:
		return 0
	var inst: CardInstance = s[0]
	var index := int(s[1])
	if not g._counter_source(pilot.pid, inst, index):
		return 0
	var ability := g.mana_ability_for(pilot.pid, inst, index)
	var own := ability.amount_for(g, inst, pilot.pid)
	if own <= 0:
		return 0
	var store := int(inst.counters.get(ability.any_number_counter_kind, 0)) * ability.bonus_per_counter
	return clampi(int(s[3]) - own, 0, store)


## Is a counter source of [param pid]'s — a battery or a storage land with
## counters on it — standing untapped?
static func charged_store(g: MtgGame, pid: int) -> bool:
	for perm in g.players[pid].battlefield:
		if perm.tapped or perm.phased_out:
			continue
		for index in perm.cur_mana_abilities.size():
			if g._counter_source(pid, perm, index):
				return true
	return false


## A spell's tap plan ([method AiPlayer._plan_taps], spell keys): the plain
## plan when it pays — the lands first — else the plan over the priced rows;
## either way [method counted]. `[]` when neither pays.
static func spell_plan(g: MtgGame, pilot, cost: ManaCost, extra: int,
		usage_keys: Array, excluded: Dictionary) -> Array:
	var pid: int = pilot.pid
	var rows := ManaPlanner.sources(g, pid, excluded)
	var plan := ManaPlanner.plan_from(rows, cost, extra, usage_keys)
	var priced: Array = g._priced_rows(pid, rows)
	if plan.is_empty() and not is_same(priced, rows):
		plan = ManaPlanner.plan_from(priced, cost, extra, usage_keys)
	if plan.is_empty():
		return plan
	return counted(g, pilot, plan, priced, cost, extra, usage_keys)


## Plan and pay [param cost] plus [param extra] for [param pilot] — what
## [method AiPlayer._plan_and_pay] runs while a store of ours is charged:
## a spell's payment as [method spell_plan] plans it, any other the plain
## plan, a charged store's step counted ([method counted]). True when the
## pool covers the bill.
static func pay(g: MtgGame, pilot, cost: ManaCost, extra: int, usage_keys: Array,
		excluded: Dictionary) -> bool:
	var pid: int = pilot.pid
	if ManaPlanner.cost_is_free(cost) and extra == 0:
		return true
	if ManaPlanner.pool_covers(g, pid, cost, extra, usage_keys):
		return true
	var plan: Array = []
	if usage_keys.has("spell"):
		plan = spell_plan(g, pilot, cost, extra, usage_keys, excluded)
	else:
		var rows := ManaPlanner.sources(g, pid, excluded)
		plan = ManaPlanner.plan_from(rows, cost, extra, usage_keys)
		if not plan.is_empty():
			plan = counted(g, pilot, plan, g._priced_rows(pid, rows), cost, extra, usage_keys)
	if plan.is_empty():
		return false
	ManaPlanner.run_plan(g, pid, plan, cost, extra, usage_keys)
	return ManaPlanner.pool_covers(g, pid, cost, extra, usage_keys)


## [param plan] with every step that taps a charged store ([method
## MtgGame._counter_source]) made to spend THE FEWEST COUNTERS that still let
## the rest pay: each store, in the plan's order, is given the least count
## whose mana — with what is already floating and every other source in
## [param rows] (the priced rows: [method MtgGame._payment_rows]' kind) —
## still plans the bill; its step names that count ([method
## MtgGame._counter_step], which [method MtgGame.tap_for_mana] then takes
## without asking). The rest of the bill is planned again from what is left
## and the counted stores' mana, and the stores tap first. The plan as it was
## when no step taps a charged store (the same Array), or should the rest
## not plan.
##
## THE CARD AFTER IT ([method _follow_ups]). A store once tapped keeps its
## counters until it untaps, while a land left untapped can pay a second
## card this same main phase. So when a spell of our hand is being paid
## (its `spell_instance` key) in our main phase, a larger count — never one
## that makes more than the bill, so nothing floats — is taken when the lands
## it leaves untapped pay a card of our hand the fewest would not: the
## smallest count that pays the dearest such card.
static func counted(g: MtgGame, pilot, plan: Array, rows: Array, cost: ManaCost,
		extra: int, usage_keys: Array) -> Array:
	var pid: int = pilot.pid
	var stores: Array = []
	for step in plan:
		if step[0] != null and step.size() <= 3 and g._counter_source(pid, step[0], int(step[1])) \
				and (pilot.profile.banks_storage or not _storage_step(step)):
			stores.append(step)
	if stores.is_empty():
		return plan
	var follow := _follow_ups(g, pilot, usage_keys)
	var bill := cost.mana_value() + maxi(extra, 0)
	var left: Array = rows
	var fixed: Array = []
	var made: Array = []   # the counted stores' mana, as floating rows
	for n in stores.size():
		var inst: CardInstance = stores[n][0]
		var index := int(stores[n][1])
		var ability := g.mana_ability_for(pid, inst, index)
		var have := int(inst.counters.get(ability.any_number_counter_kind, 0))
		var own: Array = []
		var others: Array = []
		for s in left:
			if s[0] != inst:
				others.append(s)
			elif int(s[1]) == index:
				own.append(s)
		var count := -1
		var mana: Array = []
		var best_worth := 0.0
		for k in have + 1:
			for row: Array in own:
				var trial: Array = row.duplicate()
				trial[3] = int(row[3]) - (have - k) * ability.bonus_per_counter
				if int(trial[3]) <= 0:
					continue
				var floating := _as_floating(trial, n)
				var rest := ManaPlanner.plan_from(_floating_first(others, made + floating),
					cost, extra, usage_keys)
				if rest.is_empty():
					continue
				if count < 0:
					count = k
					mana = floating
					if follow.is_empty():
						break
				if int(trial[3]) > bill:
					continue   # it would make more than the bill: nothing floats
				var worth := _follow_worth(others, rest, follow)
				if worth > best_worth:
					best_worth = worth
					count = k
					mana = floating
				break
			if count >= 0 and follow.is_empty():
				break
		if count < 0:
			return plan   # no count plans: the plan as it was
		fixed.append(g._counter_step(pid, inst, index, count))
		made.append_array(mana)
		left = others
	var rest := ManaPlanner.plan_from(_floating_first(left, made), cost, extra, usage_keys)
	if rest.is_empty():
		return plan
	var out: Array = fixed
	for step in rest:
		if step[0] != null:
			out.append(step)
	return out


## [param rows] with [param floating] (stand-in rows of mana already made)
## put among the floating rows at their head, where [method
## ManaPlanner.sources] keeps the pool's own: a plan spends them first.
static func _floating_first(rows: Array, floating: Array) -> Array:
	var head: Array = []
	var tail: Array = []
	for s in rows:
		if s[0] == null:
			head.append(s)
		else:
			tail.append(s)
	return head + floating + tail


## The cards of our hand that could follow the spell being paid this main
## phase: `[card, cost, extra, keys, worth]`, dearest first — nonland, not
## an instant or an answer held for their turn, no {X}, castable by the
## rules now. `[]` outside our main phase, the stack not empty, or for a
## payment that is not a spell of ours ([param usage_keys] name no
## `spell_instance`).
static func _follow_ups(g: MtgGame, pilot, usage_keys: Array) -> Array:
	var pid: int = pilot.pid
	if g.active_player != pid or not Mtg.is_main_step(g.current_step()) or not g.stack.is_empty():
		return []
	var paying := -1
	for key in usage_keys:
		if String(key).begins_with("spell_instance:"):
			paying = int(String(key).get_slice(":", 1))
			break
	if paying < 0:
		return []
	var out: Array = []
	for card: CardInstance in g.players[pid].hand:
		if card.id == paying or card.is_land() or card.is_type(Mtg.CardType.INSTANT) \
				or card.data.cost.has_x or pilot._is_reactive(card.data) \
				or pilot._refused.has(str(card.id)) or pilot._cast_gate(g, card) != "":
			continue
		out.append([card, card.data.cost, g.spell_surcharge(pid, card.data),
			g.mana_usage_keys(card.data, card), Evaluator.card_value(card.data)])
	out.sort_custom(func(a: Array, b: Array) -> bool: return float(a[4]) > float(b[4]))
	return out


## The worth of the dearest card of [param follow] the sources of
## [param rows] that [param plan] leaves untapped pay; 0.0 for none.
static func _follow_worth(rows: Array, plan: Array, follow: Array) -> float:
	var used := {}
	for step in plan:
		if step[0] != null:
			used[(step[0] as CardInstance).id] = true
	var spare: Array = []
	for s in rows:
		if s[0] != null and not used.has((s[0] as CardInstance).id):
			spare.append(s)
	if spare.is_empty():
		return 0.0
	for entry in follow:
		if not ManaPlanner.plan_from(spare, entry[1], int(entry[2]), entry[3]).is_empty():
			return float(entry[4])
	return 0.0


## [param s]'s mana as floating rows numbered for the [param n]-th counted
## store ([constant COUNTED_UNIT_BASE]), so two stores' rows never share a
## planner key.
static func _as_floating(s: Array, n: int) -> Array:
	var out := ManaPlanner._row_as_floating(s)
	for i in out.size():
		out[i][1] = COUNTED_UNIT_BASE + n * COUNTED_UNIT_SPAN + i
	return out


# ----------------------------------------------------- the ability arm --

## [method AiPlayer._ability_option]'s arm: a battery's charge or North
## Star's activation; null for any other ability (the other readers answer),
## and with the ability's switch off.
static func option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Variant:
	var a: ActivatedAbility = s.cur_activated_abilities[index]
	if a.effects.is_empty():
		return null
	match a.effects[0].ai_role:
		CHARGE_ROLE:
			return charge_option(g, pilot, s, index, window) if banks(pilot) else null
		STAR_ROLE:
			return star_option(g, pilot, s, index, window) \
				if pilot.profile.activates_north_star else null
	return null


## A BATTERY'S CHARGE: at the opponent's end step with mana that is about to
## be lost; in our second main phase only for a pilot that never acts at
## their end step. The {2} is paid exactly: under mana burn a plan that
## leaves mana floating is refused. {} at any other moment.
static func charge_option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Dictionary:
	var pid: int = pilot.pid
	var sink: bool = window == "SINK" and g.active_player != pid \
		and g.current_step() == Mtg.Step.END
	var late: bool = window == "MAIN" and g.active_player == pid \
		and g.current_step() == Mtg.Step.MAIN2 and not pilot.profile.holds_instants
	if not (sink or late):
		return {}
	if g.rules.mana_burn:
		var pay := g.ability_payment(pid, s, index, 0)
		var src := ManaPlanner.sources(g, pid, {s.id: true})
		var plan := ManaPlanner.plan_from(src, pay.cost, int(pay.extra), pay.usage)
		if plan.is_empty() or pilot._burn_left(src, plan,
				(pay.cost as ManaCost).mana_value() + int(pay.extra)) > 0:
			return {}
	return {"value": CHARGE_VALUE, "targets": [], "bar": AiPlayer.ABILITY_BAR_SINK}


# ------------------------------------------------------------ storage lands --

## The index of [param perm]'s storage ability — a mana ability that makes
## nothing but what its counters make ("remove any number": base 0) — on a
## permanent that may stay tapped; -1 for anything else.
static func storage_index(perm: CardInstance) -> int:
	if not perm.data.may_skip_untap or perm.cur_abilities_silenced:
		return -1
	for index in perm.cur_mana_abilities.size():
		var ability: ManaAbility = perm.cur_mana_abilities[index]
		if ability.any_number_counter_kind != "" and ability.bonus_per_counter > 0 \
				and not ability.produces.is_empty() and int(ability.produces[0][1]) == 0:
			return index
	return -1


## Does plan step [param step] tap a storage land's ability ([method
## storage_index]) — a store [member AiProfile.banks_storage] counts?
static func _storage_step(step: Array) -> bool:
	return storage_index(step[0]) == int(step[1])


## "UNTAP <NAME>?" ([method MtgGame._untap_step]'s two lines) for a storage
## land of ours: 0 untap — its stock is wanted this turn ([method
## stock_wanted]) — 1 keep it tapped and bank; -1 not ours to answer (not a storage land, or
## two of the name that would answer differently: the engine's hint).
static func untap_answer(g: MtgGame, pilot, options: Array) -> int:
	if not banks(pilot) or not pilot.profile.banks_storage or options.size() != 2 \
			or String(options[1]) != "Don't untap.":
		return -1
	var label := String(options[0])
	if not label.begins_with("Untap ") or not label.ends_with("."):
		return -1
	var card_name := label.substr(6, label.length() - 7)
	var pick := -2
	for perm in g.players[pilot.pid].battlefield:
		if not perm.tapped or perm.phased_out or perm.data.card_name != card_name:
			continue
		var index := storage_index(perm)
		if index < 0:
			return -1
		var one := 0 if stock_wanted(g, pilot, perm, index) else 1
		if pick != -2 and pick != one:
			return -1
		pick = one
	return maxi(pick, -1)


## Is [param land]'s stock wanted this turn? THE ENGINE'S HINT, refined:
## the hint untaps a storage land once it holds two counters (`MtgGame`'s
## untap step, "bank storage fuel"); this untaps it at two only when the
## stock lets our hand spend more mana this turn than the rest of our mana
## does ([method _spendable]) — and keeps banking while it would not. The
## rest: what each other permanent of ours makes when it untaps (a charged
## battery with its counters), and the land drop when a land is in hand.
## Below two the hint's answer, banking, stands — except for an X spell the
## stock makes lethal.
static func stock_wanted(g: MtgGame, pilot, land: CardInstance, index: int) -> bool:
	var pid: int = pilot.pid
	var ability: ManaAbility = land.cur_mana_abilities[index]
	var stock := int(land.counters.get(ability.any_number_counter_kind, 0)) * ability.bonus_per_counter
	if stock <= 0:
		return false
	var reach := _untapped_reach(g, pid, land)
	var hand: Array = g.players[pid].hand
	for card: CardInstance in hand:
		if card.is_land():
			reach += 1
			break
	var foe: int = g.opponent_of(pid)
	var costs: Array[int] = []
	var x_base := -1
	for card: CardInstance in hand:
		if card.is_land():
			continue
		var value := card.data.cost.mana_value()
		if card.data.cost.has_x:
			var intent := EffectIntent.read(card.data.spell_effects, card.data.card_name)
			if intent.damage_uses_x and reach - value < pilot._life_to_deal(g, foe) \
					and reach + stock - value >= pilot._life_to_deal(g, foe):
				return true   # the stock makes the X lethal
			x_base = value if x_base < 0 else mini(x_base, value)
			continue
		costs.append(value)
	if stock < STORAGE_UNTAP_AT:
		return false
	return _spendable(costs, x_base, reach + stock) > _spendable(costs, x_base, reach)


## The most of [param mana] the hand can spend this turn: the largest sum of
## its card costs [param costs] within it (a subset sum — a hand is a few
## cards), or all of it when an X spell (base [param x_base], -1 for none)
## fits beside them.
static func _spendable(costs: Array[int], x_base: int, mana: int) -> int:
	if mana <= 0:
		return 0
	var reach := PackedByteArray()
	reach.resize(mana + 1)
	reach.fill(0)
	reach[0] = 1
	for c in costs:
		if c <= 0 or c > mana:
			continue
		for sum in range(mana - c, -1, -1):
			if reach[sum] == 1:
				reach[sum + c] = 1
	var best := 0
	for sum in mana + 1:
		if reach[sum] == 1:
			best = sum
			if x_base >= 0 and sum + x_base + 1 <= mana:
				best = mana
	return best


## The mana [param pid]'s permanents other than [param except] make once
## they untap: each one's best ability, a charged battery with its counters.
## A storage land's own stock is not counted (it may stay tapped).
static func _untapped_reach(g: MtgGame, pid: int, except: CardInstance) -> int:
	var reach := 0
	for perm in g.players[pid].battlefield:
		if perm == except or perm.phased_out or perm.cur_skips_untap:
			continue
		var best := 0
		for ability: ManaAbility in perm.cur_mana_abilities:
			var made := 0
			for pair in ability.produces:
				made += int(pair[1])
			if made > 0 and ability.any_number_counter_kind != "":
				made += int(perm.counters.get(ability.any_number_counter_kind, 0)) * ability.bonus_per_counter
			best = maxi(best, made)
		reach += best
	return reach


## At the opponent's end step, the stack empty: a storage land of ours
## standing untapped is tapped for nothing — no counter removed — so it can
## stay tapped through our untap step and bank at our upkeep. Never while
## anything on the table answers a land tapped for mana (a Mana Flare's
## mana would float, a Manabarbs would hurt), nor a land an Aura punishes
## for tapping or that would not untap ([method ManaPlanner._tap_rank]).
## "" when there is none (or off).
static func bank(g: MtgGame, pilot) -> String:
	if not banks(pilot) or not pilot.profile.banks_storage:
		return ""
	var pid: int = pilot.pid
	if g.active_player == pid or g.current_step() != Mtg.Step.END or not g.stack.is_empty() \
			or g.has_trigger_listener(Mtg.EventType.TAPPED_FOR_MANA):
		return ""
	for perm in g.players[pid].battlefield:
		if perm.tapped or perm.phased_out:
			continue
		var index := storage_index(perm)
		if index < 0 or ManaPlanner._tap_rank(g, perm) != 0 \
				or g.mana_ability_refusal(pid, perm, index) != "":
			continue
		if g.tap_for_mana_as_planned(pid, perm, index, -1, 0) == "" and perm.tapped:
			return "banks %s" % perm.data.card_name
	return ""


# --------------------------------------------------------------- North Star --

## The card a North Star charge would cast now: `{card, value}`, or {} —
## a sorcery-speed card of our hand the plain rows do not pay, payable once
## every source is widened ([method ManaPlanner._widened_spending]) from what
## is left after the Star's own {4} is planned, priced by [method
## AiPlayer._plan_spell_choice] with a charge set under the search journal
## (and unmade), the held instant's mana kept ([method
## AiPlayer._held_reserve]). Our main phase, the stack empty, no charge
## waiting.
static func star_card(g: MtgGame, pilot, star: CardInstance, index: int) -> Dictionary:
	var pid: int = pilot.pid
	var me := g.players[pid]
	if me.any_color_spells > 0 or g.active_player != pid \
			or not Mtg.is_main_step(g.current_step()) or not g.stack.is_empty():
		return {}
	var plain: Array = spell_rows(g, pilot, pilot._mana_sources(g))
	var candidates: Array[CardInstance] = []
	for card: CardInstance in me.hand:
		if card.is_land() or card.is_type(Mtg.CardType.INSTANT) or pilot._is_reactive(card.data) \
				or pilot._refused.has(str(card.id)) or pilot._cast_gate(g, card) != "":
			continue
		var cost := card.data.cost
		var surcharge := g.spell_surcharge(pid, card.data)
		if not ManaPlanner.plan_from(plain, cost, surcharge, g.mana_usage_keys(card.data, card)).is_empty() \
				or ManaPlanner.cost_is_free(cost):
			continue   # the plain mana pays it: no charge wanted
		candidates.append(card)
	if candidates.is_empty():
		return {}
	var a: ActivatedAbility = star.cur_activated_abilities[index]
	var pay := g.ability_payment(pid, star, index, 0)
	var reserve: Dictionary = pilot._held_reserve(g)
	var best := {}
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec(me, &"any_color_spells")
	me.any_color_spells += 1
	var rows: Array = spell_rows(g, pilot, pilot._mana_sources(g))
	var own := rows.filter(func(s: Array) -> bool: return s[0] != star)
	var star_plan := ManaPlanner.plan_from(own, pay.cost, int(pay.extra), pay.usage)
	if not star_plan.is_empty() or (ManaPlanner.cost_is_free(a.cost) and int(pay.extra) == 0):
		var left := _rows_left(own, star_plan)
		for card in candidates:
			var keys: Array = g.mana_usage_keys(card.data, card)
			var surcharge := g.spell_surcharge(pid, card.data)
			var max_x := 0
			if card.data.cost.has_x:
				max_x = ManaPlanner.max_affordable_x(g, pid, card.data.cost, surcharge, left,
					card.data.x_color, keys)
				if max_x <= 0:
					continue
			var choice: Dictionary = pilot._plan_spell_choice(g, card, max_x)
			if choice.is_empty() or float(choice["value"]) <= 0.0:
				continue
			var x := int(choice.get("x", 0))
			var bill := g.spell_cost_for(pid, card.data, x, int(choice.get("mode", 0)), card)
			var extra := AiPlayer._generic_x(card.data, x) + surcharge
			if ManaPlanner.plan_from(left, bill, extra, keys).is_empty():
				continue
			if not reserve.is_empty() and float(choice["value"]) < float(reserve["value"]) * 1.5 \
					and ManaPlanner.plan_from(left, AiPlayer._combined_cost(bill, reserve["cost"]),
						extra, keys).is_empty():
				continue   # the held instant's mana is kept
			if best.is_empty() or float(choice["value"]) > float(best["value"]):
				best = {"card": card, "value": float(choice["value"])}
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return best


## [param rows] less every row [param plan] taps or spends: a permanent's
## rows by instance, a floating unit's by its planner key.
static func _rows_left(rows: Array, plan: Array) -> Array:
	var used := {}
	for step in plan:
		if step[0] != null:
			used["inst:%d" % (step[0] as CardInstance).id] = true
		else:
			used["unit:%d" % int(step[1])] = true
	return rows.filter(func(s: Array) -> bool:
		if s[0] != null:
			return not used.has("inst:%d" % (s[0] as CardInstance).id)
		return not used.has("unit:%d" % int(s[1])))


## NORTH STAR as an ability ([method option]): once the cast ranking has
## cast nothing, worth the card it is for ([method star_card]), at the
## sink's bar — mana nothing else takes this turn. {} outside our main phase
## or with no such card.
static func star_option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Dictionary:
	if window != "MAIN":
		return {}
	var best := star_card(g, pilot, s, index)
	if best.is_empty():
		return {}
	return {"value": float(best["value"]), "targets": [], "bar": AiPlayer.ABILITY_BAR_SINK}


## NORTH STAR BEFORE THE CAST RANKING ([method AiPlayer._main_phase_action]):
## the card only the charge pays ([method star_card]) is worth more than
## every card of our hand the plain mana pays now (their printed worth,
## [method Evaluator.card_value]), so the four mana go to the Star and the
## card before the ranking spends them on less. "activated North Star", or
## "" (off, nothing to do, or the plain card first).
static func star_first(g: MtgGame, pilot) -> String:
	if not pilot.profile.activates_north_star:
		return ""
	var pid: int = pilot.pid
	for star in g.players[pid].battlefield:
		for index in star.cur_activated_abilities.size():
			var a: ActivatedAbility = star.cur_activated_abilities[index]
			if a.effects.is_empty() or a.effects[0].ai_role != STAR_ROLE \
					or not pilot._ability_available(g, star, index, true):
				continue
			var best := star_card(g, pilot, star, index)
			if best.is_empty():
				continue
			var worth := Evaluator.card_value((best["card"] as CardInstance).data)
			var plain: Array = spell_rows(g, pilot, pilot._mana_sources(g))
			var beaten := false
			for card: CardInstance in g.players[pid].hand:
				if card == best["card"] or card.is_land() or card.is_type(Mtg.CardType.INSTANT) \
						or pilot._is_reactive(card.data) or pilot._cast_gate(g, card) != "":
					continue
				if Evaluator.card_value(card.data) < worth:
					continue
				if ManaPlanner.cost_is_free(card.data.cost) or not ManaPlanner.plan_from(plain,
						card.data.cost, g.spell_surcharge(pid, card.data),
						g.mana_usage_keys(card.data, card)).is_empty():
					beaten = true
					break
			if beaten:
				return ""
			var pay := g.ability_payment(pid, star, index, 0)
			if not pilot._plan_and_pay(g, pay.cost, int(pay.extra), pay.usage,
					pilot._tap_spared(star, a)):
				return ""
			var err := g.activate_ability(pid, star, index, [], 0)
			if err != "":
				g.log_line("(AI activation of %s refused: %s)" % [star.data.card_name, err])
				pilot._refused["%d:%d" % [star.id, index]] = true
				return ""
			return "activated %s" % star.data.card_name
	return ""
