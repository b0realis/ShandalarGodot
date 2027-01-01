extends GameTest
## THE LAN TABLE AND SOUL BURN'S "SPEND ONLY BLACK AND/OR RED MANA ON X"
## (campaign 2026-12-15b, fpool) — the real shared screen ([SgDuelView]) fed
## the referee's own view over the wire format ([SgPracticeMatch.view]).
##
## The referee works `(max: %d)` out for both seats of its table and runs
## the engine that pays. Under a North Star charge, Celestial Dawn or
## Sunglasses of Urza a guest's window now reads what the local window
## reads, and the X it offers is paid by the referee: by the double-click,
## and after a plain OK with the lands tapped by hand.

var referee: SgPracticeMatch
var revision := 1
var refusals: Array = []


func before_each() -> void:
	for n in [3, 8]:
		CardPacks.set_enabled("pack-%d" % n, true)
	CardRegistry.ensure_loaded()
	super()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	revision = 1
	refusals.clear()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	referee = null
	g = null
	for n in [3, 8]:
		CardPacks.set_enabled("pack-%d" % n, false)


func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "c1215b", "seat": seat, "names": ["One", "Two"],
		"revision": revision, "ready": [true, true], "connected": [true, true],
		"game": referee.view(seat), "deck_names": referee.deck_names.duplicate(), "deck": {}}


func _screen(seat := 0) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.action_requested.connect(func(action: Dictionary) -> void:
		var error := referee.act(seat, action)
		if not error.is_empty():
			refusals.append(error)
			screen.show_notice(error)
		else: revision += 1
		screen.present.call_deferred(_room(seat), true, false))
	screen.present(_room(seat), true, false)
	return screen


func _local(screen: SgDuelView, card: CardInstance, seat := 0) -> CardInstance:
	return screen.game.find_instance(screen.projection.local_id(referee._handle(seat, card)))


func _pump() -> void:
	for i in 8: await get_tree().process_frame


func _lands(card_name: String, count: int) -> Array:
	var out: Array = []
	for _n in count:
		out.append(put_battlefield(0, card_name))
	return out


## The guest's window reads [param want], the local window's number.
func _window_reads(spell: CardInstance, want: int) -> SgDuelView:
	g.recalculate()
	var screen := _screen()
	screen._on_card_clicked(_local(screen, spell))
	assert_not_null(screen._x_dialog, "the X question is up")
	if screen._x_dialog != null:
		assert_eq(int(screen._x_spin.max_value), want, "(max: %d) at the guest's table" % want)
	assert_eq(g.max_x(0, spell), want, "the engine's bound, which the local window prints")
	return screen


## The guest's double-click, then the aim: the referee takes the cast.
func _double_click_casts(spell: CardInstance, victim: CardInstance, want: int) -> void:
	g.recalculate()
	var screen := _screen()
	screen._auto_cast(_local(screen, spell))
	await _pump()
	if spell.zone != Mtg.Zone.STACK:
		screen._on_card_clicked(_local(screen, victim))
		await _pump()
	assert_eq(refusals, [], "the referee refused nothing")
	assert_eq(spell.zone, Mtg.Zone.STACK, "the cast went through")
	if not g.stack.is_empty():
		assert_eq(g.stack.back().x_value, want)
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left floating")


# ------------------------------------------------------ a North Star charge --

func test_the_guests_window_under_a_charge() -> void:
	_lands("Island", 7)
	g.players[0].any_color_spells = 1
	_window_reads(give_hand(0, "Soul Burn"), 4)


func test_the_guests_double_click_under_a_charge() -> void:
	_lands("Island", 7)
	g.players[0].any_color_spells = 1
	var victim := put_battlefield(1, "Grizzly Bears")
	await _double_click_casts(give_hand(0, "Soul Burn"), victim, 4)
	assert_eq(g.players[0].any_color_spells, 0, "the charge paid for it")


func test_the_guest_pays_the_offered_x_by_hand_under_a_charge() -> void:
	# OK at the max, the aim, then the lands: the referee holds the
	# announcement open (in reach), and takes the cast when the mana is there.
	var islands := _lands("Island", 7)
	g.players[0].any_color_spells = 1
	var victim := put_battlefield(1, "Grizzly Bears")
	var spell := give_hand(0, "Soul Burn")
	var screen := _window_reads(spell, 4)
	if screen._x_dialog == null:
		return
	screen._x_spin.value = 4
	screen._on_x_confirmed()
	await _pump()
	screen._on_card_clicked(_local(screen, victim))
	await _pump()
	assert_eq(refusals.size(), 1, "the referee says it is not paid yet")
	if refusals.size() == 1:
		assert_true(MtgGame.is_unpaid_refusal(refusals[0]))
	assert_false(referee.actions.draft.is_empty(), "and holds the announcement open")
	assert_true(referee.actions.payment_reachable(), "in reach: the charge pays the X")
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "so the guest's cast waits for its mana")
	# Since 2026-12-16 the bar names the X's colors. A LAN seat's table does
	# not carry its seat's spending effects (the charge), so it names the
	# card's own colors, which the charge's mana pays as though it were.
	assert_eq(screen._prompt_label.text, "CASTING: Soul Burn, Tap {6}{B} ({4} of it black or red)",
		"and the bar's sum has the X in it")
	if GameSkin.texture("mana_symbols") != null:
		var words := screen._prompt_label.get_node_or_null(^"Symbols") as ManaText
		assert_not_null(words)
		if words != null:
			assert_eq(words.text, screen._prompt_label.text)
			assert_eq(words.get_visible_line_count(), words.get_line_count())
			assert_eq(words._icons.values(), [[ManaIcons.symbol("6"), ManaIcons.symbol("B")],
				[ManaIcons.symbol("4")]])
	for land in islands:
		screen._on_card_clicked(_local(screen, land))
		await _pump()
	assert_eq(spell.zone, Mtg.Zone.STACK, "the seventh Island's mana casts it")
	if not g.stack.is_empty():
		assert_eq(g.stack.back().x_value, 4)
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.players[0].any_color_spells, 0, "the charge paid for it")


# ---------------------------------------------------------- Celestial Dawn --

func test_the_guests_window_under_celestial_dawn() -> void:
	_lands("Island", 7)
	put_battlefield(0, "Celestial Dawn")
	_window_reads(give_hand(0, "Soul Burn"), 4)


func test_the_guests_double_click_under_celestial_dawn() -> void:
	_lands("Island", 7)
	put_battlefield(0, "Celestial Dawn")
	var victim := put_battlefield(1, "Grizzly Bears")
	await _double_click_casts(give_hand(0, "Soul Burn"), victim, 4)


# ------------------------------------------------------ Sunglasses of Urza --

func test_the_guests_window_with_the_sunglasses() -> void:
	_lands("Swamp", 1)
	_lands("Plains", 5)
	put_battlefield(0, "Sunglasses of Urza")
	_window_reads(give_hand(0, "Soul Burn"), 3)


func test_the_guests_double_click_with_the_sunglasses() -> void:
	_lands("Swamp", 1)
	_lands("Plains", 5)
	put_battlefield(0, "Sunglasses of Urza")
	var victim := put_battlefield(1, "Grizzly Bears")
	await _double_click_casts(give_hand(0, "Soul Burn"), victim, 3)


# ------------------------------------------------------------ no such effect --

func test_the_guests_window_without_such_an_effect() -> void:
	_lands("Island", 6)
	_lands("Swamp", 1)
	_window_reads(give_hand(0, "Soul Burn"), 0)
