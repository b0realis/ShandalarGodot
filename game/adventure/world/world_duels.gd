class_name WorldDuels
extends Control
## AN ADVENTURE DUEL OVER THE WORLD — the duel screen held over the world
## screen ([method DuelScreen.held], part B's hosting contract), for every
## duel the adventure starts: a creature met on the map ([EncounterPane]),
## and — the same host — a lair's duel, a ruled town's, the besieger's.
## 1997 ran `RunDuelEngine` (visitLocation.c 2132–2245) from the encounter
## and came back to it with the result; this is that hand-off:
##
##  - [method host] puts the duel up as a child of the world screen and
##    asks the world to hold ([method WorldScreen.hold_for_duel]: the world,
##    the panel and the arrows hidden, the clock waiting); the duel deals at
##    once ([DuelConfig], made by [method CreatureMeeting.duel_config]).
##  - THE DUEL PLAYED OUT: [signal ended] with its [DuelReport] (the End of
##    Duel window closed — or at once headless, [signal
##    DuelScreen.duel_closed]); the duel taken away, the world shown again.
##  - THE SPLASH'S LEFT BUTTON (here "Concede"; Pause's `Exit duel` until
##    the owner's pick B of 2026-12-08, which left the Pause window one leave,
##    `Quit to main menu`) ASKS FIRST and then CONCEDES: the duel is a
##    LOSS — [signal ended] with the report made a loss ([member conceded]
##    true). 1997's adventure duel had no way out but its menu's Concede;
##    ours asks [QoL].
##  - "QUIT TO MAIN MENU" (Pause) ASKS FIRST and then LEAVES THE ADVENTURE
##    with the duel unfinished and NOTHING SAVED ([signal abandoned]): the
##    save made as the meeting began stands — the owner's ruling 4, as 1997:
##    reloading meets the creature again, nothing lost or won (a lair's duel:
##    the lair was spent as it was entered, the lead's ruling C).
##  - THE DUEL ALREADY OVER (its End of Duel window up, the pause key still
##    offering its way out): its result stands whichever door is taken —
##    Quit to main menu goes on to what it brought, the world then saved
##    and left for the title once its panes are done ([method
##    WorldScreen.leave_after_panes]); the questions say so.
##  - THE QUESTIONS FIT THE DUEL [ours] (the playtest of part B, H1-4,
##    H2-6): "your ante is lost" only when the hero stakes a card (a lair's
##    duel stakes none of theirs) — or the duel has put one of theirs in
##    the ante since ([method _ante_moved]) — and the menu's words the holder's own
##    when it has them (a lair's, [constant MENU_LAIR]) — over, too (a
##    board's room, [constant DungeonPane.MENU_OVER]: the visit ends; part C
##    stage C3, h1-2).
##  - A DUEL OVER AS IT IS DEALT (headless, the hero at life 0) is heard
##    after the frame, once the holder has connected [signal ended].
##  - THE QUIT DOOR (`DuelPause.Action.QUIT`, which no Pause button sends
##    since 2026-12-08) closes the game as the window's close does (the bug
##    pass of 2026-12-06): a duel already over is finished and its result
##    saved; one still being played is left as the menu leaves it, the
##    world screen's last save standing.
##
## The world's own music (`ShellMusic`, the soundscape) is the holder's to
## bring back when its panes are done ([method world_music]): after a
## creature's duel the spoils' tunes play first, as 1997's did. The place's
## tune RESTS UNDER EVERY DUEL as it is dealt ([method WorldSoundscape.rest]),
## whoever holds it — a player's report, 2026-11-19: the Last Refuge's
## pledges were fought in the giver's town with its tune still on, two
## tunes over each other, as the ruled town's once were (the playtest of
## part B, H2-2). Bringing it back stays the holder's.

## The duel is over: played out, or conceded ([member conceded]; the report
## then a loss).
signal ended(report: DuelReport)
## The player left the duel for the main menu: unfinished, nothing saved.
signal abandoned

## The questions of the duel's two doors (`DuelScreen.leave_question`,
## `menu_question`), naming the foe.
const LEAVE_TITLE := "Concede"
const LEAVE_LABEL := "Concede"
const LEAVE := "Concede the duel to the %s? It counts as a loss: your ante is lost."
const MENU := "Return to the main menu? The duel is left unfinished and nothing is saved: the adventure goes back to where it was saved as you met the %s."
## [Ours] The Concede question when the hero stakes nothing (a lair's duel:
## the hoard is the creature's stake alone, `global_ante_cards[0][0] = −1`)
## and the hero's ante pile is empty ([method _ante_moved]).
const LEAVE_UNSTAKED := "Concede the duel to the %s? It counts as a loss: you stake nothing, and win nothing."
## [Ours] A lair's menu question (the lead's ruling C: saved and spent as it
## was entered, [method WorldScreen.enter_lair]).
const MENU_LAIR := "Return to the main menu? The duel is left unfinished and nothing is saved: the adventure goes back to where it was saved as you entered the lair, and the lair is spent."
## [Ours] THE MENU'S QUESTION UNDER IRONMAN (campaign 2026-12-07, ironman
## 2): a duel left unfinished is settled as lost when the adventure is taken
## up ([IronmanDuels]), so the words above, which promise the save before
## it, would not be true. A meeting's and a ruled town's (the hero stakes a
## card), and a lair's; the holder passes them ([method host]) — a room's,
## a plugin's and the final battle's have their own.
const MENU_IRONMAN := "Return to the main menu? Under Ironman, leaving the duel counts as a loss: your ante is lost."
const MENU_IRONMAN_LAIR := "Return to the main menu? Under Ironman, leaving the duel counts as a loss, and the lair is spent."
## [Ours] THE QUIT DOOR asks the menu's question under Ironman while the
## duel is played (`DuelScreen.quit_question`, campaign 2026-12-07; the game
## window's close opens it, and no Pause button since 2026-12-08): the same
## words, opened as a quit ([method quit_words]).
const MENU_ASKS := "Return to the main menu?"
const QUIT_ASKS := "Quit the game?"
## [Ours] The doors' title and questions once the duel is over (its result
## stands, [method concede], [method _to_menu]).
const OVER_TITLE := "The duel is over"
const LEAVE_OVER := "Leave the duel? It is over: its result stands."
const MENU_OVER := "Return to the main menu? The duel is over and its result stands: what it brought comes first, then the adventure is saved and left."

## The world screen holding the duel (any Node: a test's host too).
var screen: Node
## The duel's set-up.
var config: DuelConfig
## Who the duel is against, for the questions ("Witch").
var foe := "creature"
## The duel screen while it is up.
var duel: DuelScreen
## The menu question's words when the holder has its own ("" the
## meeting's, [constant MENU]); and once the duel is over ("" [constant
## MENU_OVER]).
var menu_words := ""
var menu_over_words := ""
## Whether the duel was conceded.
var conceded := false
var _over := false
## The duel being dealt (its `_ready`, inside [method _ready]'s add_child).
var _dealing := false
## THE STAKES AS DEALT ([method DuelReport.stakes_of], read once the duel is
## dealt), written into the report the holder hears ([member
## DuelReport.stakes]): an exchange of a staked card is then told from one
## of another copy, and never counted twice ([method
## DuelSpoils.settle_exchanges]; the owner's player report of 2026-11-29).
var _stakes: Array = []
## The Concede question's words as this host last put them ([method _ready],
## [method _ante_moved]): a holder's own words, and the duel-over ones, are
## never written over.
var _leave_words := ""


## THE DUEL OF [param config] OVER [param screen] against [param foe_name]:
## the host, in the tree, the duel dealt; [param menu_text] the menu
## question's words when the holder has its own (a lair's, [constant
## MENU_LAIR]), [param menu_over_text] its words once the duel is over (a
## board's room, [constant DungeonPane.MENU_OVER]). Connect [signal ended]
## (and [signal abandoned]) right after: a duel over as it is dealt is heard
## after the frame ([method _closed]).
static func host(on: Node, duel_config: DuelConfig, foe_name := "creature", menu_text := "",
		menu_over_text := "") -> WorldDuels:
	var out := WorldDuels.new()
	out.name = "WorldDuel"
	out.screen = on
	out.config = duel_config
	out.foe = foe_name
	out.menu_words = menu_text
	out.menu_over_words = menu_over_text
	on.add_child(out)
	return out


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var staked := hero_stakes()
	_leave_words = (LEAVE if staked else LEAVE_UNSTAKED) % foe
	var menu := menu_words if menu_words != "" else MENU % foe
	duel = DuelScreen.held(config, LEAVE_TITLE, _leave_words, menu, LEAVE_LABEL)
	# The Pause window's one leave is the main menu's (the owner's pick B,
	# 2026-12-08): its `Exit duel` asked the Concede question.
	duel.pause_leave = DuelPause.Action.MAIN_MENU
	duel.quit_question = quit_words(menu)
	duel.duel_closed.connect(_closed)
	duel.duel_finished.connect(_questions_over)
	duel.leave_confirmed.connect(concede)
	duel.menu_confirmed.connect(_to_menu)
	_hold(true)
	# The land's own track gives way to the duel's, as the title's does;
	# the place's tune rests (the class doc).
	region_music_off(screen if screen != null else self)
	place_tune_off(screen if screen != null else self)
	_dealing = true
	add_child(duel)
	_dealing = false
	if duel.game != null:
		_stakes = DuelReport.stakes_of(duel.game)
		if not staked:
			duel.game.state_changed.connect(_ante_moved)
	# IRONMAN: the duel's mark ([method Ironman.begin_duel]) is on disk
	# before the duel is dealt — its holder waited for the save's worker and
	# deals no duel when it could not be written (the robustness campaign of
	# 2026-12-07, R1) —, and every save handed over before the duel's first
	# frame is written too.
	if Ironman.duel_held:
		AdventurePlayer.finish_saves()


## THE WINDOW CLOSED OR THE APP PAUSED OVER THE DUEL [ours]: the saves
## handed to the worker — the duel's result, applied as the world finishes
## a duel that is over ([method WorldScreen._finish_held_duels], [method
## Ironman.end_duel]) — written before the system may end the game. (The
## world screen hears it first, as this host's parent.)
func _notification(what: int) -> void:
	if (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED) \
			and AdventurePlayer.saves_pending():
		AdventurePlayer.finish_saves()


## THE CONCEDE QUESTION FOLLOWS THE HERO'S ANTE PILE where the hero staked
## nothing [ours] (the campaign of 2026-12-01, adventure 1; the ante as on
## paper, the owner's ruling of 2026-11-29): a Contract from Below, a
## Demonic Attorney, a Rebirth or a Jeweled Bird puts one of the hero's
## cards in the ante, and a concession, a loss, loses it ([method
## LairDuels.settle]) — "you stake nothing" said so before it. The words
## the pile asks for now: [constant LEAVE] with a card of the hero's in it,
## [constant LEAVE_UNSTAKED] with none; only over this host's own words, so
## a holder's ([AdventureFinale]) and the duel-over ones stand.
func _ante_moved() -> void:
	if ThinkGate.hold(_ante_moved):   # the computer's own thread ([ThinkGate])
		return
	if _over or not is_instance_valid(duel) or duel.game == null or duel.leave_question != _leave_words:
		return
	var words := (LEAVE_UNSTAKED if duel.game.players[0].ante.is_empty() else LEAVE) % foe
	if words != _leave_words:
		_leave_words = words
		duel.leave_question = words


## THE DUEL MADE READY BEFORE IT OPENS (the smoothness pass, 0.50.66;
## [DuelWarmup]): its pictures, sounds and stones made off the thread that
## draws while the player reads what comes before it, under [param on]
## (the meeting's pane; the world screen) — the seats' colours the hero's
## deck's and, when [param color] names one (1 black … 5 white, a
## meeting's `color`), the creature's, and the coin's sheets with it. The
## first duel of a session then opens in about the time the later ones do.
## Null where no warm-up runs (headless, the web).
static func warm_for(on: Node, player: AdventurePlayer, color := 0) -> DuelWarmup:
	if on == null or player == null or not DuelWarmup.runs_here():
		return null
	var colors: Array[String] = [DuelConfig.dominant_color(player.deck_cards()), ""]
	if color >= 1 and color <= AdventurePlayer.COLORS.size():
		colors[1] = AdventurePlayer.COLORS[color - 1]
	# A special meeting's sound plays as its Duel is clicked
	# ([method EncounterPane._to_duel]); the coin's sheets (39 MB) only for
	# a meeting, a duel at hand — not on arrival in the world.
	return DuelWarmup.warm(on, colors, player.playmat, ["sfx_dsummon"] as Array[String], color > 0)


## The Quit door's words for the menu's question [param menu] (the game
## window's close asks it under Ironman while the duel is played; `DuelScreen
## .quit_question`): the same words, "Return to the main menu?" made
## "Quit the game?" — "" for words that do not open so (a plugin's own),
## and the menu's are asked as they are.
static func quit_words(menu: String) -> String:
	if not menu.begins_with(MENU_ASKS):
		return ""
	return QUIT_ASKS + menu.substr(MENU_ASKS.length())


## Whether the hero stakes a card in this duel ([member DuelConfig.ante_cards]
## or [member DuelConfig.ante_extras] of seat 0): a meeting's, a ruled
## town's; a lair's none.
func hero_stakes() -> bool:
	if config == null:
		return true
	for stakes in [config.ante_cards, config.ante_extras]:
		if (stakes as Array).size() > 0 and not ((stakes as Array)[0] as Array).is_empty():
			return true
	return false


## THE DUEL OVER, its End of Duel window to come: both doors' words say its
## result stands ([constant LEAVE_OVER], [constant MENU_OVER] or the
## holder's [member menu_over_words]) — read as each question is asked.
func _questions_over(_winner: int) -> void:
	if not is_instance_valid(duel):
		return
	duel.leave_title = OVER_TITLE
	duel.leave_question = LEAVE_OVER
	duel.menu_question = menu_over_words if menu_over_words != "" else MENU_OVER
	duel.quit_question = ""
	# Over as it is dealt, the stakes are read just after: kept then.
	if _dealing:
		_keep_decided.call_deferred()
	else:
		_keep_decided()


## [Ours] IRONMAN: THE DUEL DECIDED IS KEPT AS IT ENDS (campaign 2026-12-07,
## ironman 4; the owner: "a duel already decided keeps its result"): its
## report — the stakes as dealt with it, as [method _finish] hands it over
## — written into the save's mark now ([method Ironman.decide], on the
## save's worker), while the End of Duel window stays up and nothing of the
## result is applied.
## The holder applies it as the window closes, as ever; a game that ends
## before — a crash, a kill — is taken up with it applied then ([method
## IronmanDuels.settle]). Before, nothing of a win was written until the
## window closed, and such a game settled the won duel as lost. Nothing
## for an adventure not Ironman, nor for a duel with no mark (the final
## battle's "One life").
func _keep_decided() -> void:
	if _over or not is_instance_valid(duel) or duel.game == null or not duel.game.game_over \
			or screen == null or not is_instance_valid(screen):
		return
	var hero: Variant = screen.get(&"player")
	if not hero is AdventurePlayer or not Ironman.on(hero):
		return
	var report := duel.report()
	if not _stakes.is_empty():
		report.stakes = _stakes.duplicate(true)
	Ironman.decide(hero, IronmanDuels.report_record(report), IronmanDuels.save_of(screen))


## Whether the duel is still up.
func playing() -> bool:
	return not _over


## CONCEDE (the leave question's Yes; a test may call it): the duel ends as
## a loss — unless it is already over: a duel won or drawn, its End of Duel
## window up, keeps its result (the bug pass of part B, q2-1: the pause key
## still offers Exit duel there, and its Yes turned a won duel into a loss,
## the stake lost and no spoils).
func concede() -> void:
	if _over:
		return
	if duel != null and duel.game != null and duel.game.game_over:
		_finish(duel.report())
		return
	conceded = true
	var report := duel.report() if duel != null else DuelReport.new()
	_concede_in_the_game()
	report.finished = true
	report.winner = 1
	report.result = DuelReport.LOSS
	_finish(report)


## THE GAME ITSELF ENDED BY THE CONCESSION (0.70.11 campaign, bugs4 #1):
## the loss was written on the report by hand and the game never ended, so
## the duel's recording closed with no result and Past Games filed it
## "Incomplete". The hero's seat concedes in the engine ([method
## MtgGame.concede]) — heard by the recording, which writes 0-1 as for a
## duel lost on the table — and by nothing of the duel's screen: its End of
## Duel window and sounds stay away, and the adventure's own loss and stake
## are counted once, from the report, as before.
func _concede_in_the_game() -> void:
	if duel == null or duel.game == null or duel.game.game_over:
		return
	for heard: Callable in [_closed, _questions_over]:
		for sent: Signal in [duel.duel_closed, duel.duel_finished]:
			if sent.is_connected(heard):
				sent.disconnect(heard)
	var screen_hears := Callable(duel, &"_on_game_over")
	if duel.has_method(&"_on_game_over") and duel.game.game_ended.is_connected(screen_hears):
		duel.game.game_ended.disconnect(screen_hears)
	duel.game.concede(0)


func _closed(report: DuelReport) -> void:
	if _over:
		return
	if _dealing:
		# OVER AS IT IS DEALT (the playtest of part B, H1-3): headless, a hero
		# at life 0 has lost by the duel's start, inside [method host] — so
		# [signal ended] came before the holder had connected it, the pane
		# hidden and the world held for good. Heard after the frame instead.
		_finish.call_deferred(report)
		return
	_finish(report)


## The duel taken away (hidden at once, freed after the frame: never from
## inside its own signal), the world shown again, [signal ended] — once.
func _finish(report: DuelReport) -> void:
	if _over:
		return
	_over = true
	if report != null and not _stakes.is_empty():
		report.stakes = _stakes.duplicate(true)
	_drop_duel()
	_hold(false)
	ended.emit(report)
	queue_free()


## THE DUEL FINISHED NOW IF IT IS OVER (its End of Duel window up): its
## report heard by the holder at once, as Exit duel would — for the window
## closed there ([method WorldScreen._close_out_meeting]; the review of
## 2026-11-21: the result was thrown away with the process, a loss undone
## by the reload). True when it was finished here; false for a duel still
## played (ruling 4: nothing saved) or finished already.
func finish_over() -> bool:
	if _over or duel == null or duel.game == null or not duel.game.game_over:
		return false
	_finish(duel.report())
	return true


## RETURN TO MAIN MENU: the duel left unfinished, nothing saved, the title
## — unless it is already over (the playtest of part B, H1-2: its End of
## Duel window up, this door's Yes went to the title and threw the result
## away — a win's cards gone, a loss undone by the reload, past ruling 4,
## which is about quitting mid-duel). Its result stands, as Exit duel's does
## ([method concede], q2-1): the duel finished with its report, and the
## world leaves for the title — saved — once what it brought is shown.
func _to_menu() -> void:
	if _over:
		return
	if duel != null and duel.game != null and duel.game.game_over:
		if screen != null and screen.has_method("leave_after_panes"):
			screen.call("leave_after_panes")
		_finish(duel.report())
		return
	_over = true
	# An Ironman duel left is no longer held.
	Ironman.duel_held = false
	abandoned.emit()
	if screen != null and screen.has_method("leave_unsaved"):
		# The world screen's own way out, without its save (ruling 4).
		screen.call("leave_unsaved")


func _drop_duel() -> void:
	if is_instance_valid(duel):
		duel.visible = false
		duel.process_mode = Node.PROCESS_MODE_DISABLED
		duel.queue_free()


## The world held under the duel, or let go ([method
## WorldScreen.hold_for_duel], when the holder has it).
func _hold(on: bool) -> void:
	if screen != null and screen.has_method("hold_for_duel"):
		screen.call("hold_for_duel", on)


func _exit_tree() -> void:
	# Freed with the duel still up (the world screen left): the world is not
	# held by a duel that is gone.
	if not _over:
		_over = true
		if is_instance_valid(screen) and not screen.is_queued_for_deletion() and screen.is_inside_tree():
			_hold(false)


## THE WORLD'S BED AGAIN after an adventure duel's panes (the duel stopped
## it, `DuelScreen._play_music`): the land's own track where it has one
## ([method region_music]), else `ShellMusic` played, found through the tree
## (a tool compiled before the autoloads may load this file).
static func world_music(node: Node) -> void:
	if node == null or not node.is_inside_tree():
		return
	if region_music(node):
		return
	var music := node.get_node_or_null(^"/root/ShellMusic")
	if music != null:
		music.call(&"play")


## The world's bed stopped for a pane's own tune (the meeting's
## `music_duel`, the spoils' `music_win_duel` / `music_lose_duel`).
static func world_music_off(node: Node) -> void:
	if node == null or not node.is_inside_tree():
		return
	region_music_off(node)
	var music := node.get_node_or_null(^"/root/ShellMusic")
	if music != null:
		music.call(&"stop")


## THE LAND'S OWN WORLD TRACK (adventure plugins, 2026-11-10; the spec's
## §4, music): while the hero walks a land whose plugin names a track
## ([method AdventureExpansions.music]), it plays in place of the title's
## tune, on the Music bus, looping, as low under the world as that tune
## sits ([constant WorldSoundscape.BED_DB]); on the mainland, or a land
## with none, the track stops and the title's tune comes back. The voice is
## the world's soundscape's child, so it ends with the world. True when the
## land's track plays (or would, with the music switched off); false when
## the world's music is the title's — what [param node] (the world screen or
## a pane over it) leaves to [method world_music].
static func region_music(node: Node) -> bool:
	if node == null or not node.is_inside_tree():
		return false
	var soundscape := _soundscape(node)
	if soundscape == null:
		return false
	var hero: Variant = soundscape.get(&"player")
	if hero is AdventurePlayer and _tune_awaited(node, soundscape, hero):
		return true
	soundscape.remove_meta(TUNE_AWAITED)
	var tune: AudioStream = AdventureExpansions.music(hero) if hero is AdventurePlayer else null
	var voice := soundscape.get_node_or_null(^"RegionTune") as AudioStreamPlayer
	if tune == null:
		if voice == null:
			return false
		voice.queue_free()
		voice.name = "RegionTuneGone"
		var shell := node.get_node_or_null(^"/root/ShellMusic")
		if shell != null:
			shell.call(&"play")
		return false
	var shell := node.get_node_or_null(^"/root/ShellMusic")
	if shell != null:
		shell.call(&"stop")
	if voice == null:
		GameAudio.ensure_buses()
		voice = AudioStreamPlayer.new()
		voice.name = "RegionTune"
		voice.bus = GameAudio.MUSIC_BUS
		voice.volume_db = WorldSoundscape.BED_DB
		soundscape.add_child(voice)
	if not Settings.music_enabled() or DisplayServer.get_name() == "headless":
		voice.stop()
		voice.stream = tune
		return true
	if voice.stream != tune or not voice.playing:
		voice.stream = tune
		voice.play()
	return true


## The meta the soundscape carries while a land's track is being decoded
## for it ([method _tune_awaited]): the track's key.
const TUNE_AWAITED := &"region_tune_awaited"


## A PLUGIN LAND'S TRACK NOT YET DECODED IS DECODED OFF THE FRAME (the
## review of 2026-11-21: the first step onto a land read, hashed and
## decoded its OGG — up to 16 MiB — on the thread that draws). True when it
## is being made ([method AdventurePlugins.warm]): the title's tune stops
## as it would for the track, the land is silent for the moment, and once
## the track is kept the world's music is asked for again — unless a duel
## or a screen with its own music took over meanwhile ([method
## region_music_off] forgets the wait; the next [method world_music] asks
## anew). False — nothing awaited, the caller goes on as ever — for the
## mainland, a land without a track, a track kept already, and where no
## worker may decode (headless, the web).
static func _tune_awaited(node: Node, soundscape: Node, hero: AdventurePlayer) -> bool:
	if hero.world == null or AdventureRegions.mainland(hero):
		return false
	var id := AdventureRegions.id(hero.world)
	var part: Variant = AdventurePlugins.data(id).get("world", {})
	var rel := String((part as Dictionary).get("music", "")) if part is Dictionary else ""
	if rel == "" or AdventurePlugins.stream_kept(id, rel) or AdventureExpansions.provider_for(hero, id) == null:
		return false
	var key := id + "/" + rel
	var then := func() -> void:
		if not is_instance_valid(soundscape) or String(soundscape.get_meta(TUNE_AWAITED, "")) != key:
			return
		soundscape.remove_meta(TUNE_AWAITED)
		if is_instance_valid(node) and node.is_inside_tree():
			WorldDuels.world_music(node)
	if String(soundscape.get_meta(TUNE_AWAITED, "")) == key:
		return true
	if not AdventurePlugins.warm(id, false, rel, then):
		return false
	soundscape.set_meta(TUNE_AWAITED, key)
	var shell := node.get_node_or_null(^"/root/ShellMusic")
	if shell != null:
		shell.call(&"stop")
	return true


## The place's tune (the town's, the castle's: [WorldSoundscape]) at rest
## under a duel; [method WorldSoundscape.rest] false brings it back.
static func place_tune_off(node: Node) -> void:
	var soundscape := _soundscape(node) if node != null and node.is_inside_tree() else null
	if soundscape != null and soundscape.has_method(&"rest"):
		soundscape.call(&"rest", true)


## The land's track stopped for a screen or a duel with its own music; the
## next [method world_music] or [method region_music] brings it back.
static func region_music_off(node: Node) -> void:
	var soundscape := _soundscape(node) if node != null and node.is_inside_tree() else null
	var voice := soundscape.get_node_or_null(^"RegionTune") as AudioStreamPlayer if soundscape != null else null
	if soundscape != null:
		# A track still being decoded does not start under what took over.
		soundscape.remove_meta(TUNE_AWAITED)
	if voice != null:
		voice.stop()


## The world's soundscape for [param node]: the world screen's, found up the
## tree from a pane over it (untyped: this file is the duel host's too).
static func _soundscape(node: Node) -> Node:
	var at := node
	while at != null:
		var found: Variant = at.get(&"soundscape")
		if found is Node and is_instance_valid(found):
			return found
		at = at.get_parent()
	return null
