@tool
extends EditorPlugin
## Only needed for video on a Quest: it puts the small Android part into your APK.
## Everything else works without this switch.

var _export: AndroidPart

func _enter_tree() -> void:
	_export = AndroidPart.new()
	add_export_plugin(_export)

func _exit_tree() -> void:
	remove_export_plugin(_export)

class AndroidPart extends EditorExportPlugin:
	func _get_name() -> String:
		return "OrbyVideo"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["orby/android/orby-video.aar"])
