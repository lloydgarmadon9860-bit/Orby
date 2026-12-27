extends RefCounted
## Collects the game's sound for a video, and leaves out the voices of other players.
## How: it listens to everything together and to the voices alone, and takes the voices away again.

const OWN := &"OrbySounds" # ORBY's own clicks and beeps are not in the video either

var safe := true # false: voices cannot be taken away safely, so there is no sound at all
var _all: AudioEffectCapture
var _parts: Array = [] # [[capture, bus name], ...]

## Which buses carry voices? The ones you named, or every bus with "voice" in its name.
static func voice_buses(orby: Orby) -> Array[StringName]:
	var list: Array[StringName] = []
	for i in AudioServer.bus_count:
		var n := AudioServer.get_bus_name(i)
		var low := n.to_lower()
		if n in orby.voice_buses or (orby.voice_buses.is_empty() and ("voice" in low or "chat" in low)):
			list.append(StringName(n))
	return list

## Loudspeakers that play something live (that is what voice chat uses) outside the voice buses.
static func loose_voices(orby: Orby) -> bool:
	var known := voice_buses(orby)
	for type: String in ["AudioStreamPlayer", "AudioStreamPlayer3D", "AudioStreamPlayer2D"]:
		for p: Node in orby.get_tree().root.find_children("*", type, true, false):
			if (p.get("stream") is AudioStreamGenerator or p.get("stream") is AudioStreamMicrophone) and p.get("playing") \
					and not (p.get("bus") in known) and not _silent(p.get("bus")) and not p.is_in_group(&"orby_not_voice"):
				return true
	return false

static func _silent(bus: StringName) -> bool:
	var i := AudioServer.get_bus_index(bus)
	return i >= 0 and (AudioServer.is_bus_mute(i) or AudioServer.get_bus_volume_db(i) < -60.0)

func start(orby: Orby, with_voices: bool) -> void:
	AudioServer.lock() # all listeners must start in the same moment
	_all = _listen(0, 0)
	var out: Array[StringName] = [OWN]
	if not with_voices:
		out.append_array(voice_buses(orby))
		safe = not loose_voices(orby)
	for n in out:
		var i := AudioServer.get_bus_index(n)
		if i < 0:
			continue
		var next := AudioServer.get_bus_index(AudioServer.get_bus_send(i)) # -1: straight to Master
		if next > 0 and next < i:
			safe = false # it goes through another bus first: it cannot be taken away cleanly
		_parts.append([_listen(i, AudioServer.get_bus_effect_count(i)), n])
	AudioServer.unlock()

func _listen(bus: int, place: int) -> AudioEffectCapture:
	var e := AudioEffectCapture.new()
	e.buffer_length = 1.0
	AudioServer.add_bus_effect(bus, e, place)
	return e

## [everything, [[voices, loudness], ...]] or [] when there is nothing new.
func take() -> Array:
	var n := _all.get_frames_available()
	for p: Array in _parts:
		n = mini(n, (p[0] as AudioEffectCapture).get_frames_available())
	if n <= 0:
		return []
	var minus: Array = []
	for p: Array in _parts:
		var i := AudioServer.get_bus_index(p[1])
		var loud := 0.0 if i < 0 or AudioServer.is_bus_mute(i) else db_to_linear(AudioServer.get_bus_volume_db(i))
		minus.append([(p[0] as AudioEffectCapture).get_buffer(n), loud])
	var mix := _all.get_buffer(n)
	if not safe:
		mix.fill(Vector2.ZERO)
	return [mix, minus if safe else []]

func stop() -> void:
	_drop(&"Master", _all)
	for p: Array in _parts:
		_drop(p[1], p[0])
	_parts.clear()

func _drop(bus_name: StringName, e: AudioEffectCapture) -> void:
	var b := 0 if e == _all else AudioServer.get_bus_index(bus_name)
	if b < 0:
		return
	for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
		if AudioServer.get_bus_effect(b, i) == e:
			AudioServer.remove_bus_effect(b, i)

# ---------------------------------------------------------------- small sounds, made by numbers

static func own_bus() -> void:
	if AudioServer.get_bus_index(OWN) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, OWN)

## A soft beep. tones: [[pitch, start, length], ...]
static func beep(tones: Array, loud := 0.35) -> AudioStreamWAV:
	var end := 0.0
	for t: Array in tones:
		end = maxf(end, t[1] + t[2])
	var n := int(end * 22050.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var at := i / 22050.0
		var v := 0.0
		for t: Array in tones:
			var l: float = at - t[1]
			if l >= 0.0 and l < t[2]:
				v += sin(TAU * t[0] * l) * minf(l * 400.0, 1.0) * pow(1.0 - l / t[2], 2.0)
		data.encode_s16(i * 2, int(clampf(v * loud, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	return w
