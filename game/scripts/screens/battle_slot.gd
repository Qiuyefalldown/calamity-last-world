extends RefCounted
## A single field slot. Rendering adapts to the battle layout, never its rules.
const Art=preload("res://scripts/card_art.gd")
const Catalog=preload("res://scripts/catalog.gd")
const CardTraits=preload("res://scripts/card_traits.gd")
const SlotSurface=preload("res://scripts/screens/battle_slot_surface.gd")
const Biomes=preload("res://scripts/biome_themes.gd")

static func create(app, data, lane: int, enemy: bool, battle_context: Dictionary = {}, fusion_snapshot: Dictionary = {}) -> Button:
 var compact=app.run.battle_lane_count()==5
 var result = Button.new()
 result.text = ""
 result.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 result.custom_minimum_size = Vector2(0,155)
 result.add_theme_font_size_override("font_size", int((19 if compact else 21)*app.profile.data.settings.text_scale))
 result.clip_text = true
 var theme_definition: Dictionary = Biomes.for_location(app.run.state, "game")
 var palette: Dictionary = theme_definition.get("palette", {})
 var accent := Color(str(palette.get("accent", "d7b97d")))
 var trim := Color(str(palette.get("trim", "62785c")))
 var high_contrast := bool(app.profile.data.settings.high_contrast)
 var danger := enemy and data is Dictionary and bool(data.get("boss_entity", false))
 var capture_eligible: bool = enemy and app.mode == "capture" and data != null and Catalog.is_collectible(data.id) and not data.get("boss", false) and float(data.hp) <= float(data.max_hp) * (0.75 if data.get("netted", false) else 0.5)
 var surface := SlotSurface.new()
 surface.name = "SlotSurface"
 surface.occupied = data != null
 surface.enemy_side = enemy
 surface.high_contrast = high_contrast
 surface.accent = accent
 surface.trim = trim
 result.add_child(surface)
 if data == null:
  var lane_number: Label = app.label_text("%d" % (lane + 1), 11 if compact else 12, accent.lightened(0.12))
  lane_number.name = "LaneNumber"
  lane_number.add_theme_font_size_override("font_size", roundi((11.0 if compact else 12.0) * app.profile.data.settings.text_scale))
  lane_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  lane_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
  lane_number.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
  lane_number.position = Vector2(5, 4)
  lane_number.custom_minimum_size = Vector2(16, 14)
  lane_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
  result.add_child(lane_number)
 _apply_slot_styles(app, result, data != null, accent, trim, high_contrast, capture_eligible, danger, Color(str(palette.get("table", "182a28"))))
 if data != null:
  result.add_theme_color_override("font_color", Color(data.color).lightened(0.4))
  result.text = ""
  var content = VBoxContainer.new()
  content.mouse_filter = Control.MOUSE_FILTER_IGNORE
  content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  content.offset_left=6;content.offset_right=-6;content.offset_top=5;content.offset_bottom=-5
  result.add_child(content)
  var name_label=app.label_text(data.name,16 if compact else 18,Color(data.color).lightened(0.5))
  name_label.autowrap_mode=TextServer.AUTOWRAP_OFF
  name_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
  name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
  name_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
  content.add_child(name_label)
  var trait_text := CardTraits.display(data)
  if not trait_text.is_empty():
   var trait_label: Label = app.label_text(trait_text,12 if compact else 13,Color(data.color).lightened(0.36))
   trait_label.name = "TraitValue"
   trait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
   trait_label.autowrap_mode = TextServer.AUTOWRAP_OFF
   trait_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
   trait_label.custom_minimum_size.y = float(16 if compact else 18) * float(app.profile.data.settings.text_scale)
   trait_label.tooltip_text = trait_text
   trait_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
   content.add_child(trait_label)
  var portrait_shell := Control.new()
  portrait_shell.name = "PortraitShell"
  portrait_shell.custom_minimum_size.y = 40
  portrait_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
  portrait_shell.clip_contents = true
  portrait_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
  content.add_child(portrait_shell)
  var portrait=TextureRect.new()
  portrait.name = "Portrait"
  portrait.texture=Art.texture(data.id)
  portrait.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
  portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
  portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
  portrait_shell.add_child(portrait)
  var status_badges := _status_badges(app, data, compact)
  if status_badges != null:
   status_badges.name = "StatusBadges"
   status_badges.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
   status_badges.size = status_badges.get_combined_minimum_size()
   status_badges.position = Vector2(-status_badges.size.x - 2, 2)
   portrait_shell.add_child(status_badges)
  var side := "enemy" if enemy else "board"
  var shown_attack: int=app.run.attack_damage(side, data, battle_context)
  var base_attack := _base_attack(app, data, enemy)
  var attack_color := Color("d7b97d")
  if shown_attack < base_attack:
   attack_color = Color("e99a8c")
  elif shown_attack > base_attack:
   attack_color = Color("91dca0")
  var stats := HBoxContainer.new()
  stats.name = "StatRow"
  stats.alignment = BoxContainer.ALIGNMENT_CENTER
  stats.add_theme_constant_override("separation", 2)
  stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
  stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
  content.add_child(stats)
  var attack_label: Label = app.label_text("%d攻" % shown_attack, 18 if compact else 20, attack_color)
  attack_label.name = "AttackValue"
  attack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  attack_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
  attack_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
  stats.add_child(attack_label)
  var health_label: Label = app.label_text("%d血" % data.hp, 18 if compact else 20, Color("e6dfce"))
  health_label.name = "HealthValue"
  health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  health_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
  health_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
  stats.add_child(health_label)
 if not enemy and not fusion_snapshot.is_empty():
  var overlays: Array = fusion_snapshot.get("overlays", [])
  if not overlays.is_empty():
   var portrait_shell := result.find_child("PortraitShell", true, false) as Control
   if portrait_shell != null: _add_fusion_stack(app, portrait_shell, overlays, compact)
 return result

static func _apply_slot_styles(app, button: Button, occupied: bool, accent: Color, trim: Color, high_contrast: bool, capture: bool, danger: bool, base: Color) -> void:
 var empty_fill := Color(base.r, base.g, base.b, 0.055 if not high_contrast else 0.09)
 var occupied_fill := base.darkened(0.3)
 var edge := trim.darkened(0.14) if not high_contrast else accent.darkened(0.05)
 var fill := occupied_fill if occupied else empty_fill
 var border := accent.lightened(0.08) if occupied else edge
 var states := {
  "normal": [fill, border],
  "hover": [fill.lightened(0.11), accent.lightened(0.14)],
  "pressed": [fill.lightened(0.2), accent.lightened(0.2)],
  "focus": [fill, accent.lightened(0.22)],
  "disabled": [fill.darkened(0.12), edge.darkened(0.12)]
 }
 if danger:
  states = _priority_styles(Color("4c2637"), Color("e85f62"))
 elif capture:
  states = _priority_styles(Color("254e48"), Color("8de0ac"))
 for state in states:
  var colors: Array = states[state]
  var style: StyleBoxFlat = app.pixel_style(colors[0], colors[1])
  var frame_width := 2 if occupied or capture or danger or state in ["hover", "pressed", "focus"] else 0
  if state == "focus": frame_width = 3
  style.set_border_width_all(frame_width)
  style.content_margin_left = 4
  style.content_margin_right = 4
  style.content_margin_top = 4
  style.content_margin_bottom = 4
  button.add_theme_stylebox_override(state, style)
 button.add_theme_stylebox_override("hover_pressed", button.get_theme_stylebox("pressed", "Button"))
 button.add_theme_color_override("font_hover_color", Color("fff4db"))
 button.add_theme_color_override("font_pressed_color", Color("fff4db"))
 button.add_theme_color_override("font_focus_color", Color("fff4db"))

static func _priority_styles(fill: Color, border: Color) -> Dictionary:
 var result := {}
 for state in ["normal", "hover", "pressed", "focus", "disabled"]:
  var state_fill := fill
  var state_border := border
  if state == "pressed": state_fill = fill.lightened(0.08)
  if state == "disabled": state_fill = fill.darkened(0.12)
  if state == "focus": state_border = border.lightened(0.16)
  result[state] = [state_fill, state_border]
 return result

static func _add_fusion_stack(app, portrait_shell: Control, overlays: Array, compact: bool) -> void:
 var strip := Control.new()
 strip.name = "FusionStackStrip"
 strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
 var field_width: float = app.body_scroll.size.x
 if field_width <= 0.0: field_width = maxf(1.0, app.size.x - 32.0)
 var lanes: int = maxi(1, app.run.battle_lane_count())
 var slot_width: float = (field_width - 5.0 * float(lanes - 1)) / float(lanes)
 var card_width: float = clampf(slot_width * 0.39, 43.0, 60.0)
 # Stacks live inside the portrait area. Keep their full height below its
 # minimum height so a cramped field row can never cover the stat row.
 var card_height: float = 36.0
 var card_step: float = card_width * 0.42
 for index in range(overlays.size()):
  var overlay: Dictionary = overlays[index]
  var id := str(overlay.get("id", ""))
  var definition: Dictionary = app.run.card_definition(id, "", bool(overlay.get("inherited", false)))
  var card := PanelContainer.new()
  card.name = "FusionOverlay_%d" % index
  card.custom_minimum_size = Vector2(card_width, card_height)
  card.size = Vector2(card_width, card_height)
  card.position = Vector2(2.0 + card_step * float(index), 1.0 + float(index))
  card.z_index = index + 1
  card.mouse_filter = Control.MOUSE_FILTER_STOP
  card.clip_contents = true
  card.tooltip_text = "%s · 临时材料；拖回手牌可取消%s" % [str(definition.get("name", id)), "并返还本次已付行动点" if int(overlay.get("paid_energy", 0)) > 0 else ""]
  var style := StyleBoxFlat.new()
  style.bg_color = Color("263a50", 0.97) if str(overlay.get("source", "")) == "hand" else Color("463750", 0.97)
  style.border_color = Color("a9cfdb") if index % 2 == 0 else Color("c7a8da")
  style.set_border_width_all(1)
  style.set_corner_radius_all(2)
  style.content_margin_left = 2
  style.content_margin_right = 2
  style.content_margin_top = 1
  style.content_margin_bottom = 1
  card.add_theme_stylebox_override("panel", style)
  var face := Control.new()
  face.name = "FusionMaterialFace"
  face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  face.mouse_filter = Control.MOUSE_FILTER_IGNORE
  card.add_child(face)
  var portrait := TextureRect.new()
  portrait.name = "FusionMaterialPortrait"
  portrait.texture = Art.texture(id)
  portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
  portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
  portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
  portrait.position = Vector2(1.0, 0.0)
  portrait.size = Vector2(maxf(0.0, card_width - 2.0), 16.0 if compact else 18.0)
  portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
  face.add_child(portrait)
  var label: Label = app.label_text(str(definition.get("name", id)), 7 if compact else 8, Color("f0e2bf"))
  label.name = "FusionMaterialLabel"
  label.position = Vector2(0.0, 16.0 if compact else 18.0)
  label.size = Vector2(card_width, 9.0)
  label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  label.autowrap_mode = TextServer.AUTOWRAP_OFF
  label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
  label.mouse_filter = Control.MOUSE_FILTER_IGNORE
  face.add_child(label)
  var cost_text := "暂 %d" % int(overlay.get("paid_energy", 0)) if int(overlay.get("paid_energy", 0)) > 0 else "暂存"
  var cost_label: Label = app.label_text(cost_text, 6, Color("d0c2a1"))
  cost_label.position = Vector2(0.0, 25.0 if compact else 27.0)
  cost_label.size = Vector2(card_width, 7.0)
  cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
  face.add_child(cost_label)
  strip.add_child(card)
 portrait_shell.add_child(strip)

static func _status_badges(app, data: Dictionary, compact: bool) -> HBoxContainer:
 var statuses: Variant = data.get("statuses", {})
 if not statuses is Dictionary:
  return null
 var has_badge := false
 for key in ["sulfur_burn", "weak_hex"]:
  if statuses.has(key) and statuses[key] is Dictionary:
   has_badge = true
   break
 if not has_badge:
  return null
 var row := HBoxContainer.new()
 row.alignment = BoxContainer.ALIGNMENT_END
 row.add_theme_constant_override("separation", 2)
 row.mouse_filter = Control.MOUSE_FILTER_IGNORE
 for key in ["sulfur_burn", "weak_hex"]:
  if not statuses.has(key):
   continue
  var value: Variant = statuses[key]
  if not value is Dictionary:
   continue
  var label_text := "硫1" if key == "sulfur_burn" else "咒2"
  var title := "硫火：自下个回合起，每回合失去 1 点生命。" if key == "sulfur_burn" else "孱弱巫咒：自下个回合起，每回合失去 2 点生命。"
  var next_tick: Variant = value.get("next_tick", null)
  if (next_tick is int or next_tick is float) and is_finite(float(next_tick)):
   var turns := maxi(0, int(next_tick) - int(app.run.state.battle.turn))
   title += " 下次结算：%d 回合后。" % turns
  var chip_panel := PanelContainer.new()
  chip_panel.tooltip_text = title
  chip_panel.custom_minimum_size.x = 25 if compact else 29
  var style := StyleBoxFlat.new()
  style.bg_color = Color("743c39", 0.94) if key == "sulfur_burn" else Color("51406f", 0.94)
  style.set_corner_radius_all(2)
  style.content_margin_left = 2
  style.content_margin_right = 2
  style.content_margin_top = 0
  style.content_margin_bottom = 0
  chip_panel.add_theme_stylebox_override("panel", style)
  var chip: Label = app.label_text(label_text, 10 if compact else 11, Color("fff1dd"))
  chip.tooltip_text = title
  chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  chip.add_theme_color_override("font_color", Color("fff1dd"))
  chip_panel.add_child(chip)
  row.add_child(chip_panel)
 return row

static func _base_attack(app, data: Dictionary, enemy: bool) -> int:
 if data.has("base_atk") and (data.base_atk is int or data.base_atk is float) and is_finite(float(data.base_atk)):
  return int(data.base_atk)
 if enemy:
  var definition: Dictionary = Catalog.card(str(data.get("id", "")))
  return int(definition.get("atk", data.get("atk", 0)))
 var definition: Dictionary = app.run.card_definition(str(data.get("id", "")), "", bool(data.get("inherited", false)))
 return int(definition.get("atk", data.get("atk", 0)))
