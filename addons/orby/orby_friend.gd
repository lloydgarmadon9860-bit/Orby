class_name OrbyFriend
extends Node3D
## ORBY of another player in an online game. ORBY itself never sends anything anywhere:
## your game sends `orby.share()` to the others, and they give it to `show_share()` here.
## So everybody sees the ball, and the red lamp when somebody records.

var _ball: Node3D
var _to := Transform3D.IDENTITY

func _ready() -> void:
	top_level = true
	_ball = preload("orby_ball.gd").new()
	add_child(_ball)
	visible = false

## data: what `orby.share()` gave on the other headset. Anything broken is ignored.
func show_share(data: Array) -> void:
	if data.size() < 4 or not (data[0] is bool and data[1] is Vector3 and data[2] is Quaternion and data[3] is bool):
		return
	var at: Vector3 = data[1]
	var turn: Quaternion = data[2]
	if not (at.is_finite() and turn.is_finite() and turn.length_squared() > 0.01):
		return
	_to = Transform3D(Basis(turn.normalized()), at)
	if not visible or global_position.distance_to(at) > 5.0:
		global_transform = _to
	visible = data[0]
	_ball.recording = data[3]

func _process(dt: float) -> void:
	if visible:
		global_transform = global_transform.interpolate_with(_to, 1.0 - exp(-12.0 * dt))
