extends Node3D
## The board with the live picture and the buttons. You press it with a finger (or with the mouse on a computer).
## One press per touch: after a press every finger has to leave the board before the next one counts.

const Look := preload("orby_look.gd")
const SIZE := Vector2(0.36, 0.2475)      # metres
const PX := Vector2(1280, 880)           # the same board in dots
const VIEW := Rect2(28, 28, 784, 441)    # where the live picture is
const TOUCH := 0.004                     # a finger this close to the board touches it
const LEAVE := 0.018                     # and this far away it has left

var orby: Orby
var page := &"camera"
var buttons: Array[Dictionary] = [] # {id, rect, label, value, icon, kind, lit}
var flash := &"" # the button that was just pressed
var _board: Node3D
var _face: Control
var _ui: SubViewport
var _view: MeshInstance3D
var _dots: Array[MeshInstance3D] = []
var _was: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _wait := true
var _in_air := Transform3D.IDENTITY # floating: where it is, seen from the place you stand on
var _flash_until := 0
var _click := AudioStreamPlayer3D.new()

func _init(o: Orby) -> void:
	orby = o
	top_level = true
	visible = false
	_board = Node3D.new()
	add_child(_board)
	Look.add(_board, Look.slab(SIZE.x + 0.018, SIZE.y + 0.018, 0.018, 0.026, 0.008), Look.paint(Look.CREAM, 0.35), Vector3(0, 0, -0.0095))
	for s: float in [-1.0, 1.0]: # soft grips at the sides, like the ears of the ball
		Look.add(_board, Look.pill(0.0085, 0.11), Look.paint(Look.MINT, 0.45), Vector3(s * (SIZE.x * 0.5 + 0.01), 0, -0.0095))
	_ui = SubViewport.new()
	_ui.size = PX
	_ui.disable_3d = true
	_ui.transparent_bg = true
	_ui.gui_disable_input = true
	_ui.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_ui)
	_face = preload("orby_face.gd").new()
	_face.tablet = self
	_face.size = PX
	_ui.add_child(_face)
	var q := QuadMesh.new()
	q.size = SIZE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _ui.get_texture()
	m.disable_fog = true
	var p := Look.add(_board, q, m, Vector3(0, 0, 0.0004))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view = Look.screen(VIEW.size / PX * SIZE, 0.006)
	_view.position = at(VIEW.get_center()) + Vector3(0, 0, 0.0012)
	(_view.material_override as ShaderMaterial).render_priority = 1
	_board.add_child(_view)
	for i in 2:
		var d := Look.add(self, Look.ball(0.0055, 24), Look.lamp(Look.MINT))
		d.top_level = true
		d.visible = false
		_dots.append(d)
	_click.bus = &"OrbySounds"
	_click.unit_size = 2.0
	_click.stream = preload("orby_sound.gd").beep([[880.0, 0.0, 0.05], [1320.0, 0.02, 0.06]], 0.22)
	add_child(_click)

## A place on the board (in dots) in metres.
func at(p: Vector2) -> Vector3:
	return Vector3((p.x / PX.x - 0.5) * SIZE.x, (0.5 - p.y / PX.y) * SIZE.y, 0)

func open() -> void:
	page = &"camera"
	visible = true
	hold_off()
	put_in_air()
	place()
	redraw()

func close() -> void:
	visible = false
	for d in _dots:
		d.visible = false

## Nothing can be pressed until every finger is away from the board.
func hold_off() -> void:
	_wait = true
	_was = [Vector3.INF, Vector3.INF]

func go_page(to: StringName) -> void:
	page = to
	hold_off()
	redraw()

func redraw() -> void:
	if not visible:
		return
	buttons = preload("orby_pages.gd").make(orby, page)
	_face.queue_redraw()
	_ui.render_target_update_mode = SubViewport.UPDATE_ONCE

# ---------------------------------------------------------------- where it is

func in_hand() -> bool:
	return orby.tablet_in_hand and orby.rig.has_hand(orby.tablet_side())

func put_in_air() -> void:
	var h: Transform3D = orby.rig.head.global_transform
	var k: float = orby.rig.size()
	var f := Vector3.UP.cross(h.basis.x).normalized()
	var p := h.origin + (f * 0.44 + Vector3.DOWN * 0.13) * k
	_in_air = orby.rig.space().affine_inverse() * Transform3D(Basis.looking_at(p - h.origin, Vector3.UP), p)

func place() -> void:
	var k: float = orby.rig.size()
	var h: Transform3D = orby.rig.head.global_transform.orthonormalized()
	if in_hand():
		var i := orby.tablet_side()
		var side := 1.0 if i == 0 else -1.0
		var c: Transform3D = orby.rig.hands[i].global_transform.orthonormalized()
		global_transform = (c * Transform3D(Basis(Vector3.RIGHT, -0.85), Vector3(side * 0.18, 0.08, -0.005) * k)).scaled_local(Vector3.ONE * k)
	elif orby.rig.hands[0] == null and orby.rig.hands[1] == null: # on a computer it stays in the window
		global_transform = (h * Transform3D(Basis(), Vector3(0, -0.02, -0.4) * k)).scaled_local(Vector3.ONE * k)
	else:
		var t: Transform3D = orby.rig.space() * _in_air
		if t.origin.distance_to(h.origin) > 1.0 * k: # you walked away from it
			put_in_air()
			t = orby.rig.space() * _in_air
		global_transform = t.orthonormalized().scaled_local(Vector3.ONE * k)
	if _flash_until > 0 and Time.get_ticks_msec() > _flash_until:
		_flash_until = 0
		flash = &""
		redraw()

## Do you look at the board? If not, the live picture can rest.
func seen_from(head: Transform3D) -> bool:
	var to := global_position - head.origin
	return visible and to.length() < 1.6 * orby.rig.size() and (-head.basis.z).dot(to.normalized()) > 0.35 and global_basis.z.dot(to) < 0.0

func show_view(tex: Texture2D, awake: bool) -> void:
	var m := _view.material_override as ShaderMaterial
	m.set_shader_parameter("view", tex)
	m.set_shader_parameter("awake", 1.0 if awake else 0.0)
	_view.visible = page == &"camera"

# ---------------------------------------------------------------- fingers

## tips: the end of the left and the right finger in the world, or null when that hand cannot press.
func touch(tips: Array) -> void:
	if not visible:
		return
	var busy := false
	for i in 2:
		if tips[i] == null:
			_was[i] = Vector3.INF
			_dots[i].visible = false
			continue
		var l := to_local(tips[i])
		var over := absf(l.x) < SIZE.x * 0.5 + 0.02 and absf(l.y) < SIZE.y * 0.5 + 0.02 and l.z > -0.15
		busy = busy or (over and l.z < LEAVE)
		_dots[i].visible = over and l.z < 0.12
		_dots[i].global_transform = Transform3D(Basis.from_scale(Vector3.ONE * orby.rig.size()), to_global(Vector3(l.x, l.y, maxf(l.z, 0.002))))
		if over and l.z <= TOUCH and _was[i].z > TOUCH and _was[i] != Vector3.INF and not _wait:
			var p := _was[i].lerp(l, (_was[i].z - TOUCH) / (_was[i].z - l.z)) # where it came through the front
			_wait = true
			busy = true
			_hit(p, i)
		_was[i] = l
	if not busy:
		_wait = false

## With the mouse. Gives back true when a button was there.
func click(from: Vector3, dir: Vector3) -> bool:
	if not visible:
		return false
	var a := to_local(from)
	var d := global_basis.inverse() * dir
	return d.z < -0.001 and a.z > 0.0 and _hit(a - d * (a.z / d.z), -1)

func _hit(p: Vector3, hand: int) -> bool:
	var dot := Vector2((p.x / SIZE.x + 0.5) * PX.x, (0.5 - p.y / SIZE.y) * PX.y)
	for b in buttons:
		if (b.rect as Rect2).grow(5).has_point(dot):
			flash = b.id
			_flash_until = Time.get_ticks_msec() + 130
			_click.global_position = to_global(p)
			_click.play()
			if hand >= 0:
				orby.rig.buzz(hand, 0.5, 0.03)
			orby.press(b.id)
			redraw()
			return true
	return false
