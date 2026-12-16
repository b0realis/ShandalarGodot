extends GameTest
## THE COMPUTER'S REFUSED CAST DOES NOT NAME ITS HAND (bug campaign
## 2026-12-16, xface; hai's "Suspected"). When the engine refuses a cast the
## computer planned — an AI/engine disagreement the planner logs and survives
## — `(AI cast of X refused: …)` and `(AI response X refused: …)` named a card
## still in its hand on a public line. Forced here with a table that refuses
## every real cast: the line stays the computer's own, and every other seat
## reads it without the card.


## A table that refuses every real cast, the way a disagreement would — the
## computer's own look-ahead (a probe or a search) still sees the cast go.
class RefusingGame extends MtgGame:
	func cast_spell(pid: int, inst: CardInstance, targets: Array = [], x_value := 0,
			mode := 0) -> String:
		if is_probing():
			return super(pid, inst, targets, x_value, mode)
		return "the table refuses it"


func before_each() -> void:
	g = RefusingGame.new()
	var filler: Array = []
	for i in 30:
		filler.append("Forest")
	g.setup(filler, filler, "P0", "P1", 20, 20, 121603)
	g.start(0)


func test_a_refused_cast_keeps_the_hand_card_out_of_the_public_line() -> void:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	for i in 4:
		put_battlefield(0, "Forest")
	var bears := give_hand(0, "Grizzly Bears")
	var at := g.log_lines.size()
	var did := ai.act(g)
	gut.p("the computer: %s; %s" % [did, g.log_lines.slice(at)])
	var found := false
	for i in range(at, g.log_lines.size()):
		var line := g.log_lines[i]
		if not line.begins_with("(AI cast of"):
			continue
		found = true
		var meta: Dictionary = g.log_meta[i]
		assert_true(line.contains("Grizzly Bears"), "the computer's own audit names it: %s" % line)
		assert_eq(int(meta.get("private_to", -1)), 0, "the line is the computer's: %s" % line)
		assert_false(String(meta.get("public", line)).contains("Grizzly Bears"),
			"the public line names no hand card: %s" % meta.get("public", line))
	assert_true(found, "the computer tried the cast and was refused")
	assert_eq(bears.zone, Mtg.Zone.HAND, "control: the card stays in its hand")
