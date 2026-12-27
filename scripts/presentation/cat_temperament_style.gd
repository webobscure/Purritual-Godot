extends RefCounted
## An original body-language score for the existing three temperaments. Inputs
## are the actual AI state, elapsed time IN that state, true remaining idle time
## and actual player direction. No extra decisions, random numbers or game time.
## Rotation axes below use the native cat's +Z-forward rig space; metres are
## independent of the model's imported units. Values are visual offsets only.
const NONE := &"none"
const CURIOUS_SCAN := &"curious_scan"
const CURIOUS_LISTEN := &"curious_listen"
const CURIOUS_SNIFF := &"curious_sniff"
const COWARD_CROUCH := &"coward_crouch"
const COWARD_WATCH := &"coward_watch"
const COWARD_STARTLE := &"coward_startle"
const COWARD_FLEE := &"coward_flee"
const LAZY_LOAF := &"lazy_loaf"
const LAZY_STRETCH := &"lazy_stretch"
const LAZY_PLOD := &"lazy_plod"
const LAZY_WAKE := &"lazy_wake"
const LAZY_RETREAT := &"lazy_retreat"

static func supports(id:StringName)->bool:
	return id in [CatPersonality.CURIOUS,CatPersonality.COWARD,CatPersonality.LAZY]

static func neutral()->Dictionary:
	return {"cue":NONE,"head":Vector3.ZERO,"ear":Vector2.ZERO,"tail":Vector3.ZERO,
		"lower":0.0,"tuck":0.0}

static func score(id:StringName,state:StringName,age:float,remaining:float,yaw:float,reduced:bool)->Dictionary:
	var a:=maxf(0.0,age)
	var glance:=clampf(yaw,-.95,.95)
	var scan:=0.0 if reduced else sin(a*2.7)
	var sniff:=0.0 if reduced else sin(a*9.0)
	var s:=neutral()
	match id:
		CatPersonality.CURIOUS:
			match state:
				&"idle",&"wander":
					s.cue=CURIOUS_SCAN
					s.head=Vector3(-.12,.28*scan,.10)
					s.ear=Vector2(-.15,-.08)
					s.tail=Vector3(.16,.18,.28)
				&"alert":
					s.cue=CURIOUS_LISTEN
					s.head=Vector3(-.14,glance*.80,.18)
					s.ear=Vector2(-.20,-.11)
					s.tail=Vector3(.20,.10,.26)
				&"approach":
					# The sniff follows an accepted APPROACH, not a predicted roll.
					s.cue=CURIOUS_SNIFF
					s.head=Vector3(.29+.085*sniff,glance*.75,.11*scan)
					s.ear=Vector2(-.16,-.10)
					s.tail=Vector3(.18,.24,.31)
		CatPersonality.COWARD:
			match state:
				&"idle":
					s.cue=COWARD_CROUCH
					s.head=Vector3(.15,.16*scan,-.06)
					s.ear=Vector2(.34,.20)
					s.tail=Vector3(-.45,.30,-.20)
					s.lower=.023;s.tuck=.008
				&"wander":
					s.cue=COWARD_WATCH
					s.head=Vector3(.10,.18*scan,-.08)
					s.ear=Vector2(.30,.17)
					s.tail=Vector3(-.31,.27,-.18)
				&"alert":
					# The short alarm is the real FSM's 180-ms beat before flight.
					s.cue=COWARD_STARTLE
					s.head=Vector3(.25,glance*.78,-.13)
					s.ear=Vector2(.60,.33)
					s.tail=Vector3(-.57,.48,-.31)
					s.lower=.033;s.tuck=.012
				&"flee":
					s.cue=COWARD_FLEE
					s.head=Vector3(.12,0,-.06)
					s.ear=Vector2(.37,.23)
					s.tail=Vector3(-.18,.24,-.15)
		CatPersonality.LAZY:
			match state:
				&"idle":
					# A long real idle allows loafing. Only the last part of the
					# actual countdown loosens the paws for an impending wander.
					var stretch:=1.0-smoothstep(.04,.65,maxf(remaining,0.0))
					s.cue=LAZY_STRETCH if stretch>.25 else LAZY_LOAF
					s.head=Vector3(lerpf(.33,-.20,stretch),.05*scan,lerpf(.16,0,stretch))
					s.ear=Vector2(.24*(1.0-stretch),.17*(1.0-stretch))
					s.tail=Vector3(-.40+.25*stretch,.70*(1.0-stretch),.32*(1.0-stretch))
					s.lower=lerpf(.052,.018,stretch);s.tuck=lerpf(.023,.006,stretch)
				&"wander":
					var rising:=1.0-smoothstep(0.0,.48,a)
					s.cue=LAZY_STRETCH if rising>.30 else LAZY_PLOD
					s.head=Vector3(lerpf(.09,-.22,rising),.08*scan,.07)
					s.ear=Vector2(.14,.08)
					s.tail=Vector3(-.28+.17*rising,.38,.16)
				&"alert":
					# Notice is already much later/closer for this temperament.
					# Wake up on that observed alarm, never invent a slower timer.
					var waking:=smoothstep(0.0,.16,a)
					s.cue=LAZY_WAKE
					s.head=Vector3(lerpf(.26,-.12,waking),glance*.64*waking,.12*(1.0-waking))
					s.ear=Vector2(lerpf(.25,-.13,waking),.11*(1.0-waking))
					s.tail=Vector3(-.27,.32,.13)
					s.lower=.026*(1.0-waking);s.tuck=.010*(1.0-waking)
				&"flee":
					s.cue=LAZY_RETREAT
					s.head=Vector3(.18,0,.03)
					s.ear=Vector2(.16,.12)
					s.tail=Vector3(-.10,.12,.17)
	return s
