extends Node3D
## A small room to try ORBY. On a computer: W A S D to walk, right mouse button to look around,
## F10 for the tablet, click its buttons with the left mouse button.

const Look := preload("res://addons/orby/orby_look.gd")

@onready var origin: XROrigin3D = $XROrigin3D
@onready var head: XRCamera3D = $XROrigin3D/XRCamera3D
@onready var orby: Orby = $Orby

var _turn := Vector2.ZERO
var _vr := false

func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		get_viewport().use_xr = true
		_vr = true
	_build()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_turn.x -= e.relative.x * 0.004
		_turn.y = clampf(_turn.y - e.relative.y * 0.004, -1.4, 1.4)
		head.rotation = Vector3(_turn.y, _turn.x, 0)

func _process(dt: float) -> void:
	var go := Vector2.ZERO
	if _vr:
		if not orby.uses_stick(0): # the drone borrows the left stick
			go = ($XROrigin3D/Left as XRController3D).get_vector2(&"primary") * Vector2(1, -1)
	else:
		go.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		go.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	if go.length() > 0.1:
		var way := (head.global_basis * Vector3(go.x, 0, go.y)).slide(Vector3.UP) * 2.0 * dt
		var ask := PhysicsRayQueryParameters3D.create(head.global_position, head.global_position + way + way.normalized() * 0.3, 1)
		if get_world_3d().direct_space_state.intersect_ray(ask).is_empty():
			origin.global_position += way

# ---------------------------------------------------------------- the room

func _build() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("6f9bff")
	sky.sky_horizon_color = Color("ffe3cf")
	sky.ground_horizon_color = Color("ffe3cf")
	sky.ground_bottom_color = Color("a98fd0")
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cdd4ff")
	env.ambient_light_energy = 0.52
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 2.45, 0)
	sun.light_color = Color("fff0d6")
	sun.light_energy = 0.62
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 16.0
	add_child(sun)
	var floor_col := _soft(Color("d9a97f"))
	var wall_col := _soft(Color("a79fe6"))
	_box(Vector3(0, -0.1, 0), Vector3(12, 0.2, 10), floor_col)
	_box(Vector3(0, 1.0, -5), Vector3(12, 2.0, 0.2), wall_col)
	_box(Vector3(0, 1.4, 5), Vector3(12, 2.8, 0.2), wall_col)
	_box(Vector3(-6, 1.4, 0), Vector3(0.2, 2.8, 10), wall_col)
	_box(Vector3(6, 1.4, 0), Vector3(0.2, 2.8, 10), wall_col)
	_box(Vector3(3.2, 1.4, -1.5), Vector3(0.2, 2.8, 5), _soft(Color("6fc4b0"))) # a wall in the room, to walk around
	var rug := CylinderMesh.new()
	rug.top_radius = 1.0
	rug.bottom_radius = 1.0
	rug.height = 0.02
	rug.radial_segments = 96
	for c: Array in [[2.3, "f4e3cf"], [1.9, "ff9d86"], [1.35, "ffd58a"], [0.8, "fff1dc"]]:
		Look.add(self, rug, _soft(Color(c[1])), Vector3(-0.8, 0.012 - c[0] * 0.003, -0.6), Vector3.ZERO, Vector3(c[0], 1, c[0]))
	for x: float in [-3.4, 0.4]: # round windows
		Look.add(self, Look.ring(0.62, 0.07), Look.paint(Look.CREAM, 0.5), Vector3(x, 1.45, 4.88), Vector3(PI / 2, 0, 0))
		var glass := CylinderMesh.new()
		glass.top_radius = 0.62
		glass.bottom_radius = 0.62
		glass.height = 0.01
		glass.radial_segments = 96
		Look.add(self, glass, Look.lamp(Color("9cc4ff")), Vector3(x, 1.45, 4.895), Vector3(PI / 2, 0, 0))
	for p: Vector3 in [Vector3(-4.2, 0, -3.4), Vector3(-1.4, 0, -4.1), Vector3(1.6, 0, -3.9)]:
		_tree(p, 1.0 + 0.25 * sin(p.x * 3.0))
	for i in 5: # balls you can push around are not walls for ORBY
		var b := RigidBody3D.new()
		var s := CollisionShape3D.new()
		s.shape = SphereShape3D.new()
		var r := 0.12 + 0.05 * (i % 3)
		(s.shape as SphereShape3D).radius = r
		b.add_child(s)
		Look.add(b, Look.ball(r), Look.paint([Color("ff8a7a"), Color("ffd05c"), Color("7d8bff"), Color("4fd8b0"), Color("fff4e2")][i], 0.35))
		b.position = Vector3(-3.0 + i * 0.75, r + 0.05, -2.2 + 0.5 * sin(i * 2.0))
		add_child(b)

func _soft(col: Color) -> StandardMaterial3D:
	var m := Look.paint(col, 0.9)
	m.rim_enabled = false
	return m

func _box(at: Vector3, size: Vector3, mat: Material) -> void:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	(s.shape as BoxShape3D).size = size
	b.add_child(s)
	var m := BoxMesh.new()
	m.size = size
	Look.add(b, m, mat)
	b.position = at
	add_child(b)

func _tree(at: Vector3, k: float) -> void:
	var t := Node3D.new()
	t.position = at
	t.scale = Vector3.ONE * k
	add_child(t)
	Look.add(t, Look.pill(0.2, 0.42), Look.paint(Color("f2efff"), 0.5), Vector3(0, 0.2, 0))
	Look.add(t, Look.pill(0.04, 0.9), Look.paint(Color("a8765a"), 0.8), Vector3(0, 0.75, 0))
	for p: Array in [[Vector3(0, 1.35, 0), 0.36], [Vector3(0.24, 1.12, 0.08), 0.24], [Vector3(-0.24, 1.15, -0.05), 0.26], [Vector3(0.03, 1.1, 0.24), 0.22]]:
		Look.add(t, Look.ball(p[1]), Look.paint(Color("6cc58f"), 0.8), p[0])
