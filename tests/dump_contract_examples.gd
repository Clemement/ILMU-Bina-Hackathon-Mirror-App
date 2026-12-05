extends SceneTree
## Prints real example payloads from MockMirrorService (used to write docs/frontend-backend-contract.md).
## Run: godot --headless --path . --script res://tests/dump_contract_examples.gd


func show(name: String, v: Variant) -> void:
	print("### ", name)
	print(JSON.stringify(v, "  ", false))


func _init() -> void:
	var s := MockMirrorService.new()
	show("get_world", s.get_world())
	show("get_node(n3)", s.get_node("n3"))
	show("get_node(unknown)", s.get_node("nope"))
	show("get_provenance(n1)", s.get_provenance("n1"))
	show("get_categories", s.get_categories())
	show("get_metaphor_palette", s.get_metaphor_palette())
	show("list_pending_suggestions", s.list_pending_suggestions())
	show("suggest_stroke_group", s.suggest_stroke_group({"points": [[0.12, 0.52], [0.14, 0.56]], "t_ms": [0, 16], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": ""}, [{"id": 2, "bounds": [0.1, 0.5, 0.05, 0.05]}], 1.6))
	show("create_node_from_clarification", s.create_node_from_clarification({"source": "drawing", "choice": "feeling", "words": "Tired", "stroke_group": {"id": "g2", "strokes": [{"points": [[0.4, 0.4], [0.45, 0.42]], "t_ms": [0.0, 16.0], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": ""}]}}))
	show("create_node_from_clarification(skip)", s.create_node_from_clarification({"source": "drawing", "choice": "skip"}))
	show("rename_node", s.rename_node("n4", "Racing thoughts"))
	show("set_node_category", s.set_node_category("n4", "thought"))
	show("move_node", s.move_node("n3", [0.35, 0, 0]))
	show("resize_node", s.resize_node("n3", 0.1))
	show("set_node_style", s.set_node_style("n3", {"asset": "wall", "color": "#A9C2A0"}))
	show("set_node_hidden", s.set_node_hidden("n2", true))
	show("connect_nodes", s.connect_nodes("n3", "n4", "related_to"))
	show("get_edges_of(n3)", s.get_edges_of("n3"))
	var eid := str(s.get_edges_of("n3")[0].id)
	show("disconnect_edge", s.disconnect_edge(eid))
	show("set_bridge", s.set_bridge("n1", true, "explore:kip_weekend:ask"))
	show("set_bridge(not detached)", s.set_bridge("n3", true, "x"))
	show("answer_suggestion(yes)", s.answer_suggestion("s1", "yes"))
	show("get_story_for(n1)", s.get_story_for("n1"))
	show("get_story_for(n4 unconfirmed)", s.get_story_for("n2x"))
	show("get_outcome(kip_weekend, ask)", s.get_outcome("kip_weekend", "ask"))
	show("record_real_world_step", s.record_real_world_step("write"))
	show("get_preferences", s.get_preferences())
	show("set_preference", s.set_preference("reduced_motion", true))
	show("remove_node", s.remove_node("n3"))
	show("delete_session", s.delete_session())
	show("delete_all_data", s.delete_all_data())
	quit()
