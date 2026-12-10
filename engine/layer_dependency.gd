class_name LayerDependency
extends RefCounted
## CR 613.8 — THE DEPENDENCY ORDER WITHIN ONE LAYER OR SUBLAYER, for every
## pass of [ContinuousEffects] (layers 4, 5, 6 and 7b) and for the text
## changes of one object (layer 3, [method CardInstance._apply_text_changes]).
##
## CR 613.8a: an effect DEPENDS ON another when both apply in the same layer
## (and sublayer), applying the other would change the text or the existence
## of the first, what it applies to, or what it does to any of the things it
## applies to — and neither is from a characteristic-defining ability unless
## both are. CR 613.8b: a dependent effect waits until every effect it
## depends on has applied; effects that become free together go in
## timestamp order; the effects of a dependency LOOP are applied in
## timestamp order among themselves. CR 613.8c: after each application the
## order of the rest is decided again, because applying one effect can
## create or end a dependency between two others.
##
## This class is the ORDER only. WHETHER one effect depends on another is
## the caller's question ([param depends] below), answered for the state
## the game is in at that moment — each pass knows what its effects read and
## write: the land-type retypers try the other effect and compare what the
## reader applies to ([method ContinuousEffects._land_type_depends]), the
## silencers try the other silencer and look at the first one's source
## ([method ContinuousEffects._silencer_depends]), the passes whose effects
## declare what they read and write compare the declarations ([method
## declared], [member StaticAbility.dependency_reads]).
##
## BOUNDED. A pass calls [method run] only when one of its entries can
## depend on anything at all (a reader is among them); otherwise it applies
## its entries in timestamp order exactly as before, and the common board
## pays nothing. A round asks at most n·(n-1) questions, each once, and
## usually n-1 ([method next_index]); the passes that call it hold a
## handful of entries.


## Apply [param entries] — already in TIMESTAMP order (CR 613.7) — in
## dependency order: each round, the earliest entry that waits on no other
## unapplied entry outside a loop with it is applied ([param apply], called
## with the entry), and the question is asked again of what is left (CR
## 613.8c). [param depends]: `func(a, b) -> bool`, "a depends on b now".
## Read per effect, as 613.8b is written: an effect that depends on a loop's
## member applies "just after" that member, not after the whole loop; a
## loop's member whose only dependencies are inside its loop is free, and
## one that also depends on an effect outside it waits for that effect.
static func run(entries: Array, depends: Callable, apply: Callable) -> void:
	var pending: Array = entries.duplicate()
	while not pending.is_empty():
		var pick := next_index(pending, depends)
		var entry: Variant = pending[pick]
		pending.remove_at(pick)
		apply.call(entry)


## The same order as a list, for a caller whose answers cannot change while
## the entries apply (declared reads and writes): CR 613.8c's re-evaluation
## then gives the order [method run] would.
static func order(entries: Array, depends: Callable) -> Array:
	var out: Array = []
	run(entries, depends, func(entry: Variant) -> void: out.append(entry))
	return out


## Which of [param pending] (in timestamp order) applies next (CR 613.8b):
## the first that depends on no other pending entry — or only on entries in
## a dependency loop with it, which this rule then ignores (timestamp order
## among the loop's members). There always is one: the loops form a graph
## without cycles, and the members of a last loop wait on nothing outside.
## The questions are asked LAZILY, earliest entry first, and each once a
## round: an earliest entry that depends on nothing is chosen after its own
## n-1 questions, which is the common case — a writer older than the reader
## costs the reader's questions nothing until the writer has applied.
static func next_index(pending: Array, depends: Callable) -> int:
	var n := pending.size()
	if n < 2:
		return 0
	var memo := {}
	for i in n:
		var waits := false
		for j in n:
			if i != j and _edge(pending, depends, memo, i, j) \
					and not _reaches(pending, depends, memo, j, i):
				waits = true   # j does not depend back on i: no loop, i waits
				break
		if not waits:
			return i
	return 0


## Does pending entry [param i] depend on entry [param j]? Asked once.
static func _edge(pending: Array, depends: Callable, memo: Dictionary,
		i: int, j: int) -> bool:
	var key := i * pending.size() + j
	if not memo.has(key):
		memo[key] = bool(depends.call(pending[i], pending[j]))
	return memo[key]


## Does entry [param from] depend on entry [param to] through a chain of
## dependencies — so that the two are in one loop when [param to] depends
## on [param from] too?
static func _reaches(pending: Array, depends: Callable, memo: Dictionary,
		from: int, to: int) -> bool:
	var n := pending.size()
	var seen := {from: true}
	var stack: Array[int] = [from]
	while not stack.is_empty():
		var k: int = stack.pop_back()
		for j in n:
			if j == k or seen.has(j):
				continue
			if _edge(pending, depends, memo, k, j):
				if j == to:
					return true
				seen[j] = true
				stack.append(j)
	return false


## DECLARED dependency (CR 613.8a in the form the pass can ask without
## trying the other effect): does anything [param reads] names appear in
## [param writes]? A key is `&"kind:value"` (`&"ability:flying"`,
## `&"type:enchantment"`); `&"kind:*"` stands for every value of its kind
## and `&"*"` for everything.
static func declared(reads: Array, writes: Array) -> bool:
	for r in reads:
		for w in writes:
			if keys_meet(StringName(r), StringName(w)):
				return true
	return false


## Do two declaration keys name a common characteristic?
static func keys_meet(a: StringName, b: StringName) -> bool:
	if a == b or a == &"*" or b == &"*":
		return true
	var sa := String(a)
	var sb := String(b)
	var ka := sa.get_slice(":", 0)
	var kb := sb.get_slice(":", 0)
	if ka != kb:
		return false
	return sa.ends_with(":*") or sb.ends_with(":*")
