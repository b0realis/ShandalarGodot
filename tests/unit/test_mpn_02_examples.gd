extends GutTest
## THE EXAMPLES, ALL OF THEM (the MPN bug pass, 2026-12-04): every record in
## docs/mpn-examples/ opens, by its own version (the MPN/0.1 ones as 0.1, the
## MPN/0.2 game as 0.2); each one with a .txt beside it renders to that text
## byte for byte; and every record in docs/mpn-examples/invalid/ is refused,
## as another implementation's reader must refuse it. The same folder is the
## MPN repository's mpn-examples/.

const FOLDER := "res://docs/mpn-examples/"


func _records(folder: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".mpn"):
			out.append(name)
	return out


func test_every_example_opens_by_its_own_version() -> void:
	var versions := {}
	for name in _records(FOLDER):
		var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes(FOLDER + name))
		assert_eq(String(parsed.error), "", name)
		versions[String(parsed.version)] = true
	assert_true(versions.has("MPN/0.1"), "the 0.1 examples are kept")
	assert_true(versions.has(MpnCodec.VERSION), "and a game recorded as %s is there" % MpnCodec.VERSION)


func test_every_example_with_a_move_list_renders_to_it_byte_for_byte() -> void:
	var compared := 0
	for name in _records(FOLDER):
		var expected_path := FOLDER + name.get_basename() + ".txt"
		if not FileAccess.file_exists(expected_path):
			continue
		var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes(FOLDER + name))
		assert_eq(MpnMoveList.text(parsed), FileAccess.get_file_as_string(expected_path), name)
		compared += 1
	assert_gte(compared, 3, "the two 0.1 pairs and the 0.2 one")


func test_the_0_2_example_shows_what_0_2_writes() -> void:
	var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes(FOLDER + "goblins-and-treefolk.mpn"))
	assert_eq(parsed.version, "MPN/0.2")
	for key in ["X.ShandalarGodot.Mulligan", "X.ShandalarGodot.StartingLife", "X.ShandalarGodot.Ante"]:
		assert_true(parsed.headers.has(key), key)
	assert_true(parsed.headers.RulesOptions.pool_empties_on_attack, "mana burn's preset, with its phase timing")
	var removed := {}
	var with_x := 0
	for record in parsed.records:
		if record.kind == "state":
			for id in record.data.get("removed", []):
				removed[id] = true
			for item in record.data.get("stack", []):
				if item.has("x"):
					with_x += 1
				assert_false(item.has("mode"), "no modal spell in this game")
		if record.kind in ["leave", "die"] and record.data.has("object"):
			assert_true(removed.has(record.data.object), "%s names the handle the card had in play" % record.kind)
	assert_gt(with_x, 0, "the Disintegrates carry their X; nothing else does")


func test_every_invalid_example_is_refused() -> void:
	var names := _records(FOLDER + "invalid/")
	assert_gte(names.size(), 7)
	for name in names:
		var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes(FOLDER + "invalid/" + name))
		assert_ne(String(parsed.error), "", name + " is refused")
	var newer := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes(FOLDER + "invalid/unknown-version.mpn"))
	assert_string_contains(String(newer.error), "MPN/9.9", "an unknown version is named")
