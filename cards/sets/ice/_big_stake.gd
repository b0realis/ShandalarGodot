extends RefCounted
## A whole number of any size, for Game of Chaos's stakes ("double the life
## stakes with each flip": the 64th flip is already past what an `int`
## holds). Sign and magnitude, the magnitude in little-endian limbs of nine
## decimal digits, so [method text] is the limbs written out. Values are
## never changed once made: every operation returns a new one.

const BASE := 1000000000

var negative := false
var limbs := PackedInt64Array()   # no leading (top) zero limb; empty = 0


static func of(n: int) -> RefCounted:
	var out := new()
	out.negative = n < 0
	# -(1 << 63) has no positive twin; nothing here ever holds it.
	var left := absi(n)
	while left > 0:
		out.limbs.append(left % BASE)
		left /= BASE
	return out


func is_zero() -> bool:
	return limbs.is_empty()


func negated() -> RefCounted:
	var out := new()
	out.limbs = limbs
	out.negative = not negative and not limbs.is_empty()
	return out


func doubled() -> RefCounted:
	return plus(self)


func plus(other: RefCounted) -> RefCounted:
	var out := new()
	if negative == other.negative:
		out.limbs = _add(limbs, other.limbs)
		out.negative = negative
	else:
		var order := _compare(limbs, other.limbs)
		if order == 0:
			return out
		if order > 0:
			out.limbs = _subtract(limbs, other.limbs)
			out.negative = negative
		else:
			out.limbs = _subtract(other.limbs, limbs)
			out.negative = other.negative
	return out


## This number as an `int`, held within [param limit] either way (limit at
## most 1 << 62).
func to_int_clamped(limit: int) -> int:
	if _compare(limbs, of(limit).limbs) >= 0:
		return -limit if negative else limit
	var value := 0
	for i in range(limbs.size() - 1, -1, -1):
		value = value * BASE + limbs[i]
	return -value if negative else value


func text() -> String:
	if limbs.is_empty():
		return "0"
	var out := "-" if negative else ""
	out += str(limbs[limbs.size() - 1])
	for i in range(limbs.size() - 2, -1, -1):
		out += str(limbs[i]).pad_zeros(9)
	return out


static func _compare(a: PackedInt64Array, b: PackedInt64Array) -> int:
	if a.size() != b.size():
		return 1 if a.size() > b.size() else -1
	for i in range(a.size() - 1, -1, -1):
		if a[i] != b[i]:
			return 1 if a[i] > b[i] else -1
	return 0


static func _add(a: PackedInt64Array, b: PackedInt64Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	var carry := 0
	for i in maxi(a.size(), b.size()):
		var sum := carry + (a[i] if i < a.size() else 0) + (b[i] if i < b.size() else 0)
		out.append(sum % BASE)
		carry = sum / BASE
	if carry > 0:
		out.append(carry)
	return out


## [param a] minus [param b], for a >= b.
static func _subtract(a: PackedInt64Array, b: PackedInt64Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	var borrow := 0
	for i in a.size():
		var diff := a[i] - borrow - (b[i] if i < b.size() else 0)
		borrow = 1 if diff < 0 else 0
		out.append(diff + BASE if diff < 0 else diff)
	while not out.is_empty() and out[out.size() - 1] == 0:
		out.remove_at(out.size() - 1)
	return out
