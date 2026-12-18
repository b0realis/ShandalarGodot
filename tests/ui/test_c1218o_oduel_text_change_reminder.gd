extends GutTest
## THE TEXT-CHANGE REMINDER NAMES ITS CARD AND ITS DURATION (campaign
## 2026-12-18, oduel D1; Feature Ledger duel-063). The reminder behind a
## permanent whose text a card changed was named by the change's KIND —
## Magical Hack for a land type, Sleight of Mind for a color word — and
## always said the change lasted until the object left play. Whim of
## Volrath's change ends at end of turn and Mind Bend's is Mind Bend's, so
## the reminder now names the card that really made the change (the engine
## keeps it beside the change: [method MtgGame.text_change_notes]) and says
## the change's real duration. Every text-changing card of the pool: Magical
## Hack and Sleight of Mind (base), Quarum Trench Gnomes (Legends), Balduvian
## Shaman (Pack 3), Mind Bend (Pack 8), Whim of Volrath (Pack 9).

const PACKS: Array[String] = ["pack-8", "pack-9"]
const LEAVES := "Lasts until the affected object leaves play."
const EOT := "Lasts until end of turn."

var screen: DuelScreen
var g: MtgGame


func before_all() -> void:
	CardPacks.set_enabled_many(PACKS, true)


func after_all() -> void:
	for id in PACKS:
		CardPacks.set_enabled(id, false)
	DuelOptions.set_toggle(EffectCards.TOGGLE, false)


func before_each() -> void:
	DuelOptions.set_toggle(EffectCards.TOGGLE, false)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	g = screen.game
	g.agents[0] = DecisionAgent.new()
	g.agents[1] = DecisionAgent.new()
	g.active_player = 0
	g.priority_player = 0
	g._step_index = Mtg.STEP_ORDER.find(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _card(card_name: String, pid := 0) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _hand(card_name: String, pid := 0) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[pid].hand.append(inst)
	return inst


func _faces(root: Node) -> Array[MiniCard]:
	var out: Array[MiniCard] = []
	if root is MiniCard:
		out.append(root)
	for child in root.get_children():
		out.append_array(_faces(child))
	return out


func _ghosts(root: Node) -> Array[MiniCard]:
	var out: Array[MiniCard] = []
	for face in _faces(root):
		if String(face.name).begins_with("TextChangeGhost"):
			out.append(face)
	return out


## The reminders behind [param host], in the order of its changes
## (`TextChangeGhost0` is the first change's).
func _reminders(host: CardInstance) -> Array[MiniCard]:
	var widget := screen._make_widget(host)
	add_child_autofree(widget)
	var ghosts := _ghosts(widget)
	ghosts.sort_custom(func(a: MiniCard, b: MiniCard) -> bool: return String(a.name) < String(b.name))
	return ghosts


func _resolve_all() -> void:
	var passes := 0
	while not g.stack.is_empty() and passes < 8:
		assert_eq(g.pass_priority(g.priority_player), "")
		passes += 1


## [param spell_name] cast by seat 0 at [param host] and resolved, the
## computer's first answers choosing its words.
func _cast_at(spell_name: String, host: CardInstance, color: int) -> CardInstance:
	var spell := _hand(spell_name)
	g.players[0].mana_pool.add(color, 1)
	assert_eq(g.cast_spell(0, spell, [TargetRef.card(host)]), "")
	_resolve_all()
	return spell


func test_whim_of_volrath_names_itself_and_ends_at_end_of_turn() -> void:
	var swamp := _card("Swamp", 1)
	_cast_at("Whim of Volrath", swamp, Mtg.ManaColor.U)
	assert_eq(swamp.text_changes.size(), 1, "the land's text changed")
	var ghosts := _reminders(swamp)
	assert_eq(ghosts.size(), 1)
	if ghosts.is_empty():
		return
	assert_eq(ghosts[0].instance.data.card_name, "Whim of Volrath",
		"the card that made the change, not Magical Hack")
	assert_string_contains(ghosts[0].tooltip_text, EOT)
	assert_false(ghosts[0].tooltip_text.contains(LEAVES), "it does not last until the land leaves play")
	g._cleanup_step()
	assert_true(swamp.text_changes.is_empty(), "the change ended at cleanup")
	assert_eq(_reminders(swamp).size(), 0, "and so did its reminder")


func test_mind_bend_names_itself_and_lasts_until_the_permanent_leaves_play() -> void:
	var knight := _card("White Knight", 1)
	_cast_at("Mind Bend", knight, Mtg.ManaColor.U)
	var ghosts := _reminders(knight)
	assert_eq(ghosts.size(), 1)
	if ghosts.is_empty():
		return
	assert_eq(ghosts[0].instance.data.card_name, "Mind Bend", "not Sleight of Mind")
	assert_string_contains(ghosts[0].tooltip_text, "Color words / protection: Black becomes")
	assert_string_contains(ghosts[0].tooltip_text, LEAVES)
	g._cleanup_step()
	assert_eq(_reminders(knight).size(), 1, "indefinite: it stays at cleanup")


func test_quarum_trench_gnomes_names_itself() -> void:
	var gnomes := _card("Quarum Trench Gnomes")
	var plains := _card("Plains", 1)
	assert_eq(g.activate_ability(0, gnomes, 0, [TargetRef.card(plains)]), "")
	_resolve_all()
	var ghosts := _reminders(plains)
	assert_eq(ghosts.size(), 1)
	if ghosts.is_empty():
		return
	assert_eq(ghosts[0].instance.data.card_name, "Quarum Trench Gnomes")
	assert_string_contains(ghosts[0].tooltip_text, "Mana production: White becomes Colorless.")
	assert_string_contains(ghosts[0].tooltip_text, LEAVES)


func test_two_cards_on_one_land_are_two_reminders_each_with_its_own_end() -> void:
	var swamp := _card("Swamp", 1)
	_cast_at("Magical Hack", swamp, Mtg.ManaColor.U)
	var changed_to := String(swamp.text_changes[0]["to"])
	_cast_at("Whim of Volrath", swamp, Mtg.ManaColor.U)
	assert_eq(swamp.text_changes.size(), 2, "both changes stand, in order (%s)" % changed_to)
	var ghosts := _reminders(swamp)
	assert_eq(ghosts.size(), 2)
	if ghosts.size() < 2:
		return
	assert_eq(ghosts[0].instance.data.card_name, "Magical Hack")
	assert_string_contains(ghosts[0].tooltip_text, LEAVES)
	assert_eq(ghosts[1].instance.data.card_name, "Whim of Volrath")
	assert_string_contains(ghosts[1].tooltip_text, EOT)
	g._cleanup_step()
	ghosts = _reminders(swamp)
	assert_eq(ghosts.size(), 1, "Whim's change ended; the Hack's stays")
	if not ghosts.is_empty():
		assert_eq(ghosts[0].instance.data.card_name, "Magical Hack")
		assert_string_contains(ghosts[0].tooltip_text, LEAVES)


func test_the_engine_keeps_who_made_each_change_and_for_how_long() -> void:
	var swamp := _card("Swamp", 1)
	_cast_at("Whim of Volrath", swamp, Mtg.ManaColor.U)
	var notes := g.text_change_notes(swamp)
	assert_eq(notes.size(), 1)
	if notes.is_empty():
		return
	assert_eq(String(notes[0]["source"]), "Whim of Volrath")
	assert_true(bool(notes[0]["until_eot"]))
	assert_eq(String(notes[0]["kind"]), "land_type")
	var keys: Array = swamp.text_changes[0].keys()
	keys.sort()
	assert_eq(keys, ["from", "kind", "to"], "the change itself keeps the shape the network validates")
	# A change made outside any resolution names no card.
	var forest := _card("Forest")
	g.change_text(forest, "land_type", "forest", "island")
	assert_eq(String(g.text_change_notes(forest)[0]["source"]), "")
	assert_false(bool(g.text_change_notes(forest)[0]["until_eot"]))
	# A new object (CR 400.7) has no text changes and no record of the old ones.
	g.return_to_hand(forest)
	g._put_on_battlefield(forest, 0)
	assert_true(g.text_change_notes(forest).is_empty())
	g.change_text(forest, "land_type", "forest", "plains")
	assert_eq(g.text_change_notes(forest).size(), 1, "the old object's record is gone")


func test_the_search_journal_undoes_the_record() -> void:
	var swamp := _card("Swamp", 1)
	var mark := g.make_mark()
	g.change_text(swamp, "land_type", "swamp", "island", true)
	assert_eq(g.text_change_notes(swamp).size(), 1)
	g.unmake_to(mark)
	g.end_search()
	assert_true(swamp.text_changes.is_empty())
	assert_true(g._text_change_sources.is_empty(), "the record is undone with the change")


func test_a_lan_guest_reads_the_card_and_the_end_from_its_view() -> void:
	# The guest's detached card carries the host's text changes as public
	# facts ([SgCardPresentation], `sg_text_effects`); a view that carries
	# who made each change and whether it ends at end of turn is read the
	# same way as the local engine.
	var guest := _card("Swamp", 1)
	guest.set_meta("sg_text_effects", [{"kind": "land_type", "from": "swamp", "to": "island",
		"source": "Whim of Volrath", "until_eot": true}])
	var ghosts := _reminders(guest)
	assert_eq(ghosts.size(), 1)
	if not ghosts.is_empty():
		assert_eq(ghosts[0].instance.data.card_name, "Whim of Volrath")
		assert_string_contains(ghosts[0].tooltip_text, EOT)
	# A view without them reads as it always did: named by the kind.
	var older := _card("Swamp", 1)
	older.set_meta("sg_text_effects", [{"kind": "land_type", "from": "swamp", "to": "island"}])
	ghosts = _reminders(older)
	assert_eq(ghosts.size(), 1)
	if not ghosts.is_empty():
		assert_eq(ghosts[0].instance.data.card_name, "Magical Hack")
		assert_string_contains(ghosts[0].tooltip_text, LEAVES)


func test_with_effect_cards_shown_the_change_stays_one_reminder() -> void:
	DuelOptions.set_toggle(EffectCards.TOGGLE, true)
	var swamp := _card("Swamp", 1)
	_cast_at("Whim of Volrath", swamp, Mtg.ManaColor.U)
	screen._refresh()
	var widget := screen._make_widget(swamp)
	add_child_autofree(widget)
	assert_eq(_ghosts(widget).size(), 1)
	var effect_cards := 0
	for face in _faces(widget):
		if EffectCards.is_effect(face.instance.data):
			effect_cards += 1
	assert_eq(effect_cards, 0, "no effect card repeats the text change")
	assert_eq(screen._fan_steps(swamp), 1)


func test_a_lan_seat_is_sent_the_card_and_the_end_and_shows_them() -> void:
	# The referee's view of the card (protocol 41) carries who made the
	# change and its end; the seat's card, built from that view as a LAN
	# seat builds it, wears the same reminder as the host's.
	var swamp := _card("Swamp", 1)
	_cast_at("Whim of Volrath", swamp, Mtg.ManaColor.U)
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	var cards := duel._cards(0, [swamp])
	assert_true(SgViewProtocol.cards(cards), "the view validates")
	var row: Dictionary = JSON.parse_string(JSON.stringify(cards[0]))
	assert_eq(String(row.text_effects[0].source), "Whim of Volrath")
	assert_true(bool(row.text_effects[0].until_eot))
	var seat_card := SgCardPresentation.make(row, 0, Mtg.Zone.BATTLEFIELD)
	var ghosts := _reminders(seat_card)
	assert_eq(ghosts.size(), 1)
	if not ghosts.is_empty():
		assert_eq(ghosts[0].instance.data.card_name, "Whim of Volrath")
		assert_string_contains(ghosts[0].tooltip_text, EOT)
