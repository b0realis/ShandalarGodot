extends GutTest
## GitHub issue #69 (2027-01-01): "Two styles to tap to mana: taiga vs
## reflecting pool, is it normal?" A Taiga offers its colors on the menu its
## click opens; a Reflecting Pool or a Fellwar Stone opened a question window
## for the same choice. They open the menu too now, a line for each color on
## offer. (The Stone in a payment: test_fellwar_stone_auto_tap.gd; at a LAN
## table: test_issue_7_lan_guest.gd; taken back: test_c1215_pundo_takeback_screen.gd.)

var screen: DuelScreen
var _next_id := 69000


func before_each() -> void:
	CardPacks.set_enabled("pack-9", true)   # Reflecting Pool (Tempest)
	CardRegistry.ensure_loaded()
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var g: MtgGame = screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	for player in g.players:
		player.mana_pool.clear()
		player.battlefield.clear()
	screen.mode = DuelScreen.Mode.NORMAL


func after_each() -> void:
	screen._ability_menu.hide()
	CardPacks.set_enabled("pack-9", false)


func _put(card_name: String, seat := 0) -> CardInstance:
	var card := CardInstance.new(CardRegistry.get_card(card_name), _next_id, seat)
	_next_id += 1
	screen.game._instances[card.id] = card
	screen.game._put_on_battlefield(card, seat)
	screen.game.recalculate()
	return card


func _lines() -> Array:
	var out: Array = []
	for i in screen._ability_menu.item_count:
		out.append(screen._ability_menu.get_item_text(i))
	return out


func test_a_pool_beside_a_taiga_shows_the_taigas_own_lines() -> void:
	var taiga := _put("Taiga")
	var pool := _put("Reflecting Pool")
	screen._on_card_clicked(taiga)
	assert_true(screen._ability_menu.visible)
	var lines := _lines()
	assert_eq(lines.size(), 2)
	screen._ability_menu.hide()
	screen._on_card_clicked(pool)
	assert_true(screen._ability_menu.visible)
	assert_null(screen.game.awaiting_choice, "no window")
	assert_false(pool.tapped, "nothing tapped before a line is chosen")
	var mine := _lines()
	lines.sort()
	mine.sort()
	assert_eq(mine, lines, "the same words for the same choice")
	screen._on_ability_chosen(DuelScreen.COLOR_LINE_ID + Mtg.ManaColor.G)
	assert_true(pool.tapped)
	assert_eq(screen.game.players[0].mana_pool.amount_of(Mtg.ManaColor.G), 1)


func test_one_color_on_offer_is_tapped_at_once() -> void:
	_put("Forest")
	var pool := _put("Reflecting Pool")
	screen._on_card_clicked(pool)
	assert_false(screen._ability_menu.visible)
	assert_true(pool.tapped)
	assert_eq(screen.game.players[0].mana_pool.amount_of(Mtg.ManaColor.G), 1)


func test_a_creature_with_abilities_keeps_its_lines_apart() -> void:
	# The color lines stand above the abilities: each line still does, and is
	# greyed for, its own ability.
	_put("Taiga")
	var pool := _put("Reflecting Pool")
	var hill := ActivatedAbility.new("{9}", false, [], "{9}: Nothing.")
	pool.cur_activated_abilities.append(hill)
	screen._on_card_clicked(pool)
	assert_eq(screen._ability_menu.item_count, 3)
	assert_eq(screen._ability_menu.get_item_text(2), "{9}: Nothing.")
	assert_false(screen._ability_menu.is_item_disabled(0))
	assert_false(screen._ability_menu.is_item_disabled(1))


func test_a_line_whose_color_is_gone_does_nothing_wrong() -> void:
	var taiga := _put("Taiga")
	var pool := _put("Reflecting Pool")
	screen._on_card_clicked(pool)
	screen.game.players[0].battlefield.erase(taiga)
	_put("Forest")
	_put("Island")
	screen._on_ability_chosen(DuelScreen.COLOR_LINE_ID + Mtg.ManaColor.R)
	assert_eq(screen.game.players[0].mana_pool.amount_of(Mtg.ManaColor.R), 0, "no red is made")


## THE ROWS AS THEY ARE SEEN (the owner's review, 2027-01-02): the tap and the
## mana are drawn, the words under them stay, and the row pressed makes what
## its drop shows.
func _seen(at: int) -> Array:
	var out: Array = []
	for run: Array in (ManaLines.row(screen._ability_menu, at)["icons"] as Dictionary).values():
		out.append_array(run)
	return out


func test_the_rows_draw_the_tap_and_the_mana_they_make() -> void:
	for card_name in ["Taiga", "Reflecting Pool", "Birds of Paradise"]:
		var card := _put(card_name)
		card.summoning_sick = false
		screen._on_card_clicked(card)
		var menu := screen._ability_menu
		assert_true(menu.visible, card_name)
		assert_eq(menu.get_theme_color("font_color").a, 0.0 if ManaIcons.symbol("T") != null else 1.0, card_name)
		for i in menu.item_count:
			for color: int in ManaIcons.LETTER:
				if menu.get_item_text(i) != "{T}: Add 1 %s" % Mtg.COLOR_NAMES[color] or ManaIcons.symbol("T") == null:
					continue
				assert_eq(_seen(i), [ManaIcons.symbol("T"), ManaIcons.symbol(ManaIcons.LETTER[color])], card_name)
		var green := _lines().find("{T}: Add 1 Green")
		assert_gte(green, 0, card_name)
		var before: int = screen.game.players[0].mana_pool.amount_of(Mtg.ManaColor.G)
		menu.id_pressed.emit(menu.get_item_id(green))
		menu.hide()
		await get_tree().process_frame
		assert_eq(screen.game.players[0].mana_pool.amount_of(Mtg.ManaColor.G), before + 1, card_name + " made green")
