class_name IronmanDuels
extends RefCounted
## IRONMAN'S DUEL LEFT UNFINISHED, SETTLED AS LOST ([Ironman]; the owner,
## 2026-12-05). As an Ironman duel begins, the save is written with it
## marked ([member AdventurePlayer.duel_under_way], [method
## Ironman.begin_duel]); its result applied, the mark goes. A save that
## opens still marked — the game was left for the main menu, closed or
## crashed during the duel — settles that duel here as the loss it is, by
## the loss's own way for its kind, before anything else is shown ([method
## WorldScreen._ready]):
##  - [constant MEETING] a creature met on the road (a besieger, a quest's
##    creature, a henchman): the stake lost ([method DuelSpoils.settle]
##    without a report: a concession), the slot spent, a besieged town
##    falling ([method WorldScreen._after_meeting]);
##  - [constant LAIR] a lair's duel: the next-duel gifts spent ([method
##    LairDuels.settle]); the lair was spent as it was entered, its reward
##    forfeit;
##  - [constant RULED] a town a wizard rules: the stake lost ([method
##    RuledTowns.settle]);
##  - [constant ROOM] a room of a dungeon or a castle (its wizard's too): the
##    room lost ([method DungeonDuels.settle]) and the hero out, the
##    dungeon moved or the castle's retaliation begun ([method
##    WorldScreen._board_done]);
##  - [constant REGION] / [constant SITE] a plugin's duel: the gifts spent,
##    the plugin's own loss applied when the plugin is there.
## The final battle has its own ("One life", [method FinalBattle.on_load]).
##
## A DUEL ALREADY DECIDED (the bug pass of 2026-12-06): the place's result
## is written into the mark as it is applied ([method Ironman.end_duel]),
## so a game that ends before the place's own save opens with the mark's
## [code]outcome[/code] — the spoils already in the save — and the place is
## finished with it ([method _finish]): a meeting's end with its result, a
## room's board left (the castle's wizard beaten first when he was), a lair
## and a ruled town at rest. Only a duel left undecided is lost.
## WHAT STILL WAITED IS ASKED AGAIN (the owner, 2026-12-06: "Ironman - yes
## reopen fix!"): a meeting's win whose cards-or-clue question or card pick
## was open — the mark's `open`, written with the win and again as each is
## answered ([method Ironman.keep_result]) — reopens at its win's pages
## ([method WorldScreen.reopen_meeting]); a castle's wizard beaten offers
## his three picks again ([method WorldScreen.reopen_castle_win]). A crash, a
## phone's system ending the paused game, or a castle closed at its picks
## no longer loses the cards drawn, the clue, the amulet, the reward or the
## picks.
## A DUEL DECIDED BUT NOT YET APPLIED (campaign 2026-12-07, ironman 4; the
## owner: "a duel already decided keeps its result"): as a held duel ends,
## its report is written into the mark as `decided` ([method
## Ironman.decide], [method WorldDuels._keep_decided]) while the End of
## Duel window is still up; the holder applies the result as the window
## closes. A game that ends before — a crash, a kill, a power cut — opens
## with the mark's `decided` and no `outcome`: the result is applied here,
## the place's own way ([method _decided]), and the place finished with it
## as above — never settled as a loss. Once: the save holding `decided`
## holds nothing of the result yet, and every save after the result is
## applied holds its `outcome` or no mark at all. A creature's riddle under
## Ironman is marked as a duel is (the record's `riddle`): left
## unanswered it counts as answered wrong — the stake lost.

const MEETING := "meeting"
const LAIR := "lair"
const RULED := "ruled"
const ROOM := "room"
const REGION := "region"
const SITE := "site"


## THE SAVE OF [param node]'s world for Ironman's moments ([method
## Ironman.begin_duel], [method Ironman.decide], [method Ironman.end_duel],
## [method Ironman.keep_result]): handed to the save's worker as the world's
## other moments are ([method WorldScreen.autosave_later]; the smoothness
## campaign of 2026-12-07: each was a whole save on the thread that draws,
## 14–55 ms a click with a long campaign's hero) — this moment's adventure,
## the same file and bytes, in order, written at once where no worker
## writes. A holder with no worker saves at once ([method
## WorldScreen.autosave]); none without either.
static func save_of(node: Node) -> Callable:
	if node == null:
		return Callable()
	if node.has_method(&"autosave_later"):
		return Callable(node, &"autosave_later")
	return Callable(node, &"autosave") if node.has_method(&"autosave") else Callable()


## A MEETING'S DUEL BEGINS: what settles it lost ([param meeting], the
## meeting's own record: the stake and the slot).
## The creature's stakes and the deck swapped in (`creature_ante`,
## `swap_row`) settle a duel decided as the game ended ([method _decided]).
static func meeting_record(meeting: Dictionary) -> Dictionary:
	return {"kind": MEETING, "slot": int(meeting.get("slot", -1)), "row": int(meeting.get("row", 0)),
		"color": int(meeting.get("color", 1)), "hero_ante": Array(meeting.get("hero_ante", [])),
		"hero_ante_at": Array(meeting.get("hero_ante_at", [])), "special": bool(meeting.get("special", false)),
		"strength": int(meeting.get("strength", 0)), "creature_ante": Array(meeting.get("creature_ante", [])),
		"swap_row": int(meeting.get("swap_row", 0))}


## THE DUEL LEFT UNFINISHED in [param player]'s save SETTLED AS LOST on
## [param screen], the world just opened; the mark gone, the world saved
## (each kind's own way), a line said. False when there was none.
static func settle(screen: Node, player: AdventurePlayer) -> bool:
	if not Ironman.on(player) or player.duel_under_way.is_empty():
		return false
	var record := cleaned(player.duel_under_way)
	player.duel_under_way = {}
	if record.has("outcome"):
		return _finish(screen, player, record)
	# Decided as the game ended: applied now, then finished (the class doc).
	if record.has("decided"):
		var report := report_from(record.get("decided"))
		record.erase("decided")
		if report != null and _decided(screen, player, record, report):
			return true
	# A record whose parts are not what they should be (a save edited by
	# hand) is no reason to fail here: the plain loss.
	for part in ["setup", "met", "run", "place"]:
		if record.has(part) and not record[part] is Dictionary:
			record = {"kind": ""}
			break
	var kind := String(record.get("kind", ""))
	# A riddle left unanswered: answered wrong, the stake lost ([method
	# CreatureMeeting.riddle_answered]) — no duel, none lost in the journal.
	if kind == MEETING and record.get("riddle", false) == true:
		player.log_event("ironman", Ironman.RIDDLE_LOST, {"won": false, "ironman": true})
		var asked := {"hero_ante": record.get("hero_ante", []), "hero_ante_at": record.get("hero_ante_at", []),
			"row": int(record.get("row", -1))}
		if not asked["hero_ante"] is Array or not asked["hero_ante_at"] is Array:
			asked = {}
		_say(screen, CreatureMeeting.riddle_answered(player, asked, false), Ironman.RIDDLE_LOST)
		if screen.has_method(&"_after_meeting"):
			screen.call(&"_after_meeting", WorldCreatures.NO_DUEL, int(record.get("slot", -1)))
		elif screen.has_method(&"autosave"):
			screen.call(&"autosave")
		return true
	# The loss in the journal once: a meeting's, a room's and a region's own
	# settling logs the duel lost, so this line is a note there.
	player.log_event("duel" if kind in [LAIR, RULED, SITE, ""] else "ironman", Ironman.DUEL_LOST,
		{"won": false, "ironman": true})
	match kind:
		MEETING:
			var meeting := {"row": int(record.get("row", 0)), "color": int(record.get("color", 1)),
				"hero_ante": record.get("hero_ante", []), "hero_ante_at": record.get("hero_ante_at", []),
				"conceded": true, "special": record.get("special", false) == true,
				"strength": int(record.get("strength", 0))}
			var spoils := DuelSpoils.settle(player, meeting, null)
			_say(screen, spoils.get("lost", []))
			if screen.has_method(&"_after_meeting"):
				screen.call(&"_after_meeting", WorldCreatures.LOST, int(record.get("slot", -1)))
				return true
			if screen.has_method(&"autosave"):
				screen.call(&"autosave")
			return true
		LAIR:
			LairDuels.settle(player, record.get("setup", {}), null, true)
		RULED:
			var outcome := RuledTowns.settle(player, record.get("met", {}), null, true)
			_say(screen, outcome.get("lost", []))
			player.monster_timer |= 0x1F
			if screen.has_method(&"autosave"):
				screen.call(&"autosave")
			return true
		ROOM:
			var setup: Dictionary = record.get("setup", {})
			var out := DungeonDuels.settle(player, record.get("run", {}), setup, null, true)
			_say(screen, out.get("lost", []))
			var castle := bool(setup.get("castle", false))
			var result := {"beaten": false, "booted": castle and not bool(setup.get("final", false))}
			if screen.has_method(&"_board_done"):
				screen.call(&"_board_done", result, record.get("place", {}), int(setup.get("index", -1)))
				return true
		REGION:
			player.clear_duel_gifts()
			var region: Variant = AdventureExpansions.provider(String(record.get("id", "")))
			if region != null and region.has_method(&"say"):
				player.log_event("duel", String(region.call(&"say", "duel.lost_log", {"foe": "", "region": ""})), {"won": false})
			else:
				# Its plugin gone: the loss counted all the same (the bug
				# campaign of 2026-12-06).
				player.log_event("duel", Ironman.DUEL_LOST, {"won": false, "ironman": true})
			WorldCreatures.clear_crowd(player, -1)
		SITE:
			player.clear_duel_gifts()
			var sites := AdventureSites.provider(String(record.get("id", "")))
			if sites != null:
				sites.duel_end(player, String(record.get("site", "")), String(record.get("action", "")), false,
					int(record.get("cost", 0)))
			WorldCreatures.clear_crowd(player, -1)
		_:
			player.clear_duel_gifts()
	_say(screen, [])
	if screen.has_method(&"autosave"):
		screen.call(&"autosave")
	return true


## THE DUEL DECIDED BEFORE THE GAME ENDED ([param record]'s `outcome`): the
## place finished with its result — nothing settled again, the spoils in
## the save already.
static func _finish(screen: Node, player: AdventurePlayer, record: Dictionary) -> bool:
	var outcome := String(record.get("outcome", ""))
	var hud: Variant = screen.get(&"hud")
	if hud is Object and (hud as Object).has_method(&"say"):
		(hud as Object).call(&"say", Ironman.RIDDLE_KEPT if record.get("riddle", false) == true else Ironman.DUEL_KEPT)
	match String(record.get("kind", "")):
		MEETING:
			# A win whose question or pick still waited: asked again, the
			# meeting's pane at its win's pages ([method
			# WorldScreen.reopen_meeting]); else finished as it stands.
			if record.get("open") is Dictionary and screen.has_method(&"reopen_meeting") \
					and bool(screen.call(&"reopen_meeting", record)):
				return true
			if screen.has_method(&"_after_meeting"):
				screen.call(&"_after_meeting", int(outcome), int(record.get("slot", -1)))
				return true
		RULED:
			if int(outcome) == WorldEncounters.GAME_OVER and screen.has_method(&"show_end"):
				screen.call(&"show_end", Array(CreatureMeeting.NO_ANTE))
				return true
			player.monster_timer |= 0x1F
		ROOM:
			var setup: Dictionary = record.get("setup", {}) if record.get("setup") is Dictionary else {}
			var place: Dictionary = record.get("place", {}) if record.get("place") is Dictionary else {}
			var castle := bool(setup.get("castle", false))
			var index := int(setup.get("index", -1))
			var result := {"beaten": false, "booted": false}
			match outcome:
				DungeonDuels.GAME_OVER:
					result = {"game_over": true}
				DungeonDuels.THROWN_OUT, DungeonDuels.LEFT:
					result["booted"] = castle and not bool(setup.get("final", false))
				DungeonDuels.BEATEN:
					# The wizard beaten: his castle taken now, then his three
					# picks offered again ([method WorldScreen.reopen_castle_win];
					# the owner, 2026-12-06: "Ironman - yes reopen fix!" — they
					# were lost with the game), then out by the door.
					result["beaten"] = true
					if castle and index >= 0:
						var won := CastleWin.beat(player, index)
						if screen.has_method(&"reopen_castle_win") \
								and bool(screen.call(&"reopen_castle_win", won, result, place, index)):
							return true
			if screen.has_method(&"_board_done"):
				screen.call(&"_board_done", result, place, index)
				return true
	if screen.has_method(&"autosave"):
		screen.call(&"autosave")
	return true


## The words of the duel lost on the world's line ([param said]: a riddle's
## own), the cards lost named.
static func _say(screen: Node, lost: Variant, said := Ironman.DUEL_LOST) -> void:
	var words := said
	if lost is Array and not (lost as Array).is_empty():
		words += " Lost: %s." % ", ".join(PackedStringArray((lost as Array).map(func(c: Variant) -> String: return str(c))))
	var hud: Variant = screen.get(&"hud")
	if hud is Object and (hud as Object).has_method(&"say"):
		(hud as Object).call(&"say", words)


# ------------------------------------------------- a duel decided, kept --

## THE DUEL DECIDED AS THE GAME ENDED ([param record]'s `decided`, read as
## [param report]) APPLIED NOW, the place's own way — what its holder does
## as the End of Duel window closes ([method EncounterPane._after_duel],
## [method RuledTownPane._after_duel], [method LairPane._after_duel],
## [method DungeonPane._after_duel], [method SiteJourney.settle_duel],
## [method PluginJourney.settle_result]) — then finished as a result
## applied before the game ended is ([method _finish]: a meeting's win whose
## question or pick waits asks it again). The save then holds the mark as
## it was begun, so nothing was applied before this. False — before
## anything is changed — for a record not what it should be: the caller
## settles it as the plain loss.
static func _decided(screen: Node, player: AdventurePlayer, record: Dictionary, report: DuelReport) -> bool:
	for part in ["setup", "met", "run", "place"]:
		if record.has(part) and not record[part] is Dictionary:
			return false
	match String(record.get("kind", "")):
		MEETING:
			var meeting := _meeting_of(record)
			if meeting.is_empty():
				return false
			var spoils := DuelSpoils.settle(player, meeting, report)
			var result := int(spoils["result"])
			record["outcome"] = str(result)
			if result == WorldCreatures.WON and DuelSpoils.choice_waits(spoils):
				record["open"] = {"spoils": DuelSpoils.open_record(spoils)}
		RULED:
			if not record.get("met") is Dictionary:
				return false
			record["outcome"] = str(int(RuledTowns.settle(player, record["met"], report, false)["result"]))
		LAIR:
			if not record.get("setup") is Dictionary:
				return false
			LairDuels.settle(player, record["setup"], report, false)
			record["outcome"] = "settled"
		ROOM:
			if not record.get("setup") is Dictionary or not record.get("run") is Dictionary:
				return false
			var out := DungeonDuels.settle(player, record["run"], record["setup"], report, false)
			record["outcome"] = String(out.get("outcome", ""))
		SITE:
			SiteJourney.settle_duel(AdventureSites.provider(String(record.get("id", ""))), player,
				String(record.get("site", "")), String(record.get("action", "")), int(record.get("cost", 0)), report)
			return _kept(screen)
		REGION:
			var region: Variant = AdventureExpansions.provider(String(record.get("id", "")))
			var index := int(record.get("quest", -1)) if _number(record.get("quest", -1)) else -2
			if region is DataRegion and index >= -1 and index < (region as DataRegion).quest_count():
				PluginJourney.settle_result(region, player, index, report)
			else:
				# Its plugin gone: the result applied as far as it can be.
				SiteJourney.settle_duel(null, player, "", "", 0, report)
			return _kept(screen)
		_:
			return false
	return _finish(screen, player, record)


## A plugin's duel decided and applied: said, the world saved.
static func _kept(screen: Node) -> bool:
	var hud: Variant = screen.get(&"hud")
	if hud is Object and (hud as Object).has_method(&"say"):
		(hud as Object).call(&"say", Ironman.DUEL_KEPT)
	if screen.has_method(&"autosave"):
		screen.call(&"autosave")
	return true


## The meeting a decided duel is settled with, from [param record] ([method
## meeting_record], read back from the save); `{}` for one not what it
## should be.
static func _meeting_of(record: Dictionary) -> Dictionary:
	var row := int(record.get("row", 0)) if _number(record.get("row")) else 0
	var stake: Variant = _strings(record.get("hero_ante", []))
	var at: Variant = _ints(record.get("hero_ante_at", []))
	var theirs: Variant = _strings(record.get("creature_ante", []))
	if CreatureBook.name_of(row) == "" or stake == null or at == null or theirs == null:
		return {}
	return {"slot": int(record.get("slot", -1)) if _number(record.get("slot")) else -1, "row": row,
		"color": clampi(int(record.get("color", 1)) if _number(record.get("color")) else 1, 1, 5),
		"hero_ante": stake, "hero_ante_at": at, "creature_ante": theirs, "conceded": false,
		"special": record.get("special", false) == true,
		"strength": int(record.get("strength", 0)) if _number(record.get("strength")) else 0,
		"swap_row": int(record.get("swap_row", 0)) if _number(record.get("swap_row")) else 0}


## The most entries a list of a decided report may hold as it is read back
## (the save is the player's own file: untrusted).
const REPORT_MOST := 4096
## The longest card name read back.
const NAME_MOST := 200


## [param report] as plain data for the save's mark ([method
## Ironman.decide]); read back by [method report_from].
static func report_record(report: DuelReport) -> Dictionary:
	if report == null:
		return {}
	return {"finished": report.finished, "winner": report.winner, "result": report.result,
		"lives_start": Array(report.lives_start), "lives_end": Array(report.lives_end),
		"hero_life": report.hero_life, "poison": Array(report.poison), "ante": report.ante.duplicate(true),
		"ante_ids": report.ante_ids.duplicate(true), "owner_changes": Array(report.owner_changes).duplicate(true),
		"stakes": report.stakes.duplicate(true), "dealt": report.dealt.duplicate(true), "turns": report.turns}


## A DECIDED REPORT READ BACK from the save ([method report_record]), typed
## as [method DuelReport.of] makes one; null for anything not a finished
## duel's report as written — a part missing, a number not a number, a list
## too long — so a save edited by hand is the plain loss, never a crash.
static func report_from(saved: Variant) -> DuelReport:
	if not saved is Dictionary:
		return null
	var data := saved as Dictionary
	if data.get("finished") != true or not _number(data.get("winner")) or not _number(data.get("turns")):
		return null
	var out := DuelReport.new()
	out.finished = true
	out.winner = int(data["winner"])
	if out.winner < -1 or out.winner > 1:
		return null
	out.result = DuelReport.result_for(out.winner)
	out.turns = maxi(0, int(data["turns"]))
	var lives_start: Variant = _ints(data.get("lives_start"), 2)
	var lives_end: Variant = _ints(data.get("lives_end"), 2)
	var poison: Variant = _ints(data.get("poison"), 2)
	var ante: Variant = _seats(data.get("ante"), false)
	var stakes: Variant = _seats(data.get("stakes"), true)
	var dealt: Variant = _seats(data.get("dealt"), false)
	if lives_start == null or lives_end == null or poison == null or ante == null or stakes == null or dealt == null:
		return null
	out.lives_start = lives_start
	out.lives_end = lives_end
	out.poison = poison
	out.hero_life = out.lives_end[0]
	out.ante = ante
	out.stakes = stakes
	out.dealt = dealt
	# The piles' ids: none ([]) for a report made by hand, else a list a seat.
	var ids: Variant = data.get("ante_ids", [])
	if ids is Array and not (ids as Array).is_empty():
		ids = _seats(ids, true)
		if ids == null:
			return null
		out.ante_ids = ids
	elif not ids is Array:
		return null
	var changes: Variant = data.get("owner_changes", [])
	if not changes is Array or (changes as Array).size() > REPORT_MOST:
		return null
	for change: Variant in changes:
		if not change is Dictionary:
			return null
		var each := change as Dictionary
		var card: Variant = each.get("card")
		if not _number(each.get("id")) or not _number(each.get("from")) or not _number(each.get("to")) \
				or not card is String or (card as String).length() > NAME_MOST:
			return null
		out.owner_changes.append({"id": int(each["id"]), "card": String(card), "from": int(each["from"]),
			"to": int(each["to"])})
	return out


## Whether [param value] is a number as JSON reads one back.
static func _number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


# --------------------------------------------- a mark read with its types --

## THE MARK [param mark] READ WITH ITS TYPES CHECKED (the robustness
## campaign of 2026-12-07, R4: a save edited by hand, or garbled into other
## types — a kind that is a number, a stake that is a word — stopped
## [method settle] with a script error, the duel neither settled nor said):
## a copy whose fields the settling reads — at the top, in the place's own
## records (`setup`, `met`, `run`) and in the place the world leaves
## (`place`) — are what the game writes: a number, a flag, a word, a list of
## card names or of places in the bag; a field that is not is its plain
## value, so the duel settles as far as the mark allows. A mark the game
## wrote comes back as it was.
static func cleaned(mark: Dictionary) -> Dictionary:
	var record := mark.duplicate(true)
	_clean_fields(record, true)
	for part in ["setup", "met", "run", "place"]:
		if record.get(part) is Dictionary:
			_clean_fields(record[part], part == "place")
	return record


## The fields [method cleaned] reads, by what they hold: numbers (with their
## plain value), flags, words, and lists of card names or of the places of
## the hero's staked cards in the bag.
const NUMBER_FIELDS := {"slot": -1, "row": 0, "color": 1, "strength": 0, "swap_row": 0, "town": -1,
	"index": -1, "rules": 0, "tier": 0, "count": 0, "cost": 0, "met_row": 0, "base_strength": 0, "lair": 0,
	"life_pool": 0, "summoned": 0}
const FLAG_FIELDS: Array[String] = ["special", "castle", "final", "arena", "riddle", "no_ante", "conceded"]
const WORD_FIELDS: Array[String] = ["outcome", "id", "site", "action", "gift", "card", "dice_card",
	"regional_name", "minion", "effect"]
const NAME_LISTS: Array[String] = ["hero_ante", "creature_ante", "rares"]
const PLACE_LISTS: Array[String] = ["hero_ante_at"]


## [param record]'s fields of [method cleaned] made what they should hold;
## `kind` a word in the mark itself and in a place ([param kind_word]), a
## number in a creature's or a lair's record; a room's `settled` a record
## or nothing.
static func _clean_fields(record: Dictionary, kind_word: bool) -> void:
	for key: String in NUMBER_FIELDS:
		if record.has(key):
			record[key] = _whole(record[key], int(NUMBER_FIELDS[key]))
	for key in FLAG_FIELDS:
		if record.has(key):
			record[key] = record[key] is bool and bool(record[key])
	for key in WORD_FIELDS:
		if record.has(key) and not record[key] is String:
			record[key] = ""
	for key in NAME_LISTS:
		if record.has(key):
			var names: Array[String] = []
			var given: Variant = record[key]
			for each: Variant in ((given as Array) if given is Array else []).slice(0, REPORT_MOST):
				if each is String and (each as String).length() <= NAME_MOST:
					names.append(each)
			record[key] = names
	for key in PLACE_LISTS:
		if record.has(key):
			var places: Array[int] = []
			var given: Variant = record[key]
			for each: Variant in ((given as Array) if given is Array else []).slice(0, REPORT_MOST):
				places.append(_whole(each, -1))
			record[key] = places
	if record.has("kind"):
		if kind_word and not record["kind"] is String:
			record["kind"] = ""
		elif not kind_word:
			record["kind"] = _whole(record["kind"], 0)
	if record.has("settled") and not record["settled"] is Dictionary:
		record.erase("settled")


## [param value] as a whole number within 32 bits, [param plain] when it is
## not a number.
static func _whole(value: Variant, plain: int) -> int:
	if not _number(value):
		return plain
	return int(clampf(float(value), -2147483648.0, 2147483647.0))


## [param value] as whole numbers (exactly [param size] of them when given),
## null when it is not such a list.
static func _ints(value: Variant, size := -1) -> Variant:
	if not value is Array or (value as Array).size() > REPORT_MOST \
			or (size >= 0 and (value as Array).size() != size):
		return null
	var out: Array[int] = []
	for each: Variant in value:
		if not _number(each):
			return null
		out.append(int(each))
	return out


## [param value] as card names, null when it is not such a list.
static func _strings(value: Variant) -> Variant:
	if not value is Array or (value as Array).size() > REPORT_MOST:
		return null
	var out: Array[String] = []
	for each: Variant in value:
		if not each is String or (each as String).length() > NAME_MOST:
			return null
		out.append(String(each))
	return out


## [param value] as a list a seat, two seats — ids ([param numbers]) or
## names; null when it is not.
static func _seats(value: Variant, numbers: bool) -> Variant:
	if not value is Array or (value as Array).size() != 2:
		return null
	var out: Array = []
	for seat: Variant in value:
		var read: Variant = _ints(seat) if numbers else _strings(seat)
		if read == null:
			return null
		out.append(read)
	return out
