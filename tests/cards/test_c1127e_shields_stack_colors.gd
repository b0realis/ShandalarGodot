extends GameTest
## A colour change made to a SPELL (Purelace on a spell on the stack) ends
## when the card leaves the stack for anywhere but the battlefield: there
## it is a new object (CR 400.7). The permanent a laced permanent spell
## becomes keeps the colour (CR 400.7a — Purelace's own card file).
## Opal Titan still reads the colour the spell last had on the stack
## ([member CardInstance.last_stack_colors]).

const W := Mtg.ManaColor.W
const G := Mtg.ManaColor.G
const R := Mtg.ManaColor.R


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _priority_to(pid: int) -> void:
	if g.priority_player != pid: assert_ok(g.pass_priority(g.priority_player))


## P0 casts [param card_name] and Purelaces it on the stack; the Purelace
## has resolved, the laced spell still waits.
func _laced_spell(card_name: String, mana: Array, targets: Array = []) -> CardInstance:
	var spell := give_hand(0, card_name)
	for color in mana: add_mana(0, color)
	assert_ok(g.cast_spell(0, spell, targets))
	var lace := give_hand(0, "Purelace")
	add_mana(0, W)
	_priority_to(0)
	assert_ok(g.cast_spell(0, lace, [TargetRef.card(spell)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(spell.zone, Mtg.Zone.STACK)
	assert_eq(spell.cur_colors, W, "the spell is white on the stack")
	return spell


func test_a_countered_laced_creature_spell_is_its_own_color_in_the_graveyard() -> void:
	var bears := _laced_spell("Grizzly Bears", [G, G])
	g.counter_spell(bears)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	g.recalculate()
	assert_eq(bears.cur_colors, G, "a new object in the graveyard (CR 400.7)")
	assert_eq(bears.color_override, -1)
	assert_eq(bears.last_stack_colors, W, "what it last was on the stack is kept")


func test_a_resolved_laced_instant_is_its_own_color_in_the_graveyard() -> void:
	var bolt := _laced_spell("Lightning Bolt", [R], [TargetRef.player(1)])
	resolve_stack()
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD)
	g.recalculate()
	assert_eq(bolt.cur_colors, R)
	assert_eq(bolt.color_override, -1)


func test_a_laced_spell_exiled_from_the_stack_is_its_own_color() -> void:
	var bears := _laced_spell("Grizzly Bears", [G, G])
	g.exile_spell_from_stack(bears)
	assert_eq(bears.zone, Mtg.Zone.EXILE)
	g.recalculate()
	assert_eq(bears.cur_colors, G)


func test_a_laced_spell_countered_to_the_library_or_hand_is_its_own_color() -> void:
	var bears := _laced_spell("Grizzly Bears", [G, G])
	g.counter_spell(bears, Mtg.Zone.LIBRARY)
	assert_eq(bears.zone, Mtg.Zone.LIBRARY)
	assert_eq(bears.color_override, -1)
	# Cast again from the hand, it is a green spell.
	g.players[0].library.erase(bears)
	g.players[0].hand.append(bears)
	bears.zone = Mtg.Zone.HAND
	add_mana(0, G, 2)
	_priority_to(0)
	assert_ok(g.cast_spell(0, bears, []))
	assert_eq(bears.cur_colors, G)


func test_the_permanent_a_laced_spell_becomes_stays_white() -> void:
	var bears := _laced_spell("Grizzly Bears", [G, G])
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(bears.cur_colors, W, "the effect goes on with the permanent (CR 400.7a)")
	g.destroy(bears)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	g.recalculate()
	assert_eq(bears.cur_colors, G, "and ends when it leaves the battlefield")


func test_the_journal_puts_a_countered_spells_color_back() -> void:
	var bears := _laced_spell("Grizzly Bears", [G, G])
	var mark := g.make_mark()
	g.counter_spell(bears)
	assert_eq(bears.color_override, -1)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq(bears.color_override, W)
	g.recalculate()
	assert_eq(bears.cur_colors, W)
