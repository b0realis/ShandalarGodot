extends GameTest
## ARCANE INK — EARNING (campaign 2026-12-20, icore): a duel counted for a
## player earns ink by the colors of their own deck ([method ArcaneInk.award],
## called from [method DuelRecordBook.count_all]): a win 10, a completed loss
## or a draw 4, split over the deck's colors by its cards; a concession
## nothing; the same deck against the same deck declines after three duels
## to a floor of 1, a day's rest giving one step back; only Magic Battle, its
## matches, the Gauntlet and hotseat earn — never LAN, the adventure or a
## duel the record book does not count.

class FakeScreen extends Control:
	var config: DuelConfig
	var game: MtgGame
	var subgame = null
	var _try_out = null
	var _public_archive = null

class FakeTryOut extends RefCounted:
	var used := true

const GREEN := ["Grizzly Bears", "Grizzly Bears", "Llanowar Elves", "Giant Growth", "Forest", "Forest"]
const RED := ["Lightning Bolt", "Lightning Bolt", "Shivan Dragon", "Mountain"]
## Four green cards and one red: a win 8 green and 2 red.
const MOSTLY_GREEN := ["Grizzly Bears", "Grizzly Bears", "Llanowar Elves", "Giant Growth", "Lightning Bolt",
	"Forest", "Mountain"]
const COLORLESS := ["Ornithopter", "Ornithopter", "Mishra's Factory", "Plains"]
const DAY := 86400

var _folder := ""
var _alice := ""
var _bob := ""
var _held: Array[Node] = []
var _profiles_was: Variant = null


func before_each() -> void:
	super.before_each()
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1220i_icore_earning_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	DuelRecordBook.any_holder = true
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	DuelRecordBook.any_holder = false
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	for node in _held:
		if is_instance_valid(node): node.free()
	_held.clear()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _facts(id: String, result: String, cards: Array, against: Array, kind := "battle", conceded := false) -> Dictionary:
	return {"id": id, "kind": kind, "result": result, "at": "2026-12-20T10:00:00Z", "cards": cards,
		"against": against, "conceded": conceded}


func _ink(id: String) -> Dictionary:
	return ArcaneInk.of(id)["ink"]


func _sum(ink: Dictionary) -> int:
	var n := 0
	for color in ink: n += int(ink[color])
	return n


## A duel screen stand-in: seat names [param names], decks [param decks],
## seat 1 the computer unless [param people] (hotseat).
func _screen(names: Array, decks: Array, people := false) -> FakeScreen:
	var screen := FakeScreen.new()
	_held.append(screen)
	screen.game = g
	var config := DuelConfig.new()
	config.player_names.assign(names)
	config.deck_names.assign(["Mine", "Theirs"])
	config.decks = [decks[0].duplicate(), decks[1].duplicate()]
	if not people: config.pilots = [null, AiProfile.wizard()]
	screen.config = config
	return screen


# ------------------------------------------------------------ the split --

func test_a_win_earns_ten_of_a_one_color_deck() -> void:
	ArcaneInk.award(_facts(_alice, "won", GREEN, RED))
	assert_eq(_ink(_alice), {"W": 0, "U": 0, "B": 0, "R": 0, "G": 10})
	var last := ArcaneInk.last_award(_alice)
	assert_eq(last["ink"], {"G": 10})
	assert_false(bool(last["declined"]))
	assert_eq(String(last["reason"]), "")


func test_a_multicolor_deck_splits_by_its_cards() -> void:
	ArcaneInk.award(_facts(_alice, "won", MOSTLY_GREEN, RED))
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": 8, "R": 2}, "four green cards to one red")
	ArcaneInk.award(_facts(_alice, "lost", MOSTLY_GREEN, GREEN))
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": 3, "R": 1}, "4 split 3.2 and 0.8: the larger remainder")
	assert_eq(ArcaneInk.split(10, {"U": 1, "B": 1, "R": 1}, {}), {"U": 4, "B": 3, "R": 3},
		"an even three-way split: the remainder to the first in the wheel's order")
	assert_eq(ArcaneInk.split(10, {"U": 1, "B": 1, "R": 1}, {"U": 5}), {"U": 3, "B": 4, "R": 3},
		"or to the color held least")


func test_a_gold_card_counts_for_each_of_its_colors() -> void:
	var weights := ArcaneInk.weights_of(["Sol'kanar the Swamp King", "Grizzly Bears", "Swamp", "Not A Real Card"])
	assert_eq(weights, {"U": 1, "B": 1, "R": 1, "G": 1}, "lands and unknown names count for none")


func test_a_colorless_deck_splits_evenly_the_rest_to_the_colors_held_least() -> void:
	ArcaneInk.award(_facts(_alice, "won", COLORLESS, RED))
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"W": 2, "U": 2, "B": 2, "R": 2, "G": 2})
	ArcaneInk._give_ink(_alice, {"W": 5})
	ArcaneInk.award(_facts(_alice, "lost", COLORLESS, GREEN))
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"U": 1, "B": 1, "R": 1, "G": 1},
		"four over five colors: white, held most, goes without")


func test_a_draw_earns_what_a_loss_earns() -> void:
	ArcaneInk.award(_facts(_alice, "drawn", GREEN, RED))
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": ArcaneInk.DRAW_INK})
	ArcaneInk.award(_facts(_bob, "lost", RED, GREEN))
	assert_eq(ArcaneInk.last_award(_bob)["ink"], {"R": ArcaneInk.LOSS_INK})
	assert_eq(ArcaneInk.DRAW_INK, ArcaneInk.LOSS_INK)
	assert_eq(ArcaneInk.WIN_INK, 10)


func test_a_concession_earns_nothing_and_is_said() -> void:
	ArcaneInk.award(_facts(_alice, "lost", GREEN, RED, "battle", true))
	assert_eq(_sum(_ink(_alice)), 0)
	var last := ArcaneInk.last_award(_alice)
	assert_eq(last["ink"], {})
	assert_eq(String(last["reason"]), "conceded")
	for i in 3: ArcaneInk.award(_facts(_alice, "lost", GREEN, RED, "battle", true))
	ArcaneInk.award(_facts(_alice, "won", GREEN, RED))
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": 10}, "a concession is no completed duel of the matchup")


func test_a_duel_left_unfinished_earns_nothing() -> void:
	ArcaneInk.award(_facts(_alice, "left", GREEN, RED))
	assert_false(FileAccess.file_exists(ArcaneInk.file_of(_alice)), "nothing to say to a player with no ink yet")
	ArcaneInk.award(_facts(_alice, "won", GREEN, COLORLESS))
	ArcaneInk.award(_facts(_alice, "left", GREEN, RED))
	assert_eq(_sum(_ink(_alice)), 10)
	assert_eq(String(ArcaneInk.last_award(_alice)["reason"]), "not counted", "the newest duel's award says so")
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {})


# --------------------------------------------------- the decline and floor --

func test_the_same_matchup_declines_to_a_floor_of_one_win_or_lose() -> void:
	var wins: Array = []
	for i in 10:
		ArcaneInk.award(_facts(_alice, "won", GREEN, RED))
		wins.append(_sum(ArcaneInk.last_award(_alice)["ink"]))
	assert_eq(wins, [10, 10, 10, 7, 5, 3, 2, 2, 1, 1])
	assert_true(bool(ArcaneInk.last_award(_alice)["declined"]))
	var losses: Array = []
	for i in 7:
		ArcaneInk.award(_facts(_bob, "lost", RED, GREEN))
		losses.append(_sum(ArcaneInk.last_award(_bob)["ink"]))
	assert_eq(losses, [4, 4, 4, 3, 2, 1, 1])
	for i in 4: ArcaneInk.award(_facts(_bob, "won", RED, GREEN))
	assert_eq(_sum(ArcaneInk.last_award(_bob)["ink"]), 1, "a win after many duels of the matchup earns the floor too")


func test_another_deck_on_either_side_is_another_matchup() -> void:
	for i in 6: ArcaneInk.award(_facts(_alice, "won", GREEN, RED))
	ArcaneInk.award(_facts(_alice, "won", GREEN, COLORLESS))
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": 10}, "another opponent's deck")
	ArcaneInk.award(_facts(_alice, "won", MOSTLY_GREEN, RED))
	assert_eq(_sum(ArcaneInk.last_award(_alice)["ink"]), 10, "another deck of her own")
	var shuffled := GREEN.duplicate()
	shuffled.reverse()
	ArcaneInk.award(_facts(_alice, "won", shuffled, RED))
	assert_eq(_sum(ArcaneInk.last_award(_alice)["ink"]), 2, "the same cards in another order: the seventh duel")
	assert_eq(ArcaneInk.deck_identity(GREEN), ArcaneInk.deck_identity(shuffled))
	assert_ne(ArcaneInk.deck_identity(GREEN), ArcaneInk.deck_identity(MOSTLY_GREEN))


func test_a_matchup_rested_a_day_recovers_a_step() -> void:
	for i in 6: ArcaneInk.award(_facts(_alice, "won", GREEN, RED))
	assert_eq(_sum(ArcaneInk.last_award(_alice)["ink"]), 3, "the sixth duel")
	ArcaneInk.now_unix += 2 * DAY + 60
	ArcaneInk.award(_facts(_alice, "won", GREEN, RED))
	assert_eq(_sum(ArcaneInk.last_award(_alice)["ink"]), 5, "two days' rest: two steps back, as the fifth duel")
	ArcaneInk.now_unix += 30 * DAY
	ArcaneInk.award(_facts(_alice, "won", GREEN, RED))
	assert_eq(_sum(ArcaneInk.last_award(_alice)["ink"]), 10, "a long rest: in full again")


# ------------------------------------------------------------ who earns --

func test_magic_battle_its_matches_the_gauntlet_and_hotseat_earn() -> void:
	for kind in ["battle", "match", "gauntlet", "hotseat"]:
		# Each against a deck of its own, so no matchup declines here.
		ArcaneInk.award(_facts(_alice, "won", GREEN, RED + ["Plains %s" % kind], kind))
		assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": 10}, kind)


func test_lan_the_adventure_and_recordings_never_earn() -> void:
	ArcaneInk.award(_facts(_alice, "lost", GREEN, COLORLESS))
	for kind in ["lan", "shandalar", "recorded", ""]:
		ArcaneInk.award(_facts(_alice, "won", GREEN, RED, kind))
		assert_eq(String(ArcaneInk.last_award(_alice)["reason"]), "not counted", kind)
	assert_eq(_sum(_ink(_alice)), 4, "LAN never earns")


func test_a_guest_or_a_deleted_player_earns_nothing_and_writes_nothing() -> void:
	ArcaneInk.award(_facts("", "won", GREEN, RED))
	ArcaneInk.award(_facts("deadbeef0000", "won", GREEN, RED))
	assert_false(FileAccess.file_exists(ArcaneInk.file_of("deadbeef0000")))
	assert_eq(ArcaneInk.last_award("deadbeef0000"), {"ink": {}, "declined": false, "reason": "", "at": ""})


# ------------------------------------------------ the record book's call --

func test_a_counted_battle_earns_for_the_player_from_their_side() -> void:
	var screen := _screen(["Alice", "HAL 9000"], [GREEN, RED])
	DuelRecordBook.duel_ended(screen, 0)
	assert_eq(_ink(_alice)["G"], 10)
	assert_true(String(ArcaneInk.last_award(_alice)["at"]).begins_with("20"), "the award knows its duel's time")


func test_hotseat_earns_for_both_seats_each_from_its_side() -> void:
	var screen := _screen(["Alice", "Bob"], [GREEN, RED], true)
	DuelRecordBook.duel_ended(screen, 1)
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": 4}, "Alice's completed loss")
	assert_eq(ArcaneInk.last_award(_bob)["ink"], {"R": 10}, "Bob's win")


func test_the_engine_records_who_conceded_and_the_conceder_earns_nothing() -> void:
	var screen := _screen(["Alice", "Bob"], [GREEN, RED], true)
	assert_eq(g.get("conceded_by"), -1)
	assert_eq(g.concede(0), "")
	assert_eq(g.get("conceded_by"), 0)
	DuelRecordBook.duel_ended(screen, 1)
	assert_eq(String(ArcaneInk.last_award(_alice)["reason"]), "conceded")
	assert_eq(_sum(_ink(_alice)), 0)
	# A duel a person concedes earns nobody ink (2026-12-20): no hotseat farming.
	assert_eq(_sum(_ink(_bob)), 0, "a conceded duel earns the other seat nothing either")
	assert_eq(String(ArcaneInk.last_award(_bob)["reason"]), "conceded")


func test_the_computer_conceding_leaves_the_players_win_whole() -> void:
	var screen := _screen(["Alice", "HAL 9000"], [GREEN, RED])
	g.concede(1)
	DuelRecordBook.duel_ended(screen, 0)
	assert_eq(ArcaneInk.last_award(_alice)["ink"], {"G": 10})


func test_the_concession_is_journaled_for_the_search() -> void:
	var mark := g.make_mark()
	g.concede(1)
	assert_eq(g.get("conceded_by"), 1)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(g.get("conceded_by"), -1, "a search's concession goes back")
	assert_false(g.game_over)


func test_tests_try_outs_and_sub_games_earn_nothing() -> void:
	var test := _screen(["Alice", "HAL 9000"], [GREEN, RED])
	test.config.position = DuelPosition.new()
	DuelRecordBook.duel_ended(test, 0)
	var tried := _screen(["Alice", "HAL 9000"], [GREEN, RED])
	tried._try_out = FakeTryOut.new()
	DuelRecordBook.duel_ended(tried, 0)
	var sub := _screen(["Alice", "HAL 9000"], [GREEN, RED])
	sub.subgame = RefCounted.new()
	DuelRecordBook.duel_ended(sub, 0)
	assert_eq(_sum(_ink(_alice)), 0)
	assert_false(FileAccess.file_exists(ArcaneInk.file_of(_alice)), "nothing written")


func test_an_award_from_another_thread_waits_for_the_games_own() -> void:
	var thread := Thread.new()
	var facts := _facts(_alice, "won", GREEN, RED)
	thread.start(func() -> void: ArcaneInk.award(facts))
	thread.wait_to_finish()
	assert_eq(_sum(_ink(_alice)), 0, "not written from the computer's thread")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_ink(_alice)["G"], 10, "written on the game's own thread")
