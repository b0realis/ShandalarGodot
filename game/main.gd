class_name MainScreen
extends Control
## Title screen — the stone menu column over the original title art,
## plus the corner wordmark, card sets, version and future Manalink entry.
## Magic Battle opens setup; SGManalink opens an isolated local playtest.
## The adventure mode (M5) will grow this menu; the flow stays:
## menu -> setup -> duel.


## The shell column's button size. Eight entries have to sit clear of the
## title art's own lettering; see the column in [method _ready].
const MENU_BUTTON := Vector2(228, 36)
## The gap between them.
const MENU_GAP := 6
## Letters to match: the default 22 is cut by a 36px-high frame.
const MENU_FONT := 21
## Faked weight — MagicMedieval ships no bold ([method UiChrome.menu_button]).
const MENU_BOLD := 0.05
## [QoL] The future online mode's square, separate from the menu column.
const MANALINK_SIZE := Vector2(72, 72)



## The flag that turns the shipped game into the Deck Lab.
##
## THE EXPORTED BINARY WILL NOT RUN `--script`. That flag is honoured by
## the editor and by a debug template; a release template ignores it and
## launches the game instead (measured 2026-09-05: the process simply ran
## the title screen until the timeout killed it). So the lab cannot be
## reached from outside — it has to be let in from the inside, and the
## title screen is the first of our code that runs.
##
## The cost is one string comparison before anything is built, and the
## gain is that a player who downloaded a 296 MB zip has the same
## thousand-game deck tester the developers use, against the same engine
## that just played their duel. `DeckLab/README.md` is its manual and
## ships beside the binary.
const DECK_LAB_FLAG := "--deck-lab"
## The Lab's feeder by the same door (2026-09-25): `auto_deck.sh` in a
## release is `--auto-deck`, and DeckLab/auto_deck_cli.gd builds the
## field the Lab then plays.
const AUTO_DECK_FLAG := "--auto-deck"
## The questions a program asks before it spends a run (2026-09-27):
## `lab_query.sh` in a release is `--lab-query`, and
## DeckLab/lab_query.gd answers `check`, `packs` and `cards` as JSON.
const LAB_QUERY_FLAG := "--lab-query"
## A program in a seat (2026-09-27): `referee.sh` in a release is
## `--referee`, and DeckLab/referee.gd plays one duel through a pipe —
## the seat's legal options and view out as JSON, its action back in.
## This is the referee's ONLY door, checkout included: the lobby
## classes it names read the CardPacks autoload at compile time, which
## a `--script` main loop is compiled before.
const REFEREE_FLAG := "--referee"
## Release-only integration probe: validates a real external ZIP, activates
## its dormant trusted scripts, checks every set-specific art pair, then exits.
const VERIFY_PACK_1_FLAG := "--verify-pack-1"
const VERIFY_PACK_2_FLAG := "--verify-pack-2"
const VERIFY_PACK_3_FLAG := "--verify-pack-3"
const VERIFY_PACK_4_FLAG := "--verify-pack-4"
const VERIFY_PACK_5_FLAG := "--verify-pack-5"
## The Mirage block (Pack 8): [method pack_8_probe] behind the same door.
const VERIFY_PACK_8_FLAG := "--verify-pack-8"
## The Tempest block (Pack 9): [method pack_9_probe] behind the same door.
const VERIFY_PACK_9_FLAG := "--verify-pack-9"
## The Urza block (Pack 10): [method pack_10_probe] behind the same door.
const VERIFY_PACK_10_FLAG := "--verify-pack-10"
## Every pack check, for [method launch_help].
const VERIFY_PACK_FLAGS: Array[String] = [VERIFY_PACK_1_FLAG, VERIFY_PACK_2_FLAG,
	VERIFY_PACK_3_FLAG, VERIFY_PACK_4_FLAG, VERIFY_PACK_5_FLAG,
	VERIFY_PACK_8_FLAG, VERIFY_PACK_9_FLAG, VERIFY_PACK_10_FLAG]
## A tester's tool, for walking a campaign quickly: started with
## `-- --debug-win`, Ctrl+Shift+2 visits the Pack 2 departure coast, and
## Ctrl+Shift+W wins a duel played on this computer
## ([member DuelScreen.debug_win], set by [method read_debug_win] at start
## and never saved). No door in the game leads to it.
const DEBUG_WIN_FLAG := "--debug-win"

## The corner line that reports a skin zip on its way (web builds).
var _fetching: Label
var _manalink_notice: Control
## The screen a press is waiting to open until the pool is in, the
## button that was pressed and the label it will get back ([method _open]).
var _pending_open := ""
var _waiting_button: Button = null
var _waiting_text := ""
var _pack_notice: Control
var _pack_warning: Control
var _version_label: Label
## The globe that opens the lobby, which takes the ring back when the
## lobby closes ([method _open_manalink_notice]).
var _manalink_button: Button


func _ready() -> void:
	# BEFORE THE SCREEN IS BUILT, and before the card pool is loaded: the
	# lab loads its own and the shell has nothing to contribute to a
	# headless run.
	if OS.get_cmdline_user_args().has(DECK_LAB_FLAG):
		_run_headless_tool(DECK_LAB_FLAG, "res://DeckLab/simulate.gd")
		return
	if OS.get_cmdline_user_args().has(AUTO_DECK_FLAG):
		_run_headless_tool(AUTO_DECK_FLAG, "res://DeckLab/auto_deck_cli.gd")
		return
	if OS.get_cmdline_user_args().has(LAB_QUERY_FLAG):
		_run_headless_tool(LAB_QUERY_FLAG, "res://DeckLab/lab_query.gd")
		return
	if OS.get_cmdline_user_args().has(REFEREE_FLAG):
		_run_headless_tool(REFEREE_FLAG, "res://DeckLab/referee.gd")
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_1_FLAG):
		_verify_exported_pack_1()
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_2_FLAG):
		_verify_exported_pack_2()
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_3_FLAG):
		_verify_exported_pack_3()
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_4_FLAG):
		_verify_exported_pack_4()
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_5_FLAG):
		_verify_exported_pack_5()
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_8_FLAG):
		_verify_exported_pack_8()
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_9_FLAG):
		_verify_exported_pack_9()
		return
	if OS.get_cmdline_user_args().has(VERIFY_PACK_10_FLAG):
		_verify_exported_pack_10()
		return
	if wants_help(OS.get_cmdline_user_args()):
		print(launch_help(str(ProjectSettings.get_setting("application/config/version", ""))))
		get_tree().quit(0)
		return
	read_debug_win(OS.get_cmdline_user_args())
	# NO `CardRegistry.ensure_loaded()` HERE ANY MORE (2026-09-30). It
	# stood on this line for a year and cost the Meta Quest 4.6 of its
	# 9.1 seconds to the title: nothing on this screen reads a card. The
	# pool builds on a thread the `CardPacks` autoload started, the
	# version corner says so until it is done ([method _refresh_version],
	# [method _process]), and the first screen that asks for a card waits
	# for the thread.
	var title_bg := GameSkin.texture("title_background")
	if title_bg != null:
		var bg := TextureRect.new()
		bg.texture = title_bg
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)

	# The season's greeting, over the painting and under everything else
	# ([ChristmasGreeting]); nothing outside the Christmas weeks.
	var greeting := ChristmasGreeting.make()
	if greeting != null:
		add_child(greeting)

	# Lower-right, clear of the big Magic logo and "The Gathering" text.
	#
	# THE COLUMN IS SIZED BY WHAT IT MUST CLEAR. Eight entries at the old
	# 260x46 would reach up into "The Gathering" — the 2026-09-03 playtest
	# asked for the menu "juuust a little bit" left and lower with smaller
	# buttons, which is the same instruction stated as a measurement: the
	# painting's title text ends around y=400 of 800, so eight buttons,
	# their gaps and the bottom inset have to fit in what is below it.
	var box := VBoxContainer.new()
	box.name = "MenuColumn"
	box.add_theme_constant_override("separation", MENU_GAP)
	box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# With grow BEGIN, position marks the BOTTOM-RIGHT corner the column
	# grows up-left from.
	#
	# X IS MEASURED OFF THE PAINTING, not guessed. The 2026-09-04 playtest
	# asked for the column centred under "The Gathering". `Shellscreen`
	# is 640x480 shown COVERED in a 1280x800 window, so it scales x2 and
	# the horizontal mapping is exactly 2x: the subtitle's lettering runs
	# x=612..1178 on screen (the (R) sits outside it, at 1205), so its
	# centre is 895. A 228-wide column centred there has its right edge at
	# 1009, which is 271 in from the right anchor.
	#
	# Y IS MEASURED THE SAME WAY, and the strip is TIGHT. The subtitle's
	# lowest ink is not its baseline but the descender of "Gathering"'s
	# g, which reaches y=432; the screen ends at 800. That leaves 368px
	# for a column that stood 358 tall, i.e. TEN pixels of slack, spent
	# 6 above and 4 below — which is why Exit sat on the screen edge
	# (2026-09-04 playtest). Air at the bottom therefore had to be bought,
	# not moved: [constant MENU_GAP] went 10 -> 6, freeing 28px, and the
	# inset went 4 -> 26. The column is now 330 tall at y=444..774 — 12px
	# clear of the g and 26 clear of the edge, and its mass sits 8px
	# higher than before.
	box.position += Vector2(-271, -26)
	add_child(box)

	var battle := _menu_button("Magic Battle")
	battle.pressed.connect(_open.bind("res://game/setup_screen.tscn", battle))
	box.add_child(battle)

	# THE GAUNTLET — the fourth 1997 duel mode, and until now the only one
	# this project had never had. `@SHELLSCREEN_DUEL`
	# (`Program/UIStrings.txt:5-11`) lists the shell's four duel modes with
	# their own one-line descriptions and NUMBERS them; the gauntlet is
	# entry 2, directly under `1Solo &Duel` — which is our Magic Battle —
	# so it sits directly under it here. The tooltip is the entry's own
	# description, after the colon, exactly as Deck Builder's is:
	#     `2&Gauntlet:Defeat as many opponents in a row as possible.`
	var gauntlet := _menu_button("Gauntlet")
	gauntlet.tooltip_text = "Defeat as many opponents in a row as possible."
	gauntlet.pressed.connect(
		_open.bind("res://game/duel/gauntlet_screen.tscn", gauntlet))
	box.add_child(gauntlet)

	# THE ADVENTURE'S FRONT DOOR (M5, `docs/ROADMAP.md`): the Embark
	# screen, where a new adventure's hero is made
	# (`game/adventure/embark_screen.gd`); Adventure there makes the world
	# and sets the hero walking in it. Straight there (the owner,
	# 2026-11-20: *"remove Shandalar - still in development warning window
	# when clicking Shandalar in main menu!"*); the notice it opened first
	# since 2026-10-27 is gone.
	var shandalar := _menu_button("Shandalar")
	shandalar.tooltip_text = "Embark on an adventure in the world of Shandalar."
	shandalar.pressed.connect(
		_open.bind("res://game/adventure/embark_screen.tscn", shandalar))
	box.add_child(shandalar)

	# THE ADVENTURES SAVED (2026-10-22): an adventure is saved the moment
	# its world is made ([AdventurePlayer]); this opens the list to take one
	# up again ([LoadAdventureScreen]) — with none saved yet too, when its
	# note says how one comes to be (the 0.60.19 bug pass, h9-1): a popup
	# with only OK stood in for the empty list, so Import, beside it, could
	# not be reached on the very device an adventure is brought to.
	var save_load := _menu_button("Save / Load")
	save_load.tooltip_text = "Take up a saved adventure again."
	save_load.pressed.connect(
		_open.bind("res://game/adventure/load_adventure_screen.tscn", save_load))
	box.add_child(save_load)

	# `@SHELLSCREEN_TOOLS` (shandalar-src/Program/UIStrings.txt) lists the
	# original shell's Tools page as "&Deck Builder:Build or Modify decks."
	# — the button's label and, after the colon, its own description, which
	# the 1997 shell showed as a status line and we show as a cue card.
	var deck_builder := _menu_button("Deck Builder")
	deck_builder.tooltip_text = "Build or Modify decks."
	deck_builder.pressed.connect(
		_open.bind("res://game/deck_builder/deck_builder_screen.tscn", deck_builder))
	box.add_child(deck_builder)

	var options := _menu_button("Options")
	options.pressed.connect(_open.bind("res://game/options_screen.tscn", options))
	box.add_child(options)

	# HELP — directly above Exit, per the owner. The 1997 game reached its
	# help by right-clicking the dueling table (manual p.14: "One of the
	# options is Help"); we have no such context menu, so the reference gets
	# a front door on the shell instead. `game/help/help_screen.gd`.
	var help := _menu_button("Help")
	help.tooltip_text = "The mana, the rules, and every icon — explained."
	help.pressed.connect(_open.bind("res://game/help/help_screen.tscn", help))
	box.add_child(help)

	var exit_button := _menu_button("Exit")
	exit_button.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(exit_button)
	# THE KEYBOARD AND THE D-PAD START AT THE TOP (2026-09-27, the Steam
	# Deck release). Every shell button has taken focus since the ring
	# was drawn (`UiChrome.menu_button`), but nothing ever GAVE it, so
	# the arrows and a pad's D-pad had nothing to move from and Enter
	# nothing to press: the shell was a mouse-only room on a machine
	# with no mouse. The first entry holds it now, as every console menu
	# opens; the mouse is untouched, and a click moves the ring as it
	# always did.
	battle.grab_focus()
	_ring_on_return(box)


	# A bottom-right stack keeps the globe immediately above the version,
	# with download progress above BOTH so web fetching never covers it.
	var status := VBoxContainer.new()
	status.name = "OnlineCorner"
	status.add_theme_constant_override("separation", 6)
	status.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status.position += Vector2(-10, -8)
	add_child(status)

	# THE ART ON ITS WAY. A web build with no skin stored fetches the skin
	# and card packs from beside its page. Reserve only the available corner
	# width; a long progress line wraps instead of crossing the main menu.
	var fetching := Label.new()
	fetching.name = "Fetching"
	_corner_label(fetching, 12)
	fetching.custom_minimum_size.x = 240.0
	fetching.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fetching.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fetching.visible = SkinPack.busy()
	fetching.text = SkinPack.transfer_line(SkinPack.fetch_progress())
	status.add_child(fetching)
	_fetching = fetching
	SkinPack.fetch_progressed.connect(_on_fetch_progressed)

	# [QoL] Owner request, 2026-09-13: a square shell button wearing a
	# green globe, reserved for Manalink games; it opens the SGManalink
	# lobby (LAN play), and its tooltip says what that is.
	var online := UiChrome.menu_button("", MANALINK_SIZE, MENU_FONT, MENU_BOLD)
	online.name = "Manalink"
	# What the lobby is, in its own words (the bug campaign c12, h6-7): it
	# promised Internet games "later", and Internet play is parked.
	online.tooltip_text = "SGManalink - Magic duels and tournaments with players on your local network. No account, no Internet."
	online.size_flags_horizontal = Control.SIZE_SHRINK_END
	online.pressed.connect(_open_manalink_notice)
	_manalink_button = online
	status.add_child(online)
	var globe := ManalinkGlobe.new()
	globe.name = "Globe"
	online.add_child(globe)
	globe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,
		Control.PRESET_MODE_MINSIZE, 10.0)

	# Version tag stays at the bottom-right corner beneath the new button.
	var version := Label.new()
	version.name = "Version"
	_version_label = version
	_refresh_version()
	_corner_label(version, 12)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.add_child(version)

	# THE WORDMARK OVER THE CARD POOL, bottom-left. Both were here before
	# in some form — the name in this corner at 16px, the badges up in the
	# TOP-left — and the 2026-09-03 playtest asked for them stacked: the
	# badges down here, the name above them, and the name bigger. They say
	# two halves of one thing (what this is called, what it is made of), so
	# they now read as one mark instead of two unrelated corners.
	#
	# The column grows UP and RIGHT from the bottom-left corner, the mirror
	# of the button column's up-and-left.
	var corner := VBoxContainer.new()
	corner.name = "CatalogueCorner"
	corner.add_theme_constant_override("separation", 8)
	corner.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	corner.grow_horizontal = Control.GROW_DIRECTION_END
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	corner.position += Vector2(10, -8)
	add_child(corner)

	# Still the corner voice, not UiChrome's: this label sits on the title
	# PAINTING, whose bottom-left third measures 69/255 (PIL, 2026-09-03),
	# and pale ink on a hard shadow is what carries there. UiChrome's dark
	# INK is for text on the sandstone panels, which this is not.
	var wordmark := Label.new()
	wordmark.text = "ShandalarGodot"
	_corner_label(wordmark, 34)
	wordmark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	corner.add_child(wordmark)

	# THE CARD POOL: a row of badges saying which expansions this game is
	# made of. One per CardRegistry.SET_ORDER, a 1997 expansion symbol
	# where the original drew one and letters where it did not
	# (`game/set_badges.gd` carries the evidence for which is which). It
	# sits on a stone plaque rather than bare on the art like the wordmark:
	# that is TEXT, which the corner ink and its one-pixel shadow can carry
	# on any ground, while a 22px symbol on the title painting's own busy
	# stonework cannot.
	# Each badge answers a click with its set's own window: the date, how
	# much of it is in this game, and what the set was (the owner's ask,
	# 2026-09-03 — "each icon should be clickable with a mini popup ...
	# and mini lore info"). SetBadges knows the facts; the shell decides
	# where the window opens, which is what the signal is for.
	var row := SetBadges.new()
	row.name = "OriginalSets"
	row.set_clicked.connect(func(code: String) -> void:
		var facts := SetBadges.facts_for(code)
		UiChrome.explain_popup(self, String(facts.get("name", code)),
			SetBadges.describe(code), 520.0))
	var badges := UiChrome.panel_around(row, 8.0)
	badges.name = "OriginalSetPlaque"
	badges.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# [QoL] Numbered packs now have their own line below the original
	# plaque, not an ever-widening extension of the 1997 set strip.
	var pool_row := VBoxContainer.new()
	pool_row.name = "CardPool"
	pool_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pool_row.add_theme_constant_override("separation", 6)
	pool_row.add_child(badges)
	var packs := CardPackBadges.new()
	packs.name = "PackBadges"
	packs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	packs.pack_clicked.connect(_open_pack_notice)
	pool_row.add_child(packs)
	corner.add_child(pool_row)
	CardPacks.changed.connect(_on_card_pack_changed)
	CardPacks.rescanned.connect(_refresh_version)

	# THE TITLE SCREEN HAS MUSIC, and it is the SHELL'S — one bed, looping,
	# held by the `ShellMusic` autoload so it carries on unbroken into
	# Magic Battle, Options and Help and back. That file says what the
	# 1997 shell played (nothing) and how the bed was picked. The screens
	# with a bed of their own stop it when they start theirs, so this
	# screen has nothing to do on the way out.
	ShellMusic.play()
	_warm_when_pool_in()
	# --- campaign 2026-10-12 f-settings: settings.cfg trouble, said once ---
	_c2_fsettings_tell_problem()
	# --- end campaign 2026-10-12 f-settings ---
	_tell_missing_files()
	_tell_no_skin()


## THE SCREENS THE BUTTONS OPEN COMPILE IN THE BACKGROUND TOO (2026-09-30):
## once the menu stands, the title hands the engine's loader threads the
## three that cost a dead click cold — the setup screen, the deck builder
## and the SGManalink lobby. [ScreenWarmup] says why and what it costs;
## nothing here waits for them, and a click that comes first joins the
## load in flight. Options, Help and the Embark screen too since the
## smoothness campaign of 2026-12-01 (F4): their first click loaded for
## 276-318 ms, 12 ms and 593-663 ms on the desk.
const WARM_SCREENS: Array[String] = [
	"res://game/setup_screen.tscn",
	"res://game/deck_builder/deck_builder_screen.tscn",
	"res://game/sgmanalink/lobby.gd",
	"res://game/options_screen.tscn",
	"res://game/help/help_screen.tscn",
	"res://game/adventure/embark_screen.tscn",
]


func _warm_screens() -> void:
	ScreenWarmup.request(WARM_SCREENS)


## Has this title asked for [constant WARM_SCREENS] yet?
var _warmed := false


## THE WARM-UPS WAIT FOR THE CARD POOL (smoothness campaign 2026-12-16,
## sshell-1). Asked for as the title showed, they compiled while the
## pool's thread compiled the card scripts, and the two queued behind each
## other: with the ten packs on, the pool took 6.9 s on the desk instead
## of 4.3, and Magic Battle pressed as the title showed opened 7.1 s later
## instead of 4.5 — the four card screens cannot open before the pool
## anyway. So the title asks for them the frame the pool is in ([method
## _process]), at once when it is in already. A press held for the pool
## ([method _open]) opens that frame with nothing compiling beside it, and
## the warm-ups are asked for by the next title. Options, the Embark and
## the globe pressed before the pool is in compile at the click, as they
## did before their warm-ups.
func _warm_when_pool_in() -> void:
	if _warmed or CardRegistry.is_loading() or not _pending_open.is_empty():
		return
	_warmed = true
	_warm_screens()


## The fetch line follows the pack's own flag, not the signal alone: a
## -1 at the end of a download is "gone", not "unknown".
func _on_fetch_progressed(fraction: float) -> void:
	_fetching.visible = SkinPack.busy()
	_fetching.text = SkinPack.transfer_line(fraction)


func _refresh_version() -> void:
	if _version_label == null:
		return
	var version := String(ProjectSettings.get_setting(
		"application/config/version", "dev"))
	# The pool is still compiling on its thread: say so, and ask again
	# each frame until it is done — a count here would WAIT for it, which
	# is the wait this screen no longer pays.
	if CardRegistry.is_loading():
		_version_label.text = "v%s · loading cards…" % version
		set_process(true)
		return
	set_process(false)
	if CardRegistry.optional_pack_enabled() or not CardRegistry.extra_set_order().is_empty():
		_version_label.text = "v%s · %s set entries · %s unique cards" % [version,
			_grouped(CardRegistry.named_set_entry_count()), _grouped(CardRegistry.size())]
	else:
		_version_label.text = "v%s · %d cards" % [version, CardRegistry.size()]


## Only while the version corner waits for the pool ([method
## _refresh_version]) or a press does ([method _open]): the count fills
## in the frame the thread is done, and the held screen opens. A pool
## that was dropped meanwhile (a pack rescan under the wait) is neither
## loading nor loaded: the press goes through and the screen builds it
## in the foreground, as a toggle always has.
func _process(_delta: float) -> void:
	if not CardRegistry.poll() and CardRegistry.is_loading():
		return
	_refresh_version()
	_warm_when_pool_in()
	if _pending_open.is_empty():
		return
	var path := _pending_open
	_let_go()
	get_tree().change_scene_to_file(path)


static func _grouped(value: int) -> String:
	var digits := str(value)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return digits + out


func _on_card_pack_changed(_id: String, _enabled: bool) -> void:
	_refresh_version()


func _open_pack_notice(id: String) -> void:
	if is_instance_valid(_pack_notice):
		return
	var info := CardPacks.info(id)
	if info.is_empty():
		return
	var enabled := CardPacks.is_enabled(id)
	var counts: Dictionary = info.get("counts", {})
	var body := "%s\n\n" % String(info.get("description", ""))
	body += "Status: %s\n\n" % ("Enabled" if enabled else "Disabled")
	body += "%s adds %s named set entries: %s cross-set reprints and " % [
		CardPacks.label_for(id),
		_grouped(int(counts.get("pack_card_entries", 0))),
		_grouped(int(counts.get("reprint_entries", 0)))]
	body += "%d new rules identities. This pack's checklists contain " % \
		int(counts.get("new_rules_identities", 0))
	body += "%s set entries representing %d unique cards. The catalog " % [
		_grouped(int(counts.get("named_set_entries", 0))),
		int(counts.get("distinct_cards", 0)),
	]
	body += "preserves %s published collector slots.\n\n" % \
		_grouped(int(counts.get("published_printings", 0)))
	if id == CardPacks.ID:
		body += "The four new identities are Chaos Orb, Word of Command, "
		body += "Shahrazad, and Falling Star. "
	body += String(info.get("rules_note", ""))
	var refusal := CardPacks.change_refusal()
	if not refusal.is_empty(): body += "\n\n" + refusal
	_pack_notice = UiChrome.action_popup(self, "%s — %s" % [
		CardPacks.label_for(id), info.get("name", "Card pack")], body, [
		{"label": "Enable", "name": "Enable", "disabled": enabled or not refusal.is_empty(),
			"callable": _switch_pack.bind(id, true)},
		{"label": "Disable", "name": "Disable", "disabled": not enabled or not refusal.is_empty(),
			"callable": _request_disable_pack.bind(id)},
		{"label": "Close", "name": "Close"},
	], 620.0)
	_pack_notice.tree_exited.connect(func() -> void: _pack_notice = null)


## A pack switched from its notice, the card pool rebuilt on a thread as
## the Card Packs page has it rebuilt (smoothness campaign 2026-12-01, F1:
## the notice stood frozen with the button held down, 0.35 s with ten
## packs, 1.25 s the first time). Meanwhile the version corner says
## "loading cards…" and a card screen pressed waits for the pool
## ([method _open]); where no thread may run, it is rebuilt here as before.
func _switch_pack(id: String, on: bool) -> void:
	var ids: Array[String] = [id]
	CardPacks.set_enabled_many(ids, on, true)
	_refresh_version()


func _request_disable_pack(id: String) -> void:
	var warning := CardPacks.disable_warning(id)
	if warning == "":
		_switch_pack(id, false)
		return
	if is_instance_valid(_pack_warning):
		return
	_pack_warning = UiChrome.action_popup(self, "Current deck uses " + CardPacks.label_for(id),
		warning, [
			{"label": "Keep enabled", "name": "KeepEnabled"},
			{"label": "Disable anyway", "name": "DisableAnyway",
				"callable": _switch_pack.bind(id, false)},
		], 570.0)
	_pack_warning.tree_exited.connect(func() -> void: _pack_warning = null)


# --- the bug campaign c12, h4-9 + h1-3: Escape closes the title's popups ---
## ESCAPE CLOSES THE POPUP ON TOP (the bug campaign c12, h4-9 and h1-3):
## a pack's notice and its warning, a set badge's window (and, while it
## stood, the Shandalar notice's `Back`). Escape, a pad's B, the Quest's
## back gesture and the R36's Start all arrive as `ui_cancel`, and this
## screen had no ear for it. The popup's cancel action (or its only one)
## runs, else it simply closes ([method UiChrome.dismiss_popup]), as on
## the Options screen (`options_screen.gd`). With no popup up the key is left alone:
## the title is the way out of nowhere. The lobby takes its own Escape
## first (`lobby.gd`, `_unhandled_key_input`).
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel", false, true):
		return
	var popup := UiChrome.open_popup(self)
	if popup == null:
		return
	get_viewport().set_input_as_handled()
	# A popup of several live actions and no `cancel` one (a pack's notice:
	# Enable / Disable / Close) carries no cancel button at all — a null
	# meta is no meta — and asking for it is an engine error, so it simply
	# closes here, which is all the dismissal would do.
	if popup.has_meta(&"cancel_button"):
		UiChrome.dismiss_popup(popup)
	else:
		popup.queue_free()
# --- end the bug campaign c12, h4-9 + h1-3 ---


## Opening the lobby does not start a listener or connect automatically.
## The lobby script is loaded by path, not named: naming SgLobby here
## pulled the whole SGManalink script cluster (protocol, tournament,
## store — a cycle the compiler resolves in one go) into this screen's
## compile, before the title could show: this script loaded in 1,184 ms
## on the desk (2026-09-30) and in 181 ms without the name. [ScreenWarmup]
## compiles the lobby in the background instead, for the click.
func _open_manalink_notice() -> void:
	if is_instance_valid(_manalink_notice):
		return
	var viewport := get_viewport()
	var before: Control = viewport.gui_get_focus_owner() if viewport != null else null
	_manalink_notice = load("res://game/sgmanalink/lobby.gd").new()
	add_child(_manalink_notice)
	# THE RING BACK TO THE GLOBE (smoothness campaign 2026-12-01, F8): the
	# lobby closed left nothing focused, and the arrows and a pad's D-pad
	# did nothing until Tab or the mouse. As the title's popups give it
	# back ([UiChrome]), the button that opened it takes it — the globe,
	# shown as it was (a click's focus shows no ring).
	var opener: Control = before if before != null else _manalink_button
	var hidden := before == null or not before.has_focus(true)
	_manalink_notice.tree_exited.connect(_ring_back.bind(weakref(opener), hidden))


## [param was] takes the ring back once a window over the title closed,
## while it is still on the title and nothing else holds it.
func _ring_back(was: WeakRef, hidden: bool) -> void:
	var viewport: Viewport = get_viewport() if is_inside_tree() else null
	if viewport == null or viewport.gui_get_focus_owner() != null:
		return
	var control := was.get_ref() as Control
	if control == null or not control.is_inside_tree() or not control.is_visible_in_tree() \
			or control.focus_mode == Control.FOCUS_NONE:
		return
	control.grab_focus(hidden)


## [constant DEBUG_WIN_FLAG] among [param args]: the duel screen's debug
## key is on for the rest of this run. Its script is loaded by path, and
## only with the flag: naming [DuelScreen] here would compile the whole
## duel into the title's start (see [method _open_manalink_notice]). The
## script keeps its static for the run (a script with statics stays
## loaded); the title shown again reads the same line to the same end.
## Whether [param args] (the user args) ask for [method launch_help]
## ([method LaunchHelp.asked]: `-h` or `--help` beside no tool's switch —
## `-- --deck-lab --help` is the Deck Lab's own manual).
static func wants_help(args: PackedStringArray) -> bool:
	return LaunchHelp.asked(args)


## THE GAME'S OWN HELP (0.60.16, the owner's ask of 2026-11-04; see
## [LaunchHelp]): the switches the game reads after the engine's `--`, and
## the variables it reads, for a terminal (each line under 80 characters).
static func launch_help(version: String) -> String:
	var packs := PackedStringArray()
	for flag in VERIFY_PACK_FLAGS:
		packs.append(flag.trim_prefix("--verify-pack-"))
	return "\n".join([
		"Shandalar %s" % version,
		"",
		"Usage: Shandalar [engine options] -- [game switches]",
		"The game's switches go after \"--\". Before it go the engine's own",
		"(--fullscreen, --resolution WxH, --headless...); a bare --help lists",
		"those. On Windows, use Shandalar.console.exe to see this in a terminal.",
		"",
		"Play:",
		"  %-22s a tester's tool: Ctrl+Shift+W wins a duel played on" % DEBUG_WIN_FLAG,
		"  %-22s this computer; Ctrl+Shift+2 goes to the harbor of" % "",
		"  %-22s the first adventure plugin ticked on Embark" % "",
		"  %-22s the timing log: logs/perf.log in the user folder," % PerfLog.FLAG,
		"  %-22s and on stderr" % "",
		"  %-22s this list" % "-h, --help",
		"",
		"Tools (no window: add --headless before \"--\"; TOOL --help is its manual):",
		"  %-22s the Deck Lab: decks played against each other" % (DECK_LAB_FLAG + " ..."),
		"  %-22s the AutoDeck builder" % (AUTO_DECK_FLAG + " ..."),
		"  %-22s check, packs, cards: answers as JSON" % (LAB_QUERY_FLAG + " ..."),
		"  %-22s one duel through a pipe, a program in a seat" % (REFEREE_FLAG + " ..."),
		# "pack" alone (2026-11-06): with Pack 10 the list is two digits
		# longer, and "card pack" took the line past 79 columns.
		"  %-22s check pack N's zip, then quit (N: %s)" % ["--verify-pack-N", ",".join(packs)],
		"",
		"Environment:",
		"  %-22s the timing log, as %s" % [PerfLog.ENV + "=1", PerfLog.FLAG],
		"  %-22s card pack N's zip from PATH" % "SHANDALAR_PACK_N=PATH",
		"  %s" % (Settings.HANDHELD_ENV + "=NAME"),
		"  %-22s a handheld's defaults (steam-deck, arkos)" % "",
	])


static func read_debug_win(args: PackedStringArray) -> void:
	if args.has(DEBUG_WIN_FLAG):
		load("res://game/duel/duel_screen.gd").set(&"debug_win", true)
		load("res://game/adventure/world/world_screen.gd").set(&"debug_campaign", true)


## Hand the rest of the command line to the Deck Lab and quit with its
## exit code.
##
## `simulate.gd` and `auto_deck_cli.gd` extend [SceneTree] because each
## is normally the whole program; constructed here the tool is an
## ordinary Object that happens to build a root window, so it is freed
## explicitly rather than left to a queue it never reaches. Nothing of
## the shell is touched — this function does not return.
func _run_headless_tool(flag: String, script_path: String) -> void:
	var args := OS.get_cmdline_user_args()
	var forwarded := PackedStringArray()
	for arg in args:
		if arg != flag:
			forwarded.append(arg)
	var tool: Object = load(script_path).new()
	var code := 1
	if tool.has_method("_main"):
		code = int(tool.call("_main", forwarded))
	tool.free()
	get_tree().quit(code)


func _verify_exported_pack_1() -> void:
	var was_enabled := Settings.enabled_card_packs().has(CardPacks.ID)
	var failures: Array[String] = []
	if not CardPacks.has_pack(CardPacks.ID):
		failures.append("the exact ZIP was not discovered or validated")
	elif not CardPacks.set_enabled(CardPacks.ID, true):
		failures.append("Pack 1 could not be enabled")
	else:
		if CardRegistry.size() != 901 \
				or CardRegistry.named_set_entry_count() != 1270:
			failures.append("the enabled registry did not reach 901 / 1,270")
		for name in CardPacks.ADDED_NAMES:
			if not CardRegistry.has_card(name):
				failures.append("dormant card script missing: " + name)
		var orb := CardRegistry.get_card("Chaos Orb") if \
			CardRegistry.has_card("Chaos Orb") else null
		var star := CardRegistry.get_card("Falling Star") if \
			CardRegistry.has_card("Falling Star") else null
		if orb == null or orb.activated_abilities.is_empty() \
				or not (orb.activated_abilities[0].effects[0] is RandomDestroyEffect):
			failures.append("Chaos Orb's exported effect script did not load")
		if star == null or star.spell_effects.is_empty() \
				or not (star.spell_effects[0] is CoinFlipDamageEffect):
			failures.append("Falling Star's exported effect script did not load")
		var art_count := 0
		for row in CardPacks.entry_records(CardPacks.ID):
			for full_card in [false, true]:
				if CardPacks.art_path(String(row.get("name", "")),
						String(row.get("set", "")), full_card) == "":
					failures.append("mounted artwork missing: %s / %s" % [
						row.get("set", ""), row.get("name", "")])
				else:
					art_count += 1
		if art_count != 746:
			failures.append("expected 746 mounted set-art files, found %d" % art_count)
	CardPacks.set_enabled(CardPacks.ID, was_enabled)
	if failures.is_empty():
		print("PACK 1 EXPORT VERIFY OK — 901 identities, 1,270 set entries, "
			+ "746 set-art files, dormant scripts loaded")
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("PACK 1 EXPORT VERIFY FAILED: " + failure)
		get_tree().quit(2)


## Export probe changes enablement in memory only, never player settings.
func _verify_exported_pack_2() -> void:
	var before := Settings.enabled_card_packs()
	var failures: Array[String] = []
	if not CardPacks.has_pack(FallenEmpiresPack.ID):
		failures.append("the exact Pack 2 ZIP was not discovered or validated")
	else:
		Settings.set_value("enabled_card_packs", [FallenEmpiresPack.ID], false)
		CardPacks._configure_registry()
		CardRegistry.ensure_loaded()
		if CardRegistry.size() != 999 or CardRegistry.names_in_set("fem").size() != 102:
			failures.append("expected 999 identities including 102 Fallen Empires cards")
		for name in FallenEmpiresPack.names():
			if not CardRegistry.has_card(name):
				failures.append("missing dormant implementation: " + name)
			for full in [false, true]:
				var path := CardPacks.art_path(name, "fem", full)
				if path == "" or Image.load_from_file(path) == null:
					failures.append("missing or unreadable artwork: " + name)
		var thallid := CardRegistry.get_card("Thallid") if CardRegistry.has_card("Thallid") else null
		if thallid == null or not thallid.activated_abilities[0].effects[0] is CreateTokenEffect:
			failures.append("the exported shared token effect did not load")
		for key in ["set_icon_fem", "filter_fem_on", "filter_fem_off",
				"filter_source_on", "filter_source_off", "filter_pack1_on", "filter_pack1_off"]:
			var symbol := GameSkin.our_art(key)
			if symbol == null or symbol.get_image().is_empty():
				failures.append("missing exported crown/medallion artwork: " + key)
		# Exercise the shipped cost-first planner, not just metadata loading.
		var probe := MtgGame.new()
		probe.setup(["Forest", "Forest"], ["Forest", "Forest"])
		probe.start(0)
		for name in ["Forest", "Implements of Sacrifice"]:
			var inst := CardInstance.new(CardRegistry.get_card(name), probe._next_instance_id, 0)
			probe._next_instance_id += 1
			probe._instances[inst.id] = inst
			probe._put_on_battlefield(inst, 0)
		var cost := ManaCost.parse("{B}{B}")
		var plan := ManaPlanner.plan(probe, 0, cost, 0)
		if plan.is_empty():
			failures.append("exported cost-first conversion planner returned no plan")
		else:
			for step in plan:
				if step[0] != null and probe.tap_for_mana(0, step[0], step[1]) != "":
					failures.append("exported mana conversion activation failed")
			if not probe.players[0].mana_pool.can_pay(cost):
				failures.append("exported conversion did not produce two black mana")
	Settings.set_value("enabled_card_packs", before, false)
	CardPacks._configure_registry()
	if failures.is_empty():
		print("PACK 2 EXPORT VERIFY OK — 999 identities, 102 Fallen Empires scripts, 204 decoded art files, 7 crown/medallion textures, executable mana conversion")
		get_tree().quit(0)
	else:
		for why in failures:
			printerr("PACK 2 EXPORT VERIFY FAILED: " + why)
		get_tree().quit(2)


## Packaging integration, not a claim that all card interactions passed.
## Pending rules are counted explicitly so a resource-only pass cannot hide
## an unfinished card. Never saves the temporary enabled-pack selection.
func _verify_exported_pack_3() -> void:
	var before := Settings.enabled_card_packs()
	var failures: Array[String] = []
	var pending := 0
	var art_count := 0
	if not CardPacks.has_pack(IceAgePack.ID):
		failures.append("the exact Pack 3 ZIP was not discovered or validated")
	else:
		Settings.set_value("enabled_card_packs", [IceAgePack.ID], false)
		CardPacks._configure_registry()
		CardRegistry.ensure_loaded()
		if CardRegistry.size() != 1243 or CardRegistry.names_in_set("ice").size() != 373:
			failures.append("expected 1,243 identities including 373 Ice Age names")
		for name in IceAgePack.names():
			if not CardRegistry.has_card(name):
				failures.append("missing card: " + name)
				continue
			var card := CardRegistry.get_card(name)
			if card.cast_condition.is_valid() and card.cast_condition.get_method() == "_pending": pending += 1
			for full in [false, true]:
				var path := CardPacks.art_path(name, "ice", full)
				var picture := Image.load_from_file(path) if path != "" else null
				if picture == null or picture.is_empty(): failures.append("missing or unreadable Ice Age artwork: " + name)
				else: art_count += 1
		for row in IceAgePack.scripts():
			if not ResourceLoader.exists(String(row.path)) or load(String(row.path)) == null:
				failures.append("missing dormant script: " + String(row.name))
		if pending > 0: failures.append("unfinished Ice Age rules: %d" % pending)
		for key in ["set_icon_ice", "filter_ice_on", "filter_ice_off"]:
			var symbol := GameSkin.our_art(key)
			if symbol == null or symbol.get_image().is_empty(): failures.append("missing Ice Age UI texture: " + key)
		var ghoul := CardRegistry.get_card("Ashen Ghoul")
		if ghoul == null or ghoul.activated_abilities.is_empty() or ghoul.activated_abilities[0].activation_zone != Mtg.Zone.GRAVEYARD:
			failures.append("exported graveyard ability did not load")
		var probe := MtgGame.new()
		probe.setup(["Forest", "Forest"], ["Forest", "Forest"])
		probe.start(0)
		var elf := CardInstance.new(CardRegistry.get_card("Adarkar Unicorn"), probe._next_instance_id, 0)
		probe._next_instance_id += 1
		probe._instances[elf.id] = elf
		probe._put_on_battlefield(elf, 0)
		elf.summoning_sick = false
		if probe.tap_for_mana(0, elf, 1) != "" or not probe.players[0].mana_pool.can_pay(ManaCost.parse("{1}{U}"), 0, ["cumulative_upkeep"]):
			failures.append("exported coupled restricted-mana ability failed")
		if probe.players[0].mana_pool.can_pay(ManaCost.parse("{1}{U}")):
			failures.append("exported restriction incorrectly paid an unrestricted cost")
	Settings.set_value("enabled_card_packs", before, false)
	CardPacks._configure_registry()
	if failures.is_empty():
		print("PACK 3 EXPORT RESOURCES OK — 1,243 identities, 373 Ice Age names, 346 dormant scripts, %d decoded artwork files, 3 UI textures; %d rules still pending" % [art_count, pending])
		get_tree().quit(0)
	else:
		for why in failures: printerr("PACK 3 EXPORT VERIFY FAILED: " + why)
		get_tree().quit(2)


## Real external ZIP and trusted dormant rules in an actual exported binary.
func _verify_exported_pack_4() -> void:
	var before := Settings.enabled_card_packs()
	var failures: Array[String] = []
	var art_count := 0
	if not CardPacks.has_pack(HomelandsPack.ID):
		failures.append("the exact Pack 4 ZIP was not discovered or validated")
	else:
		Settings.set_value("enabled_card_packs", [HomelandsPack.ID], false)
		CardPacks._configure_registry()
		CardRegistry.ensure_loaded()
		if CardRegistry.size() != 1012 or CardRegistry.names_in_set("hml").size() != 115:
			failures.append("expected 1,012 identities including 115 Homelands names")
		for name in HomelandsPack.names():
			var card := CardRegistry.get_card(name)
			if card == null:
				failures.append("missing card: " + name)
				continue
			if card.cast_condition.is_valid() and card.cast_condition.get_method() == "_pending": failures.append("unfinished rules: " + name)
			for full in [false, true]:
				var path := CardPacks.art_path(name, "hml", full)
				var picture := Image.load_from_file(path) if path != "" else null
				if picture == null or picture.is_empty(): failures.append("missing artwork: " + name)
				else: art_count += 1
		for row in HomelandsPack.scripts():
			if not ResourceLoader.exists(String(row.path)) or load(String(row.path)) == null: failures.append("missing dormant script: " + String(row.name))
		for key in ["set_icon_hml", "filter_hml_on", "filter_hml_off"]:
			var symbol := GameSkin.our_art(key)
			if symbol == null or symbol.get_image().is_empty(): failures.append("missing UI texture: " + key)
		var abbot := CardRegistry.get_card("Hazduhr the Abbot")
		if abbot == null or not abbot.activated_abilities[0].effects[0] is CreatureRedirectEffect: failures.append("typed damage-redirection effect failed to load")
		var oyster := CardRegistry.get_card("Giant Oyster")
		if oyster == null or oyster.activated_abilities[0].effects[0].ai_role != &"sustained_lock": failures.append("public AI effect metadata failed to load")
	Settings.set_value("enabled_card_packs", before, false)
	CardPacks._configure_registry()
	if failures.is_empty():
		print("PACK 4 EXPORT RESOURCES OK — 1,012 identities, 115 Homelands names/dormant scripts, %d decoded artwork files, 3 UI textures; zero pending rules" % art_count)
		get_tree().quit(0)
	else:
		for why in failures: printerr("PACK 4 EXPORT VERIFY FAILED: " + why)
		get_tree().quit(2)


func _verify_exported_pack_5() -> void:
	var before := Settings.enabled_card_packs()
	var failures: Array[String] = []
	var art_count := 0
	if not CardPacks.has_pack(AlliancesPack.ID):
		failures.append("the exact Pack 5 ZIP was not discovered or validated")
	else:
		Settings.set_value("enabled_card_packs", [AlliancesPack.ID], false)
		CardPacks._configure_registry()
		CardRegistry.ensure_loaded()
		if CardRegistry.size() != 1041 or CardRegistry.names_in_set("all").size() != 144:
			failures.append("expected 1,041 identities including 144 Alliances names")
		for name in AlliancesPack.names():
			var card := CardRegistry.get_card(name)
			if card == null:
				failures.append("missing card: " + name)
				continue
			if card.cast_condition.is_valid() and card.cast_condition.get_method() == "_pending": failures.append("unfinished rules: " + name)
			for full in [false, true]:
				var path := CardPacks.art_path(name, "all", full)
				var picture := Image.load_from_file(path) if path != "" else null
				if picture == null or picture.is_empty(): failures.append("missing artwork: " + name)
				else: art_count += 1
		for row in AlliancesPack.scripts():
			if not ResourceLoader.exists(String(row.path)) or load(String(row.path)) == null: failures.append("missing dormant script: " + String(row.name))
		for key in ["set_icon_all", "filter_all_on", "filter_all_off"]:
			var symbol := GameSkin.our_art(key)
			if symbol == null or symbol.get_image().is_empty(): failures.append("missing UI texture: " + key)
		var force := CardRegistry.get_card("Force of Will")
		if force == null or force.modes.size() != 2: failures.append("pitch payment modes failed to load")
		var browse := CardRegistry.get_card("Browse")
		if browse == null or browse.activated_abilities[0].effects[0].ai_role != &"library_selection": failures.append("public AI effect metadata failed to load")
	Settings.set_value("enabled_card_packs", before, false)
	CardPacks._configure_registry()
	if failures.is_empty():
		print("PACK 5 EXPORT RESOURCES OK — 1,041 identities, 144 Alliances names/dormant scripts, %d decoded artwork files, 3 UI textures; zero pending rules" % art_count)
		get_tree().quit(0)
	else:
		for why in failures: printerr("PACK 5 EXPORT VERIFY FAILED: " + why)
		get_tree().quit(2)


## The Mirage block (Pack 8) in the RUNNING binary — an export, or the
## source tree — with the real external ZIP (SHANDALAR_PACK_8 or the card
## pack folder) under an isolated profile. Prints one summary line either
## way and exits 0 when every check of [method pack_8_probe] passed, 1
## otherwise. Editor success is not export success: run it on the export.
func _verify_exported_pack_8() -> void:
	var report := pack_8_probe()
	var failures: Array = report["failures"]
	var counts: Dictionary = report["counts"]
	for why in failures: printerr("PACK 8 EXPORT VERIFY FAILED: " + String(why))
	print("PACK 8 EXPORT RESOURCES %s — %d identities; %d/%d dormant scripts loaded; %d/%d artwork pictures and %d/%d skin fallbacks decoded; %d/9 UI textures; %d rules pending; %d/5 payment checks; %d/5 AI metadata checks" % [
		"OK" if failures.is_empty() else "FAILED", counts.identities,
		counts.scripts, PACK_8_SCRIPTS, counts.art, PACK_8_ART, counts.fallbacks,
		PACK_8_FALLBACKS, counts.textures, counts.pending, counts.payment, counts.ai])
	get_tree().quit(0 if failures.is_empty() else 1)


## What [method pack_8_probe] expects of the real archive: the pool with
## Pack 8 alone, the 621 new identities plus the 31 shared reprints it
## provides, an art crop and a full-card scan for each of the 684
## printings, and both fallbacks for each of the 652 names.
const PACK_8_POOL := 1549
const PACK_8_SCRIPTS := 652
const PACK_8_ART := 1368
const PACK_8_FALLBACKS := 1304


## The checks behind [constant VERIFY_PACK_8_FLAG]: {failures, counts}.
## Enables Pack 8 IN MEMORY ONLY (never saved) and restores the previous
## selection before returning. Static, so the suite runs the very same
## checks against its metadata-only fixture, whose missing pictures are
## then the only failures (tests/ui/test_pack_8_verify_probe.gd).
static func pack_8_probe() -> Dictionary:
	var counts := {"identities": 0, "scripts": 0, "art": 0, "fallbacks": 0,
		"textures": 0, "pending": 0, "payment": 0, "ai": 0}
	var failures: Array[String] = []
	if not CardPacks.has_pack(MirageBlockPack.ID):
		failures.append("the exact Pack 8 ZIP was not discovered or validated")
		return {"failures": failures, "counts": counts}
	var before := Settings.enabled_card_packs()
	Settings.set_value("enabled_card_packs", [MirageBlockPack.ID], false)
	CardPacks._configure_registry()
	CardRegistry.ensure_loaded()
	counts.identities = CardRegistry.size()
	if CardRegistry.size() != PACK_8_POOL:
		failures.append("expected %d identities with Pack 8 alone, found %d" % [PACK_8_POOL, CardRegistry.size()])
	for code in MirageBlockPack.SET_COUNTS:
		var wanted := int(MirageBlockPack.SET_COUNTS[code][1])
		if CardRegistry.names_in_set(code).size() != wanted:
			failures.append("expected %d %s names, found %d" % [wanted, code, CardRegistry.names_in_set(code).size()])
	# Every dormant script: the 621 new names and the 31 shared reprints.
	var rows := MirageBlockPack.scripts()
	if rows.size() != PACK_8_SCRIPTS:
		failures.append("expected %d dormant scripts, the contract lists %d" % [PACK_8_SCRIPTS, rows.size()])
	for row in rows:
		var name := String(row.name)
		var path := String(row.path)
		if not ResourceLoader.exists(path) or load(path) == null or not CardRegistry.has_card(name):
			failures.append("dormant script did not load: %s (%s)" % [name, path])
			continue
		counts.scripts += 1
		var card := CardRegistry.get_card(name)
		if card.cast_condition.is_valid() and card.cast_condition.get_method() == "_pending":
			counts.pending += 1
			failures.append("unfinished rules: " + name)
	# Every picture of every printing, decoded — not merely present.
	var missing: Array[String] = []
	for row in MirageBlockPack.printings():
		for full in [false, true]:
			var path := CardPacks.art_path(String(row.name), String(row.set), full, String(row.collector_number))
			var picture := Image.load_from_file(path) if path != "" else null
			if picture == null or picture.is_empty():
				missing.append("%s/%s #%s%s" % [row.set, row.name, row.collector_number, " (card)" if full else ""])
			else:
				counts.art += 1
	if counts.art != PACK_8_ART:
		failures.append("artwork: %d of %d pictures decoded; missing %d, e.g. %s" % [counts.art,
			PACK_8_ART, missing.size(), ", ".join(PackedStringArray(missing.slice(0, 4)))])
	var named: Array[String] = MirageBlockPack.new_names()
	for shared_name in MirageBlockPack.shared(): named.append(String(shared_name))
	missing.clear()
	for name in named:
		for suffix in [".jpg", "_card.jpg"]:
			var path: String = "res://skin/cardart/" + MirageBlockPack.snake(name) + String(suffix)
			var picture := Image.load_from_file(path) if FileAccess.file_exists(path) else null
			if picture == null or picture.is_empty(): missing.append(path.get_file())
			else: counts.fallbacks += 1
	if counts.fallbacks != PACK_8_FALLBACKS:
		failures.append("skin/cardart fallbacks: %d of %d decoded; missing %d, e.g. %s" % [counts.fallbacks,
			PACK_8_FALLBACKS, missing.size(), ", ".join(PackedStringArray(missing.slice(0, 4)))])
	# The palm, eye and skyship glyphs and their six Extras medallions.
	for code in MirageBlockPack.SET_COUNTS:
		for key in ["set_icon_" + code, "filter_%s_on" % code, "filter_%s_off" % code]:
			var symbol := GameSkin.our_art(key)
			if symbol == null or symbol.get_image() == null or symbol.get_image().is_empty():
				failures.append("missing UI texture: " + key)
			else:
				counts.textures += 1
	# Payment modes: loaded, then executed by the shipped engine.
	var blast := CardRegistry.get_card("Fireblast")
	var alternative: Dictionary = blast.modes[1] if blast != null and blast.modes.size() == 2 else {}
	if not Array(Dictionary(alternative.get("payment", {})).get("object_costs", [])).is_empty():
		counts.payment += 1
	else:
		failures.append("Fireblast's alternative cost (sacrifice two Mountains) did not load")
	var armor := CardRegistry.get_card("Armor of Thorns")
	if armor != null and armor.flash_rider: counts.payment += 1
	else: failures.append("the Mirage flash rider (Armor of Thorns) did not load")
	var cheetah := CardRegistry.get_card("King Cheetah")
	if cheetah != null and cheetah.keywords.has(Mtg.Keyword.FLASH): counts.payment += 1
	else: failures.append("King Cheetah's flash did not load")
	var spite := CardRegistry.get_card("Kaervek's Spite")
	if spite != null and spite.object_costs.size() == 2: counts.payment += 1
	else: failures.append("Kaervek's Spite's additional costs did not load")
	var played := _pack_8_play_probe()
	if played == "": counts.payment += 1
	else: failures.append(played)
	# Public AI metadata the fair planner reads.
	var ai := {
		"Fireblast's payment-row picker": blast != null and blast.ai_mode_picker.is_valid(),
		"Reality Ripple's phase_out role": _pack_8_has_role("Reality Ripple", &"phase_out"),
		"Time and Tide's phase_swap role": _pack_8_has_role("Time and Tide", &"phase_swap"),
		"Vodalian Illusionist's phase_out role": _pack_8_has_role("Vodalian Illusionist", &"phase_out"),
		"Rainbow Efreet's phase_out_self role": _pack_8_has_role("Rainbow Efreet", &"phase_out_self"),
	}
	for what in ai:
		if ai[what]: counts.ai += 1
		else: failures.append("AI metadata did not load: " + String(what))
	Settings.set_value("enabled_card_packs", before, false)
	CardPacks._configure_registry()
	return {"failures": failures, "counts": counts}


## Does [param card_name] carry an effect (spell or activated) with the
## public AI role [param role]?
static func _pack_8_has_role(card_name: String, role: StringName) -> bool:
	var card := CardRegistry.get_card(card_name)
	if card == null:
		return false
	var effects: Array = card.spell_effects.duplicate()
	for ability in card.activated_abilities: effects.append_array(ability.effects)
	return effects.any(func(effect: EffectBase) -> bool: return effect.ai_role == role)


## Fireblast cast by its alternative row (two Mountains sacrificed, 4
## damage), and Armor of Thorns cast in response — as though it had flash,
## since a sorcery could not have been — and sacrificed by the cleanup
## step (CR 514.3a). "" when the shipped engine did all of it.
static func _pack_8_play_probe() -> String:
	var g := MtgGame.new()
	var filler: Array = []
	for _i in 20: filler.append("Mountain")
	g.setup(filler, filler, "P0", "P1", 20, 20, 8)
	g.start(0)
	var guard := 0
	while g.current_step() != Mtg.Step.MAIN1 and not g.game_over and guard < 50:
		g.pass_priority(g.priority_player)
		guard += 1
	if g.current_step() != Mtg.Step.MAIN1:
		return "the payment probe never reached a main phase"
	var mountains: Array[CardInstance] = [_pack_8_probe_card(g, "Mountain", true),
		_pack_8_probe_card(g, "Mountain", true)]
	var bear := _pack_8_probe_card(g, "Grizzly Bears", true)
	var blast := _pack_8_probe_card(g, "Fireblast", false)
	var armor := _pack_8_probe_card(g, "Armor of Thorns", false)
	var refused := g.cast_spell(0, blast, [TargetRef.player(1)], 0, 1)
	if refused != "":
		return "Fireblast's alternative cost was refused: " + refused
	for mountain in mountains:
		if mountain.zone != Mtg.Zone.GRAVEYARD:
			return "Fireblast's alternative cost did not sacrifice two Mountains"
	g.players[0].mana_pool.add(Mtg.ManaColor.G, 2)
	refused = g.cast_spell(0, armor, [TargetRef.card(bear)])
	if refused != "":
		return "Armor of Thorns could not be cast as though it had flash: " + refused
	if not bool(armor.memory.get("flash_cast", false)):
		return "the flash rider did not schedule its cleanup-step sacrifice"
	guard = 0
	while not g.stack.is_empty() and not g.game_over and guard < 20:
		g.pass_priority(g.priority_player)
		guard += 1
	if g.players[1].life != 16:
		return "Fireblast did not deal its 4 damage (life %d)" % g.players[1].life
	if armor.zone != Mtg.Zone.BATTLEFIELD:
		return "Armor of Thorns did not resolve onto the battlefield"
	var turn := g.turn_number
	guard = 0
	while g.turn_number == turn and not g.game_over and guard < 200:
		if g.awaiting_attackers: g.declare_attackers(g.active_player, [])
		elif g.awaiting_blockers: g.declare_blockers(g.opponent_of(g.active_player), {})
		else: g.pass_priority(g.priority_player)
		guard += 1
	if armor.zone != Mtg.Zone.GRAVEYARD:
		return "the flash-cast Armor of Thorns was not sacrificed in the cleanup step"
	return ""


## A fresh card for seat 0 of the payment probe, on the battlefield (able
## to act) or in the hand — the probe's own setup, as Pack 2's does.
static func _pack_8_probe_card(g: MtgGame, card_name: String, on_battlefield: bool) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	if on_battlefield:
		g._put_on_battlefield(inst, 0)
		inst.summoning_sick = false
	else:
		inst.zone = Mtg.Zone.HAND
		g.players[0].hand.append(inst)
	return inst


## The Tempest block (Pack 9) in the RUNNING binary — an export, or the
## source tree — with the real external ZIP (SHANDALAR_PACK_9 or the card
## pack folder) under an isolated profile. Prints one summary line either
## way and exits 0 when every check of [method pack_9_probe] passed, 1
## otherwise. Editor success is not export success: run it on the export.
func _verify_exported_pack_9() -> void:
	var report := pack_9_probe()
	var failures: Array = report["failures"]
	var counts: Dictionary = report["counts"]
	for why in failures: printerr("PACK 9 EXPORT VERIFY FAILED: " + String(why))
	print("PACK 9 EXPORT RESOURCES %s — %d identities; %d/%d dormant scripts loaded; %d/%d artwork pictures and %d/%d skin fallbacks decoded; %d/9 UI textures; %d rules pending" % [
		"OK" if failures.is_empty() else "FAILED", counts.identities,
		counts.scripts, PACK_9_SCRIPTS, counts.art, PACK_9_ART, counts.fallbacks,
		PACK_9_FALLBACKS, counts.textures, counts.pending])
	get_tree().quit(0 if failures.is_empty() else 1)


## What [method pack_9_probe] expects of the real archive: the pool with
## Pack 9 alone, the 574 new identities plus the 27 shared reprints it
## provides, an art crop and a full-card scan for each of the 636
## printings, and both fallbacks for each of the 601 names.
const PACK_9_POOL := 1498
const PACK_9_SCRIPTS := 601
const PACK_9_ART := 1272
const PACK_9_FALLBACKS := 1202


## The checks behind [constant VERIFY_PACK_9_FLAG]: {failures, counts}.
## Enables Pack 9 IN MEMORY ONLY (never saved) and restores the previous
## selection before returning. Static, so the suite runs the very same
## checks against its metadata-only Pack 9 fixture, whose missing pictures
## are then its only other failures (tests/ui/test_pack_9_verify_probe.gd).
## A name still carrying its family dispatcher's `_pending` cast guard is
## counted and reported as ONE failure line: the probe passes whole only
## once every Tempest block card has its rules (the catalogue gate,
## tests/cards/test_pack_9_catalogue.gd, is the same finish line).
static func pack_9_probe() -> Dictionary:
	var counts := {"identities": 0, "scripts": 0, "art": 0, "fallbacks": 0,
		"textures": 0, "pending": 0}
	var failures: Array[String] = []
	if not CardPacks.has_pack(TempestBlockPack.ID):
		failures.append("the exact Pack 9 ZIP was not discovered or validated")
		return {"failures": failures, "counts": counts}
	var before := Settings.enabled_card_packs()
	Settings.set_value("enabled_card_packs", [TempestBlockPack.ID], false)
	CardPacks._configure_registry()
	CardRegistry.ensure_loaded()
	counts.identities = CardRegistry.size()
	if CardRegistry.size() != PACK_9_POOL:
		failures.append("expected %d identities with Pack 9 alone, found %d" % [PACK_9_POOL, CardRegistry.size()])
	for code in TempestBlockPack.SET_COUNTS:
		var wanted := int(TempestBlockPack.SET_COUNTS[code][1])
		if CardRegistry.names_in_set(code).size() != wanted:
			failures.append("expected %d %s names, found %d" % [wanted, code, CardRegistry.names_in_set(code).size()])
	# Every dormant script: the 574 new names and the 27 shared reprints.
	var rows := TempestBlockPack.scripts()
	if rows.size() != PACK_9_SCRIPTS:
		failures.append("expected %d dormant scripts, the contract lists %d" % [PACK_9_SCRIPTS, rows.size()])
	var pending: Array[String] = []
	for row in rows:
		var name := String(row.name)
		var path := String(row.path)
		if not ResourceLoader.exists(path) or load(path) == null or not CardRegistry.has_card(name):
			failures.append("dormant script did not load: %s (%s)" % [name, path])
			continue
		counts.scripts += 1
		var card := CardRegistry.get_card(name)
		if card.cast_condition.is_valid() and card.cast_condition.get_method() == "_pending":
			pending.append(name)
	counts.pending = pending.size()
	if not pending.is_empty():
		failures.append("rules pending: %d names still carry the `_pending` cast guard, e.g. %s" % [
			pending.size(), ", ".join(PackedStringArray(pending.slice(0, 4)))])
	# Every picture of every printing, decoded — not merely present.
	var missing: Array[String] = []
	for row in TempestBlockPack.printings():
		for full in [false, true]:
			var path := CardPacks.art_path(String(row.name), String(row.set), full, String(row.collector_number))
			var picture := Image.load_from_file(path) if path != "" else null
			if picture == null or picture.is_empty():
				missing.append("%s/%s #%s%s" % [row.set, row.name, row.collector_number, " (card)" if full else ""])
			else:
				counts.art += 1
	if counts.art != PACK_9_ART:
		failures.append("artwork: %d of %d pictures decoded; missing %d, e.g. %s" % [counts.art,
			PACK_9_ART, missing.size(), ", ".join(PackedStringArray(missing.slice(0, 4)))])
	var named: Array[String] = TempestBlockPack.new_names()
	for shared_name in TempestBlockPack.shared(): named.append(String(shared_name))
	missing.clear()
	for name in named:
		for suffix in [".jpg", "_card.jpg"]:
			var path: String = "res://skin/cardart/" + TempestBlockPack.snake(name) + String(suffix)
			var picture := Image.load_from_file(path) if FileAccess.file_exists(path) else null
			if picture == null or picture.is_empty(): missing.append(path.get_file())
			else: counts.fallbacks += 1
	if counts.fallbacks != PACK_9_FALLBACKS:
		failures.append("skin/cardart fallbacks: %d of %d decoded; missing %d, e.g. %s" % [counts.fallbacks,
			PACK_9_FALLBACKS, missing.size(), ", ".join(PackedStringArray(missing.slice(0, 4)))])
	# The storm, keep and bird glyphs and their six Extras medallions.
	for code in TempestBlockPack.SET_COUNTS:
		for key in ["set_icon_" + code, "filter_%s_on" % code, "filter_%s_off" % code]:
			var symbol := GameSkin.our_art(key)
			if symbol == null or symbol.get_image() == null or symbol.get_image().is_empty():
				failures.append("missing UI texture: " + key)
			else:
				counts.textures += 1
	Settings.set_value("enabled_card_packs", before, false)
	CardPacks._configure_registry()
	return {"failures": failures, "counts": counts}


## The Urza block (Pack 10) in the RUNNING binary — an export, or the
## source tree — with the real external ZIP (SHANDALAR_PACK_10 or the card
## pack folder) under an isolated profile. Prints one summary line either
## way and exits 0 when every check of [method pack_10_probe] passed, 1
## otherwise. Editor success is not export success: run it on the export.
func _verify_exported_pack_10() -> void:
	var report := pack_10_probe()
	var failures: Array = report["failures"]
	var counts: Dictionary = report["counts"]
	for why in failures: printerr("PACK 10 EXPORT VERIFY FAILED: " + String(why))
	print("PACK 10 EXPORT RESOURCES %s — %d identities; %d/%d dormant scripts loaded; %d/%d artwork pictures and %d/%d skin fallbacks decoded; %d/9 UI textures; %d rules pending" % [
		"OK" if failures.is_empty() else "FAILED", counts.identities,
		counts.scripts, PACK_10_SCRIPTS, counts.art, PACK_10_ART, counts.fallbacks,
		PACK_10_FALLBACKS, counts.textures, counts.pending])
	get_tree().quit(0 if failures.is_empty() else 1)


## What [method pack_10_probe] expects of the real archive: the pool with
## Pack 10 alone, the 591 new identities plus the 18 shared reprints it
## provides, an art crop and a full-card scan for each of the 636
## printings, and both fallbacks for each of the 609 names.
const PACK_10_POOL := 1506
const PACK_10_SCRIPTS := 609
const PACK_10_ART := 1272
const PACK_10_FALLBACKS := 1218


## The checks behind [constant VERIFY_PACK_10_FLAG]: {failures, counts}.
## Enables Pack 10 IN MEMORY ONLY (never saved) and restores the previous
## selection before returning. Static, so the suite runs the very same
## checks against its metadata-only Pack 10 fixture, whose missing pictures
## are then its only other failures (tests/ui/test_pack_10_verify_probe.gd).
## A name still carrying its family dispatcher's `_pending` cast guard is
## counted and reported as ONE failure line: the probe passes whole only
## once every Urza block card has its rules (the catalogue gate,
## tests/cards/test_pack_10_catalogue.gd, is the same finish line).
static func pack_10_probe() -> Dictionary:
	var counts := {"identities": 0, "scripts": 0, "art": 0, "fallbacks": 0,
		"textures": 0, "pending": 0}
	var failures: Array[String] = []
	if not CardPacks.has_pack(UrzaBlockPack.ID):
		failures.append("the exact Pack 10 ZIP was not discovered or validated")
		return {"failures": failures, "counts": counts}
	var before := Settings.enabled_card_packs()
	Settings.set_value("enabled_card_packs", [UrzaBlockPack.ID], false)
	CardPacks._configure_registry()
	CardRegistry.ensure_loaded()
	counts.identities = CardRegistry.size()
	if CardRegistry.size() != PACK_10_POOL:
		failures.append("expected %d identities with Pack 10 alone, found %d" % [PACK_10_POOL, CardRegistry.size()])
	for code in UrzaBlockPack.SET_COUNTS:
		var wanted := int(UrzaBlockPack.SET_COUNTS[code][1])
		if CardRegistry.names_in_set(code).size() != wanted:
			failures.append("expected %d %s names, found %d" % [wanted, code, CardRegistry.names_in_set(code).size()])
	# Every dormant script: the 591 new names and the 18 shared reprints.
	var rows := UrzaBlockPack.scripts()
	if rows.size() != PACK_10_SCRIPTS:
		failures.append("expected %d dormant scripts, the contract lists %d" % [PACK_10_SCRIPTS, rows.size()])
	var pending: Array[String] = []
	for row in rows:
		var name := String(row.name)
		var path := String(row.path)
		if not ResourceLoader.exists(path) or load(path) == null or not CardRegistry.has_card(name):
			failures.append("dormant script did not load: %s (%s)" % [name, path])
			continue
		counts.scripts += 1
		var card := CardRegistry.get_card(name)
		if card.cast_condition.is_valid() and card.cast_condition.get_method() == "_pending":
			pending.append(name)
	counts.pending = pending.size()
	if not pending.is_empty():
		failures.append("rules pending: %d names still carry the `_pending` cast guard, e.g. %s" % [
			pending.size(), ", ".join(PackedStringArray(pending.slice(0, 4)))])
	# Every picture of every printing, decoded — not merely present.
	var missing: Array[String] = []
	for row in UrzaBlockPack.printings():
		for full in [false, true]:
			var path := CardPacks.art_path(String(row.name), String(row.set), full, String(row.collector_number))
			var picture := Image.load_from_file(path) if path != "" else null
			if picture == null or picture.is_empty():
				missing.append("%s/%s #%s%s" % [row.set, row.name, row.collector_number, " (card)" if full else ""])
			else:
				counts.art += 1
	if counts.art != PACK_10_ART:
		failures.append("artwork: %d of %d pictures decoded; missing %d, e.g. %s" % [counts.art,
			PACK_10_ART, missing.size(), ", ".join(PackedStringArray(missing.slice(0, 4)))])
	var named: Array[String] = UrzaBlockPack.new_names()
	for shared_name in UrzaBlockPack.shared(): named.append(String(shared_name))
	missing.clear()
	for name in named:
		for suffix in [".jpg", "_card.jpg"]:
			var path: String = "res://skin/cardart/" + UrzaBlockPack.snake(name) + String(suffix)
			var picture := Image.load_from_file(path) if FileAccess.file_exists(path) else null
			if picture == null or picture.is_empty(): missing.append(path.get_file())
			else: counts.fallbacks += 1
	if counts.fallbacks != PACK_10_FALLBACKS:
		failures.append("skin/cardart fallbacks: %d of %d decoded; missing %d, e.g. %s" % [counts.fallbacks,
			PACK_10_FALLBACKS, missing.size(), ", ".join(PackedStringArray(missing.slice(0, 4)))])
	# The three set glyphs and their six Extras medallions.
	for code in UrzaBlockPack.SET_COUNTS:
		for key in ["set_icon_" + code, "filter_%s_on" % code, "filter_%s_off" % code]:
			var symbol := GameSkin.our_art(key)
			if symbol == null or symbol.get_image() == null or symbol.get_image().is_empty():
				failures.append("missing UI texture: " + key)
			else:
				counts.textures += 1
	Settings.set_value("enabled_card_packs", before, false)
	CardPacks._configure_registry()
	return {"failures": failures, "counts": counts}


## One shell button, at this screen's size.
## A title-menu button, with the 1997 menu's Celtic-knot bullet at its
## left when the imported skin has it ([MenuBullet]; 2026-10-08) —
## [param placeholder] shows it dimmed, for a door not open yet that still
## explains itself.
static func _menu_button(label: String, placeholder := false) -> Button:
	var button := UiChrome.menu_button(label, MENU_BUTTON, MENU_FONT, MENU_BOLD)
	MenuBullet.attach(button, placeholder)
	return button


## The shared treatment of the two corner labels (see the wordmark above).
static func _corner_label(label: Label, size: int) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)


## THE PRESS THAT COMES BEFORE THE POOL IS IN WAITS HERE, NOT IN THE
## NEXT SCREEN'S `_ready` (2026-10-01). With the pool on its thread the
## title stands seconds before the cards do — 0.8 s against ~4 s on the
## desk under Xvfb, longer on a handheld — and a press on Magic Battle
## inside that gap used to reach `CardRegistry.ensure_loaded()` from the
## setup screen's `_ready`, which joins the thread: the title froze on
## the press for the rest of the build, the dead click moved rather
## than removed. So the three screens that read a card ([constant
## POOL_SCREENS]) are opened from [method _process] the frame the pool
## is in; until then the pressed button says so in place of its label
## (the version corner already does), and a second card screen pressed
## meanwhile takes the wait over. Options reads no card and opens at
## once; Exit quits at once. [param button] is the one to hold.
##
## HELP IS A CARD SCREEN TOO (bug pass 2026-10-03): its format pages
## list the restricted and banned cards the pool holds
## (`HelpPages._page_format_lists` joins the build), so it froze the
## title for the rest of the build while the list called it card-free.
const POOL_SCREENS: Array[String] = [
	"res://game/setup_screen.tscn",
	"res://game/duel/gauntlet_screen.tscn",
	"res://game/deck_builder/deck_builder_screen.tscn",
	"res://game/help/help_screen.tscn",
]
const WAITING_TEXT := "Loading cards…"


func _open(scene_path: String, button: Button = null) -> void:
	_note_leaving(button)
	if scene_path in POOL_SCREENS and CardRegistry.is_loading():
		_hold(scene_path, button)
		return
	get_tree().change_scene_to_file(scene_path)


func _hold(scene_path: String, button: Button) -> void:
	_let_go()
	_pending_open = scene_path
	if button != null:
		_waiting_button = button
		_waiting_text = button.text
		button.text = WAITING_TEXT
	set_process(true)


func _let_go() -> void:
	if is_instance_valid(_waiting_button):
		_waiting_button.text = _waiting_text
	_waiting_button = null
	_waiting_text = ""
	_pending_open = ""


## THE RING GOES BACK TO THE BUTTON THE PLAYER LEFT BY (smoothness
## campaign 2026-12-16, sshell-8). Every room goes back to the title by
## changing the scene, and the new title put the ring on Magic Battle
## every time: a pad or the keys walked down again after each Back —
## five presses to Options, six to Help. The button pressed is noted
## here by its place in the column, with whether its press showed the
## ring (a click shows none), and the next title gives that button the
## ring the same way; the first title of a start still begins at the top.
## Only the game's own title (the scene shown) notes it, so a title built
## inside another node changes nothing for the next one.
static var _left_by := -1
static var _left_hidden := false


func _note_leaving(button: Button) -> void:
	if button == null or not is_inside_tree() or get_tree().current_scene != self:
		return
	_left_by = button.get_index()
	_left_hidden = not button.has_focus(true)


## [param column]'s button the player left by takes the ring, once.
func _ring_on_return(column: Control) -> void:
	var at := _left_by
	_left_by = -1
	if at < 0 or at >= column.get_child_count():
		return
	var button := column.get_child(at) as Button
	if button == null or not button.visible or button.focus_mode == Control.FOCUS_NONE:
		return
	button.grab_focus(_left_hidden)


# --- campaign 2026-10-12 f-settings: settings.cfg trouble, said once ---
## A SETTINGS FILE THE GAME COULD NOT READ OR SAVE IS SAID HERE, ONCE
## (robustness campaign of 2026-10-12). A hand edit that would not parse
## was kept aside and the options below its bad line started from their
## defaults, and the console was the only place that said so — which a
## Steam Deck, an ArkOS handheld or the Quest never shows. The Options
## screen carries the same words as a line while they hold
## ([method Settings.problem]).
func _c2_fsettings_tell_problem() -> void:
	var problem := Settings.untold_problem()
	if problem != "":
		UiChrome.explain_popup(self, "Options", problem, 560.0)
# --- end campaign 2026-10-12 f-settings ---


## THE GAME WITHOUT ITS 1997 SKIN SAYS SO, ONCE A START (the owner,
## 2026-11-23: "a warning (window with ok) if you run the game with no
## skin that for the unmistakable look you need to generate a classic skin
## and use it"). The game plays whole in its own plain panels, so this is
## advice and has a way to be silenced for good. Not while a browser is
## still fetching its skin, and not in the test suite, which runs with no
## skin by design ([member skin_warning], `tests/support/pin_calendar.gd`).
const NO_SKIN_TITLE := "No 1997 skin"
## Where the skin can be built in the game ([method SkinBuilderWindow.offered]).
const NO_SKIN_WORDS := "The game is running without a 1997 skin, so it draws plain panels of its own. " \
	+ "For the unmistakable look of the original, build the classic skin from your own copy of the 1997 game: " \
	+ "Options, then Build from a 1997 install... under Skin. It is worn from the next start. " \
	+ "Everything plays the same without it."
## On a phone, a headset or a web page, which cannot read a 1997 install:
## the skin is built on a computer and its zip chosen here.
const NO_SKIN_WORDS_ELSEWHERE := "The game is running without a 1997 skin, so it draws plain panels of its own. " \
	+ "For the unmistakable look of the original, build the classic skin on a computer from your own copy of " \
	+ "the 1997 game (the game's Options do it there), then pick its zip here: Options, then Choose... beside Skin. " \
	+ "Everything plays the same without it."
const NO_SKIN_SETTING := "no_skin_warning_off"
static var skin_warning := true
static var _no_skin_told := false


## What the notice says on this device.
static func no_skin_words(builds_here := SkinBuilderWindow.offered()) -> String:
	return NO_SKIN_WORDS if builds_here else NO_SKIN_WORDS_ELSEWHERE


func _tell_no_skin() -> void:
	if not skin_warning or _no_skin_told or has_skin() or SkinPack.busy() \
			or bool(Settings.get_value(NO_SKIN_SETTING, false)):
		return
	# ONE NOTICE AT A TIME: a settings file that would not read and a build
	# missing its decks are said first, and each must be seen. This one
	# waits for the window on top to close, and takes the ring only then.
	var earlier := UiChrome.open_popup(self)
	if earlier != null:
		if not earlier.tree_exited.is_connected(_tell_no_skin_next):
			earlier.tree_exited.connect(_tell_no_skin_next)
		return
	_no_skin_told = true
	var popup := UiChrome.action_popup(self, NO_SKIN_TITLE, no_skin_words(), [
		{"label": "OK", "name": "OK", "cancel": true},
		{"label": "Don't show again", "name": "NoSkinNever",
			"callable": func() -> void: Settings.set_value(NO_SKIN_SETTING, true)},
	], 600.0)
	popup.name = "NoSkinNotice"
	# Plain letters: nothing drawn a second time behind them.
	for label in popup.find_children("*", "Label", true, false):
		(label as Label).add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		(label as Label).add_theme_constant_override("shadow_offset_x", 0)
		(label as Label).add_theme_constant_override("shadow_offset_y", 0)
		(label as Label).add_theme_constant_override("outline_size", 0)


## The window before the no-skin notice has closed: its turn now — unless
## the title itself is leaving.
func _tell_no_skin_next() -> void:
	if is_inside_tree() and not is_queued_for_deletion():
		_tell_no_skin.call_deferred()


## Whether a 1997 skin dresses the game now ([method GameSkin.is_worn]).
static func has_skin() -> bool:
	return GameSkin.is_worn()


## A BUILD MISSING THE CREATURES' DECKS IS SAID HERE, ONCE A START (issue
## #16, 2026-11-13): an export made without the project's presets left them
## out, and every adventure duel was won at once with nothing said
## ([method CreatureDeck.untold_missing]). A whole build says nothing.
func _tell_missing_files() -> void:
	var words := CreatureDeck.untold_missing()
	if words != "":
		UiChrome.explain_popup(self, CreatureDeck.MISSING_TITLE, words, 560.0)


# --- the season's greeting (2026-12-11) ---

## THE CHRISTMAS SWEATER (the owner, 2026-12-11: "On the main menu at the
## top do one line of knitted christmas sweater pattern and underneath
## write Merry Christmas"; then: "All three - random selection upon
## gamestart", the Christmas weeks only, the words "Merry Christmas and
## Lucky/Happy/Healthy 2027", and a photograph of the sweater to knit it
## after, with "Merry christmas in bold and red" and the year from the
## calendar). A band of knitted stitches across the top of the title: on a
## dark green ground, a red zigzag with yellow and white points along each
## edge, and between them a white-and-red double line zigzagging from edge
## to edge, snowflakes in the triangles it opens downward and trees or
## stars in those it opens upward — and the wish beneath it, bold and red.
## Shown in the holly card back's weeks and under its switch ([method
## GameSkin.season], [method GameSkin.seasons_on]). One of three bands and
## one of three wishes are drawn once a start of the game ([member drawn]);
## the year is the New Year's by the calendar ([method new_year]). Drawn,
## not a picture, so the band fits any window width.
class ChristmasGreeting extends Control:
	const STITCH := Vector2(5.6, 3.3)
	## Rows: a three-row zigzag edge, thirteen of the double line and its
	## motifs, the edge again.
	const ROWS := 19
	## The double line's period in stitches, and its height.
	const PERIOD := 24
	const HALF := 12
	## The photograph's yarns, and the dark between the stitches.
	const YARN := {
		"g": Color8(30, 58, 40), "r": Color8(214, 92, 80), "w": Color8(236, 230, 216),
		"y": Color8(222, 194, 100), "o": Color8(190, 36, 36),
	}
	const DARK := Color8(12, 26, 18)
	## 9 x 9 stitches; "#" is knitted in the band's own yarn for it, a
	## letter in that yarn always ("y" the tree, "o" its baubles, "w" its pot).
	const MOTIFS := {
		"flake": ["...#.#...", "#..###..#", ".#.###.#.", "..#####..", "####.####",
			"..#####..", ".#.###.#.", "#..###..#", "...#.#..."],
		"tree": ["....y....", "...yyy...", "..yoyyy..", "...yyy...", "..yyyoy..",
			".yyyyyyy.", ".yoyyyyo.", "yyyyyyyyy", "...www..."],
		"star": ["....r....", "....r....", "...rrr...", "rrrrrrrrr", ".rrrrrrr.",
			"..rrrrr..", "..rr.rr..", ".rr...rr.", "r.......r"],
	}
	## The three bands: the motifs in the downward triangles in turn, and in
	## the upward ones, each `[motif, yarn]`.
	const PATTERNS := [
		{"down": [["flake", "w"], ["flake", "r"]], "up": [["tree", ""]]},
		{"down": [["flake", "w"]], "up": [["tree", ""], ["star", ""]]},
		{"down": [["flake", "r"], ["flake", "w"]], "up": [["star", ""]]},
	]
	const WORDS_COLOR := Color8(196, 22, 30)
	const WISHES := ["Lucky", "Happy", "Healthy"]
	const FONT_SIZE := 30
	## The band is knitted at this many times its size and shown smaller.
	const SUPER := 2.0

	## This start's draw, `[pattern, wish]`; empty until the first title.
	static var drawn: Array = []
	## THE BAND IS KNITTED ONCE A START (smoothness campaign 2026-12-16):
	## the stitches cost the title's first frame 28-40 ms on the desk at
	## every opening, and again at every new window width. The loom's
	## picture is kept as the title closes — `[pattern, width in pixels]`
	## -> the picture, the last [constant KEPT] — and a later title of that
	## width shows it and knits nothing: the same picture. A run with no
	## display has no picture to keep and knits each time.
	static var knitted: Dictionary = {}
	const KEPT := 3

	var pattern: Dictionary = {}
	## Where the band is knitted ([method _knit]).
	var _loom: SubViewport
	## Which of [constant PATTERNS] this is, and whether the loom has drawn
	## its last knit yet ([method _knitted_once]).
	var _pattern_index := 0
	var _loom_drawn := false

	## The greeting for today, or null outside the Christmas weeks or with
	## the seasonal switch off.
	static func make() -> ChristmasGreeting:
		if GameSkin.season() != "christmas" or not GameSkin.seasons_on():
			return null
		if drawn.is_empty():
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			drawn = [rng.randi_range(0, PATTERNS.size() - 1), rng.randi_range(0, WISHES.size() - 1)]
		var greeting := ChristmasGreeting.new()
		greeting.build(int(drawn[0]), WISHES[int(drawn[1])])
		return greeting

	## The wish's line for [param wish] in the New Year of [param date].
	static func words(wish: String, date: Dictionary) -> String:
		return "Merry Christmas and %s %d" % [wish, new_year(date)]

	## The year the Christmas weeks run into: December's next one, January's
	## own.
	static func new_year(date: Dictionary) -> int:
		var year := int(date.get("year", 0))
		return year + 1 if int(date.get("month", 0)) == 12 else year

	func build(index: int, wish: String) -> void:
		_pattern_index = clampi(index, 0, PATTERNS.size() - 1)
		pattern = PATTERNS[clampi(index, 0, PATTERNS.size() - 1)]
		name = "ChristmasGreeting"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_TOP_WIDE)
		# KNITTED ONCE, SHOWN AS ONE PICTURE: two thousand stitches drawn
		# every frame would cost a handheld its title, so they are drawn
		# once, at twice the size (smooth edges once shown at size), into a
		# picture the band then shows — and again only when the width does.
		_loom = SubViewport.new()
		_loom.name = "Loom"
		_loom.disable_3d = true
		_loom.transparent_bg = false
		_loom.render_target_update_mode = SubViewport.UPDATE_ONCE
		var cloth := Control.new()
		cloth.name = "Cloth"
		cloth.draw.connect(_draw_band.bind(cloth))
		_loom.add_child(cloth)
		add_child(_loom)
		var band := TextureRect.new()
		band.name = "Band"
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.texture = _loom.get_texture()
		band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		band.stretch_mode = TextureRect.STRETCH_SCALE
		band.set_anchors_preset(Control.PRESET_TOP_WIDE)
		band.offset_bottom = ROWS * STITCH.y
		add_child(band)
		band.resized.connect(_knit.bind(band, cloth))
		var date := Time.get_date_dict_from_system()
		if not GameSkin.season_date.is_empty():
			date.merge(GameSkin.season_date, true)
		var line := Label.new()
		line.name = "Words"
		line.text = words(wish, date)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.set_anchors_preset(Control.PRESET_TOP_WIDE)
		line.offset_top = band.offset_bottom + 2.0
		line.offset_bottom = line.offset_top + FONT_SIZE + 12.0
		# Bold and red (the owner): the title face made heavier, no shadow.
		var face: Font = GameSkin.font("font_title")
		var bold := FontVariation.new()
		bold.base_font = face if face != null else ThemeDB.fallback_font
		bold.variation_embolden = 0.9
		line.add_theme_font_override("font", bold)
		line.add_theme_font_size_override("font_size", FONT_SIZE)
		line.add_theme_color_override("font_color", WORDS_COLOR)
		add_child(line)

	## Knit the band again for [param band]'s width, at [constant SUPER]
	## times its size.
	func _knit(band: Control, cloth: Control) -> void:
		var want := Vector2i(ceili(band.size.x * SUPER), ceili(ROWS * STITCH.y * SUPER))
		if want.x <= 0 or _show_kept(band as TextureRect, want):
			return
		if want == _loom.size:
			# Back to the width the loom holds, from a kept picture: drawn
			# again from the stitches it has.
			if band is TextureRect and (band as TextureRect).texture != _loom.get_texture():
				_loom.render_target_update_mode = SubViewport.UPDATE_ONCE
				_watch_the_loom(band as TextureRect)
			return
		_loom.size = want
		cloth.size = Vector2(want)
		cloth.queue_redraw()
		_loom.render_target_update_mode = SubViewport.UPDATE_ONCE
		_watch_the_loom(band as TextureRect)

	## The picture kept for [param want]'s width, shown on [param band]
	## with the loom left idle; false when there is none.
	func _show_kept(band: TextureRect, want: Vector2i) -> bool:
		var kept: Texture2D = knitted.get([_pattern_index, want.x])
		if band == null or kept == null:
			return false
		band.texture = kept
		_loom.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_loom_drawn = false
		return true

	## The band shows the loom again, and the frame the loom has drawn its
	## knit is noted ([method _knitted_once]).
	func _watch_the_loom(band: TextureRect) -> void:
		if band != null:
			band.texture = _loom.get_texture()
		_loom_drawn = false
		if not RenderingServer.frame_post_draw.is_connected(_knitted_once):
			RenderingServer.frame_post_draw.connect(_knitted_once, CONNECT_ONE_SHOT)

	func _knitted_once() -> void:
		_loom_drawn = true

	## The title closes: the loom's last picture is kept for the next
	## title of this width, when it has drawn one.
	func _exit_tree() -> void:
		if _loom == null or not _loom_drawn:
			return
		var key := [_pattern_index, _loom.size.x]
		if knitted.has(key):
			return
		var picture: Image = _loom.get_texture().get_image()
		if picture == null or picture.is_empty() or picture.get_size() != _loom.size:
			return
		while knitted.size() >= KEPT:
			knitted.erase(knitted.keys()[0])
		knitted[key] = ImageTexture.create_from_image(picture)

	## The yarn of the stitch at [param row], [param col].
	func yarn(row: int, col: int) -> Color:
		if row <= 2 or row >= ROWS - 3:
			# The edge: a zigzag of red, a yellow or white point in each valley.
			var z := row if row <= 2 else ROWS - 1 - row
			var m := posmod(col, 4)
			if (z == 0 and m == 0) or (z == 1 and (m == 1 or m == 3)) or (z == 2 and m == 2):
				return YARN["r"]
			if z == 2 and m == 0:
				return YARN["y"] if posmod(col / 4, 2) == 0 else YARN["w"]
			return YARN["g"]
		var r := row - 3
		if r == _line(col):
			return YARN["w"]
		if r == _line(col - 1):
			return YARN["r"]
		var down := roundi(float(col) / PERIOD)
		var dx := col - down * PERIOD
		if absi(dx) <= 4 and r <= 8:
			return _motif(pattern["down"][posmod(down, pattern["down"].size())], r, dx)
		var up := roundi(float(col - HALF) / PERIOD)
		var ux := col - HALF - up * PERIOD
		if absi(ux) <= 4 and r >= 4:
			return _motif(pattern["up"][posmod(up, pattern["up"].size())], r - 4, ux)
		return YARN["g"]

	## The row of the double line's white at [param col]: the floor at every
	## [constant PERIOD]th stitch, the top half way between.
	static func _line(col: int) -> int:
		return absi(posmod(col, PERIOD) - HALF)

	static func _motif(pick: Array, r: int, dx: int) -> Color:
		var stitch := String(MOTIFS[pick[0]][r])[dx + 4]
		if stitch == ".":
			return YARN["g"]
		return YARN[pick[1]] if stitch == "#" else YARN[stitch]

	func _draw_band(cloth: Control) -> void:
		cloth.draw_rect(Rect2(Vector2.ZERO, cloth.size), DARK)
		var step := STITCH * SUPER
		var cols := int(ceil(cloth.size.x / step.x)) + 1
		for row in ROWS:
			for col in cols:
				# A knitter's hand: each stitch a shade lighter or darker.
				var shade := 0.93 + 0.12 * float((row * 7919 + col * 104729) % 97) / 96.0
				_stitch(cloth, Vector2(col * step.x, row * step.y), step,
					yarn(row, col) * Color(shade, shade, shade))

	## One stitch, a V of two slanted legs, each with its light and the
	## shadow between them.
	static func _stitch(band: Control, at: Vector2, step: Vector2, color: Color) -> void:
		var w := step.x
		var h := step.y
		var mid := at.x + w / 2.0
		var g := w * 0.08
		var light := color.lightened(0.2)
		var dark := color.darkened(0.4)
		for side in [-1.0, 1.0]:
			var outer: float = mid + side * (w / 2.0 - g)
			var leg := PackedVector2Array([Vector2(outer, at.y), Vector2(mid, at.y + h * 0.45),
				Vector2(mid, at.y + h * 1.12), Vector2(outer, at.y + h * 0.72)])
			band.draw_colored_polygon(leg, color)
			var rim := leg.duplicate()
			rim.append(leg[0])
			band.draw_polyline(rim, color, 1.0, true)
			band.draw_line(Vector2(outer - side * g, at.y + h * 0.12),
				Vector2(mid - side * g, at.y + h * 0.55), light, maxf(1.0, w * 0.1), true)
		band.draw_line(Vector2(mid, at.y + h * 0.5), Vector2(mid, at.y + h * 1.08), dark,
			maxf(1.0, w * 0.06), true)
