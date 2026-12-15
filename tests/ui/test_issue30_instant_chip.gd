extends GutTest
## GITHUB ISSUE #30: "Interrupts are mis-typed in Card Selection screen" —
## at the Nomad's bazaar Dark Ritual showed only under the Interrupt chip,
## though its type line reads Instant, and Black + Instant did not find it;
## the same for Sacrifice, Deathlace and every other old interrupt. The 1997
## card table (`adventure_cards.json`, read with the skin) still types them
## as interrupts; this game plays them as instants. The Instant chip now
## takes both 1997 bits and there is no Interrupt chip
## ([constant CardTradePane.TYPE_CHIPS]), in the trader's list and the
## castle's pick alike.

const SAVES := "user://adventure_tests_issue30"
const OLD_INTERRUPTS := ["Dark Ritual", "Sacrifice", "Deathlace"]


func before_each() -> void:
	AdventureSetup.forget()
	AdventurePlayer.saves_folder = SAVES


func after_each() -> void:
	AdventureSetup.forget()
	CardValue.forget()
	CardShop.forget()
	CardTrade.forget()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


func _hero() -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.seed_text = "30030"
	var record := setup.resolve({})
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


## The 1997 table's reading of the old interrupts, as the skin gives it
## (with no skin the facts are read off the cards, which already say
## Instant): type bit [constant CardValue.INTERRUPT].
func _typed_as_1997() -> void:
	CardValue.forget()
	var read := {}
	for card_name in OLD_INTERRUPTS:
		var f := CardValue.derive(CardRegistry.get_card(card_name)).duplicate()
		f["type"] = CardValue.INTERRUPT
		f["derived"] = false
		read[card_name] = f
	CardValue.adopt(read)
	CardTrade.forget()


func _chip_bit(words: String) -> int:
	for chip in CardTradePane.TYPE_CHIPS:
		if String(chip[0]) == words:
			return int(chip[1])
	return -1


func test_one_instant_chip_takes_both_1997_bits() -> void:
	var instant := _chip_bit("Instant")
	assert_eq(instant & CardValue.INSTANT, CardValue.INSTANT)
	assert_eq(instant & CardValue.INTERRUPT, CardValue.INTERRUPT, "the old interrupts are instants here")
	assert_eq(_chip_bit("Interrupt"), -1, "no Interrupt chip, as the Deck Builder has none")


func test_black_instant_finds_dark_ritual_at_the_bazaar() -> void:
	_typed_as_1997()
	var pane := CardTradePane.new()
	pane.player = _hero()
	pane.way = CardTrade.BAZAAR
	pane.trade = 0
	pane.color = "black"
	add_child_autofree(pane)
	await get_tree().process_frame
	var every := pane.cards()
	for card_name in OLD_INTERRUPTS:
		assert_true(card_name in every, "control: the bazaar trades %s" % card_name)
	pane.color_filter = 2   # Black
	pane.type_filter = _chip_bit("Instant")
	pane._sync_chips()
	pane.refresh()
	var shown := pane.cards()
	for card_name in OLD_INTERRUPTS:
		assert_true(card_name in shown, "Black + Instant finds %s" % card_name)
	for card_name in shown:
		assert_true(CardRegistry.get_card(card_name).is_type(Mtg.CardType.INSTANT), card_name)
	assert_null(pane.find_child("Chip_Interrupt", true, false))
	var chip := pane.find_child("Chip_Instant", true, false) as Button
	assert_true(chip.button_pressed, "the Instant chip reads pressed")


func test_the_type_order_puts_them_with_the_instants() -> void:
	var instant := CardTradePane.type_rank(CardValue.INSTANT)
	assert_eq(CardTradePane.type_rank(CardValue.INTERRUPT), instant, "sorted by type, an old interrupt is an instant")
	assert_eq(CardTradePane.type_rank(CardValue.ARTIFACT), instant + 1)
