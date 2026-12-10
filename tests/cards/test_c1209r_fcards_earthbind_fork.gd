extends GameTest
## Rules campaign 2026-12-09 (fcards, R5) — EARTHBIND'S 1997 WORDING AS A
## RULES FORK (`RulesOptions.earthbind_always_grounds`). The 1997 game's
## Duel.hlp: "Enchanted creature loses flying. When Earthbind comes into play,
## if enchanted creature has flying, Earthbind deals 2 damage to that
## creature." — the loss is a static ability of its own. The Oracle text makes
## it part of the trigger: "When this Aura enters, if enchanted creature has
## flying, this Aura deals 2 damage to that creature and this Aura gains
## 'Enchanted creature loses flying.'" The two differ for a creature that had
## no flying when Earthbind arrived and has it later: the 1997 answer grounds
## it, the Oracle answer lets it fly. The "1997 — Fifth Edition" preset
## plays the 1997 wording, both modern presets the Oracle text.

const KEY := "earthbind_always_grounds"


func _fork() -> Dictionary:
	for fork in RulesOptions.FORKS:
		if fork["key"] == KEY:
			return fork
	return {}


func _earthbind(host: CardInstance) -> CardInstance:
	var aura := give_hand(0, "Earthbind")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.R)
	g.priority_player = 0
	assert_ok(g.cast_spell(0, aura, [TargetRef.card(host)]))
	resolve_stack()
	assert_eq(aura.attached_to, host.id, "precondition: on the creature")
	return aura


## The bear becomes a copy of a flyer: flying in its copiable values (layer
## 1), older than any Earthbind timestamp (CR 613.7).
func _grows_wings(bear: CardInstance) -> void:
	g.become_copy(bear, CardRegistry.get_card("Serra Angel"))
	g.recalculate()


func test_the_fork_is_implemented_with_its_two_answers() -> void:
	var fork := _fork()
	assert_false(fork.is_empty(), "a fork")
	assert_true(RulesOptions.IMPLEMENTED.has(KEY), "and a live one")
	assert_true(bool(fork["fifth_value"]), "1997: Earthbind always grounds")
	assert_false(RulesOptions.modern_answer(fork), "modern: the Oracle text")
	assert_eq(String(fork["label"]), "Earthbind always grounds its creature")
	assert_false(RulesOptions.new().earthbind_always_grounds, "the engine default is Oracle")


func test_the_presets_answer_it() -> void:
	var rules := RulesOptions.new()
	rules.set_preset("fifth")
	assert_true(rules.earthbind_always_grounds, "1997 — Fifth Edition")
	rules.set_preset("modern")
	assert_false(rules.earthbind_always_grounds, "Modern rules")
	rules.set_preset("modern_mana_burn")
	assert_false(rules.earthbind_always_grounds, "Modern rules, mana burn on")
	assert_eq(rules.preset(), "modern_mana_burn", "and the preset still reads as itself")


func test_oracle_a_creature_that_flies_later_keeps_its_wings() -> void:
	var bear := put_battlefield(1, "Grizzly Bears")
	_earthbind(bear)
	assert_eq(bear.damage, 0, "no flying as it entered: no damage")
	_grows_wings(bear)
	assert_true(bear.has_keyword(Mtg.Keyword.FLYING),
		"Oracle: the Aura never gained \"loses flying\"")


func test_1997_a_creature_that_flies_later_is_grounded() -> void:
	g.rules.set_fork(KEY, true)
	var bear := put_battlefield(1, "Grizzly Bears")
	var aura := _earthbind(bear)
	assert_eq(bear.damage, 0, "the 2 damage is still only for a flyer as it comes into play")
	_grows_wings(bear)
	assert_false(bear.has_keyword(Mtg.Keyword.FLYING),
		"1997: enchanted creature loses flying, whenever it has it")
	g.destroy(aura)
	g.recalculate()
	assert_true(bear.has_keyword(Mtg.Keyword.FLYING), "only while Earthbind stays")


func test_1997_a_flyer_is_shot_down_and_grounded_as_under_oracle() -> void:
	for answer in [false, true]:
		g.rules.set_fork(KEY, answer)
		var angel := put_battlefield(1, "Serra Angel")
		_earthbind(angel)
		assert_eq(angel.damage, 2, "both wordings: 2 damage to a flyer")
		assert_false(angel.has_keyword(Mtg.Keyword.FLYING), "and grounded")


func test_1997_a_later_flight_still_flies_by_timestamp() -> void:
	# Both wordings put the loss in layer 6 at Earthbind's timestamp; a
	# grant made after it applies later (CR 613.7) — Fifth Edition's
	# timestamp order too.
	g.rules.set_fork(KEY, true)
	var bear := put_battlefield(1, "Grizzly Bears")
	_earthbind(bear)
	g.continuous.add_until_eot_keywords(bear.id, [Mtg.Keyword.FLYING])
	g.recalculate()
	assert_true(bear.has_keyword(Mtg.Keyword.FLYING))
