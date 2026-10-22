# Focused Hit — verification

Visual approval pending. Production integration, commits and pushes are not performed.

| Gate | Result | Evidence |
|---|---|---|
| Focused runtime transitions and contact | PASS — 110 checks, 0 failures | [log](focused.log), [measurements](contact_measurements.json) |
| Raw / blended impulse experiment | PASS — 50/80/100 ms preserve the early revised impulse | [120 Hz samples](blend_diagnostic.json) |
| Saved source skin deformation | PASS — 37 keyed frames at 60 Hz | [audit](source_audit.json), [log](source_audit.log) |
| Geometry, weights, Ash and rest skeleton | PASS — identical to B2 | [audit](source_audit.json) |
| Full regression and main-scene smoke | PASS — 49 suites, 1,778 checks, 0 failures; 4,000 main-scene frames, 0 errors/warnings | [log](full_regression.log), [summary](regression_summary.json) |
| Native motion + decode | PASS — 42 clean recordings / 126 fully decoded videos | [manifest](capture_manifest.json), [media validation](media_validation.json) |
| Earlier-file preservation | PASS — 884 starting files; only test runner differs | [audit](preservation_audit.json), [starting hashes](safety_baseline.json) |
| Review-page source | Offline syntax / target checks; browser UI verification unavailable | [audit](review_validation.json) |

The source audit checks all actual deformed mesh vertices for floor clearance and nonfinite positions, local edge stretch, blended skin singular values and leg-chain attachment. It also hashes rest geometry, skin weights and Ash colours and compares rest bone matrices/parents against the preserved B2 source.

Runtime contacts are sampled at 120 Hz through reaction and recovery. Lower-leg/paw skin vertices below 0.13 m in the rest mesh are skinned on the CPU at 30 Hz against the flat floor. Support drift applies only while a contact stays locked; it excludes intentional swing/placement. These tests are stronger than a foot-bone-height test but do not certify every mesh intersection, arbitrary terrain or subjective animation quality.

Clean normal-speed footage has no HIT state label or event flash. Marked copies use a small bottom-of-frame pulse at the trigger; half-speed copies use the same captured motion. Phase reels deliberately cut between independent cases. Before retains the old clip/controller; After uses the separate focused layer and support planner.

The phase search is a preview implementation, with 96 candidate poses per recovery. No crowd/production performance claim is made for it. Attack-to-Hit combinations, rapid repeated interrupts, slopes, obstacle collision and all arbitrary state changes remain outside this focused pass.

Open the [technical report](../../../../docs/reports/D13-B2-FOCUSED-HIT-POLISH.md) and judge the normal-speed material before approval. The actual arena camera and lighting are preserved; studio lighting is only for close inspection. The browser tool rejects `file://` pages, so review controls have offline checks only.
