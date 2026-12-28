extends GutTest
## GitHub issue #32, point 12 (the owner's pick A, 2026-12-28): "Where to get
## the adventure plugins? The guide says these come with other platforms but
## seems not android." The plugins window's Add plugin... takes one plugin's
## zip, or the release page's one zip with all of them, checks each and puts
## it into the plugins folder ([PluginInstall]).

const ZIPS := preload("res://tests/support/plugin_zips.gd")
const ROOT := "user://issue_32_add_plugin"
const INTO := ROOT + "/plugins"
const FROM := ROOT + "/downloads"

var window: PluginsWindow
var setup: AdventureSetup
var _changed := 0


func before_each() -> void:
	_changed = 0
	for folder in [INTO, FROM]: DirAccess.make_dir_recursive_absolute(folder)
	AdventurePlugins.folders_override = [INTO] as Array[String]
	AdventurePlugins.content_reader = func(manifest: Dictionary, files: Dictionary) -> Dictionary:
		return ZIPS.reader(manifest, files)
	AdventurePlugins.scan()


func after_each() -> void:
	ZIPS.remove(ROOT)
	AdventurePlugins.folders_override = [] as Array[String]
	AdventurePlugins.content_reader = Callable()
	AdventurePlugins.scan()


func _open() -> void:
	setup = AdventureSetup.new()
	window = PluginsWindow.new()
	window.setup = setup
	window.installed = CardPacks.available_ids()
	window.changed.connect(func() -> void: _changed += 1)
	add_child_autofree(window)
	window.open()
	await wait_process_frames(2)


## The fixture zipped as plugin [param id] at [param path].
func _zip(path: String, id := "tiny_isle", changes := {}, top := "") -> void:
	var manifest := {"id": id, "name": id.capitalize()}
	manifest.merge(changes, true)
	ZIPS.zip_folder(ZIPS.FIXTURE, path, id if top == "" else top,
		{(id if top == "" else top) + "/plugin.json": ZIPS.manifest_bytes(manifest)}, ["plugin.json"])


## A zip at [param path] holding [param names] of the downloads folder under
## expanded_adventure/, as the release page's does, and a README and a page.
func _bundle(path: String, names: Array, extra: Array = []) -> void:
	var entries: Array = []
	for name in names:
		entries.append({"name": "expanded_adventure/%s" % name, "bytes": FileAccess.get_file_as_bytes(FROM.path_join(name))})
	entries.append({"name": "expanded_adventure/README.txt", "bytes": "Read me".to_utf8_buffer()})
	entries.append({"name": "expanded_adventure/GUIDE/index.html", "bytes": "<html>".to_utf8_buffer()})
	entries.append_array(extra)
	ZIPS.write(path, entries)


func _add(path: String) -> String:
	await window.add_plugin(path, INTO)
	return window._message.text


func _files() -> Array:
	return Array(DirAccess.get_files_at(INTO))


func test_one_plugin_is_added_listed_and_not_ticked() -> void:
	await _open()
	assert_eq(window._order, [] as Array[String])
	_zip(FROM + "/tiny (1).zip")
	assert_eq(await _add(FROM + "/tiny (1).zip"), "Added: Tiny Isle. Tick it to play with it.")
	assert_eq(_files(), ["tiny_isle.zip"], "under its own name, not the browser's")
	assert_eq(window._order, ["tiny_isle"] as Array[String], "a row of its own at once")
	assert_eq(setup.adventures, [] as Array[String], "adding ticks nothing")
	assert_eq(_changed, 1, "the Embark's button counts again")
	assert_eq(DirAccess.get_files_at(PluginInstall.INCOMING).size(), 0, "nothing left behind")


func test_the_release_pages_bundle_adds_every_plugin_in_it() -> void:
	await _open()
	for id in ["one_isle", "two_isle", "three_isle"]: _zip(FROM.path_join(id + ".zip"), id)
	_bundle(FROM + "/all.zip", ["one_isle.zip", "two_isle.zip", "three_isle.zip"])
	assert_eq(await _add(FROM + "/all.zip"),
		"Added 3 plugins: One Isle, Two Isle and Three Isle. Tick the ones this campaign takes.")
	assert_eq(_files(), ["one_isle.zip", "three_isle.zip", "two_isle.zip"])
	assert_eq(DirAccess.get_directories_at(PluginInstall.INCOMING).size(), 0)


func test_a_newer_copy_takes_the_older_ones_place() -> void:
	_zip(INTO + "/my own name.zip", "tiny_isle", {"version": "0.1.0"})
	AdventurePlugins.scan()
	await _open()
	setup.adventures.append("tiny_isle")
	_zip(FROM + "/tiny.zip", "tiny_isle", {"version": "0.2.0"})
	await _add(FROM + "/tiny.zip")
	assert_eq(_files(), ["my own name.zip"], "over the file that held it")
	assert_eq(String(AdventurePlugins.row("tiny_isle")["version"]), "0.2.0")
	assert_eq(setup.adventures, ["tiny_isle"] as Array[String], "still ticked")


func test_another_plugins_file_is_never_written_over() -> void:
	_zip(INTO + "/isle.zip", "first_isle")
	await _open()
	_zip(FROM + "/isle.zip", "second_isle", {}, "isle")
	await _add(FROM + "/isle.zip")
	assert_eq(_files(), ["isle.zip", "second_isle.zip"])


func test_a_plugin_that_fails_the_checks_replaces_nothing() -> void:
	_zip(INTO + "/tiny_isle.zip")
	AdventurePlugins.scan()
	var before := FileAccess.get_file_as_bytes(INTO + "/tiny_isle.zip")
	await _open()
	_zip(FROM + "/tiny.zip", "tiny_isle", {"speed": 3})
	var said := await _add(FROM + "/tiny.zip")
	assert_true(said.begins_with("It was not added: "), said)
	assert_eq(FileAccess.get_file_as_bytes(INTO + "/tiny_isle.zip"), before)
	assert_eq(_changed, 0)


func test_a_bundle_adds_the_good_and_names_the_bad() -> void:
	await _open()
	_zip(FROM + "/good.zip", "good_isle")
	_zip(FROM + "/bad.zip", "bad_isle", {"speed": 3})
	_bundle(FROM + "/all.zip", ["good.zip", "bad.zip"])
	var said := await _add(FROM + "/all.zip")
	assert_string_contains(said, "Added: Good Isle.")
	assert_string_contains(said, "Bad Isle was not added: ")
	assert_eq(_files(), ["good_isle.zip"])


func test_a_file_that_holds_no_plugin_says_so() -> void:
	await _open()
	ZIPS.write(FROM + "/photos.zip", [{"name": "holiday/one.txt", "bytes": "x".to_utf8_buffer()}])
	assert_eq(await _add(FROM + "/photos.zip"), "Nothing was added: photos.zip holds no adventure plugin.")
	var text := FileAccess.open(FROM + "/letter.zip", FileAccess.WRITE)
	text.store_string("This is a letter and nothing else, long enough to be looked at.")
	text.close()
	assert_string_contains(await _add(FROM + "/letter.zip"), "Nothing was added: letter.zip is not a whole zip")
	assert_eq(await _add(FROM + "/gone.zip"), "Nothing was added: gone.zip could not be read.")
	assert_eq(_files(), [])


## A phone's file box hands over an address with the path in code.
func test_an_android_address_is_shown_by_its_files_name() -> void:
	assert_eq(PluginInstall.shown_name("content://com.android.externalstorage.documents/document/primary%3ADownload%2FMy%20plugins.zip"), "My plugins.zip")
	assert_eq(PluginInstall.shown_name("content://com.android.providers.downloads.documents/document/msf%3A1234"), "That file")
	assert_eq(PluginInstall.shown_name("/home/me/100%25.zip"), "100%25.zip", "a path is no address")


## Paths that climb out of a bundle's folder are left out, and what is taken
## out lands under names of the game's own making.
func test_a_bundle_writes_only_where_it_should() -> void:
	await _open()
	_zip(FROM + "/good.zip", "good_isle")
	var bytes := FileAccess.get_file_as_bytes(FROM + "/good.zip")
	ZIPS.write(FROM + "/evil.zip", [{"name": "../../outside.zip", "bytes": bytes}])
	assert_eq(await _add(FROM + "/evil.zip"), "Nothing was added: evil.zip holds no adventure plugin.")
	assert_false(FileAccess.file_exists(ROOT + "/outside.zip"))
	assert_false(FileAccess.file_exists("user://outside.zip"))


func test_the_button_stands_in_the_row_and_in_the_ring() -> void:
	await _open()
	assert_eq(window.add_button.text, "Add plugin...")
	assert_false(window.add_button.disabled)
	var asked := [0]
	window.file_picker = func() -> void: asked[0] += 1
	window.add_button.pressed.emit()
	assert_eq(asked[0], 1)
	assert_eq(window.rescan_button.get_node(window.rescan_button.focus_neighbor_right), window.add_button)
	assert_eq(window.open_button.get_node(window.open_button.focus_neighbor_left), window.add_button)
	var pane := window._pane.get_global_rect()
	for button: Button in [window.rescan_button, window.add_button, window.open_button, window.ok_button]:
		assert_true(pane.encloses(button.get_global_rect()), button.text)
