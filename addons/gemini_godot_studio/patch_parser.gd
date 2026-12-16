@tool
class_name GeminiPatchParser
extends RefCounted

## Linguagem super simples GodotPatch:
##   @img <var_name> "Descrição opcional"
##   @file res://caminho/script.gd
##   ...código...
##   @end
##   @node <Caminho/Do/No> <TipoGodot> [pos=x,y] [scale=x,y] [size=w,h] [text="..."] [color=#HEX] [script=res://...] [img=var] [rect_collider=w,h] [circle_collider=r]
##   @prop <Caminho/Do/No> <propriedade> <valor>
##   @del_node <Caminho/Do/No>
##   @del_file res://caminho/arquivo


static func parse(patch_text: String) -> Dictionary:
	var ops: Array[Dictionary] = []
	var image_vars: Array[Dictionary] = []
	var errors: Array[String] = []
	var seen_imgs: Dictionary = {}

	var lines := patch_text.replace("\r\n", "\n").split("\n")
	var i := 0
	while i < lines.size():
		var raw := lines[i]
		var trimmed := raw.strip_edges()
		var line_no := i + 1

		if trimmed.is_empty() or trimmed.begins_with("#"):
			i += 1
			continue

		if trimmed.begins_with("@file "):
			var path := trimmed.substr(6).strip_edges().trim_prefix("\"").trim_suffix("\"")
			if not path.begins_with("res://"):
				path = "res://" + path.trim_prefix("/")
			var body_lines := PackedStringArray()
			i += 1
			var closed := false
			while i < lines.size():
				if lines[i].strip_edges() == "@end":
					closed = true
					i += 1
					break
				body_lines.append(lines[i])
				i += 1
			if not closed:
				errors.append("Linha %d: bloco '@file %s' não foi fechado com '@end'." % [line_no, path])
			ops.append({
				"op": "file",
				"path": path,
				"content": "\n".join(body_lines) + "\n",
				"line": line_no,
			})
			continue

		if trimmed.begins_with("@img "):
			var toks := _tokenize(trimmed.substr(5))
			if toks.size() >= 1:
				var var_name: String = toks[0]
				var desc: String = toks[1] if toks.size() >= 2 else ("Imagem '%s'" % var_name)
				if not seen_imgs.has(var_name):
					seen_imgs[var_name] = true
					image_vars.append({"name": var_name, "desc": desc})
			else:
				errors.append("Linha %d: use @img <nome_variavel> \"Descrição\"." % line_no)
			i += 1
			continue

		if trimmed.begins_with("@node "):
			var toks := _tokenize(trimmed.substr(6))
			if toks.size() < 2:
				errors.append("Linha %d: use @node <Caminho> <TipoGodot> [opções]." % line_no)
				i += 1
				continue
			var node_path: String = toks[0]
			var node_type: String = toks[1]
			if not ClassDB.class_exists(node_type):
				errors.append("Linha %d: tipo de nó Godot desconhecido '%s'." % [line_no, node_type])
			var attrs: Dictionary = {}
			for t_idx in range(2, toks.size()):
				var tok: String = toks[t_idx]
				var eq := tok.find("=")
				if eq != -1:
					var k := tok.substr(0, eq).strip_edges()
					var v := tok.substr(eq + 1).strip_edges().trim_prefix("\"").trim_suffix("\"")
					attrs[k] = v
					if k == "img" and not v.is_empty() and not seen_imgs.has(v):
						seen_imgs[v] = true
						image_vars.append({"name": v, "desc": "Usada no nó '%s'" % node_path})
			ops.append({
				"op": "node",
				"path": node_path,
				"type": node_type,
				"attrs": attrs,
				"line": line_no,
			})
			i += 1
			continue

		if trimmed.begins_with("@prop "):
			var toks := _tokenize(trimmed.substr(6))
			if toks.size() < 3:
				errors.append("Linha %d: use @prop <CaminhoNo> <propriedade> <valor>." % line_no)
			else:
				ops.append({
					"op": "prop",
					"path": toks[0],
					"prop": toks[1],
					"value": toks[2],
					"line": line_no,
				})
			i += 1
			continue

		if trimmed.begins_with("@del_node "):
			var path := trimmed.substr(10).strip_edges()
			ops.append({"op": "del_node", "path": path, "line": line_no})
			i += 1
			continue

		if trimmed.begins_with("@del_file "):
			var path := trimmed.substr(10).strip_edges()
			if not path.begins_with("res://"):
				path = "res://" + path.trim_prefix("/")
			ops.append({"op": "del_file", "path": path, "line": line_no})
			i += 1
			continue

		errors.append("Linha %d: comando não reconhecido '%s'." % [line_no, trimmed.left(32)])
		i += 1

	return {
		"ops": ops,
		"image_vars": image_vars,
		"errors": errors,
	}


static func apply(plugin: EditorPlugin, parsed: Dictionary) -> Array[String]:
	var logs: Array[String] = []
	var ei := plugin.get_editor_interface()
	var ops: Array = parsed.get("ops", [])

	# 1. Primeiro cria/atualiza/remove arquivos (para que scripts existam antes de anexar aos nós)
	var touched_files := false
	for item in ops:
		if item.op == "file":
			var path: String = item.path
			var dir_path := path.get_base_dir()
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(item.content)
				f.close()
				touched_files = true
				logs.append("✓ Arquivo salvo: %s" % path)
			else:
				logs.append("✗ Erro ao salvar arquivo: %s" % path)
		elif item.op == "del_file":
			var abs_p := ProjectSettings.globalize_path(item.path)
			if FileAccess.file_exists(item.path):
				DirAccess.remove_absolute(abs_p)
				touched_files = true
				logs.append("🗑 Arquivo removido: %s" % item.path)

	if touched_files:
		ei.get_resource_filesystem().scan()

	# 2. Aplica operações na cena aberta
	var scene_root := ei.get_edited_scene_root()
	var needs_scene := false
	for item in ops:
		if item.op in ["node", "prop", "del_node"]:
			needs_scene = true
			break

	if needs_scene and scene_root == null:
		logs.append("⚠ Nenhuma cena aberta! Crie ou abra uma Cena 2D na Godot antes de adicionar nós.")
		return logs

	for item in ops:
		if item.op == "node":
			var target := _ensure_node(scene_root, item.path, item.type)
			if target == null:
				logs.append("✗ Não foi possível criar nó '%s' (%s)" % [item.path, item.type])
				continue
			_apply_node_attrs(target, item.attrs, logs)
			logs.append("✓ Nó aplicado: %s (%s)" % [item.path, item.type])

		elif item.op == "prop":
			var target := scene_root.get_node_or_null(item.path)
			if target == null:
				logs.append("⚠ Nó não encontrado para @prop: %s" % item.path)
			else:
				target.set(item.prop, _parse_variant(item.value))
				logs.append("✓ Prop %s.%s = %s" % [item.path, item.prop, item.value])

		elif item.op == "del_node":
			var target := scene_root.get_node_or_null(item.path)
			if target != null and target != scene_root:
				target.get_parent().remove_child(target)
				target.queue_free()
				logs.append("🗑 Nó removido: %s" % item.path)

	if needs_scene and scene_root != null:
		ei.mark_scene_as_unsaved()

	return logs


static func _ensure_node(scene_root: Node, rel_path: String, type_name: String) -> Node:
	var existing := scene_root.get_node_or_null(rel_path)
	if existing != null:
		return existing

	var parts := rel_path.split("/", false)
	if parts.is_empty():
		return scene_root

	var parent: Node = scene_root
	for idx in range(parts.size() - 1):
		var seg := parts[idx]
		var child := parent.get_node_or_null(seg)
		if child == null:
			child = Node2D.new()
			child.name = seg
			parent.add_child(child)
			child.owner = scene_root
		parent = child

	var leaf_name := parts[parts.size() - 1]
	var inst := ClassDB.instantiate(type_name)
	if not (inst is Node):
		return null
	var node: Node = inst
	node.name = leaf_name
	parent.add_child(node)
	node.owner = scene_root
	return node


static func _apply_node_attrs(node: Node, attrs: Dictionary, logs: Array[String]) -> void:
	for key in attrs.keys():
		var val: String = attrs[key]
		match key:
			"pos":
				var v2 := _parse_vec2(val)
				if node is Node2D or node is Control:
					node.set("position", v2)
			"scale":
				var v2 := _parse_vec2(val)
				if node is Node2D or node is Control:
					node.set("scale", v2)
			"size":
				var v2 := _parse_vec2(val)
				if node is Control:
					node.set("size", v2)
			"text":
				if "text" in node:
					node.set("text", val)
			"color":
				var c := Color.html(val)
				if node is ColorRect:
					node.color = c
				elif node is CanvasItem:
					node.modulate = c
			"script":
				var spath := val if val.begins_with("res://") else ("res://" + val.trim_prefix("/"))
				if FileAccess.file_exists(spath):
					var scr := ResourceLoader.load(spath, "", ResourceLoader.CACHE_MODE_REPLACE)
					if scr:
						node.set_script(scr)
					else:
						logs.append("⚠ Não foi possível carregar script: %s" % spath)
				else:
					logs.append("⚠ Script não encontrado: %s" % spath)
			"img":
				var img_path := "res://assets/%s.png" % val
				if FileAccess.file_exists(img_path):
					var tex := ResourceLoader.load(img_path, "", ResourceLoader.CACHE_MODE_REPLACE)
					if tex and "texture" in node:
						node.set("texture", tex)
				else:
					node.set_meta("gemini_img_var", val)
					logs.append("🖼 Imagem '%s' pendente — cole na aba Imagens!" % val)
			"rect_collider":
				if node is CollisionShape2D:
					var shape := RectangleShape2D.new()
					shape.size = _parse_vec2(val)
					node.shape = shape
			"circle_collider":
				if node is CollisionShape2D:
					var shape := CircleShape2D.new()
					shape.radius = val.to_float()
					node.shape = shape
			_:
				node.set(key, _parse_variant(val))


static func _parse_vec2(s: String) -> Vector2:
	var sep := "," if s.contains(",") else "x"
	var p := s.split(sep)
	if p.size() >= 2:
		return Vector2(p[0].to_float(), p[1].to_float())
	return Vector2.ZERO


static func _parse_variant(s: String) -> Variant:
	var low := s.to_lower()
	if low == "true":
		return true
	if low == "false":
		return false
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return s.to_float()
	if s.begins_with("#") and (s.length() == 7 or s.length() == 9):
		return Color.html(s)
	return s


static func _tokenize(line: String) -> Array[String]:
	var out: Array[String] = []
	var cur := ""
	var in_q := false
	for idx in range(line.length()):
		var ch := line[idx]
		if in_q:
			if ch == "\"":
				in_q = false
				if not cur.is_empty():
					out.append(cur)
					cur = ""
			else:
				cur += ch
		else:
			if ch == "\"":
				if not cur.is_empty() and not cur.ends_with("="):
					out.append(cur)
					cur = ""
				in_q = true
			elif ch == " " or ch == "\t":
				if not cur.is_empty():
					out.append(cur)
					cur = ""
			else:
				cur += ch
	if not cur.is_empty():
		out.append(cur)
	return out
