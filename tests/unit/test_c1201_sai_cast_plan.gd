extends GameTest
## THE CAST PLANNER ASKS "CAN WE PAY" ONCE PER BILL (smoothness campaign
## 2026-12-01, smooth-smoothai 6): the Sorcerer's and the Wizard's planner
## walks orderings of the same cards, and every ordering planned the same
## taps again — 25-43 ms a main-phase decision with a handful of cheap spells
## and many lands. What one card adds is read once, and the tap plan once per
## distinct bill; the line it picks is the one it picked before.

const HAND := ["Grizzly Bears", "Llanowar Elves", "Giant Spider", "Craw Wurm",
	"Ironroot Treefolk", "Elvish Archers"]


## A pilot that counts the tap plans it makes.
class CountingAi extends AiPlayer:
	var plans := 0

	func _init(p_pid: int, p_profile: AiProfile = null) -> void:
		super(p_pid, p_profile)

	func _plan_taps_from(sources: Array, cost: ManaCost, x_value: int,
			usage_keys: Array = []) -> Array:
		plans += 1
		return super(sources, cost, x_value, usage_keys)


func after_each() -> void:
	g = null


func _cast_with(profile: AiProfile) -> Array:
	profile.mistake_chance = 0.0
	# The action planner's own bills (AI campaign 2026-12-11): the Wizard's
	# turn search asks the ranking again for every line it tries.
	profile.turn_search_nodes = 0
	var ai := CountingAi.new(0, profile)
	g.set_agent(0, ai)
	for i in 15:
		put_battlefield(0, "Forest")
	for name in HAND:
		give_hand(0, name)
	advance_to_step(Mtg.Step.MAIN1)
	ai.plans = 0
	var done := ai.act(g)
	return [done, ai.plans, ai.last_action_nodes]


func test_the_wizard_plans_each_bill_once_and_casts_as_before() -> void:
	var got := _cast_with(AiProfile.wizard())
	gut.p("wizard: %s, %d tap plans, %d planner nodes" % got)
	assert_eq(got[0], "cast Craw Wurm", "the same line")
	assert_gt(got[2], 20, "the planner walked its orderings")
	assert_true(got[1] < got[2], "fewer tap plans than orderings walked")


func test_the_sorcerer_too() -> void:
	var got := _cast_with(AiProfile.sorcerer())
	gut.p("sorcerer: %s, %d tap plans, %d planner nodes" % got)
	assert_eq(got[0], "cast Craw Wurm", "the same line")
	assert_true(got[1] < got[2], "fewer tap plans than orderings walked")
