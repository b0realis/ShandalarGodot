class_name Quests
extends RefCounted
## THE TOWNS' QUESTS (the owner, 2026-10-23: part A of the world's missing
## pieces) — 1.3's quest generator in `RunTownServicesMenu` (visitLocation.c
## 1689–1772), the offer in `VisitTownWiseman` (859–990), the reward in
## `VisitTownSlot` (4428–4590) and the deadline in
## `DrawAdventureQuestStatusPanel` (adventureWorldUi.c 1642), in the words
## of `@CITYWISEMAN`, `@VISIT` and `@QUESTSTATUS`.
##
## THE QUEST RECORD ([member AdventurePlayer.quest], `{}` for none): `type`
## — 0 a letter whose reward is a mana link, 2 a letter for an amulet, 1 a
## card of a colour and class, below 0 a creature to defeat (below −100
## defeated, the reward waiting) —, `destination` (a site slot), `giver`,
## `color` (1 black … 5 white), `data` (the quarter the destination lay in
## when the hero set out, 0 north … 3 west; −1 once the hero has turned
## off it) and `deadline` (on the quest clock).
##
## A NEW QUEST is drawn on every visit to a town other than the last one
## ([member AdventurePlayer.last_town]), kept as the town's offer
## ([member AdventurePlayer.quest_offer]):
##  - a village gives a letter two times in three (always when it is
##    linked): its destination a town or city no wizard holds and not
##    linked, 8 to 16 tiles away (the reach grows a tile every 16 of up to
##    1000 tries); a letter for a link or for an amulet, half and half — a
##    link only when the hero holds an amulet of its colour; and sometimes,
##    when a colour drawn does not go with the town's, a card of that colour
##    instead, its class by the destination (`slot & 3`: land, creature,
##    enchantment, sorcery);
##  - towns and cities, the other third of the villages (unlinked), and an
##    unlinked village whose letter found no town in its thousand tries
##    (1997's `goto choose_lair_or_monster`, visitLocation.c 1724) ask for A
##    CREATURE DEFEATED (part B; `RunTownServicesMenu` 1739–1756): a roaming
##    slot drawn (`rand(6)`) — its creature's row when it holds one; then,
##    one time in four (`rand(4)`, always drawn) or when it held none, a
##    creature of the town's favoured colour ([method CardTrade.favoured])
##    and a tier of 4–18 (`(rand(8) + 2) · 2`, [method CreatureBook.pick]),
##    and ROAMING SLOT 0 EMPTIED THEN, the quest taken or not (whatever it
##    held, a lair too: slot 0 is where the quest's creature will come,
##    [WorldLairs]); the colour a colour of the town's own land. Its type is
##    −row, its destination and its giver the town itself: "Defeat the
##    Witch which has been menacing our village." (1997 says "village" in
##    towns too; "the %s Dragon" for the tier-18 dragons) — the reward a
##    village's `tier / 7 + 1` amulets of the quest's colour ("with 1 black
##    amulet", "with 2 black amulets"), a town's or a city's a card of what
##    it trades ("with: Red cards", [method CardTrade.wares]). 3 days.
##  - "Begin a Quest" stands in the town's choices while no quest is under
##    way, an offer waits, and (difficulty + 3) · 16 steps of the quest
##    clock have passed since the town last gave one.
##  - A town whose quest the hero failed ([TownStatus.NO_QUESTS]) keeps no
##    offer and offers none: its wise man turns the hero away whatever is
##    asked of him (`VisitTownWiseman` reads the bit first, visitLocation.c
##    876). [Ours: 1997 still drew the offer there and its button still read
##    "Begin a Quest", to be refused on the click; ours draws the dice the
##    same and shows the wise man's button, who refuses the same.]
## ACCEPTED: the deadline is the quest's units · 2 − 1 steps on (a letter
## 32 units, "4 days"; a card 40, "5 days"), the town remembers when it gave
## it, the destination and the giver are put on the map, and the offer is
## spent [ours: 1997 kept it — no quest could be begun while one ran, and
## the next town visited, the destination, drew a new one]. COMPLETED on
## arriving at the destination: a letter makes a mana link there (or gives
## the amulet); a card is taken — one of the colour and class — for an
## amulet and a link. A CREATURE'S QUEST once its creature is beaten on the
## map ([method creature_beaten]: "Return to %s"), back at the giver
## (`VisitTownSlot` 4489–4565, `@VISIT` 21–28): "The people are glad to be
## rid of the pesky Witch." — a town or a city gives a card of its wares of
## the hero's choice, picked in the card trader free ([CardTradePane],
## [constant CardTrade.REWARD]: one must be taken; it joins the cards in no
## deck), a village its amulets and, unsaid, a mana link (the lead's
## default: as 1997, quietly); the town is no longer the last one visited,
## so it draws a new quest at once. A beaten creature not reported in time
## fails the quest all the same. FAILED when the clock reaches the deadline: "The
## people of %s are sorry their quest was not completed.", and the giver's
## wise man turns the hero away ([TownStatus.NO_QUESTS]) — for good in
## 1997; [ours, the owner's word of 2027-01-02, GitHub issue #66] a town or a
## city the hero frees from a siege or from a wizard forgives ([method
## forgive]). No siege falls on a village, so a village never does.
## [Ours: the giver is kept with the quest (1997 lost it in a save); a card
## quest takes a matching card the hero's decks do not hold before one they
## do (1997 took the first in its sort order, unasked); 1997's blank colour
## word for white is mended; the quest pane names a creature quest's reward
## ([method reward_line]).]
## THE CARD IS THE HERO'S TO CHOOSE [ours; a player's report and the owner,
## 2026-11-26: a Regrowth was taken unasked for one amulet]. On the world
## nothing is taken on arriving ([method card_wanted_at]): the hero's cards
## of the colour and class are shown ([method cards_for_quest]: the ones to
## spare first, then the cheapest) and the one chosen is given ([method
## complete_at] with its name) — or none ("Not now": the quest stays under
## way and its clock runs; the town offers it again on every arrival and
## among its choices). The offer says so ([constant CHOOSE_WORDS]).
## [method complete_at] without a name still takes the first, as before.
## OR DRAWN AT RANDOM [ours; the owner, 2026-12-04: *"The quests where you
## bring a coloured spell were chosen by random in original … add switch to
## campaign settings"*]: with the Campaign Settings' Random quest spell
## ([member AdventurePlayer.random_quest_spell]) the town's choice gives a
## card drawn on the adventure's dice ([method draw_card_for_quest]) — no
## picker, the hero's say gone as it was in 1997. What 1997 did is not a
## draw: arriving at the town, `FindDeckSlotForQuestColorAndType`
## (adventureWorldUi.c 428–451) walked the hero's 500 card slots from the
## first and took the first card of the colour and class — every slot, the
## cards of the deck and the ones outside it alike (the 0x4000 bit a card
## outside the deck wears, visitLocation.c 4158, is not read) — and
## `VisitTownSlot` gave it unasked (visitLocation.c 4463–4487,
## `RemoveDeckSlot`). The slots are kept sorted by class, colour and the
## name's first letter (`AddCardToDeckSorted`, duel.c 1839–1889), so which
## card went looked like chance to a player. Ours keeps 1997's pool — every
## card of the hero's that fits, in a deck or not — and draws one of them,
## each copy one chance as each copy was one slot; the copy given is the
## picker's ([method card_for_quest] with the name: one no deck holds
## first).
##
## DESIGNED, NEVER USED — kept dead here (and in
## docs/adventure-unused-1997-features.md):
##  - A TOWN'S REWARD COUNT. Back at a town or a city with the creature
##    beaten, 1997 computed the same `tier / 7 + 1` as a village's amulets
##    (visitLocation.c 4495, `deck_card_index`) and never read it: the hero
##    picks one card whatever the creature was. Switched on, a town would
##    give 1 card for a tier 4–6 creature, 2 for tier 8–13 and 3 for a tier
##    14–18 one — the hard creature quests worth taking. To switch on:
##    [method complete_at] returns `picks` = the count and the world screen
##    opens the free pick that many times.
##  - The gendered "glad to be rid of the pesky %s" (`@VISIT` 21/22 and
##    26/27, by the creature's gender): the same words twice ([Sieges]).

const LETTER_LINK := 0
const CARD := 1
const LETTER_AMULET := 2
## A defeated creature's quest type is below this.
const DEFEATED := -100
## The quests' time units (a day is 8 of them, 16 steps of the clock).
const UNITS := {LETTER_LINK: 32, LETTER_AMULET: 32, CARD: 40}
const CREATURE_UNITS := 24
## A town gives a new quest this many steps of the clock, per difficulty
## step, after the last.
const QUEST_WAIT := 16
## Before the first quest: long ago.
const NEVER := -1000
## The card classes of a card quest, by the destination's `slot & 3`
## (1997 type bits), and their names (`@CARDCLASSNAMES`).
const CLASS_BITS: Array[int] = [CardValue.LAND, CardValue.CREATURE, CardValue.ENCHANTMENT, CardValue.SORCERY]
const CLASS_NAMES: Array[String] = ["Land", "Creature", "Enchantment", "Sorcery"]
const COLOR_WORDS: Array[String] = ["black", "blue", "green", "red", "white"]
## The destination search.
const TRIES := 1000
const NEAREST := 8
const FARTHEST := 16
## A creature quest's own creature: one time in this many even when the
## roaming slot drawn holds one; its tier `(rand(8) + 2) · 2`.
const OWN_CREATURE := 4
const TIER_DRAWS := 8
## `@CITYWISEMAN` 6–10 and `@VISIT` 21–28: a creature quest's words. 1997
## said "our village" in every town; the second %s is the giver's own kind
## ([method WorldNames.kind_word]).
const DEFEAT_DRAGON := "Defeat the %s Dragon which has been menacing our %s."
const DEFEAT := "Defeat the %s which has been menacing our %s."
const RETURN_ONE := "Return here and I will reward you with 1 %s."
const RETURN_MANY := "Return here and I will reward you with %d %s."
const RETURN_CARD := "Return here and I will reward you with: %s."
const GLAD := "The people are glad to be rid of the pesky %s."
const CARD_OF_CHOICE := "You are rewarded with %s of your choice."
const VILLAGE_GLAD := "The village is glad to be rid of the pesky %s."
const FINE_ONE := "You are rewarded with a fine %s."
const FINE_MANY := "You are rewarded with %d fine %s."
## The tier of the dragons, "the %s Dragon".
const DRAGON_TIER := 18
## A card quest's own words [ours]: the offer's third line, the town's
## line when the hero arrives with no such card, and the picker's.
const CHOOSE_WORDS := "You will give one such card of yours away. You choose which."
const NO_CARD_WORDS := "The keeper asks for a %s. You hold none."
const NOT_GIVEN_WORDS := "The keeper still asks for a %s."
## Random quest spell's own [ours, 2026-12-04]: the offer's third line, and
## the town's line as the hero arrives with such a card.
const RANDOM_WORDS := "You will give one such card of yours away, drawn at random."
const ASK_WORDS := "The keeper asks for a %s."


# ------------------------------------------------------------ the offer --

## THE HERO ARRIVES at town [param slot], another than the last: its quest
## is drawn ([member AdventurePlayer.quest_offer]) — the town's colour this
## visit is [CardTrade]'s ([method CardTrade.arrive]). The dice draw as
## 1997's did, a delivery's draws even when no destination is found, and a
## town that refuses quests ([TownStatus.refuses_quests]) keeps none (its
## dice drawn and its slot 0 emptied all the same, as 1997's were).
static func arrive(player: AdventurePlayer, slot: int) -> void:
	var world := player.world
	player.quest_offer = {}
	var site_type := int(world.sites[slot]["type"])
	var dice := MsvcRandom.new(player.dice)
	var delivery := (dice.below(3) != 0 or TownStatus.linked(world, slot)) and site_type == ShandalarWorld.VILLAGE
	var creature := not delivery
	if delivery:
		var destination := _destination(world, slot, dice)
		var kind := LETTER_LINK if dice.below(2) != 0 else LETTER_AMULET
		if not AdventureExpansions.mana_links_allowed(world): kind = LETTER_AMULET
		if destination >= 0:
			var favoured := CardTrade.favoured(player, slot)
			var color := 0
			var scan := dice.below(5) + 1
			if favoured >= 1 and not CardValue.goes_with(1 << scan, 1 << favoured, 3) and dice.below(2) != 0:
				kind = CARD
				color = scan
			if kind != CARD:
				color = _color_on(world, destination, dice)
				if kind == LETTER_LINK and int(player.amulets.get(COLOR_WORDS[color - 1], 0)) <= 0:
					kind = LETTER_AMULET
			player.quest_offer = {"type": kind, "destination": destination, "color": color, "at": slot}
		elif not TownStatus.linked(world, slot):
			# The letter found no town in its thousand tries: an unlinked
			# village asks for a creature instead (1997's `goto`, line 1724).
			creature = true
	if creature:
		player.quest_offer = _creature_offer(player, slot, dice)
	player.dice = dice.state
	if TownStatus.refuses_quests(world, slot):
		player.quest_offer = {}


## A CREATURE QUEST drawn at town [param slot] on [param dice]
## (visitLocation.c 1739–1767): the row of the creature in a roaming slot
## drawn, or — one time in [constant OWN_CREATURE], or when that slot held
## no creature — a creature of the town's favoured colour and a tier drawn,
## roaming slot 0 emptied then; the colour one of the town's land. The
## offer, `{}` when none (the pick fell on the lair row).
static func _creature_offer(player: AdventurePlayer, slot: int, dice: MsvcRandom) -> Dictionary:
	var row := WorldCreatures.creature_in(player, dice.below(WorldLairs.SLOTS))
	if dice.below(OWN_CREATURE) == 0 or row <= 0:
		var tier := (dice.below(TIER_DRAWS) + 2) * 2
		row = CreatureBook.pick(dice, CardTrade.favoured(player, slot), tier)
		# Slot 0 is where the quest's creature will come ([WorldLairs]):
		# emptied now, whatever it held, the quest taken or not.
		WorldCreatures.empty(player, 0)
	var color := _color_on(player.world, slot, dice)
	if row < WorldCreatures.FIRST_ROW or row > WorldCreatures.LAST_ROW:
		# The pick gave up on the lair row after 999 misses — every tier
		# asked has creatures of every colour, so never in play. [ours: 1997
		# made it a letter to the town itself]
		return {}
	return {"type": -row, "destination": slot, "color": color, "at": slot}


## A destination for a delivery from site [param giver]: a town or city
## neither linked nor held by a wizard, at least [constant NEAREST] tiles
## away and at most [constant FARTHEST] and a tile more every 16 tries; −1
## after [constant TRIES].
static func _destination(world: ShandalarWorld, giver: int, dice: MsvcRandom) -> int:
	var from := Vector2i(int(world.sites[giver]["x"]), int(world.sites[giver]["y"]))
	for t in range(1, TRIES + 1):
		var slot := dice.below(world.sites.size())
		var kind := int(world.sites[slot]["type"])
		if kind != ShandalarWorld.TOWN and kind != ShandalarWorld.CITY:
			continue
		if TownStatus.linked(world, slot) or TownStatus.ruled(world, slot):
			continue
		var distance := WorldGenerator.distance(int(world.sites[slot]["x"]) - from.x,
			int(world.sites[slot]["y"]) - from.y)
		if distance >= NEAREST and distance <= t / 16 + FARTHEST:
			return slot
	return -1


## A colour of the land site [param slot] stands on, drawn until one is
## (1 black … 5 white).
static func _color_on(world: ShandalarWorld, slot: int, dice: MsvcRandom) -> int:
	var mask := CardShop.town_colors(world, slot)
	if mask & 0x3E == 0:
		return 1
	while true:
		var color := dice.below(5) + 1
		if mask & (1 << color) != 0:
			return color
	return 1


## Whether town [param slot] offers its quest now ("Begin a Quest"): no
## quest under way, an offer drawn in this town (to a site of the world),
## the town's wait since its last quest over, and not a town that turns
## the hero away.
static func offered(player: AdventurePlayer, slot: int) -> bool:
	var offer := player.quest_offer
	if has_quest(player) or offer.is_empty() or TownStatus.refuses_quests(player.world, slot):
		return false
	return int(offer.get("at", -1)) == slot and is_site(player.world, int(offer.get("destination", -1))) \
		and _waited(player, slot)


static func _waited(player: AdventurePlayer, slot: int) -> bool:
	var given := int(player.town_quests.get(str(slot), NEVER))
	return player.quest_timer - given > (clampi(player.difficulty, 0, 3) + 3) * QUEST_WAIT


## The town's offer, said as its wise man says it (`@CITYWISEMAN` 1–10), a
## line each; empty for none.
static func offer_words(player: AdventurePlayer) -> PackedStringArray:
	var lines := PackedStringArray()
	var offer := player.quest_offer
	if offer.is_empty():
		return lines
	var world := player.world
	var destination := int(offer["destination"])
	var town := WorldNames.site_name(world, destination)
	var way := WorldNames.direction(player.tile(), site_tile(world, destination))
	var color := int(offer.get("color", 1))
	var kind := int(offer["type"])
	if kind < 0 and kind > DEFEATED:
		lines.append(_defeat_words(-kind, WorldNames.kind_word(world,
			int(offer.get("at", destination)))))
		lines.append(_promise_words(world, int(offer.get("at", destination)), -kind, color))
		return lines
	match kind:
		LETTER_LINK:
			lines.append("Take this message %s to my brother, the keeper of %s." % [way, town])
			lines.append("He will reward you with a mana link." if AdventureExpansions.mana_links_allowed(player.world) else "He will reward you with a fine %s." % amulet_name(color))
		LETTER_AMULET:
			lines.append("Take this message %s to my brother, the keeper of %s." % [way, town])
			lines.append("He will reward you with a %s." % amulet_name(color))
		CARD:
			lines.append("Take a %s %s to the keeper of %s." % [spell_name(color, destination), way, town])
			lines.append(("He will give you a mana link and 1 %s." if AdventureExpansions.mana_links_allowed(player.world) else "He will give you 1 %s.") % amulet_name(color))
			lines.append(RANDOM_WORDS if player.random_quest_spell else CHOOSE_WORDS)
	return lines


## ACCEPT town [param giver]'s offer: the quest under way, its deadline
## set, the destination and the giver on the map, the offer spent. The words
## for the screen ("You have 4 days to complete the quest."), or "" when
## the town offers none now ([method offered]).
static func accept(player: AdventurePlayer, giver: int) -> String:
	if not offered(player, giver):
		return ""
	var offer := player.quest_offer
	player.quest_offer = {}
	var kind := int(offer["type"])
	var units := int(UNITS.get(kind, CREATURE_UNITS))
	var destination := int(offer["destination"])
	player.quest = {"type": kind, "destination": destination, "giver": giver,
		"color": int(offer.get("color", 1)),
		"data": WorldNames.quadrant(site_tile(player.world, destination).x - player.tile().x,
			site_tile(player.world, destination).y - player.tile().y),
		"deadline": player.quest_timer + units * 2 - 1}
	player.town_quests[str(giver)] = player.quest_timer
	for slot in [destination, giver]:
		var tile := site_tile(player.world, slot)
		player.world.explore_around(tile)
	AdventureTasks.rows(player)
	player.log_event("quest_begun", "Quest for %s" % WorldNames.site_name(player.world, giver))
	player.log_clue(WiseMan.reminder(player) + " Deadline: %d local days." % (units / 8), "quest_clue")
	return "You have %d days to complete the quest." % (units / 8)


# ---------------------------------------------------------- the quest --

## Whether a quest is under way.
static func has_quest(player: AdventurePlayer) -> bool:
	return not player.quest.is_empty() and is_site(player.world, int(player.quest.get("destination", -1)))


## THE HERO ARRIVES AT TOWN [param slot]: the quest whose destination it is
## completed — the words for the town's pane (`@VISIT` 16–28) and the sound
## (`mana_link`, `reward` or ""), and for a creature's quest done at a town
## or a city `pick`, the town's trade: a card of it to be picked, free
## ([constant CardTrade.REWARD]) — or `{}` when nothing was completed (a
## creature's quest whose creature is not beaten yet among them). A card
## quest gives the hero's card [param give] (one of [method
## cards_for_quest]; `{}` when the hero holds no such card of the quest's
## kind), or with no name the first found ([method card_for_quest]).
static func complete_at(player: AdventurePlayer, slot: int, give := "") -> Dictionary:
	if not has_quest(player) or int(player.quest["destination"]) != slot:
		return {}
	var world := player.world
	var color := clampi(int(player.quest.get("color", 1)), 1, 5)
	var hue := COLOR_WORDS[color - 1]
	var lines := PackedStringArray()
	var sound := ""
	if int(player.quest["type"]) < DEFEATED:
		return _creature_reward(player, slot)
	match int(player.quest["type"]):
		LETTER_LINK:
			lines.append("The keeper is pleased to receive his brother's letter.")
			if AdventureExpansions.mana_links_allowed(world):
				lines.append("You create a mana link here.")
				TownStatus.put(world, slot, TownStatus.LINKED)
				sound = "sfx_mana_link"
			else:
				player.amulets[hue] = int(player.amulets.get(hue, 0)) + 1
				lines.append("You are rewarded with a fine %s." % amulet_name(color))
				sound = "sfx_reward"
		LETTER_AMULET:
			lines.append("The keeper is pleased to receive his brother's letter.")
			lines.append("You are rewarded with a fine %s." % amulet_name(color))
			player.amulets[hue] = int(player.amulets.get(hue, 0)) + 1
			sound = "sfx_reward"
		CARD:
			var at := card_for_quest(player, give)
			if at < 0:
				return {}
			var card_name := String(player.cards[at]["card"])
			player.cards.remove_at(at)
			player.amulets[hue] = int(player.amulets.get(hue, 0)) + 1
			TownStatus.put(world, slot, TownStatus.LINKED)
			lines.append("The people are pleased to receive the %s spell." % card_name)
			lines.append(("You are rewarded with a fine %s and a mana link." if AdventureExpansions.mana_links_allowed(world) else "You are rewarded with a fine %s.") % amulet_name(color))
		_:
			return {}
	AdventureTasks.finish(player, AdventureTasks.errand_id(player.quest))
	player.quest = {}
	return {"lines": lines, "sound": sound}


## A CREATURE'S QUEST DONE at its giver, town [param slot]
## (visitLocation.c 4489–4565): a town or a city — "The people are glad to
## be rid of the pesky %s.", "You are rewarded with %s of your choice." —
## gives a card of its trade, picked free by the caller (`pick`); a village
## — "The village is glad…", "…a fine black amulet" or "…2 fine black
## amulets." — gives `tier / 7 + 1` amulets of the quest's colour and links
## itself, unsaid. The town is no longer the last visited (a new quest is
## drawn there at once); the quest is over.
static func _creature_reward(player: AdventurePlayer, slot: int) -> Dictionary:
	var world := player.world
	var row := -(int(player.quest["type"]) - DEFEATED)
	var color := clampi(int(player.quest.get("color", 1)), 1, 5)
	var called := CreatureBook.name_of(row)
	var lines := PackedStringArray()
	var out := {"sound": ""}
	if int(world.sites[slot]["type"]) > ShandalarWorld.VILLAGE:
		var trade := int(world.sites[slot].get("trade", 0))
		lines.append(GLAD % called)
		lines.append(CARD_OF_CHOICE % CardTrade.wares(trade))
		out["pick"] = trade
	else:
		var count := reward_amulets(row)
		lines.append(VILLAGE_GLAD % called)
		lines.append(FINE_ONE % amulet_name(color) if count == 1
			else FINE_MANY % [count, amulets_name(color)])
		var hue := COLOR_WORDS[color - 1]
		player.amulets[hue] = int(player.amulets.get(hue, 0)) + count
		# The lead's default (Q10): the link made quietly, as 1997 made it.
		TownStatus.put(world, slot, TownStatus.LINKED)
	if player.last_town == slot:
		player.last_town = -1
	AdventureTasks.finish(player, AdventureTasks.errand_id(player.quest))
	player.quest = {}
	out["lines"] = lines
	return out


## THE QUEST'S CREATURE BEATEN (world_lair_monster_encounter.c 2267–2270):
## a duel won against creature row [param row] on the map — a roaming or a
## besieging creature, never a lair's, a ruled town's or a dungeon's —
## while the quest asks for it (type −row) makes it "Return to %s": the
## type goes 100 lower ([constant DEFEATED]). True when it did; the
## giver's reward waits for the hero's return ([method complete_at]).
static func creature_beaten(player: AdventurePlayer, row: int) -> bool:
	if player.quest.is_empty() or row <= 0:
		return false
	var kind := int(player.quest.get("type", 0))
	if kind != -row:
		return false
	player.quest["type"] = kind + DEFEATED
	return true


## The card a card quest would take, as a place in the hero's cards, or −1:
## one of the quest's colour and class, a card no deck holds before one a
## deck does [ours]. With [param give] only a copy of the card of that
## name: one no deck holds, else the one in the fewest decks.
static func card_for_quest(player: AdventurePlayer, give := "") -> int:
	if not has_quest(player) or int(player.quest["type"]) != CARD:
		return -1
	var color_bit := 1 << clampi(int(player.quest.get("color", 1)), 1, 5)
	var class_bit := card_class(int(player.quest["destination"]))
	var in_a_deck := -1
	var fewest := 0
	var kept := CardValue.kept_facts()
	for i in player.cards.size():
		if not player.cards[i] is Dictionary:
			continue
		var entry := player.cards[i] as Dictionary
		var card_name := String(entry.get("card", ""))
		if give != "" and card_name != give:
			continue
		var f := _facts_of(kept, card_name)
		if f.is_empty() or int(f.get("color", 0)) & color_bit == 0 or int(f.get("type", 0)) & class_bit == 0:
			continue
		var held := _decks_of(entry).size()
		if held == 0:
			return i
		if in_a_deck < 0 or (give != "" and held < fewest):
			in_a_deck = i
			fewest = held
	return in_a_deck


## A CARD QUEST'S CARD DRAWN AT RANDOM [ours; the owner, 2026-12-04; see
## the class doc for what 1997 did]: the name of one of the hero's cards
## of the quest's colour and class, in a deck or not — each copy one chance
## ([method cards_for_quest]'s rows, each `copies` chances, in their order)
## — drawn on the adventure's dice ([member AdventurePlayer.dice]), so a
## save drawn from again draws the same. "" (no die cast) with no card quest
## under way or no such card. Nothing is given: [method complete_at] with
## the name gives it, the copy the picker would.
static func draw_card_for_quest(player: AdventurePlayer) -> String:
	var rows := cards_for_quest(player)
	var copies := 0
	for row in rows:
		copies += int(row["copies"])
	if copies <= 0:
		return ""
	var dice := MsvcRandom.new(player.dice)
	var chance := dice.below_wide(copies)
	player.dice = dice.state
	for row in rows:
		chance -= int(row["copies"])
		if chance < 0:
			return String(row["name"])
	return ""


## Whether town [param slot] is where a card quest under way wants its
## card: the hero chooses it there ([method cards_for_quest]).
static func card_wanted_at(player: AdventurePlayer, slot: int) -> bool:
	return has_quest(player) and int(player.quest["type"]) == CARD and int(player.quest["destination"]) == slot


## THE HERO'S CARDS A CARD QUEST WOULD TAKE, a row for each name: `name`,
## `copies` owned, `at` — the copy that would go, its place in the hero's
## cards ([method card_for_quest]) —, `decks` — the decks that copy is in
## (0–2; empty for a spare one) —, `last` (the only copy), `price` (1997's,
## before any town) and `rarity` (1 common … 4 special). The ones to spare
## first: a copy no deck holds before one a deck does, then the cheapest,
## then by name. Empty with no card quest under way or no such card.
static func cards_for_quest(player: AdventurePlayer) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not has_quest(player) or int(player.quest["type"]) != CARD:
		return rows
	var color_bit := 1 << clampi(int(player.quest.get("color", 1)), 1, 5)
	var class_bit := card_class(int(player.quest["destination"]))
	var by_name := {}
	var kept := CardValue.kept_facts()
	for i in player.cards.size():
		if not player.cards[i] is Dictionary:
			continue
		var entry := player.cards[i] as Dictionary
		var card_name := String(entry.get("card", ""))
		if by_name.has(card_name):
			var row: Dictionary = by_name[card_name]
			if row.is_empty():
				continue
			row["copies"] = int(row["copies"]) + 1
			row["last"] = false
			var held := _decks_of(entry)
			if held.size() < (row["decks"] as Array).size():
				row["at"] = i
				row["decks"] = held
			continue
		# A name looked at once: one that does not fit keeps an empty row.
		by_name[card_name] = {}
		var f := _facts_of(kept, card_name)
		if f.is_empty() or int(f.get("color", 0)) & color_bit == 0 or int(f.get("type", 0)) & class_bit == 0:
			continue
		var fresh := {"name": card_name, "copies": 1, "at": i, "decks": _decks_of(entry), "last": true,
			"price": CardValue.price_of(f), "rarity": CardValue.rarity(card_name)}
		by_name[card_name] = fresh
		rows.append(fresh)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var spare_a := (a["decks"] as Array).is_empty()
		if spare_a != (b["decks"] as Array).is_empty():
			return spare_a
		if int(a["price"]) != int(b["price"]):
			return int(a["price"]) < int(b["price"])
		return String(a["name"]) < String(b["name"]))
	return rows


## [param card_name]'s facts ([method CardValue.facts]): from [param kept]
## ([method CardValue.kept_facts]) when they are there, else read; `{}` for
## a name the card pool does not hold.
static func _facts_of(kept: Dictionary, card_name: String) -> Dictionary:
	var f: Variant = kept.get(card_name)
	if f != null:
		return f
	if not CardRegistry.has_card(card_name):
		return {}
	return CardValue.facts(CardRegistry.get_card(card_name))


## The decks (0–2) a card of the hero's ([param entry]) is in, in order.
static func _decks_of(entry: Dictionary) -> Array:
	var out: Array = []
	var held: Variant = entry.get("decks", [])
	if held is Array:
		for deck: Variant in held:
			if (deck is int or deck is float) and not out.has(int(deck)):
				out.append(int(deck))
	out.sort()
	return out


## [Ours, GitHub issue #66] THE TOWN FORGIVES A FAILED QUEST: said as it is
## freed, and its journal line.
const FORGIVEN := "The people of %s forgive your failed quest. Their wise man will see you again."
const FORGIVEN_LOG := "%s forgives your failed quest"


## TOWN [param slot] FREED BY THE HERO — its besieger beaten ([method
## Sieges.lifted]), the creature that held it beaten ([method
## RuledTowns.settle]), its wizard beaten ([method Sieges.free_all]): a quest
## of its own failed before is forgiven, its wise man gives quests again. The
## words to say, "" where there was nothing to forgive.
static func forgive(player: AdventurePlayer, slot: int) -> String:
	if player == null or not TownStatus.refuses_quests(player.world, slot):
		return ""
	TownStatus.put(player.world, slot, TownStatus.NO_QUESTS, false)
	var town := WorldNames.site_name(player.world, slot)
	# A kind of its own: a "quest" line not done is a failed quest ([method
	# HeroStats.record]).
	player.log_event("quest_forgiven", FORGIVEN_LOG % town, {"town": slot})
	return FORGIVEN % town


## Whether site [param slot] may yet forgive the hero: a town or a city, in a
## world where a siege can still fall on it or a wizard holds it — what the
## wise man and the failed quest's notice say of the way back.
static func may_forgive(player: AdventurePlayer, slot: int) -> bool:
	return player != null and TownStatus.is_town(player.world, slot) \
		and (not Sieges.calm(player) or TownStatus.ruled(player.world, slot))


## THE QUEST'S TIME: when the clock has reached the deadline the quest is
## lost — the giver's wise man turns the hero away from now on, the journal
## says so — and the 1997 words for the screen; "" while it still runs.
static func check_deadline(player: AdventurePlayer) -> String:
	if not has_quest(player):
		return ""
	if int(player.quest.get("deadline", 0)) > player.quest_timer:
		return ""
	var giver := int(player.quest.get("giver", -1))
	var town := WorldNames.site_name(player.world, giver)
	TownStatus.put(player.world, giver, TownStatus.NO_QUESTS)
	AdventureTasks.finish(player, AdventureTasks.errand_id(player.quest), "expired")
	player.log_event("quest", "Quest failed for %s" % town, {"done": false})
	player.quest = {}
	return "The people of %s are sorry their quest was not completed." % town if town != "" \
		else "Your quest was not completed in time."


## The hero has walked: once they have turned off the quarter they set out
## in, the panel says what to do there, no longer which way (`data` −1).
static func note_heading(player: AdventurePlayer) -> void:
	if not has_quest(player) or int(player.quest.get("data", -1)) < 0:
		return
	var there := site_tile(player.world, int(player.quest["destination"]))
	var way := WorldNames.quadrant(there.x - player.tile().x, there.y - player.tile().y)
	if way != int(player.quest["data"]):
		player.quest["data"] = -1


# ------------------------------------------------------------ the words --

## A card quest's class bit, by its destination (`1 << (slot & 3)`).
static func card_class(destination: int) -> int:
	return CLASS_BITS[destination & 3]


## "black Creature spell" (`@SPELLNAMES`), for colour [param color] and
## destination [param destination].
static func spell_name(color: int, destination: int) -> String:
	return "%s %s spell" % [COLOR_WORDS[clampi(color, 1, 5) - 1], CLASS_NAMES[destination & 3]]


## "black amulet" (`@AMULETNAMES`).
static func amulet_name(color: int) -> String:
	return "%s amulet" % COLOR_WORDS[clampi(color, 1, 5) - 1]


## "black amulets" (`@AMULETNAMES_PLURAL`).
static func amulets_name(color: int) -> String:
	return "%s amulets" % COLOR_WORDS[clampi(color, 1, 5) - 1]


## A village's reward for creature row [param row] beaten: `tier / 7 + 1`
## amulets — 1 for tiers 4 and 6, 2 for 8–13, 3 for 14–18.
static func reward_amulets(row: int) -> int:
	return CreatureBook.tier(row) / 7 + 1


## "Defeat the Witch which has been menacing our village." (`@CITYWISEMAN`
## 6/7: "the %s Dragon" for a creature of [constant DRAGON_TIER]), said by
## a [param place] — `village`, `town` or `city`.
static func _defeat_words(row: int, place := "village") -> String:
	var called := CreatureBook.name_of(row)
	return DEFEAT_DRAGON % [called, place] if CreatureBook.tier(row) == DRAGON_TIER \
		else DEFEAT % [called, place]


## The reward promised at site [param at] for creature row [param row]
## (`@CITYWISEMAN` 8–10): a village's amulets of [param color], a town's
## or a city's card of its trade.
static func _promise_words(world: ShandalarWorld, at: int, row: int, color: int) -> String:
	if is_site(world, at) and int(world.sites[at]["type"]) > ShandalarWorld.VILLAGE:
		return RETURN_CARD % CardTrade.wares(int(world.sites[at].get("trade", 0)))
	var count := reward_amulets(row)
	return RETURN_ONE % amulet_name(color) if count == 1 else RETURN_MANY % [count, amulets_name(color)]


## THE REWARD the quest pane names for a creature's quest [ours]: "Reward:
## 2 Black Amulets" from a village, "Reward: Red cards of your choice" from
## a town or a city; "" for another quest.
static func reward_line(player: AdventurePlayer) -> String:
	var kind := int(player.quest.get("type", 0))
	if kind >= 0:
		return ""
	var row := -kind if kind > DEFEATED else -(kind - DEFEATED)
	var giver := int(player.quest.get("giver", player.quest.get("destination", -1)))
	var world := player.world
	if is_site(world, giver) and int(world.sites[giver]["type"]) > ShandalarWorld.VILLAGE:
		return "Reward: %s of your choice" % CardTrade.wares(int(world.sites[giver].get("trade", 0)))
	var color := clampi(int(player.quest.get("color", 1)), 1, 5)
	var count := reward_amulets(row)
	if count == 1:
		return "Reward: %s" % amulet_name(color).capitalize()
	return "Reward: %d %s" % [count, amulets_name(color).capitalize()]


## Whether [param slot] is one of the world's sites — a quest read from a
## save may name one that is not.
static func is_site(world: ShandalarWorld, slot: int) -> bool:
	return world != null and slot >= 0 and slot < world.sites.size() \
		and int(world.sites[slot].get("type", 0)) in [ShandalarWorld.VILLAGE, ShandalarWorld.TOWN, ShandalarWorld.CITY]


## Site [param slot]'s tile ((0, 0) for no such site).
static func site_tile(world: ShandalarWorld, slot: int) -> Vector2i:
	if not is_site(world, slot):
		return Vector2i.ZERO
	return Vector2i(int(world.sites[slot]["x"]), int(world.sites[slot]["y"]))
