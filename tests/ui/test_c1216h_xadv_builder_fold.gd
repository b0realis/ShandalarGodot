extends GutTest
## THE DECK BUILDER'S SEARCH AND THE TEST HANDS PICKER MATCH NAMES AS THE
## ADVENTURE'S BOXES DO (the bug campaign of 2026-12-16, after hadv-3): the
## Deck Builder's type-ahead folded accents but kept the apostrophe, so
## "maruf" found nothing ("ma'ruf" found Ring of Ma'rûf), and the Test hands
## picker folded nothing ("dandan", "juzam" found nothing). Both now read a
## name as the adventure's name boxes and the duel's search lines do
## ([method CardRegistry.name_key]: case, accents, spaces and signs aside).
## The Deck Builder keeps the rest of its search as it was: a name that
## begins with what is typed leads, the rules-text switch reads the words
## as typed, the other filters stand, and the list is the plain walk's.

const PAIRS := [["maruf", "Ring of Ma'rûf"], ["ma'ruf", "Ring of Ma'rûf"], ["ring of maruf", "Ring of Ma'rûf"],
	["dandan", "Dandân"], ["khabal", "Khabál Ghoul"], ["el-hajjaj", "El-Hajjâj"],
	["el hajjaj", "El-Hajjâj"], ["juzam", "Juzám Djinn"], ["JUZAM DJINN", "Juzám Djinn"],
	["dandân", "Dandân"]]
const PLAIN := {"á": "a", "à": "a", "â": "a", "ä": "a", "ã": "a", "å": "a", "é": "e", "è": "e",
	"ê": "e", "ë": "e", "í": "i", "ì": "i", "î": "i", "ï": "i", "ó": "o", "ò": "o", "ô": "o",
	"ö": "o", "õ": "o", "ú": "u", "ù": "u", "û": "u", "ü": "u", "ç": "c", "ñ": "n", "æ": "ae"}

var filter: DeckFilter
var pool: Array = []


func before_each() -> void:
	CardRegistry.ensure_loaded()
	filter = DeckFilter.new()
	pool.clear()
	for card_name in CardRegistry.all_names():
		pool.append(CardRegistry.get_card(card_name))


func after_each() -> void:
	Settings.clear_value(TestHandsScreen.LAST_KEY)


func _names(cards: Array) -> Array[String]:
	var out: Array[String] = []
	for d in cards:
		out.append((d as CardData).card_name)
	return out


## [param card_name] as a player types it: small letters, the accents
## plain, no apostrophe ("" for a name with a letter outside the table).
func _plain_spelling(card_name: String) -> String:
	var out := card_name.to_lower()
	for accented: String in PLAIN:
		out = out.replace(accented, String(PLAIN[accented]))
	out = out.replace("'", "")
	return out if out.to_utf8_buffer().size() == out.length() else ""


## The walk the filter's list must equal: every card [method
## DeckFilter.matches] lets through, in the pool's order, those whose name
## BEGINS with what is typed (as [method CardRegistry.name_key] reads both;
## only signs typed, as [method DeckFilter.fold] does) first.
func _walk() -> Array[String]:
	var want := CardRegistry.name_key(filter.text)
	var folded := DeckFilter.fold(filter.text.strip_edges())
	var lead: Array[String] = []
	var rest: Array[String] = []
	for d in filter._pool_in_order(pool):
		if not filter.matches(d):
			continue
		var card_name := (d as CardData).card_name
		var leads: bool = CardRegistry.name_key(card_name).begins_with(want) if want != "" \
			else folded != "" and DeckFilter.fold(card_name).begins_with(folded)
		if leads:
			lead.append(d.card_name)
		else:
			rest.append(d.card_name)
	lead.append_array(rest)
	return lead


func test_the_deck_builder_finds_the_names_without_their_accents_or_apostrophes() -> void:
	for pair in PAIRS:
		if not CardRegistry.has_card(String(pair[1])):
			continue
		filter.text = String(pair[0])
		assert_true(filter.matches(CardRegistry.get_card(String(pair[1]))), "'%s' matches %s" % pair)
		assert_has(_names(filter.apply(pool)), String(pair[1]), "'%s' lists %s" % pair)
	for value in CardRegistry.all_names():
		var card_name := String(value)
		if card_name.to_utf8_buffer().size() == card_name.length() and not card_name.contains("'"):
			continue
		if _plain_spelling(card_name) == "":
			continue
		filter.text = _plain_spelling(card_name)
		assert_true(filter.matches(CardRegistry.get_card(card_name)), "'%s' matches %s" % [filter.text, card_name])


func test_a_name_typed_plain_leads_the_list() -> void:
	for pair in [["ring of maruf", "Ring of Ma'rûf"], ["juzam", "Juzám Djinn"], ["el hajjaj", "El-Hajjâj"]]:
		filter.text = String(pair[0])
		var first := _names(filter.apply(pool)).slice(0, 1)
		assert_eq(first, [String(pair[1])] as Array[String], "'%s': %s first" % pair)
	filter.text = "light"
	var shown := _names(filter.apply(pool))
	assert_true(not shown.is_empty() and shown[0].to_lower().begins_with("light"), "the names that begin with it first")


func test_the_list_is_the_plain_walk_s_letter_by_letter_and_back() -> void:
	var typed := ""
	for letter in "ring of ma'ruf":
		typed += letter
		filter.text = typed
		assert_eq(_names(filter.apply(pool)), _walk(), "'%s'" % typed)
	for text in ["ring of ma", "maruf", "ma'r", "-", "-a", "zzzz", "", "el hajjaj", "el-", "el", "  bolt "]:
		filter.text = text
		assert_eq(_names(filter.apply(pool)), _walk(), "'%s'" % text)
	filter.toggle_color(Mtg.ManaColor.R)
	filter.text = "a"
	assert_eq(_names(filter.apply(pool)), _walk(), "'a', red off")


func test_the_rules_text_switch_reads_the_words_as_typed() -> void:
	filter.search_rules = true
	for text in ["gain l", "gain life", "can't", "cant", "maruf"]:
		filter.text = text
		assert_eq(_names(filter.apply(pool)), _walk(), "rules '%s'" % text)
	filter.text = "gain life"
	var shown := _names(filter.apply(pool))
	assert_true(shown.size() > 1, "the rules text still searched: %d cards" % shown.size())
	filter.search_rules = false
	assert_eq(_names(filter.apply(pool)), _walk(), "names only 'gain life'")


func test_only_signs_typed_look_for_the_signs_in_the_names() -> void:
	filter.text = "'"
	var shown := _names(filter.apply(pool))
	assert_gt(shown.size(), 0, "names with an apostrophe")
	assert_lt(shown.size(), pool.size(), "not every card")
	for card_name in shown:
		assert_true(card_name.contains("'"), card_name)


func test_the_test_hands_picker_finds_the_names_without_their_accents() -> void:
	Settings.clear_value(TestHandsScreen.LAST_KEY)
	var bench: TestHandsScreen = load("res://game/test_hands_screen.tscn").instantiate()
	bench.config = DuelConfig.vs_ai_default(AiProfile.wizard())
	add_child_autofree(bench)
	await get_tree().process_frame
	for pair in PAIRS:
		if not CardRegistry.has_card(String(pair[1])):
			continue
		bench.open_picker(0, DuelPosition.HAND)
		bench._picker_any.button_pressed = true
		bench._picker_search.text = String(pair[0])
		bench._fill_picker()
		var listed: Array[String] = []
		for i in bench._picker_list.item_count:
			var meta: Variant = bench._picker_list.get_item_metadata(i)
			if meta != null:
				listed.append(String(meta))
		bench.close_picker()
		await get_tree().process_frame
		assert_has(listed, String(pair[1]), "Test hands, '%s' lists %s" % pair)
	bench.open_picker(0, DuelPosition.HAND)
	bench._picker_any.button_pressed = true
	bench._picker_search.text = "zzzz"
	bench._fill_picker()
	assert_eq(bench._picker_list.item_count, 0, "a name nobody has: nothing")
	bench.close_picker()
	bench.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
