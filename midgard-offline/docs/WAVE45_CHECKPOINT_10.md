# W45-10a — Restore journal fixture compilation

W45-09 commit e05199a: run 46812259711 failed in the isolated Godot fixture,
not in the Python source integration. Three new conditional calls used
_check() as a bool but the original journal fixture helper returned void.
Return the checked bool while preserving check count, failure count and
PASS/FAIL markers. No existing assertion removed or weakened.

Native run 46812259619 was still running when this checkpoint was prepared.
This commit touches only the journal fixture and documentation, so the
in-flight native acceptance is not cancelled by a native workflow push.
No deploy or normal save changes.

## W45-10a verified

Journal run 46812663375 succeeded: six Python integration tests and 58/58
Godot fixture checks, including all Elowen two-map state and settlement
rules. This is not proof of live native combat.

## W45-10b — native guest resume

Add a dedicated svv_w45_elowen_guest snapshot containing real hero snapshot,
serial, stage and phase. Mira's existing snapshot remains unchanged. The
saved quest record is authoritative, never the snapshot's objective counts.
Reject stale serial, wrong map/class/phase, invalid HP, duplicate guest
or a full roster; restore native level/HP/identity without modifying party.
Recreate only uncompleted quest tokens. Preserve a suspended active serial
when leaving the scene. After either chapter turn-in, a matching snapshot
can restore the guest without restarting that chapter.

Extend isolated native acceptance: one actual enemy in the explicitly named
partial-spawn fixture, then a separate process uses native RunSave.resume,
restores Elowen and spawns only the two uncompleted native targets. Then
turn in Forest and test Cave on the same isolated profile. The partial
batch is QA-only; ordinary prototype still spawns all three. Direct maps
remain fixture-only and do not prove the native map unlock progression.
The existing W45-09 native run is retained by disabling cancellation of
in-progress native QA. Add workflow path triggers for Elowen modules.
New Godot/native tests pending. Normal encounter activation, map-grid
visibility verification and manual playtest still outstanding.
No merge/deployment/real profile writes.
