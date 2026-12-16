extends GameTest
## PLAYER NAMES AGAINST THE LOG (robustness campaign 2026-12-16, rengine-4).
##
## a) The text redaction ([method MtgGame._redact_names]) replaced a
##    face-down creature's real name wherever it stood in a line's unmarked
##    text — a seat's name too. A seat called "Craw Wurm" (or "Craw Wurm
##    Fan") with a masked Craw Wurm read to the other seat as `A face-down
##    creature draws a card`, every line of its own made private. A seat's
##    name is left whole now; a name that merely holds part of the hidden
##    name ("Wurm", "a") never shields it.
## b) The log's card-id marks are the characters U+0001–U+0003. A seat name
##    holding them (a hand-edited `battle_name_N`, the Deck Lab's `--names`)
##    swallowed text (`BobGrizzly Bears`), was read as a card's mark and
##    printed an engine error for an id past 64 bits. The engine cleans a
##    seat's name of control characters as the game is set up, Magic Battle
##    cleans its name box and its remembered names, and a malformed mark is
##    never read as one.

const TWIN := "Craw Wurm"
const NAME_KEY := SetupScreen.REMEMBER_PREFIX + "name_0"

var lines: Array = []


func _on_line(msg: String, meta: Dictionary) -> void:
	lines.append([msg, meta.duplicate()])


func _fresh(name0: String, name1: String) -> void:
	g = MtgGame.new()
	var filler: Array = []
	for i in 30: filler.append("Forest")
	g.setup(filler, filler, name0, name1, 20, 20, 424242)
	g.start(0)
	lines = []
	g.log_appended.connect(_on_line)


func _seen_by(seat: int) -> Array:
	var out: Array = []
	for row in lines:
		var meta: Dictionary = row[1]
		if meta.has("private_to") and int(meta["private_to"]) != seat:
			out.append(String(meta["public"]))
		else:
			out.append(String(row[0]))
	return out


func _mask(pid: int, card_name: String) -> CardInstance:
	var inst := give_hand(pid, card_name)
	g.put_from_hand_face_down(inst, pid)
	inst.summoning_sick = false
	return inst


# ------------------------------------------------------------------ a) --

func test_a_seat_named_like_a_masked_creature_keeps_its_name() -> void:
	for seat_name in [TWIN, TWIN + " Fan"]:
		_fresh("Lena", seat_name)
		advance_to_step(Mtg.Step.MAIN1)
		var wurm := _mask(1, TWIN)
		var bears := put_battlefield(0, "Grizzly Bears")
		lines.clear()
		g.log_line("%s draws a card" % g.players[1].player_name)
		g.log_line("%s gains 3 life" % g.players[1].player_name)
		g.log_line("%s blocks %s" % [g.log_name(wurm), g.log_name(bears)])
		var seen := _seen_by(0)
		assert_eq(seen[0], "%s draws a card" % seat_name, seat_name)
		assert_eq(seen[1], "%s gains 3 life" % seat_name, seat_name)
		assert_false((lines[0][1] as Dictionary).has("private_to"), "%s: a seat's own line is nobody's secret" % seat_name)
		assert_eq(seen[2], "A face-down creature blocks Grizzly Bears", "%s: the mask is still hidden" % seat_name)


func test_the_hidden_name_beside_a_namesake_seat_is_still_redacted() -> void:
	_fresh("Lena", TWIN + " Fan")
	advance_to_step(Mtg.Step.MAIN1)
	_mask(1, TWIN)
	lines.clear()
	g.log_line("%s pumps %s" % [g.players[1].player_name, TWIN])   # an unmarked writer
	assert_eq(_seen_by(0)[0], "%s pumps a face-down creature" % (TWIN + " Fan"))
	assert_eq(int((lines[0][1] as Dictionary).get("private_to", -1)), 1)


func test_a_seat_name_holding_part_of_the_hidden_name_never_shields_it() -> void:
	for seat_name in ["Wurm", "a", "Craw"]:
		_fresh(seat_name, "P1")
		advance_to_step(Mtg.Step.MAIN1)
		_mask(1, TWIN)
		lines.clear()
		g.log_line("%s looks at %s" % [seat_name, TWIN])   # an unmarked writer
		var seen := _seen_by(0)
		assert_false(String(seen[0]).contains(TWIN), "%s: the hidden name is redacted: %s" % [seat_name, seen[0]])


# ------------------------------------------------------------------ b) --

func test_control_characters_are_cleaned_from_a_seat_name() -> void:
	_fresh("Bob\u0001", "Ann\u0002\u0003\n")
	assert_eq(g.players[0].player_name, "Bob")
	assert_eq(g.players[1].player_name, "Ann")
	advance_to_step(Mtg.Step.MAIN1)
	var bears := put_battlefield(0, "Grizzly Bears")
	var ogre := put_battlefield(1, "Gray Ogre")
	lines.clear()
	g.log_line("%s attacks with: %s" % [g.players[0].player_name, g.log_name(bears)])
	g.log_line("%s blocks %s" % [g.log_name(ogre), g.log_name(bears)])
	assert_eq(lines[0][0], "Bob attacks with: Grizzly Bears")
	assert_eq(lines[1][0], "Gray Ogre blocks Grizzly Bears")


func test_a_name_like_a_mark_is_no_mark() -> void:
	_fresh("P\u00019999999999999999999999\u0003", "Ann")
	advance_to_step(Mtg.Step.MAIN1)
	lines.clear()
	g.log_line("%s draws a card" % g.players[0].player_name)
	assert_eq(lines[0][0], "P9999999999999999999999 draws a card")
	assert_false((lines[0][1] as Dictionary).has("private_to"))


## A malformed mark that reaches the log some other way is read as text:
## no engine error for an id past 64 bits, no text swallowed, no stray mark
## character left in the line.
func test_a_malformed_mark_is_read_as_text() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var words: Dictionary = g._log_words("P\u00019999999999999999999999\u0003 draws a card")
	assert_eq(String(words["full"]), "P9999999999999999999999 draws a card")
	words = g._log_words("Bob\u0001 attacks with: %s" % g.log_name(bears))
	assert_eq(String(words["full"]), "Bob attacks with: Grizzly Bears")
	words = g._log_words("\u0001x\u0003 and %s" % g.log_name(bears))
	assert_eq(String(words["full"]), "x and Grizzly Bears")


# ------------------------------------------------------- Magic Battle --

func test_magic_battle_cleans_its_remembered_name() -> void:
	var had := Settings.has_value(NAME_KEY)
	var was: Variant = Settings.get_value(NAME_KEY, null)
	Settings.set_value(NAME_KEY, "  Le\u0001na\u0003  ")
	assert_eq(SetupScreen.your_name(), "Lena", "the Gauntlet's seat name")
	if had:
		Settings.set_value(NAME_KEY, was)
	else:
		Settings.clear_value(NAME_KEY)
