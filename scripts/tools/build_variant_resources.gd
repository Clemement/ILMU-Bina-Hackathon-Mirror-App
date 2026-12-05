extends SceneTree
## Bootstraps the variant resources:
##   assets/ui/themes/variant_{a,b,c,d}.tres          (Godot Theme)
##   scenes/design_lab/presets/variant_{a,b,c,d}.tres (VariantPreset: lighting + palette)
## Run: godot --headless --path . --script res://scripts/tools/build_variant_resources.gd
## Re-running overwrites hand edits made in the editor.


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/ui/themes")
	DirAccess.make_dir_recursive_absolute("res://scenes/design_lab/presets")
	var ok := true
	for id: String in ["a", "b", "c", "d"]:
		var theme_path := "res://assets/ui/themes/variant_%s.tres" % id
		var preset_path := "res://scenes/design_lab/presets/variant_%s.tres" % id
		var e1 := ResourceSaver.save(ThemeFactory.build(id), theme_path)
		var e2 := ResourceSaver.save(VariantPreset.make(id), preset_path)
		print("saved %s -> %s, %s -> %s" % [theme_path, error_string(e1), preset_path, error_string(e2)])
		ok = ok and e1 == OK and e2 == OK
	quit(0 if ok else 1)
