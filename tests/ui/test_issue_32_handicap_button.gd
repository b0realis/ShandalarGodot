extends GutTest
## GitHub issue #32's last two picks for the Deck Builder (the owner,
## 2026-12-28): in the adventure's Edit deck "if handicaps is on lets have a
## handicap small button appear - if it is on all barred cards should be black
## and white", and the mana cost marks on until they are switched off.

const KEYS: Array[String] = [AdventureBuilder.HANDICAP_SETTING, DeckBuilderScreen.COST_SETTING,
	DeckBuilderScreen.FILTER_SETTING, AdventureBuilder.HERO_FILTER_SETTING]
const OWNED := ["Shivan Dragon", "Lightning Bolt", "Dark Ritual", "Giant Growth", "Mountain"]


func before_each() -> void:
	CardRegistry.ensure_loaded()
	for key in KEYS: Settings.clear_value(key)


func after_each() -> void:
	for key in KEYS: Settings.clear_value(key)


func _builder(handicaps: Dictionary, looking := false) -> AdventureBuilder:
	var hero := AdventurePlayer.new()
	hero.difficulty = 1
	hero.gold = 500
	hero.handicaps = Handicaps.cleaned(handicaps)
	for card_name: String in OWNED:
		hero.cards.append({"card": card_name, "decks": [0] if card_name in ["Dark Ritual", "Mountain"] else []})
	var builder := AdventureBuilder.new()
	builder.player = hero
	builder.looking = looking
	if not looking: builder.sell_site = 0
	add_child_autofree(builder)
	await wait_process_frames(3)
	return builder


## `{name: drawn in black and white}` of every card on show.
func _grey(builder: AdventureBuilder) -> Dictionary:
	var out := {}
	for area: CardArea in [builder._deck_area, builder._inventory]:
		for cell: CardArea.Cell in area._cells:
			if cell.visible and cell.data != null and cell.face_node() != null:
				out[cell.card_name] = cell.face_node().material != null
	return out


func test_no_handicap_no_button() -> void:
	var builder := await _builder({})
	assert_null(builder._handicap_button)
	assert_null(builder._command_row.get_node_or_null("HandicapButton"))
	assert_false(_grey(builder).values().has(true))


func test_the_button_draws_every_barred_card_in_black_and_white() -> void:
	var builder := await _builder({Handicaps.NO_DARK_RITUAL: true, Handicaps.EXCLUDED: ["Shivan Dragon"]})
	var button := builder._handicap_button
	assert_not_null(button)
	assert_eq(button.text, "Handicap")
	assert_false(button.button_pressed, "off until it is pressed")
	assert_false(_grey(builder).values().has(true), "and every card in color")
	button.button_pressed = true
	var seen := _grey(builder)
	for card_name: String in ["Shivan Dragon", "Dark Ritual"]:
		assert_true(seen.get(card_name, false), "%s is barred, in the deck or out of it" % card_name)
	for card_name: String in ["Lightning Bolt", "Giant Growth"]:
		assert_false(seen.get(card_name, true), "%s is not" % card_name)
	assert_eq(builder._status_label.text, AdventureBuilder.HANDICAP_ON)
	button.button_pressed = false
	assert_false(_grey(builder).values().has(true), "in color again")
	assert_eq(builder._status_label.text, AdventureBuilder.HANDICAP_OFF)


func test_a_cell_that_comes_to_show_another_card_follows() -> void:
	var builder := await _builder({Handicaps.NO_DARK_RITUAL: true})
	builder._handicap_button.button_pressed = true
	builder._remove_one("Dark Ritual")
	await wait_process_frames(3)
	var seen := _grey(builder)
	assert_true(seen.get("Dark Ritual", false), "taken out of the deck, still barred")
	for card_name in seen:
		assert_eq(seen[card_name], card_name == "Dark Ritual", card_name)


func test_the_choice_is_remembered_and_looking_outdoors_has_it_too() -> void:
	var first := await _builder({Handicaps.NO_DARK_RITUAL: true})
	first._handicap_button.button_pressed = true
	var looker := await _builder({Handicaps.NO_DARK_RITUAL: true}, true)
	assert_true(looker._handicap_button.button_pressed)
	assert_true(_grey(looker).get("Dark Ritual", false))


func test_the_bar_still_fits_a_town_with_the_button_on_it() -> void:
	var builder := await _builder({Handicaps.NO_DARK_RITUAL: true})
	var width := 0.0
	for child: Control in builder._command_row.get_children():
		if child.visible: width += child.get_combined_minimum_size().x
	assert_lt(width, 1280.0)
	assert_lt((builder._command_row.get_node("DoneButton") as Control).get_global_rect().end.x,
		maxf(builder.get_viewport_rect().size.x, 1280.0) + 0.5)


func test_the_cost_marks_are_on_until_switched_off() -> void:
	var builder := await _builder({})
	assert_true(builder._cost_button.button_pressed, "on at first")
	builder._cost_button.button_pressed = false
	var again := await _builder({})
	assert_false(again._cost_button.button_pressed, "whoever switched them off keeps them off")
