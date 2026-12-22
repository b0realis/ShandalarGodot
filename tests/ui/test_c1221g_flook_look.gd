extends GutTest
## THE PLAYERS' OWN LOOK (campaign 2026-12-21, flook; the owner's picks of
## the PHASE 1 pictures: "C, the 1997 pieces", and for the laboratory "e,
## stone blocks + night window"). The Players window and its questions, a
## player's page, the Inkwells, the reveal and the booster wear
## [ProfileLook]: with the skin the 1997 pieces (the hero sheet's field, the
## quest scroll, the end plaque, the deck builder's gold plaques in the
## sheet's own order B W R G U, the wise man), without it the memory book
## drawn by code. The focus ring is two pixels and seen (the shell's was a
## pale pixel, 1.3:1 on sandstone), the chosen player's row reads (it was
## 1.8:1), the counter stands before a stone wall with a night window, and
## everything fits upright. Runs with and without the skin.

const BOOSTER := ["Grizzly Bears", "Unsummon", "Hurloon Minotaur", "Pearled Unicorn", "Scathe Zombies",
	"Giant Growth", "Healing Salve", "Gray Ogre", "Merfolk of the Pearl Trident", "Mesa Pegasus", "Forest",
	"Serra Angel", "Sengir Vampire", "Air Elemental", "Shivan Dragon"]

var _folder := ""
var _alice := ""
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO
var _profiles_was: Variant = null


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1221g_flook_look_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder.path_join("records"))
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "U")["profile"]["id"])
	PlayerProfiles.add("Bob", "R")
	PlayerProfiles.set_active(_alice)
	ArcaneInk.grant(_alice, {"W": 20, "U": 40, "B": 5, "R": 30, "G": 20})
	InkReveal.light_flood_forced = 1
	ProfileLook.pieces_forced = -1


func after_each() -> void:
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP): popup.queue_free()
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	InkReveal.light_flood_forced = -1
	ProfileLook.pieces_forced = -1
	InkDrawing.light_forced = -1
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	get_viewport().gui_release_focus()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return host


func _canvas(size: Vector2i) -> void:
	get_window().size = size
	UprightMode._turn += 1
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE


## Whether the skin holds the 1997 pieces, asked of the skin itself.
static func _skin_pieces() -> bool:
	for key in ["adventure_hero_background", "quest_scroll", "end_plaque", "deck_slot_plaques"]:
		if GameSkin.texture(key) == null: return false
	return true


static func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * float(f.call(c.r)) + 0.7152 * float(f.call(c.g)) + 0.0722 * float(f.call(c.b))


static func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## The ground under a window, as it lies there.
static func _ground_is_the_look(box: StyleBox) -> bool:
	return box is ProfileLook.FieldBox if _skin_pieces() else box is ProfileLook.PageBox


## A button's face is the look's: the end plaque, or the book's brass or seal.
static func _face_is_the_look(button: Button) -> bool:
	var face := button.get_theme_stylebox("normal")
	if _skin_pieces(): return face is ProfileLook.EndPlaqueBox
	return face is ProfileLook.PlaqueBox or face is ProfileLook.SealBox


## The focus ring of [param button]: two pixels and seen on its ground.
func _assert_ring(button: Button, what: String) -> void:
	var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
	assert_not_null(ring, "%s: a drawn ring" % what)
	if ring == null: return
	assert_gte(mini(mini(ring.border_width_left, ring.border_width_right), mini(ring.border_width_top, ring.border_width_bottom)), 2,
		"%s: the ring is two pixels" % what)
	assert_false(ring.draw_center, "%s: a ring, not a face" % what)
	assert_gte(_contrast(ring.border_color, ProfileLook.ground_tone()), 3.0, "%s: the ring is seen on its ground" % what)


# ------------------------------------------------------- the Players window --

func test_the_players_window_wears_the_look() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(2)
	var panel := window.get("_panel") as PanelContainer
	assert_true(_ground_is_the_look(panel.get_theme_stylebox("panel")), "the window's ground is the look's")
	for name in ["AddPlayer", "RenamePlayer", "DeletePlayer", "PlayerRecord", "Inkwells", "Done"]:
		var button := window.find_child(name, true, false) as Button
		assert_true(_face_is_the_look(button), "%s wears the look's face" % name)
		_assert_ring(button, name)
	var heading := window.find_child("Heading", true, false) as Label
	assert_not_null(heading, "a heading")
	if heading == null: return
	if _skin_pieces():
		assert_true(heading.get_theme_stylebox("normal") is ProfileLook.ScrollBox, "the heading on the quest scroll")
	else:
		assert_eq(heading.get_theme_color("font_color"), ProfileLook.RUBRIC, "the heading in red ink")
		assert_true((window.find_child("Done", true, false) as Button).get_theme_stylebox("normal") is ProfileLook.SealBox,
			"Done is the wax seal")
	window.close()


func test_the_chosen_players_row_reads() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(2)
	var row := window.find_child("Player_" + _alice, true, false) as Button
	assert_true(row.button_pressed, "Alice's row is the chosen one")
	var face := row.get_theme_stylebox("pressed")
	var tone: Color
	if face.has_method("face_tone"):
		tone = face.call("face_tone")
	elif face is StyleBoxFlat:
		var flat := face as StyleBoxFlat
		tone = UiChrome.FACE.lerp(Color(flat.bg_color, 1.0), flat.bg_color.a)
	else:
		tone = UiChrome.FACE
	assert_true(face is ProfileLook.WellBox or face is ProfileLook.LedgerBox, "the chosen row is the look's")
	for label in row.find_children("*", "Label", true, false):
		var ink := (label as Label).get_theme_color("font_color")
		assert_gte(_contrast(ink, tone), 4.5, "'%s' reads on the chosen row" % (label as Label).text)
	_assert_ring(row, "a row")
	window.close()


func test_the_name_question_and_the_delete_question_wear_the_look() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(2)
	var veil := window.ask_add()
	await _frames(2)
	var panel: PanelContainer = null
	for child in veil.get_children():
		if child is PanelContainer: panel = child
	assert_not_null(panel, "the question's panel")
	if panel == null: return
	assert_true(_ground_is_the_look(panel.get_theme_stylebox("panel")), "the question's ground is the look's")
	for name in ["Cancel", "Confirm", "GlyphLess", "GlyphMore"]:
		assert_true(_face_is_the_look(veil.find_child(name, true, false) as Button), "%s wears the look" % name)
	var pick := veil.find_child("Emblem_W", true, false) as Button
	assert_true(pick.get_theme_stylebox("pressed") is ProfileLook.WellBox or pick.get_theme_stylebox("pressed") is ProfileLook.LedgerBox,
		"a color pick is the look's toggle")
	_assert_ring(veil.find_child("GlyphView", true, false) as Button, "the glyph's box")
	veil.queue_free()
	await _frames(1)
	var asked := window.ask_delete()
	await _frames(1)
	var popup_panel: PanelContainer = null
	for child in asked.get_children():
		if child is PanelContainer: popup_panel = child
	assert_true(_ground_is_the_look(popup_panel.get_theme_stylebox("panel")), "Delete…? is on the look's ground")
	for name in ["Cancel", "Delete"]:
		var button := asked.find_child(name, true, false) as Button
		assert_true(_face_is_the_look(button), "%s wears the look" % name)
		_assert_ring(button, name)
	UiChrome.dismiss_popup(asked)
	window.close()


# ------------------------------------------------------------ the Inkwells --

func test_the_inkwells_wear_the_look_and_the_plaques_follow_the_sheet() -> void:
	assert_eq(ProfileLook.MANA_COLUMNS, ["B", "W", "R", "G", "U"] as Array[String], "the sheet's columns, as the deck builder's quilt")
	var cells := {"B": 0, "W": 1, "R": 2, "G": 3, "U": 4}
	for color in cells:
		assert_eq(ProfileLook.mana_region(color), Rect2i(int(cells[color]) * 117, 0, 117, 100), "%s's plaque" % color)
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(3)
	var panel := window.get("_panel") as PanelContainer
	assert_true(_ground_is_the_look(panel.get_theme_stylebox("panel")), "the Inkwells' ground is the look's")
	for name in ["Reveal_U", "Less_U", "More_U", "OpenBooster", "Done"]:
		var button := window.find_child(name, true, false) as Button
		assert_true(_face_is_the_look(button), "%s wears the look" % name)
		_assert_ring(button, name)
	for color in ["W", "U", "B", "R", "G"]:
		var marked := window.find_child("MixMark_" + color, true, false)
		assert_not_null(marked, "%s's mark in the mix" % color)
		if not marked is TextureRect:
			assert_null(ManaIcons.symbol(color), "%s: a letter only where the skin has no symbol" % color)
			continue
		var mark := marked as TextureRect
		if _skin_pieces():
			var sheet := GameSkin.texture("deck_slot_plaques")
			var want := GameSkin.cut(sheet, ProfileLook.mana_region(color))
			var got := GameSkin.original(mark.texture)
			assert_eq(Vector2i(mark.texture.get_size()), Vector2i(117, 100), "%s: a whole plaque at its 1997 size" % color)
			if got != null and want != null:
				var w := GameSkin.original(GameSkin.texture_of(want, Vector2i(117, 100)))
				assert_eq(got.get_pixel(58, 50), w.get_pixel(58, 50), "%s: its own plaque of the sheet" % color)
		else:
			assert_eq(mark.texture, ManaIcons.symbol(color), "%s: the mana symbol without the skin" % color)
	window.close()


func test_the_counter_stands_before_a_stone_wall_with_a_night_window() -> void:
	var boxes: Array[Rect2] = []
	for i in 5: boxes.append(Rect2(40.0 + i * 182.0, 140.0, 107.0, 124.0))
	var plan := InkDrawing.lab_plan(Vector2(944, 300), boxes, 20.0, false)
	var pieces: Array = plan["pieces"]
	assert_eq(String(pieces[0]["kind"]), "wall", "the wall is drawn first: everything of the counter over it")
	var wall: Dictionary = pieces[0]
	var rect: Rect2 = wall["rect"]
	assert_almost_eq(rect.position.y, 19.0, 0.6, "from the room's top")
	assert_almost_eq(rect.end.y, 264.0, 0.6, "down to the counter's lip")
	assert_true(rect.position.x <= -12.0 and rect.end.x >= 956.0, "across the counter")
	assert_true(wall.has("window"), "a small arched window")
	var window: Rect2 = wall["window"]
	assert_true(window.get_center().x > boxes[0].end.x and window.get_center().x < boxes[1].position.x,
		"the window between the first two wells")
	var still_x := 0.0
	for piece in pieces:
		if String(piece["kind"]) == "still": still_x = (piece["flask"] as Vector2).x
	assert_almost_eq((wall["lamp"] as Vector2).x, still_x, 0.5, "the lamplight behind the still")
	var stone: Color = (InkDrawing as Script).get_script_constant_map().get("WALL_STONE", Color.BLACK)
	assert_gte(_contrast(stone, InkDrawing.INK["B"]), 2.5, "the black ink's well stands out of the stone")
	# The light devices' one mesh holds the wall too.
	var painter := InkDrawing.LabMesh.new()
	InkDrawing.lab_piece(painter, wall)
	assert_gt(painter.points.size(), 300, "the wall is painted into the counter's mesh")
	# On a desk the wall is one mesh under the counter's soft strokes (one
	# draw call, not hundreds); on a light device the counter's one mesh holds it.
	var host := _host()
	InkDrawing.light_forced = 0
	var desk := InkwellsWindow.open(host, _alice)
	await _frames(4)
	var desk_lab := desk.find_child("LabCounter", true, false)
	assert_eq(String((desk_lab.call("plan_now") as Dictionary)["pieces"][0]["kind"]), "wall", "the window's counter has its wall")
	assert_not_null(desk_lab.get("_wall_mesh"), "on a desk the wall is one mesh")
	desk.close()
	await _frames(1)
	InkDrawing.light_forced = 1
	var inkwells := InkwellsWindow.open(host, _alice)
	await _frames(4)
	var lab := inkwells.find_child("LabCounter", true, false)
	assert_true(bool(lab.call("one_mesh")), "one mesh on a light device, the wall in it")
	inkwells.close()


# ---------------------------------------------------------------- the stage --

func test_the_reveal_and_the_booster_wear_the_look() -> void:
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(2)
	var stage := InkReveal.play(window, _alice, "U", {"ok": true, "card": "Shivan Dragon", "rarity": "rare", "new": true})
	await _frames(2)
	stage.skip()
	await _frames(1)
	assert_not_null(stage.find_child("LookFrame", false, false), "the stage's frame")
	assert_eq((stage.get_child(0) as ColorRect).color, ProfileLook.veil_color(), "the look's dark")
	assert_not_null((stage.find_child("HeadingPlate", false, false) as Control).get("style"), "the heading's plate is the look's")
	for name in ["Again", "Done"]:
		var button := stage.find_child(name, true, false) as Button
		assert_true(_face_is_the_look(button), "%s wears the look" % name)
		_assert_ring(button, name)
	stage.close()
	var cards: Array = []
	for i in BOOSTER.size():
		cards.append({"card": BOOSTER[i], "rarity": "rare" if i == BOOSTER.size() - 1 else "common", "new": i % 2 == 0})
	var booster := InkBooster.play(window, cards, {"U": 60})
	await _frames(2)
	booster.show_all()
	await _frames(1)
	assert_not_null(booster.find_child("LookFrame", false, false), "the booster's frame")
	var done := booster.find_child("Done", true, false) as Button
	assert_true(_face_is_the_look(done), "the booster's Done wears the look")
	_assert_ring(done, "the booster's Done")
	booster.close()
	window.close()


# ---------------------------------------------------------- a player's page --

func test_the_record_page_wears_the_look() -> void:
	var page := ProfileRecordScreen.open(_host(), _alice, ProjectSettings.globalize_path(_folder.path_join("records")))
	await _frames(2)
	assert_not_null(page.find_child("LookGround", false, false), "the page's ground")
	for name in ["Back", "PastGames", "PageInkwells", "ClearRecord"]:
		var button := page.find_child(name, true, false) as Button
		assert_true(_face_is_the_look(button), "%s wears the look" % name)
		_assert_ring(button, name)
	assert_eq(page.find_child("Chronicler", true, false) != null, _skin_pieces(), "the chronicler, with the 1997 pieces")
	var asked := page.ask_clear()
	await _frames(1)
	assert_true(_face_is_the_look(asked.find_child("ClearRecord", true, false) as Button), "Clear record? wears the look")
	UiChrome.dismiss_popup(asked)
	page.queue_free()


# ---------------------------------------------------------- without the skin --

func test_without_the_pieces_the_memory_book() -> void:
	ProfileLook.pieces_forced = 0
	assert_false(ProfileLook.pieces(), "the book")
	var window := PlayersWindow.open(_host())
	await _frames(2)
	assert_true((window.get("_panel") as PanelContainer).get_theme_stylebox("panel") is ProfileLook.PageBox, "a page in its binding")
	assert_true((window.find_child("Done", true, false) as Button).get_theme_stylebox("normal") is ProfileLook.SealBox, "Done is the wax seal")
	assert_true((window.find_child("AddPlayer", true, false) as Button).get_theme_stylebox("normal") is ProfileLook.PlaqueBox, "a brass plaque")
	assert_eq((window.find_child("Heading", true, false) as Label).get_theme_color("font_color"), ProfileLook.RUBRIC, "red ink")
	_assert_ring(window.find_child("Done", true, false) as Button, "the seal")
	window.close()


# ----------------------------------------------------------------- upright --

func test_upright_the_windows_and_their_grounds_fit() -> void:
	for size in [Vector2i(720, 1560), Vector2i(720, 1280)]:
		_canvas(size)
		await _frames(2)
		var canvas := Rect2(Vector2.ZERO, Vector2(get_window().content_scale_size))
		var host := _host()
		var players := PlayersWindow.open(host)
		await _frames(3)
		var drawn := (players.get("_panel") as Control).get_global_rect().grow(ProfileLook.binding())
		assert_true(canvas.encloses(drawn), "%s: the Players window's ground fits (%s in %s)" % [size, drawn, canvas])
		players.close()
		var inkwells := InkwellsWindow.open(host, _alice)
		await _frames(5)
		drawn = (inkwells.get("_panel") as Control).get_global_rect().grow(ProfileLook.binding())
		assert_true(canvas.grow(0.5).encloses(drawn), "%s: the Inkwells' ground fits (%s in %s)" % [size, drawn, canvas])
		inkwells.close()
		host.queue_free()
		await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.1).timeout
