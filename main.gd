
extends Control

# ==================================================
# VOID CLIENT - MAIN CONTROLLER
# Godot 4.6.3 / Windows
# ==================================================

const SettingsScript = preload("res://Scripts/settings.gd")
const VersionManagerScript = preload("res://Scripts/version_manager.gd")
const DownloadManagerScript = preload("res://Scripts/download_manager.gd")
const LauncherUIScript = preload("res://Scripts/launcher_ui.gd")
const LibraryManagerScript = preload("res://Scripts/library_manager.gd")
const AssetsManagerScript = preload("res://Scripts/assets_manager.gd")
const JavaManagerScript = preload("res://Scripts/java_manager.gd")
const NativeLibrariesManagerScript = preload("res://Scripts/native_libraries_manager.gd")
const GameArgumentsScript = preload("res://Scripts/game_arguments.gd")
const AuthenticationManagerScript = preload("res://Scripts/authentication_manager.gd")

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
var authentication_manager

# ==================================================
# STATE
# ==================================================

var pending_version: String = ""
var resource_download_running := false
var game_pid: int = -1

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
# INITIALIZE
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

	authentication_manager = AuthenticationManagerScript.new()
	add_child(authentication_manager)

	launcher_ui = LauncherUIScript.new()
	add_child(launcher_ui)

	version_manager.setup(download_manager)

	launcher_ui.setup(
		settings,
		version_manager,
		download_manager
	)

# ==================================================
# CONNECT SIGNALS
# ==================================================

func connect_systems() -> void:

	# VERSION MANAGER
	version_manager.versions_loaded.connect(
		_on_versions_loaded
	)

	version_manager.versions_failed.connect(
		_on_versions_failed
	)

	# DOWNLOAD MANAGER
	download_manager.download_status_changed.connect(
		_on_download_status
	)

	download_manager.download_progress_changed.connect(
		_on_download_progress
	)

	download_manager.download_completed.connect(
		_on_download_completed
	)

	download_manager.download_failed.connect(
		_on_download_failed
	)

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

# ==================================================
# VERSION MANAGER
# ==================================================

func refresh_versions() -> void:
	version_manager.fetch_versions()


func get_selected_version() -> String:
	var version_id = settings.selected_version

	if version_id == "Latest Release":
		return version_manager.latest_release

	if version_id == "Latest Snapshot":
		return version_manager.latest_snapshot

	return version_id


func _on_versions_loaded() -> void:
	print("[VERSIONS] Manifest loaded.")
	print("[VERSIONS] Latest release: ", version_manager.latest_release)
	print("[VERSIONS] Latest snapshot: ", version_manager.latest_snapshot)


func _on_versions_failed(message: String) -> void:
	push_warning("[VERSIONS] " + message)

# ==================================================
# METADATA
# ==================================================

func get_saved_metadata(version_id: String) -> Dictionary:
	if version_id.is_empty():
		return {}

	var path = (
		"user://minecraft/versions/" +
		version_id + "/" +
		version_id + ".json"
	)

	if not FileAccess.file_exists(path):
		return {}

	var file = FileAccess.open(path, FileAccess.READ)

	if file == null:
		return {}

	var parsed = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(parsed) != TYPE_DICTIONARY:
		return {}

	return parsed


# ==================================================
# VERSION DOWNLOAD
# ==================================================

func download_selected_version() -> void:
	var version_id = get_selected_version()

	if version_id.is_empty():
		push_warning("No Minecraft version selected.")
		return

	var version_data = version_manager.get_version_data(version_id)

	if version_data.is_empty():
		push_warning("Version information not found.")
		return

	download_manager.download_version(version_data)


func _on_download_status(message: String) -> void:
	print("[DOWNLOAD] ", message)


func _on_download_progress(progress: float) -> void:
	print("[DOWNLOAD] ", snappedf(progress, 0.1), "%")


func _on_download_completed(version_id: String) -> void:
	print("[DOWNLOAD] Minecraft ", version_id, " downloaded.")


func _on_download_failed(message: String) -> void:
	push_warning("[DOWNLOAD] " + message)

# ==================================================
# RESOURCE PREPARATION
# Libraries -> Natives -> Assets
# ==================================================

func start_resource_download(version_id: String) -> void:
	if resource_download_running:
		push_warning("Resource preparation already running.")
		return

	if version_id.is_empty():
		push_warning("Invalid Minecraft version.")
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

	if assets_manager.downloading or assets_manager.request_in_progress:
		push_warning("Assets are already downloading.")
		return

	resource_download_running = true
	pending_version = version_id

	print("[VOID] Starting resource preparation...")

	library_manager.start_download(metadata)


func start_selected_resources() -> void:
	start_resource_download(get_selected_version())


func _on_libraries_completed() -> void:
	print("[LIBRARIES] Completed.")

	if not resource_download_running:
		return

	print("[VOID] Starting native libraries...")

	start_native_download(pending_version)


func start_native_download(version_id: String) -> void:
	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		_resource_failed("Native libraries: metadata not found.")
		return

	if native_libraries_manager.downloading:
		_resource_failed("Native libraries are already downloading.")
		return

	native_libraries_manager.start_download(metadata)


func _on_natives_completed(path: String) -> void:
	print("[NATIVES] Completed: ", path)

	if not resource_download_running:
		return

	print("[VOID] Starting assets...")

	start_asset_download(pending_version)


func start_asset_download(version_id: String) -> void:
	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		_resource_failed("Assets: metadata not found.")
		return

	if assets_manager.downloading:
		_resource_failed("Assets are already downloading.")
		return

	assets_manager.start_download(metadata)


func _on_assets_completed(asset_index: String) -> void:
	print("[ASSETS] Completed: ", asset_index)

	if resource_download_running:
		_finish_resource_download()


func _finish_resource_download() -> void:
	resource_download_running = false

	print("================================")
	print("[VOID] RESOURCE PREPARATION COMPLETE")
	print("================================")

	pending_version = ""


func _resource_failed(message: String) -> void:
	resource_download_running = false
	pending_version = ""

	push_warning("[VOID] " + message)


# ==================================================
# LIBRARY SIGNALS
# ==================================================

func _on_library_status(message: String) -> void:
	print("[LIBRARIES] ", message)


func _on_library_progress(progress: float) -> void:
	print("[LIBRARIES] ", snappedf(progress, 0.1), "%")


func _on_libraries_failed(message: String) -> void:
	push_warning("[LIBRARIES] " + message)

	if resource_download_running:
		_resource_failed(message)


# ==================================================
# ASSET SIGNALS
# ==================================================

func _on_assets_status(message: String) -> void:
	print("[ASSETS] ", message)


func _on_assets_progress(progress: float) -> void:
	print("[ASSETS] ", snappedf(progress, 0.1), "%")


func _on_assets_failed(message: String) -> void:
	push_warning("[ASSETS] " + message)

	if resource_download_running:
		_resource_failed(message)


# ==================================================
# NATIVE SIGNALS
# ==================================================

func _on_native_status(message: String) -> void:
	print("[NATIVES] ", message)


func _on_native_progress(progress: float) -> void:
	print("[NATIVES] ", snappedf(progress, 0.1), "%")


func _on_natives_failed(message: String) -> void:
	push_warning("[NATIVES] " + message)

	if resource_download_running:
		_resource_failed(message)


# ==================================================
# JAVA
# ==================================================

func _on_java_detected(path: String, version: int) -> void:
	print("[JAVA] Detected.")
	print("[JAVA] Path: ", path)
	print("[JAVA] Version: ", version)


func _on_java_status(message: String) -> void:
	print("[JAVA] ", message)


func _on_java_failed(message: String) -> void:
	push_warning("[JAVA] " + message)


func test_java() -> void:
	java_manager.detect_java()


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
# CLASSPATH
# ==================================================

func build_classpath(metadata: Dictionary) -> String:
	var paths := PackedStringArray()

	var libraries = metadata.get("libraries", [])

	if typeof(libraries) != TYPE_ARRAY:
		return ""

	for library in libraries:
		if typeof(library) != TYPE_DICTIONARY:
			continue

		if not library_manager.is_library_allowed(library):
			continue

		var downloads = library.get("downloads", {})
		var artifact = downloads.get("artifact", {})

		if typeof(artifact) != TYPE_DICTIONARY:
			continue

		var relative_path = str(artifact.get("path", ""))

		if relative_path.is_empty():
			continue

		var absolute_path = (
			"user://minecraft/libraries/" + relative_path
		)

		if FileAccess.file_exists(absolute_path):
			paths.append(
				ProjectSettings.globalize_path(absolute_path)
			)

	var version_id = str(metadata.get("id", ""))

	var client_path = (
		"user://minecraft/versions/" +
		version_id + "/" +
		version_id + ".jar"
	)

	if FileAccess.file_exists(client_path):
		paths.append(
			ProjectSettings.globalize_path(client_path)
		)

	return ";".join(paths)


# ==================================================
# GAME LAUNCH
# ==================================================

func launch_game(session: Dictionary) -> bool:
	var version_id = get_selected_version()

	if version_id.is_empty():
		push_warning("Select a Minecraft version first.")
		return false

	if resource_download_running:
		push_warning("Wait for resource preparation to finish.")
		return false

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("Minecraft metadata is missing.")
		return false

	if not java_manager.is_java_ready:
		java_manager.detect_java()
		push_warning("Java is not ready yet.")
		return false

	if not java_manager.check_compatibility(metadata):
		return false

	var natives_path = native_libraries_manager.get_natives_path()

	if natives_path.is_empty():
		push_warning("Native libraries path is missing.")
		return false

	var classpath = build_classpath(metadata)

	if classpath.is_empty():
		push_warning("Classpath is empty.")
		return false

	var version_folder = (
		"user://minecraft/versions/" + version_id
	)

	var game_folder = "user://minecraft"

	var config = {
		"game_directory": ProjectSettings.globalize_path(game_folder),
		"assets_directory": ProjectSettings.globalize_path("user://minecraft/assets"),
		"libraries_directory": ProjectSettings.globalize_path("user://minecraft/libraries"),
		"natives_directory": ProjectSettings.globalize_path(natives_path),
		"client_jar": ProjectSettings.globalize_path(
			version_folder + "/" + version_id + ".jar"
		),
		"classpath": classpath,
		"min_ram": 1024,
		"max_ram": settings.allocated_ram * 1024
	}

	var result = build_game_arguments(
		version_id,
		session,
		config
	)

	if not result.get("success", false):
		push_warning(str(result.get("error", "Argument generation failed.")))
		return false

	var main_class = str(metadata.get("mainClass", ""))

	if main_class.is_empty():
		push_warning("Minecraft mainClass is missing.")
		return false

	var arguments := PackedStringArray()

	arguments.append_array(result["java_arguments"])
	arguments.append("-cp")
	arguments.append(result["classpath"])
	arguments.append(main_class)
	arguments.append_array(result["game_arguments"])

	var java_executable = java_manager.get_java_path()

	if java_executable.is_empty():
		push_warning("Java executable path is empty.")
		return false

	game_pid = OS.create_process(
		java_executable,
		arguments
	)

	if game_pid <= 0:
		game_pid = -1
		push_warning("Could not start Minecraft process.")
		return false

	print("[VOID] Minecraft process started.")
	print("[VOID] PID: ", game_pid)

	return true


# ==================================================
# TESTS
# ==================================================

func test_resource_download() -> void:
	start_selected_resources()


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
