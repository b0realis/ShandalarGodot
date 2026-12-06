class_name DeckRescue
extends RefCounted

## THE DECK IN USE KEPT PLAYABLE [ours] (0.70.11 campaign, bugs3 #1).
##
## 1997 ended the adventure when the deck in use held no card to stake
## (`ExitIfNoUsableDeckCards`, visitLocation.c 2252; [constant
## CreatureMeeting.NO_ANTE]) — right for a hero who owns no spell at all,
## and a trap with three deck slots: a look at an empty slot and Done left
## it the deck in use, the next creature ended the adventure, and the
## autosave made as it came replayed the end.
##
## So before the end is drawn ([method CreatureMeeting.meet], a dungeon
## room's duel, a ruled town's, the Final Battle), as a save is read
## ([method AdventurePlayer.from_dict]) and as a deck builder closes, the
## deck in use is looked at ([method rescue]):
##   • it holds a card to stake — nothing happens;
##   • another deck does — that deck (the lowest) is the deck in use;
##   • no deck does, but the hero's cards hold one — those cards go into
##     the deck in use, up to [constant COPIES] of a card, every basic land;
##   • the hero owns no card to stake — nothing: 1997's end stands.
## What was done is kept in [member AdventurePlayer.deck_note] for the
## world to say; the save's format is untouched (the marks it already has).
##
## UNDER HANDICAPS ([Handicaps], the owner's 2026-12-06): first the deck in
## use is settled — a copy they keep out goes to the bag ([method
## Handicaps.settle]) — and only a card they allow counts as a stake; a
## deck filled from the bag is filled within them, and a deck switched to
## is settled too. So the deck that duels is always within them.

## The copies of a card put into a deck filled from the bag: 1997's rule.
const COPIES := 3
const SWITCHED := "Deck %d holds no spell to stake in a duel: you duel with Deck %d."
const FILLED := "No deck held a spell to stake in a duel: your cards were put into Deck %d."
const SETTLED := "Your handicaps keep %s out of your deck: %s now in your bag."


## Whether [param entry] (one of [member AdventurePlayer.cards]) is a card
## a duel may stake: no basic land, and known to the game now.
static func stakeable(entry: Variant, handicaps := {}) -> bool:
	if not entry is Dictionary:
		return false
	var card := String((entry as Dictionary).get("card", ""))
	return not card in CreatureDeck.BASICS and CardRegistry.has_card(card) \
		and Handicaps.refusal(handicaps, card) == ""


## Whether deck [param slot] (0–2) holds a card to stake.
static func playable(player: AdventurePlayer, slot: int) -> bool:
	for entry in player.cards:
		if stakeable(entry, player.handicaps) and ((entry as Dictionary).get("decks", []) as Array).has(slot):
			return true
	return false


## The lowest deck with a card to stake; −1 for none.
static func playable_slot(player: AdventurePlayer) -> int:
	for slot in 3:
		if playable(player, slot):
			return slot
	return -1


## Whether the hero owns a card to stake at all, in a deck or out of one.
static func owns_a_stake(player: AdventurePlayer) -> bool:
	for entry in player.cards:
		if stakeable(entry, player.handicaps):
			return true
	return false


## Whether [method rescue] would change something: the deck in use holds
## no card to stake and the hero's cards could give it one.
static func needed(player: AdventurePlayer) -> bool:
	return player != null and not playable(player, player.current_deck) and owns_a_stake(player)


## THE RESCUE (the class doc): the line that says what was done — also kept
## in [member AdventurePlayer.deck_note] — or "" when nothing was.
static func rescue(player: AdventurePlayer) -> String:
	if player == null:
		return ""
	var settled := _settled(player)
	if not needed(player):
		if settled != "":
			player.deck_note = settled
		return settled
	var was := player.current_deck
	var other := playable_slot(player)
	var said := ""
	if other >= 0:
		player.current_deck = other
		said = SWITCHED % [was + 1, other + 1]
	else:
		var put := {}
		for entry in player.cards:
			if entry is Dictionary and ((entry as Dictionary).get("decks", []) as Array).has(was):
				var held := String((entry as Dictionary).get("card", ""))
				put[held] = int(put.get(held, 0)) + 1
		# The cards to stake first, the basic lands after (the bug pass of
		# 2026-12-06: under At most 60 cards, basic lands first could fill
		# the deck and leave it nothing to stake).
		var added := 0
		for basics in [false, true]:
			for entry in player.cards:
				if not entry is Dictionary:
					continue
				var card := String((entry as Dictionary).get("card", ""))
				if not CardRegistry.has_card(card) or (card in CreatureDeck.BASICS) != basics:
					continue
				var decks: Array = (entry as Dictionary).get("decks", []) as Array
				if decks.has(was):
					continue
				if not basics and int(put.get(card, 0)) >= COPIES:
					continue
				var refused := Handicaps.add_refusal(player.handicaps, card, put)
				# A deck full at 60 of basic lands gives one up for a card to stake.
				if refused == Handicaps.FULL and not basics and _free_a_place(player, was, put):
					refused = Handicaps.add_refusal(player.handicaps, card, put)
				if refused != "":
					continue
				put[card] = int(put.get(card, 0)) + 1
				var marked := decks.duplicate()
				marked.append(was)
				(entry as Dictionary)["decks"] = marked
				added += 1
		said = FILLED % (was + 1) if added > 0 else ""
	# The deck switched to may hold what the handicaps keep out.
	var after := _settled(player)
	for line in [settled, after]:
		if line != "":
			said += " " + line
	player.deck_note = said
	return said


## One basic land of deck [param slot] put back in the bag (its count in
## [param put] with it), to make a place under At most 60 cards; false when
## the deck holds none.
static func _free_a_place(player: AdventurePlayer, slot: int, put: Dictionary) -> bool:
	for i in range(player.cards.size() - 1, -1, -1):
		var entry: Variant = player.cards[i]
		if not entry is Dictionary:
			continue
		var card := String((entry as Dictionary).get("card", ""))
		var decks: Array = (entry as Dictionary).get("decks", []) as Array
		if card in CreatureDeck.BASICS and decks.has(slot):
			var left := decks.duplicate()
			left.erase(slot)
			(entry as Dictionary)["decks"] = left
			put[card] = int(put.get(card, 0)) - 1
			return true
	return false


## The deck in use settled within the hero's handicaps ([method
## Handicaps.settle]): the line that says what left it, "" for nothing.
static func _settled(player: AdventurePlayer) -> String:
	var gone := Handicaps.settle(player)
	if gone.is_empty():
		return ""
	var shown := gone.slice(0, 3)
	var named := ", ".join(shown) + ("" if gone.size() <= 3 else " and %d more" % (gone.size() - 3))
	return SETTLED % [named, "it waits" if gone.size() == 1 else "they wait"]
