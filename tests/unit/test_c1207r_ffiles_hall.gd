extends GutTest
## THE HALL OF FAME KEEPS A .bak (robustness campaign of 2026-12-07, R7).
## Since Ironman the Hall is rewritten at every Ironman save (its register
## takes each save's count): hundreds of rewrites a campaign, where it used
## to be written at a win. A rewrite is only as whole as the platform's
## rename — where a rename will not go over a file the old one is taken
## away first — and a move that failed then, a crash in that moment, or a
## power cut that left the new file empty or zeroed lost every won
## adventure's line, the Fallen, the One-life marks and Ironman's register
## (every older copy then opened again). Now each rewrite first copies the
## Hall as it was, when it reads as a Hall, to `hall_of_fame.json.bak`, as
## the saves keep theirs; a Hall missing, empty or unreadable is read from
## its `.bak`; an unreadable one is still set aside as `.bad` at the next
## write, and the `.bak` is never written over by it. The tests' own file —
## never the player's.

const FOLDER := "user://c1207r_ffiles_hall"
const AT := FOLDER + "/hall_of_fame.json"
const BAK := AT + ".bak"


func before_each() -> void:
	HallOfFame.file = AT
	_clear()
	DirAccess.make_dir_recursive_absolute(FOLDER)


func after_each() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)
	HallOfFame.file = HallOfFame.FILE


func _clear() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


## A hero who has won, as [FinalBattle.settle] leaves them.
func _won(id: String, score: int) -> AdventurePlayer:
	var player := AdventurePlayer.new()
	player.adventure_id = id
	player.name = "Hero " + id
	player.portrait = "keleena"
	player.color = "blue"
	player.difficulty = 1
	player.world_seed_text = "2468"
	player.ended = AdventurePlayer.ENDED_WON
	player.final = {"result": "won", "score": score, "days": 30, "wins": 42, "date": "2026-12-07T20:00:00Z",
		"attempts": 1}
	return player


## An Ironman hero who fell.
func _fell(id: String) -> AdventurePlayer:
	var player := _won(id, 0)
	player.ended = ""
	player.final = {}
	player.save_count = 9
	return player


## A Hall of every kind: two lines, a fallen hero, a One-life mark and an
## Ironman count — written in four writes, so the `.bak` holds the third.
func _full_hall() -> void:
	assert_eq(HallOfFame.add(_won("a", 500)), 1)
	assert_eq(HallOfFame.add(_won("b", 700)), 1)
	assert_true(HallOfFame.mark_fallen(_fell("f"), "no ante"))
	assert_true(HallOfFame.mark_one_life("o", HallOfFame.BEGUN))
	assert_true(HallOfFame.set_ironman_count("i", 4))


static func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


static func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


static func _names(entries: Array) -> Array:
	var out := []
	for entry: Dictionary in entries:
		out.append(String(entry["name"]))
	return out


# -------------------------------------------------------------- written --

func test_each_rewrite_keeps_the_hall_before_it_as_its_bak() -> void:
	assert_eq(HallOfFame.add(_won("a", 500)), 1)
	assert_false(FileAccess.file_exists(BAK), "the first Hall: nothing before it to keep")
	var first := _bytes(AT)
	assert_eq(HallOfFame.add(_won("b", 700)), 1)
	assert_true(_bytes(BAK) == first, "the Hall before the win kept whole")
	var second := _bytes(AT)
	assert_true(HallOfFame.mark_one_life("o", HallOfFame.BEGUN))
	assert_true(_bytes(BAK) == second, "a One-life mark's write keeps it too")
	var third := _bytes(AT)
	# The save's worker writes the register without waiting (Ironman.written).
	assert_true(HallOfFame.set_ironman_count("i", 3, "", false))
	assert_true(_bytes(BAK) == third, "the register's write on the worker keeps it too")
	var fourth := _bytes(AT)
	assert_true(HallOfFame.mark_fallen(_fell("f"), "no ante"))
	assert_true(_bytes(BAK) == fourth, "a fall's write keeps it too")
	assert_true(HallOfFame.set_ironman_count("i", 3), "the same count: nothing to write")
	assert_false(_bytes(BAK) == _bytes(AT), "and nothing rewritten")


# ----------------------------------------------------------------- read --

func test_a_hall_gone_is_read_from_its_bak() -> void:
	_full_hall()
	var kept := _bytes(BAK)
	DirAccess.remove_absolute(AT)
	assert_eq(_names(HallOfFame.entries()), ["Hero b", "Hero a"], "the lines")
	assert_eq(_names(HallOfFame.fallen()), ["Hero f"], "the Fallen")
	assert_eq(HallOfFame.one_life_state("o"), HallOfFame.BEGUN, "the One-life marks")
	assert_true(HallOfFame.fallen_id("f"), "the register's fall")
	assert_eq(HallOfFame.ironman_count("i"), 0, "the register one write behind: the newest save still opens")
	assert_false(HallOfFame.damaged())
	assert_true(HallOfFame.set_ironman_count("i", 5))
	assert_eq(HallOfFame.ironman_count("i"), 5, "written again: the Hall stands")
	assert_true(FileAccess.file_exists(AT))
	assert_true(_bytes(BAK) == kept, "no Hall to keep when there was none: the .bak as it was")
	assert_eq(_names(HallOfFame.entries()), ["Hero b", "Hero a"], "and nothing lost")


func test_a_hall_left_empty_is_read_from_its_bak() -> void:
	_full_hall()
	_write(AT, PackedByteArray())
	assert_eq(_names(HallOfFame.entries()), ["Hero b", "Hero a"])
	assert_eq(_names(HallOfFame.fallen()), ["Hero f"])
	# A power cut can leave the file its length in zeroes, too.
	var zeroes := PackedByteArray()
	zeroes.resize(4096)
	_write(AT, zeroes)
	assert_eq(_names(HallOfFame.entries()), ["Hero b", "Hero a"], "zeroes: read from the .bak")
	assert_true(HallOfFame.damaged(), "and the file said to be damaged, to be set aside")


func test_a_damaged_hall_is_read_from_its_bak_and_set_aside_at_the_next_write() -> void:
	_full_hall()
	var kept := _bytes(BAK)
	_write(AT, "{ this is no hall".to_utf8_buffer())
	assert_eq(_names(HallOfFame.entries()), ["Hero b", "Hero a"], "the lines from the .bak")
	assert_true(HallOfFame.damaged(), "the file itself is still damaged")
	assert_eq(HallOfFame.add(_won("c", 600)), 2, "a win among the .bak's lines")
	assert_eq(FileAccess.get_file_as_string(AT + ".bad"), "{ this is no hall", "the damaged file set aside")
	assert_true(_bytes(BAK) == kept, "and never kept as the .bak")
	assert_eq(_names(HallOfFame.entries()), ["Hero b", "Hero c", "Hero a"])
	assert_eq(_names(HallOfFame.fallen()), ["Hero f"], "the Fallen carried over")
	assert_eq(HallOfFame.one_life_state("o"), HallOfFame.BEGUN, "the One-life marks too")
	assert_false(HallOfFame.damaged())


func test_a_newer_halls_file_is_never_kept_as_the_bak() -> void:
	_full_hall()
	var kept := _bytes(BAK)
	var newer := JSON.stringify({"format": HallOfFame.FORMAT, "version": HallOfFame.FORMAT_VERSION + 1,
		"entries": []}).to_utf8_buffer()
	_write(AT, newer)
	assert_true(HallOfFame.damaged())
	assert_true(HallOfFame.set_ironman_count("i", 9))
	assert_true(_bytes(BAK) == kept, "a file this game cannot read is not its .bak")
	assert_true(_bytes(AT + ".bad") == newer, "it is set aside, as ever")


func test_with_no_good_bak_nothing_changes() -> void:
	_write(AT, "{ this is no hall".to_utf8_buffer())
	assert_eq(HallOfFame.entries(), [] as Array[Dictionary], "no .bak: nothing read, as before")
	assert_true(HallOfFame.damaged())
	_write(BAK, "{ nor this".to_utf8_buffer())
	assert_eq(HallOfFame.entries(), [] as Array[Dictionary], "a .bak that cannot be read: nothing read")
	assert_true(HallOfFame.damaged())
	DirAccess.remove_absolute(AT)
	assert_eq(HallOfFame.entries(), [] as Array[Dictionary], "a .bak alone that cannot be read: an empty Hall")
	assert_false(HallOfFame.damaged(), "and no Hall file: nothing damaged")
