extends GameTest
## CR 613.8 IN LAYER 4 — the layer system's leftovers (campaign 2026-12-18,
## Feature Ledger row duel-007).
##
## L2 — "dependency is declared, not tried". Layer 4's statics that decide
## whom they animate by a TYPE (Kormus Bell's Swamps, Living Lands' Forests,
## Living Plane's and Nature's Revolt's lands, Melting's lands, Titania's
## Song's and Animate Artifact's creature-ness) declared nothing, so they
## never waited for an effect that changes those types: Soul Sculptor's
## "becomes an enchantment" on a creature land took the land away AFTER the
## Bell had already named it, and the Bell painted the Sculptor's
## enchantment black. Each now declares what it reads
## ([method StaticAbility.declaring_dependency]) and waits (CR 613.8a-b).
##
## L1 — "the land retypers go before every other layer-4 effect by
## construction". In the pool that order IS CR 613.8's: a non-retyper reads
## the land types the retypers write (Kormus Bell, Living Lands), and the
## one non-retyper a retyper depends on — Soul Sculptor ending a land's land
## type — also removes every ability the retyper touched. Pinned both ways.

const W := Mtg.ManaColor.W
const B := Mtg.ManaColor.B


## Every pack, once: the census below reads the whole pool, and the boards
## need Pack 3 (Melting, Snow-Covered Swamp) and Pack 10 (Soul Sculptor).
func before_all() -> void:
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, true)


func after_all() -> void:
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, false)


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


## Soul Sculptor ({1}{W}, {T}) makes [param target] an enchantment that has
## lost all abilities, until a player casts a creature spell.
func _sculpt(target: CardInstance) -> void:
	var sculptor := put_battlefield(0, "Soul Sculptor")
	add_mana(0, W, 2)
	assert_ok(g.activate_ability(0, sculptor, 0, [TargetRef.card(target)]))
	resolve_stack()
	assert_eq(target.cur_types, Mtg.CardType.ENCHANTMENT,
		"precondition: Soul Sculptor's type change applied")


func _enchant(pid: int, card_name: String, host: CardInstance) -> CardInstance:
	var aura := _make_instance(pid, card_name)
	g._put_on_battlefield(aura, pid, host)
	return aura


# ------------------------------------------- L2: the readers now wait --

## Kormus Bell reads "Swamp"; Soul Sculptor's type change takes the land
## type — and the Swamp with it (CR 205.1a). The Bell depends on the
## Sculptor (CR 613.8a), so the Sculptor applies first and the Bell no
## longer names the permanent: no black from the Bell's layer-5 half. In
## timestamp order the older Bell had named it first.
func test_kormus_bell_lets_go_of_a_swamp_soul_sculptor_made_an_enchantment() -> void:
	put_battlefield(0, "Kormus Bell")
	var swamp := put_battlefield(1, "Swamp")
	assert_true(swamp.is_creature(), "precondition: the Bell animates it")
	assert_eq(swamp.cur_colors, B, "precondition: and paints it black")
	_sculpt(swamp)
	assert_false(swamp.is_creature())
	assert_false(swamp.is_land())
	assert_eq(swamp.cur_subtypes.size(), 0, "no land type, no Swamp")
	assert_eq(swamp.cur_colors, 0, "the Bell no longer reaches it: colorless")
	var other := put_battlefield(1, "Swamp")
	assert_true(other.is_creature(), "every other Swamp is still the Bell's")
	assert_eq(other.cur_colors, B)


## Living Lands reads "Forest": a Forest the Sculptor made an enchantment is
## none of its Forests, so its 1/1 (layer 7b, the same effect) is not set.
func test_living_lands_lets_go_of_a_forest_soul_sculptor_made_an_enchantment() -> void:
	put_battlefield(0, "Living Lands")
	var forest := put_battlefield(1, "Forest")
	assert_eq([forest.cur_power, forest.cur_toughness], [1, 1], "precondition")
	_sculpt(forest)
	assert_false(forest.is_creature())
	assert_eq([forest.cur_power, forest.cur_toughness], [0, 0],
		"Living Lands does not apply to it at all")


## Living Plane and Melting read "land": a snow land the Sculptor made an
## enchantment keeps its snow (Melting removes it from lands only) and gets
## no 1/1 from the Plane. In timestamp order both had applied first.
func test_living_plane_and_melting_let_go_of_a_snow_land_made_an_enchantment() -> void:
	put_battlefield(0, "Living Plane")
	put_battlefield(0, "Melting")
	var snow := put_battlefield(1, "Snow-Covered Swamp")
	assert_true(snow.is_creature(), "precondition: Living Plane animates it")
	assert_eq(snow.cur_supertypes & Mtg.Supertype.SNOW, 0, "precondition: Melting")
	_sculpt(snow)
	assert_ne(snow.cur_supertypes & Mtg.Supertype.SNOW, 0,
		"no land any more: Melting does not reach it")
	assert_eq([snow.cur_power, snow.cur_toughness], [0, 0], "nor does Living Plane")
	var other := put_battlefield(1, "Snow-Covered Swamp")
	assert_eq(other.cur_supertypes & Mtg.Supertype.SNOW, 0, "every land is still Melting's")


## Titania's Song reads "noncreature artifact": an artifact it animated and
## the Sculptor made an enchantment is no artifact, so the Song's later
## halves (its size) do not follow it.
func test_titanias_song_lets_go_of_an_artifact_soul_sculptor_made_an_enchantment() -> void:
	put_battlefield(1, "Titania's Song")
	var ring := put_battlefield(1, "Sol Ring")
	assert_eq([ring.cur_power, ring.cur_toughness], [1, 1], "precondition: the Song's 1/1")
	_sculpt(ring)
	assert_false(ring.is_type(Mtg.CardType.ARTIFACT))
	assert_eq([ring.cur_power, ring.cur_toughness], [0, 0], "the Song does not apply to it")


## The loop the gap review settled (Q2) stays a loop now that both declare
## what they read: Animate Artifact and the Song each change whether the
## other applies, so the older one applies first (CR 613.8b).
func test_the_song_and_animate_artifact_are_still_a_loop() -> void:
	var tome := put_battlefield(0, "Jayemdae Tome")
	put_battlefield(1, "Titania's Song")
	_enchant(0, "Animate Artifact", tome)
	g.recalculate()
	assert_true(tome.cur_abilities_silenced, "the older Song applies first")


func test_animate_artifact_older_than_the_song_still_applies_first() -> void:
	var tome := put_battlefield(0, "Jayemdae Tome")
	_enchant(0, "Animate Artifact", tome)
	put_battlefield(1, "Titania's Song")
	g.recalculate()
	assert_true(tome.is_creature())
	assert_false(tome.cur_abilities_silenced, "the older Aura applies first")
	assert_eq([tome.cur_power, tome.cur_toughness], [4, 4])


# ------------------------------- L1: the retypers first is 613.8's order --

## Blood Moon and Soul Sculptor on an animated Mishra's Factory, in either
## timestamp order. CR 613.8a: Blood Moon depends on the Sculptor (it ends
## the Factory's land type, so Blood Moon no longer applies to it); the
## engine still applies Blood Moon first — and ends in the same place,
## because the Sculptor's own "loses all abilities" strips what Blood Moon
## gave and its type change drops the Mountain (CR 205.1a).
func _sculpted_factory(blood_moon_first: bool) -> CardInstance:
	if blood_moon_first:
		put_battlefield(0, "Blood Moon")
	var factory := put_battlefield(1, "Mishra's Factory")
	g.continuous.add_until_eot_animation(factory.id,
		Mtg.CardType.ARTIFACT | Mtg.CardType.CREATURE, 2, 2, ["assembly-worker"])
	g.recalculate()
	_sculpt(factory)
	if not blood_moon_first:
		put_battlefield(0, "Blood Moon")
	g.recalculate()
	return factory


func _assert_sculpted(factory: CardInstance, label: String) -> void:
	assert_eq(factory.cur_types, Mtg.CardType.ENCHANTMENT, label)
	assert_eq(factory.cur_subtypes.size(), 0, label + ": no Mountain, no Assembly-Worker")
	assert_eq(factory.cur_mana_abilities.size(), 0, label + ": no mana ability")
	assert_eq(factory.cur_activated_abilities.size(), 0, label)
	assert_true(factory.cur_abilities_silenced, label)
	assert_eq(factory.cur_colors, 0, label)


func test_blood_moon_older_than_soul_sculptor_on_a_factory() -> void:
	_assert_sculpted(_sculpted_factory(true), "Blood Moon older")


func test_blood_moon_newer_than_soul_sculptor_on_a_factory() -> void:
	_assert_sculpted(_sculpted_factory(false), "Blood Moon newer")


## The other direction of the construction: Kormus Bell and Living Lands
## read the land types a retyper writes, so they depend on it and apply
## after it whatever the timestamps (CR 613.8a-b).
func test_kormus_bell_follows_an_evil_presence_made_after_it() -> void:
	put_battlefield(0, "Kormus Bell")
	put_battlefield(0, "Living Lands")
	var forest := put_battlefield(1, "Forest")
	assert_true(forest.is_creature(), "precondition: a Living Lands Forest")
	_enchant(0, "Evil Presence", forest)
	g.recalculate()
	assert_eq(forest.cur_subtypes, ["swamp"] as Array[String])
	assert_true(forest.is_creature(), "the Bell's now")
	assert_eq(forest.cur_colors, B, "black: the Bell named it")


# --------------------------------------- the declarations, all of them --

## Every layer-4 static of the pool that is not a land retyper says what it
## reads ([member StaticAbility.dependency_reads]) — or reads nothing but
## the permanent it is attached to. A new one fails here until it is
## classified: a static that reads a type without saying so applies before
## an effect that changes that type (the Bell's black on a Sculptor's
## enchantment).
const READS_NOTHING := {
	"Transmogrifying Licid": "the creature it enchants",
}


func test_every_layer_four_static_of_the_pool_says_what_it_reads() -> void:
	var missing: Array[String] = []
	var seen := 0
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(String(card_name))
		var statics: Array = data.static_abilities.duplicate()
		statics.append_array(data.stack_static_abilities)
		for st in statics:
			var ability := st as StaticAbility
			if not ability.changes_types or ability.changes_land_types \
					or ability.silences_abilities:
				continue
			seen += 1
			if ability.dependency_reads.is_empty() and not ability.reads_card_types \
					and not READS_NOTHING.has(String(card_name)):
				missing.append(String(card_name))
	assert_gt(seen, 8, "the scan found the pool's layer-4 statics")
	assert_eq(missing, [] as Array[String],
		"declare what these read (StaticAbility.declaring_dependency)")


func _type_static(card_name: String) -> StaticAbility:
	for st in CardRegistry.get_card(card_name).static_abilities:
		if (st as StaticAbility).changes_types:
			return st
	return null


func test_the_layer_four_readers_name_what_they_read() -> void:
	var want := {
		"Kormus Bell": [&"type:land", &"subtype:swamp"],
		"Living Lands": [&"type:land", &"subtype:forest"],
		"Living Plane": [&"type:land"],
		"Nature's Revolt": [&"type:land"],
		"Melting": [&"type:land"],
		"Titania's Song": [&"type:artifact", &"type:creature"],
		"Animate Artifact": [&"type:artifact", &"type:creature"],
	}
	for card_name in want:
		var st := _type_static(card_name)
		assert_not_null(st, card_name)
		if st == null:
			continue
		var reads: Array = []
		reads.assign(st.dependency_reads)
		assert_eq(reads, want[card_name], card_name)
		assert_false(st.dependency_writes.is_empty(), card_name + " says what it writes")
