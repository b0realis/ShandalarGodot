extends GutTest
## THE DUEL SCREEN SHOWS AN END-OF-COMBAT DOOM AS IT SHOWS ANY DELAYED
## TRIGGER (rules and AI campaign 2026-12-09, R3): one entry on the Spell
## Chain wearing the trigger's own line, and the Situation Bar's trigger
## window — `Triggered effects?...Process <source>` — while the player may
## answer it. Under the modern answer of
## RulesOptions.delayed_effects_at_once only; the 1997 answer shows nothing,
## because there is nothing to answer.

var screen: DuelScreen


func before_each() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.game.active_player = 0
	screen.game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))


func _put(pid: int, card_name: String) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name),
		g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	return inst


## A doom on P1's [param card_name], then the end-of-combat step begins.
func _doomed_at_end_of_combat(at_once: bool, card_name := "Grizzly Bears") -> CardInstance:
	var g: MtgGame = screen.game
	g.rules.delayed_effects_at_once = at_once
	var victim := _put(1, card_name)
	g.doom_at_end_of_combat(victim)
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.COMBAT_END))
	screen._refresh()
	return victim


func test_the_doom_is_one_chain_entry_with_its_own_line() -> void:
	var victim := _doomed_at_end_of_combat(false)
	var g: MtgGame = screen.game
	assert_eq(g.stack.size(), 1, "the delayed trigger is on the chain")
	assert_eq(victim.zone, Mtg.Zone.BATTLEFIELD)
	await get_tree().process_frame
	assert_eq(screen._chain_box.get_child_count(), 1, "one entry")
	var entry := screen._chain_box.get_child(0) as Control
	assert_string_contains(entry.tooltip_text, "At end of combat, destroy Grizzly Bears.")
	assert_eq(g.priority_player, 0)
	assert_eq(screen._status_message(), "Triggered effects?...Process Grizzly Bears")


func test_the_1997_answer_leaves_the_chain_empty() -> void:
	var victim := _doomed_at_end_of_combat(true)
	assert_true(screen.game.stack.is_empty())
	assert_eq(victim.zone, Mtg.Zone.GRAVEYARD)
	await get_tree().process_frame
	assert_eq(screen._chain_box.get_child_count(), 0)
