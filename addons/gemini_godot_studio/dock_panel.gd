@tool
extends MarginContainer

const PatchParser = preload("res://addons/gemini_godot_studio/patch_parser.gd")
const GameCopier = preload("res://addons/gemini_godot_studio/game_copier.gd")

var plugin: EditorPlugin

# UI refs - Patch Tab
var patch_edit: CodeEdit
var log_label: RichTextLabel
var images_box: VBoxContainer
var pending_images: Array[Dictionary] = []

# UI refs - Copy Tab
var chk_tree: CheckBox
var chk_scripts: CheckBox
var chk_assets: CheckBox
var chk_compact: CheckBox
var copy_preview: TextEdit
var copy_status: Label


func setup(p_plugin: EditorPlugin) -> void:
	plugin = p_plugin
	custom_minimum_size = Vector2(0, 260)
	add_theme_constant_override("margin_left", 6)
	add_theme_constant_override("margin_right", 6)
	add_theme_constant_override("margin_top", 4)
	add_theme_constant_override("margin_bottom", 4)
	_build_ui()


func _build_ui() -> void:
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(tabs)

	tabs.add_child(_build_patch_tab())
	tabs.add_child(_build_copy_tab())


func _build_patch_tab() -> Control:
	var split := HSplitContainer.new()
	split.name = "⚡ Aplicar Patch"
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Esquerda: Botões + Editor de Código
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.6
	split.add_child(left)

	var row := HBoxContainer.new()
	left.add_child(row)

	var btn_paste := Button.new()
	btn_paste.text = "📋 Colar"
	btn_paste.pressed.connect(func():
		patch_edit.text = DisplayServer.clipboard_get()
		_scan_images_from_text()
	)
	row.add_child(btn_paste)

	var btn_validate := Button.new()
	btn_validate.text = "✓ Validar"
	btn_validate.pressed.connect(_on_validate_pressed)
	row.add_child(btn_validate)

	var btn_apply := Button.new()
	btn_apply.text = "▶ Aplicar Patch"
	btn_apply.pressed.connect(_on_apply_pressed)
	row.add_child(btn_apply)

	var btn_clear := Button.new()
	btn_clear.text = "🗑 Limpar"
	btn_clear.pressed.connect(func():
		patch_edit.text = ""
		_scan_images_from_text()
	)
	row.add_child(btn_clear)

	patch_edit = CodeEdit.new()
	patch_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	patch_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	patch_edit.placeholder_text = "Cole aqui o código GodotPatch (@img, @file ... @end, @node, @prop)..."
	patch_edit.text_changed.connect(_scan_images_from_text)
	left.add_child(patch_edit)

	# Direita: Imagens (@img) + Log
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	split.add_child(right)

	var img_header := Label.new()
	img_header.text = "🖼 Imagens (@img) — cole com Ctrl+V:"
	right.add_child(img_header)

	var img_scroll := ScrollContainer.new()
	img_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(img_scroll)

	images_box = VBoxContainer.new()
	images_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	img_scroll.add_child(images_box)

	var log_title := Label.new()
	log_title.text = "Log:"
	right.add_child(log_title)

	log_label = RichTextLabel.new()
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.text = "[color=#94a3b8]Pronto! Cole um patch e clique em Validar ou Aplicar.[/color]"
	right.add_child(log_label)

	return split


func _build_copy_tab() -> Control:
	var split := HSplitContainer.new()
	split.name = "📤 Copiar Jogo"
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(260, 0)
	split.add_child(left)

	chk_tree = CheckBox.new()
	chk_tree.text = "Árvore de Nós da cena aberta"
	chk_tree.button_pressed = true
	left.add_child(chk_tree)

	chk_scripts = CheckBox.new()
	chk_scripts.text = "Código dos scripts (.gd)"
	chk_scripts.button_pressed = true
	left.add_child(chk_scripts)

	chk_assets = CheckBox.new()
	chk_assets.text = "Lista de cenas e assets"
	chk_assets.button_pressed = true
	left.add_child(chk_assets)

	chk_compact = CheckBox.new()
	chk_compact.text = "Modo ultra-leve (só assinaturas)"
	chk_compact.button_pressed = false
	left.add_child(chk_compact)

	var btn_copy := Button.new()
	btn_copy.text = "📋 Copiar Jogo (Ctrl+C)"
	btn_copy.pressed.connect(_on_copy_game_pressed)
	left.add_child(btn_copy)

	var btn_save := Button.new()
	btn_save.text = "💾 Salvar res://game_snapshot.txt"
	btn_save.pressed.connect(_on_save_snapshot_pressed)
	left.add_child(btn_save)

	copy_status = Label.new()
	copy_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(copy_status)

	copy_preview = TextEdit.new()
	copy_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	copy_preview.editable = false
	copy_preview.placeholder_text = "A prévia do snapshot copiado aparece aqui..."
	split.add_child(copy_preview)

	return split


func _scan_images_from_text() -> void:
	var parsed := PatchParser.parse(patch_edit.text)
	pending_images = parsed.get("image_vars", [])
	_rebuild_images_ui()


func _rebuild_images_ui() -> void:
	for c in images_box.get_children():
		c.queue_free()

	if pending_images.is_empty():
		var empty := Label.new()
		empty.text = "(Nenhuma variável @img neste patch)"
		empty.add_theme_color_override("font_color", Color("#64748b"))
		images_box.add_child(empty)
		return

	for iv in pending_images:
		var var_name: String = iv.name
		var desc: String = iv.desc
		var res_path := "res://assets/%s.png" % var_name
		var exists := FileAccess.file_exists(res_path)

		var row := HBoxContainer.new()
		images_box.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = ("✓ %s" % var_name) if exists else ("Qual imagem é '%s'? (%s)" % [var_name, desc])
		lbl.add_theme_color_override("font_color", Color("#34d399") if exists else Color("#fde047"))
		row.add_child(lbl)

		var btn_paste_img := Button.new()
		btn_paste_img.text = "📋 Colar"
		btn_paste_img.pressed.connect(func(): _paste_clipboard_image(var_name))
		row.add_child(btn_paste_img)

		var btn_file := Button.new()
		btn_file.text = "📁"
		btn_file.tooltip_text = "Escolher arquivo PNG/JPG"
		btn_file.pressed.connect(func(): _pick_image_file(var_name))
		row.add_child(btn_file)


func _paste_clipboard_image(var_name: String) -> void:
	if not DisplayServer.clipboard_has_image():
		_log("[color=#fb7185]Nenhuma imagem na área de transferência! Copie uma imagem (Ctrl+C ou Print) e tente de novo.[/color]")
		return
	var img := DisplayServer.clipboard_get_image()
	if img == null or img.is_empty():
		_log("[color=#fb7185]Não foi possível ler a imagem da área de transferência.[/color]")
		return
	_save_and_bind_image(var_name, img)


func _pick_image_file(var_name: String) -> void:
	var fd := EditorFileDialog.new()
	fd.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	fd.access = EditorFileDialog.ACCESS_FILESYSTEM
	fd.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Imagens"])
	fd.file_selected.connect(func(path: String):
		var img := Image.load_from_file(path)
		if img and not img.is_empty():
			_save_and_bind_image(var_name, img)
		fd.queue_free()
	)
	fd.canceled.connect(func(): fd.queue_free())
	plugin.get_editor_interface().get_base_control().add_child(fd)
	fd.popup_centered_ratio(0.6)


func _save_and_bind_image(var_name: String, img: Image) -> void:
	var assets_abs := ProjectSettings.globalize_path("res://assets")
	DirAccess.make_dir_recursive_absolute(assets_abs)
	var save_res := "res://assets/%s.png" % var_name
	var err := img.save_png(ProjectSettings.globalize_path(save_res))
	if err != OK:
		_log("[color=#fb7185]Erro ao salvar %s (código %d)[/color]" % [save_res, err])
		return

	var ei := plugin.get_editor_interface()
	ei.get_resource_filesystem().scan()
	_log("[color=#34d399]✓ Imagem salva em %s (%dx%d)![/color]" % [save_res, img.get_width(), img.get_height()])

	var root := ei.get_edited_scene_root()
	if root != null:
		var tex := ImageTexture.create_from_image(img)
		_bind_texture_recursive(root, var_name, tex)
		ei.mark_scene_as_unsaved()

	_rebuild_images_ui()


func _bind_texture_recursive(node: Node, var_name: String, tex: Texture2D) -> void:
	if node.has_meta("gemini_img_var") and str(node.get_meta("gemini_img_var")) == var_name:
		if "texture" in node:
			node.set("texture", tex)
	for child in node.get_children():
		_bind_texture_recursive(child, var_name, tex)


func _on_validate_pressed() -> void:
	var parsed := PatchParser.parse(patch_edit.text)
	var errs: Array = parsed.get("errors", [])
	var ops: Array = parsed.get("ops", [])
	if errs.is_empty():
		_log("[color=#34d399]✓ Patch válido! %d operação(ões) pronta(s) para aplicar.[/color]" % ops.size())
	else:
		_log("[color=#fb7185]Erros encontrados:\n%s[/color]" % "\n".join(errs))


func _on_apply_pressed() -> void:
	var parsed := PatchParser.parse(patch_edit.text)
	var errs: Array = parsed.get("errors", [])
	if not errs.is_empty():
		_log("[color=#fb7185]Corrija os erros antes de aplicar:\n%s[/color]" % "\n".join(errs))
		return
	var logs := PatchParser.apply(plugin, parsed)
	_log("\n".join(logs))
	_scan_images_from_text()


func _on_copy_game_pressed() -> void:
	var snap := GameCopier.build_snapshot(
		plugin,
		chk_tree.button_pressed,
		chk_scripts.button_pressed,
		chk_assets.button_pressed,
		chk_compact.button_pressed
	)
	DisplayServer.clipboard_set(snap)
	copy_preview.text = snap
	var kb := float(snap.to_utf8_buffer().size()) / 1024.0
	copy_status.text = "✓ Copiado! %.1f KB (%d caracteres)." % [kb, snap.length()]


func _on_save_snapshot_pressed() -> void:
	var snap := GameCopier.build_snapshot(
		plugin,
		chk_tree.button_pressed,
		chk_scripts.button_pressed,
		chk_assets.button_pressed,
		chk_compact.button_pressed
	)
	var path := "res://game_snapshot.txt"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(snap)
		f.close()
		plugin.get_editor_interface().get_resource_filesystem().scan()
		copy_status.text = "💾 Salvo em %s!" % path
		copy_preview.text = snap


func _log(bbcode_msg: String) -> void:
	log_label.text = bbcode_msg
