extends RefCounted
## Shared deterministic package-cover artwork. It only composes existing sprites.

const Art = preload("res://scripts/card_art.gd")
const GalleryData = preload("res://scripts/card_gallery_data.gd")

const SERIES_PLACEMENTS := [
	{"id": "red_slime", "center": Vector2(0.18, 0.23)},
	{"id": "yellow_slime", "center": Vector2(0.38, 0.23)},
	{"id": "blue_slime", "center": Vector2(0.58, 0.23)},
	{"id": "green_slime", "center": Vector2(0.78, 0.23)},
	{"id": "purple_slime", "center": Vector2(0.10, 0.39)},
	{"id": "green_slime", "center": Vector2(0.30, 0.39)},
	{"id": "yellow_slime", "center": Vector2(0.50, 0.39)},
	{"id": "red_slime", "center": Vector2(0.70, 0.39)},
	{"id": "purple_slime", "center": Vector2(0.90, 0.39)},
	{"id": "blue_slime", "center": Vector2(0.10, 0.55)},
	{"id": "green_slime", "center": Vector2(0.30, 0.55)},
	{"id": "yellow_slime", "center": Vector2(0.50, 0.55)},
	{"id": "blue_slime", "center": Vector2(0.70, 0.55)},
	{"id": "purple_slime", "center": Vector2(0.90, 0.55)},
	{"id": "red_slime", "center": Vector2(0.18, 0.71)},
	{"id": "yellow_slime", "center": Vector2(0.38, 0.71)},
	{"id": "ebonian_blight_slime", "center": Vector2(0.58, 0.71)},
	{"id": "crimulan_blight_slime", "center": Vector2(0.78, 0.71)}
]

static func composition(pack_id: String) -> Array:
	if pack_id == "elemental_spirits":
		return ["elemental_heart"]
	if pack_id != "slime_series":
		var representative: Array = GalleryData.cards_for_package(pack_id)
		return representative.slice(0, mini(3, representative.size()))
	var ids: Array = []
	for placement in SERIES_PLACEMENTS:
		ids.append(placement.id)
	return ids

static func draw_cover(canvas: CanvasItem, pack_id: String, rect: Rect2) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	if pack_id == "elemental_spirits":
		var heart := Art.texture("elemental_heart")
		if heart == null:
			return
		canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		canvas.draw_rect(rect, Color("171b2c"))
		canvas.draw_rect(rect.grow(-3.0), Color("352635"), false, 2.0)
		Art.draw_fitted(canvas, heart, rect.grow(-8.0))
		return
	if pack_id != "slime_series":
		_draw_package_cover(canvas, pack_id, rect)
		return
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.draw_rect(rect, Color("101a2d"))
	canvas.draw_rect(rect, Color("70b8c7"), false, 2.0)
	var inner := rect.grow(-4.0)
	canvas.draw_rect(inner, Color("172841"))
	for i in range(5):
		var x := inner.position.x + inner.size.x * (0.1 + 0.19 * float(i))
		canvas.draw_rect(Rect2(Vector2(x, inner.position.y + 5), Vector2(2, inner.size.y - 10)), Color("243d53"))
	for placement in SERIES_PLACEMENTS:
		var texture := Art.texture(str(placement.id))
		if texture == null:
			continue
		var native := texture.get_size()
		var max_size := Vector2(inner.size.x * 0.38, inner.size.y * 0.36)
		var factor := minf(max_size.x / native.x, max_size.y / native.y)
		var sprite_size := native * factor
		var center: Vector2 = inner.position + Vector2(inner.size.x * placement.center.x, inner.size.y * placement.center.y)
		var half_size := sprite_size * 0.5
		center.x = clampf(center.x, inner.position.x + half_size.x, inner.end.x - half_size.x)
		center.y = clampf(center.y, inner.position.y + half_size.y, inner.end.y - half_size.y)
		# Keep the crowd's relative spacing at both shelf and tear-view sizes.
		# Portrait fitting floors scale factors, which would leave gaps here.
		canvas.draw_texture_rect(texture, Rect2((center - half_size).round(), sprite_size.round()), false)

static func _draw_package_cover(canvas: CanvasItem, pack_id: String, rect: Rect2) -> void:
	var ids := composition(pack_id)
	if ids.is_empty():
		return
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var hue := float(abs(pack_id.hash()) % 100) / 100.0
	var accent := Color.from_hsv(hue, 0.32, 0.78)
	canvas.draw_rect(rect, Color("101a2d"))
	canvas.draw_rect(rect, accent.darkened(0.4), false, 2.0)
	var inner := rect.grow(-4.0)
	canvas.draw_rect(inner, Color("172841"))
	canvas.draw_rect(Rect2(inner.position.x + 6, inner.position.y + 6, inner.size.x - 12, inner.size.y - 12), accent.darkened(0.72), false, 1.0)
	var centers := [Vector2(0.28, 0.5), Vector2(0.5, 0.39), Vector2(0.72, 0.5)]
	for index in range(ids.size()):
		var image := Art.texture(str(ids[index]))
		if image == null:
			continue
		var max_size := Vector2(inner.size.x * 0.48, inner.size.y * 0.48)
		var scale := minf(max_size.x / image.get_size().x, max_size.y / image.get_size().y)
		var sprite_size := image.get_size() * scale
		var center: Vector2 = inner.position + Vector2(inner.size.x * centers[index].x, inner.size.y * centers[index].y)
		canvas.draw_texture_rect(image, Rect2((center - sprite_size / 2.0).round(), sprite_size.round()), false)
