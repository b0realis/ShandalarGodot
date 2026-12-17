class_name MpnMoveList
extends RefCounted
## [QoL] AN MPN RECORD AS A MOVE LIST a person reads (the owner, 2026-10-24:
## "try to make it human readable and lapidary!"): the game told turn by
## turn, under each turn its player, under each phase one action a line —
## untap, upkeep, draw, main 1, combat, main 2, end — a phase where nothing
## happened left out, and every symbol it uses explained at its start ("The
## file should explain all used symbols at the beginning"). The record stays
## an MPN record (0.1 and 0.2 read alike); this is a READING of it, as
## chess's move list is of a game, made from the record's public events and
## states alone: no rules, no commands run, nothing the record does not say.
##
## `docs/mpn-move-list.md` defines it exactly, for any implementation to
## render a record to the same text byte for byte; the notation is
## [constant LEGEND]. Every value of a record is read defensively: the codec
## validates the state, not every event's payload, so a field of the wrong
## type reads as missing, never as an error. Its time and its text grow with
## the record, never faster (the MPN bug pass, 2026-12-04: a name multiplied
## through handles, and four quadratic paths). A combat's damage is told on
## the combat's own lines (finding mpn-9, the owner, 2026-12-17: "a death is
## marked on the line that names the dead card, first strike gets its own
## line, and an unblocked attacker's damage is told on its attack line"): the
## attack line the life its attackers left, each block line who died in that
## fight, a first-strike death told apart.

const ARROW := "→"
const ATTACK := "⚔"
## The phase each recorded step belongs to.
const PHASES := {"untap": "untap", "upkeep": "upkeep", "draw": "draw", "main1": "main 1",
	"combat_begin": "combat", "declare_attackers": "combat", "declare_blockers": "combat",
	"first_strike_damage": "combat", "combat_damage": "combat", "combat_end": "combat",
	"main2": "main 2", "end": "end", "cleanup": "end"}
## Where a card that left play went, by the zone the record shows it in.
const MARKS := {"graveyard": "†", "exile": "✕", "hand": "↩", "library": "↧"}
## A card gone out of sight: to a hand or a library unrevealed, or a token
## that ceased to exist; and the mark of any zone [constant MARKS] lacks.
const HIDDEN := "⇥"
const RESULTS := {"1-0": "1-0", "0-1": "0-1", "1/2-1/2": "½-½"}
## The steps in which combat damage is dealt (mpn-9): a death there of a card
## a fighter damaged is told on its combat line, and an attacker's damage to
## a player on its attack line.
const DAMAGE_STEPS := {"first_strike_damage": true, "combat_damage": true}
const FIRST_STRIKE_STEP := "first_strike_damage"
## The words before a mark of a card that died in the first-strike damage
## step ("first strike † Benalish Hero"): plain words, as "regenerates".
const FIRST_STRIKE := "first strike"
## EVERY SYMBOL THE MOVE LIST USES, explained where it begins, in the order
## a reader meets them.
const LEGEND: Array = [
	["Plains", "a land played"],
	["Savannah Lions", "a spell cast (it resolved unless told otherwise)"],
	["→", "its targets; after damage, the life the player has left (→ B 12)"],
	["uses", "an activated ability (uses Prodigal Sorcerer → B)"],
	["X=5", "the X a spell was cast with"],
	["⚔", "attacks; \"Wall blocks Knight\" a block"],
	["Egg deals 2", "damage from a permanent or a trigger, not a spell"],
	["†", "died, or went to its owner's graveyard"],
	["✕", "exiled (removed from the game)"],
	["↩", "returned to its owner's hand"],
	["↧", "put into a library"],
	["⇥", "left play out of sight (to a hand or a library), or a token gone"],
	["+Serra Angel", "put into play without being cast or played"],
	["W +4 → 24", "a life change no damage tells (a gain, a loss)"],
	["burns 1 → W 19", "mana burn: life lost for mana left unused"],
	["#", "the life that ended the game, as chess's mate"],
	["×2", "two of one name (⚔ Goblin ×2), or the same line twice in a row"],
	["[B]", "an action by the player whose turn it is not"],
	["{…}", "a comment written in the record"],
	["—", "a turn in which nothing public happened"],
]
## The last line of the symbols' block.
const NOT_TOLD := "Taps, untaps, mana and each turn's first draw are not told."
## THE LONGEST NAME WRITTEN and the most entries of one list (the MPN bug
## pass, 2026-12-04, R1): a name of 8,192 characters named by 4,096 handles
## in one attack made gigabytes of text. A longer name keeps its first 63
## characters and "…"; a longer list its first 32 entries and "… +N", the
## names left out. Real names and lists are far below both.
const NAME_LIMIT := 64
const LIST_LIMIT := 32
## THE LONGEST MOVE LIST told (the MPN bug pass, 2026-12-04): a record of a
## hundred thousand short events, each naming one stack entry of 4,096
## targets, still wrote hundreds of megabytes within the two limits above.
## Past this many characters of action lines the move list stops, and its
## last line says so. A real game's move list is a small part of it.
const TEXT_LIMIT := 4000000
const STOPPED := "… the move list stops here: it is longer than 4,000,000 characters."
## The bounds of a number read from an event or a state (R9): 1e300 went
## through int() out of range.
const NUMBER_LIMIT := 1000000
## The largest whole number a text writes as digits: fifteen of them, which
## every JSON reader (Godot's too) parses exactly.
const DIGITS_LIMIT := 999999999999999.0

## Characters that break a line or are invisible controls: C0, DEL and C1,
## and U+2028/U+2029, which Godot's text server breaks a line at as it does
## at U+0085 (R5: a comment could forge a "Turn 9" line). They become spaces.
static var _breaks := RegEx.create_from_string("[\\x{0}-\\x{1f}\\x{7f}-\\x{9f}\\x{2028}\\x{2029}]")
## The bidirectional embeddings, overrides and isolates, which can reorder
## the text after them on screen (R5). They are dropped.
static var _directions := RegEx.create_from_string("[\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}]")


## The move list of [param document] ([method MpnCodec.parse]'s result) as
## text: the tags, the symbols, each turn under its player with the phase in
## a column of its own (for a monospace reader), then the result.
static func text(document: Dictionary) -> String:
	var read := read_game(document)
	var out: PackedStringArray = []
	for tag_line in read["tags"]:
		out.append('[%s "%s"]' % [tag_line[0], String(tag_line[1]).replace("\\", "\\\\").replace("\"", "\\\"")])
	out.append("")
	out.append("Symbols")
	for entry in LEGEND:
		out.append("  %s%s" % [String(entry[0]).rpad(16), entry[1]])
	out.append("  " + NOT_TOLD)
	out.append("")
	for turn in read["turns"]:
		out.append(String(turn["heading"]))
		if (turn["lines"] as Array).is_empty():
			out.append("  —")
		for line in turn["lines"]:
			# At least one space after the phase (R8): a step the reader
			# does not know, of 9 characters or more, glued to the action.
			out.append("  %s%s" % [(String(line[0]) + " ").rpad(9), line[1]])
	out.append("")
	out.append(String(read["result"]))
	return "\n".join(out) + "\n"


## The move list of [param document] as data, for a screen to lay out:
## `{tags: [[tag, value]], turns: [{heading, label, player, lines: [[phase,
## words]]}], result}` — `label` "Turn 3" (or "Before"), a phase named on
## its first line only ("" after). The symbols are [constant LEGEND].
static func read_game(document: Dictionary) -> Dictionary:
	return _Reading.new(document).read()


## The players' tags: the first letter of each name, upper-cased, when both
## names have one and they differ; else P1 and P2.
static func tags_of(headers: Dictionary) -> Array[String]:
	var first: Array[String] = []
	for key in ["Player.P1", "Player.P2"]:
		first.append(_first_letter(name_of(headers.get(key, ""))))
	if first[0] == "" or first[1] == "" or first[0] == first[1]:
		return ["P1", "P2"] as Array[String]
	return first


static func _first_letter(name_text: String) -> String:
	for i in name_text.length():
		var c := name_text.substr(i, 1)
		if c.to_upper() != c.to_lower():
			return c.to_upper()
	return ""


## [param value] as one line of text: a string as it is, a whole number as
## its digits, anything else ""; a line break or control character a space,
## a direction control dropped (R5), then spaces trimmed from both ends.
static func clean(value: Variant) -> String:
	var said := ""
	if value is String or value is StringName:
		said = String(value)
	elif value is int and absi(value) <= int(DIGITS_LIMIT):
		said = str(value)
	elif value is float and is_finite(value) and value == floorf(value) and absf(value) <= DIGITS_LIMIT:
		# A whole number as its digits: str(5.0) is "5.0" (D11).
		said = str(int(value))
	if said == "":
		return ""
	return _directions.sub(_breaks.sub(said, " ", true), "", true).strip_edges()


## [param value] as a name: cleaned, then clipped to [constant NAME_LIMIT].
static func name_of(value: Variant) -> String:
	return clip(clean(value))


## [param said] cut to [constant NAME_LIMIT] characters: its first 63, "…".
static func clip(said: String) -> String:
	return said if said.length() <= NAME_LIMIT else said.left(NAME_LIMIT - 1) + "…"


## "A, A, B" as "A ×2, B", the order kept.
static func counted(names: Array) -> String:
	var runs: Array = []
	for name_text in names:
		if not runs.is_empty() and runs[-1][0] == name_text:
			runs[-1][1] += 1
		else:
			runs.append([name_text, 1])
	return runs_text(runs)


## Runs of equal names (`[name, count]`) as "A ×2, B": the first
## [constant LIST_LIMIT] of them, then "… +N" for the N names left out.
static func runs_text(runs: Array) -> String:
	var out: PackedStringArray = []
	var left_out := 0
	for i in runs.size():
		if i < LIST_LIMIT:
			out.append(String(runs[i][0]) if int(runs[i][1]) == 1 else "%s ×%d" % [runs[i][0], runs[i][1]])
		else:
			left_out += int(runs[i][1])
	if left_out > 0:
		out.append("… +%d" % left_out)
	return ", ".join(out)


## [param value] as a whole number within [param low]..[param high]: a
## number clamped first, then its fraction dropped (R9); anything else
## [param otherwise].
static func _number(value: Variant, otherwise: int, low: int, high: int) -> int:
	if value is int:
		return clampi(value, low, high)
	if value is float and is_finite(value):
		return int(clampf(value, low, high))
	return otherwise


static func _is_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


static func _id(value: Variant) -> String:
	return String(value) if value is String else ""


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _list(value: Variant) -> Array:
	return value if value is Array else []


## One action told: its words, whose it is when not the turn's player's, the
## phase, the handles it names, the lives it left, what left play of it.
class _Action:
	var words := ""
	var actor := ""
	var phase := ""
	var index := 0
	var ids: Array = []
	var lives: Array = []       # [tag, life, lethal]
	var gone: Array = []        # [name, mark, first strike]; a ⇥ a death replaced has mark ""
	## The names it marks †, by "1"/"0" (first strike or not) + name, and
	## each name's ⇥ entries with the first a death has not replaced (R3: a
	## list scanned twice for each death).
	var _dead := {}
	var _hidden := {}           # name -> [[indices into gone], next]
	## A block: its attacker, then its blockers as runs of one name, kept in
	## place and written once (R3: each joining block counted them all).
	var blocked_id := ""
	var blocked_name := ""
	var blockers: Array = []    # [name, count]
	var blocker_count := 0
	## A life change of its own line: the tag, its life after.
	var own_tag := ""
	var own_life := 0
	var own_lethal := false
	## A land seen entering play, told as "+Forest" unless played.
	var land_entering := false
	## A COMBAT LINE (mpn-9): an attack or a block, and the handles it names
	## as fighters — an attack its attackers, a block its blockers and the
	## attacker.
	var combat := false
	var fighters := {}
	## A comment or a regeneration: in the combat phase neither takes a card
	## leaving play that the line before it would have.
	var takes_no_marks := false

	func add_gone(name_text: String, mark: String, first := false) -> void:
		if mark == MpnMoveList.HIDDEN:
			if not _hidden.has(name_text):
				_hidden[name_text] = [[], 0]
			(_hidden[name_text][0] as Array).append(gone.size())
		elif mark == "†":
			_dead[("1" if first else "0") + name_text] = true
		gone.append([name_text, mark, first])

	## A death replaces the first ⇥ of its name still written.
	func replace_hidden(name_text: String) -> void:
		var at: Array = _hidden.get(name_text, [])
		if at.is_empty() or int(at[1]) >= (at[0] as Array).size():
			return
		gone[at[0][at[1]]][1] = ""
		at[1] += 1

	func marks_dead(name_text: String, first := false) -> bool:
		return _dead.has(("1" if first else "0") + name_text)

	func add_blocker(name_text: String) -> void:
		if not blockers.is_empty() and blockers[-1][0] == name_text:
			blockers[-1][1] += 1
		else:
			blockers.append([name_text, 1])
		blocker_count += 1

	## The words, then what left play of it ("Bolt → Knight †"; the others
	## after "; ", a first-strike group as "first strike † Hero", never glued
	## to the words), then the lives it left ("→ B 12").
	func render() -> String:
		var told := words
		if blocker_count > 1:
			told = "%s block %s" % [MpnMoveList.runs_text(blockers), blocked_name]
		if lives.size() == 1 and gone.is_empty():
			var aimed := " %s %s" % [MpnMoveList.ARROW, lives[0][0]]
			# A spell aimed at the player it hurt: "Bolt → G 17", not
			# "Bolt → G → G 17".
			if told.ends_with(aimed):
				told = told.left(told.length() - aimed.length())
		var by_mark := {}
		var order: Array = []
		for entry in gone:
			if entry[1] == "":
				continue
			var key: String = "%s %s" % [MpnMoveList.FIRST_STRIKE, entry[1]] if entry[2] else entry[1]
			if not by_mark.has(key):
				by_mark[key] = []
				order.append(key)
			by_mark[key].append(entry[0])
		var others: PackedStringArray = []
		var marked := false
		for mark in order:
			var rest: Array = (by_mark[mark] as Array).duplicate()
			if not marked and told != "" and not String(mark).begins_with(MpnMoveList.FIRST_STRIKE):
				for name_text in rest:
					if told.ends_with(String(name_text)):
						told += " " + String(mark)
						rest.erase(name_text)
						marked = true
						break
			if not rest.is_empty():
				others.append("%s %s" % [mark, MpnMoveList.counted(rest)])
		if not others.is_empty():
			told = "; ".join(others) if told == "" else told + "; " + "; ".join(others)
		if own_tag != "":
			told += " %s %d%s" % [MpnMoveList.ARROW, own_life, "#" if own_lethal else ""]
		elif not lives.is_empty():
			var said: PackedStringArray = []
			for entry in lives:
				said.append("%s %d%s" % [entry[0], entry[1], "#" if entry[2] else ""])
			told += " %s %s" % [MpnMoveList.ARROW, ", ".join(said)]
		return (("[%s] " % actor if actor != "" else "") + told).strip_edges()


## A record read through once.
class _Reading:
	var headers: Dictionary
	var records: Array
	var tags: Array[String]
	## Each player's name as written: cleaned and clipped.
	var players: Array[String] = []
	var seats_named := true
	var objects := {}
	## Rows the record has removed, kept for their names (MPN §7: "a reader
	## may retain retired rows in a separate historical lookup").
	var history := {}
	## Each handle's name as written and whether its row is a land, made
	## once (R1: a name cleaned again at every reference); a row replaced
	## forgets them.
	var names := {}
	var lands := {}
	## Names of permanents the last state removed, for a leave or a die that
	## names no card (records written before 2026-10-24 did not); a die
	## crosses off the first one left, at [member just_removed_next].
	var just_removed: Array = []
	var just_removed_next := 0
	## WHERE A CARD THAT LEFT PLAY WENT when its leave or die names the
	## handle it had in play, which the state before has removed (MPN 0.2
	## always; 0.1 only for a card gone out of sight): the rows the latest
	## patch that removed something added, by name, in the patch's order —
	## [[ids off the battlefield], next, [ids on it], next] — each had by
	## one card only; and the zone found for each handle a leave or die
	## named.
	var arrivals := {}
	var taken := {}
	var went := {}
	var stack := {}
	var stack_names := {}       # source -> its entry's name as written
	var lives: Array = [null, null]
	var pending := {}           # player index -> [life before, life after, phase]
	var turns: Array = []       # [turn, active, actions]
	var current: Array = []
	var active := 0
	var phase := ""
	## Names cast this turn, by how many are not yet crossed off (R3: a list
	## searched at every permanent entering).
	var cast_names := {}
	## This turn's handles -> the latest action naming them; attackers ->
	## their attack.
	var owner_of := {}
	var attack_of := {}
	## This turn's fighters -> their combat line, the latest attack or block
	## naming them (mpn-9).
	var fought := {}
	## Per player index, this turn's latest action telling that player's life
	## (its index): an attacker's damage is told on its attack line only when
	## no later line told that life, so lives read in the order they happened.
	var life_at := {}
	## The current step as written, and in it each handle's latest damage:
	## handle -> the source's handle ("" for none).
	var step := ""
	var hit := {}
	var first_draw_told := false
	var result := ""

	func _init(document: Dictionary) -> void:
		headers = MpnMoveList._dict(document.get("headers", {}))
		records = MpnMoveList._list(document.get("records", []))
		tags = MpnMoveList.tags_of(headers)
		seats_named = tags[0] != "P1"
		for key in ["Player.P1", "Player.P2"]:
			players.append(MpnMoveList.name_of(headers.get(key, "")))

	func _row(id: String) -> Dictionary:
		return MpnMoveList._dict(objects.get(id, history.get(id, {})))

	## A card's name: its row's, else its handle's, else "?".
	func _name(id: String) -> String:
		if id == "":
			return "?"
		if not names.has(id):
			var said := MpnMoveList.name_of(_row(id).get("name", ""))
			if said == "":
				said = MpnMoveList.name_of(id)
			names[id] = said if said != "" else "?"
		return names[id]

	func _is_land(id: String) -> bool:
		if not lands.has(id):
			lands[id] = MpnMoveList._list(_row(id).get("types", [])).has("land")
		return lands[id]

	## A stack entry's name as written, the entry kept by [param source].
	func _stack_name(source: String) -> String:
		if not stack_names.has(source):
			stack_names[source] = MpnMoveList.name_of(MpnMoveList._dict(stack.get(source, {})).get("name", ""))
		return stack_names[source]

	func _tag_of(player: Variant) -> int:
		var said := MpnMoveList._id(player)
		return int(said.right(1)) - 1 if said == "P1" or said == "P2" else -1

	## A row's controller as a seat: 0 or 1, anything else none.
	func _seat(value: Variant) -> int:
		var seat := MpnMoveList._number(value, -1, -1, 2)
		return seat if seat <= 1 else -1

	func _who(target: Variant) -> String:
		var aim := MpnMoveList._dict(target)
		var pid := _tag_of(aim.get("player", ""))
		return tags[pid] if pid >= 0 else _name(MpnMoveList._id(aim.get("object", "")))

	## The prefix tag of an action by [param actor] in the current turn.
	func _actor_tag(actor: int) -> String:
		return tags[actor] if actor >= 0 and not current.is_empty() and actor != int(current[1]) else ""

	func _add(words: String, actor := -1, ids: Array = []) -> _Action:
		if current.is_empty():
			return null
		var action := _Action.new()
		action.words = words
		action.actor = _actor_tag(actor)
		action.phase = phase
		action.ids = ids
		action.index = (current[2] as Array).size()
		(current[2] as Array).append(action)
		for id in ids:
			owner_of[id] = action
		return action

	## [param id] fights on [param action], its combat line from now on.
	func _fights(id: String, action: _Action) -> void:
		if id != "":
			action.fighters[id] = true
			fought[id] = action

	func _last() -> _Action:
		if current.is_empty() or (current[2] as Array).is_empty():
			return null
		return (current[2] as Array)[-1]

	## Life changes no damage told: each a line of its own, in the phase it
	## happened in, in the order they became pending — all but [param
	## keep]'s, which the action at hand tells. A change that came back to
	## where it began is no change (D11: it was told "−0").
	func _flush(keep := -1) -> void:
		for pid in pending.keys():
			if int(pid) == keep:
				continue
			var change: Array = pending[pid]
			var delta := int(change[1]) - int(change[0])
			if delta == 0:
				continue
			var shown := phase
			phase = String(change[2])
			var action := _add("%s %s%d" % [tags[pid], "+" if delta > 0 else "−", absi(delta)])
			phase = shown
			if action != null:
				action.own_tag = tags[pid]
				action.own_life = int(change[1])
				_told_life(int(pid), action)
		var kept: Variant = pending.get(keep)
		pending.clear()
		if kept != null:
			pending[keep] = kept

	## [param action] tells the life of player [param pid].
	func _told_life(pid: int, action: _Action) -> void:
		life_at[pid] = maxi(int(life_at.get(pid, -1)), action.index)

	func _start_turn(number: int) -> void:
		_flush()
		current = [number, active, []]
		turns.append(current)
		cast_names.clear()
		owner_of.clear()
		attack_of.clear()
		fought.clear()
		life_at.clear()
		hit.clear()
		first_draw_told = false

	func _state(data: Dictionary) -> void:
		# The active player carries over a patch that leaves it out (an extra
		# turn keeps it).
		if data.has("active"):
			active = MpnMoveList._number(data["active"], active, 0, 1)
		# A turn that is no number is missing, as any field of the wrong type.
		var numbered := MpnMoveList._is_number(data.get("turn"))
		var number := MpnMoveList._number(data.get("turn"), -1, -MpnMoveList.NUMBER_LIMIT, MpnMoveList.NUMBER_LIMIT)
		# A turn begins when its number changes: a writer may repeat the whole
		# state in every record (MPN §5).
		if numbered and (current.is_empty() or number != int(current[0])):
			_start_turn(number)
		elif data.has("active") and not current.is_empty():
			current[1] = active
		if data.has("step"):
			var now := MpnMoveList.clean(data["step"])
			# A step repeated whole is the same step: its damage is kept.
			if now != step:
				hit.clear()
			step = now
			phase = String(MpnMoveList.PHASES.get(step, MpnMoveList.clip(step)))
		var removing := MpnMoveList._list(data.get("removed", []))
		if not removing.is_empty():
			just_removed.clear()
			just_removed_next = 0
			arrivals.clear()
			taken.clear()
			went.clear()
		for value in removing:
			var id := MpnMoveList._id(value)
			var row := MpnMoveList._dict(objects.get(id, {}))
			if not row.is_empty():
				history[id] = row
				if MpnMoveList.clean(row.get("zone", "")) == "battlefield":
					just_removed.append(_name(id))
			objects.erase(id)
		for value in MpnMoveList._list(data.get("objects", [])):
			var row := MpnMoveList._dict(value)
			var id := MpnMoveList._id(row.get("id", ""))
			if id == "":
				continue
			var arriving := not removing.is_empty() and not objects.has(id)
			objects[id] = row     # a whole-row replacement (MPN §7)
			names.erase(id)
			lands.erase(id)
			if arriving:
				_arrive(id)
		for value in MpnMoveList._list(data.get("stack", [])):
			var entry := MpnMoveList._dict(value)
			var source := MpnMoveList._id(entry.get("source", ""))
			# An entry with no source is never looked up (R6): an event
			# naming no object would have found the latest one's name.
			if source != "":
				stack[source] = entry
				stack_names.erase(source)
		var players_now := MpnMoveList._list(data.get("players", []))
		for pid in mini(players_now.size(), 2):
			var player := MpnMoveList._dict(players_now[pid])
			if not MpnMoveList._is_number(player.get("life")):
				continue
			var life := MpnMoveList._number(player["life"], 0, -MpnMoveList.NUMBER_LIMIT, MpnMoveList.NUMBER_LIMIT)
			if lives[pid] != null and life != int(lives[pid]):
				var before: int = int(pending[pid][0]) if pending.has(pid) else int(lives[pid])
				pending[pid] = [before, life, phase]
			lives[pid] = life

	## A row the latest removing patch added, by its name.
	func _arrive(id: String) -> void:
		var name_text := _name(id)
		if not arrivals.has(name_text):
			arrivals[name_text] = [[], 0, [], 0]
		var on_field := MpnMoveList.clean(_row(id).get("zone", "")) == "battlefield"
		(arrivals[name_text][2 if on_field else 0] as Array).append(id)

	## The zone the card [param id] names went to: its row's in the table;
	## else, for a handle the table no longer holds, the zone of the first
	## row of the same name the latest removing patch added that no other
	## card has had, off the battlefield first; else "" (out of sight).
	func _destination(id: String) -> String:
		if objects.has(id):
			taken[id] = true
			return MpnMoveList.clean(MpnMoveList._dict(objects[id]).get("zone", ""))
		if went.has(id):
			return went[id]
		var zone := ""
		var queues: Array = arrivals.get(_name(id), [])
		for at in ([0, 2] if not queues.is_empty() else []):
			var ids: Array = queues[at]
			while int(queues[at + 1]) < ids.size() and taken.has(ids[queues[at + 1]]):
				queues[at + 1] += 1
			if int(queues[at + 1]) < ids.size():
				var arrival: String = ids[queues[at + 1]]
				taken[arrival] = true
				zone = MpnMoveList.clean(_row(arrival).get("zone", ""))
				break
		went[id] = zone
		return zone

	func _damage(data: Dictionary) -> void:
		var pid := _tag_of(data.get("target", ""))
		var source := MpnMoveList._id(data.get("source", ""))
		var aim := MpnMoveList._id(data.get("target", ""))
		if pid < 0 and aim != "":
			# Damage to a card: who dealt it, for its death in this step.
			hit[aim] = source
		if pid < 0 or not pending.has(pid) or current.is_empty():
			return
		var owner := _combat_line(source, pid)
		if owner == null and source != "" and owner_of.has(source):
			owner = owner_of[source]
		if owner == null and source != "":
			# A permanent's or a trigger's damage, no action of its own told:
			# "Dingus Egg deals 2", by the source's controller.
			var amount := MpnMoveList._number(data.get("amount", 0), 0, 0, MpnMoveList.NUMBER_LIMIT)
			owner = _add("%s deals %d" % [_name(source), amount], _seat(_row(source).get("controller")), [source])
		if owner == null:
			owner = _last()
		if owner == null:
			return
		var after := int(pending[pid][1])
		pending.erase(pid)
		_told_life(pid, owner)
		for entry in owner.lives:
			if entry[0] == tags[pid]:
				entry[1] = after
				return
		owner.lives.append([tags[pid], after, false])

	## Where an attacker's combat damage to player [param pid] is told (mpn-9):
	## on its attack line, whatever was done in the combat since — unless a
	## later line already told that player's life (a burn spell, a mana burn):
	## then on a line of its own closing the combat ("→ B 5"), so the lives
	## read in the order they happened. Null outside the combat damage steps,
	## or for a source that is no attacker of this turn.
	func _combat_line(source: String, pid: int) -> _Action:
		if source == "" or not attack_of.has(source) or not MpnMoveList.DAMAGE_STEPS.has(step):
			return null
		var attack: _Action = attack_of[source]
		if int(life_at.get(pid, -1)) <= attack.index:
			return attack
		var last := _last()
		if last.words == "" and last.gone.is_empty() and last.phase == phase:
			return last
		return _add("")

	## Mana burn tells the life it cost: "burns 1 → C 15".
	func _mana_burn(data: Dictionary) -> void:
		var pid := _tag_of(data.get("player", ""))
		_flush(pid)
		var amount := MpnMoveList._number(data.get("amount", 0), 0, 0, MpnMoveList.NUMBER_LIMIT)
		var action := _add("burns %d" % amount if pid < 0 else "burns %d %s %s" % [amount, MpnMoveList.ARROW, tags[pid]], pid)
		if action != null and pid >= 0 and pending.has(pid):
			action.lives.append([tags[pid], int(pending[pid][1]), false])
			pending.erase(pid)
			_told_life(pid, action)

	## A card leaving play marks: in a combat damage step, its combat line
	## when a fighter dealt it its latest damage there (in the first-strike
	## step a first-strike mark); else the action before it, in the same
	## phase — in combat never a comment, a regeneration or a combat line not
	## naming it; else a line of its own ("† Bog Imp").
	func _gone(kind: String, data: Dictionary) -> void:
		var id := MpnMoveList._id(data.get("object", ""))
		var gone_name := _name(id)
		var zone := ""
		if id == "":
			if just_removed_next >= just_removed.size():
				return
			gone_name = String(just_removed[just_removed_next])
			if kind == "die":
				just_removed_next += 1
		else:
			zone = _destination(id)
		if kind == "leave" and zone == "battlefield":
			return
		# Still public: where it went; out of sight: to a hand or a library
		# unrevealed, or a token gone; any other zone the same (D10).
		var mark := "†" if kind == "die" else String(MpnMoveList.MARKS.get(zone, MpnMoveList.HIDDEN))
		var first := false
		var last: _Action = null
		if id != "" and MpnMoveList.DAMAGE_STEPS.has(step) and fought.has(id) and fought.has(hit.get(id, "")):
			# Combat damage: on the line that names it (mpn-9).
			last = fought[id]
			first = step == MpnMoveList.FIRST_STRIKE_STEP
		else:
			last = _last()
			if last != null and phase == "combat" and (last.takes_no_marks or (last.combat and not last.fighters.has(id))):
				last = null
			if last == null or last.phase != phase or last.own_tag != "":
				last = _add("")
				if last == null:
					return
		if kind == "die":
			# Its leave told it gone out of sight: a death says more.
			last.replace_hidden(gone_name)
			if last.marks_dead(gone_name, first):
				return
		last.add_gone(gone_name, mark, first)

	func _event(kind: String, data: Dictionary) -> void:
		var actor := _tag_of(data.get("player", ""))
		match kind:
			"land":
				var id := MpnMoveList._id(data.get("object", ""))
				var entering: _Action = owner_of.get(id) if id != "" else null
				if entering != null and entering.land_entering:
					entering.words = _name(id)
					entering.land_entering = false
				else:
					_add(_name(id), actor, [id] if id != "" else [])
			"cast", "activate":
				var id := MpnMoveList._id(data.get("object", ""))
				# No object, no entry (R6): its name is "?".
				var entry := MpnMoveList._dict(stack.get(id, {})) if id != "" else {}
				var spell := _stack_name(id) if id != "" else ""
				var words := spell if spell != "" else _name(id)
				if kind == "activate":
					words = "uses " + words
				# An absent X is unreported (MPN 0.2), and 0 is never told.
				var x := MpnMoveList._number(entry.get("x"), 0, 0, MpnMoveList.NUMBER_LIMIT)
				if x > 0:
					words += " X=%d" % x
				var aims := MpnMoveList._list(entry.get("targets", []))
				if not aims.is_empty():
					var targets: PackedStringArray = []
					for i in mini(aims.size(), MpnMoveList.LIST_LIMIT):
						targets.append(_who(aims[i]))
					if aims.size() > MpnMoveList.LIST_LIMIT:
						targets.append("… +%d" % (aims.size() - MpnMoveList.LIST_LIMIT))
					words += " %s %s" % [MpnMoveList.ARROW, ", ".join(targets)]
				_add(words, actor, [id] if id != "" else [])
				if kind == "cast" and spell != "":
					cast_names[spell] = int(cast_names.get(spell, 0)) + 1
			"attack":
				var ids: Array = []
				var attackers: Array = []
				for value in MpnMoveList._list(data.get("objects", [])):
					var id := MpnMoveList._id(value)
					if id != "":
						ids.append(id)
						attackers.append(_name(id))
				if not ids.is_empty():
					var action := _add("%s %s" % [MpnMoveList.ATTACK, MpnMoveList.counted(attackers)], actor, ids)
					if action != null:
						action.combat = true
						for id in ids:
							attack_of[id] = action
							_fights(id, action)
			"block":
				var blocker := MpnMoveList._id(data.get("blocker", ""))
				var attacker := MpnMoveList._id(data.get("attacker", ""))
				if blocker == "":
					return
				var last := _last()
				if last != null and last.blocked_id == attacker and last.phase == phase \
						and last.actor == _actor_tag(actor):
					last.add_blocker(_name(blocker))
					last.blocked_name = _name(attacker)
					_fights(blocker, last)
				else:
					var action := _add("%s blocks %s" % [_name(blocker), _name(attacker)], actor)
					if action != null:
						action.blocked_id = attacker if attacker != "" else "?"
						action.blocked_name = _name(attacker)
						action.add_blocker(_name(blocker))
						action.combat = true
						_fights(blocker, action)
						_fights(attacker, action)
			"enter":
				var id := MpnMoveList._id(data.get("object", ""))
				var entered := _name(id)
				if _is_land(id):
					if id != "" and owner_of.has(id):
						return      # its play is told
					var action := _add("+" + entered, actor, [id] if id != "" else [])
					if action != null:
						action.land_entering = true
				elif int(cast_names.get(entered, 0)) > 0:
					cast_names[entered] = int(cast_names[entered]) - 1
				else:
					_add("+" + entered, actor, [id] if id != "" else [])
			"discard":
				_add("discards " + _name(MpnMoveList._id(data.get("object", ""))), actor)
			"draw":
				var count := MpnMoveList._number(data.get("count", 1), 1, 0, MpnMoveList.NUMBER_LIMIT)
				# The turn's first draw, the active player's in the draw step.
				if not current.is_empty() and count == 1 and phase == "draw" and not first_draw_told \
						and (actor == -1 or actor == int(current[1])):
					first_draw_told = true
					return
				_add("draws %d" % count, actor)
			"reveal":
				# Each string a name (D11); anything else left out.
				var cards: PackedStringArray = []
				var shown := 0
				for card in MpnMoveList._list(data.get("cards", [])):
					if not card is String:
						continue
					shown += 1
					if shown <= MpnMoveList.LIST_LIMIT:
						var said := MpnMoveList.name_of(card)
						cards.append(said if said != "" else "?")
				if shown > MpnMoveList.LIST_LIMIT:
					cards.append("… +%d" % (shown - MpnMoveList.LIST_LIMIT))
				_add("reveals " + ", ".join(cards), actor)
			"regenerate":
				var saved := _add(_name(MpnMoveList._id(data.get("object", ""))) + " regenerates", actor)
				if saved != null:
					saved.takes_no_marks = true
			"comment":
				var said := _add("{%s}" % MpnMoveList.clean(data.get("text", "")))
				if said != null:
					said.takes_no_marks = true
			"result":
				result = String(MpnMoveList.RESULTS.get(MpnMoveList.clean(data.get("result", "")), ""))

	## The "#": on the last life told of the player who lost, when it is 0 or
	## less — not on every life at 0, from which a player may still come back.
	func _mark_lethal() -> void:
		var losers: Array = []
		match result:
			"1-0": losers.append(tags[1])
			"0-1": losers.append(tags[0])
			"½-½": losers.append_array([tags[0], tags[1]])
		for tag in losers:
			var found := false
			for t in range(turns.size() - 1, -1, -1):
				var actions: Array = turns[t][2]
				for a in range(actions.size() - 1, -1, -1):
					var action: _Action = actions[a]
					if action.own_tag == tag:
						action.own_lethal = action.own_life <= 0
						found = true
					else:
						for entry in action.lives:
							if entry[0] == tag:
								entry[2] = int(entry[1]) <= 0
								found = true
					if found:
						break
				if found:
					break

	func read() -> Dictionary:
		for value in records:
			var record := MpnMoveList._dict(value)
			var kind := MpnMoveList.clean(record.get("kind", ""))
			var data := MpnMoveList._dict(record.get("data", {}))
			match kind:
				"state":
					_state(data)
				"damage":
					_damage(data)
				"mana_burn":
					_mana_burn(data)
				"die", "leave":
					# A card leaving play belongs to the action before it, so
					# the life it changed is told after it, not between.
					_gone(kind, data)
				"tap", "untap", "mana", "close":
					pass
				_:
					_flush()
					_event(kind, data)
		_flush()
		_mark_lethal()
		var tag_lines: Array = []
		for i in 2:
			tag_lines.append([tags[i], players[i]])
		var started := MpnMoveList.clean(headers.get("Started", ""))
		if started.length() >= 10:
			tag_lines.append(["Date", started.left(10)])
		tag_lines.append(["Result", result if result != "" else "*"])
		var told: Array = []
		var budget := MpnMoveList.TEXT_LIMIT
		for turn in turns:
			if budget < 0:
				break
			var seat := int(turn[1])
			var who := players[seat]
			if who == "":
				who = tags[seat]
			elif not seats_named:
				who += " (%s)" % tags[seat]
			var number := int(turn[0])
			var heading := ("Turn %d · %s" % [number, who]) if number > 0 else "Before the game · %s" % who
			# One line per action; the same line again in the same phase
			# counted on it ("×2"), its count kept apart from the words.
			var lines: Array = []   # [phase, words, times]
			for action in turn[2]:
				var said := (action as _Action).render()
				if said == "":
					continue
				if not lines.is_empty() and lines[-1][0] == action.phase and lines[-1][1] == said:
					lines[-1][2] += 1
				else:
					budget -= said.length()
					if budget < 0:
						lines.append(["", MpnMoveList.STOPPED, 1])
						break
					lines.append([action.phase, said, 1])
			var shown := ""
			var out: Array = []
			for line in lines:
				var phase_name := String(line[0])
				out.append([phase_name if phase_name != shown else "",
					String(line[1]) + (" ×%d" % int(line[2]) if int(line[2]) > 1 else "")])
				shown = phase_name
			told.append({"heading": heading, "lines": out, "player": who,
				"label": ("Turn %d" % number) if number > 0 else "Before"})
		return {"tags": tag_lines, "turns": told,
			"result": result if result != "" else "* (unfinished)"}
