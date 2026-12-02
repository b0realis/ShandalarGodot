extends GutTest
## THE BUILDERS' UNTRUSTED CORNERS (bug campaign 2026-12-02).
##
##   1. shell-9 (data loss). The card pack builder tidies its picture
##      cache once a pack is in place; the engine reports a link to a
##      folder as a folder, and the tidying walked into a folder of the
##      player's own linked into the cache and deleted its files. A link
##      is now removed as a link, as the stale-cache sweep beside it always
##      did ([method PackBuildHost._sweep_list]).
##   2. shell-11. A crafted CD image chosen in the skin builder packed its
##      directories with folder records; every one was kept, and put on
##      the walk, before any bound was checked — about two million names
##      built in one frame of the window, hundreds of MB. Now no more
##      folders are kept than the walk may read, and the records looked at
##      are bounded.

const ISO := preload("res://tests/support/c1123_skin_iso.gd")
const SCRATCH := "user://test_c1202_packs_builders"


func before_each() -> void:
	_wipe(_root())
	DirAccess.make_dir_recursive_absolute(_root())


func after_each() -> void:
	_wipe(_root())


func _root() -> String:
	return ProjectSettings.globalize_path(SCRATCH)


## Everything under [param path], links removed as links.
func _wipe(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var inner := path.path_join(entry)
		if dir.current_is_dir() and not dir.is_link(inner):
			_wipe(inner)
		else:
			DirAccess.remove_absolute(inner)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


# ------------------------------------------------------ 1. shell-9 --

func test_the_tidying_removes_a_link_never_what_it_points_at() -> void:
	var cache := _root().path_join("cache/pack-2")
	var mine := _root().path_join("my_pictures")
	DirAccess.make_dir_recursive_absolute(cache.path_join("art"))
	DirAccess.make_dir_recursive_absolute(mine)
	for path: String in [mine.path_join("keep.txt"), cache.path_join("fetched.jpg"),
			cache.path_join("art/fetched_card.jpg")]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string("x")
		file.close()
	var dir := DirAccess.open(cache)
	if dir.create_link(mine, cache.path_join("linked")) != OK:
		pass_test("this system makes no links")
		return
	var build := PackBuild.new()
	build._list_cache(cache)
	gut.p("listed for removal: %s" % [build._tidy])
	assert_has(build._tidy, cache.path_join("linked"), "the link itself is listed")
	assert_does_not_have(build._tidy, cache.path_join("linked/keep.txt"), "never what it points at")
	for _i in 10:
		if build._tidy.is_empty():
			break
		build._tidy_some()
	assert_true(FileAccess.file_exists(mine.path_join("keep.txt")), "the player's file is untouched")
	assert_false(FileAccess.file_exists(cache.path_join("fetched.jpg")), "the cache is tidied")
	assert_false(FileAccess.file_exists(cache.path_join("art/fetched_card.jpg")))
	assert_false(DirAccess.dir_exists_absolute(cache), "its folders go when empty")
	assert_eq(build.state, "done")


# ----------------------------------------------------- 2. shell-11 --

## A primary volume whose root is 4 MB of folder records named "A" — 60 a
## sector. [param overlapping]: each points at one of 64 places inside
## that same 4 MB, so every directory the walk reads is another 4 MB of
## them (the finding's case); otherwise all point at one small directory.
func _hostile_image(path: String, overlapping: bool) -> void:
	const BLOCK := 2048
	const ROOT := 19
	const SMALL := 18
	var region := SkinIsoImage.MAX_DIR_BYTES / BLOCK + 64
	var sector := PackedByteArray()
	for i in 60:
		var at := ROOT + (i % 64) if overlapping else SMALL
		var bytes := SkinIsoImage.MAX_DIR_BYTES if overlapping else BLOCK
		sector.append_array(ISO.record(PackedByteArray([0x41]), at, bytes, true))
	sector.append_array(ISO.zeros(BLOCK - sector.size()))
	var total := ROOT + region
	var out := ISO.zeros(16 * BLOCK)
	out.append_array(ISO._descriptor(false, total, ROOT, SkinIsoImage.MAX_DIR_BYTES))
	var last := ISO.zeros(BLOCK)
	last[0] = 255
	for i in 5:
		last[1 + i] = "CD001".unicode_at(i)
	last[6] = 1
	out.append_array(last)
	for _i in region + 1:
		out.append_array(sector)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(out)
	file.close()


func test_one_directory_full_of_folder_records_keeps_no_more_than_the_walk_reads() -> void:
	var path := _root().path_join("crafted.iso")
	_hostile_image(path, false)
	var image := SkinIsoImage.new()
	var started := Time.get_ticks_msec()
	var why := image.open(path)
	var took := Time.get_ticks_msec() - started
	gut.p("one 4 MB directory of folder records: %d folders kept in %d ms (cut short: %s)" % [
		image.folders().size(), took, image.cut_short])
	assert_eq(why, "", "still an image")
	assert_true(image.cut_short, "and said to be cut short")
	assert_lte(image.folders().size(), SkinIsoImage.MAX_DIRS)


func test_directories_that_are_each_4_mb_of_folder_records_stay_bounded() -> void:
	var path := _root().path_join("crafted_overlapping.iso")
	_hostile_image(path, true)
	var image := SkinIsoImage.new()
	var started := Time.get_ticks_msec()
	var why := image.open(path)
	var took := Time.get_ticks_msec() - started
	gut.p("4 MB directories of overlapping folder records: %d folders kept in %d ms (cut short: %s)" % [
		image.folders().size(), took, image.cut_short])
	assert_eq(why, "")
	assert_true(image.cut_short)
	assert_lte(image.folders().size(), SkinIsoImage.MAX_DIRS)
	assert_lt(took, 2000, "bounded work, not seconds of a frozen window")


func test_a_real_shaped_disc_is_read_as_before() -> void:
	var files := {}
	for i in 40:
		files["MAGIC/ART%d/PIC%d.PIC" % [i % 5, i]] = ("picture %d" % i).to_utf8_buffer()
	var made: Dictionary = ISO.make(files)
	var path := _root().path_join("disc.iso")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(made["bytes"])
	file.close()
	var image := SkinIsoImage.new()
	assert_eq(image.open(path), "")
	assert_false(image.cut_short)
	assert_eq(image.entries().size(), 40)
	assert_eq(image.folders().size(), 6, "MAGIC and its five")
	assert_eq(image.read("magic/art3/pic8.pic").get_string_from_utf8(), "picture 8")
