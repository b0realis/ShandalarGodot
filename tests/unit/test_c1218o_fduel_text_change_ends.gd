extends GameTest
## A TEXT CHANGE MADE ON A SPELL ENDS WHEN IT LEAVES THE STACK (bug-fix
## campaign 2026-12-18, fduel; hduel-3).
##
## Magical Hack or Sleight of Mind may change the text of a SPELL. Off the
## stack the card is a new object (CR 400.7): countered (to the graveyard,
## the library's top, exile), resolved or fizzled into the graveyard, it no
## longer carries the change — cast again, it reads as printed. Only the
## permanent a resolving permanent spell becomes keeps it (CR 400.7a). Until
## now the change was cleared only as a card left the BATTLEFIELD, so a
## Memory Lapsed Bog Wraith came back with the Hack's islandwalk. The end
## is journaled: a search that counters the spell and is unwound gets the
## change back.

const B := Mtg.ManaColor.B
const U := Mtg.ManaColor.U
const R := Mtg.ManaColor.R


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


## Seat 0 casts Bog Wraith; it waits on the stack with priority on seat 1.
func _cast_wraith() -> CardInstance:
	var wraith := give_hand(0, "Bog Wraith")
	add_mana(0, B, 4)
	assert_ok(g.cast_spell(0, wraith, []))
	assert_ok(g.pass_priority(0))
	assert_eq(wraith.zone, Mtg.Zone.STACK)
	return wraith


## The Hack's change, made on the Wraith on the stack (setup).
func _islandwalk(wraith: CardInstance) -> void:
	g.change_text(wraith, "land_type", "swamp", "island")
	assert_eq(wraith.text_changes.size(), 1, "precondition: changed on the stack")


func _no_change(card: CardInstance, label: String) -> void:
	assert_eq(card.text_changes.size(), 0, label + ": no text change")
	assert_eq(g.text_change_notes(card).size(), 0, label + ": nothing to remind")
	for row in g._text_change_sources:
		assert_ne(int(row["id"]), card.id, label + ": no source row left behind")


func test_a_hacked_spell_countered_into_the_graveyard_loses_the_change() -> void:
	var wraith := _cast_wraith()
	var hack := give_hand(1, "Magical Hack")
	add_mana(1, U, 1)
	assert_ok(g.cast_spell(1, hack, [TargetRef.card(wraith)]))
	assert_ok(g.pass_priority(1))
	assert_ok(g.pass_priority(0))   # the Hack resolves
	assert_eq(hack.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(wraith.zone, Mtg.Zone.STACK)
	assert_eq(wraith.text_changes.size(), 1, "precondition: the Hack changed the spell")
	assert_ok(g.pass_priority(g.priority_player))
	assert_eq(g.priority_player, 1)
	var counter := give_hand(1, "Counterspell")
	add_mana(1, U, 2)
	assert_ok(g.cast_spell(1, counter, [TargetRef.card(wraith)]))
	resolve_stack()
	assert_eq(wraith.zone, Mtg.Zone.GRAVEYARD)
	_no_change(wraith, "countered")


func test_a_memory_lapsed_spell_drawn_and_cast_again_reads_as_printed() -> void:
	var wraith := _cast_wraith()
	_islandwalk(wraith)
	g.counter_spell(wraith, Mtg.Zone.LIBRARY)
	assert_eq(wraith.zone, Mtg.Zone.LIBRARY)
	_no_change(wraith, "on the library's top")
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_eq(wraith.zone, Mtg.Zone.HAND, "drawn")
	add_mana(0, B, 4)
	assert_ok(g.cast_spell(0, wraith, []))
	_no_change(wraith, "cast again")
	resolve_stack()
	assert_eq(wraith.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(Array(wraith.cur_landwalk), ["swamp"], "swampwalk, as printed")


func test_an_instant_changed_on_the_stack_loses_it_as_it_resolves() -> void:
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, R, 1)
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	g.change_text(bolt, "color_word", R, U)
	assert_eq(bolt.text_changes.size(), 1, "precondition")
	resolve_stack()
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD)
	_no_change(bolt, "resolved")


func test_a_spell_exiled_by_a_counter_loses_the_change() -> void:
	var wraith := _cast_wraith()
	_islandwalk(wraith)
	g.counter_spell(wraith, Mtg.Zone.EXILE)
	assert_eq(wraith.zone, Mtg.Zone.EXILE)
	_no_change(wraith, "exiled")


## CR 400.7a: the permanent a resolving permanent spell becomes keeps the
## change made to the spell (Magical Hack's "rides along into play").
func test_a_permanent_spell_that_resolves_keeps_the_change() -> void:
	var wraith := _cast_wraith()
	_islandwalk(wraith)
	resolve_stack()
	assert_eq(wraith.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(wraith.text_changes.size(), 1, "kept (CR 400.7a)")
	assert_eq(Array(wraith.cur_landwalk), ["island"])
	assert_eq(g.text_change_notes(wraith).size(), 1)


## Desertion's "put that card onto the battlefield ... instead": the spell
## was countered, not resolved — the card is a new object, as its X and a
## colour change made to the spell already were.
func test_a_spell_countered_onto_the_battlefield_loses_the_change() -> void:
	var wraith := _cast_wraith()
	_islandwalk(wraith)
	g.counter_spell(wraith, Mtg.Zone.BATTLEFIELD, 1)
	assert_eq(wraith.zone, Mtg.Zone.BATTLEFIELD)
	_no_change(wraith, "countered onto the battlefield")
	assert_eq(Array(wraith.cur_landwalk), ["swamp"])


func test_the_search_journal_undoes_the_end() -> void:
	var wraith := _cast_wraith()
	_islandwalk(wraith)
	var notes := g.text_change_notes(wraith)
	var mark := g.make_mark()
	g.counter_spell(wraith, Mtg.Zone.GRAVEYARD)
	assert_eq(wraith.text_changes.size(), 0, "ended in the search")
	g.unmake_to(mark)
	g.end_search()
	assert_eq(wraith.zone, Mtg.Zone.STACK)
	assert_eq(wraith.text_changes.size(), 1, "the journal gave it back")
	assert_eq(g.text_change_notes(wraith), notes, "with its reminder")
	resolve_stack()
	assert_eq(Array(wraith.cur_landwalk), ["island"], "and it still rides into play")
