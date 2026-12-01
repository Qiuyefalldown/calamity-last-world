extends RefCounted
const PagedCardGrid = preload("res://scripts/screens/paged_card_grid.gd")

static func render(app) -> void:
	var cards: Array = app.run.state.deck
	app.heading("远征牌组", "%d 张 · 含 Boss %d 张 · 商店可花 3 矿移除，至少保留 8 张" % [cards.size(), app.run.boss_count()])
	app.root_box.add_child(app.button("返回牌桌", func(): app.page = "game"; app.render()))
	var make_item = func(index: int, dimensions: Vector2) -> Control:
		var id: String = cards[index]
		var item = VBoxContainer.new()
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var portrait = CenterContainer.new()
		var view = app.make_card(id, dimensions, false, app.run.deck_card_definition(index))
		portrait.add_child(view)
		item.add_child(portrait)
		view.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
				app.show_card_details(id))
		return item
	PagedCardGrid.mount(app, cards, app.deck_page, func(value): app.deck_page = value, make_item)
