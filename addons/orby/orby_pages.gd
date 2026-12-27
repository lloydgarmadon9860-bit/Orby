extends RefCounted
## Which buttons are on which page of the tablet.

const Words := preload("orby_words.gd")

static func make(orby: Orby, page: StringName) -> Array[Dictionary]:
	match page:
		&"settings": return _settings(orby)
		&"game": return _game(orby)
	return _camera(orby)

static func _b(orby: Orby, id: StringName, rect: Rect2, kind: StringName, icon: StringName, word: String, value := "", lit := false) -> Dictionary:
	return { id = id, rect = rect, kind = kind, icon = icon, label = Words.say(word, orby.lang()), value = value, lit = lit }

static func _camera(orby: Orby) -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		_b(orby, &"settings", Rect2(836, 28, 202, 104), &"small", &"gear", "settings"),
		_b(orby, &"hide", Rect2(1050, 28, 202, 104), &"small", &"cross", "hide"),
		_b(orby, &"photo", Rect2(836, 146, 268, 150), &"photo", &"camera", "photo"),
		_b(orby, &"timer", Rect2(1118, 146, 134, 150), &"mode", &"clock", "timer", "%d s" % orby.timer if orby.timer > 0 else "", orby.timer > 0),
		_b(orby, &"record", Rect2(836, 310, 416, 159), &"record", &"stop" if orby.recording else &"dot", "stop" if orby.recording else "record", "", orby.recording),
	]
	for i in Orby.MODES.size():
		var m: StringName = Orby.MODES[i]
		list.append(_b(orby, m, Rect2(28 + i * 176.6, 528, 164.6, 164), &"mode", m, m, "", orby.mode == m))
	for i in 3:
		var what: String = ["zoom", "distance", "smooth"][i]
		var x := 28 + i * 412.0
		list.append(_b(orby, StringName(what + "-"), Rect2(x, 706, 122, 146), &"step", &"minus", what))
		list.append(_b(orby, StringName(what + "+"), Rect2(x + 278, 706, 122, 146), &"step", &"plus", what))
	return list

static func _cell(i: int) -> Rect2:
	return Rect2(28 + (i % 3) * 412.7, 150 + (i / 3) * 178, 398.7, 164)

static func _settings(orby: Orby) -> Array[Dictionary]:
	var l := orby.lang()
	var yes := func(on: bool) -> String: return Words.say("on" if on else "off", l)
	var size := func(s: Vector2i) -> String: return "%d x %d" % [s.x, s.y]
	var list: Array[Dictionary] = [_b(orby, &"back", Rect2(28, 28, 250, 104), &"small", &"arrow", "back")]
	var cards: Array = [
		[&"look", "look", yes.call(orby.look_at_me), orby.look_at_me],
		[&"place", "place", Words.say("in_hand" if orby.tablet_in_hand else "in_air", l), false],
		[&"language", "language", Words.say("lang_name", l), false],
		[&"picture", "picture", size.call(orby.picture_size), false],
		[&"fps", "fps", str(orby.picture_fps), false],
		[&"video", "video", size.call(orby.video_size), false],
		[&"sound", "sound", yes.call(orby.sound_in_video), orby.sound_in_video],
		[&"voices", "voices", yes.call(orby.voices_in_video), orby.voices_in_video],
	]
	if orby.on_computer():
		cards.append([&"screen", "screen", Words.say("screen_%d" % orby.computer_shows, l), false])
	cards.append([&"reset", "reset", "", false])
	if not orby.game_buttons.is_empty():
		cards.append([&"more", "more", "", false])
	cards.append([&"power", "power", "", false])
	for i in cards.size():
		var c: Array = cards[i]
		list.append(_b(orby, c[0], _cell(i), &"card", &"", c[1], c[2], c[3]))
	return list

static func _game(orby: Orby) -> Array[Dictionary]:
	var list: Array[Dictionary] = [_b(orby, &"settings", Rect2(28, 28, 250, 104), &"small", &"arrow", "back")]
	for i in mini(orby.game_buttons.size(), 12):
		var g: Dictionary = orby.game_buttons[i]
		var b := _b(orby, g.id, _cell(i), &"card", &"", "more", "", orby.mode == g.id)
		b.label = g.label
		list.append(b)
	return list
