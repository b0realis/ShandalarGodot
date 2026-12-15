extends GameTest
## THE EFFECT CARDS' NOTES (campaign 2026-12-15, pfx — `Show invisible
## effects`, Ctrl+I): [EffectNotes] says each lasting effect of the first
## slice in one line, with the card it came from, for exactly as long as
## the effect lasts.
##
## The slice (the owner's pick): pumps and weakenings, abilities granted
## until end of turn, regeneration shields, destruction at end of turn,
## delayed triggers. Every kind is made here the way a duel makes it — a
## spell cast, an ability paid — and then ENDED the way a duel ends it (the
## turn, the shield used, the permanent gone), and the note must go with
## it. The reader writes nothing, the engine remembers a regeneration
## shield's source like every other floating row's (journaled, in the
## snapshot, never a face-down card's name), and what is left for later
## says nothing yet.

func before_each() -> void:
	super.before_each()
	# Shields stand until cleanup and delayed triggers use the stack: the
	# fresh profile's rules.
	g.rules.set_preset("modern")


func _cast(card_name: String, targets: Array = []) -> void:
	var card := give_hand(0, card_name)
	for color in Mtg.WUBRG:
		add_mana(0, color, 3)
	assert_ok(g.cast_spell(0, card, targets))
	resolve_stack()
	g.players[0].mana_pool.clear()


func _use(inst: CardInstance, targets: Array = [], index := 0) -> void:
	for color in Mtg.WUBRG:
		add_mana(0, color, 3)
	assert_ok(g.activate_ability(0, inst, index, targets))
	resolve_stack()
	g.players[0].mana_pool.clear()


func _texts(notes: Array) -> Array:
	var out: Array = []
	for note in notes:
		out.append("%s: %s" % [note["title"], note["text"]])
	return out


func _sources(notes: Array) -> Array:
	var out: Array = []
	for note in notes:
		out.append(String(note["source"]))
	return out


# ============================================================ 1. pumps --

func test_a_giant_growth_is_a_powerup_effect_until_end_of_turn() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	assert_eq(EffectNotes.on_permanent(g, bear).size(), 0, "control: nothing yet")
	_cast("Giant Growth", [TargetRef.card(bear)])
	var notes := EffectNotes.on_permanent(g, bear)
	assert_eq(_texts(notes), ["PowerUp Effect: Grizzly Bears gains +3/+3 until end of turn."])
	assert_eq(notes[0]["source"], "Giant Growth", "the card it came from")
	assert_eq(int(notes[0]["host"]), bear.id)
	assert_eq(int(notes[0]["player"]), 0)
	advance_to_next_turn()
	assert_eq(EffectNotes.all(g).size(), 0, "cleanup took the effect, and its note")


func test_the_note_goes_with_its_permanent() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Giant Growth", [TargetRef.card(bear)])
	assert_eq(EffectNotes.all(g).size(), 1)
	g.destroy(bear, false)
	assert_eq(bear.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(EffectNotes.all(g).size(), 0, "no permanent, no effect card")


func test_a_repeated_pump_is_one_note_that_counts_up() -> void:
	# 1997: `Shivan Dragon gains +|n/+0 until end of turn.`
	var dragon := put_battlefield(0, "Shivan Dragon")
	for _i in 3:
		_use(dragon)
	assert_eq(_texts(EffectNotes.on_permanent(g, dragon)),
		["PowerUp Effect: Shivan Dragon gains +3/+0 until end of turn."])
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Giant Growth", [TargetRef.card(dragon)])
	assert_eq(_sources(EffectNotes.on_permanent(g, dragon)), ["Shivan Dragon", "Giant Growth"],
		"another card's pump is another note")
	assert_eq(EffectNotes.on_permanent(g, bear).size(), 0, "and it is the Dragon's alone")


# ======================================================== 1. weakenings --

func test_a_penalty_is_a_weakness_effect() -> void:
	var gypsies := put_battlefield(0, "Pradesh Gypsies")
	var giant := put_battlefield(1, "Hill Giant")
	_use(gypsies, [TargetRef.card(giant)])
	var notes := EffectNotes.on_permanent(g, giant)
	assert_eq(_texts(notes), ["Weakness Effect: Hill Giant gets -2/-0 until end of turn."])
	assert_eq(notes[0]["source"], "Pradesh Gypsies")
	assert_eq(int(notes[0]["player"]), 1, "it sits on the giant's side")
	advance_to_next_turn()
	assert_eq(EffectNotes.all(g).size(), 0)


func test_a_penalty_with_an_ability_reads_as_1997s_ability_effect() -> void:
	# The owner's own 1997 reference card: `Urza's Avenger gets -|n/-|n and
	# gains |a until end of turn.`, titled `Ability Effect`.
	var bear := put_battlefield(0, "Grizzly Bears")
	g.continuous.add_until_eot_pump(bear.id, -1, -1, [Mtg.Keyword.FLYING])
	assert_eq(_texts(EffectNotes.on_permanent(g, bear)),
		["Ability Effect: Grizzly Bears gets -1/-1 and gains flying until end of turn."])
	var giant := put_battlefield(0, "Hill Giant")
	g.continuous.add_until_eot_pump(giant.id, 2, 0, [Mtg.Keyword.TRAMPLE])
	assert_eq(_texts(EffectNotes.on_permanent(g, giant)),
		["PowerUp Effect: Hill Giant gains +2/+0 and trample until end of turn."],
		"a bonus with one stays a PowerUp Effect (Berserk)")


# ==================================================== 2. granted abilities --

func test_a_granted_keyword_is_an_ability_effect() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Jump", [TargetRef.card(bear)])
	var notes := EffectNotes.on_permanent(g, bear)
	assert_eq(_texts(notes), ["Ability Effect: Grizzly Bears gains flying until end of turn."])
	assert_eq(notes[0]["source"], "Jump")
	advance_to_next_turn()
	assert_eq(EffectNotes.all(g).size(), 0)


func test_landwalk_protection_rampage_and_end_of_combat_grants_read_too() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	g.continuous.add_until_eot_landwalk(bear.id, ["island"])
	g.continuous.add_until_eot_protection(bear.id, Mtg.ManaColor.W | Mtg.ManaColor.R)
	g.continuous.add_until_eot_rampage(bear.id, 2)
	g.continuous.add_until_eot_keywords(bear.id, [Mtg.Keyword.BANDING, Mtg.Keyword.FIRST_STRIKE], true)
	assert_eq(_texts(EffectNotes.on_permanent(g, bear)), [
		"Ability Effect: Grizzly Bears gains banding and first strike until end of combat.",
		"Ability Effect: Grizzly Bears gains islandwalk until end of turn.",
		"Ability Effect: Grizzly Bears gains protection from white and red until end of turn.",
		"Ability Effect: Grizzly Bears gains rampage 2 until end of turn.",
	])
	assert_eq(_sources(EffectNotes.on_permanent(g, bear)), ["", "", "", ""],
		"nothing was resolving: no card is named")
	g.continuous.expire_end_of_combat()
	assert_eq(EffectNotes.on_permanent(g, bear).size(), 3, "the combat's grant went with the combat")
	g.continuous.expire_until_eot()
	assert_eq(EffectNotes.on_permanent(g, bear).size(), 0)


func test_unblockable_reads_as_1997s_combat_effect() -> void:
	# Dwarven Warriors, 1997: `Combat Effect` — `Target creature is
	# unblockable until end of turn.`
	var warriors := put_battlefield(0, "Dwarven Warriors")
	var goblin := put_battlefield(0, "Mons's Goblin Raiders")
	_use(warriors, [TargetRef.card(goblin)])
	var notes := EffectNotes.on_permanent(g, goblin)
	assert_eq(_texts(notes),
		["Combat Effect: Mons's Goblin Raiders is unblockable until end of turn."])
	assert_eq(notes[0]["source"], "Dwarven Warriors")


# ================================================= 3. regeneration shields --

func test_a_regeneration_shield_names_what_raised_it() -> void:
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	_use(skeletons)
	var notes := EffectNotes.on_permanent(g, skeletons)
	assert_eq(_texts(notes), ["Regeneration Effect: The next time Drudge Skeletons would be destroyed this turn, it regenerates instead."])
	assert_eq(notes[0]["source"], "Drudge Skeletons")
	assert_eq(skeletons.regeneration_sources, {0: "Drudge Skeletons"})
	_use(skeletons)
	assert_eq(_texts(EffectNotes.on_permanent(g, skeletons)), ["Regeneration Effect: The next 2 times Drudge Skeletons would be destroyed this turn, it regenerates instead."],
		"two shields from one card are one note")


func test_a_shield_from_another_card_wears_that_cards_name() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Death Ward", [TargetRef.card(bear)])
	assert_eq(_sources(EffectNotes.on_permanent(g, bear)), ["Death Ward"])
	var aura := give_hand(0, "Regeneration")
	g.attach_aura_from_anywhere(aura, bear, 0)
	_use(aura)
	assert_eq(_sources(EffectNotes.on_permanent(g, bear)), ["Death Ward", "Regeneration"],
		"each source its own note")
	assert_eq(bear.regeneration_shields, 2)


func test_the_note_leaves_when_the_shield_is_used() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Death Ward", [TargetRef.card(bear)])
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	_use(skeletons)
	_use(skeletons)
	g.destroy(bear)
	assert_eq(bear.zone, Mtg.Zone.BATTLEFIELD, "control: it regenerated")
	assert_eq(EffectNotes.on_permanent(g, bear).size(), 0, "the one shield is spent")
	assert_true(bear.regeneration_sources.is_empty())
	g.destroy(skeletons)
	assert_eq(_texts(EffectNotes.on_permanent(g, skeletons)), ["Regeneration Effect: The next time Drudge Skeletons would be destroyed this turn, it regenerates instead."],
		"one of two is spent")
	assert_eq(skeletons.regeneration_sources, {0: "Drudge Skeletons"})


func test_the_note_leaves_at_end_of_turn() -> void:
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	_use(skeletons)
	advance_to_next_turn()
	assert_eq(skeletons.regeneration_shields, 0, "control: shields last a turn")
	assert_true(skeletons.regeneration_sources.is_empty())
	assert_eq(EffectNotes.all(g).size(), 0)


func test_a_permanents_own_standing_shield_is_no_effect_card() -> void:
	# Clergy of the Holy Nimbus keeps one shield up by its own printed rule:
	# 1997's second family, which is not built.
	var clergy := put_battlefield(0, "Clergy of the Holy Nimbus")
	g.recalculate()
	assert_eq(clergy.regeneration_shields, 1, "control: the standing shield")
	assert_eq(EffectNotes.on_permanent(g, clergy).size(), 0)
	_cast("Death Ward", [TargetRef.card(clergy)])
	assert_eq(_sources(EffectNotes.on_permanent(g, clergy)), ["Death Ward"],
		"a shield a spell raised on it is one")


func test_a_face_down_source_is_never_named() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var masked := put_battlefield(0, "Drudge Skeletons")
	masked.face_down = true
	var item := StackItem.new()
	item.kind = Mtg.StackKind.ABILITY
	item.card = masked
	g._resolving_item = item
	g._resolving_source = masked.data.card_name
	assert_eq(g.floating_effect_source(), "", "the stamp itself is empty")
	g.add_regeneration_shield(bear)
	g.continuous.add_until_eot_pump(bear.id, 1, 1)
	g._resolving_item = null
	g._resolving_source = ""
	assert_eq(_sources(EffectNotes.on_permanent(g, bear)), ["", ""],
		"the effects are said, the card is not")
	assert_eq(EffectNotes.on_permanent(g, masked).size(), 0)
	g.add_regeneration_shield(masked)
	assert_eq(EffectNotes.on_permanent(g, masked).size(), 0,
		"and a face-down permanent gets no note at all: its name is in every line")


# ============================================== 4. destruction at end of turn --

func test_a_stone_giants_throw_is_two_notes_of_one_source() -> void:
	var stone := put_battlefield(0, "Stone Giant")
	var goblin := put_battlefield(0, "Mons's Goblin Raiders")
	_use(stone, [TargetRef.card(goblin)])
	var notes := EffectNotes.on_permanent(g, goblin)
	assert_eq(_texts(notes), [
		"Ability Effect: Mons's Goblin Raiders gains flying until end of turn.",
		"Death Effect: Mons's Goblin Raiders is destroyed at end of turn.",
	])
	assert_eq(_sources(notes), ["Stone Giant", "Stone Giant"])
	advance_to_next_turn()
	assert_eq(goblin.zone, Mtg.Zone.GRAVEYARD, "control: it was destroyed")
	assert_eq(EffectNotes.all(g).size(), 0)


func test_a_sacrifice_at_end_of_turn_says_so_and_end_of_combat_is_not_read_yet() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	g.doom_at_next_end_step(bear, false, false, true)
	assert_eq(_texts(EffectNotes.on_permanent(g, bear)),
		["Death Effect: Grizzly Bears is sacrificed at end of turn."])
	var giant := put_battlefield(0, "Hill Giant")
	g.doom_at_end_of_combat(giant)
	assert_false(g.pool_doom_of(giant).is_empty(), "control: it is doomed")
	assert_eq(EffectNotes.on_permanent(g, giant).size(), 0, "left for later")


func test_berserks_price_shows_once_it_attacked() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Berserk", [TargetRef.card(bear)])
	assert_eq(_texts(EffectNotes.on_permanent(g, bear)),
		["PowerUp Effect: Grizzly Bears gains +2/+0 and trample until end of turn."],
		"no doom while it has not attacked")
	bear.attacked_this_turn = true
	var notes := EffectNotes.on_permanent(g, bear)
	assert_eq(notes.size(), 2)
	assert_eq(notes[1]["text"], "Grizzly Bears is destroyed at end of turn.")
	assert_eq(notes[1]["source"], "Berserk")


# ====================================================== 5. delayed triggers --

func test_a_rukh_eggs_bird_waits_as_its_controllers_note() -> void:
	var egg := put_battlefield(1, "Rukh Egg")
	assert_eq(EffectNotes.loose(g, 1).size(), 0)
	_cast("Lightning Bolt", [TargetRef.card(egg)])
	assert_eq(egg.zone, Mtg.Zone.GRAVEYARD, "control: the egg cracked")
	var notes := EffectNotes.loose(g, 1)
	assert_eq(_texts(notes), ["Rukh Egg: Put a Rukh token into play at end of turn."])
	assert_eq(notes[0]["source"], "Rukh Egg")
	assert_eq(int(notes[0]["host"]), -1, "no permanent under it")
	assert_eq(int(notes[0]["player"]), 1)
	assert_eq(EffectNotes.loose(g, 0).size(), 0, "it is the egg's controller's")
	advance_to_next_turn()
	var birds := 0
	for inst in g.players[1].battlefield:
		if inst.data.card_name == "Rukh":
			birds += 1
	assert_eq(birds, 1, "control: the bird came")
	assert_eq(EffectNotes.all(g).size(), 0, "and the note left with the trigger")


func test_the_other_delayed_queues_read_with_their_own_words() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	g.schedule_end_step_action(func() -> void: pass, bear, 0, "At end of turn, something happens.")
	g.schedule_cleanup_action(func(_game: MtgGame) -> void: pass, bear, 0,
		"At the next cleanup, something else happens.")
	g.schedule_delayed_trigger(TriggeredAbility.new(Mtg.EventType.UPKEEP_START,
		func(_game: MtgGame, _source: CardInstance, _event: GameEvent) -> void: pass,
		"At your next upkeep, a third thing happens."), 0, bear)
	assert_eq(_texts(EffectNotes.loose(g, 0)), [
		"Grizzly Bears: At your next upkeep, a third thing happens.",
		"Grizzly Bears: At end of turn, something happens.",
		"Grizzly Bears: At the next cleanup, something else happens.",
	])
	bear.face_down = true
	assert_eq(_texts(EffectNotes.loose(g, 0))[0],
		"Effect: At your next upkeep, a third thing happens.", "a face-down source is not named")
	assert_eq(_sources(EffectNotes.loose(g, 0)), ["", "", ""])


# ============================================ what is left for later says nothing --

func test_kinds_outside_the_first_slice_have_no_note_yet() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	var circle := put_battlefield(0, "Circle of Protection: Red")
	put_battlefield(1, "Hill Giant")
	_cast("Fog")
	_use(circle)
	assert_false(g.players[0].prevention_shield_filters.is_empty(), "control: the Circle's shield")
	assert_true(g.combat_damage_prevented, "control: the Fog")
	g.continuous.add_until_eot_loss(bear.id, [Mtg.Keyword.FLYING])
	g.continuous.add_until_eot_base_pt(bear.id, 0, 2)
	g.continuous.add_until_eot_color(bear.id, Mtg.ManaColor.U)
	g.continuous.add_until_eot_combat_prevention(bear.id, true, true)
	g.continuous.add_until_eot_pt_switch(bear.id)
	bear.regeneration_banned_this_turn = true
	bear.skip_next_untap = true
	bear.must_attack_this_turn = true
	assert_eq(EffectNotes.all(g).size(), 0)
	assert_eq(g.player_damage_effects(0).size(), 2,
		"a player's shields stay with the portrait's shield chip")


# ================================== nothing is written; the journal; the snapshot --

## The table every kind is made on: `[bear, skeletons, stone giant, goblin,
## the opponent's egg, Giant Growth, Jump, Lightning Bolt]`, the three
## spells in hand and the mana for everything in the pool — so that the
## moves themselves ([method _play_every_kind]) are engine calls only,
## which is what a search makes.
func _make_every_kind() -> Array:
	var cards: Array = [put_battlefield(0, "Grizzly Bears"), put_battlefield(0, "Drudge Skeletons"),
		put_battlefield(0, "Stone Giant"), put_battlefield(0, "Mons's Goblin Raiders"),
		put_battlefield(1, "Rukh Egg"),
		give_hand(0, "Giant Growth"), give_hand(0, "Jump"), give_hand(0, "Lightning Bolt")]
	for color in Mtg.WUBRG:
		add_mana(0, color, 4)
	return cards


func _play_every_kind(cards: Array) -> void:
	assert_ok(g.cast_spell(0, cards[5], [TargetRef.card(cards[0])]))
	resolve_stack()
	assert_ok(g.cast_spell(0, cards[6], [TargetRef.card(cards[0])]))
	resolve_stack()
	assert_ok(g.activate_ability(0, cards[1], 0))
	resolve_stack()
	assert_ok(g.activate_ability(0, cards[2], 0, [TargetRef.card(cards[3])]))
	resolve_stack()
	assert_ok(g.cast_spell(0, cards[7], [TargetRef.card(cards[4])]))
	resolve_stack()


func test_the_search_journal_unmakes_every_note() -> void:
	var cards := _make_every_kind()
	assert_ok(g.activate_ability(0, cards[1], 0))   # one shield stands before the search
	resolve_stack()
	var before := EffectNotes.all(g).duplicate(true)
	var shields_before: Dictionary = (cards[1] as CardInstance).regeneration_sources.duplicate()
	assert_eq(before.size(), 1)
	var mark := g.make_mark()
	_play_every_kind(cards)
	assert_eq(EffectNotes.all(g).size(), 6,
		"control: pump, flying, two shields as one, flying, doom, bird")
	g.unmake_to(mark)
	g.end_search()
	assert_eq(EffectNotes.all(g), before, "every note the search made is unmade")
	assert_eq((cards[1] as CardInstance).regeneration_sources, shields_before)
	assert_eq((cards[1] as CardInstance).regeneration_shields, 1)
	assert_eq((cards[4] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, "control: the egg is whole again")


func test_a_shield_used_inside_a_search_comes_back_with_its_name() -> void:
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	_use(skeletons)
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Death Ward", [TargetRef.card(skeletons)])
	assert_eq(skeletons.regeneration_sources, {0: "Drudge Skeletons", 1: "Death Ward"})
	var mark := g.make_mark()
	g.destroy(skeletons)
	assert_eq(skeletons.regeneration_sources, {0: "Death Ward"}, "control: the oldest was used")
	g.destroy(bear, false)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(skeletons.regeneration_sources, {0: "Drudge Skeletons", 1: "Death Ward"})
	assert_eq(_sources(EffectNotes.on_permanent(g, skeletons)), ["Drudge Skeletons", "Death Ward"])


func test_a_snapshot_puts_every_note_back() -> void:
	var cards := _make_every_kind()
	assert_ok(g.activate_ability(0, cards[1], 0))
	resolve_stack()
	var before := EffectNotes.all(g).duplicate(true)
	var snap := GameSnapshot.take(g)
	_play_every_kind(cards)
	assert_eq(EffectNotes.all(g).size(), 6)
	snap.restore()
	assert_eq(EffectNotes.all(g), before, "the rewind leaves no note behind")
	assert_eq((cards[1] as CardInstance).regeneration_sources, {0: "Drudge Skeletons"})


func test_reading_the_notes_writes_nothing() -> void:
	var cards := _make_every_kind()
	_play_every_kind(cards)
	var before := _state()
	var rng := g.rng.state
	for _i in 3:
		EffectNotes.all(g)
		g.effect_notes_on(cards[0])
		g.effect_notes_loose(1)
	assert_eq(g.rng.state, rng)
	assert_eq(_state(), before, "every mutable field is as it was")


## Every mutable field of the game as text, as [GameSnapshot] defines
## "mutable" — the same walk `tests/ai/test_undo_log.gd` compares by.
func _state() -> Array:
	var snap := GameSnapshot.take(g)
	var out: Array = []
	for i in snap._objects.size():
		var props: Array = snap._props[i]
		var values: Array = snap._values[i]
		var k := 0
		for group in [props[0], props[1]]:
			for name in group:
				out.append("%s.%s=%s" % [(snap._objects[i] as Object).get_script().get_global_name(),
					name, var_to_str(values[k]) if not (values[k] is Object) else str(values[k])])
				k += 1
	snap.restore()
	return out


func test_the_stamp_is_never_read_by_a_rule() -> void:
	# The same duel with and without the source hook plays the same: the
	# names ride on the rows and nothing asks for them.
	var bear := put_battlefield(0, "Grizzly Bears")
	_cast("Giant Growth", [TargetRef.card(bear)])
	assert_eq([bear.cur_power, bear.cur_toughness], [5, 5])
	for row in g.continuous._floating:
		assert_eq(row["src"], "Giant Growth")
		row["src"] = "Somebody Else"
	g.recalculate()
	assert_eq([bear.cur_power, bear.cur_toughness], [5, 5])
	advance_to_next_turn()
	assert_eq([bear.cur_power, bear.cur_toughness], [2, 2])
