extends RefCounted
## Slime-specific lifecycle, gel spells, and auras. FusionStacks owns staged
## hand fusion; Run owns commands, damage, RNG, and persistence.

const Catalog = preload("res://scripts/catalog.gd")
const EnemyReinforcements = preload("res://scripts/enemy_reinforcements.gd")
const Energy = preload("res://scripts/battle_energy.gd")
const FusionStacks = preload("res://scripts/fusion_stacks.gd")
const PILE_LIMIT := 1000
const OPTIONAL_GEL := ["gel_dart", "statigel_armor", "electrolyte_gel_pack", "jelly_charged_battery"]

static func initialize(battle: Dictionary) -> void:
	battle["fused_this_turn"] = false
	battle["exiled"] = []
	battle["exiled_inherited"] = []

static func exile_hand(battle: Dictionary, index: int) -> void:
	battle.exiled.append(battle.hand.pop_at(index))
	battle.exiled_inherited.append(battle.hand_inherited.pop_at(index))

static func gel_index(battle: Dictionary, excluding: int = -1) -> int:
	for index in range(battle.hand.size()):
		if index != excluding and battle.hand[index] == "token_gel": return index
	return -1

static func can_consume_gel(battle: Dictionary, index: int) -> bool:
	return index >= 0 and index < battle.hand.size() and battle.hand[index] in OPTIONAL_GEL and gel_index(battle, index) >= 0

static func can_cast(battle: Dictionary, id: String, lane: int, use_gel: bool) -> bool:
	if id in ["gel_dart", "gelitic_blade"] and battle.enemy[lane] == null: return false
	if id == "statigel_armor" and battle.board[lane] == null: return false
	if id == "life_jelly" or (use_gel and id in OPTIONAL_GEL):
		if gel_index(battle) < 0 or battle.exiled.size() >= PILE_LIMIT: return false
	return true

## Called after the spell itself leaves hand. Returns its destination.
static func cast(owner, id: String, lane: int, use_gel: bool) -> String:
	var b: Dictionary = owner.state.battle
	var enhanced := use_gel and id in OPTIONAL_GEL
	if enhanced or id == "life_jelly": exile_hand(b, gel_index(b))
	match id:
		"gelpick": add_hand(owner, "token_gel", 2)
		"purified_gel": add_hand(owner, "token_gel", 2 if b.fused_this_turn else 1)
		"blighted_gel":
			add_hand(owner, "token_gel")
			if b.fused_this_turn: owner.damage_enemy(1)
		"slime_puppet_staff":
			add_hand(owner, "token_slimelet")
			owner.draw_card()
		"overloaded_sludge":
			add_hand(owner, "token_gel", 3)
			owner.draw_card()
		"gel_dart": owner.damage_unit("enemy", lane, 3 if enhanced else 1)
		"gelitic_blade":
			var target: Dictionary = b.enemy[lane]
			owner.damage_unit("enemy", lane, 4)
			if int(target.hp) <= 0: add_hand(owner, "token_gel")
		"statigel_armor":
			var bonus := 2 if enhanced else 1
			b.board[lane].atk += bonus
			b.board[lane].hp += bonus
			b.board[lane].max_hp += bonus
		"electrolyte_gel_pack":
			Energy.gain(b, 2)
			owner.draw_card()
		"jelly_charged_battery":
			for _i in range(3 if b.fused_this_turn else 2): owner.draw_card()
		"life_jelly": owner.heal_owner("board", 3, "hand")
	if id == "purified_gel" or (enhanced and id in ["electrolyte_gel_pack", "jelly_charged_battery"]): return "draw"
	return "discard"

static func is_spell(id: String) -> bool:
	return id in ["gelpick", "purified_gel", "blighted_gel", "slime_puppet_staff", "overloaded_sludge", "gel_dart", "gelitic_blade", "statigel_armor", "electrolyte_gel_pack", "jelly_charged_battery", "life_jelly"]

static func add_hand(owner, id: String, count: int = 1) -> void:
	var b: Dictionary = owner.state.battle
	for _i in range(count):
		if FusionStacks.hand_capacity_available(b) > 0:
			b.hand.append(id)
			b.hand_inherited.append(false)
		elif Catalog.is_token(id): owner.note("手牌已满，生成的「%s」消散。" % Catalog.CARDS[id].name)
		elif b.discard.size() < PILE_LIMIT:
			b.discard.append(id)
			b.discard_inherited.append(false)

static func on_entry(owner, side: String, lane: int) -> void:
	var b: Dictionary = owner.state.battle
	var card: Dictionary = b[side][lane]
	if card.get("collapse", false): card["collapse_turn"] = int(b.turn) + 1
	match card.get("entry", ""):
		"fill_slimes":
			for slot in range(b[side].size()):
				if b[side][slot] == null: _summon(owner, side, slot, "token_blue_slime")
		"paladins":
			for id in ["token_ebonian_paladin", "token_crimulan_paladin"]:
				var slot: int = b[side].find(null)
				if slot >= 0: _summon(owner, side, slot, id)
			var inserted: Array = []
			for _i in range(5): inserted.append("token_ebonian_paladin"); inserted.append("token_crimulan_paladin")
			if side == "enemy":
				EnemyReinforcements.initialize_deck(b, owner.rng, int(owner.state.stage))
				EnemyReinforcements.insert_cards(b, inserted, owner.rng)
			elif b.draw.size() + inserted.size() <= PILE_LIMIT:
				for id in inserted:
					b.draw.append(id)
					b.draw_inherited.append(false)
				owner.shuffle_battle_draw()
			owner.state.rng = owner.rng.state

static func _summon(owner, side: String, lane: int, id: String) -> void:
	owner.state.battle[side][lane] = owner.unit(id, side == "board")
	owner.apply_entry(side, lane)

static func on_death(owner, side: String, card: Dictionary, lane: int = -1) -> void:
	match card.get("drop", ""):
		"gel":
			if side == "board": add_hand(owner, "token_gel")
		"slimelet":
			if side == "board": add_hand(owner, "token_slimelet", 2)
		"heal":
			owner.heal_owner(side, 3, side, lane)
		"damage":
			if side == "board": owner.damage_enemy(3)
			else: owner.damage_player(3)

static func start_turn(owner, side: String) -> void:
	var b: Dictionary = owner.state.battle
	# Snapshot identities: an earlier death may replace a lane or summon units.
	var starting: Array = b[side].duplicate()
	for lane in range(starting.size()):
		var card = starting[lane]
		if card != null and is_same(b[side][lane], card) and card.get("collapse_turn", PILE_LIMIT + int(b.turn)) <= b.turn:
			owner.kill_unit(side, lane)
	# Enemies draw one ordinary queued card; they never search the deck for
	# free summons, fuse or gain a hand. Only the player's Summon searches.
	if side != "board": return
	for id in ["token_ebonian_paladin", "token_crimulan_paladin"]:
		var slot: int = b.board.find(null)
		if slot < 0: break
		var present := false
		for card in b.board:
			if card != null and card.id == id: present = true
		if present: continue
		var index: int = b.draw.find(id)
		if index < 0: continue
		b.draw.remove_at(index)
		b.draw_inherited.remove_at(index)
		_summon(owner, "board", slot, id)

static func aura(battle: Dictionary, side: String, card: Dictionary, kind: String) -> int:
	if not Catalog.has_tag(card.id, "slime"): return 0
	var bonus := 0
	for ally in battle[side]:
		if ally != null and ally.get("aura", "") == kind: bonus += 1
	return bonus
