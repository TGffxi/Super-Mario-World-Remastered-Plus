extends Node

const valid_hashes := [
	"0838e531fe22c077528febe14cb3ff7c492f1f5fa8de354192bdff7137c27f5b", ## USA 1.0
	"5e3d55b019dd012e8db1498dda06b63ad1a304787625402b511e6d525946beaf", ## USA w/ header
	"d70c9c7716ad12c674fc7dd744736aa48d4d7b4237f58066be620fda26024872", ## Apparently USA?????
	
	"c6808e082ab343be554d07f2b3eb157c3c5134b364a2ffb3806a67f17e0992d0", ## JPN 1.0
	"a6549142be41d0c9efceaaddd7010341cbac8438f612f4eda410590128a03ea5", ## JPN w/ header
	
	
	"b5be1dba3012b6811a5660fbf2981cb23cdd1e48f845a42df00f0f55b19f0392", ## EU 1.0
	"5cc54b1e5c8d3c7701a5e20514145c3b36f15f26fe0a4fe6d2e43677e4b4eda9", ## EU 1.1
	]

const ROM_PATH := "user://baserom.sfc"
const ROM_TEMP_PATH := "user://baserom-import.tmp"
const MAX_ROM_BYTES := 2 * 1024 * 1024

var can_check := true
var picker_open := false
var pick_button: Button

func _ready() -> void:
	if verify_rom():
		proceed()
	else:
		$Text/Path.text = get_rom_path_display()
		$ColorRect.hide()
		if supports_android_picker():
			$Text/Path.hide()
			$Text.text = "\nSelect your original Super Mario World SNES ROM.\nPress A or tap the button."
			pick_button = Button.new()
			pick_button.text = "Select ROM"
			$Text.add_child(pick_button)
			pick_button.set_anchors_preset(Control.PRESET_CENTER)
			pick_button.offset_left = -69
			pick_button.offset_right = 69
			pick_button.offset_top = -15
			pick_button.offset_bottom = 15
			pick_button.pressed.connect(run_check)

func run_check() -> void:
	if !can_check || picker_open:
		return
	if verify_rom():
		success()
	elif supports_android_picker():
		open_android_picker()
	else:
		fail()

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("ui_accept"):
		run_check()

func verify_rom() -> bool:
	for path in [ROM_PATH, "res://baserom.sfc", get_android_rom_path()]:
		if path != "" && FileAccess.file_exists(path) && valid_hashes.has(FileAccess.get_sha256(path)):
			return true
	return false

func supports_android_picker() -> bool:
	return OS.get_name() == "Android" && DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)

func open_android_picker() -> void:
	picker_open = true
	$Text/Error.hide()
	var result := DisplayServer.file_dialog_show(
		"Select Super Mario World ROM", "", "", false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(), on_rom_selected
	)
	if result != OK:
		picker_open = false
		show_import_error("Could not open Android's file picker.")

func on_rom_selected(selected: bool, paths: PackedStringArray, _filter: int) -> void:
	picker_open = false
	if !can_check || !selected || paths.is_empty():
		return
	var error_message := import_rom(paths[0])
	if error_message.is_empty():
		success()
	else:
		show_import_error(error_message)

func import_rom(source: String) -> String:
	# Godot 4.6+ FileAccess can read the Android picker content URI.
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null:
		return "Could not read the selected file."
	var size := file.get_length()
	if size <= 0 || size > MAX_ROM_BYTES:
		return "Select an extracted Super Mario World SNES ROM."
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size:
		return "Could not read the entire ROM."
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK || hash.update(bytes) != OK:
		return "Could not check the ROM."
	if !valid_hashes.has(hash.finish().hex_encode()):
		return "ROM not recognized. Select an original Super Mario World SNES ROM."

	var target := FileAccess.open(ROM_TEMP_PATH, FileAccess.WRITE)
	if target == null:
		return "Could not write to the app's storage."
	target.store_buffer(bytes)
	target.flush()
	var write_result := target.get_error()
	target.close()
	if write_result != OK || !valid_hashes.has(FileAccess.get_sha256(ROM_TEMP_PATH)):
		DirAccess.remove_absolute(ROM_TEMP_PATH)
		return "Could not save the complete ROM."
	if DirAccess.rename_absolute(ROM_TEMP_PATH, ROM_PATH) != OK:
		DirAccess.remove_absolute(ROM_TEMP_PATH)
		return "Could not save the ROM in the app's storage."
	return ""

func show_import_error(message: String) -> void:
	$Text/Error.text = message
	fail()

func get_rom_path() -> String:
	var paths = [
		"user://baserom.sfc",
		"res://baserom.sfc",
		get_android_rom_path()
	]
	for path in paths:
		if path != "" && FileAccess.file_exists(path):
			return path
	return ""

func get_android_rom_path() -> String:
	var documents_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if documents_dir == "":
		return ""
	if !documents_dir.ends_with("/"):
		documents_dir += "/"
	return documents_dir + "baserom.sfc"

func get_rom_path_display() -> String:
	if OS.get_name() == "Android":
		return get_android_rom_path()
	else:
		return ProjectSettings.globalize_path("user://")

func proceed() -> void:
	TransitionManager.transition_to_menu("res://Instances/UI/Menus/disclaimer.tscn", self)

func success() -> void:
	can_check = false
	$Success.show()
	$Text.hide()
	SoundManager.play_ui_sound(SoundManager.correct)
	await get_tree().create_timer(1, false).timeout
	proceed()

func fail() -> void:
	$Success.hide()
	$Text.show()
	$Text/Error.show()
	SoundManager.play_ui_sound(SoundManager.wrong)
