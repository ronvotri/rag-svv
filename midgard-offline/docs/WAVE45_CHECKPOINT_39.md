# W45-39 — Cole native timed bounty and safe restart

W45-38 f556d0a Journal 47023351913 completed SUCCESS 582/582
(55 Cole); native 47023351954 still running when inspected.
Do not certify managed Riku before the native result.

Cole adapter uses the verified native Mjolnir ordinary species
Argos / Iron Fist / Skel Worker and actual Gunslinger BotHero.
Near Cole choose a contract button; native point finder creates a
trail marker 12–28m away. Only at contact spawn the real marked
quarry, bind exact instance + run + attempt + guest, start 45
active simulation seconds. This avoids pre-contact accidental
death. Observer requires actual death, proximity, living heroes,
verified clock. Return to Cole to confirm, two distinct claims
recruit at 2 hearts. No normal item or roster grants. Expiration,
invalid clock, downed hunter or uncredited death retire the
attempt/run and retain previously confirmed claims. Pause freezes
clock. Native steering for guest at trail/quarry only.

Separate RunSave guest and exact bounty record. Do not restore
a live quarry instance or timer. Reload cancels all unconfirmed
contract stages after exact snapshot check, retains confirmed
claims, attempt counter, guest HP/level and same run; refreshes
snapshot. Profile and RunSave writes are separate (as existing
adapters); a refresh failure fails closed, not atomic two-file
commit. Save restart is not an extra time allowance for a live
hunt. Two-process native QA confirms first real death and claim,
saves second live hunt, restarts and verifies cancellation, then
chooses alternative quarry and recruits. Native expiry/downed
paths not yet directly exercised. Player placements and
autopilot QA only; no forced kill/guest movement or manual
playability certification. Native and journal CI pending.
No scheduler enablement for Cole, production save writes,
merge or public deployment.
