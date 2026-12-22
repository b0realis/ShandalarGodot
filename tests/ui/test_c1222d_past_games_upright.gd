extends GutTest
## PAST GAMES ON AN UPRIGHT CANVAS, over a player's page (bug campaign
## 2026-12-22): from Watch duel on its buttons stood past the screen's edge,
## Back among them, and a finger had no way out. They wrap to a second row;
## sideways they are one row, as they were.

const UPRIGHT := [Vector2i(576, 1024), Vector2i(480, 1067)]
const SIDEWAYS := Vector2i(1280, 800)

var _folder := ""
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1222d_past_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	DirAccess.copy_absolute("res://docs/mpn-examples/finished-game.mpn", _folder.path_join("20261216T195211Z-0a1b2c.mpn"))


func after_each() -> void:
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	for each in DirAccess.get_files_at(_folder): DirAccess.remove_absolute(_folder.path_join(each))
	DirAccess.remove_absolute(_folder)
	await get_tree().process_frame


func _open(canvas: Vector2i) -> PastGamesScreen:
	get_window().size = canvas
	get_window().content_scale_size = canvas
	await get_tree().process_frame
	var past := PastGamesScreen.new()
	past.overlay = true
	past.archive_directory = _folder
	add_child_autofree(past)
	assert_true(past.open_newest(), "a recording is open")
	for i in 4: await get_tree().process_frame
	return past


func test_every_button_is_on_an_upright_screen() -> void:
	for canvas: Vector2i in UPRIGHT:
		var past := await _open(canvas)
		var screen := past.get_viewport_rect().grow(1.0)
		var seen := 0
		for button in past.find_children("*", "Button", true, false):
			if not (button as Button).is_visible_in_tree() or not past.find_child("Bar", true, false).is_ancestor_of(button): continue
			seen += 1
			assert_true(screen.encloses((button as Button).get_global_rect()), "%s %s: %s" % [canvas, (button as Button).text, (button as Button).get_global_rect()])
		assert_gte(seen, 9, "the bar's buttons")
		var player: Control = past._embedded
		assert_lte(player.get_global_rect().end.x, screen.end.x, "%s the table ends on the screen" % canvas)
		for button in player.find_children("*", "Button", true, false):
			var one := button as Button
			if one.is_visible_in_tree() and not player._table.is_ancestor_of(one):
				assert_true(screen.encloses(one.get_global_rect()), "%s %s: %s" % [canvas, one.text, one.get_global_rect()])
		past.queue_free()
		await get_tree().process_frame


func test_sideways_the_buttons_are_one_row() -> void:
	var past := await _open(SIDEWAYS)
	var bar := past.find_child("Bar", true, false) as Control
	var tops := {}
	for child in bar.get_children(): tops[roundi((child as Control).position.y)] = true
	assert_eq(tops.size(), 1)
	assert_almost_eq((bar.get_child(-1) as Control).get_global_rect().end.x, past.get_viewport_rect().size.x - 16.0, 1.0, "Back at the right edge")
	assert_eq((past._embedded._play.get_parent() as HFlowContainer).get_line_count(), 1, "and the player's controls")
