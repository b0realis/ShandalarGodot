extends RefCounted
## THE LIFE DAMAGE CANNOT TAKE (GitHub issue #44, 2026-12-31;
## [member AiProfile.forecasts_tactics]). "Damage that would reduce your life
## total to less than 1 reduces it to 1 instead": Ali from Cairo, Worship,
## the third such card of Alliances ([member MtgPlayer.min_life_from_damage]).
##
## A player at one life beside an Ali watched the computer attack turn after
## turn into bigger blockers for a kill that could not land, and hang a
## Weakness on one creature and a Terror on another while Ali stood there.
## Two readings were missing, and both are here:
##
##  * no damage is LETHAL to that player while the floor holds
##    ([method damage_to_win]), and what a hit is worth is the life it really
##    costs ([method MtgGame.damage_life_loss]) — nothing, at one life;
##  * the permanent that holds the floor is worth taking off the table, the
##    more the nearer they are to it ([method worth]) — by the table itself:
##    without it, is the floor gone? A Worship's last creature answers too.
##
## The computer's own floor is priced (it keeps its Ali), but it never counts
## on it to stay alive: the card can leave in response.

## No damage does it.
const NEVER := 1000000
## What the floor's holder is worth at one life, and at twenty or more.
const NEAR := 16.0
const FAR := 3.0
const FULL := 20.0


static func holds(g: MtgGame, seat: int) -> bool:
	var p := g.players[seat]
	return p.min_life_from_damage > 0 and p.life >= p.min_life_from_damage


## The damage that ends the game for [param seat]: its life, or
## [constant NEVER] while a floor of the OPPONENT's holds.
static func damage_to_win(g: MtgGame, pilot, seat: int) -> int:
	if seat != pilot.pid and pilot.profile.forecasts_tactics and holds(g, seat):
		return NEVER
	return g.players[seat].life


## What [param inst] is worth to its controller for holding their life up;
## 0.0 for everything else. Two of a kind share it: taking one leaves the
## other, and has to start somewhere.
static func worth(g: MtgGame, inst: CardInstance, profile: AiProfile) -> float:
	if profile == null or not profile.forecasts_tactics or inst.zone != Mtg.Zone.BATTLEFIELD \
			or inst.phased_out or not holds(g, inst.controller_id):
		return 0.0
	var p := g.players[inst.controller_id]
	var share := 1.0
	if g.value_without_permanent(inst, func() -> float: return float(p.min_life_from_damage)) > 0.0:
		var line := inst.data.oracle_text.to_lower()
		if not (line.contains("less than 1") or line.contains("life total below 1")):
			return 0.0
		share = 0.5
	return share * lerpf(NEAR, FAR, clampf(float(p.life - 1) / (FULL - 1.0), 0.0, 1.0))
