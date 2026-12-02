extends GutTest
## A NEWER GUEST AT AN OLDER-PROTOCOL HOST OF THE SAME RELEASE (campaign
## 2026-12-02, lan L1). 0.70.18 was published at SGManalink protocol 32
## and re-published at 33 with the same number. A 33 guest pasting a 32
## host's invitation, or connecting with its port and code, was told "The
## host runs an older version of Shandalar … Both players need the same
## version" — the version both run. Neither road knows the host's release
## (an invitation names none; the handshake fails before the hello), but
## each knows this game's own: the words now say who downloads it again
## if both run it. The Game Browser's row of a host whose advert names no
## release reads as before. Loopback only, as test_sgmanalink_network.


func _lobby() -> SgLobby:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var lobby := SgLobby.new()
	viewport.add_child(lobby)
	return lobby


func after_each() -> void:
	await get_tree().process_frame


func test_the_words_when_only_this_games_release_is_known() -> void:
	assert_eq(SgCompatibility.protocol_difference(33, 32, "0.70.18"),
		"The host runs an older build of Shandalar (SGManalink protocol 32; yours uses protocol 33). If the host also runs Shandalar 0.70.18, the host should download it again; otherwise both players need the same version.")
	assert_eq(SgCompatibility.protocol_difference(33, 34, "0.70.18"),
		"The host runs a newer build of Shandalar (SGManalink protocol 34; yours uses protocol 33). If the host also runs Shandalar 0.70.18, download it again; otherwise both players need the same version.")
	# The other roads read as before: no release at all, both releases, theirs only.
	assert_eq(SgCompatibility.protocol_difference(33, 32),
		"The host runs an older version of Shandalar (SGManalink protocol 32; you run 33). Both players need the same version.")
	assert_eq(SgCompatibility.protocol_difference(33, 32, "0.70.18", "0.70.18", "This host"),
		"This host runs an older build of Shandalar 0.70.18 (SGManalink protocol 32; yours uses protocol 33). Both players need the same build: this host should download Shandalar 0.70.18 again.")
	assert_eq(SgCompatibility.protocol_difference(33, 32, "", "0.70.18"),
		"The host runs Shandalar 0.70.18 (SGManalink protocol 32); your game uses protocol 33. Both players need the same version.")


## The finding's own road: this build as a guest, a loopback stand-in host
## that speaks only the protocol before this one (as the hunter's probe).
func test_a_guest_at_an_older_protocol_host_is_told_who_downloads_again() -> void:
	var listener := TCPServer.new()
	assert_eq(listener.listen(0, "127.0.0.1"), OK)
	var client := SgLocalClient.new()
	add_child_autofree(client)
	assert_eq(client.connect_local(listener.get_local_port(), "a".repeat(64), ""), OK)
	var older := SgProtocol.VERSION - 1
	var host: WebSocketPeer = null
	for i in 600:
		if host == null and listener.is_connection_available():
			host = WebSocketPeer.new()
			host.supported_protocols = PackedStringArray([SgProtocol.subprotocol_name(older)])
			assert_eq(host.accept_stream(listener.take_connection()), OK)
		if host != null: host.poll()
		if not client._wanted: break
		await get_tree().process_frame
	listener.stop()
	assert_false(client._wanted, "an older host is not retried")
	var game := SgCompatibility.game_version()
	assert_eq(client.status, "The host runs an older build of Shandalar (SGManalink protocol %d; yours uses protocol %d). If the host also runs Shandalar %s, the host should download it again; otherwise both players need the same version." \
		% [older, SgProtocol.VERSION, game])
	assert_false(client.status.ends_with("Both players need the same version."), "not the sentence two players of one release read as nonsense")
	client.forget()


func test_an_older_protocol_invitation_is_told_who_downloads_again() -> void:
	var lobby := _lobby()
	for i in 3: await get_tree().process_frame
	var older := SgProtocol.VERSION - 1
	lobby._code.text = SgLanInvite.PREFIX + Marshalls.raw_to_base64(JSON.stringify({"v": older,
		"address": "192.168.1.2", "port": 17897, "access": "a".repeat(64),
		"certificate": "-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n"}).to_utf8_buffer())
	lobby._connect_local()
	var game := SgCompatibility.game_version()
	assert_eq(lobby._notice.text, "This invitation is from an older build of Shandalar (SGManalink protocol %d; yours uses protocol %d). If the host also runs Shandalar %s, the host should download it again; otherwise both players need the same version." \
		% [older, SgProtocol.VERSION, game])
	assert_false(lobby.client.connecting(), "nothing is tried")
	assert_eq(SgLanInvite.version_mismatch(SgProtocol.VERSION + 1),
		"This invitation is from a newer build of Shandalar (SGManalink protocol %d; yours uses protocol %d). If the host also runs Shandalar %s, download it again; otherwise both players need the same version." \
		% [SgProtocol.VERSION + 1, SgProtocol.VERSION, game])
	assert_eq(SgLanInvite.version_mismatch(SgProtocol.VERSION), "")
	assert_eq(SgLanInvite.version_mismatch(0), "")


## A Game Browser row of a host whose advert names no release (one from
## before the release travelled in adverts) keeps its words.
func test_a_browser_row_without_a_release_reads_as_before() -> void:
	var lobby := _lobby()
	for i in 3: await get_tree().process_frame
	var older := SgProtocol.VERSION - 1
	lobby._discovery = SgLanDiscovery.new()
	lobby.add_child(lobby._discovery)
	lobby._discovery.others["192.168.0.7:17897"] = {"host": {"address": "192.168.0.7", "port": 17897,
		"name": "Amber Owl", "protocol": older, "game": ""}, "seen": Time.get_ticks_msec()}
	lobby._show_page("browser")
	lobby._refresh()
	for i in 2: await get_tree().process_frame
	var other: Button = null
	for button: Button in lobby._body.find_children("*", "Button", true, false):
		if button.text == "Other version": other = button
	assert_not_null(other)
	if other == null:
		return
	assert_eq(other.tooltip_text, "This host runs an older version of Shandalar (SGManalink protocol %d; you run %d). Both players need the same version." \
		% [older, SgProtocol.VERSION])
