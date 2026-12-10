extends CardScript
## Earthbind — {R} — Enchantment — Aura — (2ed, common)
## Oracle: Enchant creature
##         When this Aura enters, if enchanted creature has flying, this
##         Aura deals 2 damage to that creature and this Aura gains
##         "Enchanted creature loses flying."
##
## Implementation: an "intervening if" trigger (CR 603.4): the condition
## "if enchanted creature has flying" is checked BOTH when the Aura enters
## (the trigger condition below — an Earthbind landing on a grounded
## creature never triggers at all, nothing goes on the stack) AND again as
## the ability resolves (_shoot_it_down — a host that lost flying in
## response is spared). The Aura sees its host in its own arrival trigger
## because an Aura enters the battlefield already attached (CR 303.4a,
## MtgGame._put_on_battlefield's `host`). When it fires it deals its 2 and
## arms the Aura (its own memory), and a static then strips flying for as
## long as the Aura stays — a CR 613 LAYER 6 effect (`changing_abilities()`),
## applied in timestamp order, so a Flight cast after the Earthbind puts
## the wings back and one cast before it does not.
##
## THE 1997 WORDING IS A RULES FORK (RulesOptions.earthbind_always_grounds,
## on in the 1997 preset — rules campaign 2026-12-09). Duel.hlp prints
## "Enchanted creature loses flying" as a static ability of its own beside
## the trigger ("When Earthbind comes into play, if enchanted creature has
## flying, Earthbind deals 2 damage to that creature"): under it the static
## grounds whatever the Aura is on, armed or not — a creature that had no
## flying when Earthbind arrived and has it later (a copy of a flyer) loses
## it too. The 2 damage is the same under both wordings: the 1997 static
## grounds the host the moment the Aura is in play, so the trigger's "if
## enchanted creature has flying" asks whether it had flying before THIS
## Aura took it — the static names such a host ([method
## ContinuousEffects.lock_in], derived each recalculation) — as Duel.hlp's
## ruling has it: "Earthbind deals its damage only once when it comes into
## play and only if its target has flying at that time."


## The host this Earthbind's own loss of flying took flying from (1997
## wording): what the trigger's "if" reads as flying.
const GROUNDED := &"earthbind_grounded"


func build() -> CardData:
	return CardData.new("Earthbind", "{R}", Mtg.CardType.ENCHANTMENT) \
		.enchants(TargetSpec.creature()) \
		.static_ability(StaticAbility.new(_ground_it,
			"Enchanted creature loses flying.") \
			.changing_abilities()) \
		.triggered(TriggeredAbility.new(
			Mtg.EventType.ENTERS_BATTLEFIELD, _shoot_it_down,
			"When this Aura enters, if enchanted creature has flying, this Aura deals 2 damage to that creature and gains \"Enchanted creature loses flying.\"",
			_is_self)) \
		.oracle("Enchant creature\nWhen this Aura enters, if enchanted creature has flying, this Aura deals 2 damage to that creature and this Aura gains \"Enchanted creature loses flying.\"")


## The trigger condition: this Aura entering, AND its host has flying at
## that moment (CR 603.4 — "if" in the trigger condition is checked as the
## event happens; with a grounded host the ability does not trigger).
static func _is_self(game: MtgGame, source: CardInstance, event: GameEvent) -> bool:
	return event.data.get("instance") == source and _host_flies(game, source)


static func _host_flies(game: MtgGame, source: CardInstance) -> bool:
	if source.attached_to == -1:
		return false
	var host := game.find_instance(source.attached_to)
	return host != null and host.zone == Mtg.Zone.BATTLEFIELD \
		and (host.has_keyword(Mtg.Keyword.FLYING)
			or game.continuous.locked_in(source, GROUNDED, host))


static func _shoot_it_down(game: MtgGame, source: CardInstance, _event: GameEvent) -> void:
	# CR 603.4: checked again on resolution — a host that lost flying in
	# response is left alone.
	if not _host_flies(game, source):
		return
	var host := game.find_instance(source.attached_to)
	source.memory["armed"] = true
	game.recalculate()
	game.deal_damage(source, TargetRef.card(host), 2)


static func _ground_it(game: MtgGame, source: CardInstance) -> void:
	if source.attached_to == -1 \
			or not (source.memory.has("armed") or game.rules.earthbind_always_grounds):
		return
	var host := game.find_instance(source.attached_to)
	if host != null and host.zone == Mtg.Zone.BATTLEFIELD:
		if host.has_keyword(Mtg.Keyword.FLYING):
			game.continuous.lock_in(source, GROUNDED, host)
		host.cur_keywords.erase(Mtg.Keyword.FLYING)
