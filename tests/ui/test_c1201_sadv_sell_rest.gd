extends GutTest
## SELL SELLS THE CARD CHOSEN, BY NAME (smoothness campaign of 2026-12-01,
## sa-1): in a town's Edit deck/Sell cards the Sell button sold the card on
## show — the last card the pointer crossed on its way to the button, not
## the one chosen, and for good. It sells the card the pointer rested on
## ([constant AdventureBuilder.SELL_REST]) or the Inventory's arrows stood
## on, and names it — "Sell Grizzly Bears for 30" — in the button's width.
## (Reproduced before the fix: rested on Grizzly Bears, crossed Shivan
## Dragon on the way, Sell sold the Dragon for 545.)
const SAVES := "user://adventure_tests_c1201_sadv_sell"

var screen: WorldScreen
var over: CanvasLayer


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	over = CanvasLayer.new()
	over.layer = 200
	add_child_autofree(over)
	over.add_child(screen)
	await wait_process_frames(2)


func after_each() -> void:
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _town() -> int:
	for slot in screen.world.sites.size():
		if int(screen.world.sites[slot]["type"]) == ShandalarWorld.TOWN:
			return slot
	return -1


## The builder of a town's Edit deck/Sell cards.
func _builder() -> AdventureBuilder:
	var builder := screen.show_deck(_town())
	await wait_process_frames(3)
	return builder


func _motion(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	ev.relative = Vector2(1, 1)
	get_tree().root.push_input(ev, true)


## The Inventory's cell showing [param card_name], or null.
func _cell(builder: AdventureBuilder, card_name: String) -> Control:
	for cell in builder._inventory._cells:
		if cell.visible and cell.card_name == card_name:
			return cell
	return null


func _spares(count: int) -> Array[String]:
	var names: Array[String] = []
	for card_name in ["Grizzly Bears", "Shivan Dragon", "Lightning Bolt", "Hill Giant", "Llanowar Elves"]:
		if names.size() < count:
			for i in 2:
				screen.player.cards.append({"card": card_name, "decks": []})
			names.append(card_name)
	return names


func _owned(card_name: String) -> int:
	return int(AdventureBuilder.owned_counts(screen.player).get(card_name, 0))


func test_sell_sells_the_card_rested_on_not_the_last_crossed() -> void:
	var names := _spares(3)
	var builder := await _builder()
	var sell := builder.find_child("SellButton", true, false) as Button
	assert_eq(sell.text, "Sell", "nothing rested on: Sell alone")
	assert_true(sell.disabled)
	var rested := ""
	var crossed := ""
	for card_name in names:
		if _cell(builder, card_name) != null:
			if rested == "":
				rested = card_name
			elif crossed == "":
				crossed = card_name
	assert_ne(crossed, "", "control: two spare cards on the Inventory's first page")
	_motion(_cell(builder, rested).get_global_rect().get_center())
	await wait_seconds(AdventureBuilder.SELL_REST + 0.15)
	var price := CardShop.sell_price_at(screen.player, _town(), rested)
	assert_eq(sell.text, "Sell %s for %d" % [rested, price], "rested on: Sell names it")
	# On to the button, over another card on the way.
	_motion(_cell(builder, crossed).get_global_rect().get_center())
	await wait_process_frames(1)
	_motion(sell.get_global_rect().get_center())
	await wait_seconds(AdventureBuilder.SELL_REST + 0.15)
	assert_eq(builder._showcase._shown.data.card_name, crossed, "the showcase followed the pointer")
	assert_eq(sell.text, "Sell %s for %d" % [rested, price], "Sell still names the card rested on")
	var before_rested := _owned(rested)
	var before_crossed := _owned(crossed)
	sell.pressed.emit()
	assert_eq(_owned(rested), before_rested - 1, "the card rested on is sold")
	assert_eq(_owned(crossed), before_crossed, "the card crossed is not")


func test_the_inventorys_arrows_choose_what_sell_sells() -> void:
	_spares(2)
	var builder := await _builder()
	var sell := builder.find_child("SellButton", true, false) as Button
	_motion(sell.get_global_rect().get_center())
	var inventory := builder._inventory
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.physical_keycode = KEY_RIGHT
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()
	await wait_seconds(AdventureBuilder.SELL_REST + 0.15)
	var keyed := inventory.cursor_entry()
	assert_not_null(keyed, "control: the arrow stood on a card")
	if keyed != null:
		assert_eq(builder._sell_card, keyed.card_name, "the keys' card is the one to sell")
		assert_string_starts_with(sell.text, "Sell %s" % keyed.card_name)


func test_a_long_name_keeps_the_buttons_width() -> void:
	_spares(2)
	var builder := await _builder()
	var sell := builder.find_child("SellButton", true, false) as Button
	var width := sell.size.x
	builder.sell_target("Shivan Dragon")
	await wait_process_frames(2)
	assert_eq(sell.size.x, width, "the bar keeps its room")
	assert_eq(sell.tooltip_text, sell.text, "the whole words on the tip")
	var row := builder._command_row
	assert_true(row.get_combined_minimum_size().x <= row.size.x + 0.5, "the bar still fits")


func test_sold_out_the_button_still_names_the_card() -> void:
	screen.player.cards.append({"card": "Grizzly Bears", "decks": []})
	var builder := await _builder()
	var sell := builder.find_child("SellButton", true, false) as Button
	builder._show_in_showcase(CardRegistry.get_card("Grizzly Bears"))
	builder.sell_target("Grizzly Bears")
	var price := CardShop.sell_price_at(screen.player, _town(), "Grizzly Bears")
	assert_eq(sell.text, AdventureBuilder.SELL_NAMED % ["Grizzly Bears", price])
	var gold := screen.player.gold
	sell.pressed.emit()
	assert_eq(screen.player.gold, gold + price)
	assert_true(sell.disabled, "no spare Bears left")
	assert_eq(sell.text, "Sell Grizzly Bears")
