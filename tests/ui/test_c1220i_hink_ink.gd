extends GutTest
## ARCANE INK, THE HUNT OF 2026-12-20 (hink): the player already chosen gets
## the starter from every door of the Players window — Inkwells…, Player
## record… — not only by clicking their own row again (hink-3); and no
## caption of the reveal or the booster is written over card art, the
## sunburst or the sparks: each lies on a calm plate drawn after the art
## and before the words (hink-4, the lead's ruling: "give captions a calm
## plate or place, no text over art"), sideways and upright.

const BOOSTER := ["Grizzly Bears", "Unsummon", "Hurloon Minotaur", "Pearled Unicorn", "Scathe Zombies",
	"Giant Growth", "Healing Salve", "Gray Ogre", "Merfolk of the Pearl Trident", "Mesa Pegasus", "Forest",
	"Serra Angel", "Sengir Vampire", "Air Elemental", "Shivan Dragon"]

var _folder := ""
var _alice := ""
var _bob := ""
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO
var _profiles_was: Variant = null


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1220i_hink_ink_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 1220
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])
	InkReveal.light_flood_forced = 1


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	InkReveal.light_flood_forced = -1
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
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


func _canvas(size: Vector2i) -> void:
	get_window().size = size
	UprightMode._turn += 1   # as a claim: a release an earlier file left can no longer land here (2026-12-21)
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)


func _cards() -> Array:
	var out: Array = []
	for i in BOOSTER.size():
		var rarity := "common" if i < 11 else ("uncommon" if i < 14 else "rare")
		out.append({"card": BOOSTER[i], "rarity": rarity, "new": i % 3 != 0})
	return out


# ------------------------------------------------------------ hink-3 --

func test_the_player_already_chosen_gets_the_starter_from_inkwells() -> void:
	PlayerProfiles.set_active(_alice)
	var window := PlayersWindow.open(_host())
	await _frames(1)
	assert_eq(window.chosen, _alice, "Alice is the one playing: her row is chosen as the window opens")
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), 0, "nothing given before a door is opened")
	var inkwells := window.open_inkwells()
	await _frames(1)
	assert_not_null(inkwells)
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), StarterDeck.DEALT[ArcaneInk.STARTER_LEVEL], "the starter is in her collection as the Inkwells open")
	assert_true(FileAccess.file_exists(ArcaneInk.decks_folder().path_join(DeckStore.file_stem("Alice's starter")
		+ DeckStore.EXTENSION)), "and her starter deck in the shared folder")
	inkwells.close()
	window.close()


func test_the_player_already_chosen_gets_the_starter_from_the_record_page() -> void:
	PlayerProfiles.set_active(_bob)
	var window := PlayersWindow.open(_host())
	await _frames(1)
	var page := window.open_record()
	await _frames(2)
	assert_not_null(page)
	assert_eq(int(ArcaneInk.of(_bob)["cards"]), StarterDeck.DEALT[ArcaneInk.STARTER_LEVEL], "the starter is there before the page counts the collection")
	assert_string_contains((page.find_child("CollectionLine", true, false) as Label).text, "%d cards" % StarterDeck.DEALT[ArcaneInk.STARTER_LEVEL])
	page.queue_free()
	window.close()


func test_the_starter_is_still_given_once() -> void:
	PlayerProfiles.set_active(_alice)
	var window := PlayersWindow.open(_host())
	await _frames(1)
	window.open_inkwells().close()
	window.choose(_alice)
	window.open_record().queue_free()
	await _frames(1)
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), StarterDeck.DEALT[ArcaneInk.STARTER_LEVEL], "one starter, however many doors")
	window.close()


# ------------------------------------------------------------ hink-4 --

## [param label]'s lettering on the canvas: its rect narrowed to its text.
static func _lettering(label: Label) -> Rect2:
	var rect := label.get_global_rect()
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var wide := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, size).x
	wide = minf(wide, rect.size.x)
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER: rect.position.x += (rect.size.x - wide) * 0.5
	rect.size.x = wide
	return rect


## The art of a stage a caption must not be written over.
static func _is_art(node: Node) -> bool:
	return node is InkDrawing.CardTurn or node is InkDrawing.Rays or node is InkDrawing.Sparks \
		or node is InkDrawing.Swirl


## Each label of [param names] under [param stage], shown with words, lies
## on a plate: one enclosing its lettering, drawn after every piece of art
## that lettering crosses, and before the label.
func _assert_on_plates(stage: Node, names: Array, where: String) -> void:
	var plates: Array[Control] = []
	for node in stage.find_children("*Plate*", "Control", true, false):
		if (node as Control).is_visible_in_tree(): plates.append(node)
	var art: Array[Control] = []
	for node in stage.find_children("*", "Control", true, false):
		if _is_art(node) and (node as Control).is_visible_in_tree(): art.append(node)
	for label_name in names:
		var label := stage.find_child(label_name, true, false) as Label
		if label == null or not label.is_visible_in_tree() or label.text == "": continue
		var words := _lettering(label)
		var under: Control = null
		for plate in plates:
			if plate.get_global_rect().grow(0.5).encloses(words) and label.is_greater_than(plate):
				under = plate
				break
		assert_not_null(under, "%s: \"%s\" lies on no plate" % [where, label.text])
		if under == null: continue
		for piece in art:
			if piece.get_global_rect().intersects(words):
				assert_true(under.is_greater_than(piece), "%s: %s is drawn over the plate under \"%s\"" % [where,
					piece.name, label.text])


func _lifted_booster() -> InkBooster:
	var stage := InkBooster.play(_host(), _cards(), {"R": 30, "G": 30})
	await _frames(1)
	stage.advance()
	stage.finish_tear()
	for i in 15: stage.turn_next()
	stage._lift_time = InkBooster.LIFT_TIME
	stage._lay_out()
	await _frames(2)
	return stage


func test_the_lifted_rare_is_named_on_a_plate_not_over_the_fan() -> void:
	for size in [Vector2i(1280, 800), Vector2i(720, 1280)]:
		await _canvas(size)
		var stage := await _lifted_booster()
		_assert_on_plates(stage, ["LiftedName", "LiftedRarity", "Counter", "Hint", "Heading"], "lifted %s" % size)
		stage.close()
		await _frames(1)


func test_the_boosters_lines_lie_on_plates_at_every_stage() -> void:
	for size in [Vector2i(1280, 800), Vector2i(720, 1560)]:
		await _canvas(size)
		var stage := InkBooster.play(_host(), _cards(), {"R": 60})
		await _frames(2)
		_assert_on_plates(stage, ["Heading", "MixLine", "Hint"], "sealed %s" % size)
		stage.advance()
		stage.finish_tear()
		stage.turn_next()
		await _frames(2)
		_assert_on_plates(stage, ["Heading", "Counter", "Hint"], "fan %s" % size)
		stage.show_all()
		await _frames(2)
		_assert_on_plates(stage, ["Heading", "Summary"], "done %s" % size)
		stage.close()
		await _frames(1)


func test_a_revealed_rares_words_lie_on_plates_over_its_sunburst() -> void:
	ArcaneInk._give_ink(_alice, {"R": 40})
	for size in [Vector2i(1280, 800), Vector2i(720, 1280)]:
		await _canvas(size)
		var stage := InkReveal.play(_host(), _alice, "R", {"ok": true, "why": "", "card": "Shivan Dragon",
			"rarity": "rare", "new": true})
		await _frames(1)
		stage.skip()
		await _frames(2)
		_assert_on_plates(stage, ["Heading", "CardName", "RarityLine", "InkLeft"], "reveal %s" % size)
		stage.close()
		await _frames(1)
