class_name OrbyRecorder
extends RefCounted
## What a video recorder must be able to do. Make your own by extending this and
## giving it to `orby.recorder`. ORBY has two: orby_rec_avi.gd and orby_rec_android.gd.

var path := ""    # the finished video, or "" when nothing was saved
var problem := "" # why it did not work, in plain words
var full := false # it cannot go on (the file is too big, the headset was taken off): ORBY stops the recording

## Can it work on this device?
func ready_here() -> bool:
	return false

## sound: 0 = no sound, otherwise how many sound samples per second you will get.
func start(_folder: String, _size: Vector2i, _fps: int, _sound: int) -> bool:
	return false

## A new picture is ready in `view`. at: seconds since the start.
func picture(_view: SubViewport, _at: float) -> void:
	pass

## Game sound. minus: sounds that must not be in the video, as [[samples, loudness], ...].
func sound(_mix: PackedVector2Array, _minus: Array) -> void:
	pass

## Finish the file. This may take a moment, so the game goes on meanwhile.
func stop() -> void:
	pass

## True until the file is finished. After that `path` and `problem` are right.
func still_saving() -> bool:
	return false
