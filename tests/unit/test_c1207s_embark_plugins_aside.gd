extends GutTest
## THE ADVENTURE PLUGINS READ AS THE TITLE COMES UP (the smoothness campaign
## of 2026-12-07, F7): the first Shandalar click of a session stood ~150 ms,
## 86 of them the first [method AdventurePlugins.all] reading, hashing and
## checking every plugin on the thread that draws. The title's warm-ups
## ([method ScreenWarmup.request], the Embark among them) now have the
## plugins read and hashed on a worker; the checks are made in a frame once
## the reading and the card pool are done; the first use scans nothing — or,
## when a plugin was added, changed or taken away since, scans as it always
## did — and a use that comes before the reading is done waits for it rather
## than reading twice. The rows are those a scan of its own gives.

const ZIPS := preload("res://tests/support/plugin_zips.gd")
const FIXTURE := ZIPS.FIXTURE
const ROOT := "user://plugin_aside_tests"
const FIRST := "user://plugin_aside_tests/first"
const SECOND := "user://plugin_aside_tests/second"
const EMBARK := "res://game/adventure/embark_screen.tscn"


func before_each() -> void:
	CardRegistry.ensure_loaded()
	DirAccess.make_dir_recursive_absolute(FIRST)
	DirAccess.make_dir_recursive_absolute(SECOND)
	AdventurePlugins.folders_override = [FIRST, SECOND] as Array[String]
	AdventurePlugins.content_reader = func(manifest: Dictionary, files: Dictionary) -> Dictionary:
		return ZIPS.reader(manifest, files)
	AdventurePlugins.aside_forced = 1


func after_each() -> void:
	AdventurePlugins.aside_forced = -1
	AdventurePlugins.settle_aside()
	# The Embark's own warm-up taken (a threaded load never taken is a leak).
	ScreenWarmup.settle()
	ZIPS.remove(ROOT)
	AdventurePlugins.folders_override = [] as Array[String]
	AdventurePlugins.content_reader = Callable()
	AdventurePlugins.scan()


## The plugins as a test's fixture: a folder, a zip and a zip refused.
func _plugins() -> void:
	ZIPS.copy_fixture(FIRST.path_join("tiny_isle"), {})
	ZIPS.zip_folder(FIXTURE, SECOND.path_join("tiny_isle_zip.zip"), "Top")
	ZIPS.zip_folder(FIXTURE, SECOND.path_join("broken.zip"), "Top", {}, ["plugin.json"])


## As a session starts: nothing scanned yet.
func _fresh() -> void:
	AdventurePlugins.settle_aside()
	AdventurePlugins._scanned = false


## Frames until the reading aside is filed (at most a few hundred).
func _filed() -> void:
	for i in 600:
		if not AdventurePlugins.aside_pending():
			return
		await get_tree().process_frame


## The rows a scan of its own gives now.
func _scanned_rows() -> Array[Dictionary]:
	AdventurePlugins.scan()
	return AdventurePlugins.all()


func test_the_title_reads_them_aside_and_the_first_use_scans_nothing() -> void:
	_plugins()
	_fresh()
	ScreenWarmup.request([EMBARK] as Array[String])
	assert_true(AdventurePlugins.aside_pending(), "the Embark's warm-up reads the plugins aside")
	await _filed()
	var revision := AdventurePlugins.revision
	var rows := AdventurePlugins.all()
	assert_eq(AdventurePlugins.revision, revision, "the first use scanned nothing")
	assert_eq(rows.size(), 2, "the folder, the zip shadowed by it, and the broken zip")
	assert_eq(rows, _scanned_rows(), "the rows a scan of its own gives")
	assert_true(AdventurePlugins.valid("tiny_isle"))


func test_a_use_before_the_reading_is_done_waits_for_it_and_reads_once() -> void:
	_plugins()
	_fresh()
	var revision := AdventurePlugins.revision
	ScreenWarmup.request([EMBARK] as Array[String])
	var rows := AdventurePlugins.all()
	assert_eq(AdventurePlugins.revision, revision + 1, "one scan")
	assert_false(AdventurePlugins.aside_pending())
	for i in 5:
		await get_tree().process_frame
	assert_eq(AdventurePlugins.revision, revision + 1, "and no second")
	assert_eq(rows, _scanned_rows())


func test_a_use_while_it_is_being_filed_files_the_rest_at_once() -> void:
	_plugins()
	_fresh()
	var revision := AdventurePlugins.revision
	ScreenWarmup.request([EMBARK] as Array[String])
	AdventurePlugins._unhook_aside()
	for i in 600:
		if WorkerThreadPool.is_task_completed(AdventurePlugins._aside.task):
			break
		await get_tree().process_frame
	# The filing begun and one plugin filed, as a frame's share leaves it.
	AdventurePlugins._begin_filing()
	AdventurePlugins._file_some(0)
	assert_true(AdventurePlugins.aside_pending(), "one of three filed")
	var rows := AdventurePlugins.all()
	assert_false(AdventurePlugins.aside_pending())
	assert_eq(AdventurePlugins.revision, revision + 1, "one scan's worth")
	assert_eq(rows, _scanned_rows())


func test_a_plugin_added_after_the_reading_is_found_at_the_first_use() -> void:
	ZIPS.copy_fixture(FIRST.path_join("tiny_isle"), {})
	_fresh()
	ScreenWarmup.request([EMBARK] as Array[String])
	await _filed()
	ZIPS.zip_folder(FIXTURE, SECOND.path_join("late.zip"), "Top")
	var rows := AdventurePlugins.all()
	assert_eq(rows.size(), 1)
	assert_eq((rows[0]["shadowed"] as Array).size(), 1, "the zip added since: found, shadowed by the folder")
	assert_eq(rows, _scanned_rows())


func test_another_folder_since_the_reading_is_scanned_afresh() -> void:
	_plugins()
	_fresh()
	ScreenWarmup.request([EMBARK] as Array[String])
	await _filed()
	AdventurePlugins.folders_override = [SECOND] as Array[String]
	var rows := AdventurePlugins.all()
	assert_eq(rows.size(), 2, "the second folder alone: its zip and the broken one")
	assert_eq(rows, _scanned_rows())


func test_a_rescan_reads_afresh_while_the_reading_is_out() -> void:
	_plugins()
	_fresh()
	ScreenWarmup.request([EMBARK] as Array[String])
	AdventurePlugins.scan()
	assert_false(AdventurePlugins.aside_pending(), "the reading let go")
	var revision := AdventurePlugins.revision
	for i in 5:
		await get_tree().process_frame
	assert_eq(AdventurePlugins.revision, revision, "nothing filed after the rescan")


func test_nothing_is_read_aside_where_no_worker_may_run() -> void:
	_plugins()
	_fresh()
	AdventurePlugins.aside_forced = 0
	ScreenWarmup.request([EMBARK] as Array[String])
	assert_false(AdventurePlugins.aside_pending())
	var revision := AdventurePlugins.revision
	AdventurePlugins.all()
	assert_eq(AdventurePlugins.revision, revision + 1, "scanned on first use, as before")
