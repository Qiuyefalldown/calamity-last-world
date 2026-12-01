extends SceneTree

const Eligibility = preload("res://scripts/inheritance_eligibility.gd")
const Profile = preload("res://scripts/profile.gd")
var checks := 0
var failures := 0

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _initialize() -> void:
	for ending in Eligibility.COMPLETED_ENDINGS:
		check(Eligibility.eligible_state({"phase":"ending", "ending":ending, "hp":1}), "A completed living ending qualifies: " + ending)
		check(Eligibility.eligible_record({"ending":ending, "result":"left" if ending == "旅人离席" else "victory"}), "The corresponding archived ending qualifies: " + ending)
	check(not Eligibility.eligible_state({"phase":"camp", "ending":"", "hp":20}), "Restarting an unfinished expedition cannot offer a card")
	check(not Eligibility.eligible_state({"phase":"ending", "ending":"烛火熄灭", "hp":0}), "Death is never an inheritance source")
	check(not Eligibility.eligible_state({"phase":"ending", "ending":"残页守望者", "hp":0}), "An invalid dead victory does not qualify")
	check(not Eligibility.eligible_state({"phase":"ending", "ending":"unknown", "hp":10}), "Unknown endings do not qualify")
	check(not Eligibility.eligible_state({"phase":"ending", "ending":"残页守望者", "hp":true}), "Boolean health cannot impersonate a completed run")
	check(not Eligibility.eligible_record({"ending":"残页守望者", "result":"abandoned"}), "Abandonment cannot borrow an old ending marker")
	check(not Eligibility.eligible_record({"ending":"", "result":"left"}), "Leaving without reaching a narrative ending is ineligible")
	check(not Eligibility.eligible_record({"ending":"烛火熄灭", "result":"death"}), "Archived death is ineligible")
	var profile := Profile.new()
	var options := [{"id":"slime"}]
	profile.data.runs = [{"ending":"残页守望者", "result":"victory", "inheritance":options}]
	check(profile.inheritance_candidates() == options, "The immediately previous completed run offers its cards")
	var detached := profile.inheritance_source()
	detached.inheritance.clear()
	check(profile.inheritance_candidates() == options, "Consumers cannot mutate the archived source through an offer")
	profile.data.runs.append({"ending":"烛火熄灭", "result":"death", "inheritance":options})
	check(profile.inheritance_candidates().is_empty(), "A later death blocks fallback to an earlier victory")
	profile.data.runs.append({"ending":"", "result":"abandoned", "inheritance":options})
	check(profile.inheritance_source().is_empty(), "A later restart also blocks fallback to an older eligible run")
	print("INHERITANCE ELIGIBILITY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
