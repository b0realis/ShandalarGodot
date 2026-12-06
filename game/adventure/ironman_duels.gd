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

const MEETING := "meeting"
const LAIR := "lair"
const RULED := "ruled"
const ROOM := "room"
const REGION := "region"
const SITE := "site"


## THE SAVE OF [param node]'s world written at once ([method
## WorldScreen.autosave]), for [method Ironman.begin_duel]; none without one.
static func save_of(node: Node) -> Callable:
	return Callable(node, &"autosave") if node != null and node.has_method(&"autosave") else Callable()


## A MEETING'S DUEL BEGINS: what settles it lost ([param meeting], the
## meeting's own record: the stake and the slot).
static func meeting_record(meeting: Dictionary) -> Dictionary:
	return {"kind": MEETING, "slot": int(meeting.get("slot", -1)), "row": int(meeting.get("row", 0)),
		"color": int(meeting.get("color", 1)), "hero_ante": Array(meeting.get("hero_ante", [])),
		"hero_ante_at": Array(meeting.get("hero_ante_at", [])), "special": bool(meeting.get("special", false)),
		"strength": int(meeting.get("strength", 0))}


## THE DUEL LEFT UNFINISHED in [param player]'s save SETTLED AS LOST on
## [param screen], the world just opened; the mark gone, the world saved
## (each kind's own way), a line said. False when there was none.
static func settle(screen: Node, player: AdventurePlayer) -> bool:
	if not Ironman.on(player) or player.duel_under_way.is_empty():
		return false
	var record := player.duel_under_way.duplicate(true)
	player.duel_under_way = {}
	if record.has("outcome"):
		return _finish(screen, player, record)
	# A record whose parts are not what they should be (a save edited by
	# hand) is no reason to fail here: the plain loss.
	for part in ["setup", "met", "run", "place"]:
		if record.has(part) and not record[part] is Dictionary:
			record = {"kind": ""}
			break
	var kind := String(record.get("kind", ""))
	# The loss in the journal once: a meeting's, a room's and a region's own
	# settling logs the duel lost, so this line is a note there.
	player.log_event("duel" if kind in [LAIR, RULED, SITE, ""] else "ironman", Ironman.DUEL_LOST,
		{"won": false, "ironman": true})
	match kind:
		MEETING:
			var meeting := {"row": int(record.get("row", 0)), "color": int(record.get("color", 1)),
				"hero_ante": record.get("hero_ante", []), "hero_ante_at": record.get("hero_ante_at", []),
				"conceded": true, "special": bool(record.get("special", false)),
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
		(hud as Object).call(&"say", Ironman.DUEL_KEPT)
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


## The words of the duel lost on the world's line, the cards lost named.
static func _say(screen: Node, lost: Variant) -> void:
	var words := Ironman.DUEL_LOST
	if lost is Array and not (lost as Array).is_empty():
		words += " Lost: %s." % ", ".join(PackedStringArray((lost as Array).map(func(c: Variant) -> String: return str(c))))
	var hud: Variant = screen.get(&"hud")
	if hud is Object and (hud as Object).has_method(&"say"):
		(hud as Object).call(&"say", words)
