extends OrbyRecorder
## Video on a computer, without any extra program: a file full of JPEG pictures with sound (AVI, Motion JPEG).
## Pictures are packed in a second thread, so the game keeps running.

const MOST_WAITING := 12
const BIGGEST := 1900000000 # this kind of file breaks when it is over 2 GB

var _file: FileAccess
var _path := ""
var _size: Vector2i
var _fps := 30
var _rate := 0
var _index := PackedByteArray()
var _movi := 0
var _pictures := 0
var _samples := 0
var _last := PackedByteArray()
var _todo: Array = []
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _thread: Thread

func ready_here() -> bool:
	return DisplayServer.get_name() != "headless" and not OS.has_feature("web")

func start(folder: String, size: Vector2i, fps: int, sound_rate: int) -> bool:
	_path = preload("orby_files.gd").free_path(folder, true, ".avi")
	_file = FileAccess.open(_path, FileAccess.WRITE) if _path != "" else null
	if _file == null:
		problem = "The video file could not be made."
		return false
	_size = size
	_index.clear()
	_last.clear()
	_pictures = 0
	_samples = 0
	_fps = fps
	_rate = sound_rate
	_write_head()
	_thread = Thread.new()
	_thread.start(_work)
	return true

func picture(view: SubViewport, at: float) -> void:
	_lock.lock()
	var busy := _todo.size() > MOST_WAITING
	_lock.unlock()
	if not busy:
		_push(["p", view.get_texture().get_image(), at])

func sound(mix: PackedVector2Array, minus: Array) -> void:
	_push(["s", mix, minus])

func stop() -> void:
	_push(["end"])

func still_saving() -> bool:
	if _thread == null:
		return false
	if _thread.is_alive():
		return true
	_thread.wait_to_finish()
	_thread = null
	return false

func _push(what: Array) -> void:
	_lock.lock()
	_todo.append(what)
	_lock.unlock()
	_wake.post()

func _work() -> void:
	while true:
		_wake.wait()
		_lock.lock()
		var job: Array = _todo.pop_front()
		_lock.unlock()
		match job[0]:
			"end":
				_finish()
				return
			"p":
				_add_picture(job[1], job[2])
			"s":
				_add_sound(job[1], job[2])

func _add_picture(img: Image, at: float) -> void:
	if img == null or img.is_empty() or full:
		return
	if img.get_size() != _size:
		img.resize(_size.x, _size.y)
	var jpg := img.save_jpg_to_buffer(0.88)
	# when a picture came late, the one before it is shown a little longer
	while not _last.is_empty() and _pictures < int(at * _fps):
		_chunk("00dc", _last)
		_pictures += 1
	if _pictures <= int(at * _fps):
		_chunk("00dc", jpg)
		_pictures += 1
	_last = jpg

func _add_sound(mix: PackedVector2Array, minus: Array) -> void:
	var out := PackedByteArray()
	out.resize(mix.size() * 4)
	for m: Array in minus:
		var take: PackedVector2Array = m[0]
		var loud: float = m[1]
		for i in mini(mix.size(), take.size()):
			mix[i] -= take[i] * loud
	for i in mix.size():
		var s := mix[i].clampf(-1.0, 1.0) * 32767.0
		out.encode_s16(i * 4, int(s.x))
		out.encode_s16(i * 4 + 2, int(s.y))
	_chunk("01wb", out)
	_samples += mix.size()

func _chunk(id: String, data: PackedByteArray) -> void:
	if full:
		return
	var i := _index.size()
	_index.resize(i + 16)
	for c in 4:
		_index[i + c] = id.unicode_at(c)
	_index.encode_u32(i + 4, 0x10)
	_index.encode_u32(i + 8, _file.get_position() - _movi)
	_index.encode_u32(i + 12, data.size())
	_text(id)
	_file.store_32(data.size())
	_file.store_buffer(data)
	if data.size() % 2 == 1:
		_file.store_8(0)
	full = _file.get_position() > BIGGEST

func _text(id: String) -> void:
	_file.store_buffer(id.to_ascii_buffer())

func _numbers(list: Array) -> void:
	for n: int in list:
		_file.store_32(n)

## The beginning of the file. It is written twice: the second time with the right lengths.
func _write_head() -> void:
	var sound_part := 0 if _rate == 0 else 8 + 4 + 8 + 56 + 8 + 16
	_text("RIFF"); _file.store_32(0); _text("AVI ")
	_text("LIST"); _file.store_32(4 + 8 + 56 + 8 + 4 + 8 + 56 + 8 + 40 + sound_part); _text("hdrl")
	_text("avih"); _file.store_32(56)
	_numbers([1000000 / _fps, 0, 0, 0x10, _pictures, 0, 1 if _rate == 0 else 2, 0, _size.x, _size.y, 0, 0, 0, 0])
	_text("LIST"); _file.store_32(4 + 8 + 56 + 8 + 40); _text("strl")
	_text("strh"); _file.store_32(56); _text("vids"); _text("MJPG")
	_numbers([0, 0, 0, 1, _fps, 0, _pictures, 0, 0xFFFFFFFF, 0, 0])
	_file.store_16(_size.x); _file.store_16(_size.y)
	_text("strf"); _file.store_32(40)
	_numbers([40, _size.x, _size.y, 1 | (24 << 16)]); _text("MJPG")
	_numbers([_size.x * _size.y * 3, 0, 0, 0, 0])
	if _rate > 0:
		_text("LIST"); _file.store_32(4 + 8 + 56 + 8 + 16); _text("strl")
		_text("strh"); _file.store_32(56); _text("auds"); _file.store_32(0)
		_numbers([0, 0, 0, 4, _rate * 4, 0, _samples, 0, 0xFFFFFFFF, 4, 0, 0])
		_text("strf"); _file.store_32(16)
		_file.store_16(1); _file.store_16(2); _file.store_32(_rate); _file.store_32(_rate * 4)
		_file.store_16(4); _file.store_16(16)
	_text("LIST"); _file.store_32(0)
	_movi = _file.get_position()
	_text("movi")

func _finish() -> void:
	var end := _file.get_position()
	_text("idx1"); _file.store_32(_index.size()); _file.store_buffer(_index)
	var all := _file.get_position()
	_file.seek(0)
	_write_head()
	_file.seek(4); _file.store_32(all - 8)
	_file.seek(_movi - 4); _file.store_32(end - _movi)
	_file.close()
	_file = null
	path = ProjectSettings.globalize_path(_path) if _pictures > 0 else ""
	if path == "":
		DirAccess.remove_absolute(_path)
