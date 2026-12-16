extends GutTest
## THE ADVENTURE'S NAME BOXES FOLD ACCENTS (the bug campaign of 2026-12-16,
## hadv-3): at the Nomad's Bazaar "dandan", "khabal", "el-hajjaj" and
## "maruf" found nothing, though Dandân, Khabál Ghoul, El-Hajjâj and Ring of
## Ma'rûf were on the list — the Deck Builder, the Help and the duel's
## long-list search line find them. Every name box of the adventure now
## matches as the duel's search line does ([method CardRegistry.name_key]:
## case, accents, spaces and signs aside): a trader's, a castle's picks, a
## list of cards, the Handicaps' barred-card picker.

const SAVES := "user://adventure_tests_c1216h_xadv_fold"
const PLAIN := {"á": "a", "à": "a", "â": "a", "ä": "a", "ã": "a", "å": "a", "é": "e", "è": "e",
	"ê": "e", "ë": "e", "í": "i", "ì": "i", "î": "i", "ï": "i", "ó": "o", "ò": "o", "ô": "o",
	"ö": "o", "õ": "o", "ú": "u", "ù": "u", "û": "u", "ü": "u", "ç": "c", "ñ": "n", "æ": "ae"}

var base: Dictionary


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Folder"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func after_each() -> void:
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventureSetup.forget()


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


## [param card_name] as a player types it: small letters, the accents
## plain, no apostrophe.
func _plain(card_name: String) -> String:
	var out := card_name.to_lower()
	for accented: String in PLAIN:
		out = out.replace(accented, String(PLAIN[accented]))
	return out.replace("'", "")


## The names among [param names] that carry an accent.
func _accented(names: Array) -> Array[String]:
	var out: Array[String] = []
	for value in names:
		var card_name := String(value)
		if card_name.to_utf8_buffer().size() != card_name.length():
			out.append(card_name)
	return out


func test_the_bazaar_finds_the_names_without_their_accents() -> void:
	AdventurePlayer.saves_folder = SAVES
	var setup := AdventureSetup.new()
	setup.player_name = "Inniscor"
	setup.color = "green"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var screen := WorldScreen.new()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(4)
	var trade := screen.open_trade(CardTrade.BAZAAR)
	await _frames()
	var search: LineEdit = trade.get("_search")
	search.text = ""
	var every: Array[String] = trade.cards()
	for pair in [["dandan", "Dandân"], ["DANDAN", "Dandân"], ["khabal", "Khabál Ghoul"],
			["el-hajjaj", "El-Hajjâj"], ["el hajjaj", "El-Hajjâj"], ["maruf", "Ring of Ma'rûf"],
			["ma'ruf", "Ring of Ma'rûf"], ["ring of maruf", "Ring of Ma'rûf"], ["dandân", "Dandân"]]:
		if not String(pair[1]) in every:
			continue
		search.text = String(pair[0])
		var shown: Array[String] = trade.cards()
		assert_true(String(pair[1]) in shown, "the Bazaar, \"%s\" finds %s: %s" % [pair[0], pair[1], shown])
	assert_true("Dandân" in every, "Dandân on the Bazaar's list (the test's ground)")
	var accented := _accented(every)
	assert_gt(accented.size(), 3, "accented names on the list")
	for card_name in accented:
		search.text = _plain(card_name)
		assert_true(card_name in trade.cards(), "\"%s\" finds %s" % [search.text, card_name])
	search.text = "zzzz"
	assert_eq(trade.cards(), [] as Array[String], "a name nobody has: nothing")
	search.text = "  "
	assert_eq(trade.cards(), every, "nothing typed: every card")
	search.text = "shivan"
	for card_name in trade.cards():
		assert_string_contains(card_name.to_lower(), "shivan")
	trade.done.emit()
	await _frames()


func test_a_castle_s_picks_find_the_names_without_their_accents() -> void:
	var checked := 0
	for wizard in CastleWin.WIZARDS:
		var player := AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(base)))
		player.monsters = []
		var viewport := SubViewport.new()
		viewport.size = Vector2i(1280, 800)
		add_child_autofree(viewport)
		var pane := CastleWinPane.make(player, CastleWin.beat(player, wizard))
		viewport.add_child(pane)
		await _frames()
		pane.choose("continue")
		pane.choose("continue")
		await _frames(1)
		var search := pane.find_child("PickSearch", true, false) as LineEdit
		assert_not_null(search, "the picks' name box")
		if search == null:
			return
		var every := pane.shown()
		for card_name in _accented(every):
			search.text = _plain(card_name)
			search.text_changed.emit(search.text)
			assert_true(card_name in pane.shown(), "wizard %d: \"%s\" finds %s" % [wizard, search.text, card_name])
			checked += 1
		search.text = ""
		search.text_changed.emit("")
		assert_eq(pane.shown(), every, "cleared: every pick again")
		viewport.queue_free()
		await _frames(1)
	assert_gt(checked, 0, "some wizard offers an accented card")


func test_a_list_of_cards_finds_the_names_without_their_accents() -> void:
	var cards := {}
	for card_name in CardRegistry.all_names():
		if cards.size() >= 80:
			break
		cards[String(card_name)] = 1
	for card_name in ["Dandân", "Khabál Ghoul", "El-Hajjâj", "Ring of Ma'rûf", "Juzám Djinn"]:
		if CardRegistry.has_card(card_name):
			cards[card_name] = 2
	var over := CanvasLayer.new()
	add_child_autofree(over)
	var list := CardListPane.new()
	list.title = "Pick a card"
	list.cards = cards
	list.picking = true
	over.add_child(list)
	await _frames()
	var search := list.find_child("ListSearch", true, false) as LineEdit
	assert_not_null(search, "a long list has the name box")
	if search == null:
		return
	for pair in [["dandan", "Dandân"], ["khabal", "Khabál Ghoul"], ["el-hajjaj", "El-Hajjâj"],
			["maruf", "Ring of Ma'rûf"], ["juzam", "Juzám Djinn"]]:
		if not cards.has(pair[1]):
			continue
		search.text = String(pair[0])
		list._fill()
		assert_true(String(pair[1]) in list.names(), "the list, \"%s\" finds %s: %s" % [pair[0], pair[1], list.names()])
	search.text = ""
	list._fill()
	assert_eq(list.names().size(), cards.size(), "cleared: every card")
	over.queue_free()
	await _frames()


func test_the_handicaps_barred_card_picker_finds_the_names_without_their_accents() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await _frames(2)
	screen.open_handicaps()
	await _frames(1)
	var window: HandicapWindow = screen._handicaps
	window.open_cards()
	await _frames(1)
	window._find.text = ""
	var every := window.listed()
	var accented := _accented(every)
	assert_gt(accented.size(), 3, "accented names on the list")
	for card_name in accented:
		window._find.text = _plain(card_name)
		var shown := window.listed()
		assert_true(card_name in shown, "\"%s\" finds %s" % [window._find.text, card_name])
	window._find.text = "dandan"
	if "Dandân" in every:
		assert_true("Dandân" in window.listed(), "\"dandan\" finds Dandân")
	window._find.text = ""
	window._fill_cards()


## The duel's long-list search line (Ring of Ma'rûf's own pick) folds them
## already: the one fold the adventure's boxes now share.
func test_the_duel_s_long_list_search_line_folds_them_too() -> void:
	for pair in [["maruf", "Ring of Ma'rûf"], ["dandan", "Dandân"], ["el-hajjaj", "El-Hajjâj"],
			["khabal", "Khabál Ghoul"], ["juzam", "Juzám Djinn"]]:
		assert_true(DuelScreen.choice_line_matches(CardRegistry.name_key(String(pair[1])), String(pair[0])),
			"the duel's search line: \"%s\" finds %s" % pair)
