extends SceneTree

const Race = preload("res://race/race.gd")
const Catalog = preload("res://stages/stage_catalog.gd")
const STEP := 1.0 / 120.0


func _initialize() -> void:
	var all_passed := true
	for stage_id in range(Catalog.STAGES.size()):
		Catalog.select_stage(stage_id)
		var race := Race.new()
		while race.snapshot().distance < 127.0:
			race.advance(STEP, 0.0, false, false)
		for tick in range(33):
			race.advance(STEP, -0.8, false, false, true)
		var slide := race.snapshot()
		for tick in range(40):
			race.advance(STEP, 0.57, false, false)
		var caught := race.snapshot()
		var passed: bool = (
			absf(slide.drift) > 0.16 and slide.scrub > 0.55
			and absf(caught.drift) < absf(slide.drift) * 0.42
			and caught.status == "running" and caught.recovery == 0.0
		)
		all_passed = all_passed and passed
		print("DRIFT stage=%d %s | slide %.1f°; countersteer %.1f°; tire scrub %.2f"
			% [stage_id, "PASS" if passed else "FAIL", absf(rad_to_deg(slide.drift)), absf(rad_to_deg(caught.drift)), slide.scrub])
	quit(0 if all_passed else 1)
