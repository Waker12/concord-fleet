class_name Ent
extends RefCounted
## Plain data classes for everything on the battlefield. The simulation (Sim) owns the logic.

enum { UNIT, STATION, FLAG, MINER, BUILDER }

class TurretState:
	var c := 0.0      # charge 0..1
	var r := 0.0      # recoil 0..1
	var f := 0.0      # muzzle flash 0..1
	var b := 0        # last barrel fired
	var busy := false

class Body:
	var kind := 0
	var id := 0
	var team := "blue"
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var rot := 0.0
	var s := 1.0
	var d: Dictionary = {}       # hull data (parts, turrets, bounds...)
	var key := ""                # atlas key
	var hp := 100.0
	var maxhp := 100.0
	var sh := 0.0
	var maxsh := 0.0
	var ar := 0.0
	var last_hit := -9.0
	var flash := 0.0
	var alive := true
	var angs: Array[float] = []
	var ts: Array = []
	var pdcd: Array[float] = []
	var pd_t: Array = []
	var rad := 8.0
	var length := 20.0
	var stun_t := 0.0
	var bubble := 0.0
	var damage_pts: Array[Vector2] = []

	func setup_turrets(face: float) -> void:
		var n: int = d.get("turrets", []).size()
		while angs.size() < n:
			angs.append(face)
		angs.resize(n)
		while ts.size() < n:
			ts.append(TurretState.new())
		ts.resize(n)
		pdcd.resize(n)
		pd_t.resize(n)

	func tick_turrets(dt: float) -> void:
		for st in ts:
			st.r = maxf(0.0, st.r - dt * 3.0)
			st.f = maxf(0.0, st.f - dt * 5.0)

class Unit extends Body:
	var ship := ""
	var def: Dictionary = {}     # stats (U table)
	var role := "front"
	var av := 0.0
	var bank := 0.0
	var th := 1.3
	var cds: Array[float] = []
	var jitter := 0.0
	var cl := 0.0
	var ctl := 0               # ShipControl.State: the one explicit behaviour state of this hull
	var tgt_t := 0.0           # seconds until the target may be re-evaluated (stable targeting)
	var run_side := 0.0        # light hulls: committed lateral side of the current attack run
	var shots := 0
	var bwcd := 4.0
	var siege_charge := 0.0
	var siege_busy := false
	var siege_cd := 2.0
	var siege_recoil := 0.0
	var siege_target = null
	var bubble_t := 0.0
	var goal := Vector2.ZERO   # movement goal written by this ship's owner (its fleet, the player or a script)
	var has_goal := false
	var lane := Vector2.ZERO   # lane offset inside the owning fleet's frame (x lateral, y distance behind)
	var fleet_id := -1         # BattleFleets fleet that owns this ship's goal (-1: none)
	var scripted := false      # a director brain (pirates, old ones, convoy, derelicts) owns the goal
	var regroup := false       # damaged: falling back behind the line to repair
	var obj = null             # structural objective of a siege hull (its spinal weapon target)
	var tgt: Body = null
	var aim_tgt: Body = null
	var dec_t := 0.0
	var was_dec := false
	var warp_t := 0.0
	var arrive := 0.0
	var xp := 0
	var rank := 0
	var buff := false
	var bar := -1.0
	var bar_down := 0.0
	var bar_hit := -9.0
	var bar_fl := 0.0
	var bar_hp := Vector2.ZERO
	var burn := 0.0
	var bursts := 0
	var seen := false
	var captain := false       # the player's own ship
	var wing := false          # one of the captain's recruited wingmen (flies with the captain)
	var od_t := 0.0            # Overdrive time left
	var tutorial_siege := false # scripted prologue siege hull; independent of temporary formation membership
	var size := "m"
	var ace := ""              # named commander / ace (gold tag, tougher, drops a bounty)
	var vessel_name := ""      # individual ship name; deliberately separate from its commander
	var dstate := 0            # capital damage state: 1 fires, 2 turret or engines hit, 3 bridge hit
	var sp_k := 1.0            # speed factor (crippled engines, immobile derelicts)
	var wdis: Array = []       # weapon indices knocked out
	var slow_t := 0.0          # harpooned: slowed while > 0
	var fire_t := 0.0          # burning (plasma flamer): hull damage over time while > 0
	var convoy := false        # escort-mission freighter (not part of any formation)
	var wslot := -1            # wingman: its slot in your fleet formation (Sim.WING_SLOTS)
	var woff := Vector2.INF    # wingman: custom offset from your ship (set by dragging in the Fleet panel)
	var fleet_tag := -1        # campaign fleet this ship belongs to (MCV task groups keep their identity)
	var leave_t := -1.0        # >= 0 while jumping out of the sector

class Station extends Body:
	var sid := ""
	var ship := ""
	var build := 1.0
	var prog := 0.0
	var cd := 2.0
	var slot_id := ""

class Flag extends Body:
	var cds: Array[float] = [1.0, 2.5]

class Miner extends Body:
	var dock: Station
	var field: Dictionary
	var ph := 0.0
	var last := 0.0
	var mining := false
	var dead := 0.0

class Builder extends Body:
	var target := Vector2.ZERO
	var has_target := true
	var st := "go"
	var t := 0.0
	var stn: Station = null

class Drone:
	var team := "blue"
	var owner: Unit
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var st := "out"
	var t := 0.0
	var oa := 0.0
	var cd := 0.4
	var alive := true
	var bomber := false
	var dmg := 0.0

class Mine:
	var team := "blue"
	var owner: Unit
	var pos := Vector2.ZERO
	var arm := 0.9
	var life := 50.0
	var dmg := 150.0
	var ph := 0.0
