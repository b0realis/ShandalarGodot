extends GameTest
## "VIEW THE OUT-OF-PLAY CARDS" AT A 1997 TABLE (campaign 2026-12-18, oduel
## D3; Feature Ledger duel-085). The owner's pick, "By rules preset": under
## the 1997 rules preset the pile beside the graveyard wears the 1997 words
## — `@MENU_GRAVEYARD`'s `View the out-of-play cards` (the clean 1997 table,
## s30/assets/text/Uistrings.txt:904; `View exiled cards` is Manalink's
## edit) and the same family in the viewer's titles, the pile's hover text
## and the plate without the skin — and under the modern presets it says
## "exiled" as before. A LAN seat says what its table's rules say.

var screen: DuelScreen
var referee: SgPracticeMatch


func before_each() -> void:
	super.before_each()
	screen = null
	referee = null


func after_each() -> void:
	screen = null
	referee = null
	super.after_each()


func _open(preset: String) -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	g = screen.game
	g.rules.set_preset(preset)


## Seat [param pid]'s [param card_name], put on the battlefield and exiled.
func _exiled(pid: int, card_name: String) -> CardInstance:
	var inst := put_battlefield(pid, card_name)
	g.exile_permanent(inst)
	return inst


func _menu_entry() -> String:
	screen._open_graveyard_menu(0, Vector2.ZERO)
	var text := screen._grave_menu.get_item_text(screen._grave_menu.get_item_index(1))
	screen._grave_menu.hide()
	return text


## The stand-in plate's word, where the skin draws no plate ("" with it).
func _bare_word(pid: int) -> String:
	for label in screen._exile_icons[pid].find_children("*", "Label", true, false):
		if label != screen._exile_labels[pid]:
			return (label as Label).text
	return ""


func test_a_1997_table_says_the_out_of_play_cards() -> void:
	await _open("fifth")
	var them := g.players[1].player_name
	assert_eq(_menu_entry(), "View the out-of-play cards", "the 1997 entry, verbatim")
	assert_eq(screen._exile_tooltip(0), "Your out-of-play cards — empty")
	_exiled(0, "Grizzly Bears")
	_exiled(1, "Serra Angel")
	screen._refresh()
	assert_eq(screen._exile_tooltip(0), "Your out-of-play cards\nGrizzly Bears")
	assert_eq(screen._exile_tooltip(1), "%s's out-of-play cards\nSerra Angel" % them)
	assert_eq(screen._exile_icons[0].tooltip_text, "Your out-of-play cards\nGrizzly Bears",
		"the plate's own hover text")
	assert_eq(GraveyardView.section_title(g, 0, 0, Mtg.Zone.EXILE, 1), "Your out-of-play cards (1)")
	assert_eq(GraveyardView.section_title(g, 1, 0, Mtg.Zone.EXILE, 1), "%s out-of-play cards (1)" % them)
	assert_eq(GraveyardView.section_title(g, 0, 0, Mtg.Zone.GRAVEYARD, 0), "Your graveyard (0)",
		"the graveyard keeps its own words")
	if GameSkin.texture("grave_panel_" + screen.config.panel_colors[0]) == null:
		assert_eq(_bare_word(0), "Out of play", "the plate without the skin")


func test_a_modern_table_keeps_the_exile_words() -> void:
	for preset in ["modern", "modern_mana_burn"]:
		await _open(preset)
		assert_eq(_menu_entry(), "View exiled cards", preset)
		_exiled(0, "Grizzly Bears")
		screen._refresh()
		assert_eq(screen._exile_tooltip(0), "Your exiled cards (out of play)\nGrizzly Bears", preset)
		assert_eq(GraveyardView.section_title(g, 0, 0, Mtg.Zone.EXILE, 1), "Your exiled cards (1)")
		if GameSkin.texture("grave_panel_" + screen.config.panel_colors[0]) == null:
			assert_eq(_bare_word(0), "Exile", "the plate without the skin")
		screen.queue_free()
		await get_tree().process_frame


func test_a_custom_mix_is_no_1997_table() -> void:
	await _open("fifth")
	g.rules.set_fork("mana_burn", false)
	assert_eq(_menu_entry(), "View exiled cards", "only the 1997 preset itself says out of play")


## A LAN seat's screen is the real duel screen over a projection of the
## referee's view; the rules it reads are the ones the view carries.
func _seat_screen(seat := 0) -> SgDuelView:
	var room := {"id": "r1", "name": "Friendly duel", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": 1,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var seat_screen := SgDuelView.new()
	seat_screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(seat_screen)
	seat_screen.present(room, true, false)
	return seat_screen


func test_a_lan_seat_says_what_its_tables_rules_say() -> void:
	for preset in ["fifth", "modern_mana_burn"]:
		g.rules.set_preset(preset)
		referee = SgPracticeMatch.new(42)
		referee.game = g
		var seat_screen := _seat_screen(1)
		await get_tree().process_frame
		screen = seat_screen
		var old: bool = preset == "fifth"
		assert_eq(_menu_entry(), "View the out-of-play cards" if old else "View exiled cards", preset)
		assert_eq(GraveyardView.section_title(seat_screen.game, 0, 0, Mtg.Zone.EXILE, 2),
			("Your out-of-play cards (2)" if old else "Your exiled cards (2)"), preset)
