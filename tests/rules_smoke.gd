extends SceneTree
## 离线规则冒烟测试（不用安装第三方测试框架）。
const Rules = preload("res://scripts/core/game_rules.gd")

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> bool:
	if not condition:
		push_error("TURN_TEST_FAIL: " + description)
		return false
	return true

func _run() -> void:
	var ok: bool = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261118
	var ids: Array = []
	for p in range(1, 13):
		ids.append(p)
	var state: Dictionary = Rules.make_state(ids)
	for current_n in range(12, 1, -1):
		Rules.begin_round(state, rng)
		ok = _check(state["alive"].size() == current_n, "alive before resolve") and ok
		for p in state["alive"]:
			var hand: Array = state["hands"][p]
			ok = _check(hand.size() == mini(state["round"], Rules.MAX_NORMAL_CARDS), "normal hand cap") and ok
			if state["round"] <= Rules.MAX_NORMAL_CARDS:
				var fresh: Dictionary = hand.back()
				ok = _check(int(fresh["value"]) >= 1 and int(fresh["value"]) <= current_n, "new card numeric range") and ok
		var outcome: Dictionary = Rules.finish_round(state, {})
		ok = _check(bool(outcome.get("ok", false)), "PASS round resolves") and ok
		ok = _check(int(outcome.get("delta", 123)) == 0, "PASS movement zero") and ok
		ok = _check(bool(outcome.get("stats_valid", false)), "card conservation") and ok
	ok = _check(state["alive"].size() == 1, "one survivor") and ok
	var totals: Dictionary = Rules.statistics(state)
	ok = _check(int(totals["issued"]) == 23, "all PASS: 12 + 11 cards, no issue at capacity") and ok
	ok = _check(int(totals["played"]) == 0, "all PASS no played cards") and ok
	# 独立验证相同数字卡牌、负位移与本轮打出后被淘汰。
	var state2: Dictionary = Rules.make_state([1, 2, 3])
	state2["round"] = 1
	state2["initial_index"] = 0
	state2["hands"][1] = [{"id": 11, "value": 3}, {"id": 12, "value": 3}]
	state2["hands"][2] = [{"id": 21, "value": 1}]
	state2["hands"][3] = [{"id": 31, "value": 2}]
	state2["issued"] = {3: 2, 1: 1, 2: 1}
	var r: Dictionary = Rules.finish_round(state2, {
		1: {"type": "play", "card_id": 12, "sign": -1},
		2: {"type": "pass"},
		3: {"type": "pass"}
	})
	ok = _check(bool(r.get("ok", false)), "one card played") and ok
	ok = _check(int(r["delta"]) == -3 and int(r["target_index"]) == 0, "negative and wrap") and ok
	ok = _check(int(r["eliminated"]) == 1, "played player eliminated") and ok
	ok = _check(int(state2["played"].get(3, 0)) == 1, "one 3 consumed") and ok
	ok = _check(int(state2["discarded"].get(3, 0)) == 1, "other 3 discarded") and ok
	ok = _check(bool(r["stats_valid"]), "statistics preserved") and ok
	# 持满后继续 PASS 不新增牌，使用一张后下轮补一张；特殊牌独立。
	var capped: Dictionary = Rules.make_state([1, 2], 5)
	capped["special_cards"][1] = {"defense": 3, "change": 2}
	for turn in range(3):
		Rules.begin_round(capped, rng)
		capped["initial_index"] = 1
		ok = _check(capped["hands"][1].size() == mini(turn + 1, 2), "normal capacity") and ok
		if turn == 2:
			ok = _check(capped["hands"][1].back()["dealt_round"] == 2, "full hand must not animate a new card") and ok
		var actions := {} if turn < 2 else {1: {"type": "play", "card_id": capped["hands"][1][0]["id"], "sign": 1}}
		ok = _check(Rules.finish_round(capped, actions)["stats_valid"], "capped hand statistics") and ok
	ok = _check(capped["hands"][1].size() == 1, "played card freed a slot") and ok
	Rules.begin_round(capped, rng)
	ok = _check(capped["hands"][1].size() == 2 and capped["special_cards"][1]["defense"] == 3, "refill independent of specials") and ok
	ok = _check(capped["hands"][1].back()["dealt_round"] == 4, "replacement card is newly issued") and ok
	ok = _check(Rules.stats_hold(capped), "refill conservation") and ok
	if ok:
		print("TURN_RULES_OK rounds=11 issued=23 repeated_values=pass negative=pass")
		quit(0)
	else:
		quit(2)
