extends GutTest
## THE INKWELLS, THE REVEAL AND THE BOOSTER (bug and smoothness campaigns
## 2026-12-22): a tap is one press, the wheel is none, an untouched mix
## follows the ink, the booster's cards are made one a frame and the rare's
## flood is compiled before it is wanted.

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null
var _upright_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_upright_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	UprightMode.set_mode(UprightMode.OFF)
	_folder = "user://c1222d_ink_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	PlayerProfiles.set_active(_alice)


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	if _upright_was == null: Settings.clear_value(UprightMode.KEY)
	else: Settings.set_value(UprightMode.KEY, _upright_was)
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	_erase(_folder)


func _erase(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder): _erase(folder.path_join(sub))
	for each in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(each))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _open(count := 15) -> Array:
	var names := CardRegistry.all_names()
	var out := []
	for i in count: out.append({"card": names[i * 7], "rarity": "rare" if i == count - 1 else "common", "new": i % 3 == 0})
	return out


## One tap as the engine gives it with nothing in between: the mouse's
## button made of the touch, and the touch.
func _tap(stage: Control) -> void:
	for pressed in [true, false]:
		var button := InputEventMouseButton.new()
		button.device = InputEvent.DEVICE_ID_EMULATION
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = Vector2(300, 300)
		var touch := InputEventScreenTouch.new()
		touch.pressed = pressed
		touch.position = Vector2(300, 300)
		for event in [button, touch]: stage._gui_input(event)


func test_one_tap_is_one_press_on_the_booster() -> void:
	var stage := InkBooster.play(self, _open(), {"W": 12, "U": 12, "B": 12, "R": 12, "G": 12})
	await _frames(2)
	_tap(stage)
	assert_eq(stage.stage, InkBooster.Stage.TEARING, "the pack tears, and is not torn at once")
	stage.finish_tear()
	_tap(stage)
	assert_eq(stage.turned, 1, "one card turned")
	_tap(stage)
	assert_eq(stage.turned, 2)
	stage.close()
	await _frames(2)


func test_the_wheel_does_not_skip_a_reveal() -> void:
	var stage := InkReveal.play(self, _alice, "G", {"ok": true, "card": "Grizzly Bears", "rarity": "common", "new": true})
	await _frames(2)
	for index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		var turn := InputEventMouseButton.new()
		turn.button_index = index
		turn.pressed = true
		stage._gui_input(turn)
	assert_false(stage.finished(), "the reveal plays on")
	_tap(stage)
	assert_true(stage.finished(), "a tap skips it")
	stage.close()
	await _frames(2)


func test_an_untouched_mix_follows_the_ink() -> void:
	ArcaneInk.grant(_alice, {"W": 30, "U": 20, "B": 20, "R": 20, "G": 20})
	var window := InkwellsWindow.open(self, _alice)
	await _frames(2)
	assert_true(window.can_open())
	for i in 2:
		var stage := window.reveal_card("W") as InkReveal
		stage.skip()
		stage.close()
		await _frames(2)
	assert_eq(int(ArcaneInk.of(_alice)["ink"]["W"]), 0)
	assert_eq(window.mix_total(), ArcaneInk.BOOSTER_COST, "80 ink is left: the mix is 60 of it")
	assert_true(window.can_open(), "Open a booster is not grey")
	window.close()
	await _frames(2)


func test_the_players_own_mix_is_kept() -> void:
	ArcaneInk.grant(_alice, {"W": 30, "U": 30, "B": 20, "R": 20, "G": 20})
	var window := InkwellsWindow.open(self, _alice)
	await _frames(2)
	window.change_mix("W", -12)
	window.change_mix("U", 12)
	var own := window.mix.duplicate()
	var stage := window.reveal_card("R") as InkReveal
	stage.skip()
	stage.close()
	await _frames(2)
	own["R"] = 5
	assert_eq(window.mix, own, "only no more red than the well holds")
	window.set_even()
	window.refresh()
	assert_eq(window.mix, InkwellsWindow.even_mix(ArcaneInk.of(_alice)["ink"]))
	window.close()
	await _frames(2)


func test_the_boosters_cards_are_made_behind_the_pack() -> void:
	var stage := InkBooster.play(self, _open(), {"W": 60})
	assert_eq(stage._cards.size(), 0, "none held the click")
	await _frames(4)
	assert_between(stage._cards.size(), 1, 5, "one a frame")
	stage.advance()
	stage.advance()
	assert_eq(stage.stage, InkBooster.Stage.FAN)
	assert_eq(stage._cards.size(), 15, "all there as the fan is laid")
	for i in 15:
		assert_eq(String(stage._cards[i].name), "Card_%d" % i)
		if i > 0: assert_eq(stage._cards[i].get_index(), stage._cards[i - 1].get_index() + 1, "in their order")
	assert_lt(stage._cards[14].get_index(), stage._pack.get_index(), "under the pack, as before")
	assert_true(stage._cards[0].visible)
	stage.close()
	var quick := InkBooster.play(self, _open(), {"W": 60})
	quick.show_all()
	assert_eq(quick._cards.size(), 15, "shown at once")
	quick.close()
	await _frames(2)


func test_a_booster_left_alone_makes_them_all() -> void:
	var stage := InkBooster.play(self, _open(), {"W": 60})
	await _frames(18)
	assert_eq(stage._cards.size(), 15)
	assert_false(stage._cards[0].visible, "still behind the sealed pack")
	stage.close()
	await _frames(2)


## The plate under the lines was laid round lines measured at no width, a
## word a line: under the sealed pack it ran off the foot of the screen
## until the next layout, which only a click brings.
func test_the_plate_under_the_sealed_pack_is_as_tall_as_its_words() -> void:
	var stage := InkBooster.play(self, _open(), {"W": 12, "U": 12, "B": 12, "R": 12, "G": 12})
	for i in 3:
		var plate: Control = stage._lines_plate
		var words: Rect2 = InkDrawing.lettering(stage._mix_line).merge(InkDrawing.lettering(stage._hint))
		var tall := stage._hint.position.y - stage._mix_line.position.y + 2.0 * 30.0
		assert_lte(plate.size.y, tall, "two lines, %s tall (frame %d)" % [plate.size.y, i])
		assert_true(plate.get_global_rect().grow(1.0).encloses(words), "round both")
		await _frames(1)
	stage.finish_tear()
	await _frames(2)
	assert_lte(stage._counter.size.y, 40.0, "one line")
	stage.show_all()
	await _frames(2)
	assert_lte(stage._lines_plate.size.y, 60.0, "the summary's one line")
	stage.close()
	await _frames(2)


func test_every_rares_flood_shares_one_shader() -> void:
	var first := InkDrawing.Flood.new("Shivan Dragon", Color.RED, false)
	var second := InkDrawing.Flood.new("Serra Angel", Color.WHITE, false)
	assert_same(first._material.shader, second._material.shader, "compiled once")
	first.free()
	second.free()


func test_a_flood_is_drawn_once_a_session_as_the_inkwells_open() -> void:
	var done_was := InkDrawing.FloodWarm.done
	InkDrawing.FloodWarm.done = false
	InkDrawing.light_forced = 0
	var window := InkwellsWindow.open(self, _alice)
	var warm := window.get_node_or_null("FloodWarm") as Control
	assert_not_null(warm)
	if warm != null: assert_eq(warm.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(window.find_children("*", "SubViewport", true, false).size(), 0, "not before the window is seen")
	var seen := 0
	for i in InkDrawing.FloodWarm.WAIT + InkDrawing.FloodWarm.SHOWN + 3:
		await get_tree().process_frame
		seen = maxi(seen, window.find_children("*", "SubViewport", true, false).size())
	assert_eq(seen, 1, "one card's flood drawn")
	assert_null(window.get_node_or_null("FloodWarm"), "and gone a few frames later")
	assert_true(InkDrawing.FloodWarm.done)
	window.close()
	await _frames(2)
	window = InkwellsWindow.open(self, _alice)
	assert_null(window.get_node_or_null("FloodWarm"), "once a session")
	window.close()
	await _frames(2)
	InkDrawing.FloodWarm.done = false
	InkDrawing.light_forced = 1
	window = InkwellsWindow.open(self, _alice)
	assert_null(window.get_node_or_null("FloodWarm"), "none on a light device, whose rares have no such flood")
	window.close()
	InkDrawing.light_forced = -1
	InkDrawing.FloodWarm.done = done_was
	await _frames(2)
