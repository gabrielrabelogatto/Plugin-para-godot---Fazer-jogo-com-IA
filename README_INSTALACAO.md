# Gemini Godot Studio — Plugin para Godot 4

Plugin estilo **Gemini Patch Studio (Roblox)** feito sob medida para **Godot 4.2+**:
1. **Aba `⚡ Aplicar Patch`**: Cole códigos curtos na linguagem **GodotPatch** (muito mais leve que JSON!) para criar scripts, nós 2D, colisões e propriedades na hora — com detecção automática de variáveis `@img` para você colar imagens direto do `Ctrl+C` (`Win+Shift+S`).
2. **Aba `📤 Copiar Jogo`**: Copia toda a árvore de nós, lista de assets e scripts `.gd` do seu jogo de forma super leve para a área de transferência, pronto para colar no chat!

## Como instalar na Godot 4 (30 segundos)
1. Baixe e extraia `Gemini_Godot_Studio_Plugin.zip`.
2. Copie a pasta **`addons`** inteira para a raiz do seu projeto na Godot 4 (onde fica o arquivo `project.godot`).
3. Na Godot 4, vá em **Projeto → Configurações do Projeto → Plugins**.
4. Ative a caixinha **Gemini Godot Studio**.
5. O painel **⚡ Gemini Studio** aparece automaticamente no canto direito do editor!

## Exemplo pronto para testar (Player 2D andando no cenário)
Crie uma Cena 2D (`Node2D`) na Godot, cole isso na aba **⚡ Aplicar Patch** e clique em **▶ Aplicar Patch**:

```text
@img player_img "Sprite do jogador"

@file res://scripts/player.gd
extends CharacterBody2D

@export var speed := 300.0

func _physics_process(_delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = dir * speed
	move_and_slide()
@end

@node Chao StaticBody2D pos=576,560
@node Chao/Visual ColorRect pos=-576,-30 size=1152,60 color=#1E293B
@node Chao/Colisao CollisionShape2D rect_collider=1152,60

@node Player CharacterBody2D pos=240,460 script=res://scripts/player.gd
@node Player/Sprite Sprite2D img=player_img
@node Player/Colisao CollisionShape2D rect_collider=48,48
```

- Se ainda não tiver imagem para `player_img`, copie qualquer imagem (`Ctrl+C` ou `Win+Shift+S`) e clique em **📋 Colar** ao lado de `Qual imagem é 'player_img'?`.
- Aperte **F6** na Godot para rodar a cena e andar com as setas!
