extends SceneTree
## MPN CHECK — the strict MPN validator and the repair of a cut recording
## on the command line (campaign 2026-12-18; the owner: "do: a strict MPN
## validator; a repair tool for a recording cut off by a crash"). Run via
## ./tools/mpn_check.sh, as ./tools/deck_convert.sh runs its converter.
## [method run] is the whole tool: [method _initialize] prints what it
## returns, and the tests call it as it is.
##
## The checking is [method MpnValidator.validate_bytes], the repair
## [method MpnValidator.repair] (strict): docs/mpn-specification.md §12,
## §13 and §10. A file is read, never changed; a repaired copy is written
## to a new file only.

const HELP := """
MPN Check — strict validation and repair of MPN game records
============================================================

USAGE
  ./tools/mpn_check.sh FILE.mpn [FILE.mpn ...]
  ./tools/mpn_check.sh --repair FILE.mpn [--out REPAIRED.mpn]
  ./tools/mpn_check.sh -h | --help
  ./tools/mpn_check.sh -V | --version

CHECK
  Each FILE is validated strictly against docs/mpn-specification.md:
  MPN/0.3, and MPN/0.2 and MPN/0.1 records by their own meanings. The grammar, strict
  UTF-8 and JSON (no key twice in an object), the headers and their
  timestamps, every state section, row and event field, and the
  lifetimes of the handles. Every problem is one line on stdout,
    FILE:LINE: reason            (LINE 0: the file as a whole)
    FILE:LINE: warning: reason
  then one line for the file:
    FILE: valid MPN/0.3 record, 412 events, finished
    FILE: not valid: 2 problems, 1 warning
  A warning is what the specification says a writer should not do; it
  does not make a file invalid. Every limit the game's own reader keeps
  is checked too, so a valid file is one the game opens: an MPN/0.1
  record may not hold more than 8,192 public objects at once either.

REPAIR
  --repair FILE keeps every whole line of FILE up to the last one that is
  valid, leaves out the rest (the unfinished last line a crash leaves)
  and ends the copy with a comment that says what was left out and
  close {"reason":"recording-cut-off"} — never a result. The copy is
  written to --out, else beside FILE as NAME-repaired.mpn. FILE is never
  changed, and no existing file is written over.

EXIT
  0  every FILE is valid; --repair: the copy was written, or FILE is whole
  1  a FILE is not valid; --repair: FILE cannot be repaired, or the copy
     could not be written
  2  the command line was wrong: a switch, or a FILE that is not there

EXAMPLES
  ./tools/mpn_check.sh docs/mpn-examples/*.mpn
  ./tools/mpn_check.sh --repair game.mpn
"""


func _initialize() -> void:
	var done := run(OS.get_cmdline_user_args())
	for line: String in done.out:
		print(line)
	for line: String in done.err:
		printerr(line)
	quit(int(done.code))


## The tool on [param argv]: `{code, out, err}`, the exit code and the
## lines for stdout and stderr.
static func run(argv: PackedStringArray) -> Dictionary:
	var out := PackedStringArray()
	var err := PackedStringArray()
	if argv.has("-h") or argv.has("--help"):
		out.append(HELP.strip_edges())
		return {"code": 0, "out": out, "err": err}
	if argv.has("-V") or argv.has("--version"):
		out.append("mpn_check — Shandalar %s" % String(ProjectSettings.get_setting("application/config/version", "unknown")))
		return {"code": 0, "out": out, "err": err}
	var repair := false
	var target := ""
	var files := PackedStringArray()
	var i := 0
	while i < argv.size():
		var arg := argv[i]
		if arg == "--repair":
			repair = true
		elif arg == "--out":
			if i + 1 >= argv.size():
				return _refused(out, err, "--out needs a file name")
			i += 1
			target = argv[i]
		elif arg.begins_with("-") and arg.length() > 1:
			return _refused(out, err, "unknown switch %s" % arg)
		else:
			files.append(arg)
		i += 1
	if files.is_empty():
		return _refused(out, err, "expected FILE.mpn")
	if repair and files.size() != 1:
		return _refused(out, err, "--repair takes one FILE")
	if target != "" and not repair:
		return _refused(out, err, "--out goes with --repair")
	for file in files:
		if not FileAccess.file_exists(file):
			return _refused(out, err, "no such file: %s" % file)
	if repair:
		return _repair(files[0], target, out, err)
	var code := 0
	for file in files:
		if not _check(file, out):
			code = 1
	return {"code": code, "out": out, "err": err}


static func _refused(out: PackedStringArray, err: PackedStringArray, why: String) -> Dictionary:
	err.append("mpn_check: %s (try --help)" % why)
	return {"code": 2, "out": out, "err": err}


## [param file] checked: its problems and warnings, then its line. True
## when it is valid.
static func _check(file: String, out: PackedStringArray) -> bool:
	var result := MpnValidator.validate_file(file)
	for problem: Dictionary in result.problems:
		out.append("%s:%d: %s" % [file, int(problem.line), problem.reason])
	if int(result.more_problems) > 0:
		out.append("%s: … and %d more problems" % [file, int(result.more_problems)])
	for warning: Dictionary in result.warnings:
		out.append("%s:%d: warning: %s" % [file, int(warning.line), warning.reason])
	if int(result.more_warnings) > 0:
		out.append("%s: … and %d more warnings" % [file, int(result.more_warnings)])
	var problems := (result.problems as Array).size() + int(result.more_problems)
	var warnings := (result.warnings as Array).size() + int(result.more_warnings)
	if result.ok:
		out.append("%s: valid %s record, %s, %s%s" % [file, result.version, _count(int(result.events), "event"),
			"finished" if result.finished else "no result", (", " + _count(warnings, "warning")) if warnings > 0 else ""])
	else:
		out.append("%s: not valid: %s, %s" % [file, _count(problems, "problem"), _count(warnings, "warning")])
	return bool(result.ok)


## --repair: [param file]'s valid whole lines, marked, written to
## [param target] (else beside it as NAME-repaired.mpn).
static func _repair(file: String, target: String, out: PackedStringArray, err: PackedStringArray) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(file)
	if bytes.size() > MpnCodec.MAX_BYTES:
		out.append("%s: cannot be repaired: the file is larger than 32 MiB." % file)
		return {"code": 1, "out": out, "err": err}
	var fixed := MpnValidator.repair(bytes, true)
	if String(fixed.error).contains("nothing to repair"):
		out.append("%s: valid; nothing to repair, no file written" % file)
		return {"code": 0, "out": out, "err": err}
	if String(fixed.error) != "":
		out.append("%s: cannot be repaired: %s" % [file, fixed.error])
		return {"code": 1, "out": out, "err": err}
	if target == "":
		target = (file.get_basename() if file.get_extension().to_lower() == "mpn" else file) + "-repaired.mpn"
	if FileAccess.file_exists(target):
		err.append("mpn_check: %s exists and is not written over (choose another with --out)" % target)
		return {"code": 1, "out": out, "err": err}
	out.append("%s: %s" % [file, fixed.why])
	out.append("%s: kept %s (%s); left out %s (%s) from line %d" % [file, _count(int(fixed.kept_lines), "whole line"),
		_count(int(fixed.kept_events), "event"),
		_count(int(fixed.dropped_lines), "line"), _count(int(fixed.dropped_bytes), "byte"), int(fixed.first_dropped)])
	if not _write(target, fixed.bytes):
		err.append("mpn_check: %s could not be written" % target)
		return {"code": 1, "out": out, "err": err}
	out.append("wrote %s: valid MPN record, %s, ended with a comment and close {\"reason\":\"%s\"}; %s is unchanged"
		% [target, _count(int(fixed.events), "event"), MpnValidator.CUT_REASON, file])
	return {"code": 0, "out": out, "err": err}


## [param bytes] to the new file [param path], whole or not at all.
static func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_buffer(bytes)
	file.flush()
	var ok := stored and file.get_error() == OK and file.get_length() == bytes.size()
	file.close()
	if not ok:
		DirAccess.remove_absolute(path)
	return ok


static func _count(n: int, what: String) -> String:
	return "%d %s%s" % [n, what, "" if n == 1 else "s"]
