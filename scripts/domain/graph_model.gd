class_name Graph
extends RefCounted

const NodeScript := preload("res://scripts/domain/node_model.gd")
const EdgeScript := preload("res://scripts/domain/edge_model.gd")
const StrokeGroupScript := preload("res://scripts/domain/stroke_group_model.gd")

const CURRENT_SCHEMA_VERSION: int = 3

var schema_version: int = CURRENT_SCHEMA_VERSION
var world_id: String = ""
var world_seed: int = 1
var generator_version: int = 1
var nodes: Array[NodeScript] = []
var edges: Array[EdgeScript] = []
var stroke_groups: Array[StrokeGroupScript] = []
var preferences: Dictionary = {}
var extra_fields: Dictionary = {}
var world_extra_fields: Dictionary = {}


func _init(p_world_seed: int = 1, p_generator_version: int = 1, p_world_id: String = "") -> void:
	world_seed = p_world_seed
	generator_version = p_generator_version
	if p_world_id.is_empty():
		world_id = NodeScript.generate_stable_id("world")
	else:
		world_id = p_world_id


func find_node(node_id: String) -> NodeScript:
	for n: NodeScript in nodes:
		if n.id == node_id:
			return n
	return null


func has_node(node_id: String) -> bool:
	return find_node(node_id) != null


func find_edge(edge_id: String) -> EdgeScript:
	for e: EdgeScript in edges:
		if e.id == edge_id:
			return e
	return null


func has_edge_between(a_id: String, b_id: String) -> bool:
	for e: EdgeScript in edges:
		if e.connects_pair(a_id, b_id):
			return true
	return false


func find_stroke_group(group_id: String) -> StrokeGroupScript:
	for sg: StrokeGroupScript in stroke_groups:
		if sg.id == group_id:
			return sg
	return null


func clone() -> RefCounted:
	var copy: RefCounted = new(world_seed, generator_version, world_id)
	copy.set("schema_version", schema_version)
	var copied_nodes: Array[NodeScript] = []
	for n: NodeScript in nodes:
		copied_nodes.append(n.clone() as NodeScript)
	copy.set("nodes", copied_nodes)
	var copied_edges: Array[EdgeScript] = []
	for e: EdgeScript in edges:
		copied_edges.append(e.clone() as EdgeScript)
	copy.set("edges", copied_edges)
	var copied_groups: Array[StrokeGroupScript] = []
	for sg: StrokeGroupScript in stroke_groups:
		copied_groups.append(sg.clone() as StrokeGroupScript)
	copy.set("stroke_groups", copied_groups)
	copy.set("preferences", preferences.duplicate(true))
	copy.set("extra_fields", extra_fields.duplicate(true))
	copy.set("world_extra_fields", world_extra_fields.duplicate(true))
	return copy
