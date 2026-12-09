extends Node

signal estado_lido(posicoes: PackedStringArray)

const TOTAL_POSICOES := 15
const LETRAS := {
	"124": "A", "122": "B", "121": "C", "120": "D", "118": "E", "117": "F",
	"116": "G", "141": "H", "114": "I", "153": "J", "229": "K", "110": "L",
	"109": "M", "108": "N", "107": "O", "106": "P", "105": "Q", "227": "R",
	"103": "S", "102": "T", "101": "U", "226": "V", "99": "W", "225": "X",
	"214": "Y", "94": "Z", "59": "Á", "58": "É", "57": "Í", "182": "Ó",
	"154": "Ú", "240": "-", "60": "Ç", "30": "Ü", "156": "Ã", "180": "Õ",
	"242": "À", "54": "Â", "53": "Ê", "181": "Ô",
}

var caminho := ""
var _anterior := PackedStringArray()
var _timer: Timer

func iniciar() -> void:
	if caminho.is_empty():
		var wine := OS.get_environment("HOME")
		if wine.is_empty():
			wine = OS.get_environment("USERPROFILE")
		var padrao := wine.path_join(".wine/drive_c/temp/blocks.txt")
		caminho = padrao
		for candidato in [padrao, OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("blocks.txt"), "C:/temp/blocks.txt", "/tmp/blocks.txt"]:
			if FileAccess.file_exists(candidato):
				caminho = candidato
				break
	_timer = Timer.new()
	_timer.wait_time = 0.5
	_timer.timeout.connect(_verificar)
	add_child(_timer)
	_timer.start()
	_verificar()

func parar() -> void:
	_timer.stop()

func corresponde(posicoes: PackedStringArray) -> bool:
	return _ler() == posicoes

func _verificar() -> void:
	var posicoes := _ler()
	if posicoes == _anterior:
		estado_lido.emit(posicoes)
	_anterior = posicoes

func _ler() -> PackedStringArray:
	var arquivo := FileAccess.open(caminho, FileAccess.READ)
	if arquivo == null:
		return PackedStringArray()
	return interpretar(arquivo.get_as_text())

static func interpretar(conteudo: String) -> PackedStringArray:
	var campos := conteudo.strip_edges().replace("\r\n", "\n").replace("\r", "\n").replace("\n", ",").split(",")
	if campos.size() != TOTAL_POSICOES and campos.size() != TOTAL_POSICOES + 2:
		return PackedStringArray()
	var posicoes := PackedStringArray()
	for i in range(campos.size()):
		var campo := campos[i].strip_edges()
		if campo.to_lower() in ["", "vazio", "empty", "none", "null"]:
			campo = "0"
		if not campo.is_valid_int() or (i >= TOTAL_POSICOES and campo != "0"):
			return PackedStringArray()
		if i < TOTAL_POSICOES:
			posicoes.append(str(int(campo)))
	return posicoes
