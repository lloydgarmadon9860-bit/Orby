class_name OrbyBody
extends Node3D
## A simple friendly body for games that have none, so there is somebody to film.
## Head and tummy are only for the camera. The hands you see yourself, too.

const Look := preload("orby_look.gd")

var orby: Orby
var _head := Node3D.new()
var _tummy := Node3D.new()
var _hands: Array[Node3D] = [Node3D.new(), Node3D.new()]
var _yaw := 0.0

func _ready() -> void:
	top_level = true
	var skin := Look.paint(Color("7d8bff"), 0.5)
	var light := Look.paint(Color("e9ecff"), 0.6)
	var dark := Look.paint(Color("171a35"), 0.1)
	for n: Node3D in [_head, _tummy, _hands[0], _hands[1]]:
		add_child(n)
	Look.add(_head, Look.ball(0.135), skin, Vector3(0, 0.01, 0.05), Vector3.ZERO, Vector3(1, 0.95, 0.98))
	Look.add(_head, Look.ball(0.1), light, Vector3(0, -0.035, -0.012), Vector3.ZERO, Vector3(1.02, 0.72, 0.8))
	for s: float in [-1.0, 1.0]:
		Look.add(_head, Look.ball(0.024, 40), dark, Vector3(s * 0.05, 0.02, -0.077), Vector3.ZERO, Vector3(1, 1.25, 0.6))
		Look.add(_head, Look.ball(0.0075, 24), Look.lamp(Color.WHITE), Vector3(s * 0.05 + 0.007, 0.032, -0.09))
		Look.add(_head, Look.pill(0.034, 0.13), skin, Vector3(s * 0.085, 0.15, 0.06), Vector3(0, 0, -s * 0.35))
		Look.add(_head, Look.ball(0.03, 32), Look.paint(Color("ffb3a7"), 0.6), Vector3(s * 0.085, -0.03, -0.062), Vector3(0, -s * 0.7, 0), Vector3(1, 0.65, 0.3))
	Look.add(_head, Look.ball(0.014, 32), dark, Vector3(0, -0.018, -0.092), Vector3.ZERO, Vector3(1.25, 0.8, 0.6))
	Look.add(_tummy, Look.ball(0.2), skin, Vector3(0, -0.47, 0.05), Vector3.ZERO, Vector3(0.86, 1.5, 0.82))
	Look.add(_tummy, Look.ball(0.15), light, Vector3(0, -0.5, -0.012), Vector3.ZERO, Vector3(0.86, 1.4, 0.76))
	for s: float in [-1.0, 1.0]:
		Look.add(_tummy, Look.ball(0.075, 48), light, Vector3(s * 0.095, -0.745, 0.0), Vector3.ZERO, Vector3(0.9, 0.65, 1.35))
	for i in 2: # mittens
		var thumb := 1.0 if i == 0 else -1.0
		Look.add(_hands[i], Look.ball(0.045, 56), skin, Vector3.ZERO, Vector3.ZERO, Vector3(0.68, 0.95, 1.05))
		Look.add(_hands[i], Look.ball(0.04, 56), skin, Vector3(0, 0, -0.058), Vector3.ZERO, Vector3(0.52, 0.95, 1.3))
		Look.add(_hands[i], Look.pill(0.0145, 0.062), skin, Vector3(thumb * 0.012, 0.036, -0.03), Vector3(-0.95, 0, thumb * -0.35))
		Look.add(_hands[i], Look.ball(0.036, 48), light, Vector3(0, 0, 0.036), Vector3.ZERO, Vector3(0.8, 1.05, 0.5))

func _process(dt: float) -> void:
	if orby == null or not orby.rig.ok():
		return
	var k := orby.rig.size()
	var h: Transform3D = orby.rig.head.global_transform.orthonormalized()
	var f := Vector3.UP.cross(h.basis.x)
	_yaw = lerp_angle(_yaw, atan2(-f.x, -f.z), 1.0 - exp(-6.0 * dt))
	_head.global_transform = h.scaled_local(Vector3.ONE * k)
	_tummy.global_transform = Transform3D(Basis(Vector3.UP, _yaw).scaled(Vector3.ONE * k), h.origin)
	for i in 2:
		_hands[i].visible = orby.rig.has_hand(i)
		if _hands[i].visible:
			_hands[i].global_transform = orby.rig.hands[i].global_transform.orthonormalized().scaled_local(Vector3.ONE * k)

## The parts you must not see from inside.
func inside() -> Array[Node3D]:
	return [_head, _tummy]
