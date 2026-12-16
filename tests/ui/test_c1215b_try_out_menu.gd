extends GameTest
## Campaign 2026-12-15b — THE TRY OUT MENU ([DuelTryMenu]): one more line at
## the foot of the Territory menu, `Try out: your side` / `Try out: <name>'s
## side`, that opens onto ten entries acting on the territory clicked.
##
## The owner's picks (2026-12-15): a listed feature; ALWAYS in a Test hands
## duel; in a single free-play duel of one person against the computer only
## while `Try out menu` is ticked behind the Duel Screen Options button (off
## by default); NEVER at a network table (host or guest), a hotseat, a match,
## a Gauntlet run, an adventure duel (Ironman or not), a sub-battle table, a
## demo or a replay. The first use marks the duel — `Try out used. This duel
## is not recorded.` — and removes its game record; every use writes its
## `Try out:` line. Each entry is an engine door (tests/unit/
## test_c1215b_try_out_doors.gd); the screen waits for the computer's
## thinking before it calls one, and says a refusal on the bar.

const ENTRIES := ["Put a card into play...", "Put a card into the hand...", "Draw a card",
	"Set life...", "Add mana", "Untap everything", "Show opponent's hand", "Win", "Lose",
	"Tie (draw)"]
const MANA := ["White", "Blue", "Black", "Red", "Green", "Colorless"]

var _scene_before: Node = null
var _owned: Array[Node] = []
var _row_before: Variant = null
var _records := ""


func before_each() -> void:
	super()
	_scene_before = get_tree().current_scene
	_row_before = Settings.get_value(DuelScreenOptions.TRY_OUT_KEY, null) \
		if Settings.has_value(DuelScreenOptions.TRY_OUT_KEY) else null
	Settings.clear_value(DuelScreenOptions.TRY_OUT_KEY)


func after_each() -> void:
	Ironman.duel_held = false
	for node in _owned:
		if is_instance_valid(node):
			node.queue_free()
	_owned.clear()
	get_tree().current_scene = _scene_before if is_instance_valid(_scene_before) else null
	if _row_before == null:
		Settings.clear_value(DuelScreenOptions.TRY_OUT_KEY)
	else:
		Settings.set_value(DuelScreenOptions.TRY_OUT_KEY, _row_before)
	if _records != "":
		for path in MpnArchive.files(_records):
			DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(_records)
		_records = ""
	g = null
	await get_tree().process_frame


# ---------------------------------------------------------------- helpers --

func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _computer_config() -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.player_names = ["Marton", "Cromer"]
	config.pace = 1000.0
	config.rng_seed = 4242
	config.first_player = 0
	return config


## A Test hands duel against the computer, in seat 0's first main phase.
func _test_duel(base: DuelConfig = null, script: Script = null) -> DuelScreen:
	var p := DuelPosition.new()
	for card_name in ["Forest", "Forest", "Grizzly Bears"]:
		p.add(0, DuelPosition.TABLE, card_name)
	p.add(0, DuelPosition.HAND, "Giant Growth")
	p.add(1, DuelPosition.TABLE, "Swamp")
	p.add(1, DuelPosition.HAND, "Terror")
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	var config := (base if base != null else _computer_config()).for_test(p, 4242)
	config.pace = 1000.0
	var screen: DuelScreen = script.new() if script != null \
		else load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(screen)
	await _frames(3)
	return screen


## A duel that IS the session, as the Magic Battle screen starts one (free
## play), made to stand in its first turn.
func _free_play(config: DuelConfig, as_scene := true) -> DuelScreen:
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	if as_scene:
		get_tree().root.add_child(screen)
		get_tree().current_scene = screen
		_owned.append(screen)
	else:
		add_child_autofree(screen)
	await _frames(3)
	_stand(screen)
	return screen


## The opening answered as a player answers it (`Go!`, play first, `Start
## the duel`), so the duel really stands in its first turn.
func _begin(screen: DuelScreen) -> void:
	for _round in 60:
		if screen.game.turn_number >= 1 and not screen.game.mulligan_open and not screen._toss_active:
			break
		for node in screen.find_children("*", "DuelIntro", true, false):
			(node as DuelIntro).go_pressed.emit()
		for words in [OpeningHand.PLAY_OR_DRAW["play_first"], OpeningHand.MULLIGAN["start"]]:
			var button := _button(screen, String(words))
			if button != null:
				button.pressed.emit()
		await wait_seconds(0.1)
	await _frames(3)


## Test-only: the table as it stands once the opening is over (the menu's
## table rule is what is under test, not the coin).
func _stand(screen: DuelScreen) -> void:
	screen._toss_active = false
	screen.game.mulligan_open = false
	if screen.game.turn_number < 1:
		screen.game.turn_number = 1


## The index of the Try out line on seat [param pid]'s Territory menu, -1
## when it is not there.
func _line(screen: DuelScreen, pid := 0) -> int:
	if screen._territory_menu == null:
		return -1
	screen._open_territory_menu(pid, Vector2(600, 300))
	var at := screen._territory_menu.get_item_index(DuelTryMenu.LINE_ID)
	screen._territory_menu.hide()
	return at


func _line_text(screen: DuelScreen, pid: int) -> String:
	screen._open_territory_menu(pid, Vector2(600, 300))
	var at := screen._territory_menu.get_item_index(DuelTryMenu.LINE_ID)
	var text := screen._territory_menu.get_item_text(at) if at >= 0 else ""
	screen._territory_menu.hide()
	return text


func _assert_never(screen: DuelScreen, why: String) -> void:
	_stand(screen)
	assert_true(screen.try_out().running(), "%s: the duel stands" % why)
	assert_ne(screen.try_out().table_refusal(), "", "%s: the table is refused" % why)
	assert_false(screen.try_out().offered(), "%s: not offered" % why)
	assert_eq(_line(screen, 0), -1, "%s: no line on seat 0's menu" % why)
	assert_eq(_line(screen, 1), -1, "%s: no line on seat 1's menu" % why)


func _choose(screen: DuelScreen, pid: int, entry: int) -> void:
	screen._territory_menu_pid = pid
	screen.try_out().chosen(DuelTryMenu.BASE + entry, pid)


func _logged(screen: DuelScreen, text: String) -> bool:
	for line in screen.game.log_lines:
		if String(line).contains(text):
			return true
	return false


func _button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text and (root as Button).is_visible_in_tree():
		return root
	for child in root.get_children():
		var found := _button(child, text)
		if found != null:
			return found
	return null


func _key(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	return key


# ----------------------------------------------------------- where it is --

func test_a_test_hands_duel_always_has_the_block() -> void:
	var screen := await _test_duel()
	assert_false(DuelScreenOptions.try_out_menu(), "the row is off")
	assert_eq(screen.try_out().table_refusal(), "")
	assert_true(screen.try_out().offered())
	assert_eq(_line_text(screen, 0), "Try out: your side")
	assert_eq(_line_text(screen, 1), "Try out: Cromer's side")
	screen._open_territory_menu(0, Vector2(600, 300))
	var menu := screen._territory_menu
	var at := menu.get_item_index(DuelTryMenu.LINE_ID)
	assert_eq(at, menu.item_count - 1, "the last line of the menu")
	assert_true(menu.is_item_separator(at - 1), "under a rule")
	var sub := menu.get_item_submenu_node(at)
	assert_not_null(sub, "it opens onto a submenu")
	var labels: Array = []
	for i in sub.item_count:
		if not sub.is_item_separator(i):
			labels.append(sub.get_item_text(i))
	assert_eq(labels, ENTRIES)
	var mana := sub.get_item_submenu_node(sub.get_item_index(DuelTryMenu.BASE + DuelTryMenu.Entry.MANA))
	assert_not_null(mana, "Add mana opens onto the colors")
	var colors: Array = []
	for i in mana.item_count:
		colors.append(mana.get_item_text(i))
	assert_eq(colors, MANA)
	menu.hide()


func test_free_play_against_the_computer_has_it_only_with_the_row_on() -> void:
	var screen := await _free_play(_computer_config())
	assert_eq(screen.try_out().table_refusal(), "switched off")
	assert_eq(_line(screen, 0), -1, "off by default: the menu is as it was")
	DuelScreenOptions.set_try_out_menu(true)
	assert_eq(screen.try_out().table_refusal(), "")
	assert_eq(_line_text(screen, 0), "Try out: your side")
	assert_eq(_line_text(screen, 1), "Try out: Cromer's side")
	DuelScreenOptions.set_try_out_menu(false)
	assert_eq(_line(screen, 1), -1)


func test_not_before_the_duel_has_begun_and_not_after_it_is_over() -> void:
	var screen := await _test_duel()
	screen._toss_active = true
	assert_false(screen.try_out().running())
	assert_eq(_line(screen, 0), -1, "not under the coin")
	screen._toss_active = false
	assert_ne(_line(screen, 0), -1)
	screen.game.lose_game(1, "a test")
	await _frames()
	assert_false(screen.try_out().running())
	assert_eq(_line(screen, 0), -1, "not after the end")


# ------------------------------------------------------- where it never is --

func test_never_in_a_duel_something_holds() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	# The same duel, not the session: held by a screen above it.
	var screen := await _free_play(_computer_config(), false)
	_assert_never(screen, "a held duel")


func test_never_at_a_hotseat() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	var private_config := DuelConfig.hotseat_default()
	private_config.hotseat_privacy = true
	_assert_never(await _free_play(private_config), "a private hotseat")
	_assert_never(await _free_play(DuelConfig.hotseat_default()), "an open hotseat")


func test_never_at_a_demo() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	var config := DuelConfig.demo_default()
	config.pace = 1000.0
	_assert_never(await _free_play(config), "the AI Demo")


func test_never_in_a_match() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	for length in [1, 3]:
		var config := _computer_config()
		config.best_of = length
		var runner: MatchScreen = load("res://game/match_screen.tscn").instantiate()
		runner.config = config
		get_tree().root.add_child(runner)
		get_tree().current_scene = runner
		_owned.append(runner)
		await _frames(3)
		assert_not_null(runner._duel, "the match's duel is up")
		_assert_never(runner._duel, "a match, best of %d" % length)


func test_never_in_a_gauntlet() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	var gauntlet: GauntletScreen = load("res://game/duel/gauntlet_screen.tscn").instantiate()
	var config := _computer_config()
	gauntlet.config = config
	gauntlet.opponent_paths = ["res://decks/big_green.deck"]
	gauntlet.options.best_of = 1
	gauntlet.options.ante = false
	gauntlet.options.your_deck = "res://decks/big_green.deck"
	get_tree().root.add_child(gauntlet)
	get_tree().current_scene = gauntlet
	_owned.append(gauntlet)
	await _frames(3)
	assert_not_null(gauntlet._match._duel, "the Gauntlet's duel is up")
	_assert_never(gauntlet._match._duel, "a Gauntlet run")


func test_never_in_an_adventure_duel_ironman_or_not() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().root.add_child(host)
	get_tree().current_scene = host
	_owned.append(host)
	var held := WorldDuels.host(host, _computer_config(), "Witch")
	await _frames(3)
	assert_not_null(held.duel, "the adventure's duel is up")
	_assert_never(held.duel, "an adventure duel")
	Ironman.duel_held = true
	_assert_never(held.duel, "an Ironman duel")
	# And the Ironman mark alone bars a table that would otherwise have it.
	var screen := await _free_play(_computer_config())
	assert_eq(screen.try_out().table_refusal(), "an Ironman duel")
	assert_eq(_line(screen, 0), -1)
	Ironman.duel_held = false
	assert_ne(_line(screen, 0), -1)


func test_never_at_a_sub_battle_table_nor_the_table_under_it() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	if not CardRegistry.has_card("Shahrazad"):
		CardPacks.set_enabled_many(CardPacks.available_ids(), false)
		pending("Shahrazad is not in this build's packs")
		return
	var screen := await _test_duel()
	assert_ne(_line(screen, 0), -1, "a test duel has the block")
	g = screen.game
	var spell := give_hand(0, "Shahrazad")
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	await _frames(3)
	var table := SubgameTable.table_of(screen)
	assert_not_null(table, "the sub-battle's table is up")
	if table != null:
		_assert_never(table, "the sub-battle's table")
		assert_eq(screen.try_out().table_refusal(), "a sub-battle", "the table under it")
		assert_eq(_line(screen, 0), -1)
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _lan_view(seat: int, hosting: bool) -> SgDuelView:
	var referee := SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)
	var room := {"id": "r1", "name": "Friendly duel", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": 1,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	viewport.add_child(screen)
	screen.present(room, true, false, hosting)
	return screen


func test_never_at_a_network_table_guest_or_host() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	for hosting in [false, true]:
		var screen := _lan_view(0, hosting)
		await _frames(3)
		assert_eq(screen.try_out().table_refusal(), "a network table",
			"hosting %s" % hosting)
		assert_false(screen.try_out().offered())
		assert_eq(_line(screen, 0), -1)
		assert_eq(_line(screen, 1), -1)
		# Even asked directly, nothing is done and nothing is sent.
		var sent: Array = []
		screen.action_requested.connect(func(action: Dictionary) -> void: sent.append(action))
		var life := screen.game.players[0].life
		_choose(screen, 0, DuelTryMenu.Entry.DRAW)
		_choose(screen, 0, DuelTryMenu.Entry.WIN)
		assert_true(sent.is_empty(), "nothing goes over the wire")
		assert_eq(screen.game.players[0].life, life)
		assert_false(screen.game.game_over)
		assert_false(screen.try_out().used)


func test_never_at_a_replay_table() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(MpnCodec.parse(FileAccess.get_file_as_string(
		"res://docs/mpn-examples/finished-game.mpn")))
	await _frames(3)
	var table: DuelScreen = player._table
	assert_not_null(table)
	assert_ne(table.try_out().table_refusal(), "")
	assert_false(table.try_out().offered())
	assert_eq(_line(table, 0), -1)


# ------------------------------------------------------------- the entries --

func test_an_entry_acts_on_the_side_clicked_and_marks_the_duel() -> void:
	var screen := await _test_duel()
	var game := screen.game
	assert_false(screen.try_out().used)
	assert_null(screen.find_child("TryOutMark", true, false), "no mark before a use")
	var hand := game.players[1].hand.size()
	_choose(screen, 1, DuelTryMenu.Entry.DRAW)
	await _frames()
	assert_eq(game.players[1].hand.size(), hand + 1, "the side clicked drew")
	assert_true(_logged(screen, "Try out: Cromer draws a card."))
	assert_true(screen.try_out().used)
	var mark := screen.find_child("TryOutMarkLine", true, false) as Label
	assert_not_null(mark, "the table wears the mark")
	assert_eq(mark.text, "Try out used. This duel is not recorded.")
	_choose(screen, 0, DuelTryMenu.Entry.UNTAP)
	_choose(screen, 0, DuelTryMenu.Entry.DRAW)
	await _frames()
	assert_eq(screen.find_children("TryOutMark", "", true, false).size(), 1, "one mark, however many uses")
	assert_true(_logged(screen, "Try out: Marton's cards untap."))
	assert_true(_logged(screen, "Try out: Marton draws a card."))


func test_add_mana_and_the_duels_end() -> void:
	var screen := await _test_duel()
	var game := screen.game
	screen._territory_menu_pid = 0
	screen.try_out().mana_chosen(MANA.find("Red"))
	screen.try_out().mana_chosen(MANA.find("Colorless"))
	assert_eq(game.players[0].mana_pool.total_of(Mtg.ManaColor.R), 1)
	assert_eq(game.players[0].mana_pool.total_of(Mtg.ManaColor.C), 1)
	# Win, Lose and Tie are the person's, whichever territory was clicked.
	_choose(screen, 1, DuelTryMenu.Entry.WIN)
	await _frames()
	assert_true(game.game_over)
	assert_eq(game.winner, 0)
	assert_true(_logged(screen, "Cromer loses: try out. Marton wins!"))


func test_lose_and_tie_end_it_the_other_ways() -> void:
	var screen := await _test_duel()
	_choose(screen, 0, DuelTryMenu.Entry.LOSE)
	assert_eq(screen.game.winner, 1)
	var second := await _test_duel()
	_choose(second, 0, DuelTryMenu.Entry.TIE)
	assert_true(second.game.game_over)
	assert_true(second.game.is_draw)


func test_a_refusal_is_said_on_the_bar_and_marks_nothing() -> void:
	var screen := await _test_duel()
	var game := screen.game
	game.awaiting_choice = PlayerChoice.new(PlayerChoice.Kind.YES_NO, 0, "a held question")
	var hand := game.players[0].hand.size()
	_choose(screen, 0, DuelTryMenu.Entry.DRAW)
	assert_eq(game.players[0].hand.size(), hand)
	assert_string_contains(screen._prompt_label.text, "Waiting for a choice")
	assert_false(screen.try_out().used, "a refused entry is not a use")
	assert_null(screen.find_child("TryOutMark", true, false))
	game.awaiting_choice = null


class Thinker:
	extends DuelScreen
	var settled := 0
	var hand_when_settled := -1

	func thinking() -> bool:
		return settled == 0

	func settle_thought() -> void:
		settled += 1
		hand_when_settled = game.players[0].hand.size()


func test_the_screen_waits_for_the_computers_thinking_before_a_door() -> void:
	var screen := await _test_duel(null, Thinker) as Thinker
	var hand := screen.game.players[0].hand.size()
	_choose(screen, 0, DuelTryMenu.Entry.DRAW)
	assert_eq(screen.settled, 1, "the thought was waited for")
	assert_eq(screen.hand_when_settled, hand, "before the door ran")
	assert_eq(screen.game.players[0].hand.size(), hand + 1)
	assert_null(screen.game.undo_log, "no search is open when a door runs")


func test_show_opponents_hand_is_a_tick_and_a_use() -> void:
	var config := _computer_config()
	var screen := await _test_duel(config)
	assert_true(screen.hidden_hands.has(1), "the computer's hand is hidden")
	_choose(screen, 0, DuelTryMenu.Entry.SHOW_HAND)
	assert_false(screen.hidden_hands.has(1), "shown")
	assert_true(_logged(screen, "Try out: Cromer's hand is shown."))
	assert_true(screen.try_out().used)
	screen._open_territory_menu(0, Vector2(600, 300))
	var sub := screen._territory_menu.get_item_submenu_node(
		screen._territory_menu.get_item_index(DuelTryMenu.LINE_ID))
	var at := sub.get_item_index(DuelTryMenu.BASE + DuelTryMenu.Entry.SHOW_HAND)
	assert_true(sub.is_item_checkable(at))
	assert_true(sub.is_item_checked(at), "ticked while shown")
	screen._territory_menu.hide()
	_choose(screen, 0, DuelTryMenu.Entry.SHOW_HAND)
	assert_true(screen.hidden_hands.has(1), "hidden again")


# -------------------------------------------------------------- the record --

func test_the_first_use_removes_the_game_record() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = _computer_config()
	get_tree().root.add_child(screen)
	get_tree().current_scene = screen
	_owned.append(screen)
	await _begin(screen)
	var game := screen.game
	assert_true(screen.try_out().offered(), "the duel stands, and has the block")
	_records = OS.get_user_data_dir().path_join("try_out_records_%d" % Time.get_ticks_usec())
	screen._public_archive = MpnArchive.new()
	assert_true(screen._public_archive.start(game, MpnArchive.metadata(game, "local", "", 1,
		["Marton", "Cromer"]), _records))
	var path: String = screen._public_archive.path
	assert_true(FileAccess.file_exists(path), "the record is being written")
	assert_true(screen.mpn_available())
	# A refused entry leaves it alone.
	game.awaiting_choice = PlayerChoice.new(PlayerChoice.Kind.YES_NO, 0, "a held question")
	_choose(screen, 0, DuelTryMenu.Entry.DRAW)
	assert_true(screen.mpn_available(), "a refusal removes nothing")
	game.awaiting_choice = null
	# The first use closes and removes it.
	game.priority_player = 0
	_choose(screen, 0, DuelTryMenu.Entry.UNTAP)
	assert_true(screen.try_out().used)
	assert_null(screen._public_archive, "the record is closed")
	assert_false(FileAccess.file_exists(path), "and removed")
	assert_false(screen.mpn_available())
	assert_true(MpnArchive.files(_records).is_empty(), "nothing for Past Games to list")
	# The duel's end offers no export. (Headless, the screen builds no End of
	# Duel window by itself; the test asks for it.)
	_choose(screen, 0, DuelTryMenu.Entry.WIN)
	await _frames(4)
	assert_true(game.game_over)
	screen._show_result_window("You won!")
	await _frames()
	assert_not_null(screen._over_dialog, "the End of Duel window is up")
	assert_null(_button(screen, "Export MPN"), "no Export MPN on it")
	assert_not_null(_button(screen, "OK"))
	assert_not_null(screen.find_child("TryOutMark", true, false), "the mark is still there")


## The control for the test above: a duel nothing was tried in keeps its
## record and offers the export.
func test_a_duel_nothing_was_tried_in_keeps_its_record() -> void:
	DuelScreenOptions.set_try_out_menu(true)
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = _computer_config()
	get_tree().root.add_child(screen)
	get_tree().current_scene = screen
	_owned.append(screen)
	await _begin(screen)
	var game := screen.game
	_records = OS.get_user_data_dir().path_join("try_out_records_%d" % Time.get_ticks_usec())
	screen._public_archive = MpnArchive.new()
	assert_true(screen._public_archive.start(game, MpnArchive.metadata(game, "local", "", 1,
		["Marton", "Cromer"]), _records))
	var path: String = screen._public_archive.path
	# The menu opened and closed, a window opened and cancelled: no use.
	assert_ne(_line(screen, 0), -1)
	_choose(screen, 0, DuelTryMenu.Entry.LIFE)
	await _frames()
	_button(screen, "Cancel").pressed.emit()
	await _frames()
	assert_false(screen.try_out().used)
	game.lose_game(1, "a test")
	await _frames(4)
	screen._show_result_window("You won!")
	await _frames()
	assert_true(FileAccess.file_exists(path), "the record stays")
	assert_not_null(_button(screen, "Export MPN"), "and the export is offered")
	assert_null(screen.find_child("TryOutMark", true, false))


# -------------------------------------------------------------- the picker --

func test_the_card_window_lists_the_pool_by_name_and_puts_the_card() -> void:
	var screen := await _test_duel()
	var game := screen.game
	_choose(screen, 1, DuelTryMenu.Entry.PLAY)
	await _frames()
	var tm := screen.try_out()
	assert_true(tm.window_open())
	assert_true(screen._modal_open(), "the duel waits under it")
	var title := screen.find_child("TryOutTitle", true, false) as Label
	assert_eq(title.text, "Pick a card to put into play: Cromer")
	var search := screen.find_child("TryOutSearch", true, false) as LineEdit
	var list := screen.find_child("TryOutList", true, false) as ItemList
	assert_eq(search.placeholder_text, "Search by name")
	assert_eq(get_viewport().gui_get_focus_owner(), search, "typing begins at once")
	# Only cards the switched-on packs hold, and only permanents for play.
	var pool := CardRegistry.all_names()
	for i in list.item_count:
		var meta: Variant = list.get_item_metadata(i)
		if meta != null:
			assert_true(pool.has(String(meta)), "%s is in the pool" % meta)
			assert_true(CardRegistry.get_card(String(meta)).is_permanent_type())
	search.text = "unholy str"
	search.text_changed.emit("unholy str")
	assert_eq(list.item_count, 1)
	assert_eq(list.get_item_text(0), "Unholy Strength")
	assert_true(list.is_item_disabled(0), "an Aura cannot simply arrive: greyed")
	assert_string_contains(list.get_item_tooltip(0), "Aura")
	search.text_submitted.emit("unholy str")
	assert_true(tm.window_open(), "Enter on a greyed card puts nothing")
	search.text = "serra angel"
	search.text_changed.emit("serra angel")
	assert_eq(list.get_item_text(0), "Serra Angel")
	assert_false(list.is_item_disabled(0))
	search.text_submitted.emit("serra angel")
	await _frames()
	assert_false(tm.window_open(), "Enter puts the card and closes")
	var found := false
	for inst in game.players[1].battlefield:
		found = found or inst.data.card_name == "Serra Angel"
	assert_true(found, "Serra Angel arrived on Cromer's side")
	assert_true(_logged(screen, "Try out: Serra Angel is put into play on Cromer's side."))
	assert_true(tm.used)


func test_the_card_window_by_the_keys() -> void:
	var screen := await _test_duel()
	var game := screen.game
	_choose(screen, 0, DuelTryMenu.Entry.HAND)
	await _frames()
	var tm := screen.try_out()
	var title := screen.find_child("TryOutTitle", true, false) as Label
	assert_eq(title.text, "Pick a card to put into hand: Marton")
	var search := screen.find_child("TryOutSearch", true, false) as LineEdit
	var list := screen.find_child("TryOutList", true, false) as ItemList
	search.text = "lightning"
	search.text_changed.emit("lightning")
	assert_gt(list.item_count, 0)
	# Down from the search line walks into the list.
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	search.gui_input.emit(down)
	assert_eq(get_viewport().gui_get_focus_owner(), list, "Down goes into the list")
	assert_false(list.get_selected_items().is_empty())
	# Escape puts the window away and nothing was put.
	var hand := game.players[0].hand.size()
	screen._on_escape()
	await _frames()
	assert_false(tm.window_open(), "Escape closes it")
	assert_false(screen.is_paused(), "and does not open the Pause window")
	assert_eq(game.players[0].hand.size(), hand)
	assert_false(tm.used)
	# Escape typed into the search line is the window's too.
	_choose(screen, 0, DuelTryMenu.Entry.HAND)
	await _frames()
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	(screen.find_child("TryOutSearch", true, false) as LineEdit).gui_input.emit(cancel)
	await _frames()
	assert_false(tm.window_open(), "Escape in the search line closes it")
	assert_false(screen.is_paused())
	# Enter on a row (the list's own activation) puts it.
	_choose(screen, 0, DuelTryMenu.Entry.HAND)
	await _frames()
	search = screen.find_child("TryOutSearch", true, false) as LineEdit
	list = screen.find_child("TryOutList", true, false) as ItemList
	search.text = "lightning bolt"
	search.text_changed.emit("lightning bolt")
	list.select(0)
	list.item_activated.emit(0)
	await _frames()
	assert_eq(game.players[0].hand.back().data.card_name, "Lightning Bolt")
	assert_true(_logged(screen, "Try out: Lightning Bolt is put into Marton's hand."))


## Found in the campaign's own picture: Enter on a row put the card AND, the
## window gone from the tree before the key was taken, reached the table as
## Done — the player's priority was passed with the card.
func test_enter_in_a_window_is_not_the_tables_done() -> void:
	var screen := await _test_duel()
	var game := screen.game
	assert_eq(game.priority_player, 0)
	var step := game.current_step()
	# Enter on a row of the list.
	_choose(screen, 0, DuelTryMenu.Entry.HAND)
	await _frames()
	var search := screen.find_child("TryOutSearch", true, false) as LineEdit
	var list := screen.find_child("TryOutList", true, false) as ItemList
	search.text = "lightning bolt"
	search.text_changed.emit("lightning bolt")
	list.grab_focus()
	list.select(0)
	await _tap(KEY_ENTER)
	await _frames(3)
	assert_false(screen.try_out().window_open(), "the row was put")
	assert_eq(game.players[0].hand.back().data.card_name, "Lightning Bolt")
	assert_eq(game.priority_player, 0, "the key was the window's: priority was not passed")
	assert_eq(game.current_step(), step)
	# Enter in the search line.
	_choose(screen, 0, DuelTryMenu.Entry.HAND)
	await _frames()
	search = screen.find_child("TryOutSearch", true, false) as LineEdit
	search.text = "giant growth"
	search.text_changed.emit("giant growth")
	search.grab_focus()
	await _tap(KEY_ENTER)
	await _frames(3)
	assert_false(screen.try_out().window_open())
	assert_eq(game.players[0].hand.back().data.card_name, "Giant Growth")
	assert_eq(game.priority_player, 0, "nor from the search line")
	assert_eq(game.current_step(), step)
	# Enter in the life window's field.
	_choose(screen, 0, DuelTryMenu.Entry.LIFE)
	await _frames()
	var field := (screen.find_child("TryOutLife", true, false) as SpinBox).get_line_edit()
	field.text = "9"
	field.text_changed.emit("9")
	field.grab_focus()
	await _tap(KEY_ENTER)
	await _frames(3)
	assert_false(screen.try_out().window_open())
	assert_eq(game.players[0].life, 9)
	assert_eq(game.priority_player, 0, "nor from the life field")
	assert_eq(game.current_step(), step)


func test_the_life_window() -> void:
	var screen := await _test_duel()
	_choose(screen, 1, DuelTryMenu.Entry.LIFE)
	await _frames()
	assert_true(screen.try_out().window_open())
	var words := screen.find_child("TryOutLifeWords", true, false) as Label
	assert_eq(words.text, "Set Cromer's life to:")
	var spin := screen.find_child("TryOutLife", true, false) as SpinBox
	assert_eq(int(spin.value), 20, "it opens on the life it is")
	assert_eq(int(spin.min_value), 1)
	assert_eq(int(spin.max_value), 999)
	spin.value = 7
	_button(screen, "OK").pressed.emit()
	await _frames()
	assert_false(screen.try_out().window_open())
	assert_eq(screen.game.players[1].life, 7)
	assert_true(_logged(screen, "Try out: Cromer's life is set to 7."))
	# A number typed and not entered is the number OK sets.
	_choose(screen, 0, DuelTryMenu.Entry.LIFE)
	await _frames()
	var field := (screen.find_child("TryOutLife", true, false) as SpinBox).get_line_edit()
	field.text = "12"
	field.text_changed.emit("12")
	_button(screen, "OK").pressed.emit()
	await _frames()
	assert_eq(screen.game.players[0].life, 12)
	# Cancel sets nothing.
	_choose(screen, 0, DuelTryMenu.Entry.LIFE)
	await _frames()
	(screen.find_child("TryOutLife", true, false) as SpinBox).value = 3
	_button(screen, "Cancel").pressed.emit()
	await _frames()
	assert_eq(screen.game.players[0].life, 12)


# ------------------------------------------------------- the keys, the pad --

func _tap(code: Key) -> void:
	for down in [true, false]:
		var key := _key(code)
		key.pressed = down
		Input.parse_input_event(key)
	await _frames(2)


func _pad(button: JoyButton) -> void:
	for down in [true, false]:
		var press := InputEventJoypadButton.new()
		press.device = 0
		press.button_index = button
		press.pressed = down
		Input.parse_input_event(press)
	await _frames(2)


## Walk the open Territory menu to its Try out line, into the submenu, down
## to `Draw a card` and choose it — by the keyboard's arrows and Enter, or
## by a pad's D-pad and A: the engine's own menu walk, which is how every
## other line of the menu is reached.
func _walk_to_draw(by_pad: bool) -> void:
	var screen := await _test_duel()
	var game := screen.game
	var hand := game.players[1].hand.size()
	screen._open_territory_menu(1, Vector2(600, 60))
	await _frames(2)
	var menu := screen._territory_menu
	assert_true(menu.visible, "the menu is up")
	var line := menu.get_item_index(DuelTryMenu.LINE_ID)
	var sub := menu.get_item_submenu_node(line)
	var guard := 0
	while menu.get_focused_item() != line and guard < 60:
		if by_pad:
			await _pad(JOY_BUTTON_DPAD_DOWN)
		else:
			await _tap(KEY_DOWN)
		guard += 1
	assert_eq(menu.get_focused_item(), line, "Down reaches the Try out line")
	if by_pad:
		await _pad(JOY_BUTTON_DPAD_RIGHT)
	else:
		await _tap(KEY_RIGHT)
	assert_true(sub.visible, "Right opens the submenu")
	var draw := sub.get_item_index(DuelTryMenu.BASE + DuelTryMenu.Entry.DRAW)
	guard = 0
	while sub.get_focused_item() != draw and guard < 20:
		if by_pad:
			await _pad(JOY_BUTTON_DPAD_DOWN)
		else:
			await _tap(KEY_DOWN)
		guard += 1
	assert_eq(sub.get_focused_item(), draw, "Down reaches Draw a card")
	if by_pad:
		await _pad(JOY_BUTTON_A)
	else:
		await _tap(KEY_ENTER)
	await _frames(2)
	assert_eq(game.players[1].hand.size(), hand + 1, "the entry was chosen: Cromer drew")
	assert_false(menu.visible, "and the menus closed on the choice")
	assert_true(screen.try_out().used)
	assert_eq(game.priority_player, 0, "the choosing key was the menu's, not the table's Done")
	assert_eq(game.current_step(), Mtg.Step.MAIN1)


func test_the_keys_walk_into_the_submenu() -> void:
	await _walk_to_draw(false)


func test_the_pad_walks_into_the_submenu() -> void:
	await _walk_to_draw(true)


# ----------------------------------------------------------------- the row --

func test_the_duel_screen_options_row() -> void:
	assert_false(DuelScreenOptions.TRY_OUT_DEFAULT, "off by default")
	assert_false(DuelScreenOptions.try_out_menu())
	var window := DuelScreenOptions.window()
	add_child_autofree(window)
	await _frames()
	var row := window.find_child("TryOutMenu", true, false) as CheckBox
	assert_not_null(row, "the row is behind the Duel Screen Options button")
	assert_eq(row.text, "Try out menu")
	assert_false(row.button_pressed)
	assert_string_contains(row.tooltip_text, "not recorded")
	row.button_pressed = true
	assert_true(DuelScreenOptions.try_out_menu(), "ticking writes the key")
	assert_true(bool(Settings.get_value(DuelScreenOptions.TRY_OUT_KEY, false)))
	row.button_pressed = false
	assert_false(DuelScreenOptions.try_out_menu())
