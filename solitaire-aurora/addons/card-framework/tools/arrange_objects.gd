@tool
extends EditorScript
## Tool script to arrange selected objects evenly in a row or column.
## Run via Script > Run (Ctrl+Shift+X) with objects selected in the editor.
##
## Usage:
## 1. Select multiple Node2D/Control objects in the scene
## 2. Open this script in the editor
## 3. Adjust parameters below as needed
## 4. Run script via Script > Run


## ============== PARAMETERS - ADJUST THESE ==============

## Direction to arrange objects
enum ArrangeDirection { HORIZONTAL, VERTICAL }
const DIRECTION: ArrangeDirection = ArrangeDirection.HORIZONTAL

## Gap between objects (in pixels)
const GAP: float = 12

## Size of each object (width for horizontal, height for vertical)
## Set to 0 to auto-detect from first selected object
const OBJECT_SIZE: float = 144.0

## Starting position (uses first selected object's position if not specified)
## Set to Vector2.INF to use first object's position
const START_POSITION: Vector2 = Vector2.INF

## Whether to sort objects by their current position before arranging
const SORT_BY_POSITION: bool = true

## ========================================================


func _run() -> void:
	var editor_interface = get_editor_interface()
	var selection = editor_interface.get_selection()
	var selected_nodes = selection.get_selected_nodes()

	if selected_nodes.is_empty():
		push_error("ArrangeObjects: No objects selected! Select Node2D or Control nodes first.")
		return

	if selected_nodes.size() < 2:
		push_error("ArrangeObjects: Select at least 2 objects to arrange.")
		return

	# Filter to only Node2D and Control nodes (things with position)
	var valid_nodes: Array = []
	for node in selected_nodes:
		if node is Node2D or node is Control:
			valid_nodes.append(node)
		else:
			push_warning("ArrangeObjects: Skipping '%s' - not a Node2D or Control" % node.name)

	if valid_nodes.size() < 2:
		push_error("ArrangeObjects: Need at least 2 Node2D/Control nodes to arrange.")
		return

	# Sort by position if enabled
	if SORT_BY_POSITION:
		if DIRECTION == ArrangeDirection.HORIZONTAL:
			valid_nodes.sort_custom(func(a, b): return _get_position(a).x < _get_position(b).x)
		else:
			valid_nodes.sort_custom(func(a, b): return _get_position(a).y < _get_position(b).y)

	# Determine object size
	var obj_size: float = OBJECT_SIZE
	if obj_size <= 0:
		obj_size = _detect_object_size(valid_nodes[0])
		# print("ArrangeObjects: Auto-detected object size: %.1f" % obj_size)

	# Determine starting position
	var start_pos: Vector2 = START_POSITION
	if start_pos == Vector2.INF:
		start_pos = _get_position(valid_nodes[0])

	# Calculate step (object size + gap)
	var step: float = obj_size + GAP

	# Arrange objects
	var undo_redo = editor_interface.get_editor_undo_redo()
	undo_redo.create_action("Arrange Objects")

	for i in range(valid_nodes.size()):
		var node = valid_nodes[i]
		var new_pos: Vector2

		if DIRECTION == ArrangeDirection.HORIZONTAL:
			new_pos = Vector2(start_pos.x + i * step, start_pos.y)
		else:
			new_pos = Vector2(start_pos.x, start_pos.y + i * step)

		var old_pos = _get_position(node)

		if node is Node2D:
			undo_redo.add_do_property(node, "position", new_pos)
			undo_redo.add_undo_property(node, "position", old_pos)
		else:  # Control
			undo_redo.add_do_property(node, "position", new_pos)
			undo_redo.add_undo_property(node, "position", old_pos)

	undo_redo.commit_action()

	# print("ArrangeObjects: Arranged %d objects with gap=%.1f, size=%.1f, direction=%s" % [
	#	valid_nodes.size(),
	#	GAP,
	#	obj_size,
	#	"HORIZONTAL" if DIRECTION == ArrangeDirection.HORIZONTAL else "VERTICAL"
	#])


func _get_position(node: Node) -> Vector2:
	if node is Node2D:
		return node.position
	elif node is Control:
		return node.position
	return Vector2.ZERO


func _detect_object_size(node: Node) -> float:
	# Try to get size from various sources

	# For Control nodes
	if node is Control:
		var control = node as Control
		if DIRECTION == ArrangeDirection.HORIZONTAL:
			return control.size.x if control.size.x > 0 else 100.0
		else:
			return control.size.y if control.size.y > 0 else 100.0

	# For Sprite2D
	if node is Sprite2D:
		var sprite = node as Sprite2D
		if sprite.texture:
			var tex_size = sprite.texture.get_size() * sprite.scale
			if DIRECTION == ArrangeDirection.HORIZONTAL:
				return tex_size.x
			else:
				return tex_size.y

	# For Node2D with children that might have size
	if node is Node2D:
		# Try to find a TextureRect or Sprite2D child
		for child in node.get_children():
			if child is TextureRect and child.texture:
				if DIRECTION == ArrangeDirection.HORIZONTAL:
					return child.size.x
				else:
					return child.size.y
			if child is Sprite2D and child.texture:
				var tex_size = child.texture.get_size() * child.scale
				if DIRECTION == ArrangeDirection.HORIZONTAL:
					return tex_size.x
				else:
					return tex_size.y

	# Default fallback
	push_warning("ArrangeObjects: Could not detect object size, using 100.0")
	return 100.0
