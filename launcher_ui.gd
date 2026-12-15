
extends Control

const BG = Color("#100817")
const PANEL = Color("#191020")
const PANEL_LIGHT = Color("#24132c")

const ACCENT = Color("#c700ff")
const ACCENT_SECONDARY = Color("#e919ad")
const ACCENT_LIGHT = Color("#f49aaa")

const TEXT = Color("#ffffff")
const TEXT_MUTED = Color("#b9a8c2")
const BORDER = Color("#492052")

var settings
var versions
var downloads
var controller

var content: VBoxContainer
var sidebar: PanelContainer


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


# ==================================================
# THEME HELPERS
# ==================================================

func make_style(
	bg: Color,
	border_color: Color = BORDER,
	border_size: int = 1,
	corner: int = 12
) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = bg

	style.border_color = border_color
	style.set_border_width_all(border_size)

	style.set_corner_radius_all(corner)

	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10

	return style


func style_button(button: Button, primary: bool = false):
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", TEXT)
	button.add_theme_color_override("font_pressed_color", TEXT)

	if primary:
		button.add_theme_stylebox_override(
			"normal",
			make_style(ACCENT_SECONDARY, ACCENT, 1, 14)
		)
		button.add_theme_stylebox_override(
			"hover",
			make_style(ACCENT, ACCENT_LIGHT, 2, 14)
		)
		button.add_theme_stylebox_override(
			"pressed",
			make_style(Color("#8e00b8"), ACCENT_LIGHT, 2, 14)
		)
	else:
		button.add_theme_stylebox_override(
			"normal",
			make_style(PANEL_LIGHT, BORDER, 1, 10)
		)
		button.add_theme_stylebox_override(
			"hover",
			make_style(Color("#382044"), ACCENT_SECONDARY, 2, 10)
		)
		button.add_theme_stylebox_override(
			"pressed",
			make_style(Color("#301638"), ACCENT, 2, 10)
		)


func style_option(button: OptionButton):
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_stylebox_override(
		"normal",
		make_style(PANEL_LIGHT, BORDER, 1, 10)
	)
	button.add_theme_stylebox_override(
		"hover",
		make_style(Color("#382044"), ACCENT_SECONDARY, 1, 10)
	)


func style_input(input: Control):
	input.add_theme_stylebox_override(
		"normal",
		make_style(PANEL_LIGHT, BORDER, 1, 10)
	)
	input.add_theme_stylebox_override(
		"focus",
		make_style(PANEL_LIGHT, ACCENT, 2, 10)
	)


func style_label(label: Label, size: int = 15, color: Color = TEXT):
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)


func add_card() -> VBoxContainer:
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override(
		"panel",
		make_style(PANEL, BORDER, 1, 14)
	)

	content.add_child(panel)

	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	return box


func add_section_label(parent: Control, value: String):
	var label = Label.new()
	label.text = value
	style_label(label, 14, ACCENT_LIGHT)
	parent.add_child(label)


# ==================================================
# INTERFACE
# ==================================================

func build_interface():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background = ColorRect.new()
	background.color = BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var main = HBoxContainer.new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main.add_theme_constant_override("separation", 0)
	add_child(main)

	# SIDEBAR

	sidebar = PanelContainer.new()
	sidebar.custom_minimum_size.x = 220
	sidebar.add_theme_stylebox_override(
		"panel",
		make_style(Color("#160c20"), Color("#30163b"), 1, 0)
	)
	main.add_child(sidebar)

	var menu = VBoxContainer.new()
	menu.add_theme_constant_override("separation", 12)
	sidebar.add_child(menu)

	var logo = Label.new()
	logo.text = "VOID CLIENT"
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_font_size_override("font_size", 25)
	logo.add_theme_color_override("font_color", ACCENT)
	menu.add_child(logo)

	var subtitle = Label.new()
	subtitle.text = "MINECRAFT LAUNCHER"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	style_label(subtitle, 10, TEXT_MUTED)
	menu.add_child(subtitle)

	var separator = HSeparator.new()
	menu.add_child(separator)

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu.add_child(spacer)

	for page in ["Home", "Versions", "Settings"]:
		var button = Button.new()
		button.text = page
		button.custom_minimum_size.y = 48
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		style_button(button)
		button.pressed.connect(show_page.bind(page))

		menu.add_child(button)

	var bottom_spacer = Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu.add_child(bottom_spacer)

	var footer = Label.new()
	footer.text = "VOID CLIENT  •  2026"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	style_label(footer, 10, TEXT_MUTED)
	menu.add_child(footer)

	# MAIN CONTENT

	var content_panel = PanelContainer.new()
	content_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_panel.add_theme_stylebox_override(
		"panel",
		make_style(BG, BG, 0, 0)
	)
	main.add_child(content_panel)

	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_panel.add_child(scroll)

	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 18)
	content.add_theme_constant_override("margin_left", 28)
	content.add_theme_constant_override("margin_right", 28)
	content.add_theme_constant_override("margin_top", 28)
	content.add_theme_constant_override("margin_bottom", 28)
	scroll.add_child(content)

	show_page("Home")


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
	style_label(label, 32, TEXT)
	content.add_child(label)

	var underline = ColorRect.new()
	underline.color = ACCENT_SECONDARY
	underline.custom_minimum_size = Vector2(65, 3)
	content.add_child(underline)


# ==================================================
# HOME
# ==================================================

func create_home():
	add_title("Welcome Back!")

	var welcome = add_card()

	var heading = Label.new()
	heading.text = "Your Minecraft is waiting."
	style_label(heading, 22, ACCENT_LIGHT)
	welcome.add_child(heading)

	var description = Label.new()
	description.text = "Launch your favorite Minecraft version with VOID CLIENT."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	style_label(description, 14, TEXT_MUTED)
	welcome.add_child(description)

	var details = add_card()

	add_section_label(details, "GAME INFORMATION")

	var version = Label.new()
	version.text = "Selected Version: " + settings.selected_version
	style_label(version, 15)
	details.add_child(version)

	var ram = Label.new()
	ram.text = "Allocated RAM: " + str(settings.allocated_ram) + " GB"
	style_label(ram, 15)
	details.add_child(ram)

	var account = add_card()

	add_section_label(account, "ACCOUNT")

	var account_mode = OptionButton.new()
	account_mode.add_item("Offline")
	account_mode.add_item("Microsoft")
	account_mode.custom_minimum_size.x = 240
	style_option(account_mode)
	account.add_child(account_mode)

	var username_title = Label.new()
	username_title.text = "Offline Username"
	style_label(username_title, 14, TEXT_MUTED)
	account.add_child(username_title)

	var username = LineEdit.new()
	username.placeholder_text = "Enter your Minecraft username"
	username.text = "Player"
	username.custom_minimum_size.x = 300
	style_input(username)
	account.add_child(username)

	var info = Label.new()
	info.text = "Offline mode is for local play and servers that allow it."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	style_label(info, 12, TEXT_MUTED)
	account.add_child(info)

	var status = Label.new()
	status.text = "Ready."
	style_label(status, 14, ACCENT_LIGHT)
	content.add_child(status)

	var play = Button.new()
	play.text = "▶   PLAY MINECRAFT"
	play.custom_minimum_size = Vector2(260, 62)
	play.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	style_button(play, true)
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

	var card = add_card()

	add_section_label(card, "VERSION TYPE")

	var filter = OptionButton.new()
	filter.add_item("Release")
	filter.add_item("Snapshot")
	style_option(filter)
	card.add_child(filter)

	add_section_label(card, "SELECT VERSION")

	var dropdown = OptionButton.new()
	style_option(dropdown)
	card.add_child(dropdown)

	var status = Label.new()
	status.text = "Loading versions..."
	style_label(status, 13, ACCENT_LIGHT)
	card.add_child(status)

	var refresh = Button.new()
	refresh.text = "↻  Refresh Versions"
	style_button(refresh)
	card.add_child(refresh)

	var download = Button.new()
	download.text = "DOWNLOAD SELECTED VERSION"
	download.custom_minimum_size = Vector2(280, 52)
	style_button(download, true)
	card.add_child(download)

	var progress = ProgressBar.new()
	progress.max_value = 100
	progress.custom_minimum_size.y = 12
	progress.show_percentage = true
	card.add_child(progress)

	var download_info = Label.new()
	download_info.text = "Ready."
	style_label(download_info, 12, TEXT_MUTED)
	card.add_child(download_info)

	var current_type = "release"

	refresh.pressed.connect(versions.fetch_versions)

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

	var card = add_card()

	add_section_label(card, "MEMORY ALLOCATION")

	var label = Label.new()
	label.text = "Choose how much RAM Minecraft can use."
	style_label(label, 14, TEXT_MUTED)
	card.add_child(label)

	var ram = SpinBox.new()
	ram.min_value = 2
	ram.max_value = 16
	ram.step = 1
	ram.suffix = " GB"
	ram.value = settings.allocated_ram
	ram.custom_minimum_size.x = 180
	style_input(ram)
	card.add_child(ram)

	var info = Label.new()
	info.text = "Allocated RAM: " + str(settings.allocated_ram) + " GB"
	style_label(info, 14, ACCENT_LIGHT)
	card.add_child(info)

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
	style_label(label, 14, ACCENT_LIGHT)
	content.add_child(label)
