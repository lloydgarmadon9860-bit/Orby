extends Control
## Draws the tablet: round buttons, small pictures and texts. It is only drawn again when something changed.

const Look := preload("orby_look.gd")
const Words := preload("orby_words.gd")

var tablet: Node3D
var _font: Font

func _ready() -> void:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.55
	_font = f

func _draw() -> void:
	_box(Rect2(Vector2.ZERO, size), Look.NIGHT, 74)
	var orby: Orby = tablet.orby
	if tablet.page == &"camera":
		_box((tablet.VIEW as Rect2).grow(5), Color("0c1026"), 28)
		var line: String = orby.message()
		var x := 40.0
		if orby.recording:
			draw_circle(Vector2(54, 498), 12, Look.CORAL, true, -1, true)
			var s := int(orby.recorded_seconds())
			_text("%d:%02d" % [s / 60, s % 60], Rect2(76, 476, 110, 44), 30, Look.CORAL, HORIZONTAL_ALIGNMENT_LEFT)
			x = 190.0
		_text(line, Rect2(x, 476, 812 - x, 44), 28, Look.SKY, HORIZONTAL_ALIGNMENT_LEFT)
		for i in 3: # the three - / + pairs share one box with five dots
			var what: String = ["zoom", "distance", "smooth"][i]
			var r := Rect2(28 + i * 412.0, 706, 400, 146)
			_box(r, Look.DUSK.darkened(0.25), 36)
			_text(Words.say(what, orby.lang()), Rect2(r.position.x + 124, r.position.y + 26, 152, 46), 32, Look.SKY)
			var n: int = orby.level_of(what)
			for d in 5:
				draw_circle(Vector2(r.position.x + 200 + (d - 2) * 27, r.position.y + 100), 8.5, Look.MINT if d <= n else Look.NIGHT.lightened(0.12), true, -1, true)
	else:
		_text(Words.say("settings" if tablet.page == &"settings" else "more", orby.lang()), Rect2(300, 28, 680, 104), 50, Look.CREAM)
	for b: Dictionary in tablet.buttons:
		_button(b)

func _button(b: Dictionary) -> void:
	var r: Rect2 = b.rect
	var back := Look.DUSK
	var ink := Look.SKY
	match b.kind:
		&"photo":
			back = Look.CREAM
			ink = Look.NIGHT
		&"record":
			back = Look.CORAL
			ink = Color.WHITE
		&"step":
			back = Look.DUSK.lightened(0.06)
	if b.lit and b.kind != &"record":
		back = Look.MINT
		ink = Look.NIGHT
	if tablet.flash == b.id:
		back = back.lightened(0.45)
		ink = Look.NIGHT
		r = r.grow(-5)
	_box(r.grow_individual(0, 0, 0, 0), back, 36)
	var c := r.get_center()
	match b.kind:
		&"mode":
			_icon(b.icon, c + Vector2(0, -24), 0.82, ink, back)
			_text(b.value if b.value != "" else b.label, Rect2(r.position.x + 5, r.end.y - 54, r.size.x - 10, 40), 27, ink)
		&"small":
			_icon(b.icon, Vector2(r.position.x + 44, c.y), 0.42, ink, back)
			_text(b.label, Rect2(r.position.x + 72, r.position.y, r.size.x - 84, r.size.y), 29, ink)
		&"photo", &"record":
			var big: bool = b.kind == &"record"
			_icon(b.icon, Vector2(r.position.x + (100 if big else 74), c.y), 0.95, ink, back)
			var left := 165.0 if big else 132.0
			_text(b.label, Rect2(r.position.x + left, r.position.y, r.size.x - left - 14, r.size.y), 50 if big else 40, ink, HORIZONTAL_ALIGNMENT_LEFT)
		&"step":
			_icon(b.icon, c, 0.75, ink, back)
		&"card":
			if b.value == "":
				_text(b.label, r.grow(-16), 38, ink)
			else:
				_text(b.label, Rect2(r.position.x + 16, r.position.y + 20, r.size.x - 32, 50), 29, Color(ink, 0.8))
				_text(b.value, Rect2(r.position.x + 16, r.position.y + 72, r.size.x - 32, 70), 44, ink)

func _box(r: Rect2, col: Color, corner: int) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(corner)
	s.corner_detail = 14
	s.anti_aliasing_size = 1.4
	draw_style_box(s, r)

## Text that gets smaller until it fits.
func _text(t: String, r: Rect2, big: int, col: Color, side := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	while big > 12 and _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > r.size.x:
		big -= 1
	var y := r.position.y + (r.size.y - _font.get_height(big)) * 0.5 + _font.get_ascent(big)
	draw_string(_font, Vector2(r.position.x, y), t, side, r.size.x, big, col)

## Small pictures, drawn by hand in a field of 100 x 100 dots around the middle.
func _icon(n: StringName, at: Vector2, k: float, ink: Color, back: Color) -> void:
	draw_set_transform(at, 0.0, Vector2.ONE * k)
	match n:
		&"follow": # somebody from behind, and the ball
			_dot(Vector2(-12, -18), 16, ink)
			_arc(Vector2(-12, 34), 25, PI, TAU, ink, 15)
			_dot(Vector2(32, 2), 13, ink)
			_dot(Vector2(32, 2), 5.5, back)
		&"selfie":
			_ring(Vector2.ZERO, 34, ink, 7)
			_dot(Vector2(-12, -8), 5.5, ink)
			_dot(Vector2(12, -8), 5.5, ink)
			_arc(Vector2(0, 2), 17, 0.35, PI - 0.35, ink, 6)
		&"eyes":
			_arc(Vector2(0, 26), 46, PI + 0.62, TAU - 0.62, ink, 7)
			_arc(Vector2(0, -26), 46, 0.62, PI - 0.62, ink, 7)
			_dot(Vector2.ZERO, 12, ink)
		&"tripod":
			_line(Vector2(0, 0), Vector2(-24, 38), ink, 7)
			_line(Vector2(0, 0), Vector2(24, 38), ink, 7)
			_line(Vector2(0, 0), Vector2(0, 38), ink, 7)
			_dot(Vector2(0, -14), 20, ink)
			_dot(Vector2(0, -14), 9, back)
		&"hand":
			_dot(Vector2(0, -16), 21, ink)
			_dot(Vector2(0, -16), 9.5, back)
			_line(Vector2(0, 8), Vector2(0, 36), ink, 15)
			_line(Vector2(-17, 18), Vector2(17, 18), ink, 6)
			_line(Vector2(-17, 30), Vector2(17, 30), ink, 6)
		&"orbit":
			_dot(Vector2.ZERO, 12, ink)
			_arc(Vector2.ZERO, 34, -0.5, 4.3, ink, 7)
			_wedge(Vector2(-9, -34), Vector2(1, -0.12), 17, ink)
		&"drone":
			_line(Vector2(-25, -20), Vector2(25, 20), ink, 6)
			_line(Vector2(25, -20), Vector2(-25, 20), ink, 6)
			_dot(Vector2.ZERO, 13, ink)
			for s: Vector2 in [Vector2(-27, -22), Vector2(27, -22), Vector2(-27, 22), Vector2(27, 22)]:
				_ring(s, 13, ink, 5.5)
		&"camera":
			_box(Rect2(-40, -22, 80, 54), ink, 13)
			_box(Rect2(-17, -34, 34, 20), ink, 7)
			_dot(Vector2(0, 5), 19, back)
			_dot(Vector2(0, 5), 11, ink)
		&"clock":
			_ring(Vector2(0, 5), 30, ink, 7)
			_line(Vector2(0, 5), Vector2(0, -12), ink, 6)
			_line(Vector2(0, 5), Vector2(12, 10), ink, 6)
			_line(Vector2(-9, -38), Vector2(9, -38), ink, 7)
		&"dot":
			_ring(Vector2.ZERO, 38, ink, 7)
			_dot(Vector2.ZERO, 24, ink)
		&"stop":
			_ring(Vector2.ZERO, 38, ink, 7)
			_box(Rect2(-17, -17, 34, 34), ink, 7)
		&"minus":
			_line(Vector2(-21, 0), Vector2(21, 0), ink, 11)
		&"plus":
			_line(Vector2(-21, 0), Vector2(21, 0), ink, 11)
			_line(Vector2(0, -21), Vector2(0, 21), ink, 11)
		&"cross":
			_line(Vector2(-24, -24), Vector2(24, 24), ink, 13)
			_line(Vector2(24, -24), Vector2(-24, 24), ink, 13)
		&"arrow":
			_line(Vector2(32, 0), Vector2(-28, 0), ink, 12)
			_line(Vector2(-30, 0), Vector2(-4, -26), ink, 12)
			_line(Vector2(-30, 0), Vector2(-4, 26), ink, 12)
		&"gear":
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				_line(d * 26, d * 38, ink, 15)
			_ring(Vector2.ZERO, 23, ink, 14)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _dot(at: Vector2, r: float, col: Color) -> void:
	draw_circle(at, r, col, true, -1, true)

func _ring(at: Vector2, r: float, col: Color, w: float) -> void:
	draw_circle(at, r, col, false, w, true)

func _arc(at: Vector2, r: float, a: float, b: float, col: Color, w: float) -> void:
	draw_arc(at, r, a, b, 48, col, w, true)
	_dot(at + Vector2.from_angle(a) * r, w * 0.5, col)
	_dot(at + Vector2.from_angle(b) * r, w * 0.5, col)

func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(a, b, col, w, true)
	_dot(a, w * 0.5, col)
	_dot(b, w * 0.5, col)

func _wedge(tip: Vector2, dir: Vector2, s: float, col: Color) -> void:
	var d := dir.normalized()
	draw_colored_polygon([tip + d * s, tip + d.orthogonal() * s * 0.8 - d * s * 0.3, tip - d.orthogonal() * s * 0.8 - d * s * 0.3], col)
