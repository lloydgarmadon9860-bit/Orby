extends RefCounted
## Where the camera is and where it looks. Every mode only says where it would like to be.
## This file makes the way there smooth, keeps the camera out of walls and never lets it jump.

const R := 0.12      # for walls the camera is a ball this big
const FAST := 11.0   # metres per second: the most it ever moves on its own
const SWINGS: Array[float] = [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, PI]
const TURN := 8.0     # and this fast it turns (radians per second)
const STANDS: Array[StringName] = [&"tripod", &"drone"] # modes with a place of their own
const FAR := 20.0    # a drone does not fly further away than this

var orby: Orby
var pos := Vector3.ZERO
var rot := Quaternion.IDENTITY
var fov := 52.0
var dark := 0.0        # 1 = the picture is black (only for a moment, when there is a wall in the way)
var held := -1         # the hand that holds the ball right now
var in_head := false   # the camera is where your eyes are
var me := Vector3.ZERO # your head, without the wobble

var _k := 1.0
var _eye := Vector3.ZERO
var _head := Vector3.INF
var _speed := 0.0
var _yaw := 0.0
var _swing := 0.0
var _swing_to := 0.0
var _swing_wait := 0.0
var _reach := 1.0
var _far := 2.2
var _angle := 0.0
var _round := 1.0
var _round_speed := 0.4
var _spot := Transform3D.IDENTITY # tripod and drone
var _vel := Vector3.ZERO
var _in_rig := Vector3.INF
var _steady := Quaternion.IDENTITY
var _hold := Transform3D.IDENTITY
var _fresh := true
var _off_pos := Vector3.ZERO
var _off_rot := Quaternion.IDENTITY
var _blend := 1.0
var _blend_for := 1.0
var _cut := -1.0
var _cut_done := false
var _lost := 0.0
var _body: CharacterBody3D # never seen, never touched: only used to feel walls
var _small: CharacterBody3D # a tiny one, to feel if there is a free line between you and a place
var _ball := SphereShape3D.new()
var _pea := SphereShape3D.new()
var _skip: Array[RID] = []

func _init(o: Orby) -> void:
	orby = o
	_body = _feeler(_ball)
	_small = _feeler(_pea)

func _feeler(shape: SphereShape3D) -> CharacterBody3D:
	var b := CharacterBody3D.new()
	b.top_level = true
	b.collision_layer = 0
	var s := CollisionShape3D.new()
	s.shape = shape
	b.add_child(s)
	orby.add_child(b)
	return b

## Start fresh next to the player (when ORBY is switched on).
func start() -> void:
	var h := orby.rig.head.global_transform.orthonormalized()
	me = h.origin
	_eye = me
	_head = me
	_yaw = _face(h)
	_swing = 0.0
	_swing_to = 0.0
	_swing_wait = 0.0
	_far = orby.distance
	held = -1
	pos = me
	rot = h.basis.get_rotation_quaternion()
	forget()
	var front := Basis(Vector3.UP, _yaw) * Vector3(0, 0, -1.6 * orby.rig.size())
	fov = _want_fov()
	new_mode()
	_spot = Transform3D(Basis(Vector3.UP, _yaw + PI), _sweep(me, front).pos) # a tripod starts in front of you
	_cut = 0.12

func new_mode(was := &"") -> void:
	if not (was in STANDS and orby.mode in STANDS):
		_spot = Transform3D(Basis(rot), pos)
	_vel = Vector3.ZERO
	if orby.mode == &"orbit" and pos.distance_to(me) > 0.3: # start from where it is
		_angle = atan2(pos.x - me.x, pos.z - me.z)
	_fresh = true
	_in_rig = Vector3.INF
	_reach = me.distance_to(pos)
	forget()

## Forget which things are not walls (they may have changed).
func forget() -> void:
	_skip = orby.rig.bodies.duplicate()

## Put the camera somewhere (it stays there: tripod).
func put(at: Transform3D) -> void:
	_spot = at.orthonormalized()
	_fresh = true

func grab(hand: int) -> void:
	held = hand
	_hold = (orby.rig.hands[hand] as Node3D).global_transform.orthonormalized().affine_inverse() * Transform3D(Basis(rot), pos)
	_in_rig = Vector3.INF
	_fresh = true

func let_go() -> void:
	held = -1
	_spot = Transform3D(Basis(rot), pos)
	_fresh = true

func fly(dt: float) -> void:
	dt = clampf(dt, 0.0001, 0.1)
	_k = orby.rig.size()
	if not is_equal_approx(_ball.radius, R * _k):
		_ball.radius = R * _k
		_pea.radius = 0.03 * _k
	_body.collision_mask = orby.walls
	_small.collision_mask = orby.walls
	_feel_head(dt)
	var w := _want(dt)
	if _fresh:
		_fresh = false
		_off_pos = pos - (w.pos as Vector3)
		_off_rot = (rot * _aim(w).inverse()).normalized()
		_blend = 0.0
		_blend_for = clampf(0.6 + 0.15 * _off_pos.length() / _k, 0.6, 1.3)
		if held < 0 and _off_pos.length() > 0.05 and not sees(pos, w.pos):
			cut()
	_blend = minf(_blend + dt / _blend_for, 1.0)
	var f := 1.0 - _blend * _blend * _blend * (_blend * (_blend * 6.0 - 15.0) + 10.0)
	var way: Vector3 = (w.pos as Vector3) + _off_pos * f - pos
	way = way.limit_length((FAST * _k + _speed) * dt)
	pos = _slide(pos, way) if w.walls else pos + way
	var turn := (Quaternion.IDENTITY.slerp(_off_rot, f) * _aim(w)).normalized()
	rot = rot.slerp(turn, minf(1.0, TURN * dt / maxf(rot.angle_to(turn), 0.0001))).normalized()
	fov = lerpf(fov, _want_fov(), 1.0 - exp(-dt / 0.18))
	_watch(w, dt)

## Make the picture black for a moment and go straight there.
func cut() -> void:
	if _cut < 0.0:
		_cut = 0.0
		_cut_done = false

## Is there no wall between these two points?
func sees(from: Vector3, to: Vector3) -> bool:
	var ask := PhysicsRayQueryParameters3D.create(from, to, orby.walls, _skip)
	var space := orby.get_world_3d().direct_space_state
	for _n in 8:
		if from.distance_squared_to(to) < 0.0001:
			return true
		var hit := space.intersect_ray(ask)
		if hit.is_empty():
			return true
		if _is_wall(hit.collider):
			return false
		_skip.append(hit.rid)
		ask.exclude = _skip
	return true

# ---------------------------------------------------------------- your head

func _feel_head(dt: float) -> void:
	var h := orby.rig.head.global_transform.orthonormalized()
	var step := h.origin - _head
	if step.length() > 1.5 * _k: # you were moved to another place: the camera comes along
		if held >= 0 or orby.mode != &"tripod":
			_spot.origin += step
			pos += step
			_fresh = true
			_cut = 0.12
			_cut_done = false
		me += step
		_eye += step
		step = Vector3.ZERO
	_head = h.origin
	_speed = lerpf(_speed, step.length() / dt, 0.3)
	var s := orby.smooth
	me = me.lerp(_head, _ease(dt, lerpf(0.03, 0.2, s)))
	_eye = _eye.lerp(_head, _ease(dt, 0.05))
	if me.distance_to(_head) > 0.02: # do not cut corners through walls
		me = _sweep(_head, me - _head, true).pos
	# look around freely: the camera only comes round when you really turn
	var turn := wrapf(_face(h) - _yaw, -PI, PI)
	var free := lerpf(0.05, 0.4, s)
	if absf(turn) > free:
		_yaw = wrapf(_yaw + (turn - signf(turn) * free) * _ease(dt, lerpf(0.12, 0.8, s)), -PI, PI)
	_far = lerpf(_far, orby.distance, _ease(dt, 0.25))

## The direction your face points, as an angle. Works when you look at the floor, too.
func _face(h: Transform3D) -> float:
	var f := Vector3.UP.cross(h.basis.x)
	return atan2(-f.x, -f.z)

func _ease(dt: float, slow: float) -> float:
	return 1.0 - exp(-dt / maxf(slow, 0.001))

# ---------------------------------------------------------------- what each mode wants

## {pos, rot, look: look at `at` instead of using rot, at, walls: do not go through walls, near_you}
func _want(dt: float) -> Dictionary:
	var h := orby.rig.head.global_transform.orthonormalized()
	if held >= 0 and orby.rig.has_hand(held):
		return _carried((orby.rig.hands[held] as Node3D).global_transform.orthonormalized() * _hold, dt, true)
	var ahead := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	match orby.mode:
		&"follow":
			var p := _around(dt, _yaw, _far, 0.12 + _far * 0.14)
			return _looking(p, _eye + (ahead * minf(0.5, _reach * 0.2) + Vector3.DOWN * 0.1) * _k)
		&"selfie":
			return _looking(_around(dt, _yaw + PI, 0.35 + _far * 0.4, 0.05), _eye + Vector3.DOWN * 0.04 * _k)
		&"orbit":
			_go_round(dt)
			return _looking(_around(dt, _angle, _far, _far * 0.22, false), _eye + Vector3.DOWN * 0.1 * _k)
		&"eyes":
			return _carried(h, dt, false)
		&"hand":
			var i := 1 - orby.tablet_side()
			var c := h * Transform3D(Basis(), Vector3(0.25, -0.12, -0.45) * _k)
			if orby.rig.has_hand(i):
				c = (orby.rig.hands[i] as Node3D).global_transform.orthonormalized() * Transform3D(Basis(), Vector3(0, 0.07, -0.08) * _k)
			return _carried(c, dt, true)
		&"drone":
			_steer(h, dt)
			return _standing()
		&"tripod":
			return _standing()
	var t: Variant = orby.ask_mode(dt) # a mode made by the game
	if t is Transform3D:
		var p := (t as Transform3D).orthonormalized()
		return { pos = p.origin, rot = p.basis.get_rotation_quaternion(), look = false, walls = true, near_you = false }
	return _standing()

func _looking(p: Vector3, at: Vector3) -> Dictionary:
	return { pos = p, look = true, at = at, walls = true, near_you = true }

func _standing() -> Dictionary:
	return { pos = _spot.origin, rot = _spot.basis.get_rotation_quaternion(), look = orby.look_at_me, at = _eye + Vector3.DOWN * 0.1 * _k, walls = true, near_you = false }

## In the hand or on your head: move along with it, but without the shaking.
func _carried(c: Transform3D, dt: float, walls: bool) -> Dictionary:
	var space := orby.rig.space()
	var l := space.affine_inverse() * c.origin
	_in_rig = l if _in_rig == Vector3.INF else _in_rig.lerp(l, _ease(dt, lerpf(0.01, 0.12, orby.smooth)))
	var p := space * _in_rig
	if walls:
		p = _sweep(_head, p - _head, true).pos
	_steady = level(c.basis) if _fresh else steady(_steady, level(c.basis), dt)
	return { pos = p, rot = _steady, look = false, walls = walls, near_you = false }

## Small shakes are slowed down a lot, big turns are followed quickly.
func steady(from: Quaternion, to: Quaternion, dt: float) -> Quaternion:
	var a := from.angle_to(to)
	var slow := lerpf(0.4, 0.05, smoothstep(0.03, 0.45, a)) * (0.1 + 1.4 * orby.smooth)
	return from.slerp(to, _ease(dt, slow)).normalized()

## Keep the horizon straight when the camera is only a little crooked.
func level(b: Basis) -> Quaternion:
	var fwd := -b.z
	if absf(fwd.y) > 0.95:
		return b.get_rotation_quaternion()
	var flat := Basis.looking_at(fwd, Vector3.UP)
	var roll := flat.x.signed_angle_to(b.x, b.z)
	var keep := roll - clampf(roll, -0.2, 0.2)
	return (Basis(b.z, keep) * flat).get_rotation_quaternion()

## A free place around your head. It goes closer when there is a wall, and to the side when there is no room at all.
func _around(dt: float, yaw: float, far: float, up: float, dodge := true) -> Vector3:
	far *= _k
	up *= _k
	_swing_wait -= dt
	if dodge and _swing_wait < 0.0:
		_swing_wait = 0.2
		var best := -10.0
		var now := _swing_to
		for s in SWINGS: # the place where it belongs is best, and it does not swap places for nothing
			var good := minf(_room(yaw, s, far, up), 0.8) - absf(s) * 0.08 + (0.1 if s == now else 0.0)
			if good > best:
				best = good
				_swing_to = s
			if good >= 0.8:
				break
	var squeezed := _reach < far * 0.5
	_swing = lerp_angle(_swing, _swing_to, _ease(dt, 0.18 if squeezed else 0.35))
	var off := Basis(Vector3.UP, yaw + _swing) * Vector3(0, up, far)
	var free: float = off.length() * _sweep(me, off, true).free
	if free < far * 0.6: # look for a better place at once
		_swing_wait = minf(_swing_wait, 0.03)
	_reach = minf(lerpf(_reach, free, _ease(dt, 0.35)), free)
	return me + off.normalized() * _reach

## Circle around you. When there is no room ahead it turns back.
func _go_round(dt: float) -> void:
	_swing_to = 0.0
	_swing_wait -= dt
	if _swing_wait < 0.0:
		_swing_wait = 0.2
		var ahead := _room(_angle + _round * 0.5, 0.0, _far * _k, _far * 0.22 * _k)
		if ahead < 0.55 and _room(_angle - _round * 0.5, 0.0, _far * _k, _far * 0.22 * _k) > ahead + 0.05:
			_round = -_round
	var hurry := clampf(1.0 - _reach / (_far * _k * 0.5), 0.0, 1.0) # away from walls it goes faster
	_round_speed = lerpf(_round_speed, _round * (0.4 + 1.6 * hurry), _ease(dt, 0.4))
	_angle = wrapf(_angle + dt * _round_speed, -PI, PI)

func _room(yaw: float, swing: float, far: float, up: float) -> float:
	return _sweep(me, Basis(Vector3.UP, yaw + swing) * Vector3(0, up, far), true).free

func _steer(h: Transform3D, dt: float) -> void:
	var st := orby.drone_stick()
	var b := Basis(Vector3.UP, _face(h))
	var v := b * Vector3(st.x, st.y, st.z) * 3.0 * _k
	_vel = _vel.lerp(v, _ease(dt, lerpf(0.08, 0.5, orby.smooth)))
	if v == Vector3.ZERO and _vel.length() < 0.03:
		_vel = Vector3.ZERO
	var to := _spot.origin + _vel * dt
	if to.distance_to(_head) > FAR * _k:
		to = _head + (to - _head).limit_length(FAR * _k)
	if _blend >= 1.0 or _vel.length() > 0.01:
		_spot.origin = _slide(_spot.origin, to - _spot.origin)
	if not orby.look_at_me:
		_spot.basis = Basis(steady(_spot.basis.get_rotation_quaternion(), level(h.basis), dt))

func _want_fov() -> float:
	var wide := deg_to_rad(78.0 if orby.mode == &"eyes" and held < 0 else 52.0)
	return rad_to_deg(2.0 * atan(tan(wide * 0.5) / orby.zoom))

func _aim(w: Dictionary) -> Quaternion:
	if not w.look:
		return w.rot
	var at: Vector3 = w.at
	var here := at - pos
	var there: Vector3 = at - (w.pos as Vector3)
	if there.length() < 0.01:
		there = Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	# very close to you the direction would spin wildly, so look the way it will be in the end
	var d := there.normalized().lerp(here.normalized(), smoothstep(0.3, 0.9, here.length() / _k))
	if d.length() < 0.05:
		d = there
	d = d.normalized()
	if absf(d.y) > 0.98:
		d = (d + Basis(Vector3.UP, _yaw) * Vector3.FORWARD * 0.2).normalized()
	return Basis.looking_at(d, Vector3.UP).get_rotation_quaternion()

# ---------------------------------------------------------------- walls

func _is_wall(who: Object) -> bool:
	return not (who is RigidBody3D or who is CharacterBody3D or who is PhysicalBone3D or (who is Node and (who as Node).is_in_group(&"orby_ignore")))

## Push the ball along a line. {free: how much of the way was free (0..1), pos, normal, left}
func _sweep(from: Vector3, way: Vector3, small := false) -> Dictionary:
	var ask := PhysicsTestMotionParameters3D.new()
	ask.from = Transform3D(Basis(), from)
	ask.motion = way
	ask.margin = 0.004
	ask.exclude_bodies = _skip
	var res := PhysicsTestMotionResult3D.new()
	for _n in 8:
		if not PhysicsServer3D.body_test_motion((_small if small else _body).get_rid(), ask, res):
			return { free = 1.0, pos = from + way, normal = Vector3.ZERO, left = Vector3.ZERO }
		if _is_wall(res.get_collider()):
			break
		_skip.append(res.get_collider_rid())
		ask.exclude_bodies = _skip
	return { free = res.get_collision_safe_fraction(), pos = from + res.get_travel(), normal = res.get_collision_normal(), left = res.get_remainder() }

## Fly along a line and slide along walls. Gives back where you end up.
func _slide(from: Vector3, way: Vector3) -> Vector3:
	for _n in 4:
		if way.length_squared() < 1e-9:
			break
		var s := _sweep(from, way)
		from = s.pos
		if s.normal == Vector3.ZERO:
			break
		way = (s.left as Vector3).slide(s.normal)
	return from

## Notice when you cannot be seen any more, and run the short black moment.
func _watch(w: Dictionary, dt: float) -> void:
	in_head = pos.distance_to(_head) < 0.24 * _k
	_lost = 0.0 if not w.near_you or sees(pos, _head) else _lost + dt
	if _lost > 0.7:
		_lost = 0.0
		cut()
	dark = 0.0
	if _cut < 0.0:
		return
	_cut += dt
	dark = clampf(_cut / 0.1, 0.0, 1.0)
	if _cut >= 0.12 and not _cut_done:
		_cut_done = true
		pos = _sweep(w.pos, (_head - (w.pos as Vector3)).limit_length(0.02)).pos if w.walls else w.pos
		_blend = 1.0
		_off_pos = Vector3.ZERO
		_off_rot = Quaternion.IDENTITY
		rot = _aim(w)
	if _cut > 0.16:
		dark = clampf(1.0 - (_cut - 0.16) / 0.25, 0.0, 1.0)
		if dark <= 0.0:
			_cut = -1.0
			_cut_done = false
