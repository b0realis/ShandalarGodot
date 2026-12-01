extends GutTest
## NO AS-PRINTED CARD UNDER A "DIGITAL ADAPTATION" HEADING (campaign
## 2026-12-01, shell F4). 0.70.15-0.70.17 made these cards play as printed
## and rewrote their Help › Abilities entries, but left the headings and
## pages that call them adaptations: Timmerian Fiends ("Ownership and the
## digital adaptation"), Fatal Lore, Library of Lat-Nam and Misfortune
## ("Alliances digital adaptations" on "Alliances combat and adaptations"),
## Debt of Loyalty and Matopi Golem (the Mirage adaptations page), Skeleton
## Scavengers and Living Death (the Tempest adaptations page) and Game of
## Chaos (in the Ice Age entry "Documented digital adaptations"). None of
## them has a row in docs/simplified-cards.md any more. Their words are
## kept; only where they stand changes.

const AS_PRINTED := ["Timmerian Fiends", "Fatal Lore", "Library of Lat-Nam", "Misfortune",
	"Debt of Loyalty", "Matopi Golem", "Skeleton Scavengers", "Living Death", "Game of Chaos"]


func _pages() -> Array:
	return load("res://game/help/ability_glossary.gd").pages()


## [[page title, heading, text]] of every entry of the Abilities chapter.
func _entries() -> Array:
	var out: Array = []
	for page: Dictionary in _pages():
		var blocks: Array = page["blocks"]
		for i in range(0, blocks.size() - 1, 2):
			out.append([String(page["title"]), String(blocks[i]["text"]), String(blocks[i + 1]["text"])])
	return out


func _says_adaptation(words: String) -> bool:
	return words.to_lower().contains("adaptation")


func test_no_as_printed_card_stands_under_an_adaptation_heading() -> void:
	for entry: Array in _entries():
		for card_name: String in AS_PRINTED:
			# An entry headed as an adaptation names none of them.
			if _says_adaptation(entry[1]):
				assert_false(String(entry[2]).contains(card_name),
					"%s / %s: %s plays as printed" % [entry[0], entry[1], card_name])
			# A page of adaptations holds no entry about one of them.
			if String(entry[0]).ends_with("digital adaptations"):
				assert_false(String(entry[1]).contains(card_name) or String(entry[2]).begins_with(card_name),
					"%s / %s: %s plays as printed" % [entry[0], entry[1], card_name])


func test_each_entry_keeps_its_words_where_it_now_stands() -> void:
	var where := {}
	for entry: Array in _entries():
		where[entry[1]] = [entry[0], entry[2]]
	assert_eq(where.get("Ownership exchanges", [""])[0], "Abilities — Homelands combat and ownership")
	assert_string_contains(String(where.get("Ownership exchanges", ["", ""])[1]), "Timmerian Fiends lets the artifact's owner ante")
	assert_eq(where.get("The opponent's choice", [""])[0], "Abilities — Alliances combat and choices")
	assert_string_contains(String(where.get("The opponent's choice", ["", ""])[1]),
		"Fatal Lore, Library of Lat-Nam and Misfortune ask the opponent to choose as the spell is cast")
	assert_eq(where.get("Regenerating this way", [""])[0], "Abilities — Costs, triggers and survival",
		"beside Regeneration, the rule it adds to")
	assert_string_contains(String(where.get("Regenerating this way", ["", ""])[1]), "its controller chooses which shield")
	for heading in ["Living Death", "Skeleton Scavengers"]:
		assert_eq(where.get(heading, [""])[0], "Abilities — Tempest block notable cards", heading)
	assert_string_contains(String(where.get("Skeleton Scavengers", ["", ""])[1]),
		"Debt of Loyalty and Matopi Golem work the other way round")
	assert_eq(where.get("Game of Chaos", [""])[0], "Abilities — Ice Age combat and adaptations")
	assert_eq(String(where.get("Game of Chaos", ["", ""])[1]),
		"Game of Chaos has no limit on its flips: the winner of each flip may keep doubling the stakes.")
	# The adaptations that remain keep their headings.
	assert_string_contains(String(where.get("Documented digital adaptations", ["", ""])[1]), "Balduvian Shaman")
	assert_false(String(where.get("Documented digital adaptations", ["", ""])[1]).contains("Game of Chaos"))
	assert_eq(where.get("Mind Bend", [""])[0], "Abilities — Mirage block digital adaptations")
	assert_eq(where.get("Whim of Volrath", [""])[0], "Abilities — Tempest block digital adaptations")


func test_no_page_title_says_adaptations_for_a_page_of_none() -> void:
	var titles: Array = []
	for page: Dictionary in _pages():
		titles.append(String(page["title"]))
	assert_false(titles.has("Abilities — Alliances combat and adaptations"), "it holds no adaptation now")
	assert_true(titles.has("Abilities — Alliances combat and choices"))
	var unique := {}
	for title: String in titles: unique[title] = true
	assert_eq(unique.size(), titles.size(), "page titles stay unique")
