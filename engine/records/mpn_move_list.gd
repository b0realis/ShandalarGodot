class_name MpnMoveList
extends RefCounted
## [QoL] AN MPN RECORD AS A MOVE LIST a person reads (the owner, 2026-10-24:
## "try to make it human readable and lapidary!"): the game told turn by
## turn, under each turn its player, under each step one action a line —
## untap, upkeep, draw, main 1, combat's steps, main 2, end, cleanup — a step
## where nothing happened left out, and every symbol it uses explained at its
## start ("The file should explain all used symbols at the beginning"). The
## record stays an MPN record (0.1, 0.2 and 0.3 read alike); this is a
## READING of it, as chess's move list is of a game, made from the record's
## public events and states alone: no rules, no commands run, nothing the
## record does not say.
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
##
## MPN 0.3 (2026-12-22, the MPN repository's issue 1): WHICH CARD — a card
## named on a line carries its handle in square brackets, "Ironroot Treefolk
## [o12]", exactly when its name alone would not say which one ([_Names]),
## and the line it arrived on tells that handle too ([_Arrival]); WHEN —
## every step has a label of its own, combat's six included ([constant
## STEPS]); and EVERY LIFE CHANGE, a payment read as one by the `life`
## event's cause ("pays 2 → W 18"). A permanent phasing out or in and a
## player's counters changing are told from the states ("Sandbar Crocodile
## phases out", "B poison 3"), the kinds one state changes on one line
## ([_Counts]).

const ARROW := "→"
const ATTACK := "⚔"
## THE LABEL OF EACH RECORDED STEP, at most eight characters so the words
## stay in their column; a step the reader does not know is its own name.
const STEPS := {"untap": "untap", "upkeep": "upkeep", "draw": "draw", "main1": "main 1",
	"combat_begin": "combat", "declare_attackers": "attack", "declare_blockers": "block",
	"first_strike_damage": "strike", "combat_damage": "damage", "combat_end": "cmbt end",
	"main2": "main 2", "end": "end", "cleanup": "cleanup"}
## Combat's steps: in them a comment, a regeneration or a fight that does not
## name a card takes no card leaving play (mpn-9).
const COMBAT_STEPS := {"combat_begin": true, "declare_attackers": true, "declare_blockers": true,
	"first_strike_damage": true, "combat_damage": true, "combat_end": true}
## The zone a row is in, by its `zone`: the tokens as they are, but an MPN
## 0.1 or 0.2 row in `phased_out` is on the battlefield, phased out (MPN 0.3
## says so by a status). Any other string is cleaned as it comes.
const ZONES := {"battlefield": "battlefield", "phased_out": "battlefield", "graveyard": "graveyard",
	"stack": "stack", "exile": "exile", "ante": "ante", "hand": "hand", "library": "library",
	"command": "command"}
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
## The events by which a player acts: one read ends whatever stack entry
## was resolving (docs/mpn-move-list.md §3, the entry resolving).
const ACTS := {"land": true, "cast": true, "activate": true, "attack": true, "block": true}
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
	["[o12]", "which of several cards of one name: its handle, also told where it arrived"],
	["⚔", "attacks; \"Wall blocks Knight\" a block"],
	["combat", "the beginning of combat; attack and block are its two declare steps"],
	["strike", "the first-strike damage step; damage is the combat damage step"],
	["cmbt end", "the end of combat step"],
	["Egg deals 2", "damage from a permanent or a trigger, not a spell"],
	["†", "died, or went to its owner's graveyard"],
	["✕", "exiled (removed from the game)"],
	["↩", "returned to its owner's hand"],
	["↧", "put into a library"],
	["⇥", "left play another way: out of sight (a hand, a library), another zone, a token gone"],
	["+Serra Angel", "put into play without being cast or played"],
	["phases out", "a permanent phased out; \"phases in\": it is back"],
	["W +4 → 24", "a life change no damage tells (a gain, a loss)"],
	["pays 2 → W 18", "life paid as a cost"],
	["burns 1 → W 19", "mana burn: life lost for mana left unused"],
	["B poison 3", "a player's counters of one kind, after they changed"],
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
## text: the tags, the symbols, each turn under its player with the step in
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
			# At least one space after the step (R8): a step the reader
			# does not know, of 9 characters or more, glued to the action.
			out.append("  %s%s" % [(String(line[0]) + " ").rpad(9), line[1]])
	out.append("")
	out.append(String(read["result"]))
	return "\n".join(out) + "\n"


## The move list of [param document] as data, for a screen to lay out:
## `{tags: [[tag, value]], turns: [{heading, label, player, lines: [[step,
## words]]}], result}` — `label` "Turn 3" (or "Before"), a step named on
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


## The handle [param id] as the brackets hold it: written as a name is
## (cleaned, clipped), "?" when that leaves nothing.
static func handle_text(id: String) -> String:
	var said := name_of(id)
	return said if said != "" else "?"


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
static func runs_text(runs: Array, more := 0) -> String:
	var out: PackedStringArray = []
	var left_out := more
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


## A LIST OF THINGS NAMED on a line — an attack's attackers, a block's
## blockers, a spell's targets, the cards of one mark, or one card alone —
## and WHICH CARD each is (MPN 0.3, docs/mpn-move-list.md §5). A card is
## `[name, handle, key, count, moment, since]`: its name as written; its
## handle; its key, the zone and name it had at its moment ("" when the
## record never showed its row); how many rows had that key then; the moment
## (the number of the state patch); and since which patch the handle had the
## key. A plain word (a player's tag, "?") is a String.
##
## The cards of one key are written by their names alone when the list holds
## all of them — every card that had the key at the moment of the first one
## named, and no other; else each carries its handle, "Goblin [o3]". A name
## that ends with "]" always does, so the last bracket is the card's own.
class _Names:
	var items: Array = []
	## Runs of equal neighbours are one entry, "Goblin ×3".
	var counted := false
	## Names the list holds beyond the ones read (a spell's targets past 32).
	var more := 0
	## A card that is judged with the others and not written (the one a mark
	## follows the words for); -1 none.
	var skip := -1
	## Handles written after the list when another line tells them (an
	## ability's stack entry).
	var lazy: Array = []
	var _runs: Array = []       # [text, times, index of its first item]
	var _left_out := 0
	var _settled := false

	## Decides each card's handle and builds the entries; every handle it
	## writes goes into [param told].
	func settle(told: Dictionary) -> void:
		if _settled:
			return
		_settled = true
		var groups := {}
		for card in items:
			if card is String or card[2] == "":
				continue
			var group: Variant = groups.get(card[2])
			if group == null:
				# The count and the moment of the first one named; the
				# handles; were they all there then.
				group = [int(card[3]), int(card[4]), {}, true]
				groups[card[2]] = group
			if not group[2].has(card[1]):
				group[2][card[1]] = true
				if int(card[5]) > int(group[1]) or int(card[4]) < int(group[1]):
					group[3] = false
		var entries := 0
		var last := ""
		_left_out = more
		for i in items.size():
			if i == skip:
				continue
			var card: Variant = items[i]
			var word: String
			var handle := ""
			if card is String:
				word = card
			else:
				word = card[0]
				if card[1] != "":
					var group: Variant = groups.get(card[2])
					if word.ends_with("]") or (group != null and not (group[3] and group[2].size() == int(group[0]))):
						handle = card[1]
						word = "%s [%s]" % [word, MpnMoveList.handle_text(handle)]
			if counted and entries > 0 and last == word:
				if entries <= MpnMoveList.LIST_LIMIT:
					_runs[-1][1] += 1
				else:
					_left_out += 1
				continue
			entries += 1
			last = word
			if entries <= MpnMoveList.LIST_LIMIT:
				_runs.append([word, 1, i])
				if handle != "":
					told[handle] = true
			else:
				_left_out += 1

	func said(told: Dictionary) -> String:
		var out := MpnMoveList.runs_text(_runs, _left_out)
		for id in lazy:
			if id != "" and told.has(id):
				out += " [%s]" % MpnMoveList.handle_text(id)
		return out

	func is_empty() -> bool:
		return _runs.is_empty() and _left_out == 0

	## The card the list ends with — `[its handles, its name, written with a
	## handle]` — when its last entry is one card written whole; else [].
	func tail() -> Array:
		if _left_out > 0 or _runs.is_empty() or int(_runs[-1][1]) != 1:
			return []
		var card: Variant = items[_runs[-1][2]]
		if card is String:
			return []
		return [[card[1]] if card[1] != "" else [], card[0], String(_runs[-1][0]) != String(card[0])]


## A CARD THAT ARRIVES on its line — a land played, a spell cast, a card put
## into play or discarded — is no question of which: its name is enough.
## But the line tells the handles it got ([member ids]: its own, a spell's
## stack entry, the permanent a spell became) when another line of the move
## list tells them, so a reader who meets "Ironroot Treefolk [o30]" later
## finds where that Treefolk came from.
class _Arrival:
	var text := ""
	var ids: Array = []

	func said(told: Dictionary) -> String:
		var out := text
		var written := {}
		for i in ids.size():
			var id: String = ids[i]
			if id != "" and not written.has(id) and (told.has(id) or (i == 0 and text.ends_with("]"))):
				written[id] = true
				out += " [%s]" % MpnMoveList.handle_text(id)
		return out


## A PLAYER'S COUNTERS THAT ONE STATE CHANGED, one line: "B poison 3", or
## "W experience 1, poison 3" for two kinds — the kinds in the order of
## their labels, a list as every other (the first [constant LIST_LIMIT],
## then "… +N"). ONE ITEM A PLAYER A STATE (campaign 2026-12-22b, bmpn-1):
## an item a kind let a record of 4,096 kinds, all changed by every state,
## make millions of them — about five seconds and two gigabytes for 3 MB of
## record, which the strict validator calls valid. The labels are kept as
## the record has them and the words made only when the line is written.
class _Counts:
	var tag := ""
	var labels: Array = []
	var counts: Array = []
	## The kinds changed beyond the ones kept.
	var more := 0

	func said() -> String:
		var out: PackedStringArray = []
		for i in labels.size():
			var label := MpnMoveList.name_of(labels[i])
			out.append("%s %d" % [label if label != "" else "?", int(counts[i])])
		if more > 0:
			out.append("… +%d" % more)
		return "%s %s" % [tag, ", ".join(out)]


## One action told: its words, whose it is when not the turn's player's, the
## step, the handles it names, the lives it left, what left play of it.
class _Action:
	## The words in order: a String, a [_Names], an [_Arrival] or a [_Counts].
	var parts: Array = []
	var actor := ""
	var phase := ""
	var index := 0
	var ids: Array = []
	var lives: Array = []       # [tag, life, lethal]
	## [card, mark, first strike, by name]; a ⇥ a death replaced has mark "".
	## `by name`: the event named no handle, or one the table still held (an
	## MPN 0.1 record's): only such a card follows the words by its name.
	var gone: Array = []
	## A handle's entry in [member gone]: a card is marked once.
	var _at := {}
	## For cards named by no handle: the names it marks †, by "1"/"0" (first
	## strike or not) + name, and each name's ⇥ entries with the first a
	## death has not replaced (R3: a list scanned twice for each death).
	var _dead := {}
	var _hidden := {}           # name -> [[indices into gone], next]
	## A block: its attacker's handle, its blockers and its attacker.
	var blocked_id := ""
	var blockers: _Names
	var blocked: _Names
	## A life change of its own line: the tag, its life after.
	var own_tag := ""
	var own_life := 0
	var own_lethal := false
	## A land seen entering play, told as "+Forest" unless played.
	var land_entering := false
	## A spell cast: its stack name, the card that arrives, and whether its
	## permanent has entered (crossed it off).
	var spell := ""
	var arrival: _Arrival
	var crossed := false
	## A COMBAT LINE (mpn-9): an attack or a block, and the handles it names
	## as fighters — an attack its attackers, a block its blockers and the
	## attacker.
	var combat := false
	var fighters := {}
	## A comment or a regeneration: in combat neither takes a card leaving
	## play that the line before it would have. A payment, a phasing and a
	## player's counters never do.
	var takes_no_marks := false
	var never_marked := false
	## The marks as written, once settled: [label, _Names, follows the words].
	var _groups: Array = []

	## A card leaving play, marked on this action; [param dying] for a `die`.
	func mark(card: Array, symbol: String, first: bool, by_name: bool, dying: bool) -> void:
		var id: String = card[1]
		if id != "":
			var at := int(_at.get(id, -1))
			if at >= 0:
				# Told once; but a death says more than "out of sight".
				if not dying or gone[at][1] != MpnMoveList.HIDDEN:
					return
				gone[at][1] = ""
			_at[id] = gone.size()
			gone.append([card, symbol, first, by_name])
			return
		var name_text: String = card[0]
		if dying:
			# Its leave told it gone out of sight: a death says more.
			var hidden: Array = _hidden.get(name_text, [])
			if not hidden.is_empty() and int(hidden[1]) < (hidden[0] as Array).size():
				gone[hidden[0][hidden[1]]][1] = ""
				hidden[1] += 1
			if _dead.has(("1" if first else "0") + name_text):
				return
		if symbol == MpnMoveList.HIDDEN:
			if not _hidden.has(name_text):
				_hidden[name_text] = [[], 0]
			(_hidden[name_text][0] as Array).append(gone.size())
		elif symbol == "†":
			_dead[("1" if first else "0") + name_text] = true
		gone.append([card, symbol, first, by_name])

	## The card the words end with: `[handles, name, written with a handle]`,
	## [] when they end with none.
	func _tail() -> Array:
		if parts.is_empty():
			return []
		var end: Variant = parts[-1]
		if end is _Names:
			return (end as _Names).tail()
		if end is _Arrival:
			return [(end as _Arrival).ids, (end as _Arrival).text, false]
		return []

	## Decides every handle the action writes for a card it points at, and
	## which mark follows the words ("Bolt → Knight †"): the first group, not
	## a first-strike one, that holds the card the words end with.
	func settle(told: Dictionary) -> void:
		for part in parts:
			if part is _Names:
				(part as _Names).settle(told)
		var by_label := {}
		for entry in gone:
			if entry[1] == "":
				continue
			var label: String = "%s %s" % [MpnMoveList.FIRST_STRIKE, entry[1]] if entry[2] else entry[1]
			var group: Variant = by_label.get(label)
			if group == null:
				group = [label, _Names.new(), false, []]
				(group[1] as _Names).counted = true
				by_label[label] = group
				_groups.append(group)
			(group[1] as _Names).items.append(entry[0])
			(group[3] as Array).append(entry[3])
		var tail := _tail()
		var followed := tail.is_empty()
		for group in _groups:
			var names: _Names = group[1]
			if not followed and not String(group[0]).begins_with(MpnMoveList.FIRST_STRIKE):
				for i in names.items.size():
					var card: Array = names.items[i]
					var same: bool = card[1] != "" and (tail[0] as Array).has(card[1])
					if not same and group[3][i] and not tail[2] and card[0] == tail[1]:
						same = true
					if same:
						names.skip = i
						group[2] = true
						followed = true
						break
			names.settle(told)

	## The words, then what left play of it ("Bolt → Knight †"; the others
	## after "; ", a first-strike group as "first strike † Hero", never glued
	## to the words), then the lives it left ("→ B 12").
	func render(told: Dictionary) -> String:
		var said := ""
		for part in parts:
			if part is String:
				said += part
			elif part is _Names:
				said += (part as _Names).said(told)
			elif part is _Counts:
				said += (part as _Counts).said()
			else:
				said += (part as _Arrival).said(told)
		if blockers != null and blockers.items.size() > 1:
			said = "%s block %s" % [blockers.said(told), blocked.said(told)]
		if lives.size() == 1 and gone.is_empty():
			var aimed := " %s %s" % [MpnMoveList.ARROW, lives[0][0]]
			# A spell aimed at the player it hurt: "Bolt → G 17", not
			# "Bolt → G → G 17".
			if said.ends_with(aimed):
				said = said.left(said.length() - aimed.length())
		var others: PackedStringArray = []
		for group in _groups:
			if group[2] and said != "":
				said += " " + String(group[0])
			if not (group[1] as _Names).is_empty():
				others.append("%s %s" % [group[0], (group[1] as _Names).said(told)])
		if not others.is_empty():
			said = "; ".join(others) if said == "" else said + "; " + "; ".join(others)
		if own_tag != "":
			said += " %s %d%s" % [MpnMoveList.ARROW, own_life, "#" if own_lethal else ""]
		elif not lives.is_empty():
			var left: PackedStringArray = []
			for entry in lives:
				left.append("%s %d%s" % [entry[0], entry[1], "#" if entry[2] else ""])
			said += " %s %s" % [MpnMoveList.ARROW, ", ".join(left)]
		return (("[%s] " % actor if actor != "" else "") + said).strip_edges()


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
	## WHICH CARD (MPN 0.3): the number of the state patch being read; each
	## handle's key — its zone and its name as written — and since which
	## patch it has had it; how many rows of the table have each key; and for
	## a handle the record has removed, how many had its key just before the
	## patch that removed it, and that moment.
	var tick := 0
	var key_of := {}
	var since := {}
	var count := {}
	var gone_count := {}
	var gone_at := {}
	## The handles of the table that are phased out (MPN 0.3: a status of a
	## card in play; before, the zone `phased_out`), and each player's
	## counters as last seen (null: none seen yet).
	var phased := {}
	var counters: Array = [null, null]
	## Names of permanents the last state removed, for a leave or a die that
	## names no card (records written before 2026-10-24 did not); a die
	## crosses off the first one left, at [member just_removed_next].
	var just_removed: Array = []
	var just_removed_next := 0
	## WHERE A CARD THAT LEFT PLAY WENT when its leave or die names the
	## handle it had in play, which the state before has removed (MPN 0.2
	## and 0.3 always; 0.1 only for a card gone out of sight): the row that
	## says it `was` that handle (MPN 0.3, [member became]); else the rows
	## the latest patch that removed something added, by name, in the
	## patch's order — [[ids off the battlefield], next, [ids on it], next]
	## — each had by one card only; and the zone found for each handle a
	## leave or die named.
	var became := {}
	var arrivals := {}
	var taken := {}
	var went := {}
	var stack := {}
	var stack_names := {}       # source -> its entry's name as written
	## The stack's entries by their own handle (the latest seen), the ones on
	## the stack now, and how many of them have each name.
	var entries := {}
	var entry_names := {}
	var stack_now := {}
	var stack_count := {}
	## THE ENTRY RESOLVING (campaign 2026-12-22b, bmpn-2; docs §3, §6, §7): a
	## card that leaves play while a stack entry resolves is marked on that
	## entry's own line, and damage that names no source is told there — not
	## on whatever line came last ("City of Brass deals 1; † Savannah Lions"
	## for a Fireball's kill, "[B] Giant Growth → Bears †" for a Terror's).
	## Read from the record alone: when a `stack` array is the one before it
	## without its top entry, that entry is resolving, until the stack
	## changes again, the step or the turn changes, or a player acts. The
	## ids of the stack now, bottom first; the id resolving ("" for none);
	## and this turn's entries -> their line: the cast or the activation
	## written by the entry, else the "… deals" line or the line of marks
	## made for it while it resolved.
	var stack_ids: Array = []
	var resolving := ""
	var line_of := {}
	var lives: Array = [null, null]
	var pending := {}           # player index -> [life before, life after, step label]
	var turns: Array = []       # [turn, active, actions]
	var current: Array = []
	var active := 0
	var phase := ""
	## The spells cast this turn whose permanents have not entered: by stack
	## name how many, and which (the latest last); and each by the handle its
	## `cast` named (R3: a list searched at every permanent entering).
	var cast_names := {}
	var casts := {}
	var cast_of := {}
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

	## The zone [param row] is in: MPN 0.1 and 0.2's `phased_out` is the
	## battlefield (MPN 0.3: phasing is a status).
	func _zone(row: Dictionary) -> String:
		var zone: Variant = row.get("zone", "")
		if zone is String and MpnMoveList.ZONES.has(zone):
			return MpnMoveList.ZONES[zone]
		var said := MpnMoveList.clean(zone)
		return String(MpnMoveList.ZONES.get(said, said))

	## The card [param id] as a line names it ([_Names]): judged by the table
	## as it is, or — for a handle the record has removed — as it was just
	## before the patch that removed it. [param said] is the name written,
	## when it is not the row's (an ability is named by its stack entry).
	func _card(id: String, said := "") -> Array:
		if said == "":
			said = _name(id)
		if id == "":
			return [said, "", "", 0, 0, 0]
		if objects.has(id):
			var key: String = key_of[id]
			return [said, id, key, int(count.get(key, 0)), tick, int(since[id])]
		if gone_at.has(id):
			return [said, id, String(key_of[id]), int(gone_count[id]), int(gone_at[id]), int(since[id])]
		return [said, id, "", 0, 0, 0]

	## Is [param row] phased out: MPN 0.3's status, or the older zone.
	func _phased_out(row: Dictionary) -> bool:
		var status: Variant = row.get("phased_out")
		if status is bool and status:
			return true
		var zone: Variant = row.get("zone", "")
		return zone is String and (zone == "phased_out" or MpnMoveList.clean(zone) == "phased_out")

	## A player's counters by their row: MPN 0.3's `counters`, or an older
	## record's `poison`; null when the row reports neither. A count of zero
	## is no counter.
	func _counters_of(player: Dictionary) -> Variant:
		var said := {}
		var held: Variant = player.get("counters")
		if held is Dictionary:
			for label in held:
				if label is String and MpnMoveList._is_number(held[label]):
					var times := MpnMoveList._number(held[label], 0, 0, MpnMoveList.NUMBER_LIMIT)
					if times > 0:
						said[label] = times
		elif MpnMoveList._is_number(player.get("poison")):
			var poison := MpnMoveList._number(player["poison"], 0, 0, MpnMoveList.NUMBER_LIMIT)
			if poison > 0:
				said["poison"] = poison
		else:
			return null
		return said

	func _names_of(cards: Array, counted := false) -> _Names:
		var list := _Names.new()
		list.items = cards
		list.counted = counted
		return list

	func _arrival(id: String, said := "") -> _Arrival:
		var card := _Arrival.new()
		card.text = said if said != "" else _name(id)
		card.ids = [id]
		return card

	## A stack entry's name as written, the entry kept by [param source].
	func _stack_name(source: String) -> String:
		if not stack_names.has(source):
			stack_names[source] = MpnMoveList.name_of(MpnMoveList._dict(stack.get(source, {})).get("name", ""))
		return stack_names[source]

	## The stack entry [param id] as a spell aimed at it names it: its name
	## (its handle when the record never showed it), judged by the entries on
	## the stack now.
	func _entry(id: String) -> Array:
		if not entry_names.has(id):
			var said := MpnMoveList.name_of(MpnMoveList._dict(entries.get(id, {})).get("name", ""))
			entry_names[id] = said if said != "" else MpnMoveList.handle_text(id)
		var name_text: String = entry_names[id]
		if not stack_now.has(id):
			return [name_text, id, "", 0, 0, 0]
		return [name_text, id, "s\n" + name_text, int(stack_count.get(name_text, 0)), tick, 0]

	func _tag_of(player: Variant) -> int:
		var said := MpnMoveList._id(player)
		return int(said.right(1)) - 1 if said == "P1" or said == "P2" else -1

	## A row's controller as a seat: 0 or 1, anything else none.
	func _seat(value: Variant) -> int:
		var seat := MpnMoveList._number(value, -1, -1, 2)
		return seat if seat <= 1 else -1

	## What a spell or an ability is aimed at: a player's tag, a card, a
	## stack entry, or "?".
	func _who(target: Variant) -> Variant:
		var aim := MpnMoveList._dict(target)
		var pid := _tag_of(aim.get("player", ""))
		if pid >= 0:
			return tags[pid]
		var id := MpnMoveList._id(aim.get("object", ""))
		if id != "":
			return _card(id)
		id = MpnMoveList._id(aim.get("stack", ""))
		return _entry(id) if id != "" else "?"

	## " → host" for a card put into play attached (MPN 0.3: to a card or to
	## a player); nothing for one attached to nothing.
	func _host(id: String) -> Array:
		var host: Variant = _row(id).get("attached_to", "")
		var pid := _tag_of(host)
		if pid >= 0:
			return [" %s " % MpnMoveList.ARROW, _names_of([tags[pid]])]
		var on := MpnMoveList._id(host)
		return [" %s " % MpnMoveList.ARROW, _names_of([_card(on)])] if on != "" else []

	## The prefix tag of an action by [param actor] in the current turn.
	func _actor_tag(actor: int) -> String:
		return tags[actor] if actor >= 0 and not current.is_empty() and actor != int(current[1]) else ""

	## A new action of the current turn: [param words] its words, a String or
	## its parts.
	func _add(words: Variant, actor := -1, ids: Array = []) -> _Action:
		if current.is_empty():
			return null
		var action := _Action.new()
		if words is Array:
			action.parts = words
		elif String(words) != "":
			action.parts = [String(words)]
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

	## Life changes no damage told: each a line of its own, in the step it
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
		casts.clear()
		cast_of.clear()
		owner_of.clear()
		attack_of.clear()
		fought.clear()
		life_at.clear()
		hit.clear()
		resolving = ""
		line_of.clear()
		first_draw_told = false

	func _state(data: Dictionary) -> void:
		tick += 1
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
			# No entry resolves across a step's end.
			if now != step:
				hit.clear()
				resolving = ""
			step = now
			phase = String(MpnMoveList.STEPS.get(step, MpnMoveList.clip(step)))
		var removing := MpnMoveList._list(data.get("removed", []))
		if not removing.is_empty():
			just_removed.clear()
			just_removed_next = 0
			arrivals.clear()
			taken.clear()
			went.clear()
			# How many cards had each one's name in its zone just before
			# this patch: which card it was is judged by that.
			for value in removing:
				var id := MpnMoveList._id(value)
				if objects.has(id):
					gone_count[id] = int(count.get(key_of[id], 0))
					gone_at[id] = tick - 1
		for value in removing:
			var id := MpnMoveList._id(value)
			if not objects.has(id):
				continue
			var row := MpnMoveList._dict(objects[id])
			history[id] = row
			if _zone(row) == "battlefield":
				just_removed.append(_name(id))
			count[key_of[id]] = int(count.get(key_of[id], 0)) - 1
			objects.erase(id)
			phased.erase(id)
		var phasing_out: Array = []
		var phasing_in: Array = []
		for value in MpnMoveList._list(data.get("objects", [])):
			var row := MpnMoveList._dict(value)
			var id := MpnMoveList._id(row.get("id", ""))
			if id == "":
				continue
			var known := objects.has(id)
			var arriving := not removing.is_empty() and not known
			objects[id] = row     # a whole-row replacement (MPN §7)
			names.erase(id)
			lands.erase(id)
			var key := "o%s\n%s" % [_zone(row), _name(id)]
			if not known or key_of[id] != key:
				if known:
					count[key_of[id]] = int(count.get(key_of[id], 0)) - 1
				count[key] = int(count.get(key, 0)) + 1
				key_of[id] = key
				since[id] = tick
			# MPN 0.3: the handle this card had as its last public object.
			var was := MpnMoveList._id(row.get("was", ""))
			if was != "":
				became[was] = id
			if arriving:
				_arrive(id)
			# A card of the table phasing out or in: told below. A row first
			# seen phased out tells nothing.
			var out := _phased_out(row)
			if out != phased.has(id):
				if out:
					phased[id] = true
				else:
					phased.erase(id)
				if known:
					(phasing_out if out else phasing_in).append(id)
		# Judged once the whole patch is folded: the cards phasing out as one
		# list, then the cards phasing in.
		for going in [true, false]:
			var cards: Array = []
			for id in (phasing_out if going else phasing_in):
				cards.append(_card(id))
			if not cards.is_empty():
				var told := _add([_names_of(cards, true), " %s %s" % ["phases" if cards.size() == 1 else "phase",
					"out" if going else "in"]])
				if told != null:
					told.never_marked = true
		if data.get("stack") is Array:
			stack_now.clear()
			stack_count.clear()
			var after: Array = []
			for value in data["stack"]:
				var entry := MpnMoveList._dict(value)
				var source := MpnMoveList._id(entry.get("source", ""))
				# An entry with no source is never looked up (R6): an event
				# naming no object would have found the latest one's name.
				if source != "":
					stack[source] = entry
					stack_names.erase(source)
				var id := MpnMoveList._id(entry.get("id", ""))
				if id != "":
					entries[id] = entry
					entry_names.erase(id)
					if not stack_now.has(id):
						stack_now[id] = true
						after.append(id)
						var said: String = _entry(id)[0]
						stack_count[said] = int(stack_count.get(said, 0)) + 1
			# The top entry left, and nothing else changed: it is resolving.
			# Any other change of the stack: nobody is. The same stack
			# again changes nothing.
			if after.size() == stack_ids.size() - 1 and after == stack_ids.slice(0, after.size()):
				resolving = stack_ids[-1]
			elif after != stack_ids:
				resolving = ""
			stack_ids = after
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
		# A player's counters: the kinds this state changed, on one line
		# ([_Counts]). Both tables hold only counts above zero, so a kind
		# one of them lacks is at zero there.
		for pid in mini(players_now.size(), 2):
			var now: Variant = _counters_of(MpnMoveList._dict(players_now[pid]))
			if now == null:
				continue
			var before: Variant = counters[pid]
			counters[pid] = now
			if before == null:
				continue
			var changed: Array = []
			for label in now:
				if int(before.get(label, 0)) != int(now[label]):
					changed.append(label)
			for label in before:
				if not now.has(label):
					changed.append(label)
			if changed.is_empty():
				continue
			changed.sort()
			var counts := _Counts.new()
			counts.tag = tags[pid]
			counts.more = maxi(changed.size() - MpnMoveList.LIST_LIMIT, 0)
			for i in mini(changed.size(), MpnMoveList.LIST_LIMIT):
				counts.labels.append(changed[i])
				counts.counts.append(int(now.get(changed[i], 0)))
			var told := _add([counts])
			if told != null:
				told.never_marked = true

	## A row the latest removing patch added, by its name.
	func _arrive(id: String) -> void:
		var name_text := _name(id)
		if not arrivals.has(name_text):
			arrivals[name_text] = [[], 0, [], 0]
		var on_field := _zone(_row(id)) == "battlefield"
		(arrivals[name_text][2 if on_field else 0] as Array).append(id)

	## The zone the card [param id] names went to: its row's in the table;
	## else, for a handle the table no longer holds, the zone of the row that
	## `was` it (MPN 0.3), else of the first row of the same name the latest
	## removing patch added that no other card has had, off the battlefield
	## first; else "" (out of sight).
	func _destination(id: String) -> String:
		if objects.has(id):
			taken[id] = true
			return _zone(MpnMoveList._dict(objects[id]))
		if went.has(id):
			return went[id]
		var zone := ""
		var next: String = became.get(id, "")
		if next != "" and (objects.has(next) or history.has(next)):
			taken[next] = true
			zone = _zone(_row(next))
		else:
			var queues: Array = arrivals.get(_name(id), [])
			for at in ([0, 2] if not queues.is_empty() else []):
				var ids: Array = queues[at]
				while int(queues[at + 1]) < ids.size() and (taken.has(ids[queues[at + 1]]) \
						or MpnMoveList._id(_row(ids[queues[at + 1]]).get("was", "")) != ""):
					queues[at + 1] += 1
				if int(queues[at + 1]) < ids.size():
					var arrival: String = ids[queues[at + 1]]
					taken[arrival] = true
					zone = _zone(_row(arrival))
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
			owner = _in_order(owner_of[source], pid)
		if owner == null and source != "":
			# A permanent's or a trigger's damage, no action of its own told:
			# "Dingus Egg deals 2", by the source's controller.
			var amount := MpnMoveList._number(data.get("amount", 0), 0, 0, MpnMoveList.NUMBER_LIMIT)
			owner = _add([_names_of([_card(source)]), " deals %d" % amount], _seat(_row(source).get("controller")), [source])
			# Made while the entry of that source resolves (a trigger): the
			# entry's own line, when it has no other.
			if owner != null and resolving != "" and not line_of.has(resolving) \
					and MpnMoveList._id(MpnMoveList._dict(entries.get(resolving, {})).get("source", "")) == source:
				line_of[resolving] = owner
		if owner == null and resolving != "" and line_of.has(resolving):
			# No source (MPN 0.1 and 0.2: a resolving spell's damage): the
			# line of the entry resolving.
			owner = _in_order(line_of[resolving], pid)
		if owner == null:
			owner = _last()
			# Never a life line of its own, a payment, a phasing or a player's
			# counters: the damage's life was lost in the first, changed the
			# second and read as part of the others. A line of its own instead.
			if owner != null and (owner.own_tag != "" or owner.never_marked):
				owner = _add("")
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
		return _in_order(attack_of[source], pid)

	## [param line], to tell player [param pid]'s life on — unless a later
	## line already told that life: then a line of its own at the turn's end
	## ("→ B 5"; one already there in this step, with no marks, again), so a
	## player's lives read in the order they happened. An attack line had
	## this rule; a source's own line and a resolving entry's have it too
	## (campaign 2026-12-22b: a spell's life stood above a later gain).
	func _in_order(line: _Action, pid: int) -> _Action:
		if int(life_at.get(pid, -1)) <= line.index:
			return line
		var last := _last()
		if last.parts.is_empty() and last.gone.is_empty() and last.phase == phase:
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

	## LIFE GAINED, LOST OR PAID other than by damage or mana burn (MPN 0.3's
	## `life` event). A payment reads as one, "pays 2 → W 18", with the life
	## the state before it left; a gain or a loss — any other cause — is told
	## as MPN 0.2 told it by the states, on a line of its own, now. The total
	## is always the state's: an event the state has not shown yet tells
	## nothing, and the state that follows tells the change.
	func _life(data: Dictionary) -> void:
		var pid := _tag_of(data.get("player", ""))
		if pid < 0 or MpnMoveList.clean(data.get("cause", "")) != "payment" or not pending.has(pid) \
				or current.is_empty():
			_flush()
			return
		_flush(pid)
		var paid := absi(MpnMoveList._number(data.get("change", 0), 0, -MpnMoveList.NUMBER_LIMIT, MpnMoveList.NUMBER_LIMIT))
		var action := _add("pays %d %s %s" % [paid, MpnMoveList.ARROW, tags[pid]], pid)
		action.never_marked = true
		action.lives.append([tags[pid], int(pending[pid][1]), false])
		pending.erase(pid)
		_told_life(pid, action)

	## A card leaving play marks: in a combat damage step, its combat line
	## when a fighter dealt it its latest damage there (in the first-strike
	## step a first-strike mark); else, while a stack entry resolves, that
	## entry's line ([member resolving]); else the action before it, in the same
	## step (in combat also the fight naming it, declared in an earlier
	## step) — in combat never a comment, a regeneration or a combat line
	## not naming it, and never a payment; else a line of its own
	## ("† Bog Imp").
	func _gone(kind: String, data: Dictionary) -> void:
		var id := MpnMoveList._id(data.get("object", ""))
		var card: Array
		var zone := ""
		# Named by no handle, or by one the table holds (MPN 0.1 could name
		# the handle a card got where it went): it follows words by its name.
		var by_name := id == "" or objects.has(id)
		if id == "":
			if just_removed_next >= just_removed.size():
				return
			card = [String(just_removed[just_removed_next]), "", "", 0, 0, 0]
			if kind == "die":
				just_removed_next += 1
		else:
			card = _card(id)
			zone = _destination(id)
		if kind == "leave" and zone == "battlefield":
			return
		# Still public: where it went; out of sight: to a hand or a library
		# unrevealed, or a token gone; any other zone the same (D10).
		var symbol := "†" if kind == "die" else String(MpnMoveList.MARKS.get(zone, MpnMoveList.HIDDEN))
		var first := false
		var last: _Action = null
		if id != "" and MpnMoveList.DAMAGE_STEPS.has(step) and fought.has(id) and fought.has(hit.get(id, "")):
			# Combat damage: on the line that names it (mpn-9).
			last = fought[id]
			first = step == MpnMoveList.FIRST_STRIKE_STEP
		elif resolving != "":
			# While a stack entry resolves: on that entry's line — the spell
			# or the ability that did it, whatever was told since. An entry
			# with no line (a trigger) gets one of marks, which gathers what
			# it kills.
			last = line_of.get(resolving)
			if last == null:
				last = _add("")
				if last == null:
					return
				line_of[resolving] = last
		else:
			last = _last()
			var fighting := MpnMoveList.COMBAT_STEPS.has(step)
			if last != null and fighting and (last.takes_no_marks or (last.combat and not last.fighters.has(id))):
				last = null
			# In its own step — or, in combat, the fight that names the card,
			# whichever of combat's steps declared it.
			if last != null and last.phase != phase and not (fighting and last.combat):
				last = null
			if last == null or last.own_tag != "" or last.never_marked:
				last = _add("")
				if last == null:
					return
		last.mark(card, symbol, first, by_name, kind == "die")

	## The spell whose permanent [param id], named [param entered], is: a
	## cast of this turn with that stack name whose permanent has not
	## entered. A row that says what it `was` (MPN 0.3) is the cast of that
	## handle or none — a card back from a graveyard is no spell arriving,
	## whatever was cast; a row that says nothing, the latest such cast.
	## Null when there is none: the permanent's entry is told.
	func _cast_of(id: String, entered: String) -> _Action:
		if int(cast_names.get(entered, 0)) <= 0:
			return null
		var was := MpnMoveList._id(_row(id).get("was", ""))
		var cast: _Action = null
		if was != "":
			cast = cast_of.get(was)
			if cast != null and (cast.crossed or cast.spell != entered):
				cast = null
		else:
			var waiting: Array = casts.get(entered, [])
			while cast == null and not waiting.is_empty():
				var top: _Action = waiting.pop_back()
				if not top.crossed:
					cast = top
		if cast != null:
			cast_names[entered] = int(cast_names[entered]) - 1
		return cast

	func _event(kind: String, data: Dictionary) -> void:
		var actor := _tag_of(data.get("player", ""))
		# A player acts: whatever was resolving has resolved.
		if MpnMoveList.ACTS.has(kind):
			resolving = ""
		match kind:
			"land":
				var id := MpnMoveList._id(data.get("object", ""))
				var entering: _Action = owner_of.get(id) if id != "" else null
				if entering != null and entering.land_entering:
					entering.parts = [_arrival(id)]
					entering.land_entering = false
				else:
					_add([_arrival(id)], actor, [id] if id != "" else [])
			"cast", "activate":
				var id := MpnMoveList._id(data.get("object", ""))
				# No object, no entry (R6): its name is "?".
				var entry := MpnMoveList._dict(stack.get(id, {})) if id != "" else {}
				var spell := _stack_name(id) if id != "" else ""
				var said := spell if spell != "" else _name(id)
				var entry_id := MpnMoveList._id(entry.get("id", ""))
				var parts: Array = []
				var arrival: _Arrival = null
				if kind == "activate":
					# An ability's source is a card in play: which one.
					var source := _names_of([_card(id, said)])
					source.lazy = [entry_id]
					parts = ["uses ", source]
				else:
					arrival = _arrival(id, said)
					arrival.ids.append(entry_id)
					parts = [arrival]
				# An absent X is unreported (MPN 0.2), and 0 is never told.
				var x := MpnMoveList._number(entry.get("x"), 0, 0, MpnMoveList.NUMBER_LIMIT)
				if x > 0:
					parts.append(" X=%d" % x)
				var aims := MpnMoveList._list(entry.get("targets", []))
				if not aims.is_empty():
					# The first 32 are read, the others only counted (R1).
					var targets := _Names.new()
					for i in mini(aims.size(), MpnMoveList.LIST_LIMIT):
						targets.items.append(_who(aims[i]))
					targets.more = maxi(aims.size() - MpnMoveList.LIST_LIMIT, 0)
					parts.append(" %s " % MpnMoveList.ARROW)
					parts.append(targets)
				var action := _add(parts, actor, [id] if id != "" else [])
				# The line of its stack entry: what the entry does as it
				# resolves is marked here.
				if entry_id != "" and action != null:
					line_of[entry_id] = action
				if kind == "cast" and spell != "" and action != null:
					action.spell = spell
					action.arrival = arrival
					cast_names[spell] = int(cast_names.get(spell, 0)) + 1
					if not casts.has(spell):
						casts[spell] = []
					(casts[spell] as Array).append(action)
					cast_of[id] = action
			"attack":
				var ids: Array = []
				var attackers: Array = []
				for value in MpnMoveList._list(data.get("objects", [])):
					var id := MpnMoveList._id(value)
					if id != "":
						ids.append(id)
						attackers.append(_card(id))
				if not ids.is_empty():
					var action := _add(["%s " % MpnMoveList.ATTACK, _names_of(attackers, true)], actor, ids)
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
				if last != null and last.blockers != null and attacker != "" and last.blocked_id == attacker \
						and last.phase == phase and last.actor == _actor_tag(actor):
					last.blockers.items.append(_card(blocker))
					last.blocked.items[0] = _card(attacker)
					_fights(blocker, last)
				else:
					var blockers := _names_of([_card(blocker)], true)
					var blocked := _names_of([_card(attacker)])
					var action := _add([blockers, " blocks ", blocked], actor)
					if action != null:
						action.blocked_id = attacker
						action.blockers = blockers
						action.blocked = blocked
						action.combat = true
						_fights(blocker, action)
						_fights(attacker, action)
			"enter":
				var id := MpnMoveList._id(data.get("object", ""))
				var entered := _name(id)
				if _is_land(id):
					if id != "" and owner_of.has(id):
						return      # its play is told
					var action := _add(["+", _arrival(id)], actor, [id] if id != "" else [])
					if action != null:
						action.land_entering = true
				else:
					var cast := _cast_of(id, entered)
					if cast != null:
						# Its cast told it; the cast's line now knows the
						# handle the permanent got.
						cast.crossed = true
						cast.arrival.ids.append(id)
					else:
						_add(["+", _arrival(id)] + _host(id), actor, [id] if id != "" else [])
			"discard":
				_add(["discards ", _arrival(MpnMoveList._id(data.get("object", "")))], actor)
			"draw":
				var draws := MpnMoveList._number(data.get("count", 1), 1, 0, MpnMoveList.NUMBER_LIMIT)
				# The turn's first draw, the active player's in the draw step.
				if not current.is_empty() and draws == 1 and step == "draw" and not first_draw_told \
						and (actor == -1 or actor == int(current[1])):
					first_draw_told = true
					return
				_add("draws %d" % draws, actor)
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
				var saved := _add([_names_of([_card(MpnMoveList._id(data.get("object", "")))]), " regenerates"], actor)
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
				"life":
					_life(data)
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
		# WHICH HANDLES THE MOVE LIST TELLS: every one written for a card a
		# line points at. The line a card arrived on tells the same handle.
		var told := {}
		for turn in turns:
			for action in turn[2]:
				(action as _Action).settle(told)
		var tag_lines: Array = []
		for i in 2:
			tag_lines.append([tags[i], players[i]])
		var started := MpnMoveList.clean(headers.get("Started", ""))
		if started.length() >= 10:
			tag_lines.append(["Date", started.left(10)])
		tag_lines.append(["Result", result if result != "" else "*"])
		var out_turns: Array = []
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
			# One line per action; the same line again in the same step
			# counted on it ("×2"), its count kept apart from the words.
			var lines: Array = []   # [step, words, times]
			for action in turn[2]:
				var said := (action as _Action).render(told)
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
			out_turns.append({"heading": heading, "lines": out, "player": who,
				"label": ("Turn %d" % number) if number > 0 else "Before"})
		return {"tags": tag_lines, "turns": out_turns,
			"result": result if result != "" else "* (unfinished)"}
