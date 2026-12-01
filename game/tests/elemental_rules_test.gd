extends SceneTree

const Elemental = preload("res://scripts/elemental_rules.gd")
const Catalog = preload("res://scripts/catalog.gd")
const CardLore = preload("res://scripts/card_lore.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const Run = preload("res://scripts/run.gd")

const EARTH := "大地护身"
const CLOUD := "来去无踪"
const TIDAL := "涌潮悲歌"
const SANDSTORM := "沙尘暴"
const FADING_STORM := "尘声渐稀"

class CountingRng:
	extends RefCounted
	var calls := 0

	func randi_range(from: int, to: int) -> int:
		calls += 1
		return from + ((calls - 1) % (to - from + 1))

class FakeOwner:
	extends RefCounted
	var state: Dictionary = {"battle": {}}
	var rng: Variant = RandomNumberGenerator.new()
	var notes := 0
	var heals: Array = []
	var made: Array = []
	var entry_calls: Array = []
	var direct_calls: Array = []
	var owner_damage: Array = []

	func note(_message: String) -> void:
		notes += 1

	func heal_unit(side: String, lane: int, amount: int, source_side: String = "", source_lane: int = -1) -> int:
		var card: Dictionary = state.battle[side][lane]
		var before := int(card.hp)
		card.hp = mini(int(card.max_hp), before + amount)
		var healed := int(card.hp) - before
		if healed > 0:
			heals.append({"side":side, "lane":lane, "amount":healed, "source_side":source_side, "source_lane":source_lane})
		return healed

	func unit(id: String, allied: bool = true) -> Dictionary:
		made.append({"id":id,"allied":allied})
		var card: Dictionary = Catalog.card(id)
		card["max_hp"] = int(card.hp)
		card["statuses"] = {}
		return card

	func apply_entry(side: String, lane: int) -> void:
		entry_calls.append({"side":side,"lane":lane})

	func damage_player(amount: int) -> void:
		var blocked: int = mini(amount, int(state.battle.get("ward", 0)))
		state.battle["ward"] = int(state.battle.get("ward", 0)) - blocked
		state.hp = maxi(0, int(state.hp) - (amount - blocked))
		owner_damage.append({"side":"board","amount":amount,"blocked":blocked})

	func damage_enemy(amount: int) -> void:
		state.battle.enemy_hp = int(state.battle.enemy_hp) - amount
		owner_damage.append({"side":"enemy","amount":amount})

	func damage_unit_direct(side: String, lane: int, amount: int, source_side: String = "", source_lane: int = -1) -> int:
		var card: Dictionary = state.battle[side][lane]
		var before: int = int(card.hp)
		card.hp = before - amount
		direct_calls.append({"side":side,"lane":lane,"amount":amount,"source_side":source_side,"source_lane":source_lane})
		if card.hp <= 0: state.battle[side][lane] = null
		return mini(before, amount)

var checks := 0
var failures := 0

func _initialize() -> void:
	exercise()

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func unit(id: String, trait_names: Array = [], hp: int = 3, max_hp: int = 5, atk: int = 2) -> Dictionary:
	return {"id":id, "name":id, "traits":trait_names.duplicate(), "hp":hp, "max_hp":max_hp, "atk":atk}

func side_array(lane_count: int) -> Array:
	var values: Array = []
	values.resize(lane_count)
	values.fill(null)
	return values

func identity_count(values: Array, sought: Variant) -> int:
	var count := 0
	for value in values:
		if is_same(value, sought):
			count += 1
	return count

func find_identity(values: Array, sought: Variant) -> int:
	for index in range(values.size()):
		if is_same(values[index], sought):
			return index
	return -1

func exercise() -> void:
	_test_earth_shield_and_zero_hits()
	_test_cloud_evasion_and_rng()
	_test_cloud_movement_for_lane_counts()
	_test_anahita_presence_and_bonuses()
	_test_anahita_attacks_heal_both_sides()
	_test_sandstorm_catalog_and_entry()
	_test_sandstorm_decay_and_redirect()
	print("ELEMENTAL RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_earth_shield_and_zero_hits() -> void:
	var owner := FakeOwner.new()
	var earth := unit("earth_elemental", [EARTH], 5, 5)
	owner.state.battle = {"board":[earth], "enemy":[null]}
	owner.rng = CountingRng.new()
	Elemental.sync_field(owner)
	check(earth.get("earth_shield_used", null) == false, "A newly synchronized Earth Elemental initializes its persistent shield")
	check(Elemental.incoming_attack(owner, "board", 0, 0) == 0 and not earth.earth_shield_used, "A zero-attack hit leaves the Earth shield unused")
	check(owner.rng.calls == 0, "Zero damage consumes no elemental randomness")
	check(Elemental.incoming_attack(owner, "board", 0, 3) == 0 and earth.earth_shield_used, "Earth shield negates its first positive attack hit")
	check(Elemental.incoming_attack(owner, "board", 0, 2) == 2, "Earth shield remains used after the first positive hit")
	check(Elemental.incoming_attack(owner, "board", 4, 2) == 2 and Elemental.incoming_attack(owner, "invalid", 0, 2) == 2, "Missing units and invalid sides take the incoming amount unchanged")

func _test_cloud_evasion_and_rng() -> void:
	var owner := FakeOwner.new()
	var cloud := unit("cloud_elemental", [CLOUD])
	owner.state.battle = {"board":[cloud], "enemy":[]}
	var rng := RandomNumberGenerator.new()
	rng.seed = 90121
	owner.rng = rng
	var state_before: int = rng.state
	check(Elemental.incoming_attack(owner, "board", 0, 0) == 0 and rng.state == state_before, "Cloud does not roll evasion for a zero amount")
	var evaded := 0
	var trial_count := 900
	for _trial in range(trial_count):
		if Elemental.incoming_attack(owner, "board", 0, 1) == 0:
			evaded += 1
	check(evaded >= 260 and evaded <= 340, "Cloud evasion uses the caller RNG at roughly one chance in three")
	check(owner.notes == evaded, "Each successful Cloud evasion records a battle note")

func _test_cloud_movement_for_lane_counts() -> void:
	for lane_count in [0, 1, 4, 5]:
		var owner := FakeOwner.new()
		var board := side_array(lane_count)
		var enemy := side_array(lane_count)
		var clouds: Array = []
		for side_array_value in [board, enemy]:
			for lane in range(0, lane_count, 2):
				var cloud := unit("cloud_elemental", [CLOUD], 3, 5, 2)
				side_array_value[lane] = cloud
				clouds.append(cloud)
		owner.state.battle = {"board":board, "enemy":enemy}
		var counter := CountingRng.new()
		owner.rng = counter
		if clouds.size() > 1:
			check(clouds[0] == clouds[1] and not is_same(clouds[0], clouds[1]), "%d-lane fixture contains value-identical Cloud dictionaries with distinct identities" % lane_count)
		Elemental.end_round(owner)
		var expected_rolls := clouds.size() if lane_count > 1 else 0
		check(counter.calls == expected_rolls, "%d-lane end round rolls once per Cloud identity when another lane exists" % lane_count)
		var identity_ok := true
		for index in range(clouds.size()):
			var cloud: Dictionary = clouds[index]
			var side_units: Array = board if index < clouds.size() / 2 else enemy
			identity_ok = identity_ok and identity_count(side_units, cloud) == 1
			if lane_count > 1:
				identity_ok = identity_ok and find_identity(side_units, cloud) >= 0
		check(identity_ok, "%d-lane movement preserves each Cloud object exactly once" % lane_count)

func _test_anahita_presence_and_bonuses() -> void:
	var owner := FakeOwner.new()
	var anahita := unit("anahita", [TIDAL], 2, 4)
	var leviathan := unit("leviathan", [], 5, 8, 4)
	var enemy_anahita := unit("anahita", [TIDAL], 2, 4)
	var enemy_leviathan := unit("leviathan", [], 5, 8, 4)
	owner.state.battle = {"board":[anahita, leviathan], "enemy":[enemy_anahita, enemy_leviathan]}
	Elemental.sync_field(owner)
	check(anahita.tidal_active and anahita.max_hp == 7 and anahita.hp == 5, "Anahita gains three current and maximum health while Leviathan is present")
	check(Elemental.attack_bonus(owner.state.battle, "board", anahita) == 2 and Elemental.attack_bonus(owner.state.battle, "enemy", enemy_anahita) == 2, "Tidal attack bonus follows the correct side")
	check(Elemental.attack_bonus(owner.state.battle, "board", leviathan) == 0, "The derived attack bonus belongs to Anahita, not Leviathan")
	Elemental.sync_field(owner)
	check(anahita.max_hp == 7 and anahita.hp == 5, "Repeated field synchronization does not stack the buff")
	owner.state.battle.board[1] = null
	anahita.hp = 7
	Elemental.sync_field(owner)
	check(not anahita.tidal_active and anahita.max_hp == 4 and anahita.hp == 4, "Leviathan departure removes Anahita's three max health and safely clamps current health")
	check(Elemental.attack_bonus(owner.state.battle, "board", anahita) == 0, "Anahita loses dynamic attack while Leviathan is absent")
	owner.state.battle.board[1] = leviathan
	Elemental.sync_field(owner)
	check(anahita.tidal_active and anahita.max_hp == 7 and anahita.hp == 7, "Leviathan return restores Anahita's health buff exactly once")
	check(enemy_anahita.max_hp == 7 and enemy_anahita.hp == 5, "Enemy-side Leviathan synchronizes its own Anahita")

func _test_anahita_attacks_heal_both_sides() -> void:
	for side in ["board", "enemy"]:
		var owner := FakeOwner.new()
		var actor := unit("anahita", [TIDAL], 1, 4)
		var leviathan := unit("leviathan", [], 6, 10)
		var units := [actor, leviathan]
		owner.state.battle = {"board":side_array(2), "enemy":side_array(2)}
		owner.state.battle[side] = units
		Elemental.after_attack(owner, side, 0)
		check(actor.hp == 2 and leviathan.hp == 7, "%s Tidal attack heals both Anahita and Leviathan by one" % side)
		check(owner.heals.size() == 2 and owner.heals[0].side == side and owner.heals[1].side == side, "%s healing uses the shared real-heal owner API" % side)
		Elemental.after_attack(owner, side, 1)
		check(owner.heals.size() == 2, "%s Leviathan does not self-trigger Anahita's on-attack healing" % side)

func _test_sandstorm_catalog_and_entry() -> void:
	var card := Catalog.card("sand_elemental")
	var token := Catalog.card("token_sandstorm")
	check(card.cost == 2 and card.atk == 3 and card.hp == 2 and card.family == "元素之灵"
		and Catalog.rarity("sand_elemental") == "rare" and Catalog.is_collectible("sand_elemental"),
		"Sand Elemental is a collectible Rare 2/3/2 spirit")
	check(card.traits == [SANDSTORM] and token.traits == [FADING_STORM] and token.cost == 0 and token.atk == 0
		and token.hp == 4 and Catalog.is_token("token_sandstorm") and not Catalog.is_collectible("token_sandstorm"),
		"Sandstorm has the fading trait and remains a non-collectible 0/4 token")
	var entry := CardLore.get_entry("sand_elemental")
	var storm_entry := CardLore.get_entry("token_sandstorm")
	check(not entry.body.is_empty() and not storm_entry.body.is_empty(), "Both new cards have independent original lore entries")
	check(CardPacks.catalog("elemental_spirits").card_ids.size() == 7
		and CardPacks.catalog("elemental_spirits").card_ids.has("sand_elemental")
		and CardPacks.catalog("elemental_spirits").card_ids.has("elemental_heart"),
		"The elemental spirit pack now contains six spirits and the Heart spell")

	for side in ["board", "enemy"]:
		var owner := FakeOwner.new()
		var board := side_array(3)
		var enemy := side_array(3)
		owner.state.battle = {"board":board,"enemy":enemy}
		var actor := unit("sand_elemental", [SANDSTORM])
		owner.state.battle[side][1] = actor
		Elemental.on_entry(owner, side, 1)
		var opposing := "enemy" if side == "board" else "board"
		var storm: Dictionary = owner.state.battle[opposing][1]
		check(storm.id == "token_sandstorm" and owner.made == [{"id":"token_sandstorm","allied":opposing == "board"}],
			"%s Sand Elemental places a correctly owned storm in the opposite open lane" % side)
		check(owner.entry_calls == [{"side":opposing,"lane":1}], "The spawned storm receives normal entry handling exactly once")

	var blocked_owner := FakeOwner.new()
	blocked_owner.state.battle = {"board":[unit("slime")],"enemy":[unit("zombie")]}
	var occupied: Variant = blocked_owner.state.battle.enemy[0]
	blocked_owner.state.battle.board[0] = unit("sand_elemental", [SANDSTORM])
	Elemental.on_entry(blocked_owner, "board", 0)
	check(is_same(blocked_owner.state.battle.enemy[0], occupied) and blocked_owner.made.is_empty(),
		"A blocked opposing lane stays occupied and the storm is not delayed for a later retry")

func _test_sandstorm_decay_and_redirect() -> void:
	var owner := FakeOwner.new()
	var sand_elemental := unit("sand_elemental", [SANDSTORM], 2, 2)
	var board_storm := unit("token_sandstorm", [FADING_STORM], 3, 4)
	var enemy_storm := unit("token_sandstorm", [FADING_STORM], 3, 4)
	owner.state.battle = {"board":[sand_elemental, board_storm],"enemy":[enemy_storm]}
	var rng := CountingRng.new()
	owner.rng = rng
	Elemental.end_round(owner)
	check(board_storm.hp == 2 and enemy_storm.hp == 2 and sand_elemental.hp == 2 and owner.direct_calls.size() == 2
		and owner.direct_calls[0].amount == 1 and owner.direct_calls[1].amount == 1,
		"Both sides' Sandstorms lose one direct HP at round end while their Sand Elemental remains intact")
	check(rng.calls == 0, "Sandstorm decay consumes no random numbers")

	var actual: Variant = Run.new()
	actual.new_run(7051)
	actual.start_battle()
	var fragile: Dictionary = actual.unit("token_sandstorm")
	fragile.hp = 1
	actual.state.battle.board[0] = fragile
	actual._recording_turn = true
	Elemental.end_round(actual)
	actual._recording_turn = false
	var decay_events: Array = actual.attack_sequence()
	var has_decay_step := false
	for event in decay_events:
		for step in event.get("unit_vital_steps", []):
			if step.get("target_id", "") == "token_sandstorm" and step.get("amount", 0) == 1:
				has_decay_step = true
	check(actual.state.battle.board[0] == null and not actual.state.battle.discard.has("token_sandstorm")
		and has_decay_step, "A lethal decay uses normal token death and records its real unit-vital step without a discard")

	var redirect_owner := FakeOwner.new()
	var storm := unit("token_sandstorm", [FADING_STORM], 4, 4)
	var sand := unit("sand_elemental", [SANDSTORM])
	redirect_owner.state = {"hp":10,"battle":{"board":[storm],"enemy":[sand],"ward":2,"enemy_hp":20}}
	check(Elemental.redirect_attack(redirect_owner, "board", 0, 3, "enemy", 0)
		and storm.hp == 4 and redirect_owner.state.hp == 9 and redirect_owner.state.battle.ward == 0,
		"An enemy Sand Elemental redirects damage to the storm owner's ward and leaves the token unharmed")
	var damage_event_count := redirect_owner.owner_damage.size()
	check(Elemental.redirect_attack(redirect_owner, "board", 0, 0, "enemy", 0)
		and redirect_owner.owner_damage.size() == damage_event_count,
		"A zero-damage attack redirects without causing an owner hit or storm animation")
	check(not Elemental.redirect_attack(redirect_owner, "board", 0, 2, "board", 0),
		"A non-Sand-Elemental source cannot redirect into a storm")
	var redirect_enemy_storm := unit("token_sandstorm", [FADING_STORM], 4, 4)
	redirect_owner.state.battle.enemy[0] = redirect_enemy_storm
	redirect_owner.state.battle.board[0] = sand
	var boss_hp := int(redirect_owner.state.battle.enemy_hp)
	check(Elemental.redirect_attack(redirect_owner, "enemy", 0, 3, "board", 0)
		and redirect_enemy_storm.hp == 4 and redirect_owner.state.battle.enemy_hp == boss_hp - 3,
		"A player Sand Elemental redirects through the existing boss-damage API without damaging its token")
