class_name Evaluator
extends RefCounted
## Position and card evaluation — the AI's sense of what things are worth.
## Pure static functions over game state; no mutation, no randomness.
##
## Modeled on mage-go's eval package (a weighted position score the
## Adaptive strategy consults) at GDScript scale. Every weight is a named
## constant so tuning is legible; when profiles need to scale these,
## thread an AiProfile through rather than editing constants.

## Keyword worth, in "stat points" (a 2/2 flyer ≈ a 3/2 ground creature).
const KEYWORD_VALUE := {
	Mtg.Keyword.FLYING: 1.5,
	Mtg.Keyword.FIRST_STRIKE: 1.0,
	Mtg.Keyword.TRAMPLE: 1.0,
	Mtg.Keyword.VIGILANCE: 0.5,
	Mtg.Keyword.REACH: 0.4,
	Mtg.Keyword.BANDING: 0.3,
	# FLANKING (CR 702.25): per INSTANCE — `cur_keywords` holds one entry
	# each, and every one is another -1/-1 on a blocker without it.
	Mtg.Keyword.FLANKING: 0.5,
	# SHADOW (CR 702.28, Pack 9): evasion as good as flying's on attack —
	# almost nothing in the pool can block it — and paid back on defence
	# by [constant SHADOW_DEFENCE] (it blocks only other shadow creatures).
	Mtg.Keyword.SHADOW: 1.5,
	Mtg.Keyword.MUST_ATTACK: -0.5,   # a drawback
	Mtg.Keyword.DEFENDER: -1.0,      # can't attack
}

# Position-score weights, in the same "stat points" currency as
# KEYWORD_VALUE — one point of life is the unit everything else is priced
# against.

## THE SHADOW CREATURE'S DEFENSIVE DISCOUNT (Pack 9 E1), per point of
## toughness: a creature with shadow "can block only creatures with
## shadow" (CR 702.28b), so the toughness that makes a body a wall against
## the opponent's ground team is worth little on it. A 2/1 shade prices at
## 4.0 against a vanilla 2/1's 3.0 and a flying 2/1's 4.5; a 1/4 shade
## below a vanilla 1/4. Only shadow creatures move, and no card before
## Pack 9 has shadow, so every older board prices exactly as it did.
const SHADOW_DEFENCE := 0.5

## THE SHARE OF ITS WORTH A PHASING CREATURE KEEPS (Pack 8): present one
## turn in two, and untouchable in the other (see [method permanent_value]).
const PHASING_SHARE := 0.55

## Weight of a life-total lead. The cheapest resource, so the lowest weight.
const W_LIFE := 1.0

## Weight of a non-land board lead. Doubled because board presence both
## threatens and defends, and because [method permanent_value] is already a
## conservative number.
const W_BOARD := 2.0

## Weight of a hand-size lead — cards in hand are unrealised board.
##
## THE ONE WEIGHT A PILOT MAY CARRY ITS OWN VALUE OF (2026-09-10, the
## Forge study's casting note P11). Forge prices a card in hand at 5
## against 2 per point of life — a hand:life ratio of 2.5 where ours is
## 1.5 — and which of the two is right is a MEASUREMENT, not an argument.
## The Deck Lab measures a number by putting it on a seat, so
## [method position_score] takes an optional [AiProfile] and reads
## [member AiProfile.w_hand] from it: `--sweep w_hand=1.5,2.0,2.5`. This
## constant is that field's own default, which is why a caller that hands
## over no profile — and every shipped preset, which carries 1.5 — scores
## exactly as it did. It is NOT a difficulty knob and no rung moves it.
const W_HAND := 1.5

## Weight of a land-count lead: mana is what turns the hand into board.
const W_LANDS := 1.0

## THE DEFENDER'S DISCOUNT, per point of toughness, on top of
## [constant KEYWORD_VALUE]'s flat −1.0 (2026-09-10, the Forge study's
## combat note P6). 0.0 is the incumbent — a Wall of Stone at 7.0, above
## a Hypnotic Specter and a White Knight — and the candidate is 0.4.
## Carried by [member AiProfile.defender_scale] so the Deck Lab can put
## the two on opposite seats: `--sweep defender_scale=0,0.4`.
const DEFENDER_SCALE := 0.0

## THE ABILITY BONUS: what one activated ability, or a mana ability, adds
## to a creature's worth (2026-09-10, combat note P6). 0.0 is the
## incumbent — a Prodigal Sorcerer and a Llanowar Elves both price at a
## vanilla 1/1 — and the candidate is 0.5. Carried by
## [member AiProfile.ability_bonus]: `--sweep ability_bonus=0,0.5`.
const ABILITY_BONUS := 0.0


## Battlefield worth of one permanent (live characteristics).
##
## [param profile], when one is given, supplies the two numbers a pilot
## may carry its own values of ([member AiProfile.defender_scale] and
## [member AiProfile.ability_bonus], and see the constants above);
## without one every weight is this file's constant.
static func permanent_value(inst: CardInstance, profile: AiProfile = null) -> float:
	if inst.is_creature():
		var v := float(inst.cur_power + inst.cur_toughness)
		for k in inst.cur_keywords:
			v += KEYWORD_VALUE.get(k, 0.0)
		var defender_scale: float = DEFENDER_SCALE if profile == null \
			else profile.defender_scale
		if defender_scale != 0.0 and Mtg.Keyword.DEFENDER in inst.cur_keywords:
			v -= float(inst.cur_toughness) * defender_scale
		var ability_bonus: float = ABILITY_BONUS if profile == null \
			else profile.ability_bonus
		if ability_bonus != 0.0:
			v += ability_bonus * float(inst.cur_activated_abilities.size())
			if not inst.cur_mana_abilities.is_empty():
				v += ability_bonus
		if Mtg.Keyword.SHADOW in inst.cur_keywords:
			v -= SHADOW_DEFENCE * float(maxi(inst.cur_toughness, 0))
		# GRANTED ABILITIES (Pack 9, the Slivers; [member
		# AiProfile.forecasts_tactics]): an activated ability a static of
		# another permanent hands this creature ("All Slivers have '{2}:
		# Regenerate this permanent'") is part of what it is worth while the
		# grant lasts — on either side of the table, so a Sliver lord that
		# arms THEIR Slivers raises their board too ([AiContextValue]).
		if profile != null and profile.forecasts_tactics:
			v += granted_ability_value(inst)
		if inst.cur_protection != 0:
			v += 1.0
		if not inst.cur_landwalk.is_empty():
			v += 0.5
		v += inst.regeneration_shields * 0.5
		# PHASING (CR 702.26, Pack 8, 2026-10-03, [member
		# AiProfile.forecasts_tactics]): a body that phases out at every
		# untap step of its controller's is on the table for one turn of
		# each two — its own and the opponent's after it, then gone for
		# both of the next — so it is worth about half; a little more,
		# because nothing can touch it while it is gone.
		if profile != null and profile.forecasts_tactics \
				and Mtg.Keyword.PHASING in inst.cur_keywords and not inst.cur_cant_phase_out:
			v *= PHASING_SHARE
		return maxf(v, 0.5)
	if inst.is_land():
		return 1.0
	# Artifacts/enchantments: rough worth by cost (they earned their slot).
	return maxf(inst.data.cost.mana_value() * 0.8, 1.0)


## What the activated abilities [param inst] has but its printed card does
## not are worth on the creature — a regeneration shield or a shot at any
## target a point each, a pump, a life gain, a draw or a bounce half a
## point, anything else a quarter. 0.0 for a creature with no grant (every
## creature before Pack 9 but the few a Zombie Master arms).
static func granted_ability_value(inst: CardInstance) -> float:
	if inst.cur_activated_abilities.size() <= inst.data.activated_abilities.size():
		return 0.0
	var v := 0.0
	for a in inst.cur_activated_abilities:
		if inst.data.activated_abilities.has(a) or a.effects.is_empty():
			continue
		var e: EffectBase = a.effects[0]
		if e is RegenerateEffect or (e is DamageEffect and (e as DamageEffect).amount > 0):
			v += GRANTED_MAJOR
		elif e is PumpEffect or e is GainLifeEffect or e is DrawEffect \
				or e.ai_role == &"self_bounce":
			v += GRANTED_MINOR
		else:
			v += GRANTED_OTHER
	return v


## The three weights of [method granted_ability_value], in stat points.
const GRANTED_MAJOR := 1.0
const GRANTED_MINOR := 0.5
const GRANTED_OTHER := 0.25


## What one LAND is worth to the seat that controls it, on the same scale
## as [method permanent_value] — the number a Stone Rain, a Sinkhole or a
## Strip Mine shops by.
##
## THE REASON IT EXISTS: [method permanent_value] prices every land at
## 1.0, so land destruction hit the first land it found and could not
## tell a Tundra from an Island, a Mishra's Factory from a Mountain, or
## the only Swamp on the table from the fifth. Four things move it, all
## read off the battlefield alone (the hand is not looked at):
##
##  * SCARCITY — the fewer lands its controller has, the more each one is
##    (their only land is a turn lost; their sixth is a spare).
##    [param lands_in_hand] lets a seat pricing its OWN land count the
##    ones it is holding, which is information it may use.
##  * A DUAL — two colours in one card, the era's best lands.
##  * THE ONLY SOURCE OF A COLOUR — taking it takes every spell of that
##    colour with it, for as long as it stays gone.
##  * A LAND THAT DOES MORE THAN MAKE MANA — a Factory, a Library, a
##    Maze of Ith: the activated ability is the reason it is in the deck.
static func land_value(game: MtgGame, inst: CardInstance, lands_in_hand := 0) -> float:
	var lands := lands_in_hand
	var sources: Dictionary = {}   # colour -> how many of their lands make it
	for perm in game.players[inst.controller_id].battlefield:
		if not perm.is_land():
			continue
		lands += 1
		for ability in perm.cur_mana_abilities:
			for pair in ability.produces:
				sources[int(pair[0])] = int(sources.get(int(pair[0]), 0)) + 1
	var value := 1.0 + 3.0 / maxf(lands, 1.0)
	var colours: Dictionary = {}
	for ability in inst.cur_mana_abilities:
		for pair in ability.produces:
			colours[int(pair[0])] = true
	if colours.size() > 1:
		value += 1.0
	for colour in colours:
		if colour != Mtg.ManaColor.C and int(sources.get(colour, 0)) <= 1:
			value += 1.0
	if not inst.cur_activated_abilities.is_empty():
		value += 1.5
	return value


## THE AURAS A LAND WEARS (issue #57, 2027-01-01; [member
## AiProfile.counts_land_auras]): what goes to the graveyard with it, over
## [method land_value]. An Aura of its controller's own (Wild Growth,
## Fertile Ground, Overgrowth — and the Conquer that took the land) is
## theirs to lose and adds its worth; an opponent's (Psychic Venom, Evil
## Presence) is a burden the land would take along, and its worth comes off.
## [method land_value] reads the land's own mana and nothing that hangs on
## it, so of three Islands the computer gave up the one under its Wild
## Growth. Negative for a land better gone; 0.0 for a bare one.
static func land_dressing(game: MtgGame, inst: CardInstance) -> float:
	var worth := 0.0
	for id in inst.attachments:
		var aura := game.find_instance(int(id))
		if aura == null or aura.zone != Mtg.Zone.BATTLEFIELD or aura.phased_out:
			continue
		worth += permanent_value(aura) * (1.0 if aura.controller_id == inst.controller_id else -1.0)
	return worth


## Worth of a card as a thing to have/keep (hand, tutor, discard picks).
## A creature is sized as it ARRIVES ([method arrival_power]), not as it
## prints.
static func card_value(data: CardData) -> float:
	if data.is_land():
		return 1.5
	if data.is_creature():
		var v := float(arrival_power(data) + arrival_toughness(data))
		for k in data.keywords:
			v += KEYWORD_VALUE.get(k, 0.0)
		if data.keywords.has(Mtg.Keyword.SHADOW):
			v -= SHADOW_DEFENCE * float(maxi(arrival_toughness(data), 0))
		return v
	# Spells: cost approximates power in this pool; free Power Nine
	# artifacts are worth plenty despite {0}.
	return maxf(data.cost.mana_value() + 1.0, 2.5)


## THE BODY A CARD ARRIVES AS (2026-10-19). The owner, on Corpse Dance
## passing over a Workhorse in the graveyard: *"yes ai should also be
## aware of this"*. A creature CARD that is not on the battlefield yet — in
## a hand, a graveyard, a library a tutor reads, on the stack — is sized by
## its printed numbers PLUS the +1/+1 counters it enters with ([member
## CardData.enters_with_counters], CR 122.6): Workhorse prints 0/0 and
## arrives as a 4/4, a Spike Feeder 0/0 as a 2/2, a Triskelion 1/1 as a 4/4.
## Read as printed, the Workhorse scored nothing and was never danced.
##
## FIXED COUNTS ONLY, and that is deliberate. A body whose counters are
## decided as it arrives is not guessed here: X counters paid with the
## spell (Krakilin, Shifting Wall — the X is the caster's, priced where it
## is chosen), "a +1/+1 counter for each creature card in your graveyard"
## (read with the graveyard in hand by `MirageTactics.dies_on_arrival`),
## an entry choice (Minion of the Wastes, `TempestSpells.body_made_on_entry`).
## For those this answers the printed number, as before.
##
## On the battlefield ask the instance (`cur_power`/`cur_toughness`): the
## counters are on it by then, and statics have had their say.
static func arrival_power(data: CardData) -> int:
	return data.power + _arrival_counters(data)


## The toughness half of [method arrival_power].
static func arrival_toughness(data: CardData) -> int:
	return data.toughness + _arrival_counters(data)


## +1/+1 counters a card enters with, less any -1/-1 ones (CR 704.5q would
## take the pairs off together at once).
static func _arrival_counters(data: CardData) -> int:
	return int(data.enters_with_counters.get("+1/+1", 0)) \
		- int(data.enters_with_counters.get("-1/-1", 0))


## Overall position from [param pid]'s perspective; positive = ahead.
## The Adaptive posture (mage-go's idea) reads this: ahead → press the
## attack, behind → hold back and trade.
##
## [param profile], when one is given, supplies the weights a pilot may
## carry its own values of ([member AiProfile.w_hand], and — through
## [method permanent_value] — [member AiProfile.defender_scale] and
## [member AiProfile.ability_bonus]); without one every weight is this
## file's constant. None of the three is a difficulty knob: they are here
## so a CONSTANT can be measured on a seat instead of argued about.
static func position_score(game: MtgGame, pid: int, profile: AiProfile = null) -> float:
	var me := game.players[pid]
	var them := game.players[game.opponent_of(pid)]
	var score := (me.life - them.life) * W_LIFE
	var my_board := 0.0
	var their_board := 0.0
	for inst in me.battlefield:
		if not inst.is_land():
			my_board += permanent_value(inst, profile)
	for inst in them.battlefield:
		if not inst.is_land():
			their_board += permanent_value(inst, profile)
	score += (my_board - their_board) * W_BOARD
	var hand_weight: float = W_HAND if profile == null else profile.w_hand
	score += (me.hand.size() - them.hand.size()) * hand_weight
	var my_lands := me.battlefield.filter(func(i: CardInstance) -> bool: return i.is_land()).size()
	var their_lands := them.battlefield.filter(func(i: CardInstance) -> bool: return i.is_land()).size()
	score += (my_lands - their_lands) * W_LANDS
	if profile != null:
		score += board_terms_1997(game, pid, profile)
	return score


# --- the 1997 board-scoring terms (campaign 2026-12-09, A5) ---------------
#
# The 1997 combat-round scorer (`Ai.c:Ai_SimulateCombatRound`, described
# in the project's decompilation notes: "life weighted by own creature
# count, penalty for an empty board, per-colour mana value") had three
# terms this evaluator did not. Each is an [AiProfile] weight that is 0.0 —
# today's numbers exactly — until the Deck Lab measures it otherwise:
# [member AiProfile.life_by_creatures], [member
# AiProfile.empty_board_penalty], [member AiProfile.mana_by_color]. The
# curve is 1997's own; the penalty's size and the colour valuation are
# ours, because the notes give no usable formula for either. Every term
# reads the battlefield and the life totals only.

## 1997's creature curve for life, `M(n) = Σ_{k=1..n} (⌊24/k⌋ + 12)` (the
## scorer counted `life × M / 8`), divided by M(2) = 60 so that a seat
## with two creatures is worth its plain life: 0, 0.6, 1, 1.33, 1.63, 1.9,
## 2.17 … for 0, 1, 2, 3, 4, 5, 6 creatures.
static func life_curve(creatures: int) -> float:
	var m := 0
	for k in range(1, maxi(creatures, 0) + 1):
		m += 24 / k + 12
	return float(m) / LIFE_CURVE_BASE


## M(2) of [method life_curve].
const LIFE_CURVE_BASE := 60.0


## [param life] as a seat with [param creatures] creatures counts it under
## [param weight] (0: plain life; 1: 1997's curve; between: the blend).
static func weighted_life(life: int, creatures: int, weight: float) -> float:
	if weight == 0.0:
		return float(life)
	return float(life) * ((1.0 - weight) + weight * life_curve(creatures))


## Creatures on [param pid]'s battlefield (phased-out ones are not there).
static func creature_count(game: MtgGame, pid: int) -> int:
	var n := 0
	for inst in game.players[pid].battlefield:
		if inst.is_creature() and not inst.phased_out:
			n += 1
	return n


## A seat's MANA VALUED COLOUR BY COLOUR: for each colour (colourless
## included) the sources [param pid] controls that make it, each worth less
## than the one before — 1, 1/2, 1/3 … — so the first source of a colour
## is worth the most and the sixth Forest little.
static func color_mana(game: MtgGame, pid: int) -> float:
	var value := 0.0
	var counts := _color_sources(game, pid)
	for colour in counts:
		for k in range(1, int(counts[colour]) + 1):
			value += 1.0 / float(k)
	return value


## What [param inst]'s own mana adds to its controller's [method
## color_mana]: for each colour it makes, the share of the last source of
## that colour (1 / how many sources make it). 0.0 for a permanent that
## makes no mana.
static func mana_share(game: MtgGame, inst: CardInstance) -> float:
	var own := _colors_of(inst)
	if own.is_empty():
		return 0.0
	var counts := _color_sources(game, inst.controller_id)
	var value := 0.0
	for colour in own:
		value += 1.0 / float(maxi(int(counts.get(colour, 1)), 1))
	return value


## The three 1997 terms of [method position_score] for [param pid], on top
## of its plain life lead: 0.0 with every weight at 0.0.
static func board_terms_1997(game: MtgGame, pid: int, profile: AiProfile) -> float:
	var foe := game.opponent_of(pid)
	var score := 0.0
	var w := profile.life_by_creatures
	if w != 0.0 or profile.empty_board_penalty != 0.0:
		var mine := creature_count(game, pid)
		var theirs := creature_count(game, foe)
		if w != 0.0:
			var my_life := game.players[pid].life
			var their_life := game.players[foe].life
			score += W_LIFE * ((weighted_life(my_life, mine, w) - float(my_life))
				- (weighted_life(their_life, theirs, w) - float(their_life)))
		if mine == 0:
			score -= profile.empty_board_penalty
		if theirs == 0:
			score += profile.empty_board_penalty
	if profile.mana_by_color != 0.0:
		score += profile.mana_by_color * (color_mana(game, pid) - color_mana(game, foe))
	return score


## Colour -> how many permanents of [param pid] make it.
static func _color_sources(game: MtgGame, pid: int) -> Dictionary:
	var counts: Dictionary = {}
	for inst in game.players[pid].battlefield:
		if inst.phased_out:
			continue
		for colour in _colors_of(inst):
			counts[colour] = int(counts.get(colour, 0)) + 1
	return counts


## The colours (Mtg.ManaColor, colourless included) [param inst]'s live
## mana abilities make.
static func _colors_of(inst: CardInstance) -> Array:
	var colours: Array = []
	for ability in inst.cur_mana_abilities:
		for pair in ability.produces:
			if not colours.has(int(pair[0])):
				colours.append(int(pair[0]))
	return colours
