# Wave 45 — W45-01 foundation

Base verified: release/ragnarok-web 52807bc; separate draft development branch.
Design copied from docs checkpoint 3b686d9, which locks 10 hearts.
Before integrating the gameplay, incorporate the reviewed Wave 44 PR #32
(identity + localization + support menu). Do not merge or publish either
branch just because isolated tests pass.

Implemented authored Godot helper friend_bonds.gd, not autoloaded or installed
into the production client yet. Scope:
- 10 hearts/100 points; 1 heart on rescue, 2 on verified recruitment.
- Explicit relationship field (platonic by default). No romance event code.
- Read-only legacy migration for already recruited known NPCs, minimum 2 hearts;
  rejects unsupported schema and leaves old settings untouched.
- Verified stage binding contract; per-map discovery counters.
- One encounter roll per monotonic adventure serial; return persisted outcome
  on resume; only finish once. Ordinary map eligibility required. Actual
  run serial persistence and save transaction adapter are not yet integrated.
- One rarity band roll, provisional 2/8/20%; pity by map and rarity capped
  15/25/35%; no pity on unqualified runs. First Mira rescue guaranteed on
  her verified map. Meeting and recruitment separate, story award dedupe.
- No encounter stage IDs invented. Bounded source metadata audit against
  exact pinned 0.2.13. A static stage candidate is not proven playable.

Existing in-progress legacy quests remain untouched. Runtime implementation
must grandfather them or offer a verified compatible migration before
disabling old recruitment. Preserve all old roster and save fields, package
identity, signature, launcher/updater, LAN and Bloody Branch rules.

Next: use stage audit to choose actual maps for each of 11 profiles, verify
native spawn/quest/party APIs, wire a single Mira encounter and a second
random map encounter with real rescue and guest bot. Integrate a visible
map hint only after its route exists. Test full-party behavior and resumed
runs. Native map event, per-quest objectives and UI are not implemented yet.

QA: dedicated workflow runs isolated authored GDScript fixtures with pinned
Godot, plus bounded source map inspection. At commit time no result yet.
No full game build, no playtest and no release.

## Source and fixture results, 02/12/2026

Run 46724539819 at 20fbb2b completed SUCCESS: 2 synthetic stage-parser
tests, 40/40 isolated authored Godot rules checks on 4.7.2, native static
stage audit using the exact hash-verified 0.2.13 input. Found 23 stage keys,
zero unresolved rows. This is not a playable encounter build.

The follow-up commits the initial distribution of all 11 NPCs among 8 of
the real stage keys in friend_encounter_catalog.gd; see design table.
It checks the actual native map-code binding before providing assignments.
Prontera is also TRAINING_STAGE: require explicit ordinary-adventure
eligibility even if the stage matches. Added focused fixture checks.
No live menu or spawn hook yet. Quest item/monster/pet IDs still pending
native drop/availability inspection. Proposed assignments and odds may be
tuned; no assumption that all stage unlock routes are verified.

Wave 44 remains separate: source audit identified 203 candidate combat
strings, including 153 source/UI references. Candidate QA 46721158791
compiled with zero script errors and passed isolated save fixtures and
LAN tests, but failed three native raid reward acceptance markers
(settlement, expected reward, replay) before controller UI or export.
Do not promote Wave 44 or weaken its gates. The NPC appearance hookup,
remaining translations, and reward regression must still be addressed.
