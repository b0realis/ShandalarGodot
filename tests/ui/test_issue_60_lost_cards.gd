extends GutTest
## GITHUB ISSUE #60 (2027-01-01): a player who lost a duel could not find
## which card the ante had taken, to put another in its deck. The journal's
## line of the loss names it, the adventure remembers it for the deck it was
## in ([member AdventurePlayer.lost_cards]), and the Deck Builder says it
## until the deck holds as many copies again or the player lets it go.

const SAVES := "user://adventure_tests_issue_60"

var player: AdventurePlayer
var viewport: SubViewport
var screen: WorldScreen


func after_each() -> void:
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	screen = null


func _record() -> Dictionary:
	var setup := AdventureSetup.new()
	setup.player_name = "Ilse"
	setup.color = "green"
	setup.difficulty = 1
	setup.seed_text = "4242"
	return setup.resolve({})


func _hero() -> void:
	player = AdventurePlayer.begin(_record(), AdventureSetup.make_world(_record()))
	player.monsters = []
	player.cards = []
	player.current_deck = 0
	for i in 20:
		player.cards.append({"card": "Forest", "decks": [0]})
	for i in 3:
		player.cards.append({"card": "Grizzly Bears", "decks": [0, 1]})
	player.cards.append({"card": "Shapeshifter", "decks": [0]})


func _report(result: int) -> DuelReport:
	var report := DuelReport.new()
	report.finished = true
	report.result = result
	report.winner = {1: 0, 0: 1}.get(result, -1)
	report.lives_start = [5, 6] as Array[int]
	report.lives_end = [0, 6] as Array[int]
	return report


## A duel with creature [param row] for [param card_name], lost.
func _lose(row: int, card_name: String) -> Dictionary:
	var meeting := CreatureMeeting.meet(player, row, 1)
	for i in player.cards.size():
		if String(player.cards[i]["card"]) == card_name:
			meeting["hero_ante"] = [card_name]
			meeting["hero_ante_at"] = [i]
			break
	return DuelSpoils.settle(player, meeting, _report(DuelSpoils.LOST))


func _last() -> String:
	return String((player.journal.back() as Dictionary)["text"])


# ------------------------------------------------------------ the journal --

func test_the_journal_names_the_card_in_the_line_of_the_loss() -> void:
	_hero()
	var before := player.journal.size()
	_lose(1, "Shapeshifter")
	assert_eq(player.journal.size(), before + 1, "one line, as ever")
	assert_eq(_last(), "Lost to a Witch: Shapeshifter")
	assert_string_contains(HeroStats.journal_line(player.journal.back(), player), "Lost to a Witch: Shapeshifter")
	assert_eq(HeroStats.record(player)["lost"], 1, "one duel lost")
	_lose(1, "Grizzly Bears")
	assert_eq(_last(), "Lost to a Witch: Grizzly Bears", "each loss its own card")


func test_a_card_lost_without_a_duel_has_a_line_of_its_own() -> void:
	_hero()
	var meeting := CreatureMeeting.meet(player, 1, 1)
	meeting["hero_ante"] = ["Shapeshifter"]
	meeting["hero_ante_at"] = [player.cards.size() - 1]
	assert_eq(CreatureMeeting.riddle_answered(player, meeting, false), ["Shapeshifter"] as Array[String])
	assert_eq(_last(), "Lost to the Witch: Shapeshifter")
	assert_eq(HeroStats.record(player)["lost"], 0, "no duel in the record")
	# A stake whose creature is not known (an Ironman mark) still names the card.
	_hero()
	CreatureMeeting.lose_stake(player, {"hero_ante": ["Shapeshifter"], "hero_ante_at": [-1]})
	assert_eq(_last(), "Lost: Shapeshifter")


func test_a_loss_that_costs_nothing_keeps_its_line() -> void:
	_hero()
	var meeting := CreatureMeeting.meet(player, 1, 1)
	meeting["hero_ante"] = []
	meeting["hero_ante_at"] = []
	DuelSpoils.settle(player, meeting, _report(DuelSpoils.LOST))
	assert_eq(_last(), "Lost to a Witch")
	assert_eq(player.lost_cards, [])


# --------------------------------------------------------- what is kept --

func test_a_card_lost_is_kept_for_each_deck_it_was_in() -> void:
	_hero()
	_lose(1, "Grizzly Bears")
	_lose(1, "Grizzly Bears")
	var rows := player.lost_cards.map(func(row: Dictionary) -> Array: return [row["card"], row["deck"], row["had"]])
	assert_eq(rows, [["Grizzly Bears", 0, 3], ["Grizzly Bears", 1, 3], ["Grizzly Bears", 0, 2],
		["Grizzly Bears", 1, 2]])
	# One copy back in deck 1: one of its two losses is made good.
	player.cards.append({"card": "Grizzly Bears", "decks": [0]})
	player.settle_lost()
	rows = player.lost_cards.map(func(row: Dictionary) -> Array: return [row["card"], row["deck"], row["had"]])
	assert_eq(rows, [["Grizzly Bears", 0, 3], ["Grizzly Bears", 1, 3], ["Grizzly Bears", 1, 2]])
	player.forget_lost(1)
	assert_eq(player.lost_cards.size(), 1, "the other deck's are let go alone")


func test_it_is_saved_and_only_whole_records_are_read() -> void:
	_hero()
	_lose(1, "Shapeshifter")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(player.to_dict()))
	var back := AdventurePlayer.from_dict(saved)
	assert_eq(back.lost_cards, player.lost_cards)
	assert_eq(String(back.lost_cards[0]["foe"]), "the Witch")
	saved["carried"]["lost_cards"] = ["Witch", {"card": 4}, {"card": "Forest", "deck": "one", "had": 2, "day": 1},
		{"card": "Forest", "deck": 0, "had": 2, "day": 1}]
	assert_eq(AdventurePlayer.from_dict(saved).lost_cards, [{"card": "Forest", "deck": 0, "had": 2, "foe": "", "day": 1}])
	(saved["carried"] as Dictionary).erase("lost_cards")
	assert_eq(AdventurePlayer.from_dict(saved).lost_cards, [], "a save from before")
	for i in 100:
		player.cards.append({"card": "Giant Growth", "decks": [2]})
		player.note_lost([player.cards.size() - 1] as Array[int], "")
	assert_eq(player.lost_cards.size(), AdventurePlayer.LOST_MOST, "never without end")


# ----------------------------------------------------------- the builder --

func _world(size := Vector2i(1280, 800)) -> void:
	AdventurePlayer.saves_folder = SAVES
	viewport = SubViewport.new()
	viewport.size = size
	add_child_autofree(viewport)
	screen = WorldScreen.new()
	screen.record = _record()
	viewport.add_child(screen)
	await wait_process_frames(3)
	screen.set_process(false)
	_hero()
	screen.player.cards = player.cards
	screen.player.current_deck = 0
	player = screen.player


func _open(looking := false) -> AdventureBuilder:
	screen._stakes_due = false
	var builder := screen.show_deck(-1, looking)
	await wait_process_frames(3)
	return builder


func test_the_deck_builder_says_it_until_the_copy_is_back() -> void:
	await _world()
	_lose(1, "Shapeshifter")
	player.cards.append({"card": "Shapeshifter", "decks": []})
	var builder := await _open()
	var row := builder.find_child("LostRow", true, false) as Control
	var line := builder.find_child("LostLine", true, false) as Label
	assert_true(row.is_visible_in_tree())
	assert_eq(line.text, "Lost from this deck: Shapeshifter")
	assert_string_contains(line.tooltip_text, "Shapeshifter, day 0: lost to the Witch")
	# Whole, in the strip, over none of its lines.
	var strip := builder._worth.get_global_rect()
	assert_true(strip.grow(0.5).encloses(row.get_global_rect()), "%s in %s" % [row.get_global_rect(), strip])
	var font := line.get_theme_font("font")
	assert_gt(line.size.x, font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		line.get_theme_font_size("font_size")).x, "not cut")
	builder._show_worth("Forest")
	await wait_process_frames(2)
	for other: Label in [builder._worth_title, builder._keeps] + builder._worth_lines:
		assert_false(other.get_global_rect().intersects(row.get_global_rect()), "'%s' not crossed" % other.text)
	builder._switch_slot(1)
	assert_false(row.visible, "another deck lost nothing")
	builder._switch_slot(0)
	assert_true(row.visible)
	builder._add_one("Shapeshifter")
	assert_false(row.visible, "a copy put back: nothing to say")
	builder._remove_one("Shapeshifter")
	assert_true(row.visible, "and taken out again before Done")
	builder._add_one("Shapeshifter")
	builder.write_back()
	assert_eq(player.lost_cards, [], "made good for ever")
	builder.closed.emit()
	await wait_process_frames(2)


func test_forget_takes_the_line_away_and_looking_has_no_forget() -> void:
	await _world()
	_lose(1, "Shapeshifter")
	var builder := await _open(true)
	assert_true((builder.find_child("LostLine", true, false) as Control).is_visible_in_tree(), "to read out on the road")
	assert_false((builder.find_child("ForgetLost", true, false) as Control).is_visible_in_tree())
	builder.closed.emit()
	await wait_process_frames(2)
	builder = await _open()
	(builder.find_child("ForgetLost", true, false) as LinkButton).pressed.emit()
	assert_false((builder.find_child("LostRow", true, false) as Control).visible)
	assert_eq(player.lost_cards, [])
	builder.closed.emit()
	await wait_process_frames(2)


func test_many_cards_end_in_an_ellipsis_with_forget_in_the_strip() -> void:
	await _world()
	for card_name in ["Ashnod's Transmogrant", "Mirror Universe", "Serra Angel", "Force of Nature", "Time Elemental",
			"Abomination", "Nevinyrral's Disk", "Ali from Cairo", "Preacher", "Juzám Djinn", "Forcefield", "Meekstone"]:
		player.cards.append({"card": card_name, "decks": [0]})
		player.note_lost([player.cards.size() - 1] as Array[int], "the Witch")
		player.cards.pop_back()
	var builder := await _open()
	var strip := builder._worth.get_global_rect()
	var forget := builder.find_child("ForgetLost", true, false) as Control
	assert_true(strip.grow(0.5).encloses(forget.get_global_rect()), "%s in %s" % [forget.get_global_rect(), strip])
	assert_string_contains((builder.find_child("LostLine", true, false) as Label).tooltip_text, "Meekstone")
	builder.closed.emit()
	await wait_process_frames(2)
