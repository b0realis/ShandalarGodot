extends GameTest
## THE FORECASTS READ THE PUBLIC BOARD (the bug campaign of 2026-12-16, xai,
## after hai-1; engine/ai/spell_timing.gd `forecast`, `forecast_stack`,
## `forecast_heal`, engine/ai/attack_first.gd `_cast_forecast`). Each
## resolves a spell on the search journal and measures the table it leaves.
## Damage, a tap or a regeneration turns an Illusionary Mask creature face
## up FIRST (MtgGame.turn_face_up), and only [method MtgGame.forecast_damage]
## kept it face down ([member MtgGame._forecasting]): so a forecast Bolt at
## their masked creature turned it up and read the card under it — a Grizzly
## Bears died of it, a Shivan Dragon lived — and the computer chose on that.
## Now every forecast keeps a masked creature the nameless 2/2 everyone sees.
## What is pinned here: the same public board with another card under the
## mask forecasts the same way, for a cast, for the stack as it stands, and
## for a creature cast before the attack (its arrival's damage) — the
## numbers every reader of the module chooses on. Their hand discarded in a
## forecast is counted, never read (the control: the module forecasts no
## spell whose text names a hand, a library, a reveal or chance anyway).

const SPELL_TIMING := preload("res://engine/ai/spell_timing.gd")
const ATTACK_FIRST := preload("res://engine/ai/attack_first.gd")


func before_all() -> void:
	CardPacks.set_enabled(PortalPack.ID, true)   # Fire Imp


func after_all() -> void:
	CardPacks.set_enabled(PortalPack.ID, false)


func _wizard() -> AiPlayer:
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	g.set_agent(1, AiPlayer.new(1, AiProfile.wizard()))
	return ai


## Their creature put down face down under an Illusionary Mask: really
## [param hidden_name], a nameless 2/2 to the table.
func _masked(hidden_name: String) -> CardInstance:
	var masked := give_hand(1, hidden_name)
	g.put_from_hand_face_down(masked, 1)
	masked.summoning_sick = false
	return masked


func test_a_forecast_bolt_never_reads_under_the_mask() -> void:
	var rows: Array = []
	for hidden in ["Grizzly Bears", "Shivan Dragon"]:
		before_each()
		var ai := _wizard()
		var masked := _masked(hidden)
		var bolt := give_hand(0, "Lightning Bolt")
		advance_to_step(Mtg.Step.MAIN1)
		var seen := SPELL_TIMING.forecast(g, ai, bolt, [TargetRef.card(masked)], 0, 0)
		gut.p("XAI forecast under=%s seen=%s" % [hidden, str(seen)])
		assert_true(masked.face_down, "the forecast is put back")
		rows.append(seen)
	assert_eq(rows[0], rows[1], "the same forecast, whatever is under the mask")
	assert_eq(int(rows[0].get("theirs_lost", -1)), 1, "the nameless 2/2 dies of the Bolt")


func test_the_stack_forecast_never_reads_under_the_mask() -> void:
	var rows: Array = []
	for hidden in ["Grizzly Bears", "Shivan Dragon"]:
		before_each()
		var ai := _wizard()
		var masked := _masked(hidden)
		var bolt := give_hand(0, "Lightning Bolt")
		advance_to_step(Mtg.Step.MAIN1)
		add_mana(0, Mtg.ManaColor.R)
		assert_ok(g.cast_spell(0, bolt, [TargetRef.card(masked)]))
		var seen := SPELL_TIMING.forecast_stack(g, ai, null, [])
		gut.p("XAI stack under=%s seen=%s" % [hidden, str(seen)])
		assert_true(masked.face_down)
		rows.append(seen)
	assert_eq(rows[0], rows[1], "the same forecast, whatever is under the mask")


func test_an_arrival_forecast_never_reads_under_the_mask() -> void:
	# AttackFirst: a Fire Imp cast before the attack, its 2 damage at their
	# one blocker, then the attack it opens, counted.
	var rows: Array = []
	for hidden in ["Grizzly Bears", "Shivan Dragon"]:
		before_each()
		var ai := _wizard()
		for i in 2: put_battlefield(0, "Grizzly Bears")
		var masked := _masked(hidden)
		var imp := give_hand(0, "Fire Imp")
		advance_to_step(Mtg.Step.MAIN1)
		var damage := ATTACK_FIRST._cast_forecast(g, ai, imp, 1)
		gut.p("XAI arrival under=%s damage=%d" % [hidden, damage])
		assert_true(masked.face_down)
		rows.append(damage)
	assert_eq(rows[0], rows[1], "the same attack, whatever is under the mask")


func test_their_hand_discarded_in_a_forecast_is_counted_not_read() -> void:
	var rows: Array = []
	for theirs in ["Shivan Dragon", "Mountain"]:
		before_each()
		var ai := _wizard()
		give_hand(1, theirs)
		give_hand(1, theirs)
		var twist := give_hand(0, "Mind Twist")
		advance_to_step(Mtg.Step.MAIN1)
		rows.append(SPELL_TIMING.forecast(g, ai, twist, [TargetRef.player(1)], 2, 0))
	assert_eq(rows[0], rows[1])
	assert_false((rows[0] as Dictionary).is_empty())
