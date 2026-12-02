extends GutTest
## OPTIONS › CARD PACKS › `Add pack...` BESIDE THE WINDOW (bug campaign
## 2026-12-02, shell-1). The press held the window through two whole
## copies of the zip, a Rescan in the foreground and a foreground rebuild
## of the card pool: 402 ms for the runner's 62 KB Pack 10 with every pack
## on, no frame drawn and no hourglass — seconds for a real 250 MB pack on
## an SD card or the headset. Now the press reads the zip's table only;
## the copy and its check run on a thread, the Rescan's checks beside the
## window and the pool on a thread, and the page holds its hourglass from
## the file box's answer until the pack and the pool are in.
##
## Every pack here is the runner's metadata-only build, copied into the
## test profile's card folder and removed again; the packs are switched on
## once for the file (the measurement is the probe's: every pack on).

const SCRATCH := "user://test_c1202_packs_add_pack"

var _was: Array[String] = []
var _switched: Array[String] = []


func before_all() -> void:
	_was = Settings.enabled_card_packs()
	for id in CardPacks.available_ids():
		if not _was.has(id):
			_switched.append(id)
	CardPacks.set_enabled_many(_switched, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	CardPacks.set_enabled_many(_switched, false)
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_wipe(ProjectSettings.globalize_path(SCRATCH))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))


func after_each() -> void:
	# The copy in the card folder goes; the runner's own pack stays the one
	# taken (its explicit path is tried first).
	var copied := CardPacks.ensure_folder().path_join(UrzaBlockPack.FILE_NAME)
	if FileAccess.file_exists(copied):
		DirAccess.remove_absolute(copied)
	_wipe(ProjectSettings.globalize_path(SCRATCH))


func _wipe(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		_wipe(path.path_join(name))
	DirAccess.remove_absolute(path)


## The runner's Pack 10, as a browser saves a second download of it.
func _download() -> String:
	var source := OS.get_environment("SHANDALAR_PACK_10")
	assert_true(FileAccess.file_exists(source), "the runner's metadata-only Pack 10")
	var path := ProjectSettings.globalize_path(SCRATCH).path_join("Pack-10-Urza-Block (1).zip")
	assert_eq(DirAccess.copy_absolute(source, path), OK)
	return path


## Files whose names say a copy was cut short, in [param folder].
func _pending_in(folder: String) -> Array:
	var out: Array = []
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder):
			if name.contains(Settings.PENDING_TAIL + "."):
				out.append(name)
	return out


func _page() -> Control:
	var screen: Control = load("res://game/card_packs_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	return screen


func test_the_press_returns_at_once_and_the_page_holds_its_hourglass_until_the_pack_is_in() -> void:
	var screen := await _page()
	var note := screen.find_child("AddPackNote", true, false) as Label
	var working := screen.find_child("Working", true, false) as Control
	var add := screen.find_child("AddPack", true, false) as Button
	var source := _download()
	var answered: Array = []
	var hear := func(result: Dictionary) -> void: answered.append(result)
	CardPacks.pack_added.connect(hear)
	var started := Time.get_ticks_usec()
	var answer := CardPacks.add_pack(source)
	var press_ms := (Time.get_ticks_usec() - started) / 1000.0
	assert_true(bool(answer.get("working", false)), "the work is out: %s" % [answer])
	assert_true(CardPacks.is_adding())
	assert_true(screen.call(&"is_working"), "the page is working from the file box's answer")
	assert_true(working.visible, "the hourglass stands")
	assert_true(add.disabled, "and Add pack... is held")
	# A bounded wait: the copy, its check, the Rescan and the pool.
	var longest := 0
	var last := Time.get_ticks_usec()
	var frames := 0
	while (screen.call(&"is_working") or CardPacks.is_adding()) and frames < 1200:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		longest = maxi(longest, now - last)
		last = now
		frames += 1
	CardPacks.pack_added.disconnect(hear)
	gut.p("add_pack: the press %.1f ms; %d frames until the pack and the pool were in, the longest %.1f ms; pool %d cards" % [
		press_ms, frames, longest / 1000.0, CardRegistry.size()])
	assert_false(screen.call(&"is_working"), "done within the wait")
	assert_false(working.visible)
	assert_false(add.disabled, "Add pack... is live again")
	assert_lt(press_ms, 100.0, "the press returns at once (it held the window 402 ms)")
	assert_gt(frames, 2, "frames were drawn while it worked")
	assert_eq(answered.size(), 1, "one answer")
	assert_true(bool(answered[0].get("ok", false)) if not answered.is_empty() else false, str(answered))
	assert_true(note.visible)
	assert_string_contains(note.text, "Pack 10 is added as Pack-10-Urza-Block.zip")
	var kept := CardPacks.ensure_folder().path_join(UrzaBlockPack.FILE_NAME)
	assert_eq(FileAccess.get_file_as_bytes(kept), FileAccess.get_file_as_bytes(source),
		"in the card folder under its own name, byte for byte")
	assert_true(PackSeal.sealed(PackSeal.fingerprint(kept)),
		"its pictures were read in the add: the Rescan does not read them again")
	assert_eq(_pending_in(ProjectSettings.globalize_path(CardPacks.INCOMING)), [])
	assert_eq(_pending_in(CardPacks.ensure_folder()), [])
	assert_false(FileAccess.file_exists(ProjectSettings.globalize_path(CardPacks.INCOMING)
		.path_join(UrzaBlockPack.FILE_NAME)), "nothing left in the check folder")
	assert_true(CardPacks.has_pack(UrzaBlockPack.ID))
	# The same press the old way, in one go (its two copies, then the
	# Rescan and the pool in the foreground): what the window used to hold.
	DirAccess.remove_absolute(kept)
	started = Time.get_ticks_usec()
	CardPacks.install_pack(source, CardPacks.ensure_folder())
	CardPacks.rescan()
	gut.p("the same pack in one go, as the press did it: %.1f ms in one frame" % [
		(Time.get_ticks_usec() - started) / 1000.0])


func test_a_pack_refused_in_its_check_is_said_and_the_page_lets_go() -> void:
	var screen := await _page()
	var note := screen.find_child("AddPackNote", true, false) as Label
	# Pack 2's folder, but not its layout: taken for Pack 2 by what it
	# holds, then refused by Pack 2's own check, beside the window.
	var path := ProjectSettings.globalize_path(SCRATCH).path_join("not-quite.zip")
	var packer := ZIPPacker.new()
	assert_eq(packer.open(path), OK)
	packer.start_file(FallenEmpiresPack.PREFIX + "README.txt")
	packer.write_file("not the layout".to_utf8_buffer())
	packer.close_file()
	packer.close()
	var folder := ProjectSettings.globalize_path(SCRATCH).path_join("folder")
	DirAccess.make_dir_recursive_absolute(folder)
	var answer := CardPacks.add_pack(path, folder)
	assert_true(bool(answer.get("working", false)))
	assert_true(screen.call(&"is_working"))
	var frames := 0
	while (screen.call(&"is_working") or CardPacks.is_adding()) and frames < 600:
		await get_tree().process_frame
		frames += 1
	assert_false(screen.call(&"is_working"), "the page lets go")
	assert_string_contains(note.text, "not-quite.zip was not added")
	assert_eq(DirAccess.get_files_at(folder), PackedStringArray(), "nothing was put in the folder")
	assert_false(CardPacks.is_rescanning(), "and nothing to read again")


func test_a_second_add_while_one_is_out_is_refused_in_words() -> void:
	var folder := ProjectSettings.globalize_path(SCRATCH).path_join("folder")
	DirAccess.make_dir_recursive_absolute(folder)
	var first := CardPacks.add_pack(_download(), folder)
	assert_true(bool(first.get("working", false)))
	var second := CardPacks.add_pack(_download(), folder)
	assert_false(bool(second.get("ok", true)))
	assert_eq(String(second.get("message", "")), CardPacks.STILL_ADDING)
	var frames := 0
	while (CardPacks.is_adding() or CardPacks.is_rescanning()
			or (CardRegistry.is_loading() and not CardRegistry.poll())) and frames < 1200:
		await get_tree().process_frame
		frames += 1
	assert_false(CardPacks.is_adding())


func test_the_page_opened_again_while_a_pack_is_being_added_holds_too() -> void:
	var folder := ProjectSettings.globalize_path(SCRATCH).path_join("folder")
	DirAccess.make_dir_recursive_absolute(folder)
	CardPacks.add_pack(_download(), folder)
	var screen := await _page()
	if CardPacks.is_adding() or CardPacks.is_rescanning():
		assert_true(screen.call(&"is_working"), "held while the add is out")
		assert_true((screen.find_child("Rescan", true, false) as Button).disabled)
	var frames := 0
	while (screen.call(&"is_working") or CardPacks.is_adding()) and frames < 1200:
		await get_tree().process_frame
		frames += 1
	assert_false(screen.call(&"is_working"))
