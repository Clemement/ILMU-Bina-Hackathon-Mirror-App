class_name IslandGenerator
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const NodeScript := preload("res://scripts/domain/node_model.gd")
const EdgeScript := preload("res://scripts/domain/edge_model.gd")
const GraphScript := preload("res://scripts/domain/graph_model.gd")
const PlacedNodeScript := preload("res://scripts/generation/placed_node.gd")
const PlacedEdgeScript := preload("res://scripts/generation/placed_edge.gd")
const DescriptionScript := preload("res://scripts/generation/island_world_description.gd")
const PaletteScript := preload("res://scripts/generation/metaphor_palette.gd")

const CURRENT_GENERATOR_VERSION: int = 1
const MAX_DISPLAY_NODES: int = 12
const PLACEMENT_RADIUS: float = 12.0
const ISLAND_TOP_RADIUS: float = 14.0
const ISLAND_DEPTH: float = 6.5
const BASE_OBJECT_RADIUS: float = 0.85
const MIN_SEPARATION_GAP: float = 0.15
const MAX_RELAX_ITERS: int = 64

var _palette: PaletteScript = null
var _palette_path: String = PaletteScript.DEFAULT_PALETTE_PATH


func _init(palette_path: String = PaletteScript.DEFAULT_PALETTE_PATH) -> void:
	_palette_path = palette_path
	_palette = PaletteScript.new()


static func fnv1a_32(text: String) -> int:
	var h: int = 2166136261
	var bytes: PackedByteArray = text.to_utf8_buffer()
	for b: int in bytes:
		h = (h ^ int(b)) & 0xffffffff
		h = (h * 16777619) & 0xffffffff
	return h


static func derive_node_seed(world_seed: int, stable_id: String) -> int:
	var ws: int = world_seed & 0xffffffff
	var id_hash: int = fnv1a_32(stable_id)
	var mixed: int = ((ws * 16777619) & 0xffffffff) ^ ((id_hash * 1103515245) & 0xffffffff)
	mixed = ((mixed ^ (mixed >> 15)) * 16777619) & 0xffffffff
	mixed = ((mixed ^ (mixed >> 13)) * 1103515245) & 0xffffffff
	mixed = (mixed ^ (mixed >> 16)) & 0x7fffffff
	return mixed if mixed != 0 else 1


func compute_initial_position(world_seed: int, node: NodeScript) -> Vector2:
	var node_seed: int = derive_node_seed(world_seed, node.id)
	var size_scale: float = _compute_default_scale(node)
	var radius: float = BASE_OBJECT_RADIUS * size_scale
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = node_seed
	var angle: float = rng.randf_range(0.0, TAU)
	var max_dist: float = maxf(PLACEMENT_RADIUS - radius - 0.1, 0.0)
	var radial: float = sqrt(rng.randf()) * max_dist
	return Vector2(cos(angle) * radial, sin(angle) * radial)


func generate(
	graph: GraphScript,
	world_seed: int,
	generator_version: int = CURRENT_GENERATOR_VERSION,
	overrides: Dictionary = {}
) -> ResultScript:
	if graph == null:
		return ResultScript.failure("Cannot generate world from a null graph.", "null_graph") as ResultScript

	if generator_version != CURRENT_GENERATOR_VERSION:
		return ResultScript.failure(
			"Unsupported generator version: %d." % generator_version,
			"unsupported_generator_version"
		) as ResultScript

	if not _palette.is_loaded():
		var load_res: ResultScript = _palette.load_from_file(_palette_path)
		if load_res.is_err():
			return ResultScript.failure(load_res.error_message, load_res.error_code) as ResultScript

	var desc: DescriptionScript = DescriptionScript.new()
	desc.world_seed = world_seed
	desc.generator_version = generator_version
	desc.base_island_params = _build_base_island_params(world_seed, generator_version)

	# Empty graph -> valid empty world description (Requirement 6.2)
	if graph.nodes.is_empty():
		return ResultScript.success(desc) as ResultScript

	# 1. Select top 12 non-hidden nodes by descending importance, ascending stable ID tie-break (Req 6.5, 6.6)
	var selected: Array[NodeScript] = _select_display_nodes(graph.nodes)
	if selected.is_empty():
		return ResultScript.success(desc) as ResultScript

	# 2. Sort selected nodes by ascending stable ID for deterministic processing order
	selected.sort_custom(func(a: NodeScript, b: NodeScript) -> bool: return a.id < b.id)

	# 3. Build initial placements using per-node local RNG seeded strictly by Node_Seed
	var placed_list: Array[PlacedNodeScript] = []
	var selected_id_set: Dictionary = {}
	for node: NodeScript in selected:
		selected_id_set[node.id] = true
		var pn: PlacedNodeScript = _create_initial_placed_node(node, world_seed, overrides)
		placed_list.append(pn)

	# 4. Deterministic conflict resolution (only touches overlapping nodes; locked overrides never moved)
	_resolve_overlaps(placed_list)

	desc.placed_nodes = placed_list

	# 5. Collect confirmed edges whose endpoints are both displayed, sorted deterministically
	var edge_list: Array[PlacedEdgeScript] = []
	for e: EdgeScript in graph.edges:
		if selected_id_set.has(e.from_id) and selected_id_set.has(e.to_id):
			edge_list.append(PlacedEdgeScript.new(e.id, e.from_id, e.to_id))
	edge_list.sort_custom(func(a: PlacedEdgeScript, b: PlacedEdgeScript) -> bool: return a.edge_id < b.edge_id)
	desc.placed_edges = edge_list

	return ResultScript.success(desc) as ResultScript


func _select_display_nodes(all_nodes: Array[NodeScript]) -> Array[NodeScript]:
	var visible: Array[NodeScript] = []
	for n: NodeScript in all_nodes:
		if not n.hidden:
			visible.append(n)
	visible.sort_custom(func(a: NodeScript, b: NodeScript) -> bool:
		if a.importance != b.importance:
			return a.importance > b.importance
		return a.id < b.id
	)
	var limit: int = mini(visible.size(), MAX_DISPLAY_NODES)
	var out: Array[NodeScript] = []
	for i: int in range(limit):
		out.append(visible[i])
	return out


func _compute_default_scale(node: NodeScript) -> float:
	return clampf(0.8 + 0.15 * float(node.importance - 1), NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)


func _create_initial_placed_node(
	node: NodeScript,
	world_seed: int,
	overrides: Dictionary
) -> PlacedNodeScript:
	var pn: PlacedNodeScript = PlacedNodeScript.new()
	pn.node_id = node.id
	pn.node_seed = derive_node_seed(world_seed, node.id)
	pn.label = node.label
	pn.meaning_state = node.meaning_state

	var ov: Dictionary = {}
	if overrides.has(node.id) and overrides[node.id] is Dictionary:
		ov = overrides[node.id] as Dictionary

	# Size scale (override or deterministic from Teen-set importance)
	if ov.has("size_scale"):
		pn.size_scale = clampf(float(ov["size_scale"]), NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	elif bool(node.overrides.get("size", false)):
		pn.size_scale = clampf(node.size_scale, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	else:
		pn.size_scale = _compute_default_scale(node)
	pn.radius = BASE_OBJECT_RADIUS * pn.size_scale

	# Style override
	var has_style_ov: bool = ov.has("style_id") or bool(node.overrides.get("style", false))
	if ov.has("style_id"):
		pn.style_id = clampi(int(ov["style_id"]), NodeScript.MIN_STYLE_ID, NodeScript.MAX_STYLE_ID)
	elif has_style_ov:
		pn.style_id = clampi(node.style_id, NodeScript.MIN_STYLE_ID, NodeScript.MAX_STYLE_ID)
	else:
		pn.style_id = 0

	# Appearance from metaphors.json
	var appearance: Dictionary = _palette.select_appearance(
		pn.node_seed,
		not node.label.is_empty(),
		node.importance,
		node.meaning_state,
		pn.style_id,
		has_style_ov
	)
	pn.asset_id = str(appearance["asset_id"])
	pn.color_hex = str(appearance["color_hex"])

	# Initial position from Node_Seed or locked Override
	if ov.has("position") and ov["position"] is Vector2:
		pn.position = ov["position"] as Vector2
		pn.position_overridden = true
	elif bool(node.overrides.get("position", false)):
		pn.position = node.position
		pn.position_overridden = true
	else:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = pn.node_seed
		var angle: float = rng.randf_range(0.0, TAU)
		var max_dist: float = maxf(PLACEMENT_RADIUS - pn.radius - 0.1, 0.0)
		var radial: float = sqrt(rng.randf()) * max_dist
		pn.position = Vector2(cos(angle) * radial, sin(angle) * radial)
		pn.position_overridden = false

	# Always enforce island placement bounds (Req 6.7 / Property 19)
	pn.position = _clamp_to_bounds(pn.position, pn.radius)

	return pn


func _resolve_overlaps(placed_list: Array[PlacedNodeScript]) -> void:
	var count: int = placed_list.size()
	if count <= 1:
		return

	# Iterative pairwise relaxation: only overlapping pairs are perturbed
	for _iter: int in range(MAX_RELAX_ITERS):
		var moved_any: bool = false
		for i: int in range(count):
			var a: PlacedNodeScript = placed_list[i]
			for j: int in range(i + 1, count):
				var b: PlacedNodeScript = placed_list[j]
				var hard_min: float = a.radius + b.radius
				var min_dist: float = hard_min + MIN_SEPARATION_GAP
				var delta: Vector2 = b.position - a.position
				var dist: float = delta.length()
				if a.position_overridden and b.position_overridden:
					# Non-overlapping overrides stay completely untouched; only resolve true overlap
					if dist >= hard_min:
						continue
				elif dist >= min_dist:
					continue

				moved_any = true
				var dir: Vector2 = Vector2.RIGHT
				if dist > 0.0001:
					dir = delta / dist
				else:
					var angle: float = fmod(float(b.node_seed % 3600) * 0.1, 360.0) * PI / 180.0
					dir = Vector2(cos(angle), sin(angle))

				var target_dist: float = (hard_min + 0.02) if (a.position_overridden and b.position_overridden) else (min_dist + 0.01)
				var overlap: float = target_dist - dist
				if a.position_overridden and b.position_overridden:
					b.position = _clamp_to_bounds(b.position + dir * overlap, b.radius)
				elif a.position_overridden:
					b.position = _clamp_to_bounds(b.position + dir * overlap, b.radius)
				elif b.position_overridden:
					a.position = _clamp_to_bounds(a.position - dir * overlap, a.radius)
				else:
					var half: float = overlap * 0.5
					a.position = _clamp_to_bounds(a.position - dir * half, a.radius)
					b.position = _clamp_to_bounds(b.position + dir * half, b.radius)
		if not moved_any:
			return

	# Deterministic fallback ring search ONLY for any node still overlapping
	for i: int in range(count):
		var candidate: PlacedNodeScript = placed_list[i]
		if not _overlaps_any(candidate, placed_list, i):
			continue
		candidate.position = _find_nearest_free_spot(candidate, placed_list, i)


func _overlaps_any(target: PlacedNodeScript, all_nodes: Array[PlacedNodeScript], skip_idx: int) -> bool:
	for k: int in range(all_nodes.size()):
		if k == skip_idx:
			continue
		var other: PlacedNodeScript = all_nodes[k]
		var required: float = target.radius + other.radius
		if not (target.position_overridden and other.position_overridden):
			required += MIN_SEPARATION_GAP * 0.5
		if target.position.distance_to(other.position) < required:
			return true
	return false


func _find_nearest_free_spot(target: PlacedNodeScript, all_nodes: Array[PlacedNodeScript], skip_idx: int) -> Vector2:
	var pass_one: Dictionary = _search_free_spot_grid(target, all_nodes, skip_idx, 16, 36, MIN_SEPARATION_GAP)
	if bool(pass_one["found"]):
		return pass_one["pos"] as Vector2
	var pass_two: Dictionary = _search_free_spot_grid(target, all_nodes, skip_idx, 24, 72, 0.01)
	if bool(pass_two["found"]):
		return pass_two["pos"] as Vector2
	return _clamp_to_bounds(target.position, target.radius)


func _search_free_spot_grid(
	target: PlacedNodeScript,
	all_nodes: Array[PlacedNodeScript],
	skip_idx: int,
	ring_steps: int,
	angle_steps: int,
	gap: float
) -> Dictionary:
	var max_r: float = maxf(PLACEMENT_RADIUS - target.radius - 0.02, 0.0)
	var best_pos: Vector2 = _clamp_to_bounds(target.position, target.radius)
	var best_dist_sq: float = INF
	var found: bool = false

	for r_step: int in range(ring_steps + 1):
		var rad: float = (float(r_step) / float(ring_steps)) * max_r
		var steps_here: int = 1 if r_step == 0 else angle_steps
		for a_step: int in range(steps_here):
			var ang: float = (float(a_step) / float(steps_here)) * TAU
			var probe: Vector2 = Vector2(cos(ang) * rad, sin(ang) * rad)
			var clear: bool = true
			for k: int in range(all_nodes.size()):
				if k == skip_idx:
					continue
				var other: PlacedNodeScript = all_nodes[k]
				if probe.distance_to(other.position) < target.radius + other.radius + gap:
					clear = false
					break
			if clear:
				var d_sq: float = probe.distance_squared_to(target.position)
				if d_sq < best_dist_sq:
					best_dist_sq = d_sq
					best_pos = probe
					found = true
	return {"found": found, "pos": best_pos}


func _clamp_to_bounds(pos: Vector2, radius: float) -> Vector2:
	var max_dist: float = maxf(PLACEMENT_RADIUS - radius, 0.0)
	var len_val: float = pos.length()
	if len_val > max_dist and len_val > 0.0001:
		return pos * (max_dist / len_val)
	return pos


func _build_base_island_params(world_seed: int, generator_version: int) -> Dictionary:
	return {
		"world_seed": world_seed,
		"generator_version": generator_version,
		"placement_radius": PLACEMENT_RADIUS,
		"island_top_radius": ISLAND_TOP_RADIUS,
		"island_depth": ISLAND_DEPTH,
		"top_ring_count": 4,
		"radial_segments": 24,
		"height_noise_seed": derive_node_seed(world_seed, "__base_island__"),
	}
