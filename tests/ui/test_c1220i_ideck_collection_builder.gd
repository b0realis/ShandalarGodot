extends GutTest
## THE DECK BUILDER ON A PLAYER'S COLLECTION (Arcane Ink, campaign of
## 2026-12-20, ideck; DESIGN decisions 4 and 5). [CollectionBuilder] is the
## ordinary builder over the cards a player has discovered: the Inventory is
## the collection with its counts and refuses a copy past what the player
## owns (the sealed pool's machinery, as the adventure's builder uses it);
## the deck goes to the SHARED decks folder like any deck; a line says what
## the collection is; cards of a pack not installed are listed apart by name
## and cannot be added; with profiles off or for a guest the mode is not
## offered. The ordinary builder is pinned unchanged. Runs with and without
## the skin.

var _folder := ""
var _alice := ""
var _saved_paths: Array[String] = []
var _remembered: Variant = null
var _had_remembered := false
var _big: Variant = null
var _profiles_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1220i_ideck_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	PlayerProfiles.read_again()
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	_saved_paths.clear()
	var key := SetupScreen.REMEMBER_PREFIX + "deck_0"
	_had_remembered = Settings.has_value(key)
	_remembered = Settings.get_value(key, null)
	_big = Settings.get_value(DeckBuilderScreen.BIG_CARDS_SETTING, null) \
		if Settings.has_value(DeckBuilderScreen.BIG_CARDS_SETTING) else null


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	PlayerProfiles.file = PlayerProfiles.FILE
	PlayerProfiles.read_again()
	for path in _saved_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var key := SetupScreen.REMEMBER_PREFIX + "deck_0"
	if _had_remembered:
		Settings.set_value(key, _remembered)
	else:
		Settings.clear_value(key)
	if _big == null:
		Settings.clear_value(DeckBuilderScreen.BIG_CARDS_SETTING)
	else:
		Settings.set_value(DeckBuilderScreen.BIG_CARDS_SETTING, _big)
	_remove(ProjectSettings.globalize_path(_folder))
	get_viewport().gui_release_focus()
	ShellMusic.stop()
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


# ------------------------------------------------------------ helpers --

## A builder on Alice's collection as [param owned] and [param missing] say
## (the test's own source in place of Arcane Ink's file), in the tree.
func _open(owned: Dictionary, missing := {}) -> CollectionBuilder:
	var builder := CollectionBuilder.make(_alice)
	assert_not_null(builder, "the mode is offered to a player")
	if builder == null:
		return null
	builder.source = func() -> Dictionary: return {"owned": owned.duplicate(), "missing": missing.duplicate()}
	add_child_autofree(builder)
	await get_tree().process_frame
	return builder


## The Inventory's entries but the free basic lands, as `{name: copies}`.
func _owned_listed(builder: CollectionBuilder) -> Dictionary:
	var out := _listed(builder)
	for land in builder.free_lands:
		out.erase(land)
	return out


## The Inventory's entries as `{name: copies}`.
func _listed(builder: DeckBuilderScreen) -> Dictionary:
	var out := {}
	for entry in builder._inventory._entries:
		out[(entry[0] as CardData).card_name] = int(entry[1])
	return out


const MINE := {"Grizzly Bears": 3, "Lightning Bolt": 1, "Forest": 5, "Giant Growth": 2}
const BASICS: Array[String] = ["Plains", "Island", "Swamp", "Mountain", "Forest"]


# ------------------------------------------------ the collection's cards --

func test_the_inventory_is_the_collection_with_its_counts() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	assert_not_null(builder.sealed, "the collection is the pool in force")
	var spells := _listed(builder)
	for basic in BASICS:
		assert_true(spells.has(basic), "%s is listed, free" % basic)
		spells.erase(basic)
	assert_eq(spells, {"Grizzly Bears": 3, "Lightning Bolt": 1, "Giant Growth": 2},
		"the other cards are only those owned, each with its count")
	assert_eq(builder._inventory.badge_min, 2, "the badge is the copies in hand, from the second on")
	assert_eq(builder.filter_passes, 1, "the collection goes in before the first fill: one walk")
	assert_string_contains(builder._count_label.text, "6 of your cards to add", "the free lands are not counted")
	assert_eq(builder._inventory.title, CollectionBuilder.INVENTORY_TITLE, "the pile is named")
	assert_true(builder._add_one("Grizzly Bears"))
	assert_eq(int(_listed(builder)["Grizzly Bears"]), 2, "a copy placed leaves the Inventory")


func test_a_copy_past_what_the_player_owns_is_refused() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	assert_true(builder._add_one("Lightning Bolt"), "the one copy goes in")
	assert_false(builder._add_one("Lightning Bolt"), "a second is refused")
	assert_eq(builder._status_label.text, "Your collection holds only one Lightning Bolt")
	assert_false(_listed(builder).has("Lightning Bolt"), "its last copy is placed")
	assert_false(builder._add_one("Shivan Dragon"), "a card the player does not own")
	assert_eq(builder._status_label.text, "Your collection has no Shivan Dragon")
	builder._add_playset("Giant Growth")
	assert_eq(builder.deck.count_of("Giant Growth"), 2, "a playset stops at the two owned")
	builder._add_one_side("Grizzly Bears")
	builder._add_one("Grizzly Bears")
	builder._add_one("Grizzly Bears")
	assert_false(builder._add_one("Grizzly Bears"), "a fourth is refused")
	assert_eq(builder.deck.copies_of("Grizzly Bears"), 3, "the sideboard counts against the three owned")
	assert_eq(builder._status_label.text, "Your collection holds only 3 Grizzly Bears")
	builder._add_basic_land("Forest", 9)
	assert_eq(builder.deck.count_of("Forest"), 9, "Add basic land is not held to the Forests owned")
	assert_eq(builder.deck.deck_name, DeckModel.DEFAULT_NAME, "a new deck, as the ordinary builder opens")


func test_the_deck_is_saved_to_the_shared_decks_folder() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	builder._add_one("Grizzly Bears")
	builder._add_one("Lightning Bolt")
	var title := "c1220i ideck %s" % Crypto.new().generate_random_bytes(4).hex_encode()
	builder.deck.deck_name = title
	var path := DeckStore.path_for(title)
	_saved_paths.append(path)
	assert_true(path.begins_with(DeckStore.USER_DIR), "the shared decks folder, as every deck")
	builder._save_deck()
	assert_true(FileAccess.file_exists(path), "written there")
	var report: Array = []
	var back := DeckStore.load_deck(path, report)
	assert_not_null(back)
	if back != null:
		assert_eq(back.total(), 2, "the deck as built")
		assert_eq(back.deck_name, title)
	assert_true(DeckStore.all_deck_paths().has(path), "listed with every other deck, for anyone to play")


func test_the_line_says_what_the_collection_is() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	assert_eq(builder._status_label.text, CollectionBuilder.WELL_LINE, "said on opening")
	assert_eq(builder._resting_line(), CollectionBuilder.WELL_LINE, "and kept in the well between messages")
	assert_string_contains(CollectionBuilder.WELL_LINE, "Basic lands are free.", "the line says the lands are free")
	assert_string_contains(CollectionBuilder.ABOUT, "Basic lands are free.")
	assert_eq(builder._status_label.tooltip_text, CollectionBuilder.ABOUT, "the whole of it on the well's tip")
	var font := builder._status_label.get_theme_font("font")
	var font_size := builder._status_label.get_theme_font_size("font_size")
	var wide := font.get_string_size(CollectionBuilder.WELL_LINE, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	assert_lt(wide, builder._status_label.custom_minimum_size.x,
		"one line of the well holds it: %s of %s" % [wide, builder._status_label.custom_minimum_size.x])
	builder._add_one("Shivan Dragon")
	assert_ne(builder._status_label.text, CollectionBuilder.WELL_LINE, "a message has its few seconds")
	assert_eq(builder._status_label.tooltip_text, "", "and no tip of the collection's")
	builder._process(5.0)
	assert_eq(builder._status_label.text, CollectionBuilder.WELL_LINE, "then the line comes back")
	assert_eq(builder._status_label.tooltip_text, CollectionBuilder.ABOUT)
	assert_eq(builder.owner_text(), CollectionBuilder.OWNER_LINE % "Alice", "whose collection, on the title slab")
	assert_string_contains(builder._header_slab.tooltip_text, CollectionBuilder.ABOUT)


func test_an_empty_collection_says_how_cards_come() -> void:
	var builder := await _open({})
	if builder == null:
		return
	assert_eq(builder._status_label.text, CollectionBuilder.EMPTY, "said on opening")
	var font := builder._status_label.get_theme_font("font")
	var wide := font.get_string_size(CollectionBuilder.EMPTY, HORIZONTAL_ALIGNMENT_LEFT, -1,
		builder._status_label.get_theme_font_size("font_size")).x
	assert_lt(wide, builder._status_label.custom_minimum_size.x, "one line of the well holds it")
	assert_eq(builder._inventory.entry_count(), builder.free_lands.size(), "the free lands alone")
	builder._process(5.0)
	assert_eq(builder._status_label.text, CollectionBuilder.WELL_LINE, "then what the collection is")


func test_basic_lands_are_free_and_unlimited() -> void:
	var builder := await _open({"Grizzly Bears": 1})
	if builder == null:
		return
	var free: Array[String] = BASICS.duplicate()
	for basic in BASICS:
		var snow := "Snow-Covered " + basic
		if CardRegistry.has_card(snow):
			free.append(snow)
	for land in free:
		assert_eq(builder._sealed_refusal(land), "", "%s is never refused" % land)
		assert_true(_listed(builder).has(land), "%s is in the Inventory, owned or not" % land)
	builder._add_basic_land("Island", 30)
	builder._add_basic_land("Island", 30)
	assert_eq(builder.deck.count_of("Island"), 60, "as many as a deck needs")
	builder._add_one_side("Island")
	assert_eq(builder.deck.copies_of("Island"), 61, "the sideboard too")
	assert_true(_listed(builder).has("Island"), "and still in the Inventory")
	assert_eq(int(builder._inventory.count_source.call("Island")), 0, "a free land wears no count")
	assert_eq(int(builder._inventory.count_source.call("Grizzly Bears")), 1, "an owned card its copies in hand")
	assert_eq(builder.beyond(), 0, "free lands are never beyond the collection")
	assert_string_contains(builder._count_label.text, "1 of your cards to add")
	assert_false(builder._add_one("Mishra's Factory"), "a land that is not basic is no free land")
	assert_eq(builder._sealed_refusal("Mishra's Factory"), CollectionBuilder.NO_COPY % "Mishra's Factory")
	# A pack switched on or off keeps the lands free.
	builder._on_card_packs_changed("", false)
	assert_true(_listed(builder).has("Plains"))
	assert_eq(builder._sealed_refusal("Plains"), "")


func test_no_door_to_a_card_the_player_does_not_own() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	assert_false(builder._dice_button.visible, "no sealed dice")
	assert_false(builder._pool_button.visible, "no AutoDeck pool")
	var labels := builder._command_labels()
	for left_out in CollectionBuilder.LEFT_OUT:
		assert_false(labels.has(left_out), "%s is not offered" % left_out)
	for kept in ["New deck", "Load deck", "Save deck", "Add basic land", "Sideboard", "Export deck",
			"Exit deck builder"]:
		assert_true(labels.has(kept), "%s stays" % kept)
	builder._run_command("Add proxy card")
	assert_eq(builder._status_label.text, CollectionBuilder.NOT_HERE)
	assert_true(builder.open_dialogs().is_empty(), "no proxy window opened")
	builder._leave_sealed()
	assert_not_null(builder.sealed, "the collection stays in force")
	assert_true(builder._command_row.get_combined_minimum_size().x <= builder._command_row.size.x + 0.5,
		"the bar fits: %s of %s" % [builder._command_row.get_combined_minimum_size().x,
		builder._command_row.size.x])


func test_a_loaded_deck_beyond_the_collection_says_so_and_stays_playable() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	var loaded := DeckModel.new()
	loaded.deck_name = "Borrowed"
	for card_name in ["Lightning Bolt", "Lightning Bolt", "Shivan Dragon", "Grizzly Bears"]:
		loaded.add(card_name)
	builder._finish_load(loaded, [])
	assert_eq(builder.beyond(), 2, "a second Bolt and the Dragon are not in the collection")
	assert_eq(builder._status_label.text, CollectionBuilder.BEYOND % ["Borrowed", 2])
	assert_eq(builder.deck.total(), 4, "nothing taken out of the deck")
	assert_eq(int(_listed(builder).get("Grizzly Bears", 0)), 2, "the Inventory less what the deck holds")


# ------------------------------------------------- the cards not installed --

func test_cards_not_installed_are_listed_apart_and_cannot_be_added() -> void:
	var builder := await _open({"Grizzly Bears": 2}, {"Unheard Card": 3, "Another Lost Card": 1})
	if builder == null:
		return
	assert_eq(builder.missing, {"Unheard Card": 3, "Another Lost Card": 1})
	assert_eq(_owned_listed(builder), {"Grizzly Bears": 2}, "the Inventory lists only cards the game has")
	var line := builder.missing_line()
	assert_not_null(line)
	if line == null:
		return
	assert_true(line.visible, "a line says some are not installed")
	assert_eq(line.text, CollectionBuilder.MISSING_LINE % 4)
	assert_eq(line.tooltip_text, CollectionBuilder.MISSING_TIP % [4, "s"])
	assert_eq(line.focus_mode, Control.FOCUS_ALL, "the keys and a pad reach it")
	# Beside the Stats' heading, inside the column, short of the Card variant
	# button — with and without the skin.
	var rect := line.get_rect()
	var column := builder._left_scroll.get_rect()
	assert_true(rect.position.x >= column.position.x and rect.end.x <= column.end.x, "in the column: %s" % rect)
	assert_false(rect.intersects(builder._variant_button.get_rect()), "clear of the variant button")
	var font := line.get_theme_font("font")
	var wide := font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.get_theme_font_size("font_size")).x
	assert_lt(wide, rect.size.x, "its words whole: %s of %s" % [wide, rect.size.x])
	var heading := builder._stats_label.get_theme_font("font").get_string_size("Stats (100 cards)",
		HORIZONTAL_ALIGNMENT_LEFT, -1, builder._stats_label.get_theme_font_size("font_size")).x
	assert_lt(builder._left_scroll.position.x + heading, rect.position.x + rect.size.x - wide,
		"the Stats' heading stays clear of its words")
	builder._big_cards = true
	builder._toggle_big_cards()
	rect = line.get_rect()
	assert_false(rect.intersects(builder._variant_button.get_rect()), "the classic Showcase too")
	assert_lt(wide, rect.size.x, "its words whole beside the classic Showcase: %s of %s" % [wide, rect.size.x])
	builder._toggle_big_cards()
	assert_true(builder._command_labels().has(CollectionBuilder.MISSING_COMMAND), "and the Deck menu")
	assert_eq(builder._sealed_refusal("Unheard Card"), CollectionBuilder.NOT_INSTALLED % "Unheard Card")
	assert_false(builder._add_one("Unheard Card"))
	assert_eq(builder.deck.total(), 0)
	line.pressed.emit()
	var dialogs := builder.open_dialogs()
	assert_eq(dialogs.size(), 1, "the list opens")
	if dialogs.is_empty():
		return
	var words := _texts(dialogs[0])
	assert_true(words.has(CollectionBuilder.MISSING_SAID))
	assert_true(words.has("Another Lost Card"), "by name, in order")
	assert_true(words.has("3 × Unheard Card"), "with the copies owned")
	assert_lt(words.find("Another Lost Card"), words.find("3 × Unheard Card"))
	await get_tree().process_frame
	var list := dialogs[0].find_child("MissingList", true, false) as ScrollContainer
	assert_false(list.get_v_scroll_bar().visible, "two names need no scroll bar")
	var focused := get_viewport().gui_get_focus_owner()
	assert_true(focused is Button and dialogs[0].is_ancestor_of(focused), "its OK holds the keys")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	builder._unhandled_key_input(escape)
	assert_true(builder.open_dialogs().is_empty(), "Escape closes it")
	builder._run_command(CollectionBuilder.MISSING_COMMAND)
	assert_eq(builder.open_dialogs().size(), 1, "the Deck menu's entry opens it too")


func test_a_long_list_turns_under_the_keys_and_a_pad_s_b_closes_it() -> void:
	var lost := {}
	for i in 14:
		lost["Unheard Card %02d" % i] = 1
	var builder := await _open({"Grizzly Bears": 1}, lost)
	if builder == null:
		return
	builder.open_missing()
	await get_tree().process_frame
	var box := builder.open_dialogs()[0]
	var ok := box.find_child("MissingOK", true, false) as Button
	var scroll := box.find_child("MissingList", true, false) as ScrollContainer
	assert_not_null(ok)
	assert_not_null(scroll)
	if ok == null or scroll == null:
		return
	assert_eq(get_viewport().gui_get_focus_owner(), ok, "OK holds the keys")
	assert_eq(ok.focus_neighbor_bottom, NodePath("."), "no arrow walks out of the window")
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	ok.gui_input.emit(down)
	await get_tree().process_frame
	assert_gt(scroll.scroll_vertical, 0, "Down turns the list")
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	b.pressed = true
	builder._unhandled_input(b)
	assert_true(builder.open_dialogs().is_empty(), "a pad's B closes it")


func test_nothing_missing_shows_no_line() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	var line := builder.missing_line()
	assert_true(line == null or not line.visible, "no line while every card is installed")
	assert_false(builder._command_labels().has(CollectionBuilder.MISSING_COMMAND))


func test_a_card_the_game_lacks_now_is_counted_missing_and_a_pack_change_reads_again() -> void:
	var owned := {"Grizzly Bears": 1, "Unheard Card": 2}
	var missing := {}
	var builder := CollectionBuilder.make(_alice)
	builder.source = func() -> Dictionary: return {"owned": owned.duplicate(), "missing": missing.duplicate()}
	add_child_autofree(builder)
	await get_tree().process_frame
	assert_eq(_owned_listed(builder), {"Grizzly Bears": 1}, "a name the registry lacks is not listed")
	assert_eq(builder.missing, {"Unheard Card": 2}, "it is listed apart")
	# As a pack goes off and another comes on (the dictionaries changed in
	# place: the source holds them, not the names).
	owned.erase("Unheard Card")
	owned["Lightning Bolt"] = 2
	missing["Unheard Card"] = 2
	builder._on_card_packs_changed("", false)
	assert_eq(_owned_listed(builder), {"Grizzly Bears": 1, "Lightning Bolt": 2}, "read again on a pack change")
	assert_eq(builder.missing, {"Unheard Card": 2})


func test_the_collection_is_read_from_arcane_ink_by_default() -> void:
	var read := CollectionBuilder.read_collection(_alice)
	assert_true(read.get("owned") is Dictionary and read.get("missing") is Dictionary,
		"the owned cards and the missing ones, from ArcaneInk.owned_counts and .of")


# ------------------------------------------------------- who is offered --

func test_offered_to_a_player_only_and_never_with_profiles_off() -> void:
	assert_false(CollectionBuilder.offered(""), "never to a guest")
	assert_false(CollectionBuilder.offered("p-nobody"), "never to a player that is not there")
	assert_eq(CollectionBuilder.offered(_alice), CollectionBuilder.profiles_on(), "to a player while profiles are on")
	assert_null(CollectionBuilder.make(""), "a guest gets no builder")
	assert_null(CollectionBuilder.open_collection(""), "and the screen stays as it is")
	assert_null(CollectionBuilder.open_collection("p-nobody"))
	assert_eq(CollectionBuilder.profiles_on(), PlayerProfiles.enabled(), "the Options switch decides")
	var had := Settings.has_value(PlayerProfiles.SETTING)
	var was: Variant = Settings.get_value(PlayerProfiles.SETTING, true)
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_false(CollectionBuilder.profiles_on(), "profiles off")
	assert_false(CollectionBuilder.offered(_alice), "no collection mode with profiles off")
	assert_null(CollectionBuilder.make(_alice))
	assert_null(CollectionBuilder.open_collection(_alice), "and the screen stays as it is")
	if had:
		Settings.set_value(PlayerProfiles.SETTING, was)
	else:
		Settings.clear_value(PlayerProfiles.SETTING)
	assert_true(CollectionBuilder.offered(_alice), "on again, offered again")


# ---------------------------------------------- the ordinary builder pinned --

func test_the_ordinary_builder_is_unchanged() -> void:
	var screen: DeckBuilderScreen = load("res://game/deck_builder/deck_builder_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	assert_false(screen is CollectionBuilder)
	assert_null(screen.sealed, "the whole library")
	assert_eq(screen._inventory.entry_count(), screen.filter.apply(screen._pool).size())
	assert_eq(screen._inventory.badge_min, 1, "the badge is the copies in the deck")
	assert_eq(screen._inventory.title, "", "the Inventory unnamed")
	assert_true(screen._dice_button.visible, "the sealed dice")
	assert_true(screen._pool_button.visible, "the pool medallion")
	assert_true((screen._command_row.get_node("LoadButton") as Control).visible)
	var labels: Array[String] = [DeckBuilderScreen.AI_COMMAND]
	labels.append_array(DeckBuilderScreen.COMMANDS)
	labels.append_array(DeckBuilderScreen.MENU_COMMANDS)
	labels.append_array(DeckBuilderScreen.EXTRA_COMMANDS)
	assert_eq(screen._command_labels(), labels, "every command")
	assert_eq(screen._resting_line(), "", "nothing kept in the well")
	assert_eq(screen._header_label.text, DeckModel.DEFAULT_NAME)
	assert_eq(screen._pool_caption(), "pool cards")
	assert_eq(screen._sealed_refusal("Shivan Dragon"), "", "no pool, no refusal")
	assert_true(screen._add_one("Shivan Dragon"))
	assert_true(screen._add_one("Shivan Dragon"), "any copy goes in")


## Every Label's and Button's text under [param node].
func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for child in node.get_children():
		out.append_array(_texts(child))
	return out
