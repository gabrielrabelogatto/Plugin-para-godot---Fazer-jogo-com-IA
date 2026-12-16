@tool
extends EditorPlugin

const DockPanelScript = preload("res://addons/gemini_godot_studio/dock_panel.gd")

var panel: Control


func _enter_tree() -> void:
	panel = DockPanelScript.new()
	panel.name = "GeminiStudioPanel"
	panel.setup(self)
	add_control_to_bottom_panel(panel, "⚡ Gemini Studio")
	make_bottom_panel_item_visible(panel)


func _exit_tree() -> void:
	if is_instance_valid(panel):
		remove_control_from_bottom_panel(panel)
		panel.queue_free()
		panel = null
