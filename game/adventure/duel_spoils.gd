class_name DuelSpoils
extends RefCounted
## WHAT A DUEL WITH A CREATURE OF THE MAP LEAVES — 1.3's
## `RunWorldLairMonsterEncounter` after `RunDuelEngine` returns
## (world_lair_monster_encounter.c 2259–2691, the "E" lines below; the
## after-duel reset in `RunDuelEngine`, visitLocation.c 2201–2245),
## headless: [method settle] reads the meeting ([CreatureMeeting]) and the
## duel's [DuelReport] and changes the adventure; the record it returns is
## what the result panes show ([EncounterPane]).
##
## EVERY DUEL, WHATEVER CAME OF IT: every next-duel gift is spent first
## ([method AdventurePlayer.clear_duel_gifts] — the lives carried, the
## extra lives, the first move, the card in play; 1997 cleared them as the
## duel ended, before any spoils, so a win's new gifts stand), and the
## hero's deck is the deck it was (1997 restored it): THE CARDS GO BACK TO
## THEIR OWNERS — and the stakes are settled from the meeting's own antes,
## not the duel's ante zone: a card put into the ante or taken out of it
## during the duel (Contract from Below, Demonic Attorney, Rebirth, Jeweled
## Bird, Timmerian Fiends' or Amulet of Quoz's "ante the top card") changes
## no owner and moves no card of the adventure.
##
## BUT AN OWNER CHANGED DURING THE DUEL IS CHANGED FOR GOOD [ours, the
## owner's player report of 2026-11-29: two Bronze Tablets on two Moxen, and
## after the duel "I still had the 2x Tablets in my deck and no Moxen" —
## ruling 12 of the old plan, left at "moves no card" until then]: every
## FINISHED duel — won, lost, conceded or drawn; an abandoned or unfinished
## one changes nothing — settles [member DuelReport.owner_changes] (a Bronze
## Tablet, a Tempest Efreet, a Timmerian Fiends, a Darkpact) card by card,
## each card's first owner against its last (a card that went and came back
## changed nothing) — [method settle_exchanges], for every place a hero
## duels (this, [RuledTowns], [LairDuels], [DungeonDuels], [FinalBattle],
## the plugins' quests and places):
##  - a card the creature owned that the hero ends up owning joins the
##    collection in no deck, as a card won ([method AdventurePlayer.add_card]:
##    the full bag loses it, and the pane says so); the cards given go first,
##    so a card given makes room for the card taken;
##  - a card the hero owned that the creature ends up owning leaves the
##    collection, the copy in the deck in use, as a stake lost ([method
##    CreatureMeeting.lose_stake]'s copy) — unless the duel only LENT it: a
##    basic land padding the deck to the difficulty's least, a next-duel gift
##    in play, a card of a creature's deck under "Try this deck" (told from
##    [member DuelReport.dealt]; a lent copy of a name is counted lost first);
##  - A STAKE IS NEVER COUNTED TWICE (told by its id as dealt, [member
##    DuelReport.stakes]): the creature's stake the hero took (a Darkpact,
##    "You own target card in the ante") is the hero's once, won or not — a
##    win still shows it among the cards won and does not give it again; the
##    hero's stake the creature took is lost once — as the stake on a loss,
##    by the exchange on a win or a draw. Another copy of a staked card is no
##    stake and counts apart.
## The result panes say each card: "You now own %s." / "%s is lost to the
## %s." ([constant NOW_OWN], [constant LOST_TO_FOE]).
##
## A WIN (E:2259–2647):
##  - the victory logged — the creature actually fought (a summons'), on
##    the slot's colour ([method AdventurePlayer.log_victory]); the journal
##    "Defeated %s" with the article (`@LOGSTRINGS` 4); the quest's creature
##    beaten, "Return to …" ([method Quests.creature_beaten]);
##  - kinds 1–10 only ([method CreatureBook.gives_spoils]):
##     - THE CARDS ([method reward_cards]): a budget of the creature's
##       strength S; each card a type drawn of six (land, creature,
##       enchantment, sorcery, instant, interrupt — a plain artifact never),
##       of a colour that goes with the creature's (the creature's colour
##       found in the card's row, E:2282–2284; level 3 for the 1st, 3rd …
##       picks, 1 for the others), with a copy left for the deck in
##       use, not a treasure; the first picks the creature's own stake; each
##       costs its rarity (1–4, +1 for 1997's 0x400 cards). [Ours: 1997 slip
##       — eleven picks overflowed its ten-place array (S 11, all commons):
##       the pick has no limit here.] 1997 drew a height for each card shown
##       (`rand(10)`), kept for the pane.
##     - THE CLUE INSTEAD (E:2309–2391): when a castle or dungeon still has
##       a clue to give ([method WorldClues.pick_for_hint], picked before
##       the cards), its plaque shows — its name, its treasures, "(first
##       clue)" … — every slot's cards-taken mark fades one time in three
##       ([method WorldClues.forget_marks]), and the hero chooses ([method
##       choose]): "Take the cards." (the slot marked, [method
##       WorldClues.mark_cards_taken]) or "Take the dungeon clue." (one more
##       clue, the cards forfeited — the creature's stake with them).
##       [Ours: 1997 slip — any answer but the first, Escape too, took the
##       clue; Escape takes the cards (the pane's).]
##     - the cards join the collection, in no deck ([method
##       AdventurePlayer.add_card]: "Acquired spell" for a rare; the 500-card
##       bag full, a card is lost); from 450 cards the note "Your magic bag
##       only holds 500 spells…" (`@ENCOUNTER_POSTDUEL` 31);
##     - AN AMULET of the creature's colour one time in `40 / S`
##       (`rand(40) < S`);
##     - THE REWARD (special meetings only, E:2416–2632): the creature's
##       reward flags; with none and no amulet, `(1 << rand(12)) & 0x1A19`
##       — lives carried, gold, the first move, food or more lives, each one
##       time in twelve; the title by difficulty and the hero's gender
##       ("You are a Mighty Sorceress / Sorceror says the %s:", 1997's
##       spelling; [ours: a walker neither male nor female gets the
##       masculine word, as 1997's two-way test gave]); the gifts: the
##       lives carried (end life − the links, the next duel starting at the
##       end life; [ours: 1997 slip — end − start, which took a gift off
##       again], [method _rewards]), 1–4 more lives, teleported
##       to a land tile, the creature's card won, the first move, its card
##       in play, a random artifact in play, 20–49 food, any card of the
##       hero's choice (must pick), a copy of one of the hero's own cards
##       (may cancel), 100 gold;
##     - THE COLOUR LEARNS one time in `64 / (difficulty + 1) / S`: the
##       creatures of its colour add the hero's deck colours' sections to
##       their decks from now on ([method deck_color_bits], [method
##       AdventurePlayer.learn_deck_colors]); the rules learning's die is
##       drawn too (inert: no deck has a rules section).
## A LOSS (E:2648–2668): "Lost to %s"; the hero's stake leaves the
## collection ("Lost this card" each, [method CreatureMeeting.lose_stake]).
## A DRAW (E:2669–2691): nothing is logged or lost — "The people are
## disappointed…", "Better Luck Next Time!".
## Henchmen win the hero only the log, the journal and the quest (their
## spoils are DESIGNED, NEVER USED — `docs/adventure-unused-1997-features.md`
## §12; the random reward's unreachable duplicate, §11).
##
## [Ours] A conceded duel ("Exit duel" in an adventure duel) is a loss.
## [Ours] A henchman beaten, or a win with nothing to give, still says so
## on a pane ([member Dictionary] `won_words`); 1997 went back to the map
## after its wizards' window (`ShowStatsWindow(2, …)`, E:2266), which never
## opens by itself here (the owner's ruling B-3/B-4 of 2026-10-27): F6 and
## the hero pane's Wizards tab show it ([method HeroStats.show_wizards]).

const WON := 1
const LOST := 0
const DRAWN := -1
## `@LOGSTRINGS` 4 and 5, with the creature's article.
const DEFEATED := "Defeated %s"
const LOST_TO := "Lost to %s"
## `@ENCOUNTER_POSTDUEL`: 3/4 the hint's question (alike), 5 its answers,
## 6 the cards won, 7 the amulet, 8–15 the titles (female first), 16–26 the
## rewards, 27 the stake lost, 28/29 the draw (alike), 30, 31 the bag.
const SLIMY := "You have defeated the\nslimy %s.\nWill you..."
const TAKE_CARDS := "Take the cards."
const TAKE_CLUE := "Take the dungeon clue."
const WON_CARDS := "Won these cards."
const WON_AMULET := "Won this Amulet."
const TITLES: Array[Array] = [
	["You are an Adequate Apprentice\nsays the %s:", "You are an Adequate Apprentice\nsays the %s:"],
	["You are a Skillful Magician\nsays the %s:", "You are a Skillful Magician\nsays the %s:"],
	["You are a Mighty Sorceress\nsays the %s:", "You are a Mighty Sorceror\nsays the %s:"],
	["You are a Fearsome Wizardess\nsays the %s:", "You are a Fearsome Wizard\nsays the %s:"]]
const LIVES_CARRIED := "You get your lives (%d)\ncarried over to the next duel."
const MORE_LIVES := "You get +%d lives in next duel."
const TELEPORTED := "TELEPORTED!"
const WON_CARD := "You won card: %s"
## [Ours] Said under it when the full bag cannot hold the card (1997 lost it
## without a word, `AddCardToDeckSorted`, duel.c 1859–1867).
const REWARD_LOST := "Your magic bag holds no more spells: it is lost."
const FIRST_MOVE := "You get first move\nin the next duel."
const CARD_NEXT := "You get %s in the next duel."
const EXTRA_FOOD := "You get Extra FOOD!"
const ANY_CARD := "You get any card of your choice!"
const DUPLICATE := "You get a duplicate card\nof your choice!"
const PICK_CARD := "Pick a card"
const EXTRA_GOLD := "You get Extra GOLD!"
const LOST_CARD := "Lost this card"
const DRAW_WORDS := "The people are disappointed\nyou could manage no better than a draw\nagainst the slimy %s."
const BETTER_LUCK := "Better Luck Next Time!"
const BAG_NOTE := "Note:\nYour magic bag only holds 500 spells\nand you currently have %d"
## [Ours] An owner changed during the duel ([method settle_exchanges]): the
## card the hero now owns; the card lost, to whom ("the Witch"); the cards
## the full bag could not hold, named under [constant AdventurePlayer.BAG_FULL].
const NOW_OWN := "You now own %s."
const LOST_TO_FOE := "%s is lost to %s."
const BAG_LOST_NAMES := "Lost: %s."
## `@BROWSE` 13–16: the cards' captions by rarity.
const RARITY_WORDS: Array[String] = ["Common", "Uncommon", "Rare", "Unique"]
## The reward pick's six types (1997 type bits: land, creature,
## enchantment, sorcery, instant, interrupt).
const PICK_TYPES := 6
## `PickRandomCardMatchingTypeAndColor`'s draws before it gives the last.
const TYPE_TRIES := 999
## [Ours] The reward pick's guard: 1997 drew until a card fitted, forever
## when none could; this many tries, then the pick ends.
const PICK_GUARD := 2000


# --------------------------------------------------------------- settled --

## THE DUEL OF [param meeting] SETTLED from [param report] (see the class
## doc): the adventure changed, and the record the panes show —
## `{result, row, color, name, journal, quest, conceded, cards, rarities,
## heights, hint, plaque, asks, took, clue, kept, bag_lost, bag, amulet,
## bits, title, rewards, reward_card, reward_lost, pick_any, pick_duplicate,
## picked, teleported, learned, lost, words, exchange}` — `bag_lost` the cards
## won the full bag could not hold, then the reward's card when it could not
## (`reward_lost`); `exchange` the owner changes settled ([method
## settle_exchanges]: first, before the cards won — a loss's stake before
## it). With a clue to offer (`asks`) the cards wait for [method choose]; the
## rest of the spoils come with it.
static func settle(player: AdventurePlayer, meeting: Dictionary, report: DuelReport) -> Dictionary:
	var row := int(meeting["row"])
	var result := LOST if report == null or bool(meeting.get("conceded", false)) else report.result
	if report != null and not report.finished and not bool(meeting.get("conceded", false)):
		result = DRAWN
	var spoils := {"result": result, "row": row, "color": int(meeting["color"]),
		"name": CreatureBook.name_of(row), "journal": "", "quest": false,
		"conceded": bool(meeting.get("conceded", false)),
		"cards": [] as Array[String], "rarities": [] as Array[int], "heights": [] as Array[int],
		"hint": -1, "plaque": {}, "asks": false, "took": "", "clue": [] as Array[String],
		"kept": [] as Array[String], "bag_lost": [] as Array[String], "bag": 0, "amulet": "",
		"bits": 0, "title": "", "rewards": [] as Array[String], "reward_card": "", "reward_lost": false,
		"pick_any": false, "pick_duplicate": false, "picked": "", "teleported": false,
		"learned": false, "lost": [] as Array[String], "words": [] as Array[String],
		"lives_start": report.lives_start[0] if report != null else 0,
		"lives_end": report.lives_end[0] if report != null else 0,
		"special": bool(meeting.get("special", false)), "strength": int(meeting.get("strength", 0)),
		"exchange": {}}
	player.clear_duel_gifts()
	var conceded := bool(meeting.get("conceded", false))
	var foe := "the %s" % CreatureBook.name_of(row)
	match result:
		WON:
			spoils["exchange"] = settle_exchanges(player, report, meeting, result, foe, [], conceded)
			_won(player, meeting, spoils)
		LOST:
			spoils["journal"] = LOST_TO % CreatureBook.called(row)
			player.log_event("duel", spoils["journal"], {"won": false, "creature": CreatureBook.name_of(row),
				"row": row, "color": int(meeting["color"])})
			spoils["lost"] = CreatureMeeting.lose_stake(player, meeting)
			spoils["exchange"] = settle_exchanges(player, report, meeting, result, foe, spoils["lost"], conceded)
		_:
			spoils["exchange"] = settle_exchanges(player, report, meeting, result, foe, [], conceded)
			var words: Array[String] = []
			words.append_array(lines_of(DRAW_WORDS % CreatureBook.name_of(row)))
			words.append(BETTER_LUCK)
			spoils["words"] = words
	return spoils


# ------------------------------------------------------------ exchanges --

## THE OWNER CHANGES OF A FINISHED DUEL SETTLED FOR GOOD (the class doc), the
## same for every place a hero duels: [param report]'s changes, card by card
## ([method net_exchanges]); [param stake] the record naming the hero's stake
## (`hero_ante`, `hero_ante_at`: a meeting, a room's duel; `{}` for none) and
## the deck played (`swap_row`, "Try this deck"); [param result] the duel's
## ([constant WON], [constant LOST], [constant DRAWN]); [param stake_lost]
## the cards [method CreatureMeeting.lose_stake] already took (a loss);
## [param foe] the creature's words for the lines ("the Witch"); [param
## conceded] a duel conceded (finished, whatever its report says). Nothing
## for a duel unfinished. `{gained, bag_lost, lost, stakes_gained, lines}`:
## the cards now the hero's (kept; then those the full bag lost), the cards
## lost, the creature's stakes among those kept (its win does not give them
## again: [method _keep_cards]), and the panes' lines — one a card, in the
## order they changed, the full bag's note last.
static func settle_exchanges(player: AdventurePlayer, report: DuelReport, stake: Dictionary, result: int,
		foe: String, stake_lost: Array = [], conceded := false) -> Dictionary:
	var out := {"gained": [] as Array[String], "bag_lost": [] as Array[String], "lost": [] as Array[String],
		"stakes_gained": [] as Array[String], "lines": [] as Array[String]}
	if player == null or report == null or not (report.finished or conceded):
		return out
	var changes := net_exchanges(report)
	if changes.is_empty():
		return out
	var hero_stakes := _seat_ids(report.stakes, 0)
	var foe_stakes := _seat_ids(report.stakes, 1)
	var lent := _lent(player, report, stake, stake_lost)
	var names: Array = stake.get("hero_ante", [])
	var places: Array = stake.get("hero_ante_at", [])
	# The staked copies still in the bag (a loss took them already): never
	# taken for another card of their name.
	var staked: Array[int] = []
	if result != LOST:
		for n in names.size():
			var at := int(places[n]) if n < places.size() else -1
			if at >= 0 and at < player.cards.size() and String(player.cards[at]["card"]) == String(names[n]):
				staked.append(at)
	var said: Array[String] = []
	var take: Array[int] = []
	# What no card lost may be taken from: the places taken, the staked copies.
	var avoid: Array[int] = staked.duplicate()
	var gains: Array[int] = []
	var spent: Array[int] = []
	# The cards given first (a card given makes room in the bag for one taken).
	for i in changes.size():
		said.append("")
		var change: Dictionary = changes[i]
		var card_name := String(change["card"])
		if int(change["to"]) == 0:
			gains.append(i)
			continue
		var at := -1
		if int(change["id"]) in hero_stakes:
			if result == LOST:
				continue   # lost once: as the stake
			# The copy staked, as a stake is lost ([method CreatureMeeting.lose_stake]).
			for n in names.size():
				if String(names[n]) == card_name and not n in spent:
					spent.append(n)
					var place := int(places[n]) if n < places.size() else -1
					if place in staked and not place in take:
						at = place
					break
			if at < 0:
				at = CreatureMeeting._copy_of(player, card_name, avoid)
		elif int(lent.get(card_name, 0)) > 0:
			lent[card_name] = int(lent[card_name]) - 1
			continue   # the duel's own card, lent: none of the collection
		else:
			at = _deck_copy(player, card_name, avoid)
		if at < 0:
			continue
		take.append(at)
		avoid.append(at)
		(out["lost"] as Array[String]).append(card_name)
		said[i] = LOST_TO_FOE % [card_name, foe]
	take.sort()
	for i in range(take.size() - 1, -1, -1):
		player.cards.remove_at(take[i])
	for i in gains:
		var card_name := String(changes[i]["card"])
		said[i] = NOW_OWN % card_name
		if player.add_card(card_name):
			(out["gained"] as Array[String]).append(card_name)
			if int(changes[i]["id"]) in foe_stakes:
				(out["stakes_gained"] as Array[String]).append(card_name)
		else:
			(out["bag_lost"] as Array[String]).append(card_name)
	var lines: Array[String] = []
	for line in said:
		if line != "":
			lines.append(line)
	if not (out["bag_lost"] as Array).is_empty():
		lines.append(AdventurePlayer.BAG_FULL)
		lines.append(BAG_LOST_NAMES % ", ".join(PackedStringArray(out["bag_lost"])))
	out["lines"] = lines
	return out


## [param report]'s owner changes NET, card by card: `{id, card, from, to}`,
## its first owner and its last, in the order of each card's first change —
## between the two seats only, a card that went and came back left out.
static func net_exchanges(report: DuelReport) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if report == null:
		return out
	var net := {}
	var order: Array[int] = []
	for change in report.owner_changes:
		var id := int(change.get("id", -1))
		if not net.has(id):
			net[id] = {"id": id, "card": String(change.get("card", "")), "from": int(change.get("from", -1)),
				"to": int(change.get("to", -1))}
			order.append(id)
		else:
			(net[id] as Dictionary)["to"] = int(change.get("to", -1))
	for id in order:
		var change: Dictionary = net[id]
		var from := int(change["from"])
		var to := int(change["to"])
		if from != to and from in [0, 1] and to in [0, 1] and String(change["card"]) != "":
			out.append(change)
	return out


## THE CARDS THE DUEL ONLY LENT THE HERO, name → copies: what seat 0 was
## dealt ([member DuelReport.dealt]) beyond the collection's own cards in it —
## the deck in use's (with [param stake_lost], taken already), or under "Try
## this deck" ([param stake] `swap_row`) the stake alone: the basic lands
## padding the deck, the gifts in play, the creature's deck played.
static func _lent(player: AdventurePlayer, report: DuelReport, stake: Dictionary, stake_lost: Array) -> Dictionary:
	var dealt := _tally(DuelConfig.seat_names(report.dealt, 0))
	var own := {}
	if int(stake.get("swap_row", 0)) > 0:
		own = _tally(stake.get("hero_ante", []))
	else:
		own = _tally(player.deck_cards())
		for card_name in stake_lost:
			own[String(card_name)] = int(own.get(String(card_name), 0)) + 1
	var out := {}
	for card_name in dealt:
		var left := int(dealt[card_name]) - mini(int(dealt[card_name]), int(own.get(card_name, 0)))
		if left > 0:
			out[card_name] = left
	return out


## How many of each name [param names] holds.
static func _tally(names: Array) -> Dictionary:
	var out := {}
	for card_name in names:
		out[String(card_name)] = int(out.get(String(card_name), 0)) + 1
	return out


## Seat [param pid]'s instance ids in [param stakes] (`[[ids], [ids]]`).
static func _seat_ids(stakes: Array, pid: int) -> Array[int]:
	var out: Array[int] = []
	for id in DuelConfig.seat_names(stakes, pid):
		out.append(int(id))
	return out


## A copy of [param card_name] in the deck in use not in [param taken], −1
## for none: a card lost in a duel was dealt from the deck in use, never
## from outside it.
static func _deck_copy(player: AdventurePlayer, card_name: String, taken: Array[int]) -> int:
	for i in player.cards.size():
		if not i in taken and String(player.cards[i]["card"]) == card_name \
				and ((player.cards[i] as Dictionary).get("decks", []) as Array).has(player.current_deck):
			return i
	return -1


static func _won(player: AdventurePlayer, meeting: Dictionary, spoils: Dictionary) -> void:
	var row := int(meeting["row"])
	var color := int(meeting["color"])
	player.log_victory(row, color)
	spoils["journal"] = DEFEATED % CreatureBook.called(row)
	player.log_event("duel", spoils["journal"], {"won": true, "creature": CreatureBook.name_of(row),
		"row": row, "color": color})
	spoils["quest"] = Quests.creature_beaten(player, row)
	if not CreatureBook.gives_spoils(row):
		spoils["words"] = [spoils["journal"] + "."] as Array[String]
		return
	spoils["hint"] = WorldClues.pick_for_hint(player)
	var dice := MsvcRandom.new(player.dice)
	var cards := reward_cards(player, meeting, dice)
	var rarities: Array[int] = []
	var heights: Array[int] = []
	for card_name in cards:
		rarities.append(_rarity(card_name, player))
		heights.append(dice.below(10))
	player.dice = dice.state
	spoils["cards"] = cards
	spoils["rarities"] = rarities
	spoils["heights"] = heights
	var hint := int(spoils["hint"])
	if hint >= 0:
		spoils["plaque"] = {"name": WorldNames.dungeon_name(hint, player.world),
			"cards": ", ".join(PackedStringArray(WorldClues.treasures(player.world, hint))),
			"clue": WorldClues.clue_word(player.world, hint)}
		WorldClues.forget_marks(player)
		spoils["asks"] = true
		spoils["words"] = lines_of(SLIMY % CreatureBook.name_of(row))
		return
	_keep_cards(player, spoils, meeting)
	spoils["took"] = "cards"
	spoils["words"] = [WON_CARDS] as Array[String]
	_after_cards(player, meeting, spoils)


## THE HINT'S QUESTION ANSWERED ([param take_cards]: "Take the cards." or
## "Take the dungeon clue."), then the rest of the spoils — the amulet, the
## reward, the colour learning. Nothing when no question waits.
static func choose(player: AdventurePlayer, meeting: Dictionary, spoils: Dictionary, take_cards: bool) -> void:
	if not bool(spoils.get("asks", false)):
		return
	spoils["asks"] = false
	var hint := int(spoils["hint"])
	if take_cards:
		WorldClues.mark_cards_taken(player.world, hint)
		_keep_cards(player, spoils, meeting)
		spoils["took"] = "cards"
	else:
		WorldClues.reveal(player, hint)
		var clue: Array[String] = [WorldClues.title(hint, player.world)]
		clue.append_array(WorldClues.lines(player.world, hint))
		spoils["clue"] = clue
		spoils["took"] = "clue"
	_after_cards(player, meeting, spoils)


## The cards won join the collection, in no deck; a card the full bag
## cannot hold is lost (`bag_lost`). A stake of [param meeting]'s creature
## the hero already owns by an exchange (`exchange` `stakes_gained`, [method
## settle_exchanges]) is kept and not given again: once.
static func _keep_cards(player: AdventurePlayer, spoils: Dictionary, meeting := {}) -> void:
	var kept: Array[String] = []
	var lost: Array[String] = []
	var owned: Array = ((spoils.get("exchange", {}) as Dictionary).get("stakes_gained", []) as Array).duplicate()
	var stakes: Array = meeting.get("creature_ante", [])
	var cards: Array = spoils["cards"]
	for i in cards.size():
		var card_name := String(cards[i])
		# The stake's own picks are the first ([method reward_cards]).
		if i < mini(3, stakes.size()) and String(stakes[i]) == card_name and card_name in owned:
			owned.erase(card_name)
			kept.append(card_name)
		elif player.add_card(card_name):
			kept.append(card_name)
		else:
			lost.append(card_name)
	spoils["kept"] = kept
	spoils["bag_lost"] = lost


## After the cards (E:2392–2645): the bag's note, the amulet, the reward,
## the colour learning.
static func _after_cards(player: AdventurePlayer, meeting: Dictionary, spoils: Dictionary) -> void:
	# The note only where the bag has a limit: never under "Unlimited card
	# hold" ([method AdventurePlayer.bag_limited]).
	if player.bag_limited() and player.cards.size() >= AdventurePlayer.BAG_WARN:
		spoils["bag"] = player.cards.size()
	var row := int(meeting["row"])
	var color := clampi(int(meeting["color"]), 1, 5)
	var strength := int(meeting.get("strength", CreatureBook.strength(row)))
	var special := bool(meeting.get("special", false))
	var dice := MsvcRandom.new(player.dice)
	var bits := CreatureBook.reward_flags(row) if special else 0
	if dice.below(40) < strength:
		var hue: String = AdventurePlayer.COLORS[color - 1]
		player.amulets[hue] = int(player.amulets.get(hue, 0)) + 1
		spoils["amulet"] = hue
	elif bits == 0 and special:
		bits = (1 << dice.below(12)) & CreatureBook.REWARD_RANDOM
	spoils["bits"] = bits
	if bits != 0:
		spoils["title"] = title_for(player, row)
		_rewards(player, row, bits, spoils, dice)
	# The hero's deck colours, as 1997 recounted them while it drew the cards
	# (`GetRemainingAllowedCardCopies`) and kept them in its save
	# (`g_deck_color_bitmap`, [member AdventurePlayer.deck_colors]).
	var hero_colors := deck_color_bits(player)
	player.deck_colors = color_names(hero_colors)
	if dice.below(64 / (clampi(player.difficulty, 0, 3) + 1)) < strength:
		player.learn_deck_colors(color, hero_colors)
		spoils["learned"] = true
	# The rules learning: 1997's `g_duel_special_rules_by_color`, unsaved and
	# read by no deck (DESIGNED, NEVER USED, §8) — its die is still cast.
	dice.below(128 / (clampi(player.difficulty, 0, 3) + 1))
	player.dice = dice.state


## THE REWARD'S GIFTS of [param bits], in 1997's order (E:2514–2632), on
## [param dice]: the lines said, the card shown, the picks to come.
static func _rewards(player: AdventurePlayer, row: int, bits: int, spoils: Dictionary, dice: MsvcRandom) -> void:
	var lines: Array[String] = []
	var left := bits
	# THE LIFE ENDED WITH IS THE NEXT DUEL'S. [Ours: 1997 slip — the
	# carried lives counted from a start a gift had raised; the owner's
	# ruling of 2026-10-27, "Carry the life you ended with" (the bug
	# campaign c12, h2-2).] 1997 carried the end less the START, and the
	# start held the gifts just spent and any earlier carry: 10 links and the
	# wise man's +2 began at 12, ended at 15, said "(15)" and began the next
	# duel at 13. The carry is the end less the hero's links, the life every
	# duel starts from ([method CreatureMeeting.hero_life]; under the
	# Embark's "Base 10 + links" the base with them, [method
	# AdventurePlayer.duel_start_life], 0.50.65), so the next
	# duel starts at the life the words name; with no gift and no earlier
	# carry the start is the links and the carry is 1997's own. The field
	# keeps its meaning (lives added to the links), so a save of an old carry
	# reads as it was written. A carry of nothing — the end at the links —
	# says nothing, as 1997's (the end at the start) said nothing. A link won
	# or lost before the next duel, or a new gift, still moves its start as
	# it moves every duel's.
	var carried := int(spoils["lives_end"]) - player.duel_start_life()
	if left & CreatureBook.REWARD_LIFE_CARRIED != 0 and carried != 0:
		player.next_duel_life_carried = carried
		lines.append_array(lines_of(LIVES_CARRIED % int(spoils["lives_end"])))
	if left & CreatureBook.REWARD_LIVES != 0:
		player.next_duel_life = dice.below(4) + 1
		lines.append(MORE_LIVES % player.next_duel_life)
	if left & CreatureBook.REWARD_TELEPORT != 0 and player.world != null:
		var x := 0
		var y := 0
		while true:
			x = dice.below(ShandalarWorld.TILES)
			y = dice.below(ShandalarWorld.TILES)
			if player.world.is_land(x, y):
				break
		player.position = Vector2i(x * 32 + 16, y * 32 + 16)
		player.world.explore_around(player.tile())
		spoils["teleported"] = true
		lines.append(TELEPORTED)
	if left & CreatureBook.REWARD_WON_CARD != 0:
		var card := CreatureBook.reward_card(row)
		# Not given under the Classic MTG rules once the hero holds every
		# copy they allow ([method CardShop.may_offer]) [ours].
		if CardRegistry.has_card(card) and CardShop.may_offer(player, card):
			var kept := player.add_card(card)
			if kept:
				(spoils["kept"] as Array[String]).append(card)
			else:
				(spoils["bag_lost"] as Array[String]).append(card)
				spoils["reward_lost"] = true
			spoils["reward_card"] = card
			lines.append(WON_CARD % card)
			if not kept:
				lines.append(REWARD_LOST)
	if left & CreatureBook.REWARD_FIRST_MOVE != 0:
		player.next_duel_first_move = true
		lines.append_array(lines_of(FIRST_MOVE))
	if left & CreatureBook.REWARD_CARD_NEXT != 0:
		var card := CreatureBook.reward_card(row)
		if CardRegistry.has_card(card):
			player.next_duel_card = card
			spoils["reward_card"] = card
			lines.append(CARD_NEXT % card)
	if left & CreatureBook.REWARD_ARTIFACT_NEXT != 0:
		var artifact := _random_artifact(dice, player)
		if artifact != "":
			player.next_duel_card = artifact
			spoils["reward_card"] = artifact
			lines.append(CARD_NEXT % artifact)
	if left & CreatureBook.REWARD_FOOD != 0:
		player.food += dice.below(30) + 20
		lines.append(EXTRA_FOOD)
	if left & CreatureBook.REWARD_ANY_CARD != 0:
		spoils["pick_any"] = true
		lines.append(ANY_CARD)
		left = 0
	if left & CreatureBook.REWARD_DUPLICATE != 0:
		spoils["pick_duplicate"] = true
		lines.append_array(lines_of(DUPLICATE))
		left = 0
	if left & CreatureBook.REWARD_GOLD != 0:
		player.gold += 100
		lines.append(EXTRA_GOLD)
	spoils["rewards"] = lines


## A random non-creature artifact for the next duel (E:2556–2567: a card
## drawn until it is an artifact and not a creature), "" when the pool has
## none. With card packs in the campaign, the pack share first ([PackShare];
## 0.60.14, the owner's pack rulings of 2026-11-03): the base cards or one
## pack's, among the sides holding such an artifact, then drawn so there.
static func _random_artifact(dice: MsvcRandom, player: AdventurePlayer = null) -> String:
	var packs := AdventurePacks.pools(player)
	var pool := CardTrade.for_trader(player, CardTrade.REWARD) if packs.is_empty() else CardTrade.catalogue()
	if not packs.is_empty():
		var held: Array[int] = []
		for rows in packs:
			held.append(_artifacts_in(rows))
		var at := PackShare.side(dice, _artifacts_in(pool), held)
		if at == PackShare.NONE:
			return ""
		if at != PackShare.BASE:
			pool = packs[at]
	if pool.is_empty():
		return ""
	for attempt in PICK_GUARD:
		var row: Dictionary = pool[dice.below(pool.size())]
		var kind := int((row["facts"] as Dictionary).get("type", 0))
		if kind & (CardValue.ARTIFACT | CardValue.CREATURE) == CardValue.ARTIFACT:
			return String(row["name"])
	return ""


## How many of [param rows] are artifacts and not creatures.
static func _artifacts_in(rows: Array) -> int:
	var count := 0
	for row in rows:
		if int(((row as Dictionary)["facts"] as Dictionary).get("type", 0)) & (CardValue.ARTIFACT | CardValue.CREATURE) \
				== CardValue.ARTIFACT:
			count += 1
	return count


## "YOU GET ANY CARD OF YOUR CHOICE!" — [param card_name] picked from every
## card in the regional reward pool joins the collection. 1997 asked
## again until a card was picked (E:2604–2612): the pane does.
static func pick_any(player: AdventurePlayer, spoils: Dictionary, card_name: String) -> bool:
	if not bool(spoils.get("pick_any", false)) or not CardRegistry.has_card(card_name) \
			or not CardShop.may_offer(player, card_name):
		return false
	if not CardTrade.for_trader(player, CardTrade.REWARD).any(func(row: Dictionary) -> bool:
		return String(row["name"]) == card_name):
		return false
	spoils["pick_any"] = false
	spoils["picked"] = card_name
	return player.add_card(card_name)


## "YOU GET A DUPLICATE CARD OF YOUR CHOICE!" — a copy of [param card_name],
## one of the hero's own (E:2614–2631; "" or a card not owned cancels, as
## 1997 let it).
static func pick_duplicate(player: AdventurePlayer, spoils: Dictionary, card_name: String) -> bool:
	if not bool(spoils.get("pick_duplicate", false)):
		return false
	spoils["pick_duplicate"] = false
	var owned := false
	for entry in player.cards:
		if String((entry as Dictionary).get("card", "")) == card_name:
			owned = true
			break
	if not owned or not CardShop.may_offer(player, card_name):
		return false
	spoils["picked"] = card_name
	return player.add_card(card_name)


# --------------------------------------------------------------- the cards --

## THE CARDS WON (E:2273–2295): drawn on [param dice] while the budget — the
## creature's strength — lasts (see the class doc). The creature's stake is
## among the first three picks (its first card the first pick). With card
## packs in the campaign each pick takes the pack share first ([PackShare];
## 0.60.14, the owner's pack rulings of 2026-11-03): the base cards or one
## pack's, among the sides with a card the pick could give, then 1997's
## draw there; without, 1997's draw over the base cards, as always.
## A DECK THAT MAY TAKE NO PACK CARD (under 40 cards, no Tome, the 1997
## rules: their allowance halves to none) takes a pack's basic land — Ice
## Age's Snow-Covered ones — only IN PLACE OF A BASIC LAND (0.60.15, the
## owner's ruling of 2026-11-03): when the pick draws the land type, within
## that pack's own share of the pick ([method CardShop.own_share]: 20% alone,
## 7.5% of eight packs), never through its share of another type, which goes
## back to the base cards as any pack's with no card to give
## ([method _pick]'s [param lands]). A deck of 40 cards or more takes them
## as any pack card, by the pack share, without a copy limit.
static func reward_cards(player: AdventurePlayer, meeting: Dictionary, dice: MsvcRandom) -> Array[String]:
	var out: Array[String] = []
	var base := CardTrade.catalogue()
	var packs := AdventurePacks.pools(player)
	var pool := AdventurePacks.joined(base, packs)
	var color := clampi(int(meeting["color"]), 1, 5)
	var stakes: Array = meeting.get("creature_ante", [])
	# The copy limit as the Embark chose it ([method CardShop.counted_copies]),
	# or the Classic MTG rules' count of every copy owned, the cards drawn
	# here among them ([method CardShop.classic_rule]).
	var counts := CardShop.counted_copies(player)
	var limit := CardShop.copies_allowed(player)
	var classic := CardShop.classic_rule(player)
	var rules := {"player": player, "color": color, "counts": counts, "limit": limit, "classic": classic}
	# No pack card for this deck but a pack's basic lands, in place of a
	# basic land only (see above).
	var small := classic.is_empty() and limit / 2 <= 0
	var budget := int(meeting.get("strength", CreatureBook.strength(int(meeting["row"]))))
	var present := _types_in(pool)
	var sides: Array = [base]
	sides.append_array(packs)
	var kinds: Array[int] = []
	for rows in sides:
		kinds.append(_types_in(rows))
	# Which sides could give a card, by the pick's colour level: read again
	# for each pick only under the Classic MTG rules, whose count grows; and
	# for a small deck each pack's basic lands that could be given.
	var gives := {}
	var lands := {}
	while budget > 0:
		var picked := ""
		rules["level"] = 1 if out.size() & 1 != 0 else 3
		if packs.is_empty():
			if not pool.is_empty():
				picked = _pick(pool, present, dice, rules)
		else:
			if not classic.is_empty() or not gives.has(rules["level"]):
				var could: Array[int] = []
				for i in sides.size():
					could.append(1 if _gives(sides[i], rules, small and i > 0) else 0)
				gives[rules["level"]] = could
				var own: Array = []
				for rows in packs:
					own.append(_basic_lands(rows, rules) if small else [])
				lands[rules["level"]] = own
			var fits: Array[int] = gives[rules["level"]]
			var at := PackShare.side(dice, fits[0], fits.slice(1))
			if at != PackShare.NONE:
				var side := 0 if at == PackShare.BASE else at + 1
				picked = _pick(sides[side], kinds[side], dice, rules, lands[rules["level"]] if side == 0 else [])
		if out.size() < 3 and out.size() < stakes.size():
			picked = String(stakes[out.size()])
		if picked == "":
			break
		out.append(picked)
		if not classic.is_empty():
			var owned: Dictionary = classic["owned"]
			owned[picked] = int(owned.get(picked, 0)) + 1
		budget -= maxi(_rarity(picked, player) + _favoured(picked, player), 1)
	return out


## ONE PICK of the cards won from [param pool] (whose types are [param
## present], [method _types_in]) on [param dice], by [param rules] (`{player,
## color, counts, limit, classic, level}`, [method reward_cards]): a type
## drawn of six, a card drawn until it is of that type, kept when its colour
## goes with the creature's and a copy is left — else drawn again, up to
## [constant PICK_GUARD] times; "" then. [param lands]: a small deck's pick
## of the base cards ([method reward_cards]), each campaign pack's basic
## lands it may give: the pick's land type drawn, each pack's own share of
## it gives one of that pack's, alike among them ([method
## CardShop.own_share]; 0.60.15, the owner's ruling of 2026-11-03).
static func _pick(pool: Array, present: int, dice: MsvcRandom, rules: Dictionary, lands: Array = []) -> String:
	for attempt in PICK_GUARD:
		var bit := 1 << dice.below(PICK_TYPES)
		# [Ours: without the player's 1997 card table no card is typed
		# an interrupt ([method CardValue.derive]); a type no card has
		# is drawn again — else its 999 tries ended on any card at
		# all, a plain artifact among them, which 1997 never gave (the
		# bug pass of part B, q4-2). With the table every type has
		# cards and the dice are 1997's.]
		var again := 0
		while present & bit == 0 and present != 0 and again < PICK_TYPES * 16:
			bit = 1 << dice.below(PICK_TYPES)
			again += 1
		if attempt == 0 and bit & CardValue.LAND != 0 and not lands.is_empty():
			var at := CardShop.own_share(dice, lands)
			if at >= 0:
				var own: Array = lands[at]
				return String(own[dice.below(own.size())])
		var drawn: Dictionary = pool[0]
		for tries in TYPE_TRIES:
			drawn = pool[dice.below(pool.size())]
			if int((drawn["facts"] as Dictionary).get("type", 0)) & bit != 0:
				break
		if _may_give(drawn, rules):
			return String(drawn["name"])
	return ""


## Whether a pick could keep [param row] ([method _pick]'s tests): 1997's
## order (E:2282–2284, `is_card_color_compatible_with_mask(1 <<
## monster_color, card.color, level)`): the creature's colour looked for in
## the card's row. The rows are lopsided — the other way round gave green
## creatures white cards and white ones no green (the fix pass of part B,
## c5, P3-1). Then a copy left for the deck in use, or the Classic MTG
## rules' allowance.
static func _may_give(row: Dictionary, rules: Dictionary) -> bool:
	var f: Dictionary = row["facts"]
	if not CardValue.goes_with(1 << int(rules["color"]), int(f.get("color", CardValue.COLORLESS)), int(rules["level"])):
		return false
	var classic: Dictionary = rules["classic"]
	if classic.is_empty():
		return CardShop.copies_left(rules["player"], String(row["name"]), f, rules["counts"], int(rules["limit"])) > 0
	return CardShop.classic_allows(classic, String(row["name"]))


## Whether some card of [param rows] of the six reward types could be kept
## by a pick now ([method _may_give]): a side of the pack share that has none
## leaves its share to the others ([PackShare.side]). [param no_lands]: its
## basic lands not counted (a small deck's: in place of a basic land only).
static func _gives(rows: Array, rules: Dictionary, no_lands := false) -> bool:
	var all := (1 << PICK_TYPES) - 1
	for row in rows:
		if no_lands and CardShop.is_basic_land(String((row as Dictionary)["name"])):
			continue
		if int(((row as Dictionary)["facts"] as Dictionary).get("type", 0)) & all != 0 and _may_give(row, rules):
			return true
	return false


## The basic lands of [param rows] a pick could keep now ([method
## _may_give]): a pack's Snow-Covered basics of a colour that goes with the
## creature's.
static func _basic_lands(rows: Array, rules: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for row in rows:
		if CardShop.is_basic_land(String((row as Dictionary)["name"])) and _may_give(row, rules):
			out.append(String((row as Dictionary)["name"]))
	return out


## The reward's types ([constant PICK_TYPES] bits) some card of [param pool]
## has.
static func _types_in(pool: Array) -> int:
	var all := (1 << PICK_TYPES) - 1
	var found := 0
	for drawn in pool:
		found |= int(((drawn as Dictionary)["facts"] as Dictionary).get("type", 0)) & all
		if found == all:
			break
	return found


## A card's 1997 rarity (`GetCardRarity`, 1 common … 4 special;
## [method CardShop.shop_rarity]), 1 for a card the pool does not know — in
## [param player]'s campaign, its rarity there ([method AdventurePacks.facts]:
## a Fifth Edition card at Fifth Edition's).
static func _rarity(card_name: String, player: AdventurePlayer = null) -> int:
	if not CardRegistry.has_card(card_name):
		return 1
	return clampi(CardShop.shop_rarity(AdventurePacks.facts(player, card_name)), 1, 4)


## 1 for a card with the program's 0x400 mark (the reward pick's extra
## cost), else 0.
static func _favoured(card_name: String, player: AdventurePlayer = null) -> int:
	if not CardRegistry.has_card(card_name):
		return 0
	return 1 if int(AdventurePacks.facts(player, card_name).get("extra", 0)) & CardValue.FAVOURED != 0 else 0


## A card's caption under it on the cards won (`@BROWSE` 13–16).
static func rarity_word(rarity: int) -> String:
	return RARITY_WORDS[clampi(rarity, 1, 4) - 1]


# ------------------------------------------------------------- the words --

## THE REWARD SCREEN'S TITLE (E:2463–2508): by the difficulty and the hero's
## gender (`IsPlayerAvatarFemale`), naming the creature. [Ours: a walker
## that is neither male nor female gets the masculine word — 1997's test had
## two answers, and a hero not "female" read as male.]
static func title_for(player: AdventurePlayer, row: int) -> String:
	var pair: Array = TITLES[clampi(player.difficulty, 0, 3)]
	return String(pair[0 if player.walker == "female" else 1]) % CreatureBook.name_of(row)


## THE HERO'S DECK COLOURS (1997's `g_deck_color_bitmap`, computed in
## `GetRemainingAllowedCardCopies`, adventure_new_game.c 452–476): the
## deck in use's cards counted by colour — each card its first colour
## (black … white; a colourless card none) — and every colour holding at
## least two thirds of the most-held colour's count (integer thirds, as
## 1997 divided), as colour bits (0x02 black … 0x20 white). 0 for a deck of
## colourless cards only.
static func deck_color_bits(player: AdventurePlayer) -> int:
	var counts := {}
	for card_name in player.deck_cards():
		if not CardRegistry.has_card(card_name):
			continue
		var bit := CardValue.first_color(int(CardValue.facts(CardRegistry.get_card(card_name)).get("color",
			CardValue.COLORLESS)))
		if bit != 0:
			counts[bit] = int(counts.get(bit, 0)) + 1
	var most := 0
	for bit in counts:
		most = maxi(most, int(counts[bit]))
	var out := 0
	if most == 0:
		return 0
	for bit in counts:
		if int(counts[bit]) >= most * 2 / 3:
			out |= int(bit)
	return out


## The colour words of 1997 colour bits [param bits] (0x02 black … 0x20
## white), in [constant AdventurePlayer.COLORS]' order.
static func color_names(bits: int) -> Array[String]:
	var out: Array[String] = []
	for i in AdventurePlayer.COLORS.size():
		if bits & (2 << i) != 0:
			out.append(AdventurePlayer.COLORS[i])
	return out


## 1997's text broken at its `\n`.
static func lines_of(text: String) -> Array[String]:
	var out: Array[String] = []
	for line in text.strip_edges().split("\n"):
		out.append(line)
	return out
