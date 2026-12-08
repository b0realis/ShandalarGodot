class_name ChallengeCode
extends RefCounted
## A CHALLENGE CODE (the owner, 2026-12-06: "A shareable challenge code
## (seed plus handicaps)"): one line of letters and digits a player copies
## from the Embark's Handicap window and a friend pastes there to set out on
## the same challenge. [ours]
##
## WHAT IT HOLDS: the world's seed (as typed — [method
## AdventureSetup.parse_seed] makes the same world of it), the hero's color
## and the difficulty (the world is made from those too, [method
## WorldGenerator.generate]), Ironman, and the handicaps ([Handicaps]). Not
## the hero, the Campaign Settings or the packs: those stay each player's
## own.
##
## HOW IT IS WRITTEN ([method encode]): a few bytes —
##   0      the version ([constant VERSION]);
##   1      the difficulty (bits 0–1), Ironman (bit 2), the hero's color
##          (bits 3–5, its place in [constant AdventurePlayer.COLORS]);
##   2–3    the handicaps' flags, a bit each in [constant FLAG_BITS]'s order
##          (low byte first);
##   4      the deck's colors (bits 0–2, their place in [constant
##          DECK_COLORS]); bit 7 when the player's own list follows, bit 6
##          when it is deflated;
##   5      the seed's length in bytes, then the seed (UTF-8);
##   then, with a list: the names one a line (UTF-8), their length (3
##          bytes) first — or, when that is shorter, deflated: the words'
##          length, the deflated length (3 bytes each) and the deflated;
##   last 2 a check: the first two bytes of the SHA-256 of all before —
## then [constant PREFIX] and Crockford's base 32 in groups of four, so a
## code reads aloud and survives a chat: "SHC-0G4M-…". Read back ([method
## read]) case-blind, the dashes and spaces skipped (a chat's or a web
## page's no-break spaces, long dashes and invisible spaces with them,
## [constant SEPARATORS]), O read as 0 and I or L as 1; anything that does
## not check out is no code at all — a pasted code is a stranger's words,
## read as any outside file is.
##
## A NEW HANDICAP takes the next bit at the END of [constant FLAG_BITS]: a
## code made before it still reads the same.

const PREFIX := "SHC"
const VERSION := 1
## The handicaps' flags, a bit each, in this order forever.
const FLAG_BITS: Array[String] = [Handicaps.BAZAAR_ONE, Handicaps.NO_POWER_NINE,
	Handicaps.NO_HYPNOTIC_SPECTER, Handicaps.NO_DARK_RITUAL, Handicaps.MOST_60, Handicaps.ONE_COPY,
	Handicaps.PAUPER, Handicaps.PEASANT, Handicaps.NO_ANTE_CARDS, Handicaps.NO_MULLIGANS]
## The deck's colors by number: none, the five, colorless.
const DECK_COLORS: Array[String] = ["", "white", "blue", "black", "red", "green", Handicaps.COLORLESS]
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const GROUP := 4
## The longest code read, in letters (a list of a thousand long names,
## deflated, is well under it).
const LONGEST := 120000
## The most bytes a list's words may unpack to (a thousand names of
## [constant Handicaps.NAME_MOST] characters, each up to four bytes).
const LIST_BYTES_MOST := Handicaps.EXCLUDED_MOST * (Handicaps.NAME_MOST * 4 + 1)

## The marks a chat or a web page puts between the groups in place of a
## plain dash or space (the bug campaign of 2026-12-07): the no-break,
## narrow, figure and thin spaces, the hyphens, dashes and the minus sign,
## the soft hyphen and the invisible zero-width ones — read as a space.
const SEPARATORS: Array[String] = ["\u00A0", "\u202F", "\u2007", "\u2009", "\u2010", "\u2011",
	"\u2012", "\u2013", "\u2014", "\u2015", "\u2212", "\u00AD", "\u200B", "\u200C", "\u200D",
	"\u2060", "\uFEFF"]

## Why a code was not taken ([method read]'s `why`).
const NOT_A_CODE := "That is not a challenge code: check that it was copied whole."
const NEWER := "That challenge code was made by a newer version of the game."


## THE CODE OF [param setup]'s challenge: its seed, color, difficulty,
## Ironman and handicaps.
static func of(setup: AdventureSetup) -> String:
	return encode(setup.seed_text, setup.color, setup.difficulty, setup.ironman, setup.handicaps)


## THE CODE of a challenge: seed [param seed_text] (cleaned as the Embark
## keeps it, [method AdventureSetup.clean_seed]), hero color [param color],
## [param difficulty], [param ironman] and [param handicaps] (cleaned).
static func encode(seed_text: String, color: String, difficulty: int, ironman: bool,
		handicaps: Dictionary) -> String:
	var chosen := Handicaps.cleaned(handicaps)
	var bytes := PackedByteArray()
	bytes.append(VERSION)
	var hue := maxi(AdventurePlayer.COLORS.find(color), 0)
	bytes.append((clampi(difficulty, 0, 3)) | (4 if ironman else 0) | (hue << 3))
	var flags := 0
	for i in FLAG_BITS.size():
		if Handicaps.on(chosen, FLAG_BITS[i]):
			flags |= 1 << i
	bytes.append(flags & 0xFF)
	bytes.append((flags >> 8) & 0xFF)
	var names := Handicaps.excluded(chosen)
	var deck := maxi(DECK_COLORS.find(Handicaps.deck_color(chosen)), 0)
	var words := "\n".join(PackedStringArray(names)).to_utf8_buffer()
	var packed := words.compress(FileAccess.COMPRESSION_DEFLATE) if not names.is_empty() else PackedByteArray()
	var deflated := packed.size() + 3 < words.size()
	bytes.append(deck | (0x80 if not names.is_empty() else 0) | (0x40 if deflated else 0))
	var seed_bytes := AdventureSetup.clean_seed(seed_text).to_utf8_buffer()
	bytes.append(seed_bytes.size())
	bytes.append_array(seed_bytes)
	if deflated:
		bytes.append_array(_u24(words.size()))
		bytes.append_array(_u24(packed.size()))
		bytes.append_array(packed)
	elif not names.is_empty():
		bytes.append_array(_u24(words.size()))
		bytes.append_array(words)
	bytes.append_array(_check(bytes))
	return _written(bytes)


## A CODE READ: `{seed_text, color, difficulty, ironman, handicaps}` — or
## `{why}` ([constant NOT_A_CODE], [constant NEWER]) when [param code] is
## none.
static func read(code: String) -> Dictionary:
	var bytes := _bytes_of(code)
	if bytes.size() < 8:
		return {"why": NOT_A_CODE}
	var body := bytes.slice(0, bytes.size() - 2)
	if _check(body) != bytes.slice(bytes.size() - 2):
		return {"why": NOT_A_CODE}
	if body[0] != VERSION:
		return {"why": NEWER if body[0] > VERSION else NOT_A_CODE}
	var hue := (body[1] >> 3) & 7
	if hue >= AdventurePlayer.COLORS.size() or body[1] & 0xC0 != 0:
		return {"why": NOT_A_CODE}
	var flags := body[2] | (body[3] << 8)
	# A handicap this version does not know (a newer game's next bit): the
	# code is refused, not taken without it.
	if flags >> FLAG_BITS.size() != 0:
		return {"why": NEWER}
	var deck := body[4] & 7
	if deck >= DECK_COLORS.size() or body[4] & 0x38 != 0 or (body[4] & 0xC0) == 0x40:
		return {"why": NOT_A_CODE}
	var at := 6
	var seed_size := body[5]
	if at + seed_size > body.size():
		return {"why": NOT_A_CODE}
	var seed_text := body.slice(at, at + seed_size).get_string_from_utf8()
	at += seed_size
	var handicaps := {}
	for i in FLAG_BITS.size():
		if flags & (1 << i):
			handicaps[FLAG_BITS[i]] = true
	if deck > 0:
		handicaps[Handicaps.COLORS] = DECK_COLORS[deck]
	if body[4] & 0x80:
		var deflated := body[4] & 0x40 != 0
		if at + (6 if deflated else 3) > body.size():
			return {"why": NOT_A_CODE}
		var words_size := _read_u24(body, at)
		var packed_size := _read_u24(body, at + 3) if deflated else words_size
		at += 6 if deflated else 3
		if words_size <= 0 or words_size > LIST_BYTES_MOST or at + packed_size != body.size():
			return {"why": NOT_A_CODE}
		var words := body.slice(at, at + packed_size)
		if deflated:
			# Empty when the bytes are no deflate stream (decompress would keep
			# a buffer of the size asked for whatever it held).
			words = words.decompress_dynamic(words_size, FileAccess.COMPRESSION_DEFLATE)
		if words.size() != words_size:
			return {"why": NOT_A_CODE}
		handicaps[Handicaps.EXCLUDED] = Array(words.get_string_from_utf8().split("\n", false))
		at += packed_size
	if at != body.size():
		return {"why": NOT_A_CODE}
	return {"seed_text": AdventureSetup.clean_seed(seed_text), "color": AdventurePlayer.COLORS[hue],
		"difficulty": body[1] & 3, "ironman": body[1] & 4 != 0, "handicaps": Handicaps.cleaned(handicaps)}


## [param code] WRITTEN AS THE GAME WRITES IT ([method encode]'s letters:
## capitals, one dash between the groups) when it reads as a code ([method
## read]); "" when it does not. A code pasted from a chat — lower case, its
## dashes long or its spaces odd — goes in the Handicap window's box this
## way, so that box only ever lays out the code's own letters (the
## robustness campaign of 2026-12-07, RS-1).
static func tidy(code: String) -> String:
	if read(code).has("why"):
		return ""
	return _written(_bytes_of(code))


## [param taken] ([method read]'s, a code that checked out) put on [param
## setup]: the seed, the color, the difficulty, Ironman and the handicaps
## ([method handicaps_of]).
static func take(setup: AdventureSetup, taken: Dictionary) -> void:
	setup.seed_text = String(taken["seed_text"])
	setup.color = String(taken["color"])
	setup.difficulty = int(taken["difficulty"])
	setup.ironman = bool(taken["ironman"])
	setup.handicaps = handicaps_of(taken)


## The handicaps [method take] puts on the setup from [param taken]: the
## player's list keeps only cards that are not lands, as the window's own
## picker does.
static func handicaps_of(taken: Dictionary) -> Dictionary:
	var chosen := (taken["handicaps"] as Dictionary).duplicate(true)
	if chosen.has(Handicaps.EXCLUDED):
		var kept: Array[String] = []
		for card_name in Handicaps.excluded(chosen):
			if CardRegistry.has_card(card_name) and CardRegistry.get_card(card_name).is_land():
				continue
			kept.append(card_name)
		chosen[Handicaps.EXCLUDED] = kept
	return Handicaps.cleaned(chosen)


## A code taken, in words: "World seed 143507, red, Wizard, Ironman; One
## color: red · Pauper."
static func said(taken: Dictionary) -> String:
	var level := int(taken["difficulty"])
	var parts: Array[String] = []
	var seed_text := String(taken["seed_text"])
	parts.append("World seed %s" % seed_text if seed_text != "" else "A new world")
	parts.append(String(taken["color"]))
	parts.append(String(AdventureSetup.DIFFICULTIES[level]) if level < AdventureSetup.DIFFICULTIES.size() else str(level))
	if bool(taken["ironman"]):
		parts.append("Ironman")
	return "%s; %s." % [", ".join(parts), Handicaps.summary(taken["handicaps"])]


# ------------------------------------------------------------ the letters --

static func _written(bytes: PackedByteArray) -> String:
	var letters := PackedStringArray()
	var buffer := 0
	var bits := 0
	for byte in bytes:
		buffer = (buffer << 8) | byte
		bits += 8
		while bits >= 5:
			bits -= 5
			letters.append(ALPHABET[(buffer >> bits) & 31])
		buffer &= (1 << bits) - 1
	if bits > 0:
		letters.append(ALPHABET[(buffer << (5 - bits)) & 31])
	var groups := PackedStringArray([PREFIX])
	for i in range(0, letters.size(), GROUP):
		groups.append("".join(letters.slice(i, i + GROUP)))
	return "-".join(groups)


static func _bytes_of(code: String) -> PackedByteArray:
	var out := PackedByteArray()
	if code.length() > LONGEST:
		return out
	var text := code
	for mark in SEPARATORS:
		text = text.replace(mark, " ")
	text = text.strip_edges().to_upper()
	if text.begins_with(PREFIX):
		text = text.substr(PREFIX.length())
	var buffer := 0
	var bits := 0
	for ch in text:
		if ch == "-" or ch == " " or ch == "\n" or ch == "\r" or ch == "\t":
			continue
		var letter := ch
		if letter == "O":
			letter = "0"
		elif letter == "I" or letter == "L":
			letter = "1"
		var value := ALPHABET.find(letter)
		if value < 0:
			return PackedByteArray()
		buffer = (buffer << 5) | value
		bits += 5
		if bits >= 8:
			bits -= 8
			out.append((buffer >> bits) & 0xFF)
			buffer &= (1 << bits) - 1
	return out


static func _check(bytes: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().slice(0, 2)


static func _u24(value: int) -> PackedByteArray:
	return PackedByteArray([value & 0xFF, (value >> 8) & 0xFF, (value >> 16) & 0xFF])


static func _read_u24(bytes: PackedByteArray, at: int) -> int:
	return bytes[at] | (bytes[at + 1] << 8) | (bytes[at + 2] << 16)
