class_name PointerInput
extends RefCounted
## One steering pointer (mouse or one finger) plus a "dab" action (Space, right mouse,
## or a touch on the on-screen DAB button / dab zone). Touch and mouse work side by side.
## Feed it from a node's _input(). Emulated mouse events from touch are ignored so the
## GUI can still use them for buttons.

signal dab_pressed
signal dab_released

var active := false              # steering pointer held down
var screen_pos := Vector2.ZERO   # where the tool is (with the touch offset applied)
var finger_pos := Vector2.ZERO   # raw finger/mouse position
var is_touch := false
var has_hover := false           # mouse is over the window (tool preview follows it)
var drag_delta := Vector2.ZERO   # accumulated relative motion since last consume_delta()

## Pointer presses only count if they start inside this rect (keeps toolbars clickable).
var play_rect := Rect2(0, 0, 100000, 100000)
## Touches here fire a dab instead of steering.
var dab_enabled := false
var dab_center := Vector2.ZERO
var dab_radius := 0.0
var dab_zone := Rect2()          # optional larger zone (e.g. right third of the screen)
var touch_offset := Vector2(0, -70)
## Optional: returns true for screen points covered by HUD buttons, so presses there are ignored.
var blocker: Callable

var _finger := -1
var _dab_fingers := {}


func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return false
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if dab_enabled and _in_dab(mb.position):
					dab_pressed.emit()
					return true
				if play_rect.has_point(mb.position) and not _blocked(mb.position):
					active = true
					is_touch = false
					finger_pos = mb.position
					screen_pos = mb.position
					return true
			elif active and not is_touch:
				active = false
				return true
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				dab_pressed.emit()
			else:
				dab_released.emit()
			return true
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return false
		var mm := event as InputEventMouseMotion
		if not (active and is_touch):
			is_touch = false
			has_hover = true
			finger_pos = mm.position
			screen_pos = mm.position
			drag_delta += mm.relative
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if dab_enabled and _in_dab(st.position):
				_dab_fingers[st.index] = true
				dab_pressed.emit()
				return true
			if _finger == -1 and play_rect.has_point(st.position) and not _blocked(st.position):
				_finger = st.index
				active = true
				is_touch = true
				has_hover = false
				finger_pos = st.position
				screen_pos = st.position + touch_offset
				return true
		else:
			if _dab_fingers.has(st.index):
				_dab_fingers.erase(st.index)
				dab_released.emit()
				return true
			if st.index == _finger:
				_finger = -1
				active = false
				return true
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _finger:
			# Measure movement from this finger's own last position. Godot's web build
			# computes sd.relative against whichever finger last used the same slot in the
			# browser's changedTouches list, so a dab tap with the other thumb would make the
			# steering finger's next drag look like a huge jump.
			drag_delta += sd.position - finger_pos
			finger_pos = sd.position
			screen_pos = sd.position + touch_offset
			return true
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.keycode == KEY_SPACE and not k.echo:
			if k.pressed:
				dab_pressed.emit()
			else:
				dab_released.emit()
			return true
	return false


func consume_delta() -> Vector2:
	var d := drag_delta
	drag_delta = Vector2.ZERO
	return d


func _blocked(p: Vector2) -> bool:
	return blocker.is_valid() and bool(blocker.call(p))


func _in_dab(p: Vector2) -> bool:
	if dab_radius > 0.0 and p.distance_to(dab_center) <= dab_radius:
		return true
	return dab_zone.size != Vector2.ZERO and dab_zone.has_point(p)
