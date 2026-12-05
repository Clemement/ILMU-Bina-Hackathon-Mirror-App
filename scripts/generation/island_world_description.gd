class_name IslandWorldDescription
extends RefCounted

const PlacedNodeScript := preload("res://scripts/generation/placed_node.gd")
const PlacedEdgeScript := preload("res://scripts/generation/placed_edge.gd")

var world_seed: int = 1
var generator_version: int = 1
var placed_nodes: Array[PlacedNodeScript] = []
var placed_edges: Array[PlacedEdgeScript] = []
var base_island_params: Dictionary = {}


func find_placed_node(node_id: String) -> PlacedNodeScript:
	for pn: PlacedNodeScript in placed_nodes:
		if pn.node_id == node_id:
			return pn
	return null


func to_canonical_dict() -> Dictionary:
	var nodes_arr: Array[Dictionary] = []
	for pn: PlacedNodeScript in placed_nodes:
		nodes_arr.append(pn.to_canonical_dict())
	var edges_arr: Array[Dictionary] = []
	for pe: PlacedEdgeScript in placed_edges:
		edges_arr.append(pe.to_canonical_dict())
	return {
		"world_seed": world_seed,
		"generator_version": generator_version,
		"base_island_params": base_island_params.duplicate(true),
		"placed_nodes": nodes_arr,
		"placed_edges": edges_arr,
	}
