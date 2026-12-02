class_name DraftSetup
extends Control
## [QoL] In-game sealed-style draft setup. No launcher or terminal required.

var window: OriginalDialog
var fields: Dictionary = {}
var folder: LineEdit
var pool_summary: Label
var status: Label
var launching := false
var _previous: Control
var _previous_process: Node.ProcessMode
var _returning := false
## The control that held the ring when the setup opened (the button that
## opened it), and whether its ring was hidden (a mouse click): it has the
## ring again after Back ([method _exit_tree]).
var _opener: WeakRef = null
var _opener_hidden := true
## True while this setup turned `auto_accept_quit` off for the Deck Builder
## it covers ([method _enter_tree]).
var _holds_window_close := false
## The pool half of [member status], kept for [method _refresh_folder_note].
var _pool_status := ""
var _pool_ok := false
## [QoL] The Community boosters row and its count, outside [member fields]:
## shown only while the pool holds community cards ([method _refresh]), and
## only then part of [method options].
var community_row: Control
var community_field: SpinBox
## `Launch draft`: it has the ring again after `Back to draft setup`.
var _launch_button: Button


## The draft session a setup starts. Its window close is the session's as
## ever — it finishes and saves the draft, and keeps the window once for
## `Retry save` when that fails — and then the quit is handed to the setup,
## which asks about the unsaved decks of a Deck Builder under it first
## ([method _session_quit]).
class Session extends DraftSession:
	var setup: DraftSetup

	func _quit_game() -> void:
		if is_instance_valid(setup) and setup.is_inside_tree():
			setup._session_quit()
		else:
			super._quit_game()


## [param into] is the setup to open — a test's counting subclass; a new
## [DraftSetup] when null.
static func open_on(previous: Control, into: DraftSetup = null) -> DraftSetup:
	var setup := into if into != null else DraftSetup.new()
	setup._previous = previous
	setup._previous_process = previous.process_mode
	# Before the hide, which takes the ring off it (smoothness campaign
	# 2026-12-01).
	var held := previous.get_viewport().gui_get_focus_owner()
	if held != null:
		setup._opener = weakref(held)
		setup._opener_hidden = not held.has_focus(true)
	previous.hide()
	previous.process_mode = Node.PROCESS_MODE_DISABLED
	previous.get_parent().add_child(setup)
	ShellMusic.play()
	return setup


func close_setup() -> void:
	_returning = true
	queue_free()


## ESCAPE PEELS ONE WINDOW (hunt of 2026-10-21). The screen this covers is
## hidden and DISABLED ([method open_on]), so its own Escape — the one
## "every other room of the shell answers" — never ran, and nothing here
## had one: Escape, a pad's B and the Quest's back gesture did nothing on
## Booster Draft. Now the verifier goes first, then `Card pool…`, then
## the setup itself, as `Back` would.
func _unhandled_input(event: InputEvent) -> void:
	if launching or _returning or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	for i in range(get_child_count() - 1, -1, -1):
		var child := get_child(i)
		if child.is_queued_for_deletion():
			continue
		if child is DraftVerifier:
			child.queue_free()
			return
		if child is DraftPoolDialog:
			(child as DraftPoolDialog).dismiss()
			return
	close_setup()


# --- campaign 2026-10 fix-persist (wave 2): the window's close button ---
## THE X OVER A DECK BUILDER ASKS FIRST (whole-game campaign 2026-10).
## `Booster Draft` hides the builder under this screen, and a hidden
## builder lets the window's close go ([method
## DeckBuilderScreen._claim_window_close]) — so the X here, or during the
## draft session started here, quit at once over the builder's unsaved
## slots. While this setup covers a builder it holds the close for it; the
## session it starts holds it in turn while it runs and puts this hold
## back when it goes.
func _enter_tree() -> void:
	if _previous is DeckBuilderScreen and get_tree().auto_accept_quit:
		get_tree().auto_accept_quit = false
		_holds_window_close = true


func _release_window_close() -> void:
	if _holds_window_close:
		_holds_window_close = false
		get_tree().auto_accept_quit = true


## A close while the session runs is the session's: it is notified after
## this screen, saves the draft, and hands the quit to [method _session_quit].
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _holds_window_close and is_inside_tree() \
			and not launching:
		_hand_close_to_builder()


## The draft is saved (or the player closed again over a failed save): the
## builder's unsaved decks are the last thing to ask about.
func _session_quit() -> void:
	_hand_close_to_builder()


## Nothing unsaved in the builder underneath: the window goes. Otherwise
## this screen closes — the builder back on show at once, so the question
## is never asked on a hidden screen — and the builder walks its `@SAVE`
## questions as `Exit game` does; `Cancel` leaves the player in it.
func _hand_close_to_builder() -> void:
	if not is_instance_valid(_previous) or not (_previous is DeckBuilderScreen):
		_end_process()
		return
	var builder := _previous as DeckBuilderScreen
	if builder._unsaved_slots().is_empty():
		_end_process()
		return
	# Hand the hold over before the builder shows, so it takes it.
	_release_window_close()
	builder.show()
	builder.process_mode = _previous_process
	close_setup()
	builder._on_window_close_request()


## Ends the process; a seam so a test can count the close instead.
func _end_process() -> void:
	get_tree().quit()
# --- end campaign fix-persist (wave 2) ---


func _exit_tree() -> void:
	# Before the builder shows again, so it takes the close back.
	_release_window_close()
	if is_instance_valid(_previous) and _previous.is_inside_tree() and not _previous.is_queued_for_deletion():
		_previous.show()
		_previous.process_mode = _previous_process
		# Only an explicit Back restarts audio, never scene/process teardown.
		if _returning:
			if _previous is DeckBuilderScreen:
				ShellMusic.stop()
				_previous._apply_music_switch()
			else:
				ShellMusic.play()
			# THE RING BACK ON THE OPENER (smoothness campaign 2026-12-01):
			# Back left nothing focused, and the arrows and the D-pad did
			# nothing until Tab or the mouse.
			if _opener != null:
				_give_ring_back.call_deferred(_previous.get_viewport(), _opener, _opener_hidden)


## After Back: the ring on [param opener] again, unless something took it
## meanwhile (a question the builder under this asks) or it has gone.
static func _give_ring_back(viewport: Viewport, opener: WeakRef, hidden: bool) -> void:
	if not is_instance_valid(viewport) or viewport.gui_get_focus_owner() != null:
		return
	var control := opener.get_ref() as Control
	if control == null or not control.is_inside_tree() or not control.is_visible_in_tree() \
			or control.focus_mode == Control.FOCUS_NONE:
		return
	control.grab_focus(hidden)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ground := ColorRect.new()
	ground.color = Color("171c21")
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	window = OriginalDialog.create("Booster Draft", Vector2(700, 650))
	add_child(window)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	window.body().add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	scroll.add_child(body)
	var intro := OriginalDialog.label("Open random packs. Build the best deck you can before the clock runs out.", 18, true)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(intro)
	var pool_button := OriginalDialog.button("Card pool…", Vector2(130, 32))
	pool_button.name = "DraftCardPool"
	pool_button.pressed.connect(_open_pool)
	body.add_child(pool_button)
	pool_summary = OriginalDialog.label("", 14)
	pool_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(pool_summary)
	var saved: Variant = Settings.get_value(DraftPoolConfig.OPTIONS, DraftPoolConfig.defaults())
	if not saved is Dictionary: saved = DraftPoolConfig.defaults()
	for spec in [["boosters", "Boosters", "15 cards · 1 rare, 3 uncommon, 10 common, 1 basic land", 12],
		[DraftRecipe.COMMUNITY_OPTION, "Community boosters", "15 cards · only your community cards: 1 rare or mythic, 3 uncommon, 10 common, and 1 basic land", DraftRecipe.MOST_COMMUNITY_BOOSTERS],
		["starters", "Starter / tournament packs", "60 cards · 3 rare, 9 uncommon, 26 common, 22 basic lands", 12],
		["free_lands", "Extra lands of each basic type", "This many Plains, Islands, Swamps, Mountains and Forests", 30],
		["extras", "Extra random cards", "Any rarity from your eligible pool, without duplicates", 60],
		["minutes", "Building time (minutes)", "The clock starts after the pack-opening animation", 1440]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var labels := VBoxContainer.new()
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		labels.add_child(OriginalDialog.label(spec[1], 16, true))
		var hint := OriginalDialog.label(spec[2], 13)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		labels.add_child(hint)
		row.add_child(labels)
		var spin := OriginalDialog.field(88)
		spin.min_value = 1 if spec[0] == "minutes" else 0
		spin.max_value = spec[3]
		spin.step = 1
		var fallback: Variant = DraftPoolConfig.defaults().get(spec[0], 0)
		var old: Variant = saved.get(spec[0], fallback)
		spin.value = float(old) if (old is int or old is float) and is_finite(float(old)) else float(fallback)
		spin.name = "Draft_" + String(spec[0])
		if spec[0] == "minutes":
			_emphasize_time(labels, spin)
		if spec[0] == DraftRecipe.COMMUNITY_OPTION:
			community_row = row
			community_field = spin
			row.visible = false
		else:
			fields[spec[0]] = spin
		spin.value_changed.connect(func(_value: float) -> void: _refresh())
		row.add_child(spin)
		body.add_child(row)
	body.add_child(OriginalDialog.label("Save deck and dealt pool to", 16, true))
	var file_row := HBoxContainer.new()
	folder = OriginalDialog.text_field()
	folder.name = "DraftSaveFolder"
	folder.text = GamePaths.drafts_folder()
	folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	folder.editable = not OS.has_feature("web")
	# A keystroke here changes only the folder note (campaign 2026-10).
	folder.text_changed.connect(func(_typed: String) -> void: _refresh_folder_note())
	file_row.add_child(folder)
	var browse := OriginalDialog.button("Browse…")
	browse.disabled = OS.has_feature("web")
	browse.pressed.connect(_browse)
	file_row.add_child(browse)
	var reset := OriginalDialog.button("Default")
	# Setting the text from code emits no `text_changed`: refresh the note.
	reset.pressed.connect(func() -> void:
		folder.text = GamePaths.DEFAULT_DRAFTS
		_refresh_folder_note())
	file_row.add_child(reset)
	body.add_child(file_row)
	status = OriginalDialog.label("", 14)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	var hint := OriginalDialog.label("Done or time up saves exactly what you built, even an unfinished deck. Your unused cards remain in the pool file. This is sealed-style building, not a pass-the-pack draft.", 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	if OS.has_feature("web"):
		folder.text = GamePaths.DEFAULT_DRAFTS
		var web_hint := OriginalDialog.label("Web: saved in this browser. Download your deck and pool on the results screen to keep external copies.", 14)
		web_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(web_hint)
	_launch_button = window.add_button("Launch draft")
	_launch_button.pressed.connect(_launch)
	var verify := window.add_button("Verify saved deck…")
	verify.name = "VerifyDraftDeck"
	verify.pressed.connect(_open_verifier)
	window.add_button("Back").pressed.connect(close_setup)
	_refresh()
	# The first button takes the ring (smoothness campaign 2026-12-01): the
	# setup opened with nothing focused, the opener hidden under it.
	if pool_button.is_visible_in_tree():
		pool_button.grab_focus(_opener_hidden)


## The counts as they will launch: a number typed into a box without Enter
## is committed first ([param commit]). A refresh passes false (campaign
## 2026-10): it runs inside a box's `value_changed`, while that box's line
## edit still shows the OLD number, and committing it undid the step at
## once — an arrow click on Boosters left it at 3.
## THE CLOCK STANDS OUT (the owner, 2026-11-10: the building time "can
## stay as is just also color it gold so it is not missed on silver
## background … or emphasize it somehow"): its words and its number in
## gold, the number's well rimmed in gold.
static func _emphasize_time(labels: VBoxContainer, spin: SpinBox) -> void:
	for word in labels.get_children():
		(word as Label).add_theme_color_override("font_color", UiChrome.CHOSEN)
	var line := spin.get_line_edit()
	line.add_theme_color_override("font_color", UiChrome.CHOSEN)
	for state in ["normal", "focus"]:
		var well := line.get_theme_stylebox(state)
		if well is StyleBoxFlat:
			var rimmed := (well as StyleBoxFlat).duplicate() as StyleBoxFlat
			rimmed.border_color = UiChrome.CHOSEN
			rimmed.set_border_width_all(2)
			line.add_theme_stylebox_override(state, rimmed)


func options(commit := true) -> Dictionary:
	var out: Dictionary = {}
	for key in fields:
		if commit:
			fields[key].apply()
		out[key] = int(fields[key].value)
	if community_row != null and community_row.visible:
		if commit:
			community_field.apply()
		out[DraftRecipe.COMMUNITY_OPTION] = int(community_field.value)
	return out


func _refresh() -> void:
	if pool_summary == null or status == null or folder == null: return
	var names := DraftPoolConfig.selected()
	if community_row != null:
		community_row.visible = DraftPoolConfig.has_community(names)
	pool_summary.text = "%d eligible cards from %d sets · remembered for next time" % [names.size(), _sets_holding(names)]
	var config := options(false)
	var refusal := DraftPoolConfig.validate(config, names)
	var community := DraftPoolConfig.community_boosters(config)
	var total := (int(config.boosters) + community) * 15 + int(config.starters) * 60 + int(config.free_lands) * 5 + int(config.extras)
	# A small community set fills or repeats; the summary says which.
	if community > 0 and refusal == "":
		var lands := 0
		for land in SealedPool.LAND_NAMES:
			lands += int(names.has(land))
		var note := SealedPool.community_note(SealedPool.community_sheets(names), lands)
		if note != "":
			pool_summary.text += "\n" + note
	_pool_ok = refusal == ""
	_pool_status = refusal if refusal != "" else "%d cards to build with · aim for at least %d cards in your deck" % [total, DeckModel.MIN_CARDS]
	_refresh_folder_note()


# --- campaign 2026-10-12 f-deck: sets counted by what they printed ---

## Set code -> its names ([method CardRegistry.names_in_set]), for the
## sets in play when it was built; rebuilt when that list changes.
var _set_members: Dictionary = {}
var _set_members_for: Array[String] = []


## How many sets in play printed at least one of [param names] — the
## membership the Card pool window groups by ([DraftPoolDialog]). Counted
## by each card's script set only, a Fifth Edition draft (every card a
## reprint) read "from 0 sets" of its own and a reprint's set went
## uncounted. The members are read once per set list, not per keystroke.
func _sets_holding(names: Array[String]) -> int:
	var active := CardRegistry.active_set_order()
	if active != _set_members_for:
		_set_members.clear()
		for code in active:
			_set_members[code] = CardRegistry.names_in_set(code)
		_set_members_for = active
	var chosen := {}
	for card_name in names:
		chosen[card_name] = true
	var count := 0
	for code in active:
		for card_name in _set_members[code]:
			if chosen.has(card_name):
				count += 1
				break
	return count


## THE STATUS LINE'S FOLDER HALF ON ITS OWN (whole-game campaign 2026-10).
## A keystroke in the save-folder field re-read and re-validated the whole
## eligible pool (3,093 cards with every pack on) through [method
## _refresh]; the folder decides only the note below the pool line, so a
## keystroke — and `Default`, and `Browse…` — refresh only that.
func _refresh_folder_note() -> void:
	if status == null or folder == null: return
	status.text = _pool_status
	if _pool_ok and not _folder_the_deck_pickers_read():
		status.text += "\nLoad deck lists only %s. A draft saved elsewhere is opened with Import deck." % DeckStore.USER_DIR


## `Load deck` walks [constant DeckStore.SHIPPED_DIR] and the top level of
## [constant DeckStore.USER_DIR] and nothing else, so a draft sent to any
## other folder is a real file that neither the builder's list nor Magic
## Battle ever shows. Say it here rather than let the result screen's
## "Saved to:" imply otherwise (2026-09-17).
func _folder_the_deck_pickers_read() -> bool:
	return _resolved(GamePaths.expand(folder.text.strip_edges())) == _resolved(DeckStore.USER_DIR)


static func _resolved(path: String) -> String:
	return ProjectSettings.globalize_path(path.replace("\\", "/")).simplify_path().trim_suffix("/")


## One chooser at a time, for the reason [method _open_verifier] states:
## `Card pool…` keeps the keyboard under the overlay, so Enter again put a
## second chooser on the first — and the two then saved over each other.
func _open_pool() -> void:
	for child in get_children():
		if child is DraftPoolDialog and not child.is_queued_for_deletion(): return
	var chooser := DraftPoolDialog.new()
	add_child(chooser)
	chooser.closed.connect(_refresh)


## One verifier at a time: the button keeps keyboard focus under the
## overlay, and Enter again would stack a second window on the first.
func _open_verifier() -> void:
	for child in get_children():
		if child is DraftVerifier and not child.is_queued_for_deletion(): return
	add_child(DraftVerifier.new())


func _browse() -> void:
	var picker := FileDialog.new()
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog = Controls.system_file_box()
	picker.title = "Draft save folder"
	var path := ProjectSettings.globalize_path(GamePaths.expand(folder.text))
	picker.current_dir = path if DirAccess.dir_exists_absolute(path) else OS.get_user_data_dir()
	picker.dir_selected.connect(func(chosen: String) -> void:
		folder.text = chosen
		_refresh_folder_note()
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered(Vector2i(760, 520))


func _launch() -> void:
	if launching: return
	var config := options()
	var names := DraftPoolConfig.selected()
	var refusal := DraftPoolConfig.validate(config, names)
	if refusal == "": refusal = GamePaths.draft_folder_refusal(folder.text)
	if refusal != "":
		status.text = refusal
		return
	var pool := DraftPoolConfig.deal(config, names)
	if pool == null:
		# A pool the recipe cannot record says why; otherwise the seed failed.
		var why := DraftRecipe.refusal(config, names)
		status.text = why if why != "" else "Randomness is unavailable. Please try again."
		return
	var store := DraftStore.new()
	refusal = store.prepare(folder.text, pool, config)
	if refusal != "":
		status.text = refusal
		return
	GamePaths.set_drafts_folder(folder.text)
	# A hidden Community boosters row keeps its count for the next time.
	var remembered := config.duplicate()
	if not remembered.has(DraftRecipe.COMMUNITY_OPTION) and community_field != null and int(community_field.value) > 0:
		remembered[DraftRecipe.COMMUNITY_OPTION] = int(community_field.value)
	Settings.set_value(DraftPoolConfig.OPTIONS, remembered)
	launching = true
	window.hide()
	# The quit after a close goes through this setup ([class Session]).
	var session := Session.new()
	session.setup = self
	session.pool = pool
	session.store = store
	session.seconds = int(config.minutes) * 60
	add_child(session)
	session.tree_exiting.connect(func() -> void:
		launching = false
		window.show()
		if session.returning_to_setup:
			ShellMusic.play()
			# THE RING BACK ON LAUNCH DRAFT (bug campaign 2026-12-02): the
			# session went with the focused `Back to draft setup` in it, and
			# the setup came back with nothing focused — the D-pad and the
			# arrows did nothing until Tab or the mouse. After the session
			# has gone (its button has left the ring by now, so it cannot
			# say how it was pressed): shown or hidden as when the setup
			# opened, as its first button's was ([method _ready]).
			_give_ring_back.call_deferred(get_viewport(), weakref(_launch_button), _opener_hidden))
