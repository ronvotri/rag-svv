# Wave 41 — limited activity admission (STAGED, NOT RELEASE READY)

Base Wave 40: 326befb61c6f7a65ff81cb97cdf2340a6459827f. Candidate and localization QA both completed success.
Owner requests meaningful admission costs instead of unlimited attempts.
Replace the unreleased permanent MVP unlock with 1 collected Bloody Branch
per World Boss entry. Emp: 3 host-led attempts per Vietnam calendar day.
Host pays admission in Wi-Fi; no guest protocol change yet. NPCs remain free.

New separate additive settings ledger and atomic debit after loading callback,
before native activity launch. No charge for cancelling while selecting a boss,
waiting for peers or a map load that never reaches the launch callback.
A crash after the actual debit/launch boundary is not automatically refundable.
The day resets at 00:00 Vietnam time; clock rollback fails closed. Reward
settlement and current profile namespace unchanged.

IMPORTANT BLOCKER: the native 0.2.13 Bloody Branch collection contract is
not yet verified. The credit helper is intentionally unbound. Do not ship this
branch, and do not treat a seeded QA balance as proof of actual pickup.
An opt-in metadata-only audit runs on the pinned private recovered client to
identify candidate function names, identifiers and locations. After inspecting
that report, wire exactly one real collection callback, verify original
summon/pickup behavior, save/reload, no duplicate credit and no reward from
training/raid/guest/drop-only events. If native item is already storable,
prefer the native inventory instead of a shadow balance. Candidate workflow
is intentionally not added to this branch until the pickup hook is verified.
Native entry costs are provisional and need real Web/phone playtesting.


## Reward expansion

Added score-based Emp points, a native material exchange UI in the
teleporter, stronger repeat World Boss material rewards, deterministic
auto-open material chest tiers, and pre-admission host payout-cap check.
All amounts and exchange prices are provisional. The reward plan,
exchange, replay and rollback fixture runs in the metadata preflight;
full native and browser candidate acceptance still blocked by pickup
integration. Rare native cards/equipment need separate inventory audit;
no new card or equipment IDs guessed.
