extends GutTest
## THE PLUGINS READ ASIDE, ROBUST (robustness campaign of 2026-12-07).
##
##   * R5: a plugin changed in the second it was read aside was taken as
##     unchanged — the stamp, whole seconds, was taken AFTER the reading, so
##     a change between the two, or within the same second, left it as it
##     was, and the registry held the old content until the next rescan.
##     [method AdventurePlugins.stamp] now carries each file's size, and the
##     worker takes it BEFORE it reads.
##   * T3: the save worker reaches the plugin registry (a save's lands are
##     checked against it), and with nothing scanned yet in the process it
##     ran the whole scan there, touching the scene tree off the main
##     thread. [method AdventurePlugins._ensure] now returns at once off the
##     main thread: a worker never scans.

const ZIPS := preload("res://tests/support/plugin_zips.gd")
const ROOT := "user://c1207r_ffiles_plugins"
const SAVES := "user://c1207r_ffiles_plugins_saves"
const HALL := "user://c1207r_ffiles_plugins_hall.json"


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	AdventurePlugins.folders_override = [ROOT] as Array[String]
	AdventurePlugins.aside_forced = 1


func after_each() -> void:
	Engine.print_error_messages = true
	AdventurePlugins.aside_forced = -1
	AdventurePlugins.settle_aside()
	AdventurePlayer.finish_saves()
	AdventurePlayer.later_forced = -1
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	ZIPS.remove(SAVES)
	for name in [HALL, HALL + ".bak"]:
		if FileAccess.file_exists(name):
			DirAccess.remove_absolute(name)
	ZIPS.remove(ROOT)
	AdventurePlugins.folders_override = [] as Array[String]
	AdventurePlugins.content_reader = Callable()
	AdventurePlugins.scan()


static func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## Just after a second turns, so what follows lies within one second.
static func _turn_of_a_second() -> void:
	var start := int(Time.get_unix_time_from_system())
	while int(Time.get_unix_time_from_system()) == start:
		OS.delay_msec(2)


## The registry's row for the plugin at [param path] (its name), "" none.
static func _name_at(path: String) -> String:
	for row in AdventurePlugins.all():
		if String(row["path"]) == path:
			return String(row["name"])
	return ""


# ------------------------------------------------------------------- R5 --

func test_the_stamp_moves_with_a_change_in_the_same_second() -> void:
	var folder := ROOT.path_join("stamped")
	DirAccess.make_dir_recursive_absolute(folder)
	var manifest := folder.path_join("plugin.json")
	for attempt in 5:
		_turn_of_a_second()
		_put(manifest, "{\"name\": \"First words\"}")
		var one := AdventurePlugins.stamp(folder, "folder", ["plugin.json"])
		var time := FileAccess.get_modified_time(manifest)
		_put(manifest, "{\"name\": \"Second words, changed\"}")
		if FileAccess.get_modified_time(manifest) != time:
			continue
		assert_ne(AdventurePlugins.stamp(folder, "folder", ["plugin.json"]), one, "the size moved it")
		var zip := ROOT.path_join("stamped.zip")
		_put(zip, "one")
		var zipped := AdventurePlugins.stamp(zip, "zip", [])
		_put(zip, "three")
		if FileAccess.get_modified_time(zip) == FileAccess.get_modified_time(manifest):
			assert_ne(AdventurePlugins.stamp(zip, "zip", []), zipped, "a zip's too")
		return
	fail_test("no attempt kept within one second")


func test_a_plugin_changed_in_the_second_it_was_read_is_read_again() -> void:
	var folder := ROOT.path_join("same_second")
	DirAccess.make_dir_recursive_absolute(folder)
	var manifest := folder.path_join("plugin.json")
	for attempt in 5:
		AdventurePlugins.settle_aside()
		AdventurePlugins._scanned = false
		_turn_of_a_second()
		_put(manifest, "{\"name\": \"Read aside\"}")
		AdventurePlugins.read_aside()
		assert_true(AdventurePlugins.aside_pending(), "control: read aside")
		var job: AdventurePlugins.ScanJob = AdventurePlugins._aside
		var waited := 0
		while not WorkerThreadPool.is_task_completed(job.task) and waited < 5000:
			OS.delay_msec(1)
			waited += 1
		var time := FileAccess.get_modified_time(manifest)
		_put(manifest, "{\"name\": \"Changed after the reading\"}")
		if FileAccess.get_modified_time(manifest) != time:
			continue
		assert_eq(_name_at(folder), "Changed after the reading", "the first use found the change and read again")
		return
	fail_test("no attempt kept within one second")


func test_a_plugin_left_alone_is_not_read_again() -> void:
	var folder := ROOT.path_join("alone")
	DirAccess.make_dir_recursive_absolute(folder)
	_put(folder.path_join("plugin.json"), "{\"name\": \"Left alone\"}")
	ZIPS.zip_folder(ZIPS.FIXTURE, ROOT.path_join("isle.zip"), "Top")
	AdventurePlugins.settle_aside()
	AdventurePlugins._scanned = false
	AdventurePlugins.read_aside()
	var job: AdventurePlugins.ScanJob = AdventurePlugins._aside
	var waited := 0
	while not WorkerThreadPool.is_task_completed(job.task) and waited < 5000:
		OS.delay_msec(1)
		waited += 1
	var revision := AdventurePlugins.revision
	assert_eq(_name_at(folder), "Left alone")
	assert_eq(AdventurePlugins.revision, revision + 1, "filed once, and no scan of its own")


# ------------------------------------------------------------------- T3 --

func test_a_worker_never_scans_the_plugins() -> void:
	AdventurePlugins.settle_aside()
	AdventurePlugins._scanned = false
	var revision := AdventurePlugins.revision
	var seen: Array = []
	var task := WorkerThreadPool.add_task(func() -> void:
		seen.append(AdventurePlugins.valid("tiny_isle"))
		seen.append(AdventurePlugins.kind("tiny_isle"))
		seen.append(AdventurePlugins.ids().size()))
	WorkerThreadPool.wait_for_task_completion(task)
	assert_false(AdventurePlugins._scanned, "nothing scanned on the worker")
	assert_eq(AdventurePlugins.revision, revision)
	assert_eq(seen.slice(0, 2), [false, ""], "the registry read as it stands")
	AdventurePlugins.all()
	assert_true(AdventurePlugins._scanned, "the main thread's first use scans, as ever")


## The save at the head of the queue done on its worker (not yet heard).
static func _worker_done() -> void:
	var job := AdventurePlayer._later[0]
	var waited := 0
	while (job.task == -1 or not WorkerThreadPool.is_task_completed(job.task)) and waited < 10000:
		OS.delay_msec(1)
		waited += 1


func test_a_save_on_the_worker_before_any_scan_scans_nothing() -> void:
	AdventurePlugins.aside_forced = 0
	AdventurePlayer.saves_folder = SAVES
	HallOfFame.file = HALL
	AdventurePlayer.later_forced = 1
	var setup := AdventureSetup.new()
	setup.player_name = "Unscanned"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "4711"
	setup.ironman = true
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.ironman = true
	AdventurePlugins.settle_aside()
	AdventurePlugins._scanned = false
	var revision := AdventurePlugins.revision
	var path := player.save_path(AdventurePlayer.AUTOSAVE)
	# Two saves asked in one frame: the second finds on disk a file its
	# snapshot does not know, and reads it on the worker (the save's lands
	# checked against the plugins) before keeping it as the .bak.
	player.gold = 100
	player.save_later(path)
	player.gold = 101
	player.save_later(path)
	_worker_done()
	await get_tree().process_frame
	assert_eq(AdventurePlayer._later.size(), 1, "control: the first heard, the second handed to the worker")
	_worker_done()
	assert_false(AdventurePlugins._scanned, "the worker scanned nothing")
	assert_eq(AdventurePlugins.revision, revision)
	AdventurePlayer.finish_saves()
	var bak: Variant = JSON.parse_string(FileAccess.get_file_as_string(AdventurePlayer.backup_path(path)))
	assert_eq(int((bak as Dictionary)["carried"]["gold"]) if bak is Dictionary else -1, 100,
		"the save before kept as the .bak, as ever")
	var on_disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_eq(int((on_disk as Dictionary)["carried"]["gold"]) if on_disk is Dictionary else -1, 101,
		"the last asked is on disk")
