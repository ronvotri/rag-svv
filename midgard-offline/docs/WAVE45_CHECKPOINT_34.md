# W45-34 — Retire freed guest safely

W45-32 native 46948464649: 364 PASS, all process exit codes 0;
Alden 3/3 and managed Nao PASS. W45-33 native 46949079016:
393 PASS, 21 process exit codes 0; Alden and Mino complete
native combat/cargo and disk resume. Both full runs failed due
to runtime errors only in Nao direct resume, after completion and
town invitation: 90 / 99 errors respectively, same root cause.
friend_nao_native.gd line 67 passed previously freed guest to
typed Node3D Guard.clear; Godot rejected before body. Journal
46949079067 PASS 423/423, no logic regression.

Guard APIs now accept Variant and validate instance/type before
access. Three adapter clear_guard methods check validity and null
invalid references. Stop processing after leaving the run; terminal
Nao/Alden no longer clear every frame. Explicit regression: freed,
null, non-spatial guard arguments; Nao actual town return and repeated
retirement. Existing all-required native markers retained.
Alden/Mino direct-map QA has passed but natural scheduler unlock
and native failure/drop paths still need acceptance. Do not claim full
CI until rerun. No production changes or deployment.
