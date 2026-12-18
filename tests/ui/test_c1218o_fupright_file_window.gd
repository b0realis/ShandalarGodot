extends GutTest
## A FILE WINDOW OVER THE UPRIGHT TABLE (the bug campaign of 2026-12-18,
## hupright-9): End of Duel's `Export MPN`, and a LAN seat's (the lobby's
## own picker over the upright LAN table), opened the 700-wide file window
## on a 480- or 576-unit canvas with its Save button off the right edge.
## Upright it fits the canvas, its confirming button on it; sideways it is
## the window it always was.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

var fx: Fixture
var _folder := ""


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	_folder = OS.get_user_data_dir().path_join("c1218o_fupright_records_%d" % Time.get_ticks_usec())


func after_each() -> void:
	for node in get_children() + (fx.screen.get_children() if fx.screen != null and is_instance_valid(fx.screen) else []):
		if node is FileDialog:
			node.queue_free()
	await fx.restore()
	if DirAccess.dir_exists_absolute(_folder):
		for name in DirAccess.get_files_at(_folder):
			DirAccess.remove_absolute(_folder.path_join(name))
		DirAccess.remove_absolute(_folder)


## The duel's record, being written (as a finished duel's is).
func _record() -> String:
	var game := fx.screen.game
	fx.screen._public_archive = MpnArchive.new()
	assert_true(fx.screen._public_archive.start(game, MpnArchive.metadata(game, "local", "", 1,
		["Marton", "Cromer"]), _folder), "control: the record is written")
	return fx.screen._public_archive.path


static func _picker_of(owner: Node) -> FileDialog:
	for child in owner.get_children():
		if child is FileDialog and not child.is_queued_for_deletion():
			return child
	return null


func _check_fits(picker: FileDialog, label: String) -> void:
	assert_not_null(picker, label + ": control: the file window")
	if picker == null:
		return
	assert_true(picker.visible, label + ": shown")
	var canvas := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var rect := Rect2(Vector2(picker.position), Vector2(picker.size))
	assert_true(canvas.grow(0.5).encloses(rect), "%s: the window %s on the canvas %s" % [label, rect, canvas.size])
	var ok := picker.get_ok_button()
	var at := Rect2(rect.position + ok.get_global_rect().position, ok.get_global_rect().size)
	assert_true(canvas.grow(0.5).encloses(at), "%s: %s %s on the canvas" % [label, ok.text, at])


func test_export_mpn_fits_the_upright_canvas() -> void:
	fx.switch(true)
	for size in [Vector2i(720, 1560), Vector2i(720, 1280)]:
		await fx.turn(size)
		await fx.open()
		assert_true(fx.screen.upright_on(), "control: upright")
		_record()
		fx.screen.export_mpn()
		await wait_process_frames(3)
		_check_fits(_picker_of(fx.screen), "%dx%d End of Duel" % [size.x, size.y])
		var picker := _picker_of(fx.screen)
		if picker != null:
			picker.queue_free()
		fx.screen.queue_free()
		fx.stage.queue_free()
		fx.screen = null
		fx.stage = null
		await wait_process_frames(2)


func test_a_file_window_another_screen_opens_over_the_upright_table_fits_too() -> void:
	# The lobby's Export MPN over a LAN seat's upright table: the picker is
	# the lobby's, not the table's.
	fx.switch(true)
	await fx.turn(Vector2i(720, 1560))
	await fx.open()
	var path := _record()
	var lobby := Control.new()
	add_child(lobby)
	MpnFiles.export_bytes(lobby, FileAccess.get_file_as_bytes(path), "online.mpn")
	await wait_process_frames(3)
	_check_fits(_picker_of(lobby), "the lobby's picker")
	lobby.queue_free()


func test_sideways_the_file_window_is_as_it_was() -> void:
	fx.switch(false)
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open()
	_record()
	fx.screen.export_mpn()
	await wait_process_frames(3)
	var picker := _picker_of(fx.screen)
	assert_not_null(picker, "control: the file window")
	if picker != null:
		assert_true(picker.favorites_enabled and picker.recent_list_enabled, "the desk's side lists: untouched")
		assert_gte(picker.size.x, 515, "the desk's width")
