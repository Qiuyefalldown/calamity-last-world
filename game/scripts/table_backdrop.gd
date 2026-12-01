extends Control
## Quiet pixel materials behind the UI; the foreground owns all interaction.

const BiomePainter = preload("res://scripts/biome_painter.gd")

var high_contrast=false
var hardmode=false
var theme_definition: Dictionary = {}
var region_mode := "camp"

func _ready() -> void:
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
 resized.connect(queue_redraw)

func _draw() -> void:
 var theme := theme_definition
 if theme.is_empty():
  theme = {"terrain":"grass", "palette":{"bg":"101a1a", "table":"182a28", "trim":"62785c", "detail":"8ca178", "ground":"24392f"}}
 BiomePainter.draw_table(self, size, theme, high_contrast, hardmode, region_mode)
