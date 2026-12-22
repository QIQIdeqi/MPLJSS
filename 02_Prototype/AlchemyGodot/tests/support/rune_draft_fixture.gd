extends RefCounted
## Use the same offer and host actions as a player, including full-host replacement.

static func equip(panel, vacancy_only := false) -> bool:
	if not panel.visible or panel.mode != "reward" or panel.finishing:
		return false
	for rune in panel.cards:
		for target in panel.runes.reward_actions(rune):
			if vacancy_only and target.kind != "equip":
				continue
			panel.activate({"kind":"card","rune":rune})
			panel.activate({"kind":"host","host":target.host})
			if target.kind == "swap":
				panel.activate({"kind":"hole","host":target.host,"slot":target.slot,"uid":target.old})
			return panel.finishing and panel.hit.get("host") == target.host and panel.hit.get("rune") == rune
	return false

## Restore a neutral loadout for tests that measure unmodified skill or resonance effects.
static func equip_then_remove(panel) -> bool:
	if not equip(panel, true):
		return false
	var uid: String = panel.runes.slots[panel.hit.host][panel.hit.slot]
	panel._process(1.3)
	return panel.runes.relocate(uid,"",-1)
