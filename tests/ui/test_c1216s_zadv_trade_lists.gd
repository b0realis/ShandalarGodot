extends GutTest
## THE TRADERS' LONG LISTS WITHOUT READING THE BAG AND THE CARDS AGAIN
## (smoothness campaign of 2026-12-16, sadv-2): every refresh of a trader —
## each pause in the typing, chip, sort step and trade — walked the hero's
## whole bag three times (1.2–1.5 ms each at 3,000 cards), and every order
## of the list looked each card up in the registry and folded its name
## again (8–21 ms for the Bazaar's 3,630 cards). Now the bag's counts are
## read again only when the bag has changed, and a list's sorting facts
## once for it — the same rows, the same order, the same dimming.

const SORTS := 7

var player: AdventurePlayer


func before_each() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Trader Probe"
	setup.color = "green"
	setup.difficulty = 1
	setup.seed_text = "4242"
	var record := setup.resolve({})
	player = AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.gold = 100000
	CardTradePane._orders.clear()
	CardTradePane._sort_tables.clear()


func after_each() -> void:
	CardTradePane.remember_sort(CardTradePane.Sort.NAME)


func _pane() -> CardTradePane:
	var pane := CardTradePane.new()
	pane.player = player
	pane.way = CardTrade.BAZAAR
	add_child_autofree(pane)
	return pane


## [param rows] in [param order] as the list was ordered before: each card's
## rank read off the registry ([method CardTradePane._rank]), its name
## folded, ties by name.
func _as_before(rows: Array[Dictionary], order: int) -> Array[String]:
	var sets := CardRegistry.active_set_order()
	var keys := PackedStringArray()
	for i in rows.size():
		keys.append("%s%s%s%s%d" % [CardTradePane._rank(order, rows[i], sets), CardTradePane._CUT,
			DeckFilter.fold(String(rows[i]["name"])), CardTradePane._CUT, i])
	keys.sort()
	var out: Array[String] = []
	for key in keys:
		out.append(String(rows[int(key.substr(key.rfind(CardTradePane._CUT) + 1))]["name"]))
	return out


func _names(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row in rows:
		out.append(String(row["name"]))
	return out


func test_every_order_is_the_order_it_was() -> void:
	var rows := CardTrade.for_trader(player, CardTrade.BAZAAR)
	assert_gt(rows.size(), 800, "control: the Bazaar's whole list")
	for order in SORTS:
		assert_eq(_names(CardTradePane.in_order(rows, order)), _as_before(rows, order),
			CardTradePane.SORT_WORDS[order])
	assert_eq(CardTradePane._sort_tables.size(), 1, "the list's sorting facts read once, for every order")


func test_the_bag_is_read_again_only_when_it_changed() -> void:
	player.cards.append({"card": "Serra Angel", "decks": []})
	var pane := _pane()
	var owned: Dictionary = pane._fill["owned"]
	pane._search.text = "a"
	pane.refresh()
	pane._search.text = ""
	pane.refresh()
	pane._step_sort(1)
	assert_true(is_same(pane._fill["owned"], owned), "no trade, no change: the bag not walked again")
	# A trade: the bag has changed, and the list says so.
	pane.choose("Lightning Bolt")
	pane.trade_chosen()
	assert_false(is_same(pane._fill["owned"], owned), "read again after the trade")
	var bolts := int(AdventureBuilder.owned_counts(player).get("Lightning Bolt", 0))
	assert_gt(bolts, 0, "control: traded")
	assert_eq(int((pane._fill["owned"] as Dictionary).get("Lightning Bolt", 0)), bolts)
	pane.fill_now()
	var list := pane.find_child("TradeCards", true, false) as ItemList
	var at := pane._shown.find("Lightning Bolt")
	assert_eq(list.get_item_text(at), "Lightning Bolt-%d" % bolts, "the copy owned shows")
	# Changed from outside the trader (a test, a future caller): read again.
	owned = pane._fill["owned"]
	player.cards.append({"card": "Lightning Bolt", "decks": []})
	pane.refresh()
	assert_false(is_same(pane._fill["owned"], owned))
	pane.fill_now()
	assert_eq(list.get_item_text(at), "Lightning Bolt-%d" % (bolts + 1))
	# A copy moved into the deck in use, the bag's size unchanged: read again.
	owned = pane._fill["owned"]
	var counted: Dictionary = pane._fill["in_deck"]
	player.cards[player.cards.size() - 1]["decks"] = [player.current_deck]
	pane.refresh()
	assert_false(is_same(pane._fill["in_deck"], counted), "the deck's counts follow its cards")
