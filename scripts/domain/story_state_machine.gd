class_name StoryStateMachine
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const StoryScript := preload("res://scripts/domain/story_model.gd")
const StorySceneScript := preload("res://scripts/domain/story_scene.gd")
const StoryChoiceScript := preload("res://scripts/domain/story_choice.gd")

const PHASE_IDLE: String = "idle"
const PHASE_SCENE: String = "scene"
const PHASE_VIGNETTE: String = "vignette"
const PHASE_EXITED: String = "exited"

signal scene_entered(scene: RefCounted)
signal vignette_shown(choice: RefCounted)
signal story_replayed(story: RefCounted)
signal story_exited(story_id: String)

var _story: StoryScript = null
var _current_scene_id: String = ""
var _phase: String = PHASE_IDLE
var _pending_choice: StoryChoiceScript = null


func start(story: StoryScript) -> ResultScript:
	if story == null:
		return ResultScript.failure("Cannot start a null Story.", "null_story") as ResultScript
	var start_scene: StorySceneScript = story.get_starting_scene()
	if start_scene == null:
		return ResultScript.failure("Story starting scene does not exist.", "missing_start_scene") as ResultScript

	_story = story
	_current_scene_id = start_scene.scene_id
	_phase = PHASE_SCENE
	_pending_choice = null
	scene_entered.emit(start_scene)
	return ResultScript.success(start_scene) as ResultScript


func choose(choice_id: String) -> ResultScript:
	if not is_active():
		return ResultScript.failure("No active Story.", "not_active") as ResultScript
	if _phase != PHASE_SCENE:
		return ResultScript.failure("Cannot choose while not displaying a scene.", "invalid_phase") as ResultScript

	var scene: StorySceneScript = get_current_scene()
	if scene == null:
		return ResultScript.failure("Current scene not found.", "missing_scene") as ResultScript
	var choice: StoryChoiceScript = scene.find_choice(choice_id)
	if choice == null:
		return ResultScript.failure("Choice '%s' not found in scene '%s'." % [choice_id, scene.scene_id], "invalid_choice") as ResultScript

	_pending_choice = choice
	_phase = PHASE_VIGNETTE
	vignette_shown.emit(choice)
	return ResultScript.success(choice) as ResultScript


func dismiss_vignette() -> ResultScript:
	if not is_active() or _phase != PHASE_VIGNETTE or _pending_choice == null:
		return ResultScript.failure("No active vignette to dismiss.", "invalid_phase") as ResultScript

	var target: StorySceneScript = _story.find_scene(_pending_choice.target_scene_id)
	if target == null:
		return ResultScript.failure("Target scene '%s' does not exist." % _pending_choice.target_scene_id, "missing_target_scene") as ResultScript

	_current_scene_id = target.scene_id
	_pending_choice = null
	_phase = PHASE_SCENE
	scene_entered.emit(target)
	return ResultScript.success(target) as ResultScript


func replay() -> ResultScript:
	if _story == null:
		return ResultScript.failure("No active Story to replay.", "not_active") as ResultScript
	var start_scene: StorySceneScript = _story.get_starting_scene()
	if start_scene == null:
		return ResultScript.failure("Starting scene not found.", "missing_start_scene") as ResultScript

	_current_scene_id = start_scene.scene_id
	_pending_choice = null
	_phase = PHASE_SCENE
	story_replayed.emit(_story)
	scene_entered.emit(start_scene)
	return ResultScript.success(start_scene) as ResultScript


func exit() -> ResultScript:
	var exited_id: String = _story.story_id if _story != null else ""
	_story = null
	_current_scene_id = ""
	_pending_choice = null
	_phase = PHASE_EXITED
	story_exited.emit(exited_id)
	return ResultScript.success(exited_id) as ResultScript


func serialize_state() -> Dictionary:
	if not is_active():
		return {}
	return {
		"story_id": _story.story_id,
		"current_scene_id": _current_scene_id,
	}


func restore_state(story: StoryScript, state_dict: Dictionary) -> ResultScript:
	if story == null:
		return ResultScript.failure("Story is required to restore state.", "null_story") as ResultScript
	var state_story_id: String = str(state_dict.get("story_id", ""))
	if state_story_id != story.story_id:
		return ResultScript.failure("State story_id does not match Story.", "story_mismatch") as ResultScript
	var scene_id: String = str(state_dict.get("current_scene_id", ""))
	var target: StorySceneScript = story.find_scene(scene_id)
	if target == null:
		return ResultScript.failure("Saved scene '%s' not found in Story." % scene_id, "missing_scene") as ResultScript

	# Req 14.17: Restore exact scene with zero pre-selected choice
	_story = story
	_current_scene_id = target.scene_id
	_pending_choice = null
	_phase = PHASE_SCENE
	scene_entered.emit(target)
	return ResultScript.success(target) as ResultScript


func get_story() -> StoryScript:
	return _story


func get_current_scene() -> StorySceneScript:
	if _story == null or _current_scene_id.is_empty():
		return null
	return _story.find_scene(_current_scene_id)


func get_current_scene_id() -> String:
	return _current_scene_id


func get_phase() -> String:
	return _phase


func get_pending_choice() -> StoryChoiceScript:
	return _pending_choice


func is_active() -> bool:
	return _story != null and (_phase == PHASE_SCENE or _phase == PHASE_VIGNETTE)


func is_at_ending() -> bool:
	var scene: StorySceneScript = get_current_scene()
	return scene != null and scene.is_ending
