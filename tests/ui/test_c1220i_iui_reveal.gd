extends GutTest
## ARCANE INK — THE REVEAL AND THE BOOSTER (campaign 2026-12-20, iui; the
## owner's picks: "A, with B's flood for rares" and "A tear and fan"). A
## revealed card rises out of its inkwell and turns over large; a rare adds
## the gold sunburst and the watercolor flood of its colors (lighter on the
## Quest, the browser and the handhelds). A booster tears open, fans out
## fifteen cards face down and turns them one by one, commons first and the
## rare last, lifted out; upright the fan is two rows. Both are skippable
## at any moment (a click, Space or A plays on; Escape, B or "Show all"
## shows the end) and quiet with the sound off.

const BOOSTER := ["Grizzly Bears", "Unsummon", "Hurloon Minotaur", "Pearled Unicorn", "Scathe Zombies",
	"Giant Growth", "Healing Salve", "Gray Ogre", "Merfolk of the Pearl Trident", "Mesa Pegasus", "Forest",
	"Serra Angel", "Sengir Vampire", "Air Elemental", "Shivan Dragon"]

var _folder := ""
var _alice := ""
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1220i_iui_reveal_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "R")["profile"]["id"])
	InkReveal.light_flood_forced = -1


func after_each() -> void:
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	Settings.clear_value("sound_enabled")
	InkReveal.light_flood_forced = -1
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	get_viewport().gui_release_focus()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return host


func _key(action: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _result(card_name: String, rarity: String, fresh: bool) -> Dictionary:
	return {"ok": true, "why": "", "card": card_name, "rarity": rarity, "new": fresh}


func _cards() -> Array:
	var out: Array = []
	for i in BOOSTER.size():
		var rarity := "common" if i < 11 else ("uncommon" if i < 14 else "rare")
		out.append({"card": BOOSTER[i], "rarity": rarity, "new": i % 3 != 0})
	return out


# ---------------------------------------------------------- the reveal --

func test_a_reveal_rises_turns_and_ends_with_the_card_named() -> void:
	ArcaneInk._give_cards(_alice, ["Gray Ogre", "Gray Ogre", "Gray Ogre"])
	ArcaneInk._give_ink(_alice, {"R": 48})
	var stage := InkReveal.play(_host(), _alice, "R", _result("Gray Ogre", "common", false))
	await _frames(1)
	assert_eq(stage.name, "InkReveal")
	assert_false(stage.finished())
	stage.pose(0.2)
	var card := stage.find_child("Card", true, false) as Control
	assert_not_null(card)
	assert_lt(card.scale.x, 0.6, "it rises small out of the well")
	stage.skip()
	assert_true(stage.finished())
	assert_eq((stage.find_child("CardName", true, false) as Label).text, "Gray Ogre")
	assert_eq((stage.find_child("RarityLine", true, false) as Label).text, "Common · you now have 3")
	assert_eq((stage.find_child("InkLeft", true, false) as Label).text, "48 red ink left")
	assert_false((stage.find_child("Again", true, false) as Button).disabled)
	assert_null(stage.find_child("Rays", true, false), "a common has no sunburst")
	stage.close()


func test_a_rare_new_card_has_the_sunburst_the_flood_and_the_seal() -> void:
	ArcaneInk._give_cards(_alice, ["Shivan Dragon"])
	var stage := InkReveal.play(_host(), _alice, "R", _result("Shivan Dragon", "rare", true))
	await _frames(1)
	stage.skip()
	assert_not_null(stage.find_child("Rays", true, false))
	assert_not_null(stage.find_child("Flood", true, false), "the watercolor flood of its colors")
	assert_not_null(stage.find_child("NewSeal", true, false))
	assert_eq((stage.find_child("RarityLine", true, false) as Label).text, "Rare · new to your collection")
	assert_true((stage.find_child("Again", true, false) as Button).disabled, "no red ink left for another")
	stage.close()


func test_the_flood_is_lighter_on_the_light_platforms() -> void:
	InkReveal.light_flood_forced = 1
	var stage := InkReveal.play(_host(), _alice, "R", _result("Shivan Dragon", "rare", true))
	await _frames(1)
	stage.skip()
	var flood := stage.find_child("Flood", true, false)
	assert_not_null(flood)
	assert_eq(flood.find_children("*", "SubViewport", true, false).size(), 0, "no offscreen picture")
	stage.close()
	InkReveal.light_flood_forced = 0
	var full := InkReveal.play(_host(), _alice, "R", _result("Shivan Dragon", "rare", true))
	await _frames(1)
	full.skip()
	assert_gt(full.find_child("Flood", true, false).find_children("*", "SubViewport", true, false).size(), 0)
	full.close()


func test_escape_shows_the_end_first_then_closes() -> void:
	var stage := InkReveal.play(_host(), _alice, "R", _result("Gray Ogre", "common", true))
	await _frames(1)
	stage._unhandled_input(_key("ui_cancel"))
	assert_true(stage.finished(), "the first Escape shows the card")
	assert_true(stage.is_inside_tree())
	stage._unhandled_input(_key("ui_cancel"))
	await _frames(1)
	assert_false(is_instance_valid(stage) and stage.is_inside_tree() and not stage.is_queued_for_deletion())


func test_reveal_another_spends_again_and_plays_again() -> void:
	ArcaneInk._give_ink(_alice, {"R": 30})
	var first := ArcaneInk.reveal_card(_alice, "R")
	var stage := InkReveal.play(_host(), _alice, "R", first)
	await _frames(1)
	stage.skip()
	(stage.find_child("Again", true, false) as Button).pressed.emit()
	assert_eq(int(ArcaneInk.of(_alice)["ink"]["R"]), 0)
	assert_false(stage.finished(), "the next card rises")
	stage.skip()
	assert_true((stage.find_child("Again", true, false) as Button).disabled)
	stage.close()


func test_quiet_with_the_sound_off() -> void:
	Settings.set_value("sound_enabled", false)
	var stage := InkReveal.play(_host(), _alice, "R", _result("Shivan Dragon", "rare", true))
	await _frames(1)
	stage.pose(0.1)
	stage.skip()
	assert_eq(stage.sounds, [], "nothing asked of the speakers")
	stage.close()
	Settings.set_value("sound_enabled", true)
	var loud := InkReveal.play(_host(), _alice, "R", _result("Shivan Dragon", "rare", true))
	await _frames(1)
	loud.pose(0.1)
	loud.skip()
	assert_true(loud.sounds.has("sfx_world_magic_red"), "the red ink's own magic")
	loud.close()


# --------------------------------------------------------- the booster --

func test_the_booster_tears_fans_and_turns_commons_first_rare_last() -> void:
	var stage := InkBooster.play(_host(), _cards(), {"R": 30, "G": 30})
	await _frames(1)
	assert_eq(stage.name, "InkBooster")
	assert_eq(stage.stage, InkBooster.Stage.SEALED)
	assert_not_null(stage.find_child("Pack", true, false))
	stage.advance()
	stage.finish_tear()
	assert_eq(stage.stage, InkBooster.Stage.FAN)
	assert_eq(stage.turned, 0)
	for i in 15: assert_not_null(stage.find_child("Card_%d" % i, true, false))
	stage.advance()
	stage.advance()
	assert_eq(stage.turned, 2)
	assert_eq((stage.find_child("Counter", true, false) as Label).text, "2 of 15")
	assert_eq(stage.card_name(0), "Grizzly Bears")
	for i in 12: stage.advance()
	assert_eq(stage.turned, 14)
	assert_null(stage.find_child("Lifted", true, false))
	stage.advance()
	assert_eq(stage.turned, 15)
	assert_not_null(stage.find_child("Lifted", true, false), "the rare, last, lifted out")
	assert_not_null(stage.find_child("Rays", true, false))
	stage.advance()
	assert_eq(stage.stage, InkBooster.Stage.DONE)
	var summary := (stage.find_child("Summary", true, false) as Label).text
	assert_eq(summary, "15 cards · 11 common, 3 uncommon, 1 rare · 10 new to your collection")
	assert_eq(stage.find_children("NewSeal*", "", true, false).size(), 10)
	stage.close()


func test_show_all_at_any_moment_and_turn_all() -> void:
	var stage := InkBooster.play(_host(), _cards(), {"R": 60})
	await _frames(1)
	stage._unhandled_input(_key("ui_cancel"))
	assert_eq(stage.stage, InkBooster.Stage.DONE, "Escape on the sealed pack shows them all")
	assert_eq(stage.turned, 15)
	stage.close()
	var other := InkBooster.play(_host(), _cards(), {"R": 60})
	await _frames(1)
	other.advance()
	other.finish_tear()
	other.advance()
	(other.find_child("TurnAll", true, false) as Button).pressed.emit()
	assert_eq(other.stage, InkBooster.Stage.DONE)
	assert_eq(other.turned, 15)
	other._unhandled_input(_key("ui_cancel"))
	await _frames(1)
	assert_false(is_instance_valid(other) and other.is_inside_tree() and not other.is_queued_for_deletion(),
		"Escape on the end closes")


func test_space_plays_on_and_the_booster_is_quiet_with_the_sound_off() -> void:
	Settings.set_value("sound_enabled", false)
	var stage := InkBooster.play(_host(), _cards(), {"R": 60})
	await _frames(1)
	stage._unhandled_input(_key("ui_accept"))
	stage.finish_tear()
	stage._unhandled_input(_key("ui_accept"))
	assert_eq(stage.turned, 1)
	assert_eq(stage.sounds, [])
	stage.close()


func test_upright_the_fan_is_two_rows_inside_the_canvas() -> void:
	for size in [Vector2i(720, 1280), Vector2i(720, 1560)]:
		get_window().size = size
		UprightMode._turn += 1   # as a claim: a release an earlier file left can no longer land here (2026-12-21)
		get_window().content_scale_size = UprightMode.canvas_for(size)
		await _frames(2)
		var stage := InkBooster.play(_host(), _cards(), {"R": 60})
		await _frames(1)
		stage.show_all()
		await _frames(1)
		var first := stage.find_child("Card_0", true, false) as Control
		var ninth := stage.find_child("Card_8", true, false) as Control
		assert_gt(ninth.get_global_rect().get_center().y, first.get_global_rect().get_center().y + 60.0,
			"%s: the second row under the first" % size)
		var area := get_viewport().get_visible_rect().grow(1.0)
		for i in 15:
			var card := stage.find_child("Card_%d" % i, true, false) as Control
			assert_true(area.encloses(card.get_global_rect()), "%s: card %d inside" % [size, i])
		for button in stage.find_children("*", "Button", true, false):
			if (button as Control).is_visible_in_tree():
				assert_true(area.encloses((button as Control).get_global_rect()), "%s: %s inside" % [size, button.name])
				assert_gte((button as Control).size.y, 43.5, "%s: %s a finger tall" % [size, button.name])
		stage.close()
		await _frames(1)
