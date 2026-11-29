extends CardScript
## Soldevi Sentry — {1} — Artifact Creature — Soldier (common, all).
## Oracle: {1}: Choose target opponent. Regenerate this creature. When it regenerates this way, that player may draw a card.
## Trusted optional Pack 5 implementation; ZIPs never provide scripts.
## With other regeneration shields up, its controller chooses which one a
## destruction uses (CR 616.1) — in combat too, where the damage step is
## held on the question for a human seat (engine/regeneration_hold.gd).

func build() -> CardData:
	var c := CardData.new("Soldevi Sentry", "{1}", Mtg.CardType.CREATURE | Mtg.CardType.ARTIFACT)
	c.pt(1, 1)
	c.with_subtypes(["soldier"])
	c.oracle("{1}: Choose target opponent. Regenerate this creature. When it regenerates this way, that player may draw a card.")
	return load("res://cards/sets/all/_rules.gd").apply(c)
