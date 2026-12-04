extends GameTest
## THE MPN 0.2 WRITER (the MPN bug pass, 2026-12-04). What a record written
## now says that an 0.1 record said wrongly, or did not say:
##
##   a  `leave` and `die` name the handle the card had in play — also when
##      it went to a graveyard or exile and has a new handle there (W2).
##   b  a stack item's `x` only for an item that announces an X, `mode`
##      only for a modal one; absent is unreported, not 0.
##   c  a hand made public is listed in a public order, never in the order
##      its cards arrived (W1).
##   d  a library's shown top card is a new object after any shuffle (W3).
##   e  a sub-battle (Shahrazad) is told in the main game's record by two
##      comments; the sub-battle itself is not recorded (W4).
##   f  `Player.P1`/`Player.P2` are the players' names, not a private
##      hotseat's seat labels (W5).
##   g  the opening rules played: mulligan, starting life, ante (W6).
##
## Every record written here must parse, and as the writer's own version.

const DECK := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
	"Forest", "Forest", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
	"Grizzly Bears", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
	"Grizzly Bears", "Forest", "Forest", "Forest", "Forest"]

var recorder: MpnRecorder
var trace: Array = []


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super.before_each()
	trace = []


func after_each() -> void:
	if recorder != null: recorder.detach()
	recorder = null
	Subgame.drop(g)


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _watch(game: MtgGame = null, seat_names: Array = []) -> void:
	recorder = MpnRecorder.new(g if game == null else game)
	recorder.seat_names = seat_names
	recorder.recorded.connect(func(kind: String, data: Dictionary) -> void: trace.append({"kind": kind, "data": data}))
	recorder.observe()


func _text(game: MtgGame = null) -> String:
	var text := MpnCodec.header_text(MpnArchive.metadata(g if game == null else game, "test", "public-match", 1))
	for i in trace.size(): text += MpnCodec.record_text(i + 1, trace[i].kind, trace[i].data)
	return text


## The record so far parses, as the writer's own version.
func _parses(game: MtgGame = null) -> Dictionary:
	var parsed := MpnCodec.parse(_text(game))
	assert_eq(String(parsed.error), "", "the record reads")
	assert_eq(String(parsed.headers.get("Notation", "")), MpnCodec.VERSION, "written as the writer's version")
	assert_eq(String(parsed.get("version", MpnCodec.VERSION)), MpnCodec.VERSION, "and read as it")
	return parsed


func _events(kind: String) -> Array:
	return trace.filter(func(row: Dictionary) -> bool: return row.kind == kind)


## The stack row of the top item, as the recorder writes it now.
func _top_row() -> Dictionary:
	var stack: Array = recorder.snapshot().stack
	assert_eq(stack.size(), 1, "control: one item on the stack")
	return stack[0] if not stack.is_empty() else {}


# ------------------------------------------------------- a: leave and die ----

func test_a_bolted_bear_leaves_and_dies_by_its_handle_in_play() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var bear := put_battlefield(1, "Grizzly Bears")
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	_watch()
	var in_play := recorder._ref(bear)
	assert_ne(in_play, "", "control: a handle in play")
	assert_ok(g.cast_spell(0, bolt, [TargetRef.card(bear)]))
	resolve_stack()
	assert_eq(bear.zone, Mtg.Zone.GRAVEYARD, "control: the Bears died")
	var in_graveyard := recorder._ref(bear)
	assert_ne(in_graveyard, in_play, "a new object in the graveyard (public to public)")
	assert_eq(_events("leave").size(), 1)
	assert_eq(_events("die").size(), 1)
	assert_eq(String(_events("leave")[0].data.get("object", "")), in_play, "leave: the handle in play")
	assert_eq(String(_events("die")[0].data.get("object", "")), in_play, "die: the handle in play")
	var parsed := _parses()
	var removed := false
	for record in parsed.records:
		if record.kind == "state" and in_play in record.data.get("removed", []): removed = true
	assert_true(removed, "the handle in play was retired by a state")


func test_a_creature_exiled_from_play_leaves_by_its_handle_in_play() -> void:
	var bear := put_battlefield(1, "Grizzly Bears")
	_watch()
	var in_play := recorder._ref(bear)
	g.exile_permanent(bear)
	recorder.observe()
	assert_eq(bear.zone, Mtg.Zone.EXILE, "control: exiled")
	assert_ne(recorder._ref(bear), in_play, "a new object in exile")
	assert_eq(String(_events("leave")[0].data.get("object", "")), in_play)
	assert_eq(_events("die").size(), 0, "exile is no death")
	_parses()


func test_a_token_still_dies_by_its_handle_in_play() -> void:
	var token: CardInstance = g.create_token(0, CardRegistry.get_card("Grizzly Bears"))[0]
	_watch()
	var in_play := recorder._ref(token)
	assert_ne(in_play, "", "control: the token has a handle in play")
	g.sacrifice_permanent(token)
	recorder.observe()
	assert_eq(recorder._ref(token), "", "a token that ceased has no handle")
	assert_eq(String(_events("leave")[0].data.get("object", "")), in_play)
	assert_eq(String(_events("die")[0].data.get("object", "")), in_play)
	_parses()


func test_a_card_bounced_to_a_public_hand_leaves_by_its_handle_in_play() -> void:
	put_battlefield(1, "Revelation")   # "Players play with their hands revealed."
	var bear := put_battlefield(0, "Grizzly Bears")
	assert_true(g.players[0].hand_revealed, "control: hands are public")
	_watch()
	var in_play := recorder._ref(bear)
	g.return_to_hand(bear)
	recorder.observe()
	assert_ne(recorder._ref(bear), "", "control: shown in the public hand")
	assert_ne(recorder._ref(bear), in_play)
	assert_eq(String(_events("leave")[0].data.get("object", "")), in_play)
	_parses()


# --------------------------------------------------------- b: X and mode ----

func test_a_plain_spell_reports_no_x_and_no_mode() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	_watch()
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	var row := _top_row()
	assert_false(row.has("x"), "Lightning Bolt announces no X")
	assert_false(row.has("mode"), "nor a mode")
	_parses()


func test_an_x_spell_reports_its_x_and_no_mode() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var fireball := give_hand(0, "Fireball")
	add_mana(0, Mtg.ManaColor.R, 4)
	_watch()
	assert_ok(g.cast_spell(0, fireball, [TargetRef.player(1)], 3))
	var row := _top_row()
	assert_eq(int(row.get("x", -1)), 3, "Fireball's announced X")
	assert_false(row.has("mode"), "no mode")
	_parses()


func test_an_x_of_zero_is_reported_as_zero() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var fireball := give_hand(0, "Fireball")
	add_mana(0, Mtg.ManaColor.R)
	_watch()
	assert_ok(g.cast_spell(0, fireball, [TargetRef.player(1)], 0))
	assert_eq(int(_top_row().get("x", -1)), 0, "X = 0 is announced, not absent")
	_parses()


func test_a_modal_spell_reports_its_mode_and_no_x() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var salve := give_hand(0, "Healing Salve")
	add_mana(0, Mtg.ManaColor.W)
	_watch()
	assert_ok(g.cast_spell(0, salve, [TargetRef.player(0)], 0, 0))
	var row := _top_row()
	assert_eq(int(row.get("mode", -1)), 0, "Healing Salve's mode")
	assert_false(row.has("x"), "no X")
	_parses()


func test_an_x_ability_reports_its_x_and_a_plain_one_none() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var data := CardData.new("Test X Rod", "{1}", Mtg.CardType.ARTIFACT)
	data.activated(ActivatedAbility.new("{X}", false, [DamageEffect.new(0).x_damage().target_player()],
		"{X}: This deals X damage to target player."))
	var rod := put_synthetic(0, data)
	var sorcerer := put_battlefield(0, "Prodigal Sorcerer")
	add_mana(0, Mtg.ManaColor.R, 2)
	_watch()
	assert_ok(g.activate_ability(0, rod, 0, [TargetRef.player(1)], 2))
	var row := _top_row()
	assert_eq(int(row.get("x", -1)), 2, "the ability's announced X")
	assert_false(row.has("mode"))
	resolve_stack()
	assert_ok(g.activate_ability(0, sorcerer, 0, [TargetRef.player(1)]))
	assert_false(_top_row().has("x"), "a {T} ability announces no X")
	_parses()


func test_payment_rows_are_no_modes() -> void:
	var salve := CardRegistry.get_card("Healing Salve")
	assert_true(MpnRecorder.chooses_a_mode(salve), "Choose one —")
	assert_false(MpnRecorder.chooses_a_mode(CardRegistry.get_card("Lightning Bolt")))
	var paid := CardData.new("Test Pitch", "{1}{R}", Mtg.CardType.INSTANT)
	paid.spell(DamageEffect.new(1).target_player())
	paid.with_alternative_cost("Pay 1 life", {"mana": "", "life": 1})
	assert_true(paid.is_modal(), "control: the engine keeps payment rows as rows")
	assert_false(MpnRecorder.chooses_a_mode(paid), "but a spell of payment rows only is not modal")


# ----------------------------------------------------- c: a public hand ----

## The public trace of a revealed hand of three cards that arrived in
## [param order].
func _revealed_hand_trace(order: Array) -> String:
	trace = []
	g = MtgGame.new()
	var filler: Array = []
	for i in 30: filler.append("Forest")
	g.setup(filler, filler, "P0", "P1", 20, 20, 424242)
	g.start(0)
	for card_name in order: give_hand(1, card_name)
	_watch()
	g.players[1].hand_revealed = true
	recorder.observe()
	var parsed := _parses()
	recorder.detach()
	recorder = null
	return JSON.stringify(parsed.records)


func test_a_revealed_hand_is_in_name_order_whatever_the_draw_order() -> void:
	var one := _revealed_hand_trace(["Lightning Bolt", "Grizzly Bears", "Craw Wurm"])
	var two := _revealed_hand_trace(["Craw Wurm", "Lightning Bolt", "Grizzly Bears"])
	assert_eq(one, two, "the same public record, whatever order the cards came in")
	var names: Array = []
	var handles: Array = []
	for card in _revealed_rows(one):
		names.append(card.name)
		handles.append(int(String(card.id).substr(1)))
	assert_eq(names, ["Craw Wurm", "Grizzly Bears", "Lightning Bolt"], "listed by name")
	var sorted := handles.duplicate()
	sorted.sort()
	assert_eq(handles, sorted, "and numbered by name")


func _revealed_rows(records_json: String) -> Array:
	var rows: Array = []
	for record in JSON.parse_string(records_json):
		if record.kind != "state": continue
		for card in record.data.get("objects", []):
			if card.zone == "hand": rows.append(card)
	return rows


# --------------------------------------------- d: a shown library top card ----

func test_a_shown_top_card_is_a_new_object_after_a_shuffle() -> void:
	var library := g.players[0].library
	var top: CardInstance = library.back()
	library.clear()
	library.append(top)   # a library of one: the shuffle leaves it on top
	put_battlefield(0, "Field of Dreams")   # "Players play with the top card of their libraries revealed."
	assert_true(g.players[0].top_card_revealed, "control: the top card is public")
	_watch()
	var before := recorder._ref(top)
	assert_ne(before, "", "control: the shown top card is public")
	recorder.observe()
	assert_eq(recorder._ref(top), before, "unchanged while nothing moves")
	g.shuffle_library(0)
	recorder.observe()
	assert_eq(g.players[0].library.back(), top, "control: the same card is on top")
	assert_ne(recorder._ref(top), "")
	assert_ne(recorder._ref(top), before, "a hidden shuffle gives it a new handle")
	_parses()


# ------------------------------------------------------ e: a sub-battle ----

func _sub_battle_duel(deck0: Array, deck1: Array) -> void:
	g = MtgGame.new()
	g.setup(deck0, deck1, "Ann", "Bob", 20, 20, 77)
	g.start(0)


func _comments() -> Array:
	var texts: Array = []
	for row in _events("comment"): texts.append(String(row.data.text))
	return texts


func test_a_hosted_sub_battle_is_told_in_the_main_record() -> void:
	_sub_battle_duel(DECK, DECK)
	Subgame.host(g)
	_watch(null, ["Ann", "Bob"])
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	var sub := Subgame.holding(g)
	assert_not_null(sub, "control: held on the sub-battle")
	assert_eq(_comments(), ["A sub-battle begins, played with both libraries as decks; the main game waits."])
	# The state that shows both libraries empty follows the comment.
	var said := -1
	var emptied := -1
	for i in trace.size():
		if trace[i].kind == "comment" and said < 0: said = i
		if trace[i].kind == "state" and trace[i].data.has("players") and emptied < 0 \
				and int(trace[i].data.players[0].library) == 0:
			emptied = i
	assert_true(said >= 0 and emptied > said, "the comment comes first (%d, %d)" % [said, emptied])
	var before := trace.size()
	sub.start_play()
	sub.child.concede(1)
	assert_eq(trace.size(), before, "nothing of the sub-battle itself is recorded")
	assert_ok(g.answer_choice(0))
	assert_eq(g.players[1].life, 10, "control: Bob lost half")
	assert_eq(_comments().size(), 2)
	assert_eq(_comments()[1],
		"The sub-battle is over: Ann won. Bob loses half their life, rounded up; the main game resumes.")
	assert_false(_text().contains("Shahrazad magical"), "no log line crosses")
	_parses()


func test_a_played_out_sub_battle_is_told_too() -> void:
	# Two computer seats: the sub-battle is played inside the resolution.
	# Neither library holds seven cards, so it is a draw.
	_sub_battle_duel(["Forest", "Forest", "Forest"], ["Forest", "Forest"])
	_watch()
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	resolve_stack()
	assert_eq([g.players[0].life, g.players[1].life], [10, 10], "control: a drawn sub-battle")
	assert_eq(_comments(), ["A sub-battle begins, played with both libraries as decks; the main game waits.",
		"The sub-battle is over: a draw. Both players lose half their life, rounded up; the main game resumes."])
	_parses()


func test_another_games_sub_battle_is_not_told() -> void:
	_watch()
	_sub_battle_duel(DECK, ["Forest", "Forest", "Forest", "Forest"])
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	resolve_stack()
	assert_eq(_comments(), [], "the recorder watches its own game only")


# ------------------------------------------------------------ f, g: headers --

func test_a_private_hotseat_record_names_the_players() -> void:
	var config := DuelConfig.new()
	config.decks = [DECK.duplicate(), DECK.duplicate()]
	config.player_names = ["Alice", "Bob"]
	config.hotseat_privacy = true
	assert_true(config.private_hotseat(), "control: two people at one screen")
	var game := MtgGame.new()
	DuelOpening.prepare(game, config, 5)
	assert_eq(game.players[0].player_name, "Alice (below)", "control: the game's seat label")
	var headers := MpnArchive.metadata(game, "local", "", 1, config.player_names)
	assert_eq(headers["Player.P1"], "Alice")
	assert_eq(headers["Player.P2"], "Bob")
	var fallback := MpnArchive.metadata(game, "local", "", 1, ["", " "])
	assert_eq(fallback["Player.P1"], "Alice (below)", "an empty name falls back to the game's")
	assert_eq(fallback["Player.P2"], "Bob (above)")


func test_the_headers_say_the_opening_rules() -> void:
	var game := MtgGame.new()
	game.setup(DECK, DECK, "Ann", "Bob", 20, 12, 5)
	game.mulligan_rule = MtgGame.MULLIGAN_1997
	game.stake_ante(0)
	game.stake_ante(1)
	var headers := MpnArchive.metadata(game, "local")
	assert_eq(headers["X.ShandalarGodot.Mulligan"], "1997")
	assert_eq(headers["X.ShandalarGodot.StartingLife"], [20, 12])
	assert_eq(headers["X.ShandalarGodot.Ante"], true)
	var plain := MtgGame.new()
	plain.setup(DECK, DECK, "Ann", "Bob", 20, 20, 5)
	headers = MpnArchive.metadata(plain, "local")
	assert_eq(headers["X.ShandalarGodot.Mulligan"], "paris")
	assert_eq(headers["X.ShandalarGodot.Ante"], false)
	# The record reads, and keeps the producer's own headers as data.
	var text := MpnCodec.header_text(headers)
	var archive_trace: Array = []
	var watcher := MpnRecorder.new(plain)
	watcher.recorded.connect(func(kind: String, data: Dictionary) -> void: archive_trace.append([kind, data]))
	watcher.observe()
	watcher.detach()
	for i in archive_trace.size(): text += MpnCodec.record_text(i + 1, archive_trace[i][0], archive_trace[i][1])
	var parsed := MpnCodec.parse(text)
	assert_eq(String(parsed.error), "")
	assert_eq(Array(parsed.headers["X.ShandalarGodot.StartingLife"]).map(func(v: Variant) -> int: return int(v)), [20, 20])
	assert_eq(parsed.headers["Notation"], MpnCodec.VERSION)


func test_starting_life_is_not_guessed_once_the_game_has_begun() -> void:
	assert_true(g.turn_number > 0, "control: the test game has begun")
	assert_false(MpnArchive.metadata(g, "local").has("X.ShandalarGodot.StartingLife"))


func test_an_archive_writes_the_players_names_into_the_sub_battle_comment() -> void:
	var folder := ProjectSettings.globalize_path("user://mpn-02-writer-" + MpnArchive.new_id())
	var archive := MpnArchive.new()
	assert_true(archive.start(g, MpnArchive.metadata(g, "test", "", 1, ["Alice", "Bob"]), folder), archive.error)
	assert_eq(archive.recorder.seat_names, ["Alice", "Bob"], "the recorder knows the header names")
	archive.close()
	var parsed := MpnArchive.read(archive.path)
	assert_eq(String(parsed.error), "")
	assert_eq(parsed.headers["Player.P1"], "Alice")
	for at in MpnArchive.files(folder): DirAccess.remove_absolute(at)
	DirAccess.remove_absolute(folder)


# ------------------------------------- the kept rows (performance pass) --

## THE KEPT ROW IS NEVER STALE (the recorder's performance pass,
## 2026-12-04): an unchanged card's row is the row built before, so every
## field [method MpnRecorder._card] reads must be in its key. Each change
## below is made by hand, and the row the recorder uses must then be the
## one a fresh build gives — and the next state patch must carry it.
func test_a_kept_row_changes_with_every_field_it_shows() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var aura := put_battlefield(0, "Holy Strength")
	var other := put_battlefield(1, "Grizzly Bears")
	var elves := put_battlefield(1, "Llanowar Elves")
	_watch()
	var changes := {
		"tapped": func() -> void: bear.tapped = true,
		"damage": func() -> void: bear.damage = 1,
		"counters": func() -> void: bear.counters["+1/+1"] = 1,
		"counters again": func() -> void: bear.counters["+1/+1"] = 2,
		"controller": func() -> void: bear.controller_id = 1,
		"power": func() -> void: bear.cur_power = 7,
		"toughness": func() -> void: bear.cur_toughness = 8,
		"types": func() -> void: bear.cur_types |= Mtg.CardType.ARTIFACT,
		"subtypes": func() -> void: bear.cur_subtypes.append("Elf"),
		"keywords": func() -> void: bear.cur_keywords.append(Mtg.Keyword.FLYING),
		"token": func() -> void: bear.is_token = true,
		"printing": func() -> void: bear.set_meta(&"card_printing", "alpha"),
		"definition": func() -> void: bear.data = elves.data,
		"attached": func() -> void: aura.attached_to = other.id,
		"face down": func() -> void: bear.face_down = true,
	}
	for what: String in changes:
		var before := trace.size()
		(changes[what] as Callable).call()
		recorder.observe()
		for card in [bear, aura]:
			assert_eq(recorder._row_of(card), recorder._card(card), "%s: the kept row is the fresh one" % what)
		var patched := false
		for i in range(before, trace.size()):
			if trace[i].kind == "state" and trace[i].data.has("objects"):
				patched = true
		assert_true(patched, "%s: a state patch tells it" % what)
