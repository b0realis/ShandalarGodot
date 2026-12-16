extends GutTest
## A PACK'S CHECK COPY LEFT BY A KILLED ADD IS CLEARED (robustness campaign
## 2026-12-16, rsave-4). `Add pack...` copies the chosen zip whole into
## `user://cardpack_incoming/` and reads every picture of it there; a game
## killed, crashed or cut from power in that while (seconds to a minute for
## a 250 MB pack) left the whole copy there for good — nothing else ever
## looks into that folder, and the general sweep takes only half-written
## files. Now the folder's plain files an hour old or more are removed at
## the next start ([method CardPacks.sweep_incoming], from the autoload's
## start) and at the next `Add pack...`; a fresh one, which another running
## copy of the game may be checking this minute, is left alone.

const SCRATCH := "user://test_c1216r_yshell_pack_staging"


func before_each() -> void:
	_wipe(_staging())
	_wipe(ProjectSettings.globalize_path(SCRATCH))
	DirAccess.make_dir_recursive_absolute(_staging())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))


func after_all() -> void:
	_wipe(_staging())
	_wipe(ProjectSettings.globalize_path(SCRATCH))


func _staging() -> String:
	return ProjectSettings.globalize_path(CardPacks.INCOMING)


func _wipe(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		_wipe(path.path_join(name))
	DirAccess.remove_absolute(path)


## A check copy in the staging folder, [param old] a day ago.
func _staged(name: String, old: bool) -> String:
	var path := _staging().path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("a pack's check copy, cut off")
	file.close()
	if old:
		assert_eq(OS.execute("touch", ["-t", "202001010000", path]), 0, "dated back")
	return path


func test_an_old_check_copy_is_removed_and_a_fresh_one_kept() -> void:
	var old := _staged("Pack-8-Mirage-Block.zip", true)
	var cut := _staged("Pack-9-Tempest-Block.zip.tmp.4242.1", true)
	var fresh := _staged("Pack-10-Urza-Block.zip", false)
	DirAccess.make_dir_recursive_absolute(_staging().path_join("a folder"))
	assert_eq(CardPacks.sweep_incoming(), 2, "the two old files")
	assert_false(FileAccess.file_exists(old), "the whole copy a killed add left")
	assert_false(FileAccess.file_exists(cut), "and a cut one")
	assert_true(FileAccess.file_exists(fresh), "a copy this minute's add may be reading stays")
	assert_true(DirAccess.dir_exists_absolute(_staging().path_join("a folder")), "no folder is touched")
	# Its clock: an hour on, the fresh one is old too.
	assert_eq(CardPacks.sweep_incoming(Time.get_unix_time_from_system() + 2 * 3600), 1)
	assert_false(FileAccess.file_exists(fresh))


func test_no_staging_folder_is_no_trouble() -> void:
	_wipe(_staging())
	assert_eq(CardPacks.sweep_incoming(), 0)
	assert_false(DirAccess.dir_exists_absolute(_staging()), "and none is made")


func test_the_next_add_pack_clears_an_old_check_copy() -> void:
	var old := _staged("Pack-8-Mirage-Block.zip", true)
	var fresh := _staged("Pack-10-Urza-Block.zip", false)
	assert_false(CardPacks.is_adding(), "control: no add out")
	var path := ProjectSettings.globalize_path(SCRATCH).path_join("my_skin.zip")
	var packer := ZIPPacker.new()
	assert_eq(packer.open(path), OK)
	packer.start_file("skin/readme.txt")
	packer.write_file("a skin".to_utf8_buffer())
	packer.close_file()
	packer.close()
	var result := CardPacks.add_pack(path, ProjectSettings.globalize_path(SCRATCH))
	assert_string_contains(String(result.get("message", "")), "is not a numbered card pack", "control: refused as before")
	assert_false(FileAccess.file_exists(old), "the copy a killed add left is gone")
	assert_true(FileAccess.file_exists(fresh), "a fresh one stays")
