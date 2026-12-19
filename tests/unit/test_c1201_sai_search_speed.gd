extends GutTest
## THE COMBAT SEARCHES, CHEAPER AND THE SAME (smoothness campaign 2026-12-01,
## smooth-smoothai 2): the Sorcerer's and the Wizard's attack study and the
## crack-back search ran their whole node budget on the drawing thread, 60-190
## ms an attack on a big board. Both now keep what a node asks and the next
## node asks again (a block's outcome, a gang list, the counterattack after the
## same two boards), and visit the same nodes in the same order — so every
## answer and every node count below is the one the search gave before
## (pinned from the pre-change code on the same models).

## Models made from a seed, as the probe that pinned them made them. Values
## a hair apart ([param near_ties]) make the blockers' order no total one.
static func model_for(seed: int, n: int, m: int, near_ties := false) -> CombatSearch:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := CombatSearch.new()
	s.my_life = rng.randi_range(1, 20)
	s.their_life = rng.randi_range(1, 20)
	for side in ["a", "d"]:
		var k := n if side == "a" else m
		var pw := PackedInt32Array(); var val := PackedFloat32Array(); var free := PackedByteArray()
		var can := PackedByteArray(); var tr := PackedByteArray(); var by := PackedByteArray()
		var soak := PackedInt32Array(); var first := PackedByteArray(); var imm := PackedByteArray()
		var regen := PackedByteArray(); var ramp := PackedInt32Array(); var flank := PackedInt32Array()
		var growth := PackedInt32Array(); var tough := PackedInt32Array(); var mn := PackedInt32Array()
		var mx := PackedInt32Array()
		for i in k:
			pw.append(rng.randi_range(0, 7))
			if near_ties:
				val.append(float(rng.randi_range(3, 5)) + rng.randi_range(0, 3) * 4.8e-7)
			else:
				val.append(snappedf(rng.randf_range(0.0, 12.0), 0.25))
			free.append(1 if rng.randf() < 0.85 else 0)
			can.append(1 if rng.randf() < 0.8 else 0)
			tr.append(1 if rng.randf() < 0.15 else 0)
			by.append(1 if rng.randf() < 0.04 else 0)
			var t := rng.randi_range(1, 7)
			var dmg := rng.randi_range(0, 1) if rng.randf() < 0.2 else 0
			soak.append(maxi(t - dmg, 0))
			tough.append(t)
			first.append(1 if rng.randf() < 0.12 else 0)
			var im := 1 if rng.randf() < 0.08 else 0
			imm.append(im)
			regen.append(1 if im == 1 and rng.randf() < 0.6 else 0)
			ramp.append(rng.randi_range(1, 2) if rng.randf() < 0.05 else 0)
			flank.append(1 if rng.randf() < 0.05 else 0)
			growth.append(1 if rng.randf() < 0.04 else 0)
			mn.append(2 if rng.randf() < 0.04 else 0)
			mx.append(1 if rng.randf() < 0.04 else 0)
		if side == "a":
			s.a_pow = pw; s.a_val = val; s.a_free = free; s.a_can_attack = can; s.a_trample = tr
			s.a_bypass = by; s.a_soak = soak; s.a_first = first; s.a_immune = imm; s.a_regen = regen
			s.a_rampage = ramp; s.a_flanking = flank; s.a_growth = growth; s.a_tough = tough
			s.a_min_blockers = mn; s.a_max_blockers = mx
			var ids := PackedInt32Array(); var forced := PackedByteArray(); var vig := PackedByteArray()
			for i in k:
				ids.append(100 + i)
				forced.append(1 if rng.randf() < 0.04 else 0)
				vig.append(1 if rng.randf() < 0.1 else 0)
			s.a_id = ids; s.a_forced = forced; s.a_vigilant = vig
		else:
			s.d_pow = pw; s.d_val = val; s.d_free = free; s.d_can_attack = can; s.d_trample = tr
			s.d_bypass = by; s.d_soak = soak; s.d_first = first; s.d_immune = imm; s.d_regen = regen
			s.d_rampage = ramp; s.d_flanking = flank; s.d_growth = growth; s.d_tough = tough
			s.d_min_blockers = mn; s.d_max_blockers = mx
	for c in n * m:
		var i := c / m
		var j := c % m
		s.block_ours.append(1 if rng.randf() < 0.8 else 0)
		s.block_theirs.append(1 if rng.randf() < 0.8 else 0)
		s.hit_ours.append(s.a_pow[i] if rng.randf() < 0.95 else 0)
		s.hit_theirs.append(s.d_pow[j] if rng.randf() < 0.95 else 0)
		s.we_kill.append(1 if s.hit_ours[c] >= maxi(s.d_soak[j], 1) and s.d_immune[j] == 0 else 0)
		s.they_kill.append(1 if s.hit_theirs[c] >= maxi(s.a_soak[i], 1) and s.a_immune[i] == 0 else 0)
	s.seal()
	return s


## The cohort the crack-back search is given: every body that may attack.
static func cohort_of(s: CombatSearch) -> int:
	var mask := 0
	for i in s.size_ours():
		if s.a_can_attack[i] != 0 and s.a_pow[i] > 0: mask |= 1 << i
	return mask


## [seed, n, m, near ties, budget] -> [mask, nodes], the pre-change search's.
const SEARCH_CASES := [
	[1, 2, 8, false, 1500, [0, 162]],
	[2, 3, 3, false, 3000, [0, 13]],
	[3, 4, 10, false, 96, [10, 1088]],
	[4, 5, 5, true, 1500, [0, 624]],
	[5, 6, 12, false, 3000, [25, 4232]],
	[6, 7, 7, false, 96, [50, 2638]],
	[7, 8, 2, false, 1500, [169, 42]],
	[8, 9, 9, true, 3000, [132, 3519]],
	[9, 10, 4, false, 96, [729, 396]],
	[10, 11, 11, false, 1500, [1003, 3141]],
	[11, 12, 6, false, 3000, [1914, 3566]],
	[12, 1, 1, true, 96, [0, 3]],
	[31, 17, 18, false, 3000, [54011, 6333]],
	[32, 18, 13, true, 3000, [262143, 5066]],
	[33, 19, 16, false, 3000, [294952, 8050]],
	[34, 20, 19, true, 3000, [584387, 7294]],
]

## [seed, n, m, near ties, budget, counterattack, chump] -> [mask, nodes, blocks
## value of the whole attack, its damage], the pre-change study's.
const STUDY_CASES := [
	[101, 6, 2, false, 3000, true, 6, [22, 119, 14.9545, 7]],
	[102, 7, 7, false, 128, true, 0, [0, 121, 9.9545, 7]],
	[103, 8, 12, false, 1500, true, 6, [1, 1498, -36.4, 3]],
	[104, 9, 5, false, 3000, false, 0, [193, 1735, 1000000.0, 21]],
	[105, 10, 10, true, 128, true, 6, [0, 118, 1000000.0, 22]],
	[106, 11, 3, false, 1500, true, 0, [1791, 1500, 1000000.0, 24]],
	[107, 12, 8, false, 3000, true, 6, [3580, 2736, 31.5625, 15]],
	[108, 1, 1, false, 128, false, 0, [0, 1, -0.5, 0]],
	[109, 2, 6, false, 1500, true, 6, [0, 997, -14.125, 3]],
	[110, 3, 11, true, 3000, true, 0, [2, 2272, -8.0, 0]],
	[111, 4, 4, false, 128, true, 6, [15, 128, -5.65, 1]],
	[112, 5, 9, false, 1500, false, 0, [1, 729, -13.9318, 3]],
	[113, 6, 2, false, 3000, true, 6, [13, 496, -5.6071, 6]],
	[114, 7, 7, false, 128, true, 0, [64, 128, -21.1923, 2]],
]


func test_the_crack_back_search_answers_as_before() -> void:
	assert_gt(SEARCH_CASES.size(), 0)
	for row in SEARCH_CASES:
		var s := model_for(int(row[0]), int(row[1]), int(row[2]), bool(row[3]))
		s.budget = int(row[4])
		var mask := s.best_attack(cohort_of(s))
		assert_eq([mask, s.total_nodes], row[5], "search %s" % str(row.slice(0, 5)))


func test_the_attack_study_answers_as_before() -> void:
	assert_gt(STUDY_CASES.size(), 0)
	for row in STUDY_CASES:
		var s := model_for(int(row[0]), int(row[1]), int(row[2]), bool(row[3]))
		var study := AiCombatStudy.new(s)
		study.budget = int(row[4])
		study.counterattack = bool(row[5])
		study.chump_threshold = int(row[6])
		var mask := study.best_attack()
		var nodes := study.nodes
		var answer := AiCombatStudy.new(s)
		answer.budget = 128
		answer.counterattack = false
		answer.chump_threshold = int(row[6])
		var all := (1 << s.size_ours()) - 1
		var blocks := answer.blocks(all)
		var want: Array = row[7]
		var label := "study %s" % str(row.slice(0, 7))
		assert_eq([mask, nodes, int(blocks["damage"])], [want[0], want[1], want[3]], label)
		assert_almost_eq(float(blocks["value"]), float(want[2]), 0.001, label)


## The counting model: how often a block is worked out.
class Counting extends CombatSearch:
	var resolved := 0

	func resolve_block(attacker: int, blockers: Array, ours_attacks: bool,
			their_swing := false) -> Array:
		resolved += 1
		return super(attacker, blockers, ours_attacks, their_swing)


func test_a_block_is_worked_out_once_per_search() -> void:
	var s := model_for(41, 20, 20, true)
	var counting := Counting.new()
	for p in s.get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 \
				and not String(p["name"]).begins_with("_"):
			counting.set(p["name"], s.get(p["name"]))
	counting.seal()
	counting.budget = 3000
	var mask := counting.best_attack(cohort_of(counting))
	assert_eq(mask, s.best_attack(cohort_of(s)), "the same answer")
	assert_eq(counting.total_nodes, s.total_nodes)
	# Every (attacker, gang) at most once: far fewer than one per node.
	assert_lt(counting.resolved, s.total_nodes / 2,
		"%d blocks worked out for %d nodes" % [counting.resolved, s.total_nodes])


## The counting study: how often the counterattack is asked, and searched.
class CountingStudy extends AiCombatStudy:
	var asked := 0

	func _init(p_model: CombatSearch) -> void:
		super(p_model)

	func _counterattack_value(theirs: int, ours: int, allowance: int) -> float:
		asked += 1
		return super(theirs, ours, allowance)


func test_the_same_counterattack_is_searched_once() -> void:
	var s := model_for(7, 9, 9)
	var study := CountingStudy.new(s)
	study.budget = 3000
	study.counterattack = true
	study.chump_threshold = 6
	var mask := study.best_attack()
	var plain := AiCombatStudy.new(s)
	plain.budget = 3000
	plain.counterattack = true
	plain.chump_threshold = 6
	assert_eq(mask, plain.best_attack())
	assert_eq(study.nodes, plain.nodes)
	assert_gt(study.asked, 0)
	assert_lt(study._replies.size(), study.asked, "a repeated reply is not searched again")
