extends Node3D
## The camera you can see: a small floating ball with one big eye, and a lamp that is red while it records.

const Look := preload("orby_look.gd")
const R := 0.062

var recording := false
var counting := false # the self-timer is running
var back: MeshInstance3D # a tiny screen on its back, for when you hold it
var _body: Node3D
var _glass: Node3D
var _glow: Array[MeshInstance3D] = []
var _lids: Array[MeshInstance3D] = []
var _on := Look.lamp(Look.MINT)
var _halo := ShaderMaterial.new()
var _t := 0.0
var _blink := 2.0
var _beat := 0.0

func _init() -> void:
	_body = Node3D.new()
	add_child(_body)
	var cream := Look.paint(Look.CREAM, 0.28)
	var mint := Look.paint(Look.MINT, 0.4)
	var night := Look.paint(Look.NIGHT, 0.08, 0.2)
	Look.add(_body, Look.ball(R), cream)
	# the eye: a soft ring, dark glass, a brighter middle and two sparkles
	Look.add(_body, Look.ring(R * 0.62, R * 0.13), mint, Vector3(0, 0, -R * 0.76), Vector3(PI / 2, 0, 0))
	_glass = Node3D.new()
	_glass.position = Vector3(0, 0, -R * 0.66)
	_body.add_child(_glass)
	Look.add(_glass, Look.ball(R * 0.62), night, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, 0.7))
	Look.add(_glass, Look.ball(R * 0.3, 48), Look.paint(Color("5a6bff"), 0.15), Vector3(0, 0, -R * 0.335), Vector3.ZERO, Vector3(1, 1, 0.4))
	Look.add(_glass, Look.ball(R * 0.17, 40), Look.paint(Color("0b0e24"), 0.05), Vector3(0, 0, -R * 0.41), Vector3.ZERO, Vector3(1, 1, 0.4))
	var spark := Look.lamp(Color.WHITE)
	Look.add(_glass, Look.ball(R * 0.085, 24), spark, Vector3(R * 0.2, R * 0.22, -R * 0.38), Vector3.ZERO, Vector3(1, 1, 0.5))
	Look.add(_glass, Look.ball(R * 0.04, 20), spark, Vector3(-R * 0.18, -R * 0.17, -R * 0.395), Vector3.ZERO, Vector3(1, 1, 0.5))
	# eyelids, only seen when it blinks
	for s: float in [1.0, -1.0]:
		var half := Look.ball(R * 0.655)
		half.is_hemisphere = true
		half.height = R * 0.655
		var lid := Look.add(_glass, half, cream, Vector3.ZERO, Vector3(0, 0, 0 if s > 0 else PI), Vector3(1, 1, 0.76))
		lid.visible = false
		_lids.append(lid)
	# cheeks and round ears to hold on to
	for s: float in [-1.0, 1.0]:
		Look.add(_body, Look.pill(R * 0.2, R * 0.72), mint, Vector3(s * R * 1.02, 0, 0), Vector3.ZERO, Vector3(0.75, 1, 1))
		Look.add(_body, Look.ball(R * 0.13, 32), Look.paint(Color("ffb3a7"), 0.6), Vector3(s * R * 0.62, -R * 0.56, -R * 0.53), Vector3(0, -s * 0.8, 0), Vector3(1, 0.7, 0.35))
	# the light that everybody can see: a lamp on top and a belt all the way round
	Look.add(_body, Look.pill(R * 0.06, R * 0.5), Look.paint(Look.DUSK), Vector3(0, R * 1.08, 0))
	Look.add(_body, Look.ball(R * 0.24, 48), _on, Vector3(0, R * 1.38, 0))
	Look.add(_body, Look.ring(R * 0.985, R * 0.075), _on, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	_halo.shader = preload("orby_glow.gdshader")
	for g in [[Vector3(0, R * 1.38, 0), 0.15], [Vector3.ZERO, 0.3]]:
		var q := QuadMesh.new()
		q.size = Vector2.ONE * g[1]
		var m := Look.add(_body, q, _halo, g[0])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		_glow.append(m)
	back = Look.screen(Vector2(0.096, 0.054), 0.008)
	back.position = Vector3(0, 0.004, R * 1.12)
	Look.add(back, Look.slab(0.106, 0.064, 0.01, 0.012, 0.004), cream, Vector3(0, 0, -0.0056))
	_body.add_child(back)
	back.visible = false

func _process(dt: float) -> void:
	_t += dt
	_body.position.y = sin(_t * 1.7) * 0.006
	_blink -= dt
	if _blink < 0.0:
		_blink = randf_range(2.5, 5.5)
	var shut := clampf(1.0 - absf(_blink - 0.09) / 0.09, 0.0, 1.0)
	for i in 2:
		_lids[i].visible = shut > 0.02
		_lids[i].rotation.x = (1.0 if i == 0 else -1.0) * lerpf(1.45, 0.0, shut)
	_beat += dt
	var col := Look.MINT
	var strong := 0.0
	if recording:
		strong = 0.75 + 0.25 * sin(_beat * 5.0)
		col = Color("ff2a2a")
	elif counting:
		strong = 1.0 if fmod(_beat, 0.4) < 0.2 else 0.0
		col = Look.LEMON if strong > 0.5 else Look.DUSK
	_on.albedo_color = col.lightened(0.35 * (1.0 - strong)) if recording else col
	for g in _glow:
		g.visible = strong > 0.01
	_halo.set_shader_parameter("tint", col)
	_halo.set_shader_parameter("strong", strong * 0.8)

func show_back(view: Texture2D, on: bool) -> void:
	back.visible = on
	if on:
		(back.material_override as ShaderMaterial).set_shader_parameter("view", view)
		(back.material_override as ShaderMaterial).set_shader_parameter("awake", 1.0)
