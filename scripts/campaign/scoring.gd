class_name CampaignScoring
extends RefCounted
## Turns the finished plates and weld into a score breakdown with plain-English deductions.


static func score(level: Dictionary, plates: Array, weld: WeldSim) -> Dictionary:
	var m: Dictionary = level.max_score
	var sections: Array[Dictionary] = []
	sections.append(_prep(level, plates, m.prep))
	sections.append(_clean(plates, m.clean))
	sections.append(_weld(level, weld, m.weld))
	var total := 0
	var max_total := 0
	for s in sections:
		total += int(s.score)
		max_total += int(s.max)
	return {
		"sections": sections,
		"score": total,
		"max": max_total,
		"stars": LevelDefs.stars_for(total, max_total),
	}


static func column_bevel_score(w: float, bevel_height: float, target_angle: float, tol: float) -> float:
	if w < 0.05:
		return 0.0
	var err := absf(rad_to_deg(atan(w / bevel_height)) - target_angle)
	if err <= tol:
		return 1.0
	return clampf(1.0 - (err - tol) / 12.0, 0.0, 1.0)


static func _prep(level: Dictionary, plates: Array, max_pts: int) -> Dictionary:
	var notes: Array[String] = []
	var total := 0.0
	var names := ["top", "bottom"]
	for pi in plates.size():
		var p: PlateSurface = plates[pi]
		var sum := 0.0
		var bare := 0
		var steep := 0
		var shallow := 0
		for w in p.bevel_w:
			sum += column_bevel_score(w, p.bevel_height, level.bevel_angle, level.angle_tolerance)
			if w < 0.05:
				bare += 1
			else:
				var a := rad_to_deg(atan(w / p.bevel_height))
				if a < level.bevel_angle - level.angle_tolerance:
					steep += 1
				elif a > level.bevel_angle + level.angle_tolerance:
					shallow += 1
		total += sum / p.cols
		var mm := PlateSurface.CELL
		if bare > 0:
			notes.append("%d mm of the %s plate edge not beveled" % [roundi(bare * mm), names[pi]])
		if steep > 0:
			notes.append("%d mm of the %s bevel under %d° (not ground enough)" % [roundi(steep * mm), names[pi], int(level.bevel_angle - level.angle_tolerance)])
		if shallow > 0:
			notes.append("%d mm of the %s bevel over %d° (ground past the line)" % [roundi(shallow * mm), names[pi], int(level.bevel_angle + level.angle_tolerance)])
	var frac := total / plates.size()
	return {"name": "Prep", "score": roundi(frac * max_pts), "max": max_pts, "notes": notes}


static func _clean(plates: Array, max_pts: int) -> Dictionary:
	var notes: Array[String] = []
	var clean := 0.0
	var oil_left := 0.0
	for p: PlateSurface in plates:
		clean += p.zone_cleanliness()
		oil_left += p.oil_remaining()
	clean /= plates.size()
	oil_left /= plates.size()
	var scale_pts := roundi(clampf((clean - 0.5) / 0.48, 0.0, 1.0) * max_pts * 0.6)
	var oil_pts := roundi(clampf((1.0 - oil_left) / 0.95, 0.0, 1.0) * max_pts * 0.4)
	if clean < 0.98:
		notes.append("%d%% of the clean zone still has mill scale or rust" % roundi((1.0 - clean) * 100.0))
	if oil_left > 0.05:
		notes.append("%d%% of the oil is still on the plates (spray acetone, then wipe)" % roundi(oil_left * 100.0))
	return {"name": "Clean", "score": scale_pts + oil_pts, "max": max_pts, "notes": notes}


static func _weld(level: Dictionary, w: WeldSim, max_pts: int) -> Dictionary:
	var notes: Array[String] = []
	var req := LevelDefs.required_half_cap(level)
	var i0 := int(level.weld_ends_margin / WeldSim.SAMPLE)
	var i1 := w.n - 1 - i0
	var count := i1 - i0 + 1

	# Fusion: did the puddle wet both toes?
	var fusion := 0.0
	var unwelded := 0
	var toe_miss := 0
	# Size: right amount of filler?
	var size_sum := 0.0
	var under := 0
	var over := 0
	# Heat
	var hot := 0
	var burned := 0
	for i in range(i0, i1 + 1):
		var welded := w.right_cov[i] > w.left_cov[i]
		if not welded:
			unwelded += 1
		else:
			var l := 1.0 if w.left_cov[i] <= -req else 0.0
			var r := 1.0 if w.right_cov[i] >= req else 0.0
			fusion += (l + r) * 0.5
			if l + r < 2.0:
				toe_miss += 1
		var f := w.fill[i]
		var s := 1.0
		if f < 0.8:
			s = f / 0.8
			under += 1
		elif f > 1.35:
			s = clampf(1.0 - (f - 1.35) / 1.0, 0.0, 1.0)
			over += 1
		size_sum += s
		if w.max_heat[i] > WeldSim.OVERHEAT:
			hot += 1
		if w.burned[i]:
			burned += 1
	var mm := WeldSim.SAMPLE
	if unwelded > 0:
		notes.append("%d mm of the joint never got welded" % roundi(unwelded * mm))
	if toe_miss > 0:
		notes.append("%d mm with lack of fusion at a toe (stay centred, or weave)" % roundi(toe_miss * mm))
	if under > 0:
		notes.append("%d mm underfilled (dab more filler)" % roundi(under * mm))
	if over > 0:
		notes.append("%d mm with too much filler" % roundi(over * mm))

	# Ripples: even spacing between dabs = a nice stack of dimes.
	var xs: Array[float] = []
	for d in w.dimes:
		var x: float = d.pos.x
		if x >= level.weld_ends_margin and x <= w.length - level.weld_ends_margin:
			xs.append(x)
	xs.sort()
	var ripple := 0.0
	if xs.size() >= 3:
		var gaps: Array[float] = []
		for k in range(1, xs.size()):
			gaps.append(xs[k] - xs[k - 1])
		var mean := 0.0
		for g in gaps:
			mean += g
		mean /= gaps.size()
		var v := 0.0
		for g in gaps:
			v += (g - mean) * (g - mean)
		var cv := sqrt(v / gaps.size()) / maxf(mean, 0.01)
		ripple = clampf(1.0 - (cv - 0.25) / 0.6, 0.0, 1.0)
		ripple *= clampf(float(xs.size()) / 30.0, 0.0, 1.0)
		if cv > 0.4:
			notes.append("Ripple spacing is uneven (keep a steady dab rhythm)")
	else:
		notes.append("Hardly any filler dabbed")

	var heat_score := clampf(1.0 - float(hot) / count - 3.0 * float(burned) / count - 0.04 * w.cold_dabs, 0.0, 1.0)
	heat_score *= float(count - unwelded) / count
	if hot > 0:
		notes.append("%d mm overheated (travel a bit faster)" % roundi(hot * mm))
	if burned > 0:
		notes.append("%d mm burned through" % roundi(burned * mm))
	if w.cold_dabs > 0:
		notes.append("%d cold dabs (rod stuck: wait for the puddle)" % w.cold_dabs)

	var pts := max_pts * (0.3 * fusion / count + 0.3 * size_sum / count + 0.2 * ripple + 0.2 * heat_score)
	return {"name": "Weld", "score": roundi(pts), "max": max_pts, "notes": notes}
