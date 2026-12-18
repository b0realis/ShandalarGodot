extends CardScript
## Animate Artifact — {3}{U} — Enchantment — Aura — (2ed, uncommon)
## Oracle: Enchant artifact
##         As long as enchanted artifact isn't a creature, it's an artifact
##         creature with power and toughness each equal to its mana value.
##
## Implementation: TWO statics, one per CR 613 layer (Pack 9). The
## creature TYPE is a layer-4 effect ([method StaticAbility.changing_types],
## the same pass as Kormus Bell and Living Lands), so everything after
## layer 4 sees a creature — Humility, which applies after layer 4, takes
## the animated artifact's abilities and sizes it. The SIZE is a layer-7b
## effect ([method StaticAbility.setting_base_pt]) at the Aura's timestamp,
## so it and Humility's 1/1 apply in timestamp order (CR 613.7): the later
## one wins.
##
## "As long as enchanted artifact isn't a creature" is a LIVE test
## (CONTRIBUTING.md rule 5): an artifact that something ELSE animated — a
## Jade Statue's own {2}, Titania's Song, Xenic Poltergeist — is already a
## creature, and this Aura contributes nothing. The type half reads the
## live type in layer 4, after the animations and the early silencer pass.
## The two halves are ONE effect, keyed "animate_artifact" ([method
## StaticAbility.part_of], CR 613.6): the type half names the host it made
## a creature ([method ContinuousEffects.lock_in]) and the size half sizes
## exactly that host ([method ContinuousEffects.locked_in]) — so an
## artifact another effect animated, for however long (Xenic Poltergeist's
## "until your next upkeep"), keeps that effect's size and its place
## against a Humility (rules campaign 2026-12-09; the size half used to
## judge "a creature without this Aura" from the artifact's own types and
## until-end-of-turn animations only).


static func _is_artifact(inst: CardInstance) -> bool:
	return inst.is_type(Mtg.CardType.ARTIFACT)


const KEY := &"animate_artifact"


func build() -> CardData:
	return CardData.new("Animate Artifact", "{3}{U}", Mtg.CardType.ENCHANTMENT) \
		.enchants(TargetSpec.new(TargetSpec.Kind.PERMANENT, "target artifact", _is_artifact)) \
		.static_ability(StaticAbility.new(_animate,
			"As long as enchanted artifact isn't a creature, it's an artifact creature.") \
			.changing_types().part_of(KEY) \
			.declaring_dependency([&"type:artifact", &"type:creature"], [&"type:creature"])) \
		.static_ability(StaticAbility.new(_size,
			"As long as enchanted artifact isn't a creature, its power and toughness are each equal to its mana value.") \
			.setting_base_pt().part_of(KEY)) \
		.oracle("Enchant artifact\nAs long as enchanted artifact isn't a creature, it's an artifact creature with power and toughness each equal to its mana value.")


static func _host(game: MtgGame, source: CardInstance) -> CardInstance:
	if source.attached_to == -1:
		return null
	var host := game.find_instance(source.attached_to)
	if host == null or host.zone != Mtg.Zone.BATTLEFIELD:
		return null
	return host


## Layer 4: the creature type, while the host is not a creature already —
## and the host is named as the one the effect applies to. Only an
## ARTIFACT: a host an earlier layer-4 effect made something else (Soul
## Sculptor's "becomes an enchantment", which this waits for, CR 613.8a) is
## no "enchanted artifact" until the Aura falls off (campaign 2026-12-18).
static func _animate(game: MtgGame, source: CardInstance) -> void:
	var host := _host(game, source)
	if host == null or host.is_creature() or not host.is_type(Mtg.CardType.ARTIFACT):
		return
	host.cur_types |= Mtg.CardType.CREATURE
	game.continuous.lock_in(source, KEY, host)


## Layer 7b: the size, on the host the type half animated (CR 613.6).
static func _size(game: MtgGame, source: CardInstance) -> void:
	var host := _host(game, source)
	if host == null or not host.is_creature() \
			or not game.continuous.locked_in(source, KEY, host):
		return
	var size := host.data.cost.mana_value()
	host.cur_power = size
	host.cur_toughness = size
