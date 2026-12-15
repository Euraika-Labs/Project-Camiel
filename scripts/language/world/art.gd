## Original picture-book art for the language world, drawn as SVG and rasterized
## at runtime with Image.load_svg_from_string(). Nothing is imported, nothing is
## fetched, nothing contains letters: every picture reads without reading.
##
## icon(id) serves the 40 core words, the six adventure ids and the interface ids
## (home, garden, explore, repeat, back, play, parent). texture(id, variant, size)
## also serves the composed world cards: "groot"/"klein"/"nat"/"droog" and the
## place words "in"/"op"/"onder"/"naast" draw their variant (a carrier word such as
## "bal" or "appel") in that concrete relation.
extends RefCounted

const OUTLINE := "#3d2b1f"
const STROKE := " stroke=\"#3d2b1f\" stroke-width=\"6\" stroke-linejoin=\"round\" stroke-linecap=\"round\""

const WORDS: Array[String] = [
	"hond", "kat", "vogel", "konijn", "bal", "beer", "auto", "pop",
	"appel", "banaan", "brood", "water", "deur", "raam", "tafel", "stoel",
	"boom", "bloem", "gras", "plas", "neus", "oor", "oog", "poot",
	"lopen", "springen", "eten", "drinken", "slapen", "zitten", "zoeken", "spelen",
	"groot", "klein", "nat", "droog", "in", "op", "onder", "naast",
]
const ADVENTURES: Array[String] = ["bal_kwijt", "honger", "dieren_verstopt", "regen", "opruimen", "slapen"]
const INTERFACE: Array[String] = ["home", "garden", "explore", "repeat", "back", "play", "parent"]
## Words whose card shows another word in a relation, and the carrier they use
## when the round gives no variant.
const CARRIED := {
	"groot": "bal", "klein": "bal", "nat": "hond", "droog": "hond",
	"in": "bal", "op": "bal", "onder": "bal", "naast": "bal",
}
const VERBS: Array[String] = ["lopen", "springen", "eten", "drinken", "slapen", "zitten", "zoeken", "spelen"]

static var _cache := {}


## A 256-pixel icon. Adventure ids take priority over the verb of the same name
## only through adventure_icon(); "slapen" here is the verb picture.
static func icon(id: String) -> Texture2D:
	return texture(id, "", 256)


## The adventure tile picture ("slapen" is a night sky, not the sleeping bear).
static func adventure_icon(id: String) -> Texture2D:
	return texture("adv_" + id, "", 256)


static func has_art(id: String) -> bool:
	return not svg(id).is_empty()


## A rasterized picture. variant is only used by the carried words.
static func texture(id: String, variant := "", size := 256, reference := "") -> Texture2D:
	var key := "%s|%s|%d|%s" % [id, variant, size, reference]
	if _cache.has(key):
		return _cache[key]
	var source := svg(id, variant, reference)
	if source.is_empty():
		push_warning("Language art has no picture for '%s'" % id)
		return null
	var image := Image.new()
	if image.load_svg_from_string(source, float(size) / 256.0) != OK:
		push_warning("Language art could not draw '%s'" % id)
		return null
	if size > 256:
		image.generate_mipmaps()
	var made := ImageTexture.create_from_image(image)
	_cache[key] = made
	return made


## The SVG document for an id, or "" when there is no picture.
static func svg(id: String, variant := "", reference := "") -> String:
	var body := _body(id, variant)
	if id in ["op", "onder", "naast", "in"] and reference in ["boom", "auto", "stoel", "tafel"]:
		var prop := _g(_plain(reference), 36, 60, 0.72)
		var object := _plain(variant)
		match id:
			"naast": body = _g(_plain(reference), 0, 68, 0.68) + _g(object, 166, 145, 0.36)
			"in": body = prop + _g(object, 84, 74 if reference == "boom" else 90, 0.34)
			"onder": body = prop + _g(object, 88, 174, 0.31)
			"op": body = prop + _g(object, 78, 70 if reference == "stoel" else 28, 0.39)
	if body.is_empty():
		return ""
	return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"256\" height=\"256\" viewBox=\"0 0 256 256\">" + body.replace("@", STROKE) + "</svg>"


static func _body(id: String, variant := "") -> String:
	if CARRIED.has(id):
		var carrier := variant if not variant.is_empty() and variant != id and not CARRIED.has(variant) else String(CARRIED[id])
		var inner := _plain(carrier)
		if inner.is_empty():
			inner = _plain(String(CARRIED[id]))
		return _carried(id, inner)
	if id.begins_with("adv_"):
		return _adventure(id.substr(4))
	if id in INTERFACE or (id in ADVENTURES and id != "slapen"):
		return _adventure(id)
	return _plain(id)


# --- shared pieces -----------------------------------------------------------

static func _g(fragment: String, x: float, y: float, s: float) -> String:
	return "<g transform=\"translate(%s %s) scale(%s)\">%s</g>" % [str(x), str(y), str(s), fragment]


static func _drop(x: float, y: float, s := 1.0, fill := "#4fb3f0") -> String:
	return "<path transform=\"translate(%s %s) scale(%s)\" d=\"M0 -22 C-8 -8 -12 0 -12 6 C-12 13 -6 18 0 18 C6 18 12 13 12 6 C12 0 8 -8 0 -22 Z\" fill=\"%s\" @/>" % [str(x), str(y), str(s), fill]


static func _star(x: float, y: float, s := 1.0, fill := "#ffd23f") -> String:
	return "<path transform=\"translate(%s %s) scale(%s)\" d=\"M0 -20 L6 -6 L20 -6 L9 3 L13 18 L0 9 L-13 18 L-9 3 L-20 -6 L-6 -6 Z\" fill=\"%s\" @/>" % [str(x), str(y), str(s), fill]


static func _cloud(x: float, y: float, s := 1.0, fill := "#ffffff") -> String:
	return "<path transform=\"translate(%s %s) scale(%s)\" d=\"M-62 22 C-86 22 -88 -10 -62 -12 C-60 -42 -22 -46 -12 -24 C-2 -50 42 -46 42 -16 C68 -20 80 22 52 22 Z\" fill=\"%s\" @/>" % [str(x), str(y), str(s), fill]


static func _sun(x: float, y: float, s := 1.0) -> String:
	var rays := "<path d=\"M0 -46 v-14 M0 46 v14 M-46 0 h-14 M46 0 h14 M-33 -33 l-10 -10 M33 33 l10 10 M-33 33 l-10 10 M33 -33 l10 -10\" fill=\"none\" stroke=\"#f2a516\" stroke-width=\"9\" stroke-linecap=\"round\"/>"
	return "<g transform=\"translate(%s %s) scale(%s)\">%s<circle cx=\"0\" cy=\"0\" r=\"34\" fill=\"#ffd23f\" @/></g>" % [str(x), str(y), str(s), rays]


static func _paw_print(x: float, y: float, s := 1.0, angle := 0.0) -> String:
	return "<g transform=\"translate(%s %s) rotate(%s) scale(%s)\" fill=\"#7a5a3a\"><ellipse cx=\"0\" cy=\"8\" rx=\"14\" ry=\"12\"/><circle cx=\"-15\" cy=\"-10\" r=\"6\"/><circle cx=\"-5\" cy=\"-18\" r=\"6\"/><circle cx=\"7\" cy=\"-18\" r=\"6\"/><circle cx=\"16\" cy=\"-9\" r=\"6\"/></g>" % [str(x), str(y), str(angle), str(s)]


const BUSH := "<path d=\"M30 236 C8 236 8 196 36 190 C28 150 76 134 96 158 C104 118 160 118 168 154 C190 136 232 154 222 192 C248 200 246 236 222 236 Z\" fill=\"#4caf50\" @/><path d=\"M70 200 q14 -12 28 0 M140 176 q14 -12 28 0 M160 214 q12 -10 24 0\" fill=\"none\" stroke=\"#2e7d32\" stroke-width=\"5\" stroke-linecap=\"round\"/>"


## The teddy bear who acts out the verbs. pose: stand|walk|jump.
## arms: down|up|mouth|brow. eyes: open|closed|side. prop goes under the front arm.
static func _bear(pose := "stand", arms := "down", eyes := "open", prop := "") -> String:
	var fur := "#a8693a"
	var light := "#e3b07e"
	var out := "<circle cx=\"84\" cy=\"58\" r=\"22\" fill=\"%s\" @/><circle cx=\"172\" cy=\"58\" r=\"22\" fill=\"%s\" @/>" % [fur, fur]
	out += "<circle cx=\"84\" cy=\"58\" r=\"10\" fill=\"%s\"/><circle cx=\"172\" cy=\"58\" r=\"10\" fill=\"%s\"/>" % [light, light]
	var leg := func(x: float, y: float, angle: float) -> String:
		return "<g transform=\"rotate(%s %s %s)\"><ellipse cx=\"%s\" cy=\"%s\" rx=\"24\" ry=\"15\" fill=\"%s\" @/><ellipse cx=\"%s\" cy=\"%s\" rx=\"11\" ry=\"7\" fill=\"%s\"/></g>" % [str(angle), str(x), str(y), str(x), str(y), fur, str(x), str(y + 2), light]
	var arm := func(x: float, y: float, angle: float) -> String:
		return "<ellipse cx=\"%s\" cy=\"%s\" rx=\"17\" ry=\"30\" fill=\"%s\" @ transform=\"rotate(%s %s %s)\"/>" % [str(x), str(y), fur, str(angle), str(x), str(y)]
	var legs := ""
	match pose:
		"walk":
			legs = leg.call(92, 224, -28) + leg.call(166, 218, 30)
		"jump":
			legs = leg.call(100, 220, 35) + leg.call(156, 220, -35)
		_:
			legs = leg.call(98, 226, 0) + leg.call(158, 226, 0)
	var back_arms := ""
	var front_arm := ""
	match arms:
		"up":
			back_arms = arm.call(70, 118, -35) + arm.call(186, 118, 35)
		"mouth":
			back_arms = arm.call(76, 168, 25)
			front_arm = arm.call(158, 142, -58)
		"brow":
			back_arms = arm.call(76, 168, 25)
			front_arm = arm.call(168, 78, -78)
		_:
			if pose == "walk":
				back_arms = arm.call(78, 160, 50) + arm.call(180, 170, -10)
			else:
				back_arms = arm.call(76, 168, 25) + arm.call(180, 168, -25)
	# Body first, then legs and arms over its edge, then the head on top.
	out += "<ellipse cx=\"128\" cy=\"180\" rx=\"54\" ry=\"50\" fill=\"%s\" @/><ellipse cx=\"128\" cy=\"188\" rx=\"31\" ry=\"30\" fill=\"%s\"/>" % [fur, light]
	out += legs + back_arms
	out += "<circle cx=\"128\" cy=\"96\" r=\"50\" fill=\"%s\" @/><ellipse cx=\"128\" cy=\"116\" rx=\"24\" ry=\"18\" fill=\"%s\" @/>" % [fur, light]
	out += "<ellipse cx=\"128\" cy=\"107\" rx=\"9\" ry=\"6\" fill=\"#2b1d14\"/><path d=\"M128 113 v6 M120 121 q8 6 16 0\" fill=\"none\" @/>"
	match eyes:
		"closed":
			out += "<path d=\"M100 88 q8 7 16 0 M140 88 q8 7 16 0\" fill=\"none\" @/>"
		"side":
			out += "<circle cx=\"102\" cy=\"86\" r=\"7\" fill=\"#2b1d14\"/><circle cx=\"142\" cy=\"86\" r=\"7\" fill=\"#2b1d14\"/><circle cx=\"104\" cy=\"84\" r=\"2.5\" fill=\"#fff\"/><circle cx=\"144\" cy=\"84\" r=\"2.5\" fill=\"#fff\"/>"
		_:
			out += "<circle cx=\"108\" cy=\"86\" r=\"7\" fill=\"#2b1d14\"/><circle cx=\"148\" cy=\"86\" r=\"7\" fill=\"#2b1d14\"/><circle cx=\"110\" cy=\"84\" r=\"2.5\" fill=\"#fff\"/><circle cx=\"150\" cy=\"84\" r=\"2.5\" fill=\"#fff\"/>"
	out += "<circle cx=\"104\" cy=\"104\" r=\"6\" fill=\"#ef9aa8\" opacity=\".6\"/><circle cx=\"152\" cy=\"104\" r=\"6\" fill=\"#ef9aa8\" opacity=\".6\"/>"
	out += "<path d=\"M128 142 L106 131 L106 153 Z M128 142 L150 131 L150 153 Z\" fill=\"#ef4f4f\" @/><circle cx=\"128\" cy=\"142\" r=\"7\" fill=\"#ef4f4f\" @/>"
	return out + prop + front_arm


# --- the 40 words and the pictures they need ---------------------------------

static func _plain(id: String) -> String:
	match id:
		"hond":
			return "<path d=\"M178 196 C214 190 228 160 214 136 C206 150 200 168 176 178 Z\" fill=\"#c98b4f\" @/>" \
				+ "<path d=\"M80 236 C70 190 84 150 128 148 C172 150 186 190 176 236 Z\" fill=\"#d9a066\" @/>" \
				+ "<path d=\"M106 236 C104 200 112 172 128 170 C144 172 152 200 150 236 Z\" fill=\"#f4dcb8\"/>" \
				+ "<ellipse cx=\"106\" cy=\"234\" rx=\"20\" ry=\"10\" fill=\"#f4dcb8\" @/><ellipse cx=\"150\" cy=\"234\" rx=\"20\" ry=\"10\" fill=\"#f4dcb8\" @/>" \
				+ "<circle cx=\"128\" cy=\"104\" r=\"54\" fill=\"#d9a066\" @/>" \
				+ "<path d=\"M82 74 C56 84 50 130 64 152 C80 148 94 120 96 90 Z\" fill=\"#8a5a33\" @/><path d=\"M174 74 C200 84 206 130 192 152 C176 148 162 120 160 90 Z\" fill=\"#8a5a33\" @/>" \
				+ "<ellipse cx=\"128\" cy=\"128\" rx=\"30\" ry=\"22\" fill=\"#f4dcb8\" @/><ellipse cx=\"128\" cy=\"116\" rx=\"12\" ry=\"9\" fill=\"#2b1d14\"/>" \
				+ "<path d=\"M122 138 q6 16 12 0 Z\" fill=\"#ef7b8b\" @/><path d=\"M128 125 v8 M114 134 q14 10 28 0\" fill=\"none\" @/>" \
				+ "<circle cx=\"106\" cy=\"96\" r=\"8\" fill=\"#2b1d14\"/><circle cx=\"150\" cy=\"96\" r=\"8\" fill=\"#2b1d14\"/><circle cx=\"109\" cy=\"93\" r=\"3\" fill=\"#fff\"/><circle cx=\"153\" cy=\"93\" r=\"3\" fill=\"#fff\"/>"
		"kat":
			return "<path d=\"M168 228 C214 228 224 186 204 162 C198 178 204 206 164 210 Z\" fill=\"#f0a04b\" @/>" \
				+ "<path d=\"M86 236 C80 196 96 160 128 158 C160 160 176 196 170 236 Z\" fill=\"#f0a04b\" @/>" \
				+ "<ellipse cx=\"128\" cy=\"206\" rx=\"22\" ry=\"26\" fill=\"#fde3c0\"/>" \
				+ "<ellipse cx=\"108\" cy=\"234\" rx=\"16\" ry=\"9\" fill=\"#fde3c0\" @/><ellipse cx=\"148\" cy=\"234\" rx=\"16\" ry=\"9\" fill=\"#fde3c0\" @/>" \
				+ "<path d=\"M78 98 L82 34 L124 66 Z\" fill=\"#f0a04b\" @/><path d=\"M178 98 L174 34 L132 66 Z\" fill=\"#f0a04b\" @/>" \
				+ "<path d=\"M88 78 L90 52 L108 66 Z M168 78 L166 52 L148 66 Z\" fill=\"#f6b6c3\"/>" \
				+ "<ellipse cx=\"128\" cy=\"106\" rx=\"58\" ry=\"48\" fill=\"#f0a04b\" @/>" \
				+ "<path d=\"M116 62 v14 M128 58 v18 M140 62 v14\" fill=\"none\" stroke=\"#c46f1e\" stroke-width=\"6\" stroke-linecap=\"round\"/>" \
				+ "<ellipse cx=\"104\" cy=\"100\" rx=\"11\" ry=\"13\" fill=\"#8fd16f\" @/><ellipse cx=\"152\" cy=\"100\" rx=\"11\" ry=\"13\" fill=\"#8fd16f\" @/>" \
				+ "<ellipse cx=\"104\" cy=\"101\" rx=\"4\" ry=\"10\" fill=\"#2b1d14\"/><ellipse cx=\"152\" cy=\"101\" rx=\"4\" ry=\"10\" fill=\"#2b1d14\"/>" \
				+ "<path d=\"M120 118 h16 l-8 9 Z\" fill=\"#ef7b8b\" @/><path d=\"M128 127 q-8 10 -16 4 M128 127 q8 10 16 4\" fill=\"none\" @/>" \
				+ "<path d=\"M94 120 h-36 M94 128 l-34 9 M162 120 h36 M162 128 l34 9\" fill=\"none\" stroke=\"#3d2b1f\" stroke-width=\"4\" stroke-linecap=\"round\"/>"
		"vogel":
			return "<path d=\"M118 200 v30 M140 200 v30 M108 232 h18 M130 232 h18\" fill=\"none\" stroke=\"#e08a2c\" stroke-width=\"7\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M182 140 L234 114 L228 160 Z\" fill=\"#3f86d6\" @/>" \
				+ "<ellipse cx=\"136\" cy=\"150\" rx=\"66\" ry=\"58\" fill=\"#5aa7f0\" @/><ellipse cx=\"120\" cy=\"172\" rx=\"38\" ry=\"28\" fill=\"#d6ecff\"/>" \
				+ "<path d=\"M140 136 C178 126 198 160 178 184 C160 188 142 172 140 136 Z\" fill=\"#3f86d6\" @/>" \
				+ "<path d=\"M76 126 L40 140 L78 154 Z\" fill=\"#f7a531\" @/>" \
				+ "<path d=\"M112 94 q6 -24 24 -16 q-12 6 -6 20\" fill=\"#3f86d6\" @/>" \
				+ "<circle cx=\"100\" cy=\"124\" r=\"10\" fill=\"#2b1d14\"/><circle cx=\"103\" cy=\"121\" r=\"3.5\" fill=\"#fff\"/><circle cx=\"96\" cy=\"146\" r=\"7\" fill=\"#ef9aa8\" opacity=\".7\"/>"
		"konijn":
			return "<path d=\"M96 104 C80 60 84 12 104 10 C124 10 122 60 118 104 Z\" fill=\"#eceae6\" @/><path d=\"M160 104 C176 60 172 12 152 10 C132 10 134 60 138 104 Z\" fill=\"#eceae6\" @/>" \
				+ "<path d=\"M101 92 C93 60 95 30 104 27 C113 30 113 60 110 92 Z M155 92 C163 60 161 30 152 27 C143 30 143 60 146 92 Z\" fill=\"#f6b6c3\"/>" \
				+ "<path d=\"M84 236 C76 194 96 160 128 158 C160 160 180 194 172 236 Z\" fill=\"#eceae6\" @/><ellipse cx=\"128\" cy=\"206\" rx=\"24\" ry=\"24\" fill=\"#fff\"/>" \
				+ "<ellipse cx=\"98\" cy=\"234\" rx=\"26\" ry=\"10\" fill=\"#fff\" @/><ellipse cx=\"158\" cy=\"234\" rx=\"26\" ry=\"10\" fill=\"#fff\" @/>" \
				+ "<circle cx=\"128\" cy=\"124\" r=\"46\" fill=\"#eceae6\" @/>" \
				+ "<circle cx=\"98\" cy=\"138\" r=\"9\" fill=\"#f6b6c3\"/><circle cx=\"158\" cy=\"138\" r=\"9\" fill=\"#f6b6c3\"/>" \
				+ "<circle cx=\"110\" cy=\"118\" r=\"7\" fill=\"#2b1d14\"/><circle cx=\"146\" cy=\"118\" r=\"7\" fill=\"#2b1d14\"/><circle cx=\"112\" cy=\"116\" r=\"2.5\" fill=\"#fff\"/><circle cx=\"148\" cy=\"116\" r=\"2.5\" fill=\"#fff\"/>" \
				+ "<path d=\"M121 132 h14 l-7 8 Z\" fill=\"#ef7b8b\" @/><path d=\"M128 140 q-7 8 -14 3 M128 140 q7 8 14 3\" fill=\"none\" @/>" \
				+ "<rect x=\"121\" y=\"146\" width=\"14\" height=\"10\" rx=\"2\" fill=\"#fff\" @/>"
		"bal":
			return "<circle cx=\"128\" cy=\"150\" r=\"86\" fill=\"#ffffff\" @/>" \
				+ "<path d=\"M128 64 C88 90 80 200 128 236 C70 228 42 180 42 150 C42 106 80 66 128 64 Z\" fill=\"#ef4f4f\"/>" \
				+ "<path d=\"M128 64 C168 90 176 200 128 236 C186 228 214 180 214 150 C214 106 176 66 128 64 Z\" fill=\"#3f86d6\"/>" \
				+ "<path d=\"M128 64 C110 100 110 200 128 236 C146 200 146 100 128 64 Z\" fill=\"#ffd23f\"/>" \
				+ "<circle cx=\"128\" cy=\"150\" r=\"86\" fill=\"none\" @/><path d=\"M128 64 C88 90 80 200 128 236 M128 64 C168 90 176 200 128 236\" fill=\"none\" stroke=\"#3d2b1f\" stroke-width=\"3\"/>" \
				+ "<ellipse cx=\"90\" cy=\"108\" rx=\"20\" ry=\"10\" fill=\"#fff\" opacity=\".75\" transform=\"rotate(-38 90 108)\"/>"
		"beer":
			return _bear()
		"auto":
			return "<path d=\"M28 178 C28 158 40 150 60 148 L88 108 C94 100 102 96 112 96 L164 96 C176 96 184 102 190 110 L214 148 C230 150 238 162 238 178 L238 198 L28 198 Z\" fill=\"#ef4f4f\" @/>" \
				+ "<path d=\"M98 142 L116 110 L140 110 L140 142 Z\" fill=\"#bfe6ff\" @/><path d=\"M152 142 L152 110 L170 110 L194 142 Z\" fill=\"#bfe6ff\" @/>" \
				+ "<path d=\"M146 148 v42\" fill=\"none\" @/><rect x=\"156\" y=\"156\" width=\"18\" height=\"6\" rx=\"3\" fill=\"#3d2b1f\"/>" \
				+ "<circle cx=\"228\" cy=\"168\" r=\"7\" fill=\"#ffd23f\" @/><rect x=\"24\" y=\"164\" width=\"12\" height=\"12\" rx=\"3\" fill=\"#ff9f43\" @/>" \
				+ "<circle cx=\"78\" cy=\"200\" r=\"27\" fill=\"#3a3a3a\" @/><circle cx=\"78\" cy=\"200\" r=\"11\" fill=\"#dddddd\"/>" \
				+ "<circle cx=\"190\" cy=\"200\" r=\"27\" fill=\"#3a3a3a\" @/><circle cx=\"190\" cy=\"200\" r=\"11\" fill=\"#dddddd\"/>"
		"pop":
			return "<circle cx=\"70\" cy=\"94\" r=\"22\" fill=\"#e2a23b\" @/><circle cx=\"186\" cy=\"94\" r=\"22\" fill=\"#e2a23b\" @/>" \
				+ "<path d=\"M60 72 l-12 -10 l2 18 Z M196 72 l12 -10 l-2 18 Z\" fill=\"#ef4f4f\" @/>" \
				+ "<rect x=\"104\" y=\"214\" width=\"16\" height=\"24\" rx=\"6\" fill=\"#f6c9a4\" @/><rect x=\"136\" y=\"214\" width=\"16\" height=\"24\" rx=\"6\" fill=\"#f6c9a4\" @/>" \
				+ "<ellipse cx=\"110\" cy=\"240\" rx=\"15\" ry=\"8\" fill=\"#c0392b\" @/><ellipse cx=\"146\" cy=\"240\" rx=\"15\" ry=\"8\" fill=\"#c0392b\" @/>" \
				+ "<path d=\"M102 150 L76 196 M154 150 L180 196\" fill=\"none\" stroke=\"#3d2b1f\" stroke-width=\"22\" stroke-linecap=\"round\"/><path d=\"M102 150 L76 196 M154 150 L180 196\" fill=\"none\" stroke=\"#f6c9a4\" stroke-width=\"11\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M102 138 L70 222 L186 222 L154 138 Z\" fill=\"#ef6fa8\" @/>" \
				+ "<circle cx=\"110\" cy=\"184\" r=\"6\" fill=\"#fff\"/><circle cx=\"138\" cy=\"200\" r=\"6\" fill=\"#fff\"/><circle cx=\"150\" cy=\"170\" r=\"6\" fill=\"#fff\"/><circle cx=\"94\" cy=\"208\" r=\"6\" fill=\"#fff\"/><circle cx=\"166\" cy=\"208\" r=\"6\" fill=\"#fff\"/>" \
				+ "<circle cx=\"128\" cy=\"96\" r=\"46\" fill=\"#f6c9a4\" @/><path d=\"M82 92 C84 46 172 46 174 92 C150 70 106 70 82 92 Z\" fill=\"#e2a23b\" @/>" \
				+ "<circle cx=\"110\" cy=\"100\" r=\"6\" fill=\"#2b1d14\"/><circle cx=\"146\" cy=\"100\" r=\"6\" fill=\"#2b1d14\"/><circle cx=\"100\" cy=\"114\" r=\"7\" fill=\"#ef9aa8\" opacity=\".8\"/><circle cx=\"156\" cy=\"114\" r=\"7\" fill=\"#ef9aa8\" opacity=\".8\"/>" \
				+ "<path d=\"M114 118 q14 12 28 0\" fill=\"none\" @/>"
		"appel":
			return "<path d=\"M128 92 C96 70 46 84 46 144 C46 200 90 238 128 222 C166 238 210 200 210 144 C210 84 160 70 128 92 Z\" fill=\"#e8413c\" @/>" \
				+ "<path d=\"M128 94 C128 74 134 60 142 50\" fill=\"none\" stroke=\"#6b4423\" stroke-width=\"9\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M138 68 C150 44 184 42 194 56 C180 74 156 78 138 68 Z\" fill=\"#5cb85c\" @/>" \
				+ "<ellipse cx=\"86\" cy=\"128\" rx=\"12\" ry=\"24\" fill=\"#fff\" opacity=\".5\" transform=\"rotate(20 86 128)\"/>"
		"banaan":
			return "<path d=\"M50 72 C40 150 100 222 202 202 C216 198 218 186 206 182 C120 190 84 140 76 76 Z\" fill=\"#ffd93d\" @/>" \
				+ "<path d=\"M72 100 C86 160 130 188 190 192\" fill=\"none\" stroke=\"#e0b520\" stroke-width=\"6\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M50 74 L46 50 L68 46 L76 78 Z\" fill=\"#8a6a2a\" @/><circle cx=\"208\" cy=\"192\" r=\"6\" fill=\"#5a3d1a\"/>"
		"brood":
			return "<path d=\"M34 202 L34 150 C34 100 80 82 128 82 C176 82 222 100 222 150 L222 202 C222 214 214 222 202 222 L54 222 C42 222 34 214 34 202 Z\" fill=\"#d98f45\" @/>" \
				+ "<path d=\"M50 150 C50 112 86 98 128 98 C170 98 206 112 206 150\" fill=\"none\" stroke=\"#f2c27f\" stroke-width=\"10\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M78 112 l18 26 M118 104 l18 30 M160 110 l18 26\" fill=\"none\" stroke=\"#8a4f1d\" stroke-width=\"7\" stroke-linecap=\"round\"/>" \
				+ "<circle cx=\"70\" cy=\"176\" r=\"3\" fill=\"#fff5df\"/><circle cx=\"120\" cy=\"186\" r=\"3\" fill=\"#fff5df\"/><circle cx=\"176\" cy=\"172\" r=\"3\" fill=\"#fff5df\"/><circle cx=\"150\" cy=\"200\" r=\"3\" fill=\"#fff5df\"/>"
		"water":
			return "<path d=\"M78 62 L94 226 C95 234 100 238 108 238 L148 238 C156 238 161 234 162 226 L178 62 Z\" fill=\"#eef8ff\"/>" \
				+ "<path d=\"M84 112 L95 226 C96 232 100 234 108 234 L148 234 C156 234 160 232 161 226 L172 112 C150 124 106 100 84 112 Z\" fill=\"#4fb3f0\"/>" \
				+ "<path d=\"M78 62 L94 226 C95 234 100 238 108 238 L148 238 C156 238 161 234 162 226 L178 62 Z\" fill=\"none\" @/>" \
				+ "<path d=\"M102 82 L111 208\" fill=\"none\" stroke=\"#fff\" stroke-width=\"8\" stroke-linecap=\"round\" opacity=\".85\"/>" \
				+ _drop(204, 70, 1.3) + _drop(46, 120, 0.9)
		"deur":
			return "<rect x=\"56\" y=\"18\" width=\"144\" height=\"222\" rx=\"8\" fill=\"#f2e6cf\" @/>" \
				+ "<rect x=\"72\" y=\"34\" width=\"112\" height=\"206\" rx=\"6\" fill=\"#3f86d6\" @/>" \
				+ "<rect x=\"88\" y=\"50\" width=\"80\" height=\"58\" rx=\"10\" fill=\"#bfe6ff\" @/><rect x=\"88\" y=\"128\" width=\"80\" height=\"90\" rx=\"8\" fill=\"#3577c2\" @/>" \
				+ "<circle cx=\"166\" cy=\"140\" r=\"9\" fill=\"#ffd23f\" @/><rect x=\"40\" y=\"236\" width=\"176\" height=\"14\" rx=\"5\" fill=\"#c0392b\" @/>"
		"raam":
			return "<rect x=\"24\" y=\"26\" width=\"208\" height=\"12\" rx=\"6\" fill=\"#a8693a\" @/>" \
				+ "<rect x=\"44\" y=\"44\" width=\"168\" height=\"152\" rx=\"8\" fill=\"#f7f3ea\" @/>" \
				+ "<rect x=\"58\" y=\"58\" width=\"64\" height=\"60\" rx=\"4\" fill=\"#9fd8ff\" @/><rect x=\"134\" y=\"58\" width=\"64\" height=\"60\" rx=\"4\" fill=\"#9fd8ff\" @/>" \
				+ "<rect x=\"58\" y=\"126\" width=\"64\" height=\"56\" rx=\"4\" fill=\"#9fd8ff\" @/><rect x=\"134\" y=\"126\" width=\"64\" height=\"56\" rx=\"4\" fill=\"#9fd8ff\" @/>" \
				+ "<ellipse cx=\"164\" cy=\"86\" rx=\"18\" ry=\"8\" fill=\"#fff\"/><path d=\"M68 72 l16 -10 M68 92 l30 -22\" fill=\"none\" stroke=\"#fff\" stroke-width=\"6\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M42 40 C70 84 58 150 38 202 L28 202 L28 40 Z\" fill=\"#ef6fa8\" @/><path d=\"M214 40 C186 84 198 150 218 202 L228 202 L228 40 Z\" fill=\"#ef6fa8\" @/>" \
				+ "<rect x=\"30\" y=\"194\" width=\"196\" height=\"20\" rx=\"6\" fill=\"#d9a066\" @/>"
		"tafel":
			return "<rect x=\"64\" y=\"130\" width=\"13\" height=\"84\" rx=\"4\" fill=\"#8a5a33\" @/><rect x=\"179\" y=\"130\" width=\"13\" height=\"84\" rx=\"4\" fill=\"#8a5a33\" @/>" \
				+ "<path d=\"M28 112 L228 112 L206 84 L50 84 Z\" fill=\"#d9a066\" @/><rect x=\"26\" y=\"110\" width=\"204\" height=\"22\" rx=\"5\" fill=\"#a8693a\" @/>" \
				+ "<rect x=\"38\" y=\"130\" width=\"19\" height=\"108\" rx=\"4\" fill=\"#a8693a\" @/><rect x=\"199\" y=\"130\" width=\"19\" height=\"108\" rx=\"4\" fill=\"#a8693a\" @/>"
		"stoel":
			return "<rect x=\"72\" y=\"30\" width=\"16\" height=\"130\" rx=\"5\" fill=\"#a8693a\" @/><rect x=\"168\" y=\"30\" width=\"16\" height=\"130\" rx=\"5\" fill=\"#a8693a\" @/>" \
				+ "<rect x=\"70\" y=\"40\" width=\"116\" height=\"24\" rx=\"8\" fill=\"#d9a066\" @/><rect x=\"70\" y=\"82\" width=\"116\" height=\"18\" rx=\"8\" fill=\"#d9a066\" @/>" \
				+ "<rect x=\"80\" y=\"154\" width=\"12\" height=\"62\" rx=\"4\" fill=\"#8a5a33\" @/><rect x=\"164\" y=\"154\" width=\"12\" height=\"62\" rx=\"4\" fill=\"#8a5a33\" @/>" \
				+ "<path d=\"M56 152 L200 152 L184 130 L72 130 Z\" fill=\"#d9a066\" @/><rect x=\"54\" y=\"150\" width=\"148\" height=\"18\" rx=\"5\" fill=\"#a8693a\" @/>" \
				+ "<rect x=\"60\" y=\"166\" width=\"16\" height=\"74\" rx=\"4\" fill=\"#a8693a\" @/><rect x=\"180\" y=\"166\" width=\"16\" height=\"74\" rx=\"4\" fill=\"#a8693a\" @/>"
		"boom":
			return "<ellipse cx=\"128\" cy=\"238\" rx=\"60\" ry=\"9\" fill=\"#7fcf6d\" @/>" \
				+ "<path d=\"M110 238 L116 148 L140 148 L146 238 Z\" fill=\"#8a5a33\" @/><path d=\"M128 190 l-20 -22\" fill=\"none\" stroke=\"#8a5a33\" stroke-width=\"10\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M128 20 C172 20 198 48 196 78 C224 90 228 140 198 156 C188 182 150 188 128 172 C106 188 68 182 58 156 C28 140 32 90 60 78 C58 48 84 20 128 20 Z\" fill=\"#5cb85c\" @/>" \
				+ "<path d=\"M92 96 q12 -10 24 0 M140 120 q12 -10 24 0 M100 146 q10 -8 20 0 M146 66 q10 -8 20 0\" fill=\"none\" stroke=\"#3e9a43\" stroke-width=\"6\" stroke-linecap=\"round\"/>"
		"bloem":
			var petals := ""
			for p: Vector2 in [Vector2(166, 94), Vector2(147, 127), Vector2(109, 127), Vector2(90, 94), Vector2(109, 61), Vector2(147, 61)]:
				petals += "<circle cx=\"%d\" cy=\"%d\" r=\"28\" fill=\"#ff8fc0\" @/>" % [int(p.x), int(p.y)]
			return "<path d=\"M128 238 C125 200 131 170 128 130\" fill=\"none\" stroke=\"#3e9a43\" stroke-width=\"11\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M128 206 C100 198 86 178 90 164 C110 166 126 184 128 206 Z\" fill=\"#5cb85c\" @/><path d=\"M129 190 C157 182 170 162 166 148 C146 150 131 168 129 190 Z\" fill=\"#5cb85c\" @/>" \
				+ petals + "<circle cx=\"128\" cy=\"94\" r=\"24\" fill=\"#ffd23f\" @/><circle cx=\"120\" cy=\"88\" r=\"4\" fill=\"#f2a516\"/><circle cx=\"136\" cy=\"98\" r=\"4\" fill=\"#f2a516\"/>"
		"gras":
			return "<path d=\"M40 236 C44 190 40 150 28 118 C56 150 66 196 70 236 Z\" fill=\"#5cb85c\" @/>" \
				+ "<path d=\"M68 236 C74 180 82 120 98 66 C104 130 100 190 104 236 Z\" fill=\"#7fcf6d\" @/>" \
				+ "<path d=\"M98 236 C106 170 122 118 150 86 C138 150 134 200 136 236 Z\" fill=\"#4caf50\" @/>" \
				+ "<path d=\"M128 236 C132 180 126 128 114 96 C146 130 160 190 164 236 Z\" fill=\"#7fcf6d\" @/>" \
				+ "<path d=\"M158 236 C168 180 186 138 214 108 C200 160 192 200 196 236 Z\" fill=\"#5cb85c\" @/>" \
				+ "<path d=\"M188 236 C192 200 208 178 232 162 C222 196 222 220 224 236 Z\" fill=\"#4caf50\" @/>" \
				+ "<rect x=\"20\" y=\"228\" width=\"216\" height=\"14\" rx=\"7\" fill=\"#8bc34a\" @/>"
		"plas":
			return "<path d=\"M38 202 C28 170 70 158 100 166 C120 150 172 150 192 166 C228 164 240 198 214 214 C196 232 150 234 124 228 C94 236 48 228 38 202 Z\" fill=\"#6cc3f5\" @/>" \
				+ "<ellipse cx=\"108\" cy=\"196\" rx=\"30\" ry=\"9\" fill=\"none\" stroke=\"#fff\" stroke-width=\"5\"/><ellipse cx=\"108\" cy=\"196\" rx=\"12\" ry=\"4\" fill=\"none\" stroke=\"#fff\" stroke-width=\"4\"/>" \
				+ "<ellipse cx=\"172\" cy=\"206\" rx=\"20\" ry=\"6\" fill=\"none\" stroke=\"#fff\" stroke-width=\"4\"/>" \
				+ _drop(96, 92, 1.0) + _drop(152, 60, 1.2) + _drop(196, 110, 0.9)
		"neus":
			return "<path d=\"M24 240 C24 120 66 52 128 52 C190 52 232 120 232 240 Z\" fill=\"#2b2420\" @/>" \
				+ "<path d=\"M104 52 C110 86 114 104 128 112 C142 104 146 86 152 52 Z\" fill=\"#fbf7f0\"/>" \
				+ "<ellipse cx=\"128\" cy=\"176\" rx=\"88\" ry=\"62\" fill=\"#fbf7f0\" @/>" \
				+ "<path d=\"M128 186 C90 186 74 152 86 128 C98 110 158 110 170 128 C182 152 166 186 128 186 Z\" fill=\"#231a16\" @/>" \
				+ "<ellipse cx=\"108\" cy=\"156\" rx=\"10\" ry=\"7\" fill=\"#000\"/><ellipse cx=\"148\" cy=\"156\" rx=\"10\" ry=\"7\" fill=\"#000\"/>" \
				+ "<ellipse cx=\"112\" cy=\"128\" rx=\"18\" ry=\"7\" fill=\"#fff\" opacity=\".6\"/>" \
				+ "<path d=\"M128 186 v18 M98 214 q30 20 60 0\" fill=\"none\" @/>" \
				+ "<path d=\"M40 110 q-10 -12 0 -24 q10 -12 0 -24 M216 110 q10 -12 0 -24 q-10 -12 0 -24\" fill=\"none\" stroke=\"#7fbfe8\" stroke-width=\"6\" stroke-linecap=\"round\"/>"
		"oor":
			return "<path d=\"M92 40 C150 14 214 50 206 118 C202 158 172 168 162 196 C152 228 112 242 92 216 C80 200 96 186 108 190 C126 196 130 170 142 150 C160 120 160 80 128 70 C100 62 84 80 84 100 C84 112 70 116 64 104 C58 80 68 52 92 40 Z\" fill=\"#f6c9a4\" @/>" \
				+ "<path d=\"M106 100 C108 84 130 82 138 98 C146 116 128 132 120 150\" fill=\"none\" stroke=\"#d99a76\" stroke-width=\"10\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M226 96 q16 24 0 48 M244 80 q12 40 0 80\" fill=\"none\" stroke=\"#7fbfe8\" stroke-width=\"8\" stroke-linecap=\"round\"/>"
		"oog":
			return "<path d=\"M22 138 C68 68 188 68 234 138 C188 208 68 208 22 138 Z\" fill=\"#fff\" @/>" \
				+ "<circle cx=\"128\" cy=\"138\" r=\"46\" fill=\"#8a5a33\" @/><circle cx=\"128\" cy=\"138\" r=\"30\" fill=\"#a8693a\"/><circle cx=\"128\" cy=\"138\" r=\"22\" fill=\"#1d1410\"/>" \
				+ "<circle cx=\"144\" cy=\"120\" r=\"11\" fill=\"#fff\"/><circle cx=\"114\" cy=\"152\" r=\"5\" fill=\"#fff\"/>" \
				+ "<path d=\"M58 98 l-14 -22 M94 80 l-6 -26 M128 74 v-28 M162 80 l6 -26 M198 98 l14 -22\" fill=\"none\" stroke=\"#3d2b1f\" stroke-width=\"7\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M22 138 C68 68 188 68 234 138 C188 208 68 208 22 138 Z\" fill=\"none\" @/>"
		"poot":
			return "<path d=\"M128 36 C70 36 32 88 38 150 C44 214 86 246 128 246 C170 246 212 214 218 150 C224 88 186 36 128 36 Z\" fill=\"#fbf7f0\" @/>" \
				+ "<path d=\"M128 140 C92 140 70 176 76 200 C82 224 108 226 128 218 C148 226 174 224 180 200 C186 176 164 140 128 140 Z\" fill=\"#ef9aa8\" @/>" \
				+ "<ellipse cx=\"72\" cy=\"118\" rx=\"20\" ry=\"26\" fill=\"#ef9aa8\" @ transform=\"rotate(-25 72 118)\"/><ellipse cx=\"108\" cy=\"84\" rx=\"20\" ry=\"26\" fill=\"#ef9aa8\" @ transform=\"rotate(-8 108 84)\"/>" \
				+ "<ellipse cx=\"150\" cy=\"84\" rx=\"20\" ry=\"26\" fill=\"#ef9aa8\" @ transform=\"rotate(8 150 84)\"/><ellipse cx=\"186\" cy=\"118\" rx=\"20\" ry=\"26\" fill=\"#ef9aa8\" @ transform=\"rotate(25 186 118)\"/>"
		"lopen":
			return "<path d=\"M14 120 h34 M6 152 h40 M18 184 h30\" fill=\"none\" stroke=\"#7fbfe8\" stroke-width=\"8\" stroke-linecap=\"round\"/>" \
				+ _g(_bear("walk"), 34, 8, 0.86) + _paw_print(30, 236, 0.45, 90) + _paw_print(64, 228, 0.45, 90)
		"springen":
			return "<ellipse cx=\"128\" cy=\"240\" rx=\"52\" ry=\"9\" fill=\"#3d2b1f\" opacity=\".18\"/>" \
				+ "<path d=\"M96 224 l-12 12 M128 220 v18 M160 224 l12 12\" fill=\"none\" stroke=\"#7fbfe8\" stroke-width=\"7\" stroke-linecap=\"round\"/>" \
				+ _g(_bear("jump", "up"), 32, -6, 0.75)
		"eten":
			var apple := _g(_plain("appel"), 136, 92, 0.26)
			return _bear("stand", "mouth", "open", apple + "<circle cx=\"118\" cy=\"156\" r=\"3\" fill=\"#e8413c\"/><circle cx=\"134\" cy=\"166\" r=\"3\" fill=\"#e8413c\"/>")
		"drinken":
			var cup := "<g transform=\"rotate(-28 162 122)\"><path d=\"M144 98 L184 98 L178 148 L150 148 Z\" fill=\"#3f86d6\" @/><path d=\"M150 106 L178 106\" stroke=\"#bfe6ff\" stroke-width=\"6\" stroke-linecap=\"round\"/></g>"
			return _bear("stand", "mouth", "open", cup) + _drop(200, 70, 0.8)
		"slapen":
			return "<path d=\"M200 28 C178 38 174 72 196 88 C174 92 152 72 154 50 C156 28 180 18 200 28 Z\" fill=\"#ffd23f\" @/>" \
				+ _star(226, 54, 0.45) + _star(150, 24, 0.35) \
				+ "<rect x=\"16\" y=\"112\" width=\"28\" height=\"126\" rx=\"10\" fill=\"#c98b4f\" @/><rect x=\"212\" y=\"156\" width=\"28\" height=\"82\" rx=\"10\" fill=\"#c98b4f\" @/>" \
				+ "<rect x=\"30\" y=\"170\" width=\"196\" height=\"44\" rx=\"12\" fill=\"#ffffff\" @/>" \
				+ "<ellipse cx=\"76\" cy=\"164\" rx=\"38\" ry=\"18\" fill=\"#ffffff\" @/>" \
				+ "<circle cx=\"60\" cy=\"118\" r=\"13\" fill=\"#a8693a\" @/><circle cx=\"104\" cy=\"118\" r=\"13\" fill=\"#a8693a\" @/>" \
				+ "<circle cx=\"82\" cy=\"140\" r=\"30\" fill=\"#a8693a\" @/><ellipse cx=\"82\" cy=\"152\" rx=\"14\" ry=\"10\" fill=\"#e3b07e\" @/>" \
				+ "<ellipse cx=\"82\" cy=\"147\" rx=\"5\" ry=\"3.5\" fill=\"#2b1d14\"/><path d=\"M66 134 q6 5 11 0 M88 134 q6 5 11 0\" fill=\"none\" @/>" \
				+ "<path d=\"M102 150 C140 138 200 146 226 160 L226 214 L102 214 Z\" fill=\"#7cc3f0\" @/>" \
				+ "<circle cx=\"140\" cy=\"176\" r=\"6\" fill=\"#fff\"/><circle cx=\"176\" cy=\"190\" r=\"6\" fill=\"#fff\"/><circle cx=\"204\" cy=\"172\" r=\"6\" fill=\"#fff\"/><circle cx=\"120\" cy=\"200\" r=\"6\" fill=\"#fff\"/>"
		"zitten":
			return _plain("stoel") + _g(_bear(), 48, -6, 0.62)
		"zoeken":
			return _g(BUSH, 128, 130, 0.48) + _g(_bear("stand", "brow", "side"), 0, 14, 0.9) \
				+ "<path d=\"M196 120 l10 -10 M214 134 l14 -4 M200 98 l2 -14\" fill=\"none\" stroke=\"#ffd23f\" stroke-width=\"7\" stroke-linecap=\"round\"/>"
		"spelen":
			return "<rect x=\"14\" y=\"196\" width=\"42\" height=\"42\" rx=\"7\" fill=\"#ffd23f\" @/><rect x=\"26\" y=\"156\" width=\"38\" height=\"40\" rx=\"7\" fill=\"#5cb85c\" @/>" \
				+ _g(_bear("stand", "up"), 40, 10, 0.8) + _g(_plain("bal"), 150, 132, 0.45)
		# Pieces used by the world itself; not vocabulary.
		"_arrow":
			return "<path d=\"M84 30 L172 30 L172 122 L216 122 L128 230 L40 122 L84 122 Z\" fill=\"#ffd23f\" @/>"
		"_sparkle":
			return _star(128, 128, 3.4) + _star(46, 52, 1.0, "#ffffff") + _star(214, 70, 1.1, "#ffffff") + _star(200, 210, 0.9, "#ffffff")
		"_moon":
			return "<path d=\"M170 40 C120 56 110 150 170 196 C110 210 52 160 56 106 C60 52 120 20 170 40 Z\" fill=\"#ffe680\" @/>" + _star(196, 92, 1.1) + _star(214, 168, 0.8)
		"_sun":
			return _sun(128, 128, 1.75)
		"_heart":
			return "<path d=\"M128 226 C40 160 20 110 46 74 C72 40 116 52 128 88 C140 52 184 40 210 74 C236 110 216 160 128 226 Z\" fill=\"#ff6f91\" @/>"
		"_box":
			return "<path d=\"M30 106 L226 106 L204 78 L52 78 Z\" fill=\"#8a5a33\" @/><rect x=\"26\" y=\"104\" width=\"204\" height=\"132\" rx=\"8\" fill=\"#d9a066\" @/><path d=\"M26 104 L4 72 L46 70 L60 104 Z M230 104 L252 72 L210 70 L196 104 Z\" fill=\"#e8b77a\" @/>"
		"_picture":
			return "<rect x=\"20\" y=\"30\" width=\"216\" height=\"190\" rx=\"10\" fill=\"#c98b4f\" @/><rect x=\"38\" y=\"48\" width=\"180\" height=\"154\" rx=\"4\" fill=\"#bfe6ff\"/>" \
				+ "<path d=\"M38 170 C80 130 120 150 150 140 C180 130 200 146 218 150 L218 202 L38 202 Z\" fill=\"#8bc34a\"/>" + _sun(80, 96, 0.55)
	return ""


## A word drawn with another word in it: size, wetness or place.
static func _carried(id: String, inner: String) -> String:
	match id:
		"groot":
			return _g(inner, 6, 2, 0.95)
		"klein":
			return _g(inner, 89, 162, 0.3)
		"nat":
			return "<ellipse cx=\"128\" cy=\"236\" rx=\"96\" ry=\"14\" fill=\"#6cc3f5\" @/>" \
				+ _g(inner, 42, 58, 0.69) \
				+ _cloud(128, 40, 0.95, "#c9d6e3") \
				+ _drop(56, 94, 0.8) + _drop(200, 100, 0.8) + _drop(90, 150, 0.6) + _drop(170, 160, 0.6) + _drop(130, 116, 0.6)
		"droog":
			return _sun(206, 48, 0.85) + _g(inner, 34, 66, 0.69) \
				+ "<path d=\"M30 92 l14 10 M22 134 h18 M226 132 h-16 M222 170 l-14 6\" fill=\"none\" stroke=\"#ffd23f\" stroke-width=\"7\" stroke-linecap=\"round\"/>"
		"in", "op", "onder", "naast":
			return _place(id, inner)
	return ""


## Same table and same box in all four place words: only the carrier moves.
static func _place(id: String, inner: String) -> String:
	var table := _g(_plain("tafel"), 40, 112, 0.52)
	var box_back := "<path d=\"M178 176 L248 176 L240 158 L186 158 Z\" fill=\"#8a5a33\" @/>"
	var box_front := "<rect x=\"174\" y=\"174\" width=\"78\" height=\"64\" rx=\"6\" fill=\"#d9a066\" @/><path d=\"M174 174 L160 152 L182 150 L190 174 Z M252 174 L256 150 L240 150 L236 174 Z\" fill=\"#e8b77a\" @/>"
	var floor := "<rect x=\"0\" y=\"236\" width=\"256\" height=\"8\" rx=\"4\" fill=\"#d9c3a0\"/>"
	match id:
		"op":
			return floor + box_back + box_front + table + _g(inner, 73, 95, 0.26)
		"onder":
			return floor + box_back + box_front + _g(inner, 78, 182, 0.22) + table
		"naast":
			return floor + box_back + box_front + table + _g(inner, 2, 189, 0.2)
		_:
			return floor + table + box_back + _g(inner, 175, 129, 0.3) + box_front


static func _adventure(id: String) -> String:
	match id:
		"bal_kwijt":
			return _g(_plain("bal"), 120, 96, 0.55) + _g(BUSH, 0, 30, 0.86) \
				+ _paw_print(40, 236, 0.5, 70) + _paw_print(80, 244, 0.5, 70) + "<circle cx=\"200\" cy=\"60\" r=\"6\" fill=\"#ffd23f\"/>" + _star(206, 56, 0.6)
		"honger":
			return _g(_plain("banaan"), 6, 34, 0.52) + _g(_plain("appel"), 124, 24, 0.5) \
				+ "<path d=\"M38 168 L218 168 L198 232 L58 232 Z\" fill=\"#ef4f4f\" @/><ellipse cx=\"128\" cy=\"168\" rx=\"90\" ry=\"16\" fill=\"#c0392b\" @/>" \
				+ _paw_print(128, 204, 0.6)
		"dieren_verstopt":
			return "<path d=\"M96 132 C86 92 92 50 106 50 C120 50 118 92 114 132 Z M150 132 C160 92 154 50 140 50 C126 50 128 92 132 132 Z\" fill=\"#eceae6\" @/>" \
				+ "<path d=\"M218 214 C252 204 252 160 236 148 C236 170 230 186 208 198 Z\" fill=\"#f0a04b\" @/>" \
				+ _g(BUSH, 0, 10, 1.0) \
				+ "<circle cx=\"96\" cy=\"190\" r=\"10\" fill=\"#fff\" @/><circle cx=\"124\" cy=\"190\" r=\"10\" fill=\"#fff\" @/><circle cx=\"98\" cy=\"192\" r=\"4\" fill=\"#2b1d14\"/><circle cx=\"126\" cy=\"192\" r=\"4\" fill=\"#2b1d14\"/>" \
				+ _g(_plain("vogel"), 150, 60, 0.38)
		"regen":
			return _cloud(128, 70, 1.25, "#c9d6e3") + _drop(78, 130, 0.9) + _drop(126, 150, 0.9) + _drop(176, 128, 0.9) + _drop(102, 184, 0.7) + _drop(156, 186, 0.7) \
				+ "<ellipse cx=\"128\" cy=\"226\" rx=\"100\" ry=\"18\" fill=\"#6cc3f5\" @/><ellipse cx=\"110\" cy=\"226\" rx=\"30\" ry=\"6\" fill=\"none\" stroke=\"#fff\" stroke-width=\"4\"/>"
		"opruimen":
			return _g(_plain("bal"), 34, 38, 0.46) + _g(_bear(), 104, 20, 0.45) + _g(_plain("auto"), 146, 66, 0.42) \
				+ "<rect x=\"30\" y=\"132\" width=\"196\" height=\"104\" rx=\"12\" fill=\"#3f86d6\" @/>" \
				+ _star(80, 184, 0.9) + _star(176, 184, 0.9) + "<rect x=\"24\" y=\"124\" width=\"208\" height=\"18\" rx=\"7\" fill=\"#3577c2\" @/>"
		"slapen":
			return "<rect x=\"14\" y=\"14\" width=\"228\" height=\"228\" rx=\"40\" fill=\"#2e3a6e\" @/>" \
				+ "<path d=\"M160 44 C114 60 104 150 160 192 C104 206 50 160 54 108 C58 56 114 26 160 44 Z\" fill=\"#ffe680\" @/>" \
				+ _star(190, 86, 0.9) + _star(206, 170, 0.6) + _star(120, 210, 0.5) + _star(206, 44, 0.45)
		"home":
			return "<rect x=\"162\" y=\"56\" width=\"24\" height=\"46\" rx=\"3\" fill=\"#a8693a\" @/>" \
				+ "<rect x=\"56\" y=\"118\" width=\"144\" height=\"116\" rx=\"6\" fill=\"#ffe9b8\" @/><path d=\"M32 128 L128 44 L224 128 Z\" fill=\"#ef4f4f\" @/>" \
				+ "<rect x=\"108\" y=\"164\" width=\"40\" height=\"70\" rx=\"7\" fill=\"#3f86d6\" @/><circle cx=\"140\" cy=\"200\" r=\"4\" fill=\"#ffd23f\"/>" \
				+ "<rect x=\"68\" y=\"142\" width=\"30\" height=\"30\" rx=\"4\" fill=\"#9fd8ff\" @/><rect x=\"158\" y=\"142\" width=\"30\" height=\"30\" rx=\"4\" fill=\"#9fd8ff\" @/>"
		"garden":
			var pickets := ""
			for x in [26, 66, 186, 226]:
				pickets += "<path d=\"M%d 236 L%d 156 L%d 144 L%d 156 L%d 236 Z\" fill=\"#ffffff\" @/>" % [x - 12, x - 12, x, x + 12, x + 12]
			return _sun(206, 46, 0.6) + pickets + "<rect x=\"8\" y=\"176\" width=\"240\" height=\"12\" rx=\"5\" fill=\"#ffffff\" @/>" \
				+ _g(_plain("boom"), 40, 20, 0.62) + _g(_plain("bloem"), 150, 128, 0.44) + "<rect x=\"4\" y=\"232\" width=\"248\" height=\"14\" rx=\"7\" fill=\"#8bc34a\" @/>"
		"explore":
			return _paw_print(50, 210, 1.0, 20) + _paw_print(104, 160, 1.0, 30) + _paw_print(150, 104, 1.0, 20) + _paw_print(200, 52, 1.0, 30) + _star(206, 190, 1.2) + _star(60, 74, 0.8)
		"repeat":
			return "<path d=\"M30 102 L70 102 L114 62 L114 194 L70 154 L30 154 Z\" fill=\"#ffffff\" @/>" \
				+ "<path d=\"M140 96 q22 32 0 64 M166 72 q40 56 0 112\" fill=\"none\" stroke=\"#3d2b1f\" stroke-width=\"12\" stroke-linecap=\"round\"/>" \
				+ "<path d=\"M226 196 a26 26 0 1 1 -12 -24\" fill=\"none\" stroke=\"#3d2b1f\" stroke-width=\"10\" stroke-linecap=\"round\"/><path d=\"M206 160 L222 174 L200 182 Z\" fill=\"#3d2b1f\"/>"
		"back":
			return "<path d=\"M140 42 L44 128 L140 214 L140 166 L214 166 L214 90 L140 90 Z\" fill=\"#ffffff\" @/>"
		"play":
			return "<path d=\"M84 44 L212 128 L84 212 Z\" fill=\"#5cb85c\" @/>"
		"parent":
			return "<circle cx=\"94\" cy=\"70\" r=\"30\" fill=\"#f6c9a4\" @/><path d=\"M46 236 C46 150 66 112 94 112 C122 112 142 150 142 236 Z\" fill=\"#3f86d6\" @/>" \
				+ "<circle cx=\"176\" cy=\"128\" r=\"22\" fill=\"#f6c9a4\" @/><path d=\"M140 236 C140 186 154 158 176 158 C198 158 212 186 212 236 Z\" fill=\"#ef6fa8\" @/>" \
				+ "<path d=\"M130 180 q16 -12 30 2\" fill=\"none\" stroke=\"#f6c9a4\" stroke-width=\"12\" stroke-linecap=\"round\"/>" + _g(_plain("_heart"), 112, 14, 0.18)
	return ""
