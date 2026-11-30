class_name Portrait
extends RefCounted
## Comms portraits: a small pixel-art face per speaker, generated from their name so every officer, pilot and
## commander keeps the same face all campaign. Drop a PNG in user://portraits/<name>.png (lowercase, spaces as _)
## to use your own art for a character instead.

const SKIN := [Color("#f1c9a5"), Color("#e0ac80"), Color("#c68c5c"), Color("#a26a42"), Color("#7a4a2c"), Color("#5a3520")]
const HAIR := [Color("#1c1a1a"), Color("#3b2a1e"), Color("#6b4a2a"), Color("#a87a3c"), Color("#d8c08a"), Color("#9a9aa2"), Color("#7a2a22")]
const UNIFORM := {"blue": Color("#24507e"), "red": Color("#6e2228"), "pirate": Color("#4e4a26"), "home": Color("#1f5c58"),
	"command": Color("#1f5c58"), "civ": Color("#6a6044")}
const BG := {"blue": Color("#0c1a2a"), "red": Color("#220c0e"), "pirate": Color("#1a1a0c"), "home": Color("#0a1e1e"),
	"command": Color("#0a1e1e"), "civ": Color("#1e1a10"), "old": Color("#140a1c")}

static var _cache := {}

static func face(key: String, side: String) -> Texture2D:
	var k := "%s|%s" % [key, side]
	if _cache.has(k):
		return _cache[k]
	var tex: Texture2D = _custom(key)
	if tex == null:
		tex = ImageTexture.create_from_image(_old_eye() if side == "old" else _draw(key, side))
	_cache[k] = tex
	return tex

static func _custom(key: String) -> Texture2D:
	var path := "user://portraits/%s.png" % key.to_lower().strip_edges().replace(" ", "_").replace(".", "")
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	return ImageTexture.create_from_image(img) if img != null else null

static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h).intersection(Rect2i(0, 0, 32, 32)), c)

static func _draw(key: String, side: String) -> Image:
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var bg: Color = BG.get(side, Color("#10141c"))
	img.fill(bg)
	# faint scanlines: it's a comms feed
	for y in range(0, 32, 3):
		_rect(img, 0, y, 32, 1, bg.lightened(0.06))
	var skin: Color = SKIN[r.randi() % SKIN.size()]
	var hair: Color = HAIR[r.randi() % HAIR.size()]
	var uni: Color = UNIFORM.get(side, Color("#3a4250"))
	var pilot: bool = key.begins_with("Lt.") or key.begins_with("Ens.") or key.begins_with("Sgt.") or r.randf() < 0.15
	var officer: bool = not pilot
	# shoulders and uniform
	_rect(img, 3, 25, 26, 7, uni)
	_rect(img, 3, 25, 26, 1, uni.lightened(0.2))
	_rect(img, 12, 24, 8, 3, uni.darkened(0.25))   # collar
	if officer:
		_rect(img, 5, 26, 4, 2, Color("#d8b44a"))    # rank boards
		_rect(img, 23, 26, 4, 2, Color("#d8b44a"))
	if side == "pirate":
		_rect(img, 8, 27, 16, 1, Color("#8a7a3a"))   # bandolier
	# neck and head
	_rect(img, 13, 21, 6, 4, skin.darkened(0.15))
	var hw: int = 5 + r.randi() % 2
	_rect(img, 16 - hw, 8, hw * 2, 14, skin)
	_rect(img, 16 - hw + 1, 21, hw * 2 - 2, 1, skin)
	_rect(img, 16 - hw - 1, 13, 1, 4, skin.darkened(0.1))   # ears
	_rect(img, 16 + hw, 13, 1, 4, skin.darkened(0.1))
	_rect(img, 16 - hw, 17, hw * 2, 1, skin.darkened(0.08))   # jaw shading
	# eyes, brows, nose, mouth
	var eye := Color("#101418") if r.randf() < 0.7 else Color("#2a5a7a")
	_rect(img, 12, 13, 2, 1, eye)
	_rect(img, 18, 13, 2, 1, eye)
	var brow: Color = hair.darkened(0.2)
	var bt: int = r.randi() % 2
	_rect(img, 11, 11 + bt, 4, 1, brow)
	_rect(img, 17, 11 + (1 - bt if side == "red" else bt), 4, 1, brow)   # enemy commanders sneer
	_rect(img, 15, 15, 2, 2, skin.darkened(0.18))
	_rect(img, 14, 18, 4 + (1 if side == "red" else 0), 1, skin.darkened(0.35))
	if r.randf() < 0.25:
		_rect(img, 19, 14, 1, 4, skin.darkened(0.3))   # scar
	if side == "pirate" and r.randf() < 0.5:
		_rect(img, 11, 12, 4, 3, Color("#141414"))     # eyepatch
		_rect(img, 10, 11, 12, 1, Color("#141414"))
	# hair or helmet
	if pilot:
		var hc: Color = uni.darkened(0.1)
		_rect(img, 16 - hw - 1, 5, hw * 2 + 2, 6, hc)
		_rect(img, 16 - hw - 2, 8, 2, 9, hc)
		_rect(img, 16 + hw, 8, 2, 9, hc)
		_rect(img, 16 - hw, 11, hw * 2, 3, Color("#7fc4ef", 0.55))   # visor up over the eyes
		_rect(img, 16 - hw, 5, hw * 2, 1, hc.lightened(0.3))
	else:
		match r.randi() % 5:
			0:  # short crop
				_rect(img, 16 - hw, 6, hw * 2, 3, hair)
			1:  # long
				_rect(img, 16 - hw - 1, 6, hw * 2 + 2, 3, hair)
				_rect(img, 16 - hw - 1, 8, 2, 12, hair)
				_rect(img, 16 + hw - 1, 8, 2, 12, hair)
			2:  # shaved sides, crest
				_rect(img, 14, 4, 4, 5, hair)
			3:  # bald with a cap
				_rect(img, 16 - hw, 5, hw * 2, 3, uni.darkened(0.2))
				_rect(img, 16 - hw - 1, 7, hw * 2 + 2, 1, uni.darkened(0.35))
			_:  # swept
				_rect(img, 16 - hw, 6, hw * 2, 2, hair)
				_rect(img, 16 - hw, 8, 3, 2, hair)
	# frame
	_rect(img, 0, 0, 32, 1, uni.lightened(0.3))
	_rect(img, 0, 31, 32, 1, uni.darkened(0.3))
	return img

## Old Ones have no face: a single vast eye in the static.
static func _old_eye() -> Image:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color("#140a1c"))
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, (y - 15.5) * 1.7).length()
			if d < 11.0:
				img.set_pixel(x, y, Color("#d070ff").lerp(Color("#3a0a4a"), d / 11.0))
			if d < 3.5:
				img.set_pixel(x, y, Color("#0a0008"))
	return img
