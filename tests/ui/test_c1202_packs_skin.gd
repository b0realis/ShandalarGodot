extends GutTest
## THE SKIN'S DOORS LEAVE NOTHING STILL AND NOTHING BEHIND (bug campaign
## 2026-12-02, shell-7 and shell-8).
##
##   1. shell-7. In the browser, the page's own skin download ending
##      switched processing off — and with it the copy of a zip the player
##      had just dropped (or a tar's repack), stepped from the same
##      `_process`: "Copying… n%" stayed, `busy()` stayed true and every
##      later drop was refused until a reload. The end of the chooser's
##      read did the same. Now nothing that ends stops another job.
##   2. shell-8. A game closed mid-repack left `user://skins/repacking.zip`
##      (up to the size of the pack) for good, a name nothing lists, mounts
##      or removes; it is deleted as the game closes, and one an older
##      build left is swept at the start. The skin builder's scratch zip,
##      handed to the door and being copied in as the game closed, stayed
##      in `user://skin_builder` (80 MB); it is deleted too — by the door
##      once its copy is over, where the copy holds it open.
##
## Nothing is mounted here: every copy and repack is stopped before it
## would put a zip in place, and the skin builder's door is a stand-in.

const SCRATCH := "user://test_c1202_packs_skin"
const F := preload("res://tests/support/c1123_skin_fixtures.gd")

var _block := 0
var _usec := 0


func before_all() -> void:
	_block = SkinPack.copy_block
	_usec = SkinPack.copy_frame_usec


func after_all() -> void:
	SkinPack.copy_block = _block
	SkinPack.copy_frame_usec = _usec


func before_each() -> void:
	F.remove_tree(_root())
	DirAccess.make_dir_recursive_absolute(_root())
	SkinBuilderWindow._last_dir = ""
	SkinBuilderWindow._last_sources = []


func after_each() -> void:
	# Whatever a test left out is let go the way the game closing does it.
	if SkinPack._copy != null or SkinPack._repack != null:
		SkinPack._exit_tree()
	SkinPack.fetching = false
	SkinPack.picking = false
	if SkinPack._request != null:
		SkinPack._request.queue_free()
		SkinPack._request = null
	SkinPack._keep_stepping()
	SkinPack.copy_block = _block
	SkinPack.copy_frame_usec = _usec
	SkinBuilderWindow._last_dir = ""
	SkinBuilderWindow._last_sources = []
	F.remove_tree(_root())


func _root() -> String:
	return ProjectSettings.globalize_path(SCRATCH)


## A file of [param size] made-up bytes at [param path].
func _file(path: String, size: int) -> String:
	var bytes := PackedByteArray()
	bytes.resize(size)
	for i in size:
		bytes[i] = (i * 7919) % 251
	F.write_file(path, bytes)
	return path


## A plain tar holding one card picture of [param size] bytes.
func _tar(path: String, size: int) -> String:
	var body := PackedByteArray()
	body.resize(size)
	body.fill(0x41)
	var head := PackedByteArray()
	head.resize(512)
	head.fill(0)
	_put(head, 0, "skin/cardart/c1202_card.jpg".to_ascii_buffer())
	_put(head, 100, "0000644".to_ascii_buffer())
	_put(head, 124, ("%011o" % size).to_ascii_buffer())
	_put(head, 148, "        ".to_ascii_buffer())
	_put(head, 156, "0".to_ascii_buffer())
	_put(head, 257, "ustar".to_ascii_buffer())
	var sum := 0
	for b in head:
		sum += b
	_put(head, 148, ("%06o" % sum).to_ascii_buffer() + PackedByteArray([0, 0x20]))
	var out := PackedByteArray()
	out.append_array(head)
	out.append_array(body)
	var tail := PackedByteArray()
	tail.resize((512 - size % 512) % 512 + 1024)
	tail.fill(0)
	out.append_array(tail)
	F.write_file(path, out)
	return path


static func _put(into: PackedByteArray, at: int, bytes: PackedByteArray) -> void:
	for i in bytes.size():
		into[at + i] = bytes[i]


## A zip copied in a piece a frame, as a drop or a chosen file is.
func _copy_out() -> void:
	SkinPack.copy_block = 512
	SkinPack.copy_frame_usec = 0
	var source := _file(_root().path_join("dropped.zip"), 64 * 1024)
	DirAccess.make_dir_recursive_absolute(_root().path_join("kept"))
	assert_true(SkinPack._copy_start(source, _root().path_join("kept/dropped.zip"), "cardart"),
		"the copy is under way")
	assert_not_null(SkinPack._copy, "a piece a frame")


## The browser's own download (fetching.zip) as it ends.
func _download_ends() -> void:
	SkinPack.fetching = true
	SkinPack._request = HTTPRequest.new()
	SkinPack.add_child(SkinPack._request)
	SkinPack._fetch_over()


# ------------------------------------------------------------ 1. shell-7 --

func test_the_pages_download_ending_leaves_a_dropped_zips_copy_going() -> void:
	_copy_out()
	_download_ends()
	assert_true(SkinPack.is_processing(), "still stepped after the download ended")
	var before: float = SkinPack._copy.progress()
	for _i in 4:
		await get_tree().process_frame
	assert_not_null(SkinPack._copy)
	var after: float = SkinPack._copy.progress()
	gut.p("copy after the download ended: %.3f -> %.3f" % [before, after])
	assert_gt(after, before, "and it goes on a piece a frame")
	SkinPack._exit_tree()


func test_the_choosers_read_ending_leaves_it_going_too() -> void:
	_copy_out()
	SkinPack.picking = true
	SkinPack._pick_over()
	assert_true(SkinPack.is_processing())
	var before: float = SkinPack._copy.progress()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_gt(float(SkinPack._copy.progress()), before)
	SkinPack._exit_tree()


func test_the_pages_download_ending_leaves_a_repack_going() -> void:
	var tar := _tar(_root().path_join("cards.tar"), 4096)
	assert_true(SkinPack._repack_start(tar, "cards.tar", false))
	_download_ends()
	assert_true(SkinPack.is_processing(), "the repack is still stepped")
	# Let go before a frame would finish it (and wear it).
	SkinPack._exit_tree()


# ------------------------------------------------------------ 2. shell-8 --

func test_a_game_closed_mid_repack_leaves_no_half_zip() -> void:
	var tar := _tar(_root().path_join("cards.tar"), 4096)
	assert_true(SkinPack._repack_start(tar, "cards.tar", false))
	assert_true(FileAccess.file_exists(SkinPack.REPACKING), "the half zip, as it is written")
	SkinPack._exit_tree()
	assert_null(SkinPack._repack)
	assert_false(FileAccess.file_exists(SkinPack.REPACKING), "gone as the game closes")
	assert_true(FileAccess.file_exists(tar), "the player's own tar is theirs")
	# A tar the game read in itself (the browser's chooser) goes with it.
	var mine := _tar(_root().path_join("read_in.tar"), 4096)
	assert_true(SkinPack._repack_start(mine, "cards.tar", true))
	SkinPack._exit_tree()
	assert_false(FileAccess.file_exists(SkinPack.REPACKING))
	assert_false(FileAccess.file_exists(mine))


func test_a_half_zip_an_earlier_run_left_is_swept_at_the_start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SkinPack.USER_DIR))
	_file(SkinPack.REPACKING, 4096)
	SkinPack._drop_stale_repack()
	assert_false(FileAccess.file_exists(SkinPack.REPACKING))
	# Never this run's own.
	var tar := _tar(_root().path_join("cards.tar"), 4096)
	assert_true(SkinPack._repack_start(tar, "cards.tar", false))
	SkinPack._drop_stale_repack()
	assert_true(FileAccess.file_exists(SkinPack.REPACKING), "a repack under way keeps its zip")
	SkinPack._exit_tree()


func test_the_door_deletes_a_source_it_is_asked_to_once_its_copy_is_over() -> void:
	SkinPack.copy_block = 512
	SkinPack.copy_frame_usec = 0
	var built := _file(_root().path_join("skin_builder/classic_no-video.zip"), 64 * 1024)
	assert_false(SkinPack.remove_after_copy(built), "no copy reads it yet")
	var dest := _root().path_join("skins/classic_no-video.zip")
	DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
	assert_true(SkinPack._copy_start(built, dest, "skin"))
	assert_true(SkinPack.remove_after_copy(built), "the copy under way reads it")
	var pending: String = SkinPack._copy.to
	assert_true(FileAccess.file_exists(pending))
	# The game closes.
	SkinPack._exit_tree()
	assert_null(SkinPack._copy)
	assert_false(FileAccess.file_exists(built), "the scratch zip is gone")
	assert_false(FileAccess.file_exists(pending), "and so is the half copy")
	assert_false(FileAccess.file_exists(dest), "nothing was put in place")


# --------------------------------------- 2. the skin builder's scratch zip --

## The skins' door, copying what it is handed for as long as the test lasts.
class SlowDoor extends RefCounted:
	signal changed(kind: String)
	var adopted: Array[String] = []
	var copying := false
	var asked_to_remove: Array[String] = []

	func adopt(path: String) -> bool:
		adopted.append(path)
		copying = true
		return true

	func busy() -> bool:
		return copying


class SlowDoorThatRemoves extends SlowDoor:
	func remove_after_copy(path: String) -> bool:
		asked_to_remove.append(path)
		return true


## The build: done in one step, a file where the zip would be.
class QuickJob extends RefCounted:
	var dest := ""
	var finished := false

	func open(_index: SkinSourceIndex, to: String) -> bool:
		dest = to
		return true

	func start_thread() -> bool:
		return false

	func step(_usec: int) -> bool:
		if not finished:
			finished = true
			F.write_file(dest, "zip".to_utf8_buffer())
		return false

	func cancel() -> void:
		pass

	func wait() -> void:
		pass

	func progress() -> Dictionary:
		return {"done": 1, "total": 1, "current": "", "finished": finished}

	func result() -> Dictionary:
		return {"ok": finished, "why": "", "stopped": false, "dest": dest, "files": 1,
			"skipped": [], "missing": [], "left_out": []}


func _window_putting_the_skin_on(door: SlowDoor) -> SkinBuilderWindow:
	var host := Control.new()
	add_child_autofree(host)
	var window := SkinBuilderWindow.new()
	window.pack = door
	window.make_job = func() -> RefCounted: return QuickJob.new()
	window.scratch_dir = _root().path_join("skin_builder")
	window.kept_zip = _root().path_join("no_such_skin.zip")
	window._host = host
	host.add_child(window)
	await get_tree().process_frame
	var install := _root().path_join("MagicTG")
	F.make_install(install)
	window.add_folder(install)
	for _i in 900:
		if not window.busy():
			break
		await get_tree().process_frame
	window.build()
	for _i in 60:
		if not door.adopted.is_empty():
			break
		await get_tree().process_frame
	return window


func test_a_game_closed_while_the_built_skin_is_put_on_leaves_no_scratch_zip() -> void:
	var door := SlowDoor.new()
	var window := await _window_putting_the_skin_on(door)
	var scratch := window.scratch_dir.path_join(SkinBuilderWindow.SCRATCH_NAME)
	assert_eq(door.adopted, [scratch] as Array[String], "handed to the door")
	assert_true(window._wearing, "being put on")
	assert_true(FileAccess.file_exists(scratch))
	window.free()
	assert_false(FileAccess.file_exists(scratch), "the scratch zip goes with the window")
	assert_false(DirAccess.dir_exists_absolute(window_scratch_dir()), "and its empty folder")


func test_the_door_copying_it_is_asked_to_delete_it_when_done() -> void:
	var door := SlowDoorThatRemoves.new()
	var window := await _window_putting_the_skin_on(door)
	var scratch := window.scratch_dir.path_join(SkinBuilderWindow.SCRATCH_NAME)
	window.free()
	assert_eq(door.asked_to_remove, [scratch] as Array[String],
		"where the copy holds it open, the door deletes it after")


func window_scratch_dir() -> String:
	return _root().path_join("skin_builder")
