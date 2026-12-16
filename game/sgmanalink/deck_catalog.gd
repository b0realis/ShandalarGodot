class_name SgDeckCatalog
extends RefCounted
## [QoL] Local deck files become bounded card-name lists, never remote paths.
## The referee validates names again. Sideboards are retained privately for
## review; a friendly single duel does not have a between-games sideboard step.

static func validate(cards: Array, sideboard: Array = [], casual := true) -> String:
	var minimum := DeckModel.CASUAL_MIN_CARDS if casual else DeckModel.MIN_CARDS
	if cards.size() < minimum or cards.size() > 250 or sideboard.size() > 250:
		return "Choose a deck with %d-250 cards and at most 250 sideboard cards." % minimum
	CardRegistry.ensure_loaded()
	for card_name in cards + sideboard:
		if not CardRegistry.has_card(card_name):
			return "The host does not implement one or more cards in this deck."
	return ""


static func valid_payload(value: Variant, casual := true) -> bool:
	return SgViewProtocol.deck(value) and not value.is_empty() and not value.name.strip_edges().is_empty() \
		and validate(value.cards, value.sideboard, casual).is_empty()


static func available(casual := true) -> Array:
	var result: Array = []
	for path in DeckStore.all_deck_paths():
		var deck := DeckList.load_file(path)
		if not deck.errors.is_empty() or not validate(deck.cards, deck.sideboard, casual).is_empty():
			continue
		result.append(payload({"name": deck.deck_name, "cards": Array(deck.cards),
			"sideboard": Array(deck.sideboard), "printings": deck.printings}).merged({"group": _group(path)}))
	return result


## The community cards [param deck] holds (its main deck and sideboard),
## each once, sorted — a deck with any is tagged "community" at the table.
static func community_cards(deck: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for zone in ["cards", "sideboard"]:
		for card_name in deck.get(zone, []):
			if CommunityCards.is_community(String(card_name)) and not found.has(String(card_name)):
				found.append(String(card_name))
	found.sort()
	return found


## Whether [param deck], a row of [method available], holds community
## cards — read once and kept on the row while the card registry stands
## (smoothness campaign 2026-12-16, slan-7): a deck list refilled at every
## keystroke looked every card of every listed deck up again.
static func holds_community(deck: Dictionary) -> bool:
	if int(deck.get("_community_at", -1)) != CardRegistry.revision:
		deck["_community"] = not community_cards(deck).is_empty()
		deck["_community_at"] = CardRegistry.revision
	return bool(deck["_community"])


static func payload(deck: Dictionary) -> Dictionary:
	var out := {"name": deck.name, "cards": deck.cards.duplicate(), "sideboard": deck.sideboard.duplicate()}
	var printings := DeckPrintings.keep_present(deck.get("printings", {}), deck.cards + deck.sideboard)
	if not printings.is_empty(): out.printings = printings
	return out


## The lobby's tooltip for a deck row: the shelf under the shipped decks
## (`/1997`, `/tournament`…) or the player's own folder as they see it.
## The user directory kept the literal `user://decks` before this: only
## the shipped prefix was trimmed, whichever directory the file came from.
static func _group(path: String) -> String:
	if path.begins_with(DeckStore.SHIPPED_DIR):
		return path.get_base_dir().trim_prefix(DeckStore.SHIPPED_DIR)
	return GamePaths.shown(path.get_base_dir())
