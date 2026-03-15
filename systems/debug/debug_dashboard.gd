extends CanvasLayer
## DebugDashboard — autoload singleton.
## Toggle with backtick (`) key. 400px wide panel on the right side of screen.
## Contains a TabContainer with 12 tabs, updated every 0.1s (active tab only).

const WorldTabScript := preload("res://systems/debug/tabs/world_tab.gd")
const NavigationTabScript := preload("res://systems/debug/tabs/navigation_tab.gd")
const WindTabScript := preload("res://systems/debug/tabs/wind_tab.gd")
const WeatherTabScript := preload("res://systems/debug/tabs/weather_tab.gd")
const EconomyTabScript := preload("res://systems/debug/tabs/economy_tab.gd")
const PortEconomyTabScript := preload("res://systems/debug/tabs/port_economy_tab.gd")
const QuestsTabScript := preload("res://systems/debug/tabs/quests_tab.gd")
const FactionsTabScript := preload("res://systems/debug/tabs/factions_tab.gd")
const ExplorationTabScript := preload("res://systems/debug/tabs/exploration_tab.gd")
const ShipTabScript := preload("res://systems/debug/tabs/ship_tab.gd")
const CrewTabScript := preload("res://systems/debug/tabs/crew_tab.gd")
const SignalsTabScript := preload("res://systems/debug/tabs/signals_tab.gd")

## The signal logger instance shared with the Signals tab.
var signal_logger: DebugSignalLogger

var _panel: PanelContainer
var _tab_container: TabContainer
var _update_timer: Timer
var _tabs: Array = []  # Array of DebugTab instances


func _ready() -> void:
	layer = 200
	visible = false

	# Create the signal logger — defer connect_all so GameEvents is guaranteed ready.
	signal_logger = DebugSignalLogger.new()
	call_deferred("_connect_signal_logger")

	_build_ui()
	_create_tabs()
	_setup_timer()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_QUOTELEFT:
			visible = not visible
			get_viewport().set_input_as_handled()


func _connect_signal_logger() -> void:
	signal_logger.connect_all()


## Returns the index of the currently active tab.
func get_active_tab_index() -> int:
	if _tab_container:
		return _tab_container.current_tab
	return 0




# --- UI Construction ---

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	# Anchor to right side, full height
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.custom_minimum_size = Vector2(400, 0)
	_panel.size = Vector2(400, 720)
	_panel.position = Vector2(880, 0)  # 1280 - 400

	# Semi-transparent dark background
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.08, 0.9)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", style)

	# Scroll container wrapping everything so tabs can scroll
	var vbox := VBoxContainer.new()
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Title
	var title_label := Label.new()
	title_label.text = "Debug Dashboard"
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.add_theme_color_override("font_color", Color(0.8, 0.7, 0.3))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_label)

	# Tab container
	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_container.tab_alignment = TabBar.ALIGNMENT_LEFT
	vbox.add_child(_tab_container)

	_panel.add_child(vbox)
	add_child(_panel)


func _create_tabs() -> void:
	_add_tab_from_script(WorldTabScript, "World")
	_add_tab_from_script(NavigationTabScript, "Nav")
	_add_tab_from_script(WindTabScript, "Wind")
	_add_tab_from_script(WeatherTabScript, "Weather")
	_add_tab_from_script(EconomyTabScript, "Economy")
	_add_tab_from_script(PortEconomyTabScript, "Port Econ")
	_add_tab_from_script(QuestsTabScript, "Quests")
	_add_tab_from_script(FactionsTabScript, "Factions")
	_add_tab_from_script(ExplorationTabScript, "Explore")
	_add_tab_from_script(ShipTabScript, "Ship")
	_add_tab_from_script(CrewTabScript, "Crew")
	_add_tab_from_script(SignalsTabScript, "Signals")


func _add_tab_from_script(script: GDScript, title: String) -> void:
	# Wrap each tab in a ScrollContainer so long content can scroll.
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var tab := VBoxContainer.new()
	tab.set_script(script)
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(tab)

	_tab_container.add_child(scroll)
	_tabs.append(tab)


func _setup_timer() -> void:
	_update_timer = Timer.new()
	_update_timer.wait_time = 0.1
	_update_timer.autostart = true
	_update_timer.timeout.connect(_on_update_tick)
	add_child(_update_timer)


func _on_update_tick() -> void:
	if not visible:
		return

	var active_index := get_active_tab_index()
	if active_index >= 0 and active_index < _tabs.size():
		var tab = _tabs[active_index]
		if tab and tab.has_method("update_tab"):
			tab.update_tab()
