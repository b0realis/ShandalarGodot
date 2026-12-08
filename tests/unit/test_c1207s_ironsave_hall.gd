extends GutTest
## IRONMAN'S HALL REGISTER WRITTEN WITH ITS SAVE, OFF THE FRAME (smoothness
## campaign 2026-12-07, ironsave; smoothshell's note: the Hall rewritten on
## the drawing thread at each Ironman save, 5–14 ms with a full Hall). A save
## handed to the worker ([method AdventurePlayer.save_later]) writes the
## Hall's register there too, right after the save itself is written whole;
## the frame that hears it finished writes nothing of the Hall. Every reader
## and writer of the Hall waits for the worker first — the register a load
## refuses by, the Load list's marks, the Hall's pane, an import's guard, a
## One-life mark — and sees the newest count. Nothing else changes: the same
## bytes as a save written at once, the same order.

const SAVES := "user://adventure_tests_c1207s_ironsave_hall"
const HALL := "user://adventure_tests_c1207s_ironsave_hall.json"


func before_each() -> void:
	AdventurePlayer.saves_folder = SAVES
	HallOfFame.file = HALL
	AdventurePlayer.later_forced = 1


func after_each() -> void:
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = -1
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	DirAccess.remove_absolute(HALL)
	DirAccess.remove_absolute(HALL + HallOfFame.BACKUP_TAIL)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE


func _hero(ironman := true) -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Hall Keeper"
	setup.color = "blue"
	setup.difficulty = 3
	setup.walker = "female"
	setup.seed_text = "777"
	setup.ironman = ironman
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.ironman = ironman
	return player


## The Hall's register count of [param id] in the file as it is now — read
## without waiting for the worker.
func _hall_on_disk(id: String) -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(HALL))
	var register: Variant = (data as Dictionary).get("ironman", {}) if data is Dictionary else {}
	var row: Variant = (register as Dictionary).get(id, {}) if register is Dictionary else {}
	return int((row as Dictionary).get("count", 0)) if row is Dictionary else 0


func _count_at(path: String) -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var hero: Variant = (data as Dictionary).get("hero") if data is Dictionary else null
	return int((hero as Dictionary).get("save_count", -1)) if hero is Dictionary else -1


## The save at work done on its worker, not yet heard by the main thread.
func _worker_done() -> void:
	assert_true(AdventurePlayer.saves_pending(), "control: a save handed over")
	if not AdventurePlayer.saves_pending():
		return
	var job := AdventurePlayer._later[0]
	var waited := 0
	while (job.task == -1 or not WorkerThreadPool.is_task_completed(job.task)) and waited < 10000:
		OS.delay_msec(1)
		waited += 1


func test_the_register_is_written_on_the_worker_with_its_save() -> void:
	var player := _hero()
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	assert_eq(player.save(path), path)
	assert_eq(_hall_on_disk(player.adventure_id), player.save_count, "control: a save at once writes the Hall")
	player.save_later(path)
	_worker_done()
	assert_eq(_count_at(path), player.save_count, "control: the save written by the worker")
	assert_eq(_hall_on_disk(player.adventure_id), player.save_count,
		"the Hall's register written by the worker, right after the save")
	DirAccess.remove_absolute(HALL)
	AdventurePlayer.finish_saves()
	assert_false(FileAccess.file_exists(HALL), "nothing of the Hall written on the frame that hears it finished")


func test_saves_not_begun_are_written_whole_by_the_frame_that_waits() -> void:
	var player := _hero()
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	player.save(path)
	# The first at work, the two after it waiting their turn: written here,
	# their Hall too, without waiting for themselves.
	player.save_later(path)
	player.save_later(path)
	player.save_later(path)
	# A FAST WORKER MAY HAVE FINISHED THE FIRST ALREADY (CI run 48103502485,
	# 2026-12-08: the queue held 2, not 3): the pump then began the next one
	# as the third was handed over. What this test needs is a save still
	# waiting its turn, so hand over more until one is — read from the
	# queue, not assumed from the clock.
	var more := 0
	while (AdventurePlayer._later.is_empty() or AdventurePlayer._later.back().task != -1) \
			and more < 50:
		player.save_later(path)
		more += 1
	assert_gt(AdventurePlayer._later.size(), 1, "control: one at work and one waiting")
	assert_eq(AdventurePlayer._later.back().task, -1, "control: the last not begun")
	AdventurePlayer.finish_saves()
	assert_false(AdventurePlayer.saves_pending())
	assert_eq(_count_at(path), player.save_count, "the last save is the file")
	assert_eq(_count_at(AdventurePlayer.backup_path(path)), player.save_count - 1, "the one before it the .bak")
	assert_eq(_hall_on_disk(player.adventure_id), player.save_count, "the Hall at the last count")


func test_every_reader_of_the_register_sees_the_newest_count() -> void:
	var player := _hero()
	var id := player.adventure_id
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	player.save(path)
	player.save_later(path)
	assert_eq(HallOfFame.ironman_count(id), player.save_count, "a load's refusal, the Hall: the newest count")
	player.save_later(path)
	assert_eq(int((HallOfFame.ironman_marks().get(id, {}) as Dictionary).get("count", 0)), player.save_count,
		"the Load list's marks")
	player.save_later(path)
	AdventurePlayer.finish_saves()
	var copy := {"x.autosave.json": FileAccess.get_file_as_bytes(path)}
	player.save_later(path)
	assert_eq(Ironman.import_refusal(id, copy, player.name), Ironman.STALE % player.name,
		"an import of an older copy is refused while the newest save is still on the worker")
	player.save_later(path)
	assert_eq(Ironman.refusal(AdventurePlayer.load_from(path)), "", "the newest save opens")


func test_a_hall_write_on_the_frame_keeps_the_register_the_worker_wrote() -> void:
	var player := _hero()
	var id := player.adventure_id
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	player.save(path)
	player.save_later(path)
	assert_true(HallOfFame.mark_one_life(id, HallOfFame.BEGUN), "a One-life mark written meanwhile")
	player.save_later(path)
	var fallen := _hero()
	fallen.adventure_id = "Fallen-hero-00000001"
	assert_true(HallOfFame.mark_fallen(fallen, "left"))
	AdventurePlayer.finish_saves()
	assert_eq(HallOfFame.one_life_state(id), HallOfFame.BEGUN, "the One-life mark kept")
	assert_true(HallOfFame.fallen_id(fallen.adventure_id), "the fallen kept")
	assert_eq(HallOfFame.ironman_count(id), player.save_count, "and the register at the newest count")


func test_an_ironman_save_handed_over_is_the_bytes_a_save_at_once_writes() -> void:
	var player := _hero()
	player.duel_under_way = {"kind": IronmanDuels.MEETING, "slot": 2, "outcome": "1"}
	var at_once := player.save_path("slot01")
	var later := player.save_path("slot02")
	assert_eq(player.save(at_once), at_once)
	var stamp := player.saved
	var counted := player.save_count
	player.save_later(later)
	AdventurePlayer.finish_saves()
	var one := FileAccess.get_file_as_string(at_once).replace(stamp, "WHEN") \
			.replace("\"save_count\": %d" % counted, "\"save_count\": N")
	var two := FileAccess.get_file_as_string(later).replace(player.saved, "WHEN") \
			.replace("\"save_count\": %d" % player.save_count, "\"save_count\": N")
	assert_eq(two, one, "the same text, tabs and order")
	assert_eq(HallOfFame.ironman_count(player.adventure_id), player.save_count)


func test_a_plain_adventure_s_save_touches_no_hall() -> void:
	var player := _hero(false)
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	player.save_later(path)
	AdventurePlayer.finish_saves()
	assert_eq(_count_at(path), 0, "control: written, not counted")
	assert_false(FileAccess.file_exists(HALL), "no Hall written")


class WorldWithWorker extends Node:
	func autosave() -> String:
		return "at once"

	func autosave_later() -> void:
		pass


class WorldAtOnce extends Node:
	func autosave() -> String:
		return "at once"


func test_ironman_s_moments_go_to_the_world_s_worker() -> void:
	var with_worker := WorldWithWorker.new()
	var at_once := WorldAtOnce.new()
	assert_eq(IronmanDuels.save_of(with_worker).get_method(), &"autosave_later",
		"the world's own worker (WorldScreen.autosave_later): no whole save on the drawing thread")
	assert_eq(IronmanDuels.save_of(at_once).get_method(), &"autosave", "a holder with no worker saves at once")
	assert_false(IronmanDuels.save_of(null).is_valid(), "none without a world")
	var bare := Node.new()
	assert_false(IronmanDuels.save_of(bare).is_valid(), "nor without a save")
	bare.free()
	with_worker.free()
	at_once.free()
