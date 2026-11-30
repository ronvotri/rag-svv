# Wave 42 — integrate entry progression without losing Wave 40 visual fixes

Production base bbf5427e86af0f52839dcf32bdc4671605cd6de8. Separate staged progression branch 0de0d0c45da4586da43cb2260b8d9d6b559456ef
contained admission ledger, build-time native templates, preliminary 3x raid HP,
Emp points/exchange and chest rewards. Combine both on a new branch; do not
change the existing parallel branch or release. Preserve actual boss cards,
Shop/Party translation and Web Save workflow.

Owner feedback: fight over in ~10 seconds, Emp unclear, no branch admission.
- Host/solo pays one collected Bloody Branch per entered World Boss; selection
  and cancel free. Emp 3/day Vietnam time. Display balances and denial in both
  boss menus, keep boss art browsable, do not disable browsing itself.
- Emp result explains actual destroyed targets, damage, points and entries
  remaining; previous provisional reward tiers retained. Native 60s timer.
- Retain staged 3x HP adjustment, not a calibrated final difficulty. Add real
  15s normal-speed opening QA; fail if player or raid ends early, require real
  HP decrease, log the bounded opening telemetry. No forced damage/survival.
- Native Bloody Branch collection is still UNBOUND. Prior audit #44 found
  main.gd _drop_specials, _drop_item, use_branch; further exact callsite/table
  metadata required to decide native storage vs separate ledger and verify
  pickup. Do not enable candidate publishing or release until real pickup
  tested, not a seeded test balance. A crash after debit is not auto-refunded.
- Candidate workflow deliberately excludes Wave 42 until pickup is wired.
  Run metadata preflight and existing ledger/reward fixtures only. Actual
  graphical/native/browser acceptance still outstanding. No live Save edits,
  production publisher changes or automatic publish.
