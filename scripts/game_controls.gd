extends Node
## Shared bindings also work when launching a level or story scene directly.
const STICK_DEADZONE := .22
var using_controller := false
var active_device := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	setup()
	var devices := Input.get_connected_joypads()
	if not devices.is_empty():
		using_controller = true
		active_device = devices[0]
	Input.joy_connection_changed.connect(connection_changed)

func setup() -> void:
	var keys := {"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "jump": [KEY_SPACE, KEY_W, KEY_UP], "attack": [KEY_J, KEY_X], "shoot": [KEY_K, KEY_C], "rescue": [KEY_E], "restart": [KEY_R], "pause": [KEY_ESCAPE], "menu": [KEY_M], "inspect_emulation": [KEY_F3]}
	for action in keys:
		for key in keys[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			bind(action, event)
	var buttons := {"left": [JOY_BUTTON_DPAD_LEFT], "right": [JOY_BUTTON_DPAD_RIGHT],
		"jump": [JOY_BUTTON_A], "attack": [JOY_BUTTON_X], "shoot": [JOY_BUTTON_RIGHT_SHOULDER], "rescue": [JOY_BUTTON_Y],
		"pause": [JOY_BUTTON_START], "inspect_emulation": [JOY_BUTTON_BACK],
		"ui_accept": [JOY_BUTTON_A], "ui_cancel": [JOY_BUTTON_B],
		"ui_left": [JOY_BUTTON_DPAD_LEFT], "ui_right": [JOY_BUTTON_DPAD_RIGHT],
		"ui_up": [JOY_BUTTON_DPAD_UP], "ui_down": [JOY_BUTTON_DPAD_DOWN]}
	for action in buttons:
		for button in buttons[action]:
			var event := InputEventJoypadButton.new()
			event.device = -1
			event.button_index = button
			bind(action, event)
	for action in ["left", "right", "ui_left", "ui_right", "ui_up", "ui_down", "shoot"]:
		var event := InputEventJoypadMotion.new()
		event.device = -1
		event.axis = JOY_AXIS_TRIGGER_RIGHT if action == "shoot" else (JOY_AXIS_LEFT_Y if action in ["ui_up", "ui_down"] else JOY_AXIS_LEFT_X)
		event.axis_value = -1 if action in ["left", "ui_left", "ui_up"] else 1
		bind(action, event)
		InputMap.action_set_deadzone(action, .3 if action == "shoot" else STICK_DEADZONE)

func bind(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed or event is InputEventJoypadMotion and absf(event.axis_value) > .3:
		using_controller = true
		active_device = event.device
	elif event is InputEventKey and event.pressed or event is InputEventMouseButton and event.pressed:
		using_controller = false

func connection_changed(device: int, connected: bool) -> void:
	if connected:
		active_device = device
		using_controller = true
	elif device == active_device:
		using_controller = false
		active_device = -1
		var scene := get_tree().current_scene
		if scene and scene.has_method("toggle_pause") and not scene.ended and not get_tree().paused:
			scene.toggle_pause()
