extends SceneTree
## Tests with real pictures, sound and files. They run in real time, because sound does.

const Fake := preload("fake_vr.gd")

var vr: Fake
var orby: Orby
var game: Node3D
var folder := ""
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

func wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame

func _go() -> void:
	folder = OS.get_cache_dir().path_join("orby_test_%d" % Time.get_ticks_usec())
	vr = Fake.new()
	game = load("res://demo/demo.tscn").instantiate()
	orby = game.get_node("Orby")
	orby.computer_shows = 0
	orby.folder = folder
	orby.picture_size = Vector2i(320, 180)
	orby.video_size = Vector2i(480, 270)
	orby.photo_size = Vector2i(1280, 720)
	root.add_child(game)
	await wait(0.3)
	orby.turn_on()
	await wait(2.0)
	await _off_means_off()
	await _who_sees_what()
	await _photos()
	await _windows()
	await _videos()
	await _in_real_vr()
	_clean(folder)
	print("DONE good=%d bad=%d" % [good, bad])
	quit(1 if bad else 0)

func _clean(d: String) -> void:
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)

func _picture() -> Image:
	await RenderingServer.frame_post_draw
	return orby.picture().get_image()

## How many of the dots have about this colour (0..1)?
func _part(img: Image, col: Color) -> float:
	var n := 0
	var all := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			all += 1
			if absf(c.r - col.r) + absf(c.g - col.g) + absf(c.b - col.b) < 0.25:
				n += 1
	return float(n) / all

## How many different colours are there (roughly)?
func _colours(img: Image) -> int:
	var seen := {}
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var c := img.get_pixel(x, y)
			seen[Vector3i(int(c.r * 12), int(c.g * 12), int(c.b * 12))] = true
	return seen.size()

func _off_means_off() -> void:
	orby.need_picture(&"test", true)
	await wait(0.4)
	orby.need_picture(&"test", false)
	await wait(0.1)
	var a := await _picture()
	check(_colours(a) > 12, "the live picture shows the room", "%d colours" % _colours(a))
	vr.pose_head(Vector3(0, 1.6, 0), 2.0) # everything looks different now
	await wait(1.5)
	var b := await _picture()
	check(a.get_data() == b.get_data(), "nobody needs the picture: not one dot of it changes")
	orby.need_picture(&"test", true)
	await wait(0.3)
	var c := await _picture()
	check(a.get_data() != c.get_data(), "somebody needs it: it changes")
	orby.turn_off()
	await wait(0.1)
	var d := await _picture()
	vr.pose_head(Vector3(0, 1.6, 0), 0.0)
	await wait(0.6)
	var e := await _picture()
	check(d.get_data() == e.get_data(), "ORBY off: nothing is drawn")
	orby.turn_on()
	await wait(1.0)

func _sign(col: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = SphereMesh.new()
	(m.mesh as SphereMesh).radius = 0.3
	(m.mesh as SphereMesh).height = 0.6
	m.material_override = preload("res://addons/orby/orby_look.gd").lamp(col)
	m.position = Vector3(0, 1.6, -1.5)
	game.add_child(m)
	return m

func _who_sees_what() -> void:
	var pink := Color(1, 0, 1)
	var m := _sign(pink)
	orby.set_mode(&"follow")
	await wait(1.5)
	await RenderingServer.frame_post_draw
	check(_part(root.get_texture().get_image(), pink) > 0.005 and _part(await _picture(), pink) > 0.002, "a normal thing: you and the camera see it")
	orby.hide_from_camera(m)
	await wait(0.3)
	await RenderingServer.frame_post_draw
	check(_part(root.get_texture().get_image(), pink) > 0.005 and _part(await _picture(), pink) == 0.0, "hide_from_camera: only you see it")
	orby.show_only_to_camera(m)
	await wait(0.3)
	await RenderingServer.frame_post_draw
	check(_part(root.get_texture().get_image(), pink) == 0.0 and _part(await _picture(), pink) > 0.002, "show_only_to_camera: only the camera sees it")
	m.free()
	# the ball right in front of your eyes, painted pink
	orby.set_mode(&"selfie")
	await wait(1.5)
	for n: MeshInstance3D in orby.ball.find_children("*", "MeshInstance3D", true, false):
		n.set_meta(&"paint", n.material_override)
		n.material_override = preload("res://addons/orby/orby_look.gd").lamp(pink)
	await wait(0.3)
	await RenderingServer.frame_post_draw
	var mine := _part(root.get_texture().get_image(), pink)
	check(mine > 0.0005 and _part(await _picture(), pink) == 0.0, "you see the ball, but it is not in its own picture", mine)
	for n: MeshInstance3D in orby.ball.find_children("*", "MeshInstance3D", true, false):
		n.material_override = n.get_meta(&"paint")

func _photos() -> void:
	orby.set_mode(&"selfie")
	await wait(1.2)
	var got: Array = []
	orby.photo_taken.connect(func(p: String) -> void: got.append(p))
	for i in 2:
		orby.take_photo()
		await wait(1.2)
	check(got.size() == 2 and got[0] != got[1], "two photos, two files", got)
	for p: String in got:
		var img := Image.load_from_file(p)
		check(img != null and img.get_size() == Vector2i(1280, 720) and _colours(img) > 12, "the photo is a real picture", "%s, %d bytes, %d colours" % [img.get_size() if img else "nothing", FileAccess.get_file_as_bytes(p).size(), _colours(img) if img else 0])
	check(got.is_empty() or RegEx.create_from_string("ORBY_[0-9_-]+\\.jpg$").search(got[0]) != null, "no names in the file name")
	var good_folder := orby.folder
	orby.folder = "/proc/not/possible"
	var failed := [false]
	orby.photo_failed.connect(func() -> void: failed[0] = true, CONNECT_ONE_SHOT)
	orby.take_photo()
	await wait(1.0)
	check(failed[0], "a folder that does not work: it says so")
	orby.folder = good_folder

func _windows() -> void:
	orby.need_picture(&"test", false)
	orby.computer_shows = 1
	await wait(0.8)
	var w: Window = orby._screen._window
	check(w != null and w.visible and w.get_window_id() > 0, "the second window is a real window", w.get_window_id() if w else "none")
	if w:
		await RenderingServer.frame_post_draw
		check(_colours(w.get_texture().get_image()) > 12, "ORBY's picture is in it")
	orby.computer_shows = 2
	await wait(0.6)
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	var b := await _picture()
	b.resize(a.get_width(), a.get_height())
	var off := 0.0
	for i in 200:
		var p := Vector2i(randi() % a.get_width(), randi() % a.get_height())
		var x := a.get_pixelv(p)
		var y := b.get_pixelv(p)
		off += absf(x.r - y.r) + absf(x.g - y.g) + absf(x.b - y.b)
	check(off / 200.0 < 0.12, "the main window shows ORBY's picture", "%.3f different" % (off / 200.0))
	orby.computer_shows = 0
	await wait(0.2)
	check(orby._screen.get_child_count() == 0, "and it is gone again")

# ---------------------------------------------------------------- video

func _tone(pitch: float, bus: StringName) -> AudioStreamPlayer:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 44100
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = 44100
	var d := PackedByteArray()
	d.resize(88200)
	for i in 44100:
		d.encode_s16(i * 2, int(sin(TAU * pitch * i / 44100.0) * 8000.0))
	w.data = d
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.bus = bus
	game.add_child(p)
	p.play()
	return p

## How loud is this pitch in the sound of the file?
func _loud(file: String, pitch: float) -> float:
	var raw := folder.path_join("sound.raw")
	OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-i", file, "-ac", "1", "-ar", "8000", "-f", "s16le", raw])
	var d := FileAccess.get_file_as_bytes(raw)
	DirAccess.remove_absolute(raw)
	var n := mini(d.size() / 2, 16000)
	var a := 0.0
	var b := 0.0
	for i in range(2000, n):
		var v := d.decode_s16(i * 2) / 32768.0
		a += v * cos(TAU * pitch * i / 8000.0)
		b += v * sin(TAU * pitch * i / 8000.0)
	return sqrt(a * a + b * b) * 2.0 / maxf(n - 2000, 1.0)

func _record(seconds: float) -> String:
	var got: Array = []
	orby.recording_stopped.connect(func(p: String) -> void: got.append(p), CONNECT_ONE_SHOT)
	var ok := orby.start_recording()
	if not ok:
		return ""
	await wait(seconds)
	orby.stop_recording()
	await wait(0.5)
	return got[0] if got.size() == 1 else ""

func _videos() -> void:
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, "Voices")
	AudioServer.set_bus_volume_db(AudioServer.bus_count - 1, -5.0)
	var music := _tone(500.0, &"Master")
	var friend := _tone(1200.0, &"Voices")
	orby.picture_fps = 15
	orby.set_mode(&"orbit")
	await wait(0.5)
	var file := await _record(4.0)
	check(file != "" and not orby.recording, "a video is recorded", file)
	var out: Array = []
	OS.execute("ffprobe", ["-v", "error", "-count_frames", "-show_entries", "stream=codec_name,width,height,nb_read_frames,duration,sample_rate,r_frame_rate", "-of", "compact", file], out, true)
	print("INFO ", "".join(out).strip_edges().replace("\n", " / "))
	var info := "".join(out)
	check("codec_name=mjpeg|width=480|height=270" in info and "codec_name=pcm_s16le" in info and "rror" not in info, "ffprobe can read it: pictures and sound")
	var n := RegEx.create_from_string("nb_read_frames=(\\d+)").search(info)
	var frames := int(n.get_string(1)) if n else 0
	check(frames >= 58 and frames <= 72, "4 seconds with 15 pictures a second", "%d pictures" % frames)
	var raw := folder.path_join("all.raw")
	OS.execute("ffmpeg", ["-y", "-v", "error", "-i", file, "-f", "s16le", raw], out, true)
	var long := FileAccess.get_file_as_bytes(raw).size() / 4.0 / 44100.0
	DirAccess.remove_absolute(raw)
	check(absf(long - frames / 15.0) < 0.25, "sound and pictures have the same length", "%.2f s and %.2f s" % [long, frames / 15.0])
	OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-ss", "2", "-i", file, "-frames:v", "1", folder.path_join("a.png")])
	var img := Image.load_from_file(folder.path_join("a.png"))
	check(img != null and _colours(img) > 12, "the pictures in the video are real", _colours(img) if img else 0)
	var mine := _loud(file, 500.0)
	var theirs := _loud(file, 1200.0)
	check(mine > 0.1 and theirs < mine * 0.01, "sound of the game yes, voice of the friend no", "game %.4f, friend %.5f" % [mine, theirs])
	orby.voices_in_video = true
	file = await _record(2.5)
	mine = _loud(file, 500.0)
	theirs = _loud(file, 1200.0)
	check(mine > 0.1 and theirs > 0.05, "voices switched on: the friend is in the video", "game %.4f, friend %.4f" % [mine, theirs])
	orby.voices_in_video = false
	# somebody talks, but the game plays it like any other sound: then better no sound at all
	var live := AudioStreamPlayer.new()
	live.stream = AudioStreamGenerator.new()
	game.add_child(live)
	live.play()
	file = await _record(1.5)
	check(file != "" and _loud(file, 500.0) < 0.001, "a voice that cannot be taken out: a video without sound", _loud(file, 500.0))
	live.free()
	music.free()
	friend.free()
	orby.sound_in_video = false
	file = await _record(1.0)
	out.clear()
	OS.execute("ffprobe", ["-v", "error", "-show_entries", "stream=codec_name", "-of", "compact", file], out, true)
	check("mjpeg" in "".join(out) and not "pcm" in "".join(out), "sound switched off: only pictures")
	var left := 0
	for b in AudioServer.bus_count:
		left += AudioServer.get_bus_effect_count(b)
	check(left == 0, "after recording no listeners stay behind")
	check(orby.ball.recording == false or orby.recording, "the lamp is off again")
	orby.sound_in_video = true
	orby.turn_off()
	orby.turn_on()
	orby.start_recording()
	orby.turn_off()
	await wait(0.5)
	check(not orby.recording and not orby._saving, "switching ORBY off ends the recording")
	orby.turn_on()

## The main picture is drawn for two eyes, like in a headset. (Not a Quest: only Godot's simple phone-VR.)
func _in_real_vr() -> void:
	var xr := XRServer.find_interface("Native mobile")
	if xr == null or not xr.initialize():
		print("INFO two-eye test not possible here")
		return
	root.use_xr = true
	orby.set_mode(&"follow")
	orby.computer_shows = 1
	await wait(1.5)
	var img := await _picture()
	check(_colours(img) > 12, "with two-eye drawing: ORBY's picture is still right", "%d colours" % _colours(img))
	var w: Window = orby._screen._window
	await RenderingServer.frame_post_draw
	check(w != null and _colours(w.get_texture().get_image()) > 12, "with two-eye drawing: the second window works")
	orby.computer_shows = 2
	await wait(0.4)
	check(orby._screen._over == null and is_instance_valid(orby._screen._window), "with two-eye drawing: ORBY never covers what your eyes see")
	root.use_xr = false
	xr.uninitialize()
	orby.computer_shows = 0
