extends Node
## One signal bus, so systems can talk without holding references to each other.
##
## The level flow, HUD, audio and effects all listen here. Nothing subscribes to another
## system's internals, which keeps the cat, the pit and the boss independently testable.

signal cat_spawned(cat: Node3D)
signal cat_captured(cat: Node3D)
signal cat_thrown(cat: Node3D)
## A manual throw actually landed unscored and the cat is loose again.
signal cat_throw_missed(run_number: int)
signal cat_sacrificed(cat: Node3D, energy: int)
## A cat blinked from one spot to another (Black Cat).
signal cat_blinked(cat: Node3D, from: Vector3, to: Vector3)
## A cat turned ethereal (true) or solid again (false) (Ghost Cat).
signal cat_phased(cat: Node3D, ethereal: bool)
## A catch finished on a cat that could no longer be held.
signal cat_escaped(cat: Node3D)
## A rare cat has come into the world and wants it known.
signal cat_announced(cat: Node3D, text: String)
## What a sacrifice did beyond its energy, for the HUD.
signal sacrifice_effect(labels: Array)
## Stage C2's cat threats: an enemy took a loose cat, let one go, or knocked the player's
## cat out of their arms.
signal cat_stolen(cat: Node3D, by: Node3D)
signal cat_freed(cat: Node3D, by: Node3D)
signal cat_snatched(cat: Node3D, by: Node3D)
## A hit on an enemy, for the damage numbers (they add a target's hits up for a moment).
signal enemy_hit_number(enemy: Node3D, amount: int)

## One offering, completed (Stage D1): {id, species, effect, energy, before, after, manual},
## raised once by RitualPit after its energy is in and the RitualLedger has it.
signal offering_made(offering: Dictionary)
## Ritual Blessings (Stage D1): one taken (its level now); a granted one that found no
## tablet to offer (every blessing at its max) and was closed without a screen.
signal blessing_taken(id: StringName, level: int)
signal blessing_skipped(reason: String)

signal ritual_energy_changed(energy: int, target: int)
signal ritual_stage_reached(stage: int)
signal ritual_complete

signal boss_summon_started
signal boss_spawned(boss: Node3D)
signal boss_hp_changed(hp: int, max_hp: int)
signal boss_phase_changed(index: int, phase_name: String)
signal boss_state_changed(state_name: String)
signal boss_defeated
## The victory's beats, in order: "fall" (the god starts to go over), "summoned" (the
## kitten starts to come out), "kitten" (it is out, facing the camera, meowing),
## "release" (the close-up lets go, the player gets control back), "end" (the camera is
## back on the player). RitualClearing emits them; the HUD and LevelFlow only listen.
signal victory_beat(beat: String)

signal enemy_spawned(enemy: Node3D)
## An upgrade was taken (Stage C1): its id and the level it is now at.
signal upgrade_taken(id: StringName, level: int)
## The WaveDirector's rhythm moved on: "BUILDUP", "PEAK" or "BREATHER", in cycle `cycle`.
signal wave_phase_changed(phase_name: String, cycle: int)
## An enemy has died, once. `xp` is what it is worth; the future ExperienceSystem banks it
## from here, and nothing else hands out kill rewards.
signal enemy_died(enemy: Node3D, xp: int)

signal player_hp_changed(hp: int, max_hp: int)
signal player_carry_changed(carrying: bool)
## Actual resolved player movement across a district boundary. Observation only.
signal player_district_crossed(player: CharacterBody3D, origin: Vector3, destination: Vector3, run: int)
## Read-only catch status: hidden, ready, catching, no_target, escaped, out_of_range, lost.
signal catch_feedback_changed(state: StringName)
## Read-only manual offering estimate: hidden, distant, adjust, or lined_up.
signal offering_aim_changed(state: StringName)
signal player_died
## Ritual cast HUD: game-time seconds remaining, total cooldown, and whether a cast can start.
signal ritual_cast_changed(remaining: float, total: float, available: bool)
## Dash HUD: real cooldown in game-time seconds, its accepted total, legal readiness and carry.
signal dash_changed(remaining: float, total: float, available: bool, carrying: bool)
## At most one value-only confirmed contact per resolved ritual cast, if damage was accepted.
signal ritual_contact_landed(at: Vector3, away: Vector3, run_number: int)
## Actual new armament commit (amount 0) or accepted Health contact (actual amount > 0).
signal armament_cue(id: StringName, accepted: bool, at: Vector3, amount: int, run_number: int)

signal level_state_changed(state_name: String)
signal damage_number(world_position: Vector3, amount: int, colour: Color)
signal camera_shake(strength: float)
## 1.0 = normal lighting, lower dims the world. Used by the summon set-piece.
signal world_dim(factor: float)
signal hit_stop(milliseconds: float)
## A small hit-stop that is rate-limited (HitStop.request_minor): ordinary kills in a crowd.
signal hit_stop_minor(milliseconds: float)
