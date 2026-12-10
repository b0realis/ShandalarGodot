extends GutTest
## THE 1997 POTENTIAL DRAW IS A RULES FORK (rules-engine campaign
## 2026-12-10, fdraw): `RulesOptions.potential_draws`, an Options › Rules row
## of its own. ON under "1997 — Fifth Edition" (manual p.130, `Duel.hlp`
## topics Draw a Card and Draw Phase), OFF under both modern presets and in
## a bare engine, so a fresh install and every modern table draw as they
## always did (CR 504.1).

const KEY := "potential_draws"


func _fork() -> Dictionary:
	for fork in RulesOptions.FORKS:
		if fork["key"] == KEY:
			return fork
	return {}


func test_it_is_a_live_fork_with_its_row() -> void:
	var fork := _fork()
	assert_false(fork.is_empty(), "a row on the Options screen")
	assert_true(RulesOptions.IMPLEMENTED.has(KEY), "and a live one")
	assert_eq(String(fork["label"]), "Potential draws")
	assert_true(bool(fork["fifth_value"]), "the 1997 answer is ON")
	assert_false(RulesOptions.modern_answer(fork), "the modern answer is OFF")
	assert_string_contains(String(fork["fifth"]), "Draw a card")
	assert_string_contains(String(fork["source"]), "p.130")


func test_the_presets_answer_it() -> void:
	assert_false(RulesOptions.new().potential_draws, "a bare engine draws as the step begins")
	var rules := RulesOptions.new()
	rules.set_preset("fifth")
	assert_true(rules.potential_draws, "1997 — Fifth Edition")
	assert_eq(rules.preset(), "fifth", "and the 1997 preset still reads as itself")
	rules.set_preset("modern")
	assert_false(rules.potential_draws, "Modern rules")
	assert_eq(rules.preset(), "modern")
	rules.set_preset("modern_mana_burn")
	assert_false(rules.potential_draws, "Modern rules, mana burn on")
	assert_eq(rules.preset(), "modern_mana_burn")


func test_switching_it_alone_is_a_custom_mix() -> void:
	var rules := RulesOptions.new()
	rules.set_preset("fifth")
	rules.set_fork(KEY, false)
	assert_eq(rules.preset(), "custom")
	rules.set_preset("modern_mana_burn")
	rules.set_fork(KEY, true)
	assert_eq(rules.preset(), "custom")
	assert_true(rules.get_fork(KEY))


func test_a_lan_table_carries_it() -> void:
	assert_true(SgTableRules.FORKS.has(KEY), "a table may set it")
	assert_true(SgDuelPresentation.RULES.has(KEY), "and each seat's view names it")
	var rules := RulesOptions.new()
	rules.set_preset("fifth")
	var table := SgTableRules.from_options(20, rules)
	assert_true(SgTableRules.valid(table), "a 1997 table with it passes the wire check")
	assert_true(bool(table.forks[KEY]))
	var g := MtgGame.new()
	SgTableRules.apply(g, table)
	assert_true(g.rules.potential_draws, "the referee's game plays it")
	assert_true(SgTableRules.options(table).potential_draws, "and every seat's view of the table")
