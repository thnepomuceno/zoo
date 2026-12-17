class_name TinyVocaTTS
extends RefCounted

const SAMPLE_RATE := 24000
const MODEL := "res://godot/assets/tts/tiny-voca/tiny-voca-ptbr.bin"

func _caminho_modelo() -> String:
	if not Engine.is_editor_hint():
		var externo := OS.get_executable_path().get_base_dir().path_join("tiny-voca-ptbr.bin")
		if FileAccess.file_exists(externo):
			return externo
	return MODEL

var modelo: OnnxLoader
var pronto := false

const ID := {
	"<bos>": 1, "<eos>": 2, "<sp>": 3, ",": 5, ".": 6, "?": 7, "!": 8, ";": 9, ":": 10,
	"p": 17, "b": 18, "t": 19, "d": 20,
	"k": 21, "ɡ": 22, "f": 23, "v": 24, "s": 25, "z": 26, "ʃ": 27, "ʒ": 28,
	"x": 29, "m": 30, "n": 31, "ɲ": 32, "ŋ": 33, "l": 34, "ʎ": 35, "ɾ": 36,
	"r": 37, "j": 38, "w": 39, "tʃ": 40, "dʒ": 41, "a": 42, "aː": 43,
	"e": 44, "ɛ": 45, "i": 46, "o": 47, "ɔ": 48, "u": 49, "ə": 50,
	"æ": 51, "y": 52, "ʊ": 53, "ɐ̃": 54, "ũ": 55, "õ": 56,
	"eɪ": 57, "aɪ": 58, "oɪ": 59, "aʊ": 60, "eʊ": 61, "iʊ": 62,
	"ɛʊ": 63, "uɪ": 64, "ɛɪ": 65, "ɔɪ": 66, "ɐ̃ʊ̃": 67,
}

const VOGAIS := "aeiouáéíóúâêôãõà"

## Frontend compacto para nomes próprios. Mantém o modelo embutido e não depende de Python.
func nome_para_tokens(nome: String) -> Dictionary:
	var texto := nome.to_lower().strip_edges()
	var simbolos: Array[String] = ["<bos>"]
	var acentos: Array[int] = [0]
	var vogais_palavra: Array[int] = []
	var tonica_explicita := false
	var i := 0
	while i < texto.length():
		var par := texto.substr(i, 2)
		var unidade := texto[i]
		if unidade in " -!?.,;:\t\n":
			_aplicar_tonica(acentos, vogais_palavra, tonica_explicita)
			vogais_palavra.clear()
			tonica_explicita = false
			i += 1
			continue
		if par in ["nh", "lh"]:
			simbolos.append("ɲ" if par == "nh" else "ʎ"); acentos.append(0); i += 2; continue
		if par == "ch":
			simbolos.append("ʃ"); acentos.append(0); i += 2; continue
		if par in ["rr", "rh"]:
			simbolos.append("x"); acentos.append(0); i += 2; continue
		if par in ["qu", "gu"] and i + 2 < texto.length() and texto[i + 2] in "eiéíê":
			simbolos.append("k" if par == "qu" else "ɡ"); acentos.append(0); i += 2; continue
		var anterior := texto[i - 1] if i > 0 else " "
		if unidade in "áéíóúâêôãõà":
			var base: String = str({"á":"a", "é":"ɛ", "í":"i", "ó":"ɔ", "ú":"u", "â":"a", "ê":"e", "ô":"o", "ã":"ɐ̃", "õ":"õ", "à":"a"}.get(unidade, unidade))
			simbolos.append(base); acentos.append(1); vogais_palavra.append(simbolos.size() - 1); tonica_explicita = true; i += 1; continue
		if unidade in "aeiou":
			var nasal := i + 1 < texto.length() and texto[i + 1] in "mn" and (i + 2 == texto.length() or texto[i + 2] not in VOGAIS)
			var som := ("ɐ̃" if unidade == "a" else ("õ" if unidade == "o" else ("ũ" if unidade == "u" else unidade))) if nasal else unidade
			simbolos.append(som); acentos.append(0); vogais_palavra.append(simbolos.size() - 1)
			if nasal:
				i += 2
			else:
				i += 1
			continue
		var som_consoante: String = str({"c":"k", "ç":"s", "g":"ɡ", "j":"ʒ", "q":"k", "r":("x" if anterior == " " else "ɾ"), "y":"j", "w":"w"}.get(unidade, unidade))
		if ID.has(som_consoante):
			simbolos.append(som_consoante); acentos.append(0)
		i += 1
	_aplicar_tonica(acentos, vogais_palavra, tonica_explicita)
	if simbolos.size() == 1:
		return {"tokens": PackedInt64Array(), "acentos": PackedInt64Array()}
	simbolos.append("<eos>"); acentos.append(0)
	var tokens := PackedInt64Array()
	for simbolo in simbolos:
		tokens.append(int(ID.get(simbolo, ID["<sp>"])))
	return {"tokens": tokens, "acentos": PackedInt64Array(acentos)}

func _aplicar_tonica(acentos: Array[int], vogais: Array[int], explicita: bool) -> void:
	if explicita or vogais.is_empty():
		return
	# Regra prática para nomes/frases curtas em português: oxítonas quando
	# terminam em consoante; caso contrário, a penúltima vogal.
	var pos := vogais[vogais.size() - 1]
	if vogais.size() > 1:
		pos = vogais[vogais.size() - 2]
	acentos[pos] = 1

func gerar_nome(nome: String, velocidade: float = 1.0) -> AudioStreamWAV:
	var frases := _dividir_frases(nome)
	var partes: Array[AudioStreamWAV] = []
	for frase in frases:
		var dados := _espeak_para_tokens(frase)
		if dados.tokens.is_empty():
			dados = nome_para_tokens(frase)
		var parte := gerar_tokens(dados.tokens, dados.acentos, 0, velocidade)
		if parte:
			partes.append(parte)
	if partes.is_empty():
		return null
	var pcm := PackedByteArray()
	for parte in partes:
		pcm.append_array(parte.data)
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = SAMPLE_RATE
	audio.stereo = false
	audio.data = pcm
	return audio

func _dividir_frases(texto: String) -> Array[String]:
	var resultado: Array[String] = []
	var atual := ""
	for caractere in texto:
		atual += caractere
		if caractere in ".!?":
			if not atual.strip_edges().is_empty():
				resultado.append(atual.strip_edges())
			atual = ""
	if not atual.strip_edges().is_empty():
		resultado.append(atual.strip_edges())
	return resultado

## Usa o mesmo frontend do Tiny-Voca original quando o espeak-ng está instalado.
## O modelo foi treinado com esses fonemas; isso evita a pronúncia aproximada.
func _espeak_para_tokens(texto: String) -> Dictionary:
	var saida: Array = []
	var resultado := OS.execute("espeak-ng", ["-q", "--ipa", "--sep=_", "-v", "pt-br", texto], saida, true)
	if resultado != 0 or saida.is_empty():
		return {"tokens": PackedInt64Array(), "acentos": PackedInt64Array()}
	# O espeak pode quebrar a saída em várias linhas; para o frontend original,
	# qualquer whitespace entre palavras equivale a um separador simples.
	var ipa := str(saida[0]).replace("\r", " ").replace("\n", " ").strip_edges()
	if ipa.is_empty():
		return {"tokens": PackedInt64Array(), "acentos": PackedInt64Array()}
	var tokens := PackedInt64Array([1])
	var acentos := PackedInt64Array([0])
	var palavras_texto := texto.strip_edges().split(" ", false)
	var indice_palavra := 0
	for palavra in ipa.split(" ", false):
		var unidades := palavra.split("_", false)
		for unidade_bruta in unidades:
			var unidade := str(unidade_bruta).replace("(", "").replace(")", "")
			var nivel := 0
			if unidade.contains("ˈ"):
				nivel = 1
				unidade = unidade.replace("ˈ", "")
			elif unidade.contains("ˌ"):
				nivel = 2
				unidade = unidade.replace("ˌ", "")
			if unidade.is_empty():
				continue
			var mapeados: Array[String] = _mapear_fonema(unidade)
			for fonema in mapeados:
				if ID.has(fonema):
					tokens.append(int(ID[fonema]))
					acentos.append(nivel if (nivel > 0 and _eh_vogal(fonema)) else 0)
		if tokens.size() > 1:
			var original := palavras_texto[indice_palavra] if indice_palavra < palavras_texto.size() else ""
			var ultimo := original.right(1)
			if ultimo in [",", ".", "?", "!", ";", ":"] and ID.has(ultimo):
				tokens.append(int(ID[ultimo]))
			else:
				tokens.append(3)
			acentos.append(0)
			indice_palavra += 1
	if tokens.size() <= 1:
		return {"tokens": PackedInt64Array(), "acentos": PackedInt64Array()}
	# Remove o último espaço e adiciona EOS.
	if tokens[tokens.size() - 1] == 3:
		tokens.remove_at(tokens.size() - 1)
		acentos.remove_at(acentos.size() - 1)
	tokens.append(2)
	acentos.append(0)
	return {"tokens": tokens, "acentos": acentos}

func _mapear_fonema(fonema: String) -> Array[String]:
	var mapa := {
		"ɪ":"i", "iː":"i", "ts":"t", "dz":"d", "h":"x", "ɹ":"ɾ",
		"θ":"s", "ð":"d", "c":"k", "ɐ":"a", "ɑ":"a", "ɑː":"a",
		"ɒ":"ɔ", "ɔː":"ɔ", "uː":"u", "ɛː":"ɛ", "eː":"e", "oː":"o",
		"ɚ":"e", "oʊ":"o", "əʊ":"o", "ʔ":"", "ç":"x", "χ":"x",
		"ʁ":"x", "ɣ":"ɡ", "β":"v", "ɫ":"l", "ɬ":"l", "ɻ":"ɾ",
		"ʀ":"x", "ø":"e", "œ":"ɛ", "ɨ":"i", "ʉ":"u", "ɑ̃":"ɐ̃",
		"ɔ̃":"õ", "ɛ̃":"e", "ĩ":"i", "ẽ":"e", "ã":"ɐ̃",
		"dʑ":"dʒ", "tɕ":"tʃ", "ɕ":"ʃ", "ʑ":"ʒ", "ʝ":"j", "ɟ":"dʒ"
	}
	if mapa.has(fonema):
		var convertido: String = str(mapa[fonema])
		return [] if convertido.is_empty() else [convertido]
	if ID.has(fonema):
		return [fonema]
	# eSpeak pode anexar marcas Unicode; tenta a forma sem duração.
	var simples := fonema.replace("ː", "")
	if ID.has(simples):
		return [simples]
	return ["<sp>"]

func _eh_vogal(fonema: String) -> bool:
	return fonema in ["a", "aː", "e", "ɛ", "i", "o", "ɔ", "u", "ə", "æ", "y", "ʊ", "ɐ̃", "ũ", "õ", "eɪ", "aɪ", "oɪ", "aʊ", "eʊ", "iʊ", "ɛʊ", "uɪ", "ɛɪ", "ɔɪ", "ɐ̃ʊ̃"]

func inicializar() -> bool:
	modelo = OnnxLoader.new()
	pronto = modelo.load_model(_caminho_modelo())
	if not pronto:
		push_error("TinyVoca: " + modelo.get_last_error())
	return pronto

func gerar_tokens(tokens: PackedInt64Array, acentos: PackedInt64Array,
		voz: int = 0, velocidade: float = 1.0,
		tom: float = 0.0, variacao: float = 1.0) -> AudioStreamWAV:
	if not pronto or tokens.is_empty() or tokens.size() != acentos.size():
		return null
	var forma_tokens := PackedInt64Array([1, tokens.size()])
	if not modelo.set_input_i64("tokens", tokens, forma_tokens):
		push_error("TinyVoca tokens: " + modelo.get_last_error())
		return null
	if not modelo.set_input_i64("stress", acentos, forma_tokens):
		push_error("TinyVoca stress: " + modelo.get_last_error())
		return null
	if not modelo.set_input_i64("voice", PackedInt64Array([voz]), PackedInt64Array([1])):
		push_error("TinyVoca voice: " + modelo.get_last_error())
		return null
	if not modelo.set_input("speed", PackedFloat32Array([velocidade]), PackedInt64Array([1])):
		return null
	if not modelo.set_input("pitch_shift", PackedFloat32Array([tom]), PackedInt64Array([1])):
		return null
	if not modelo.set_input("pitch_range", PackedFloat32Array([variacao]), PackedInt64Array([1])):
		return null
	if not modelo.run(PackedStringArray(["audio"])):
		push_error("TinyVoca execução: " + modelo.get_last_error())
		return null
	var amostras: PackedFloat32Array = modelo.get_output("audio")
	if amostras.is_empty():
		return null
	var pcm := PackedByteArray()
	pcm.resize(amostras.size() * 2)
	for i in amostras.size():
		var valor := clampf(amostras[i], -1.0, 1.0)
		var inteiro := int(round(valor * 32767.0))
		pcm.encode_s16(i * 2, inteiro)
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = SAMPLE_RATE
	audio.stereo = false
	audio.data = pcm
	return audio
