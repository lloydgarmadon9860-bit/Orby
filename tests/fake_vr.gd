extends RefCounted
## A pretend headset for tests: ORBY gets everything the same way as from a real one (through XRServer).

var head := XRPositionalTracker.new()
var hands: Array[XRControllerTracker] = [XRControllerTracker.new(), XRControllerTracker.new()]
var at: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY] # head, left, right

func _init() -> void:
	head.type = XRServer.TRACKER_HEAD
	head.name = &"head"
	XRServer.add_tracker(head)
	for i in 2:
		hands[i].name = [&"left_hand", &"right_hand"][i]
		hands[i].hand = [XRPositionalTracker.TRACKER_HAND_LEFT, XRPositionalTracker.TRACKER_HAND_RIGHT][i]
		XRServer.add_tracker(hands[i])
	pose_head(Vector3(0, 1.6, 0))
	rest_hands()

func done() -> void:
	XRServer.remove_tracker(head)
	for h in hands:
		XRServer.remove_tracker(h)

func _move(t: XRPositionalTracker, x: Transform3D) -> void:
	t.set_pose(&"default", x, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)

## yaw and pitch in radians
func pose_head(p: Vector3, yaw := 0.0, pitch := 0.0, roll := 0.0) -> void:
	at[0] = Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), p)
	_move(head, at[0])

func pose_hand(i: int, x: Transform3D) -> void:
	at[i + 1] = x
	_move(hands[i], x)

func rest_hands() -> void:
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		pose_hand(i, at[0] * Transform3D(Basis(Vector3.UP, -s * 0.25) * Basis(Vector3.RIGHT, -0.3), Vector3(s * 0.24, -0.48, -0.28)))

func drop_hand(i: int) -> void:
	hands[i].invalidate_pose(&"default")

func grip(i: int, v: float) -> void:
	hands[i].set_input(&"grip", v)

func stick(i: int, v: Vector2) -> void:
	hands[i].set_input(&"primary", v)

func button(i: int, what: StringName, on: bool) -> void:
	hands[i].set_input(what, on)
