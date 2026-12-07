extends GutTest
## THE WINDOW'S CLOSE DURING AN IRONMAN DUEL ASKS (smoothness campaign
## 2026-12-07, duel 6 — the same as smoothadv 6).
##
## Pause → `Exit game` asks first under Ironman (the bug campaign of the
## same day): quitting leaves the duel unfinished, and the next load
## settles it as lost. The window's own close — the title bar's X, Alt+F4,
## Cmd+Q — is the same one click, and it quit at once. Now, on a desktop,
## the duel screen holds the window's close while an Ironman duel is played
## and asks the same question in the same window; a yes quits as before.
## On the duel's end or with the screen gone, the close is the game's own
## again — handed back exactly as it was found. Nothing changes outside a
## held Ironman duel. (Android's back and home, and a killed process, are
## not this notification; a desktop build is what the suite runs as.)

const LEAVE_WORDS := "Concede the duel to the Test Beast? It counts as a loss: your ante is lost."

var _policy_before := true


## A held duel that counts its ends of the process instead of ending it.
class ClosingScreen:
	extends DuelScreen
	var ends := 0

	func _end_process() -> void:
		ends += 1


func before_each() -> void:
	_policy_before = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = true


func after_each() -> void:
	Ironman.duel_held = false
	await get_tree().process_frame
	get_tree().auto_accept_quit = _policy_before


func _screen(ironman := true, held := true, autofree := true) -> ClosingScreen:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 93100
	var screen := ClosingScreen.new()
	screen.config = config
	if held:
		screen.leave_title = WorldDuels.LEAVE_TITLE
		screen.leave_question = LEAVE_WORDS
		screen.menu_question = WorldDuels.MENU_IRONMAN
		screen.quit_question = WorldDuels.quit_words(WorldDuels.MENU_IRONMAN)
		screen.leave_label = WorldDuels.LEAVE_LABEL
	# As the adventure holds it: marked before the duel screen is built.
	Ironman.duel_held = ironman
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if autofree:
		add_child_autofree(screen)
	else:
		add_child(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _texts(node: Node) -> String:
	var out := ""
	for child in node.find_children("*", "Label", true, false):
		out += (child as Label).text + "\n"
	return out


func test_the_close_asks_under_ironman_and_cancel_plays_on() -> void:
	var screen := await _screen()
	assert_false(screen.game.game_over, "control: the duel is played")
	assert_false(get_tree().auto_accept_quit, "the duel holds the window's close")
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_true(screen.leave_question_open(), "the close asks")
	assert_eq(screen.ends, 0, "and does not quit")
	var texts := _texts(screen._leave_dialog)
	assert_string_contains(texts, WorldDuels.quit_words(WorldDuels.MENU_IRONMAN),
		"Pause → Exit game's own question")
	assert_string_contains(texts, DuelPause.ENTRIES[DuelPause.Action.QUIT], "under its title")
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(screen.find_children("*", "OriginalDialog", true, false).size(), 1,
		"a second close asks nothing more: one question")
	screen._cancel_leave()
	assert_false(screen.leave_question_open())
	assert_eq(screen.ends, 0)
	assert_false(screen.game.game_over, "the duel goes on")
	assert_false(get_tree().auto_accept_quit, "and still holds the close")


func test_a_yes_quits_once() -> void:
	var screen := await _screen()
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_true(screen.leave_question_open())
	# The real quit: the close it sends round every holder is not asked again.
	screen._confirm_leave()
	assert_eq(screen.ends, 1, "a yes quits")
	assert_false(screen.leave_question_open(), "nothing asked again")
	assert_true(get_tree().auto_accept_quit, "the window's close handed back")


func test_the_pause_window_gives_way_to_the_question() -> void:
	var screen := await _screen()
	screen._open_pause()
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(screen.is_paused(), "the Pause window closes")
	assert_true(screen.leave_question_open(), "and the question asks")
	screen._cancel_leave()


func test_the_duel_s_end_hands_the_close_back() -> void:
	var screen := await _screen()
	assert_false(get_tree().auto_accept_quit, "control: held")
	screen.game.concede(1)
	assert_true(screen.game.game_over, "control: decided")
	assert_true(get_tree().auto_accept_quit, "the duel over: the close is the game's own again")
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(screen.leave_question_open(), "nothing asked")


func test_the_screen_leaving_hands_the_close_back() -> void:
	var screen := await _screen(true, true, false)
	assert_false(get_tree().auto_accept_quit, "control: held")
	remove_child(screen)
	assert_true(get_tree().auto_accept_quit, "handed back as the screen goes")
	screen.free()


func test_nothing_changes_without_ironman() -> void:
	var screen := await _screen(false)
	screen._refresh()
	assert_true(get_tree().auto_accept_quit, "not Ironman: the close is the game's own")
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(screen.leave_question_open())
	assert_eq(screen.ends, 0, "the screen does not answer it")


func test_nothing_changes_for_a_duel_nobody_holds() -> void:
	var screen := await _screen(true, false)
	screen._refresh()
	assert_true(get_tree().auto_accept_quit, "no holder's question: the game's own")


func test_a_close_already_held_elsewhere_is_left_alone() -> void:
	get_tree().auto_accept_quit = false   # the deck builder's or the draft's
	var screen := await _screen(true, true, false)
	screen._refresh()
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(screen.leave_question_open(), "its holder answers, not the duel")
	remove_child(screen)
	assert_false(get_tree().auto_accept_quit, "left off, exactly as found")
	screen.free()


func test_held_late_the_next_redraw_takes_the_close() -> void:
	var screen := await _screen(false)
	assert_true(get_tree().auto_accept_quit, "control")
	Ironman.duel_held = true
	screen._refresh()
	assert_false(get_tree().auto_accept_quit, "taken at the next redraw")
	Ironman.duel_held = false
	screen._refresh()
	assert_true(get_tree().auto_accept_quit, "and handed back as it stops")
