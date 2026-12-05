class_name DropResolver
extends RefCounted

const PlacedNodeScript := preload("res://scripts/generation/placed_node.gd")
const DescriptionScript := preload("res://scripts/generation/island_world_description.gd")

const CLEARANCE_EPS: float = 0.001
const BOUND_EPS: float = 0.0005


static func resolve_drop_position(
	drop_pos: Vector2,
	moving_radius: float,
	other_nodes: Array,
	placement_radius: float = 12.0
) -> Vector2:
	var m_radius: float = maxf(moving_radius, 0.0)
	var max_r: float = maxf(placement_radius - m_radius, 0.0)
	var safe_max_r: float = maxf(max_r - BOUND_EPS, 0.0)

	var obstacles: Array[Dictionary] = _normalize_obstacles(other_nodes, m_radius)

	# 1. Exact optimum when clamped drop_pos does not overlap any obstacle
	var clamped: Vector2 = _clamp_to_disk(drop_pos, safe_max_r)
	if _is_valid_against_obstacles(clamped, max_r, obstacles):
		return clamped

	# 2. Analytical boundary candidates:
	#    Every global minimizer of |p - drop_pos| on D(0, max_r) \ Union open_D(c_i, R_i)
	#    lies on a radial projection onto an obstacle circle, a circle-circle intersection,
	#    or a circle-boundary intersection.
	var candidates: Array[Vector2] = []
	var count: int = obstacles.size()

	for i: int in range(count):
		var ci: Vector2 = obstacles[i]["center"] as Vector2
		var ri_clear: float = float(obstacles[i]["clear_radius"])
		var delta: Vector2 = drop_pos - ci
		var d_len: float = delta.length()
		if d_len > 0.0001:
			var dir: Vector2 = delta / d_len
			candidates.append(ci + dir * ri_clear)
			candidates.append(ci - dir * ri_clear)
		else:
			# Dropped exactly on obstacle center: every direction has equal distance ri_clear
			for step: int in range(36):
				var ang: float = (float(step) / 36.0) * TAU
				candidates.append(ci + Vector2(cos(ang), sin(ang)) * ri_clear)

		# Intersections between obstacle circle i and outer placement circle (0, safe_max_r)
		var bound_hits: Array[Vector2] = _circle_circle_intersections(ci, ri_clear, Vector2.ZERO, safe_max_r)
		for pt: Vector2 in bound_hits:
			candidates.append(pt)

		# Intersections between obstacle circle i and obstacle circle j
		for j: int in range(i + 1, count):
			var cj: Vector2 = obstacles[j]["center"] as Vector2
			var rj_clear: float = float(obstacles[j]["clear_radius"])
			var pair_hits: Array[Vector2] = _circle_circle_intersections(ci, ri_clear, cj, rj_clear)
			for pt: Vector2 in pair_hits:
				candidates.append(pt)

	var best_pos: Vector2 = clamped
	var best_dist_sq: float = INF
	var found: bool = false

	for cand: Vector2 in candidates:
		if not _is_valid_against_obstacles(cand, max_r, obstacles):
			continue
		var d_sq: float = cand.distance_squared_to(drop_pos)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_pos = cand
			found = true

	if found:
		return best_pos

	# 3. Deterministic dense polar fallback if degenerate/heavily crowded
	var ring_steps: int = 24
	var angle_steps: int = 72
	for r_step: int in range(ring_steps + 1):
		var rad: float = (float(r_step) / float(ring_steps)) * safe_max_r
		var steps_here: int = 1 if r_step == 0 else angle_steps
		for a_step: int in range(steps_here):
			var ang: float = (float(a_step) / float(steps_here)) * TAU
			var probe: Vector2 = Vector2(cos(ang) * rad, sin(ang) * rad)
			if not _is_valid_against_obstacles(probe, max_r, obstacles):
				continue
			var d_sq: float = probe.distance_squared_to(drop_pos)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_pos = probe
				found = true

	return best_pos


static func is_valid_position(
	pos: Vector2,
	moving_radius: float,
	other_nodes: Array,
	placement_radius: float = 12.0
) -> bool:
	var m_radius: float = maxf(moving_radius, 0.0)
	var max_r: float = maxf(placement_radius - m_radius, 0.0)
	var obstacles: Array[Dictionary] = _normalize_obstacles(other_nodes, m_radius)
	return _is_valid_against_obstacles(pos, max_r, obstacles)


static func extract_obstacles_from_description(
	desc: DescriptionScript,
	exclude_node_id: String = ""
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if desc == null:
		return out
	for pn: PlacedNodeScript in desc.placed_nodes:
		if not exclude_node_id.is_empty() and pn.node_id == exclude_node_id:
			continue
		out.append({
			"node_id": pn.node_id,
			"position": pn.position,
			"radius": pn.radius,
		})
	return out


static func _normalize_obstacles(other_nodes: Array, moving_radius: float) -> Array[Dictionary]:
	var obstacles: Array[Dictionary] = []
	for item: Variant in other_nodes:
		var pos: Vector2 = Vector2.ZERO
		var rad: float = 0.0
		if item is PlacedNodeScript:
			var pn: PlacedNodeScript = item as PlacedNodeScript
			pos = pn.position
			rad = pn.radius
		elif item is Dictionary:
			var d: Dictionary = item as Dictionary
			var p_var: Variant = d.get("position", Vector2.ZERO)
			if p_var is Vector2:
				pos = p_var as Vector2
			rad = maxf(float(d.get("radius", 0.0)), 0.0)
		else:
			continue
		var min_sep: float = moving_radius + rad
		obstacles.append({
			"center": pos,
			"min_radius": min_sep,
			"clear_radius": min_sep + CLEARANCE_EPS,
		})
	return obstacles


static func _clamp_to_disk(pos: Vector2, max_r: float) -> Vector2:
	var length: float = pos.length()
	if length > max_r and length > 0.0001:
		return pos * (max_r / length)
	return pos


static func _is_valid_against_obstacles(pos: Vector2, max_r: float, obstacles: Array[Dictionary]) -> bool:
	if pos.length() > max_r + 0.0001:
		return false
	for obs: Dictionary in obstacles:
		var center: Vector2 = obs["center"] as Vector2
		var min_r: float = float(obs["min_radius"])
		if pos.distance_to(center) < min_r - 0.0001:
			return false
	return true


static func _circle_circle_intersections(c0: Vector2, r0: float, c1: Vector2, r1: float) -> Array[Vector2]:
	var hits: Array[Vector2] = []
	if r0 <= 0.0 or r1 <= 0.0:
		return hits
	var delta: Vector2 = c1 - c0
	var d: float = delta.length()
	if d < 0.00001:
		return hits
	if d > r0 + r1 + 0.0001 or d < absf(r0 - r1) - 0.0001:
		return hits

	var a: float = (r0 * r0 - r1 * r1 + d * d) / (2.0 * d)
	var h_sq: float = maxf(r0 * r0 - a * a, 0.0)
	var h: float = sqrt(h_sq)
	var unit: Vector2 = delta / d
	var mid: Vector2 = c0 + unit * a
	var perp: Vector2 = Vector2(-unit.y, unit.x)

	hits.append(mid + perp * h)
	if h > 0.00001:
		hits.append(mid - perp * h)
	return hits
