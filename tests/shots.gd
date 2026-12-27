extends SceneTree
## Pictures of the demo, to look at. Usage: tests/run_shots.sh

const Fake := preload("fake_vr.gd")

var vr: Fake
var demo: Node3D
var orby: Orby
var out := "res://screenshots"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	_go()

## Time goes by without drawing anything: there is no graphics chip here. Needs --fixed-fps.
func wait(seconds: float) -> void:
	RenderingServer.render_loop_enabled = false
	for _i in int(seconds * 72.0):
		await process_frame
	RenderingServer.render_loop_enabled = true
	for _i in 4:
		await process_frame

func shot(n: String, view: Viewport = root) -> void:
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("picture ", n)

func _go() -> void:
	print("start")
	vr = Fake.new()
	demo = load("res://demo/demo.tscn").instantiate()
	orby = demo.get_node("Orby")
	orby.computer_shows = 0
	orby.language = 1
	orby.video_size = Vector2i(1280, 720)
	orby.picture_size = Vector2i(1280, 720)
	root.add_child(demo)
	vr.pose_head(Vector3(-0.6, 1.6, 0.6), 0.0, -0.05)
	vr.rest_hands()
	orby.need_picture(&"shots", true)
	await wait(0.2)
	orby.turn_on()
	print("on ", orby.is_on)
	var want := "" 
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			want = a.trim_prefix("--part=")
	if want in ["", "modes"]:
		await _modes()
	if want in ["", "things"]:
		await _things()
	quit()

func _picture() -> SubViewport:
	return orby.camera.get_viewport() as SubViewport

func _modes() -> void:
	# a friendly pose: one hand waves
	vr.pose_hand(1, vr.at[0] * Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0.36, 0.02, -0.18)))
	for m: StringName in Orby.MODES:
		orby.set_mode(m)
		if m == &"tripod":
			orby.put_camera(Transform3D(Basis(), Vector3(-3.6, 1.1, -1.6)))
		if m == &"drone":
			vr.stick(0, Vector2(0.4, -0.7))
			vr.grip(0, 1.0)
			await wait(0.5)
			vr.stick(0, Vector2(0.5, 0.9))
			await wait(0.8)
			vr.stick(0, Vector2.ZERO)
			vr.grip(0, 0.0)
		if m == &"orbit":
			await wait(1.5)
		if m == &"hand": # hold it out and film yourself
			vr.pose_hand(1, vr.at[0] * Transform3D(Basis(Vector3.UP, PI - 0.5) * Basis(Vector3.RIGHT, 0.05), Vector3(0.36, -0.16, -0.62)))
		else:
			vr.pose_hand(1, vr.at[0] * Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0.36, 0.02, -0.18)))
		await wait(2.2)
		await shot("mode_" + m, _picture())

func _things() -> void:
	# the ball, seen by your own eyes, with the sun behind you
	vr.pose_head(Vector3(0.6, 1.6, -0.4), 2.75, -0.02)
	vr.rest_hands()
	demo.head.fov = 34.0
	orby.look_at_me = false
	for look: Array in [["ball", PI - 0.5, 0.0], ["ball_recording", PI + 0.6, 1.0]]:
		var at: Transform3D = vr.at[0] * Transform3D(Basis(Vector3.UP, look[1]), Vector3(0, -0.02, -0.5))
		orby.put_camera(at)
		orby.set_process(true)
		await wait(2.0)
		if look[2] > 0.0:
			orby.set_process(false)
			orby.ball.recording = true
			await wait(0.4)
		orby.ball._blink = 3.0
		await shot(look[0])
		orby.ball.recording = false
	# held in the hand: there is a small screen on its back
	vr.pose_head(Vector3(-0.6, 1.6, 0.6), 0.0, 0.0)
	vr.pose_hand(1, vr.at[0] * Transform3D(Basis(Vector3.UP, 0.12), Vector3(0.05, -0.17, -0.36)))
	orby.set_process(true)
	demo.head.fov = 50.0
	orby.set_mode(&"hand")
	await wait(2.0)
	await shot("ball_in_hand")
	demo.head.fov = 75.0
	vr.pose_head(Vector3(-0.6, 1.6, 0.6), 0.0, -0.5)
	orby.set_process(true)
	orby.look_at_me = true
	orby.set_mode(&"selfie")
	# the tablet in the left hand, the right finger next to it
	vr.pose_hand(0, vr.at[0] * Transform3D(Basis(Vector3.UP, -0.05) * Basis(Vector3.RIGHT, 0.12), Vector3(-0.2, -0.17, -0.36)))
	vr.button(0, &"menu_button", true)
	await wait(0.1)
	vr.button(0, &"menu_button", false)
	# the right finger points at the photo button
	var tip: Vector3 = orby.tablet.to_global(orby.tablet.at(Vector2(1190, 775)) + Vector3(0, 0, 0.012))
	var turn := Basis(Vector3.UP, 0.45) * Basis(Vector3.RIGHT, -0.35)
	vr.pose_hand(1, demo.origin.global_transform.affine_inverse() * Transform3D(turn, tip - turn * orby.finger_at))
	await wait(1.6)
	await shot("tablet")
	await shot("tablet_buttons", orby.tablet._ui)
	# the same tablet floating in the air, seen from the front
	vr.rest_hands()
	orby.press(&"place")
	demo.head.fov = 46.0
	await wait(0.4)
	orby.tablet.global_transform = demo.head.global_transform * Transform3D(Basis(Vector3.UP, -0.12), Vector3(0, 0, -0.42))
	orby.tablet._in_air = orby.rig.space().affine_inverse() * orby.tablet.global_transform
	await wait(0.4)
	await shot("tablet_front")
	orby.press(&"place")
	demo.head.fov = 75.0
	orby.press(&"settings")
	await wait(0.4)
	await shot("tablet_settings", orby.tablet._ui)
	await shot("tablet_settings_vr")
	orby.press(&"back")
	orby.language = 2
	orby.recording = true
	orby._rec_from = Time.get_ticks_usec() - 73000000
	orby.set_mode(&"orbit")
	await wait(0.1)
	await shot("tablet_czech_recording", orby.tablet._ui)
	orby.press(&"settings")
	await wait(0.2)
	await shot("tablet_czech_settings", orby.tablet._ui)
	orby.recording = false
