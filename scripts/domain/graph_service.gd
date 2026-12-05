class_name GraphService
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const NodeScript := preload("res://scripts/domain/node_model.gd")
const EdgeScript := preload("res://scripts/domain/edge_model.gd")
const StrokeGroupScript := preload("res://scripts/domain/stroke_group_model.gd")
const GraphScript := preload("res://scripts/domain/graph_model.gd")

const MIN_LABEL_LENGTH: int = 1
const MAX_LABEL_LENGTH: int = 60

signal node_added(node: RefCounted)
signal node_changed(node: RefCounted, change_kind: String)
signal node_removed(node_id: String)
signal edge_added(edge: RefCounted)
signal edge_removed(edge_id: String)
signal graph_replaced(graph: RefCounted)

var _graph: GraphScript = null


func _init(initial_graph: GraphScript = null) -> void:
	if initial_graph != null:
		_graph = initial_graph
	else:
		_graph = GraphScript.new()


func get_graph() -> GraphScript:
	return _graph


func replace_graph(new_graph: GraphScript) -> void:
	if new_graph == null:
		_graph = GraphScript.new()
	else:
		_graph = new_graph
	graph_replaced.emit(_graph)


func add_node(
	label: String = "",
	importance: int = NodeScript.DEFAULT_IMPORTANCE,
	source: String = "",
	stroke_group_id: String = "",
	meaning_state: String = NodeScript.MEANING_UNKNOWN,
	explicit_id: String = ""
) -> ResultScript:
	if importance < NodeScript.MIN_IMPORTANCE or importance > NodeScript.MAX_IMPORTANCE:
		return ResultScript.failure("Importance must be an integer between 1 and 5.", "invalid_importance") as ResultScript

	var trimmed_label: String = label.strip_edges()
	if not label.is_empty():
		if trimmed_label.length() < MIN_LABEL_LENGTH or trimmed_label.length() > MAX_LABEL_LENGTH:
			return ResultScript.failure("Label must be 1 to 60 characters.", "invalid_label") as ResultScript

	if not explicit_id.is_empty() and _graph.has_node(explicit_id):
		return ResultScript.failure("A node with this ID already exists.", "duplicate_id") as ResultScript

	var node: NodeScript = NodeScript.new(explicit_id)
	node.label = trimmed_label
	node.importance = importance
	node.source = source
	node.stroke_group_id = stroke_group_id
	node.meaning_state = meaning_state if not meaning_state.is_empty() else NodeScript.MEANING_UNKNOWN
	node.updated_at = _now_iso8601()

	_graph.nodes.append(node)
	if not stroke_group_id.is_empty():
		var sg: StrokeGroupScript = _graph.find_stroke_group(stroke_group_id)
		if sg != null:
			sg.node_id = node.id

	node_added.emit(node)
	return ResultScript.success(node) as ResultScript


func rename_node(node_id: String, new_label: String) -> ResultScript:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	var trimmed: String = new_label.strip_edges()
	if trimmed.length() < MIN_LABEL_LENGTH or trimmed.length() > MAX_LABEL_LENGTH:
		return ResultScript.failure("Label must be 1 to 60 characters.", "invalid_label") as ResultScript

	node.label = trimmed
	if node.source.is_empty():
		node.source = NodeScript.SOURCE_TEEN_LABEL
	node.updated_at = _now_iso8601()
	node_changed.emit(node, "label")
	return ResultScript.success(node) as ResultScript


func move_node(node_id: String, new_position: Vector2) -> ResultScript:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	node.position = new_position
	node.overrides["position"] = true
	node.updated_at = _now_iso8601()
	node_changed.emit(node, "position")
	return ResultScript.success(node) as ResultScript


func resize_node(node_id: String, requested_scale: float) -> ResultScript:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	var clamped: float = clampf(requested_scale, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	node.size_scale = clamped
	node.overrides["size"] = true
	node.updated_at = _now_iso8601()
	node_changed.emit(node, "size")
	return ResultScript.success(node) as ResultScript


func set_importance(node_id: String, importance_value: Variant) -> ResultScript:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	if typeof(importance_value) != TYPE_INT:
		return ResultScript.failure("Importance must be an integer between 1 and 5.", "invalid_importance") as ResultScript

	var imp: int = int(importance_value)
	if imp < NodeScript.MIN_IMPORTANCE or imp > NodeScript.MAX_IMPORTANCE:
		return ResultScript.failure("Importance must be an integer between 1 and 5.", "invalid_importance") as ResultScript

	node.importance = imp
	node.updated_at = _now_iso8601()
	node_changed.emit(node, "importance")
	return ResultScript.success(node) as ResultScript


func set_style(node_id: String, style_id: int) -> ResultScript:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	if style_id < NodeScript.MIN_STYLE_ID or style_id > NodeScript.MAX_STYLE_ID:
		return ResultScript.failure("Style ID must be between 0 and 5.", "invalid_style") as ResultScript

	node.style_id = style_id
	node.overrides["style"] = true
	node.updated_at = _now_iso8601()
	node_changed.emit(node, "style")
	return ResultScript.success(node) as ResultScript


func set_hidden(node_id: String, is_hidden: bool) -> ResultScript:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	node.hidden = is_hidden
	node.updated_at = _now_iso8601()
	node_changed.emit(node, "hidden")
	return ResultScript.success(node) as ResultScript


func hide_node(node_id: String) -> ResultScript:
	return set_hidden(node_id, true)


func set_meaning_state(node_id: String, meaning_state: String) -> ResultScript:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	var trimmed: String = meaning_state.strip_edges()
	if trimmed.is_empty():
		trimmed = NodeScript.MEANING_UNKNOWN

	node.meaning_state = trimmed
	node.updated_at = _now_iso8601()
	node_changed.emit(node, "meaning_state")
	return ResultScript.success(node) as ResultScript


func delete_node(node_id: String) -> ResultScript:
	var remove_idx: int = -1
	for i: int in range(_graph.nodes.size()):
		if _graph.nodes[i].id == node_id:
			remove_idx = i
			break

	if remove_idx == -1:
		return ResultScript.failure("Node not found.", "not_found") as ResultScript

	_graph.nodes.remove_at(remove_idx)

	# Cascade: remove every edge referencing this node
	var removed_edge_ids: Array[String] = []
	var remaining_edges: Array[EdgeScript] = []
	for e: EdgeScript in _graph.edges:
		if e.from_id == node_id or e.to_id == node_id:
			removed_edge_ids.append(e.id)
		else:
			remaining_edges.append(e)
	_graph.edges = remaining_edges

	# Cascade: clear this node's ID from every StrokeGroup
	for sg: StrokeGroupScript in _graph.stroke_groups:
		if sg.node_id == node_id:
			sg.node_id = ""

	for eid: String in removed_edge_ids:
		edge_removed.emit(eid)
	node_removed.emit(node_id)
	return ResultScript.success(node_id) as ResultScript


func connect_nodes(from_id: String, to_id: String, confirmed: bool = false, relation: String = "") -> ResultScript:
	if not confirmed:
		return ResultScript.failure("Connection requires explicit Teen confirmation.", "unconfirmed") as ResultScript

	if from_id == to_id:
		return ResultScript.failure("A node cannot be connected to itself.", "self_loop") as ResultScript

	if not _graph.has_node(from_id) or not _graph.has_node(to_id):
		return ResultScript.failure("Both nodes must exist in the graph.", "missing_node") as ResultScript

	if _graph.has_edge_between(from_id, to_id):
		return ResultScript.failure("These nodes are already connected.", "duplicate_edge") as ResultScript

	var edge: EdgeScript = EdgeScript.new(from_id, to_id, relation)
	_graph.edges.append(edge)
	edge_added.emit(edge)
	return ResultScript.success(edge) as ResultScript


func disconnect_edge(edge_id: String) -> ResultScript:
	for i: int in range(_graph.edges.size()):
		if _graph.edges[i].id == edge_id:
			_graph.edges.remove_at(i)
			edge_removed.emit(edge_id)
			return ResultScript.success(edge_id) as ResultScript
	return ResultScript.failure("Edge not found.", "not_found") as ResultScript


func disconnect_nodes(a_id: String, b_id: String) -> ResultScript:
	for i: int in range(_graph.edges.size()):
		if _graph.edges[i].connects_pair(a_id, b_id):
			var removed_id: String = _graph.edges[i].id
			_graph.edges.remove_at(i)
			edge_removed.emit(removed_id)
			return ResultScript.success(removed_id) as ResultScript
	return ResultScript.failure("Edge not found between specified nodes.", "not_found") as ResultScript


func get_overrides_map() -> Dictionary:
	var result: Dictionary = {}
	for n: NodeScript in _graph.nodes:
		var entry: Dictionary = {}
		if bool(n.overrides.get("position", false)):
			entry["position"] = n.position
		if bool(n.overrides.get("size", false)):
			entry["size_scale"] = n.size_scale
		if bool(n.overrides.get("style", false)):
			entry["style_id"] = n.style_id
		if not entry.is_empty():
			result[n.id] = entry
	return result


func get_node_label(node_id: String) -> String:
	var node: NodeScript = _graph.find_node(node_id)
	if node == null:
		return ""
	return node.label


func get_confirmed_concerns() -> Array[Dictionary]:
	# Pure read-only list of confirmed concern Nodes for Story selection (excludes just_drawing by construction).
	var concerns: Array[Dictionary] = []
	for n: NodeScript in _graph.nodes:
		if n.meaning_state == NodeScript.MEANING_JUST_DRAWING:
			continue
		var note_text: String = ""
		if not n.stroke_group_id.is_empty():
			var sg: StrokeGroupScript = _graph.find_stroke_group(n.stroke_group_id)
			if sg != null:
				note_text = sg.free_text
		concerns.append({
			"node_id": n.id,
			"label": n.label,
			"free_text": note_text,
			"meaning_state": n.meaning_state,
			"importance": n.importance,
			"hidden": n.hidden,
		})
	return concerns


func _now_iso8601() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"
