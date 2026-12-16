extends GutTest
## CONCEDING AN ADVENTURE DUEL SAYS WHAT IT COSTS (the bug campaign of
## 2026-12-16, hadv-2).
##
## Since the owner's pick B (2026-12-08) an adventure duel's Pause window has
## no `Exit duel`, which asked the holder's own question ("Concede the duel
## to the Witch? It counts as a loss: your ante is lost."); its `Concede
## duel`, and the Territory menu's `Concede`, asked the generic "Give up this
## duel and accept a loss?", and a hero under One life conceding the Final
## Battle was never told the adventure ends for good. Pinned here: both doors
## ask in the holder's words (a duel whose holder titles its question
## `Concede`, as every adventure duel's does), the words fit their window,
## a yes is the same loss as before, and a free duel and a match's duel keep
## the generic words (a match's own question is about leaving the match).

const WITCH := 1

var _base: Dictionary = {}


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Concede Teller"
	setup.color = "green"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "1216"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	_base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func after_each() -> void:
	Ironman.duel_held = false
	get_viewport().gui_release_focus()
	await _frames(2)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _adventure() -> WorldDuels:
	var player := AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(_base)))
	player.monsters = []
	player.monster_timer = 4   # never a special meeting
	player.cards = []
	for card_name in ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
			"Forest", "Forest", "Llanowar Elves", "Llanowar Elves", "Llanowar Elves", "Grizzly Bears",
			"Grizzly Bears", "Grizzly Bears", "Giant Growth", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	player.current_deck = 0
	var meeting := CreatureMeeting.meet(player, WITCH, 1)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	var held := WorldDuels.host(host, CreatureMeeting.duel_config(player, meeting), "Witch")
	await _frames()
	return held


## The open Concede question's words, or "".
func _asked(duel: DuelScreen) -> String:
	if duel._concede_dialog == null or not is_instance_valid(duel._concede_dialog):
		return ""
	var out := ""
	for label in duel._concede_dialog.body().find_children("*", "Label", true, false):
		out += (label as Label).text
	return out


## Do the question's lines and buttons fit inside its window?
func _fits(dialog: OriginalDialog) -> bool:
	return dialog._column.get_combined_minimum_size().y <= dialog.size.y + 0.5 \
		and dialog._column.get_combined_minimum_size().x <= dialog.size.x + 0.5


func test_pause_concede_asks_in_the_holders_words() -> void:
	var held := await _adventure()
	var duel := held.duel
	duel._open_pause()
	await _frames(1)
	duel._on_pause_chosen(DuelPause.Action.CONCEDE)
	await _frames(1)
	assert_eq(_asked(duel), WorldDuels.LEAVE % "Witch", "the stake is said, as the splash's question says it")
	assert_false(duel.leave_question_open(), "in the Concede question's own window")
	assert_true(_fits(duel._concede_dialog), "and the words fit it")
	duel._cancel_concede()
	await _frames(1)
	assert_false(duel.game.game_over, "Cancel gives nothing up")
	held.concede()
	await _frames(2)


func test_the_territory_menus_concede_asks_the_same() -> void:
	var held := await _adventure()
	var duel := held.duel
	duel._territory_menu_pid = 1   # opened on the Witch's territory
	duel._on_territory_menu_chosen(DuelScreen.REST_BASE + 8)
	await _frames(1)
	assert_eq(_asked(duel), WorldDuels.LEAVE % "Witch")
	duel._cancel_concede()
	await _frames(1)
	held.concede()
	await _frames(2)


func test_the_final_battle_under_one_life_says_the_adventure_ends() -> void:
	var held := await _adventure()
	var duel := held.duel
	# The Final Battle's host writes its own words over the meeting's
	# ([method AdventureFinale._begin_battle]).
	duel.leave_question = AdventureFinale.LEAVE_ONE_LIFE
	duel._territory_menu_pid = -1
	duel._on_pause_chosen(DuelPause.Action.CONCEDE)
	await _frames(1)
	assert_eq(_asked(duel), AdventureFinale.LEAVE_ONE_LIFE, "One life: the adventure ends for good")
	assert_true(_fits(duel._concede_dialog), "the longest words fit too")
	duel._cancel_concede()
	await _frames(1)
	held.concede()
	await _frames(2)


func test_a_yes_is_the_same_loss_as_before() -> void:
	var held := await _adventure()
	var duel := held.duel
	watch_signals(held)
	duel._territory_menu_pid = -1
	duel._on_pause_chosen(DuelPause.Action.CONCEDE)
	await _frames(1)
	duel._confirm_concede()
	assert_true(duel.game.game_over, "the duel is given up in the game, as before")
	assert_signal_emitted(held, "ended", "the adventure hears the duel's end")
	var report: DuelReport = get_signal_parameters(held, "ended")[0]
	assert_eq(report.result, DuelReport.LOSS, "a loss, as the generic question's yes was")
	await _frames(2)


func test_a_free_duel_keeps_the_generic_words() -> void:
	var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.pace = 1000.0
	duel.config = config
	add_child_autofree(duel)
	await _frames()
	duel._territory_menu_pid = -1
	duel._on_pause_chosen(DuelPause.Action.CONCEDE)
	assert_eq(_asked(duel), "Give up this duel and accept a loss?")
	duel._cancel_concede()


func test_a_matchs_duel_keeps_the_generic_words() -> void:
	var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.pace = 1000.0
	duel.config = config
	# What [MatchScreen] hands its duel: its leave is the match's, not a
	# concession of this duel.
	duel.leave_title = MatchScreen.TITLE
	duel.leave_question = MatchScreen.LEAVE_QUESTION
	add_child_autofree(duel)
	await _frames()
	duel._territory_menu_pid = -1
	duel._on_pause_chosen(DuelPause.Action.CONCEDE)
	assert_eq(_asked(duel), "Give up this duel and accept a loss?")
	duel._cancel_concede()
