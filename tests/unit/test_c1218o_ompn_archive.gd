extends GameTest
## A CUT RECORDING REPAIRED IN THE ARCHIVE (campaign 2026-12-18,
## builder-067). [method MpnArchive.repair] writes the repaired record in
## the recording's place — same name, so the list, its match and the
## folder's bound ([method MpnArchive.prune]) treat it as the player's own
## recording it is — and keeps the cut file untouched beside it as
## `<name>.cut`, never listed, and removed with the recording: by Delete,
## Delete all and the bound alike, its size counted with it.

const FOLDER := "user://c1218o_ompn_archive"
const Rules := preload("res://tests/unit/test_c1218o_ompn_validator.gd")


func before_each() -> void:
	super.before_each()
	_clear()
	DirAccess.make_dir_recursive_absolute(FOLDER)


func after_each() -> void:
	_clear()


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for name in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(name))
	DirAccess.remove_absolute(FOLDER)


## A recording of [param minute] past ten, its last line cut [param cut]
## bytes short (0: whole). Its path.
func _recording(minute: int, cut := 9) -> String:
	var text: String = Rules.good()
	var bytes := text.to_utf8_buffer()
	var path := FOLDER.path_join("20261218T10%02d00Z-%s.mpn" % [minute, MpnArchive.new_id()])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes.slice(0, bytes.size() - cut))
	file.close()
	return path


func test_a_cut_recording_is_told_and_repaired_in_its_place_the_cut_kept_beside() -> void:
	var path := _recording(5)
	var cut := FileAccess.get_file_as_bytes(path)
	assert_ne(String(MpnArchive.read(path).error), "", "it does not open")
	var told := MpnArchive.diagnose(path)
	assert_eq(String(told.error), "")
	assert_true(told.cut, "cut at its last line")
	var done := MpnArchive.repair(path, FOLDER)
	assert_eq(String(done.error), "")
	assert_eq(FileAccess.get_file_as_bytes(path), PackedByteArray(done.bytes), "the repaired record in its place")
	assert_eq(String(MpnArchive.read(path).error), "", "it opens")
	assert_eq(FileAccess.get_file_as_bytes(MpnArchive.cut_copy(path)), cut, "the cut file kept, byte for byte")
	assert_eq(MpnArchive.cut_copy(path), path + ".cut")
	assert_eq(MpnArchive.files(FOLDER), [path] as Array[String], "listed once; the cut copy is not a recording")
	assert_true(MpnArchive.is_recorded_name(path.get_file()), "the bound treats it as the player's own")
	assert_string_contains(String(MpnArchive.repair(path, FOLDER).error), "nothing to repair", "once is enough")


func test_only_a_recording_of_the_folder_cut_at_its_last_line_is_repaired() -> void:
	var whole := _recording(1, 0)
	assert_string_contains(String(MpnArchive.repair(whole, FOLDER).error), "nothing to repair")
	assert_false(FileAccess.file_exists(MpnArchive.cut_copy(whole)))
	var outside := "user://c1218o_ompn_outside.mpn"
	DirAccess.copy_absolute(_recording(2), outside)
	assert_ne(String(MpnArchive.repair(outside, FOLDER).error), "", "not this folder's")
	assert_false(FileAccess.file_exists(MpnArchive.cut_copy(outside)))
	DirAccess.remove_absolute(outside)
	var kept := _recording(3)
	var copy := MpnArchive.cut_copy(kept)
	var file := FileAccess.open(copy, FileAccess.WRITE)
	file.store_string("an earlier cut")
	file.close()
	var before := FileAccess.get_file_as_bytes(kept)
	assert_ne(String(MpnArchive.repair(kept, FOLDER).error), "", "a cut copy is never written over")
	assert_eq(FileAccess.get_file_as_bytes(kept), before, "and the recording is left as it was")
	assert_eq(FileAccess.get_file_as_string(copy), "an earlier cut")


func test_delete_and_delete_all_take_the_cut_copy_with_the_recording() -> void:
	var one := _recording(1)
	var two := _recording(2)
	assert_eq(String(MpnArchive.repair(one, FOLDER).error), "")
	assert_eq(String(MpnArchive.repair(two, FOLDER).error), "")
	assert_true(MpnArchive.delete(one, FOLDER))
	assert_false(FileAccess.file_exists(MpnArchive.cut_copy(one)), "Delete takes it")
	assert_true(FileAccess.file_exists(MpnArchive.cut_copy(two)))
	assert_eq(MpnArchive.delete_all(FOLDER), 1)
	assert_eq(Array(DirAccess.get_files_at(FOLDER)), [], "Delete all leaves nothing behind")


func test_the_bound_takes_the_cut_copy_with_its_recording_and_counts_its_size() -> void:
	var old := _recording(1)
	var newer := _recording(2)
	var newest := _recording(3, 0)
	assert_eq(String(MpnArchive.repair(old, FOLDER).error), "")
	assert_eq(String(MpnArchive.repair(newer, FOLDER).error), "")
	# Two recordings kept: the oldest goes, and its cut copy with it.
	assert_eq(MpnArchive.prune(FOLDER, 2), 1)
	assert_false(FileAccess.file_exists(old))
	assert_false(FileAccess.file_exists(MpnArchive.cut_copy(old)), "not left behind for good")
	assert_eq(MpnArchive.files(FOLDER), [newest, newer] as Array[String])
	assert_true(FileAccess.file_exists(MpnArchive.cut_copy(newer)))
	# The bytes bound counts a recording and its cut copy together: room
	# for both recordings, but not for the cut copy too.
	var bound := FileAccess.get_file_as_bytes(newest).size() + FileAccess.get_file_as_bytes(newer).size() + 1
	assert_eq(MpnArchive.prune(FOLDER, 10, bound), 1, "the cut copy counts with its recording")
	assert_eq(MpnArchive.files(FOLDER), [newest] as Array[String])
	assert_false(FileAccess.file_exists(MpnArchive.cut_copy(newer)))
