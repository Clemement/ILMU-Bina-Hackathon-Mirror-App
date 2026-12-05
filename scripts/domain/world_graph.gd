class_name WorldGraph
extends RefCounted
## TEMP, backend owner to replace. Used only inside MockMirrorService
## (scripts/ui/services/mock_mirror_service.gd); UI code must not reference this class.
## Renderer-independent, user-confirmed world graph (agent.md section 7).
## Suggestions are stored apart from edges and are never rendered as world facts.
## In Phase 0 this lives in memory only; nothing is written to disk.

signal changed

const SCHEMA_VERSION: int = 1
const CATEGORIES: Array[String] = ["situation", "thought", "feeling", "body", "behaviour", "just_drawing", "unknown", "custom"]
## Asset ids: "sculpture" | "shape:<id>" | "symbol:<id>" | "mark" | "signpost" (see ObjectShapes).
## Older bare metaphor ids and "abstract_mark" are read as "symbol:<id>" / "mark".
const MAIN_RADIUS: float = 2.6
const DETACHED_RADIUS: float = 7.0
const SIZE_MIN: float = 0.3
const SIZE_MAX: float = 1.3


class MindNode:
	var id: String = ""
	var stroke_group_id: String = ""
	var label: String = ""  ## "" means no label (null in JSON).
	var category: String = "unknown"
	var status: String = "unconfirmed"
	var source: String = "drawing"
	var asset: String = "mark"
	var size: float = 0.6
	var color: Color = Color("#B8B4C8")
	var color_chosen: bool = false  ## The user chose this colour (else shapes/symbols use a neutral pastel).
	var position: Vector3 = Vector3.ZERO
	var detached: bool = false
	var hidden: bool = false
	var bridge_to_main: bool = false
	var bridge_provenance: String = ""
	var placed_by: String = "generator"
	var user_words: String = ""
	var origin: String = ""  ## Plain provenance key, e.g. "drawing", "symbol", "text", "suggestion".
	var created_this_session: bool = false
	var updated_at: String = ""

	func has_label() -> bool:
		return label.strip_edges() != ""


class MindEdge:
	var id: String = ""
	var from_id: String = ""
	var to_id: String = ""
	var relation: String = "related_to"
	var status: String = "confirmed"
	var provenance: String = "user"


var world_id: String = "w1"
var world_seed: int = 42
var generator_version: int = 1
var nodes: Array[MindNode] = []
var edges: Array[MindEdge] = []
var suggestions: Array[Dictionary] = []
var stroke_groups: Array[Dictionary] = []
var preferences: Dictionary = {}
var _counter: int = 100


func load_json(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("WorldGraph: cannot open " + path)
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		push_error("WorldGraph: invalid JSON in " + path)
		return false
	return from_dict(parsed as Dictionary)


func from_dict(d: Dictionary) -> bool:
	if int(d.get("schema_version", 0)) != SCHEMA_VERSION:
		push_error("WorldGraph: unsupported schema_version")
		return false
	nodes.clear()
	edges.clear()
	suggestions.clear()
	stroke_groups.clear()
	var w: Dictionary = d.get("world", {})
	world_id = str(w.get("id", "w1"))
	world_seed = int(w.get("seed", 42))
	generator_version = int(w.get("generator_version", 1))
	for raw: Variant in d.get("nodes", []):
		if raw is Dictionary:
			nodes.append(_node_from_dict(raw as Dictionary))
	for raw: Variant in d.get("edges", []):
		if raw is Dictionary:
			var rd: Dictionary = raw
			var e := MindEdge.new()
			e.id = str(rd.get("id", ""))
			e.from_id = str(rd.get("from", ""))
			e.to_id = str(rd.get("to", ""))
			e.relation = str(rd.get("relation", "related_to"))
			e.status = str(rd.get("status", "confirmed"))
			e.provenance = str(rd.get("provenance", "user"))
			# Only confirmed edges between existing nodes are accepted into the world.
			if e.status == "confirmed" and node(e.from_id) != null and node(e.to_id) != null:
				edges.append(e)
	for raw: Variant in d.get("suggestions", []):
		if raw is Dictionary:
			suggestions.append((raw as Dictionary).duplicate(true))
	for raw: Variant in d.get("stroke_groups", []):
		if raw is Dictionary:
			stroke_groups.append((raw as Dictionary).duplicate(true))
	preferences = (d.get("preferences", {}) as Dictionary).duplicate(true)
	changed.emit()
	return true


func _node_from_dict(rd: Dictionary) -> MindNode:
	var n := MindNode.new()
	n.id = str(rd.get("id", ""))
	n.stroke_group_id = str(rd.get("stroke_group_id", "")) if rd.get("stroke_group_id") != null else ""
	n.label = str(rd.get("label")) if rd.get("label") != null else ""
	n.category = str(rd.get("category", "unknown"))
	n.status = str(rd.get("status", "unconfirmed"))
	n.source = str(rd.get("source", "drawing"))
	n.user_words = str(rd.get("user_words", n.label)) if rd.get("user_words") != null else n.label
	n.origin = str(rd.get("origin", n.source))
	n.updated_at = str(rd.get("updated_at", ""))
	var v: Dictionary = rd.get("visual", {})
	n.asset = ObjectShapes.normalise_asset(str(v.get("asset", "mark")))
	n.color_chosen = bool(v.get("color_chosen", false))
	n.size = clampf(float(v.get("size", 0.6)), SIZE_MIN, SIZE_MAX)
	n.color = Color.from_string(str(v.get("color", "#B8B4C8")), Color("#B8B4C8"))
	var p: Array = v.get("position", [0, 0, 0])
	if p.size() == 3:
		n.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	n.detached = bool(v.get("detached", false))
	n.hidden = bool(v.get("hidden", false))
	n.bridge_to_main = bool(v.get("bridge_to_main", false))
	n.placed_by = str(v.get("placed_by", "generator"))
	n.position = clamp_position(n.position, n.detached)
	return n


func to_dict() -> Dictionary:
	var out_nodes: Array = []
	for n: MindNode in nodes:
		out_nodes.append({
			"id": n.id,
			"stroke_group_id": n.stroke_group_id if n.stroke_group_id != "" else null,
			"label": n.label if n.has_label() else null,
			"category": n.category,
			"status": n.status,
			"source": n.source,
			"user_words": n.user_words,
			"origin": n.origin,
			"visual": {
				"asset": n.asset, "size": n.size, "color": "#" + n.color.to_html(false), "color_chosen": n.color_chosen,
				"position": [n.position.x, n.position.y, n.position.z],
				"detached": n.detached, "hidden": n.hidden,
				"bridge_to_main": n.bridge_to_main, "placed_by": n.placed_by,
			},
			"updated_at": n.updated_at,
		})
	var out_edges: Array = []
	for e: MindEdge in edges:
		out_edges.append({"id": e.id, "from": e.from_id, "to": e.to_id, "relation": e.relation, "status": e.status, "provenance": e.provenance})
	return {
		"schema_version": SCHEMA_VERSION,
		"world": {"id": world_id, "seed": world_seed, "generator_version": generator_version},
		"nodes": out_nodes,
		"edges": out_edges,
		"suggestions": suggestions.duplicate(true),
		"stroke_groups": stroke_groups.duplicate(true),
		"preferences": preferences.duplicate(true),
	}


func node(id: String) -> MindNode:
	for n: MindNode in nodes:
		if n.id == id:
			return n
	return null


func new_id(prefix: String) -> String:
	_counter += 1
	return "%s%d" % [prefix, _counter]


static func clamp_position(p: Vector3, detached: bool) -> Vector3:
	var flat := Vector2(p.x, p.z)
	var limit := DETACHED_RADIUS if detached else MAIN_RADIUS
	if flat.length() > limit:
		flat = flat.normalized() * limit
	return Vector3(flat.x, clampf(p.y, -0.6, 2.6), flat.y)


func _touch(n: MindNode) -> void:
	n.updated_at = Time.get_datetime_string_from_system(true) + "Z"
	changed.emit()


func add_node(n: MindNode) -> void:
	n.position = clamp_position(n.position, n.detached)
	nodes.append(n)
	_touch(n)


func rename(id: String, text: String) -> void:
	var n := node(id)
	if n == null:
		return
	n.label = text.strip_edges().left(80)
	n.user_words = n.label
	if n.has_label():
		n.status = "confirmed"
	_touch(n)


func set_category(id: String, category: String) -> void:
	var n := node(id)
	if n == null or not CATEGORIES.has(category):
		return
	n.category = category
	if category != "unknown":
		n.status = "confirmed"
	_touch(n)


func move_by(id: String, delta: Vector3) -> void:
	var n := node(id)
	if n == null:
		return
	n.position = clamp_position(n.position + delta, n.detached)
	n.placed_by = "user"
	_touch(n)


func resize_by(id: String, delta: float) -> void:
	var n := node(id)
	if n == null:
		return
	n.size = clampf(n.size + delta, SIZE_MIN, SIZE_MAX)
	_touch(n)


func set_asset(id: String, asset: String) -> void:
	var n := node(id)
	if n == null or not ObjectShapes.is_valid_asset(asset):
		return
	n.asset = asset
	_touch(n)


func set_color(id: String, c: Color) -> void:
	var n := node(id)
	if n == null:
		return
	n.color = c
	n.color_chosen = true
	_touch(n)


func set_hidden(id: String, hidden: bool) -> void:
	var n := node(id)
	if n == null:
		return
	n.hidden = hidden
	_touch(n)


func set_bridge(id: String, on: bool, provenance: String) -> void:
	var n := node(id)
	if n == null:
		return
	n.bridge_to_main = on
	n.bridge_provenance = provenance if on else ""
	_touch(n)


func remove_node(id: String) -> void:
	var keep: Array[MindNode] = []
	for n: MindNode in nodes:
		if n.id != id:
			keep.append(n)
	nodes = keep
	var keep_edges: Array[MindEdge] = []
	for e: MindEdge in edges:
		if e.from_id != id and e.to_id != id:
			keep_edges.append(e)
	edges = keep_edges
	var keep_s: Array[Dictionary] = []
	for s: Dictionary in suggestions:
		if str(s.get("from", "")) != id:
			keep_s.append(s)
	suggestions = keep_s
	changed.emit()


func connect_nodes(a: String, b: String, relation: String = "related_to", provenance: String = "user") -> void:
	if a == b or node(a) == null or node(b) == null:
		return
	for e: MindEdge in edges:
		if (e.from_id == a and e.to_id == b) or (e.from_id == b and e.to_id == a):
			return
	var e := MindEdge.new()
	e.id = new_id("e")
	e.from_id = a
	e.to_id = b
	e.relation = relation
	e.status = "confirmed"
	e.provenance = provenance
	edges.append(e)
	changed.emit()


func disconnect_edge(edge_id: String) -> void:
	var keep: Array[MindEdge] = []
	for e: MindEdge in edges:
		if e.id != edge_id:
			keep.append(e)
	edges = keep
	changed.emit()


func edges_of(id: String) -> Array[MindEdge]:
	var out: Array[MindEdge] = []
	for e: MindEdge in edges:
		if e.from_id == id or e.to_id == id:
			out.append(e)
	return out


func pending_suggestions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in suggestions:
		if str(s.get("status", "")) == "pending" and node(str(s.get("from", ""))) != null:
			out.append(s)
	return out


## Answer: "yes" adds a user-confirmed node + edge; "no" discards; "later" keeps it pending.
func answer_suggestion(suggestion_id: String, answer: String, new_label: String) -> void:
	for s: Dictionary in suggestions:
		if str(s.get("id", "")) != suggestion_id:
			continue
		match answer:
			"yes":
				s["status"] = "accepted"
				var n := MindNode.new()
				n.id = new_id("n")
				n.label = new_label
				n.user_words = new_label
				n.category = "unknown"
				n.status = "confirmed"
				n.source = "user"
				n.origin = "suggestion"
				n.asset = "mark"
				n.size = 0.55
				n.color = Color("#C9C3B6")
				var from := node(str(s.get("from", "")))
				n.position = (from.position if from != null else Vector3.ZERO) + Vector3(0.9, 0, 0.7)
				n.created_this_session = true
				add_node(n)
				connect_nodes(str(s.get("from", "")), n.id, "related_to", "suggestion_accepted_by_user")
			"no":
				s["status"] = "declined"
			_:
				s["status"] = "pending"
		changed.emit()
		return


func delete_session() -> void:
	var keep: Array[MindNode] = []
	for n: MindNode in nodes:
		if not n.created_this_session:
			keep.append(n)
	var removed: Array[String] = []
	for n: MindNode in nodes:
		if n.created_this_session:
			removed.append(n.id)
	for id: String in removed:
		remove_node(id)
	nodes = keep
	changed.emit()


func delete_all() -> void:
	nodes.clear()
	edges.clear()
	suggestions.clear()
	stroke_groups.clear()
	changed.emit()
