@tool
class_name GeminiGameCopier
extends RefCounted

## Gera um snapshot compacto e leve do projeto Godot 4 inteiro
## (Árvore da cena aberta + lista de cenas/assets + scripts .gd)
## pronto para colar no chat do Gemini!

static func build_snapshot(
	plugin: EditorPlugin,
	include_scene_tree: bool = true,
	include_scripts: bool = true,
	include_assets: bool = true,
	compact_scripts: bool = false
) -> String:
	var out := PackedStringArray()
	var proj_name: String = ProjectSettings.get_setting("application/config/name", "ProjetoGodot")
	out.append("=== GODOT PROJECT SNAPSHOT: %s ===" % proj_name)
	out.append("")

	var ei := plugin.get_editor_interface()

	if include_scene_tree:
		var root := ei.get_edited_scene_root()
		out.append("[SCENE_TREE]")
		if root == null:
			out.append("(Nenhuma cena aberta no editor)")
		else:
			out.append("SceneFile: %s" % root.scene_file_path)
			_dump_node(root, 0, out)
		out.append("")

	var all_files: Array[String] = []
	_scan_dir("res://", all_files)
	all_files.sort()

	if include_assets:
		out.append("[FILES_AND_ASSETS]")
		for p in all_files:
			if not p.ends_with(".gd"):
				out.append("- %s" % p)
		out.append("")

	if include_scripts:
		out.append("[SCRIPTS]")
		for p in all_files:
			if p.ends_with(".gd"):
				var content := FileAccess.get_file_as_string(p)
				out.append("--- %s ---" % p)
				if compact_scripts:
					out.append(_compact_gd(content))
				else:
					out.append(content.strip_edges())
				out.append("")

	out.append("=== END SNAPSHOT ===")
	return "\n".join(out)


static func _dump_node(node: Node, depth: int, out: PackedStringArray) -> void:
	var indent := "  ".repeat(depth)
	var extras := PackedStringArray()
	if node is Node2D:
		var pos: Vector2 = node.position
		extras.append("pos=%d,%d" % [roundi(pos.x), roundi(pos.y)])
	elif node is Control:
		extras.append("pos=%d,%d size=%d,%d" % [
			roundi(node.position.x), roundi(node.position.y),
			roundi(node.size.x), roundi(node.size.y)
		])
	if node.get_script() != null:
		var sp: String = node.get_script().resource_path
		if not sp.is_empty():
			extras.append("script=%s" % sp)
	if "texture" in node and node.get("texture") != null:
		var tp: String = node.get("texture").resource_path
		if not tp.is_empty():
			extras.append("tex=%s" % tp)
	if node.has_meta("gemini_img_var"):
		extras.append("img_var=%s" % str(node.get_meta("gemini_img_var")))
	if "text" in node:
		var t: String = str(node.get("text"))
		if not t.is_empty():
			extras.append("text=\"%s\"" % t.left(40))

	var suffix := (" (" + ", ".join(extras) + ")") if not extras.is_empty() else ""
	out.append("%s- %s [%s]%s" % [indent, node.name, node.get_class(), suffix])

	for child in node.get_children():
		_dump_node(child, depth + 1, out)


static func _scan_dir(dir_path: String, result: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while not name.is_empty():
		if name.begins_with(".") or name == "addons":
			name = d.get_next()
			continue
		var full := dir_path.path_join(name)
		if d.current_is_dir():
			_scan_dir(full, result)
		else:
			if not name.ends_with(".import") and not name.ends_with(".uid"):
				result.append(full)
		name = d.get_next()
	d.list_dir_end()


static func _compact_gd(src: String) -> String:
	var kept := PackedStringArray()
	for line in src.split("\n"):
		var t := line.strip_edges()
		if t.begins_with("extends ") or t.begins_with("class_name ") \
			or t.begins_with("signal ") or t.begins_with("@export") \
			or t.begins_with("var ") or t.begins_with("func "):
			kept.append(line)
	return "\n".join(kept)
