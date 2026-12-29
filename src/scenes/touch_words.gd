extends RefCounted
## Hints are written for a keyboard and mouse. While the touch pad is on, this turns them into the
## buttons and gestures a phone really has (22 Dec audit, B9). UI.label, UI.button and each scene's
## message line use it, so a new hint is covered as soon as its phrase is in the list.
## The most exact phrases come first.

const PHRASES := [
	# the space fight
	["Hold G for 3 s to warp out", "Hold WARP for 3 s to get away"],
	["hold G to warp out", "hold WARP to get away"], ["hold G for", "hold WARP for"], ["warp out (G)", "hold WARP"],
	["press Space to fire the laser", "press FIRE for the laser"], ["Press F to raise", "Press SHIELDS to raise"],
	["raise shields (F)", "press SHIELDS"], ["Press R to send", "Press POWER to send"], ["to WEAPONS (R)", "to WEAPONS (POWER)"],
	["hold ← or → (A or D)", "push the stick left or right"], ["hold ↑ (W)", "hold THRUST"], ["hold X to brake", "hold BRAKE"],
	["keep moving (W)", "keep moving"], ["Paused — P to carry on.", "Paused. PAUSE again to carry on."], ["PAUSED (P)", "PAUSED"],
	["board her (B)", "press BOARD"], ["Board her (B)", "Press BOARD"], ["boarded now (B, or Select on a controller)", "boarded now: press BOARD"],
	["press B to board", "press BOARD"], [": press B", ": press BOARD"], ["so try every key", "so try every button"],
	["F: shields", "Shields"], ["R: power to", "Power to"], ["  (Tab / i / Esc to close)", "  (SHIP closes)"],
	# boarding
	["You walk one person: the arrow keys, or hold the left mouse button where you want to go. Tab or 1-8 changes person.", "You walk one person with the stick (left thumb). NEXT changes person."], ["TO ME (M)", "TO ME"],
	["arrows, or hold the left button on the deck: walk · Tab or 1-8: change person · drag: pick a squad · right-click: send, attack", "stick: walk · NEXT: change person · tap a person, then a spot: send · pinch: zoom"],
	["Click a crew member (or press 1–5), then a room. Mouse wheel or Z zooms in. Space pauses.", "Tap a crew member, then a room. Pinch to zoom. PAUSE stops the clock."],
	[" T: line / wedge. Q / E turn the view. Space pauses.", " TURN turns the view, pinch zooms. PAUSE stops the clock."],
	["Orders: H to the medbay · A all repel boarders · B board · X recall · G stance · K finisher cam.", "Orders are the buttons along the bottom."],
	["H holds, R retreats, T changes formation.", "HOLD and RETREAT are on the bar."], ["Space pauses; orders", "PAUSE stops the clock; orders"],
	["Keys: G changes the picked crew member's stance (Attack / Guard / Grapple). F throws", "FLASH throws"], ["D seals the doors", "SEAL shuts the doors"],
	["Guard stance (G)", "Guard stance"], ["Press O to follow", "Tap ACTION CAM to follow"], [" Press V to go back.", ""],
	[" (Q / E turn it, the wheel zooms, middle-drag pans)", " (pinch zooms, two fingers pan)"], [" (K).", "."],
	[" · T: line · O: overview · Q/E: turn · wheel: zoom", " · pinch: zoom"], [" · T: wedge · O: overview · Q/E: turn · wheel: zoom", " · pinch: zoom"],
	["right-click: move", "press and hold: move"], ["Right-click", "Press and hold"], ["right-click", "press and hold"],
	# the ruins
	["Hold the mouse on the floor (or the arrow keys) to walk. 1 to 4: change person. M: map. Q / E: turn.", "Push the stick to walk, or tap a spot. NEXT changes person. MAP shows it all. TURN turns the view, pinch zooms."], ["Press D to disarm", "Tap DISARM to disarm"],
	["seen (M)", "seen"],
	# the rover and its field guide
	["Press G: field guide", "GUIDE opens the field guide"], ["Scan first (Q)", "Tap SCAN first"], ["Hold F to charge", "Hold FIRE to charge"],
	["(hold F to charge)", "(hold FIRE to charge)"], ["(hold F)", "(hold FIRE)"], ["Lander — E to unload", "Lander: ACTION to unload"], ["dig blind (E)", "dig blind (ACTION)"],
	["(Z: ", "(MAP: "], ["W and S drive forwards and back, A and D steer. Space fires the jets for a hop.", "Hold DRIVE to go and REVERSE to back up. The stick steers: point it where you want to face. JETS hop."],
	# space flight, the station and the hangar
	["E: dock at", "ORBIT: dock at"], ["E: enter orbit", "ORBIT: enter orbit"], ["E: orbit", "ORBIT: orbit"],
	["wheel to zoom · Q / E", "pinch to zoom"], ["click / Space: next   Esc: close", "Tap: next"], ["click or Space", "Tap to go on"],
]

static var click: RegEx
static var key: RegEx

static func of(text: String) -> String:
	for p in PHRASES:
		if text.contains(p[0]) and not (String(p[1]).begins_with(p[0]) and text.contains(p[1])):      # already said (or "press BOARD" becomes "press BOARDOARD")
			text = text.replace(p[0], p[1])
	if click == null:
		click = RegEx.create_from_string("\\b([Cc])lick\\b")
	for m in click.search_all(text):
		text = text.replace(m.get_string(), "Tap" if m.get_string(1) == "C" else "tap")
	return text

## a button's label: without the key it also answers to, "Back (Esc)" or "SHIP [1]"
static func button(text: String) -> String:
	if key == null:
		key = RegEx.create_from_string("\\s*(\\((Esc|Space|Tab|F11|[A-Z])\\)|\\[[1-9]\\])")
	return of(key.sub(text, "", true))
