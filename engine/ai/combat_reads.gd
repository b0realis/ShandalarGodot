extends RefCounted
## WHAT A COMBAT IS WORTH TO A BODY THAT WILL NOT BE HERE TOMORROW, AND WHAT
## A BLOCK STOPS OF A TRAMPLER (player report 2026-11-26: "casts Ball
## Lightning before combat but then doesn't attack with it if it would die
## in combat", "doesn't seem to understand how trample works and doesn't
## block with it in mind"). No card is named: every reading is a printed
## end-step line on the body, the engine's own public end-step doom list,
## and the bodies on the table.
##
##  * THE BODY GONE AT END OF TURN ANYWAY ("At the beginning of the end
##    step, sacrifice this creature." — Ball Lightning; a body an effect
##    condemned for the next end step — Sneak Attack's creature, a fourth
##    breath's Dragon Whelp): staying home saves nothing, so it attacks
##    whenever it has power ([method sent_regardless], asked by
##    [method AiPlayer._conscripted]), its death in combat is priced at
##    nothing on either side of the table ([method worthless_tomorrow]),
##    and it is no blocker on their turn ([method fleeting]).
##  * THE BODY BACK IN HAND AT END OF TURN ("At the beginning of the end
##    step, return this creature to its owner's hand." — Viashino
##    Sandstalker): the card is kept, so its death still costs it; but it
##    blocks nothing by staying home either, so it attacks unless a blocker
##    over there stops it cold ([method stopped_cold]).
##  * … AND NEITHER IS CAST FOR NOTHING ([method cast_refusal]): not after
##    combat, not without haste, not into a blocker that stops it cold.
##  * THE TRAMPLER'S SPILL WHEN THE SWING IS LETHAL ([method
##    hold_the_line]): a throwaway block stops only the blocker's toughness
##    of a trampler, so the block ladder's one cheapest chump is not the
##    block that keeps the pilot alive. When the planned blocks still let
##    lethal damage through, the spare bodies are added where they soak the
##    most, the plan is kept only if the pilot then lives, and a body whose
##    block then soaks nothing more is taken back out.
##
##  * THE LOSS ANOTHER CARD SCHEDULED ("Exile it at the beginning of the
##    next end step." — Shallow Grave's creature; "Exile them at the
##    beginning of the next cleanup step." — Waylay's Knights): read off
##    the engine's delayed end-step triggers and cleanup actions, by the
##    line each carries and the object it names ([method
##    scheduled_fleeting]). Such a body attacks as above and blocks for
##    nothing ([method throwaway_block]); the instant or sorcery that makes
##    it ([method made_fleeting]) is cast before our combat for a body that
##    can attack, or into their declared attack when the blocks it buys are
##    worth the card ([method ambush]), and at no other moment.
##  * THE GANG A TRAMPLER INVITES ([method through_gangs]): a lethal push
##    counted with one blocker per attacker is counted again with as many
##    as the defender can put before a trampler.
##  * THE ABILITY THAT MAKES SUCH A BODY ("{1}{R}{R}, {T}: Search your
##    library for a Dragon permanent card, put that card onto the
##    battlefield … Exile it at the beginning of the next end step.",
##    "Create a 3/1 … Graveborn creature token with haste. Sacrifice it at
##    the beginning of the next end step."): read off the ability's own
##    line ([method one_turn_line]) and then off the engine — the
##    activation is forecast under the search journal and the new body's
##    scheduled loss is read as above. It is activated in our first main
##    phase for a body that can attack and is not stopped cold ([method
##    one_turn_option], a line of [method AiPlayer._ability_option]), or
##    into their declared attack when the block it buys is worth its
##    costs ([method ambush]), and at no other moment. A spell another
##    reading owns the main-phase cast of (Corpse Dance) is given the cold
##    stop and the ambush too ([method made_for_a_turn]).
##
##  * THE PUMP THAT LASTS WHILE TAPPED (the owner's play note 2026-11-27,
##    "doesn't use Tawnos's Weaponry at all": "{2}, {T}: Target creature
##    gets +1/+1 for as long as this artifact remains tapped", "You may
##    choose not to untap …"): taken up at a quiet moment on the creature
##    that carries it best, kept for the blocks when blocks are to come
##    and then the trick that turns a fight ([method weapon_option]); and
##    the untap step's question answered ([method untap_answer]). The
##    trick reads every fight as the engine deals the damage — one on one,
##    an attacker blocked by several, a blocker of several — from two runs
##    of [method MtgGame.forecast_damage] ([method _fight_gain]).
##  * THE PUMP OF ALL CREATURES KEPT TAPPED ("{2}, {T}: All creatures get
##    +2/+2 for as long as this artifact remains tapped." — Thran
##    Weaponry): taken up when our side gains more than theirs, the trick
##    after the blocks when the combat with it goes our way, and the untap
##    question by the same comparison of the bodies that hold it ([method
##    _global_option], [method _global_trick], [method _global_untap]).
##  * THE DAMAGE OUR OWN CREATURE WANTS ("didn't ping its Fungusaur at
##    all"): a repeatable damage ability with no kill and no life in reach
##    is aimed at our creature that grows from damage it lives through
##    ([method ping_option]).
##  * THE BODY KEPT HOME UNDER A FLIP of our own permanents (Sands of
##    Time) pays two attacks and a block for one block ([method
##    _under_flip], a line of [method under_locks]).
##  * WHICH REGENERATION SHIELD a destruction of our creature uses, read
##    off the labels the engine gives the shields ([method shield_pick]).
##  * THE DAMAGE THAT COMES BACK to the pilot from its own creature
##    (Flesh Reaver, Jackal Pup): no attack and no block that kills the
##    pilot by it ([method reflect_attacks], [method reflect_blocks]).
##
## All of it behind [member AiProfile.forecasts_tactics], which every
## standard rung ships on: the gate off is the pilot as it was. A table
## with no such body and no trampler asks nothing here beyond one pass
## over a candidate's own triggers.

## What [method fleeting] answers.
const STAYS := 0
## Sacrificed, destroyed or exiled at the end step: the card is lost.
const LOST := 1
## Returned to its owner's hand at the end step: the card is kept.
const RETURNED := 2

const _SACRIFICE_LINE := "sacrifice this creature"
const _RETURN_LINE := "return this creature to its owner's hand"


## The printed end-step line of [param data] itself: [constant LOST],
## [constant RETURNED] or [constant STAYS]. An unconditional trigger only
## (Pestilence's "if there are no creatures" is another card).
static func printed_fleeting(data: CardData) -> int:
	if data.triggered_abilities.is_empty():
		return STAYS
	return _read_triggers(data.triggered_abilities, data.card_name)


## Is [param inst], on the battlefield, gone at this turn's end step
## whatever it does — by its own live end-step trigger, or by the engine's
## end-step doom list (an unconditional entry: Berserk's "if it attacked"
## and Nettling Imp's "if it did not" are decisions, not fates)?
static func fleeting(g: MtgGame, inst: CardInstance) -> int:
	if inst == null:
		return STAYS
	if g.is_doomed_at_end_step(inst) \
			and not g._end_step_doom_if_attacked.has(inst.id) \
			and not g._end_step_doom_unless_attacked.has(inst.id) \
			and (g._end_step_doom_sacrifice.has(inst.id) or not inst.cur_indestructible):
		return LOST
	var kind := STAYS
	if not inst.cur_triggered_abilities.is_empty():
		kind = _read_triggers(inst.cur_triggered_abilities, inst.data.card_name)
	if kind == STAYS:
		kind = scheduled_fleeting(g, inst)   # the loss another card's effect scheduled
	return kind


static func _read_triggers(triggers: Array, card_name: String) -> int:
	for trigger in triggers:
		if trigger.event_type != Mtg.EventType.END_STEP_START or trigger.condition.is_valid():
			continue
		var lower: String = String(trigger.text).to_lower()
		if lower.contains(_SACRIFICE_LINE) or lower.contains("sacrifice " + card_name.to_lower()):
			return LOST
		if lower.contains(_RETURN_LINE):
			return RETURNED
	return STAYS


## Is the card of [param inst] lost at the end step whatever happens — so
## that its death in combat costs its controller nothing and killing it
## gains the other side nothing?
static func worthless_tomorrow(g: MtgGame, inst: CardInstance) -> bool:
	return fleeting(g, inst) == LOST


## Does the pilot send [param inst] whatever the exchange analysis said?
## A body lost at the end step always (it has power, and attacking is
## free); one returned to hand unless a blocker stops it cold.
static func sent_regardless(g: MtgGame, pilot, inst: CardInstance) -> bool:
	if inst == null or not inst.is_creature():
		return false
	if home_toll_is_lethal(g, pilot, inst):
		return true   # staying home is the loss (campaign 1202, Erg Raiders)
	if inst.cur_power <= 0:
		return false
	var kind := fleeting(g, inst)
	if kind == STAYS:
		return false
	if not inst.cur_attack_costs.is_empty() or inst.cur_attack_land_sacrifices > 0:
		return false   # an attack that costs something is priced as any other
	if kind == LOST:
		return true
	return not stopped_cold(g, pilot, inst)


## Does an untapped creature across the table block [param inst] and live
## through it — so the attack lands nothing and kills nothing? The engine's
## own block legality and the pilot's own kill test.
static func stopped_cold(g: MtgGame, pilot, inst: CardInstance) -> bool:
	var defender := g.opponent_of(inst.controller_id)
	for blocker in g.players[defender].battlefield:
		if not blocker.is_creature() or blocker.tapped or blocker.phased_out:
			continue
		if CombatState.block_illegality(g, blocker, inst, defender, true, inst.controller_id) != "":
			continue
		if not pilot._dies_to(g, blocker, inst):
			return true
	return false


## Why [param inst], a card in the pilot's hand, is not cast in this
## position ("" when nothing here objects) — one of [method
## AiPlayer._cast_gate]'s questions. Only a creature whose whole point is
## this turn's attack is judged: one with an arrival trigger or an ability
## to activate has other reasons to be cast.
static func cast_refusal(g: MtgGame, pilot, inst: CardInstance) -> String:
	if not pilot.profile.forecasts_tactics:
		return ""
	var data: CardData = inst.data
	if not data.is_permanent_type():
		return _maker_refusal(g, pilot, inst)   # the spell that makes such a body
	if not data.is_creature() or printed_fleeting(data) == STAYS:
		return ""
	if g.active_player != pilot.pid or not data.activated_abilities.is_empty():
		return ""
	for trigger in data.triggered_abilities:
		if trigger.event_type != Mtg.EventType.END_STEP_START:
			return ""
	if g.current_step() != Mtg.Step.MAIN1 or g.no_attacks_this_turn:
		return "it would be gone before it could attack"
	if not data.keywords.has(Mtg.Keyword.HASTE):
		return "it has no haste to attack with"
	return _met_cold(g, g.opponent_of(pilot.pid), data, data.power, data.toughness)


## Why [param body], a card not yet on the battlefield attacking as a
## [param power]/[param toughness], lands nothing and kills nothing against
## [param defender]'s untapped creatures ("" when none stops it cold).
static func _met_cold(g: MtgGame, defender: int, body: CardData, power: int,
		toughness: int) -> String:
	var flies := body.keywords.has(Mtg.Keyword.FLYING)
	var first := body.keywords.has(Mtg.Keyword.FIRST_STRIKE)
	for blocker in g.players[defender].battlefield:
		if not blocker.is_creature() or blocker.tapped or blocker.phased_out:
			continue
		if flies and not blocker.has_keyword(Mtg.Keyword.FLYING) \
				and not blocker.has_keyword(Mtg.Keyword.REACH):
			continue
		# It is struck down before it deals anything...
		if not first and blocker.has_keyword(Mtg.Keyword.FIRST_STRIKE) \
				and blocker.cur_power >= toughness:
			return "a first striker would stop it cold"
		# ...or the blocker lives through all of it (so nothing tramples over).
		if blocker.cur_toughness - blocker.damage > power:
			return "a blocker would stop it cold"
	return ""


# ------------------------------------------------------ the trampler's spill --

## What [param plan] (blocker id -> attacker id) lets through to the
## pilot: an unblocked attacker's power, and a blocked trampler's power
## less what its blockers soak ([method AiPlayer._absorbed_by], the
## reading the panic line uses).
static func damage_through(g: MtgGame, pilot, attackers: Array[CardInstance],
		plan: Dictionary, shares: Dictionary = {}) -> int:
	var total := 0
	for attacker in attackers:
		var band: Array[CardInstance] = []
		for blocker_id in plan:
			if int(plan[blocker_id]) != attacker.id:
				continue
			var body := g.find_instance(int(blocker_id))
			if body != null:
				band.append(body)
		var power := maxi(attacker.cur_power, 0)
		if band.is_empty() or attacker.cur_damage_as_unblocked_forced:
			total += power
		elif attacker.has_keyword(Mtg.Keyword.TRAMPLE):
			var soaked := 0
			for body in band:
				soaked += pilot._absorbed_by(g, body, attacker, shares, band)
			total += maxi(power + pilot._rampage_bonus(attacker, band.size(), g) - soaked, 0)
	return total


## [param plan], the block ladder's answer, REPAIRED when a trampler makes
## it a losing one: the planned blocks still let lethal damage through, and
## spare bodies stacked where they soak the most stop enough of it. The
## blockers it adds are appended to [param used]. Unchanged when no
## attacker tramples, when the plan already keeps the pilot alive, and when
## nothing does.
static func hold_the_line(g: MtgGame, pilot, attackers: Array[CardInstance],
		free: Array[CardInstance], plan: Dictionary, used: Array[int],
		shares: Dictionary = {}) -> Dictionary:
	if not pilot.profile.forecasts_tactics:
		return plan
	var tramples := false
	for attacker in attackers:
		if attacker.has_keyword(Mtg.Keyword.TRAMPLE):
			tramples = true
			break
	if not tramples:
		return plan
	var life: int = g.players[pilot.pid].life
	var through := damage_through(g, pilot, attackers, plan, shares)
	if through < life:
		return plan
	var out := plan.duplicate()
	var spare: Array[CardInstance] = []
	for body in free:
		if not out.has(body.id) and not used.has(body.id):
			spare.append(body)
	while through >= life and not spare.is_empty():
		if g.max_blockers > 0 and out.size() >= g.max_blockers:
			break
		var best_body: CardInstance = null
		var best_attacker: CardInstance = null
		var best_left := through
		for body in spare:
			for attacker in attackers:
				if CombatState.block_illegality(g, body, attacker, pilot.pid) != "":
					continue
				var cap: int = pilot._blocker_cap(g, attacker)
				if cap > 0 and _band_size(out, attacker) >= cap:
					continue
				out[body.id] = attacker.id
				var left := damage_through(g, pilot, attackers, out, shares)
				out.erase(body.id)
				if left < best_left or (left == best_left and left < through and best_body != null
						and Evaluator.permanent_value(body, pilot.profile)
							< Evaluator.permanent_value(best_body, pilot.profile)):
					best_left = left
					best_body = body
					best_attacker = attacker
		if best_body == null:
			break
		out[best_body.id] = best_attacker.id
		spare.erase(best_body)
		through = best_left
	if through >= life:
		return plan   # no block keeps us alive: the ladder's answer stands
	# A body whose block soaks nothing more (a 1/1 beside the wall that
	# holds all of it) is thrown away for nothing: taken back out, unless
	# its gang kills the trampler.
	for attacker in attackers:
		if not attacker.has_keyword(Mtg.Keyword.TRAMPLE):
			continue
		var band: Array[CardInstance] = []
		for blocker_id in out:
			if int(out[blocker_id]) == attacker.id:
				var body := g.find_instance(int(blocker_id))
				if body != null:
					band.append(body)
		if band.size() < 2 or attacker.cur_min_blockers > 1 \
				or pilot._band_kills(g, attacker, band):
			continue
		band.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
			return a.cur_toughness - a.damage < b.cur_toughness - b.damage)
		var left_in := band.size()
		for body in band:
			if left_in < 2:
				break
			out.erase(body.id)
			if damage_through(g, pilot, attackers, out, shares) == through \
					and pilot._dies_to(g, body, attacker):
				left_in -= 1
			else:
				out[body.id] = attacker.id
	for blocker_id in out:
		if not plan.has(blocker_id) and not used.has(int(blocker_id)):
			used.append(int(blocker_id))
	for blocker_id in plan:
		if not out.has(blocker_id):
			used.erase(int(blocker_id))
	return out


static func _band_size(plan: Dictionary, attacker: CardInstance) -> int:
	var n := 0
	for blocker_id in plan:
		if int(plan[blocker_id]) == attacker.id:
			n += 1
	return n


# ------------------------------------------- the loss an effect scheduled --

## The fate an EFFECT scheduled for [param inst] at this turn's end: a
## delayed end-step trigger or a cleanup action the engine holds, whose own
## line says what it does ("Exile the creature … returned.", "Sacrifice the
## Spirit token.", "Return the guided creature to its owner's hand.") and
## which names this object — in its memory, or in the id and battlefield
## stamp bound to its callable. A line with a condition ("if …", "unless
## …") or a flip is a decision, not a fate.
static func scheduled_fleeting(g: MtgGame, inst: CardInstance) -> int:
	if g.delayed_triggers.is_empty() and g._cleanup_actions.is_empty():
		return STAYS
	for entry in g.delayed_triggers:
		var trigger: TriggeredAbility = entry["trigger"]
		if trigger.event_type != Mtg.EventType.END_STEP_START or trigger.condition.is_valid():
			continue
		var kind := _fate_of_line(String(entry.get("desc", trigger.text)))
		if kind == STAYS:
			continue
		var memory: Variant = entry.get("memory")
		if memory is Dictionary and memory.has("stamp") and memory["stamp"] is int \
				and int(memory["stamp"]) == inst.layer_timestamp:
			for key in memory:   # the id beside the stamp, whatever it is called
				if key != "stamp" and memory[key] is int and int(memory[key]) == inst.id:
					return kind
		if _binds(trigger.on_resolve.get_bound_arguments(), inst):
			return kind
	for row in g._cleanup_actions:
		var kind := _fate_of_line(String(row.get("desc", "")))
		if kind == STAYS:
			continue
		var action: Callable = row["action"]
		if _binds(action.get_bound_arguments(), inst):
			return kind
	return STAYS


## What a scheduled effect's own line does to the object it names.
static func _fate_of_line(text: String) -> int:
	var line := text.to_lower()
	if line.contains(" if ") or line.contains("unless") or line.contains("flip"):
		return STAYS
	if line.begins_with("exile ") or line.begins_with("sacrifice ") or line.begins_with("destroy "):
		return LOST
	if line.begins_with("return ") and line.contains("owner's hand"):
		return RETURNED
	return STAYS


## Do a callable's bound arguments name [param inst] as the object it is
## now — its id followed by its battlefield stamp, or a row of the two?
static func _binds(args: Array, inst: CardInstance) -> bool:
	for i in args.size():
		var arg: Variant = args[i]
		if arg is Array:
			if _binds(arg, inst):
				return true
		elif arg is int and int(arg) == inst.id and i + 1 < args.size() \
				and args[i + 1] is int and int(args[i + 1]) == inst.layer_timestamp:
			return true
	return false


# ------------------------------------------- the spell that makes such a body --

static var _makers: Dictionary = {}
static var _makers_lock := Mutex.new()
static var _maker_rx: RegEx = null
## The token line the Mirage reading already casts as an ambush
## (mirage_tactics.gd `DOOMED_TOKEN`).
const _WALL_LINE := "sacrifice it at the beginning of the next end step"

## What an instant or a sorcery makes that is gone at the end of the turn
## it is cast in, read off its printed text ("Create three 2/2 white Knight
## creature tokens. Exile them at the beginning of the next cleanup step.",
## "Return the top creature card of your graveyard to the battlefield. …
## Exile it at the beginning of the next end step."): [code]{}[/code] for
## any other card, else [code]token[/code] (the token's [CardData]) and
## [code]count[/code], or [code]returns[/code]; and [code]haste[/code].
## Not a spell that is aimed (its target is its point), nor one another
## reading of the pilot's owns (an effect with a role, the doomed Wall
## mirage_tactics.gd casts).
static func made_fleeting(data: CardData) -> Dictionary:
	_makers_lock.lock()
	var made: Variant = _makers.get(data.card_name)
	if made == null:
		made = _read_maker(data)
		_makers[data.card_name] = made
	_makers_lock.unlock()
	return made


static func _maker_line() -> RegEx:
	if _maker_rx == null:
		_maker_rx = RegEx.create_from_string(
			"(exile|sacrifice|destroy) (it|them|the tokens?|those tokens|that creature|those creatures) at the beginning of the next (end|cleanup) step")
	return _maker_rx


static func _read_maker(data: CardData) -> Dictionary:
	if data.is_permanent_type() or data.is_modal() or data.oracle_text.is_empty():
		return {}
	var text := data.oracle_text.to_lower()
	if _maker_line().search(text) == null:
		return {}
	var token: CardData = null
	var count := 0
	for e in data.spell_effects:
		if e.target_spec != null or e.ai_role != &"":
			return {}
		if e is CreateTokenEffect and token == null:
			token = e.token
			count = e.count
	if token != null:
		if text.contains(_WALL_LINE) or not token.is_creature():
			return {}   # the doomed Wall is cast by the Mirage reading
		return {"token": token, "count": count,
			"haste": token.keywords.has(Mtg.Keyword.HASTE) or text.contains("haste")}
	if text.contains("return the top creature card of your graveyard to the battlefield"):
		return {"returns": true, "haste": text.contains("haste")}
	return {}


## [method made_fleeting], and also the spell of the same printed line
## whose main-phase cast ANOTHER reading owns (an effect with a role, a
## buyback row beside the printed one — Corpse Dance): that reading still
## says what the cast is worth before our combat; this one adds the moment
## it left out (their declared attack, [method ambush]) and the blocker
## that stops the body cold. Such a row carries [code]owned[/code].
static func made_for_a_turn(data: CardData) -> Dictionary:
	var made := made_fleeting(data)
	if not made.is_empty() or data.is_permanent_type() or data.oracle_text.is_empty():
		return made
	_makers_lock.lock()
	var owned: Variant = _owned_makers.get(data.card_name)
	if owned == null:
		owned = {}
		var text := data.oracle_text.to_lower()
		var aimed := false
		for e in data.spell_effects:
			if e.target_spec != null:
				aimed = true
		if not aimed and _maker_line().search(text) != null \
				and (not data.is_modal() or AiPlayer._payment_rows_only(data)) \
				and text.contains("return the top creature card of your graveyard to the battlefield"):
			owned = {"returns": true, "haste": text.contains("haste"), "owned": true}
		_owned_makers[data.card_name] = owned
	_makers_lock.unlock()
	return owned


static var _owned_makers: Dictionary = {}


## The body [param made] would put on [param pid]'s side now, as printed:
## the token, or the top creature card of that graveyard (null when there
## is none).
static func made_body(g: MtgGame, pid: int, made: Dictionary) -> CardData:
	if made.has("token"):
		return made["token"]
	var grave: Array = g.players[pid].graveyard
	for i in range(grave.size() - 1, -1, -1):
		if grave[i].data.is_creature():
			return grave[i].data
	return null


## Why a spell that makes a body gone at end of turn is not cast now: on
## our turn its moment is before our combat, with haste, for a body that
## can attack; on theirs it is their declared attack, before our blocks
## ([method ambush] asks what the blocks are worth).
static func _maker_refusal(g: MtgGame, pilot, inst: CardInstance) -> String:
	var made := made_for_a_turn(inst.data)
	if made.is_empty():
		return ""
	var body := made_body(g, pilot.pid, made)
	if body == null:
		return "it would make nothing"
	if g.active_player == pilot.pid:
		if g.current_step() != Mtg.Step.MAIN1 or g.no_attacks_this_turn:
			return "its creature would be gone before it could attack"
		if not bool(made["haste"]) and not body.keywords.has(Mtg.Keyword.HASTE):
			return "its creature has no haste to attack with"
		var power := Evaluator.arrival_power(body)
		var foe := g.opponent_of(pilot.pid)
		var needs := body.attack_needs_defender_land
		if body.keywords.has(Mtg.Keyword.DEFENDER) or power <= 0 \
				or (needs != "" and not CombatState._controls_land_of_type(g, foe, needs)):
			return "its creature could not attack"
		return _met_cold(g, foe, body, power, Evaluator.arrival_toughness(body))
	if g.current_step() == Mtg.Step.DECLARE_ATTACKERS and not g.awaiting_attackers \
			and not g.combat.attackers.is_empty():
		return ""
	return "its creature would be gone before it could block"


# --------------------------------------------------------------- the ambush --

## What a cast must add to our defence before it is a card well spent.
const AMBUSH_BAR := 3.0
## A defence that does not survive the swing.
const LOST_GAME := -1000.0

## THE AMBUSH — an arm of [method AiPlayer._respond_action]: their
## attackers are declared, our blocks are not, and an instant in hand makes
## bodies that are gone at end of turn. The cast is forecast under the
## search journal, the pilot's own block plan is asked of both boards, and
## the spell is cast when the blocks it buys are worth the card (attackers
## killed, damage kept off, our lasting bodies spared) or keep us alive.
static func ambush(g: MtgGame, pilot) -> String:
	if not pilot.profile.forecasts_tactics or g.active_player == pilot.pid \
			or g.current_step() != Mtg.Step.DECLARE_ATTACKERS or g.awaiting_attackers \
			or g.combat.attackers.is_empty() or not g.stack.is_empty():
		return ""
	var pid: int = pilot.pid
	var candidates: Array[CardInstance] = []
	for inst in g.players[pid].hand:
		if inst.data.is_permanent_type() or made_for_a_turn(inst.data).is_empty():
			continue
		if not g.casts_at_instant_speed(pid, inst) or pilot._refused.has(str(inst.id)) \
				or pilot._cast_gate(g, inst) != "":
			continue
		candidates.append(inst)
	var makers := _block_makers(g, pilot)   # [permanent, ability index, targets] rows
	if candidates.is_empty() and makers.is_empty():
		return ""
	var sources: Array = pilot._spell_sources(g)
	var base := defence_worth(g, pilot)
	var best: CardInstance = null
	var best_gain := 0.0
	for inst in candidates:
		var extra: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, extra,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, extra):
			continue
		var after := _defence_after(g, pilot, inst)
		if after <= LOST_GAME:
			continue
		var gain := after - base
		# A card that comes back to the hand (its buyback row, paid by the
		# pilot's own rule in [method AiPlayer._cast_response]) is not spent.
		var bar := AMBUSH_BAR if inst.data.has_buyback() and pilot._buyback_row(g, inst.data) >= 0 \
			else maxf(AMBUSH_BAR, Evaluator.card_value(inst.data))
		if gain < bar or gain <= best_gain:
			continue
		best = inst
		best_gain = gain
	# The permanent whose ability makes the blocker: no card is spent, so
	# the block answers to what the activation costs.
	var best_maker: Array = []
	for row in makers:
		var source: CardInstance = row[0]
		var ability: ActivatedAbility = source.cur_activated_abilities[int(row[1])]
		var read := _activation_forecast(g, pilot, source, int(row[1]), row[2], true)
		if not bool(read["made"]) or float(read["worth"]) <= LOST_GAME:
			continue
		var gain := float(read["worth"]) - base - float(read["costs"]) \
			- maxf(ability.cost.mana_value() - 1, 0.0) * 0.5
		if gain < BLOCK_BAR or gain <= best_gain:
			continue
		best_maker = row
		best_gain = gain
	if not best_maker.is_empty():
		return _activate(g, pilot, best_maker[0], int(best_maker[1]), best_maker[2])
	if best == null:
		return ""
	return pilot._cast_response(g, best, [], 0, "cast %s for its blockers" % best.data.card_name)


## What the pilot's own block plan makes of the declared attack on the
## board as it stands: attackers killed, less our bodies lost (one gone at
## end of turn anyway costs nothing), less the damage that lands at the
## pilot's price of life; [constant LOST_GAME] when the swing kills.
static func defence_worth(g: MtgGame, pilot) -> float:
	var pid: int = pilot.pid
	var attackers: Array[CardInstance] = pilot._declared_attackers(g)
	attackers.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.cur_power > b.cur_power)
	var free: Array[CardInstance] = pilot._untapped_creatures(g, pid)
	var used: Array[int] = []
	var plan: Dictionary = pilot._block_choice(g, attackers, free, used)
	var life: int = g.players[pid].life
	var through := damage_through(g, pilot, attackers, plan)
	if through >= life:
		return LOST_GAME
	var worth := -float(through) * float(pilot._life_price(life))
	for attacker in attackers:
		var band: Array[CardInstance] = []
		for blocker_id in plan:
			if int(plan[blocker_id]) == attacker.id:
				var body := g.find_instance(int(blocker_id))
				if body != null:
					band.append(body)
		if band.is_empty():
			continue
		if pilot._band_kills(g, attacker, band) and not worthless_tomorrow(g, attacker):
			worth += float(pilot._victim_value(g, attacker))
		for body in band:
			if pilot._dies_to(g, body, attacker) and not worthless_tomorrow(g, body):
				worth -= Evaluator.permanent_value(body, pilot.profile)
	return worth


## [method defence_worth] of the board [param inst]'s cast would leave:
## the cast itself, paid from mana lent for the forecast and resolved under
## the search journal with nobody asked, and everything put back.
## [constant LOST_GAME] when the engine refuses the cast.
static func _defence_after(g: MtgGame, pilot, inst: CardInstance) -> float:
	var pid: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	g.agents = [DecisionAgent.new(), DecisionAgent.new()]
	for color in [1, 2, 4, 8, 16, 32]:
		g.players[pid].mana_pool.add(color, 60)
	var depth := g.stack.size()
	var worth := LOST_GAME
	if g.cast_spell(pid, inst, [], 0, 0) == "":
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and not g.game_over and g.stack.size() <= depth \
				and g.current_step() == Mtg.Step.DECLARE_ATTACKERS:
			worth = defence_worth(g, pilot)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return worth


## THE BLOCK A BODY GONE TONIGHT MAKES FOR NOTHING — a rung of [method
## AiPlayer._best_block_for], asked above the trade: among [param legal],
## our blockers lost at end of turn whatever happens. The fewest of them
## that kill [param attacker] block it; when none can, one stands in its
## way (the damage it stops is free). Empty when no such body is here.
static func throwaway_block(g: MtgGame, pilot, attacker: CardInstance,
		legal: Array[CardInstance]) -> Array[int]:
	var gone: Array[CardInstance] = []
	for body in legal:
		if fleeting(g, body) == LOST:
			gone.append(body)
	var out: Array[int] = []
	if gone.is_empty() or attacker.cur_min_blockers > gone.size():
		return out
	gone.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.cur_power > b.cur_power)
	var cap: int = pilot._blocker_cap(g, attacker)
	var band: Array[CardInstance] = []
	for body in gone:
		if cap > 0 and band.size() >= cap:
			break
		band.append(body)
		if band.size() >= attacker.cur_min_blockers and pilot._band_kills(g, attacker, band):
			for b in band:
				out.append(b.id)
			return out
	if attacker.cur_power <= 0:
		return out
	for i in mini(maxi(attacker.cur_min_blockers, 1), gone.size()):
		out.append(gone[i].id)
	return out


# ------------------------------------------- the gang a trampler invites --

## The searches [method through_gangs] may spend on one board.
const GANG_BUDGET := 4000

## THE LETHAL PUSH, RE-ASKED OF A GANG BLOCK — the last line of [method
## AiPlayer._damage_through_blocks]. That count gives each attacker one
## blocker; a trampler is the attacker a second blocker still stops damage
## of, so "eight trampling into a 3/3 is five through, and five is their
## life" sent the whole board into a defence that puts two 3/3s in its way
## and takes two. Only a count that reads as lethal is asked again, and
## only with a trampler among [param hitters]: every blocker is tried on
## every attacker it may block ([param stopped], the same table: what the
## pair stops), a trampler taking as many as its cap allows and losing
## their toughness up to its power, any other attacker one. The damage the
## best such defence lets through — never more than [param through].
static func through_gangs(g: MtgGame, pilot, hitters: Array[CardInstance], stopped: Array,
		total: int, through: int, defender: int) -> int:
	if through < g.players[defender].life or hitters.is_empty():
		return through
	var columns: int = (stopped[0] as Array).size()
	if columns < 2:
		return through
	var gangs := PackedInt32Array()   # how many blockers each attacker may take
	var any := false
	for hitter in hitters:
		if hitter.has_keyword(Mtg.Keyword.TRAMPLE):
			var cap: int = pilot._blocker_cap(g, hitter)
			gangs.append(cap if cap > 0 else columns)
			any = true
		else:
			gangs.append(1)
	if not any:
		return through
	var powers := PackedInt32Array()
	for hitter in hitters:
		powers.append(maxi(hitter.cur_power, 0))
	var soaked := PackedInt32Array()
	soaked.resize(hitters.size())
	var taken := PackedInt32Array()
	taken.resize(hitters.size())
	var state := {"best": total - through, "nodes": 0}
	_gang_search(stopped, powers, gangs, soaked, taken, 0, columns, state)
	return mini(through, total - int(state["best"]))


static func _gang_search(stopped: Array, powers: PackedInt32Array, gangs: PackedInt32Array,
		soaked: PackedInt32Array, taken: PackedInt32Array, column: int, columns: int,
		state: Dictionary) -> void:
	if column == columns:
		var sum := 0
		for i in powers.size():
			sum += mini(soaked[i], powers[i])
		if sum > int(state["best"]):
			state["best"] = sum
		return
	state["nodes"] = int(state["nodes"]) + 1
	if int(state["nodes"]) > GANG_BUDGET:
		return
	for i in powers.size():
		var held := int(stopped[i][column])
		if held <= 0 or taken[i] >= gangs[i] or soaked[i] >= powers[i]:
			continue
		soaked[i] += held
		taken[i] += 1
		_gang_search(stopped, powers, gangs, soaked, taken, column + 1, columns, state)
		soaked[i] -= held
		taken[i] -= 1
	_gang_search(stopped, powers, gangs, soaked, taken, column + 1, columns, state)


# ------------------------------------- the ability that makes such a body --

## A card taken out of our library for one turn's body, and a card of our
## graveyard paid for one (the house price of graveyard fuel).
const LIBRARY_CARD_PRICE := 0.25
const GRAVE_CARD_PRICE := 0.25
## A library this small is the clock: no card leaves it for one attack.
const THIN_LIBRARY := 7
## What the block an activation buys must be worth over its costs (the
## response moment's own bar, [constant AiPlayer.ABILITY_BAR_UPKEEP]).
const BLOCK_BAR := 2.0

static var _lines: Dictionary = {}
static var _line_makes_rx: RegEx = null
static var _line_loses_rx: RegEx = null


## Does an ability's own line ([param text]) make a creature that leaves at
## the end of the turn — "Create …" or "… (on)to the battlefield", then
## "Exile / Sacrifice / Destroy it (the token, the creature) at the
## beginning of the next end step"? The cheap question; the engine answers
## the real one ([method _activation_forecast]). An ability that dooms its
## own source ("this creature may attack …; exile it at the next end
## step") makes nothing and is not one.
static func one_turn_line(text: String) -> bool:
	_makers_lock.lock()
	var known: Variant = _lines.get(text)
	if known == null:
		if _line_makes_rx == null:
			_line_makes_rx = RegEx.create_from_string("\\bcreate |onto the battlefield|to the battlefield")
			_line_loses_rx = RegEx.create_from_string(
				"(exile|sacrifice|destroy) (it|them|the tokens?|that token|the creature|that creature)[^.;]* at the (beginning of the )?next end step|at the beginning of the next end step, (exile|sacrifice|destroy) (it|them)")
		var line := text.to_lower()
		known = _line_makes_rx.search(line) != null and _line_loses_rx.search(line) != null
		_lines[text] = known
	_makers_lock.unlock()
	return known


## WHEN SUCH AN ABILITY IS ACTIVATED — a line of [method
## AiPlayer._ability_option], asked after the older readings: [param old]
## is their answer (null: none of them knows the ability; {}: one refused
## it) and comes back unchanged for any other ability. The moment is our
## first main phase with the stack empty and an attack ahead; at every
## other one the body would vanish unused (their declared attack is
## [method ambush]'s). There the activation is forecast: no body that
## leaves tonight, and the older answer stands; a body that can neither
## attack to any effect nor has an arrival or a departure of its own to
## be made for, and the mana (the graveyard card, the library card) stays.
## An ability no older reading prices (Zirilan of the Claw) is worth the
## attack it buys, less the attack its own tap gives up and the cards it
## costs, at the bar of an ability with no other moment.
static func one_turn_option(g: MtgGame, pilot, inst: CardInstance, index: int, moment: String,
		old: Variant) -> Variant:
	if not pilot.profile.forecasts_tactics:
		return old
	if old == null:   # round 6: the weapon taken up, the ping at our own gainer
		var idle: Variant = weapon_option(g, pilot, inst, index, moment)
		if idle == null:
			idle = ping_option(g, pilot, inst, index, moment)
		if idle != null:
			return idle
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	if not one_turn_line(ability.text):
		if old == null and evasion_line(ability.text):
			return evasion_option(g, pilot, inst, index, moment)
		return old
	if old is Dictionary and (old as Dictionary).is_empty():
		return old
	var pid: int = pilot.pid
	if moment != "MAIN" or g.active_player != pid or g.current_step() != Mtg.Step.MAIN1 \
			or g.no_attacks_this_turn or not g.stack.is_empty():
		return {}
	var targets: Array = (old as Dictionary).get("targets", []) if old is Dictionary else []
	if old == null:
		for e in ability.effects:
			if e.target_spec != null:
				return old   # nothing here aims it
	var read := _activation_forecast(g, pilot, inst, index, targets, false)
	if not bool(read["made"]):
		return old
	var attack := float(read["attack"])
	if attack <= 0.0 and not bool(read["point"]):
		return {}
	if old != null:
		return old
	if attack <= 0.0:
		return {}
	if int(read["library"]) > 0 and attack < -LOST_GAME \
			and g.players[pid].library.size() <= THIN_LIBRARY:
		return {}
	return {"value": attack - float(read["forgone"]) - float(read["costs"]), "targets": [],
		"bar": pilot.ABILITY_BAR_SINK}


## One activation of [param inst]'s ability [param index], forecast under
## the search journal (mana lent, the pilot answering its own choices, a
## plain agent the other seat's, everything put back): [code]made[/code]
## — did a creature arrive on our side that is lost at the end of the
## turn; [code]attack[/code] — what such bodies' attack is worth now (the
## power of each that may attack and is not stopped cold; the game when
## that is their life and nothing of theirs can block it);
## [code]point[/code] — a body with an arrival or a departure of its own;
## [code]forgone[/code] — the attack the source's own {T} gives up;
## [code]costs[/code] — the cards the activation took from our hand (at
## their value), our graveyard and our library ([code]library[/code], how
## many); and, [param defending], [code]worth[/code] — [method
## defence_worth] of the board it leaves.
static func _activation_forecast(g: MtgGame, pilot, inst: CardInstance, index: int,
		targets: Array, defending: bool) -> Dictionary:
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	var me := g.players[pid]
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var out := {"made": false, "attack": 0.0, "point": false, "forgone": 0.0, "costs": 0.0,
		"library": 0, "worth": LOST_GAME}
	if not defending and ability.tap_cost and inst.is_creature() and inst.cur_power > 0 \
			and CombatState.attack_illegality(g, inst, foe) == "" and not stopped_cold(g, pilot, inst):
		out["forgone"] = float(inst.cur_power)
	var before := {}
	for body in me.battlefield:
		before[body.id] = body
	var swing := {}   # their declared attackers, and what each is worth to be rid of
	if defending:
		for attacker in pilot._declared_attackers(g):
			swing[attacker] = float(pilot._victim_value(g, attacker))
	var hand: Array = me.hand.duplicate()
	var library := me.library.size()
	var grave := me.graveyard.size()
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	var seats: Array[DecisionAgent] = [DecisionAgent.new(), DecisionAgent.new()]
	seats[pid] = pilot
	g.agents = seats
	for color in [1, 2, 4, 8, 16, 32]:
		me.mana_pool.add(color, 60)
	var depth := g.stack.size()
	var step := g.current_step()
	if g.activate_ability(pid, inst, index, targets, 0) == "":
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and not g.game_over and g.stack.size() <= depth and g.current_step() == step:
			for body in me.battlefield:
				if before.has(body.id) or not body.is_creature() or fleeting(g, body) != LOST:
					continue
				out["made"] = true
				if _has_a_point(body):
					out["point"] = true
				if defending or body.cur_power <= 0 \
						or CombatState.attack_illegality(g, body, foe) != "" \
						or stopped_cold(g, pilot, body):
					continue
				var blocked := false
				for blocker in g.players[foe].battlefield:
					if blocker.is_creature() and not blocker.tapped and not blocker.phased_out \
							and CombatState.block_illegality(g, blocker, body, foe, true, pid) == "":
						blocked = true
						break
				out["attack"] = float(out["attack"]) + (-LOST_GAME if not blocked \
					and body.cur_power >= pilot._life_to_deal(g, foe) else float(body.cur_power))
			if bool(out["made"]):
				var costs := 0.0
				for card in hand:
					if not me.hand.has(card):
						# A card whose body has an arrival or a departure of
						# its own has been had for it: half its price.
						costs += Evaluator.card_value(card.data) * (ARRIVAL_SHARE \
							if card.zone == Mtg.Zone.BATTLEFIELD and _has_a_point(card) else 1.0)
				# A permanent of ours the activation took (its own source,
				# sacrificed as the cost).
				for id in before:
					var paid: CardInstance = before[id]
					if paid.zone != Mtg.Zone.BATTLEFIELD and not paid.is_land():
						costs += Evaluator.permanent_value(paid, pilot.profile)
				out["library"] = maxi(library - me.library.size(), 0)
				costs += float(out["library"]) * LIBRARY_CARD_PRICE
				costs += float(maxi(grave - me.graveyard.size(), 0)) * GRAVE_CARD_PRICE
				out["costs"] = costs
				if defending:
					var worth := defence_worth(g, pilot)
					if worth > LOST_GAME:
						for attacker in swing:   # an attacker the arrival took off the table
							if attacker.zone != Mtg.Zone.BATTLEFIELD:
								worth += float(swing[attacker])
					out["worth"] = worth
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return out


## What a card of our hand costs when its body arrives with a trigger of
## its own (an arrival, a departure): the share of its price still paid.
const ARRIVAL_SHARE := 0.5
## How many cards of the graveyard an aimed maker is forecast for.
const RAISE_TRIES := 3


static func _has_a_point(body: CardInstance) -> bool:
	for trigger in body.cur_triggered_abilities:
		if trigger.event_type in [Mtg.EventType.ENTERS_BATTLEFIELD,
				Mtg.EventType.LEAVES_BATTLEFIELD, Mtg.EventType.DIES]:
			return true
	return false


## Our permanents' abilities that may make a blocker now, as [permanent,
## ability index, targets] rows: the line, no X, the pilot's own
## availability check, the engine's activation rules (a sorcery-speed one
## answers no) and the mana on the table. An ability aimed at a creature
## card of our own graveyard ("Return target creature card from your
## graveyard to the battlefield … sacrifice it" — Apprentice Necromancer)
## gives a row for each of its [constant RAISE_TRIES] biggest; one aimed
## at anything else is not read here.
static func _block_makers(g: MtgGame, pilot) -> Array:
	var out: Array = []
	var pid: int = pilot.pid
	var sources: Variant = null
	for inst in g.players[pid].battlefield:
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if not one_turn_line(ability.text) or ability.cost.has_x:
				continue
			var aims := 0
			var spec: TargetSpec = null
			for e in ability.effects:
				if e.target_spec != null:
					aims += 1
					spec = e.target_spec
			if aims > 1 or not pilot._ability_available(g, inst, index, true) \
					or g.activation_refusal(pid, inst, index) != "":
				continue
			if sources == null:
				sources = pilot._mana_sources(g)
			var own: Array = sources
			if ability.tap_cost:
				own = own.filter(func(row: Array) -> bool: return row[0] != inst)
			var payment := g.ability_payment(pid, inst, index, 0)
			if not (pilot._cost_is_free(payment.cost) and int(payment.extra) == 0) \
					and pilot._plan_taps_from(own, payment.cost, int(payment.extra), payment.usage).is_empty() \
					and not g.players[pid].mana_pool.can_pay(payment.cost, int(payment.extra), payment.usage):
				continue
			if spec == null:
				out.append([inst, index, []])
				continue
			var raised: Array = []   # [size, ref] of our graveyard's creature cards
			for ref in spec.legal_targets(g, inst):
				if ref.is_player:
					raised.clear()
					break
				var card := g.find_instance(ref.instance_id)
				if card == null or card.zone != Mtg.Zone.GRAVEYARD or card.owner_id != pid \
						or not card.data.is_creature():
					raised.clear()
					break   # aimed at something else: not this reading's
				raised.append([Evaluator.arrival_power(card.data) + Evaluator.arrival_toughness(card.data), ref])
			raised.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
			for i in mini(raised.size(), RAISE_TRIES):
				out.append([inst, index, [raised[i][1]]])
	return out


## Pay for and activate [param source]'s ability [param index] at [param
## targets], as the tail of [method AiPlayer._try_activate] does.
static func _activate(g: MtgGame, pilot, source: CardInstance, index: int,
		targets: Array = []) -> String:
	var pid: int = pilot.pid
	var ability: ActivatedAbility = source.cur_activated_abilities[index]
	var payment := g.ability_payment(pid, source, index, 0)
	if not pilot._plan_and_pay(g, payment.cost, int(payment.extra), payment.usage,
			pilot._spared_for(g, source, ability, targets)):
		return ""
	var err := g.activate_ability(pid, source, index, targets, 0)
	if err != "":
		g.log_line("(AI activation of %s refused: %s)" % [source.data.card_name, err])
		pilot._refused["%d:%d" % [source.id, index]] = true
		return ""
	return "activated %s for its blocker" % source.data.card_name


# ------------------------------------------- the attack under an untap lock --

const OWN_GOAL := preload("res://engine/ai/own_goal.gd")
const URZA_TACTICS := preload("res://engine/ai/urza_tactics.gd")

static var _holders: Dictionary = {}


## Does [param data] print a lock that keeps a tapped creature tapped and
## offers no way back — "… don't untap during their controllers' untap
## steps" with no untap sold or given beside it (Marble Titan, the
## "carried" shape of [method OwnGoal.lock_shape_of]; Meekstone, the same
## line of creatures on a noncreature)? Magnetic Mountain sells the untap
## at upkeep and is not one; a lock of lands holds no attacker.
static func holds_tapped(data: CardData) -> bool:
	_makers_lock.lock()
	var known: Variant = _holders.get(data.card_name)
	_makers_lock.unlock()
	if known != null:
		return known
	var holds := false
	var shape: Array = OWN_GOAL.lock_shape_of(data)
	if not shape.is_empty() and String(shape[0]) == "carried":
		holds = true
	elif shape.is_empty() and not data.is_creature() and not _prints_an_untap(data, false):
		for ability in data.static_abilities:
			var line := String(ability.text).to_lower()
			if line.contains(OWN_GOAL.CARRIED_LINE) and line.contains("creatures"):
				holds = true
	_makers_lock.lock()
	_holders[data.card_name] = holds
	_makers_lock.unlock()
	return holds


## Is a lock of that kind ([method holds_tapped]) at work on the table?
static func _lock_on_table(g: MtgGame) -> bool:
	for perm in g.all_battlefield():
		if not perm.phased_out and not perm.cur_abilities_silenced and holds_tapped(perm.data):
			return true
	return false


## WHO SWINGS BACK — a line of [method AiPlayer._build_combat_model]:
## [param could] is the older answer for [param inst], a creature of the
## other side ("it untaps before it swings"). Under a flip of their
## permanents at their upkeep ([method OwnGoal.flips]) the body they have
## untapped now is tapped then and swings at nobody, and the tapped one is
## the one that untaps; under a lock that keeps a tapped body tapped
## ([method holds_tapped]) the tapped body it holds does not come back.
## Nothing is asked on a table with neither.
static func swings_back(g: MtgGame, pilot, inst: CardInstance, could: int) -> int:
	if could == 0 or not pilot.profile.forecasts_tactics:
		return could
	if g.players[inst.controller_id].skips_untap_step and OWN_GOAL.flips(g, inst.controller_id):
		return 1 if inst.tapped and not inst.phased_out else 0
	if inst.tapped and inst.cur_skips_untap and _lock_on_table(g):
		return 0
	return could


## THE ONE ATTACK A HELD BODY HAS — a line of [method
## AiPlayer._declare_attacks], asked of the declaration the older readings
## made: an attacker of ours that would not untap again (the engine's own
## [member CardInstance.cur_skips_untap], under a lock of the table —
## [method holds_tapped] — and with no vigilance) is tapped for good by
## this attack, so it is the one attack it has. It is made when the whole
## declaration ends the game, or when nothing of theirs blocks the body
## and its hit is one a card is spent on ([method
## UrzaTactics._hit_value]: half of what they have left); otherwise the
## body stays home, an untapped blocker for as long as the lock lasts. A
## body with a printed untap of its own is the older readings'.
static func under_locks(g: MtgGame, pilot, attackers: Array, defender: int) -> Array:
	if not pilot.profile.forecasts_tactics:
		return attackers
	attackers = _under_flip(g, pilot, attackers, defender)   # a body kept home under a flip of ours
	if attackers.is_empty():
		return attackers
	var held: Array[CardInstance] = []
	for id in attackers:
		var body := g.find_instance(int(id))
		if body != null and body.cur_skips_untap and not body.has_keyword(Mtg.Keyword.VIGILANCE) \
				and not pilot._conscripted(g, body) and not _prints_an_untap(body.data):
			held.append(body)
	if held.is_empty() or not _lock_on_table(g):
		return attackers
	var bodies: Array[CardInstance] = []
	for id in attackers:
		var body := g.find_instance(int(id))
		if body != null:
			bodies.append(body)
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, defender)
	if pilot._damage_through_blocks(g, bodies, blockers, defender) >= pilot._life_to_deal(g, defender):
		return attackers
	var out := attackers.duplicate()
	for body in held:
		var hit := maxi(body.cur_power, 0)
		for blocker in blockers:
			if CombatState.block_illegality(g, blocker, body, defender, true, pilot.pid) == "":
				hit = 0
				break
		if URZA_TACTICS._hit_value(g, pilot, hit) <= 0.0:
			out.erase(body.id)
	return out


## Does [param data] print an untap of its own — a way back, or (with
## [param statics]) a drawback of its own an older reading prices?
static func _prints_an_untap(data: CardData, statics := true) -> bool:
	for ability in data.static_abilities:
		if statics and String(ability.text).to_lower().contains("untap"):
			return true
	for ability in data.triggered_abilities:
		if String(ability.text).to_lower().contains("untap"):
			return true
	for ability in data.activated_abilities:
		if String(ability.text).to_lower().contains("untap"):
			return true
	return false


# ------------------------------------- the evasion bought with the body --

static var _evasions: Dictionary = {}
## Built as the script loads ([member _fixed_rx]'s note): it was made on a
## first ask after the lock above was let go, and eight Lab threads asking
## at once crashed (signal 11), hung or read null (threads hunt 2026-12-07).
static var _evasion_rx: RegEx = RegEx.create_from_string(
	"(sacrifice|exile|return) (this creature|it|that creature|the creature)[^.;]* at the (beginning of the )?next end step")


## Does an ability's own line ([param text]) buy a creature of ours a way
## past their blockers for the turn at the price of the creature at the
## end of it — "can't be blocked …", "only Walls can block this creature
## …" or "… landwalk …", then "sacrifice / exile / return it (this, that,
## the creature) … at the (beginning of the) next end step" (Varchild's
## Crusader, Barbarian Guides; the ability's line as the card script
## words it)? The cheap
## question; the engine answers the real one ([method evasion_option]).
## An ability that MAKES the body ([method one_turn_line]) is not one, nor
## is the wall that may attack once (Dark Maze: an older reading's, the
## same rule — homelands_tactics.gd `attack_once`).
static func evasion_line(text: String) -> bool:
	_makers_lock.lock()
	var known: Variant = _evasions.get(text)
	_makers_lock.unlock()
	if known != null:
		return known
	var line := text.to_lower()
	var found: bool = (line.contains("can't be blocked") or line.contains("landwalk") \
			or line.contains("can block this creature")) \
		and _evasion_rx.search(line) != null and not one_turn_line(text)
	_makers_lock.lock()
	_evasions[text] = found
	_makers_lock.unlock()
	return found


## WHEN SUCH AN ABILITY IS ACTIVATED — [method one_turn_option]'s answer
## for an ability no older reading knows. The moment is our first main
## phase with the stack empty, an attack ahead that does not already end
## the game, and a blocker over there to go past. The activation is
## forecast under the search journal for each body it may be given
## (itself, or each creature of ours it may aim at): the body must then
## be one that leaves at the end of the turn (the engine's own schedule,
## [method fleeting]), may attack, and nothing of theirs may block it.
## Then the Dark Maze rule: it is worth the game when the pilot's own
## count of the attack through their blocks is now their life — and, the
## hit alone, what a card is spent on for one attack ([method
## UrzaTactics._hit_value]: half of what they have left); nothing else.
static func evasion_option(g: MtgGame, pilot, inst: CardInstance, index: int,
		moment: String) -> Dictionary:
	var pid: int = pilot.pid
	if moment != "MAIN" or g.active_player != pid or g.current_step() != Mtg.Step.MAIN1 \
			or g.no_attacks_this_turn or not g.stack.is_empty():
		return {}
	var foe := g.opponent_of(pid)
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, foe)
	if blockers.is_empty():
		return {}
	var life: int = g.players[foe].life
	if pilot._damage_through_blocks(g, pilot._attack_candidates(g, foe), blockers, foe) >= life:
		return {}   # the attack wins as it stands
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var spec: TargetSpec = null
	for e in ability.effects:
		if e.target_spec != null:
			if spec != null:
				return {}
			spec = e.target_spec
	var rows: Array = []   # [body, targets]
	if spec == null:
		rows.append([inst, []])
	else:
		for ref in spec.legal_targets(g, inst):
			if ref.is_player:
				continue
			var body := g.find_instance(ref.instance_id)
			if body != null and body.zone == Mtg.Zone.BATTLEFIELD and body.controller_id == pid \
					and body.is_creature() and not (body == inst and ability.tap_cost):
				rows.append([body, [ref]])
	var best := {}
	for row in rows:
		var body: CardInstance = row[0]
		if body.cur_power <= 0 or fleeting(g, body) != STAYS \
				or CombatState.attack_illegality(g, body, foe) != "" \
				or not _blocked_by_any(g, body, blockers, foe, pid):
			continue
		var value := _evasion_forecast(g, pilot, inst, index, row[1], body)
		if value > 0.0 and (best.is_empty() or value > float(best["value"])):
			best = {"value": value, "targets": row[1]}
	return best


static func _blocked_by_any(g: MtgGame, body: CardInstance, blockers: Array[CardInstance],
		foe: int, pid: int) -> bool:
	for blocker in blockers:
		if not blocker.phased_out \
				and CombatState.block_illegality(g, blocker, body, foe, true, pid) == "":
			return true
	return false


## One activation of the evasion for [param body], forecast as [method
## _activation_forecast] forecasts a maker's: what the attack it opens is
## worth (0.0: it opens none, or the body does not leave tonight).
static func _evasion_forecast(g: MtgGame, pilot, inst: CardInstance, index: int,
		targets: Array, body: CardInstance) -> float:
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	var me := g.players[pid]
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	var seats: Array[DecisionAgent] = [DecisionAgent.new(), DecisionAgent.new()]
	seats[pid] = pilot
	g.agents = seats
	for color in [1, 2, 4, 8, 16, 32]:
		me.mana_pool.add(color, 60)
	var depth := g.stack.size()
	var step := g.current_step()
	var value := 0.0
	if g.activate_ability(pid, inst, index, targets, 0) == "":
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and not g.game_over and g.stack.size() <= depth and g.current_step() == step \
				and body.zone == Mtg.Zone.BATTLEFIELD and fleeting(g, body) != STAYS \
				and body.cur_power > 0 and CombatState.attack_illegality(g, body, foe) == "":
			var blockers: Array[CardInstance] = pilot._untapped_creatures(g, foe)
			if not _blocked_by_any(g, body, blockers, foe, pid):
				if pilot._damage_through_blocks(g, pilot._attack_candidates(g, foe), blockers, foe) \
						>= pilot._life_to_deal(g, foe):
					value = pilot.LETHAL_WORTH
				else:
					value = URZA_TACTICS._hit_value(g, pilot, body.cur_power)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return value


## The land type to name for a landwalk of our choosing ("choose a snow
## landwalk type" — [method AiPlayer.answer_option]): one the other side
## controls a land of (a snow one when the prompt says snow). -1 when
## they control none, or the options are not land types.
static func landwalk_pick(g: MtgGame, pilot, prompt: String, options: Array) -> int:
	var snow := prompt.to_lower().contains("snow")
	for land in g.players[g.opponent_of(pilot.pid)].battlefield:
		if not land.is_land() or land.phased_out \
				or (snow and (land.cur_supertypes & Mtg.Supertype.SNOW) == 0):
			continue
		for i in options.size():
			if land.cur_subtypes.has(String(options[i]).to_lower()):
				return i
	return -1


# --------------------------------------- the pump that lasts while tapped --

## A weapon is moved off the creature it arms for one this much better.
const MOVE_MARGIN := 2.0

static var _weapons: Dictionary = {}
## Built as the script loads ([member _evasion_rx]'s note).
static var _weapon_rx: RegEx = RegEx.create_from_string(
	"target creature( you control)? gets ([+-]\\d+)/([+-]\\d+) for as long as [^.]*remains tapped")


## The +N/+M an ability's own line ([param text]) gives a creature "for as
## long as this … remains tapped" ("{2}, {T}: Target creature gets +1/+1
## for as long as Tawnos's Weaponry remains tapped."): [code][N, M][/code],
## or [code][][/code] for any other line. Cached by the line.
static func weapon_line(text: String) -> Array:
	_makers_lock.lock()
	var known: Variant = _weapons.get(text)
	_makers_lock.unlock()
	if known != null:
		return known
	var found: Array = []
	var hit := _weapon_rx.search(text.to_lower())
	if hit != null:
		found = [hit.get_string(2).to_int(), hit.get_string(3).to_int()]
	_makers_lock.lock()
	_weapons[text] = found
	_makers_lock.unlock()
	return found


## The pump of [param ability] of a card [param data]: its own line, or —
## where the card script words the ability its own way and the card has
## no other ability — the printed line of the card.
static func _pump_of(data: CardData, ability: ActivatedAbility) -> Array:
	var pump := weapon_line(ability.text)
	if pump.is_empty() and data.activated_abilities.size() == 1:
		pump = weapon_line(data.oracle_text)
	return pump


static func _weapon_among(data: CardData, abilities: Array) -> int:
	if not data.may_skip_untap:
		return -1
	for index in abilities.size():
		var ability: ActivatedAbility = abilities[index]
		if not ability.tap_cost or _weapon_spec(ability) == null:
			continue
		var pump := _pump_of(data, ability)
		if not pump.is_empty() and int(pump[0]) >= 0 and int(pump[1]) >= 0 \
				and int(pump[0]) + int(pump[1]) > 0:
			return index
	return -1


## Is [param data] a weapon: a permanent that may stay tapped, with a
## {T} ability that gives one creature of our choice +N/+M for as long as
## it does, and only helps (no minus in it)?
static func is_weapon(data: CardData) -> bool:
	return _weapon_among(data, data.activated_abilities) >= 0


## The live ability of [param inst] that makes it a weapon; -1 for none.
static func weapon_index(inst: CardInstance) -> int:
	return _weapon_among(inst.data, inst.cur_activated_abilities)


static var _globals: Dictionary = {}
## Built as the script loads ([member _evasion_rx]'s note).
static var _global_rx: RegEx = RegEx.create_from_string(
	"\\ball creatures get ([+-]\\d+)/([+-]\\d+) for as long as [^.]*remains tapped")


## The +N/+M an ability's own line ([param text]) gives ALL creatures "for
## as long as this … remains tapped" ("{2}, {T}: All creatures get +2/+2
## for as long as this artifact remains tapped." — Thran Weaponry):
## [code][N, M][/code], or [code][][/code] for any other line. Cached by
## the line.
static func global_weapon_line(text: String) -> Array:
	_makers_lock.lock()
	var known: Variant = _globals.get(text)
	_makers_lock.unlock()
	if known != null:
		return known
	var found: Array = []
	var hit := _global_rx.search(text.to_lower())
	if hit != null:
		found = [hit.get_string(1).to_int(), hit.get_string(2).to_int()]
	_makers_lock.lock()
	_globals[text] = found
	_makers_lock.unlock()
	return found


static func _global_among(data: CardData, abilities: Array) -> int:
	if not data.may_skip_untap:
		return -1
	for index in abilities.size():
		var ability: ActivatedAbility = abilities[index]
		if not ability.tap_cost or ability.cost == null or ability.cost.has_x:
			continue
		var aimed := false
		for e in ability.effects:
			if e.target_spec != null:
				aimed = true
		if aimed:
			continue
		var pump := global_weapon_line(ability.text)
		if not pump.is_empty() and int(pump[0]) >= 0 and int(pump[1]) >= 0 \
				and int(pump[0]) + int(pump[1]) > 0:
			return index
	return -1


## Is [param data] a weapon of ALL creatures: a permanent that may stay
## tapped, with a {T} ability aimed at nothing that gives every creature
## +N/+M for as long as it does, and only helps?
static func is_global_weapon(data: CardData) -> bool:
	return _global_among(data, data.activated_abilities) >= 0


## The live ability of [param inst] that makes it a weapon of all
## creatures; -1 for none.
static func global_weapon_index(inst: CardInstance) -> int:
	return _global_among(inst.data, inst.cur_activated_abilities)


static func _weapon_spec(ability: ActivatedAbility) -> TargetSpec:
	var spec: TargetSpec = null
	for e in ability.effects:
		if e.target_spec != null:
			if spec != null:
				return null
			spec = e.target_spec
	return spec


## WHEN THE WEAPON IS TAKEN UP — a line of [method one_turn_option] for an
## ability no older reading knows (null: not this shape, or not a moment
## of its own; {}: not now). The bonus stays for as long as the weapon is
## kept tapped, so it is bought once and at any quiet moment: after our
## combat, or at their end step, on the creature of ours that carries it
## best ([method _carrier_worth]). Before our attack it is taken up only
## when no blocks are to come (nothing of theirs untapped, or a pilot that
## holds nothing back); otherwise it waits for the blocks, and is then the
## trick that turns a fight ([method _weapon_trick]).
static func weapon_option(g: MtgGame, pilot, inst: CardInstance, index: int,
		moment: String) -> Variant:
	if not inst.data.may_skip_untap:
		return null
	if global_weapon_index(inst) == index:
		return _global_option(g, pilot, inst, index, moment)   # Thran Weaponry: every creature
	if weapon_index(inst) != index:
		return null
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var spec := _weapon_spec(ability)
	if spec == null:
		return null
	var pump := _pump_of(inst.data, ability)
	var bonus := Vector2i(int(pump[0]), int(pump[1]))
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	if not g.stack.is_empty():
		return {}
	if moment == "RESPONSE":
		if g.current_step() != Mtg.Step.DECLARE_BLOCKERS or g.combat.attackers.is_empty() \
				or g.awaiting_blockers or g.combat_damage_prevented:
			return {}
		return _weapon_trick(g, pilot, inst, index, spec, bonus)
	if moment == "MAIN":
		if g.active_player != pid:
			return {}
		if g.current_step() == Mtg.Step.MAIN1 and pilot.profile.holds_instants \
				and not g.no_attacks_this_turn and pilot._has_attackers(g) \
				and not pilot._untapped_creatures(g, foe).is_empty():
			return {}   # kept for the blocks
	elif moment != "SINK":
		return null
	var best := _best_carrier(g, pilot, inst, spec, bonus)
	if best == null:
		return {}
	return {"value": float(bonus.x + bonus.y), "targets": [TargetRef.card(best)],
		"bar": pilot.ABILITY_BAR_SINK}


## What [param body], a creature of ours, makes of the bonus: what it is
## worth, the power again when it attacks, and once more when it flies.
## [param carried]: it wears the bonus now, which is then taken off first.
static func _carrier_worth(pilot, body: CardInstance, bonus: Vector2i,
		carried := false) -> float:
	var worth: float = Evaluator.permanent_value(body, pilot.profile)
	var power := body.cur_power
	if carried:
		worth -= float(bonus.x + bonus.y)
		power -= bonus.x
	if bonus.x > 0 and power > 0 and not body.has_keyword(Mtg.Keyword.DEFENDER) \
			and not body.cur_cant_attack:
		worth += float(bonus.x)
		if body.has_keyword(Mtg.Keyword.FLYING) or not body.cur_landwalk.is_empty():
			worth += float(bonus.x)
	return worth


## The creatures of ours the weapon may arm: on the table for good, and
## not one a target kills.
static func _carriers(g: MtgGame, pilot, weapon: CardInstance, spec: TargetSpec) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for ref in spec.legal_targets(g, weapon):
		if ref.is_player:
			continue
		var body := g.find_instance(ref.instance_id)
		if body == null or body.zone != Mtg.Zone.BATTLEFIELD or body.controller_id != pilot.pid \
				or not body.is_creature() or body.phased_out or fleeting(g, body) != STAYS \
				or pilot._aims_at_own_fragile(g, [ref]):
			continue
		out.append(body)
	return out


static func _best_carrier(g: MtgGame, pilot, weapon: CardInstance, spec: TargetSpec,
		bonus: Vector2i) -> CardInstance:
	var best: CardInstance = null
	var best_worth := 0.0
	for body in _carriers(g, pilot, weapon, spec):
		var worth := _carrier_worth(pilot, body, bonus)
		if best == null or worth > best_worth:
			best = body
			best_worth = worth
	return best


## THE WEAPON AS A TRICK, blocks declared and no damage dealt yet: on a
## creature of ours in a fight — one on one, an attacker blocked by
## several, a blocker of several — when the combat with the bonus on it
## goes our way more than the combat as it stands ([method _fight_gain]
## of two runs of the engine's own damage forecast, [method
## MtgGame.forecast_damage]: lethal damage first in the announced order,
## first strike, prevention, shields); or on our unblocked attacker when
## the bonus is their last life — or when that attacker is the one that
## would carry the weapon anyway. {} when it turns nothing: the quiet
## moment has it.
static func _weapon_trick(g: MtgGame, pilot, weapon: CardInstance, index: int,
		spec: TargetSpec, bonus: Vector2i) -> Dictionary:
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	var ours_attack := g.active_player == pid
	var carriers := _carriers(g, pilot, weapon, spec)
	var free := 0   # what our unblocked attackers deal as it stands
	if ours_attack:
		for id in g.combat.attackers:
			var attacker := g.find_instance(int(id))
			if attacker != null and attacker.controller_id == pid \
					and not g.combat.blocked_attackers.has(attacker.id) \
					and g.combat.blockers_of(attacker.id).is_empty():
				free += maxi(attacker.cur_power, 0)
	var favourite := _best_carrier(g, pilot, weapon, spec, bonus)
	var base := {}   # the combat as it stands, forecast once a fight asks
	var best: CardInstance = null
	var best_gain := 0.0
	for body in carriers:
		var gain := 0.0
		if g.combat.attackers.has(body.id) and g.combat.blockers_of(body.id).is_empty() \
				and not g.combat.blocked_attackers.has(body.id):
			if bonus.x > 0:
				var life: int = g.players[foe].life
				if free < life and free + bonus.x >= life:
					gain = pilot.LETHAL_WORTH
				elif body == favourite:
					gain = float(bonus.x) * 0.75
		elif _in_a_fight(g, body):
			if base.is_empty():
				base = g.forecast_damage(true)
			var after := _forecast_with(g, weapon, index, [TargetRef.card(body)])
			if not after.is_empty():
				gain = _fight_gain(g, pilot, base, after)
		if gain > best_gain:
			best = body
			best_gain = gain
	if best == null:
		return {}
	return {"value": float(bonus.x + bonus.y) + best_gain, "targets": [TargetRef.card(best)]}


## Does [param body] fight this combat: an attacker that became blocked,
## or a blocker of one attacker or more?
static func _in_a_fight(g: MtgGame, body: CardInstance) -> bool:
	if g.combat.attackers.has(body.id):
		return g.combat.blocked_attackers.has(body.id) or not g.combat.blockers_of(body.id).is_empty()
	return not g.combat.attackers_blocked_by(body.id).is_empty()


## The engine's damage forecast of the declared combat after [param
## weapon]'s ability [param index] has resolved at [param targets] — the
## activation itself, paid from mana lent for the forecast, resolved under
## the search journal with nobody asked, and everything put back. {} when
## the engine refuses it or the combat is no longer there to forecast.
static func _forecast_with(g: MtgGame, weapon: CardInstance, index: int,
		targets: Array) -> Dictionary:
	var pid := weapon.controller_id
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	g.agents = [DecisionAgent.new(), DecisionAgent.new()]
	for color in [1, 2, 4, 8, 16, 32]:
		g.players[pid].mana_pool.add(color, 60)
	var depth := g.stack.size()
	var out := {}
	if g.activate_ability(pid, weapon, index, targets, 0) == "":
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and not g.game_over and g.stack.size() <= depth \
				and g.current_step() == Mtg.Step.DECLARE_BLOCKERS and not g.awaiting_blockers:
			out = g.forecast_damage(true)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return out


## What the combat of the forecast [param after] is worth to the pilot
## beside the forecast [param base] of the same combat: each creature of
## ours it keeps alive or loses ([method AiPlayer._own_value]), each of
## theirs it kills or spares ([method AiPlayer._victim_value]) — a body
## gone at the end of the turn anyway counts for nothing — and the life
## each side then has, at the pilot's price of life ([method
## AiPlayer._life_price]; the game itself when it turns on it).
static func _fight_gain(g: MtgGame, pilot, base: Dictionary, after: Dictionary) -> float:
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	var was: Dictionary = base.get("alive", {})
	var now: Dictionary = after.get("alive", {})
	var gain := 0.0
	for body in g.all_battlefield():
		if not body.is_creature() or was.has(body.id) == now.has(body.id) \
				or worthless_tomorrow(g, body):
			continue
		if body.controller_id == pid:
			var worth := float(pilot._own_value(g, body))
			gain += worth if now.has(body.id) else -worth
		else:
			var worth := float(pilot._victim_value(g, body))
			gain += worth if not now.has(body.id) else -worth
	var lives_before: Array = base.get("life", [0, 0])
	var lives_after: Array = after.get("life", [0, 0])
	gain += _life_swing(pilot, int(lives_before[foe]), int(lives_after[foe]))
	gain -= _life_swing(pilot, int(lives_before[pid]), int(lives_after[pid]))
	return gain


## What one side's life going from [param before] to [param after] is
## worth to the side that dealt the damage.
static func _life_swing(pilot, before: int, after: int) -> float:
	if after <= 0 and before > 0:
		return pilot.LETHAL_WORTH
	if before <= 0 and after > 0:
		return -pilot.LETHAL_WORTH
	return float(before - after) * float(pilot._life_price(maxi(before, 1)))


# ------------------------------------- the pump of ALL creatures kept tapped --

## The half of the bonus a trick on our own turn still counts for the
## turn after: it lasts through their turn before our untap step asks.
const LASTING_SHARE := 0.5


static func _global_bonus(inst: CardInstance, index: int) -> Vector2i:
	var pump := global_weapon_line(inst.cur_activated_abilities[index].text)
	return Vector2i(int(pump[0]), int(pump[1])) if not pump.is_empty() else Vector2i.ZERO


## What the bonus is worth on [param body]: its points, the power again
## when it may attack, and once more when it flies or walks the land.
## [param carried]: it wears the bonus now.
static func _lift(body: CardInstance, bonus: Vector2i, carried := false) -> float:
	if not body.is_creature() or body.phased_out:
		return 0.0
	var power := body.cur_power + (0 if carried else bonus.x)
	var lift := float(bonus.x + bonus.y)
	if bonus.x > 0 and power > 0 and not body.has_keyword(Mtg.Keyword.DEFENDER) \
			and not body.cur_cant_attack:
		lift += float(bonus.x)
		if body.has_keyword(Mtg.Keyword.FLYING) or not body.cur_landwalk.is_empty():
			lift += float(bonus.x)
	return lift


## The bonus over [param side]'s creatures on the table for good (a body
## gone tonight gains nothing).
static func _side_lift(g: MtgGame, side: int, bonus: Vector2i) -> float:
	var lift := 0.0
	for body in g.players[side].battlefield:
		if body.is_creature() and fleeting(g, body) == STAYS:
			lift += _lift(body, bonus)
	return lift


## WHEN THE WEAPON OF ALL CREATURES IS TAKEN UP ("{2}, {T}: All creatures
## get +2/+2 for as long as this artifact remains tapped." — Thran
## Weaponry): the bonus goes to both sides, so it is bought only when ours
## gains more. At the quiet moments of the one-creature weapon ([method
## weapon_option]) by the board: each side's creatures, what the bonus is
## worth on each ([method _lift]). Blocks declared, as a trick when the
## combat with it goes our way ([method _global_trick]).
static func _global_option(g: MtgGame, pilot, inst: CardInstance, index: int,
		moment: String) -> Variant:
	var bonus := _global_bonus(inst, index)
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	if not g.stack.is_empty():
		return {}
	if moment == "RESPONSE":
		if g.current_step() != Mtg.Step.DECLARE_BLOCKERS or g.combat.attackers.is_empty() \
				or g.awaiting_blockers or g.combat_damage_prevented:
			return {}
		return _global_trick(g, pilot, inst, index)
	if moment == "MAIN":
		if g.active_player != pid:
			return {}
		if g.current_step() == Mtg.Step.MAIN1 and pilot.profile.holds_instants \
				and not g.no_attacks_this_turn and pilot._has_attackers(g) \
				and not pilot._untapped_creatures(g, foe).is_empty():
			return {}   # kept for the blocks
	elif moment != "SINK":
		return null
	var balance := _side_lift(g, pid, bonus) - _side_lift(g, foe, bonus)
	if balance <= 0.0:
		return {}
	return {"value": balance, "targets": [], "bar": pilot.ABILITY_BAR_SINK}


## THE WEAPON OF ALL CREATURES AS A TRICK, blocks declared: the activation
## forecast under the search journal and the combat forecast by the
## engine with it and without ([method _fight_gain]) — every fight, both
## sides' unblocked attackers. On our own turn the bonus then lasts
## through theirs, so the bodies left on each side are counted too, at
## [constant LASTING_SHARE]; on theirs our untap step comes first.
static func _global_trick(g: MtgGame, pilot, weapon: CardInstance, index: int) -> Dictionary:
	var after := _forecast_with(g, weapon, index, [])
	if after.is_empty():
		return {}
	var gain := _fight_gain(g, pilot, g.forecast_damage(true), after)
	if g.active_player == pilot.pid:
		var bonus := _global_bonus(weapon, index)
		var alive: Dictionary = after.get("alive", {})
		for body in g.all_battlefield():
			if body.is_creature() and alive.has(body.id) and fleeting(g, body) == STAYS:
				gain += LASTING_SHARE * _lift(body, bonus) * (1.0 if body.controller_id == pilot.pid else -1.0)
	if gain <= 0.0:
		return {}
	return {"value": gain, "targets": []}


## What each creature loses when [param weapon] untaps (id -> the +N/+M it
## loses), read off the engine: the weapon untapped under the search
## journal, the table recalculated, and everything put back.
static func _held_bonuses(g: MtgGame, weapon: CardInstance) -> Dictionary:
	var before := {}
	for body in g.all_battlefield():
		if body.is_creature():
			before[body.id] = Vector2i(body.cur_power, body.cur_toughness)
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec(weapon, &"tapped")
	g._rec(weapon, &"untap_sequence")
	weapon.tapped = false
	weapon.untap_sequence += 1
	g.recalculate()
	var out := {}
	for body in g.all_battlefield():
		if before.has(body.id):
			var lost: Vector2i = Vector2i(before[body.id]) - Vector2i(body.cur_power, body.cur_toughness)
			if lost.x > 0 or lost.y > 0:
				out[body.id] = lost
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return out


## "UNTAP <NAME>?" for a weapon of all creatures, by the same comparison:
## the creatures that hold its bonus now, ours against theirs (a body that
## lives only by it counts whole). Kept tapped while ours gain more;
## untapped when theirs do, when it holds nothing, or when the table as it
## now stands would gain clearly more from a fresh activation ([constant
## MOVE_MARGIN]) and our lands pay for it.
static func _global_untap(g: MtgGame, pilot, weapon: CardInstance, index: int) -> int:
	var pid: int = pilot.pid
	var held := _held_bonuses(g, weapon)
	if held.is_empty():
		return 0
	var keep := 0.0
	for id in held:
		var body := g.find_instance(int(id))
		if body == null:
			continue
		var lost: Vector2i = held[id]
		var worth := _lift(body, lost, true)
		if body.cur_toughness - lost.y <= maxi(body.damage, 0):
			worth += float(pilot._own_value(g, body)) if body.controller_id == pid \
				else float(pilot._victim_value(g, body))
		keep += worth if body.controller_id == pid else -worth
	if keep <= 0.0:
		return 0
	var lands := 0
	for perm in g.players[pid].battlefield:
		if perm.is_land() and not perm.phased_out:
			lands += 1
	var bonus := _global_bonus(weapon, index)
	if lands >= weapon.cur_activated_abilities[index].cost.mana_value() \
			and _side_lift(g, pid, bonus) - _side_lift(g, g.opponent_of(pid), bonus) > keep + MOVE_MARGIN:
		return 0
	return 1


## The creature a tapped weapon arms now (the engine's own question of the
## untap step, [method MtgGame._is_sustaining], and the object its memory
## names); null when it arms none.
static func _held_by(g: MtgGame, weapon: CardInstance) -> CardInstance:
	if not g._is_sustaining(weapon):
		return null
	var id := -1
	if weapon.memory.has("holding"):
		id = int(weapon.memory["holding"])
	else:
		for key in weapon.memory:
			var row: Variant = weapon.memory[key]
			if String(key).ends_with("held") and row is Array and not (row as Array).is_empty() \
					and row[0] is int:
				id = int(row[0])
	var held := g.find_instance(id) if id >= 0 else null
	if held == null or held.zone != Mtg.Zone.BATTLEFIELD or not held.is_creature():
		return null
	return held


## "UNTAP <NAME>?" ([method MtgGame._untap_step]'s two lines, "Untap
## <name>." / "Don't untap.") for a weapon of ours: 0 untap, 1 keep it
## tapped, -1 the engine's hint (it keeps what arms something). Untapped
## — the bonus ends, the weapon is free again — when the creature it arms
## is no longer ours, or when another of ours would carry it better by
## [constant MOVE_MARGIN] and our lands pay for the move; never when the
## creature lives by the bonus.
static func untap_answer(g: MtgGame, pilot, options: Array) -> int:
	if options.size() != 2 or String(options[1]) != "Don't untap.":
		return -1
	var label := String(options[0])
	if not label.begins_with("Untap ") or not label.ends_with("."):
		return -1
	var card_name := label.substr(6, label.length() - 7)
	var pick := -2
	for perm in g.players[pilot.pid].battlefield:
		if not perm.tapped or perm.phased_out or perm.data.card_name != card_name \
				or not perm.data.may_skip_untap or perm.cur_abilities_silenced:
			continue
		var one := _weapon_untap(g, pilot, perm)
		if one < 0 or (pick != -2 and pick != one):
			return -1   # no weapon, or two of a name that differ: the hint
		pick = one
	return maxi(pick, -1)


static func _weapon_untap(g: MtgGame, pilot, weapon: CardInstance) -> int:
	var index := weapon_index(weapon)
	if index < 0:
		var everyone := global_weapon_index(weapon)
		return _global_untap(g, pilot, weapon, everyone) if everyone >= 0 else -1
	var held := _held_by(g, weapon)
	if held == null:
		return -1
	var ability: ActivatedAbility = weapon.cur_activated_abilities[index]
	var pump := _pump_of(weapon.data, ability)
	var bonus := Vector2i(int(pump[0]), int(pump[1]))
	if held.controller_id != pilot.pid:
		return 0
	if held.cur_toughness - bonus.y <= held.damage:
		return 1
	var spec := _weapon_spec(ability)
	if spec == null:
		return -1
	var lands := 0
	for perm in g.players[pilot.pid].battlefield:
		if perm.is_land() and not perm.phased_out:
			lands += 1
	if lands < ability.cost.mana_value():
		return -1
	var best := _best_carrier(g, pilot, weapon, spec, bonus)
	if best != null and best != held and _carrier_worth(pilot, best, bonus) \
			> _carrier_worth(pilot, held, bonus, true) + MOVE_MARGIN:
		return 0
	return -1


# -------------------------------------- the damage our own creature wants --

## What one +1/+1 counter is worth (a point of power and one of toughness).
const GROWTH_WORTH := 2.0

static var _gain_lines: Dictionary = {}


## Does [param inst] gain from damage it lives through — a live trigger of
## its own, "Whenever this creature (its name) is dealt damage, put a
## +1/+1 counter on it" (Fungusaur)?
static func gains_from_damage(inst: CardInstance) -> bool:
	for trigger in inst.cur_triggered_abilities:
		if trigger.listens(Mtg.EventType.WAS_DEALT_DAMAGE) \
				and _gain_line(String(trigger.text), inst.data.card_name):
			return true
	return false


static func _gain_line(text: String, card_name: String) -> bool:
	var key := card_name + "|" + text
	_makers_lock.lock()
	var known: Variant = _gain_lines.get(key)
	_makers_lock.unlock()
	if known != null:
		return known
	var line := text.to_lower()
	var found: bool = (line.begins_with("whenever this creature is dealt damage, put ") \
			or line.begins_with("whenever %s is dealt damage, put " % card_name.to_lower())) \
		and line.contains("+1/+1 counter") and not line.contains("-1/-1") \
		and not line.contains("sacrifice")
	_makers_lock.lock()
	_gain_lines[key] = found
	_makers_lock.unlock()
	return found


## THE PING AT OUR OWN CREATURE — a line of [method one_turn_option] for a
## repeatable damage ability ({T} or mana, nothing given up) the older
## reading aims at their creatures and their face only (null: that reading
## stands). When it has no kill ([method AiPlayer._best_victim]) and their
## life is not in its reach (three shots of it), the damage goes to a
## creature of ours that gains from damage ([method gains_from_damage])
## and lives through it with the damage it already carries — at their end
## step, combat over and our untap next; a pilot that holds nothing for
## their turn does it after its own combat. The engine says whether it
## grows: the activation is forecast under the search journal
## ([method _ping_forecast]), so a table that punishes the damage
## (Repercussion, a doubling) answers for itself.
static func ping_option(g: MtgGame, pilot, inst: CardInstance, index: int,
		moment: String) -> Variant:
	if not g.has_trigger_listener(Mtg.EventType.WAS_DEALT_DAMAGE) or not g.stack.is_empty():
		return null
	var pid: int = pilot.pid
	if moment == "SINK":
		if g.active_player == pid or g.current_step() != Mtg.Step.END:
			return null
	elif moment == "MAIN":
		if pilot.profile.holds_instants or g.active_player != pid \
				or g.current_step() != Mtg.Step.MAIN2:
			return null
	else:
		return null
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	if ability.sacrifice_cost or ability.cost.has_x or ability.discard_cost > 0 \
			or ability.random_discard_cost > 0 or ability.counter_cost_kind != "" \
			or ability.sacrifice_filter.is_valid():
		return null
	var gainers: Array[CardInstance] = []
	for body in g.players[pid].battlefield:
		if body != inst and body.is_creature() and not body.phased_out \
				and not body.cur_triggered_abilities.is_empty() and gains_from_damage(body):
			gainers.append(body)
	if gainers.is_empty():
		return null
	var intent := EffectIntent.read(ability.effects, inst.data.card_name)
	if intent.damage <= 0 or intent.target_spec == null or intent.self_damage > 0 \
			or intent.removes or intent.bounces:
		return null
	if pilot._sacrifice_price(g, inst, ability) > 0.0:
		return null
	if pilot._best_victim(g, inst, intent, 0) != null:
		return null   # a kill is the better shot
	var foe := g.opponent_of(pid)
	if pilot._spec_allows_player(intent.target_spec, g, inst, foe) \
			and g.players[foe].life <= intent.damage * 3:
		return null   # their life is in reach: the face
	var best: CardInstance = null
	for body in gainers:
		var ref := TargetRef.card(body)
		if body.cur_toughness - body.damage <= intent.damage \
				or not intent.target_spec.is_legal(g, ref, inst) \
				or pilot._aims_at_own_fragile(g, [ref]):
			continue
		if best != null and Evaluator.permanent_value(body, pilot.profile) \
				<= Evaluator.permanent_value(best, pilot.profile):
			continue
		if _ping_forecast(g, pilot, inst, index, ref, body):
			best = body
	if best == null:
		return null
	return {"value": GROWTH_WORTH, "targets": [TargetRef.card(best)], "bar": pilot.ABILITY_BAR_SINK}


## One activation aimed at [param body], forecast as [method
## _evasion_forecast] forecasts: is the creature still ours on the table
## with more +1/+1 counters than before, and our life what it was?
static func _ping_forecast(g: MtgGame, pilot, inst: CardInstance, index: int,
		ref: TargetRef, body: CardInstance) -> bool:
	var pid: int = pilot.pid
	var me := g.players[pid]
	var counters := int(body.counters.get("+1/+1", 0))
	var life: int = me.life
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	var seats: Array[DecisionAgent] = [DecisionAgent.new(), DecisionAgent.new()]
	seats[pid] = pilot
	g.agents = seats
	for color in [1, 2, 4, 8, 16, 32]:
		me.mana_pool.add(color, 60)
	var depth := g.stack.size()
	var step := g.current_step()
	var grows := false
	if g.activate_ability(pid, inst, index, [ref], 0) == "":
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		grows = not stuck and not g.game_over and g.stack.size() <= depth \
			and g.current_step() == step and body.zone == Mtg.Zone.BATTLEFIELD \
			and body.controller_id == pid and me.life >= life \
			and int(body.counters.get("+1/+1", 0)) > counters
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return grows


# ----------------------------------------- the body kept home under a flip --

## UNDER A FLIP OF OUR OWN PERMANENTS ([method OwnGoal.flips]: "untaps each
## tapped … and taps each untapped …" at our upkeep) a body kept home
## untapped is tapped through our next turn and their turn after it: it
## buys one block and pays two attacks and a block. A body that attacks
## is back untapped at our upkeep and attacks again. So a body of ours the
## declaration left home goes too — a line of [method under_locks] —
## unless a blocker over there kills it, its {T} is what it is kept for,
## or the block it stays for is worth it: their bodies that swing back
## ([method swings_back]: the ones tapped now) are lethal without it and
## not with it, or its block saves more life than its two swings take.
static func _under_flip(g: MtgGame, pilot, attackers: Array, defender: int) -> Array:
	var pid: int = pilot.pid
	if not g.players[pid].skips_untap_step or not OWN_GOAL.flips(g, pid):
		return attackers
	var out := attackers.duplicate()
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, defender)
	var life: int = g.players[pid].life
	for body in pilot._attack_candidates(g, defender):
		if out.has(body.id) or body.cur_power <= 0 or body.has_keyword(Mtg.Keyword.VIGILANCE) \
				or not body.cur_attack_costs.is_empty() or body.cur_attack_land_sacrifices > 0 \
				or not body.cur_mana_abilities.is_empty() or fleeting(g, body) != STAYS:
			continue
		var works := false
		for ability in body.cur_activated_abilities:
			if ability.tap_cost:
				works = true
		if works:
			continue
		var met := false
		for blocker in blockers:
			if not blocker.phased_out \
					and CombatState.block_illegality(g, blocker, body, defender, true, pid) == "" \
					and pilot._dies_to(g, body, blocker):
				met = true
				break
		if met:
			continue
		var home := _crack_back(g, pilot, out)
		out.append(body.id)
		var away := _crack_back(g, pilot, out)
		if (away >= life and home < life) or away - home > 2 * body.cur_power:
			out.erase(body.id)
	return out


## What their bodies that swing back next turn land on us when the bodies
## in [param away] have attacked (and are tapped): each of theirs, the
## hardest first, met by the first untapped body of ours that may block
## it — a count, not a search.
static func _crack_back(g: MtgGame, pilot, away: Array) -> int:
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	var swingers: Array[CardInstance] = []
	for inst in g.players[foe].battlefield:
		if inst.is_creature() and not inst.phased_out and inst.cur_power > 0 \
				and swings_back(g, pilot, inst, 1 if pilot._could_attack_next_turn(g, inst, pid) else 0) == 1:
			swingers.append(inst)
	if swingers.is_empty():
		return 0
	swingers.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.cur_power > b.cur_power)
	var home: Array[CardInstance] = []
	for body in g.players[pid].battlefield:
		if body.is_creature() and not body.tapped and not body.phased_out \
				and (not away.has(body.id) or body.has_keyword(Mtg.Keyword.VIGILANCE)):
			home.append(body)
	var through := 0
	for swinger in swingers:
		var stopper: CardInstance = null
		for body in home:
			if CombatState.block_illegality(g, body, swinger, pid, true, foe) == "":
				stopper = body
				break
		if stopper == null:
			through += swinger.cur_power
			continue
		home.erase(stopper)
		if swinger.has_keyword(Mtg.Keyword.TRAMPLE):
			through += maxi(swinger.cur_power - maxi(stopper.cur_toughness - stopper.damage, 0), 0)
	return through


# ------------------------------------------------- which shield is spent --

## What a card drawn by the other side costs us.
const CARD_WORTH := 3.0


## "WHICH REGENERATION SHIELD?" ([method MtgGame.destroy], CR 616.1) for a
## creature of ours — a line of [method answer]: each shield is read off
## the label the engine gives it. A rider that grows the creature ("put a
## +1/+1 counter on it") is the shield to use; a plain one ("nothing
## more") is spent before one whose rider costs us — a card for them
## ("opponent may draw", [constant CARD_WORTH]), a -1/-1 counter (the
## creature itself when that is its last toughness), the creature ("<their
## name> gains control of it"; our own name there costs nothing) — and of
## two that cost, the cheaper. -1 when a label says something this does
## not read, or nothing tells the shields apart: the hint.
static func shield_pick(g: MtgGame, pilot, options: Array, hint: int) -> int:
	var pid: int = pilot.pid
	var body: CardInstance = null
	var several := false
	for inst in g.players[pid].battlefield:
		if inst.regeneration_shields == options.size() and not inst.regeneration_draws.is_empty():
			several = body != null
			body = inst
	if several:
		body = null
	var mine := String(g.players[pid].player_name).to_lower()
	if mine == String(g.players[g.opponent_of(pid)].player_name).to_lower():
		mine = ""   # two seats of one name: whose the control rider names is not read
	var best := -1
	var best_worth := 0.0
	var differ := false
	for i in options.size():
		var worth := _shield_worth(String(options[i]).to_lower(), mine, body)
		if is_nan(worth):
			return -1
		if best >= 0 and not is_equal_approx(worth, best_worth):
			differ = true
		if best < 0 or worth > best_worth or (is_equal_approx(worth, best_worth) and i == hint):
			best = i
			best_worth = worth
	return best if differ else -1


## What using the shield of [param label] (lower case) is worth to its
## creature's controller beside a plain one's 0.0; NAN for a label this
## does not read.
static func _shield_worth(label: String, mine: String, body: CardInstance) -> float:
	if not label.begins_with("regenerate"):
		return NAN
	var cut := label.find(";")
	var rider := "" if cut < 0 else label.substr(cut + 1).strip_edges()
	if rider == "" or rider == "nothing more" or label == "regenerate without a draw":
		return 0.0
	if rider.contains("+1/+1 counter"):
		return GROWTH_WORTH
	if rider.contains("-1/-1 counter"):
		if body != null and body.cur_toughness <= 1:
			return -Evaluator.permanent_value(body, null) - GROWTH_WORTH
		return -GROWTH_WORTH
	if rider.ends_with("gains control of it"):
		if mine == "":
			return NAN
		if rider == mine + " gains control of it":
			return 0.0
		return -100.0
	if rider.contains("may draw"):
		return -CARD_WORTH
	return NAN


## The engine's questions this file answers for [method
## AiPlayer.answer_option]: which regeneration shield a destruction uses
## ([method shield_pick]) and whether a weapon untaps ([method
## untap_answer]). -1: not one of them, or no opinion.
static func answer(g: MtgGame, pilot, prompt: String, options: Array, hint: int) -> int:
	if prompt == RegenerationHold.PROMPT:
		return shield_pick(g, pilot, options, hint)
	if options.size() == 2 and prompt.begins_with("Untap "):
		return untap_answer(g, pilot, options)
	return -1


# ------------------------------------------------------ the plain breath --

## THE BREATH ON EVERY RUNG (a player's report, 2026-11-30: *"On the
## Magician difficulty level ... they never attack and pump with the 0/1
## pumpable creatures such as Killer Bees and Carrion Ants"*). Does
## [param profile] judge a creature of its own whose own ability pumps it
## for mana ("{G}: This creature gets +1/+1 until end of turn.") at the
## size its spare mana reaches when an attack or a block is declared, and
## buy the breaths that declaration was priced with once the blocks are
## known? The full reading ([member AiProfile.pumps_to_attack], Sorcerer
## and Wizard) or the plain one ([member AiProfile.breathes_plainly],
## Apprentice and Magician, under [member AiProfile.forecasts_tactics]):
## the same probe ([method AiPlayer._attack_choice_once_pumped], [method
## AiPlayer._block_choice_once_pumped]), the same one pool split and
## spent as planned, the same reserve (the second main phase's cast, the
## held instant), the per-turn cap and Dragon Whelp's fuse — without the
## burn spell answered by a breath and the breath an aura sells. With
## neither, a body with no power is a 0/1 at both declarations and never
## swings, as it was.
static func breathes(profile: AiProfile) -> bool:
	return profile.pumps_to_attack or (profile.breathes_plainly and profile.forecasts_tactics)


## The breaths of a declared combat for a pilot that holds no instants —
## [method AiPlayer.act] never reaches [method AiPlayer._respond_action]
## for it, which is where every other rung buys them: a breath that wins
## or saves a fight, the plan's share first ([method
## AiPlayer._combat_self_pumps]), then one into an unblocked attacker
## ([method _free_breath]). One activation per call, and only with
## nothing on the stack, so each breath has resolved before the next is
## priced. "" when there is none to buy.
static func breathe(g: MtgGame, pilot) -> String:
	if not breathes(pilot.profile) or g.current_step() != Mtg.Step.DECLARE_BLOCKERS \
			or g.combat.attackers.is_empty() or not g.stack.is_empty():
		return ""
	var fought: String = pilot._combat_self_pumps(g)
	if fought != "":
		return fought
	return _free_breath(g, pilot)


## One breath into an unblocked attacker of ours — the firebreathing of
## [method AiPlayer._offensive_combat_response], which the pilot that
## holds no instants never reaches, with nothing else that routine casts:
## every point of power is a point of damage, bought with mana nothing
## else is kept for ([method AiPlayer._pump_reserve]) unless the breaths
## in reach are the game; and the breath a per-turn cap or a fuse forbids
## ([method AiPlayer._activations_left]: Dragon Whelp's fourth) only when
## they are.
static func _free_breath(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	if g.active_player != pid or g.combat_damage_prevented:
		return ""
	var life: int = g.players[g.opponent_of(pid)].life
	var through := 0
	var free: Array[CardInstance] = []
	for id in g.combat.attackers:
		var attacker := g.find_instance(int(id))
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD \
				or attacker.controller_id != pid:
			continue
		if not g.combat.was_blocked(g.combat.band_of(int(id))):
			through += attacker.cur_power
			free.append(attacker)
	var pumps: Array = []   # the breaths first, and the mana only if there are any
	for attacker in free:
		var pump: Dictionary = pilot._self_pump_of(g, attacker)
		if not pump.is_empty():
			pump["body"] = attacker
			pumps.append(pump)
	if pumps.is_empty():
		return ""
	var sources: Array = pilot._mana_sources(g)
	if sources.is_empty():
		return ""
	var kept: ManaCost = pilot._pump_reserve(g, sources)
	for pump in pumps:
		var attacker: CardInstance = pump["body"]
		var source: CardInstance = pump["source"]
		var index := int(pump["index"])
		var ability: ActivatedAbility = pump["ability"]
		var lethal: bool = through < life and pilot._pumps_are_lethal(g, source, ability,
			sources, through, Vector2i(pump["bonus"]).x)
		if pilot._activations_left(g, source, index) == 0 and not lethal:
			continue
		var extra: int = pilot._ability_extra(g, pid, source, ability)
		if kept != null and not lethal and pilot._plan_taps_from(sources,
				pilot._combined_cost(ability.cost, kept), extra).is_empty():
			continue
		if not pilot._plan_and_pay(g, ability.cost, extra):
			continue
		if g.activate_ability(pid, source, index, []) == "":
			return "firebreathing on %s" % attacker.data.card_name
	return ""


# ------------------------------------------------- the damage that comes back --

## THE DAMAGE THAT COMES BACK (finding 2026-12-01: a Flesh Reaver at four
## life attacked, and blocked, its own pilot to death on every rung). A
## creature of ours whose printed trigger turns its combat into damage to
## its controller:
##  * "Whenever this creature deals damage to a creature or opponent, this
##    creature deals that much damage to you." (Flesh Reaver), "Whenever
##    this creature deals damage, you lose that much life." (Emberwilde
##    Caliph) — what it deals comes back;
##  * "Whenever this creature deals damage to a creature, this creature
##    deals 3 damage to that creature's controller and 3 damage to you."
##    (Bellowing Fiend) — a fixed amount when it hits a creature;
##  * "Whenever this creature is dealt damage, it deals that much damage to
##    you." (Jackal Pup) — what it is dealt comes back.
## The attack keeps such a body home when what comes back would kill the
## pilot and the attack does not win first (their life is gone before the
## trigger resolves) — [method reflect_attacks], beside [method
## under_locks] in [method AiPlayer._declare_attacks]; the block takes such
## a body out when what comes back, with what gets through, would kill the
## pilot and taking it out leaves less — [method reflect_blocks], a line of
## [method AiPlayer._declare_blocks]. Read off the printed line (the
## trigger's own text), never a name; behind [member
## AiProfile.forecasts_tactics]. A table with no such body asks nothing
## past one pass over our creatures' triggers.

## The reflection [param inst] prints: `{dealt: bool, fixed: int, taken:
## bool, creature: bool, player: bool}` — what it deals comes back
## (dealt), a fixed amount comes back (fixed), what it is dealt comes back
## (taken); creature/player: whom its hit must reach for dealt/fixed. `{}`
## when it prints none.
static func reflect_of(inst: CardInstance) -> Dictionary:
	if inst == null or inst.cur_triggered_abilities.is_empty():
		return {}
	var own := inst.data.card_name.to_lower()
	for trigger in inst.cur_triggered_abilities:
		var line := String(trigger.text).to_lower().replace("’", "'")
		var subject := ""
		for who in ["whenever this creature ", "whenever %s " % own]:
			if line.begins_with(who):
				subject = who
				break
		if subject == "":
			continue
		var rest := line.substr(subject.length())
		if rest.begins_with("is dealt damage") and rest.contains("that much damage to you"):
			return {"dealt": false, "fixed": 0, "taken": true, "creature": true, "player": true}
		if not rest.begins_with("deals damage") and not rest.begins_with("deals combat damage"):
			continue
		var head := rest.get_slice(",", 0)
		var creature := not head.contains(" to a") or head.contains("creature")
		var player := not head.contains(" to a") or head.contains("opponent") or head.contains("player")
		var tail := rest.substr(head.length())
		if tail.contains("that much damage to you") or tail.contains("you lose that much life"):
			return {"dealt": true, "fixed": 0, "taken": false, "creature": creature, "player": player}
		var fixed := _fixed_back(tail)
		if fixed > 0:
			return {"dealt": false, "fixed": fixed, "taken": false, "creature": creature, "player": player}
	return {}


## Built as the script loads, never on a first ask (2026-12-06): the Deck
## Lab's worker threads ask together, and one thread assigning a static
## while another reads it crashes (`card_combos.gd`'s ALL_RECIPES note).
## Reads alone are safe.
static var _fixed_rx: RegEx = RegEx.create_from_string("(\\d+) damage to you\\b")


## "... and 3 damage to you" / "deals 3 damage to you": the 3.
static func _fixed_back(tail: String) -> int:
	var found := _fixed_rx.search(tail)
	return found.get_string(1).to_int() if found != null else 0


## What comes back to the pilot when [param body] meets [param foe] in
## combat (a blocker of [param body], or the attacker it blocks), or —
## [param foe] null — when it hits the player. [param reflect] is [method
## reflect_of]'s.
static func _back_from(reflect: Dictionary, body: CardInstance, foe: CardInstance) -> int:
	if reflect.is_empty():
		return 0
	if bool(reflect["taken"]):
		return maxi(foe.cur_power, 0) if foe != null else 0
	if body.cur_power <= 0 or not bool(reflect["creature" if foe != null else "player"]):
		return 0
	return body.cur_power if bool(reflect["dealt"]) else int(reflect["fixed"])


## [param attackers] (ids), our declaration, less the bodies whose combat
## would kill the pilot by what comes back — unless the attack wins first.
## The worst a body can meet is read: what it deals whether blocked or
## not, the biggest blocker that may block it for what it is dealt.
## Campaign 1202: what a body is dealt comes back once per BLOCKER, not
## once per body — one Grizzly Bears blocks one Jackal Pup, so two Pups
## into it send back 2, not 4 ([method _taken_back]); and the attack's own
## toll ([method attack_toll_of], Hasran Ogress) is paid first, before any
## combat damage, so "the attack wins first" never saves the pilot from it
## ([method _toll_cut]).
static func reflect_attacks(g: MtgGame, pilot, attackers: Array, defender: int) -> Array:
	if not pilot.profile.forecasts_tactics or attackers.is_empty():
		return attackers
	var life: int = g.players[pilot.pid].life
	var tolled := _toll_cut(g, pilot, attackers)
	attackers = tolled["out"]
	life -= int(tolled["unpaid"])
	var back := {}   # id -> what comes back at worst (the taken bodies: alone)
	var taken := {}   # id -> [method reflect_of] of a body that sends back what it is dealt
	var bodies: Array[CardInstance] = []
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, defender)
	for id in attackers:
		var body := g.find_instance(int(id))
		if body == null:
			continue
		bodies.append(body)
		var reflect := reflect_of(body)
		if reflect.is_empty() or pilot._must_attack(body):
			continue   # a requirement attacks whatever comes back
		var worst := _back_from(reflect, body, null)
		for blocker in blockers:
			if CombatState.block_illegality(g, blocker, body, defender, true, pilot.pid) == "":
				worst = maxi(worst, _back_from(reflect, body, blocker))
		if worst > 0:
			back[body.id] = worst
			if bool(reflect["taken"]):
				taken[body.id] = reflect
	if back.is_empty():
		return attackers
	var total := _reflect_total(g, pilot, back, taken, blockers, defender)
	if total < life:
		return attackers
	if pilot._damage_through_blocks(g, bodies, blockers, defender) >= pilot._life_to_deal(g, defender):
		return attackers   # they are gone before anything comes back
	var out := attackers.duplicate()
	while total >= life and not back.is_empty():
		var worst_id := -1
		var worst_left := 0
		for id in back:
			var kept: Dictionary = back.duplicate()
			kept.erase(id)
			var left := _reflect_total(g, pilot, kept, taken, blockers, defender)
			if worst_id < 0 or left < worst_left \
					or (left == worst_left and int(back[id]) > int(back[worst_id])):
				worst_id = int(id)
				worst_left = left
		total = worst_left
		back.erase(worst_id)
		out.erase(worst_id)
	return out


## What comes back at worst from the bodies in [param back] (id -> each
## alone): the others' own worsts, and for the bodies in [param taken]
## what the blockers can deal them ([method _taken_back]).
static func _reflect_total(g: MtgGame, pilot, back: Dictionary, taken: Dictionary,
		blockers: Array[CardInstance], defender: int) -> int:
	var total := 0
	var hit: Array[CardInstance] = []
	for id in back:
		if taken.has(id):
			hit.append(g.find_instance(int(id)))
		else:
			total += int(back[id])
	return total + _taken_back(g, pilot, hit, blockers, defender)


## What the blockers can deal [param bodies] (each sends back what it is
## dealt): every blocker that may legally block one of them, once — a
## blocker blocks one attacker, and two on one body send back both hits.
static func _taken_back(g: MtgGame, pilot, bodies: Array[CardInstance],
		blockers: Array[CardInstance], defender: int) -> int:
	if bodies.is_empty():
		return 0
	var total := 0
	for blocker in blockers:
		for body in bodies:
			if CombatState.block_illegality(g, blocker, body, defender, true, pilot.pid) == "":
				total += maxi(blocker.cur_power, 0)
				break
	return total


## THE ATTACK'S OWN TOLL (campaign 1202: a Hasran Ogress at three life
## attacked its own pilot to death on every rung). An attack trigger of the
## body that deals N damage to its controller or makes it lose N life,
## "unless you pay {C}" or not: `{damage: N, cost: ManaCost or null}`, `{}`
## when it prints none. Read off the printed line, never a name.
static func attack_toll_of(inst: CardInstance) -> Dictionary:
	if inst == null or inst.cur_triggered_abilities.is_empty():
		return {}
	var own := inst.data.card_name.to_lower()
	for trigger in inst.cur_triggered_abilities:
		var line := String(trigger.text).to_lower().replace("’", "'")
		if not line.begins_with("whenever this creature attacks") \
				and not line.begins_with("whenever %s attacks" % own):
			continue
		var amount := _fixed_back(line)
		if amount <= 0:
			amount = _lost_life(line)
		if amount <= 0:
			continue
		var cost: ManaCost = null
		var at := line.find("unless you pay {")
		if at >= 0:
			var price := line.substr(at + "unless you pay ".length())
			var end := price.rfind("}")
			if end < 0:
				continue
			cost = ManaCost.parse(price.substr(0, end + 1).to_upper())
		return {"damage": amount, "cost": cost}
	return {}


## Built as the script loads ([member _fixed_rx]'s note).
static var _lost_rx: RegEx = RegEx.create_from_string("\\byou lose (\\d+) life\\b")


## "you lose 2 life": the 2.
static func _lost_life(line: String) -> int:
	var found := _lost_rx.search(line)
	return found.get_string(1).to_int() if found != null else 0


## [param attackers] less the tolled bodies whose tolls, left unpaid by the
## mana open (the attackers' own mana sources left out), would take the
## pilot's last life — the biggest toll first, a requirement never:
## `{out: Array, unpaid: int}`, unpaid the toll still due.
static func _toll_cut(g: MtgGame, pilot, attackers: Array) -> Dictionary:
	var tolls := {}   # id -> attack_toll_of
	for id in attackers:
		var toll := attack_toll_of(g.find_instance(int(id)))
		if not toll.is_empty():
			tolls[int(id)] = toll
	if tolls.is_empty():
		return {"out": attackers, "unpaid": 0}
	var life: int = g.players[pilot.pid].life
	var out := attackers.duplicate()
	var unpaid := _unpaid_tolls(g, pilot, out, tolls)
	while unpaid >= life:
		var drop := -1
		for id in tolls:
			if not out.has(id) or pilot._must_attack(g.find_instance(id)):
				continue
			if drop < 0 or int(tolls[id]["damage"]) > int(tolls[drop]["damage"]):
				drop = id
		if drop < 0:
			break
		out.erase(drop)
		unpaid = _unpaid_tolls(g, pilot, out, tolls)
	return {"out": out, "unpaid": unpaid}


## The tolls of [param tolls] among [param out] the open mana does not
## pay — the biggest paid first (the engine asks each in turn and the
## pilot pays what it can).
static func _unpaid_tolls(g: MtgGame, pilot, out: Array, tolls: Dictionary) -> int:
	var ids: Array = []
	for id in tolls:
		if out.has(id):
			ids.append(id)
	if ids.is_empty():
		return 0
	ids.sort_custom(func(a: int, b: int) -> bool:
		return int(tolls[a]["damage"]) > int(tolls[b]["damage"]) \
			or (int(tolls[a]["damage"]) == int(tolls[b]["damage"]) and a < b))
	var sources: Array = pilot._mana_sources(g).filter(func(row: Array) -> bool:
		var source: CardInstance = row[0]
		return source == null or not out.has(source.id) \
			or source.has_keyword(Mtg.Keyword.VIGILANCE))
	var paid: ManaCost = null
	var unpaid := 0
	for id in ids:
		var cost: ManaCost = tolls[id]["cost"]
		if cost != null:
			var both: ManaCost = cost if paid == null else pilot._combined_cost(paid, cost)
			if pilot._cost_is_free(both) or not pilot._plan_taps_from(sources, both, 0).is_empty():
				paid = both
				continue
		unpaid += int(tolls[id]["damage"])
	return unpaid


## THE TOLL FOR STAYING HOME (campaign 1202: Erg Raiders at two life kept
## home against a blocker, and its own end step killed the pilot). "At the
## beginning of your end step, if this creature didn't attack this turn,
## it deals N damage to you [unless it came under your control this
## turn]": the N [param inst] would deal tonight if it stays home, or 0.
## Read off the printed line, never a name.
static func home_toll_of(inst: CardInstance) -> int:
	if inst == null or inst.attacked_this_turn or inst.cur_triggered_abilities.is_empty():
		return 0
	for trigger in inst.cur_triggered_abilities:
		if trigger.event_type != Mtg.EventType.END_STEP_START:
			continue
		var line := String(trigger.text).to_lower().replace("’", "'")
		if not line.contains("didn't attack this turn") and not line.contains("did not attack this turn"):
			continue
		if line.contains("came under your control this turn") and inst.summoning_sick:
			continue   # the engine's own proxy for "came under your control"
		var amount := _fixed_back(line)
		if amount <= 0:
			amount = _lost_life(line)
		if amount > 0:
			return amount
	return 0


## Must [param inst] attack so the stay-home tolls of ours ([method
## home_toll_of]) leave the pilot alive tonight? The bodies that can attack
## go biggest toll first until what is left is survivable; a legal attack
## beats a certain loss.
static func home_toll_is_lethal(g: MtgGame, pilot, inst: CardInstance) -> bool:
	if home_toll_of(inst) <= 0:
		return false
	var pid: int = pilot.pid
	var life: int = g.players[pid].life
	var total := 0
	var sendable: Array = []   # [toll, id]
	var defender := g.opponent_of(pid)
	for body in g.players[pid].battlefield:
		if not body.is_creature() or body.phased_out:
			continue
		var toll := home_toll_of(body)
		if toll <= 0:
			continue
		total += toll
		if body == inst or (not body.tapped \
				and CombatState.attack_illegality(g, body, defender) == ""):
			sendable.append([toll, body.id])
	if total < life:
		return false
	sendable.sort_custom(func(a: Array, b: Array) -> bool:
		return int(a[0]) > int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1]) < int(b[1])))
	for row in sendable:
		if total < life:
			break
		if int(row[1]) == inst.id:
			return true
		total -= int(row[0])
	return false


## [param plan] (blocker id -> attacker id), our block declaration against
## [param attackers], less the blocks of ours whose hit comes back when
## what gets through and what comes back would kill the pilot: each such
## block is taken out while taking it out leaves less, the most first.
static func reflect_blocks(g: MtgGame, pilot, attackers: Array[CardInstance],
		plan: Dictionary) -> Dictionary:
	if not pilot.profile.forecasts_tactics or plan.is_empty():
		return plan
	var reflects := {}
	for blocker_id in plan:
		var body := g.find_instance(int(blocker_id))
		var reflect := reflect_of(body)
		if not reflect.is_empty():
			reflects[int(blocker_id)] = reflect
	if reflects.is_empty():
		return plan
	var life: int = g.players[pilot.pid].life
	var out := plan.duplicate()
	var total := _blocked_cost(g, pilot, attackers, out, reflects)
	while total >= life:
		var best_id := -1
		var best := total
		for blocker_id in reflects:
			if not out.has(blocker_id):
				continue
			var attacker_id: Variant = out[blocker_id]
			out.erase(blocker_id)
			var left := _blocked_cost(g, pilot, attackers, out, reflects)
			out[blocker_id] = attacker_id
			if left < best:
				best = left
				best_id = int(blocker_id)
		if best_id < 0:
			break
		out.erase(best_id)
		total = best
	return out


## What the pilot loses to [param plan]: the damage that gets through
## ([method damage_through]) and what comes back to it from its blockers
## in [param reflects] (blocker id -> [method reflect_of]).
static func _blocked_cost(g: MtgGame, pilot, attackers: Array[CardInstance], plan: Dictionary,
		reflects: Dictionary) -> int:
	var total := damage_through(g, pilot, attackers, plan)
	for blocker_id in reflects:
		if not plan.has(blocker_id):
			continue
		var body := g.find_instance(int(blocker_id))
		var attacker := g.find_instance(int(plan[blocker_id]))
		if body != null and attacker != null:
			total += _back_from(reflects[blocker_id], body, attacker)
	return total
