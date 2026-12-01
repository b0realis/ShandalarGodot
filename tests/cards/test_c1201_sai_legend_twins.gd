extends GameTest
## THE MODERN LEGEND RULE BETWEEN TWINS (smoothness campaign 2026-12-01,
## smooth-smoothduel 5): a second untapped Karakas beside the first asked
## "Keep which Karakas?" between two answers that differ in nothing. A
## player is asked only when the copies differ in something a player could
## care about ([method LegendRule.twins]); otherwise the older stays, at once.

const KARAKAS := "Karakas"
const LEGEND := "Sir Shandlar of Eberyn"
const FORK := "modern_legend_rule"


## A seat that counts every card question it is put (the computer's seat
## shape: it does not want to be asked).
class Counting extends DecisionAgent:
	var asked: Array = []

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		asked.append(prompt)
		return super.answer_card(game, pid, candidates, prompt)


func before_each() -> void:
	super()
	g.rules.set_fork(FORK, true)
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _human(pid: int) -> void:
	g.set_agent(pid, HumanAgent.new())
	g.interactive_choices = true


func _logged(part: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(part):
			return true
	return false


func test_a_second_untapped_karakas_is_not_a_question() -> void:
	_human(0)
	var first := put_battlefield(0, KARAKAS)
	var second := give_hand(0, KARAKAS)
	assert_ok(g.play_land(0, second))
	assert_null(g.awaiting_choice, "two identical answers: nothing to ask")
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD, "the older one stays")
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD)
	assert_true(_logged("Karakas is put into the graveyard — the legend rule"))
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")
	assert_eq(g.priority_player, 0, "the land's player keeps priority")


func test_a_tapped_karakas_is_still_asked() -> void:
	var first := put_battlefield(0, KARAKAS)
	first.tapped = true
	_human(0)
	var second := give_hand(0, KARAKAS)
	assert_ok(g.play_land(0, second))
	assert_not_null(g.awaiting_choice, "tapped and untapped differ")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, "Keep which Karakas?")
	assert_ok(g.answer_choice(first.id))
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD, "the player's own pick")
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD)


func test_twin_creatures_at_a_sweep_are_not_asked_and_the_hold_does_not_stop() -> void:
	_human(0)
	var first := put_battlefield(0, LEGEND)
	var second := put_battlefield(0, LEGEND)
	assert_eq(LegendRule.asked_names(g), [] as Array[String], "the hold has nothing to hold")
	g._open_priority()
	assert_null(g.awaiting_choice)
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD)


func test_every_difference_a_player_could_care_about_still_asks() -> void:
	var cases := {
		"tapped": func(c: CardInstance) -> void: c.tapped = true,
		"a counter": func(c: CardInstance) -> void: c.counters["+1/+1"] = 1,
		"damage": func(c: CardInstance) -> void: c.damage = 1,
		"summoning sickness": func(c: CardInstance) -> void: c.summoning_sick = true,
		"another owner": func(c: CardInstance) -> void: c.owner_id = 1,
		"a regeneration shield": func(c: CardInstance) -> void: c.regeneration_shields = 1,
		"an ability used": func(c: CardInstance) -> void: c.ability_uses[0] = 1,
		"a skipped untap": func(c: CardInstance) -> void: c.skip_next_untap = true,
	}
	for what in cases:
		before_each()
		_human(0)
		var first := put_battlefield(0, LEGEND)
		var second := put_battlefield(0, LEGEND)
		assert_true(LegendRule.twins(g, [first, second]), "%s: twins before" % what)
		(cases[what] as Callable).call(second)
		g.recalculate()
		assert_false(LegendRule.twins(g, [first, second]), what)
		assert_eq(LegendRule.asked_names(g), [LEGEND] as Array[String], what)
	before_each()
	var a := put_battlefield(0, LEGEND)
	var b := put_battlefield(0, LEGEND)
	var aura := give_hand(0, "Holy Strength")
	g.attach_aura_from_anywhere(aura, b, 0)
	assert_eq(aura.attached_to, b.id)
	assert_false(LegendRule.twins(g, [a, b]), "an Aura on one")


func test_a_just_played_land_is_sick_but_no_creature() -> void:
	var first := put_battlefield(0, KARAKAS)
	var second := put_battlefield(0, KARAKAS, true)
	assert_true(LegendRule.twins(g, [first, second]),
		"a land that cannot become a creature has no sickness a player sees")


func test_the_computer_is_asked_as_before() -> void:
	var seat := Counting.new()
	g.set_agent(0, seat)
	var first := put_battlefield(0, KARAKAS)
	var second := give_hand(0, KARAKAS)
	assert_ok(g.play_land(0, second))
	assert_eq(seat.asked, ["Keep which Karakas?"], "the computer's seat answers as it did")
	assert_eq([first.zone, second.zone].count(Mtg.Zone.BATTLEFIELD), 1)


func test_off_nothing_changes() -> void:
	g.rules.set_fork(FORK, false)
	_human(0)
	put_battlefield(0, KARAKAS)
	var second := give_hand(0, KARAKAS)
	assert_ok(g.play_land(0, second))
	assert_null(g.awaiting_choice)
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD, "the 1997 rule: the newest goes")
