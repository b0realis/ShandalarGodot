extends GameTest
## A REFUSAL A PERSON READS STARTS WITH A CAPITAL LETTER (the follow-up
## round of 2026-12-15). The owner: *"The engine's refusals start with a
## lowercase letter on the bar. - correct"* — `no more than 2 creatures can
## attack each combat. Attackers may be taken back.`, `not enough mana for
## Soul Burn ({X}{2}{B})`.
##
## The engine's strings stay as they are: they travel in the duel log, the
## game record, the LAN wire and many tests. The capital is put on at the
## doors that show a refusal as a sentence of its own ([RefusalText.said]):
## the Situation Bar's refusal door ([method DuelScreen._report], which a
## LAN seat's `show_notice` and the Try out menu feed), the reason after
## `Illegal attacker.` / `Illegal band.` / `Illegal block.`, the hint of a
## greyed menu entry, and the Test hands screen's own lines. Only a first
## lowercase LETTER is raised: a sentence that begins with a card's name, a
## digit or `{` is unchanged.

const HELPER := "res://game/duel/refusal_text.gd"
const CAP := "no more than 2 creatures can attack each combat"

var screen: DuelScreen
var referee: SgPracticeMatch
var revision := 1


func before_all() -> void:
	CardRegistry.ensure_loaded()


func after_each() -> void:
	referee = null
	screen = null
	g = null
	await get_tree().process_frame
	await get_tree().process_frame


# ---------------------------------------------------------------- fixture --

func _open(config: DuelConfig = null) -> void:
	if config == null:
		config = DuelConfig.hotseat_default()
		config.pilots = [null, AiProfile.wizard()]
		config.pace = 1000.0
		config.rng_seed = 121601
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	g = screen.game


func _summon(card_name: String, pid: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _give(card_name: String, pid: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[pid].hand.append(inst)
	return inst


func _my_main() -> void:
	g._probing = true
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()


func _bar(on: DuelScreen = null) -> String:
	return (screen if on == null else on)._prompt_label.text


## The helper's answer for [param text], or a marker where there is none.
func _said(text: String) -> String:
	if not ResourceLoader.exists(HELPER):
		return "<no helper>"
	var helper: Variant = load(HELPER)
	return String(helper.said(text))


## [param text] begins with a capital letter (not merely a non-letter).
func _assert_capital(text: String, label: String) -> void:
	assert_ne(text, "", "%s: something is said" % label)
	if text == "":
		return
	var first := text.substr(0, 1)
	assert_true(first == first.to_upper() and first != first.to_lower(),
		"%s begins with a capital letter: '%s'" % [label, text])


# -------------------------------------------------------------- the helper --

func test_the_helper_raises_a_first_lowercase_letter_and_nothing_else() -> void:
	assert_true(ResourceLoader.exists(HELPER), "the helper exists")
	if not ResourceLoader.exists(HELPER):
		return
	assert_eq(_said("not enough mana for Soul Burn ({X}{2}{B})"), "Not enough mana for Soul Burn ({X}{2}{B})")
	assert_eq(_said(CAP + ". Attackers may be taken back."),
		"No more than 2 creatures can attack each combat. Attackers may be taken back.", "only the first letter")
	assert_eq(_said("Forest is already tapped"), "Forest is already tapped", "a card's name first: unchanged")
	assert_eq(_said("{X} can't be more than 3"), "{X} can't be more than 3", "a brace first: unchanged")
	assert_eq(_said("2 creatures at most"), "2 creatures at most", "a digit first: unchanged")
	assert_eq(_said("(the duel is over)"), "(the duel is over)", "a bracket first: unchanged")
	assert_eq(_said("élan is not a card"), "Élan is not a card", "an accented letter is a letter")
	assert_eq(_said("x"), "X")
	assert_eq(_said(""), "")


# ------------------------------------------------------------ on the bar --

func test_a_refused_attack_reads_with_a_capital() -> void:
	await _open()
	_summon("Caverns of Despair", 1)
	var three: Array = [_summon("Grizzly Bears", 0), _summon("Hill Giant", 0), _summon("Gray Ogre", 0)]
	g.active_player = 0
	g._step_index = Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS)
	g.awaiting_attackers = true
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS, "control: the seat chooses attackers")
	var ids: Array = []
	for card: CardInstance in three:
		screen._on_card_clicked(card)
		ids.append(card.id)
	screen._on_done()
	assert_true(g.awaiting_attackers, "control: the engine refused the declaration")
	assert_true(_bar().begins_with("No more than 2 creatures can attack each combat"),
		"the bar says it with a capital: '%s'" % _bar())
	assert_eq(screen._prompt_label.get_theme_color("font_color"), DuelScreen.WARNING, "control: a refusal, in red")
	# The engine's own words are as they were.
	assert_eq(g.declare_attackers(0, ids), CAP, "the engine's string is untouched")


## A Test hands duel: seat 0's first main phase with priority, [param hand]
## in its hand and [param mine] in play.
func _staged(mine: Array, hand: Array) -> void:
	var position := DuelPosition.new()
	for n in mine:
		position.add(0, DuelPosition.TABLE, n)
	for n in hand:
		position.add(0, DuelPosition.HAND, n)
	position.add(1, DuelPosition.TABLE, "Swamp")
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = DuelConfig.vs_ai_default(AiProfile.wizard()).for_test(position, 6063)
	screen.config.pace = 1000.0
	add_child_autofree(screen)
	await wait_process_frames(2)
	g = screen.game
	screen._refresh()


func test_a_refused_cast_for_mana_reads_with_a_capital() -> void:
	await _staged(["Forest"], ["Craw Wurm"])
	var wurm: CardInstance = g.players[0].hand[0]
	var refused := g.cast_spell(0, wurm, [])
	assert_true(refused.begins_with("not enough mana for Craw Wurm"), "control: the engine's words: '%s'" % refused)
	screen._report(refused)
	assert_eq(_bar(), "N" + refused.substr(1), "the bar raises the first letter and nothing else")
	assert_eq(screen._prompt_label.get_theme_color("font_color"), DuelScreen.WARNING)
	# A sentence that begins with a card's name is as it was.
	screen._report("Forest is already tapped")
	assert_eq(_bar(), "Forest is already tapped")
	screen._report("{X} must be 0 or more")
	assert_eq(_bar(), "{X} must be 0 or more")
	# The duel log's line begins with a name and keeps the engine's words.
	assert_eq(g.cast_spell(0, wurm, []), refused, "the engine's string is untouched")


func test_a_refused_block_reads_with_a_capital_after_illegal_block() -> void:
	await _open(DuelConfig.hotseat_default())
	var angel := _summon("Serra Angel", 1)
	var bears := _summon("Grizzly Bears", 0)
	g._probing = true
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false
	assert_eq(g.declare_attackers(1, [angel.id]), "")
	for _i in 10:
		if g.awaiting_blockers:
			break
		g.pass_priority(g.priority_player)
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS, "control: the screen asks for the blocks")
	screen._pick_block(bears)
	screen._pick_block(angel)
	assert_true(_bar().begins_with("Illegal block. "), "control: the block was refused: '%s'" % _bar())
	_assert_capital(_bar().trim_prefix("Illegal block. "), "the reason after 'Illegal block.'")


func test_an_illegal_attacker_reads_with_a_capital_after_it() -> void:
	await _open()
	var bears := _summon("Grizzly Bears", 0)
	bears.tapped = true
	g.active_player = 0
	g._step_index = Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS)
	g.awaiting_attackers = true
	screen.mode = DuelScreen.Mode.NORMAL
	# The lineup is asked although nothing can attack (the smoothness
	# campaign of 2026-12-16, sduel-5: with no Stop there it declares itself).
	screen.stops.set_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.COMBAT,
		CombatBar.Slot.DECLARE_ATTACKERS, true)
	screen._refresh()
	screen._on_card_clicked(bears)
	assert_true(_bar().begins_with("Illegal attacker. "), "control: the attacker was refused: '%s'" % _bar())
	_assert_capital(_bar().trim_prefix("Illegal attacker. "), "the reason after 'Illegal attacker.'")


func test_a_hotseat_table_names_the_seat_and_then_the_capital() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = true
	config.rng_seed = 92000
	await _open(config)
	await get_tree().process_frame
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	screen._refresh()
	screen._report("not enough mana for Lightning Bolt ({R})")
	assert_eq(_bar(), "%s — Not enough mana for Lightning Bolt ({R})" % DuelConfig.seat_label(0))


# ------------------------------------------------- a greyed entry's hint --

func test_a_greyed_menu_entrys_hint_reads_with_a_capital() -> void:
	await _staged([], ["Forest", "Forest"])
	var hand: Array = g.players[0].hand
	var forest: CardInstance = hand[1]
	assert_eq(g.play_land(0, hand[0]), "", "control: the turn's land is played")
	assert_false(g.land_drop_available(0))
	screen._open_hand_action_menu(forest)
	var at := screen._hand_action_menu.get_item_index(DuelScreen.HAND_ACTION_CAST)
	assert_true(screen._hand_action_menu.is_item_disabled(at), "control: Play is greyed")
	_assert_capital(screen._hand_action_menu.get_item_tooltip(at), "the greyed entry's hint")
	screen._hand_action_menu.hide()


# ---------------------------------------------------------- the Try out menu --

func test_a_try_out_refusal_reads_with_a_capital() -> void:
	await _staged(["Forest"], ["Craw Wurm"])
	var menu: DuelTryMenu = screen.try_out()
	assert_eq(menu.table_refusal(), "", "control: a test duel has the Try out block")
	var acted: bool = menu.act(func() -> String: return "the computer is thinking")
	assert_false(acted, "control: a door that refuses is not a use")
	assert_eq(_bar(), "The computer is thinking", "its refusal on the bar, with a capital")


# ----------------------------------------------------------- a LAN seat --

func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Capital table", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func test_a_lan_seat_reads_the_referees_refusal_with_a_capital(seat = use_parameters([0, 1])) -> void:
	put_battlefield(seat, "Grizzly Bears")
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.present(_room(seat), true, false)
	await wait_process_frames(3)
	# The referee's answer to an attack over the cap, as the wire carries it.
	view.show_notice(CAP)
	assert_true(_bar(view).begins_with("No more than 2 creatures can attack each combat"),
		"the seat reads it with a capital: '%s'" % _bar(view))
	assert_eq(view._prompt_label.get_theme_color("font_color"), DuelScreen.WARNING)
	view.show_notice("not enough mana for Lightning Bolt ({R})")
	assert_eq(_bar(view), "Not enough mana for Lightning Bolt ({R})")
