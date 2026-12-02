class_name CardPacksScreen
extends Control
## Options > Card Packs — availability, compatibility, enablement and the
## exact local folder. Pack ZIPs are user-built/user-supplied and are never
## release payloads.

const PANEL_WIDTH := 620.0

var _status: Label
var _enable: Button
var _disable: Button
var _warning: Control
var _second_status: Label
var _second_enable: Button
var _second_disable: Button
var _third_status: Label
var _third_enable: Button
var _third_disable: Button
var _fourth_status: Label
var _fourth_enable: Button
var _fourth_disable: Button
var _fifth_status: Label
var _fifth_enable: Button
var _fifth_disable: Button
var _sixth_status: Label
var _sixth_enable: Button
var _sixth_disable: Button
var _seventh_status: Label
var _seventh_enable: Button
var _seventh_disable: Button
var _eighth_status: Label
var _eighth_enable: Button
var _eighth_disable: Button
var _ninth_status: Label
var _ninth_enable: Button
var _ninth_disable: Button
var _tenth_status: Label
var _tenth_enable: Button
var _tenth_disable: Button
## `Add pack...` (2026-10-21) and the line saying what it last came to.
const ADD_PACK := "Add pack..."
const ADD_PACK_TOOLTIP := "Choose a Pack-N zip (from your Downloads, say): the game checks it and copies it into this folder under its proper name."
var _add_note: Label
## THE FOLDER A HEADSET CANNOT OPEN (the bug campaign c12, h6-6). On
## Android — the Meta Quest — the card folder is the app's own corner of
## the shared storage, and no app there opens it: Open Folder did nothing
## at all. There it is disabled and says what to use instead. A test
## stands in for the platform through [member on_android].
static var on_android := OS.has_feature("android")
## THE BROWSER HAS NO `Get Card Packs...` (bug campaign 2026-11-26): its
## Options carry no such button, so the foot note does not send a player
## there. A test stands in for the platform through [member on_web].
static var on_web := OS.has_feature("web")
const BUILT_IN_GAME := "Options > Get Card Packs... builds them here in the game. Or build "
const BUILT_BY_TOOLS := "Build "
## WORKING, NOT FROZEN (campaign 2026-11-26): Enable, Disable and Rescan
## rebuilt the card pool on the drawing thread — the window stood still
## 0.15 to 1.7 seconds a press with nothing said. The pool is now rebuilt
## on a thread ([method CardPacks.set_enabled_many], [method
## CardPacks.rescan]) as the Embark does it; until [method
## CardRegistry.poll] says it is in, an hourglass and these words stand
## beside Back and the buttons that change the packs are held.
const WORKING := "Working..."
var _busy := false
## Frames until a Rescan asked for reads the folder; 0 when none is.
var _rescan_in := 0
var _working: Control
const OPEN_FOLDER_ANDROID := "This device has no file manager that can open the card folder. Use Add pack... to bring a pack in."


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title_bg := GameSkin.texture("title_background")
	if title_bg != null:
		var art := TextureRect.new()
		art.texture = title_bg
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.modulate = Color(0.5, 0.5, 0.5)
		add_child(art)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	content.add_child(UiChrome.body_label("Card Packs", 26))
	var folder := UiChrome.body_label(
		"Folder: %s" % GamePaths.shown(GamePaths.cardpacks_folder()), 13)
	folder.name = "CardPacksFolder"
	folder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(folder)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	var open := UiChrome.menu_button("Open Folder", Vector2(140, 32), 13)
	open.name = "OpenFolder"
	open.disabled = OS.has_feature("web") or on_android
	if on_android:
		open.tooltip_text = OPEN_FOLDER_ANDROID
	open.pressed.connect(CardPacks.open_folder)
	tools.add_child(open)
	var rescan := UiChrome.menu_button("Rescan", Vector2(110, 32), 13)
	rescan.name = "Rescan"
	rescan.pressed.connect(_rescan)
	tools.add_child(rescan)
	# `Add pack...` (the owner, 2026-10-21: option A of three mockups, *"the
	# leanest"*): a chosen zip is checked and copied in ([method
	# CardPacks.add_pack]) — the one way a phone, whose folder Open Folder
	# cannot open, adds a pack without adb. The browser has no pack folder.
	var add := UiChrome.menu_button(ADD_PACK, Vector2(140, 32), 13)
	add.name = "AddPack"
	add.tooltip_text = ADD_PACK_TOOLTIP
	add.disabled = OS.has_feature("web")
	add.pressed.connect(CardPacks.pick_pack)
	tools.add_child(add)
	content.add_child(tools)
	# What the last `Add pack...` came to; empty and hidden until then.
	_add_note = UiChrome.body_label("", 13)
	_add_note.name = "AddPackNote"
	_add_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_note.visible = false
	content.add_child(_add_note)

	var heading := UiChrome.body_label("1-tDotP — Pack 1: DotP Complete", 18)
	heading.name = "Pack1Heading"
	content.add_child(heading)
	_status = UiChrome.body_label("", 14)
	_status.name = "Pack1Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_status)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_enable.name = "EnablePack1"
	_enable.pressed.connect(_switch.bind(CardPacks.ID, true))
	actions.add_child(_enable)
	_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_disable.name = "DisablePack1"
	_disable.pressed.connect(_request_disable)
	actions.add_child(_disable)
	content.add_child(actions)

	content.add_child(UiChrome.body_label("2-FEM — Pack 2: Fallen Empires", 18))
	_second_status = UiChrome.body_label("", 14)
	_second_status.name = "Pack2Status"
	_second_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_second_status)
	var second_actions := HBoxContainer.new()
	second_actions.add_theme_constant_override("separation", 10)
	_second_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_second_enable.name = "EnablePack2"
	_second_enable.pressed.connect(_switch.bind(FallenEmpiresPack.ID, true))
	second_actions.add_child(_second_enable)
	_second_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_second_disable.name = "DisablePack2"
	_second_disable.pressed.connect(_request_disable.bind(FallenEmpiresPack.ID))
	second_actions.add_child(_second_disable)
	content.add_child(second_actions)

	content.add_child(UiChrome.body_label("3-ICE — Pack 3: Ice Age", 18))
	_third_status = UiChrome.body_label("", 14)
	_third_status.name = "Pack3Status"
	_third_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_third_status)
	var third_actions := HBoxContainer.new()
	third_actions.add_theme_constant_override("separation", 10)
	_third_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_third_enable.name = "EnablePack3"
	_third_enable.pressed.connect(_switch.bind(IceAgePack.ID, true))
	third_actions.add_child(_third_enable)
	_third_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_third_disable.name = "DisablePack3"
	_third_disable.pressed.connect(_request_disable.bind(IceAgePack.ID))
	third_actions.add_child(_third_disable)
	content.add_child(third_actions)
	content.add_child(UiChrome.body_label("4-HML — Pack 4: Homelands", 18))
	_fourth_status = UiChrome.body_label("", 14)
	_fourth_status.name = "Pack4Status"
	_fourth_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_fourth_status)
	var fourth_actions := HBoxContainer.new()
	fourth_actions.add_theme_constant_override("separation", 10)
	_fourth_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_fourth_enable.name = "EnablePack4"
	_fourth_enable.pressed.connect(_switch.bind(HomelandsPack.ID, true))
	fourth_actions.add_child(_fourth_enable)
	_fourth_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_fourth_disable.name = "DisablePack4"
	_fourth_disable.pressed.connect(_request_disable.bind(HomelandsPack.ID))
	fourth_actions.add_child(_fourth_disable)
	content.add_child(fourth_actions)

	content.add_child(UiChrome.body_label("5-ALL — Pack 5: Alliances", 18))
	_fifth_status = UiChrome.body_label("", 14)
	_fifth_status.name = "Pack5Status"
	_fifth_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_fifth_status)
	var fifth_actions := HBoxContainer.new()
	fifth_actions.add_theme_constant_override("separation", 10)
	_fifth_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_fifth_enable.name = "EnablePack5"
	_fifth_enable.pressed.connect(_switch.bind(AlliancesPack.ID, true))
	fifth_actions.add_child(_fifth_enable)
	_fifth_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_fifth_disable.name = "DisablePack5"
	_fifth_disable.pressed.connect(_request_disable.bind(AlliancesPack.ID))
	fifth_actions.add_child(_fifth_disable)
	content.add_child(fifth_actions)
	content.add_child(UiChrome.body_label("6-POR — Pack 6: Portal & Second Age", 18))
	_sixth_status = UiChrome.body_label("", 14)
	_sixth_status.name = "Pack6Status"
	_sixth_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_sixth_status)
	var sixth_actions := HBoxContainer.new()
	sixth_actions.add_theme_constant_override("separation", 10)
	_sixth_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_sixth_enable.name = "EnablePack6"
	_sixth_enable.pressed.connect(_switch.bind(PortalPack.ID, true))
	sixth_actions.add_child(_sixth_enable)
	_sixth_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_sixth_disable.name = "DisablePack6"
	_sixth_disable.pressed.connect(_request_disable.bind(PortalPack.ID))
	sixth_actions.add_child(_sixth_disable)
	content.add_child(sixth_actions)
	content.add_child(UiChrome.body_label("7-5ED — Pack 7: Fifth Edition", 18))
	_seventh_status = UiChrome.body_label("", 14)
	_seventh_status.name = "Pack7Status"
	_seventh_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_seventh_status)
	var seventh_actions := HBoxContainer.new()
	seventh_actions.add_theme_constant_override("separation", 10)
	_seventh_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_seventh_enable.name = "EnablePack7"
	_seventh_enable.pressed.connect(_switch.bind(FifthEditionPack.ID, true))
	seventh_actions.add_child(_seventh_enable)
	_seventh_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_seventh_disable.name = "DisablePack7"
	_seventh_disable.pressed.connect(_request_disable.bind(FifthEditionPack.ID))
	seventh_actions.add_child(_seventh_disable)
	content.add_child(seventh_actions)
	content.add_child(UiChrome.body_label("8-MIR — Pack 8: The Mirage Block", 18))
	_eighth_status = UiChrome.body_label("", 14)
	_eighth_status.name = "Pack8Status"
	_eighth_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_eighth_status)
	var eighth_actions := HBoxContainer.new()
	eighth_actions.add_theme_constant_override("separation", 10)
	_eighth_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_eighth_enable.name = "EnablePack8"
	_eighth_enable.pressed.connect(_switch.bind(MirageBlockPack.ID, true))
	eighth_actions.add_child(_eighth_enable)
	_eighth_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_eighth_disable.name = "DisablePack8"
	_eighth_disable.pressed.connect(_request_disable.bind(MirageBlockPack.ID))
	eighth_actions.add_child(_eighth_disable)
	content.add_child(eighth_actions)
	content.add_child(UiChrome.body_label("9-TMP — Pack 9: The Tempest Block", 18))
	_ninth_status = UiChrome.body_label("", 14)
	_ninth_status.name = "Pack9Status"
	_ninth_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_ninth_status)
	var ninth_actions := HBoxContainer.new()
	ninth_actions.add_theme_constant_override("separation", 10)
	_ninth_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_ninth_enable.name = "EnablePack9"
	_ninth_enable.pressed.connect(_switch.bind(TempestBlockPack.ID, true))
	ninth_actions.add_child(_ninth_enable)
	_ninth_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_ninth_disable.name = "DisablePack9"
	_ninth_disable.pressed.connect(_request_disable.bind(TempestBlockPack.ID))
	ninth_actions.add_child(_ninth_disable)
	content.add_child(ninth_actions)
	content.add_child(UiChrome.body_label("10-USG — Pack 10: The Urza Block", 18))
	_tenth_status = UiChrome.body_label("", 14)
	_tenth_status.name = "Pack10Status"
	_tenth_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_tenth_status)
	var tenth_actions := HBoxContainer.new()
	tenth_actions.add_theme_constant_override("separation", 10)
	_tenth_enable = UiChrome.menu_button("Enable", Vector2(120, 34), 13)
	_tenth_enable.name = "EnablePack10"
	_tenth_enable.pressed.connect(_switch.bind(UrzaBlockPack.ID, true))
	tenth_actions.add_child(_tenth_enable)
	_tenth_disable = UiChrome.menu_button("Disable", Vector2(120, 34), 13)
	_tenth_disable.name = "DisablePack10"
	_tenth_disable.pressed.connect(_request_disable.bind(UrzaBlockPack.ID))
	tenth_actions.add_child(_tenth_disable)
	content.add_child(tenth_actions)

	var local_only := UiChrome.body_label(
		"Packs are not distributed with the game. " + (BUILT_BY_TOOLS if on_web else BUILT_IN_GAME) + "them yourself with "
		+ "tools/pack_1_dotp_complete.py, tools/pack_2_fallen_empires.py, "
		+ "tools/pack_3_ice_age.py, tools/pack_4_homelands.py, tools/pack_5_alliances.py, tools/pack_6_portal.py, tools/pack_7_fifth_edition.py, tools/pack_8_mirage_block.py, tools/pack_9_tempest_block.py or tools/pack_10_urza_block.py, "
		+ "place the exact ZIP here, then Rescan.", 13)
	local_only.name = "LocalOnly"
	local_only.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(local_only)

	var back := UiChrome.menu_button("Back", Vector2(180, 40))
	back.name = "Back"
	back.pressed.connect(_back)
	var back_row := HBoxContainer.new()
	back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	# Back stays in the middle: as much room left of it as the hourglass
	# and its words have on the right.
	var left_of_back := Control.new()
	left_of_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_of_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_row.add_child(left_of_back)
	back_row.add_child(back)
	var right_of_back := Control.new()
	right_of_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_of_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_row.add_child(right_of_back)
	var working := HBoxContainer.new()
	working.name = "Working"
	working.add_theme_constant_override("separation", 8)
	working.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	working.offset_left = 12.0
	working.mouse_filter = Control.MOUSE_FILTER_IGNORE
	working.visible = false
	var glass := Hourglass.new()
	glass.name = "Hourglass"
	glass.custom_minimum_size = Vector2(26, 38)
	glass.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	working.add_child(glass)
	var words := UiChrome.body_label(WORKING, 15)
	words.name = "WorkingWords"
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	working.add_child(words)
	right_of_back.add_child(working)
	_working = working

	# Keep every pack reachable at the game's minimum window height.
	var scroll := ScrollContainer.new()
	scroll.name = "PackListScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A ring walked down the list by the arrows or a D-pad brings it along.
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(PANEL_WIDTH - 40, 560)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.add_child(scroll)
	page.add_child(back_row)
	var panel := UiChrome.panel_around(page, 20.0)
	panel.custom_minimum_size.x = PANEL_WIDTH
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)

	CardPacks.changed.connect(_on_pack_changed)
	CardPacks.pack_added.connect(_on_pack_added)
	CardPacks.add_started.connect(_on_add_started)
	CardPacks.rescanned.connect(_refresh)
	CardPacks.locks_changed.connect(_refresh)
	_refresh()
	# THE RING STARTS ON BACK (bug campaign 2026-10-12, r2-5): reached
	# from Options by the keyboard or a D-pad, this page used to open with
	# nothing focused — the arrows, Tab and the D-pad had nothing to move
	# from and there was no way back without a mouse. Up walks the list.
	back.grab_focus()
	set_process(false)
	# Back on the page while a pack is still being added or read: held as
	# the press that started it held it.
	if CardPacks.is_adding() or CardPacks.is_rescanning():
		_hold()


## Switch [param id] on or off with the card pool rebuilt behind the
## hourglass — the buttons' way and `Disable anyway`'s.
func _switch(id: String, on: bool) -> void:
	_pool_is_in()
	if _busy:
		return
	var ids: Array[String] = [id]
	CardPacks.set_enabled_many(ids, on, true)
	_wait_for_the_pool()


## Rescan, the same way. The hourglass is drawn first and the folder read
## two frames later; the packs' checks then run on worker threads
## ([method CardPacks.rescan_in_background], smoothness campaign
## 2026-12-01: the Rescan was one frame of 0.3 s, about 0.6 s with real
## packs), or in one go where no thread may run ([method CardPacks.rescan]).
func _rescan() -> void:
	_pool_is_in()
	if _busy or not CardPacks.change_refusal().is_empty():
		return
	_busy = true
	_rescan_in = 2
	_working.visible = true
	set_process(true)
	_refresh()


## True while the pool a press here asked for is still being built.
func is_working() -> bool:
	return _busy


func _wait_for_the_pool() -> void:
	if not CardRegistry.is_loading() or CardRegistry.poll():
		return
	_hold()


## The hourglass up and the buttons that change the packs held until
## [method _pool_is_in].
func _hold() -> void:
	_busy = true
	_working.visible = true
	set_process(true)
	_refresh()


## `Add pack...` ANSWERED (campaign 2026-12-02, shell-1): the zip is
## copied and checked beside the window ([method CardPacks.add_pack]),
## then the folder read again and the pool rebuilt; the hourglass stands
## from the file box's answer until all of that is in. The last add's
## line goes until this one's comes.
func _on_add_started(_shown: String) -> void:
	_add_note.visible = false
	_hold()


func _process(_delta: float) -> void:
	if not _busy:
		set_process(false)
		return
	if _rescan_in > 0:
		_rescan_in -= 1
		if _rescan_in == 0 and not CardPacks.rescan_in_background():
			CardPacks.rescan(true)
		return
	if _pool_is_in():
		_refresh()


## The wait is over when the pool is in — whoever built it: the thread
## this page started, or something that asked for a card meanwhile and
## built it in place. True when that ended the wait just now.
func _pool_is_in() -> bool:
	if not _busy or _rescan_in > 0 or CardPacks.is_rescanning() or CardPacks.is_adding():
		return false
	if CardRegistry.is_loading() and not CardRegistry.poll():
		return false
	_busy = false
	_working.visible = false
	set_process(false)
	return true


func _refresh() -> void:
	_pool_is_in()
	var tenth := CardPacks.status(UrzaBlockPack.ID)
	_tenth_enable.disabled = not tenth.available or tenth.enabled
	_tenth_disable.disabled = not tenth.available or not tenth.enabled
	if tenth.available:
		_tenth_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if tenth.enabled else "Disabled", tenth.version, tenth.minimum_game_version]
		_tenth_status.text += "621 names · 636 printings · 591 new identities\n" \
			+ "Urza's Saga 335 · Urza's Legacy 143 · Urza's Destiny 143\nDeck Builder filters: Extras > Urza's Saga, Urza's Legacy, Urza's Destiny"
	else:
		_tenth_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			UrzaBlockPack.FILE_NAME, tenth.rejection]
	var ninth := CardPacks.status(TempestBlockPack.ID)
	_ninth_enable.disabled = not ninth.available or ninth.enabled
	_ninth_disable.disabled = not ninth.available or not ninth.enabled
	if ninth.available:
		_ninth_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if ninth.enabled else "Disabled", ninth.version, ninth.minimum_game_version]
		_ninth_status.text += "621 names · 636 printings · 574 new identities\n" \
			+ "Tempest 335 · Stronghold 143 · Exodus 143\nDeck Builder filters: Extras > Tempest, Stronghold, Exodus"
	else:
		_ninth_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			TempestBlockPack.FILE_NAME, ninth.rejection]
	var eighth := CardPacks.status(MirageBlockPack.ID)
	_eighth_enable.disabled = not eighth.available or eighth.enabled
	_eighth_disable.disabled = not eighth.available or not eighth.enabled
	if eighth.available:
		_eighth_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if eighth.enabled else "Disabled", eighth.version, eighth.minimum_game_version]
		_eighth_status.text += "669 names · 684 printings · 621 new identities\n" \
			+ "Mirage 335 · Visions 167 · Weatherlight 167\nDeck Builder filters: Extras > Mirage, Visions, Weatherlight"
	else:
		_eighth_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			MirageBlockPack.FILE_NAME, eighth.rejection]
	var seventh := CardPacks.status(FifthEditionPack.ID)
	_seventh_enable.disabled = not seventh.available or seventh.enabled
	_seventh_disable.disabled = not seventh.available or not seventh.enabled
	if seventh.available:
		_seventh_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if seventh.enabled else "Disabled", seventh.version, seventh.minimum_game_version]
		_seventh_status.text += "434 names · 449 printings · 0 new identities\nDeck Builder filter: Extras > Fifth Edition"
	else:
		_seventh_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			FifthEditionPack.FILE_NAME, seventh.rejection]
	var sixth := CardPacks.status(PortalPack.ID)
	_sixth_enable.disabled = not sixth.available or sixth.enabled
	_sixth_disable.disabled = not sixth.available or not sixth.enabled
	if sixth.available:
		_sixth_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if sixth.enabled else "Disabled", sixth.version, sixth.minimum_game_version]
		# BOTH OF ITS SETS (bug campaign 2026-10-12, b2-8): Pack 6 is Portal
		# and Portal Second Age, counted from the pack's own manifest.
		var counts: Dictionary = sixth.get("counts", PortalPack.COUNTS)
		_sixth_status.text += "%d names · %d printings · %d new identities\n" % [
			int(counts.get("distinct_cards", 0)), int(counts.get("published_printings", 0)),
			int(counts.get("new_rules_identities", 0))] \
			+ "Portal %d · Second Age %d\nDeck Builder filters: Extras > Portal, Second Age" % [
				int(PortalPack.SET_COUNTS["por"][1]), int(PortalPack.SET_COUNTS["p02"][1])]
	else:
		_sixth_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			PortalPack.FILE_NAME, sixth.rejection]
	var fifth := CardPacks.status(AlliancesPack.ID)
	_fifth_enable.disabled = not fifth.available or fifth.enabled
	_fifth_disable.disabled = not fifth.available or not fifth.enabled
	if fifth.available:
		_fifth_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if fifth.enabled else "Disabled", fifth.version, fifth.minimum_game_version]
		_fifth_status.text += "144 names · 199 printings · 144 new identities\nDeck Builder filter: Extras > Alliances"
	else:
		_fifth_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			AlliancesPack.FILE_NAME, fifth.rejection]
	var fourth := CardPacks.status(HomelandsPack.ID)
	_fourth_enable.disabled = not fourth.available or fourth.enabled
	_fourth_disable.disabled = not fourth.available or not fourth.enabled
	if fourth.available:
		_fourth_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if fourth.enabled else "Disabled", fourth.version, fourth.minimum_game_version]
		_fourth_status.text += "115 names · 140 printings · 115 new identities\nDeck Builder filter: Extras > Homelands"
	else:
		_fourth_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			HomelandsPack.FILE_NAME, fourth.rejection]
	var third := CardPacks.status(IceAgePack.ID)
	_third_enable.disabled = not third.available or third.enabled
	_third_disable.disabled = not third.available or not third.enabled
	if third.available:
		_third_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if third.enabled else "Disabled", third.version, third.minimum_game_version]
		_third_status.text += "373 names · 383 printings · 346 new identities\nDeck Builder filter: Extras > Ice Age"
	else:
		_third_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			IceAgePack.FILE_NAME, third.rejection]
	var second := CardPacks.status(FallenEmpiresPack.ID)
	_second_enable.disabled = not second.available or second.enabled
	_second_disable.disabled = not second.available or not second.enabled
	if second.available:
		_second_status.text = "Status: %s — Version: %s — Minimum game: %s\n" % [
			"Enabled" if second.enabled else "Disabled", second.version, second.minimum_game_version]
		_second_status.text += "102 unique cards · 187 printings\nDeck Builder filter: Extras > Fallen Empires"
	else:
		_second_status.text = "Status: Not available\nExpected: %s\nReason: %s" % [
			FallenEmpiresPack.FILE_NAME, second.rejection]
	var state := CardPacks.status(CardPacks.ID)
	var available := bool(state.get("available", false))
	var enabled := bool(state.get("enabled", false))
	_enable.disabled = not available or enabled
	_disable.disabled = not available or not enabled
	if available:
		var counts: Dictionary = state.get("counts", {})
		_status.text = "Status: %s\nVersion: %s\nMinimum game version: %s\n" % [
			"Enabled" if enabled else "Disabled",
			String(state.get("version", "unknown")),
			String(state.get("minimum_game_version", "unknown"))]
		_status.text += "%s set entries · %d unique cards\n%s" % [
			_grouped(int(counts.get("named_set_entries", 0))),
			int(counts.get("distinct_cards", 0)),
			GamePaths.shown(String(state.get("path", "")))]
	else:
		_status.text = "Status: Not available\nExpected: %s\n%s\nReason: %s" % [
			CardPacks.FILE_NAME, GamePaths.shown(String(state.get("path", ""))),
			String(state.get("rejection", "not found"))]
	var refusal := CardPacks.change_refusal()
	var rescan := find_child("Rescan", true, false) as Button
	rescan.disabled = not refusal.is_empty() or _busy
	rescan.tooltip_text = refusal
	var add := find_child("AddPack", true, false) as Button
	add.disabled = OS.has_feature("web") or not refusal.is_empty() or _busy
	add.tooltip_text = refusal if not refusal.is_empty() else ADD_PACK_TOOLTIP
	# EVERY pack's pair — Pack 7's was missing until the bug pass of
	# 2026-10-03, so it stayed live under an SGManalink session's lock;
	# Pack 8's, Pack 9's and Pack 10's joined the list with their packs.
	for button in [_enable, _disable, _second_enable, _second_disable,
		_third_enable, _third_disable, _fourth_enable, _fourth_disable, _fifth_enable, _fifth_disable, _sixth_enable, _sixth_disable,
		_seventh_enable, _seventh_disable, _eighth_enable, _eighth_disable, _ninth_enable, _ninth_disable,
		_tenth_enable, _tenth_disable]:
		button.disabled = button.disabled or not refusal.is_empty() or _busy
		button.tooltip_text = refusal
	if not refusal.is_empty(): _status.text += "\n" + refusal


func _on_pack_changed(_id: String, _enabled: bool) -> void:
	_refresh()


## The line under the buttons says what the last `Add pack...` came to.
func _on_pack_added(result: Dictionary) -> void:
	_add_note.text = String(result.get("message", ""))
	_add_note.visible = _add_note.text != ""


func _request_disable(id := CardPacks.ID) -> void:
	var warning := CardPacks.disable_warning(id)
	if warning == "":
		_switch(id, false)
		return
	if is_instance_valid(_warning):
		return
	_warning = UiChrome.action_popup(self, "Current deck uses " + CardPacks.label_for(id), warning, [
		{"label": "Keep enabled", "name": "KeepEnabled", "cancel": true},
		{"label": "Disable anyway", "name": "DisableAnyway",
			"callable": _switch.bind(id, false)},
	], 570.0)
	_warning.tree_exited.connect(func() -> void: _warning = null)


## ESCAPE IS BACK (bug campaign 2026-10-12, r2-9) — to Options, the room
## this page is opened from; Escape, pad B, the Quest's back gesture and
## the R36's Start all arrive as `ui_cancel`. With the warning up it is
## the warning's `Keep enabled` instead.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel", false, true):
		return
	accept_event()
	var popup := UiChrome.open_popup(self)
	if popup != null:
		UiChrome.dismiss_popup(popup)
	else:
		_back()


## Back to Options, the room this page is opened from — the button's way
## and Escape's.
func _back() -> void:
	get_tree().change_scene_to_file("res://game/options_screen.tscn")


static func _grouped(value: int) -> String:
	var digits := str(value)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return digits + out
