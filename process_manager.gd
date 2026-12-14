
extends Control

# ==================================================
# VOID CLIENT
# GODOT 4.6.3
# WINDOWS LAUNCHER
# ==================================================


# ==================================================
# SCRIPTS
# ==================================================

const SettingsScript = preload(
    "res://Scripts/settings.gd"
)

const VersionManagerScript = preload(
    "res://Scripts/version_manager.gd"
)

const DownloadManagerScript = preload(
    "res://Scripts/download_manager.gd"
)

const LauncherUIScript = preload(
    "res://Scripts/launcher_ui.gd"
)

const LibraryManagerScript = preload(
    "res://Scripts/library_manager.gd"
)

const AssetsManagerScript = preload(
    "res://Scripts/assets_manager.gd"
)

const JavaManagerScript = preload(
    "res://Scripts/java_manager.gd"
)

const NativeLibrariesManagerScript = preload(
    "res://Scripts/native_libraries_manager.gd"
)

const GameArgumentsScript = preload(
    "res://Scripts/game_arguments.gd"
)

const ProcessManagerScript = preload(
    "res://Scripts/process_manager.gd"
)


# ==================================================
# SYSTEMS
# ==================================================

var settings
var version_manager
var download_manager
var launcher_ui

var library_manager
var assets_manager
var java_manager
var native_libraries_manager

var game_arguments_manager
var process_manager


# ==================================================
# STATE
# ==================================================

var pending_asset_version: String = ""

var resource_download_running: bool = false


# ==================================================
# READY
# ==================================================

func _ready() -> void:

	get_window().size = Vector2i(1100, 650)

	print("================================")
	print("VOID CLIENT")
	print("Godot 4.6.3")
	print("Initializing systems...")
	print("================================")

	initialize_systems()

	connect_systems()

	launcher_ui.show_page("Home")

	java_manager.detect_java.call_deferred()

	print("[VOID] All systems initialized.")


# ==================================================
# INITIALIZE SYSTEMS
# ==================================================

func initialize_systems() -> void:

	settings = SettingsScript.new()
	add_child(settings)

	version_manager = VersionManagerScript.new()
	add_child(version_manager)

	download_manager = DownloadManagerScript.new()
	add_child(download_manager)

	library_manager = LibraryManagerScript.new()
	add_child(library_manager)

	assets_manager = AssetsManagerScript.new()
	add_child(assets_manager)

	java_manager = JavaManagerScript.new()
	add_child(java_manager)

	native_libraries_manager = NativeLibrariesManagerScript.new()
	add_child(native_libraries_manager)

	game_arguments_manager = GameArgumentsScript.new()

	process_manager = ProcessManagerScript.new()
	add_child(process_manager)

	launcher_ui = LauncherUIScript.new()
	add_child(launcher_ui)

	version_manager.setup(download_manager)

	launcher_ui.setup(
		settings,
		version_manager,
		download_manager
	)


# ==================================================
# CONNECT SYSTEMS
# ==================================================

func connect_systems() -> void:

	# LIBRARIES

	library_manager.status_changed.connect(
		_on_library_status
	)

	library_manager.progress_changed.connect(
		_on_library_progress
	)

	library_manager.libraries_completed.connect(
		_on_libraries_completed
	)

	library_manager.libraries_failed.connect(
		_on_libraries_failed
	)

	# ASSETS

	assets_manager.status_changed.connect(
		_on_assets_status
	)

	assets_manager.progress_changed.connect(
		_on_assets_progress
	)

	assets_manager.assets_completed.connect(
		_on_assets_completed
	)

	assets_manager.assets_failed.connect(
		_on_assets_failed
	)

	# JAVA

	java_manager.java_detected.connect(
		_on_java_detected
	)

	java_manager.java_status_changed.connect(
		_on_java_status
	)

	java_manager.java_failed.connect(
		_on_java_failed
	)

	# NATIVE LIBRARIES

	native_libraries_manager.status_changed.connect(
		_on_native_status
	)

	native_libraries_manager.progress_changed.connect(
		_on_native_progress
	)

	native_libraries_manager.natives_completed.connect(
		_on_natives_completed
	)

	native_libraries_manager.natives_failed.connect(
		_on_natives_failed
	)

	# PROCESS MANAGER

	process_manager.game_started.connect(
		_on_game_started
	)

	process_manager.game_finished.connect(
		_on_game_finished
	)

	process_manager.game_failed.connect(
		_on_game_failed
	)

	process_manager.process_status_changed.connect(
		_on_process_status
	)


# ==================================================
# GET SAVED METADATA
# ==================================================

func get_saved_metadata(version_id: String) -> Dictionary:

	if version_id.is_empty():
		return {}

	var metadata_path = (
		"user://minecraft/versions/" +
		version_id + "/" +
		version_id + ".json"
	)

	if not FileAccess.file_exists(metadata_path):
		return {}

	var file = FileAccess.open(
		metadata_path,
		FileAccess.READ
	)

	if file == null:
		return {}

	var data = JSON.parse_string(
		file.get_as_text()
	)

	file.close()

	if typeof(data) != TYPE_DICTIONARY:
		return {}

	return data


# ==================================================
# LIBRARY DOWNLOAD
# ==================================================

func start_library_download(version_id: String) -> void:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("Version metadata not found.")
		return

	if library_manager.downloading:
		push_warning("Library download already running.")
		return

	library_manager.start_download(metadata)


# ==================================================
# ASSET DOWNLOAD
# ==================================================

func start_asset_download(version_id: String) -> void:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("Version metadata not found.")
		return

	if assets_manager.downloading:
		push_warning("Asset download already running.")
		return

	assets_manager.start_download(metadata)


# ==================================================
# NATIVE DOWNLOAD
# ==================================================

func start_native_download(version_id: String) -> void:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("Version metadata not found.")
		return

	if native_libraries_manager.downloading:
		push_warning("Native download already running.")
		return

	native_libraries_manager.start_download(metadata)


# ==================================================
# COMPLETE RESOURCE DOWNLOAD
# ==================================================

func start_resource_download(version_id: String) -> void:

	if resource_download_running:
		push_warning("Resource preparation already running.")
		return

	if process_manager.is_game_running():
		push_warning("Minecraft is currently running.")
		return

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("Version metadata not found.")
		return

	if library_manager.downloading:
		push_warning("Libraries are already downloading.")
		return

	if native_libraries_manager.downloading:
		push_warning("Native libraries are already downloading.")
		return

	if assets_manager.downloading:
		push_warning("Assets are already downloading.")
		return

	resource_download_running = true
	pending_asset_version = version_id

	library_manager.libraries_completed.connect(
		_on_start_natives_after_libraries,
		CONNECT_ONE_SHOT
	)

	library_manager.libraries_failed.connect(
		_on_resource_library_failed,
		CONNECT_ONE_SHOT
	)

	print("[VOID] Starting resource preparation...")

	library_manager.start_download(metadata)


# ==================================================
# START NATIVES AFTER LIBRARIES
# ==================================================

func _on_start_natives_after_libraries() -> void:

	if pending_asset_version.is_empty():
		_finish_resource_download()
		return

	print("[VOID] Starting native libraries...")

	start_native_download(pending_asset_version)


# ==================================================
# START ASSETS AFTER NATIVES
# ==================================================

func _on_natives_completed(_path: String) -> void:

	print("[NATIVES] Completed successfully.")

	if pending_asset_version.is_empty():
		return

	print("[VOID] Starting assets...")

	start_asset_download(
		pending_asset_version
	)


# ==================================================
# FINISH RESOURCE PREPARATION
# ==================================================

func _finish_resource_download() -> void:

	resource_download_running = false
	pending_asset_version = ""

	print("================================")
	print("[VOID] RESOURCE PREPARATION COMPLETE")
	print("================================")


# ==================================================
# RESOURCE ERRORS
# ==================================================

func _on_resource_library_failed(message: String) -> void:

	resource_download_running = false
	pending_asset_version = ""

	push_warning(
		"[VOID] Library preparation failed: " + message
	)


func _on_resource_native_failed(message: String) -> void:

	resource_download_running = false
	pending_asset_version = ""

	push_warning(
		"[VOID] Native preparation failed: " + message
	)


func _on_resource_asset_failed(message: String) -> void:

	resource_download_running = false
	pending_asset_version = ""

	push_warning(
		"[VOID] Asset preparation failed: " + message
	)


# ==================================================
# LIBRARY SIGNALS
# ==================================================

func _on_library_status(message: String) -> void:

	print("[LIBRARIES] ", message)


func _on_library_progress(progress: float) -> void:

	print(
		"[LIBRARIES] ",
		snappedf(progress, 0.1),
        "%"
	)


func _on_libraries_completed() -> void:

	print("[LIBRARIES] Completed successfully.")


func _on_libraries_failed(message: String) -> void:

	push_warning("[LIBRARIES] " + message)

	_on_resource_library_failed(message)


# ==================================================
# ASSET SIGNALS
# ==================================================

func _on_assets_status(message: String) -> void:

	print("[ASSETS] ", message)


func _on_assets_progress(progress: float) -> void:

	print(
		"[ASSETS] ",
		snappedf(progress, 0.1),
        "%"
	)


func _on_assets_completed(asset_index: String) -> void:

	print("[ASSETS] Completed: ", asset_index)

	if resource_download_running:
		_finish_resource_download()


func _on_assets_failed(message: String) -> void:

	push_warning("[ASSETS] " + message)

	_on_resource_asset_failed(message)


# ==================================================
# JAVA SIGNALS
# ==================================================

func _on_java_detected(
	path: String,
	version: int
) -> void:

	print("[JAVA] Java detected!")
	print("[JAVA] Path: ", path)
	print("[JAVA] Version: ", version)


func _on_java_status(message: String) -> void:

	print("[JAVA] ", message)


func _on_java_failed(message: String) -> void:

	push_warning("[JAVA] " + message)


# ==================================================
# JAVA COMPATIBILITY
# ==================================================

func check_java_for_version(version_id: String) -> bool:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("Version metadata not found.")
		return false

	if not java_manager.is_java_ready:
		java_manager.detect_java()
		return false

	return java_manager.check_compatibility(metadata)


# ==================================================
# NATIVE SIGNALS
# ==================================================

func _on_native_status(message: String) -> void:

	print("[NATIVES] ", message)


func _on_native_progress(progress: float) -> void:

	print(
		"[NATIVES] ",
		snappedf(progress, 0.1),
        "%"
	)


func _on_natives_failed(message: String) -> void:

	push_warning("[NATIVES] " + message)

	_on_resource_native_failed(message)


# ==================================================
# GAME ARGUMENTS
# ==================================================

func build_game_arguments(
	version_id: String,
	session: Dictionary,
	config: Dictionary
) -> Dictionary:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		return {
			"success": false,
			"error": "Version metadata not found."
		}

	return game_arguments_manager.build_arguments(
		metadata,
		session,
		config
	)


# ==================================================
# PROCESS MANAGER
# ==================================================

func launch_java_process(
	java_executable: String,
	arguments: PackedStringArray,
	working_directory: String
) -> bool:

	if process_manager.is_game_running():
		push_warning("Minecraft is already running.")
		return false

	if not DirAccess.dir_exists_absolute(
		working_directory
	):
		push_warning("Game directory does not exist.")
		return false

	return process_manager.start_game(
		java_executable,
		arguments,
		working_directory
	)


func check_game_process() -> void:

	process_manager.check_process()


func _on_game_started(pid: int) -> void:

	print("[PROCESS] Minecraft started.")
	print("[PROCESS] PID: ", pid)


func _on_game_finished(exit_code: int) -> void:

	print("[PROCESS] Minecraft finished.")
	print("[PROCESS] Exit code: ", exit_code)


func _on_game_failed(message: String) -> void:

	push_warning("[PROCESS] " + message)


func _on_process_status(message: String) -> void:

	print("[PROCESS] ", message)


# ==================================================
# TEST RESOURCE DOWNLOAD
# ==================================================

func test_resource_download() -> void:

	var version_id = settings.selected_version

	if version_id == "Latest Release":
		version_id = version_manager.latest_release

	if version_id.is_empty():
		push_warning("Select a version first.")
		return

	start_resource_download(version_id)


# ==================================================
# TEST JAVA
# ==================================================

func test_java() -> void:

	java_manager.detect_java()


# ==================================================
# EXIT
# ==================================================

func _notification(what: int) -> void:

	if what == NOTIFICATION_WM_CLOSE_REQUEST:

		if is_instance_valid(library_manager):
			library_manager.cancel_download()

		if is_instance_valid(assets_manager):
			assets_manager.cancel_download()

		if is_instance_valid(native_libraries_manager):
			native_libraries_manager.cancel_download()

		if is_instance_valid(download_manager):
			download_manager.cancel_download()

		get_tree().quit()
