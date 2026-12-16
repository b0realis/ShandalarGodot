extends GutTest
## THE DECK BUILDER'S CARD FACTS FOLLOW THE POOL (robustness campaign
## 2026-12-16, rshell-3). [DeckFilter]'s facts table (a card's folded name,
## colors, ranks and folded rules text, by the card object's id) kept every
## pool it ever saw: each card-pack switch rebuilds the pool with new card
## objects, and the table grew by the whole pool each time, the old rows
## never read again. Now it is dropped with the class's other per-pool
## tables when the pool has been rebuilt ([method DeckFilter._follow_registry]).


func _pool() -> Array[CardData]:
	var out: Array[CardData] = []
	for card_name in CardRegistry.all_names():
		out.append(CardRegistry.get_card(card_name))
	return out


func test_the_facts_table_holds_one_pool_after_each_rebuild() -> void:
	CardRegistry.ensure_loaded()
	var first := _pool()
	var filter := DeckFilter.new()
	filter.text = "a"
	assert_gt(filter.apply(first).size(), 0, "control: the filter finds cards")
	for rebuild in 2:
		# What a pack switch does to the pool: the same cards, new objects.
		CardRegistry.unload()
		CardRegistry.ensure_loaded()
		var pool := _pool()
		var again := DeckFilter.new()
		again.text = "b"
		assert_gt(again.apply(pool).size(), 0, "control: the rebuilt pool is filtered")
		assert_eq(DeckFilter._facts.size(), pool.size(),
			"after rebuild %d the table holds this pool's cards, not every pool's" % (rebuild + 1))
	# The rows are made again as they are read: a filter and its sorts as before.
	var fresh := DeckFilter.new()
	fresh.sort_mode = DeckFilter.Sort.COST
	var sorted := fresh.apply(_pool())
	assert_eq(sorted.size(), CardRegistry.size(), "the whole pool, sorted")
	for i in range(1, sorted.size()):
		if mini(sorted[i - 1].cost.mana_value(), 99) > mini(sorted[i].cost.mana_value(), 99):
			fail_test("%s before %s by cost" % [sorted[i - 1].card_name, sorted[i].card_name])
			return
