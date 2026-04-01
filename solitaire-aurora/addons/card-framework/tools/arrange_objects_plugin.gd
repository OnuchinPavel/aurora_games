@tool
extends EditorPlugin
## Editor plugin that adds a dock panel for arranging selected objects.
##
## Installation:
## 1. Go to Project > Project Settings > Plugins
## 2. Enable "Arrange Objects" plugin
##
## Usage:
## 1. Select multiple Node2D/Control objects in the scene
## 2. Configure parameters in the "Arrange" dock (bottom panel)
## 3. Click "Arrange Objects" button


var dock: Control
var gap_spinbox: SpinBox
var size_spinbox: SpinBox
var direction_option: OptionButton
var sort_checkbox: CheckBox
var arrange_button: Button
var status_label: Label


func _get_plugin_name() -> String:
	return "Arrange Objects"


func _enter_tree() -> void:
	dock = _create_dock()
	add_control_to_bottom_panel(dock, "Arrange")


func _exit_tree() -> void:
	if dock:
		remove_control_from_bottom_panel(dock)
		dock.queue_free()


func _create_dock() -> Control:
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Title
	var title = Label.new()
	title.text = "Arrange Selected Objects"
	title.add_theme_font_size_override("font_size", 16)
	vbox.add_child(title)

	# Separator
	vbox.add_child(HSeparator.new())

	# Direction
	var dir_hbox = HBoxContainer.new()
	vbox.add_child(dir_hbox)
	var dir_label = Label.new()
	dir_label.text = "Direction:"
	dir_label.custom_minimum_size.x = 100
	dir_hbox.add_child(dir_label)
	direction_option = OptionButton.new()
	direction_option.add_item("Horizontal", 0)
	direction_option.add_item("Vertical", 1)
	direction_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_hbox.add_child(direction_option)

	# Gap
	var gap_hbox = HBoxContainer.new()
	vbox.add_child(gap_hbox)
	var gap_label = Label.new()
	gap_label.text = "Gap (px):"
	gap_label.custom_minimum_size.x = 100
	gap_hbox.add_child(gap_label)
	gap_spinbox = SpinBox.new()
	gap_spinbox.min_value = 0
	gap_spinbox.max_value = 1000
	gap_spinbox.value = 20
	gap_spinbox.step = 1
	gap_spinbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap_hbox.add_child(gap_spinbox)

	# Object Size
	var size_hbox = HBoxContainer.new()
	vbox.add_child(size_hbox)
	var size_label = Label.new()
	size_label.text = "Object Size:"
	size_label.custom_minimum_size.x = 100
	size_hbox.add_child(size_label)
	size_spinbox = SpinBox.new()
	size_spinbox.min_value = 0
	size_spinbox.max_value = 1000
	size_spinbox.value = 0
	size_spinbox.step = 1
	size_spinbox.suffix = " (0=auto)"
	size_spinbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_hbox.add_child(size_spinbox)

	# Sort checkbox
	var sort_hbox = HBoxContainer.new()
	vbox.add_child(sort_hbox)
	sort_checkbox = CheckBox.new()
	sort_checkbox.text = "Sort by current position before arranging"
	sort_checkbox.button_pressed = true
	sort_hbox.add_child(sort_checkbox)

	# Separator
	vbox.add_child(HSeparator.new())

	# Arrange button
	arrange_button = Button.new()
	arrange_button.text = "Arrange Objects"
	arrange_button.custom_minimum_size.y = 32
	arrange_button.pressed.connect(_on_arrange_pressed)
	vbox.add_child(arrange_button)

	# Status label
	status_label = Label.new()
	status_label.text = "Select objects and click Arrange"
	status_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	vbox.add_child(status_label)

	return panel


func _on_arrange_pressed() -> void:
	var selection = get_editor_interface().get_selection()
	var selected_nodes = selection.get_selected_nodes()

	if selected_nodes.is_empty():
		_set_status("No objects selected!", Color.RED)
		return

	if selected_nodes.size() < 2:
		_set_status("Select at least 2 objects!", Color.RED)
		return

	# Filter valid nodes
	var valid_nodes: Array = []
	for node in selected_nodes:
		if node is Node2D or node is Control:
			valid_nodes.append(node)

	if valid_nodes.size() < 2:
		_set_status("Need at least 2 Node2D/Control nodes!", Color.RED)
		return

	var is_horizontal = direction_option.selected == 0

	# Sort if enabled
	if sort_checkbox.button_pressed:
		if is_horizontal:
			valid_nodes.sort_custom(func(a, b): return _get_pos(a).x < _get_pos(b).x)
		else:
			valid_nodes.sort_custom(func(a, b): return _get_pos(a).y < _get_pos(b).y)

	# Get parameters
	var gap = gap_spinbox.value
	var obj_size = size_spinbox.value

	# Auto-detect size if 0
	if obj_size <= 0:
		obj_size = _detect_size(valid_nodes[0], is_horizontal)

	var step = obj_size + gap
	var start_pos = _get_pos(valid_nodes[0])

	# Use undo/redo for editor integration
	var undo_redo = get_editor_interface().get_editor_undo_redo()
	undo_redo.create_action("Arrange Objects")

	for i in range(valid_nodes.size()):
		var node = valid_nodes[i]
		var old_pos = _get_pos(node)
		var new_pos: Vector2

		if is_horizontal:
			new_pos = Vector2(start_pos.x + i * step, start_pos.y)
		else:
			new_pos = Vector2(start_pos.x, start_pos.y + i * step)

		undo_redo.add_do_property(node, "position", new_pos)
		undo_redo.add_undo_property(node, "position", old_pos)

	undo_redo.commit_action()

	_set_status("Arranged %d objects (size=%.0f, gap=%.0f)" % [valid_nodes.size(), obj_size, gap], Color.GREEN)


func _set_status(text: String, color: Color = Color.WHITE) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", color)


func _get_pos(node: Node) -> Vector2:
	if node is Node2D:
		return node.position
	elif node is Control:
		return node.position
	return Vector2.ZERO


func _detect_size(node: Node, is_horizontal: bool) -> float:
	if node is Control:
		var control = node as Control
		return control.size.x if is_horizontal else control.size.y

	if node is Sprite2D:
		var sprite = node as Sprite2D
		if sprite.texture:
			var tex_size = sprite.texture.get_size() * sprite.scale
			return tex_size.x if is_horizontal else tex_size.y

	if node is Node2D:
		for child in node.get_children():
			if child is TextureRect and child.texture:
				return child.size.x if is_horizontal else child.size.y
			if child is Sprite2D and child.texture:
				var tex_size = child.texture.get_size() * child.scale
				return tex_size.x if is_horizontal else tex_size.y

	return 100.0
