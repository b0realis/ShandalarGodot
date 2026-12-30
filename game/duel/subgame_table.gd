class_name SubgameTable
extends RefCounted
## SHAHRAZAD'S SUB-BATTLE ON THE DUEL SCREEN (the owner, 2026-11-29: "when
## it is played a current table state is saved. Then a new duel starts: it
## has a title at the top of the screen: Shahrazad magical sub-battle.
## After it is finished the return to previous game is done — with a
## message: player XY lost the sub-battle and his life is halved rounded
## up. And normal match continues.").
##
## A SECOND TABLE OVER THE FIRST, NOT A RE-BOUND ONE. The engine holds the
## main game on a question nobody but this answers ([method Subgame.hold]);
## the main duel's screen, which keeps two hundred fields about its one
## game, is left exactly as it stands, and a second [DuelScreen] is put
## over it as its last child, seated at the sub-battle's own [MtgGame]
## ([member DuelScreen.subgame]). When that game ends the second screen
## goes, the message is shown, and its OK answers the held question: the
## spell resolves, the loser's life is halved, the main duel goes on.
##
## WHAT A SUB-BATTLE'S SCREEN DOES NOT DO. It opens no running log of its
## own (its lines go into the duel's file) and no Past Games record (the
## duel's record keeps to the main game: it shows the libraries leave and
## come back, and the life the sub-battle cost); it plays no splash, no
## coin toss and no second tune; and its game's end is no duel's end
## ([method ended]): no End of Duel window, no verdict sting, no
## [signal DuelScreen.duel_finished] — so no ante, no match score, no
## adventure spoils and no statistics, all of which hang on that signal of
## the MAIN screen. Conceding it concedes the sub-battle only, and the
## question says so. Leaving the duel from its Pause window leaves the
## whole duel, by the main screen's own doors.
##
## No sub-battle is played inside one: a Shahrazad cannot be cast there
## ([constant Subgame.NESTED]), so a sub-battle's table never hosts one.

## The standing title at the top of a sub-battle's table.
const TITLE := "Shahrazad magical sub-battle"
## Over everything of the table under it (its highest is the Pause
## window's 270).
const Z := 300
## How long a finished sub-battle's last position stands before the main
## table comes back.
const END_SECONDS := 1.2
## How long the result stands on the bar of a table nobody sits at (the
## AI Demo) before the duel goes on.
const DEMO_SECONDS := 2.5
const CONCEDE_LABEL := "Concede sub-battle"
const CONCEDE_QUESTION := "Give up this sub-battle? Only the sub-battle is lost; the main duel goes on."
const NOTICE_NAME := "SubgameNotice"
const TITLE_NAME := "SubgameTitle"


## One line per seat that did not win [param sub], by the main game's
## names — what the message says and what the log then records.
static func loss_lines(screen: DuelScreen, sub: Subgame) -> PackedStringArray:
	var lines := PackedStringArray()
	for pid in 2:
		if sub.child.winner != pid:
			lines.append(Subgame.loss_line(screen.game.players[pid].player_name))
	return lines


# ---------------------------------------------------------- the main table --

## [param screen]'s game is held on a sub-battle (asked at every redraw):
## put its table over this one, once.
static func open(screen: DuelScreen) -> void:
	var sub := Subgame.holding(screen.game)
	if sub == null or sub.stage != 0 or not screen.is_inside_tree():
		return
	# A cast left hanging here would aim at a table that is about to be
	# covered: it goes, as before a declaration.
	screen._drop_cast_for_declaration()
	_clear_main_table(screen)
	if sub.child.game_over:
		# Lost in the deal (a library under seven cards): nothing to play.
		sub.stage = 2
		_later(screen, _announce)
		return
	sub.stage = 1
	_end_private_view(screen)
	var table: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	table.name = "SubgameTable"
	table.config = child_config(screen.config, sub.first)
	table.subgame = sub
	table._subgame_owner = screen
	# The duel's two doors are the main screen's: the same questions, and
	# a yes reaches the same holder.
	table.leave_title = screen.leave_title
	table.leave_question = screen.leave_question
	table.menu_question = screen.menu_question
	# ...and the Quit door's own words (robustness campaign 2026-12-07,
	# RD-4): without them its `Exit game` asked in the main menu's.
	table.quit_question = screen.quit_question
	table.leave_label = screen.leave_label
	# ...and the Pause window's one leave, named as the main table's (the
	# owner's pick B, 2026-12-08; [member DuelScreen.pause_leave]).
	table.pause_leave = screen.pause_leave
	table.leave_confirmed.connect(func() -> void: screen.leave_confirmed.emit())
	table.menu_confirmed.connect(func() -> void: screen.menu_confirmed.emit())
	table.z_index = Z
	screen._subgame_table = table
	var viewport := screen.get_viewport()
	if viewport != null:
		viewport.gui_release_focus()
	screen.add_child(table)


## WHAT THE MAIN TABLE HAD OPEN GOES (hunt of 2026-12-01, duelui F1). A
## mini-menu is a [PopupMenu] — an embedded window, drawn over every
## canvas item, the sub-battle's table at [constant Z] too — so a menu the
## player had open when the spell resolved stood over the sub-battle and
## acted on the MAIN table: its Concede put the main screen's question
## last in the tree, unseen under the table yet taking the clicks, and a
## yes conceded the duel under the sub-battle. Every menu closes, as a
## click elsewhere closes it, and a question the main table had up (its
## Concede, a held duel's Quit) is answered Cancel; the covered table asks
## nothing more ([method DuelScreen._ask_to_concede]).
static func _clear_main_table(screen: DuelScreen) -> void:
	for child in screen.get_children():
		if child is PopupMenu:
			(child as PopupMenu).hide()
	screen._cancel_concede()
	screen._cancel_leave()


## A PRIVATE HOTSEAT'S MAIN HANDS FOLD when the sub-battle's table comes
## up (hunt of 2026-12-01, duelui F2). That table is handed back and forth
## on its own, and whoever ends it may be at the screen when the main table
## comes back — where the hand open before stood open still, as the main
## game's deciding seat had not changed. So the main table's look ends
## here, as at any handover ([method DuelScreen._sync_hotseat]): both hands
## fold, and the seat deciding opens its own again.
static func _end_private_view(screen: DuelScreen) -> void:
	if screen.config == null or not screen.config.private_hotseat():
		return
	screen._hotseat_key = []
	screen._sync_hotseat()


## The config a sub-battle's screen wears: the duel's own seats, names,
## pilots, pace and look; twenty life, no ante, nothing in play, and the
## first turn already drawn ([member Subgame.first]), so nobody is asked
## play or draw.
static func child_config(config: DuelConfig, first: int) -> DuelConfig:
	var out := DuelConfig.new()
	for property in config.get_property_list():
		if (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			out.set(property["name"], config.get(property["name"]))
	out.lives = [20, 20]
	out.setup_lives = []
	out.ante = 0
	out.ante_cards = [[], []]
	out.ante_extras = [[], []]
	out.start_in_play = [[], []]
	out.mirror_seat0 = false
	out.first_player = first
	out.ai_random_play_or_draw = false
	out.record_match = ""
	return out


## Call [param step] with [param screen] at the end of this frame, or
## [param seconds] from now — unless the screen has gone by then (a scene
## change frees it at once).
static func _later(screen: DuelScreen, step: Callable, seconds := 0.0) -> void:
	var run := func() -> void:
		if is_instance_valid(screen) and screen.is_inside_tree():
			step.call(screen)
	if seconds <= 0.0 or not is_instance_valid(screen) or not screen.is_inside_tree():
		run.call_deferred()
	else:
		screen.get_tree().create_timer(seconds).timeout.connect(run)


## Is [param screen] under a sub-battle's table, or showing its result?
static func covers(screen: DuelScreen) -> bool:
	return table_of(screen) != null or notice_of(screen) != null


static func table_of(screen: DuelScreen) -> DuelScreen:
	var table := screen._subgame_table
	if table == null or not is_instance_valid(table) or table.is_queued_for_deletion():
		return null
	return table


static func notice_of(screen: DuelScreen) -> Control:
	var notice := screen._subgame_notice
	if notice == null or not is_instance_valid(notice) or notice.is_queued_for_deletion():
		return null
	return notice


## A keystroke reached [param screen]: true when it is not the table's to
## act on — the sub-battle's table over it had it first, and under the
## result message only the confirm and cancel keys do anything (its OK).
static func takes_key(screen: DuelScreen, event: InputEvent) -> bool:
	if table_of(screen) != null:
		return true
	if notice_of(screen) == null:
		return false
	if Controls.pressed(event, "duel_done") or Controls.pressed(event, "duel_space") \
			or Controls.pressed(event, "duel_cancel"):
		resume(screen)
	return true


## The sub-battle on [param screen]'s table has ended (or was never
## played): take the table away and say who lost.
static func close(screen: DuelScreen) -> void:
	if not is_instance_valid(screen):
		return
	var table := screen._subgame_table
	screen._subgame_table = null
	if table != null and is_instance_valid(table):
		table.visible = false
		table.queue_free()
	_redress(screen)
	_announce(screen)


## THE MAIN TABLE WEARS WHAT WAS CHOSEN ON THE SUB-BATTLE'S (hunt of
## 2026-12-01, duelui F3). The strip's screen options and `Duel
## Options...` write as they are touched, but their closing redresses only
## the table they were opened on, so the main table came back at the old
## UI scale and in the old territory under a message already at the new
## one. Redressed here as its own windows' closing does ([method
## DuelScreen._on_screen_options_closed], [method
## DuelScreen._on_duel_options_closed]); the redraw follows the message's
## OK ([method resume]).
static func _redress(screen: DuelScreen) -> void:
	if not screen.is_inside_tree():
		return
	screen._apply_ui_scale()
	for pid in 2:
		screen._redress_territory(pid)
	# ...AND THE STOPS (campaign 2026-12-02, duel F3): one set on the
	# sub-battle's Phase Bar was saved but not the main table's, and the
	# main table's next Stop change saved its old set over it. Into the
	# same object the Phase and Combat Bars hold.
	if screen.stops != null:
		screen.stops.from_masks(PhaseStops.load_saved().to_masks())
	if screen.duel_log_is_open():
		screen._close_duel_log()
		screen._open_duel_log()


## THE MESSAGE the player must see and dismiss: one line per player who
## did not win, in the Concede question's own window, with one OK. The
## main game is still held under it — its OK lets the spell resolve. At a
## table nobody sits at the lines stand on the bar for a moment instead.
static func _announce(screen: DuelScreen) -> void:
	if not is_instance_valid(screen) or not screen.is_inside_tree():
		return
	var sub := Subgame.holding(screen.game)
	if sub == null:
		return
	sub.stage = 2
	var lines := loss_lines(screen, sub)
	if screen._humans.is_empty():
		screen._set_prompt(" ".join(lines))
		if DisplayServer.get_name() == "headless":
			_later(screen, resume)
		else:
			_later(screen, resume, DEMO_SECONDS)
		return
	if notice_of(screen) != null:
		return
	# On a scrim, as the engine's own questions stand: the table under it
	# takes no click while the message is up.
	var notice := Control.new()
	notice.name = NOTICE_NAME
	notice.set_anchors_preset(Control.PRESET_FULL_RECT)
	notice.mouse_filter = Control.MOUSE_FILTER_STOP
	notice.z_index = 190
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.add_child(dim)
	var window := OriginalDialog.create(TITLE, Vector2(440, 150 + 22 * lines.size()),
		"panel_dark_stone")
	window.z_index = 0
	for line in lines:
		window.body().add_child(OriginalDialog.wrapped(line, 15))
	var ok := window.add_button("OK")
	ok.name = "OK"
	ok.pressed.connect(func() -> void: resume(screen))
	notice.add_child(window)
	screen._subgame_notice = notice
	screen.add_child(notice)
	window.fit_height()
	screen._scale_dialog(window)
	ok.grab_focus()


## The message was answered: the held question is, and the spell resolves.
static func resume(screen: DuelScreen) -> void:
	if not is_instance_valid(screen):
		return
	var notice := screen._subgame_notice
	screen._subgame_notice = null
	if notice != null and is_instance_valid(notice):
		notice.queue_free()
	if screen.game == null or Subgame.holding(screen.game) == null \
			or table_of(screen) != null:
		return
	screen._report(screen.game.answer_choice(0))
	screen._refresh()


# ------------------------------------------------------ the sub-battle's own --

## [param table]'s part of [method DuelScreen._new_game]: it is seated at
## the sub-battle's game — already dealt by [method Subgame.begin] —
## with seats of the main duel's kind (a computer seat is a new pilot of
## the same profile: the main duel's pilot keeps its reading of the main
## game), and turn 1 begins once the opening hands are kept.
static func seat(table: DuelScreen) -> void:
	var sub := table.subgame
	var game := sub.child
	var config := table.config
	table.game = game
	table._log_details.clear()
	game.log_appended.connect(table._on_log_line)
	game.state_changed.connect(table._on_engine_state_changed)
	game.game_ended.connect(table._on_game_over)
	game.event_occurred.connect(table._on_game_event)
	game.information_revealed.connect(table._on_information_revealed)
	table._reveals_waiting.clear()
	# The duel's running file takes the sub-battle's lines; no record of
	# its own (the class doc).
	table._log_file = table._subgame_owner._log_file if table._subgame_owner != null else null
	table._public_archive = null
	CardPrintings.apply_game(game, config.printings)
	table._placements.clear()
	table._no_auto_tap.clear()
	table._choose_mana.clear()
	table._humans.clear()
	for pid in 2:
		if config.is_ai(pid):
			var ai := config.create_ai(pid)
			table._ais[pid] = ai
			game.set_agent(pid, ai)
		else:
			var human := HumanAgent.new()
			table._humans[pid] = human
			game.set_agent(pid, human)
	table._restore_arranged()   # as the duel around it (issue #37)
	table._arm_payments_by_hand()
	game.interactive_choices = not table._humans.is_empty()
	table._hotseat_key = []
	table._hotseat_seat = -1
	table._hotseat_revealed = false
	table._hotseat_response_seat = -1
	table._hotseat_response_turn = []
	table._hotseat_passing = false
	table.hidden_hands.assign([0, 1] if config.private_hotseat() else config.hidden_seats())
	if config.is_test() and config.open_hands:
		table.hidden_hands.clear()
	table._reset_pacing()
	table._warm_table_art()
	table._set_prompt("")
	_build_title(table)
	if DisplayServer.get_name() == "headless":
		# Tests/CI: no window, no mulligan — the sub-battle just begins,
		# as every duel on this screen does there.
		sub.start_play()
	else:
		_run_opening(table)
	table._refresh()


## The mulligans, in the duel's own opening window; the first turn is
## already settled, so nobody is asked the order. The table answers
## nothing meanwhile, as under the coin toss.
static func _run_opening(table: DuelScreen) -> void:
	table._toss_active = true
	await table._run_opening_hand(table.subgame.first)
	if not is_instance_valid(table) or not table.is_inside_tree():
		return
	table._toss_active = false
	table._refresh()


## The standing title: a small plaque at the top of the screen, centred,
## over the table and under every window; plain letters, and never in the
## way of a click.
static func _build_title(table: DuelScreen) -> void:
	var plaque := PanelContainer.new()
	plaque.name = TITLE_NAME
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.05, 0.04, 0.03, 0.9)
	backing.border_color = Color("8a6a2c")
	backing.set_border_width_all(1)
	backing.set_corner_radius_all(3)
	backing.content_margin_left = 12
	backing.content_margin_right = 12
	backing.content_margin_top = 2
	backing.content_margin_bottom = 3
	plaque.add_theme_stylebox_override("panel", backing)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.z_index = 95
	var line := Label.new()
	line.name = "Line"
	line.text = TITLE
	line.add_theme_font_size_override("font_size", 16)
	line.add_theme_color_override("font_color", Color("efb66b"))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(line)
	table.add_child(plaque)
	plaque.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	plaque.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plaque.offset_top = 2.0


## The title's words on [param table], "" on a table that wears none.
static func title_on(table: DuelScreen) -> String:
	var plaque := table.get_node_or_null(TITLE_NAME)
	if plaque == null or not (plaque as Control).visible:
		return ""
	return (plaque.get_node("Line") as Label).text


## [param table]'s game — a sub-battle — has ended. No duel has: the last
## position stands for a moment with its verdict on the bar, then the main
## table comes back ([method close]).
## The bar's words when a sub-battle is over — also what the table's own
## bar refresh says from then on ([method DuelScreen._phase_status_message]
## asks here), so the verdict is not overwritten by the plain "%s won" a
## refresh after the deciding action would write (playtest 2026-11-29).
static func verdict(table: DuelScreen, winner_id: int) -> String:
	if winner_id < 0:
		return "The sub-battle is a draw"
	if table.config.private_hotseat():
		return "%s won the sub-battle" % DuelConfig.seat_label(winner_id)
	if table._is_human(winner_id):
		return "You won the sub-battle!"
	return "%s won the sub-battle" % table.game.players[winner_id].player_name


static func ended(table: DuelScreen, winner_id: int) -> void:
	var sub := table.subgame
	if sub.stage >= 2:
		return
	sub.stage = 2
	table._set_prompt(verdict(table, winner_id))
	table._pass_button.disabled = true
	if table.is_paused():
		table._close_pause()
	var screen := table._subgame_owner
	if DisplayServer.get_name() == "headless" or not table.is_inside_tree():
		_later(screen, close)
	else:
		_later(screen, close, END_SECONDS)


## The Pause window over a sub-battle: its Concede says what it concedes.
static func dress_pause(menu: DuelPause) -> void:
	var at := menu._labels.find(DuelPause.ENTRIES[DuelPause.Action.CONCEDE])
	if at < 0 or menu._board == null:
		return
	var labels := menu._labels.duplicate()
	labels[at] = CONCEDE_LABEL
	for child in menu._board.get_children():
		if child is Button and (child as Button).text == menu._labels[at]:
			(child as Button).text = CONCEDE_LABEL
	menu._labels = labels


## The Concede question over a sub-battle.
static func dress_concede(dialog: OriginalDialog) -> void:
	for child in dialog.body().get_children():
		if child is Label:
			(child as Label).text = CONCEDE_QUESTION
			return
