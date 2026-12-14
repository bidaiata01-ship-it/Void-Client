extends Node

const SETTINGS_PATH = "user://launcher_settings.json"

var allocated_ram: int = 4
var selected_version: String = "Latest Release"
var current_page: String = "Home"


func _ready():
	load_settings()


func load_settings():
	if not FileAccess.file_exists(SETTINGS_PATH):
		return

	var file = FileAccess.open(SETTINGS_PATH, FileAccess.READ)

	if file == null:
		return

	var data = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(data) != TYPE_DICTIONARY:
		return

	allocated_ram = clampi(int(data.get("ram", 4)), 2, 16)
	selected_version = str(data.get("version", "Latest Release"))
	current_page = str(data.get("page", "Home"))


func save_settings():
	var data = {
		"ram": allocated_ram,
		"version": selected_version,
		"page": current_page
	}

	var file = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)

	if file == null:
		push_error("Could not save settings")
		return

	file.store_string(JSON.stringify(data, "\t"))
	file.close()

	print("Settings saved successfully!")
