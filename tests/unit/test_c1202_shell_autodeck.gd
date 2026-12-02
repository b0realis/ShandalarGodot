extends GutTest
## BUG CAMPAIGN 2026-12-02 (shell) — AutoDeck and Phyrexian Dreadnought.
##
## The Deck Builder's AutoDeck window, with the Mirage sets in its pool,
## built four Phyrexian Dreadnought into every deck, whatever the seed and
## the variety: "sacrifice it unless you sacrifice any number of creatures
## with total power 12 or greater" was read as one permanent asked for, so
## the card scored as a 12/12 trampler for one mana — 23.3, where a fair
## card scores about 2.5. Each point of power asked for is now a body given
## up (2 a point, as a creature's body is priced), and the other "enters,
## sacrifice it unless you…" readings are as they were.

const WISHES_SEEDS: Array[int] = [50316, 826446, 962339]


func before_all() -> void:
	var ids: Array[String] = [MirageBlockPack.ID]
	CardPacks.set_enabled_many(ids, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	var ids: Array[String] = [MirageBlockPack.ID]
	CardPacks.set_enabled_many(ids, false)


func _card(text: String) -> CardData:
	var data := CardData.new("Probe")
	data.oracle_text = text
	return data


func test_total_power_asked_is_priced_by_the_point() -> void:
	var dreadnought := DeckModel._card("Phyrexian Dreadnought")
	assert_not_null(dreadnought, "control: Mirage is on")
	if dreadnought == null:
		return
	assert_almost_eq(AutoDeck._drawbacks(dreadnought), 24.0, 0.001, "twelve power asked for, two a point")
	var score := AutoDeck.new().score(dreadnought)
	assert_lt(score, 2.5, "no longer above a fair card: %.2f" % score)
	assert_gt(AutoDeck.new().score(DeckModel._card("Serra Angel")), score, "control: below Serra Angel")
	# The other readings of the clause are untouched.
	assert_almost_eq(AutoDeck._drawbacks(_card(
		"When this creature enters, sacrifice it unless you sacrifice three Forests.")), 6.0, 0.001)
	assert_almost_eq(AutoDeck._drawbacks(_card(
		"When this creature enters, sacrifice it unless you sacrifice two Mountains.")), 4.0, 0.001)
	assert_almost_eq(AutoDeck._drawbacks(_card(
		"When this creature enters, sacrifice it unless you discard a card.")), 1.0, 0.001)
	assert_almost_eq(AutoDeck._drawbacks(_card("As this creature enters, sacrifice any number of "
		+ "creatures. This creature's power becomes the total power of those creatures.")), 1.0, 0.001,
		"no 'unless you': the plain reading")


func _window_builder(pool: Dictionary, seed: int) -> AutoDeck:
	var wishes := AutoDeckWindow.DEFAULTS
	var auto := AutoDeck.new()
	auto.pool = pool
	auto.size = int(wishes["size"])
	auto.colors = int(wishes["colors"])
	auto.max_colors = int(wishes["max_colors"])
	auto.lean = String(wishes["lean"])
	auto.speed = String(wishes["speed"])
	auto.variety = int(wishes["variety"])
	auto.seed = seed
	return auto


func test_the_window_s_wishes_build_no_dreadnought_from_the_mirage_sets() -> void:
	var pool := AutoDeck.pool_from_sets(["mir", "vis", "wth"])
	assert_true(pool.has("Phyrexian Dreadnought"), "control: the pool holds it")
	var first: Dictionary = {}
	for seed in WISHES_SEEDS:
		var deck := _window_builder(pool, seed).build()
		assert_eq(deck.total(), 60, "seed %d: a whole deck" % seed)
		assert_false(deck.counts.has("Phyrexian Dreadnought"), "seed %d: no Dreadnought" % seed)
		if first.is_empty():
			first = deck.counts.duplicate()
	assert_eq(_window_builder(pool, WISHES_SEEDS[0]).build().counts, first, "control: a seed is still its deck")
