extends "res://tests/unit/test_c1216h_xface_log_corpus.gd"
## The same corpus as test_c1216h_xface_log_corpus.gd, aimed at seat 1's
## MASKED creature instead of seat 0's open Craw Wurm: every line written
## about the face-down permanent itself must read the same to seat 0
## whatever it hides (bug campaign 2026-12-16, xface).


func _aim_twin() -> bool:
	return false
