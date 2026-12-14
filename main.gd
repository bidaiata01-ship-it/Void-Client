
extends Control

# ==================================================
# VOID CLIENT
# GODOT 4.6.3
# WINDOWS
# ==================================================

const MICROSOFT_CLIENT_ID: String = ""

# ==================================================
# SCRIPTS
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
const OfflineManagerScript = preload("res://Scripts/offline_manager.gd")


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
var offline_manager


# ==================================================
# STATE
# ==================================================

var pending_asset_version: String = ""

var resource_download_running: bool = false
var launch_after_resources: bool = false
var launch_requested: bool = false

var game_pid: int = -1
var game_running: bool = false

var current_session: Dictionary = {}
var current_auth_mode: String = "Offline"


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

	authentication_manager = AuthenticationManagerScript.new()
	add_child(authentication_manager)

	authentication_manager.client_id = MICROSOFT_CLIENT_ID

	offline_manager = OfflineManagerScript.new()

	game_arguments_manager = GameArgumentsScript.new()

	launcher_ui = LauncherUIScript.new()
	add_child(launcher_ui)

	version_manager.setup(download_manager)

	launcher_ui.setup(
		settings,
		version_manager,
		download_manager,
		self
	)


# ==================================================
# CONNECT SYSTEMS
# ==================================================

func connect_systems() -> void:

	library_manager.status_changed.connect(_on_library_status)
	library_manager.progress_changed.connect(_on_library_progress)
	library_manager.libraries_completed.connect(_on_libraries_completed)
	library_manager.libraries_failed.connect(_on_libraries_failed)

	assets_manager.status_changed.connect(_on_assets_status)
	assets_manager.progress_changed.connect(_on_assets_progress)
	assets_manager.assets_completed.connect(_on_assets_completed)
	assets_manager.assets_failed.connect(_on_assets_failed)

	java_manager.java_detected.connect(_on_java_detected)
	java_manager.java_status_changed.connect(_on_java_status)
	java_manager.java_failed.connect(_on_java_failed)

	native_libraries_manager.status_changed.connect(_on_native_status)
	native_libraries_manager.progress_changed.connect(_on_native_progress)
	native_libraries_manager.natives_completed.connect(_on_natives_completed)
	native_libraries_manager.natives_failed.connect(_on_natives_failed)

	authentication_manager.status_changed.connect(_on_auth_status)
	authentication_manager.device_code_received.connect(_on_device_code_received)
	authentication_manager.login_completed.connect(_on_login_completed)
	authentication_manager.login_failed.connect(_on_login_failed)
	authentication_manager.logged_out.connect(_on_logged_out)


# ==================================================
# AUTHENTICATION
# ==================================================

func start_login() -> void:

	if authentication_manager.is_authenticating:
		return

	if MICROSOFT_CLIENT_ID.strip_edges().is_empty():
		push_warning("[AUTH] Set MICROSOFT_CLIENT_ID in main.gd first.")
		return

	authentication_manager.start_login()


func _on_auth_status(message: String) -> void:

	print("[AUTH] ", message)


func _on_device_code_received(
	user_code: String,
	verification_uri: String,
	message: String
) -> void:

	print("================================")
	print("[AUTH] Microsoft Device Login")
	print(message)
	print("Code: ", user_code)
	print("URL: ", verification_uri)
	print("================================")


func _on_login_completed(session: Dictionary) -> void:

	current_session = session.duplicate(true)

	print("[AUTH] Login successful.")
	print("[AUTH] Username: ", session.get("username", ""))

	if launch_requested:
		launch_requested = false
		prepare_game_launch()


func _on_login_failed(message: String) -> void:

	launch_requested = false
	launch_after_resources = false

	push_warning("[AUTH] " + message)


func _on_logged_out() -> void:

	current_session.clear()

	print("[AUTH] User logged out.")


func logout() -> void:

	authentication_manager.logout()


# ==================================================
# PLAY BUTTON ENTRY
# ==================================================

func on_play_pressed(
	auth_mode: String = "Offline",
	offline_username: String = "Player"
) -> void:

	if game_running:
		push_warning("[VOID] Minecraft is already running.")
		return

	if resource_download_running:
		push_warning("[VOID] Game resources are still being prepared.")
		return

	if authentication_manager.is_authenticating:
		push_warning("[VOID] Authentication is already running.")
		return

	current_auth_mode = auth_mode

	if auth_mode == "Offline":

		var offline_result: Dictionary = offline_manager.create_session(
			offline_username
		)

		if not offline_result.get("success", false):
			push_warning(
				"[OFFLINE] " + str(offline_result.get("error", "Unknown error"))
			)
			return

		current_session = offline_result["session"]

		print("[OFFLINE] Session created.")
		print("[OFFLINE] Username: ", current_session["username"])
		print("[OFFLINE] UUID: ", current_session["uuid"])

		prepare_game_launch()
		return

	if auth_mode == "Microsoft":

		if authentication_manager.is_logged_in():
			current_session = authentication_manager.get_session()
			prepare_game_launch()
		else:
			launch_requested = true
			start_login()

		return

	push_warning("[VOID] Unknown authentication mode: " + auth_mode)


# ==================================================
# GET SELECTED VERSION
# ==================================================

func get_selected_version() -> String:

	var version_id = str(settings.selected_version)

	if version_id == "Latest Release":
		version_id = str(version_manager.latest_release)

	elif version_id == "Latest Snapshot":
		version_id = str(version_manager.latest_snapshot)

	return version_id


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

	var file = FileAccess.open(metadata_path, FileAccess.READ)

	if file == null:
		return {}

	var data = JSON.parse_string(file.get_as_text())

	file.close()

	if typeof(data) != TYPE_DICTIONARY:
		return {}

	return data


# ==================================================
# VERSION DOWNLOAD
# ==================================================

func download_selected_version() -> void:

	var version_id = get_selected_version()

	if version_id.is_empty():
		push_warning("[VOID] Select a Minecraft version first.")
		return

	var version_data = version_manager.get_version_data(version_id)

	if version_data.is_empty():
		push_warning("[VOID] Version information was not found.")
		return

	download_manager.download_version(version_data)


# ==================================================
# LIBRARY DOWNLOAD
# ==================================================

func start_library_download(version_id: String) -> void:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("[VOID] Version metadata not found.")
		return

	if library_manager.downloading:
		push_warning("[VOID] Library download already running.")
		return

	library_manager.start_download(metadata)


# ==================================================
# ASSET DOWNLOAD
# ==================================================

func start_asset_download(version_id: String) -> void:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("[VOID] Version metadata not found.")
		return

	if assets_manager.downloading:
		push_warning("[VOID] Assets are already downloading.")
		return

	assets_manager.start_download(metadata)


# ==================================================
# NATIVE DOWNLOAD
# ==================================================

func start_native_download(version_id: String) -> void:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("[VOID] Version metadata not found.")
		return

	if native_libraries_manager.downloading:
		push_warning("[VOID] Native libraries are already downloading.")
		return

	native_libraries_manager.start_download(metadata)


# ==================================================
# RESOURCE PREPARATION
# ==================================================

func start_resource_download(version_id: String) -> void:

	if resource_download_running:
		push_warning("[VOID] Resource preparation already running.")
		return

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		_resource_failed("Version metadata not found.")
		return

	if library_manager.downloading:
		_resource_failed("Libraries are already downloading.")
		return

	if native_libraries_manager.downloading:
		_resource_failed("Native libraries are already downloading.")
		return

	if assets_manager.downloading:
		_resource_failed("Assets are already downloading.")
		return

	resource_download_running = true
	pending_asset_version = version_id

	print("[VOID] Starting resource preparation...")

	library_manager.start_download(metadata)


# ==================================================
# LIBRARIES COMPLETED
# ==================================================

func _on_libraries_completed() -> void:

	print("[LIBRARIES] Completed successfully.")

	if not resource_download_running:
		return

	var metadata = get_saved_metadata(pending_asset_version)

	if metadata.is_empty():
		_resource_failed("Version metadata disappeared.")
		return

	print("[VOID] Starting native libraries...")

	native_libraries_manager.start_download(metadata)


# ==================================================
# NATIVES COMPLETED
# ==================================================

func _on_natives_completed(path: String) -> void:

	print("[NATIVES] Completed successfully.")
	print("[NATIVES] Path: ", path)

	if not resource_download_running:
		return

	var metadata = get_saved_metadata(pending_asset_version)

	if metadata.is_empty():
		_resource_failed("Version metadata disappeared.")
		return

	print("[VOID] Starting assets...")

	assets_manager.start_download(metadata)


# ==================================================
# ASSETS COMPLETED
# ==================================================

func _on_assets_completed(asset_index: String) -> void:

	print("[ASSETS] Completed: ", asset_index)

	if not resource_download_running:
		return

	_finish_resource_download()


# ==================================================
# FINISH RESOURCE PREPARATION
# ==================================================

func _finish_resource_download() -> void:

	resource_download_running = false
	pending_asset_version = ""

	print("================================")
	print("[VOID] RESOURCE PREPARATION COMPLETE")
	print("================================")

	if launch_after_resources:
		launch_after_resources = false
		launch_game()


# ==================================================
# RESOURCE FAILURE
# ==================================================

func _resource_failed(message: String) -> void:

	resource_download_running = false
	pending_asset_version = ""
	launch_after_resources = false

	push_warning("[VOID] Resource preparation failed: " + message)


# ==================================================
# BUILD CLASSPATH
# ==================================================

func build_classpath(metadata: Dictionary) -> String:

	var classpath_parts: PackedStringArray = []

	var libraries = metadata.get("libraries", [])

	if typeof(libraries) != TYPE_ARRAY:
		return ""

	for library in libraries:

		if typeof(library) != TYPE_DICTIONARY:
			continue

		if not library_manager.is_library_allowed(library):
			continue

		var downloads = library.get("downloads", {})

		if typeof(downloads) != TYPE_DICTIONARY:
			continue

		var artifact = downloads.get("artifact", {})

		if typeof(artifact) != TYPE_DICTIONARY:
			continue

		var relative_path = str(artifact.get("path", ""))

		if relative_path.is_empty() or relative_path.contains(".."):
			continue

		var library_path = "user://minecraft/libraries/" + relative_path

		if not FileAccess.file_exists(library_path):
			push_warning("[CLASSPATH] Missing library: " + relative_path)
			return ""

		classpath_parts.append(
			ProjectSettings.globalize_path(library_path)
		)

	return ";".join(classpath_parts)


# ==================================================
# PREPARE GAME LAUNCH
# ==================================================

func prepare_game_launch() -> void:

	if current_session.is_empty():
		push_warning("[VOID] No player session.")
		return

	var version_id = get_selected_version()

	if version_id.is_empty():
		push_warning("[VOID] No Minecraft version selected.")
		return

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("[VOID] Download this Minecraft version first.")
		return

	if not java_manager.is_java_ready:
		push_warning("[VOID] Java is not ready. Detecting Java...")
		java_manager.detect_java()
		return

	if not java_manager.check_compatibility(metadata):
		return

	launch_after_resources = true

	start_resource_download(version_id)


# ==================================================
# LAUNCH GAME
# ==================================================

func launch_game() -> void:

	if game_running:
		return

	var version_id = get_selected_version()
	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("[VOID] Version metadata not found.")
		return

	if current_session.is_empty():
		push_warning("[VOID] Player session is missing.")
		return

	if not java_manager.is_java_ready:
		push_warning("[VOID] Java is not ready.")
		return

	if not java_manager.check_compatibility(metadata):
		return

	var java_executable = java_manager.get_java_path()

	if java_executable.is_empty():
		push_warning("[VOID] Java executable path is empty.")
		return

	var client_jar = (
		"user://minecraft/versions/" +
		version_id + "/" +
		version_id + ".jar"
	)

	if not FileAccess.file_exists(client_jar):
		push_warning("[VOID] Minecraft client JAR is missing.")
		return

	var classpath = build_classpath(metadata)

	if classpath.is_empty():
		push_warning("[VOID] Could not build Minecraft classpath.")
		return

	var natives_directory = native_libraries_manager.get_natives_path()

	if natives_directory.is_empty():
		push_warning("[VOID] Native libraries path is missing.")
		return

	var main_class = str(metadata.get("mainClass", ""))

	if main_class.is_empty():
		push_warning("[VOID] Minecraft mainClass is missing.")
		return

	var game_directory = ProjectSettings.globalize_path("user://minecraft")
	var assets_directory = ProjectSettings.globalize_path("user://minecraft/assets")
	var libraries_directory = ProjectSettings.globalize_path("user://minecraft/libraries")
	var client_jar_absolute = ProjectSettings.globalize_path(client_jar)

	var max_ram = settings.allocated_ram * 1024
	var min_ram = mini(1024, max_ram)

	var config = {
		"client_jar": client_jar_absolute,
		"classpath": classpath,
		"natives_directory": natives_directory,
		"game_directory": game_directory,
		"assets_directory": assets_directory,
		"libraries_directory": libraries_directory,
		"min_ram": min_ram,
		"max_ram": max_ram,
		"width": 1100,
		"height": 650
	}

	var result = game_arguments_manager.build_arguments(
		metadata,
		current_session,
		config
	)

	if not result.get("success", false):
		push_warning(
			"[VOID] Argument error: " +
			str(result.get("error", "Unknown error"))
		)
		return

	var arguments: PackedStringArray = []

	arguments.append_array(result["java_arguments"])
	arguments.append("-cp")
	arguments.append(result["classpath"])
	arguments.append(main_class)
	arguments.append_array(result["game_arguments"])

	print("================================")
	print("[VOID] Starting Minecraft...")
	print("[VOID] Version: ", version_id)
	print("[VOID] Username: ", current_session["username"])
	print("[VOID] Account: ", current_session.get("account_type", "Microsoft"))
	print("[VOID] Java: ", java_executable)
	print("================================")

	game_pid = OS.create_process(java_executable, arguments)

	if game_pid <= 0:
		game_pid = -1
		push_warning("[VOID] Could not start Minecraft process.")
		return

	game_running = true

	print("[VOID] Minecraft process started. PID: ", game_pid)


# ==================================================
# CHECK GAME PROCESS
# ==================================================

func check_game_process() -> void:

	if not game_running:
		return

	if game_pid <= 0:
		game_running = false
		return

	if not OS.is_process_running(game_pid):
		print("[VOID] Minecraft process has exited.")
		game_running = false
		game_pid = -1


func _process(_delta: float) -> void:

	check_game_process()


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
# JAVA SIGNALS
# ==================================================

func _on_java_detected(path: String, version: int) -> void:

	print("[JAVA] Java detected!")
	print("[JAVA] Path: ", path)
	print("[JAVA] Version: ", version)


func _on_java_status(message: String) -> void:
	print("[JAVA] ", message)


func _on_java_failed(message: String) -> void:
	push_warning("[JAVA] " + message)


# ==================================================
# JAVA CHECK
# ==================================================

func check_java_for_version(version_id: String) -> bool:

	var metadata = get_saved_metadata(version_id)

	if metadata.is_empty():
		push_warning("[JAVA] Version metadata not found.")
		return false

	if not java_manager.is_java_ready:
		java_manager.detect_java()
		return false

	return java_manager.check_compatibility(metadata)


# ==================================================
# TEST RESOURCE DOWNLOAD
# ==================================================

func test_resource_download() -> void:

	var version_id = get_selected_version()

	if version_id.is_empty():
		push_warning("[VOID] Select a version first.")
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
