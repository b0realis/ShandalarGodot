extends GutTest
## THE HELP SAYS WHAT IS NEW, AND NOTHING STALE (the owner, 2026-12-08:
## "And update ingame Help with all new and refresh stale info if
## present."). Every player-visible change since the last published
## version is read here against the words the game itself shows — the
## Options switches, the panes' buttons, the trader's sort words — so a
## name changed on a screen breaks this test as well as the Help.


func _all() -> String:
	return HelpPages.all_text()


## The page titled [param title], its words in one string.
func _page(title: String) -> String:
	for page in HelpPages.pages():
		if String(page["title"]) == title:
			var parts := PackedStringArray()
			for block in page["blocks"]:
				parts.append(String(block.get("text", "")))
				for example in block.get("examples", []):
					parts.append(" ".join(example))
				for entry in block.get("entries", []):
					parts.append(String(entry.get("name", "")) + " " + String(entry.get("text", "")))
			return "\n".join(parts)
	fail_test("no Help page titled %s" % title)
	return ""


func _walk(node: Node) -> Array:
	var out := [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out


## The Options screen's switch named [param node_name].
func _switch(screen: Node, node_name: String) -> Button:
	for node in _walk(screen):
		if node.name == node_name and node is Button:
			return node as Button
	return null


# ------------------------------------------------------- the duel --

func test_the_options_switches_are_named_as_the_options_screen_names_them() -> void:
	var screen: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	for node_name in ["ShuffleAnimation", "ChooseManaByHand"]:
		var button := _switch(screen, node_name)
		assert_not_null(button, "%s is on the Options screen" % node_name)
		if button != null:
			assert_string_contains(_all(), button.text + ", in Options" if node_name == "ChooseManaByHand"
				else button.text + " in Options")


func test_the_casting_page_says_choose_mana_by_hand_works_at_a_lan_table() -> void:
	var casting := _page("Casting spells and the Spell Chain")
	assert_string_contains(casting, "Shift+click a spell or ability to choose its mana once")
	assert_string_contains(casting, "Both work at a LAN table too.")


func test_the_casting_page_reads_the_chain_as_a_pile_with_runs() -> void:
	var casting := _page("Casting spells and the Spell Chain")
	assert_string_contains(casting, "Reading the Spell Chain")
	assert_string_contains(casting, "showing only their names")
	assert_string_contains(casting, "×2, ×3")
	# The run's mark is the screen's own "×N".
	assert_eq(DuelScreen.CHAIN_RUN_CHIP, &"ChainRunChip")


func test_every_mini_help_stays_short() -> void:
	for subject in HelpPages.MINI_SUBJECTS:
		var words := HelpPages.mini(subject)
		assert_lt(String(words["text"]).length(), 520, subject)


# --------------------------------------------------- the adventure --

func test_ironman_says_ctrl_s_and_the_duel_not_dealt_and_the_damaged_save() -> void:
	var embark := _page("Shandalar — a new adventure")
	assert_string_contains(embark, "Ctrl+S writes that one save")
	# The world's own words for both (WorldScreen.quick_save, the duel's
	# mark not written).
	assert_string_contains(WorldScreen.IRONMAN_SAVED, "the one save")
	assert_string_contains(WorldScreen.UNSAVED, "could not be saved")
	assert_string_contains(embark, "the duel is not dealt: you are back at your choices, told the adventure could not be saved")
	assert_string_contains(embark, "the adventure opens from the one before it")


func test_the_saves_page_names_the_halls_copy_and_the_fallen() -> void:
	var saves := _page("Saved adventures")
	assert_eq(HallOfFame.BACKUP_TAIL, ".bak", "the Hall keeps a copy beside it")
	assert_string_contains(saves, "the Hall of Fame keeps a copy of itself")
	assert_string_contains(saves, HallOfFamePane.FALLEN_BUTTON + ", a button beside the Hall's Done")


func test_the_dungeon_door_and_the_wizards_picks() -> void:
	var castles := _page("Castles and dungeons")
	assert_eq(DungeonDoorArt.LOOKS, 2, "two looks at a dungeon's door")
	assert_string_contains(castles, "the cave's rock lit up or its stalagmites")
	assert_string_contains(castles, "three cards of his color, listed by name")


func test_the_walk_goes_on_from_where_the_hero_stands() -> void:
	assert_string_contains(_page("The world, its panel and its keys"),
		"A click during a walk goes on from where your hero stands")


func test_the_traders_sort_words_are_the_buttons() -> void:
	var towns := _page("Towns, quests and trade")
	var orders := PackedStringArray()
	for words in CardTradePane.SORT_WORDS.slice(1):
		orders.append(String(words).to_lower())
	assert_string_contains(towns, "lists them by %s or %s instead" % [
		", ".join(orders.slice(0, orders.size() - 1)), orders[orders.size() - 1]])
	assert_eq(CardTradePane.SORT_WORDS[0], "Name", "by name to begin with")


func test_use_asks_before_a_code_replaces_your_list() -> void:
	var embark := _page("Shandalar — a new adventure")
	assert_string_contains(HandicapWindow.USE_SWAP_ASK, "Use this code")
	assert_string_contains(embark, "Use asks first, as it would replace your list")
	assert_string_contains(embark, "long dashes or odd spaces")


# ------------------------------------------------- stale, corrected --

func test_the_shuffle_row_names_the_keys_bound_now_and_the_pause() -> void:
	var start := _page("Starting and finishing a duel")
	assert_false(start.contains("Space, Return or a click"), "no keys written in")
	assert_string_contains(start, Controls.text("duel_space"))
	assert_string_contains(start, Controls.text("duel_done"))
	assert_string_contains(start, "the Pause window holds it, the coin toss waiting until you return")


func test_done_on_the_phase_bar_page_is_the_key_bound_now() -> void:
	var marks := _page("The Phase Bar — running and stopping")
	assert_false(marks.contains("Done (Return)"))
	if Controls.key_text("duel_done") != Controls.UNBOUND:
		assert_string_contains(marks, "Done (or %s) passes on" % Controls.key_text("duel_done"))


func test_cancel_closes_the_window_on_top_first() -> void:
	assert_string_contains(_page("The Dueling Table"),
		"with windows up it closes the one on top, a LAN table's own window included")


func test_arabian_nights_is_not_where_the_ante_cards_come_from() -> void:
	var table := _page("Icons — around the table")
	assert_false(table.contains("where the ante cards come from"))
	assert_string_contains(table, "from Fallen Empires to Urza's Destiny")


func test_both_lettered_states_of_the_small_card_are_explained() -> void:
	var alts: Array = []
	for entry in HelpPages.icon_entries():
		alts.append(String(entry.get("alt", "")))
	assert_has(alts, MiniCard.NOT_OWNED_MARK)
	assert_has(alts, MiniCard.PHASED_MARK)
	assert_false(_all().contains("one state on the original's list with no picture"))


func test_the_traders_row_of_the_campaign_settings() -> void:
	var embark := _page("Shandalar — a new adventure")
	assert_string_contains(embark, "Traders: %s (off to begin with" % EmbarkScreen.TRADER_BOX)
	assert_false(AdventureSetup.new().all_trader_cards, "off to begin with")
	assert_false(bool(EmbarkScreen.AS_1997["all_trader_cards"]), "and under As 1997")


func test_the_worlds_options_hold_the_large_card_and_the_big_buttons() -> void:
	var world := _page("The world, its panel and its keys")
	assert_string_contains(world, "the large card on right-click (on to begin with) and the big buttons")
	assert_string_contains(world, "Big buttons in the world's options switches them on or off")
	assert_string_contains(world, "over a creature you can see it is a sword")


func test_the_adventure_pages_numbers_and_words() -> void:
	var castles := _page("Castles and dungeons")
	assert_string_contains(castles, "each castle wizard %d more" % (2 * FinalBattle.CASTLE_WIZARD_YEARS))
	assert_string_contains(castles, "Yes, enter the castle. takes you inside")
	var towns := _page("Towns, quests and trade")
	assert_false(towns.contains("with your copy of the 1997 game a shop may sell"))
	assert_string_contains(towns, "two for the few commons the 1997 game favored")
	assert_string_contains(_page("Your deck and your hero's record"),
		"Take 1 out and %s while the deck holds it, in a town Sell Card" % DeckBuilderScreen.CARD_TAKE_ALL)
	var saves := _page("Saved adventures")
	assert_eq(HallOfFame.MOST, 100)
	assert_string_contains(saves, "shows the hundred best adventures won")
	assert_string_contains(saves, "Resume, Enter or a double-click takes the save")


func test_a_paste_crowded_with_emoji_is_said() -> void:
	assert_string_contains(_page("The Deck Builder"),
		"more than %d emoji in the box" % TextGuard.EMOJI_MOST)
