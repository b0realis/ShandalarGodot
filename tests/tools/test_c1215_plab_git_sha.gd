extends GutTest
## `LabConsole.git_sha` IN A LINKED WORKTREE (2026-12-15). A run's
## `run.json` names the checkout's commit, read from `.git` as files. In
## a `git worktree` the checkout's `.git` is a FILE that points at the
## worktree's own folder inside the main checkout's `.git/worktrees/`;
## until this was followed, every run from a worktree wrote `"git": ""`.
## Pinned over made-up checkouts under user://: a plain one (HEAD on a
## branch, loose and packed; a detached HEAD), a worktree (the same
## three), a relative pointer, and the things that are not a checkout.

const SHA_A := "0123456789abcdef0123456789abcdef01234567"
const SHA_B := "89abcdef0123456789abcdef0123456789abcdef"

var _root := ""


func before_each() -> void:
	_root = "user://c1215_git_%d" % Time.get_ticks_usec()


func after_each() -> void:
	_remove_tree(ProjectSettings.globalize_path(_root))


static func _remove_tree(absolute: String) -> void:
	var dir := DirAccess.open(absolute)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		_remove_tree(absolute.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(absolute)


func _put(path: String, text: String) -> void:
	assert_eq(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())), OK)
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "cannot write " + path)
	if file != null:
		file.store_string(text)
		file.close()


func test_a_plain_checkout_reads_as_it_did() -> void:
	var main := _root.path_join("main")
	_put(main.path_join(".git/HEAD"), "ref: refs/heads/main\n")
	_put(main.path_join(".git/refs/heads/main"), SHA_A + "\n")
	assert_eq(LabConsole.git_sha(main), SHA_A, "a branch, loose")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(main.path_join(".git/refs/heads/main")))
	_put(main.path_join(".git/packed-refs"), "# pack-refs with: peeled fully-peeled sorted\n%s refs/heads/other\n%s refs/heads/main\n" % [SHA_A, SHA_B])
	assert_eq(LabConsole.git_sha(main), SHA_B, "a branch, packed")
	_put(main.path_join(".git/HEAD"), SHA_A + "\n")
	assert_eq(LabConsole.git_sha(main), SHA_A, "a detached HEAD is the commit itself")


func test_a_worktrees_pointer_file_is_followed() -> void:
	var main := _root.path_join("main")
	var tree := _root.path_join("trees/wt")
	var own := ProjectSettings.globalize_path(main.path_join(".git/worktrees/wt"))
	_put(main.path_join(".git/HEAD"), "ref: refs/heads/main\n")
	_put(main.path_join(".git/refs/heads/main"), SHA_B + "\n")
	_put(tree.path_join(".git"), "gitdir: %s\n" % own)
	_put(own.path_join("commondir"), "../..\n")
	# Detached, as a worktree made at a commit is.
	_put(own.path_join("HEAD"), SHA_A + "\n")
	assert_eq(LabConsole.git_sha(tree), SHA_A, "the worktree's own HEAD, not the main checkout's")
	# On a branch: the ref lives in the main checkout's .git.
	_put(own.path_join("HEAD"), "ref: refs/heads/side\n")
	_put(main.path_join(".git/refs/heads/side"), SHA_A + "\n")
	assert_eq(LabConsole.git_sha(tree), SHA_A, "a branch, loose, in the shared folder")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(main.path_join(".git/refs/heads/side")))
	_put(main.path_join(".git/packed-refs"), "%s refs/heads/main\n%s refs/heads/side\n" % [SHA_B, SHA_A])
	assert_eq(LabConsole.git_sha(tree), SHA_A, "a branch, packed, in the shared folder")
	assert_eq(LabConsole.git_sha(main), SHA_B, "the main checkout still reads its own")


func test_a_relative_pointer_is_read_from_the_checkout() -> void:
	var tree := _root.path_join("wt")
	_put(_root.path_join("store/HEAD"), SHA_B + "\n")
	_put(tree.path_join(".git"), "gitdir: ../store\n")
	assert_eq(LabConsole.git_sha(tree), SHA_B)


func test_what_is_not_a_checkout_says_nothing() -> void:
	assert_eq(LabConsole.git_sha(_root.path_join("nowhere")), "", "no .git at all: a release")
	var odd := _root.path_join("odd")
	_put(odd.path_join(".git"), "this is not a pointer\n")
	assert_eq(LabConsole.git_sha(odd), "")
	var gone := _root.path_join("gone")
	_put(gone.path_join(".git"), "gitdir: %s\n" % ProjectSettings.globalize_path(_root.path_join("no_such_folder")))
	assert_eq(LabConsole.git_sha(gone), "", "a pointer to a folder that is gone")
	var lost := _root.path_join("lost")
	_put(lost.path_join(".git/HEAD"), "ref: refs/heads/unborn\n")
	assert_eq(LabConsole.git_sha(lost), "", "a branch with no commit yet")


func test_this_checkout_names_its_commit() -> void:
	# The suite's own checkout, plain or a worktree; a tree with no .git
	# (an export of the sources) has nothing to name.
	var sha := LabConsole.git_sha()
	if not FileAccess.file_exists("res://.git") and not DirAccess.dir_exists_absolute("res://.git"):
		assert_eq(sha, "")
		return
	assert_eq(sha.length(), 40, "a full commit id: '%s'" % sha)
	assert_true(sha.is_valid_hex_number(false), sha)
