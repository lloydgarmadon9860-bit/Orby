extends RefCounted
## Finds you in the game: the headset, both hands and the bodies that belong to you.

var origin: Node3D
var head: Camera3D
var hands: Array[Node3D] = [null, null] # left, right
var bodies: Array[RID] = []             # your own bodies: the camera flies through them
var _set_by_hand := false

func ok() -> bool:
	return is_instance_valid(head) and head.is_inside_tree()

## Look for the player. Paths set in the inspector win, everything else is found by itself.
func find(orby: Orby) -> bool:
	var root := orby.get_tree().root
	origin = orby.get_node_or_null(orby.origin_path) as Node3D
	head = orby.get_node_or_null(orby.head_path) as Camera3D
	_set_by_hand = head != null
	if origin == null:
		for n: XROrigin3D in root.find_children("*", "XROrigin3D", true, false):
			if origin == null or n.current:
				origin = n
	if head == null and origin:
		for n: Camera3D in origin.find_children("*", "XRCamera3D", true, false):
			head = n
			break
	if head == null: # a game without VR, or testing on a computer
		head = orby.get_viewport().get_camera_3d()
	hands[0] = orby.get_node_or_null(orby.left_hand_path) as Node3D
	hands[1] = orby.get_node_or_null(orby.right_hand_path) as Node3D
	if origin:
		for n: XRController3D in origin.find_children("*", "XRController3D", true, false):
			for i in 2:
				if hands[i] == null and n.tracker == [&"left_hand", &"right_hand"][i]:
					hands[i] = n
	if ok():
		find_bodies()
	return ok()

## In a game without VR the camera may change (a new level, a cutscene).
func keep_up(orby: Orby) -> void:
	if origin == null and not _set_by_hand:
		var c := orby.get_viewport().get_camera_3d()
		if c and c != head:
			head = c
			find_bodies()

func find_bodies() -> void:
	bodies.clear()
	var top: Node = null
	var n: Node = head
	while n:
		if n is CollisionObject3D:
			top = n
		n = n.get_parent()
	if top == null:
		top = origin if origin else head
	if top is CollisionObject3D:
		bodies.append((top as CollisionObject3D).get_rid())
	for c: CollisionObject3D in top.find_children("*", "CollisionObject3D", true, false):
		bodies.append(c.get_rid())

## How big you are. Giants need a camera that stays further away.
func size() -> float:
	return (origin as XROrigin3D).world_scale if origin is XROrigin3D else 1.0

func space() -> Transform3D:
	return origin.global_transform if is_instance_valid(origin) else Transform3D.IDENTITY

func has_hand(i: int) -> bool:
	var h := hands[i]
	if not is_instance_valid(h) or not h.is_inside_tree():
		return false
	return (h as XRController3D).get_is_active() if h is XRController3D else true

func _pad(i: int) -> XRController3D:
	return hands[i] as XRController3D if has_hand(i) else null

func grip(i: int) -> float:
	var c := _pad(i)
	return c.get_float(&"grip") if c else 0.0

func stick(i: int) -> Vector2:
	var c := _pad(i)
	return c.get_vector2(&"primary") if c else Vector2.ZERO

func button(i: int, what: StringName) -> bool:
	var c := _pad(i)
	return c != null and c.is_button_pressed(what)

func buzz(i: int, strength: float, seconds: float) -> void:
	var c := _pad(i)
	if c:
		c.trigger_haptic_pulse(&"haptic", 0.0, strength, seconds, 0.0)
