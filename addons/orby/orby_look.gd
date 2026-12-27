extends RefCounted
## Colours, materials and round shapes that ORBY is made of.

const CREAM := Color("fff4e2")
const MINT := Color("4fd8b0")
const CORAL := Color("ff5d5d")
const LEMON := Color("ffd05c")
const NIGHT := Color("1b2042")
const DUSK := Color("2d3566")
const SKY := Color("dfe6ff")

static func paint(col: Color, rough := 0.35, shine := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = shine
	m.rim_enabled = true
	m.rim = 0.1
	m.rim_tint = 0.6
	return m

## A colour that shines by itself.
static func lamp(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

static func add(to: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, turn := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	m.rotation = turn
	m.scale = size
	to.add_child(m)
	return m

static func ball(r: float, fine := 64) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = fine
	s.rings = fine / 2
	return s

static func ring(r: float, thick: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - thick
	t.outer_radius = r + thick
	t.rings = 72
	t.ring_segments = 24
	return t

static func pill(r: float, tall: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = tall
	c.radial_segments = 40
	c.rings = 12
	return c

## A flat box with really round corners and soft edges (for the tablet).
static func slab(wide: float, tall: float, deep: float, corner: float, edge: float) -> ArrayMesh:
	var loops: Array = [] # each loop: [how far in, z, normal out, normal z]
	const N := 8
	for i in N + 1:
		var a := PI * 0.5 * i / N
		loops.append([edge * (1.0 - sin(a)), deep * 0.5 - edge * (1.0 - cos(a)), sin(a), cos(a)])
	for i in N + 1:
		var a := PI * 0.5 * (N - i) / N
		loops.append([edge * (1.0 - sin(a)), -deep * 0.5 + edge * (1.0 - cos(a)), sin(a), -cos(a)])
	var dirs: Array[Vector2] = []
	var mids: Array[Vector2] = []
	const C := 12
	for q in 4:
		var mid := Vector2([1, -1, -1, 1][q] * (wide * 0.5 - corner), [1, 1, -1, -1][q] * (tall * 0.5 - corner))
		for i in C + 1:
			dirs.append(Vector2.from_angle(PI * 0.5 * (q + float(i) / C)))
			mids.append(mid)
	var n := dirs.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l: Array in loops:
		for i in n:
			var p: Vector2 = mids[i] + dirs[i] * (corner - float(l[0]))
			st.set_normal(Vector3(dirs[i].x * l[2], dirs[i].y * l[2], l[3]))
			st.add_vertex(Vector3(p.x, p.y, l[1]))
	for l in loops.size() - 1:
		for i in n:
			var a := l * n + i
			var b := l * n + (i + 1) % n
			for v: int in [a, b, a + n, b, b + n, a + n]:
				st.add_index(v)
	for side in 2: # front and back
		var first := loops.size() * n + side * (n + 1)
		var l: Array = loops[0 if side == 0 else loops.size() - 1]
		var z := 1.0 if side == 0 else -1.0
		st.set_normal(Vector3(0, 0, z))
		st.add_vertex(Vector3(0, 0, l[1]))
		for i in n:
			var p: Vector2 = mids[i] + dirs[i] * (corner - float(l[0]))
			st.set_normal(Vector3(0, 0, z))
			st.add_vertex(Vector3(p.x, p.y, l[1]))
		for i in n:
			var a := first + 1 + i
			var b := first + 1 + (i + 1) % n
			for v: int in ([first, b, a] if side == 0 else [first, a, b]):
				st.add_index(v)
	return st.commit()

## Shows ORBY's picture on a flat piece, with round corners.
static func screen(size: Vector2, corner: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = preload("orby_screen.gdshader")
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("corner", corner)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
