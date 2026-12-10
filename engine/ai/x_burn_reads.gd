extends RefCounted
## THE DECK'S OWN X BURN (campaign 1209r, fai A1, duel-035;
## [member AiProfile.counts_own_x_burn]).
##
## [method AiPlayer._holds_x_burn] keeps an X burn spell away from a
## creature while its reach is small and the game young — Forge's P7 hold,
## a rung constant. It is right where the X spell is the deck's scarce
## finisher and cheaper cards answer the small bodies: Mountain Artillery's
## two Fireballs beside four Lightning Bolts, two Orcish Artillery and two
## Rods of Ruin, where a Fireball for two at a Grizzly Bears is the
## finisher thrown away. And it is wrong where the X spells ARE the
## removal: Crag Hydra (four Fireball, four Disintegrate, two Lightning
## Bolt) lost −3.9 ±1.7 to this one knob as a Wizard (docs/ai-difficulty.md
## §4.6) — it held the only answers it had while a Savannah Lions got on
## with it.
##
## So the hold reads the seat's OWN registered list ([member
## MtgPlayer.deck_names] — its own decklist, public to it; never a library
## order, docs/fair-play.md) and asks one thing of it: are the X burn
## spells the MAJORITY of the deck's ways to kill a creature? When they
## are, nothing else is coming to answer the small bodies and the hold is
## lifted; when they are not, the X spell is the reach the other answers
## protect, and the hold stands as it was.
##
## "WHAT ELSE CAN FINISH" is read as what else can finish a CREATURE,
## because that is the question the hold answers — whether to point the X
## spell at one. Counted, per copy in the list: a spell whose damage is
## PRINTED aimed at a creature or any target (Lightning Bolt), a spell that
## destroys or exiles a creature (Terror, Swords to Plowshares), a sweeper
## that damages creatures or destroys them (Inferno, Earthquake, Wrath of
## God), and a permanent with an activated ability of either kind (Orcish
## Artillery, Rod of Ruin, Royal Assassin). An X burn is a TARGETED spell
## whose X is its damage and can be aimed at a creature ([member
## EffectIntent.damage_uses_x], not a sweeper — an Earthquake is the
## other kind). Lands, creatures' bodies, bounce and taps are not answers.
##
## A list that holds no X burn at all (a test board, a card brought in
## from outside the game) reads as scarce, which is the hold as it was.
## Nothing here names a card: the shapes are [EffectIntent]'s.

const NONE := 0
const X_BURN := 1
const ANSWER := 2


## `{x, others}` — copies of X burn and of the other creature answers in
## [param names] (a decklist, one entry per copy).
static func census(names: Array) -> Dictionary:
	var roles := {}
	var x := 0
	var others := 0
	for entry in names:
		var card_name := String(entry)
		if not roles.has(card_name):
			roles[card_name] = role_of(CardRegistry.get_card(card_name))
		match int(roles[card_name]):
			X_BURN:
				x += 1
			ANSWER:
				others += 1
	return {"x": x, "others": others}


## Are the X burn spells of this census the majority of its creature
## answers — the deck whose X spells ARE its removal?
static func x_is_the_removal(counted: Dictionary) -> bool:
	return int(counted.get("x", 0)) > int(counted.get("others", 0))


## [constant X_BURN], [constant ANSWER] or [constant NONE] for one card.
static func role_of(data: CardData) -> int:
	if data == null or data.is_land():
		return NONE
	if not data.is_modal():
		var intent := EffectIntent.read(data.spell_effects, data.card_name)
		if intent.damage_uses_x and intent.sweeper == null \
				and _aims_at_creatures(intent.target_spec):
			return X_BURN
		if _answers(intent):
			return ANSWER
	for ability in data.activated_abilities:
		if _answers(EffectIntent.read(ability.effects, data.card_name)):
			return ANSWER
	return NONE


static func _answers(intent: EffectIntent) -> bool:
	if intent.sweeper is DamageAllEffect:
		return true
	if intent.sweeper is DestroyAllEffect:
		return (intent.sweeper as DestroyAllEffect).description.contains("creature")
	if not _aims_at_creatures(intent.target_spec):
		return false
	return intent.removes or intent.damage > 0 or intent.damage_uses_x


static func _aims_at_creatures(spec: TargetSpec) -> bool:
	if spec == null:
		return false
	return spec.kind == TargetSpec.Kind.CREATURE or spec.kind == TargetSpec.Kind.ANY
