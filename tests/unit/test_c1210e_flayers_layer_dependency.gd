extends GameTest
## CR 613.8 — DEPENDENCY ORDER IN EVERY LAYER PASS (campaign 2026-12-10).
##
## [LayerDependency] is the order (613.8b-c): a dependent effect waits for
## what it depends on, a loop goes by timestamp, and the question is asked
## again after each application. Each pass of ContinuousEffects asks
## WHETHER one effect depends on another its own way — the land retypers and
## the silencers by trying the other effect on the board, the card-type and
## layer-6 readers by what their statics declare they read and write — and
## layer 3 orders one object's text changes by trying them on its words.
##
## The pool pairs pinned here are the ones the engine got wrong before:
## a Blanket of Night newer than Conversion, a Blood Moon that changes none
## of Conversion's Mountains, Escaped Shapeshifter under an older
## Chaosphere, two text changes on one dual land and on Paladin en-Vec, and
## a live silencer reached only by a newer one.


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, false)


# ------------------------------------------------------ the order itself --

## Entries in timestamp order with a fixed dependency relation: a list of
## [dependent, dependency] name pairs.
func _order(names: Array, edges: Array) -> Array:
	var entries: Array = []
	for n in names:
		entries.append({"name": n})
	var out: Array = []
	for entry in LayerDependency.order(entries, func(a: Dictionary, b: Dictionary) -> bool:
			return edges.has([a["name"], b["name"]])):
		out.append(entry["name"])
	return out


func test_no_dependency_is_timestamp_order() -> void:
	assert_eq(_order(["a", "b", "c"], []), ["a", "b", "c"])


func test_a_dependent_effect_waits_for_what_it_depends_on() -> void:
	assert_eq(_order(["a", "b", "c"], [["a", "c"]]), ["b", "c", "a"],
		"a waits until c has applied; b was free and earlier")


func test_a_loop_goes_by_timestamp_and_what_depends_on_it_waits() -> void:
	# a <-> b is a loop; c (the oldest) depends on a, outside the loop. The
	# loop's members go by timestamp; c "waits to apply until just after"
	# a (CR 613.8b), so it applies before the newer b.
	assert_eq(_order(["c", "a", "b"], [["a", "b"], ["b", "a"], ["c", "a"]]),
		["a", "c", "b"], "a (the loop's older member), then c, then b")


func test_a_loop_member_does_not_wait_for_its_loop() -> void:
	assert_eq(_order(["a", "b", "z"], [["a", "b"], ["b", "a"]]), ["a", "b", "z"])


func test_a_loop_member_waits_for_what_it_depends_on_outside_it() -> void:
	# a's one dependency is inside its loop, which the rule ignores; b also
	# depends on z, outside the loop, and waits for it.
	assert_eq(_order(["a", "b", "z"], [["a", "b"], ["b", "a"], ["b", "z"]]),
		["a", "z", "b"], "a free, b after z")


func test_the_question_is_asked_again_after_each_application() -> void:
	# CR 613.8c: "a" depends on "b" only until "c" has applied.
	var applied: Array = []
	var entries: Array = [{"name": "a"}, {"name": "b"}, {"name": "c"}]
	LayerDependency.run(entries,
		func(x: Dictionary, y: Dictionary) -> bool:
			return x["name"] == "a" and y["name"] == "b" and not applied.has("c"),
		func(x: Dictionary) -> void: applied.append(x["name"]))
	assert_eq(applied, ["b", "a", "c"], "before c applied, a waited for b")


func test_declared_keys_meet_by_kind_and_wildcard() -> void:
	assert_true(LayerDependency.declared([&"ability:flying"], [&"ability:flying"]))
	assert_false(LayerDependency.declared([&"ability:flying"], [&"ability:reach"]))
	assert_true(LayerDependency.declared([&"ability:flying"], [&"ability:*"]))
	assert_true(LayerDependency.declared([&"type:*"], [&"type:creature"]))
	assert_false(LayerDependency.declared([&"type:enchantment"], [&"type:creature"]))
	assert_false(LayerDependency.declared([&"type:*"], [&"ability:*"]))
	assert_true(LayerDependency.declared([&"color"], [&"*"]))
	assert_false(LayerDependency.declared([], [&"*"]))


# ------------------------------------------------- layer 4: land types --

func _types(inst: CardInstance) -> Array:
	var out: Array = inst.cur_subtypes.duplicate()
	out.sort()
	return out


## Blanket of Night only ADDS a Swamp: it changes no Mountain, so an older
## Conversion does not depend on it and applies first (CR 613.7) — the
## Mountain is a Plains, and then a Swamp too. Every writer used to go
## before every reader, and Conversion then wiped the Swamp.
func test_an_older_conversion_does_not_wait_for_blanket_of_night() -> void:
	CardPacks.set_enabled("pack-8", true)
	before_each()
	put_battlefield(0, "Conversion")
	put_battlefield(1, "Blanket of Night")
	var mountain := put_battlefield(1, "Mountain")
	assert_eq(_types(mountain), ["plains", "swamp"],
		"Conversion first (older, independent), then the Blanket's Swamp")


func test_a_newer_conversion_still_comes_after_the_blanket() -> void:
	CardPacks.set_enabled("pack-8", true)
	before_each()
	put_battlefield(1, "Blanket of Night")
	put_battlefield(0, "Conversion")
	var mountain := put_battlefield(1, "Mountain")
	assert_eq(_types(mountain), ["plains"], "timestamp order: the Blanket, then Conversion")


## Blood Moon changes what Conversion applies to while a nonbasic land that
## is not a Mountain is there (a Mishra's Factory): Conversion waits for it.
func test_conversion_waits_for_a_blood_moon_that_makes_new_mountains() -> void:
	put_battlefield(0, "Conversion")
	put_battlefield(1, "Blood Moon")
	var factory := put_battlefield(1, "Mishra's Factory")
	var volcanic := put_battlefield(1, "Volcanic Island")
	assert_eq(_types(factory), ["plains"])
	assert_eq(_types(volcanic), ["plains"], "Blood Moon first, then Conversion, for every land")


## …but a Blood Moon whose only nonbasic land is a Mountain already
## (Volcanic Island) changes none of Conversion's Mountains: the two are
## independent and timestamps decide — the newer Blood Moon has the last
## word on the Island.
func test_a_blood_moon_that_changes_no_mountain_goes_by_timestamp() -> void:
	put_battlefield(0, "Conversion")
	put_battlefield(1, "Blood Moon")
	var volcanic := put_battlefield(1, "Volcanic Island")
	var mountain := put_battlefield(1, "Mountain")
	assert_eq(_types(volcanic), ["mountain"], "Conversion (older), then Blood Moon")
	assert_eq(_types(mountain), ["plains"], "a basic Mountain is Conversion's alone")


func test_a_trial_leaves_the_board_as_it_found_it() -> void:
	put_battlefield(0, "Conversion")
	put_battlefield(1, "Blood Moon")
	var factory := put_battlefield(1, "Mishra's Factory")
	var mana_before: Array = []
	for ability in factory.cur_mana_abilities:
		mana_before.append(ability.produces)
	for i in 3:
		g.recalculate()
	var mana_after: Array = []
	for ability in factory.cur_mana_abilities:
		mana_after.append(ability.produces)
	assert_eq(mana_after, mana_before, "recalculating again changes nothing")
	assert_eq(factory.cur_activated_abilities.size(), 0, "CR 305.7: the Factory's abilities stay gone")


# ------------------------------------------------- layer 6: the readers --

## Escaped Shapeshifter WRITES the flying that Chaosphere READS ("creatures
## without flying have reach"): the Shapeshifter applies first whatever the
## timestamps, so with an opposing flyer it flies and has no reach. In
## timestamp order an older Chaosphere had given it reach first.
func test_escaped_shapeshifter_goes_before_an_older_chaosphere() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardPacks.set_enabled("pack-9", true)
	before_each()
	put_battlefield(0, "Chaosphere")
	put_battlefield(0, "Serra Angel")
	var shifter := put_battlefield(1, "Escaped Shapeshifter")
	assert_true(shifter.has_keyword(Mtg.Keyword.FLYING), "it copies the Angel's flying")
	assert_false(shifter.cur_keywords.has(Mtg.Keyword.REACH),
		"a creature WITH flying gets no reach from Chaosphere")
	var bears := put_battlefield(1, "Grizzly Bears")
	assert_true(bears.cur_keywords.has(Mtg.Keyword.REACH), "a ground creature still has reach")


func test_the_readers_say_what_they_read_and_write() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardPacks.set_enabled("pack-9", true)
	before_each()
	var sphere: StaticAbility = CardRegistry.get_card("Chaosphere").static_abilities[0]
	assert_eq(sphere.dependency_reads, [&"ability:flying"] as Array[StringName])
	assert_eq(sphere.dependency_writes, [&"ability:reach"] as Array[StringName])
	var shifter: StaticAbility = CardRegistry.get_card("Escaped Shapeshifter").static_abilities[0]
	assert_true(shifter.dependency_writes.has(&"ability:flying"))


# ------------------------------------------------- the silencers (6) --

## A synthetic creature whose static silences the creatures [param victim]
## names (a Humility of one name).
func _silencer(card_name: String, victim: String) -> CardData:
	return CardData.new(card_name, "{1}", Mtg.CardType.CREATURE).pt(1, 1) \
		.static_ability(StaticAbility.removing_all_abilities(
			func(_game: MtgGame, _source: CardInstance, inst: CardInstance) -> bool:
				return inst.data.card_name == victim,
			"%s loses all abilities." % victim))


## The OLDER silencer's source is reached by the NEWER one, which it does
## not reach: its effect depends on the newer (the newer would end its
## existence, CR 613.8a), so the newer applies first and the older applies
## nothing — the Serra Angel it names keeps flying. In timestamp order the
## older had silenced the Angel before it was silenced itself.
func test_a_silencer_reached_only_by_a_newer_one_applies_nothing() -> void:
	before_each()
	var angel := put_battlefield(1, "Serra Angel")
	put_synthetic(0, _silencer("Older Hush", "Serra Angel"))
	put_synthetic(0, _silencer("Newer Hush", "Older Hush"))
	assert_true(angel.has_keyword(Mtg.Keyword.FLYING),
		"the older silencer lost its ability before it could apply")


func test_two_silencers_that_reach_each_other_go_by_timestamp() -> void:
	before_each()
	var first := put_synthetic(0, _silencer("Hush A", "Hush B"))
	var second := put_synthetic(0, _silencer("Hush B", "Hush A"))
	assert_false(first.cur_abilities_silenced, "the older applied first")
	assert_true(second.cur_abilities_silenced, "and the newer, silenced, applied nothing")


# ------------------------------------------------- layer 3: text changes --

## Two Magical Hacks on a Tundra (Plains Island): "Island" to "Swamp", then
## "Plains" to "Island". The first depends on the second — the second
## gives it an Island to change (CR 613.8a) — so the second applies first
## and the Tundra is a Swamp. In creation order it was an Island Swamp.
func test_two_hacks_on_a_dual_land_follow_their_dependency() -> void:
	before_each()
	var tundra := put_battlefield(0, "Tundra")
	g.change_text(tundra, "land_type", "island", "swamp")
	g.change_text(tundra, "land_type", "plains", "island")
	assert_eq(_types(tundra), ["swamp"])
	assert_eq(tundra.cur_mana_abilities.size(), 1)
	assert_eq(int(tundra.cur_mana_abilities[0].produces[0][0]), Mtg.ManaColor.B,
		"it taps for black only")
	assert_eq(tundra.text_changes.size(), 2, "the stored changes keep their order")


func test_two_hacks_already_in_order_are_unchanged() -> void:
	before_each()
	var tundra := put_battlefield(0, "Tundra")
	g.change_text(tundra, "land_type", "plains", "island")
	g.change_text(tundra, "land_type", "island", "swamp")
	assert_eq(_types(tundra), ["swamp"], "Plains Island -> Island -> Swamp")


## Paladin en-Vec has protection from black and from red. Two Sleights of
## Mind, "red" to "white" and then "black" to "red": the first depends on
## the second, which brings it another red to change (CR 613.8a), so the
## second applies first and the Paladin ends with protection from white
## alone. In creation order it kept protection from red as well.
func test_two_sleights_on_one_permanent_follow_their_dependency() -> void:
	CardPacks.set_enabled("pack-9", true)
	before_each()
	var paladin := put_battlefield(0, "Paladin en-Vec")
	assert_eq(paladin.text_protection(), Mtg.ManaColor.B | Mtg.ManaColor.R, "precondition")
	g.change_text(paladin, "color_word", Mtg.ManaColor.R, Mtg.ManaColor.W)
	g.change_text(paladin, "color_word", Mtg.ManaColor.B, Mtg.ManaColor.R)
	assert_eq(paladin.text_protection(), Mtg.ManaColor.W,
		"black -> red first, then every red -> white")
	assert_eq(paladin.cur_protection, Mtg.ManaColor.W)
