extends GameTest
## CR 613.7e — AN AURA RECEIVES A NEW TIMESTAMP EACH TIME IT BECOMES
## ATTACHED (campaign 2026-12-10).
##
## The licid that becomes an Aura (MtgGame.become_licid_aura), an Aura moved
## to another object (MtgGame.move_aura — Enchantment Alteration, Kudzu) and
## an enchantment that becomes an Aura (MtgGame.become_aura, Necromancy) get
## a LAYER-ORDER timestamp (CardInstance.attachment_timestamp), which every
## timestamp-ordered layer pass reads (CardInstance.order_timestamp). The
## object's identity, CardInstance.layer_timestamp, does not move.
##
## The pool's pair is layer 6: Gravity Sphere ("All creatures lose flying")
## against an Aura's "Enchanted creature has flying". Whichever became
## attached LATER than the Sphere entered wins.


func before_each() -> void:
	CardPacks.set_enabled("pack-9", true)
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, false)


## Gliding Licid ({U}, {T}: becomes an Aura with "Enchanted creature has
## flying") made an Aura on [param host] through its own ability.
func _licid_onto(licid: CardInstance, host: CardInstance) -> void:
	add_mana(0, Mtg.ManaColor.U)
	g.priority_player = 0
	assert_ok(g.activate_ability(0, licid, 0, [TargetRef.card(host)]))
	resolve_stack()
	assert_true(g.is_licid_aura(licid), "precondition: an Aura")
	assert_eq(licid.attached_to, host.id, "precondition: attached")


## THE REPRODUCTION: the licid entered before the Sphere and became an Aura
## after it. Its flying is the newer effect (CR 613.7e) and the Bears fly;
## by its entry timestamp the Sphere's loss came later and grounded them.
func test_a_licid_attached_after_gravity_sphere_grants_flying() -> void:
	var licid := put_battlefield(0, "Gliding Licid")
	put_battlefield(1, "Gravity Sphere")
	var bears := put_battlefield(0, "Grizzly Bears")
	_licid_onto(licid, bears)
	assert_true(bears.has_keyword(Mtg.Keyword.FLYING),
		"the attachment is newer than the Sphere: the Bears fly")


func test_a_gravity_sphere_newer_than_the_attachment_still_grounds() -> void:
	var licid := put_battlefield(0, "Gliding Licid")
	var bears := put_battlefield(0, "Grizzly Bears")
	_licid_onto(licid, bears)
	assert_true(bears.has_keyword(Mtg.Keyword.FLYING), "precondition: flying")
	put_battlefield(1, "Gravity Sphere")
	assert_false(bears.has_keyword(Mtg.Keyword.FLYING), "the Sphere is the newer effect now")


func test_the_identity_timestamp_does_not_move() -> void:
	var licid := put_battlefield(0, "Gliding Licid")
	var entered := licid.layer_timestamp
	var bears := put_battlefield(0, "Grizzly Bears")
	assert_eq(licid.attachment_timestamp, -1, "a creature licid has no attachment")
	assert_eq(licid.order_timestamp(), entered)
	_licid_onto(licid, bears)
	assert_eq(licid.layer_timestamp, entered, "its identity is the moment it entered")
	assert_gt(licid.attachment_timestamp, bears.layer_timestamp,
		"its layer order is the moment it became attached")
	assert_eq(licid.order_timestamp(), licid.attachment_timestamp)


func test_leaving_the_battlefield_clears_the_attachment_timestamp() -> void:
	var licid := put_battlefield(0, "Gliding Licid")
	var bears := put_battlefield(0, "Grizzly Bears")
	_licid_onto(licid, bears)
	g.destroy(licid, false)
	assert_eq(licid.zone, Mtg.Zone.GRAVEYARD, "precondition")
	assert_eq(licid.attachment_timestamp, -1)


## The search journal puts the old value back (the AI's licid preview).
func test_a_search_unmakes_the_attachment_timestamp() -> void:
	var licid := put_battlefield(0, "Gliding Licid")
	put_battlefield(1, "Gravity Sphere")
	var bears := put_battlefield(0, "Grizzly Bears")
	var m := g.make_mark()
	g.become_licid_aura(licid, bears)
	assert_gt(licid.attachment_timestamp, -1, "inside the search: stamped")
	assert_true(bears.has_keyword(Mtg.Keyword.FLYING), "inside the search: flying")
	g.unmake_to(m)
	g.end_search()
	assert_eq(licid.attachment_timestamp, -1, "unmade")
	g.recalculate()
	assert_false(bears.has_keyword(Mtg.Keyword.FLYING))


## move_aura: Flight on the Bears entered before the Sphere (grounded);
## moved to the Angel after it, it is attached anew and the Angel flies.
func test_an_aura_moved_after_gravity_sphere_grants_flying_again() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var angel := put_battlefield(0, "Serra Angel")
	var flight := _make_instance(0, "Flight")
	g._put_on_battlefield(flight, 0, bears)
	put_battlefield(1, "Gravity Sphere")
	assert_false(bears.has_keyword(Mtg.Keyword.FLYING), "precondition: the Sphere is newer")
	assert_false(angel.has_keyword(Mtg.Keyword.FLYING), "precondition: the Angel too")
	g.move_aura(flight, angel)
	assert_eq(flight.attached_to, angel.id, "precondition: moved")
	assert_true(angel.has_keyword(Mtg.Keyword.FLYING),
		"attached after the Sphere: the Flight's grant is the newer effect")
	assert_false(bears.has_keyword(Mtg.Keyword.FLYING))


## Layer 2 already registered an Aura's control effect as the newest when it
## attaches: Dominating Licid made an Aura after a Control Magic on the same
## creature takes it.
func test_dominating_licid_attached_after_control_magic_takes_control() -> void:
	var victim := put_battlefield(0, "Grizzly Bears")
	var magic := _make_instance(1, "Control Magic")
	g._put_on_battlefield(magic, 1, victim)
	g.recalculate()
	assert_eq(victim.controller_id, 1, "precondition: Control Magic took it")
	var licid := put_battlefield(0, "Dominating Licid")
	add_mana(0, Mtg.ManaColor.U, 2)
	add_mana(0, Mtg.ManaColor.C)
	g.priority_player = 0
	assert_ok(g.activate_ability(0, licid, 0, [TargetRef.card(victim)]))
	resolve_stack()
	assert_eq(licid.attached_to, victim.id, "precondition: attached")
	assert_eq(victim.controller_id, 0, "the newer control effect wins (CR 613.7e, layer 2)")


## Layer 4 too: Animate Artifact and Titania's Song each change whether the
## other applies (a loop, CR 613.8b — timestamp order). The Aura entered
## before the Song; moved onto the Black Vise after it, it is the NEWER
## effect there: the Song makes the Vise a creature first, so the Aura (as
## long as it "isn't a creature") does nothing and the Song's removal takes
## the Vise's abilities. By its entry the Aura went first and saved them.
func test_animate_artifact_moved_after_titanias_song_is_the_newer_effect() -> void:
	var tome := put_battlefield(0, "Jayemdae Tome")
	var vise := put_battlefield(0, "Black Vise")
	var animate := _make_instance(0, "Animate Artifact")
	g._put_on_battlefield(animate, 0, tome)
	put_battlefield(1, "Titania's Song")
	assert_false(tome.cur_abilities_silenced,
		"precondition: the older Aura animated the Tome before the Song looked")
	g.move_aura(animate, vise)
	assert_eq(animate.attached_to, vise.id, "precondition: moved")
	assert_true(vise.is_creature(), "the Song animates the Vise")
	assert_true(vise.cur_abilities_silenced,
		"the Song applied first, so its removal reaches the Vise")
	assert_true(tome.cur_abilities_silenced, "and the Tome, no longer enchanted")
