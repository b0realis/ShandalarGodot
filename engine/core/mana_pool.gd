class_name ManaPool
extends RefCounted
## A player's mana pool: how much mana of each type is currently floating.
##
## Mana enters the pool via mana abilities (see ManaAbility — tapping lands,
## Sol Ring, ...) and leaves it when costs are paid. The pool empties at the
## end of every step (CR 500.4); MtgGame calls [method clear] at step
## boundaries.
##
## RESTRICTED MANA (CR 106.6): "Spend this mana only to cast artifact
## spells" (Mishra's Workshop) and "…only to cast creature spells"
## (Metamorphosis) live in a second, keyed pool. A payment names the
## USAGE KEYS it qualifies for; mana restricted to one of them is spent
## FIRST, because it is the mana that would otherwise be wasted.
##
## Payment algorithm (documented because it is a gameplay-visible choice):
## colored requirements are paid first with exactly-matching mana (falling
## back to any substitution the player has — Sunglasses of Urza's "you may
## spend white mana as though it were red"); the generic portion is then
## paid greedily — restricted mana, then colorless, then a color the payer's
## other cards don't need (GitHub issue #73: red paid a {1} with six green
## beside it and a hand of red cards), then whichever color has the most to
## spare. A click that leaves a choice asks the player ([method choice_left]);
## this is the order where nobody is asked.

## "THIS MANA CAN'T BE SPENT TO CAST SPELLS" (Thran Turbine; CR 106.6) —
## the one INVERSE restriction (Pack 10 E8). Every other key is opt-in: a
## bucket is spendable only by a payment that names it. A bucket under
## this key is spendable by every payment whose usage keys do NOT name
## "spell" — an activated ability, a mana ability's own mana cost, echo,
## cumulative upkeep, an "unless pays", an attack or block tax — and by no
## spell, since [method MtgGame.mana_usage_keys] always names "spell".
## Every spending path here reads it through [method _with_not_spell];
## [method ManaPlanner.source_usable] through [method key_usable].
const NOT_SPELL := "not_spell"

## Floating mana, keyed by Mtg.ManaColor flag → count.
var _mana: Dictionary = {}

## RESTRICTED floating mana: usage key (String) → {Mtg.ManaColor: count}.
var _restricted: Dictionary = {}

## THE SEAT'S SPENDING RULE (Celestial Dawn: "You may spend white mana as
## though it were mana of any color. You may spend other mana only as
## though it were colorless mana."), as two Mtg.ManaColor masks: mana of a
## colour in [member spend_as_any] may pay a coloured pip of ANY colour,
## and so a share only certain colours may pay (Soul Burn's X — [method
## _share_payers]); mana of a colour in [member colorless_only] may pay
## only GENERIC mana (and a {C} pip) — never a coloured pip, not even its
## own, and never a restricted "X of these colours" share. DERIVED: reset
## to 0 by every
## [method ContinuousEffects.recalculate] and rebuilt by the static that
## imposes it ([method MtgGame.set_mana_spending_rule]); 0 / 0 is the
## ordinary pool. Living on the pool means every payment honours it —
## casting, activating, an "unless you pay" mid-trigger, the planner's
## own check — without any caller passing it in. North Star's "mana of
## any type" (the `any_color` argument) still overrides it.
var spend_as_any: int = 0
var colorless_only: int = 0


## May mana of [param color] pay a coloured pip of [param pip] under the
## spending rule above, before any substitution? (The exact match.)
func _pays_own_pip(color: int) -> bool:
	return color == Mtg.ManaColor.C or (color & colorless_only) == 0


## The colours, other than the pip's own, that may pay [param pip] under
## the spending rule: [member spend_as_any] for a coloured pip, the
## [member colorless_only] colours for a {C} pip. In WUBRG order.
func _rule_payers(pip: int) -> Array[int]:
	var out: Array[int] = []
	if spend_as_any == 0 and colorless_only == 0:
		return out
	for color in Mtg.WUBRG:
		if color == pip:
			continue
		if pip == Mtg.ManaColor.C:
			if (color & colorless_only) != 0:
				out.append(color)
		elif (color & spend_as_any) != 0 and (color & colorless_only) == 0:
			out.append(color)
	return out


# --- campaign 2026-12-15b fpool: a restricted share, spent "as though" ---

## The key of [method pay]'s record that counts the mana spent on a
## restricted share ([member ManaCost.restricted_x_mask]) which the seat's
## spending rule let pay as ANY colour (Celestial Dawn's white): the payer
## chose which of the share's colours it stood for. Primitive Justice
## reads it ("for each additional {1}{G} you paid"); the colour keys beside
## it name what the mana really was, which is all Soul Burn reads.
const SPENT_AS_ANY := 0


## May mana of [param color] be spent as though it were any colour under
## the seat's spending rule (Celestial Dawn's white)?
func _spends_as_any(color: int) -> bool:
	return (color & spend_as_any) != 0 and (color & colorless_only) == 0


## THE MANA THAT PAYS A RESTRICTED SHARE "AS THOUGH" it were one of the
## colours in [param mask], besides those colours themselves — in the order
## it is spent: the colours [param substitutions] lend to a colour of the
## mask (Sunglasses of Urza: "You may spend white mana as though it were
## red mana" pays Soul Burn's black-and/or-red X with white), then the
## colours the seat's spending rule lets pay any colour (Celestial Dawn:
## "You may spend white mana as though it were mana of any color"). Mana
## the rule lets pay only generic lends nothing. CR 609.4b: such an effect
## "affects only how the player may pay a cost" — a card's "spend only …
## mana on X" is exactly that — and "doesn't change what mana was actually
## spent". North Star's charge is not read here: it is [method pay]'s
## `any_color`.
func _share_payers(mask: int, substitutions: Array) -> Array[int]:
	var out: Array[int] = []
	for sub in substitutions:
		var from := int(sub["from"])
		if (int(sub["to"]) & mask) == 0 or out.has(from) or not _pays_own_pip(from):
			continue
		out.append(from)
	if spend_as_any != 0 and (mask & ~Mtg.ManaColor.C) != 0:
		for color in Mtg.WUBRG:
			if _spends_as_any(color) and not out.has(color):
				out.append(color)
	return out



## THE COLORS THAT MAY PAY a share only the colours in [param mask] may
## pay, as a Mtg.ManaColor mask: its own colours the spending rule lets pay
## their own pip (not black or red under Celestial Dawn), and the colours
## [method _share_payers] lends it. The Situation Bar names them while such
## a share is paid (2026-12-16); [method can_pay] spends the same ones.
func share_colors(mask: int, substitutions: Array) -> int:
	var out := 0
	for color in Mtg.WUBRG:
		if (mask & color) != 0 and _pays_own_pip(color):
			out |= color
	for payer in _share_payers(mask, substitutions):
		out |= payer
	return out

# --- end campaign 2026-12-15b fpool ---


## Add [param amount] mana of [param color] to the pool.
func add(color: int, amount: int = 1) -> void:
	_mana[color] = int(_mana.get(color, 0)) + amount


## Add [param amount] mana of [param color] that may only be spent on
## things matching [param usage_key] ("artifact", "creature").
func add_restricted(color: int, amount: int, usage_key: String) -> void:
	if not _restricted.has(usage_key):
		_restricted[usage_key] = {}
	var bucket: Dictionary = _restricted[usage_key]
	bucket[color] = int(bucket.get(color, 0)) + amount


## How much UNRESTRICTED mana of [param color] is floating.
func amount_of(color: int) -> int:
	return int(_mana.get(color, 0))


## Everything of [param color] that is floating, RESTRICTED mana
## included — what a mana-pool readout should show. Rules code wants
## amount_of() or _spendable() instead; this is the honest total, not the
## amount any one payment may reach.
func total_of(color: int) -> int:
	var sum := int(_mana.get(color, 0))
	for key in _restricted:
		sum += int(_restricted[key].get(color, 0))
	return sum


## How much mana is floating under [param usage_key]'s restriction.
func restricted_total(usage_key: String) -> int:
	var sum := 0
	for c in _restricted.get(usage_key, {}):
		sum += int(_restricted[usage_key][c])
	return sum


## Total floating mana of all types, restricted mana included.
func total() -> int:
	var sum := 0
	for c in _mana:
		sum += _mana[c]
	for key in _restricted:
		sum += restricted_total(key)
	return sum


## May mana restricted to [param key] ("" = unrestricted) pay for something
## that qualifies for [param usage_keys]? Its own key, or
## [constant NOT_SPELL] for anything that is no spell.
static func key_usable(key: String, usage_keys: Array) -> bool:
	if key == "" or usage_keys.has(key):
		return true
	return key == NOT_SPELL and not usage_keys.has("spell")


## [param usage_keys] as this pool spends them: with [constant NOT_SPELL]
## added for a payment that is no spell while such mana floats. The same
## Array otherwise — the common case allocates nothing.
func _with_not_spell(usage_keys: Array) -> Array:
	if not _restricted.has(NOT_SPELL) or usage_keys.has("spell") or usage_keys.has(NOT_SPELL):
		return usage_keys
	return usage_keys + [NOT_SPELL]


## A merged {color: count} view of everything spendable on a payment that
## qualifies for [param usage_keys].
func _spendable(usage_keys: Array) -> Dictionary:
	var out: Dictionary = _mana.duplicate()
	var seen: Dictionary = {}
	for key in _with_not_spell(usage_keys):
		# A key named twice must not count its bucket twice: `can_pay`
		# would say yes to a cost `pay` cannot finish (2026-09-02).
		if seen.has(key):
			continue
		seen[key] = true
		for c in _restricted.get(key, {}):
			out[c] = int(out.get(c, 0)) + int(_restricted[key][c])
	return out


## Can [param cost] (with X already chosen as [param x_value]) be paid from
## this pool right now? Pure check — does not mutate.
## [param usage_keys] names the restrictions this payment satisfies;
## [param substitutions] is a list of {"from": color, "to": color} the payer
## may apply (Sunglasses of Urza); [param any_color] lets ANY mana pay a
## coloured pip (North Star).
##
## A SHARE ONLY CERTAIN COLOURS MAY PAY ([member ManaCost.restricted_x_mask]
## — Soul Burn's X, Primitive Justice's extra targets) is paid by those
## colours, then by the mana the payer may spend as though it were one of
## them ([method _share_payers]: [param substitutions], the seat's
## spending rule). [param any_color] pays it with any mana when it is part
## of the mana cost, and leaves it as it is when it is an additional cost
## ([member ManaCost.restricted_x_additional]) — North Star's own words.
## Until 2026-12-15 the share was paid in its own colours whatever the
## three cards said, and every Soul Burn they should have paid was refused.
func can_pay(cost: ManaCost, x_value: int = 0, usage_keys: Array = [],
		substitutions: Array = [], any_color: bool = false) -> bool:
	var avail := _spendable(usage_keys)
	var pool_total := 0
	for c in avail:
		pool_total += int(avail[c])
	if any_color and cost.restricted_x_amount == 0:
		return pool_total >= cost.mana_value() + x_value
	if any_color and not cost.restricted_x_additional:
		# The charge reaches the whole mana cost, its restricted X included.
		var pips := 0
		for c in cost.colored:
			pips += int(cost.colored[c])
		return pool_total >= pips + cost.restricted_x_due(x_value) + maxi(0, cost.generic + x_value)
	for c in cost.colored:
		if any_color: break
		var need: int = int(cost.colored[c])
		var take: int = mini(int(avail.get(c, 0)), need) if _pays_own_pip(int(c)) else 0
		avail[c] = int(avail.get(c, 0)) - take
		need -= take
		if need > 0:
			for sub in substitutions:
				if int(sub["to"]) != c or not _pays_own_pip(int(sub["from"])):
					continue
				var from_color: int = int(sub["from"])
				var swapped: int = mini(int(avail.get(from_color, 0)), need)
				avail[from_color] = int(avail.get(from_color, 0)) - swapped
				need -= swapped
				if need <= 0:
					break
		if need > 0:
			for payer in _rule_payers(int(c)):
				var spent: int = mini(int(avail.get(payer, 0)), need)
				avail[payer] = int(avail.get(payer, 0)) - spent
				need -= spent
				if need <= 0:
					break
		if need > 0:
			return false
	var restricted_need := cost.restricted_x_due(x_value)
	for c in avail:
		if (int(c) & cost.restricted_x_mask) == 0: continue
		if not _pays_own_pip(int(c)): continue   # only as though colourless
		var take := mini(int(avail[c]), restricted_need)
		avail[c] = int(avail[c]) - take
		restricted_need -= take
	if restricted_need > 0:
		for payer in _share_payers(cost.restricted_x_mask, substitutions):
			var lent := mini(int(avail.get(payer, 0)), restricted_need)
			avail[payer] = int(avail.get(payer, 0)) - lent
			restricted_need -= lent
			if restricted_need <= 0:
				break
	if restricted_need > 0: return false
	var leftover := 0
	for c in avail:
		leftover += int(avail[c])
	var ordinary := maxi(0, cost.generic + x_value)
	if any_color:
		for c in cost.colored: ordinary += int(cost.colored[c])
	return leftover >= ordinary


## The order a restricted-X requirement ("X mana of any of these types",
## Soul Burn's {B}/{R}, Primitive Justice's {R}/{G}) is spent in. Shared
## with [ManaPlanner], which has to tap for the SAME mixture this spends,
## so the two can never disagree about which colour a plan owed.
const RESTRICTED_SPEND_ORDER: Array[int] = [Mtg.ManaColor.B, Mtg.ManaColor.R,
	Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.G, Mtg.ManaColor.C]


## Pay [param cost] from the pool. Callers must check [method can_pay]
## first; paying an unpayable cost is a programming error and asserts.
## See [method can_pay] for the optional arguments; [param wants] says which
## colors the payer's other cards need ([method _wanted_now]).
func pay(cost: ManaCost, x_value: int = 0, usage_keys: Array = [],
		substitutions: Array = [], any_color: bool = false, wants := Callable()) -> Dictionary:
	assert(can_pay(cost, x_value, usage_keys, substitutions, any_color),
		"ManaPool.pay called without can_pay check")
	usage_keys = _with_not_spell(usage_keys)   # Thran Turbine's mana (Pack 10 E8)
	var generic_due: int = maxi(0, cost.generic + x_value)
	if any_color:
		# North Star: every pip is payable with anything, so the whole cost
		# behaves like generic mana.
		for c in cost.colored: generic_due += int(cost.colored[c])
	else:
		for c in cost.colored:
			var need: int = int(cost.colored[c])
			if _pays_own_pip(int(c)):
				need = _take(c, need, usage_keys)
			for sub in substitutions:
				if need <= 0:
					break
				if int(sub["to"]) == c and _pays_own_pip(int(sub["from"])):
					need = _take(int(sub["from"]), need, usage_keys)
			for payer in _rule_payers(int(c)):   # Celestial Dawn's white
				if need <= 0:
					break
				need = _take(payer, need, usage_keys)
			assert(need == 0, "ManaPool.pay could not cover a colored pip")
	var restricted_spent := {}
	var remaining := cost.restricted_x_due(x_value)
	# North Star's charge reaches a share that is part of the mana cost
	# (Soul Burn's X), never one that is an additional cost.
	var charged := any_color and not cost.restricted_x_additional
	# Auto-payment favors black for Soul Burn's life gain. The player can
	# float a different legal mixture; only actual mana spent is recorded.
	for c in RESTRICTED_SPEND_ORDER:
		if (c & cost.restricted_x_mask) == 0: continue
		if not charged and not _pays_own_pip(c): continue   # only as though colourless
		var next := _take(c, remaining, usage_keys)
		if next < remaining: restricted_spent[c] = remaining - next
		remaining = next
	if remaining > 0 and charged:
		# The rest of it with any mana, as though it were one of them: the
		# record above keeps to the mana that really was (CR 609.4b).
		generic_due += remaining
		remaining = 0
	elif remaining > 0:
		for payer in _share_payers(cost.restricted_x_mask, substitutions):
			var next := _take(payer, remaining, usage_keys)
			if next < remaining:
				restricted_spent[payer] = int(restricted_spent.get(payer, 0)) + remaining - next
				if _spends_as_any(payer):
					restricted_spent[SPENT_AS_ANY] = int(restricted_spent.get(SPENT_AS_ANY, 0)) \
						+ remaining - next
			remaining = next
			if remaining <= 0:
				break
	# Generic: restricted mana first (it would be wasted otherwise), then
	# colorless, then the most abundant color.
	for key in usage_keys:
		for c in _restricted.get(key, {}).keys():
			generic_due = _take(c, generic_due, usage_keys)
			if generic_due <= 0:
				break
		if generic_due <= 0:
			break
	generic_due = _take(Mtg.ManaColor.C, generic_due, usage_keys)
	var wanted := _wanted_now(generic_due, usage_keys, wants)
	while generic_due > 0:
		var avail := _spendable(usage_keys)
		var best := _spend_first(avail, wanted)
		if best == -1:
			# `can_pay` said yes, so this cannot happen — but a release
			# build strips `assert`, and an unbounded `while` on a wrong
			# answer is a frozen game, not a failed check. Leave the
			# cost short and say so (2026-09-02).
			push_error("ManaPool.pay ran out of mana mid-payment")
			break
		# A wanted color is given one mana at a time: what it can spare
		# changes with each.
		var unit := 1 if int(wanted.get(best, 0)) > 0 else generic_due
		generic_due += _take(best, unit, usage_keys) - unit
	return restricted_spent


## WHAT THE PAYER'S OTHER CARDS STILL NEED of the colors left, asked only where
## the generic leaves a choice: [param wants] is
## [code]func(avail: Dictionary, left: int) -> Dictionary[/code] (color -> count;
## [method ManaPlanner.wanted_colors]), given what is there and how much of it
## stays. {} where nobody says, or one color is left, or all of it is spent.
func _wanted_now(due: int, usage_keys: Array, wants: Callable) -> Dictionary:
	if due <= 0 or not wants.is_valid():
		return {}
	var avail := _spendable(usage_keys)
	var held := 0
	var colors := 0
	for color in avail:
		held += int(avail[color])
		colors += 1 if int(avail[color]) > 0 else 0
	return wants.call(avail, held - due) if colors > 1 and held > due else {}


## The color of [param avail] that pays generic mana first: one no other card
## needs ([param wanted]), the most plentiful of them; else the one with the
## most to spare. -1 when there is none.
static func _spend_first(avail: Dictionary, wanted: Dictionary) -> int:
	var best := -1
	var best_free := false
	var best_spare := 0
	for color in avail:
		var have := int(avail[color])
		if have <= 0:
			continue
		var need := int(wanted.get(color, 0))
		var free := need == 0
		if best == -1 or (free and not best_free) or (free == best_free and have - need > best_spare):
			best = int(color)
			best_free = free
			best_spare = have - need
	return best


## Empty the pool (end of step, CR 500.4).
func clear() -> void:
	_mana.clear()
	_restricted.clear()


# ------------------------------------------ MANA SET ASIDE (issue #24) --
#
# CHOOSING THE MANA BY HAND (GitHub issue #24, 2026-12-08: *"If I cast the
# Dark Ritual first, the game uses all 3 BBB to cast the specter"*). A
# player who chooses the mana for a waiting cast (Options' `Choose mana by
# hand`, or Shift+click) gives it the floating mana one colour at a time;
# what is not given yet waits SET ASIDE, under a key no payment ever names
# ([constant ASIDE]). So no cost reaches it ([method _spendable] reads only
# the keys a payment names, and [method ManaPlanner.source_usable] only the
# keys [method key_usable] allows), while [method total] and
# [method total_of] still count it (the readouts, mana burn) and
# [method clear] still empties it. It lives INSIDE [member _restricted]
# rather than beside it, so everything that saves or rewinds the pool —
# the search journal ([method MtgGame.make_mark]), the pre-flight
# [GameSnapshot] — carries it unchanged. Mana restricted to a key K waits
# under `ASIDE:K` and goes back under K. Only the duel screen sets mana
# aside, for a human seat's waiting cast, and gives it all back when the
# cast is done or dropped; the engine and the computer players never do.

## The key mana set aside waits under (`ASIDE:K` for mana restricted to K).
const ASIDE := "_aside"


## Is [param key] one of the set-aside keys?
static func is_aside_key(key: String) -> bool:
	return key == ASIDE or key.begins_with(ASIDE + ":")


## The key set-aside mana came from: "" for unrestricted mana.
static func _aside_home(key: String) -> String:
	return "" if key == ASIDE else key.substr(ASIDE.length() + 1)


## The set-aside key for mana from [param home] ("" = unrestricted).
static func _aside_key(home: String) -> String:
	return ASIDE if home == "" else ASIDE + ":" + home


## The bucket of [param key], "" being the unrestricted one; made if absent.
func _bucket(key: String) -> Dictionary:
	if key == "":
		return _mana
	if not _restricted.has(key):
		_restricted[key] = {}
	return _restricted[key]


## WHAT THE PLAYER HAS TO SAY (GitHub issue #64, 2027-01-01: a Forest and a
## Mountain tapped, {1} to pay for a Candelabra, and the pool chose the red).
## This pool pays [param cost] and something is left, and which colors are
## left is open: `{"own": {color: count}, "due": count}`, the mana that pays
## with nothing to ask — 1997's `charge_mana` took each colored pip from its
## own color and the generic from colorless by itself, and then waited — and
## the generic still due, which two colors or more could pay. {} when there is
## nothing to ask: the pool is short, or spent whole, or one color is left to
## pay with; or a spending rule or a share of certain colors only decides
## ([method pay]'s own order).
func choice_left(cost: ManaCost, x_value: int, usage_keys: Array) -> Dictionary:
	if spend_as_any != 0 or colorless_only != 0 or cost.restricted_x_due(x_value) > 0 \
			or not can_pay(cost, x_value, usage_keys):
		return {}
	var rest := ManaPool.new()
	rest._mana = _mana.duplicate()
	rest._restricted = _restricted.duplicate(true)
	var own := {}
	for color in cost.colored:
		own[int(color)] = int(cost.colored[color])
		rest._take(int(color), int(cost.colored[color]), usage_keys)
	var due := maxi(0, cost.generic + x_value)
	# Mana restricted to this use pays first (it pays nothing else), then
	# colorless, as [method pay] spends them.
	for key in _with_not_spell(usage_keys):
		for color in rest._restricted.get(key, {}):
			var spent := mini(due, int(rest._restricted[key][color]))
			rest._restricted[key][color] = int(rest._restricted[key][color]) - spent
			own[int(color)] = int(own.get(int(color), 0)) + spent
			due -= spent
	var plain := due - rest._take(Mtg.ManaColor.C, due, usage_keys)
	own[Mtg.ManaColor.C] = int(own.get(Mtg.ManaColor.C, 0)) + plain
	due -= plain
	var left := 0
	var colors := 0
	var avail := rest._spendable(usage_keys)
	for color in avail:
		left += int(avail[color])
		colors += 1 if int(avail[color]) > 0 else 0
	return {"own": own, "due": due} if due > 0 and colors > 1 and left > due else {}


## Move [param amount] mana of [param color] from bucket [param from_key]
## to bucket [param to_key].
func _shift(from_key: String, to_key: String, color: int, amount: int) -> void:
	if amount <= 0:
		return
	var from := _bucket(from_key)
	from[color] = int(from.get(color, 0)) - amount
	var to := _bucket(to_key)
	to[color] = int(to.get(color, 0)) + amount


## Set every floating mana aside (the cast waiting for its mana begins
## with nothing given to it).
func set_aside_all() -> void:
	for color in _mana.keys():
		_shift("", ASIDE, int(color), int(_mana[color]))
	for key in _restricted.keys():
		if is_aside_key(String(key)):
			continue
		for color in _restricted[key].keys():
			_shift(String(key), _aside_key(String(key)), int(color), int(_restricted[key][color]))


## Is any mana set aside?
func has_aside() -> bool:
	for key in _restricted:
		if is_aside_key(String(key)):
			for color in _restricted[key]:
				if int(_restricted[key][color]) > 0:
					return true
	return false


## How much mana of [param color] is set aside, under every key.
func aside_of(color: int) -> int:
	var sum := 0
	for key in _restricted:
		if is_aside_key(String(key)):
			sum += int(_restricted[key].get(color, 0))
	return sum


## Everything set aside, by the key it came from: `{home: {color: count}}`,
## "" for unrestricted mana. A copy.
func aside_buckets() -> Dictionary:
	var out: Dictionary = {}
	for key in _restricted:
		if is_aside_key(String(key)):
			out[_aside_home(String(key))] = (_restricted[key] as Dictionary).duplicate()
	return out


## Give ONE mana of [param color] set aside back to the payment that
## qualifies for [param usage_keys]: mana restricted to a key it may spend
## first (that mana pays nothing else), then plain mana. False, and nothing
## moved, when no such mana of that colour waits.
func take_back(color: int, usage_keys: Array) -> bool:
	var homes: Array[String] = []
	for key in _restricted:
		var name := String(key)
		if name == ASIDE or not is_aside_key(name) \
				or int(_restricted[key].get(color, 0)) <= 0:
			continue
		if key_usable(_aside_home(name), usage_keys):
			homes.append(_aside_home(name))
	homes.sort()
	if int(_restricted.get(ASIDE, {}).get(color, 0)) > 0:
		homes.append("")
	if homes.is_empty():
		return false
	_shift(_aside_key(homes[0]), homes[0], color, 1)
	return true


## Put everything set aside back where it came from.
func return_aside() -> void:
	for key in _restricted.keys():
		var name := String(key)
		if not is_aside_key(name):
			continue
		var bucket: Dictionary = _restricted[key]
		for color in bucket.keys():
			_shift(name, _aside_home(name), int(color), int(bucket[color]))
		_restricted.erase(key)


## THE EXCESS GOES BACK ASIDE: of the mana a payment for [param cost] (with
## [param x_value], [method pay]'s argument) could spend now, set aside
## what that payment would not take — restricted mana it may not spend, a
## colour no pip and no generic is left for, mana beyond the bill. What
## stays is spent in [method pay]'s own order (coloured pips with their
## own colour, a restricted X, then the generic), so the mana that stays
## is exactly the mana that cast will spend. A seat under a spending rule
## (Celestial Dawn) is left alone: the rule, not this, says what pays what.
func set_aside_excess(cost: ManaCost, x_value: int, usage_keys: Array) -> void:
	if spend_as_any != 0 or colorless_only != 0:
		return
	for key in _restricted.keys():
		var name := String(key)
		if is_aside_key(name) or key_usable(name, usage_keys):
			continue
		for color in _restricted[key].keys():
			_shift(name, _aside_key(name), int(color), int(_restricted[key][color]))
	var scratch := ManaPool.new()
	scratch._mana = _mana.duplicate()
	for key in _restricted:
		if not is_aside_key(String(key)):
			scratch._restricted[key] = (_restricted[key] as Dictionary).duplicate()
	scratch._spend_what_pays(cost, x_value, usage_keys)
	for color in scratch._mana:
		_shift("", ASIDE, int(color), int(scratch._mana[color]))
	for key in scratch._restricted:
		for color in scratch._restricted[key]:
			_shift(String(key), _aside_key(String(key)), int(color),
				int(scratch._restricted[key][color]))


## WHAT ONE TAP MADE BEYOND ITS COLOR WAITS (GitHub issue #77, 2027-01-02: a
## Dwarven Hold tapped for {R}{R}{R} under a waiting {1}{R}{R}, two colorless
## and two blue floating, and the third red, meant for a Fireball, paid the
## {1}). A tap says which mana it makes, not that all of it is for this
## payment: what pays the pips of its own color stays, and what is left of
## that color goes aside where another color waits that could pay the generic
## part as well, for the player to say. A tap that pays no pip was made for the
## generic part, and pays it; so does one with nothing else to choose, and
## colorless mana, as in 1997. [param given]: what the payment had already
## ([method open_mana] after the last try). Call it before
## [method set_aside_excess]. Whether any waits.
func hold_spare(given: Dictionary, cost: ManaCost, usage_keys: Array) -> bool:
	if spend_as_any != 0 or colorless_only != 0:
		return false
	var waits := false
	for color: int in _mana.keys():
		var had := int(given.get(color, 0))
		var pips := int(cost.colored.get(color, 0)) - had
		var spare := int(_mana[color]) - had - pips
		if color != Mtg.ManaColor.C and pips > 0 and spare > 0 and _other_waits(color, usage_keys):
			_shift("", ASIDE, color, spare)
			waits = true
	return waits


## The unrestricted mana a payment would reach now, by color. A copy.
func open_mana() -> Dictionary:
	return _mana.duplicate()


## Is mana of another color than [param color] set aside that may pay for
## [param usage_keys]?
func _other_waits(color: int, usage_keys: Array) -> bool:
	var buckets := aside_buckets()
	for home: String in buckets:
		if home == "" or key_usable(home, usage_keys):
			for other: int in buckets[home]:
				if other != color and int(buckets[home][other]) > 0:
					return true
	return false


## [method pay]'s spending order without its check: spend what pays
## [param cost] and stop where the mana runs out. For
## [method set_aside_excess]'s scratch copy only (no spending rule there).
func _spend_what_pays(cost: ManaCost, x_value: int, usage_keys: Array) -> void:
	usage_keys = _with_not_spell(usage_keys)
	for c in cost.colored:
		_take(int(c), int(cost.colored[c]), usage_keys)
	var remaining := cost.restricted_x_due(x_value)
	for c in RESTRICTED_SPEND_ORDER:
		if (c & cost.restricted_x_mask) != 0:
			remaining = _take(c, remaining, usage_keys)
	var generic_due: int = maxi(0, cost.generic + x_value)
	for key in usage_keys:
		for c in _restricted.get(key, {}).keys():
			generic_due = _take(int(c), generic_due, usage_keys)
	generic_due = _take(Mtg.ManaColor.C, generic_due, usage_keys)
	while generic_due > 0:
		var best := -1
		var best_amount := 0
		var avail := _spendable(usage_keys)
		for c in avail:
			if int(avail[c]) > best_amount:
				best_amount = int(avail[c])
				best = int(c)
		if best == -1:
			return
		generic_due = _take(best, generic_due, usage_keys)


## Spend up to [param due] mana of [param color], taking RESTRICTED mana
## first; returns what remains due.
func _take(color: int, due: int, usage_keys: Array) -> int:
	if due <= 0:
		return due
	for key in _with_not_spell(usage_keys):
		if not _restricted.has(key):
			continue
		var bucket: Dictionary = _restricted[key]
		var have: int = int(bucket.get(color, 0))
		if have <= 0:
			continue
		var used: int = mini(have, due)
		bucket[color] = have - used
		due -= used
		if due <= 0:
			return 0
	var loose := int(_mana.get(color, 0))
	var spent: int = mini(loose, due)
	if spent > 0:
		_mana[color] = loose - spent
	return due - spent


# ---------------------------- A MANA TAP TAKEN BACK (2026-12-15, [QoL]) --
#
# [ManaTakeback] takes out of the pool exactly the mana one tap put in.
# It reads and writes the pool BY HOME: mana set aside for a cast paid by
# hand ([constant ASIDE]) is still the tap's mana, wherever it waits.

## The pool as `{home: {color: count}}`, "" being the open pool; mana set
## aside counts under the bucket it came from, empty entries left out.
func by_home() -> Dictionary:
	var out := {}
	for color in _mana:
		if int(_mana[color]) > 0:
			out[""] = out.get("", {})
			out[""][color] = int(_mana[color])
	for key in _restricted:
		var name := String(key)
		var home := _aside_home(name) if is_aside_key(name) else name
		for color in _restricted[key]:
			if int(_restricted[key][color]) > 0:
				out[home] = out.get(home, {})
				out[home][color] = int(out[home].get(color, 0)) + int(_restricted[key][color])
	return out


## Does the pool still hold every `[home, color, amount]` of [param rows]?
func holds_rows(rows: Array) -> bool:
	var held := by_home()
	for row in rows:
		if int((held.get(String(row[0]), {}) as Dictionary).get(int(row[1]), 0)) < int(row[2]):
			return false
	return true


## Take [param rows] (`[home, color, amount]`) out of the pool: the mana
## still set aside first, then its home bucket. The caller has asked
## [method holds_rows].
func withdraw_rows(rows: Array) -> void:
	for row in rows:
		var left := int(row[2])
		for key in [_aside_key(String(row[0])), String(row[0])]:
			if key != "" and not _restricted.has(key):
				continue
			var bucket: Dictionary = _mana if key == "" else _restricted[key]
			var take := mini(left, int(bucket.get(int(row[1]), 0)))
			if take <= 0:
				continue
			bucket[int(row[1])] = int(bucket[int(row[1])]) - take
			if int(bucket[int(row[1])]) <= 0:
				bucket.erase(int(row[1]))
			if key != "" and bucket.is_empty():
				_restricted.erase(key)
			left -= take


func _to_string() -> String:
	var parts := PackedStringArray()
	for c in _mana:
		if _mana[c] > 0:
			parts.append("%s x%d" % [Mtg.COLOR_NAMES[c], _mana[c]])
	for key in _restricted:
		for c in _restricted[key]:
			if int(_restricted[key][c]) > 0:
				parts.append("%s x%d (%s only)" % [
					Mtg.COLOR_NAMES[c], _restricted[key][c], key])
	return "[" + ", ".join(parts) + "]"
