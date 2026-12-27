@icon("res://addons/orby/icon.svg")
class_name Orby
extends Node3D
## ORBY, a flying camera for VR games. Put this one node into your game and it is ready:
## it finds the headset and the hands by itself. Press the menu button on the left controller.

signal turned_on
signal turned_off
signal mode_changed(mode: StringName)
signal photo_taken(path: String)
signal photo_failed
signal timer_ticked(seconds_left: int)
signal recording_started
signal recording_stopped(path: String) ## path is "" when no video was saved
signal tablet_opened
signal tablet_closed

const MODES: Array[StringName] = [&"follow", &"selfie", &"eyes", &"tripod", &"hand", &"orbit", &"drone"]
const SIZES: Array[Vector2i] = [Vector2i(640, 360), Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]
const SPEEDS: Array[int] = [15, 24, 30, 60]
const STEPS := { zoom = [0.75, 1.0, 1.4, 2.0, 3.0], distance = [1.0, 1.5, 2.2, 3.2, 4.5], smooth = [0.0, 0.25, 0.5, 0.75, 1.0] }

const Rig := preload("orby_rig.gd")
const Flight := preload("orby_flight.gd")
const Ball := preload("orby_ball.gd")
const Tablet := preload("orby_tablet.gd")
const Words := preload("orby_words.gd")
const Files := preload("orby_files.gd")
const Sound := preload("orby_sound.gd")
const Screen := preload("orby_window.gd")

@export_group("Opening the tablet")
## The controller that opens the tablet and holds it.
@export_enum("Left", "Right") var tablet_side_is := 0
## The button that opens and closes the tablet (a name from the OpenXR action map).
@export var open_button := "menu_button"
## Hold the button this many seconds. Use 0.6 when your game needs short presses for itself.
@export_range(0.0, 2.0, 0.1) var hold_to_open := 0.0
## The key for testing on a computer.
@export var open_key := KEY_F10
## On: the tablet is in your hand. Off: it floats in front of you.
@export var tablet_in_hand := true
## Switch ORBY on when the game starts.
@export var start_on := false

@export_group("Camera")
@export_enum("follow", "selfie", "eyes", "tripod", "hand", "orbit", "drone") var start_mode := "follow"
@export_range(0.6, 8.0, 0.1) var distance := 2.2
@export_range(0.5, 5.0, 0.05) var zoom := 1.0
@export_range(0.0, 1.0, 0.05) var smooth := 0.5
## Tripod and drone keep looking at you.
@export var look_at_me := true
## The controller whose stick flies the drone.
@export_enum("Left", "Right") var drone_side := 0
## The camera does not fly through things on these physics layers.
@export_flags_3d_physics var walls := 1

@export_group("Who sees what")
## Everything the camera can film. Untick layers that should never be in a video.
@export_flags_3d_render var camera_sees := 0xFFFFF
## This layer is only for your eyes: the ball, the tablet, menus, names.
@export_range(1, 20) var only_me_layer := 19
## This layer is only for the camera: your own head.
@export_range(1, 20) var only_camera_layer := 20
## A simple body, for games where the player has none.
@export var simple_body := false

@export_group("Picture")
## The live picture. Small and slow is good for the Quest.
@export var picture_size := Vector2i(640, 360)
@export_range(5, 72) var picture_fps := 30
## The size of videos, and of the picture in the window on a computer.
@export var video_size := Vector2i(1280, 720)
@export var photo_size := Vector2i(1920, 1080)

@export_group("Photos and videos")
## Leave empty for the folder Pictures/ORBY and Movies/ORBY.
@export var folder := ""
@export var sound_in_video := true
## Voices of other players are NOT recorded unless this is on.
@export var voices_in_video := false
## The audio buses with voice chat. Empty: every bus with "voice" or "chat" in its name.
@export var voice_buses: PackedStringArray = []

@export_group("On a computer")
@export_enum("Nothing", "Second window", "Main window") var computer_shows := 1

@export_group("Only if ORBY does not find them")
@export var origin_path: NodePath
@export var head_path: NodePath
@export var left_hand_path: NodePath
@export var right_hand_path: NodePath
## Where the fingertip is, seen from the controller.
@export var finger_at := Vector3(0, 0, -0.11)

@export_group("Language")
@export_enum("As the headset", "English", "Čeština") var language := 0

var is_on := false
var mode := &"follow"
var timer := 0            # self-timer in seconds, 0 = off
var recording := false
var recorder: OrbyRecorder # who makes the video files
var camera: Camera3D
var rig := Rig.new()
var flight: Flight
var ball: Ball
var tablet: Tablet
var game_buttons: Array[Dictionary] = [] # {id, label, press}
var pictures_drawn := 0
var _game_modes := {} # id -> Callable
var _view: SubViewport
var _black: ColorRect
var _screen: Screen
var _body: OrbyBody
var _needs := {}
var _fingers: Array = [null, null]
var _due := 0.0
var _drawn := false
var _search := 0.0
var _eyes_mask := -1
var _eyes_of: Camera3D
var _held_button := 0.0
var _button_used := false
var _gripped := [false, false]
var _count := 0.0
var _say := ""
var _say_until := 0
var _rec_from := 0
var _second := 0
var _saving := false
var _heard := 0 # sound samples in this video
var _sound: Sound
var _beep := AudioStreamPlayer3D.new()
var _beeps := {}
var _first := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000 # after the game has moved everybody
	Sound.own_bus()
	mode = StringName(start_mode)
	for what: String in ["zoom", "distance", "smooth", "look_at_me", "timer"]:
		_first[what] = get(what)
	_view = SubViewport.new()
	_view.size = picture_size
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.gui_disable_input = true
	add_child(_view)
	camera = _make_camera(_view)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.visible = false
	_view.add_child(_black)
	flight = Flight.new(self)
	ball = Ball.new()
	ball.top_level = true
	ball.visible = false
	add_child(ball)
	tablet = Tablet.new(self)
	add_child(tablet)
	for n: Node3D in [ball, tablet]:
		hide_from_camera(n)
	_screen = Screen.new()
	_screen.orby = self
	add_child(_screen)
	_beep.bus = Sound.OWN
	_beep.unit_size = 3.0
	add_child(_beep)
	_beeps = { tick = Sound.beep([[660.0, 0.0, 0.09]]), snap = Sound.beep([[1900.0, 0.0, 0.03], [900.0, 0.07, 0.05]], 0.4),
		on = Sound.beep([[520.0, 0.0, 0.1], [780.0, 0.09, 0.16]]), off = Sound.beep([[780.0, 0.0, 0.1], [520.0, 0.09, 0.16]]) }
	if recorder == null:
		var android := preload("orby_rec_android.gd").new()
		recorder = android if OS.has_feature("android") else preload("orby_rec_avi.gd").new()
	if start_on:
		turn_on.call_deferred()

func _exit_tree() -> void:
	stop_recording()
	var late := Time.get_ticks_msec() + 4000
	while _saving and Time.get_ticks_msec() < late: # the game is closing: finish the video first
		OS.delay_msec(5)
		_finish_video()
	_give_eyes_back()

func _make_camera(where: SubViewport) -> Camera3D:
	var c := Camera3D.new()
	c.near = 0.04
	where.add_child(c)
	c.current = true
	return c

# ---------------------------------------------------------------- on, off, modes

func turn_on() -> void:
	if is_on or not _find_player():
		return
	is_on = true
	flight.start()
	ball.visible = true
	_wake_layers()
	turned_on.emit()

func turn_off() -> void:
	if not is_on:
		return
	stop_recording()
	close_tablet()
	is_on = false
	_count = 0.0
	ball.visible = false
	_screen.show_picture(0)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	turned_off.emit()

## "follow", "selfie", "eyes", "tripod", "hand", "orbit", "drone", or a mode you made with add_mode().
func set_mode(id: StringName) -> void:
	if not (id in MODES or _game_modes.has(id)) or id == mode:
		return
	var was := mode
	mode = id
	if flight.held >= 0:
		flight.held = -1
	flight.new_mode(was)
	if id == &"drone":
		say(text("drone_help" if drone_side == 0 else "drone_help_right") if rig.has_hand(drone_side) else text("drone_keys"), 6.0)
	elif id == &"tripod":
		say(text("grab_help"), 5.0)
	tablet.redraw()
	mode_changed.emit(id)

## Put the camera somewhere. It stays there (tripod), or flies on from there (drone).
func put_camera(at: Transform3D) -> void:
	if mode != &"drone":
		set_mode(&"tripod")
	flight.put(at)

## Everything back to how it was at the start of the game.
func reset() -> void:
	for what: String in _first:
		set(what, _first[what])
	set_mode(StringName(start_mode))
	tablet.redraw()

## Your own mode. where: a function that gets (orby, dt) and gives back a Transform3D for the camera.
## It gets its own button on the tablet, on the page of the game.
func add_mode(id: StringName, label: String, where: Callable) -> void:
	_game_modes[id] = where
	add_button(id, label, set_mode.bind(id))

## Your own button on the tablet.
func add_button(id: StringName, label: String, on_press: Callable) -> void:
	game_buttons.append({ id = id, label = label, press = on_press })
	tablet.redraw()

func ask_mode(dt: float) -> Variant:
	return (_game_modes[mode] as Callable).call(self, dt) if _game_modes.has(mode) else null

# ---------------------------------------------------------------- the tablet

func open_tablet() -> void:
	turn_on()
	if is_on and not tablet.visible:
		tablet.open()
		tablet_opened.emit()

func close_tablet() -> void:
	if tablet.visible:
		tablet.close()
		tablet_closed.emit()

func toggle_tablet() -> void:
	if tablet.visible:
		close_tablet()
	else:
		open_tablet()

func tablet_side() -> int:
	return tablet_side_is

## The game may have a better idea where the fingertip is. hand: 0 left, 1 right.
func set_finger(hand: int, tip: Node3D) -> void:
	_fingers[hand] = tip

## A button on the tablet was pressed. You can call this from your own buttons, too.
func press(id: StringName) -> void:
	var t := String(id)
	match id:
		&"hide": close_tablet()
		&"settings", &"game": tablet.go_page(id)
		&"back": tablet.go_page(&"camera")
		&"more": tablet.go_page(&"game")
		&"photo": take_photo(timer)
		&"timer": timer = { 0: 3, 3: 5, 5: 10 }.get(timer, 0)
		&"record":
			if recording:
				stop_recording()
			else:
				start_recording()
		&"look": look_at_me = not look_at_me
		&"place":
			tablet_in_hand = not tablet_in_hand
			tablet.put_in_air()
			tablet.hold_off()
		&"language": language = 2 if lang() == 0 else 1
		&"picture": picture_size = SIZES[(_nearest(SIZES.map(func(s: Vector2i) -> float: return s.y), picture_size.y) + 1) % 4]
		&"video":
			if not recording:
				video_size = SIZES[(_nearest(SIZES.map(func(s: Vector2i) -> float: return s.y), video_size.y) + 1) % 4]
		&"fps":
			if not recording:
				picture_fps = SPEEDS[(_nearest(SPEEDS, picture_fps) + 1) % 4]
		&"sound": if not recording: sound_in_video = not sound_in_video
		&"voices": if not recording: voices_in_video = not voices_in_video
		&"screen": computer_shows = (computer_shows + 1) % (2 if get_viewport().use_xr else 3)
		&"reset": reset()
		&"power": turn_off()
		_:
			if id in MODES:
				set_mode(id)
			elif t.ends_with("+") or t.ends_with("-"):
				step(t.left(-1), 1 if t.ends_with("+") else -1)
			for g in game_buttons:
				if g.id == id:
					(g.press as Callable).call()
	tablet.redraw()

## One step up or down. what: "zoom", "distance" or "smooth".
func step(what: String, dir: int) -> void:
	set(what, STEPS[what][clampi(level_of(what) + dir, 0, 4)])

func level_of(what: String) -> int:
	return _nearest(STEPS[what], get(what))

func _nearest(list: Array, v: float) -> int:
	var best := 0
	for i in list.size():
		if absf(list[i] - v) < absf(list[best] - v):
			best = i
	return best

func lang() -> int:
	return language - 1 if language > 0 else (1 if OS.get_locale_language() == "cs" else 0)

func text(id: String) -> String:
	return Words.say(id, lang())

## A short text on the tablet.
func say(t: String, seconds := 3.0) -> void:
	_say = t
	_say_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	tablet.redraw()

func message() -> String:
	return _say

# ---------------------------------------------------------------- who sees what

func _bit(layer: int) -> int:
	return 1 << (layer - 1)

## You see it, the camera does not: menus, names, hints. Or put the node into the group "orby_hide".
func hide_from_camera(node: Node) -> void:
	_layer(node, _bit(only_me_layer))

## The camera sees it, you do not: your own head. Or put the node into the group "orby_only".
func show_only_to_camera(node: Node) -> void:
	_layer(node, _bit(only_camera_layer))

## Both see it again.
func show_to_both(node: Node) -> void:
	_layer(node, 0)

func _layer(node: Node, bits: int) -> void:
	var all: Array[Node] = node.find_children("*", "VisualInstance3D", true, false)
	all.append(node)
	for n in all:
		var v := n as VisualInstance3D
		if v == null:
			continue
		if not v.has_meta(&"orby_was"):
			v.set_meta(&"orby_was", v.layers)
		v.layers = bits if bits else int(v.get_meta(&"orby_was"))

## Groups and the layers of your eyes. This runs once a second, so new things are found, too.
func _wake_layers() -> void:
	for g: Array in [[&"orby_hide", only_me_layer], [&"orby_only", only_camera_layer]]:
		for n: Node in get_tree().get_nodes_in_group(g[0]):
			_layer(n, _bit(g[1]))
	if rig.head != _eyes_of:
		_give_eyes_back()
		_eyes_of = rig.head
		_eyes_mask = rig.head.cull_mask
		rig.head.cull_mask = (_eyes_mask | _bit(only_me_layer)) & ~_bit(only_camera_layer)

func _give_eyes_back() -> void:
	if is_instance_valid(_eyes_of) and _eyes_mask >= 0:
		_eyes_of.cull_mask = _eyes_mask
	_eyes_of = null

func _film_mask() -> int:
	var m := camera_sees
	if flight.in_head: # from inside your head you must not see it: film what your eyes see
		m &= rig.head.cull_mask
	return m & ~_bit(only_me_layer)

# ---------------------------------------------------------------- every frame

func _process(dt: float) -> void:
	if _saving:
		_finish_video()
	_search -= dt
	if _search <= 0.0:
		_search = 1.0
		if not _find_player():
			return
		rig.keep_up(self)
		_wake_layers()
		if is_on:
			flight.forget()
	if not rig.ok():
		if is_on:
			_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_search = minf(_search, 0.1)
		return
	_open_with_button(dt)
	if not is_on:
		return
	_grab()
	flight.fly(dt)
	camera.global_transform = Transform3D(Basis(flight.rot), flight.pos)
	camera.fov = flight.fov
	camera.far = maxf(rig.head.far, 60.0)
	camera.cull_mask = _film_mask()
	_black.visible = flight.dark > 0.003
	_black.color.a = flight.dark
	_place_ball()
	if tablet.visible:
		tablet.place()
		tablet.touch(_tips())
		if _say != "" and Time.get_ticks_msec() > _say_until:
			_say = ""
			tablet.redraw()
	_self_timer(dt)
	_draw_picture(dt)
	_record(dt)

func _find_player() -> bool:
	if not rig.ok():
		if not rig.find(self):
			return false
		if is_on: # a new player (another level): start again next to them
			flight.start()
	if simple_body and _body == null:
		_body = OrbyBody.new()
		_body.orby = self
		add_child(_body)
		for n in _body.inside():
			show_only_to_camera(n)
	return true

func _open_with_button(dt: float) -> void:
	if rig.button(tablet_side_is, open_button):
		_held_button += dt
		if not _button_used and _held_button >= hold_to_open:
			_button_used = true
			toggle_tablet()
	else:
		_held_button = 0.0
		_button_used = false

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == open_key:
		toggle_tablet()
	elif is_on and tablet.visible and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var c := get_viewport().get_camera_3d()
		if c == null:
			return
		var p := get_viewport().get_visible_rect().size * 0.5 if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else (e as InputEventMouseButton).position
		if tablet.click(c.project_ray_origin(p), c.project_ray_normal(p)):
			get_viewport().set_input_as_handled()

func _tips() -> Array:
	var tips: Array = [null, null]
	for i in 2:
		if tablet.in_hand() and i == tablet_side_is:
			continue # this hand holds the tablet
		if is_instance_valid(_fingers[i]):
			tips[i] = (_fingers[i] as Node3D).global_position
		elif rig.has_hand(i):
			tips[i] = rig.hands[i].global_transform.orthonormalized() * (finger_at * rig.size())
	return tips

## Grip next to the ball: you hold the camera. Let go: it stays there.
func _grab() -> void:
	for i in 2:
		var g := rig.grip(i) > (0.35 if flight.held == i else 0.65)
		if g and not _gripped[i] and flight.held < 0 and mode not in [&"eyes", &"hand"] \
				and rig.hands[i].global_position.distance_to(ball.global_position) < 0.15 * rig.size():
			if mode != &"tripod":
				set_mode(&"tripod")
			flight.grab(i)
			rig.buzz(i, 0.5, 0.05)
		elif flight.held == i and not g:
			flight.let_go()
			rig.buzz(i, 0.3, 0.03)
		_gripped[i] = g

func _place_ball() -> void:
	var t := Transform3D(Basis(flight.rot), flight.pos)
	if mode == &"eyes" and flight.held < 0: # it would be inside your head, so it sits above it: everybody can still see the lamp
		var h := rig.head.global_transform.orthonormalized()
		var over := Transform3D(Basis(Vector3.UP, atan2(h.basis.z.x, h.basis.z.z)), h.origin + Vector3.UP * 0.33 * rig.size())
		t = t.interpolate_with(over, smoothstep(0.7, 0.2, t.origin.distance_to(h.origin) / rig.size()))
	ball.global_transform = t.scaled_local(Vector3.ONE * rig.size())
	ball.recording = recording
	ball.counting = _count > 0.0
	ball.show_back(picture(), _in_hands())

func _in_hands() -> bool:
	return flight.held >= 0 or (mode == &"hand" and rig.has_hand(1 - tablet_side_is))

## Left and right, up and down, forward and back for the drone (each -1 to 1).
func drone_stick() -> Vector3:
	var s := rig.stick(drone_side)
	if s.length() < 0.15:
		s = Vector2.ZERO
	var v := Vector3(s.x, s.y, 0) if rig.grip(drone_side) > 0.5 else Vector3(s.x, 0, -s.y)
	if on_computer() and v == Vector3.ZERO:
		v = Vector3(_key(KEY_RIGHT) - _key(KEY_LEFT), _key(KEY_PAGEUP) - _key(KEY_PAGEDOWN), _key(KEY_DOWN) - _key(KEY_UP))
	return v

func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

## Does ORBY use this stick at the moment? Your game can ask, and not walk with it meanwhile.
func uses_stick(hand: int) -> bool:
	return is_on and mode == &"drone" and hand == drone_side

# ---------------------------------------------------------------- the picture

## The live picture, for your own screens in the game. Ask for it with need_picture().
func picture() -> ViewportTexture:
	return _view.get_texture()

## The picture is only drawn while somebody needs it. who: any name, so different things can ask.
func need_picture(who: StringName, yes: bool) -> void:
	if yes:
		_needs[who] = true
	else:
		_needs.erase(who)

func picture_needed() -> bool:
	return is_on and (recording or not _needs.is_empty() or _screen.shows() > 0 or _in_hands() \
			or (tablet.page == &"camera" and tablet.seen_from(rig.head.global_transform)))

func on_computer() -> bool:
	return not (OS.has_feature("mobile") or OS.has_feature("web") or DisplayServer.get_name() == "headless")

## In a headset the main window belongs to your eyes, so ORBY takes a second one.
func _shows_now() -> int:
	if not on_computer():
		return 0
	return 1 if computer_shows == 2 and get_viewport().use_xr else computer_shows

func _draw_picture(dt: float) -> void:
	_screen.show_picture(_shows_now())
	_drawn = false
	if not picture_needed():
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var big := video_size if recording or _screen.shows() > 0 else picture_size
	if _view.size != big:
		_view.size = big
		_due = 1.0
	_due += dt
	var each := 1.0 / picture_fps
	_drawn = _due >= each - dt * 0.5
	if _drawn:
		_due = minf(_due - each, each)
		pictures_drawn += 1
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE if _drawn else SubViewport.UPDATE_DISABLED
	if tablet.visible:
		tablet.show_view(picture(), pictures_drawn > 0)

# ---------------------------------------------------------------- photos

func _self_timer(dt: float) -> void:
	if _count <= 0.0:
		return
	var before := ceili(_count)
	_count -= dt
	if _count <= 0.0:
		_snap()
	elif ceili(_count) != before:
		_tick()

func _tick() -> void:
	timer_ticked.emit(ceili(_count))
	say(str(ceili(_count)) + "...", 1.2)
	_play("tick")

## Take a photo now, or after some seconds.
func take_photo(after := 0) -> void:
	if not is_on:
		turn_on()
	if not is_on or _count > 0.0:
		return
	if after <= 0:
		_snap()
		return
	_count = after
	_tick()

## Photos are bigger than the live picture, so they get a camera of their own for one frame.
func _snap() -> void:
	_count = 0.0
	if DisplayServer.get_name() == "headless": # no pictures at all here
		photo_failed.emit()
		return
	_play("snap")
	var v := SubViewport.new()
	v.size = photo_size
	v.msaa_3d = Viewport.MSAA_4X
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	var c := _make_camera(v)
	add_child(v)
	c.global_transform = camera.global_transform
	c.fov = camera.fov
	c.far = camera.far
	c.cull_mask = _film_mask()
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var img := v.get_texture().get_image()
	v.queue_free()
	var done := [""]
	if img and not img.is_empty():
		var own := folder
		var job := WorkerThreadPool.add_task(func() -> void: done[0] = Files.save_photo(img, own)) # packing takes a moment: not in the game's thread
		while not WorkerThreadPool.is_task_completed(job):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(job)
	if done[0] == "":
		say(text("no_photo"))
		photo_failed.emit()
	else:
		say(text("saved_photo"))
		photo_taken.emit(done[0])

func _play(what: String) -> void:
	if not rig.ok() or not _beep.is_inside_tree():
		return
	_beep.global_position = rig.head.global_transform * Vector3(0, -0.1, -0.5)
	_beep.stream = _beeps[what]
	_beep.play()

# ---------------------------------------------------------------- videos

func can_record() -> bool:
	return recorder != null and recorder.ready_here()

func start_recording() -> bool:
	if recording or _saving:
		return recording
	if not is_on:
		turn_on()
	if not is_on:
		return false
	if not can_record():
		say(text("no_video"), 5.0)
		return false
	var rate := 0
	if sound_in_video:
		_sound = Sound.new()
		_sound.start(self, voices_in_video)
		rate = int(AudioServer.get_mix_rate())
	recorder.full = false
	recorder.path = ""
	recorder.problem = ""
	if not recorder.start(folder, video_size, picture_fps, rate):
		_end_sound()
		say(text("bad_video"), 5.0)
		push_warning("ORBY: " + recorder.problem)
		return false
	recording = true
	_rec_from = Time.get_ticks_usec()
	_heard = 0
	_view.size = video_size
	_due = 1.0
	RenderingServer.frame_post_draw.connect(_film)
	_play("on")
	if _sound and not _sound.safe:
		say(text("no_sound"), 5.0)
	tablet.redraw()
	recording_started.emit()
	return true

func stop_recording() -> void:
	if not recording:
		return
	if _sound:
		_hear()
	recording = false
	RenderingServer.frame_post_draw.disconnect(_film)
	_end_sound()
	recorder.stop()
	_saving = true
	_play("off")
	say(text("saving"), 60.0)
	tablet.redraw()

## The file is finished a moment after the end of the recording.
func _finish_video() -> void:
	if recorder.still_saving():
		return
	_saving = false
	if recorder.problem != "":
		push_warning("ORBY: " + recorder.problem)
	if is_inside_tree():
		say(text("saved_video" if recorder.path != "" else "bad_video"), 5.0)
	recording_stopped.emit(recorder.path)

func recorded_seconds() -> float:
	return (Time.get_ticks_usec() - _rec_from) / 1000000.0 if recording else 0.0

func _film() -> void:
	if _drawn:
		_drawn = false
		recorder.picture(_view, recorded_seconds())

func _record(_dt: float) -> void:
	if not recording:
		return
	if _sound:
		_hear()
		if _sound.safe and not voices_in_video and _search > 0.98 and Sound.loose_voices(self):
			_sound.safe = false # somebody started to talk outside the voice buses
			say(text("no_sound"), 5.0)
	if int(recorded_seconds()) != _second: # the clock on the tablet
		_second = int(recorded_seconds())
		tablet.redraw()
	if recorder.full:
		stop_recording()

func _hear() -> void:
	var s := _sound.take()
	var new: int = (s[0] as PackedVector2Array).size() if not s.is_empty() else 0
	var missing := int(recorded_seconds() * AudioServer.get_mix_rate()) - _heard - new
	if missing > AudioServer.get_mix_rate() * 0.25: # the game got stuck and sound was lost: silence, so the rest still fits the picture
		var quiet := PackedVector2Array()
		quiet.resize(missing)
		recorder.sound(quiet, [])
		_heard += missing
	if new > 0:
		recorder.sound(s[0], s[1])
		_heard += new

func _end_sound() -> void:
	if _sound:
		_sound.stop()
		_sound = null

# ---------------------------------------------------------------- online games

## For online games: [on, where, turned, recording]. Send this to the others about 10 times a second
## and give it to their OrbyFriend, so everybody can see that you are filming.
func share() -> Array:
	if not is_on:
		return [false, Vector3.ZERO, Quaternion.IDENTITY, false]
	return [true, ball.global_position, ball.global_basis.orthonormalized().get_rotation_quaternion(), recording]
