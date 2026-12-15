class_name EffectNotes
extends RefCounted
## THE LASTING EFFECTS OF A DUEL, READ OUT AS NOTES — what the 1997 game
## drew as EFFECT CARDS (campaign 2026-12-15, `Show invisible effects`).
##
## The 1997 game made a card for every lasting effect a spell or ability
## left behind. `Duel.hlp`, topic **Effect Card**: *"This card represents
## the result of a card effect. It is for information only; neither player
## can interact with an Effect Card. If an effect affects a particular
## card, the card to which the Effect Card is attached is the one which
## has been affected by that effect. A brief reminder of what effect has
## affected the card is listed on the Effect Card."* [1997]
##
## This engine keeps no such objects: an effect is a row in one of
## [ContinuousEffects]' lists, a count on a [CardInstance], an entry in one
## of [MtgGame]'s delayed queues. This file reads those and says each in
## one line, so a screen can draw them ([EffectCards]). It WRITES NOTHING
## and keeps nothing: every call walks the game as it stands, so a note is
## there exactly as long as its effect is. Public facts only — a face-down
## permanent gets no note (its name may not be said), and a face-down
## source is not named.
##
## A note is `{kind, title, text, source, host, player}`:
##  * `title` — the 1997 effect card's title for the family, the original
##    card data's own words (`PowerUp Effect` on 38 cards, `Weakness
##    Effect` 9, `Ability Effect` 13, `Combat Effect` 9, `Death Effect` 2)
##    [1997]; ours where
##    1997 had no such effect ([constant REGENERATION]); and for a delayed
##    trigger its source's own name, which is what the original falls back
##    to for a card with no title of its own.
##  * `text` — the brief reminder, in the 1997 effect texts' voice
##    (`Target creature gains +3/+3 until end of turn.`) [1997].
##  * `source` — the name of the card it came from, "" when it may not be
##    said or the engine kept none.
##  * `host` — the id of the permanent it sits on, -1 for none; `player`
##    — the seat that controls it (a permanent's controller, or the
##    controller of the spell or ability that left it waiting).
##
## WHAT IS READ — the first slice (the owner's pick, 2026-12-15):
##  1. pumps and weakenings ([member ContinuousEffects._floating]);
##  2. abilities granted until end of turn or combat — keywords, landwalk,
##     protection, rampage (the same rows' keywords,
##     [member ContinuousEffects._keyword_grants], `_landwalk_grants`,
##     `_protection_grants`, `_rampage_grants`);
##  3. regeneration shields a spell or ability raised
##     ([member CardInstance.regeneration_sources]);
##  4. destruction at end of turn ([method MtgGame.pool_doom_of]);
##  5. delayed triggers with no permanent under them
##     ([member MtgGame.delayed_triggers], `_end_step_actions`,
##     `_cleanup_actions`, `_end_step_tokens`).
##
## WHAT IS NOT READ YET (left for later; the duel screen's marker and its
## docs/ROADMAP.md row are [EffectCards]'): abilities LOST, a set base
## power and toughness, changed colors, a creature's combat-damage
## prevention, a power/toughness switch, cannot-regenerate, does-not-untap,
## must-attack and cannot-attack, destruction at END OF COMBAT, extra turns,
## Fog; animated lands and artifacts, type changes, effects that outlive
## their source (floating statics), granted activated abilities, damage
## immunities, block restrictions, play and activation bans, flash
## permissions, control until end of turn, the death and damage watches,
## next-main-phase and untap-step actions, redirects and destruction
## shields. A player's damage shields are not effect cards at all: the
## portrait's shield chip tells them ([method MtgGame.player_damage_effects]).
## NOT BUILT, on purpose: the second 1997 family, the bookkeeping cards of
## a permanent's own standing rules (`Invisible Effect`).

## 1997's own titles. [1997]
const POWER_UP := "PowerUp Effect"
const WEAKNESS := "Weakness Effect"
const ABILITY := "Ability Effect"
## Two of the engine's keywords are no ability a creature "gains" in words:
## unblockable and must-attack. 1997 titled both `Combat Effect` (Dwarven
## Warriors: `Target creature is unblockable until end of turn.`).
const COMBAT := "Combat Effect"
const DEATH := "Death Effect"
## Ours: 1997 knew no shield (regeneration answered at the moment itself).
const REGENERATION := "Regeneration Effect"
## A delayed trigger whose source may not be named.
const NAMELESS := "Effect"


## Every note on the table: the permanents' first, then each seat's.
static func all(game: MtgGame) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if game == null:
		return out
	for inst in game.all_battlefield():
		out.append_array(on_permanent(game, inst))
	for pid in game.players.size():
		out.append_array(loose(game, pid))
	return out


## The notes that sit on [param inst] — what its effect cards say.
static func on_permanent(game: MtgGame, inst: CardInstance) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if game == null or inst == null or inst.zone != Mtg.Zone.BATTLEFIELD \
			or inst.face_down:
		return out
	var who := inst.data.card_name
	var fx := game.continuous
	# 1 + 2. A REPEATABLE PUMP IS ONE NOTE THAT COUNTS UP, as the 1997
	# effect text did (`Shivan Dragon gains +|n/+0 until end of turn.`,
	# `|n` the running count) [1997]: the rows one named source left on this
	# permanent, with the same abilities and the same end, are added up.
	var pumps: Array[Dictionary] = []
	for row in fx._floating:
		if int(row["instance_id"]) != inst.id:
			continue
		var joined := false
		for kept in pumps:
			if String(kept.get("src", "")) != "" and kept.get("src", "") == row.get("src", "") \
					and kept["keywords"] == row["keywords"] and _until(kept) == _until(row):
				kept["power"] = int(kept["power"]) + int(row["power"])
				kept["toughness"] = int(kept["toughness"]) + int(row["toughness"])
				joined = true
				break
		if not joined:
			pumps.append(row.duplicate())
	for row in pumps:
		var power := int(row["power"])
		var toughness := int(row["toughness"])
		var words := _gained(row["keywords"])
		if power != 0 or toughness != 0:
			# 1997's two verbs: a creature GAINS a bonus and GETS a penalty
			# (`gains +3/+3`, `gets -2/-0`). A penalty that comes with an
			# ability is 1997's `Ability Effect` — the owner's own reference
			# card, Urza's Avenger: `Urza's Avenger gets -|n/-|n and gains
			# |a until end of turn.` — a bonus with one stays a `PowerUp
			# Effect` (Berserk). [1997]
			var up := power >= 0 and toughness >= 0
			var title := POWER_UP if up else (WEAKNESS if words.is_empty() else ABILITY)
			var also := "" if words.is_empty() \
				else " and %s%s" % ["" if up else "gains ", _list(words)]
			out.append(_note(&"pump", title,
				"%s %s %s/%s%s%s." % [who, "gains" if up else "gets",
					_signed(power, up), _signed(toughness, up), also, _until(row)],
				row, inst))
		elif not words.is_empty():
			out.append(_note(&"ability", ABILITY,
				"%s gains %s%s." % [who, _list(words), _until(row)], row, inst))
		out.append_array(_combat_notes(who, row, inst))
	for row in fx._keyword_grants:
		if int(row["instance_id"]) != inst.id:
			continue
		var words := _gained(row["keywords"])
		if not words.is_empty():
			out.append(_note(&"ability", ABILITY,
				"%s gains %s%s." % [who, _list(words), _until(row)], row, inst))
		out.append_array(_combat_notes(who, row, inst))
	for row in fx._landwalk_grants:
		if int(row["instance_id"]) == inst.id and not (row["types"] as Array).is_empty():
			var walks: Array = (row["types"] as Array).map(
				func(t: Variant) -> String: return String(t) + "walk")
			out.append(_note(&"ability", ABILITY,
				"%s gains %s%s." % [who, _list(walks), _until(row)], row, inst))
	for row in fx._protection_grants:
		if int(row["instance_id"]) == inst.id and int(row["colors"]) != 0:
			out.append(_note(&"ability", ABILITY, "%s gains protection from %s%s." % [
				who, _colors(int(row["colors"])), _until(row)], row, inst))
	for row in fx._rampage_grants:
		if int(row["instance_id"]) == inst.id:
			out.append(_note(&"ability", ABILITY, "%s gains rampage %d%s." % [
				who, int(row["amount"]), _until(row)], row, inst))
	# 3. REGENERATION SHIELDS, one note a source: the shields a spell or an
	# ability raised carry its name; a shield with no entry is a
	# permanent's own standing rule and gets no card.
	var raised := {}   # source name -> how many shields
	var order: Array[String] = []
	for index in inst.regeneration_shields:
		if not inst.regeneration_sources.has(index):
			continue
		var from := String(inst.regeneration_sources[index])
		if not raised.has(from):
			raised[from] = 0
			order.append(from)
		raised[from] = int(raised[from]) + 1
	for from in order:
		var count := int(raised[from])
		out.append(_plain(&"regeneration", REGENERATION,
			"The next time %s would be destroyed this turn, it regenerates instead." % who
				if count == 1 else
			"The next %d times %s would be destroyed this turn, it regenerates instead." % [
				count, who],
			from, inst.id, inst.controller_id))
	# 4. DESTRUCTION AT END OF TURN (Stone Giant's throw, Berserk's price).
	var doom := game.pool_doom_of(inst)
	if not doom.is_empty() and String(doom["at"]) == "end":
		var origin: Dictionary = game._doom_origins.get("e%d" % inst.id, {})
		out.append(_plain(&"doom", DEATH,
			"%s is %s at end of turn." % [who,
				"sacrificed" if bool(doom["sacrifice"]) else "destroyed"],
			_public_name(origin.get("source")), inst.id,
			int(origin.get("controller", inst.controller_id))))
	return out


## The notes with no permanent under them, for seat [param pid]: the
## delayed triggers that seat's spells and abilities left waiting.
static func loose(game: MtgGame, pid: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if game == null or pid < 0 or pid >= game.players.size():
		return out
	for entry in game.delayed_triggers:
		if int(entry.get("controller", -1)) == pid:
			out.append(_waiting(entry, String(entry.get("desc", "")), pid))
	for entry in game._end_step_actions:
		# One with no source is the stackless form: it is no trigger of
		# anybody's and has nothing to be drawn as.
		if int(entry.get("controller", -1)) == pid and entry.get("source") != null:
			out.append(_waiting(entry, String(entry.get("desc", "")), pid))
	for entry in game._cleanup_actions:
		if int(entry.get("controller", -1)) == pid and entry.get("source") != null:
			out.append(_waiting(entry, String(entry.get("desc", "")), pid))
	for entry in game._end_step_tokens:
		if int(entry.get("controller", -1)) == pid:
			var token: CardData = entry.get("data")
			# 1997's own line (Rukh Egg's `Rukh Effect`). [1997]
			out.append(_waiting(entry, "Put a %s token into play at end of turn." % [
				token.card_name if token != null else "creature"], pid))
	return out


## The keywords of [param list] a creature gains in words ("flying").
static func _gained(list: Variant) -> Array:
	var out: Array = []
	for k in (list as Array):
		if int(k) not in [Mtg.Keyword.UNBLOCKABLE, Mtg.Keyword.MUST_ATTACK]:
			out.append(_keyword(k))
	return out


## The notes of [param row]'s two keywords that are no gained ability
## ([constant COMBAT]).
static func _combat_notes(who: String, row: Dictionary, inst: CardInstance) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Array = row["keywords"]
	if list.has(Mtg.Keyword.UNBLOCKABLE):
		out.append(_note(&"ability", COMBAT,
			"%s is unblockable%s." % [who, _until(row)], row, inst))
	if list.has(Mtg.Keyword.MUST_ATTACK):
		out.append(_note(&"ability", COMBAT,
			"%s attacks if able%s." % [who, _until(row)], row, inst))
	return out


static func _waiting(entry: Dictionary, text: String, pid: int) -> Dictionary:
	var name := _public_name(entry.get("source"))
	return _plain(&"delayed", name if name != "" else NAMELESS, text, name, -1, pid)


static func _note(kind: StringName, title: String, text: String, row: Dictionary,
		inst: CardInstance) -> Dictionary:
	return _plain(kind, title, text, String(row.get("src", "")), inst.id,
		inst.controller_id)


static func _plain(kind: StringName, title: String, text: String, source: String,
		host: int, player: int) -> Dictionary:
	return {"kind": kind, "title": title, "text": text, "source": source,
		"host": host, "player": player}


## A source's name as the table may say it: "" for none and for a
## face-down one (CR 708.2 — the notes are drawn for both seats).
static func _public_name(source: Variant) -> String:
	var card := source as CardInstance
	return "" if card == null or card.face_down else card.data.card_name


## `+3` / `-2`, and a zero in the sign of the note it stands in (`+0` on a
## bonus, `-0` on a penalty — 1997's `gets -2/-0`).
static func _signed(n: int, up: bool) -> String:
	if n != 0:
		return "%+d" % n
	return "+0" if up else "-0"


static func _until(row: Dictionary) -> String:
	if bool(row.get("until_combat", false)):
		return " until end of combat"
	if int(row.get("lasts", ContinuousEffects.Duration.END_OF_TURN)) \
			== ContinuousEffects.Duration.END_OF_TURN:
		return " until end of turn"
	return ""


static func _keyword(k: Variant) -> String:
	var names := Mtg.Keyword.keys()
	var at := int(k)
	if at < 0 or at >= names.size():
		return "an ability"
	return String(names[at]).to_lower().replace("_", " ")


static func _colors(mask: int) -> String:
	var words: Array = []
	for color in Mtg.WUBRG:
		if (mask & color) != 0:
			words.append(String(Mtg.COLOR_NAMES[color]).to_lower())
	return _list(words) if not words.is_empty() else "colorless"


static func _list(words: Array) -> String:
	if words.size() <= 1:
		return "" if words.is_empty() else String(words[0])
	var head := words.slice(0, words.size() - 1)
	return ", ".join(PackedStringArray(head)) + " and " + String(words[words.size() - 1])
