extends GameTest
## Campaign 2026-12-16 (fface) — A FACE-DOWN PERMANENT'S NAME IN A QUESTION,
## WORDED AT THE SOURCE.
##
## A face-down permanent has no name (CR 708.2); only the seat that controls
## it may look at it (CR 708.5). Card scripts worded their own questions with
## the plain name of the permanent the question was about, so a player who
## cast Twiddle at the other seat's Illusionary Mask creature read `Twiddle
## Serra Angel: tap or untap?` — at a local table, at a hotseat and to the
## computer alike. A LAN table replaced the name in the TEXT of the prompt
## (SgDuelActions.prompt_for, now retired), and so renamed an open card of
## the same name as well, which told the seat what the mask hid.
##
## Every question that names a permanent it is about now names it through
## [method MtgGame.name_for] with the ASKED seat as the viewer: the name, but
## "a face-down creature" for another seat's face-down permanent.
##
## THE GUARDS, so a raw name cannot come back:
##  * the corpus — every targeted spell and activated ability of the pool,
##    packs on, aimed at the other seat's masked creature: no question the
##    caster is asked while it is still face down names it, and which cards
##    may target it does not depend on what it is;
##  * the scan — no question funnel in cards/ or engine/ words a target's
##    raw `card_name` (the trigger and combat questions the corpus cannot
##    set up).

const PACKS := ["pack-2", "pack-3", "pack-4", "pack-5", "pack-6", "pack-7", "pack-8", "pack-9", "pack-10"]

## The question funnels the scan reads: each puts a prompt (or labels) to a seat.
const FUNNELS := ["choose_option", "choose_yes_no", "choose_card", "choose_card_in_order",
	"choose_card_or_decline", "choose_color", "choose_number", "choose_damage_source",
	"search_library", "pick_from_library", "unless_paid", "unless_objects_paid",
	"paid_amount", "paid_way"]

var asked: Array[PlayerChoice] = []


func before_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, false)


func before_each() -> void:
	super()
	asked.clear()
	g.choice_requested.connect(func(choice: PlayerChoice) -> void: asked.append(choice))


func after_each() -> void:
	g = null


# ---------------------------------------------------------------- fixture --

## [param card_name] from [param pid]'s hand onto the battlefield face down,
## as Illusionary Mask puts it.
func _mask(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	g.put_from_hand_face_down(card, pid)
	assert_true(card.face_down and card.zone == Mtg.Zone.BATTLEFIELD, "control: it lies face down")
	return card


## A local table's way: both seats are people, and a question is HELD for the
## seat it is put to ([member MtgGame.awaiting_choice]).
func _people() -> void:
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true


## Seat [param pid] casts [param spell] at [param target] ({U} and
## [param generic] more); both pass until the spell asks. Returns the held
## question.
func _cast_until_asked(pid: int, spell: String, target: CardInstance, generic := 0) -> PlayerChoice:
	if g.priority_player != pid:
		assert_ok(g.pass_priority(g.priority_player))
	var card := give_hand(pid, spell)
	add_mana(pid, Mtg.ManaColor.U)
	if generic > 0: add_mana(pid, Mtg.ManaColor.C, generic)
	assert_ok(g.cast_spell(pid, card, [TargetRef.card(target)]))
	for _i in 4:
		if g.awaiting_choice != null or g.stack.is_empty(): break
		g.pass_priority(g.priority_player)
	assert_not_null(g.awaiting_choice, "control: %s asks its caster" % spell)
	return g.awaiting_choice


## Everything a question shows its seat: the prompt, the OPTION labels, the
## CARD lines as the duel screen words them.
func _words(choice: PlayerChoice) -> String:
	var out: Array = [choice.prompt]
	out.append_array(Array(choice.options))
	if choice.kind == PlayerChoice.Kind.CARD:
		for line in DuelScreen.choice_card_lines(choice): out.append(String(line["label"]))
	return "\n".join(out)


# ============================================================ the helper ==

func test_the_helper_names_a_permanent_as_each_seat_may_see_it() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var open := put_battlefield(1, "Serra Angel")
	var masked := _mask(1, "Serra Angel")
	assert_eq(g.call("name_for", open, 0), "Serra Angel", "an open card is named to everyone")
	assert_eq(g.call("name_for", open, 1), "Serra Angel")
	assert_eq(g.call("name_for", masked, 0), MtgGame.FACE_DOWN_NAME, "another seat's face-down creature has no name")
	assert_eq(g.call("name_for", masked, 1), "Serra Angel", "its controller may look at it (CR 708.5)")
	assert_eq(g.call("name_for", masked, -1), MtgGame.FACE_DOWN_NAME, "nobody in particular: no name")
	g.change_control(masked, 0)
	assert_eq(g.call("name_for", masked, 0), "Serra Angel", "the control follows the card")
	assert_eq(g.call("name_for", masked, 1), MtgGame.FACE_DOWN_NAME)
	assert_true(g.phase_out(masked), "control: it phases out")
	assert_eq(g.call("name_for", masked, 0), "Serra Angel", "phased out it is still its controller's to look at")
	assert_eq(g.call("name_for", masked, 1), MtgGame.FACE_DOWN_NAME)
	# A card exiled face down: the one seat its exile lets look at it.
	var vaulted := give_hand(0, "Shivan Dragon")
	g.exile_from_hand(vaulted, true, 0)
	assert_eq(g.call("name_for", vaulted, 0), "Shivan Dragon")
	assert_eq(g.call("name_for", vaulted, 1), "a face-down card")


# ===================================================== Twiddle and Jolt ==

## THE CASE THE TEXT REPLACEMENT GOT WRONG, at a local table: the other
## seat's masked Serra Angel beside an open one of the caster's own. The
## question about the masked one does not name it; the one about the open
## one does.
func test_twiddle_names_neither_more_nor_less_than_the_seat_may_read() -> void:
	_people()
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(0, "Serra Angel")
	var open := put_battlefield(1, "Serra Angel")
	var question := _cast_until_asked(1, "Twiddle", masked)
	assert_eq(question.pid, 1)
	assert_eq(question.prompt, "Twiddle a face-down creature: tap or untap?",
		"the caster does not read the masked card's name")
	assert_eq(DuelScreen.choice_question(question), question.prompt, "the local screen shows that line")
	assert_ok(g.answer_choice(1))
	resolve_stack()
	assert_true(masked.face_down, "control: untapping does not turn it up")
	question = _cast_until_asked(1, "Twiddle", open)
	assert_eq(question.prompt, "Twiddle Serra Angel: tap or untap?", "an open namesake keeps its name")


func test_twiddle_names_the_asked_seats_own_face_down_creature() -> void:
	_people()
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(0, "Serra Angel")
	var question := _cast_until_asked(0, "Twiddle", masked)
	assert_eq(question.prompt, "Twiddle Serra Angel: tap or untap?", "its controller may look at it (CR 708.5)")


func test_jolt_does_not_name_the_other_seats_face_down_creature() -> void:
	_people()
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(0, "Serra Angel")
	put_battlefield(1, "Serra Angel")
	var question := _cast_until_asked(1, "Jolt", masked, 2)
	assert_eq(question.prompt, "Jolt: tap or untap a face-down creature?")
	assert_eq(question.options, ["Tap it", "Untap it", "Leave it as it is"] as Array[String])


## THE HIDDEN-INFORMATION PERMUTATION: what the caster is asked is the same
## question whatever lies under the mask.
func test_the_question_does_not_depend_on_the_masked_card() -> void:
	var seen: Array = []
	for secret in ["Serra Angel", "Grizzly Bears"]:
		before_each()
		_people()
		advance_to_step(Mtg.Step.MAIN1)
		var masked := _mask(0, secret)
		var question := _cast_until_asked(1, "Twiddle", masked)
		seen.append([question.prompt, Array(question.options), question.source])
	assert_eq(seen[0], seen[1])


## The computer answers the same question and does not stall on it.
func test_the_computer_answers_the_question_about_a_masked_creature() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "Serra Angel")
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	var twiddle := give_hand(0, "Twiddle")
	add_mana(0, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(0, twiddle, [TargetRef.card(masked)]))
	resolve_stack()
	assert_true(g.stack.is_empty() and g.awaiting_choice == null, "answered, nothing waits")
	var prompts: Array = []
	for choice in asked: prompts.append(choice.prompt)
	assert_true(prompts.has("Twiddle a face-down creature: tap or untap?"), str(prompts))


# ========================================== the other question families ==

## A retarget's lines name the candidate creatures (Meddle): the masked one
## by no name, the open namesake by its own.
func test_meddles_lines_do_not_name_the_other_seats_face_down_creature() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "Serra Angel")
	put_battlefield(0, "Serra Angel")
	var ogre := put_battlefield(1, "Gray Ogre")
	assert_ok(g.pass_priority(0))
	var growth := give_hand(1, "Giant Growth")
	add_mana(1, Mtg.ManaColor.G)
	assert_ok(g.cast_spell(1, growth, [TargetRef.card(ogre)]))
	assert_ok(g.pass_priority(1))
	var meddle := give_hand(0, "Meddle")
	add_mana(0, Mtg.ManaColor.U, 2)
	assert_ok(g.cast_spell(0, meddle, [TargetRef.card(growth)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	var meddled: PlayerChoice = null
	for choice in asked:
		if choice.prompt.begins_with("Meddle"): meddled = choice
	assert_not_null(meddled, "control: Meddle asked for the new target")
	if meddled == null: return
	assert_true(masked.face_down, "control: still face down")
	assert_true(Array(meddled.options).has(MtgGame.FACE_DOWN_NAME), str(meddled.options))
	assert_eq(Array(meddled.options).count("Serra Angel"), 1, "only the open one is named: %s" % [meddled.options])


## ...and the line a heuristic seat is pointed at (the question's hint) reads
## no printed cost under the mask (CR 708.2: a face-down creature's mana
## value is 0; CONTRIBUTING.md rule 8 — card-authored hints included).
func test_meddles_hint_does_not_depend_on_the_masked_card() -> void:
	var hints: Array = []
	for secret in ["Llanowar Elves", "Craw Wurm"]:
		before_each()
		advance_to_step(Mtg.Step.MAIN1)
		_mask(1, secret)
		put_battlefield(1, "Grizzly Bears")
		var ogre := put_battlefield(1, "Gray Ogre")
		assert_ok(g.pass_priority(0))
		var growth := give_hand(1, "Giant Growth")
		add_mana(1, Mtg.ManaColor.G)
		assert_ok(g.cast_spell(1, growth, [TargetRef.card(ogre)]))
		assert_ok(g.pass_priority(1))
		var meddle := give_hand(0, "Meddle")
		add_mana(0, Mtg.ManaColor.U, 2)
		assert_ok(g.cast_spell(0, meddle, [TargetRef.card(growth)]))
		assert_ok(g.pass_priority(0))
		assert_ok(g.pass_priority(1))
		for choice in asked:
			if choice.prompt.begins_with("Meddle"): hints.append([choice.options, choice.hint])
	assert_eq(hints.size(), 2, "control: Meddle asked twice")
	if hints.size() == 2:
		assert_eq(hints[0], hints[1], "the same lines and the same hint whatever lies under the mask")


## A trigger's question about its target (Necrite: "Sacrifice Necrite to
## destroy X?"), asked while the target is still face down.
func test_a_triggers_question_does_not_name_its_masked_target() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "Serra Angel")
	var necrite := put_battlefield(0, "Necrite")
	run_combat([necrite.id])
	var prompts: Array = []
	for choice in asked: prompts.append(choice.prompt)
	assert_true(prompts.has("Sacrifice Necrite to destroy a face-down creature?"), str(prompts))
	assert_false("\n".join(prompts).contains("Serra Angel"), str(prompts))
	assert_eq(masked.zone, Mtg.Zone.GRAVEYARD, "control: the yes was carried out")


## Whimsy's and the Faerie Dragon's Twiddle rolls a creature at random.
func test_the_random_twiddle_does_not_name_a_masked_creature() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "Serra Angel")
	var table := preload("res://engine/effects/random_creature_effect_table.gd")
	table._twiddle(g, 0, masked)
	assert_eq(asked.size(), 1, "control: one question")
	assert_eq(asked[0].prompt, "Twiddle a face-down creature:")


# ============================== rules faults found by the corpus (CR 708.2) ==

## Mask of the Mimic: "a card with the same name as target nontoken
## creature" — a face-down creature has no name, so nothing is found.
func test_mask_of_the_mimic_finds_nothing_for_a_face_down_creature() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "Serra Angel")
	put_battlefield(0, "Grizzly Bears")
	var copy := _make_instance(0, "Serra Angel")
	copy.zone = Mtg.Zone.LIBRARY
	g.players[0].library.append(copy)
	var mimic := give_hand(0, "Mask of the Mimic")
	add_mana(0, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(0, mimic, [TargetRef.card(masked)]))
	resolve_stack()
	assert_eq(copy.zone, Mtg.Zone.LIBRARY, "the hidden name found no card")
	for choice in asked:
		assert_false(_words(choice).contains("Serra Angel"), choice.prompt)


## Sleight of Mind targets "a spell or permanent with a color word in its
## text": a face-down permanent has no text.
func test_sleight_of_mind_cannot_target_a_face_down_white_knight() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "White Knight")
	var open := put_battlefield(1, "White Knight")
	var sleight := give_hand(0, "Sleight of Mind")
	var spec: TargetSpec = sleight.data.spell_effects[0].target_spec
	assert_false(spec.is_legal(g, TargetRef.card(masked), sleight), "no text, no color word")
	assert_true(spec.is_legal(g, TargetRef.card(open), sleight), "control: the open Knight has one")
	assert_eq(masked.text_protection(), 0)


## Kaervek's Purge: "target creature with mana value X" — a face-down
## creature's mana value is 0.
func test_kaerveks_purge_reads_a_face_down_creatures_mana_value_as_zero() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var masked := _mask(1, "White Knight")
	var purge := give_hand(0, "Kaervek's Purge")
	var spec: TargetSpec = purge.data.spell_effects[0].target_spec
	assert_false(g.target_legal_at(spec, TargetRef.card(masked), purge, 2), "not its printed 2")
	assert_true(g.target_legal_at(spec, TargetRef.card(masked), purge, 0), "a face-down creature has mana value 0")


# ============================================================ the corpus ==

var _masked: CardInstance = null
var _secret := ""
var _leaks: Array = []


func _on_corpus_question(choice: PlayerChoice, what: String) -> void:
	if _masked == null or not _masked.face_down or choice.pid == _masked.controller_id:
		return
	if _words(choice).contains(_secret):
		_leaks.append("%s: %s %s" % [what, choice.prompt, choice.options])


func _corpus_board(what: String) -> void:
	super.before_each()
	advance_to_step(Mtg.Step.MAIN1)
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		put_battlefield(0, land)
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Gray Ogre")
	give_hand(0, "Forest")
	_masked = give_hand(1, _secret)
	g.put_from_hand_face_down(_masked, 1)
	g.choice_requested.connect(_on_corpus_question.bind(what))


## One ref per target the effects want, the masked creature in the first
## slot that may take it; [] when none may.
func _corpus_refs(effects: Array, source: CardInstance, x: int) -> Array:
	var refs: Array = []
	var aimed := false
	for e in effects:
		if e == null or e.target_spec == null or not e.target_spec.is_supplied_by_caster(): continue
		var want := maxi(1, e.target_range_at(g, source, x, refs).x)
		var legal := g.legal_targets_at(e.target_spec, source, x, refs)
		var group: Array = []
		for ref: TargetRef in legal:
			if not aimed and not ref.is_player and ref.instance_id == _masked.id:
				group.append(ref)
				aimed = true
		for ref: TargetRef in legal:
			if group.size() >= want: break
			if ref.is_player or ref.instance_id != _masked.id: group.append(ref)
		if group.size() < want: return []
		refs.append_array(group)
	return refs if aimed else []


func _corpus_mana() -> void:
	for color in [Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B, Mtg.ManaColor.R,
			Mtg.ManaColor.G, Mtg.ManaColor.C]:
		add_mana(0, color, 6)


func _corpus_settle() -> void:
	for _i in 40:
		if g.game_over or g.stack.is_empty(): break
		g.pass_priority(g.priority_player)


## Returns the cards (and their rows) that could be aimed at the masked
## creature, and fills [member _leaks].
func _corpus(secret: String) -> Dictionary:
	_secret = secret
	var aimed := {}
	var names: Array = CardRegistry.all_names()
	names.sort()
	for card_name: String in names:
		var data := CardRegistry.get_card(card_name)
		if data == null: continue
		if not data.is_permanent_type() or data.is_aura():
			for mode in (data.modes.size() if data.is_modal() else 1):
				var what := "%s (spell, mode %d)" % [card_name, mode]
				_corpus_board(what)
				var inst := give_hand(0, card_name)
				var refs: Array = []
				if data.is_aura():
					if data.aura_target != null and data.aura_target.is_legal(g, TargetRef.card(_masked), inst):
						refs = [TargetRef.card(_masked)]
				else:
					refs = _corpus_refs(data.modes[mode]["effects"] if data.is_modal() else data.spell_effects, inst, 2)
				if refs.is_empty(): continue
				aimed[what] = true
				_corpus_mana()
				if g.cast_spell(0, inst, refs, 2, mode) != "": continue
				_corpus_settle()
				# An Aura's own abilities (Dream Coat's {0}) ask about its host.
				if data.is_aura() and inst.zone == Mtg.Zone.BATTLEFIELD:
					for k in data.activated_abilities.size():
						_corpus_mana()
						g.activate_ability(0, inst, k, [], 2)
						_corpus_settle()
		for i in data.activated_abilities.size():
			var targeted := false
			for e in data.activated_abilities[i].effects:
				if e != null and e.target_spec != null: targeted = true
			if not targeted: continue
			var what := "%s (ability %d)" % [card_name, i]
			_corpus_board(what)
			var inst := put_battlefield(0, card_name)
			var refs := _corpus_refs(data.activated_abilities[i].effects, inst, 2)
			if refs.is_empty(): continue
			aimed[what] = true
			_corpus_mana()
			if g.activate_ability(0, inst, i, refs, 2) != "": continue
			_corpus_settle()
	return aimed


func test_no_spell_or_ability_of_the_pool_names_the_masked_creature() -> void:
	var aimed := {}
	for secret in ["Craw Wurm", "White Knight"]:
		_leaks.clear()
		aimed[secret] = _corpus(secret)
		assert_eq(_leaks, [], "%s under the mask: %d question(s) named it" % [secret, _leaks.size()])
		assert_gt(aimed[secret].size(), 600, "control: the corpus reached the pool")
		for known in ["Twiddle (spell, mode 0)", "Jolt (spell, mode 0)", "Puppet Strings (ability 0)",
				"Illicit Auction (spell, mode 0)", "Dream Coat (spell, mode 0)"]:
			assert_true(aimed[secret].has(known), "control: %s was aimed at it" % known)
	# ...and which cards may aim at it does not depend on what it is: a
	# White Knight's "black" and mana value 2 are hidden too.
	var only_knight: Array = []
	for what in aimed["White Knight"]:
		if not aimed["Craw Wurm"].has(what): only_knight.append(what)
	var only_wurm: Array = []
	for what in aimed["Craw Wurm"]:
		if not aimed["White Knight"].has(what): only_wurm.append(what)
	assert_eq(only_knight, [], "aimed only at a masked White Knight")
	assert_eq(only_wurm, [], "aimed only at a masked Craw Wurm")


# ============================================================== the scan ==

## Every question funnel call in cards/ and engine/ whose prompt or labels
## word `v.data.card_name`, where `v` was found in the same function from a
## target's (or a chosen ref's) instance id or as an Aura's host. Such a
## question must name the permanent through MtgGame.name_for with the asked
## seat.
func test_no_question_words_a_targets_raw_name() -> void:
	var offenders: Array = []
	var scanned := 0
	for path in _scripts("res://cards") + _scripts("res://engine"):
		scanned += 1
		offenders.append_array(_raw_target_names(path))
	assert_gt(scanned, 400, "control: the scan read the scripts")
	assert_eq(offenders, [], "word these through MtgGame.name_for(card, asked seat)")


## The scan finds what it is meant to find.
func test_the_scan_finds_a_raw_target_name() -> void:
	var text := "\tfunc resolve(g: MtgGame, _s: CardInstance, pid: int, t: TargetRef, _x := 0) -> void:\n" \
		+ "\t\tvar i := g.find_instance(t.instance_id)\n" \
		+ "\t\tvar prompt := \"Jolt: tap or untap %s?\" % i.data.card_name\n" \
		+ "\t\tg.agents[pid].choose_option(g, pid, labels, prompt, 0)\n" \
		+ "\t\tg.agents[pid].choose_yes_no(g, pid, \"Hit %s?\" % g.find_instance(t.instance_id).data.card_name, true)\n" \
		+ "\t\tg.agents[pid].choose_yes_no(g, pid, \"Hit %s?\" % g.name_for(i, pid), true)\n"
	assert_eq(_offenders_in("x.gd", text).size(), 2)


func _scripts(root: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(root)
	if dir == null: return out
	for file in dir.get_files():
		if file.ends_with(".gd"): out.append(root.path_join(file))
	for sub in dir.get_directories():
		out.append_array(_scripts(root.path_join(sub)))
	return out


func _raw_target_names(path: String) -> Array:
	return _offenders_in(path.trim_prefix("res://"), FileAccess.get_file_as_string(path))


func _offenders_in(path: String, text: String) -> Array:
	var out: Array = []
	var funcs := RegEx.create_from_string("(?m)^[ \\t]*(static[ \\t]+)?func[ \\t]")
	var bound_var := RegEx.create_from_string("\\bvar\\s+(\\w+)\\s*(?::\\s*\\w+\\s*)?:?=\\s*[\\w.]*find_instance\\((?:\\([^()]*\\)|[^()])*(?:instance_id|attached_to)\\)")
	var bound_set := RegEx.create_from_string("(?m)^\\s*(\\w+)\\s*=\\s*[\\w.]*find_instance\\((?:\\([^()]*\\)|[^()])*(?:instance_id|attached_to)\\)")
	var call := RegEx.create_from_string("\\b(" + "|".join(FUNNELS) + ")\\s*\\(")
	var inline := RegEx.create_from_string("find_instance\\((?:\\([^()]*\\)|[^()])*(?:instance_id|attached_to)\\)\\.data\\.card_name")
	var word := RegEx.create_from_string("\\b[a-z_]\\w*\\b")
	var starts: Array = []
	for m in funcs.search_all(text): starts.append(m.get_start())
	starts.append(text.length())
	for k in starts.size() - 1:
		var body := text.substr(starts[k], starts[k + 1] - starts[k])
		var bound := {}
		for m in bound_var.search_all(body): bound[m.get_string(1)] = true
		for m in bound_set.search_all(body): bound[m.get_string(1)] = true
		for m in call.search_all(body):
			var line_start := body.rfind("\n", m.get_start()) + 1
			if body.substr(line_start, m.get_start() - line_start).contains("func "):
				continue
			var args := _args(body, m.get_end() - 1)
			# What the arguments are made of: their own words, and every line
			# above the call that assigns or appends to a word they use.
			var made := args
			var before := body.substr(0, m.get_start())
			var used := {}
			for w in word.search_all(args): used[w.get_string()] = true
			for w: String in used:
				var assign := RegEx.create_from_string("\\b" + w + "\\b\\s*(?:\\.append\\(|\\+=|:?=)([^\\n]*)")
				for a in assign.search_all(before): made += "\n" + a.get_string(1)
			var raw := inline.search(made) != null
			for v: String in bound:
				if RegEx.create_from_string("\\b" + v + "\\.data\\.card_name").search(made) != null:
					raw = true
			if raw:
				out.append("%s:%d" % [path, text.substr(0, starts[k] + m.get_start()).count("\n") + 1])
	return out


## The text between the parenthesis at [param open] and its match, strings
## skipped.
func _args(text: String, open: int) -> String:
	var depth := 0
	var i := open
	while i < text.length():
		var c := text[i]
		if c == "\"":
			i += 1
			while i < text.length() and text[i] != "\"":
				if text[i] == "\\": i += 1
				i += 1
		elif c in ["(", "[", "{"]:
			depth += 1
		elif c in [")", "]", "}"]:
			depth -= 1
			if depth == 0: return text.substr(open + 1, i - open - 1)
		i += 1
	return text.substr(open + 1)
