class_name CardArtWarmer
extends Node
## THE CARD ART DECODED BEFORE IT IS ASKED FOR (the owner, 2026-10-23:
## *"the first F1 session (can we do something in the background before
## user even comes to f1 - in parallel?)"*).
##
## The first deck builder of a session opened in ~290 ms, a later one in
## ~90. Measured in the running game at 1280 × 800: of the first opening's
## 203 ms of building, 127 went to decoding the deck's card pictures (a
## JPG each, then its mipmaps) on the main thread, the first time each was
## drawn. That work needs no scene tree, so it is done here, ON A WORKER
## THREAD, while the hero walks:
##
##  1. [method warm] (main thread) finds each picture's file the way a
##     builder cell will ask for it — the card's own set from [CardPacks]
##     (what [method CardPrintings.texture] gives for a bare set code, read
##     without building the packs' whole printing table, which cost a
##     frame 11-18 ms with every pack on: the bug pass after the campaign,
##     r1-1), then [method GameSkin.card_art] (the order of
##     [method MiniCard.table_art]) — skipping those already kept, at most
##     [constant MOST]; a little each frame, from the asking frame on
##     ([member find_usec], [Finder]).
##  2. One low-priority worker task decodes them in turn
##     ([method CardPacks.decode_art], [method GameSkin.decode_card_art]);
##     the main thread goes on.
##  3. Each frame the main thread hands up to [constant KEPT_PER_FRAME]
##     decoded pictures to the caches ([method CardPacks.keep_art],
##     [method GameSkin.keep_card_art]) — making a texture is the one step
##     that is the main thread's — and the node frees itself when done.
##
## NOT ON THE WEB, nor where the engine has no threads: the single-threaded
## Web template has no worker, and the threaded one failed now and then to
## read packed files off its main thread ([method CardRegistry.load_in_background]
## keeps them there for the same reason). There the builder decodes on
## demand, as before ([method runs_here]).
##
## Nothing is lost if the warmer is cut short: a picture it did not reach
## is decoded on demand, as before. A registry rebuilt meanwhile (a card
## pack switched, [member CardRegistry.revision]) drops what was decoded,
## since its paths may no longer be the ones asked for. Leaving the tree
## asks the worker to stop, and waits for it only when it has started
## ([method SkinWarmer.release]).
##
## UNDER THE TREE'S ROOT (the bug campaign of 0.50.66, h1-3), as
## [SkinWarmer]'s and [PaneWarmer]'s are: what it keeps is the caches', not
## a screen's, and leaving the world used to wait in its leaving for the
## builder's and the stakes' warmers — and, on a machine whose engine runs
## one low-priority task at a time, for every warm-up queued ahead of them.
##
## PICTURES WARMED AHEAD (the bug campaign of 0.50.66, h1-2): the cards a
## creature near the hero may stake ([method WorldSoundscape._warm_stakes])
## are warmed AHEAD — kept apart from the pictures on show, in the small
## budget of their own [constant GameSkin.ART_AHEAD_CAP], until a card asks
## for one ([method GameSkin.keep_card_art]). Every creature that came
## within four tiles had its 10-16 pictures kept in the shown pictures'
## cache, about 1.45 MB each, met or not: a 12-minute walk held 163
## pictures where the cards shown were 65, and 25 minutes the cache's whole
## 256. A pack's pictures ([CardPacks]) have no such budget, so a warm
## ahead leaves them to be decoded when asked, as before 0.50.66.

## The most pictures one warm decodes: the deck on show and the first page
## of the cards beside it, well under the caches' bound
## ([constant GameSkin.ART_CACHE_CAP]), so warming never pushes out a
## picture already on show.
const MOST := 96
## Pictures handed to the caches a frame: a texture made is 0.35-0.46 ms
## (measured on 563 × 451 crops; the decode it saves is 3.3-4.4 ms).
const KEPT_PER_FRAME := 4
## THE FILES LOOKED FOR A LITTLE EACH FRAME (the smoothness campaign of
## 2026-12-07, smoothadv 3): the most microseconds one frame spends finding
## pictures' files ([Finder]) — the asking frame, then each frame after
## until the job is whole; then it is decoded as before. Looked for at once,
## a long adventure's bag held one frame 20-25 ms with the card art (350-400
## names walked to find [constant MOST]) and 180 ms without any (every one
## of 2,900 names walked, each a dozen file checks). A var for the tests.
static var find_usec := 2000


## The work shared with the worker thread. The worker writes only
## [member images] and [member done], under [member lock]; the main thread
## takes the pictures out and sets [member stop] under the same lock.
class Job extends RefCounted:
	## The files, in the order they are decoded.
	var paths: Array[String] = []
	## For each file: the card's name (the skin's art) or "" (a pack's).
	var skin_names: Array[String] = []
	## The decoded pictures, null until decoded (or when one did not).
	var images: Array = []
	## How many of [member paths] the worker has been through.
	var done := 0
	var stop := false
	## Set by the worker as it begins (h1-3, [method SkinWarmer.release]).
	var started := false
	## Warmed ahead of being shown (h1-2, see the class doc).
	var ahead := false
	var lock := Mutex.new()
	## The card packs' script, for its static decoder — loaded by path and
	## never named: the autoload's name does not exist in a `--script` tool,
	## and this class is reachable from one (the duel screen warms a duel's
	## decks, review 2026-11-21).
	var packs_script: Script = load("res://game/card_packs.gd")

	func run() -> void:
		lock.lock()
		started = true
		lock.unlock()
		for i in paths.size():
			lock.lock()
			var stopped := stop
			lock.unlock()
			if stopped:
				return
			var image: Image = GameSkin.decode_card_art(paths[i]) \
				if skin_names[i] != "" else packs_script.call(&"decode_art", paths[i])
			lock.lock()
			images[i] = image
			done = i + 1
			lock.unlock()


## The files of a warm's names, found in order a few at a time ([method
## warm]): [constant MOST] at most, each once — for a warm [member
## Job.ahead], the skin's alone (see the class doc). Main thread: it reads
## the registry, the packs and the skin's caches.
class Finder extends RefCounted:
	var names: Array[String] = []
	## How many of [member names] have been looked at.
	var at := 0
	var seen := {}
	var job := CardArtWarmer.Job.new()

	func _init(card_names: Array[String], ahead := false) -> void:
		# A copy: the asker's list may change in the frames it is read over.
		names = card_names.duplicate()
		job.ahead = ahead

	## Names looked up until the job is whole or [param usec] microseconds
	## are spent (−1: until it is whole); true when it is whole.
	func step(usec := -1) -> bool:
		var packs := CardPrintings.service()
		var began := Time.get_ticks_usec()
		while at < names.size() and job.paths.size() < CardArtWarmer.MOST:
			var card_name := names[at]
			at += 1
			if seen.has(card_name) or not CardRegistry.has_card(card_name):
				continue
			seen[card_name] = true
			var set_code := CardRegistry.get_card(card_name).set_code
			var path: String = packs.art_path(card_name, set_code) if packs != null else ""
			if path != "":
				if packs != null and not packs.art_kept(path) and not job.ahead:
					job.paths.append(path)
					job.skin_names.append("")
			elif not GameSkin.card_art_known(card_name):
				path = GameSkin.card_art_path(card_name)
				if path != "":
					job.paths.append(path)
					job.skin_names.append(card_name)
			if usec >= 0 and Time.get_ticks_usec() - began >= usec:
				break
		if at < names.size() and job.paths.size() < CardArtWarmer.MOST:
			return false
		job.images.resize(job.paths.size())
		return true


var _job: Job
## The files still being looked for ([method warm]); null once found.
var _finder: Finder
var _task := -1
var _kept := 0
var _revision := -1


## Starts warming [param card_names]' pictures (the first name first: give
## the deck in use before the rest) — [param ahead], into the budget of the
## pictures warmed ahead of being shown (see the class doc); [param parent]
## only says the asker is in a tree. Null when every picture is kept
## already, or there is nothing to decode them from — as far as the asking
## frame's look found ([member find_usec]); a warmer still looking frees
## itself when it finds nothing to decode.
static func warm(parent: Node, card_names: Array[String], ahead := false) -> CardArtWarmer:
	if not runs_here():
		return null
	var finder := Finder.new(card_names, ahead)
	if finder.step(find_usec):
		return _start(parent, finder.job)
	# The rest looked for in the frames after ([member find_usec]), then
	# decoded ([method _process]).
	if parent == null or not parent.is_inside_tree():
		return null
	var warmer := _made(parent)
	warmer._finder = finder
	return warmer


## True where a worker thread may decode: an engine with threads, not the
## web.
static func runs_here() -> bool:
	return OS.has_feature("threads") and not OS.has_feature("web")


## [param job] decoded on a worker thread, the warmer under the tree's
## root, joined at the end of the frame (h1-3; [param parent] only says the
## asker is in a tree); null when it holds nothing to decode or there is no
## tree.
static func _start(parent: Node, job: Job) -> CardArtWarmer:
	if job.paths.is_empty() or parent == null or not parent.is_inside_tree():
		return null
	var warmer := _made(parent)
	warmer._begin(job)
	return warmer


## A warmer under the tree's root, joined at the end of the frame.
static func _made(parent: Node) -> CardArtWarmer:
	var warmer := CardArtWarmer.new()
	warmer.name = "CardArtWarmer"
	warmer._revision = CardRegistry.revision
	parent.get_tree().root.add_child.call_deferred(warmer)
	return warmer


## [param job] handed to a worker thread to decode.
func _begin(job: Job) -> void:
	_job = job
	_task = SkinWarmer.track(job, WorkerThreadPool.add_task(job.run, false, "Card art warm-up"))


## The files still to decode for [param card_names], each once — for a
## warm [param ahead], the skin's alone (see the class doc) — found all at
## once ([Finder]).
static func _job_for(card_names: Array[String], ahead := false) -> Job:
	var finder := Finder.new(card_names, ahead)
	finder.step()
	return finder.job


## True once every picture is decoded and kept (or dropped).
func finished() -> bool:
	return _job == null and _finder == null


func _process(_delta: float) -> void:
	if _finder != null:
		_find()
		return
	if _job == null:
		# Finished before it joined the root: it goes now that it is in.
		if not is_queued_for_deletion():
			queue_free()
		return
	if CardRegistry.revision != _revision:
		_finish()
		return
	# This frame's pictures taken out under the lock; the textures made
	# after it, so the worker is never kept waiting on them.
	var taken: Array[int] = []
	var images: Array[Image] = []
	_job.lock.lock()
	while _kept < _job.done and images.size() < KEPT_PER_FRAME:
		if _job.images[_kept] != null:
			taken.append(_kept)
			images.append(_job.images[_kept])
			_job.images[_kept] = null
		_kept += 1
	_job.lock.unlock()
	var packs := CardPrintings.service()
	for k in taken.size():
		var at := taken[k]
		if _job.skin_names[at] != "":
			GameSkin.keep_card_art(_job.skin_names[at], images[k], _job.ahead)
		elif packs != null:
			packs.keep_art(_job.paths[at], images[k])
	if _kept >= _job.paths.size():
		_finish()


## This frame's look for the files ([member find_usec]); once they are
## found, the worker begins on them — or, with none to decode, the warmer
## goes. A registry rebuilt meanwhile drops the warm, as it drops pictures
## decoded (their paths may no longer be the ones asked for).
func _find() -> void:
	if CardRegistry.revision != _revision:
		_finish()
		return
	if not _finder.step(find_usec):
		return
	var job := _finder.job
	_finder = null
	if job.paths.is_empty():
		_finish()
		return
	_begin(job)


## Stops the worker (it ends after the picture in hand), waits for it when
## it has started ([method SkinWarmer.release]), and frees the node.
func _finish() -> void:
	_stop_worker()
	_finder = null
	_job = null
	# Not before it has joined the root (it joins at the end of the frame it
	# was made in): [method _process] frees it then.
	if is_inside_tree() and not is_queued_for_deletion():
		queue_free()


func _stop_worker() -> void:
	if _task == -1:
		return
	SkinWarmer.release(_job, _task)
	_task = -1


func _exit_tree() -> void:
	_stop_worker()
