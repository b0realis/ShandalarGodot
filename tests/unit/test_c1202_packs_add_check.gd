extends GutTest
## `Add pack...` READS EVERY PICTURE BEFORE IT REPLACES ANYTHING (bug
## campaign 2026-12-02, shell-10). The chosen copy was judged on the
## manifest's word for its pictures: a copy damaged in one picture (its
## table and manifest whole — a flaky download, a copy over MTP) was said
## to be "added", written over the pack that worked, and refused by the
## Rescan after it. Now the copy's pictures are read where it is checked,
## on the add's own thread; a whole copy is moved into the folder and
## sealed, so the Rescan does not read it all again; and a game closed
## mid-add leaves no half-written file anywhere.
##
## The packs are made here: the runner's metadata-only Pack 2 with made-up
## pictures, stored (so a changed byte is found by the digest, not by an
## inflate whose CRC failure the engine logs), and a copy with one byte of
## one picture changed. Nothing is mounted.

const SCRATCH := "user://test_c1202_packs_add_check"

var _had_seals := false
var _saved_seals := ""
var _good := ""
var _damaged := ""


func before_all() -> void:
	_had_seals = FileAccess.file_exists(PackSeal.FILE)
	_saved_seals = FileAccess.get_file_as_string(PackSeal.FILE) if _had_seals else ""
	var root := ProjectSettings.globalize_path(SCRATCH)
	_wipe(root)
	for folder in ["good", "damaged"]:
		DirAccess.make_dir_recursive_absolute(root.path_join(folder))
	_good = root.path_join("good").path_join(FallenEmpiresPack.FILE_NAME)
	_damaged = root.path_join("damaged").path_join("Pack-2-Fallen-Empires (1).zip")
	_build_pack_2(_good, "good")
	_build_pack_2(_damaged, "damaged")


func after_all() -> void:
	PackSeal.clear()
	if _had_seals:
		var file := FileAccess.open(PackSeal.FILE, FileAccess.WRITE)
		file.store_string(_saved_seals)
		file.close()
	_wipe(ProjectSettings.globalize_path(SCRATCH))


func before_each() -> void:
	var folder := _folder()
	_wipe(folder)
	DirAccess.make_dir_recursive_absolute(folder)


func _folder() -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join("folder")


func _wipe(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		_wipe(path.path_join(name))
	DirAccess.remove_absolute(path)


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


## What a cut copy, the check's copy or a half pack would leave.
func _leftovers() -> Array:
	var out: Array = []
	var staging := ProjectSettings.globalize_path(CardPacks.INCOMING)
	for folder: String in [staging, _folder()]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for name in DirAccess.get_files_at(folder):
			if name.contains(Settings.PENDING_TAIL + ".") or folder == staging:
				out.append(folder.path_join(name))
	return out


func _wait_for_add() -> void:
	var frames := 0
	while (CardPacks.is_adding() or CardPacks.is_rescanning()
			or (CardRegistry.is_loading() and not CardRegistry.poll())) and frames < 1200:
		await get_tree().process_frame
		frames += 1


func test_the_damaged_copy_passes_on_its_manifests_word_alone() -> void:
	# What the finding rests on: the table and the manifest are whole.
	var look := ProjectSettings.globalize_path(SCRATCH).path_join("look")
	DirAccess.make_dir_recursive_absolute(look)
	var named := look.path_join(FallenEmpiresPack.FILE_NAME)
	assert_eq(DirAccess.copy_absolute(_damaged, named), OK)
	assert_true(bool(CardPacks.inspect(named, true).get("ok", false)), "the manifest's word")
	assert_false(bool(CardPacks.inspect(named, false).get("ok", false)), "the pictures read")
	assert_true(bool(CardPacks.inspect(_good, false).get("ok", false)), "the good one, read")
	DirAccess.remove_absolute(named)
	DirAccess.remove_absolute(look)


func test_a_copy_damaged_in_one_picture_never_replaces_the_pack_that_works() -> void:
	var working := _folder().path_join(FallenEmpiresPack.FILE_NAME)
	assert_eq(DirAccess.copy_absolute(_good, working), OK)
	var result := CardPacks.install_pack(_damaged, _folder())
	gut.p("added over a working pack: %s" % [result])
	assert_false(bool(result.get("ok", true)), "refused")
	assert_string_contains(String(result.get("message", "")), "was not added")
	assert_string_contains(String(result.get("message", "")), "checksum")
	assert_eq(_bytes(working), _bytes(_good), "the pack that works is still there, whole")
	assert_eq(_leftovers(), [], "and the refused copy is gone")


func test_the_same_beside_the_window() -> void:
	var working := _folder().path_join(FallenEmpiresPack.FILE_NAME)
	assert_eq(DirAccess.copy_absolute(_good, working), OK)
	var answers: Array = []
	var hear := func(result: Dictionary) -> void: answers.append(result)
	CardPacks.pack_added.connect(hear)
	var answer := CardPacks.add_pack(_damaged, _folder())
	assert_true(bool(answer.get("working", false)), str(answer))
	await _wait_for_add()
	CardPacks.pack_added.disconnect(hear)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_false(bool(answers[0].get("ok", true)))
		assert_string_contains(String(answers[0].get("message", "")), "was not added")
	assert_eq(_bytes(working), _bytes(_good), "the pack that works is still there, whole")
	assert_eq(_leftovers(), [])


func test_a_whole_copy_is_moved_in_read_once_and_sealed() -> void:
	var dest := _folder().path_join(FallenEmpiresPack.FILE_NAME)
	var answers: Array = []
	var hear := func(result: Dictionary) -> void: answers.append(result)
	CardPacks.pack_added.connect(hear)
	var read_before := PackSeal.pictures_hashed
	CardPacks.add_pack(_good, _folder())
	await _wait_for_add()
	CardPacks.pack_added.disconnect(hear)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_true(bool(answers[0].get("ok", false)), str(answers[0]))
	assert_eq(_bytes(dest), _bytes(_good), "byte for byte")
	assert_eq(PackSeal.pictures_hashed - read_before, 408, "every picture read once, in the add")
	assert_true(PackSeal.sealed(PackSeal.fingerprint(dest)), "the file moved in is the file read: sealed")
	assert_eq(_leftovers(), [])


func test_a_game_closed_mid_add_leaves_no_half_written_file() -> void:
	var dest := _folder().path_join(FallenEmpiresPack.FILE_NAME)
	for wait in 3:
		if FileAccess.file_exists(dest):
			DirAccess.remove_absolute(dest)
		var answer := CardPacks.add_pack(_good, _folder())
		assert_true(bool(answer.get("working", false)), str(answer))
		# A frame or none of work, then the game closes (CardPacks' exit).
		for _i in wait:
			await get_tree().process_frame
		CardPacks._cancel_add()
		assert_false(CardPacks.is_adding())
		gut.p("closed after %d frames: the pack %s" % [wait,
			"is in, whole" if FileAccess.file_exists(dest) else "was not put in"])
		if FileAccess.file_exists(dest):
			assert_eq(_bytes(dest), _bytes(_good), "whole, never half")
		assert_eq(_leftovers(), [], "no cut copy and no check copy left")
	await _wait_for_add()


## Pack 2 at [param path] with made-up STORED pictures; `damaged` changes
## one byte inside one picture's data afterwards, leaving the size, the
## table and the manifest exactly the good pack's.
func _build_pack_2(path: String, mode: String) -> void:
	var source := OS.get_environment("SHANDALAR_PACK_2")
	assert_true(FileAccess.file_exists(source), "the runner's metadata-only Pack 2")
	var names: Array = []
	for name in FallenEmpiresPack.names():
		for suffix in [".jpg", "_card.jpg"]:
			names.append(FallenEmpiresPack.PREFIX + "art/fem/" + FallenEmpiresPack.snake(name) + suffix)
			names.append("skin/cardart/" + FallenEmpiresPack.snake(name) + suffix)
	var root := ProjectSettings.globalize_path(SCRATCH)
	var names_file := root.path_join("names.json")
	var file := FileAccess.open(names_file, FileAccess.WRITE)
	file.store_string(JSON.stringify(names))
	file.close()
	var script := root.path_join("build.py")
	file = FileAccess.open(script, FileAccess.WRITE)
	file.store_string(PACK_2)
	file.close()
	var output := []
	var status := OS.execute("python3", ["-I", script, source, path, names_file,
		FallenEmpiresPack.PREFIX, mode], output, true)
	assert_eq(status, 0, "\n".join(PackedStringArray(output)))
	DirAccess.remove_absolute(names_file)
	DirAccess.remove_absolute(script)


const PACK_2 := """
import hashlib, json, sys, zipfile

source, out, names_file, prefix, mode = sys.argv[1:6]
CORE = ["catalog.json", "cards.json", "README.txt"]
names = json.load(open(names_file))
pictures = {name: ("picture of " + name).encode("utf-8") * 4 for name in names}

def sha(b):
    return hashlib.sha256(b).hexdigest()

def put(z, name, data):
    info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
    info.external_attr = 0o600 << 16
    z.writestr(info, data)

def art(entries):
    d = hashlib.sha256()
    for name, payload in sorted(entries.items()):
        d.update(name.encode("utf-8") + b"\\0" + sha(payload).encode("ascii") + b"\\n")
    return d.hexdigest()

with zipfile.ZipFile(source) as z:
    core = {n: z.read(prefix + n) for n in CORE}
    manifest = json.loads(z.read(prefix + "manifest.json"))
manifest["checksums"] = {"algorithm": "sha256", "metadata": {n: sha(core[n]) for n in CORE},
    "artwork": {"files": len(pictures), "sha256": art(pictures)}}
with zipfile.ZipFile(out, "w", zipfile.ZIP_STORED) as z:
    put(z, prefix + "manifest.json", json.dumps(manifest, indent=2))
    for n in CORE:
        put(z, prefix + n, core[n])
    for n in sorted(pictures):
        put(z, n, pictures[n])
if mode == "damaged":
    victim = sorted(pictures)[len(pictures) // 2]
    with zipfile.ZipFile(out) as z:
        info = z.getinfo(victim)
    with open(out, "r+b") as f:
        f.seek(info.header_offset + 26)
        lengths = f.read(4)
        start = info.header_offset + 30 + int.from_bytes(lengths[:2], "little") + int.from_bytes(lengths[2:], "little")
        f.seek(start + 5)
        b = f.read(1)
        f.seek(start + 5)
        f.write(bytes([b[0] ^ 0xFF]))
"""
