extends SceneTree

const TinyVoca = preload("res://godot/scripts/tiny_voca_tts.gd")

func _init() -> void:
	var tts = TinyVoca.new()
	print("[tiny-voca] carregando modelo")
	if not tts.inicializar():
		printerr("[tiny-voca] falha ao inicializar")
		quit(1)
		return
	var frase := "Agora vamos dar um nome para cada amigo! Monte o nome com os blocos de letras da mesa, da esquerda para a direita, e aperte OK."
	var audio := tts.gerar_nome(frase)
	if audio == null:
		printerr("[tiny-voca] falha ao gerar áudio")
		quit(1)
		return
	var destino := "/tmp/tiny-voca-godot.wav"
	var erro := audio.save_to_wav(destino)
	print("[tiny-voca] áudio salvo em ", destino, " | erro=", erro)
	quit()
