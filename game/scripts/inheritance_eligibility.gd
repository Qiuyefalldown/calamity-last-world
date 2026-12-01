extends RefCounted
## Only the immediately preceding, completed expedition may supply a legacy card.
## Snapshots remain useful for history even when they do not qualify here.

const COMPLETED_ENDINGS := [
	"旅人离席", "无瑕的实验", "未被写完的世界", "灰烬里的房子", "金色继承人", "残页守望者"
]

static func eligible_state(source: Dictionary) -> bool:
	if source.get("phase", "") != "ending" or not source.get("ending", "") in COMPLETED_ENDINGS:
		return false
	var health: Variant = source.get("hp")
	return (health is int or health is float) and is_finite(float(health)) and floor(float(health)) == float(health) and health > 0

static func eligible_record(source: Dictionary) -> bool:
	# A narrative escape is a completed ending; abandoning a run has no ending.
	var ending: Variant = source.get("ending", "")
	if not ending is String or ending not in COMPLETED_ENDINGS:
		return false
	return source.get("result", "") == ("left" if ending == "旅人离席" else "victory")
