extends GameTest
## GitHub issue #41 (2026-12-31): a Phantasmal Forces the computer cast stood
## on the Spell Chain as a 6/2 — the size it would have under the Unholy
## Strength the computer had thought about playing next. A card that is not on
## the battlefield has its printed characteristics: whatever a search did with
## it, and whatever it was when it was last on the table.


func _tile(inst: CardInstance) -> MiniCard:
	var tile := MiniCard.new(inst, g)
	add_child_autofree(tile)
	tile.refresh()
	return tile


func _enchant(aura_name: String, seat: int, host: CardInstance) -> void:
	var aura := put_battlefield(seat, aura_name)
	aura.attached_to = host.id
	host.attachments.append(aura.id)
	g.recalculate()


func test_a_search_leaves_no_size_on_the_card_it_put_back() -> void:
	var forces := give_hand(0, "Phantasmal Forces")
	var strength := give_hand(0, "Unholy Strength")
	advance_to_step(Mtg.Step.MAIN1)
	var mark := g.make_mark()
	g.players[0].mana_pool.add(Mtg.ManaColor.U, 4)
	g.players[0].mana_pool.add(Mtg.ManaColor.B, 1)
	assert_ok(g.cast_spell(0, forces))
	resolve_stack()
	assert_ok(g.cast_spell(0, strength, [TargetRef.card(forces)]))
	resolve_stack()
	assert_eq([forces.cur_power, forces.cur_toughness], [6, 2])
	g.unmake_to(mark)
	g.end_search()
	assert_eq(forces.zone, Mtg.Zone.HAND)
	assert_eq([forces.cur_power, forces.cur_toughness], [4, 1])
	g.players[0].mana_pool.add(Mtg.ManaColor.U, 4)
	assert_ok(g.cast_spell(0, forces))
	assert_eq(forces.zone, Mtg.Zone.STACK)
	assert_eq([forces.cur_power, forces.cur_toughness], [4, 1])
	assert_eq(_tile(forces)._pt_label.text, "4/1")


## The same with no search: a creature that was enchanted, painted and
## bounced is a new object once it is cast again (CR 400.7).
func test_a_bounced_creature_is_cast_at_its_printed_size() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_enchant("Unholy Strength", 0, bears)
	assert_eq([bears.cur_power, bears.cur_toughness], [4, 3])
	g.return_to_hand(bears)
	assert_eq(bears.zone, Mtg.Zone.HAND)
	assert_eq(_tile(bears)._pt_label.text, "2/2", "in the hand")
	advance_to_step(Mtg.Step.MAIN1)
	g.players[0].mana_pool.add(Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bears))
	assert_eq([bears.cur_power, bears.cur_toughness], [2, 2])
	assert_eq(_tile(bears)._pt_label.text, "2/2", "on the chain")


## A land that was a creature when it left is a land in the hand.
func test_an_animated_land_in_the_hand_shows_no_size() -> void:
	var forest := put_battlefield(0, "Forest")
	put_battlefield(0, "Living Lands")
	g.recalculate()
	assert_eq(_tile(forest)._pt_label.text, "1/1")
	g.return_to_hand(forest)
	assert_eq(_tile(forest)._pt_label.text, "")
