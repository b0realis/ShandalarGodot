extends GutTest
## THE SAME SEED MAKES THE SAME DUEL WHEN THE HOST'S COMPUTER THINKS ON A
## THREAD OF ITS OWN (the owner, 2026-12-16: "implement it";
## SgLocalServer.bot_threads). Two real Wizards play one seeded deal at a
## host twice: deciding on threads of their own, then on the host's main
## thread as before. The journals, the public record (written on the
## decisions' threads too) and the table are the same, step for step: only
## the timing differs. The host's slowest poll of each run is printed.

const SEED := 4250
const STEPS := 300

class NotingWizard extends AiPlayer:
	var off_main := 0

	func act(game: MtgGame) -> String:
		if not ThinkGate.on_main():
			off_main += 1
		return super(game)


var scratch := ""


func before_each() -> void:
	scratch = "user://c1216t-tlan-" + Crypto.new().generate_random_bytes(6).hex_encode()


func after_each() -> void:
	for folder in ["on", "off"]:
		var path := scratch.path_join(folder)
		var dir := DirAccess.open(path)
		if dir == null: continue
		for file_name in dir.get_files(): dir.remove(file_name)
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(scratch)


func _deck(deck_name: String) -> Dictionary:
	var deck := DeckList.load_file("res://decks/%s.deck" % deck_name)
	assert_eq(deck.errors.size(), 0)
	return {"name": deck.deck_name, "cards": Array(deck.cards), "sideboard": Array(deck.sideboard)}


## The seeded duel of two Wizards at a host with [param threads], played
## until its room's revision passes [constant STEPS] — with threads — or
## reaches [param until] exactly, without. What it came to.
func _duel(threads: bool, until := 0) -> Dictionary:
	var server := SgLocalServer.new()
	add_child_autofree(server)
	server.set_process(false)
	server.bot_threads = threads
	server.bot_pace_override = 0
	var duel := SgPracticeMatch.new(SEED, [_deck("white_knights"), _deck("big_green")], ["West", "East"])
	duel.public_archive = MpnArchive.new()
	assert_true(duel.public_archive.start(duel.game, MpnArchive.metadata(duel.game, "lan-host"),
		scratch.path_join("on" if threads else "off")))
	var records: Array = []
	duel.public_archive.recorder.recorded.connect(func(kind: String, data: Dictionary) -> void:
		records.append([kind, JSON.stringify(data)]))
	var wizards: Array = []
	var seats: Array = []
	for seat in 2:
		var sid := 10 + seat
		server._sessions[sid] = {"peer": 0, "room": "r1", "seq": 0, "acks": {}, "nickname": "Wizard",
			"disconnected_at": 0, "token_hash": "", "bot": SgBotPlayer.defaults()}
		var wizard := NotingWizard.new(seat, AiProfile.wizard())
		duel.bots[seat] = wizard
		duel.bot_options[seat] = SgBotPlayer.defaults()
		duel.game.set_agent(seat, wizard)
		wizards.append(wizard)
		seats.append(sid)
	# A tournament's table of two computers (it outlives its people).
	var room := {"id": "r1", "name": "Wizards", "seats": seats, "ready": [true, true], "revision": 1,
		"match": duel, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({}), "t_pair": 0}
	server._rooms["r1"] = room
	var slowest := 0
	var polls := 0
	var deadline := Time.get_ticks_msec() + 15000
	while not server.room_finished(room) and Time.get_ticks_msec() < deadline:
		if (threads and int(room.revision) > STEPS) or (not threads and int(room.revision) >= until): break
		var at := Time.get_ticks_usec()
		server._poll_bots(10000)
		slowest = maxi(slowest, Time.get_ticks_usec() - at)
		polls += 1
		if server._thinking.has("r1"): OS.delay_usec(100)
	server.settle_bots()
	duel.public_archive.close()
	var game := duel.game
	var table: Array = []
	for player in game.players:
		var zones: Array = [player.life, player.hand.size(), player.library.size()]
		for zone in [player.hand, player.battlefield, player.graveyard, player.exile]:
			var names: Array = []
			for card: CardInstance in zone: names.append(card.data.card_name)
			zones.append(names)
		table.append(zones)
	return {"revision": int(room.revision), "journal": duel.journal.entries.duplicate(true),
		"records": records, "table": table, "turn": game.turn_number, "step": int(game.current_step()),
		"over": game.game_over, "winner": game.winner,
		"off_main": int(wizards[0].off_main) + int(wizards[1].off_main), "slowest": slowest, "polls": polls}


func test_the_same_seed_makes_the_same_duel_threaded_or_not() -> void:
	var threaded := _duel(true)
	assert_gt(int(threaded.revision), STEPS if not threaded.over else 1, "control: the duel went on")
	assert_gt(int(threaded.off_main), 20, "control: the decisions ran on threads of their own")
	var here := _duel(false, int(threaded.revision))
	assert_eq(int(here.off_main), 0, "control: and here on the main thread")
	assert_eq(here.revision, threaded.revision, "the same number of steps")
	assert_gt((threaded.records as Array).size(), 50, "control: a public record was written")
	assert_eq(here.records, threaded.records, "the same public record")
	assert_eq(here.journal, threaded.journal, "the same journals")
	assert_eq(here.table, threaded.table, "the same table")
	assert_eq([here.turn, here.step, here.over, here.winner], [threaded.turn, threaded.step, threaded.over, threaded.winner])
	print("TLAN same duel seed=%d steps=%d turn=%d: slowest host poll %d us threaded (%d polls), %d us on the main thread (%d polls)" % [
		SEED, int(threaded.revision) - 1, int(threaded.turn), int(threaded.slowest), int(threaded.polls),
		int(here.slowest), int(here.polls)])
	await get_tree().process_frame
