extends GutTest
## Needs the imported 1997 skin (assets/original) — run_tests.sh leaves this
## script out, by name, where there is none.
## THE REST OF THE RIGHT-CLICK MENUS — `docs/duel-todo.md` §6.12, and the
## last live entries of `@MENU_TERRITORY` (§6.3).
##
## The tables and the evidence behind each entry are in [CardMenu]; these
## tests pin that each menu is COMPLETE (the original greys what it cannot
## offer rather than shortening its menu), that the live entries do what
## the help file says they do, and that the gesture that opens the card
## menu is the one `Duel.hlp` describes.


var screen: DuelScreen
## The player's own value of each persisted key this script writes (null
## when their file had none), put back after every test.
var _saved: Dictionary = {}


func _persisted_keys() -> Array[String]:
	var keys: Array[String] = []
	for row in DuelOptions.MENU_TOGGLES:
		keys.append(String(row["key"]))
	keys.append("ExpandTextBoxOnBigCard")
	keys.append(CombatWindow.POS_SETTING)
	return keys


func before_each() -> void:
	Settings.clear_value(ArrangeButton.KEPT_MINE)   # kept between duels (issue #37)
	Settings.clear_value(ArrangeButton.KEPT_THEIRS)
	# Remember-and-restore, never write-the-default-back: these are
	# persisted settings, and writing a default into user://settings.cfg
	# MATERIALISES it there for a player whose file never had the key
	# (Settings.clear_value exists for exactly that — see
	# test_game_audio.gd). Each test still starts from the defaults.
	_saved = {}
	for key in _persisted_keys():
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	for row in DuelOptions.MENU_TOGGLES:
		Settings.set_value(String(row["key"]), row["default"])
	Settings.set_value("ExpandTextBoxOnBigCard", false)


func after_each() -> void:
	Settings.clear_value(ArrangeButton.KEPT_MINE)   # kept between duels (issue #37)
	Settings.clear_value(ArrangeButton.KEPT_THEIRS)
	for key in _persisted_keys():
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])


func _put(pid: int, card_name: String, sick := false) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name),
		g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = sick
	return inst


func _labels(menu: PopupMenu) -> Array:
	var out: Array = []
	for i in menu.item_count:
		out.append(menu.get_item_text(i))
	return out


# ------------------------------------------------------------- the tables --

func test_the_small_card_menu_is_the_1997_table_verbatim() -> void:
	# `@MENU_SMALLCARD`, UIStrings.txt:936, eight entries in order.
	var bear := _put(0, "Grizzly Bears")
	screen._open_card_menu(bear, Vector2.ZERO)
	assert_eq(_labels(screen._card_menu), [
		"Original type", "Show full card", "View in full card",
		"Don't auto tap this card", "Show ID tags", "Show invisible effects",
		"Show all cards' summoning sickness", "Help...",
	])
	screen._card_menu.hide()


func test_the_library_menu_is_the_1997_table() -> void:
	var mine := screen._viewing_seat()
	screen._open_library_menu(mine, Vector2.ZERO)
	assert_eq(_labels(screen._library_menu),
		["Count library cards", "Your deck...", "Help..."],
		"@MENU_LIBRARY, :878, and on your own library the deck [ours] (issue #59)")
	screen._library_menu.hide()
	screen._open_library_menu(1 - mine, Vector2.ZERO)
	assert_eq(_labels(screen._library_menu),
		["Count library cards", "Help..."], "the opponent's: the 1997 table")
	screen._library_menu.hide()


func test_the_hand_menu_is_help_and_nothing_else() -> void:
	# And the gesture reaches it: a right-click on a hand WINDOW must not
	# fall through to the territory underneath, which would open a menu
	# about the wrong thing.
	for row in screen._hand_rows:
		assert_true(row.gui_input.get_connections().size() > 0,
			"the hand window listens for the mini-menu")
	screen._open_hand_menu(Vector2.ZERO)
	assert_eq(_labels(screen._hand_menu), ["Help..."], "@MENU_HAND, :874")
	# Live since 2026-10-13: the hand's mini help (the duel's Help... no
	# longer greys; tests/ui/test_c2_f_minihelp_menus.gd).
	assert_false(screen._hand_menu.is_item_disabled(0))
	screen._hand_menu.hide()


func test_the_mana_pool_menu_lists_seven_spends_and_greys_them_all() -> void:
	# `@MENU_MANAPOOL`, :890. The seventh column is `artifact` — the
	# original tracked restricted artifact mana as a pool of its own,
	# which is exactly our ManaPool restricted pool.
	screen._open_mana_menu(Vector2.ZERO)
	assert_eq(_labels(screen._mana_menu), [
		"Spend 1 mana: black", "Spend 1 mana: blue", "Spend 1 mana: green",
		"Spend 1 mana: red", "Spend 1 mana: white",
		"Spend 1 mana: colorless", "Spend 1 mana: artifact", "Help...",
	])
	for i in screen._mana_menu.item_count:
		if screen._mana_menu.get_item_text(i) == "Help...":
			# Live since 2026-10-13: the pool's mini help says why.
			assert_false(screen._mana_menu.is_item_disabled(i), "Help... is live")
			continue
		assert_true(screen._mana_menu.is_item_disabled(i),
			"nothing to spend INTO until a cost can be held open")
	screen._mana_menu.hide()


func test_the_full_card_menu_is_the_showcases_own() -> void:
	screen._open_full_card_menu(Vector2.ZERO)
	assert_eq(_labels(screen._full_card_menu),
		["Expand text box", "Help for this card...", "Help..."])
	screen._full_card_menu.hide()


func test_the_attack_window_menu_flips_with_the_window() -> void:
	# `@MENU_ATTACK` / `@MENU_MINIMIZEDATTACK` (:841, :846) — two of the
	# four menus §6.12's own table left out entirely.
	screen._combat_minimized = false
	screen._open_attack_menu(Vector2.ZERO)
	assert_eq(_labels(screen._attack_menu), ["Minimize", "Help..."])
	screen._attack_menu.hide()
	screen._combat_minimized = true
	screen._open_attack_menu(Vector2.ZERO)
	assert_eq(_labels(screen._attack_menu), ["Restore", "Help..."])
	screen._attack_menu.hide()


func test_the_spell_chain_menus_are_the_1997_pair_and_live() -> void:
	# The other two of the four §6.12 missed. Live since the polish pass of
	# 2026-10-28: the chain's title band minimizes it
	# (tests/ui/test_p3_spell_chain_window.gd). (The menu opens on the
	# chain's band since 2026-10-13, for its live Help... —
	# tests/ui/test_c2_f_minihelp_menus.gd.)
	assert_eq(CardMenu.SPELL_CHAIN[0]["label"], "Minimize")
	assert_eq(CardMenu.MINIMIZED_SPELL_CHAIN[0]["label"], "Restore")
	assert_true(bool(CardMenu.SPELL_CHAIN[0]["live"]))
	assert_true(bool(CardMenu.MINIMIZED_SPELL_CHAIN[0]["live"]))


# ------------------------------------------------------- the live entries --

func test_count_library_cards_prints_the_exact_number() -> void:
	# "The number of cards left in your library is represented inexactly,
	# as in real life. If you must know, you can right-click on a library."
	var count: int = screen.game.players[0].library.size()
	screen._open_library_menu(0, Vector2.ZERO)
	screen._on_library_menu_chosen(0)
	assert_string_contains(screen._prompt_label.text, str(count))
	assert_string_contains(screen._prompt_label.text, "library")


func test_show_full_card_docks_the_card_in_the_showcase() -> void:
	var bear := _put(1, "Grizzly Bears")
	screen._open_card_menu(bear, Vector2.ZERO)
	screen._on_card_menu_chosen(1)
	assert_eq(screen._card_preview._name_label.text, "Grizzly Bears")


func test_expand_text_box_grows_the_showcases_text_area() -> void:
	# FROM AN EXPLICIT STATE, not from the default. `before_each` writes
	# the setting false, but the Showcase read it when the screen was
	# BUILT — a line above — so what the widget holds and what the file
	# holds can differ at this point. The toggle is what is under test;
	# the default has its own test below.
	screen._card_preview.set_text_expanded(false)
	screen._open_full_card_menu(Vector2.ZERO)
	screen._on_full_card_menu_chosen(0)
	assert_true(screen._card_preview.text_is_expanded())
	assert_true(CardPreview.expand_wanted(),
		"and it is remembered — 'These settings are retained'")
	screen._on_full_card_menu_chosen(0)
	assert_false(screen._card_preview.text_is_expanded(), "and toggles off")


func test_the_text_box_does_not_expand_by_default() -> void:
	# THE 1997 FRAMING IS THE DEFAULT. The box the original draws is part
	# of how a card looks, so a build that grew it unasked would be
	# showing the player something MicroProse never did. What "off" costs
	# is measured: 209 of 897 cards drop a font step and seven clip even
	# then — and one click on the Showcase's toggle takes all of them
	# whole. The defect the 2026-09-05 playtest found was the missing
	# DOOR, not the default.
	Settings.clear_value(CardPreview.EXPAND_SETTING)
	assert_false(CardPreview.expand_wanted(),
		"absence of the key means the original's own framing")
	assert_eq(CardPreview.EXPAND_SETTING, "ExpandTextBoxOnBigCard",
		"and it is the 1997 executable's own key, so a player's file "
		+ "written by either door means the same thing")


# ------------------------------------------------- the three display toggles --

func test_show_id_tags_writes_the_instance_id_on_the_card() -> void:
	# "toggles the display of each card's unique ID code. This can be
	# useful when you need to determine exactly which of several otherwise
	# identical cards is the target of a specific spell or effect."
	var bear := _put(0, "Grizzly Bears")
	var card := MiniCard.new(bear)
	add_child_autofree(card)
	assert_false(card._id_tag.visible, "off by default")
	DuelOptions.set_toggle("ShowIDTagsOnCards", true)
	card.refresh()
	assert_true(card._id_tag.visible)
	assert_eq(card._id_tag.text, str(bear.id))


func test_summoning_sickness_is_creatures_only_until_all_cards_is_on() -> void:
	# `ShowAllCardsSummonSickness` — the exe's own key, and it is what the
	# entry means: not on/off for the spiral, but whether the mark reaches
	# permanents that are not creatures. §6.3 read it the other way.
	var mine := _put(0, "Mishra's Factory", true)
	screen.game.recalculate()
	assert_true(mine.summoning_sick, "the engine marks every permanent")
	var card := MiniCard.new(mine)
	add_child_autofree(card)
	assert_false(card._sick_spiral.visible, "a land is not marked by default")
	DuelOptions.set_toggle("ShowAllCardsSummonSickness", true)
	card.refresh()
	assert_true(card._sick_spiral.visible, "…and is once all cards are")


func test_a_creature_is_marked_either_way() -> void:
	var bear := _put(0, "Grizzly Bears", true)
	screen.game.recalculate()
	var card := MiniCard.new(bear)
	add_child_autofree(card)
	assert_true(card._sick_spiral.visible)


func test_show_invisible_effects_is_listed_and_live() -> void:
	# The original's "temporary yellow cards that pop up all the time" are
	# drawn since 2026-12-15 ([EffectCards]), so the entry that was shown
	# dark is a live check item, off at first.
	assert_true(DuelOptions.menu_toggle_live("ShowInvisibleEffectCards"))
	var bear := _put(0, "Grizzly Bears")
	screen._open_card_menu(bear, Vector2.ZERO)
	var at := screen._card_menu.get_item_index(5)
	assert_eq(screen._card_menu.get_item_text(at), "Show invisible effects")
	assert_false(screen._card_menu.is_item_disabled(at))
	assert_false(screen._card_menu.is_item_checked(at), "off by default")
	screen._card_menu.hide()


func test_a_toggle_flips_from_either_menu() -> void:
	var bear := _put(0, "Grizzly Bears")
	screen._open_card_menu(bear, Vector2.ZERO)
	screen._on_card_menu_chosen(4)          # Show ID tags
	assert_true(DuelOptions.toggle("ShowIDTagsOnCards"))
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 3)
	assert_false(DuelOptions.toggle("ShowIDTagsOnCards"), "and back off")


# ----------------------------------------------- the Ctrl accelerators --
# `Show ID tags\tCtrl+T`, `Show invisible effects\tCtrl+I`, `Show all
# cards' summoning sickness\tCtrl+U` (`UIStrings.txt:927-929`), §6.3a.

func _key(keycode: Key, ctrl := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.ctrl_pressed = ctrl
	return event


func test_ctrl_t_flips_the_id_tag_setting() -> void:
	assert_false(DuelOptions.toggle("ShowIDTagsOnCards"))
	screen._unhandled_key_input(_key(KEY_T, true))
	assert_true(DuelOptions.toggle("ShowIDTagsOnCards"), "on")
	screen._unhandled_key_input(_key(KEY_T, true))
	assert_false(DuelOptions.toggle("ShowIDTagsOnCards"), "and off again")
	screen._unhandled_key_input(_key(KEY_U, true))
	assert_true(DuelOptions.toggle("ShowAllCardsSummonSickness"), "Ctrl+U too")
	# The menu opened afterwards shows the new state: it caches nothing.
	var bear := _put(0, "Grizzly Bears")
	screen._open_card_menu(bear, Vector2.ZERO)
	var at := screen._card_menu.get_item_index(6)
	assert_true(screen._card_menu.is_item_checked(at))
	assert_eq(screen._card_menu.get_item_accelerator(at),
		(KEY_MASK_CTRL | KEY_U) as Key, "and advertises the key it honours")
	assert_eq(screen._card_menu.get_item_accelerator(
		screen._card_menu.get_item_index(5)), (KEY_MASK_CTRL | KEY_I) as Key,
		"and so does `Show invisible effects`, live since 2026-12-15")
	screen._card_menu.hide()


func test_ctrl_i_flips_the_effect_cards() -> void:
	assert_true(DuelOptions.menu_toggle_live("ShowInvisibleEffectCards"))
	assert_false(DuelOptions.toggle("ShowInvisibleEffectCards"), "off at first")
	screen._unhandled_key_input(_key(KEY_I, true))
	assert_true(DuelOptions.toggle("ShowInvisibleEffectCards"), "on")
	screen._unhandled_key_input(_key(KEY_I, true))
	assert_false(DuelOptions.toggle("ShowInvisibleEffectCards"), "and off again")


func test_a_bare_t_does_not_flip_anything() -> void:
	screen._unhandled_key_input(_key(KEY_T))
	screen._unhandled_key_input(_key(KEY_U))
	assert_false(DuelOptions.toggle("ShowIDTagsOnCards"))
	assert_false(DuelOptions.toggle("ShowAllCardsSummonSickness"))


func test_an_accelerator_is_ignored_while_a_dialog_is_open() -> void:
	# A modal centre popup owns the keyboard, and so does one of the
	# duel's own windows — here the concede question, which is not in
	# `_modal_open()` (Return must keep answering it) but is a window.
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 8)
	assert_not_null(screen._concede_dialog)
	screen._unhandled_key_input(_key(KEY_T, true))
	assert_false(DuelOptions.toggle("ShowIDTagsOnCards"),
		"not while the player is answering a window")
	screen._concede_dialog.dismiss()
	await get_tree().process_frame
	screen._unhandled_key_input(_key(KEY_T, true))
	assert_true(DuelOptions.toggle("ShowIDTagsOnCards"),
		"the moment the window is gone")


# ----------------------------------------------------------------- concede --

func test_concede_asks_before_it_gives_up() -> void:
	# "Concede announces to your opponent that you're giving up, accepting
	# a loss rather than continue this duel. You must confirm this
	# decision." The confirmation is the table's own entry 25.
	assert_eq(TerritoryMenu.CONCEDE_CONFIRM, "Yes, I'm sure")
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 8)
	assert_not_null(screen._concede_dialog, "the confirmation is up")
	assert_false(screen.game.game_over, "and nothing has happened yet")
	screen._concede_dialog.dismiss()
	assert_false(screen.game.game_over, "backing out keeps the duel")


func test_confirming_concede_loses_the_duel() -> void:
	# The seat the menu speaks for: on this bare two-human table, the one
	# deciding (the bug campaign c12, h4-4) — whoever the coin made first.
	var seat := screen._concede_seat()
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 8)
	screen._confirm_concede()
	assert_true(screen.game.game_over)
	assert_eq(screen.game.winner, screen.game.opponent_of(seat))
	assert_true(screen.game.players[seat].has_lost)


# ------------------------------- whose territory was clicked (2026-09-02) --

func test_concede_from_the_other_territory_concedes_that_seat() -> void:
	# At a hotseat both halves are human, and the menu the second player
	# opened by right-clicking THEIR territory used to concede seat 0's
	# duel — _human_seat() answers 0 whenever seat 0 is human. The seat
	# whose territory was clicked is the one that gives up.
	screen._open_territory_menu(1, Vector2.ZERO)
	assert_eq(screen._territory_menu_pid, 1)
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 8)
	screen._confirm_concede()
	assert_true(screen.game.game_over)
	assert_eq(screen.game.winner, 0, "seat 1 gave up, so seat 0 won")
	assert_true(screen.game.players[1].has_lost)
	assert_false(screen.game.players[0].has_lost)


func test_arrange_my_cards_from_the_other_territory_arranges_that_half() -> void:
	# "My cards" from the second player's own half are the second
	# player's, for the same reason.
	screen._open_territory_menu(1, Vector2.ZERO)
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 0)
	assert_true(screen._arranged[1], "the half that was clicked")
	assert_false(screen._arranged[0], "and not seat 0's")


# ---------------------------------- the combat window moves, and remembers --
#
# *"Battle window should be movable as it can occlude cards the player
# wants to designate as attackers or blockers."* (playtest, 2026-09-05)
#
# A window that hides the thing it is asking you to click is worse than
# one you have to move. The gesture is the era's own: `Duel.hlp`, topic
# **Hands**, binds "click and drag on the bar at the top of the window",
# and this window has the same bar in the same place.


func test_the_combat_windows_bar_is_a_drag_handle() -> void:
	var win := screen._combat_window
	assert_not_null(win, "the duel builds one")
	var bar := _first_child_of_type(win, "PanelContainer")
	assert_not_null(bar, "it has a title bar")
	assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_STOP,
		"the bar takes the press — a PASS filter would let it fall through")
	assert_true(bar.gui_input.is_connected(win._on_bar_input),
		"…and the press reaches the drag")


func test_dragging_moves_it_and_remembers_where() -> void:
	var win := screen._combat_window
	Settings.clear_value(CombatWindow.POS_SETTING)
	win.position = Vector2(200, 200)
	# A press, a real move, a release — the shape the handler expects.
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	win._on_bar_input(down)
	assert_true(win._dragging, "the press started a drag")
	win._drag_moved = true
	win._drag_offset = Vector2.ZERO
	win.position = Vector2(320, 260)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	win._on_bar_input(up)
	assert_false(win._dragging, "the release ended it")
	assert_true(Settings.has_value(CombatWindow.POS_SETTING),
		"and the position is remembered, like the hand's is")
	Settings.clear_value(CombatWindow.POS_SETTING)


func test_it_cannot_be_dragged_off_the_screen() -> void:
	# A window dragged past the viewport cannot be dragged back, so the
	# bar always stays reachable.
	var win := screen._combat_window
	var room := win.get_viewport_rect().size
	for wild in [Vector2(-9000, -9000), Vector2(9000, 9000)]:
		win.position = wild
		win._clamp_on_screen()
		assert_lt(win.position.x, room.x, "its left edge stays on screen")
		assert_gte(win.position.y, 0.0, "and its bar never goes above the top")
		assert_lt(win.position.y, room.y, "…nor below the bottom")


func test_an_untouched_window_keeps_the_screens_own_placement() -> void:
	# Absence of the key means "wherever the screen puts it" — a player
	# who never moved it is not pinned to someone else's resolution.
	Settings.clear_value(CombatWindow.POS_SETTING)
	var win := screen._combat_window
	var where := win.position
	win.restore_position()
	assert_eq(win.position, where, "nothing stored, nothing moved")


func _first_child_of_type(node: Node, type_name: String) -> Control:
	for child in node.get_children():
		if child.get_class() == type_name:
			return child
	return null


func test_the_bar_follows_the_events_position_not_the_os_pointer() -> void:
	# A finger on the touch layer moves no OS pointer, so the bar reads
	# the event (2026-09-07) — the same number under a mouse.
	var win := screen._combat_window
	Settings.clear_value(CombatWindow.POS_SETTING)
	win.position = Vector2(200, 200)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.global_position = Vector2(250, 210)
	win._on_bar_input(down)
	assert_eq(win._drag_offset, Vector2(50, 10), "the grip, from the press")
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.global_position = Vector2(400, 300)
	win._on_bar_input(move)
	assert_eq(win.position, Vector2(350, 290), "the window under the grip")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.global_position = Vector2(400, 300)
	win._on_bar_input(up)
	assert_false(win._dragging)
	Settings.clear_value(CombatWindow.POS_SETTING)
