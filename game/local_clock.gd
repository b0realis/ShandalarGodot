class_name LocalClock
extends RefCounted
## THE PLAYER'S OWN CLOCK for a time kept in UTC (the owner, 2026-12-22).
##
## A duel's time is kept in UTC — `2026-12-18T23:10:05Z` in a player's
## record book, in a recording's headers, in the name of its file — and was
## shown as written: the record page and Past Games dated a duel by the UTC
## day, so an evening's duel west of Greenwich was dated the next day and a
## duel after midnight east of it the day before. The lead asked whether
## they should "switch to the computer's local day"; the owner: "Yes".
##
## What is KEPT stays UTC (the files sort and compare as they did, and say
## the same on every machine); what a screen SHOWS goes through here. The
## MPN move list is no screen of ours: its `Date` is the record's own.
##
## Godot reads the zone's offset only as it stands now, so a time from the
## other side of a summer-time change shows an hour off (as the adventure's
## saves do, [method AdventurePlayer.local_time]).

## No clock pinned: ask the system.
const SYSTEM := 1 << 20

## A pinned clock, minutes ahead of UTC, or [constant SYSTEM]. The suite
## pins UTC (`tests/support/pin_calendar.gd`), so a shown day is the same on
## a desk east or west of Greenwich; a test about the clock sets its own.
static var fixed_bias := SYSTEM


## Minutes the player's clock is ahead of UTC.
static func bias() -> int:
	return fixed_bias if fixed_bias != SYSTEM else system_bias()


## Minutes the system's clock is ahead of UTC, now.
static func system_bias() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0))


## [param utc] on the player's clock, in its own form without the "Z":
## `2026-12-18T23:10:05Z` as `2026-12-19T00:10:05` an hour east. Only a
## whole UTC time is moved ([method is_utc]); a bare day, a time with no
## "Z" and any other words come back as written — a record from another
## program, or a damaged file, says what it says.
static func local(utc: String) -> String:
	return at(utc, bias())


## [param utc] on a clock [param bias_minutes] ahead of UTC ([method local]).
static func at(utc: String, bias_minutes: int) -> String:
	if not is_utc(utc):
		return utc
	var unix := Time.get_unix_time_from_datetime_string(utc.trim_suffix("Z"))
	return Time.get_datetime_string_from_unix_time(unix + clampi(bias_minutes, -MOST_BIAS, MOST_BIAS) * 60)


## No zone is further from UTC than this (minutes); a wild answer from a
## system is cut to it.
const MOST_BIAS := 18 * 60


## Whether [param text] is a whole UTC time, `YYYY-MM-DDTHH:MM:SSZ`, of a
## day and an hour that exist (the text may come from anyone's file: a
## thirty-first of February is no time, and is never handed to the engine's
## own reader, which would say so on the console and answer 1970).
static func is_utc(text: String) -> bool:
	if text.length() != 20 or text[19] != "Z" or text[4] != "-" or text[7] != "-" or text[10] != "T" \
			or text[13] != ":" or text[16] != ":":
		return false
	var parts: Array[int] = []
	for from in [0, 5, 8, 11, 14, 17]:
		var digits := text.substr(from, 4 if from == 0 else 2)
		for letter in digits:
			if letter < "0" or letter > "9":
				return false
		parts.append(int(digits))
	if parts[0] < 1970 or parts[1] < 1 or parts[1] > 12 or parts[2] < 1 or parts[2] > days_in(parts[0], parts[1]):
		return false
	return parts[3] < 24 and parts[4] < 60 and parts[5] < 60


## The days of [param month] (1–12) of [param year].
static func days_in(year: int, month: int) -> int:
	if month == 2:
		return 29 if (year % 4 == 0 and year % 100 != 0) or year % 400 == 0 else 28
	return 30 if month in [4, 6, 9, 11] else 31
