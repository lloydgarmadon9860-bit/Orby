extends SceneTree
## Tests without pictures. A pretend headset walks, turns, presses and grabs.
## Usage: tests/run_tests.sh

const Fake := preload("fake_vr.gd")
const DT := 1.0 / 72.0

var vr: Fake
var orby: Orby
var game: Node3D
var origin: XROrigin3D
var head_cam: XRCamera3D
var bad := 0
var good := 0

func _initialize() -> void:
	_go()

func check(ok: bool, what: String, more: Variant = "") -> void:
	if ok:
		good += 1
	else:
		bad += 1
	print("ok   " if ok else "FAIL ", what, "" if str(more) == "" else "  (" + str(more) + ")")

func frames(n: int) -> void:
	for _i in n:
		await process_frame

func _go() -> void:
	vr = Fake.new()
	await _empty_game()
	await _no_headset()
	await _room_test()
	print("DONE good=%d bad=%d" % [good, bad])
	quit(1 if bad else 0)

# ---------------------------------------------------------------- a game with only a headset

func _empty_game() -> void:
	game = Node3D.new()
	origin = XROrigin3D.new()
	head_cam = XRCamera3D.new()
	origin.add_child(head_cam)
	game.add_child(origin)
	orby = Orby.new() # nothing is set, nothing is connected
	game.add_child(orby)
	root.add_child(game)
	await frames(3)
	check(not orby.is_on and not orby.ball.visible, "empty game: off at the start")
	var draws := orby.pictures_drawn
	await frames(80)
	check(orby.pictures_drawn == draws, "empty game: nothing is drawn while it is off")
	orby.open_tablet()
	await frames(5)
	check(orby.is_on and orby.rig.head == head_cam, "empty game: finds the headset by itself")
	check(orby.tablet.visible and not orby.tablet.in_hand(), "empty game: without hands the tablet floats")
	check(orby.pictures_drawn > draws, "empty game: the live picture is drawn when you look at the tablet")
	var fine := true
	for m: StringName in Orby.MODES:
		orby.set_mode(m)
		await frames(90)
		fine = fine and orby.mode == m and orby.camera.global_position.is_finite() and orby.camera.global_basis.is_finite()
	check(fine, "empty game: all modes run")
	# the player is created again (a new level)
	origin.free()
	await frames(20)
	check(orby.is_inside_tree(), "the player disappears: ORBY survives")
	origin = XROrigin3D.new()
	head_cam = XRCamera3D.new()
	origin.add_child(head_cam)
	game.add_child(origin)
	origin.position = Vector3(30, 0, 5)
	await frames(100)
	check(orby.rig.head == head_cam and orby.camera.global_position.distance_to(head_cam.global_position) < 4.0, "a new player appears: ORBY finds it")
	game.free()

func _no_headset() -> void:
	game = Node3D.new()
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	game.add_child(cam)
	orby = Orby.new()
	game.add_child(orby)
	root.add_child(game)
	cam.make_current()
	await frames(3)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F10
	key.pressed = true
	Input.parse_input_event(key)
	await frames(3)
	check(orby.tablet.visible, "no VR: the key F10 opens the tablet")
	await frames(3)
	# click the selfie button with the mouse
	var b := _button(&"selfie")
	var to: Vector3 = orby.tablet.to_global(orby.tablet.at((b.rect as Rect2).get_center()))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = cam.unproject_position(to)
	root.push_input(click)
	await frames(3)
	check(orby.mode == &"selfie", "no VR: a mouse click presses a button", orby.mode)
	game.free()

# ---------------------------------------------------------------- a room with walls

func _room_test() -> void:
	game = load("res://demo/demo.tscn").instantiate()
	orby = game.get_node("Orby")
	orby.language = 1
	origin = game.get_node("XROrigin3D")
	root.add_child(game)
	vr.pose_head(Vector3(0, 1.6, 0))
	vr.rest_hands()
	await frames(10)
	await _button_opens()
	await _walk_all_modes()
	await _swap_modes()
	await _walls()
	await _teleport()
	await _steady()
	await _fingers()
	await _grab()
	await _drone()
	await _needs()
	_layers()
	await _own_things()
	await _timer()
	_friends()
	_giants()
	_words()

func _button_opens() -> void:
	vr.button(0, &"menu_button", true)
	await frames(30)
	check(orby.tablet.visible and orby.tablet.in_hand(), "the menu button opens the tablet in the left hand")
	vr.button(0, &"menu_button", false)
	await frames(2)
	vr.button(0, &"menu_button", true)
	await frames(30)
	vr.button(0, &"menu_button", false)
	check(not orby.tablet.visible and orby.is_on, "pressing it again hides the tablet, ORBY stays on")
	await frames(3)
	orby.hold_to_open = 0.5
	vr.button(0, &"menu_button", true)
	await frames(10)
	var early := orby.tablet.visible
	await frames(40)
	vr.button(0, &"menu_button", false)
	check(not early and orby.tablet.visible, "hold_to_open: a short press does nothing, a long one opens")
	orby.hold_to_open = 0.0
	orby.close_tablet()
	await frames(2)

## What happened between two frames: [metres, degrees], and is the camera in a wall?
var _p := Vector3.INF
var _r := Quaternion.IDENTITY
var worst_step := 0.0
var worst_turn := 0.0
var in_wall := 0
var through := 0
var unseen := 0
var out_of_view := 0
var seen := 0

func _start_watch() -> void:
	_p = Vector3.INF
	worst_step = 0.0
	worst_turn = 0.0
	in_wall = 0
	through = 0
	unseen = 0
	out_of_view = 0
	seen = 0

func _watch(view := false) -> void:
	var c := orby.camera.global_transform
	var q := c.basis.get_rotation_quaternion()
	var space := game.get_world_3d().direct_space_state
	var ask := PhysicsPointQueryParameters3D.new()
	ask.position = c.origin
	ask.collision_mask = 1
	for hit in space.intersect_point(ask):
		if hit.collider is StaticBody3D:
			in_wall += 1
	if _p != Vector3.INF and orby.flight.dark < 0.95: # while the picture is black it may jump
		if OS.has_environment("ORBY_LOG") and (_p.distance_to(c.origin) > 0.15 or _r.angle_to(q) > 0.13):
			print("LOG ", orby.mode, " step ", _p.distance_to(c.origin), " turn ", rad_to_deg(_r.angle_to(q)), " far ", c.origin.distance_to(orby.rig.head.global_position), " swing ", orby.flight._swing, " to ", orby.flight._swing_to, " reach ", orby.flight._reach, " at ", origin.global_position)
		worst_step = maxf(worst_step, _p.distance_to(c.origin))
		worst_turn = maxf(worst_turn, rad_to_deg(_r.angle_to(q)))
		var ray := PhysicsRayQueryParameters3D.create(_p, c.origin, 1)
		ray.exclude = _balls()
		if _p.distance_to(c.origin) > 0.001 and not space.intersect_ray(ray).is_empty():
			through += 1
	_p = c.origin
	_r = q
	if view and orby.flight.dark < 0.5:
		var h: Vector3 = orby.rig.head.global_position
		seen += 1
		if not _in_picture(h):
			out_of_view += 1
		var ray := PhysicsRayQueryParameters3D.create(c.origin, h, 1)
		ray.exclude = _balls()
		if not space.intersect_ray(ray).is_empty():
			unseen += 1

func _balls() -> Array[RID]:
	var l: Array[RID] = []
	for n in game.get_children():
		if n is RigidBody3D:
			l.append(n.get_rid())
	return l

func _in_picture(p: Vector3) -> bool:
	var l := orby.camera.global_transform.affine_inverse() * p
	var t := tan(deg_to_rad(orby.camera.fov) * 0.5)
	return l.z < -0.01 and absf(l.y / l.z) < t and absf(l.x / l.z) < t * 16.0 / 9.0

const WAY: Array[Vector3] = [Vector3(0, 0, 0), Vector3(2.4, 0, -1.0), Vector3(2.4, 0, 2.2), Vector3(4.6, 0, 2.2), Vector3(4.8, 0, -3.6), Vector3(2.2, 0, -4.4),
	Vector3(-4.8, 0, -1.0), Vector3(-5.6, 0, 4.4), Vector3(1.0, 0, 4.6), Vector3(0, 0, 0)]

## Walk round the room and around the wall in it, looking about, for some seconds.
func _walk(speed: float, view: bool, settle := 1.5) -> void:
	var way := 0.0
	var i := 0
	var time := 0.0
	var yaw := 0.0
	while i < WAY.size() - 1:
		var d := WAY[i + 1] - WAY[i]
		way += speed * DT
		if way >= d.length():
			way -= d.length()
			i += 1
			continue
		origin.global_position = WAY[i] + d.normalized() * way
		yaw = lerp_angle(yaw, atan2(-d.x, -d.z), 0.06)
		time += DT
		vr.pose_head(Vector3(0.02 * sin(time * 9.0), 1.6 + 0.03 * sin(time * 11.0), 0), yaw + 0.5 * sin(time * 1.3), 0.35 * sin(time * 0.9))
		vr.rest_hands()
		await process_frame
		_watch(view and time > settle)

func _walk_all_modes() -> void:
	orby.turn_on()
	for m: StringName in Orby.MODES:
		orby.set_mode(m)
		if m in [&"tripod", &"drone"]:
			orby.put_camera(Transform3D(Basis(), Vector3(-1.0, 1.9, 3.0)))
		await frames(100)
		_start_watch()
		var look := m in [&"follow", &"selfie", &"orbit", &"tripod", &"drone"]
		await _walk(1.8, look)
		check(worst_step < 0.2 and worst_turn < 14.0, "%s: moves smoothly while you walk" % m, "most in one frame: %.3f m, %.1f degrees" % [worst_step, worst_turn])
		if m != &"eyes" and m != &"hand":
			check(in_wall == 0 and through == 0, "%s: never in a wall or through one" % m, "%d %d" % [in_wall, through])
		if look:
			check(out_of_view <= seen * 0.01, "%s: you are in the picture" % m, "%d of %d frames not" % [out_of_view, seen])
		if m in [&"follow", &"selfie", &"orbit"]:
			check(unseen <= seen * 0.06, "%s: no wall in front of you" % m, "%d of %d frames" % [unseen, seen])
	# running fast, like in a game where you move with your arms
	orby.set_mode(&"follow")
	await frames(60)
	_start_watch()
	await _walk(6.0, true)
	check(worst_step < 0.25 and out_of_view <= seen * 0.03 and in_wall == 0 and through == 0, "follow: also when you run 6 m a second", "%.3f m, %d of %d not in the picture" % [worst_step, out_of_view, seen])

func _swap_modes() -> void:
	origin.global_position = Vector3(0, 0, 0)
	vr.pose_head(Vector3(0, 1.6, 0))
	vr.rest_hands()
	await frames(60)
	_start_watch()
	seed(7)
	var last := &""
	var worst := ""
	for i in 60:
		var m: StringName = Orby.MODES[randi() % 7]
		var was := worst_step
		orby.set_mode(m)
		for _f in randi_range(6, 90):
			await process_frame
			_watch()
		if worst_step > was:
			worst = "%s to %s" % [last, m]
		last = m
	check(worst_step < 0.2 and worst_turn < 15.0, "60 quick changes of the mode: no jump", "most in one frame: %.3f m, %.1f degrees, %s" % [worst_step, worst_turn, worst])
	check(in_wall == 0 and through == 0, "60 quick changes of the mode: not through walls")
	# the camera stands behind the wall, then you want the selfie
	orby.set_mode(&"tripod")
	orby.put_camera(Transform3D(Basis(), Vector3(5.0, 1.5, -2.0)))
	await frames(200)
	_start_watch()
	orby.set_mode(&"selfie")
	var black := 0.0
	for _f in 120:
		await process_frame
		_watch()
		black = maxf(black, orby.flight.dark)
	check(black > 0.99 and worst_step < 0.2 and through == 0, "a wall is in the way: the picture goes black for a moment instead of flying through", "%.2f black, %.3f m" % [black, worst_step])

func _walls() -> void:
	# stand with your back very close to a wall
	for place: Array in [["back to the wall", Vector3(0, 0, 4.6), 0.0], ["face to the wall", Vector3(0, 0, 4.6), PI], ["in a corner", Vector3(-5.6, 0, 4.6), 0.4]]:
		origin.global_position = place[1]
		vr.pose_head(Vector3(0, 1.6, 0), place[2])
		vr.rest_hands()
		for m: StringName in [&"follow", &"selfie", &"orbit"]:
			orby.set_mode(m)
			await frames(150)
			_start_watch()
			for _f in 60:
				await process_frame
				_watch(true)
			var far := orby.camera.global_position.distance_to(orby.rig.head.global_position)
			check(in_wall == 0 and through == 0 and unseen == 0 and out_of_view == 0 and far > (0.25 if m == &"orbit" else 0.5), "%s, %s: you are in the picture, the camera is not in the wall" % [place[0], m], "%.2f m away" % far)
	origin.global_position = Vector3.ZERO
	vr.pose_head(Vector3(0, 1.6, 0))
	vr.rest_hands()

func _teleport() -> void:
	orby.set_mode(&"follow")
	await frames(120)
	origin.global_position = Vector3(4.6, 0, 2.0)
	var black := 0.0
	for _f in 30:
		await process_frame
		black = maxf(black, orby.flight.dark)
	var far := orby.camera.global_position.distance_to(orby.rig.head.global_position)
	check(black > 0.99 and far < 3.0, "you teleport: the camera comes along, with a short black moment", "%.1f m away" % far)
	origin.global_position = Vector3.ZERO
	await frames(60)

func _steady() -> void:
	for m: StringName in [&"hand", &"eyes"]:
		orby.set_mode(m)
		await frames(90)
		var from := orby.camera.global_transform
		var moved := 0.0
		var turned := 0.0
		for i in 200: # a shaking hand (and head): 2 degrees and 8 mm, about 8 times a second
			var t := i * DT * TAU * 8.0
			var shake := Transform3D(Basis.from_euler(Vector3(sin(t), cos(t * 1.1), 0) * deg_to_rad(2.0)), Vector3(sin(t), cos(t), 0) * 0.008)
			vr._move(vr.head, vr.at[0] * shake)
			vr._move(vr.hands[1], vr.at[2] * shake)
			await process_frame
			if i > 60:
				moved = maxf(moved, orby.camera.global_position.distance_to(from.origin))
				turned = maxf(turned, rad_to_deg(orby.camera.global_basis.get_rotation_quaternion().angle_to(from.basis.get_rotation_quaternion())))
		check(turned < 0.7 and moved < 0.006, "%s: the shaking is removed" % m, "2.8 degrees became %.2f, 11 mm became %.1f" % [turned, moved * 1000.0])
		vr.pose_head(Vector3(0, 1.6, 0))
		vr.rest_hands()
		# but a real turn is followed quickly
		if m == &"hand":
			vr.pose_hand(1, Transform3D(Basis(Vector3.UP, 1.2) * vr.at[2].basis, vr.at[2].origin))
		else:
			vr.pose_head(Vector3(0, 1.6, 0), 1.2)
		var want := orby.rig.hands[1].global_basis if m == &"hand" else orby.rig.head.global_basis
		await frames(50)
		want = orby.rig.hands[1].global_basis if m == &"hand" else orby.rig.head.global_basis
		var off := rad_to_deg((-orby.camera.global_basis.z).angle_to(-want.z))
		check(off < 8.0, "%s: a real turn is followed" % m, "%.1f degrees behind after 0.7 s" % off)
		vr.pose_head(Vector3(0, 1.6, 0))
		vr.rest_hands()

# ---------------------------------------------------------------- the tablet

func _button(id: StringName) -> Dictionary:
	for b in orby.tablet.buttons:
		if b.id == id:
			return b
	return {}

## Put the right fingertip on the board: at a button, this far in front of it.
func _finger(dot: Vector2, z: float) -> void:
	var tip: Vector3 = orby.tablet.to_global(orby.tablet.at(dot) + Vector3(0, 0, z))
	var b := vr.at[0].basis
	vr.pose_hand(1, origin.global_transform.affine_inverse() * Transform3D(b, tip - b * orby.finger_at))
	await process_frame

## Move the finger in, wait, and out again, like a real one.
func _push(id: StringName, out := true) -> void:
	var at: Vector2 = (_button(id).rect as Rect2).get_center()
	for z: float in [0.06, 0.04, 0.02, 0.006, -0.004, -0.008]:
		await _finger(at, z)
	if out:
		for z: float in [0.0, 0.01, 0.03, 0.06]:
			await _finger(at, z)

var pressed: Array = []

func _fingers() -> void:
	orby.set_mode(&"follow")
	vr.pose_hand(0, vr.at[0] * Transform3D(Basis(Vector3.RIGHT, 0.15), Vector3(-0.2, -0.2, -0.3)))
	orby.open_tablet()
	await frames(5)
	orby.mode_changed.connect(func(m: StringName) -> void: pressed.append(m))
	await _push(&"selfie")
	check(pressed == [&"selfie"], "a finger presses a button once", pressed)
	pressed.clear()
	await _push(&"orbit", false)
	var at: Vector2 = (_button(&"orbit").rect as Rect2).get_center()
	for i in 60: # stay on it, tremble, slide over the other buttons
		await _finger(at + Vector2(sin(i * 0.4) * 500.0, 0), -0.004 + 0.006 * sin(i * 1.7))
	check(pressed == [&"orbit"], "staying and sliding on the board does not press again", pressed)
	await _finger(at, 0.05)
	await _finger(at, 0.05)
	pressed.clear()
	await _push(&"eyes")
	await _push(&"follow")
	check(pressed == [&"eyes", &"follow"], "after leaving the board the next press counts", pressed)
	# the page changes under the finger
	await _push(&"settings", false)
	var here: Vector2 = Vector2(937, 80)
	check(orby.tablet.page == &"settings", "the settings page opens")
	var before := [orby.look_at_me, orby.language, orby.picture_fps]
	for i in 40:
		await _finger(here + Vector2(-300.0 * (i / 40.0), 200.0 * (i / 40.0)), -0.003)
	check(before == [orby.look_at_me, orby.language, orby.picture_fps] and orby.tablet.page == &"settings", "the new page is not pressed by the same touch")
	await _finger(here, 0.06)
	await _finger(here, 0.06)
	await _push(&"back")
	check(orby.tablet.page == &"camera", "and back again with a new touch", orby.tablet.page)
	# very fast: through the board between two frames
	pressed.clear()
	at = (_button(&"drone").rect as Rect2).get_center()
	await _finger(at, 0.07)
	await _finger(at, -0.05)
	await _finger(at, 0.07)
	check(pressed == [&"drone"], "a very fast finger is noticed, too", pressed)
	# from behind
	pressed.clear()
	at = (_button(&"selfie").rect as Rect2).get_center()
	await _finger(at + Vector2(0, 600), -0.1)
	await _finger(at + Vector2(0, 600), -0.1)
	for z: float in [-0.1, -0.05, -0.01, 0.01, 0.05]:
		await _finger(at, z)
	check(pressed.is_empty(), "a finger that comes from behind presses nothing", pressed)
	# the hand that holds the tablet cannot press it
	check(orby._tips()[0] == null and orby._tips()[1] != null, "the hand that holds the tablet does not press")
	var z := orby.zoom
	await _push(&"zoom+")
	check(orby.zoom > z, "zoom +", orby.zoom)
	await _push(&"distance-")
	check(is_equal_approx(orby.distance, 1.5), "distance -", orby.distance)
	await _push(&"smooth+")
	check(is_equal_approx(orby.smooth, 0.75), "smooth +", orby.smooth)
	await _push(&"timer")
	check(orby.timer == 3, "timer", orby.timer)
	orby.add_button(&"wave", "Wave", func() -> void: pressed.append("wave"))
	orby.add_mode(&"top", "From above", func(o: Orby, _dt: float) -> Transform3D: return Transform3D(Basis(Vector3.RIGHT, -PI / 2), o.rig.head.global_position + Vector3.UP * 1.0))
	await _push(&"settings")
	await _push(&"more")
	pressed.clear()
	await _push(&"wave")
	await _push(&"top")
	await frames(130)
	check(pressed == ["wave", &"top"] and orby.camera.global_position.distance_to(orby.rig.head.global_position + Vector3.UP) < 0.1, "a game's own button and own mode work", pressed)
	orby.tablet.go_page(&"settings")
	await _finger(at, 0.1)
	await _push(&"reset")
	check(orby.distance == 2.2 and orby.zoom == 1.0 and orby.smooth == 0.5 and orby.mode == &"follow" and orby.timer == 0, "reset")
	await _push(&"power")
	check(not orby.is_on and not orby.tablet.visible and not orby.ball.visible, "turn off")
	vr.rest_hands()

func _grab() -> void:
	orby.turn_on()
	orby.set_mode(&"selfie")
	await frames(120)
	var b := vr.at[0].basis
	vr.pose_hand(1, Transform3D(b, orby.ball.global_position + Vector3(0.05, 0, 0.03)))
	await frames(3)
	vr.grip(1, 1.0)
	await frames(3)
	check(orby.flight.held == 1 and orby.mode == &"tripod", "grip next to the ball: you hold it")
	_start_watch()
	for i in 60:
		vr.pose_hand(1, Transform3D(b, vr.at[2].origin + Vector3(-0.008, 0.004, -0.004)))
		await process_frame
		_watch()
	await frames(40)
	check(worst_step < 0.05, "held: it moves with the hand, no jump", "%.3f m" % worst_step)
	vr.grip(1, 0.0)
	await frames(30)
	var there := orby.camera.global_position
	check(there.distance_to(vr.at[2].origin) < 0.2, "held: it is where the hand is", "%.2f m" % there.distance_to(vr.at[2].origin))
	vr.rest_hands()
	origin.global_position = Vector3(1.0, 0, 0.8)
	await frames(120)
	check(orby.camera.global_position.distance_to(there) < 0.01 and _in_picture(orby.rig.head.global_position), "let go: it stays there and keeps looking at you")
	vr.grip(1, 1.0)
	await frames(5)
	check(orby.flight.held == -1, "grip far away from the ball does nothing")
	vr.grip(1, 0.0)
	origin.global_position = Vector3.ZERO

func _drone() -> void:
	vr.pose_head(Vector3(0, 1.6, 0))
	vr.rest_hands()
	orby.set_mode(&"follow")
	await frames(100)
	orby.set_mode(&"drone")
	await frames(10)
	check(orby.uses_stick(0) and not orby.uses_stick(1), "drone: the game can ask if the stick is taken")
	var from := orby.camera.global_position
	vr.stick(0, Vector2(0, 1))
	await frames(50)
	var gone := orby.camera.global_position - from
	check(gone.z < -0.8 and absf(gone.x) < 0.3, "drone: stick forward flies the way you look", gone)
	vr.stick(0, Vector2(0, 1))
	vr.grip(0, 1.0)
	from = orby.camera.global_position
	await frames(60)
	check(orby.camera.global_position.y - from.y > 0.5, "drone: grip and stick flies up", "%.2f m" % (orby.camera.global_position.y - from.y))
	vr.grip(0, 0.0)
	vr.stick(0, Vector2(0, -1)) # backwards into the wall behind you, higher up is no wall
	orby.put_camera(Transform3D(Basis(), Vector3(-2, 1.5, 3)))
	_start_watch()
	for _i in 300:
		await process_frame
		_watch()
	check(in_wall == 0 and through == 0 and orby.camera.global_position.z < 4.9, "drone: a wall stops it", orby.camera.global_position)
	vr.stick(0, Vector2(0.05, 0.08))
	from = orby.camera.global_position
	await frames(60)
	from = orby.camera.global_position
	await frames(60)
	check(orby.camera.global_position.distance_to(from) < 0.01, "drone: a tiny touch of the stick does not move it", "%s %s" % [orby.camera.global_position - from, orby.flight._vel])
	vr.stick(0, Vector2.ZERO)

# ---------------------------------------------------------------- drawing only when needed

func _drawn_in(n: int) -> int:
	var was := orby.pictures_drawn
	await frames(n)
	return orby.pictures_drawn - was

func _needs() -> void:
	orby.close_tablet()
	orby.set_mode(&"follow")
	await frames(30)
	check(await _drawn_in(72) == 0, "on, but nobody looks: nothing is drawn")
	check((orby.camera.get_viewport() as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED, "the picture is switched off")
	orby.need_picture(&"test", true)
	for f: int in [15, 30, 60]:
		orby.picture_fps = f
		await frames(10)
		var n := await _drawn_in(144)
		check(absi(n - f * 2) <= 2, "%d pictures a second" % f, "%d in 2 seconds" % n)
	orby.picture_fps = 30
	orby.need_picture(&"test", false)
	check(await _drawn_in(30) == 0, "nobody needs it any more: nothing is drawn")
	orby.open_tablet()
	await frames(10)
	check(await _drawn_in(72) > 25, "you look at the tablet: it is drawn")
	vr.pose_head(Vector3(0, 1.6, 0), 0.0, 1.3)
	await frames(5)
	check(await _drawn_in(72) == 0, "you look away from the tablet: it rests")
	vr.pose_head(Vector3(0, 1.6, 0))
	orby.press(&"settings")
	await frames(3)
	check(await _drawn_in(30) == 0, "on the settings page: it rests")
	orby.turn_off()
	check(await _drawn_in(72) == 0, "off: nothing is drawn")
	orby.need_picture(&"test", true)
	check(await _drawn_in(72) == 0, "off stays off, even when somebody asks for the picture")
	orby.need_picture(&"test", false)

func _layers() -> void:
	orby.turn_on()
	var me := 1 << 18
	var cam := 1 << 19
	var eyes := orby.rig.head.cull_mask
	check(eyes & me and not eyes & cam, "your eyes see the ball and not your own head")
	check(not orby.camera.cull_mask & me and orby.camera.cull_mask & cam, "the camera sees your head and not the ball")
	var n := MeshInstance3D.new()
	var kid := MeshInstance3D.new()
	kid.layers = 5
	n.add_child(kid)
	game.add_child(n)
	orby.hide_from_camera(n)
	check(n.layers == me and kid.layers == me, "hide_from_camera")
	orby.show_only_to_camera(n)
	check(n.layers == cam and kid.layers == cam, "show_only_to_camera")
	orby.show_to_both(n)
	check(n.layers == 1 and kid.layers == 5, "show_to_both gives the old layers back")
	n.add_to_group(&"orby_hide")
	orby._wake_layers()
	check(n.layers == me, "the group orby_hide works")
	n.free()

func _own_things() -> void:
	# things that fall or walk around are not walls
	origin.global_position = Vector3.ZERO
	var b := RigidBody3D.new()
	b.freeze = true
	var s := CollisionShape3D.new()
	s.shape = SphereShape3D.new()
	(s.shape as SphereShape3D).radius = 0.4
	b.add_child(s)
	b.position = Vector3(0, 1.8, 1.0)
	game.add_child(b)
	orby.set_mode(&"follow")
	await frames(120)
	var far := orby.camera.global_position.distance_to(orby.rig.head.global_position)
	check(far > 2.0, "a ball behind you is not a wall", "%.2f m away" % far)
	b.free()

func _timer() -> void:
	var ticks: Array = []
	orby.timer_ticked.connect(func(n: int) -> void: ticks.append(n))
	orby.take_photo(3)
	await frames(150)
	check(ticks == [3, 2, 1], "self-timer counts 3, 2, 1", ticks)
	await frames(90)
	# there is no picture without graphics: it must say so and not crash
	check(orby._count == 0.0, "self-timer ends")

func _friends() -> void:
	var f := OrbyFriend.new()
	game.add_child(f)
	orby.recording = true
	orby._place_ball()
	var d := orby.share()
	orby.recording = false
	f.show_share(d)
	check(f.visible and f._ball.recording and f.global_position.distance_to(orby.ball.global_position) < 0.01, "friends see your ball and the red lamp")
	for junk: Array in [[], [1, 2, 3, 4], [true, Vector3(NAN, 0, 0), Quaternion.IDENTITY, true], [true, Vector3.ZERO, Quaternion(0, 0, 0, 0), true], ["x", null, null, null]]:
		f.show_share(junk)
	check(f.global_position.is_finite(), "broken data from the net is ignored")
	f.free()

func _giants() -> void:
	orby.recorder = OrbyRecorder.new()
	check(not orby.can_record() and not orby.start_recording() and not orby.recording, "a recorder that cannot work: no red lamp and no video")

func _words() -> void:
	var W := preload("res://addons/orby/orby_words.gd")
	var fine := true
	for id: String in W.ALL:
		fine = fine and W.ALL[id].size() == 2 and W.ALL[id][0] != "" and W.ALL[id][1] != ""
	check(fine, "all texts are there in English and Czech")
	var F := preload("res://addons/orby/orby_files.gd")
	check(RegEx.create_from_string("^ORBY_\\d{4}-\\d\\d-\\d\\d_\\d\\d-\\d\\d-\\d\\d$").search(F.name_now()) != null, "file names are only ORBY and the time", F.name_now())
