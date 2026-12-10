extends RefCounted
## THE THREAT A SPELL ON THE STACK IS TO THIS SEAT (campaign 1209r, fai A2,
## duel-036; [member AiProfile.prices_threats]).
##
## [method AiPlayer._counter_clears_bar] priced every opposing spell by its
## PRINTED worth ([method Evaluator.card_value]) against [member
## AiProfile.counter_threshold], so the bar answered the wrong question:
## a Magician (bar 7.0) countered a Wall of Stone (0/8 defender, 7.0) and let
## a Hypnotic Specter (2/2 flier, 5.5) resolve — the wall that will never
## deal it a point and the flier that takes a card a turn. A printed worth
## is what a card is worth to HOLD; what a counter has to weigh is what the
## spell would DO to this seat.
##
## [method price] answers that on the same stat scale as the bar, out of
## readers the pilot already has, and never out of anything hidden (the
## spell on the stack, its targets and its X are public; the rest is the
## board — docs/fair-play.md):
##
##  * A CREATURE: its worth as it arrives, a DEFENDER's at a share (it can
##    only stand in the way: [constant DEFENDER_SHARE]); its power once more
##    when it is EVASIVE and nothing of ours can block it — flying or shadow
##    with no flier, reach or shade of ours, fear with no artifact or black
##    creature, "can't be blocked", a landwalk whose land we control —
##    because an unanswered evader's power IS its clock (a plain body is
##    not, even into an empty board: [method _evasive]); and a share for each activated
##    ability that hurts us or draws, and each trigger on damage it deals
##    (the Specter's discard) — [constant ABILITY_SHARE], at most
##    [constant ABILITY_CAP] of them.
##  * A NON-CREATURE PERMANENT: its printed worth, or — when that is less —
##    [constant ENGINE_BASE] plus the same share per repeatable activated
##    ability that draws, deals damage, destroys, bounces or taps: the
##    cheap engine that comes back every turn.
##  * A SPELL AIMED AT A PERMANENT OF OURS: that permanent's LIVE worth
##    ([method Evaluator.permanent_value]: an enchanted, pumped creature as
##    it stands) — the counter-war line already read the printed card.
##  * A SWEEPER: what it takes off our board net of theirs
##    ([method AiPlayer._their_sweep_loss], [method AiPlayer._counter_shape]'s
##    own reading of it).
##  * DAMAGE AT OUR FACE at the life price ([method AiPlayer._life_price]),
##    CARDS it makes us discard and cards it DRAWS its caster at the hand's
##    weight ([member AiProfile.w_hand]).
##
## A non-creature spell is never priced BELOW its printed worth (the bar
## as it was is the floor); a creature is priced by what it does, which is
## why a wall falls under the Magician's bar and a Specter clears it.
## Nothing here names a card.

## A defender's share of its printed worth: it can only block.
const DEFENDER_SHARE := 0.5

## What one threatening ability adds, in stat points (a 1/1's worth: a
## Prodigal Sorcerer's ping is a removal a turn).
const ABILITY_SHARE := 2.0

## At most this many abilities are counted on one card.
const ABILITY_CAP := 2

## A non-creature engine's floor before its abilities: a two-mana
## permanent's printed worth. Its cost already prices it in this pool
## (Evaluator.card_value), so the engine reading only LIFTS a cheap engine
## to the floor plus its abilities and never adds to a dear one — a Book
## of Rass at six mana stays the 7.0 it prints, and a Mana Drain never
## burns six life for it (review of 2026-10-21, ai-4).
const ENGINE_BASE := 3.0


## The threat [param top] — an opposing spell on the stack — is to
## [param pilot]'s seat, on [method Evaluator.card_value]'s scale.
static func price(game: MtgGame, pilot, top: StackItem) -> float:
	var card := top.card
	if card == null:
		return 0.0
	var data := card.data
	var pid: int = pilot.pid
	var me := game.players[pid]
	var threat := 0.0
	if data.is_creature():
		threat = creature_threat(game, pilot, data)
	else:
		threat = Evaluator.card_value(data)
		if data.is_permanent_type():
			var engine := _ability_threat(data)
			if engine > 0.0:
				threat = maxf(threat, ENGINE_BASE + engine)
	var intent: EffectIntent = pilot._intent_of(card)
	# Aimed at a permanent of ours: what it is worth as it stands.
	for t in top.targets:
		if t == null or t.is_player:
			continue
		var target := game.find_instance(t.instance_id)
		if target != null and target.controller_id == pid \
				and target.zone == Mtg.Zone.BATTLEFIELD:
			threat = maxf(threat, Evaluator.permanent_value(target, pilot.profile))
	# A sweeper: our loss net of theirs.
	if intent.sweeper != null:
		threat = maxf(threat, pilot._their_sweep_loss(game, intent.sweeper, top.x_value))
	# Damage at our face, at what our life is worth now.
	var at_us: int = pilot._damage_at_us(game, top, intent)
	if at_us > 0:
		threat = maxf(threat, float(at_us) * float(pilot._life_price(me.life)))
	# Cards: our discards, their draws.
	var hand_weight: float = pilot.profile.w_hand
	var discards := _discards_at_us(top, intent, pid, me.hand.size())
	var drawn := _draws_for_them(top, intent, pid)
	if discards > 0 or drawn > 0:
		threat = maxf(threat, float(discards + drawn) * hand_weight)
	return threat


## A creature card's threat as it would arrive on the battlefield.
static func creature_threat(game: MtgGame, pilot, data: CardData) -> float:
	var worth := Evaluator.card_value(data)
	if data.keywords.has(Mtg.Keyword.DEFENDER):
		return maxf(worth * DEFENDER_SHARE, 0.5)
	if Evaluator.arrival_power(data) > 0 and _evasive(data) \
			and not _blockable_by_us(game, pilot.pid, data):
		worth += float(Evaluator.arrival_power(data))
	return worth + _ability_threat(data)


## Does [param data] print a way past blockers — flying, shadow, fear,
## "can't be blocked", a landwalk? A body without one is no clock our
## board could not meet one day, even while our board is empty: a Wizard
## that Forced a Grizzly Bears into an empty table (bug pass 2026-10-03)
## must not find a new road to the same card.
static func _evasive(data: CardData) -> bool:
	if not data.landwalk.is_empty():
		return true
	for keyword in [Mtg.Keyword.FLYING, Mtg.Keyword.SHADOW, Mtg.Keyword.FEAR,
			Mtg.Keyword.UNBLOCKABLE]:
		if data.keywords.has(keyword):
			return true
	return false


## The share each threatening ability of [param data] adds.
static func _ability_threat(data: CardData) -> float:
	var count := 0
	for ability in data.activated_abilities:
		var intent := EffectIntent.read(ability.effects, data.card_name)
		if intent.damage > 0 or intent.damage_uses_x or intent.removes \
				or intent.bounces or intent.taps or intent.draws > 0 \
				or intent.draws_use_x or intent.discards != 0:
			count += 1
	if data.is_creature():
		for trigger in data.triggered_abilities:
			if trigger.event_type == Mtg.EventType.DAMAGE_DEALT:
				count += 1
	return float(mini(count, ABILITY_CAP)) * ABILITY_SHARE


## Could any creature of [param pid]'s block a body with [param data]'s
## printed evasion? Read off our live board — every creature of ours,
## tapped ones too (they untap before it attacks).
static func _blockable_by_us(game: MtgGame, pid: int, data: CardData) -> bool:
	if data.keywords.has(Mtg.Keyword.UNBLOCKABLE):
		return false
	for land_type in data.landwalk:
		for perm in game.players[pid].battlefield:
			if perm.is_land() and perm.has_subtype(String(land_type)):
				return false
	var flying := data.keywords.has(Mtg.Keyword.FLYING)
	var shadow := data.keywords.has(Mtg.Keyword.SHADOW)
	var fear := data.keywords.has(Mtg.Keyword.FEAR)
	for perm in game.players[pid].battlefield:
		if not perm.is_creature():
			continue
		if shadow != perm.has_keyword(Mtg.Keyword.SHADOW):
			continue
		if flying and not (perm.has_keyword(Mtg.Keyword.FLYING)
				or perm.has_keyword(Mtg.Keyword.REACH)):
			continue
		if fear and not perm.is_type(Mtg.CardType.ARTIFACT) \
				and (perm.cur_colors & Mtg.ManaColor.B) == 0:
			continue
		return true
	return false


## The cards [param top] would make THIS seat discard.
static func _discards_at_us(top: StackItem, intent: EffectIntent, pid: int,
		hand: int) -> int:
	if intent.discards == 0:
		return 0
	var aimed := false
	var at_us := false
	for t in top.targets:
		if t != null and t.is_player:
			aimed = true
			if t.player_id == pid:
				at_us = true
	if aimed and not at_us:
		return 0
	var count := intent.discards
	if count < 0:
		count = top.x_value if top.x_value > 0 else hand
	return mini(count, hand)


## The cards [param top] would draw its own caster: a draw aimed at no
## player, or at its caster.
static func _draws_for_them(top: StackItem, intent: EffectIntent, pid: int) -> int:
	if intent.draws <= 0 and not intent.draws_use_x:
		return 0
	for t in top.targets:
		if t != null and t.is_player and t.player_id == pid:
			return 0   # a draw at OUR library is [method AiPlayer._draw_at_us]'s
	return intent.draws + (top.x_value if intent.draws_use_x else 0)
