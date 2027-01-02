extends GutTest
## THE SHOP SAYS WHAT YOU ALREADY OWN (issue #78): under the large card, for
## the card it shows — chosen, or under the pointer.

const SAVES := "user://adventure_tests_issue78"
var screen: WorldScreen
var shop: CardShopPane
var _view: Variant


func before_each() -> void:
	_view = Settings.get_value(CardView.SETTING, CardView.ONE_SIZE)
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	screen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = setup.resolve({})
	add_child_autofree(screen)
	await get_tree().process_frame


func after_each() -> void:
	Settings.set_value(CardView.SETTING, _view)
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _enter() -> void:
	for slot in screen.world.sites.size():
		if int(screen.world.sites[slot]["type"]) == ShandalarWorld.TOWN:
			var pane := screen.visit(Vector2i(int(screen.world.sites[slot]["x"]), int(screen.world.sites[slot]["y"])))
			(pane.find_child("Choice_buy", true, false) as Button).pressed.emit()
			break
	await wait_process_frames(3)
	shop = screen.find_child("CardShop", true, false) as CardShopPane
	assert_not_null(shop, "control: the shop")


func _own() -> Label:
	return shop.find_child("Own", true, false) as Label


## The hero owns [param loose] copies of [param card_name] in no deck and
## [param decked] in the deck in use, and no others.
func _hold(card_name: String, loose: int, decked: int) -> void:
	var player := screen.player
	player.cards = player.cards.filter(func(row: Dictionary) -> bool: return String(row["card"]) != card_name)
	for i in loose + decked:
		player.cards.append({"card": card_name, "decks": [] if i < loose else [player.current_deck]})
	shop.refresh()


func test_the_card_chosen_says_how_many_you_own() -> void:
	await _enter()
	var cards := CardShop.offers(screen.player, shop.slot)
	_hold(cards[1], 2, 1)
	shop.choose(1)
	assert_eq(_own().text, "You own 3, 1 in your deck")
	_hold(cards[1], 2, 0)
	assert_eq(_own().text, "You own 2, none in your deck")
	_hold(cards[1], 0, 0)
	assert_eq(_own().text, "You own none")


func test_the_card_under_the_pointer_says_it_too() -> void:
	await _enter()
	var cards := CardShop.offers(screen.player, shop.slot)
	_hold(cards[2], 0, 4)
	_hold(cards[1], 1, 0)
	shop.choose(1)
	shop._hover(2, true)
	assert_eq(_own().text, "You own 4, 4 in your deck", "the card shown large")


func test_a_card_bought_is_counted_at_once() -> void:
	await _enter()
	var cards := CardShop.offers(screen.player, shop.slot)
	_hold(cards[1], 1, 0)
	screen.player.gold = 5000
	shop.choose(1)
	shop.buy_chosen()
	assert_eq(int(shop._owned[cards[1]]), 2)


func test_the_line_fits_under_the_card(view = use_parameters([CardView.ONE_SIZE, CardView.DYNAMIC])) -> void:
	Settings.set_value(CardView.SETTING, view)
	await _enter()
	var cards := CardShop.offers(screen.player, shop.slot)
	_hold(cards[1], 60, 28)
	shop.choose(1)
	await wait_process_frames(4)
	var line := _own().get_global_rect()
	var seat := shop.find_child("LargeHolder", true, false) as Control
	assert_true(shop.get_global_rect().encloses(line), "on the pane: %s in %s" % [line, shop.get_global_rect()])
	assert_gte(line.position.y, seat.get_global_rect().end.y, "under the card")
	assert_almost_eq(line.size.x, seat.size.x, 0.6, "no wider than it")
	assert_true(shop.get_viewport_rect().encloses(shop.get_global_rect()), "the pane on the screen")
