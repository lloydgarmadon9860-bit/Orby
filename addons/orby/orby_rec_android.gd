extends OrbyRecorder
## Video on a Quest: hands the pictures to the small Android plugin in android/ (it makes an MP4).
## The plugin takes the picture straight from the graphics chip, so nothing big is copied around.

var _plugin: Object

func ready_here() -> bool:
	if Engine.has_singleton("OrbyVideo"):
		_plugin = Engine.get_singleton("OrbyVideo")
	return _plugin != null and _plugin.isReady()

func start(_folder: String, size: Vector2i, fps: int, sound_rate: int) -> bool:
	var n := preload("orby_files.gd").name_now()
	var bits := int(size.x * size.y * fps * 0.17) # 1280x720 at 30: about 4.7 million bits a second
	if _plugin.start(n, size.x, size.y, fps, bits, sound_rate):
		return true
	problem = _plugin.getProblem()
	return false

func picture(view: SubViewport, at: float) -> void:
	var tex := RenderingServer.viewport_get_texture(view.get_viewport_rid())
	_plugin.picture(RenderingServer.texture_get_native_handle(tex), view.size.x, view.size.y, int(at * 1000.0))
	full = not _plugin.isFilming()

func sound(mix: PackedVector2Array, minus: Array) -> void:
	for i in minus.size():
		_plugin.minus((minus[i][0] as PackedVector2Array).to_byte_array(), minus[i][1])
	_plugin.sound(mix.to_byte_array())

func stop() -> void:
	_plugin.stop()

func still_saving() -> bool:
	if _plugin.isSaving():
		return true
	path = _plugin.getPath()
	problem = _plugin.getProblem()
	return false
