extends GutTest
## THE LICH REGISTER AND THE REGISTERS' CUE CARDS (the duel-screen campaign
## of 2026-12-15, the owner's picks) — `docs/duel-todo.md` §6.5 and §6.15,
## [LichRegister], [RegisterCues], [ManaPoolCue].
##
##  * A player with Lich in play wears the Lich picture on the life
##    register and, on it, the number of nontoken cards they have in play
##    (`Duel.hlp`, topic Lich Register). No switch; only with a Lich in
##    play; a skin without the picture leaves the register as it was.
##  * Resting the pointer on a life register or on a row of a mana pool
##    names it in 1997's words (`@CUECARD_LIFE`, `@CUECARD_MANAPOOL`), the
##    other duelist's name with its possessive, under `Show cue cards`.
##
## The Lich picture is LENT here — a stand-in under the skin's own key,
## taken back after each test — so every test runs the same with the 1997
## skin, with one made before the picture was imported, and with none.

const CUES_KEY := "ShowCueCards"

var screen: DuelScreen
var g: MtgGame
var _had_picture := false
var _kept_picture: Variant = null
var _had_cues := false
var _kept_cues: Variant = null


func before_each() -> void:
	_had_picture = GameSkin._texture_cache.has(LichRegister.SKIN_KEY)
	_kept_picture = GameSkin._texture_cache.get(LichRegister.SKIN_KEY)
	_had_cues = Settings.has_value(CUES_KEY)
	_kept_cues = Settings.get_value(CUES_KEY, null) if _had_cues else null
	# The shipped default: a machine's own setting is not what is tested.
	Settings.clear_value(CUES_KEY)


func after_each() -> void:
	if _had_picture:
		GameSkin._texture_cache[LichRegister.SKIN_KEY] = _kept_picture
	else:
		GameSkin._texture_cache.erase(LichRegister.SKIN_KEY)
	if _had_cues:
		Settings.set_value(CUES_KEY, _kept_cues)
	else:
		Settings.clear_value(CUES_KEY)
	screen = null
	g = null
	await get_tree().process_frame


## A stand-in Lich picture under the skin's key, at [param scale] times the
## 1997 size, made as the skin makes a picture of that size.
func _lend_picture(scale := 1) -> Texture2D:
	var size: Vector2i = GameSkin.SIZES[LichRegister.SKIN_KEY]
	var image := Image.create(size.x * scale, size.y * scale, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.1, 0.3, 0.1))
	var picture := GameSkin.texture_of(image, size)
	GameSkin._texture_cache[LichRegister.SKIN_KEY] = picture
	return picture


## The skin has no Lich picture: none at all, or one made before 2026-12-15.
func _no_picture() -> void:
	GameSkin._texture_cache[LichRegister.SKIN_KEY] = null


## A table that already stands: four Swamps and a Hypnotic Specter a side,
## and a Lich for each seat in [param liches]. [param paid]: the Lich's
## price — its controller's whole life total — is paid, as it is when the
## Lich is cast (a table that already stands does not replay the entry).
func _open(liches: Array, paid := true) -> void:
	var position := DuelPosition.new()
	for pid in 2:
		for card in ["Swamp", "Swamp", "Swamp", "Swamp", "Hypnotic Specter"]:
			position.add(pid, DuelPosition.TABLE, card)
		if liches.has(pid):
			position.add(pid, DuelPosition.TABLE, "Lich")
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.player_names = ["Marton", "Cromer"]
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config.for_test(position, 4242)
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	g = screen.game
	if paid:
		for pid in liches:
			g.adjust_life(pid, -g.players[pid].life)
	screen._refresh()


func _register(pid: int) -> Button:
	return screen._life_buttons[pid]


func _worn(pid: int) -> Texture2D:
	var box := _register(pid).get_theme_stylebox("normal") as StyleBoxTexture
	return box.texture if box != null else null


# ====================================================== the Lich Register ==

func test_without_a_lich_the_register_is_the_life_register() -> void:
	_lend_picture()
	await _open([])
	for pid in 2:
		assert_false(screen._lich_register_up(pid), "seat %d has no Lich" % pid)
		assert_eq(_register(pid).text, "20", "the life total")
		assert_ne(screen._face_dressed[pid], 2)
		assert_ne(_worn(pid), LichRegister.picture(), "not the Lich picture")


func test_a_lich_in_play_puts_the_lich_picture_and_the_cards_in_play_on_the_register() -> void:
	var picture := _lend_picture()
	await _open([0])
	assert_eq(g.players[0].life, 0, "the Lich took the life total")
	assert_true(screen._lich_register_up(0))
	assert_eq(screen._face_dressed[0], 2)
	assert_eq(_worn(0), picture, "the register wears the Lich picture")
	assert_eq(_register(0).text, "6",
		"four Swamps, the Specter and the Lich itself — not the life total")
	# The other seat keeps its life register.
	assert_false(screen._lich_register_up(1))
	assert_eq(_register(1).text, "20")
	assert_ne(_worn(1), picture)


func test_the_number_follows_the_table_and_does_not_count_tokens() -> void:
	_lend_picture()
	await _open([0])
	assert_eq(_register(0).text, "6")
	# A token is not a card, and the Lich cannot be fed one.
	g.create_token(0, CardRegistry.get_card("Grizzly Bears"))
	screen._refresh()
	assert_eq(_register(0).text, "6", "a token is not counted")
	# A permanent given up is one card fewer.
	g.sacrifice_permanent(g.find_on_battlefield(0, "Swamp"))
	screen._refresh()
	assert_eq(_register(0).text, "5")
	assert_eq(LichRegister.cards_in_play(g, 0), 5)


func test_the_opponents_register_is_a_lich_register_too() -> void:
	var picture := _lend_picture()
	await _open([1])
	assert_true(screen._lich_register_up(1))
	assert_eq(_worn(1), picture)
	assert_eq(_register(1).text, "6")
	assert_false(screen._lich_register_up(0))
	assert_eq(_register(0).text, "20")


func test_both_seats_under_a_lich() -> void:
	var picture := _lend_picture()
	await _open([0, 1])
	for pid in 2:
		assert_eq(_worn(pid), picture, "seat %d" % pid)
		assert_eq(_register(pid).text, "6", "seat %d" % pid)


func test_poison_counters_are_still_shown_on_a_lich_register() -> void:
	_lend_picture()
	await _open([0])
	g.add_poison(0, 3)
	screen._refresh()
	assert_eq(_register(0).text, "6", "still the cards in play")
	assert_true(screen._poison_labels[0].visible)
	assert_eq(screen._poison_labels[0].text, "3/10")
	assert_eq(screen._poison_marks[0].count, 3)


func test_the_register_still_turns_over_to_the_face_and_back() -> void:
	var picture := _lend_picture()
	await _open([0])
	screen._face_flipped[0] = true
	screen._refresh()
	assert_eq(_register(0).text, "", "the face side carries no number")
	assert_eq(screen._face_dressed[0], 1)
	assert_ne(_worn(0), picture, "the face, or the flat panel without a skin")
	screen._face_flipped[0] = false
	screen._refresh()
	assert_eq(screen._face_dressed[0], 2)
	assert_eq(_worn(0), picture)
	assert_eq(_register(0).text, "6")


func test_a_skin_without_the_picture_leaves_the_register_as_it_was() -> void:
	_no_picture()
	await _open([0])
	assert_true(LichRegister.is_liched(g, 0), "the Lich is in play")
	assert_false(screen._lich_register_up(0), "but there is no picture to wear")
	assert_eq(_register(0).text, "0", "the life total, as before")
	assert_ne(screen._face_dressed[0], 2)


func test_a_lich_that_changes_sides_takes_the_register_with_it() -> void:
	var picture := _lend_picture()
	await _open([0], false)   # a Lich whose price was never paid here
	assert_eq(_register(0).text, "6")
	g.change_control(g.find_on_battlefield(0, "Lich"), 1)
	screen._refresh()
	assert_false(g.game_over)
	assert_eq(_register(0).text, "20", "the life register again")
	assert_ne(_worn(0), picture)
	assert_eq(_worn(1), picture, "the taker's register is the Lich register now")
	assert_eq(_register(1).text, "6", "five cards of their own and the Lich they took")
	assert_eq(_register(1).tooltip_text,
		"Cromer's life points (opponent is Lich'd)\nCards in play: 6\nLife: 20")


func test_a_picture_at_twice_the_size_is_laid_out_as_the_1997_one() -> void:
	# The hi-res skin holds the same file at 240x176. The skin's size table
	# knows the picture's 1997 size, so it is drawn in the same place.
	assert_eq(GameSkin.SIZES.get(LichRegister.SKIN_KEY), Vector2i(120, 88))
	_lend_picture()
	await _open([0])
	var box := _register(0).get_theme_stylebox("normal") as StyleBoxTexture
	var at_1x := box.region_rect
	var big := _lend_picture(2)
	assert_eq(GameSkin.scale_of(big), 2)
	assert_eq(big.get_size(), Vector2(120, 88), "drawn at its 1997 size")
	screen._face_dressed[0] = -1
	screen._refresh()
	box = _register(0).get_theme_stylebox("normal") as StyleBoxTexture
	assert_eq(box.texture, big)
	assert_eq(box.region_rect, at_1x, "the same part of the picture is shown")


func test_the_skins_own_picture_is_the_1997_one_when_it_has_it() -> void:
	# Only meaningful with a skin imported since 2026-12-15.
	GameSkin._texture_cache.erase(LichRegister.SKIN_KEY)
	var picture := LichRegister.picture()
	if picture == null:
		pass_test("no skin, or one made before the Lich picture was imported")
		return
	assert_eq(picture.get_size(), Vector2(120, 88), "the register's own size")
	await _open([0])
	assert_eq(_worn(0), picture)
	assert_eq(_register(0).text, "6")


func test_the_dying_total_does_not_count_down_over_a_lich_register() -> void:
	_lend_picture()
	await _open([0])
	# As the game ends: the life fell since the last picture, but the
	# register shows the cards in play, not a total that could fall.
	screen._last_life[0] = 0
	g.players[0].life = -4
	screen._run_death_countdown()
	assert_false(screen._life_countdown.has(0), "no count is started")
	assert_eq(_register(0).text, "6")


# ================================================ the life register's hint ==

func test_the_eight_lines_are_the_1997_table() -> void:
	assert_eq(RegisterCues.LIFE, [
		"%s life points",
		"%s life points and poison counters",
		"Your life points",
		"Your life points and poison counters",
		"%s life points (opponent is Lich'd)",
		"%s life points and poison counters (opponent is Lich'd)",
		"Your life points (you are Lich'd)",
		"Your life points and poison counters (you are Lich'd)",
	] as Array[String])
	assert_eq(RegisterCues.life("", false, false), "Your life points")
	assert_eq(RegisterCues.life("", true, false), "Your life points and poison counters")
	assert_eq(RegisterCues.life("", false, true), "Your life points (you are Lich'd)")
	assert_eq(RegisterCues.life("", true, true), "Your life points and poison counters (you are Lich'd)")
	assert_eq(RegisterCues.life("Cromer's", false, false), "Cromer's life points")
	assert_eq(RegisterCues.life("Cromer's", true, false), "Cromer's life points and poison counters")
	assert_eq(RegisterCues.life("Cromer's", false, true), "Cromer's life points (opponent is Lich'd)")
	assert_eq(RegisterCues.life("Cromer's", true, true),
		"Cromer's life points and poison counters (opponent is Lich'd)")


func test_the_registers_say_whose_life_they_are() -> void:
	await _open([])
	assert_eq(_register(0).tooltip_text, "Your life points")
	assert_eq(_register(1).tooltip_text, "Cromer's life points",
		"the other duelist's name wears its possessive, as on the graveyard")
	g.add_poison(0, 1)
	g.add_poison(1, 2)
	screen._refresh()
	assert_eq(_register(0).tooltip_text, "Your life points and poison counters")
	assert_eq(_register(1).tooltip_text, "Cromer's life points and poison counters")


func test_a_lichd_register_says_so_and_counts_the_cards_in_play() -> void:
	_lend_picture()
	await _open([0, 1])
	assert_eq(_register(0).tooltip_text, "Your life points (you are Lich'd)\nCards in play: 6")
	assert_eq(_register(1).tooltip_text,
		"Cromer's life points (opponent is Lich'd)\nCards in play: 6")
	g.add_poison(0, 1)
	screen._refresh()
	assert_eq(_register(0).tooltip_text,
		"Your life points and poison counters (you are Lich'd)\nCards in play: 6")


func test_the_hint_says_lichd_without_the_picture_too() -> void:
	# The hint is words: it does not wait for the skin.
	_no_picture()
	await _open([0])
	assert_eq(_register(0).text, "0")
	assert_eq(_register(0).tooltip_text, "Your life points (you are Lich'd)\nCards in play: 6")


func test_a_lich_taken_from_another_player_does_not_hide_the_takers_life() -> void:
	# The taker never paid the Lich's price: a life total above 0 that the
	# Lich Register no longer shows, and that counts again if the Lich is
	# bounced. The hint carries it; a Lich'd player at 0 or less has none
	# worth saying.
	_lend_picture()
	await _open([0], false)
	assert_eq(g.players[0].life, 20)
	assert_eq(_register(0).text, "6", "the register shows the cards in play")
	assert_eq(_register(0).tooltip_text,
		"Your life points (you are Lich'd)\nCards in play: 6\nLife: 20")
	g.adjust_life(0, -20)
	screen._refresh()
	assert_eq(_register(0).tooltip_text, "Your life points (you are Lich'd)\nCards in play: 6")


func test_show_cue_cards_off_takes_the_hints_away() -> void:
	await _open([0])
	assert_ne(_register(0).tooltip_text, "")
	assert_ne(screen._pool_cue_at(Vector2(10, 5), 0), "")
	DuelOptions.set_toggle(CUES_KEY, false)
	screen._refresh()
	for pid in 2:
		assert_eq(_register(pid).tooltip_text, "", "seat %d's register" % pid)
		assert_eq(screen._pool_cue_at(Vector2(10, 5), pid), "", "seat %d's pool" % pid)
	DuelOptions.set_toggle(CUES_KEY, true)
	screen._refresh()
	assert_eq(_register(1).tooltip_text, "Cromer's life points")


# ==================================================== the mana pool's hint ==

func test_each_row_of_a_pool_names_its_mana() -> void:
	await _open([])
	var kinds := ["Black", "Blue", "Green", "Red", "White", "Colorless"]
	for row in kinds.size():
		var at := Vector2(40, DuelScreen.POOL_ROW_TOP + DuelScreen.POOL_ROW_STEP * (row + 0.5))
		assert_eq(screen._pool_cue_at(at, 0), "Your mana pool: amount of %s" % kinds[row])
		assert_eq(screen._pool_cue_at(at, 1), "Cromer's mana pool: amount of %s" % kinds[row])
	# Above the first row and below the last it is still that row.
	assert_eq(screen._pool_cue_at(Vector2(40, -3), 0), "Your mana pool: amount of Black")
	assert_eq(screen._pool_cue_at(Vector2(40, 900), 0), "Your mana pool: amount of Colorless")


func test_the_pool_cue_cards_are_the_1997_words() -> void:
	assert_eq(RegisterCues.POOL_YOURS, "Your mana pool: amount of %s")
	assert_eq(RegisterCues.POOL_THEIRS, "%s mana pool: amount of %s")
	assert_eq(RegisterCues.POOL_KINDS, ["Colorless", "Black", "Blue", "Green", "Red",
		"White", "Artifact"] as Array[String])
	assert_eq(RegisterCues.pool("", Mtg.ManaColor.C), "Your mana pool: amount of Colorless")
	assert_eq(RegisterCues.pool("Cromer's", Mtg.ManaColor.W), "Cromer's mana pool: amount of White")


func test_the_pool_panel_shows_the_row_under_the_pointer() -> void:
	await _open([])
	var panel := (screen._mana_labels[0][Mtg.ManaColor.B] as Label).get_parent() as ManaPoolCue
	assert_not_null(panel, "the pool panel answers a hint per row")
	var red := Vector2(40, DuelScreen.POOL_ROW_TOP + DuelScreen.POOL_ROW_STEP * 3.5)
	assert_eq(panel.get_tooltip(red), "Your mana pool: amount of Red")
	# A line set on the panel itself — the pay-by-hand hint — still wins.
	panel.tooltip_text = DuelScreen.POOL_PICK_TOOLTIP
	assert_eq(panel.get_tooltip(red), DuelScreen.POOL_PICK_TOOLTIP)


# ================================================== a private hotseat table ==

func test_a_private_hotseat_table_names_both_seats() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = true
	config.rng_seed = 93801
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	g = screen.game
	screen._refresh()
	# As the graveyard's hint names them there: nobody at the table is "you".
	for pid in 2:
		var whose := config.seat_name(pid) + "'s"
		assert_eq(_register(pid).tooltip_text, "%s life points" % whose)
		assert_eq(screen._pool_cue_at(Vector2(10, 5), pid), "%s mana pool: amount of Black" % whose)
		assert_true(screen._grave_tooltip(pid).begins_with(whose), "the graveyard's own rule")


func test_a_private_hotseat_table_does_not_call_a_named_player_the_opponent() -> void:
	# 1997 has no such table. Both registers are named there, and the one
	# under a Lich may be the reader's own: it says `(Lich'd)`, not
	# `(opponent is Lich'd)`.
	assert_eq(RegisterCues.life("Marton's", false, true, true), "Marton's life points (Lich'd)")
	assert_eq(RegisterCues.life("Marton's", true, true, true),
		"Marton's life points and poison counters (Lich'd)")
	assert_eq(RegisterCues.life("Marton's", false, false, true), "Marton's life points")
	_lend_picture()
	var position := DuelPosition.new()
	for card in ["Swamp", "Swamp", "Lich"]:
		position.add(0, DuelPosition.TABLE, card)
	position.add(1, DuelPosition.TABLE, "Forest")
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	var config := DuelConfig.hotseat_default()
	config.player_names = ["Marton", "Cromer"]
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config.for_test(position, 4242)
	# A test duel is never private (one person built it): this one is.
	screen.config.hotseat_privacy = true
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	g = screen.game
	g.adjust_life(0, -g.players[0].life)
	screen._refresh()
	assert_true(screen.config.private_hotseat())
	assert_eq(_register(0).text, "3", "the Lich Register, as at any table")
	assert_eq(_register(0).tooltip_text,
		"%s's life points (Lich'd)\nCards in play: 3" % screen.config.seat_name(0))
	assert_eq(_register(1).tooltip_text, "%s's life points" % screen.config.seat_name(1))


# ===================================================== the screen's sounds ==

func test_the_screen_plays_the_new_cues_as_the_game_announces_them() -> void:
	await _open([])
	var audio: DuelAudio = screen._audio
	audio.recent.clear()
	g.shuffle_library(0)
	await get_tree().process_frame
	assert_has(audio.recent, "sfx_shuffle")
	g.add_counters(g.find_on_battlefield(0, "Hypnotic Specter"), "+1/+1", 1)
	await get_tree().process_frame
	assert_has(audio.recent, "sfx_counter")
	g.exile_permanent(g.find_on_battlefield(1, "Hypnotic Specter"))
	await get_tree().process_frame
	assert_has(audio.recent, "sfx_exile")
	g.change_control(g.find_on_battlefield(0, "Hypnotic Specter"), 1)
	await get_tree().process_frame
	assert_has(audio.recent, "sfx_control")
