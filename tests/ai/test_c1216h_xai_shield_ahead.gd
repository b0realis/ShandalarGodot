extends GameTest
## THE SHIELD AHEAD UNDER THE CLOSED COMBAT WINDOW (the bug campaign of
## 2026-12-16, xai, hai-3; engine/ai/doom_reads.gd `shield_ahead`). A doom
## of the gaze ("destroy that creature at end of combat": Thicket Basilisk,
## Cockatrice) runs with nobody receiving priority first, so the shield must
## already be up; the computer raised it in the combat damage step. With
## Options › Rules "No fast effects after combat damage" on, nobody receives
## priority in that step either (MtgGame._combat_window_closed), so the
## shield never came and the regenerator its own combat maths sent in died
## with its Swamps untapped. Under the closed window the last priority is
## the declare blockers step, blocks made: the shield comes there — two for
## a body the combat damage kills as well (the first goes to that
## destruction). The modern answer's doom, a trigger at end of combat,
## resolves unanswered under the closed window too, so the same moment
## serves it. The window open, the moment is the one it always was.


## Our [param attacker] (the pilot's) attacks with [param swamps] Swamps
## open; their [param blocker] blocks it; the pilot acts at every priority
## of ours until the combat is over. `{alive, actions}`.
func _combat(preset: String, closed: bool, attacker: String, blocker: String,
		swamps: int) -> Dictionary:
	before_each()
	g.rules.set_preset(preset)
	g.rules.set_fork("no_window_after_combat_damage", closed)
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	g.set_agent(1, DecisionAgent.new())
	var body := put_battlefield(0, attacker)
	for i in swamps: put_battlefield(0, "Swamp")
	var gaze := put_battlefield(1, blocker)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [body.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 50:
		if g.priority_player == 0:
			if ai.act(g) == "":
				g.pass_priority(0)
		else:
			g.pass_priority(1)
		guard += 1
	assert_ok(g.declare_blockers(1, {gaze.id: body.id}))
	var actions: Array = []
	guard = 0
	while g.current_step() != Mtg.Step.END and g.current_step() != Mtg.Step.MAIN2 \
			and not g.game_over and guard < 200:
		if g.awaiting_damage_prevention or g.awaiting_regeneration or g.priority_player == 0:
			var did := ai.act(g)
			if did != "":
				actions.append("%s:%s" % [Mtg.step_name(g.current_step()), did])
				guard += 1
				continue
		if g.awaiting_choice != null:
			break
		if g.pass_priority(g.priority_player) != "":
			break
		guard += 1
	return {"alive": body.zone == Mtg.Zone.BATTLEFIELD, "actions": actions}


func _shields_in(actions: Array, step: String) -> int:
	return actions.filter(func(a: String) -> bool:
		return a.begins_with(step + ":") and a.contains("shields")).size()


func test_the_closed_window_shields_in_the_declare_blockers_step() -> void:
	var seen := _combat("fifth", true, "Sedge Troll", "Thicket Basilisk", 3)
	assert_true(seen["alive"], "the Troll regenerates from the gaze: %s" % str(seen["actions"]))
	assert_eq(_shields_in(seen["actions"], "Declare Blockers"), 1, str(seen["actions"]))


func test_the_open_window_keeps_its_moment() -> void:
	# The switch off: the shield comes in the combat damage step, as it did.
	var seen := _combat("fifth", false, "Sedge Troll", "Thicket Basilisk", 3)
	assert_true(seen["alive"], str(seen["actions"]))
	assert_eq(_shields_in(seen["actions"], "Declare Blockers"), 0, str(seen["actions"]))
	assert_eq(_shields_in(seen["actions"], "Combat Damage"), 1, str(seen["actions"]))


func test_a_body_the_damage_kills_too_gets_two_shields() -> void:
	# Drudge Skeletons (1/1) blocked by a Cockatrice (2/4): the combat damage
	# destroys it and the gaze destroys it again at end of combat.
	var seen := _combat("fifth", true, "Drudge Skeletons", "Cockatrice", 2)
	assert_true(seen["alive"], str(seen["actions"]))
	assert_eq(_shields_in(seen["actions"], "Declare Blockers"), 2, str(seen["actions"]))


func test_the_modern_doom_under_the_closed_window_is_shielded_ahead_too() -> void:
	var seen := _combat("modern", true, "Sedge Troll", "Thicket Basilisk", 3)
	assert_true(seen["alive"], "the trigger at end of combat resolves unanswered: %s" % str(seen["actions"]))
