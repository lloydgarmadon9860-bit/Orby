extends Node
## For a pretend Android phone (an emulator): films a nearly empty game with the real Android part and says how it went.
## Look at the output with: adb logcat -s godot:V. This is not a test on a Quest.

const Fake := preload("fake_vr.gd")

func _ready() -> void:
	var vr := Fake.new()
	var origin := XROrigin3D.new() # nothing in it: an emulator cannot draw Godot's 3D materials
	origin.add_child(XRCamera3D.new())
	add_child(origin)
	var orby := Orby.new()
	add_child(orby)
	print("ORBYTEST plugin: ", Engine.has_singleton("OrbyVideo"), ", recorder can film: ", orby.can_record())
	print("ORBYTEST photo folders: ", preload("res://addons/orby/orby_files.gd").folders("", false))
	orby.picture_fps = 15
	orby.video_size = Vector2i(640, 360)
	orby.photo_size = Vector2i(640, 360)
	orby.set_mode(&"orbit")
	orby.photo_taken.connect(func(p: String) -> void: print("ORBYTEST photo: ", p))
	orby.photo_failed.connect(func() -> void: print("ORBYTEST photo FAILED"))
	orby.recording_stopped.connect(func(p: String) -> void: print("ORBYTEST video: '", p, "' problem: '", orby.recorder.problem, "'"))
	var tone := AudioStreamPlayer.new()
	var hum := AudioStreamWAV.new()
	hum.format = AudioStreamWAV.FORMAT_16_BITS
	hum.mix_rate = 22050
	hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hum.loop_end = 2205
	var d := PackedByteArray()
	d.resize(4410)
	for i in 2205:
		d.encode_s16(i * 2, int(sin(TAU * 500.0 * i / 22050.0) * 9000.0))
	hum.data = d
	tone.stream = hum
	add_child(tone)
	tone.play()
	vr.pose_head(Vector3(-0.6, 1.6, 0.6))
	vr.rest_hands()
	orby.turn_on()
	get_tree().root.disable_3d = true # an emulator is slow: only ORBY's own picture is drawn
	_test_card(orby)
	await _wait(8.0)
	orby.take_photo()
	await _wait(8.0)
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var F := preload("res://addons/orby/orby_files.gd")
	for f in F.folders("", false):
		print("ORBYTEST without the Android part, ", f, ": ", F.save_photo(img, f))
	print("ORBYTEST start: ", orby.start_recording(), " ", orby.recorder.problem)
	await _wait(25.0)
	print("ORBYTEST pictures drawn: ", orby.pictures_drawn, ", still filming: ", orby.recording)
	orby.stop_recording()
	await _wait(8.0)
	print("ORBYTEST end, frames per second here: ", Engine.get_frames_per_second())

func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame

## A coloured strip in ORBY's own picture: red must be at the top left, blue below it.
func _test_card(orby: Orby) -> void:
	for i in 2:
		var c := ColorRect.new()
		c.color = [Color.RED, Color.BLUE][i]
		c.position = Vector2(20, 20 + i * 60)
		c.size = Vector2(120, 60)
		orby.camera.get_viewport().add_child(c)
