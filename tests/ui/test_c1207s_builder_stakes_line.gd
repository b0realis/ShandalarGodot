extends GutTest
## THE ANTE WARNING ON EDIT DECK, WHOLE AND KEPT (the smoothness campaign of
## 2026-12-07, smoothshell F1). The handicaps' warning ([method
## DeckRescue.stake_warning]) was said in the status well, which holds one
## line at 1280 × 800: "Your handicaps leave you no card to stake: the…",
## after a sale "Sold X for N gold. Your handicaps…", and gone after four
## seconds. Now the whole of the owner's words stay on screen while they
## hold (the worth strip's StakesLine, [method AdventureBuilder._show_stakes]),
## the well says the sale's words first and the warning after them, as
## before (its one line tells of the sale), and the well's tooltip holds its
## whole line.

const SAVES := "user://adventure_tests_c1207s_builder_stakes"

var viewport: SubViewport
var screen: WorldScreen


func after_each() -> void:
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


## A world in a window of [param size] (logical), the hero under a handicap
## that bars Serra Angel.
func _world(size := Vector2i(1280, 800)) -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Ilse"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "female"
	setup.seed_text = "12345"
	setup.handicaps = {Handicaps.EXCLUDED: ["Serra Angel"]}
	viewport = SubViewport.new()
	viewport.size = size
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.set_process(false)


## The hero's cards: [param in_deck] in deck 1, [param spare] in no deck.
func _own(in_deck: Array, spare: Array) -> void:
	screen.player.cards.clear()
	for card_name in in_deck:
		screen.player.cards.append({"card": card_name, "decks": [0]})
	for card_name in spare:
		screen.player.cards.append({"card": card_name, "decks": []})
	screen.player.current_deck = 0


func _town() -> int:
	for slot in screen.world.sites.size():
		if int(screen.world.sites[slot]["type"]) == ShandalarWorld.TOWN:
			return slot
	return -1


func _open(sell_site: int, looking := false) -> AdventureBuilder:
	screen._stakes_due = false
	var builder := screen.show_deck(sell_site, looking)
	assert_not_null(builder)
	await _frames(3)
	return builder


func _close(builder: AdventureBuilder) -> void:
	builder.closed.emit()
	await _frames(2)


func _labels(node: Node) -> Array[Label]:
	var out: Array[Label] = []
	if node is Label:
		out.append(node)
	for child in node.get_children():
		out.append_array(_labels(child))
	return out


## Whether [param label] shows ALL of its text: every wrapped line visible,
## a line that does not wrap as wide as its words, and the label inside the
## window and inside every ancestor that clips (the well's scroll column).
func _shows_all(label: Label) -> bool:
	if not label.is_visible_in_tree() or label.text == "":
		return false
	if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		var font := label.get_theme_font("font")
		var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			label.get_theme_font_size("font_size")).x
		if width > label.size.x + 0.5:
			return false
	elif label.get_visible_line_count() < label.get_line_count():
		return false
	var rect := label.get_global_rect()
	if not Rect2(Vector2.ZERO, Vector2(viewport.size)).grow(0.5).encloses(rect):
		return false
	var up := label.get_parent()
	while up != null and up != viewport:
		if up is Control and (up as Control).clip_contents \
				and not (up as Control).get_global_rect().grow(0.5).encloses(rect):
			return false
		up = up.get_parent()
	return true


## The builder's labels that show [param words] whole.
func _whole(builder: AdventureBuilder, words: String) -> Array[Label]:
	var out: Array[Label] = []
	for label in _labels(builder):
		if label.text.contains(words) and _shows_all(label):
			out.append(label)
	return out


func test_the_warning_is_whole_on_screen_at_1280_by_800_and_720() -> void:
	# 1280 × 720 is 1422 × 800 to the game (the stretch keeps 800 tall); a
	# 1280 × 720 view is tried as well.
	for size: Vector2i in [Vector2i(1280, 800), Vector2i(1422, 800), Vector2i(1280, 720)]:
		await _world(size)
		_own(["Serra Angel", "Forest", "Forest"], ["Serra Angel"])
		assert_eq(DeckRescue.stake_warning(screen.player), DeckRescue.STAKES_NONE)
		var builder := await _open(_town())
		assert_string_contains(builder._status_label.text, DeckRescue.STAKES_NONE, "the well says it as it opens")
		assert_false(_whole(builder, DeckRescue.STAKES_NONE).is_empty(),
			"%s: the owner's words whole on screen as Edit deck opens" % size)
		await _close(builder)
		viewport.queue_free()
		await _frames(2)


func test_after_a_sale_the_sale_comes_first_and_the_well_tip_is_the_whole_line() -> void:
	await _world()
	_own(["Serra Angel", "Grizzly Bears", "Forest"], ["Serra Angel", "Grizzly Bears"])
	assert_eq(DeckRescue.stake_warning(screen.player), DeckRescue.STAKES_LOW % "2 cards")
	var town := _town()
	var builder := await _open(town)
	assert_false(_whole(builder, DeckRescue.STAKES_LOW % "2 cards").is_empty(), "the count, whole")
	var price := CardShop.sell_price_at(screen.player, town, "Grizzly Bears")
	assert_eq(builder.sell("Grizzly Bears"), price)
	await _frames(2)
	var line := "Sold Grizzly Bears for %d gold. %s" % [price, DeckRescue.STAKES_LOW % "1 card"]
	assert_eq(builder._status_label.text, line, "the sale's words first, then the warning")
	assert_eq(builder._status_label.tooltip_text, line, "the well's tooltip: the whole line")
	assert_eq(builder._status_label.mouse_filter, Control.MOUSE_FILTER_PASS, "the tooltip can be pointed at")
	assert_false(_whole(builder, DeckRescue.STAKES_LOW % "1 card").is_empty(), "the new count, whole")
	assert_true(_whole(builder, DeckRescue.STAKES_LOW % "2 cards").is_empty(), "the old count gone")
	# A sale with no warning in it: no tip left over from the last one.
	builder._say("Added Forest")
	assert_eq(builder._status_label.tooltip_text, "", "an ordinary line has no tip")
	assert_eq(builder._status_label.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	await _close(builder)


func test_it_stays_after_four_seconds_while_it_holds() -> void:
	await _world()
	_own(["Serra Angel", "Forest", "Forest"], ["Serra Angel"])
	var builder := await _open(_town())
	assert_gt(builder.sell("Serra Angel"), 0, "a barred card sold: no stake still")
	await _frames(1)
	assert_true(builder._status_label.text.begins_with("Sold Serra Angel"))
	assert_true(builder._status_label.text.ends_with(" " + DeckRescue.STAKES_NONE))
	builder._process(4.2)
	await _frames(1)
	assert_false(_whole(builder, DeckRescue.STAKES_NONE).is_empty(), "still whole on screen 4.2 s later")
	assert_eq(builder._status_label.tooltip_text, "", "the well at rest keeps no stale tip")
	await _close(builder)


func test_the_strip_line_keeps_the_strip_as_it_was() -> void:
	await _world()
	_own(["Serra Angel", "Forest", "Forest"], ["Serra Angel"])
	var builder := await _open(_town())
	var stakes := builder.find_child("StakesLine", true, false) as Label
	assert_not_null(stakes)
	assert_true(stakes.is_visible_in_tree())
	assert_eq(stakes.text, DeckRescue.STAKES_NONE)
	assert_eq(stakes.tooltip_text, DeckRescue.STAKES_NONE, "the words on its tooltip too")
	assert_eq(stakes.get_theme_color("font_color"), DeckBuilderScreen.WELL_WARNING, "the well's warning color")
	assert_eq(stakes.get_theme_constant("shadow_offset_x"), 0, "no seat behind the letters")
	assert_eq(stakes.get_theme_constant("shadow_offset_y"), 0)
	# The strip's own lines where they were, none crossed by the warning.
	var keeps_at := builder._keeps.get_global_rect()
	var strip := builder._worth.get_global_rect()
	assert_true(strip.grow(0.5).encloses(keeps_at), "the foot line inside the strip")
	assert_almost_eq(builder._worth.size.y, builder._sideboard_rect().size.y - AdventureBuilder.WORTH_INSET, 0.5,
		"the strip did not grow")
	for line: Label in [builder._worth_title, builder._keeps] + builder._worth_lines:
		assert_false(line.get_global_rect().intersects(stakes.get_global_rect()),
			"'%s' not crossed" % line.text)
	await _close(builder)
	# Stakes enough: no line, the strip as before the handicaps.
	_own(["Grizzly Bears", "Grizzly Bears", "Llanowar Elves", "Giant Growth", "Forest"], ["Giant Growth"])
	builder = await _open(_town())
	stakes = builder.find_child("StakesLine", true, false) as Label
	assert_false(stakes.visible, "nothing to warn of: no line")
	assert_eq(builder._keeps.get_global_rect(), keeps_at, "the foot line in the same place")
	await _close(builder)


func test_outdoors_the_spellbook_shows_no_warning() -> void:
	await _world()
	_own(["Serra Angel", "Forest", "Forest"], ["Serra Angel"])
	var builder := await _open(-1, true)
	var stakes := builder.find_child("StakesLine", true, false) as Label
	assert_true(stakes == null or not stakes.visible, "looking only: as before, no warning")
	assert_eq(builder._status_label.tooltip_text, AdventureBuilder.LOOK_WHY, "the look-only tip kept")
	await _close(builder)
