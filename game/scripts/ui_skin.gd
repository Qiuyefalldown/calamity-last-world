extends RefCounted
## Regional colors are applied to existing styles, preserving font and spacing metrics.
static func apply_palette(skin: Theme,definition: Dictionary,high_contrast: bool) -> void:
 var palette: Dictionary=definition.get("palette",{})
 var fill=Color("233659") if high_contrast else Color(str(palette.get("table","233659"))).lightened(0.12)
 var border=Color("7b8db7") if high_contrast else Color(str(palette.get("trim","7b8db7"))).lightened(0.15)
 for state in ["normal","hover","pressed","disabled","focus"]:
  var style=skin.get_stylebox(state,"Button").duplicate() as StyleBoxFlat
  if style==null:continue
  style.bg_color=fill.lightened(0.12) if state=="hover" else fill.lightened(0.2) if state=="pressed" else fill.darkened(0.22) if state=="disabled" else fill
  style.border_color=Color(str(palette.get("accent","d7b97d"))) if state=="focus" else border
  skin.set_stylebox(state,"Button",style)
