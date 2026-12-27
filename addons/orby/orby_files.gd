extends RefCounted
## Where photos and videos go. A file name is only "ORBY" and the time, never anybody's name.

static func folders(own: String, movies: bool) -> PackedStringArray:
	if own != "":
		return [own]
	var what := OS.SYSTEM_DIR_MOVIES if movies else OS.SYSTEM_DIR_PICTURES
	var list := PackedStringArray()
	if OS.has_feature("android"): # there Godot may only write into Documents, and into the game's own folder
		list.append(OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("ORBY"))
		list.append(OS.get_system_dir(what, false).path_join("ORBY"))
	elif OS.get_system_dir(what) != "":
		list.append(OS.get_system_dir(what).path_join("ORBY"))
	list.append("user://ORBY")
	return list

static func name_now() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "ORBY_%04d-%02d-%02d_%02d-%02d-%02d" % [t.year, t.month, t.day, t.hour, t.minute, t.second]

## A free file name in the first folder that can be used, or "" when nothing works.
static func free_path(own: String, movies: bool, ending: String, not_there := PackedStringArray()) -> String:
	var n := name_now()
	for d in folders(own, movies):
		if d in not_there:
			continue
		if not DirAccess.dir_exists_absolute(d) and DirAccess.make_dir_recursive_absolute(d) != OK:
			continue
		var path := d.path_join(n + ending)
		var i := 2
		while FileAccess.file_exists(path):
			path = d.path_join("%s_%d%s" % [n, i, ending])
			i += 1
		return path
	return ""

## Saves a picture. Gives back where it is, or "".
static func save_photo(img: Image, own: String) -> String:
	if own == "" and Engine.has_singleton("OrbyVideo"): # the Android part can reach the folder Pictures
		var there: String = Engine.get_singleton("OrbyVideo").savePhoto(name_now(), img.save_jpg_to_buffer(0.92))
		if there != "":
			return there
	var bad := PackedStringArray()
	for _n in 4:
		var path := free_path(own, false, ".jpg", bad)
		if path == "":
			return ""
		if img.save_jpg(path, 0.92) == OK and FileAccess.file_exists(path):
			return ProjectSettings.globalize_path(path)
		bad.append(path.get_base_dir())
	return ""
