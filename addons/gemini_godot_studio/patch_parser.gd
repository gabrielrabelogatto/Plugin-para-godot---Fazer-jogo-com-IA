@tool
class_name GeminiPatchParser
extends RefCounted

## Linguagem super simples GodotPatch (v1.2):
##   @img <var_name> "Descrição opcional"
##   @file res://caminho/script.gd
##   ...código...
##   @end
##   @scene res://Cenas/Fase1.tscn [TipoRaiz=Node2D]
##   ...nós (@node / @instance) salvos direto nessa cena .tscn...
##   @end_scene
##   @node <Caminho> <TipoGodot> [pos=x,y] [scale=x,y] [fit=56] [size=w,h] [text="..."] [color=#HEX] [script=res://...] [img=var] [rect_collider=w,h] [circle_collider=r]
##   @instance <Caminho> res://Cenas/Prefab.tscn [pos=x,y] [scale=x,y]
##   @prop <CaminhoNo> <propriedade> <valor>
##   @del_node <CaminhoNo>
##   @del_file res://caminho/arquivo


static func parse(patch_text: String) -> Dictionary:
	var ops: Array[Dictionary] = []
	var image_vars: Array[Dictionary] = []
	var errors: Array[String] = []
	var seen_imgs: Dictionary = {}

	var lines := patch_text.replace("\r\n", "\n").split("\n")
	var i := 0
	var active_scene_ops: Array = []
	var active_scene_path := ""
	var active_scene_root_type := "Node2D"

	while i < lines.size():
		var raw := lines[i]
		var trimmed := raw.strip_edges()
		var line_no := i + 1

		if trimmed.is_empty() or trimmed.begins_with("#"):
			i += 1
			continue

		if trimmed.begins_with("@scene "):
			if not active_scene_path.is_empty():
				ops.append({
					"op": "scene",
					"path": active_scene_path,
					"root_type": active_scene_root_type,
					"sub_ops": active_scene_ops.duplicate(),
				})
				active_scene_ops.clear()
			var toks := _tokenize(trimmed.substr(7))
			if toks.is_empty():
				errors.append("Linha %d: use @scene res://Cenas/Nome.tscn [TipoRaiz]." % line_no)
			else:
				active_scene_path = toks[0] if toks[0].begins_with("res://") else ("res://" + toks[0].trim_prefix("/"))
				active_scene_root_type = toks[1] if toks.size() >= 2 else "Node2D"
			i += 1
			continue

		if trimmed == "@end_scene":
			if not active_scene_path.is_empty():
				ops.append({
					"op": "scene",
					"path": active_scene_path,
					"root_type": active_scene_root_type,
					"sub_ops": active_scene_ops.duplicate(),
				})
				active_scene_ops.clear()
				active_scene_path = ""
			i += 1
			continue

		if trimmed.begins_with("@file "):
			var path := trimmed.substr(6).strip_edges().trim_prefix("\"").trim_suffix("\"")
			if not path.begins_with("res://"):
				path = "res://" + path.trim_prefix("/")
			var body_lines := PackedStringArray()
			i += 1
			while i < lines.size():
				if lines[i].strip_edges() == "@end":
					i += 1
					break
				body_lines.append(lines[i])
				i += 1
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
			var attrs := _parse_attrs(toks, 2, node_path, seen_imgs, image_vars)
			var op_dict := {
				"op": "node",
				"path": node_path,
				"type": node_type,
				"attrs": attrs,
				"line": line_no,
			}
			if not active_scene_path.is_empty():
				active_scene_ops.append(op_dict)
			else:
				ops.append(op_dict)
			i += 1
			continue

		if trimmed.begins_with("@instance "):
			var toks := _tokenize(trimmed.substr(10))
			if toks.size() < 2:
				errors.append("Linha %d: use @instance <Caminho> res://Cenas/Prefab.tscn [pos=x,y]." % line_no)
				i += 1
				continue
			var node_path: String = toks[0]
			var scene_res: String = toks[1] if toks[1].begins_with("res://") else ("res://" + toks[1].trim_prefix("/"))
			var attrs := _parse_attrs(toks, 2, node_path, seen_imgs, image_vars)
			var op_dict := {
				"op": "instance",
				"path": node_path,
				"scene_res": scene_res,
				"attrs": attrs,
				"line": line_no,
			}
			if not active_scene_path.is_empty():
				active_scene_ops.append(op_dict)
			else:
				ops.append(op_dict)
			i += 1
			continue

		if trimmed.begins_with("@prop "):
			var toks := _tokenize(trimmed.substr(6))
			if toks.size() < 3:
				errors.append("Linha %d: use @prop <CaminhoNo> <propriedade> <valor>." % line_no)
			else:
				var op_dict := {
					"op": "prop",
					"path": toks[0],
					"prop": toks[1],
					"value": toks[2],
					"line": line_no,
				}
				if not active_scene_path.is_empty():
					active_scene_ops.append(op_dict)
				else:
					ops.append(op_dict)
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

	if not active_scene_path.is_empty():
		ops.append({
			"op": "scene",
			"path": active_scene_path,
			"root_type": active_scene_root_type,
			"sub_ops": active_scene_ops.duplicate(),
		})

	return {
		"ops": ops,
		"image_vars": image_vars,
		"errors": errors,
	}


static func _parse_attrs(toks: Array[String], start_idx: int, node_path: String, seen_imgs: Dictionary, image_vars: Array[Dictionary]) -> Dictionary:
	var attrs: Dictionary = {}
	for t_idx in range(start_idx, toks.size()):
		var tok: String = toks[t_idx]
		var eq := tok.find("=")
		if eq != -1:
			var k := tok.substr(0, eq).strip_edges()
			var v := tok.substr(eq + 1).strip_edges().trim_prefix("\"").trim_suffix("\"")
			attrs[k] = v
			if k == "img" and not v.is_empty() and not seen_imgs.has(v):
				seen_imgs[v] = true
				image_vars.append({"name": v, "desc": "Usada no nó '%s'" % node_path})
	return attrs


static func apply(plugin: EditorPlugin, parsed: Dictionary) -> Array[String]:
	var logs: Array[String] = []
	var ei := plugin.get_editor_interface()
	var ops: Array = parsed.get("ops", [])

	# 1. Arquivos primeiro
	var touched_files := false
	for item in ops:
		if item.op == "file":
			var path: String = item.path
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(item.content)
				f.close()
				touched_files = true
				logs.append("✓ Arquivo salvo: %s" % path)
			else:
				logs.append("✗ Erro ao salvar arquivo: %s" % path)
		elif item.op == "del_file":
			if FileAccess.file_exists(item.path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(item.path))
				touched_files = true
				logs.append("🗑 Arquivo removido: %s" % item.path)

	# 2. Cenas .tscn independentes (@scene ... @end_scene)
	for item in ops:
		if item.op == "scene":
			_build_and_save_scene(item.path, item.root_type, item.sub_ops, logs)
			touched_files = true

	if touched_files:
		ei.get_resource_filesystem().scan()

	# 3. Operações na cena aberta no editor
	var scene_root := ei.get_edited_scene_root()
	var needs_scene := false
	for item in ops:
		if item.op in ["node", "instance", "prop", "del_node"]:
			needs_scene = true
			break

	if needs_scene and scene_root == null:
		logs.append("⚠ Nenhuma cena aberta! Abra uma Cena 2D na Godot antes de editar nós.")
		return logs

	for item in ops:
		_apply_tree_op(scene_root, item, logs)

	if needs_scene and scene_root != null:
		ei.mark_scene_as_unsaved()

	return logs


static func _build_and_save_scene(scene_path: String, root_type: String, sub_ops: Array, logs: Array[String]) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_path.get_base_dir()))
	var root_inst := ClassDB.instantiate(root_type)
	if not (root_inst is Node):
		logs.append("✗ Tipo raiz inválido para cena '%s': %s" % [scene_path, root_type])
		return
	var root: Node = root_inst
	root.name = scene_path.get_file().get_basename()

	for sub in sub_ops:
		if sub.op == "node" and sub.path == ".":
			_apply_node_attrs(root, sub.attrs, logs)
		else:
			_apply_tree_op(root, sub, logs)

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, scene_path)
	root.queue_free()

	if err == OK:
		logs.append("🎬 Cena salva: %s" % scene_path)
	else:
		logs.append("✗ Erro ao salvar cena %s (código %d)" % [scene_path, err])


static func _apply_tree_op(scene_root: Node, item: Dictionary, logs: Array[String]) -> void:
	match item.op:
		"node":
			var target := _ensure_node(scene_root, item.path, item.type)
			if target == null:
				logs.append("✗ Não foi possível criar nó '%s' (%s)" % [item.path, item.type])
				return
			_apply_node_attrs(target, item.attrs, logs)
			logs.append("✓ Nó: %s (%s)" % [item.path, item.type])
		"instance":
			var target := _ensure_instance(scene_root, item.path, item.scene_res, logs)
			if target != null:
				_apply_node_attrs(target, item.attrs, logs)
				logs.append("✓ Instância: %s <- %s" % [item.path, item.scene_res])
		"prop":
			var target := scene_root if item.path == "." else scene_root.get_node_or_null(item.path)
			if target == null:
				logs.append("⚠ Nó não encontrado para @prop: %s" % item.path)
			else:
				target.set(item.prop, _parse_variant(item.value))
				logs.append("✓ Prop %s.%s = %s" % [item.path, item.prop, item.value])
		"del_node":
			var target := scene_root.get_node_or_null(item.path)
			if target != null and target != scene_root:
				target.get_parent().remove_child(target)
				target.queue_free()
				logs.append("🗑 Nó removido: %s" % item.path)


static func _ensure_parent(scene_root: Node, rel_path: String) -> Array:
	var parts := rel_path.split("/", false)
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
	return [parent, parts[parts.size() - 1]]


static func _ensure_node(scene_root: Node, rel_path: String, type_name: String) -> Node:
	if rel_path == ".":
		return scene_root
	var existing := scene_root.get_node_or_null(rel_path)
	if existing != null:
		return existing
	var res := _ensure_parent(scene_root, rel_path)
	var parent: Node = res[0]
	var leaf_name: String = res[1]
	var inst := ClassDB.instantiate(type_name)
	if not (inst is Node):
		return null
	var node: Node = inst
	node.name = leaf_name
	parent.add_child(node)
	node.owner = scene_root
	return node


static func _ensure_instance(scene_root: Node, rel_path: String, scene_res: String, logs: Array[String]) -> Node:
	var existing := scene_root.get_node_or_null(rel_path)
	if existing != null:
		return existing
	if not FileAccess.file_exists(scene_res):
		logs.append("⚠ Cena não encontrada para @instance: %s" % scene_res)
		return null
	var packed := ResourceLoader.load(scene_res, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if packed == null:
		logs.append("✗ Não foi possível carregar cena: %s" % scene_res)
		return null
	var res := _ensure_parent(scene_root, rel_path)
	var parent: Node = res[0]
	var leaf_name: String = res[1]
	var inst := packed.instantiate()
	inst.name = leaf_name
	parent.add_child(inst)
	inst.owner = scene_root
	return inst


static func _apply_node_attrs(node: Node, attrs: Dictionary, logs: Array[String]) -> void:
	# Aplica img antes de fit para que a textura já exista ao calcular a escala no editor!
	if attrs.has("img"):
		var val: String = attrs["img"]
		var img_path := "res://assets/%s.png" % val
		if FileAccess.file_exists(img_path):
			var tex := ResourceLoader.load(img_path, "", ResourceLoader.CACHE_MODE_REPLACE)
			if tex and "texture" in node:
				node.set("texture", tex)
		else:
			node.set_meta("gemini_img_var", val)
			logs.append("🖼 Imagem '%s' pendente — cole na aba Imagens!" % val)

	for key in attrs.keys():
		if key == "img":
			continue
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
			"fit":
				var target_px := val.to_float()
				if target_px > 0.0 and "texture" in node and node.get("texture") != null:
					var tex: Texture2D = node.get("texture")
					var sz := tex.get_size()
					var max_side := maxf(sz.x, sz.y)
					if max_side > 0.0:
						var s := target_px / max_side
						node.set("scale", Vector2(s, s))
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
