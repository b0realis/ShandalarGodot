extends GameTest
## Timmerian Fiends and TOKENS (campaign 2026-11-27, ledger2). The row read
## "only nontoken cards take part in the ownership exchange; token copies
## cannot activate; artifact tokens are not legal targets". Printed:
## "The owner of target artifact may ante the top card of their library. If
## that player doesn't, exchange ownership of that artifact and Timmerian
## Fiends. Put the artifact card into your graveyard and Timmerian Fiends
## from anywhere into that player's graveyard."
##  - an artifact TOKEN is a legal target: its owner may ante; if not, the
##    exchange happens (the Fiends card becomes the token owner's and goes
##    to their graveyard) and the token is put into a graveyard, where it
##    ceases to exist (CR 111.7);
##  - a token COPY of the Fiends may activate: sacrificed, it has ceased to
##    exist, so no exchange can be completed and none happens (CR 701.12a)
##    — the artifact is still put into a graveyard, its owner's (CR 400.3).

class Decline extends DecisionAgent:
	func answer_yes_no(_g: MtgGame, _pid: int, _prompt: String, _hint: bool) -> bool: return false


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	g.ante_enabled = true
	advance_to_step(Mtg.Step.MAIN1)


func after_all() -> void:
	g = null
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _artifact_token(pid: int) -> CardInstance:
	return g.create_token(pid, CardData.new("Token artifact", "", Mtg.CardType.ARTIFACT))[0]


func _fiends_token(pid: int) -> CardInstance:
	var token: CardInstance = g.create_token(pid, CardRegistry.get_card("Timmerian Fiends"))[0]
	token.summoning_sick = false
	return token


func _in_any_zone(inst: CardInstance) -> bool:
	for p in g.players:
		for zone in [p.battlefield, p.graveyard, p.exile, p.hand, p.library, p.ante]:
			if zone.has(inst):
				return true
	return false


func test_an_artifact_token_is_a_legal_target_and_its_owner_may_ante() -> void:
	var fiends := put_battlefield(0, "Timmerian Fiends")
	var token := _artifact_token(1)
	add_mana(0, Mtg.ManaColor.B, 3)
	assert_ok(g.activate_ability(0, fiends, 0, [TargetRef.card(token)]))
	resolve_stack()
	assert_eq(g.players[1].ante.size(), 1, "the default answer antes")
	assert_true(g.players[1].battlefield.has(token), "and keeps the token")
	assert_eq(fiends.owner_id, 0)
	assert_true(g.players[0].graveyard.has(fiends))


func test_an_unransomed_artifact_token_is_exchanged_and_ceases_to_exist() -> void:
	var fiends := put_battlefield(0, "Timmerian Fiends")
	var token := _artifact_token(1)
	g.set_agent(1, Decline.new())
	add_mana(0, Mtg.ManaColor.B, 3)
	assert_ok(g.activate_ability(0, fiends, 0, [TargetRef.card(token)]))
	resolve_stack()
	assert_false(_in_any_zone(token), "put into a graveyard, the token is gone")
	assert_eq(token.owner_id, 0, "it changed owner first")
	assert_eq(fiends.owner_id, 1, "the Fiends card is the token owner's now")
	assert_true(g.players[1].graveyard.has(fiends))
	assert_eq(g.owner_changes.size(), 1, "one CARD changed owner; a token is no card")
	assert_eq(String(g.owner_changes[0]["card"]), "Timmerian Fiends")
	assert_eq(int(g.owner_changes[0]["to"]), 1)


func test_a_token_copy_of_the_fiends_may_activate_and_its_victim_may_ante() -> void:
	var fiends := _fiends_token(0)
	var ring := put_battlefield(1, "Sol Ring")
	add_mana(0, Mtg.ManaColor.B, 3)
	assert_ok(g.activate_ability(0, fiends, 0, [TargetRef.card(ring)]))
	assert_false(_in_any_zone(fiends), "sacrificed, the token ceased to exist")
	resolve_stack()
	assert_eq(g.players[1].ante.size(), 1)
	assert_eq(ring.zone, Mtg.Zone.BATTLEFIELD)


func test_a_token_copy_exchanges_nothing_and_the_artifact_goes_to_its_owner_s_graveyard() -> void:
	var fiends := _fiends_token(0)
	var ring := put_battlefield(1, "Sol Ring")
	g.set_agent(1, Decline.new())
	add_mana(0, Mtg.ManaColor.B, 3)
	assert_ok(g.activate_ability(0, fiends, 0, [TargetRef.card(ring)]))
	resolve_stack()
	assert_eq(ring.owner_id, 1, "no exchange: one half of it no longer exists")
	assert_true(g.players[1].graveyard.has(ring), "the artifact is still put into a graveyard")
	assert_true(g.owner_changes.is_empty())
	assert_false(_in_any_zone(fiends))


func test_a_token_copy_against_an_artifact_token_removes_it() -> void:
	var fiends := _fiends_token(0)
	var token := _artifact_token(1)
	g.set_agent(1, Decline.new())
	add_mana(0, Mtg.ManaColor.B, 3)
	assert_ok(g.activate_ability(0, fiends, 0, [TargetRef.card(token)]))
	resolve_stack()
	assert_false(_in_any_zone(token))
	assert_eq(token.owner_id, 1, "nothing was exchanged")
	assert_true(g.owner_changes.is_empty())


func test_ordinary_cards_still_exchange_both_ways() -> void:
	var fiends := put_battlefield(0, "Timmerian Fiends")
	var ring := put_battlefield(1, "Sol Ring")
	g.set_agent(1, Decline.new())
	add_mana(0, Mtg.ManaColor.B, 3)
	assert_ok(g.activate_ability(0, fiends, 0, [TargetRef.card(ring)]))
	resolve_stack()
	assert_eq(ring.owner_id, 0)
	assert_true(g.players[0].graveyard.has(ring))
	assert_eq(fiends.owner_id, 1)
	assert_true(g.players[1].graveyard.has(fiends))
	assert_eq(g.owner_changes.size(), 2)


func test_the_token_s_change_of_owner_unwinds_with_the_journal() -> void:
	var token := _artifact_token(1)
	var mark := g.make_mark()
	g.change_token_owner(token, 0)
	assert_eq(token.owner_id, 0)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(token.owner_id, 1)


func test_the_rules_text_is_the_printed_one() -> void:
	var fiends := put_battlefield(0, "Timmerian Fiends")
	assert_false(fiends.data.oracle_text.contains("Digital adaptation"))
	assert_false(fiends.data.oracle_text.contains("nontoken"))
