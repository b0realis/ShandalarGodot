extends GutTest
## EDIT DECK SORTS A BIG HERO'S CARDS ONCE (the smoothness campaign of
## 2026-12-07, smoothshell F2). Under a pool the Inventory is redrawn on every
## add, remove, sale and letter typed, and [method
## DeckBuilderScreen._sealed_library] handed the filter a new Array each time;
## [method DeckFilter.apply] keeps its sort for the same Array only, so a
## 3,000-card hero was sorted again on each (32-40 ms). The same Array now
## while the pool's names stand — and a new one when a name comes or goes, the
## pool changes or the registry reloads; the same cards in the same order.

var builder: AdventureBuilder
var player: AdventurePlayer
var spells: Array[String] = []


func before_each() -> void:
	CardRegistry.ensure_loaded()
	spells.clear()
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(String(card_name))
		if data != null and not data.is_land():
			spells.append(String(card_name))
	player = AdventurePlayer.new()
	player.difficulty = 1
	player.gold = 100
	for i in 17:
		player.cards.append({"card": "Forest", "decks": [0]})
	for card_name in spells:
		player.cards.append({"card": card_name, "decks": []})
	player.current_deck = 0


func _open() -> void:
	builder = AdventureBuilder.new()
	builder.player = player
	add_child_autofree(builder)
	await get_tree().process_frame


## The names the Inventory lists, in order.
func _listed() -> Array[String]:
	var out: Array[String] = []
	for entry in builder._inventory._entries:
		out.append((entry[0] as CardData).card_name)
	return out


## What the Inventory would list from a library built afresh (through the
## builder's own filter: call it last, it sorts that Array).
func _listed_afresh() -> Array[String]:
	var fresh: Array = []
	for card_name in builder.sealed.names():
		if CardRegistry.has_card(card_name):
			fresh.append(CardRegistry.get_card(card_name))
	var out: Array[String] = []
	for data in builder.filter.apply(fresh):
		var left: int = builder.sealed.copies_of(data.card_name) - builder.deck.copies_of(data.card_name)
		if left > 0:
			out.append(data.card_name)
	return out


func test_the_same_array_while_the_names_stand() -> void:
	assert_gt(spells.size(), 100, "a hero of many cards")
	await _open()
	var library := builder._sealed_library()
	assert_eq(library.size(), spells.size() + 1, "every card the hero owns, Forest too")
	assert_true(is_same(library, builder._sealed_library()), "handed the filter the same Array")
	var order: Array = builder.filter._order
	assert_false(order.is_empty(), "the first fill sorted the cards")
	var card_name := spells[spells.size() / 2]
	assert_true(builder._add_one(card_name), "a card in")
	assert_true(is_same(order, builder.filter._order), "an add does not sort the cards again")
	builder._remove_one(card_name)
	assert_true(is_same(order, builder.filter._order), "a remove does not sort them again")
	builder._filter_bar.search_field.text = "a"
	builder._filter_bar.search_field.text_changed.emit("a")
	builder._filter_bar.search_field.text = "al"
	builder._filter_bar.search_field.text_changed.emit("al")
	assert_true(is_same(order, builder.filter._order), "a letter typed does not sort them again")
	assert_eq(_listed(), _listed_afresh(), "the same cards in the same order as a fresh library gives")
	builder._filter_bar.search_field.text = ""
	builder._filter_bar.search_field.text_changed.emit("")
	assert_eq(_listed(), _listed_afresh())


func test_a_name_gone_keeps_it_and_a_new_name_builds_it_anew() -> void:
	await _open()
	var library := builder._sealed_library()
	var order: Array = builder.filter._order
	var gone := spells[3]
	assert_true(_listed().has(gone))
	# As the adventure's sale of the last copy does ([method AdventureBuilder.sell]).
	builder.sealed.counts.erase(gone)
	builder.refresh()
	assert_true(is_same(library, builder._sealed_library()), "a name gone: the same Array")
	assert_true(is_same(order, builder.filter._order), "and no sort again")
	assert_false(_listed().has(gone), "the sold card is not listed: it has no copy")
	# A copy count changed and nothing else: the same Array.
	builder.sealed.counts[spells[4]] = 3
	assert_true(is_same(library, builder._sealed_library()), "a count is not a name")
	# A name come back: it was in the Array all along.
	builder.sealed.counts[gone] = 1
	builder.refresh()
	assert_true(is_same(library, builder._sealed_library()))
	assert_true(_listed().has(gone), "listed again with its copy")
	# A name the Array never held (a pick, a deal).
	assert_true(CardRegistry.has_card("Island"))
	assert_false(_listed().has("Island"))
	builder.sealed.counts["Island"] = 2
	var grown := builder._sealed_library()
	assert_false(is_same(library, grown), "a new name: a new Array")
	assert_eq(grown.size(), library.size() + 1)
	builder.refresh()
	assert_true(_listed().has("Island"), "the new card listed")
	assert_eq(_listed(), _listed_afresh(), "the same cards in the same order as a fresh library gives")
	# Another pool in force.
	var other := SealedPool.new()
	other.counts = {"Forest": 5, spells[0]: 1}
	builder._put_pool_in_force(other)
	var expected: Array[String] = ["Forest", spells[0]]
	expected.sort()
	var theirs: Array[String] = []
	for data in builder._sealed_library():
		theirs.append((data as CardData).card_name)
	assert_eq(theirs, expected, "the other pool's cards, by name")


func test_a_registry_load_builds_it_anew() -> void:
	await _open()
	var library := builder._sealed_library()
	var was := CardRegistry.revision
	CardRegistry.revision = was + 1
	var after := builder._sealed_library()
	CardRegistry.revision = was
	assert_false(is_same(library, after), "a reload's cards, not the last load's")
	assert_eq(after.size(), library.size())
