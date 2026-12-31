extends RefCounted
## THE MOMENT A SPELL IS WORTH ITS CARD (player report 2026-11-26: "casts
## Sandstorm outside of combat", "casts Hurkyl's Recall when you have no
## artifacts", "casts Stream of Life turn 2 for one life gain"). An instant
## or a sorcery is a card spent; this module is the pilot asking what the
## cast would actually DO before it spends one. No card is named: every
## reading is the card's printed text, its effects, the public board, and a
## forecast — the cast itself run under the search journal with nobody
## asked and everything put back.
##
##  * THE COMBAT IT NEEDS ("… each attacking creature", "Blocking creatures
##    get …", "Prevent all combat damage that would be dealt this turn"): a
##    spell whose printed effect only touches attacking or blocking
##    creatures, or combat damage, is not cast while no creature attacks
##    (none blocks). [method cast_refusal].
##  * … AND IS CAST IN IT WHEN IT PAYS ([method respond]): once attackers
##    are declared, an untargeted spell of that shape is forecast — at once,
##    and through the declared combat when the blocks are known — and cast
##    when the board it leaves is better by about a card
##    ([constant CARD_BAR]) or it saves the game.
##  * THE CAST THAT CHANGES NOTHING ("Tap all blue creatures" with none on
##    the table, "Return all … target player owns" at a player who owns
##    none, a shield with nothing to stop): the forecast found no difference
##    but the card spent. [method sized_refusal].
##  * THE SET THAT IS NOT WORTH A CARD ("all …", "each …" over permanents):
##    what each side loses is counted off the forecast, and the cast waits
##    below [constant CARD_BAR].
##  * THE X THAT IS TOO SMALL ("Target player gains X life" for one): a
##    spell that only scales with its X is held under [method x_floor]
##    unless it wins, saves the game, or the card would be discarded.
##
##  * THE TRICK NOBODY READ ("Target creature gets +0/+X …", "… it gets
##    +4/-4 …" from a card-local effect): the printed line says it is a
##    gift, so it is aimed at our own side ([method trick_of], asked by
##    [method AiPlayer._is_harmful]); a pilot that holds instants keeps it
##    for a combat and casts it on the creature in that combat where the
##    declared fight ends about a card better ([method respond]).
##  * THE DAMAGE OF THIS TURN ("… equal to the damage dealt to you this
##    turn", "… twice the damage dealt to you so far this turn by
##    artifacts"): held while that damage is none ([method cast_refusal]),
##    cast at an end step once it is worth the card ([method respond]).
##  * THE LIFE NOT NEEDED: an X of nothing but our own life waits while
##    the pilot stands at its starting life or above, out of danger.
##  * THE PILOT THAT HOLDS NO INSTANT ([member AiProfile.holds_instants]
##    off) still casts a spell whose only moment is a combat in that
##    combat, by the same forecast ([method respond], asked by
##    [method AiPlayer.act]) — and nothing else at instant speed.
##
##  * THE GUARD AND THE SWITCH (0.70.15: "If a spell or ability that
##    targets that creature would cause a source to deal damage to it …,
##    prevent that damage", "When that creature dies this turn, return a
##    creature card …", "Switch target creature's power and toughness
##    until end of turn"; [method guard_of]): a shield and an insurance
##    belong on our own creature ([method aims_home]) and none of the three
##    is a main-phase card. Each is cast by this module alone: in answer to
##    a spell or ability of theirs that names a creature of ours, when the
##    stack resolved with it leaves us about a card better
##    ([method _respond_stack]); in a declared combat, blocks known, on the
##    creature where the fight ends about a card better (a switch on either
##    side's); and a switch in our own main phase only at a creature across
##    the table it kills (power 0 becomes toughness 0).
##
##  * THE WARD (0.70.16: "Prevent the next 3 damage that would be dealt to
##    target creature this turn", "Prevent the next X damage …",
##    "Regenerate target creature."; [method ward_of]): on our own creature
##    in answer to a spell or ability of theirs that names it
##    ([method _ward_stack]) or in a declared combat, blocks known, that
##    kills it ([method _ward_combat]) — by the same two forecasts, so a
##    "can't be regenerated", an exile or a bounce is answered by nothing.
##    The X is what will be prevented; the buyback is the pilot's own rule
##    ([method AiPlayer._cast_response]). "You gain control of that
##    creature if it regenerates this way" also on a creature of theirs
##    that the combat, or our own spell on the stack, kills.
##
##  * THE MEND (0.70.17: "Prevent the next 1 damage that would be dealt to
##    any target this turn", "Prevent the next X damage …", "Prevent the
##    next 5 damage that would be dealt this turn to any number of targets,
##    divided as you choose"; [method mend_of]): the ward that may also name
##    a player. By the same two forecasts, on a creature of ours a spell of
##    theirs or the declared combat kills, and on the pilot itself when
##    that is the damage it would die of (for a point of life only a mend
##    that also does something else — "Draw a card." — and only where the
##    forecast calls it worth the card). A division goes first where it
##    saves the game, then to the dearest creature it saves.
##  * THE SWITCH THAT KILLS ([method _switch_kill]) is also cast at their
##    end step, or in answer to a spell of theirs, at a creature across the
##    table whose power is nothing — or no more than the damage on it.
##  * THE COMMAND (0.70.17: "Look at target opponent's hand and choose a card
##    from it. You control that player … The player plays that card if
##    able."; command_reads.gd): worth what is KNOWN — the cards of their
##    hand lying revealed, tried as the forced play itself; the cards unseen
##    by how many they are and how much mana their lands could pay — never a
##    flat card. Not cast while they have no mana to play a card with, nor
##    at a hand that is wholly known and holds nothing that would hurt them;
##    a pilot that holds instants keeps it for their upkeep while some of
##    their lands are tapped ([method _respond_command]).
##  * … AND IN ANSWER (round 7, [method _command_now]): with a spell or
##    ability of theirs on top of the stack, or in a declared combat with
##    the blocks known, a pilot that holds instants casts it when a card of
##    their hand lying revealed, forced there and then, is worth about a
##    card more than at the quiet moment it is otherwise kept for — their
##    Counterspell at their own spell, their Giant Growth on our blocked
##    attacker ([method COMMAND.moment]). A hidden hand is never read: its
##    unseen cards are worth most when all their lands are open, at their
##    upkeep.
##
##  * THE HEALER (round 7: "{T}: Prevent the next 1 damage that would be
##    dealt to any target this turn", "… to target creature …", "… to
##    you …", "… to this creature …"; [method heal_of]): an activated
##    ability of a permanent of ours whose one prevention is a number. By
##    the two forecasts of the ward, the ability activated under the journal
##    itself: in answer to damage of theirs on the stack that kills a
##    creature of ours or takes our life down to the panic line, and in a
##    declared combat, blocks known, where it saves our creature, turns the
##    fight or saves the game ([method _heal_stack], [method _heal_combat]);
##    two healers on one need when one is not enough. No card is spent, so
##    the bar is the pilot's own for an ability at that moment; free healers
##    come before the cards of the hand. A "source of your choice" shield
##    (the Circles) is the Mirage reading's (mirage_tactics.gd
##    `shield_response`).
##  * THE SOURCE OF YOUR CHOICE (player report 2026-11-30: "the AI wizards
##    regularly cast 'Eye for an Eye' and 'Reverse Damage' with no targets on
##    their turn, which do nothing"; [method reflect_of]): "The next time a
##    source of your choice would deal damage to you this turn, prevent that
##    damage" / "… instead that source deals that much damage to you and …
##    deals that much damage to that source's controller" / "… that damage
##    is dealt to that source's controller instead". Never a main-phase card
##    (the shield hold of [method sized_refusal]); cast in answer to their
##    spell or ability on the stack ([method _reflect_stack]) or in their
##    declared combat, blocks known ([method _reflect_combat]), each source
##    that may hurt us forecast with the shield naming it, and the one the
##    pilot ends about a card better for (alive, or the winner) named — the
##    same source the card's question is then answered with
##    ([method named_source]), a trampler over a blocker before a smaller
##    unblocked attacker. The pilot that holds no instant has these two
##    moments too; the Mirage reading's shields stay its for a pilot that
##    holds instants, and under the 1997 damage windows only the mirror,
##    which the window never reads, is cast here.
##  * THE X UNDER A TOLL: a ward's or a mend's X leaves the mana a "whenever
##    a player casts a spell, counter it unless …" on the table asks
##    ([method OwnGoal.cast_mana_toll]).
##
## All of it behind [member AiProfile.forecasts_tactics], which every
## standard rung ships on: the gate off is the pilot as it was. A hand with
## no instant or sorcery in it asks nothing here.

## What a cast must be worth before it is a card well spent: the pilot's
## own price of a card in hand ([member AiProfile.w_hand]'s default).
const CARD_BAR := 1.5
## A forecast that ends the game.
const GAME := 1000.0
## The X a spell that only scales with X is held for.
const X_FLOOR := 4
## A hand this full discards at cleanup: the card goes now.
const HAND_FULL := 7
## The most creatures in a combat one aimed spell is forecast on.
const AIM_CAP := 8
## [method guard_of]'s kinds.
const GUARD_SHIELD := 1
const GUARD_INSURANCE := 2
const GUARD_SWITCH := 3
## [method ward_of]'s kinds.
const WARD_PREVENT := 1
const WARD_REGEN := 2
const WARD_STEAL := 3
## [method mend_of]'s kinds.
const MEND_ANY := 1
const MEND_DIVIDED := 2
## [method heal_of]'s kinds: whom the ability's one prevention may reach.
const HEAL_ANY := 1
const HEAL_CREATURE := 2
const HEAL_PLAYER := 3
const HEAL_YOU := 4
const HEAL_SELF := 5
## The rolls [method _surely_nothing] makes of a spell of chance: one
## creature in one of two graveyards is missed by all of them once in 4096.
const ROLLS := 12
## The most healers tried on one need together.
const HEAL_GANG := 3
## [method reflect_of]'s kinds: what the shield does to the named source's
## next damage.
const REFLECT_PREVENT := 1
const REFLECT_MIRROR := 2
const REFLECT_REDIRECT := 3
## The pilot in command of another seat (Word of Command).
const COMMAND := preload("res://engine/ai/command_reads.gd")
## What holds a player's life up is worth taking away (issue #44).
const LIFE_FLOORS := preload("res://engine/ai/life_floors.gd")
## Set on the pilot while this module asks its gate about a card it casts
## itself ([method cast_refusal] lets the guard shapes through for it alone).
const _OPEN := &"spell_timing_open"
## Set on the pilot when it casts a "source of your choice" shield: the
## source its forecast named, answered when the card asks ([method
## named_source]).
const _NAMED := &"spell_timing_named"

const _COLORS := [1, 2, 4, 8, 16, 32]

## What a card's printed text asks of the table (a row per card name).
static var _shapes: Dictionary = {}
static var _lock := Mutex.new()
static var _rx: Dictionary = {}

## The journal's bookkeeping: properties every cast writes, whatever it
## does. A forecast that touched nothing else changed nothing.
const _GAME_NOISE: Array[StringName] = [
	&"agents", &"_probing", &"_probe_information", &"priority_player", &"_passes",
	&"_next_stack_id", &"spells_cast_this_turn", &"loop_steps", &"_damage_event_serial",
	&"_damage_event_item", &"_next_packet_id", &"choice_history", &"stack",
]
const _OTHER_NOISE: Array[StringName] = [&"acted_this_turn", &"_timestamp"]


# ------------------------------------------------------------ the reading --

## The printed text an effect reading works on: lower case, reminder text
## (the parentheses) taken out, "nonattacking"/"nonblocking" set aside so
## they never read as their opposite.
static func plain(text: String) -> String:
	var lower := text.to_lower()
	var out := ""
	var depth := 0
	for i in lower.length():
		var ch := lower[i]
		if ch == "(":
			depth += 1
		elif ch == ")":
			depth = maxi(depth - 1, 0)
		elif depth == 0:
			out += ch
	return out.replace("nonattacking", "idle").replace("nonblocking", "idle")


static func _regex(key: String, pattern: String) -> RegEx:
	var rx: RegEx = _rx.get(key)
	if rx == null:
		rx = RegEx.create_from_string(pattern)
		_rx[key] = rx
	return rx


## The shape of [param data], read once per card: [code]attack[/code] — its
## effect needs attacking creatures; [code]block[/code] — it needs blocks;
## [code]combat[/code] — it only prevents or changes combat damage;
## [code]hidden[/code] — its outcome depends on a hidden zone or on chance,
## or it makes mana (the forecast lends mana and cannot see it), so no
## forecast is made of it; [code]set[/code] — its effect is over a
## set of permanents ("all", "each"); [code]choice[/code] — it offers
## modes ("Choose one —"); [code]trick[/code] — [method trick_of];
## [code]tally[/code] — it counts the damage dealt to its caster this turn
## (1), by artifacts only (2); [code]guard[/code] — [method guard_of], and
## [code]sole[/code] — nobody else reads that guard, so this module alone
## casts it.
static func shape_of(data: CardData) -> Dictionary:
	_lock.lock()
	var shape: Variant = _shapes.get(data.card_name)
	if shape == null:
		shape = _read_shape(plain(data.oracle_text))
		if int(shape["trick"]) != 0 and not _unread_aimed(data):
			shape["trick"] = 0
		if not _one_aimed(data):
			shape["guard"] = 0
		elif data.spell_effects[0] is SwitchPowerToughnessEffect:
			shape["guard"] = GUARD_SWITCH
		if int(shape["guard"]) != 0:
			var read: EffectIntent = EffectIntent.read(data.spell_effects, data.card_name)
			shape["sole"] = read.unknown and read.window == EffectIntent.Shape.NONE
		if int(shape["ward"]) != 0 and not _ward_aimed(data, int(shape["ward"])):
			shape["ward"] = 0
		var mend := _read_mend(data)
		shape["mend"] = mend[0]
		shape["mend_mode"] = mend[1]
		shape["command"] = data.spell_effects.size() == 1 \
			and data.spell_effects[0] is WordOfCommandEffect
		shape["reflect"] = _read_reflect(data)
		_shapes[data.card_name] = shape
	_lock.unlock()
	return shape


## The trick the effect reader has no model for, by its printed line: 1 — a
## gift ("Target creature gets +0/+X until end of turn"), nothing taken; 2 —
## power given and toughness taken ("… it gets +4/-4 until end of turn"),
## which the fight it is cast into has to answer for; 0 — anything else,
## and every spell the reader does read (a Giant Growth is its own).
static func trick_of(data: CardData) -> int:
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return 0
	return int(shape_of(data)["trick"])


## A guard for one creature, for this turn, by the printed line of a spell
## with one effect aimed at one creature: [constant GUARD_SHIELD] — damage
## to it is prevented ("Prevent all damage that would be dealt to target
## creature this turn", "If a spell or ability that targets that creature
## would cause a source to deal damage to that creature this turn, prevent
## that damage"); [constant GUARD_INSURANCE] — its death this turn brings a
## creature back ("When that creature dies this turn, return a creature
## card from its owner's graveyard to the battlefield …");
## [constant GUARD_SWITCH] — its power and toughness are switched until end
## of turn; 0 — none of them.
static func guard_of(data: CardData) -> int:
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return 0
	return int(shape_of(data)["guard"])


## Does the printed line put this spell on our own side of the table — the
## gift nobody read ([method trick_of]), the shield, the insurance? Asked by
## [method AiPlayer._is_harmful].
static func aims_home(data: CardData) -> bool:
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return false
	var shape := shape_of(data)
	var guard := int(shape["guard"])
	var ward := int(shape["ward"])
	return int(shape["trick"]) != 0 or guard == GUARD_SHIELD or guard == GUARD_INSURANCE \
		or ward == WARD_PREVENT or ward == WARD_REGEN


## A ward for one creature, for this turn, by the printed line of an
## instant with one effect aimed at one creature (its X and its buyback row
## are how it is paid for, not what it is): [constant WARD_PREVENT] — so
## much of the damage to it is prevented ("Prevent the next 3 damage that
## would be dealt to target creature this turn", "Prevent the next X damage
## …"); [constant WARD_REGEN] — "Regenerate target creature.";
## [constant WARD_STEAL] — … "You gain control of that creature if it
## regenerates this way."; 0 — none of them.
static func ward_of(data: CardData) -> int:
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return 0
	return int(shape_of(data)["ward"])


## A shield against the next damage of ONE source of the caster's choice,
## for this turn, by the printed line of an instant (its buyback row is how
## it is paid for): "The next time a source of your choice would deal damage
## to you this turn, …" — [constant REFLECT_PREVENT] "… prevent that
## damage." (Reverse Damage, Invulnerability; "… to you and/or creatures you
## control", Shadowbane; "… to any target", Honorable Passage);
## [constant REFLECT_MIRROR] "… instead that source deals that much damage
## to you and [this] deals that much damage to that source's controller."
## (Eye for an Eye); [constant REFLECT_REDIRECT] "… that damage is dealt to
## that source's controller instead." (Reflect Damage); 0 — none of them.
## Nothing to name, it does nothing: its moment is damage coming.
static func reflect_of(data: CardData) -> int:
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return 0
	return int(shape_of(data)["reflect"])


## [method reflect_of]'s reading: one effect, untargeted or aimed at one
## player or any target, every row of it the same spell.
static func _read_reflect(data: CardData) -> int:
	if data.is_permanent_type() or (data.types & Mtg.CardType.INSTANT) == 0 \
			or data.cast_condition.is_valid() or data.spell_effects.size() != 1:
		return 0
	for row in data.modes:
		if row["effects"] != data.modes[0]["effects"]:
			return 0   # a real choice of modes
	var e: EffectBase = data.spell_effects[0]
	if e.target_count_is_x or (e.target_spec != null
			and e.target_spec.kind != TargetSpec.Kind.ANY
			and e.target_spec.kind != TargetSpec.Kind.PLAYER):
		return 0
	for sentence in plain(data.oracle_text).replace("\n", ". ").split(". "):
		var line := sentence.strip_edges()
		if line.is_empty() or line.begins_with("buyback"):
			continue   # how it is paid for
		var found := _regex("reflect", "^the next time an? ([a-z]+ (or [a-z]+ )?)?source of your choice would deal damage( to (you|any target|you and/or creatures you control))? this turn, (.+)$").search(line)
		if found == null:
			return 0   # its first line is something else
		var then := found.get_string(5)
		if then.begins_with("prevent that damage"):
			return REFLECT_PREVENT
		if then.contains("that source deals that much damage to you and") \
				and then.contains("deals that much damage to that source's controller"):
			return REFLECT_MIRROR
		if then.begins_with("that damage is dealt to that source's controller instead"):
			return REFLECT_REDIRECT
		return 0
	return 0


## [method ward_of]'s reading of a printed text (already [method plain]).
static func _read_ward(text: String) -> int:
	for sentence in text.replace("\n", ". ").split(". "):
		var line := sentence.strip_edges()
		if line.is_empty() or line.begins_with("buyback"):
			continue   # how it is paid for
		if _regex("ward", "^prevent the next (\\d+|x) damage that would be dealt to target( [a-z-]+){0,3} creature this turn\\.?$").search(line) != null:
			return WARD_PREVENT
		if _regex("regen", "^regenerate target( [a-z-]+){0,3} creature\\.?$").search(line) != null:
			return WARD_STEAL if text.contains("you gain control of that creature if it regenerates this way") \
				else WARD_REGEN
		return 0   # its first line is something else
	return 0


## A mend, by the printed line of an instant (or of one of its modes) whose
## one aimed effect is a prevention for any target:
## [constant MEND_ANY] — "Prevent the next 3 damage that would be dealt to
## any target this turn", "Prevent the next X damage …" (a card drawn after
## it, a rider on what was prevented, are riders); [constant MEND_DIVIDED] —
## "Prevent the next 5 damage that would be dealt this turn to any number of
## targets, divided as you choose"; 0 — none of them.
static func mend_of(data: CardData) -> int:
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return 0
	return int(shape_of(data)["mend"])


static func _mend_line(line: String) -> int:
	if _regex("mend", "^prevent the next (\\d+|x) damage that would be dealt to any target this turn\\.?$").search(line) != null:
		return MEND_ANY
	if _regex("mend2", "^prevent the next (\\d+|x) damage that would be dealt this turn to any number of targets, divided as you choose\\.?$").search(line) != null:
		return MEND_DIVIDED
	return 0


## [method mend_of]'s reading: [kind, the mode that is the mend].
static func _read_mend(data: CardData) -> Array:
	if data.is_permanent_type() or (data.types & Mtg.CardType.INSTANT) == 0 \
			or data.cast_condition.is_valid() or data.oracle_text.is_empty():
		return [0, 0]
	var text := plain(data.oracle_text)
	var rows: Array = []   # [the printed line, its effects, the mode]
	if data.is_modal() and (text.contains("choose one") or text.contains("choose two")):
		var bullet := 0
		for printed in text.split("\n"):
			var line := printed.strip_edges()
			if not line.begins_with("•"):
				continue
			if bullet < data.modes.size():
				rows.append([line.substr(1).strip_edges(), data.modes[bullet]["effects"], bullet])
			bullet += 1
	else:
		for row in data.modes:
			if row["effects"] != data.modes[0]["effects"]:
				return [0, 0]
		for sentence in text.replace("\n", ". ").split(". "):
			var line := sentence.strip_edges()
			if line.is_empty() or line.begins_with("buyback") or line.contains("rather than pay"):
				continue   # how it is paid for
			rows.append([line, data.spell_effects, 0])
			break
	for row in rows:
		var kind := _mend_line(row[0])
		if kind == 0:
			continue
		var aimed: EffectBase = null
		var count := 0
		for e: EffectBase in row[1]:
			if e.target_spec != null:
				aimed = e
				count += 1
		if count != 1 or not aimed.is_damage_prevention or aimed.target_count_is_x \
				or aimed.target_spec.kind != TargetSpec.Kind.ANY \
				or (kind == MEND_DIVIDED) != aimed.is_divided():
			continue
		return [kind, int(row[2])]
	return [0, 0]


## The spell a ward's line stands on: an instant of one effect of that kind
## aimed at one creature, every row of it the same spell (a buyback row).
static func _ward_aimed(data: CardData, ward: int) -> bool:
	if data.is_permanent_type() or (data.types & Mtg.CardType.INSTANT) == 0 \
			or data.cast_condition.is_valid() or data.spell_effects.size() != 1:
		return false
	for row in data.modes:
		if row["effects"] != data.modes[0]["effects"]:
			return false
	var e: EffectBase = data.spell_effects[0]
	if e.target_spec == null or e.target_spec.kind != TargetSpec.Kind.CREATURE \
			or e.target_count_is_x:
		return false
	return e.is_damage_prevention if ward == WARD_PREVENT else e.is_regeneration


## A plain spell of one effect aimed at one creature: no modes, no X, no
## condition on its cast.
static func _one_aimed(data: CardData) -> bool:
	if data.is_permanent_type() or data.is_modal() or data.cost.has_x \
			or data.cast_condition.is_valid() or data.spell_effects.size() != 1:
		return false
	var e: EffectBase = data.spell_effects[0]
	return e.target_spec != null and e.target_spec.kind == TargetSpec.Kind.CREATURE \
		and not e.target_count_is_x


## [method guard_of]'s reading of a printed text (already [method plain]).
static func _read_guard(text: String) -> int:
	if _regex("switch", "switch target( [a-z-]+){0,3} creature's power and toughness until end of turn").search(text) != null:
		return GUARD_SWITCH
	if _regex("insure", "(when|if) (that|target|the) creature (dies|would die|is put into (a|the|its owner's) graveyard)( from the battlefield)? this turn, (you may )?(return|put)").search(text) != null:
		return GUARD_INSURANCE
	for sentence in text.replace("\n", ". ").split(". "):
		if sentence.contains("prevent") and sentence.contains("damage") \
				and sentence.contains("this turn") \
				and not sentence.contains("combat damage") and not sentence.contains("dealt by") \
				and _regex("shield", "to (that|target)( [a-z-]+){0,3} creature").search(sentence) != null:
			return GUARD_SHIELD
	return 0


## One card-local effect, aimed at a creature, that the reader calls
## unknown and no window, rider or helper already speaks for.
static func _unread_aimed(data: CardData) -> bool:
	if data.is_permanent_type() or data.is_modal() or data.cost.has_x \
			or data.cast_condition.is_valid() or data.spell_effects.size() != 1:
		return false
	var e: EffectBase = data.spell_effects[0]
	if e.target_spec == null or e.target_spec.kind != TargetSpec.Kind.CREATURE \
			or e.ai_helpful or e.is_damage_prevention or e.target_count_is_x:
		return false
	var intent: EffectIntent = EffectIntent.read(data.spell_effects, data.card_name)
	return intent.unknown and intent.window == EffectIntent.Shape.NONE


## [method trick_of]'s reading of a printed text (already [method plain]).
static func _read_trick(text: String) -> int:
	var found := _regex("trick", "target( [a-z-]+){0,3} creature[^.]*?\\bgets? ([+-])(\\d+|x)/([+-])(\\d+|x) until end of (turn|combat)").search(text)
	if found == null:
		return 0
	var power_given := found.get_string(3) != "0"
	var toughness_given := found.get_string(5) != "0"
	if power_given and found.get_string(2) == "-":
		return 0   # it takes power: the reader's harm, as before
	if toughness_given and found.get_string(4) == "-":
		return 2 if power_given else 0
	return 1 if power_given or toughness_given else 0


static func _read_shape(text: String) -> Dictionary:
	# The phrase has to be what the effect acts on ("each attacking
	# creature", "target nonblack attacking creature", "Attacking creatures
	# get …"), not a rider further down the line.
	var attack := text.contains("if it's attacking") or text.contains("attacking or blocking") \
		or text.contains("by attacking creatures") or text.contains("by an attacking creature") \
		or _regex("attack", "(target|each|all|every)( [a-z-]+){0,3} attacking creature").search(text) != null \
		or _regex("attack0", "(^|\\. |\\n|• )attacking creatures").search(text) != null
	var block := text.contains("if it's blocking") or text.contains("were blocked by") or text.contains("wall blocked") \
		or text.contains("creatures blocking target") \
		or _regex("block", "(target|each|all|every)( [a-z-]+){0,2} (blocking|blocked|unblocked) creature").search(text) != null \
		or _regex("block0", "(^|\\. |\\n|• )blocking creatures").search(text) != null
	# "Prevent all combat damage that would be dealt this turn", "… by
	# target creature this turn": nothing to prevent outside a combat.
	var combat := text.contains("combat damage that would be dealt") \
		or text.contains("would deal combat damage")
	var hidden := text.contains("library") or text.contains("random") \
		or text.contains("reveal") or text.contains("look at") or text.contains("flip") \
		or text.contains("search") or text.contains("subgame") \
		or _regex("ante", "\\bante\\b").search(text) != null \
		or text.contains("card name") or text.contains("draw") or text.contains("discard") \
		or text.contains("copy") or text.contains("fast effect") \
		or text.replace("mana value", "").contains("mana") \
		or _regex("add", "\\badd\\b").search(text) != null \
		or _regex("hand", "(?<!to its owner's )(?<!to their owner's )(?<!to their owners' )(?<!to their )(?<!to your )(?<!to owner's )hand").search(text) != null
	var over_set := _regex("set", "\\b(all|each|every)\\b").search(text) != null
	# "… equal to the damage dealt to you this turn", "… dealt to you so far
	# this turn by artifacts": a count that is nothing until damage lands.
	var tally := 0
	if text.contains("the damage dealt to you this turn") \
			or text.contains("the damage dealt to you so far this turn"):
		tally = 2 if _regex("tally", "this turn by (an )?artifacts?\\b").search(text) != null else 1
	return {"attack": attack, "block": block, "combat": combat, "hidden": hidden,
		"set": over_set, "choice": text.contains("choose one") or text.contains("choose two"),
		"trick": _read_trick(text), "tally": tally, "guard": _read_guard(text), "sole": false,
		"ward": _read_ward(text), "mend": 0, "mend_mode": 0, "command": false, "reflect": 0}


## Is a creature attacking right now?
static func attackers_declared(g: MtgGame) -> bool:
	for id in g.combat.attackers:
		var body := g.find_instance(id)
		if body != null and body.zone == Mtg.Zone.BATTLEFIELD:
			return true
	return false


## Is a creature blocking right now?
static func blockers_declared(g: MtgGame) -> bool:
	if g.awaiting_blockers or not attackers_declared(g):
		return false
	for id in g.combat.attackers:
		if not g.combat.blockers_of(id).is_empty():
			return true
	return false


# -------------------------------------------------------------- the rules --

## Why [param inst], a card in the pilot's hand, is not cast at this moment
## ("" when nothing here objects) — asked by [method AiPlayer._cast_gate]
## of every card, so it reads the card's shape (once per card name) and the
## combat's state and nothing else.
static func cast_refusal(g: MtgGame, pilot, inst: CardInstance) -> String:
	if not pilot.profile.forecasts_tactics:
		return ""
	var data: CardData = inst.data
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return ""
	var shape := shape_of(data)
	if int(shape["tally"]) != 0 and tally_of(g, pilot.pid, int(shape["tally"])) <= 0:
		return "no damage was dealt to it this turn"
	if shape["command"]:
		var unheard := _command_refusal(g, pilot)
		if unheard != "":
			return unheard
	# A guard or a switch nobody else reads is this module's to cast, at its
	# moment ([method respond]); a switch may be the main phase's when it
	# kills ([method sized_refusal] answers). The 1997 damage windows keep
	# their own rule.
	if int(shape["guard"]) != 0 and shape["sole"] and not pilot.has_meta(_OPEN) \
			and not g.awaiting_damage_prevention and not g.awaiting_regeneration \
			and not (int(shape["guard"]) == GUARD_SWITCH and g.active_player == pilot.pid
				and Mtg.is_main_step(g.current_step()) and g.stack.is_empty()):
		return "it is kept for its moment"
	# A trick nobody else reads is a held instant's: no combat, no cast. A
	# pilot that holds none casts it in its own main phase, like its pumps.
	if int(shape["trick"]) != 0 and pilot.profile.holds_instants \
			and inst.is_type(Mtg.CardType.INSTANT) \
			and not (g.awaiting_attackers or g.awaiting_blockers or attackers_declared(g)):
		return "no creature is attacking"
	if not (shape["attack"] or shape["block"] or shape["combat"]):
		return ""
	# A card with a real choice of modes may have one that needs no combat:
	# the forecast of the mode it picks answers for it.
	if shape["choice"]:
		return ""
	# The declaration itself counts as the combat: the planner prices a
	# trick in hand while it chooses its attackers and blockers.
	if g.awaiting_attackers or g.awaiting_blockers:
		return ""
	if shape["attack"] or shape["combat"]:
		return "" if attackers_declared(g) else "no creature is attacking"
	return "" if blockers_declared(g) else "no creature is blocking"


## The damage a spell of [code]tally[/code] shape [param kind] would count
## for [param pid] now: what the turn has dealt (by artifacts for kind 2),
## and what waits on that player in a 1997 damage prevention window.
static func tally_of(g: MtgGame, pid: int, kind: int) -> int:
	var me: MtgPlayer = g.players[pid]
	var total: int = me.artifact_damage_this_turn if kind == 2 else me.damage_taken_this_turn
	if g.rules.damage_prevention_window and g.awaiting_damage_prevention:
		for packet in g.damage_pending:
			if packet.target == null or not packet.target.is_player \
					or packet.target.player_id != pid:
				continue
			if kind == 2 and (packet.source == null
					or not packet.source.is_type(Mtg.CardType.ARTIFACT)):
				continue
			total += packet.remaining()
	return total


## Why the cast the main-phase ranking has just sized — [param sized] is
## [method AiPlayer._plan_spell_choice]'s row: mode, x, targets, value — is
## not made ("" when it may be): an X too small, a cast that changes
## nothing, a set not worth the card.
static func sized_refusal(g: MtgGame, pilot, inst: CardInstance, sized: Dictionary) -> String:
	if not pilot.profile.forecasts_tactics:
		return ""
	var data: CardData = inst.data
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return ""
	if float(sized.get("value", 0.0)) >= GAME:
		return ""   # it wins the game: never held
	var mode := int(sized.get("mode", 0))
	var x := int(sized.get("x", 0))
	var targets: Array = sized.get("targets", [])
	if int(shape_of(data)["guard"]) == GUARD_SWITCH and shape_of(data)["sole"]:
		return _switch_in_main(g, pilot, inst, sized)
	if shape_of(data)["command"]:
		return _command_in_main(g, pilot, sized)
	var intent: EffectIntent = pilot._mode_intent(data, mode)
	if data.cost.has_x and x < x_floor(g, pilot, inst, intent, mode, targets, x):
		return "its X is too small yet"
	if data.cost.has_x and life_not_needed(g, pilot, data, mode, targets, x):
		return "its life is not needed yet"
	if data.cost.has_x and not g.untap_caps.is_empty() and pilot.OWN_GOAL.x_refusal(g, pilot, inst, sized): return "the mana is kept for a better card"   # tolls: the stock under a land cap (own_goal.gd)
	if intent.adds_mana or intent.counters or intent.extra_turns > 0:
		return ""
	# A shield for this turn, with no spell on the stack and no attacker
	# declared: there is nothing to prevent.
	if g.stack.is_empty() and not attackers_declared(g) and is_shield(_mode_text(pilot, data, mode)):
		return "there is nothing to prevent"
	var shape := shape_of(data)
	if shape["hidden"]:
		# Its outcome is not ours to know: no forecast — but one that is
		# nothing on what everybody sees is no secret (issue #42).
		return "it would change nothing" if _surely_nothing(g, pilot, inst, sized) else ""
	# A shape another knob of the profile prices stays that knob's while it
	# is off (the blast, the mass pump): its null arm is the pilot as it was.
	var effects: Array = data.spell_effects
	if data.is_modal():
		effects = data.modes[clampi(mode, 0, data.modes.size() - 1)]["effects"]
	if (intent.blasts and not pilot.profile.prices_fallout) \
			or (not pilot.profile.uses_tactical_effects
				and EffectIntent.tactical_effect(effects) != null):
		return ""
	# The damage of this turn, counted: cast only when what it gives back
	# is more than what it takes (the creature of ours it lands on).
	if int(shape["tally"]) != 0:
		var back := forecast(g, pilot, inst, targets, x, mode)
		if not back.is_empty() and int(back["end"]) == 0 and float(back["swing"]) <= 0.0:
			return "it would take more than it gives"
		return ""
	# The damage window's own cards ("… equal to the damage dealt to you
	# this turn") keep the moment the pilot already gives them.
	for e in effects:
		if e.is_damage_prevention:
			return ""
	var seen := forecast(g, pilot, inst, targets, x, mode)
	if seen.is_empty() or int(seen["end"]) > 0:
		return ""
	if int(seen["end"]) < 0:
		return "it would lose the game"
	if not bool(seen["changed"]):
		return "it would change nothing"
	# A set of permanents, read by nobody else: what each side loses must
	# come to about a card.
	if shape["set"] and intent.sweeper == null \
			and (int(seen["theirs_lost"]) + int(seen["ours_lost"]) > 0
				or int(seen["life"][0]) < 0) \
			and float(seen["swing"]) < CARD_BAR:
		return "it is not worth the card"
	return ""


## WHATEVER THE ROLL AND WHATEVER THE HAND (GitHub issue #42, 2026-12-31:
## Call from the Grave on turn three, both graveyards empty). A spell of
## chance or of a hidden zone gets no forecast, since its outcome is not the
## pilot's to know — and so nobody noticed when there was nothing for it to
## do: a Storm Seeker at an empty hand, a Nature's Resurgence with no
## creature in a graveyard, a Stunted Growth, a Recall for no card. That much
## is public. True when the cast changes nothing on the board everybody sees:
##  * chance is rolled on OUR seeds ([constant ROLLS] of them, never the
##    game's own stream), and every roll has to come to nothing;
##  * where cards the pilot has not seen decide it — a hand across the
##    table that is not empty, the top of a library — nothing is concluded,
##    not even that it would do nothing;
##  * nor where someone "may" and the answer is not ours to give here;
##  * a look at a hand with no card in it, and a reshuffle and nothing else,
##    are nothing.
static func _surely_nothing(g: MtgGame, pilot, inst: CardInstance, sized: Dictionary) -> bool:
	var pid: int = pilot.pid
	var mode := int(sized.get("mode", 0))
	var text := plain(_mode_text(pilot, inst.data, mode))
	if _regex("opaque", "\\b(add|ante|subgame|cop(y|ies)|name|fast effect)\\b").search(text) != null:
		return false
	if _regex("unseen", "(?<!on )(?<!on the )\\b(top|bottom) ([a-z]+ )?(cards? )?of\\b").search(text) != null:
		return false
	var hands := text.contains("hand") or text.contains("discard") or text.contains("draws that many")
	if hands and not g.players[g.opponent_of(pid)].hand.is_empty():
		return false
	if _regex("may", "\\bmay\\b").search(text) != null \
			and not (text.contains("from your hand") or text.contains("from their hand")):
		return false
	if text.contains("from your hand") or text.contains("from their hand"):
		for card in g.players[pid].hand:
			if card != inst:
				return false
	var search := text.contains("search")
	var nested := g.undo_log != null
	var mark := g.make_mark()
	var nothing := true
	for i in (ROLLS if text.contains("random") or text.contains("flip") else 1):
		g.rng.state = hash([&"surely_nothing", i])
		var moved: Array = []
		var seen := forecast(g, pilot, inst, sized.get("targets", []), int(sized.get("x", 0)),
			mode, false, moved)
		if seen.is_empty() or int(seen["end"]) != 0 or float(seen["swing"]) != 0.0:
			nothing = false
		elif bool(seen["changed"]):
			nothing = not moved.is_empty()
			for what in moved:
				if String(what) == "mtg_game.gd._probe_reveals" and hands:
					continue   # a look at an empty hand
				if String(what).begins_with("mtg_player.gd.library") and not search:
					continue   # a reshuffle
				nothing = false
		if not nothing:
			break
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return nothing


## A switch in our own main phase: worth its card only at a creature across
## the table that dies of it (power 0 or less becomes its toughness) — the
## forecast says which, and [param sized] is aimed there; "kept" otherwise.
static func _switch_in_main(g: MtgGame, pilot, inst: CardInstance, sized: Dictionary) -> String:
	var pid: int = pilot.pid
	var spec: TargetSpec = inst.data.spell_effects[0].target_spec
	var best: TargetRef = null
	var best_gain := CARD_BAR
	var tried := 0
	for body in g.players[g.opponent_of(pid)].battlefield:
		if not body.is_creature() or body.cur_power > 0 or tried >= AIM_CAP:
			continue
		var ref := TargetRef.card(body)
		if not g.target_legal_at(spec, ref, inst, 0, []):
			continue
		tried += 1
		var seen := forecast(g, pilot, inst, [ref], 0, 0)
		if seen.is_empty() or int(seen["end"]) < 0:
			continue
		var gain: float = GAME if int(seen["end"]) > 0 else float(seen["swing"])
		if gain >= best_gain:
			best = ref
			best_gain = gain
	if best == null:
		return "it is kept for a combat"
	sized["targets"] = [best]
	return ""


## The printed line of the mode a cast was sized with: the mode's own
## label for a card with a real choice of modes, the card's text otherwise.
static func _mode_text(pilot, data: CardData, mode: int) -> String:
	if data.is_modal() and not pilot._payment_rows_only(data) \
			and mode >= 0 and mode < data.modes.size():
		return String(data.modes[mode].get("label", ""))
	return data.oracle_text


## Does [param text] open with a shield that lasts the turn — "Prevent the
## next 3 damage …", "The next time a source of your choice would deal
## damage to you this turn, …", "Prevent all damage that would be dealt to
## target creature this turn.", "Regenerate target creature."?
static func is_shield(text: String) -> bool:
	for sentence in plain(text).replace("\n", ". ").split(". "):
		var line := sentence.strip_edges()
		if line.is_empty() or line.begins_with("buyback") or line.contains("rather than pay"):
			continue   # how it is paid for, not what it does
		if line.begins_with("until end of turn, if damage would be dealt") \
				or line.begins_with("regenerate target"):
			return true
		return line.contains("this turn") \
			and (line.begins_with("prevent ") or line.begins_with("the next time "))
	return false


## The X below which a spell that only scales with its X is held: 0 for a
## spell sized to a permanent it names, a sweep, a draw or a burn (each has
## a rule of its own in the pilot); [constant X_FLOOR] for life gained, 2
## for anything else. Lifted when the life is needed now or the hand is so
## full the card would be discarded.
static func x_floor(g: MtgGame, pilot, inst: CardInstance, intent: EffectIntent, mode: int,
		targets: Array, x: int) -> int:
	if intent.sweeper != null or intent.draws_use_x or intent.damage_uses_x \
			or intent.blasts or intent.is_tap_utility():
		return 0
	for t in targets:
		if t is TargetRef and not t.is_player:
			return 0   # sized to the thing it names
	var data: CardData = inst.data
	var me: MtgPlayer = g.players[pilot.pid]
	if me.hand.size() > HAND_FULL:
		return 0
	var effects: Array = data.spell_effects
	if data.is_modal():
		effects = data.modes[clampi(mode, 0, data.modes.size() - 1)]["effects"]
	if int(pilot._own_life_gain(effects, targets, x)) >= 0:
		return 0 if pilot._in_danger(g) else X_FLOOR
	return 2


## Is this an X of nothing but the pilot's own life, at a life total that
## has no use for it — the starting life or above, the board across no
## danger, and the hand not so full the card would be discarded?
static func life_not_needed(g: MtgGame, pilot, data: CardData, mode: int, targets: Array,
		x: int) -> bool:
	var me: MtgPlayer = g.players[pilot.pid]
	if me.life < int(pilot.FULL_LIFE) or me.hand.size() > HAND_FULL:
		return false
	var effects: Array = data.spell_effects
	if data.is_modal():
		effects = data.modes[clampi(mode, 0, data.modes.size() - 1)]["effects"]
	return int(pilot._own_life_gain(effects, targets, x)) >= 0 and not pilot._in_danger(g)


## A combat spell cast in the combat it was held for, or "" — an arm of
## [method AiPlayer._respond_action]. Only an untargeted instant whose
## printed effect is over the attackers, the blockers or the combat damage,
## and that no other responder of the pilot's owns (a Fog, a counter, a
## pump): forecast at once, and through the declared combat when the blocks
## are known, and cast when the board it leaves is better by
## [constant CARD_BAR] or the game is saved.
##
## Two more arms for a pilot that holds instants: the trick nobody else
## reads ([method trick_of]), on the creature in the declared combat where
## it pays; and the damage of this turn, counted at an end step.
##
## A pilot that holds no instant ([method AiPlayer.act] asks for it) has
## the combat arms only, and for every spell whose printed effect needs
## the combat — it has no other responder to leave a pump or an aimed one to;
## and the "source of your choice" shield, whose one moment is damage coming
## at it, on the stack as well ([method _reflect_stack]).
static func respond(g: MtgGame, pilot) -> String:
	if not pilot.profile.forecasts_tactics or g.awaiting_attackers or g.awaiting_blockers:
		return ""
	if not g.stack.is_empty():
		if not pilot.profile.holds_instants:
			return _reflect_stack(g, pilot)   # the shield's one moment
		var answer := _heal_stack(g, pilot)
		if answer == "":
			answer = _respond_stack(g, pilot)
		if answer == "":
			answer = _ward_stack(g, pilot)
		if answer == "":
			answer = _mend_stack(g, pilot)
		if answer == "":
			answer = _reflect_stack(g, pilot)
		if answer == "":
			answer = _command_now(g, pilot)
		return answer if answer != "" else _switch_kill(g, pilot)
	var step := g.current_step()
	if step == Mtg.Step.UPKEEP:
		return _respond_command(g, pilot) if pilot.profile.holds_instants else ""
	if step == Mtg.Step.END:
		if not pilot.profile.holds_instants:
			return ""
		var counted := _respond_tally(g, pilot)
		return counted if counted != "" else _switch_kill(g, pilot)
	if step != Mtg.Step.DECLARE_ATTACKERS and step != Mtg.Step.DECLARE_BLOCKERS:
		return ""
	var cast := _heal_combat(g, pilot) if step == Mtg.Step.DECLARE_BLOCKERS else ""
	if cast == "":
		cast = _respond_unaimed(g, pilot, step)
	if cast == "" and step == Mtg.Step.DECLARE_BLOCKERS:
		cast = _respond_aimed(g, pilot)
		if cast == "":
			cast = _ward_combat(g, pilot)
		if cast == "":
			cast = _mend_combat(g, pilot)
		if cast == "":
			cast = _reflect_combat(g, pilot)
		if cast == "" and pilot.profile.holds_instants:
			cast = _command_now(g, pilot)
	return cast


static func _respond_unaimed(g: MtgGame, pilot, step: int) -> String:
	var pid: int = pilot.pid
	var hand: Array = g.players[pid].hand
	var solo: bool = not pilot.profile.holds_instants
	var candidates: Array[CardInstance] = []
	for inst in hand:
		var data: CardData = inst.data
		if data.is_permanent_type() or not inst.is_type(Mtg.CardType.INSTANT) \
				or data.is_modal() or data.cost.has_x:
			continue
		var shape := shape_of(data)
		if not (shape["attack"] or shape["block"] or shape["combat"]) or shape["hidden"]:
			continue
		var aimed := false
		for e in data.spell_effects:
			if e.target_spec != null:
				aimed = true
		if aimed or pilot._is_reactive(data):
			continue
		var intent: EffectIntent = EffectIntent.read(data.spell_effects, data.card_name)
		if intent.fogs or intent.counters:
			continue   # the reactive game's card
		if not solo and (intent.pumps
				or (pilot.profile.uses_tactical_effects
					and EffectIntent.tactical_effect(data.spell_effects) != null)):
			continue   # another responder's card
		if pilot._refused.has(str(inst.id)) or pilot._cast_gate(g, inst) != "":
			continue
		candidates.append(inst)
	if candidates.is_empty():
		return ""
	if not attackers_declared(g):
		return ""
	var sources: Array = pilot._spell_sources(g)
	var through := step == Mtg.Step.DECLARE_BLOCKERS
	var base := combat_baseline(g, pilot) if through else {"swing": 0.0, "end": 0}
	var best: CardInstance = null
	var best_gain := CARD_BAR
	for inst in candidates:
		var extra: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, extra,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, extra):
			continue
		var seen := forecast(g, pilot, inst, [], 0, 0, through)
		if seen.is_empty() or int(seen["end"]) < 0:
			continue
		var gain: float = float(seen["swing"]) - float(base["swing"])
		if int(seen["end"]) > int(base["end"]):
			gain = GAME   # the combat was lost, or is now won
		if gain >= best_gain:
			best = inst
			best_gain = gain
	if best == null:
		return ""
	return pilot._cast_response(g, best, [])


## The aimed spell in the declared combat, blocks known: the trick nobody
## else reads (a pilot that holds instants), or any one-target instant
## whose printed effect needs the combat (a pilot that holds none). Tried
## on each creature in the combat it may name — a gift on ours only — and
## cast on the one where the fight ends better by [constant CARD_BAR].
static func _respond_aimed(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var solo: bool = not pilot.profile.holds_instants
	var candidates: Array[CardInstance] = []
	for inst in g.players[pid].hand:
		var data: CardData = inst.data
		if data.is_permanent_type() or not inst.is_type(Mtg.CardType.INSTANT) \
				or data.is_modal() or data.cost.has_x or data.spell_effects.size() != 1:
			continue
		var shape := shape_of(data)
		if shape["hidden"]:
			continue
		if int(shape["guard"]) != 0:
			pass   # a guard or a switch: the declared combat is its moment
		elif int(shape["trick"]) == 0 or solo:
			# The pilot that holds no instant: a spell of the combat's, aimed
			# at one creature, and not the reactive game's.
			if not solo or not (shape["attack"] or shape["block"]):
				continue
			var e: EffectBase = data.spell_effects[0]
			if e.target_spec == null or e.target_spec.kind != TargetSpec.Kind.CREATURE \
					or e.target_count_is_x or e.is_damage_prevention or pilot._is_reactive(data):
				continue
		if pilot._refused.has(str(inst.id)) or not _gate_open(g, pilot, inst):
			continue
		candidates.append(inst)
	if candidates.is_empty() or not attackers_declared(g):
		return ""
	var bodies: Array[CardInstance] = []
	for id in g.combat.attackers:
		var attacker := g.find_instance(id)
		if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD:
			bodies.append(attacker)
		for blocker_id in g.combat.blockers_of(id):
			var blocker := g.find_instance(blocker_id)
			if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD \
					and not bodies.has(blocker):
				bodies.append(blocker)
	var sources: Array = pilot._spell_sources(g)
	var base := combat_baseline(g, pilot)
	var best: CardInstance = null
	var best_ref: TargetRef = null
	var best_gain := CARD_BAR
	var tried := 0
	for inst in candidates:
		var extra: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, extra,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, extra):
			continue
		var spec: TargetSpec = inst.data.spell_effects[0].target_spec
		var guard := int(shape_of(inst.data)["guard"])
		var gift: bool = int(shape_of(inst.data)["trick"]) == 1 \
			or guard == GUARD_SHIELD or guard == GUARD_INSURANCE
		for body in bodies:
			if gift and body.controller_id != pid:
				continue
			var ref := TargetRef.card(body)
			if tried >= AIM_CAP or not g.target_legal_at(spec, ref, inst, 0, []) \
					or pilot._aims_at_own_fragile(g, [ref]):
				continue
			tried += 1
			var seen := forecast(g, pilot, inst, [ref], 0, 0, true)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			if int(seen["end"]) > int(base["end"]):
				gain = GAME
			# A switch is for the fight it turns: a creature of theirs
			# more, or one of ours fewer, dies of it — never a point of life.
			elif guard == GUARD_SWITCH \
					and int(seen["theirs_lost"]) <= int(base["theirs_lost"]) \
					and int(seen["ours_lost"]) >= int(base["ours_lost"]):
				continue
			if gain >= best_gain:
				best = inst
				best_ref = ref
				best_gain = gain
	if best == null:
		return ""
	return pilot._cast_response(g, best, [best_ref])


## The pilot's own gate, asked for a card this module casts itself.
static func _gate_open(g: MtgGame, pilot, inst: CardInstance) -> bool:
	pilot.set_meta(_OPEN, true)
	var why: String = pilot._cast_gate(g, inst)
	pilot.remove_meta(_OPEN)
	return why == ""


## The guard in answer: a spell or ability of theirs on top of the stack
## names a creature of ours, and a shield, an insurance or a switch in hand
## is forecast on that creature — the stack resolved with it against the
## stack resolved without — and cast when we end about a card better.
static func _respond_stack(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var candidates: Array[CardInstance] = []
	for inst in g.players[pid].hand:
		if inst.is_type(Mtg.CardType.INSTANT) and guard_of(inst.data) != 0:
			candidates.append(inst)
	if candidates.is_empty():
		return ""
	var top: StackItem = g.stack.back()
	if top.controller == pid:
		return ""
	# What their spell does must be the table's to know: no forecast of a
	# draw, a reveal, a coin.
	if top.card != null and not top.card.data.oracle_text.is_empty() \
			and shape_of(top.card.data)["hidden"]:
		return ""
	var victims: Array[CardInstance] = []
	for t in top.targets:
		if t == null or t.is_player or t.is_damage or t.is_ability:
			continue
		var victim := g.find_instance(t.instance_id)
		if victim != null and victim.controller_id == pid and victim.is_creature() \
				and victim.zone == Mtg.Zone.BATTLEFIELD and not victims.has(victim) \
				and victims.size() < AIM_CAP:
			victims.append(victim)
	if victims.is_empty():
		return ""
	var sources: Array = pilot._spell_sources(g)
	var base := {}
	var best: CardInstance = null
	var best_ref: TargetRef = null
	var best_gain := CARD_BAR
	for inst in candidates:
		if pilot._refused.has(str(inst.id)) or not _gate_open(g, pilot, inst):
			continue
		var extra: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, extra,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, extra):
			continue
		if base.is_empty():
			base = forecast_stack(g, pilot, null, [])
			if base.is_empty() or int(base["end"]) != 0:
				return ""
		var spec: TargetSpec = inst.data.spell_effects[0].target_spec
		for victim in victims:
			var ref := TargetRef.card(victim)
			if not g.target_legal_at(spec, ref, inst, 0, []) \
					or pilot._aims_at_own_fragile(g, [ref]):
				continue
			var seen := forecast_stack(g, pilot, inst, [ref])
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			if gain >= best_gain:
				best = inst
				best_ref = ref
				best_gain = gain
	if best == null:
		return ""
	return pilot._cast_response(g, best, [best_ref])


# ---------------------------------------------------------------- the wards --

## The wards in the pilot's hand it may cast now ([method ward_of]); none
## under the 1997 damage windows, which are their moment there.
static func _wards(g: MtgGame, pilot) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	if g.rules.damage_prevention_window:
		return out
	for inst in g.players[pilot.pid].hand:
		if inst.is_type(Mtg.CardType.INSTANT) and ward_of(inst.data) != 0 \
				and not pilot._refused.has(str(inst.id)) and pilot._cast_gate(g, inst) == "":
			out.append(inst)
	return out


## The X a ward is cast with on [param body], which is about to take
## [param incoming] damage (0 for a ward with no X in its cost; -1 when it
## cannot be paid for): never more than will be prevented, and — unless the
## printed line pays for each point prevented ("For each 1 damage prevented
## this way, …") — no more than keeps the creature alive.
static func _ward_x(g: MtgGame, pilot, inst: CardInstance, body: CardInstance,
		incoming: int, sources: Array) -> int:
	var pid: int = pilot.pid
	var data: CardData = inst.data
	var extra: int = g.spell_surcharge(pid, data)
	var keys: Array = g.mana_usage_keys(data, inst)
	if not data.cost.has_x:
		if pilot._plan_taps_from(sources, data.cost, extra, keys).is_empty() \
				and not pilot._free_at(data.cost, extra):
			return -1
		return 0
	var x := incoming
	if not plain(data.oracle_text).contains("damage prevented this way"):
		x = mini(x, body.damage + incoming - body.cur_toughness + 1)
	# The X leaves what a toll on every cast asks (own_goal.gd).
	x = mini(x, int(pilot._max_affordable_x(g, data.cost,
		extra + int(pilot.OWN_GOAL.cast_mana_toll(g, pilot, inst)), sources, data.x_color, keys)))
	return x if x > 0 else -1


## The ward in answer: a spell or ability of theirs on top of the stack
## names a creature of ours, and a ward in hand is forecast on it — the
## stack resolved with it against the stack resolved without — and cast
## when we end about a card better (the creature lives; nothing at all
## against "can't be regenerated", an exile, a bounce, -X/-X: the forecast
## is the engine's own answer). The regeneration that takes the creature
## ([constant WARD_STEAL]) is also forecast on a creature of theirs that a
## spell or ability of OURS on top of the stack names.
static func _ward_stack(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var top: StackItem = g.stack.back()
	if top.targets.is_empty():
		return ""
	var candidates := _wards(g, pilot)
	if candidates.is_empty():
		return ""
	if top.card != null and not top.card.data.oracle_text.is_empty() \
			and shape_of(top.card.data)["hidden"]:
		return ""
	var own_top: bool = top.controller == pid
	var victims: Array[CardInstance] = []
	for t in top.targets:
		if t == null or t.is_player or t.is_damage or t.is_ability:
			continue
		var victim := g.find_instance(t.instance_id)
		if victim != null and (victim.controller_id == pid) != own_top and victim.is_creature() \
				and victim.zone == Mtg.Zone.BATTLEFIELD and not victims.has(victim) \
				and victims.size() < AIM_CAP:
			victims.append(victim)
	if victims.is_empty():
		return ""
	var sources: Array = pilot._spell_sources(g)
	var intent: EffectIntent = null
	var base := {}
	var best: CardInstance = null
	var best_ref: TargetRef = null
	var best_x := 0
	var best_gain := CARD_BAR
	for inst in candidates:
		var ward := ward_of(inst.data)
		if own_top and ward != WARD_STEAL:
			continue
		var spec: TargetSpec = inst.data.spell_effects[0].target_spec
		for victim in victims:
			var ref := TargetRef.card(victim)
			var incoming := 0
			if inst.data.cost.has_x:
				if intent == null:
					intent = EffectIntent.read(top.effects,
						top.card.data.card_name if top.card != null else "")
				incoming = intent.damage_from(top, ref)
			var x := _ward_x(g, pilot, inst, victim, incoming, sources)
			if x < 0 or not g.target_legal_at(spec, ref, inst, 0, []) \
					or (not own_top and pilot._aims_at_own_fragile(g, [ref])):
				continue
			if base.is_empty():
				base = forecast_stack(g, pilot, null, [])
				if base.is_empty() or int(base["end"]) != 0:
					return ""
			var seen := forecast_stack(g, pilot, inst, [ref], x)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			if gain >= best_gain:
				best = inst
				best_ref = ref
				best_x = x
				best_gain = gain
	if best == null:
		return ""
	return pilot._cast_response(g, best, [best_ref], 0, "", best_x)


## Our own spell or ability on top of the stack — asked by
## [method AiPlayer._respond_action], which otherwise always lets its own
## object resolve: the one answer to it is the regeneration that takes the
## creature of theirs it is about to kill ([constant WARD_STEAL]).
static func respond_own(g: MtgGame, pilot) -> String:
	if not pilot.profile.forecasts_tactics or not pilot.profile.holds_instants \
			or g.stack.is_empty() or g.stack.back().controller != pilot.pid:
		return ""
	return _ward_stack(g, pilot)


## The ward in the declared combat, blocks known: forecast on each creature
## of ours the combat kills — and the regeneration that takes the creature
## on each of theirs it kills — and cast where the fight ends about a card
## better.
static func _ward_combat(g: MtgGame, pilot) -> String:
	if not attackers_declared(g):
		return ""
	var pid: int = pilot.pid
	var candidates := _wards(g, pilot)
	if candidates.is_empty():
		return ""
	var future: Dictionary = g.forecast_damage(true)
	var dying: Array[CardInstance] = []
	for id in g.combat.attackers:
		for body_id in [id] + Array(g.combat.blockers_of(id)):
			var body := g.find_instance(body_id)
			if body != null and body.zone == Mtg.Zone.BATTLEFIELD and not dying.has(body) \
					and not future["alive"].has(body.id) and dying.size() < AIM_CAP:
				dying.append(body)
	if dying.is_empty():
		return ""
	var sources: Array = pilot._spell_sources(g)
	var base := _measure(g, pilot, _census(g, pilot), future)
	var best: CardInstance = null
	var best_ref: TargetRef = null
	var best_x := 0
	var best_gain := CARD_BAR
	for inst in candidates:
		var ward := ward_of(inst.data)
		var spec: TargetSpec = inst.data.spell_effects[0].target_spec
		for body in dying:
			var ours: bool = body.controller_id == pid
			if not ours and ward != WARD_STEAL:
				continue
			var ref := TargetRef.card(body)
			var x := _ward_x(g, pilot, inst, body, int(future["incoming"].get(body.id, 0)), sources)
			if x < 0 or not g.target_legal_at(spec, ref, inst, 0, []) \
					or (ours and pilot._aims_at_own_fragile(g, [ref])):
				continue
			var seen := forecast(g, pilot, inst, [ref], x, 0, true)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			if int(seen["end"]) > int(base["end"]):
				gain = GAME
			elif not ours:
				# The combat's forecast is put back before it is counted: a
				# creature of theirs that lives by our regeneration is ours.
				if int(seen["theirs_lost"]) >= int(base["theirs_lost"]):
					continue
				gain += 2.0 * _worth(body, pilot)
			if gain >= best_gain:
				best = inst
				best_ref = ref
				best_x = x
				best_gain = gain
	if best == null:
		return ""
	return pilot._cast_response(g, best, [best_ref], 0, "", best_x)


# ---------------------------------------------------------------- the mends --

## The mends in the pilot's hand it may cast now ([method mend_of]); none
## under the 1997 damage windows, which are their moment there.
static func _mends(g: MtgGame, pilot) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	if g.rules.damage_prevention_window:
		return out
	for inst in g.players[pilot.pid].hand:
		if inst.is_type(Mtg.CardType.INSTANT) and mend_of(inst.data) != 0 \
				and not pilot._refused.has(str(inst.id)) and pilot._cast_gate(g, inst) == "":
			out.append(inst)
	return out


## The mend in answer: a spell or ability of theirs on top of the stack
## would kill a creature of ours it names, or takes life of ours.
static func _mend_stack(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var top: StackItem = g.stack.back()
	if top.controller == pid:
		return ""
	var candidates := _mends(g, pilot)
	if candidates.is_empty():
		return ""
	if top.card != null and not top.card.data.oracle_text.is_empty() \
			and shape_of(top.card.data)["hidden"]:
		return ""
	var base := forecast_stack(g, pilot, null, [])
	if base.is_empty() or int(base["end"]) > 0:
		return ""
	var needs: Array = []
	_face_need(g, pilot, needs, g.players[pid].life + int(base["life"][0]))
	var intent: EffectIntent = null
	for t in top.targets:
		if t == null or t.is_player or t.is_damage or t.is_ability:
			continue
		var body := g.find_instance(t.instance_id)
		if body == null or body.controller_id != pid or not body.is_creature() \
				or body.zone != Mtg.Zone.BATTLEFIELD or needs.size() >= AIM_CAP:
			continue
		if intent == null:
			intent = EffectIntent.read(top.effects,
				top.card.data.card_name if top.card != null else "")
		_body_need(pilot, needs, body, intent.damage_from(top, TargetRef.card(body)))
	return _mend_best(g, pilot, candidates, needs, base, false)


## The mend in the declared combat, blocks known: on a creature of ours the
## combat kills, on the pilot when the combat takes life.
static func _mend_combat(g: MtgGame, pilot) -> String:
	if not attackers_declared(g):
		return ""
	var pid: int = pilot.pid
	var candidates := _mends(g, pilot)
	if candidates.is_empty():
		return ""
	var future: Dictionary = g.forecast_damage(true)
	var needs: Array = []
	_face_need(g, pilot, needs, int(future["life"][pid]))
	for id in g.combat.attackers:
		for body_id in [id] + Array(g.combat.blockers_of(id)):
			var body := g.find_instance(body_id)
			if body != null and body.zone == Mtg.Zone.BATTLEFIELD and body.controller_id == pid \
					and not future["alive"].has(body.id) and needs.size() < AIM_CAP:
				_body_need(pilot, needs, body, int(future["incoming"].get(body.id, 0)))
	if needs.is_empty():
		return ""
	return _mend_best(g, pilot, candidates, needs,
		_measure(g, pilot, _census(g, pilot), future), true)


## A row of what a mend is needed for: [ref, the damage to prevent so that
## it lives (0: it lives anyway), the damage coming, what it is worth].
static func _face_need(g: MtgGame, pilot, needs: Array, life_after: int) -> void:
	var life: int = g.players[pilot.pid].life
	var coming := life - life_after
	if coming <= 0:
		return
	var need := 1 - life_after if life_after <= 0 else 0
	needs.append([TargetRef.player(pilot.pid), need, coming, GAME if need > 0 else 0.0])


static func _body_need(pilot, needs: Array, body: CardInstance, coming: int) -> void:
	var need := body.damage + coming - body.cur_toughness + 1
	if coming <= 0 or need <= 0:
		return
	for row in needs:
		if not (row[0] as TargetRef).is_player and (row[0] as TargetRef).instance_id == body.id:
			return
	needs.append([TargetRef.card(body), need, coming, _worth(body, pilot)])


## [param needs] met by one of [param candidates], forecast — the stack
## resolved, or with [param through_combat] the declared combat dealt —
## against [param base], and cast where we end about a card better or the
## game is saved.
static func _mend_best(g: MtgGame, pilot, candidates: Array[CardInstance], needs: Array,
		base: Dictionary, through_combat: bool) -> String:
	if needs.is_empty():
		return ""
	var pid: int = pilot.pid
	var sources: Array = pilot._spell_sources(g)
	var best: CardInstance = null
	var best_targets: Array = []
	var best_x := 0
	var best_gain := CARD_BAR
	for inst in candidates:
		var data: CardData = inst.data
		var shape := shape_of(data)
		var mode := int(shape["mend_mode"])
		var effects: Array = data.modes[mode]["effects"] if data.is_modal() else data.spell_effects
		var aimed: EffectBase = null
		for e: EffectBase in effects:
			if e.target_spec != null:
				aimed = e
		if aimed == null:
			continue
		var lines: Array = []   # [targets, x]
		if int(shape["mend"]) == MEND_DIVIDED:
			if data.cost.has_x or _mend_x(g, pilot, inst, 0, sources) < 0:
				continue
			var spread := _spread(needs, aimed.divided_amount_at(g, inst, 0))
			if not spread.is_empty():
				lines.append([spread, 0])
		else:
			for row in needs:
				var x := 0
				if data.cost.has_x:
					# An X is paid for the life it saves, never for a point.
					if int(row[1]) <= 0:
						continue
					x = _mend_x(g, pilot, inst, int(row[1]), sources)
					if x < int(row[1]):
						continue
				elif _mend_x(g, pilot, inst, 0, sources) < 0:
					break
				elif int(row[1]) <= 0 and effects.size() < 2:
					continue   # a point of life is not worth the card alone
				lines.append([[row[0]], x])
		for line in lines:
			var targets: Array = line[0]
			var legal := true
			for ref: TargetRef in targets:
				legal = legal and g.target_legal_at(aimed.target_spec, ref, inst, int(line[1]), []) \
					and (ref.is_player or not pilot._aims_at_own_fragile(g, [ref]))
			if not legal:
				continue
			var seen := forecast(g, pilot, inst, targets, int(line[1]), mode, true) \
				if through_combat else forecast_stack(g, pilot, inst, targets, int(line[1]), mode)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			if int(seen["end"]) > int(base["end"]):
				gain = GAME
			if gain >= best_gain:
				best = inst
				best_targets = targets
				best_x = int(line[1])
				best_gain = gain
	if best == null:
		return ""
	return pilot._cast_response(g, best, best_targets, int(shape_of(best.data)["mend_mode"]),
		"", best_x)


## Can the mend be paid for — at [param x] when it has an X (the X it can
## be cast with, at most [param x], under a toll on the cast)? -1 for no.
static func _mend_x(g: MtgGame, pilot, inst: CardInstance, x: int, sources: Array) -> int:
	var pid: int = pilot.pid
	var data: CardData = inst.data
	var extra: int = g.spell_surcharge(pid, data)
	var keys: Array = g.mana_usage_keys(data, inst)
	if not data.cost.has_x:
		if pilot._plan_taps_from(sources, data.cost, extra, keys).is_empty() \
				and not pilot._free_at(data.cost, extra) and pilot._paying_mode(g, data, inst) < 0:
			return -1
		return 0
	var reach := int(pilot._max_affordable_x(g, data.cost,
		extra + int(pilot.OWN_GOAL.cast_mana_toll(g, pilot, inst)), sources, data.x_color, keys))
	return mini(x, reach) if reach > 0 else -1


## [param total] points of prevention divided over [param needs]: the
## pilot's own life first when that is what saves it, then the dearest
## creature the rest still saves; what is left over goes where the most is
## coming. Refs with their shares; [] when nothing would be saved.
static func _spread(needs: Array, total: int) -> Array:
	var rows := needs.duplicate()
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) > float(b[3]))
	var left := total
	var shares: Array = []   # [ref, share, coming]
	for row in rows:
		if int(row[1]) > 0 and int(row[1]) <= left:
			shares.append([row[0], int(row[1]), int(row[2])])
			left -= int(row[1])
	if shares.is_empty():
		return []
	if left > 0:
		var most := 0
		for i in shares.size():
			if int(shares[i][2]) - int(shares[i][1]) > int(shares[most][2]) - int(shares[most][1]):
				most = i
		shares[most][1] = int(shares[most][1]) + left
	var out: Array = []
	for share in shares:
		out.append((share[0] as TargetRef).with_amount(int(share[1])))
	return out


# ------------------------------------------------------- the reflections --

## Answers the forecast's "source of your choice" with [member source_id]
## when the question is [member card]'s, and as nobody would otherwise.
class _Namer extends DecisionAgent:
	var card := ""
	var source_id := -1

	func answer_card(game: MtgGame, p_pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		var asked := current_choice()
		if asked != null and asked.source == card:
			for candidate in candidates:
				if candidate.id == source_id:
					return candidate
		return super(game, p_pid, candidates, prompt)


static func _namer(inst: CardInstance, source: CardInstance) -> DecisionAgent:
	var agent := _Namer.new()
	agent.card = inst.data.card_name
	agent.source_id = source.id
	return agent


## The "source of your choice" shields in the pilot's hand it may cast now
## ([method reflect_of]). A shield the Mirage reading raises
## (mirage_tactics.gd `shield_response`, a pilot that holds instants) stays
## its; under the 1997 damage windows a prevention or a redirect is the
## window's — the mirror, which the window does not read, is cast here.
static func _reflectors(g: MtgGame, pilot) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	var solo: bool = not pilot.profile.holds_instants
	for inst in g.players[pilot.pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT):
			continue
		var kind := reflect_of(inst.data)
		if kind == 0 or (g.rules.damage_prevention_window and kind != REFLECT_MIRROR) \
				or (not solo and pilot.MIRAGE_TACTICS.is_shield_spell(inst.data)):
			continue
		if pilot._refused.has(str(inst.id)) or not _gate_open(g, pilot, inst):
			continue
		out.append(inst)
	return out


## One shield of ours at a time: one still on the stack has named nothing
## yet, and the forecast cannot tell which source it will.
static func _reflect_waiting(g: MtgGame, pid: int) -> bool:
	for item in g.stack:
		if item.controller == pid and item.card != null and item.kind == Mtg.StackKind.SPELL \
				and reflect_of(item.card.data) != 0:
			return true
	return false


## What a shield is aimed at: nothing, or the pilot itself ("… to any
## target"); null when it may not be.
static func _reflect_aim(g: MtgGame, pilot, inst: CardInstance) -> Variant:
	var spec: TargetSpec = inst.data.spell_effects[0].target_spec
	if spec == null:
		return []
	var me := TargetRef.player(pilot.pid)
	return [me] if g.target_legal_at(spec, me, inst, 0, []) else null


## A shield that guards the pilot alone ("… would deal damage to you this
## turn"): nothing to do while only our creatures are hurt.
static func _you_only(data: CardData) -> bool:
	return plain(data.oracle_text).contains("would deal damage to you this turn")


static func _payable(g: MtgGame, pilot, inst: CardInstance, sources: Array) -> bool:
	var extra: int = g.spell_surcharge(pilot.pid, inst.data)
	return not pilot._plan_taps_from(sources, inst.data.cost, extra,
		g.mana_usage_keys(inst.data, inst)).is_empty() or pilot._free_at(inst.data.cost, extra)


## The shield in answer to their spell or ability on the stack: each
## spell or ability of theirs there is a source it may name, and each is
## forecast — the stack resolved with the shield naming it against the
## stack resolved without — and the one the pilot ends about a card better
## for (or alive, or the winner) is named. A Bolt at our creature, a Giant
## Growth, a draw: nothing to answer, or nothing the table may know.
static func _reflect_stack(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	if not pilot.profile.forecasts_tactics or g.stack.back().controller == pid:
		return ""
	var candidates := _reflectors(g, pilot)
	if candidates.is_empty() or _reflect_waiting(g, pid):
		return ""
	var threats: Array[CardInstance] = []
	for i in range(g.stack.size() - 1, -1, -1):
		var item: StackItem = g.stack[i]
		if item.card != null and not item.card.data.oracle_text.is_empty() \
				and shape_of(item.card.data)["hidden"]:
			return ""   # its outcome is not the table's to know
		if item.controller != pid and item.card != null and not threats.has(item.card) \
				and threats.size() < AIM_CAP:
			threats.append(item.card)
	if threats.is_empty():
		return ""
	var sources: Array = pilot._spell_sources(g)
	var base := {}
	var best: CardInstance = null
	var best_aim: Array = []
	var best_source: CardInstance = null
	var best_gain := CARD_BAR
	for inst in candidates:
		var aim: Variant = _reflect_aim(g, pilot, inst)
		if aim == null or not _payable(g, pilot, inst, sources):
			continue
		if base.is_empty():
			base = forecast_stack(g, pilot, null, [])
			if base.is_empty() or int(base["end"]) > 0 \
					or (int(base["life"][0]) >= 0 and int(base["ours_lost"]) == 0):
				return ""   # we win anyway, or nothing of ours is hurt
		if int(base["life"][0]) >= 0 and _you_only(inst.data):
			continue
		for threat in threats:
			var seen := forecast_stack(g, pilot, inst, aim, 0, 0, _namer(inst, threat))
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			if int(seen["end"]) > int(base["end"]):
				gain = GAME   # the game saved, or won
			if gain >= best_gain:
				best = inst
				best_aim = aim
				best_source = threat
				best_gain = gain
	if best == null:
		return ""
	return _cast_reflect(g, pilot, best, best_aim, best_source)


## The shield in the declared combat, blocks known: each creature of theirs
## in the combat is a source it may name — the unblocked attacker, the
## trampler over a blocker, the blocker on our attacker — and each is
## forecast through the combat; the one where the combat ends about a card
## better (or the game saved, or won) is named. Nothing of ours hurt in the
## combat: nothing forecast.
static func _reflect_combat(g: MtgGame, pilot) -> String:
	if not attackers_declared(g):
		return ""
	var pid: int = pilot.pid
	var candidates := _reflectors(g, pilot)
	if candidates.is_empty() or _reflect_waiting(g, pid):
		return ""
	var threats: Array[CardInstance] = []
	for id in g.combat.attackers:
		for body_id in [id] + Array(g.combat.blockers_of(id)):
			var body := g.find_instance(body_id)
			if body != null and body.zone == Mtg.Zone.BATTLEFIELD and body.controller_id != pid \
					and body.cur_power > 0 and not threats.has(body):
				threats.append(body)
	if threats.is_empty():
		return ""
	threats.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.cur_power > b.cur_power if a.cur_power != b.cur_power else a.id < b.id)
	if threats.size() > AIM_CAP:
		threats.resize(AIM_CAP)
	var future: Dictionary = g.forecast_damage(true)
	var face: bool = int(future["life"][pid]) < g.players[pid].life
	var hurt := face
	for body in g.players[pid].battlefield:
		hurt = hurt or int(future["incoming"].get(body.id, 0)) > 0
	if not hurt:
		return ""
	var base := _measure(g, pilot, _census(g, pilot), future)
	var sources: Array = pilot._spell_sources(g)
	var best: CardInstance = null
	var best_aim: Array = []
	var best_source: CardInstance = null
	var best_gain := CARD_BAR
	for inst in candidates:
		var aim: Variant = _reflect_aim(g, pilot, inst)
		if aim == null or (not face and _you_only(inst.data)) \
				or not _payable(g, pilot, inst, sources):
			continue
		for threat in threats:
			var seen := forecast(g, pilot, inst, aim, 0, 0, true, [], _namer(inst, threat))
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			if int(seen["end"]) > int(base["end"]):
				gain = GAME
			if gain >= best_gain:
				best = inst
				best_aim = aim
				best_source = threat
				best_gain = gain
	if best == null:
		return ""
	return _cast_reflect(g, pilot, best, best_aim, best_source)


## Cast [param inst], remembering [param source] for its question.
static func _cast_reflect(g: MtgGame, pilot, inst: CardInstance, aim: Array,
		source: CardInstance) -> String:
	pilot.set_meta(_NAMED, {"card": inst.data.card_name, "source": source.id,
		"turn": g.turn_number})
	var done: String = pilot._cast_response(g, inst, aim, 0,
		"cast %s against %s" % [inst.data.card_name, source.data.card_name])
	if done == "":
		pilot.remove_meta(_NAMED)
	return done


## The source a shield of ours was cast against, when its own question
## ("Choose a source for …", "Select a card that has damaged you.") comes
## and that source is still among the choices — asked by [method
## AiPlayer.answer_card]; null otherwise, and the card's own ranking
## answers.
static func named_source(g: MtgGame, pilot, p_pid: int, candidates: Array[CardInstance],
		asked: PlayerChoice) -> CardInstance:
	if p_pid != pilot.pid or asked == null or not pilot.has_meta(_NAMED):
		return null
	var named: Dictionary = pilot.get_meta(_NAMED)
	if int(named.get("turn", -1)) != g.turn_number:
		pilot.remove_meta(_NAMED)
		return null
	if String(named.get("card", "")) != asked.source:
		return null
	pilot.remove_meta(_NAMED)
	for candidate in candidates:
		if candidate.id == int(named.get("source", -1)):
			return candidate
	return null


# --------------------------------------------------------------- the healers --

## A healer, by an activated ability's effects and printed line: one
## prevention of a number ("Prevent the next 2 damage that would be dealt
## to any target this turn"), no X, no division, no other effect that aims
## or shields — [constant HEAL_ANY] any target, [constant HEAL_CREATURE]
## target creature (a type word may narrow it), [constant HEAL_PLAYER]
## target player, [constant HEAL_YOU] "… to you", [constant HEAL_SELF] "…
## to this creature"; 0 none of them.
static func heal_of(ability: ActivatedAbility) -> int:
	if ability == null or ability.effects.is_empty() or ability.cost == null \
			or ability.cost.has_x:
		return 0
	var heal: PreventDamageEffect = null
	for e: EffectBase in ability.effects:
		if e is PreventDamageEffect:
			if heal != null:
				return 0
			heal = e
		elif e.target_spec != null or e.is_damage_prevention or e.is_regeneration:
			return 0
	if heal == null or heal.use_x or heal.is_divided() or heal.paid_rider \
			or heal.target_count_is_x or heal.amount <= 0 \
			or not plain(ability.text).contains("prevent"):
		return 0
	if heal.source_mode:
		return HEAL_SELF
	if heal.controller_mode:
		return HEAL_YOU
	if heal.target_spec == null:
		return 0
	match heal.target_spec.kind:
		TargetSpec.Kind.ANY:
			return HEAL_ANY
		TargetSpec.Kind.CREATURE:
			return HEAL_CREATURE
		TargetSpec.Kind.PLAYER:
			return HEAL_PLAYER
	return 0


## The healers of ours that may be used now: {src, index, kind, price} —
## the pilot's own gate on the ability ([method AiPlayer._ability_available],
## its riders priced), payable from our sources without tapping itself;
## none under the 1997 damage windows (their moment there) nor for a pilot
## that holds no instant.
static func _healers(g: MtgGame, pilot) -> Array:
	var out: Array = []
	if g.rules.damage_prevention_window or not pilot.profile.holds_instants:
		return out
	var sources: Array = []
	for src in g.players[pilot.pid].battlefield:
		for index in src.cur_activated_abilities.size():
			var ability: ActivatedAbility = src.cur_activated_abilities[index]
			var kind := heal_of(ability)
			if kind == 0 or not pilot._ability_available(g, src, index, true):
				continue
			if sources.is_empty():
				sources = pilot._mana_sources(g)
			var mana: int = pilot.MIRAGE_TACTICS.ability_mana(g, pilot, src, index, sources)
			if mana < 0:
				continue
			# What the forecast does not see: the mana, the bodies tapped.
			out.append({"src": src, "index": index, "kind": kind,
				"price": float(mana) * 0.5 + float(ability.tap_permanent_count) * 0.75})
	return out


## The targets [param healer] names to reach [param ref], [code]null[/code]
## when it cannot.
static func _heal_aim(g: MtgGame, pilot, healer: Dictionary, ref: TargetRef) -> Variant:
	var src: CardInstance = healer["src"]
	match int(healer["kind"]):
		HEAL_SELF:
			return [] if not ref.is_player and ref.instance_id == src.id else null
		HEAL_YOU:
			return [] if ref.is_player and ref.player_id == pilot.pid else null
	var ability: ActivatedAbility = src.cur_activated_abilities[int(healer["index"])]
	for e: EffectBase in ability.effects:
		if e is PreventDamageEffect and e.target_spec != null:
			if not e.target_spec.is_legal(g, ref, src):
				return null
			if not ref.is_player and pilot._aims_at_own_fragile(g, [ref]):
				return null
			return [ref]
	return null


## The healer in answer: damage of theirs on top of the stack kills a
## creature of ours — named by it, or dealt to each — or takes our life
## down to the panic line.
static func _heal_stack(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var top: StackItem = g.stack.back()
	if top.controller == pid or not g.can_forecast_damage_top():
		return ""
	var healers := _healers(g, pilot)
	if healers.is_empty():
		return ""
	if top.card != null and not top.card.data.oracle_text.is_empty() \
			and shape_of(top.card.data)["hidden"] and top.kind == Mtg.StackKind.SPELL:
		return ""
	var after: Dictionary = g.forecast_damage(false, true)
	var refs: Array = []
	if _below_panic(pilot, int(after["life"][pid])) \
			and int(after["life"][pid]) < g.players[pid].life:
		refs.append(TargetRef.player(pid))
	for body in g.players[pid].battlefield:
		if body.is_creature() and not after["alive"].has(body.id) and refs.size() < AIM_CAP:
			refs.append(TargetRef.card(body))
	if refs.is_empty():
		return ""
	var base := forecast_stack(g, pilot, null, [])
	if base.is_empty():
		return ""
	return _heal_best(g, pilot, healers, refs, base, false)


## The healer in the declared combat, blocks known: on a creature of ours
## the combat kills, on the pilot when the combat takes its life down to the
## panic line.
static func _heal_combat(g: MtgGame, pilot) -> String:
	if g.awaiting_blockers or not attackers_declared(g) or g.combat_damage_prevented:
		return ""
	var pid: int = pilot.pid
	var healers := _healers(g, pilot)
	if healers.is_empty():
		return ""
	var future: Dictionary = g.forecast_damage(true)
	var refs: Array = []
	if _below_panic(pilot, int(future["life"][pid])) \
			and int(future["life"][pid]) < g.players[pid].life:
		refs.append(TargetRef.player(pid))
	for id in g.combat.attackers:
		for body_id in [id] + Array(g.combat.blockers_of(id)):
			var body := g.find_instance(body_id)
			if body != null and body.zone == Mtg.Zone.BATTLEFIELD and body.controller_id == pid \
					and not future["alive"].has(body.id) and refs.size() < AIM_CAP:
				refs.append(TargetRef.card(body))
	if refs.is_empty():
		return ""
	return _heal_best(g, pilot, healers, refs,
		_measure(g, pilot, _census(g, pilot), future), true)


## Is [param life] at or below the pilot's panic line — the 1997 window's
## own line for damage to the face ([member AiProfile.chump_threshold],
## tilted by aggression), or dead?
static func _below_panic(pilot, life: int) -> bool:
	return life <= 0 or float(life) <= float(pilot.profile.chump_threshold) \
		* (1.5 - float(pilot.profile.aggression))


## [param refs] met by [param healers]: each healer alone on each ref it
## reaches, then — where none alone is enough — up to [constant HEAL_GANG]
## of them together on one ref, forecast against [param base] (the stack
## resolved, or with [param through_combat] the declared combat dealt), and
## the first of the best line activated where we end better by the pilot's
## bar for an ability at this moment, or the game is saved.
static func _heal_best(g: MtgGame, pilot, healers: Array, refs: Array, base: Dictionary,
		through_combat: bool) -> String:
	healers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["price"]) != float(b["price"]):
			return float(a["price"]) < float(b["price"])
		return (a["src"] as CardInstance).id < (b["src"] as CardInstance).id)
	var bar: float = float(pilot.ABILITY_BAR_UPKEEP)
	var best: Array = []   # [healer, targets]
	var best_gain := bar
	var tried := 0
	for ref: TargetRef in refs:
		var reach: Array = []   # [healer, targets]
		for healer in healers:
			var aim: Variant = _heal_aim(g, pilot, healer, ref)
			if aim == null:
				continue
			reach.append([healer, aim])
			# An ability with no {T} may be activated again on the same need.
			var ability: ActivatedAbility = (healer["src"] as CardInstance) \
				.cur_activated_abilities[int(healer["index"])]
			if not ability.tap_cost and ability.max_per_turn != 1:
				reach.append([healer, aim])
		var lines: Array = []
		for row in reach:
			lines.append([row])
		for size in range(2, mini(reach.size(), HEAL_GANG) + 1):
			lines.append(reach.slice(0, size))
		var saved := false
		for line: Array in lines:
			if tried >= AIM_CAP * 2 or (saved and line.size() > 1):
				break
			tried += 1
			var seen := forecast_heal(g, pilot, line, through_combat)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"])
			for row in line:
				gain -= float(row[0]["price"])
			if int(seen["end"]) > int(base["end"]):
				gain = GAME
			if gain >= bar:
				saved = true
			if gain >= best_gain and (best.is_empty() or gain > best_gain):
				best = line[0]
				best_gain = gain
	if best.is_empty():
		return ""
	var healer: Dictionary = best[0]
	if not _heal_reserve_ok(g, pilot, healer, best_gain):
		return ""
	return _activate_heal(g, pilot, healer, best[1])


## A held instant's mana ([method AiPlayer._held_reserve]) is not spent on a
## healer worth less than half again the instant, unless both can be paid.
static func _heal_reserve_ok(g: MtgGame, pilot, healer: Dictionary, gain: float) -> bool:
	if gain >= GAME:
		return true
	var src: CardInstance = healer["src"]
	var ability: ActivatedAbility = src.cur_activated_abilities[int(healer["index"])]
	if pilot._cost_is_free(ability.cost):
		return true
	var reserve: Dictionary = pilot._held_reserve(g)
	if reserve.is_empty() or gain >= float(reserve["value"]) * 1.5:
		return true
	var sources: Array = pilot._mana_sources(g)
	if ability.tap_cost:
		sources = sources.filter(func(row: Array) -> bool: return row[0] != src)
	return not pilot._plan_taps_from(sources, pilot._combined_cost(ability.cost, reserve["cost"]),
		g.ability_surcharge(pilot.pid, src)).is_empty()


## The healer used for real, the pilot's own payer: "" when the engine
## refuses it (and it is not offered again this step).
static func _activate_heal(g: MtgGame, pilot, healer: Dictionary, targets: Array) -> String:
	var pid: int = pilot.pid
	var src: CardInstance = healer["src"]
	var index := int(healer["index"])
	var ability: ActivatedAbility = src.cur_activated_abilities[index]
	if g.ability_announce_refusal(pid, src, index) != "":
		pilot._refused["%d:%d" % [src.id, index]] = true
		return ""
	var pay := g.ability_payment(pid, src, index, 0)
	if not pilot._plan_and_pay(g, pay.cost, int(pay.extra), pay.usage,
			pilot._spared_for(g, src, ability, targets)):
		return ""
	var err := g.activate_ability(pid, src, index, targets)
	if err != "":
		g.log_line("(AI activation of %s refused: %s)" % [src.data.card_name, err])
		pilot._refused["%d:%d" % [src.id, index]] = true
		return ""
	var label := "us"
	if not targets.is_empty() and not (targets[0] as TargetRef).is_player:
		label = g.find_instance((targets[0] as TargetRef).instance_id).data.card_name
	elif int(healer["kind"]) == HEAL_SELF:
		label = src.data.card_name
	return "activated %s: shields %s" % [src.data.card_name, label]


## What activating each healer of [param line] ([healer, targets] rows)
## would do right now — paid from mana lent for the forecast, the stack (our
## activations, and with [param through_combat] nothing under them) resolved
## under the search journal with nobody asked, the declared combat dealt
## after them with [param through_combat], everything put back:
## [method forecast]'s count, [code]{}[/code] when the engine refuses one or
## the stack does not settle.
static func forecast_heal(g: MtgGame, pilot, line: Array, through_combat: bool) -> Dictionary:
	var pid: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	g._rec(g, &"_forecasting")
	g._forecasting = true   # a masked creature stays face down (see [method forecast])
	g.agents = [DecisionAgent.new(), DecisionAgent.new()]   # nobody is asked
	var before := _census(g, pilot)
	for color in _COLORS:
		g.players[pid].mana_pool.add(color, 60)
	var depth := g.stack.size() if through_combat else 0
	var result := {}
	var made := true
	for row in line:
		var healer: Dictionary = row[0]
		if g.priority_player != pid or g.activate_ability(pid, healer["src"],
				int(healer["index"]), row[1]) != "":
			made = false
			break
	if made:
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and (g.game_over or g.stack.size() <= depth):
			var combat := {}
			if through_combat and not g.game_over:
				combat = g.forecast_damage(true)
			result = _measure(g, pilot, before, combat)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return result


# ------------------------------------------------------ the switch that kills --

## A switch cast for the kill outside our own main phase: at their end step
## (the mana would untap unused) or in answer to a spell or ability of
## theirs — at a creature across the table that dies of it, power nothing
## or no more than the damage already on it. By the forecast: the creature
## must be gone, and we about a card better.
static func _switch_kill(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var answering := not g.stack.is_empty()
	if answering and g.stack.back().controller == pid:
		return ""
	if not answering and g.active_player == pid:
		return ""
	var candidates: Array[CardInstance] = []
	for inst in g.players[pid].hand:
		if inst.is_type(Mtg.CardType.INSTANT) and guard_of(inst.data) == GUARD_SWITCH \
				and shape_of(inst.data)["sole"]:
			candidates.append(inst)
	if candidates.is_empty():
		return ""
	var marks: Array[CardInstance] = []
	for body in g.players[g.opponent_of(pid)].battlefield:
		if body.is_creature() and (body.cur_power <= 0 or body.damage >= body.cur_power) \
				and marks.size() < AIM_CAP:
			marks.append(body)
	if marks.is_empty():
		return ""
	var sources: Array = pilot._spell_sources(g)
	var base := {"swing": 0.0, "end": 0, "theirs_lost": 0}
	var best: CardInstance = null
	var best_ref: TargetRef = null
	var best_gain := CARD_BAR
	for inst in candidates:
		if pilot._refused.has(str(inst.id)) or not _gate_open(g, pilot, inst):
			continue
		var extra: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, extra,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, extra):
			continue
		if answering and not base.has("life"):
			base = forecast_stack(g, pilot, null, [])
			if base.is_empty() or int(base["end"]) != 0:
				return ""
		var spec: TargetSpec = inst.data.spell_effects[0].target_spec
		for body in marks:
			var ref := TargetRef.card(body)
			if not g.target_legal_at(spec, ref, inst, 0, []):
				continue
			var seen := forecast_stack(g, pilot, inst, [ref]) if answering \
				else forecast(g, pilot, inst, [ref], 0, 0)
			if seen.is_empty() or int(seen["end"]) < 0 \
					or int(seen["theirs_lost"]) <= int(base["theirs_lost"]):
				continue
			var gain: float = GAME if int(seen["end"]) > 0 \
				else float(seen["swing"]) - float(base["swing"])
			if gain >= best_gain:
				best = inst
				best_ref = ref
				best_gain = gain
	if best == null:
		return ""
	return pilot._cast_response(g, best, [best_ref])


# -------------------------------------------------------------- the command --

## Is [param data] the command — one effect that makes its target play a
## card the caster chooses ([WordOfCommandEffect])?
static func is_command(data: CardData) -> bool:
	if data.is_permanent_type() or data.oracle_text.is_empty():
		return false
	return bool(shape_of(data)["command"])


## Why the command is not cast at all now ("" when it may be), by what the
## table knows ([method COMMAND.worth]): a hand that is wholly known and
## holds nothing whose forced play would hurt its owner; a hand of unseen
## cards with no mana to play one.
static func _command_refusal(g: MtgGame, pilot) -> String:
	var seen: Dictionary = COMMAND.worth(g, pilot)
	if int(seen["known"]) + int(seen["unseen"]) <= 0:
		return ""   # an empty hand: the pilot's own rule
	if int(seen["unseen"]) == 0:
		return "" if float(seen["best"]) > COMMAND.PERMANENT \
			else "nothing in their hand would hurt them"
	if float(seen["best"]) >= CARD_BAR:
		return ""
	if int(seen["open"]) <= 0:
		return "they have no mana to play a card with"
	return ""


## The command in our own main phase: [param sized]'s value is what is
## known — the best forced play among their revealed cards, or for the
## unseen ones a card's price by how many they are and how much mana could
## pay for one. A pilot that holds instants keeps it for their upkeep while
## some of their lands are tapped (they untap, and the play then taps them
## before their own main phase), unless a known play is already worth it or
## the hand is full.
static func _command_in_main(g: MtgGame, pilot, sized: Dictionary) -> String:
	var seen: Dictionary = COMMAND.worth(g, pilot)
	var card := float(pilot.profile.w_hand)
	var sure := float(seen["best"])
	if sure < CARD_BAR and pilot.profile.holds_instants \
			and int(seen["open"]) < int(seen["lands"]) \
			and g.players[pilot.pid].hand.size() <= HAND_FULL:
		return "it waits for their upkeep"
	var reach := minf(1.0, float(seen["unseen"]) / 2.0) \
		* minf(1.0, 0.5 + float(seen["open"]) / 4.0)
	sized["value"] = float(sized.get("value", 0.0)) - card + maxf(sure, card * reach)
	return ""


## The command at their upkeep, the stack empty: their lands have untapped,
## and what the forced play taps is gone before their main phase.
static func _respond_command(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	if g.active_player == pid or not g.stack.is_empty():
		return ""
	var foe: int = g.opponent_of(pid)
	if g.players[foe].hand.is_empty():
		return ""
	var sources: Array = []
	for inst in g.players[pid].hand:
		if not inst.is_type(Mtg.CardType.INSTANT) or not is_command(inst.data):
			continue
		if pilot._refused.has(str(inst.id)) or pilot._cast_gate(g, inst) != "":
			continue
		var ref := TargetRef.player(foe)
		if not g.target_legal_at(inst.data.spell_effects[0].target_spec, ref, inst, 0, []):
			continue
		if sources.is_empty():
			sources = pilot._spell_sources(g)
		var extra: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, extra,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, extra):
			continue
		var cast: String = pilot._cast_response(g, inst, [ref])
		if cast != "":
			return cast
	return ""


## The command in answer: a spell or ability of theirs on top of the stack,
## or a declared combat with the blocks known. Only a card of their hand
## lying revealed is forecast, there and then against the quiet moment
## ([method COMMAND.moment]); cast when now is worth the card and about a
## card more than held, or ends the game.
static func _command_now(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var word: CardInstance = null
	for inst in g.players[pid].hand:
		if inst.is_type(Mtg.CardType.INSTANT) and is_command(inst.data) \
				and not pilot._refused.has(str(inst.id)):
			word = inst
			break
	if word == null:
		return ""
	var foe: int = g.opponent_of(pid)
	var them: MtgPlayer = g.players[foe]
	if them.hand.is_empty() or (not g.stack.is_empty() and g.stack.back().controller == pid):
		return ""
	# What their spell does must be the table's to know: no forecast of a
	# coin, a search, a reveal.
	if not g.stack.is_empty() and g.stack.back().card != null \
			and COMMAND._blind(g.stack.back().card.data):
		return ""
	var shown := them.hand_revealed
	for inst in them.hand:
		shown = shown or inst.revealed_in_hand
	if not shown:
		return ""   # a hidden hand is worth most at their upkeep
	var ref := TargetRef.player(foe)
	if not g.target_legal_at(word.data.spell_effects[0].target_spec, ref, word, 0, []):
		return ""
	var extra: int = g.spell_surcharge(pid, word.data)
	if pilot._plan_taps_from(pilot._spell_sources(g), word.data.cost, extra,
			g.mana_usage_keys(word.data, word)).is_empty() \
			and not pilot._free_at(word.data.cost, extra):
		return ""
	if pilot._cast_gate(g, word) != "":
		return ""
	var seen: Dictionary = COMMAND.moment(g, pilot)
	var now := float(seen["now"])
	if now < GAME and (now < CARD_BAR or now - float(seen["held"]) < CARD_BAR):
		return ""
	return pilot._cast_response(g, word, [ref])


## THE LAST ANSWER (campaign 2026-12-11, fplay P2;
## [member AiProfile.commands_last_answer]) — the last arm of
## [method AiPlayer._respond_action], after every other answer declined.
## A hidden hand is kept for their upkeep ([method _command_now]): with
## nothing shown, a forced play is worth a card by how many they hold and
## how much mana could pay for one ([method COMMAND.moment]), which is most
## when their lands have just untapped. But their spell on top of the stack,
## or the declared combat once the blocks are known, about to kill us — the
## table's own forecast — leaves no upkeep to wait for: the command goes
## into the hidden hand, looked at by the card's own rule as it resolves
## ([method COMMAND.pick] then forces the play that saves us, if they hold
## one). Only with a card in their hand and mana open on their side, both
## public; nothing of the hand is read to decide it.
static func command_last(g: MtgGame, pilot) -> String:
	if not pilot.profile.forecasts_tactics:
		return ""
	var pid: int = pilot.pid
	var word: CardInstance = null
	for inst in g.players[pid].hand:
		if inst.is_type(Mtg.CardType.INSTANT) and is_command(inst.data) \
				and not pilot._refused.has(str(inst.id)):
			word = inst
			break
	if word == null:
		return ""
	var foe: int = g.opponent_of(pid)
	var them: MtgPlayer = g.players[foe]
	if them.hand.is_empty() or (not g.stack.is_empty() and g.stack.back().controller == pid):
		return ""
	var open: int = them.mana_pool.total()
	for perm in them.battlefield:
		if not perm.tapped and not perm.phased_out and not perm.cur_mana_abilities.is_empty() \
				and not (perm.is_creature() and perm.summoning_sick):
			open += 1
	if open <= 0:
		return ""
	var ref := TargetRef.player(foe)
	if not g.target_legal_at(word.data.spell_effects[0].target_spec, ref, word, 0, []):
		return ""
	var extra: int = g.spell_surcharge(pid, word.data)
	if pilot._plan_taps_from(pilot._spell_sources(g), word.data.cost, extra,
			g.mana_usage_keys(word.data, word)).is_empty() \
			and not pilot._free_at(word.data.cost, extra):
		return ""
	if pilot._cast_gate(g, word) != "":
		return ""
	var after: Dictionary = {}
	if not g.stack.is_empty():
		after = forecast_stack(g, pilot, null, [])
	elif COMMAND._fight(g):
		after = combat_baseline(g, pilot)
	if after.is_empty() or int(after["end"]) >= 0:
		return ""
	return pilot._cast_response(g, word, [ref])


## The pilot's `answer_*` while an object of its own commands the other
## seat (command_reads.gd): [] / -1 / [] when the question is not the
## command's — which is every question of a game without such a card, told
## by one look at the resolving item.
static func command_card(g: MtgGame, pilot, p_pid: int, candidates: Array[CardInstance],
		prompt: String, asked: PlayerChoice) -> Array:
	if g._resolving_item == null or not g._resolving_item.cost_paid.has(PlayerCommand.KEY):
		return []
	return COMMAND.card(g, pilot, p_pid, candidates, prompt, asked)


static func command_option(g: MtgGame, pilot, p_pid: int, prompt: String,
		options: Array[String]) -> int:
	if g._resolving_item == null or not g._resolving_item.cost_paid.has(PlayerCommand.KEY):
		return -1
	return COMMAND.option(g, pilot, p_pid, prompt, options)


static func command_yes_no(g: MtgGame, pilot, p_pid: int, hint: bool) -> int:
	if g._resolving_item == null or not g._resolving_item.cost_paid.has(PlayerCommand.KEY):
		return -1
	return COMMAND.yes_no(g, pilot, p_pid, hint)


static func command_discard(g: MtgGame, pilot, p_pid: int, count: int) -> Array[CardInstance]:
	if g._resolving_item == null or not g._resolving_item.cost_paid.has(PlayerCommand.KEY):
		var none: Array[CardInstance] = []
		return none
	return COMMAND.discard(g, pilot, p_pid, count)


## The damage of this turn, counted at an end step — the last moment
## before the cleanup forgets it: a spell of that shape is forecast, on
## each creature of ours it may name when it names one, and cast when what
## it gives back is worth the card, or anything at all while the pilot is
## in danger or would discard it.
static func _respond_tally(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var me: MtgPlayer = g.players[pid]
	var best: CardInstance = null
	var best_targets: Array = []
	var best_gain := 0.0
	var sources: Array = []
	for inst in me.hand:
		var data: CardData = inst.data
		if data.is_permanent_type() or not inst.is_type(Mtg.CardType.INSTANT) \
				or data.oracle_text.is_empty() or data.is_modal() or data.cost.has_x \
				or data.spell_effects.size() != 1 or int(shape_of(data)["tally"]) == 0:
			continue
		if pilot._refused.has(str(inst.id)) or pilot._cast_gate(g, inst) != "":
			continue   # no damage this turn, among the rest
		if sources.is_empty():
			sources = pilot._spell_sources(g)
		var extra: int = g.spell_surcharge(pid, data)
		if pilot._plan_taps_from(sources, data.cost, extra,
				g.mana_usage_keys(data, inst)).is_empty() \
				and not pilot._free_at(data.cost, extra):
			continue
		var rows: Array = [[]]
		var spec: TargetSpec = data.spell_effects[0].target_spec
		if spec != null:
			rows = []
			for ref in g.legal_targets_at(spec, inst, 0):
				if rows.size() < AIM_CAP and not pilot._aims_at_own_fragile(g, [ref]):
					rows.append([ref])
		for row in rows:
			var seen := forecast(g, pilot, inst, row, 0, 0)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = GAME if int(seen["end"]) > 0 else float(seen["swing"])
			if gain > best_gain:
				best = inst
				best_targets = row
				best_gain = gain
	if best == null:
		return ""
	if best_gain < CARD_BAR and not pilot._in_danger(g) \
			and not (g.active_player == pid and me.hand.size() > HAND_FULL):
		return ""
	return pilot._cast_response(g, best, best_targets)



# ------------------------------------------------------------ the forecast --

## What casting [param inst] with [param targets], [param x] and
## [param mode] would do right now — the cast itself, paid from mana lent
## for the forecast, resolved under the search journal with the heuristic
## agents answering, and everything put back. [code]{}[/code] when the
## engine refuses the cast or it does not finish. Otherwise:
## [code]changed[/code] — did anything but the card and the mana move;
## [code]swing[/code] — what the table gained for the pilot, in the
## Evaluator's units: permanents each side lost (a bounced one at half) or
## gained, life at the pilot's own price, cards drawn and discarded;
## [code]end[/code] — +1 the cast wins the game, -1 it loses it;
## with [param through_combat], the declared combat is dealt after it and
## counted too.
static func forecast(g: MtgGame, pilot, inst: CardInstance, targets: Array, x: int,
		mode: int, through_combat := false, debug: Array = [],
		asked: DecisionAgent = null) -> Dictionary:
	var pid: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	# THE PUBLIC BOARD (the bug campaign of 2026-12-16, after hai-1): damage,
	# a tap or a regeneration turns an Illusionary Mask creature face up
	# first, and the forecast read the card under it — a masked Grizzly
	# Bears died of a Bolt, a masked Shivan Dragon lived. As in [method
	# MtgGame.forecast_damage] it stays the nameless 2/2 everyone sees; the
	# journal puts the flag back.
	g._rec(g, &"_forecasting")
	g._forecasting = true
	if asked != null:
		g.agents = [asked, asked]   # the source a shield names ([method _namer])
	else:
		g.agents = [DecisionAgent.new(), DecisionAgent.new()]   # nobody is asked
	var journal: UndoLog = g.undo_log
	var from := journal.size()
	var before := _census(g, pilot)
	if inst.zone == Mtg.Zone.HAND:
		before["hand"][inst.owner_id] -= 1   # the card itself is the price, not a loss
	for color in _COLORS:
		g.players[pid].mana_pool.add(color, 60)
	var depth := g.stack.size()
	var result := {}
	if g.cast_spell(pid, inst, targets, x, mode) == "":
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and (g.game_over or g.stack.size() <= depth):
			var changed := _journal_changed(g, journal, from, inst, debug)
			# The card itself, set aside with something on it (two scream
			# counters), is an effect still to come.
			if inst.zone != Mtg.Zone.GRAVEYARD and inst.zone != Mtg.Zone.HAND \
					and not inst.counters.is_empty():
				changed = true
			var combat := {}
			if through_combat and not g.game_over:
				combat = g.forecast_damage(true)
			result = _measure(g, pilot, before, combat)
			result["changed"] = changed or float(result["swing"]) != 0.0
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return result


## What the stack as it stands leaves once it has resolved — after casting
## [param inst] with [param targets] on top of it, or with no cast at all
## ([param inst] null): [method forecast]'s count, [code]{}[/code] when the
## cast is refused or the stack does not empty (a question nobody answers,
## a 1997 damage window).
static func forecast_stack(g: MtgGame, pilot, inst: CardInstance, targets: Array,
		x := 0, mode := 0, asked: DecisionAgent = null) -> Dictionary:
	var pid: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	g._rec(g, &"_forecasting")
	g._forecasting = true   # a masked creature stays face down (see [method forecast])
	if asked != null:
		g.agents = [asked, asked]   # the source a shield names ([method _namer])
	else:
		g.agents = [DecisionAgent.new(), DecisionAgent.new()]   # nobody is asked
	var before := _census(g, pilot)
	var result := {}
	var cast := true
	if inst != null:
		before["hand"][inst.owner_id] -= 1
		for color in _COLORS:
			g.players[pid].mana_pool.add(color, 60)
		cast = g.cast_spell(pid, inst, targets, x, mode) == ""
	if cast:
		var guard := 0
		var stuck := false
		while not g.stack.is_empty() and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and (g.game_over or g.stack.is_empty()):
			result = _measure(g, pilot, before, {})
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return result


## The declared combat as it stands, with no cast: the same count the
## forecast makes, for the difference a combat spell makes.
static func combat_baseline(g: MtgGame, pilot) -> Dictionary:
	return _measure(g, pilot, _census(g, pilot), g.forecast_damage(true))


## The public table before a forecast: each permanent's worth and side, the
## life totals, the hand sizes.
static func _census(g: MtgGame, pilot) -> Dictionary:
	var worth := {}
	var side := {}
	for body in g.all_battlefield():
		worth[body.id] = _worth(body, pilot) \
			+ LIFE_FLOORS.worth(g, body, pilot.profile)   # an Ali from Cairo (issue #44)
		side[body.id] = body.controller_id
	return {"worth": worth, "side": side,
		"life": [g.players[0].life, g.players[1].life],
		"hand": [g.players[0].hand.size(), g.players[1].hand.size()]}


static func _worth(body: CardInstance, pilot) -> float:
	if body.is_land():
		return 1.0
	return Evaluator.permanent_value(body, pilot.profile)


## The table after a forecast against [param before]. [param combat] is
## [method MtgGame.forecast_damage]'s answer when the declared combat is
## counted too.
static func _measure(g: MtgGame, pilot, before: Dictionary, combat: Dictionary) -> Dictionary:
	var pid: int = pilot.pid
	var foe: int = g.opponent_of(pid)
	var worth: Dictionary = before["worth"]
	var side: Dictionary = before["side"]
	var swing := 0.0
	var theirs_lost := 0
	var ours_lost := 0
	var here := {}
	var bounced := [0, 0]
	for body in g.all_battlefield():
		if not combat.is_empty() and not combat["alive"].has(body.id):
			continue   # the combat takes it
		here[body.id] = true
		if not worth.has(body.id):
			var made := _worth(body, pilot)
			swing += made if body.controller_id == pid else -made
		elif int(side[body.id]) != body.controller_id:
			# It changed sides: lost by one, gained by the other.
			swing += 2.0 * float(worth[body.id]) * (1.0 if body.controller_id == pid else -1.0)
	# A creature the combat brought back from a graveyard ("When that
	# creature dies this turn, return a creature card …"): made, for its
	# owner, at the size the combat's forecast saw.
	if not combat.is_empty():
		for id in combat["alive"]:
			if here.has(id):
				continue
			var back := g.find_instance(id)
			if back == null or back.zone != Mtg.Zone.GRAVEYARD:
				continue
			here[id] = true
			if worth.has(id):
				continue
			var size: Vector2i = combat["stats"].get(id, Vector2i.ZERO)
			var made := maxf(float(size.x + size.y), 0.5)
			swing += made if back.owner_id == pid else -made
	for id in worth:
		if here.has(id):
			continue
		var lost := float(worth[id])
		var body := g.find_instance(id)
		if body != null and body.zone == Mtg.Zone.HAND:
			lost *= 0.5   # a bounce is a turn, not the card
			bounced[body.owner_id] += 1
		if int(side[id]) == pid:
			swing -= lost
			ours_lost += 1
		else:
			swing += lost
			theirs_lost += 1
	var life: Array = [g.players[0].life, g.players[1].life] if combat.is_empty() \
		else combat["life"]
	var end := 0
	if int(life[pid]) <= 0 or (g.game_over and g.winner != pid):
		end = -1
	elif int(life[foe]) <= 0 or (g.game_over and g.winner == pid):
		end = 1
	var mine: int = int(life[pid]) - int(before["life"][pid])
	var their: int = int(life[foe]) - int(before["life"][foe])
	swing += float(mine) * float(pilot._life_price(mini(int(life[pid]), int(before["life"][pid]))))
	swing -= float(their) * Evaluator.W_LIFE * 0.5
	# Cards: the spell itself and what a bounce handed back are not a draw.
	var my_cards: int = g.players[pid].hand.size() - int(before["hand"][pid]) - int(bounced[pid])
	var their_cards: int = g.players[foe].hand.size() - int(before["hand"][foe]) - int(bounced[foe])
	swing += float(my_cards - their_cards) * float(pilot.profile.w_hand)
	return {"swing": swing, "end": end, "theirs_lost": theirs_lost, "ours_lost": ours_lost,
		"life": [mine, their]}


## Did the journal since [param from] record a change that is not the
## cast's own bookkeeping — the card leaving the hand for the graveyard,
## the mana, the priority passes?
static func _journal_changed(g: MtgGame, journal: UndoLog, from: int, inst: CardInstance,
		debug: Array) -> bool:
	var seen := {}
	var changed := false
	for i in range(from, journal.size()):
		var obj: Object = journal._obj[i]
		var prop: StringName = journal._prop[i]
		if obj == null or obj == inst or obj is ManaPool:
			continue
		var key := [obj.get_instance_id(), prop]
		if seen.has(key):
			continue
		seen[key] = true
		if (obj == g and prop in _GAME_NOISE) or prop in _OTHER_NOISE:
			continue
		if obj is StackItem:
			continue   # the spell's own item, made and resolved
		var was: Variant = journal._val[i]
		var now: Variant = obj.get(prop)
		if was is Array and now is Array:
			if _without(was, inst) == _without(now, inst):
				continue
		elif typeof(was) == typeof(now) and was == now:
			continue
		elif was == null and now == null:
			continue
		changed = true
		debug.append("%s.%s" % [obj.get_class() if obj.get_script() == null \
			else String(obj.get_script().resource_path).get_file(), prop])
	return changed


static func _without(list: Array, inst: CardInstance) -> Array:
	var out: Array = []
	for item in list:
		if not (item is Object and item == inst):
			out.append(item)
	return out
