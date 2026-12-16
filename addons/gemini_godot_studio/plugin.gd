@tool
extends EditorPlugin

const DockPanelScript = preload("res://addons/gemini_godot_studio/dock_panel.gd")

var dock_panel: Control


func _enter_tree() -> void:
	dock_panel = DockPanelScript.new()
	dock_panel.name = "Gemini Studio"
	dock_panel.setup(self)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock_panel)


func _exit_tree() -> void:
	if is_instance_valid(dock_panel):
		remove_control_from_docks(dock_panel)
		dock_panel.queue_free()
		dock_panel = null
