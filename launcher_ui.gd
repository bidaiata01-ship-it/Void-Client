
extends Control

const BG = Color("#101116")
const PANEL = Color("#191b24")
const ACCENT = Color("#7c5cff")

var settings
var versions
var downloads
var controller

var content: VBoxContainer


func setup(s, v, d, main_controller):
	settings = s
	versions = v
	downloads = d
	controller = main_controller

	downloads.download_status_changed.connect(_on_download_status)
	downloads.download_progress_changed.connect(_on_progress)
	downloads.download_failed.connect(_on_download_failed)

	versions.versions_loaded.connect(_on_versions_loaded)
	versions.versions_failed.connect(_on_versions_failed)

	build_interface()


func build_interface():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background = ColorRect.new()
	background.color = BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var main = HBoxContainer.new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(main)

	var sidebar = PanelContainer.new()
	sidebar.custom_minimum_size.x = 210
	main.add_child(sidebar)

	var menu = VBoxContainer.new()
	sidebar.add_child(menu)

	var logo = Label.new()
	logo.text = "VOID CLIENT"
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_font_size_override("font_size", 24)
	menu.add_child(logo)

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu.add_child(spacer)

	for page in ["Home", "Versions", "Settings"]:
		var button = Button.new()
		button.text = page
		button.custom_minimum_size.y = 45
		button.pressed.connect(show_page.bind(page))
		menu.add_child(button)

	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 15)
	main.add_child(content)


func show_page(page: String):
	settings.current_page = page
	settings.save_settings()

	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

	match page:
		"Home":
			create_home()
		"Versions":
			create_versions()
		"Settings":
			create_settings()


func add_title(value: String):
	var label = Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 32)
	content.add_child(label)


# ==================================================
# HOME
# ==================================================

func create_home():
	add_title("Welcome Back!")

	var version = Label.new()
	version.text = "Selected Version: " + settings.selected_version
	content.add_child(version)

	var ram = Label.new()
	ram.text = "Allocated RAM: " + str(settings.allocated_ram) + " GB"
	content.add_child(ram)

	var account_title = Label.new()
	account_title.text = "Account Type"
	content.add_child(account_title)

	var account_mode = OptionButton.new()
	account_mode.add_item("Offline")
	account_mode.add_item("Microsoft")
	account_mode.custom_minimum_size.x = 240
	content.add_child(account_mode)

	var username_title = Label.new()
	username_title.text = "Offline Username"
	content.add_child(username_title)

	var username = LineEdit.new()
	username.placeholder_text = "Enter your Minecraft username"
	username.text = "Player"
	username.custom_minimum_size.x = 300
	content.add_child(username)

	var info = Label.new()
	info.text = "Offline mode is for local play and servers that allow it."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(info)

	var status = Label.new()
	status.text = "Ready."
	content.add_child(status)

	var play = Button.new()
	play.text = "PLAY MINECRAFT"
	play.custom_minimum_size = Vector2(240, 55)
	content.add_child(play)

	play.pressed.connect(func():
		var selected_mode = account_mode.get_item_text(
			account_mode.selected
		)

		if selected_mode == "Offline" and username.text.strip_edges().is_empty():
			status.text = "Enter a username first."
			return

		status.text = "Preparing Minecraft..."

		controller.on_play_pressed(
			selected_mode,
			username.text.strip_edges()
		)
	)


# ==================================================
# VERSIONS
# ==================================================

func create_versions():
	add_title("Version Manager")

	var filter = OptionButton.new()
	filter.add_item("Release")
	filter.add_item("Snapshot")
	content.add_child(filter)

	var dropdown = OptionButton.new()
	content.add_child(dropdown)

	var status = Label.new()
	status.text = "Loading versions..."
	content.add_child(status)

	var refresh = Button.new()
	refresh.text = "Refresh Versions"
	refresh.pressed.connect(versions.fetch_versions)
	content.add_child(refresh)

	var download = Button.new()
	download.text = "DOWNLOAD SELECTED VERSION"
	download.custom_minimum_size = Vector2(280, 50)
	content.add_child(download)

	var progress = ProgressBar.new()
	progress.max_value = 100
	content.add_child(progress)

	var download_info = Label.new()
	download_info.text = "Ready."
	content.add_child(download_info)

	var current_type = "release"

	filter.item_selected.connect(func(index):
		current_type = "snapshot" if index == 1 else "release"
		_fill_versions(dropdown, current_type)
	)

	dropdown.item_selected.connect(func(index):
		settings.selected_version = dropdown.get_item_text(index)
		settings.save_settings()
	)

	download.pressed.connect(func():
		downloads.download_version(
			versions.get_version_data(settings.selected_version)
		)
	)

	downloads.download_progress_changed.connect(func(value):
		if is_instance_valid(progress):
			progress.value = value
	)

	downloads.download_status_changed.connect(func(message):
		if is_instance_valid(download_info):
			download_info.text = message
	)

	versions.versions_loaded.connect(func():
		_fill_versions(dropdown, current_type)
		status.text = "Versions loaded: " + str(versions.version_entries.size())
	)

	versions.versions_failed.connect(func(message):
		status.text = message
	)

	if versions.version_entries.is_empty():
		versions.fetch_versions()
	else:
		_fill_versions(dropdown, current_type)


func _fill_versions(dropdown: OptionButton, version_type: String):
	dropdown.clear()

	var list = versions.get_versions(version_type)

	for version_id in list:
		dropdown.add_item(version_id)

	if list.is_empty():
		return

	var wanted = settings.selected_version
	var index = list.find(wanted)

	if index < 0:
		if version_type == "snapshot":
			index = list.find(versions.latest_snapshot)
		else:
			index = list.find(versions.latest_release)

	if index < 0:
		index = 0

	dropdown.select(index)

	settings.selected_version = dropdown.get_item_text(index)
	settings.save_settings()


# ==================================================
# SETTINGS
# ==================================================

func create_settings():
	add_title("Launcher Settings")

	var label = Label.new()
	label.text = "Memory Allocation"
	content.add_child(label)

	var ram = SpinBox.new()
	ram.min_value = 2
	ram.max_value = 16
	ram.step = 1
	ram.suffix = " GB"
	ram.value = settings.allocated_ram
	ram.custom_minimum_size.x = 180
	content.add_child(ram)

	var info = Label.new()
	info.text = "Allocated RAM: " + str(settings.allocated_ram) + " GB"
	content.add_child(info)

	ram.value_changed.connect(func(value):
		settings.allocated_ram = int(value)
		info.text = "Allocated RAM: " + str(settings.allocated_ram) + " GB"
		settings.save_settings()
	)


# ==================================================
# DOWNLOAD SIGNALS
# ==================================================

func _on_download_status(message):
	print(message)


func _on_progress(value):
	print("Download: ", value, "%")


func _on_download_failed(message):
	push_warning(message)


func _on_versions_loaded():
	print("Version manifest loaded.")


func _on_versions_failed(message):
	push_warning(message)


func _show_message(message: String):
	var label = Label.new()
	label.text = message
	content.add_child(label)
