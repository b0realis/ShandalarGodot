extends RefCounted
## Game of Chaos's resolution: "Flip a coin. If you win the flip, you gain
## 1 life and target opponent loses 1 life, and you decide whether to flip
## again. If you lose the flip, you lose 1 life and that opponent gains 1
## life, and that player decides whether to flip again. Double the life
## stakes with each flip."
##
## NO LIMIT ON THE FLIPS (campaign 2026-11-27; a resolution used to stop at
## thirty). The printed process ends when the winner of a flip says no, and
## only then; a state-based loss waits for the whole spell (CR 704.3), so a
## player far below zero may still win it all back on the next flip — each
## stake is one more than all the stakes before it together.
##
##  - THE STAKES are counted exactly however far they double (`_big_stake`),
##    and the question names them in full.
##  - A LIFE TOTAL is an `int`: it is moved only within
##    +-[constant LIFE_BOUND], and what a flip could not move is OWED — kept
##    here, exactly, for as long as the spell resolves, and settled as soon
##    as later flips bring the total back into range. So the total a seat
##    ends on is the printed one whenever that is within the bound, and the
##    bound itself when it is not (about 2.3 * 10^18 life).
##  - [constant FLIP_BOUND] is not a rule of the card. It is the stop for
##    two seats that would answer yes for ever (a script, a stuck key): ten
##    thousand consecutive "flip again" answers, at stakes of 3010 digits.
##
## Each flip's life goes through [method MtgGame.adjust_life], one gain and
## one loss, in the order the old loop made them — so a duel that stops
## within thirty flips replays exactly as before.

const BIG := preload("res://cards/sets/ice/_big_stake.gd")

const LIFE_BOUND := 1 << 61
const FLIP_BOUND := 10000


static func resolve(g: MtgGame, pid: int, opponent: int) -> void:
	run(g, pid, opponent, g.flip_coin.bind(pid))


## [param flip] answers "did [param pid] win this flip?" — the game's coin
## in play, a script in a test.
static func run(g: MtgGame, pid: int, opponent: int, flip: Callable) -> void:
	var stake := BIG.of(1)
	var owed_us := BIG.of(0)
	var owed_them := BIG.of(0)
	# State-based losses wait until the entire resolving spell finishes.
	g.begin_simultaneous()
	for round_index in FLIP_BOUND:
		var won: bool = flip.call()
		owed_us = _move(g, pid, owed_us.plus(stake if won else stake.negated()))
		owed_them = _move(g, opponent, owed_them.plus(stake.negated() if won else stake))
		if round_index == FLIP_BOUND - 1:
			g.log_line("Game of Chaos ends after %d flips" % FLIP_BOUND)
			break
		var chooser := pid if won else opponent
		stake = stake.doubled()
		if not g.agents[chooser].choose_yes_no(g, chooser,
				"Game of Chaos: flip again for %s life?" % stake.text(), false):
			break
	g.end_simultaneous()


## Move as much of [param due] onto [param who]'s life total as the total
## can take; returns what is still owed.
static func _move(g: MtgGame, who: int, due: RefCounted) -> RefCounted:
	var life := clampi(g.players[who].life, -LIFE_BOUND, LIFE_BOUND)
	var amount: int = due.to_int_clamped(LIFE_BOUND * 2)
	if amount > 0:
		amount = mini(amount, LIFE_BOUND - life)
	elif amount < 0:
		amount = maxi(amount, -LIFE_BOUND - life)
	if amount != 0:
		g.adjust_life(who, amount)
	elif not due.is_zero():
		g.log_line("%s's life total can go no further; Game of Chaos keeps count of the rest" % g.players[who].player_name)
	return due.plus(BIG.of(-amount))
