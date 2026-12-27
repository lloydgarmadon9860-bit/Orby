extends Node
## On a computer: shows ORBY's picture in a second window or in the main window,
## so any screen recorder (OBS, for example) can film it.

var orby: Orby
var _window: Window
var _over: CanvasLayer
var _shows := 0

## what: 0 nothing, 1 second window, 2 main window
func show_picture(what: int) -> void:
	if what == _shows and (what != 1 or is_instance_valid(_window)):
		return
	_shows = what
	if is_instance_valid(_window):
		_window.queue_free()
	if is_instance_valid(_over):
		_over.queue_free()
	_window = null
	_over = null
	if what == 1:
		_window = Window.new()
		_window.visible = false
		_window.title = "ORBY"
		_window.force_native = true # a real window of its own, not one inside the game
		_window.size = Vector2i(1280, 720)
		_window.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_SCREEN_WITH_MOUSE_FOCUS
		_window.close_requested.connect(func() -> void: orby.computer_shows = 0)
		_window.disable_3d = true
		_window.add_child(_picture())
		add_child(_window)
		_window.show()
	elif what == 2:
		_over = CanvasLayer.new()
		_over.layer = 90
		_over.add_child(_picture())
		add_child(_over)

func _picture() -> Control:
	var all := ColorRect.new()
	all.color = Color.BLACK
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := TextureRect.new()
	t.texture = orby.picture()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all.add_child(t)
	return all

func shows() -> int:
	return _shows
