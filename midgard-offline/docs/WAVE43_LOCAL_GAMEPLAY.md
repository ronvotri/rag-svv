# Wave 43 — local gameplay checkpoint

01/12/2026. Branch: `work/wave42-local-gameplay`, based on
`handoff/codex-wave42-gameplay` (`2ef8364`, gameplay baseline `4050cac`).
This is an unfinished local preview, not a public release. Do not merge or
deploy `release/ragnarok-web` until the owner approves an actual playable build.

## What changed

- Native Emp keeps its 60-second damage race. Its HUD now shows the objective,
  target count, earned points and remaining daily entries. Successive native
  Emperiums move between walkable positions around the original objective;
  the next position is marked before it appears. Respawn is guarded against
  counting the same dead target on successive frames. NPCs pursue the current
  objective instead of wandering during respawn. Native damage and reward
  calculation remain the source of score. Repeated fireworks are reduced.
- Dedicated raids no longer inherit the starting Training field's gentle
  modifier. The addon HP multiplier changes from 12 to 9.6 to offset the native
  0.8 gentle-HP factor: this restores native attack pressure without increasing
  effective boss health. Native attack phases and escort phases both use
  70%/35%. All six bosses retain their actual native ability sets; authored
  Vietnamese warnings are checked against the actual ability IDs. The phase
  strip moves above the skill controls, away from native boss HP/announcements.
- Emp rewards and entries both reset at midnight VN; the World Boss reward
  calendar remains UTC. Backward-compatible addon receipt migration is in
  `WAVE43_ECONOMY_AUDIT.md`. No Save encryption/profile/namespace changes.
- Native-only six-digit LAN discovery automatically exchanges WebRTC offers
  and answers. Web retains manual two-way offline pairing. The original
  gameplay transport remains WebRTC/NetSync, with no Internet directory,
  STUN/TURN, login or router configuration added.
- Native snapshot-directory and freed-lambda errors are fixed with scoped
  repeatable patches. See `NATIVE_STABILITY_WAVE43.md`.

## Evidence at the initial checkpoint

All combat below ran the original Godot 4.7.2 client with rendering and
`Engine.time_scale = 1`, using isolated QA saves. Autopilot is explicitly used
for comparable combat observations; this is not a human difficulty assessment.

| Case | Baseline | Revised observation |
| --- | --- | --- |
| Emp, Swordsman + 3 companions | 60s fight, 10 targets, 100 points | 60s fight, 9 targets, 90 points, 10 distinct target spawns; no script errors |
| Baphomet, same native template party | 69.448s, 7,172,193.6 initial HP, party HP lost 1,248.6 | 69.620s, same initial HP, party HP lost 3,193.7; three phases, seven mandatory escorts defeated |
| Second Baphomet revised run | — | 69.215s, victory, missing-branch admission rejected, one branch debited at launch |
| Osiris, Swordsman party | — | 69.842s, victory, missing-branch gate passed, no script errors |
| Eddga, Swordsman party | — | 79.746s, victory, player minimum HP 119.8; native rock/forest mechanics active |
| Mistress, Swordsman party | — | 78.374s, victory, no script errors |

The first Maya observation ended before a combat report was written (exit 0).
It was **not** counted as a pass or proof of a crash. The batch correctly stopped.
The resumed rendered run subsequently completed Maya in **78.212s** and Dark
Lord in **71.206s**, both victories with zero script errors and the missing-branch
gate verified. Thus all six bosses now have one completed Swordsman-party
observation. A repeated Emp completed in 64.776s including countdown.

**The owner asked to stop extended testing and close this preview checkpoint.**
The remaining second-class/idle/hardware/Web matrix was stopped rather than
silently counted as passed. Existing evidence remains available for later work.

The six-digit adventure probe passed with two actual native processes:
discovery, automatic SDP/answer exchange, native hello/roster, four hero slots,
distinct classes, real movement and host-authoritative positions. Discovery
was explicitly loopback on one PC. This does not establish real Wi-Fi broadcast,
Android permissions, or mixed-device interoperability. Standalone signaling
also tested 90KB frames, partial I/O, bad codes and single-use admission tickets.

200 Python checks and 69 Node checks passed. These are tooling/regression
evidence; they do not replace the combat observations above. Native stability
fixtures reproduced two freed-lambda errors and one missing-directory error
before the patch and zero afterwards. UID-cache proof removed 259 warnings;
warm scene-load measurements are documented separately and are not phone FPS.

## Repeat locally

Private projects/resources and player profiles must stay under ignored `work/`.
Use the current pinned 0.2.13 PCK, Godot 4.7.2, GDRE 2.7.4 and checksum-pinned
fonts. `prepare-local-gameplay.py --help` prepares a retained project without
exporting or deploying. Recovery has a PCK provenance stamp; existing recovered
directories without one are not silently trusted. `--cache-project` can reuse
an editor UID map only after matching the client and native import identities.

`launch-local-gameplay.py` always creates a fresh APPDATA/XDG QA profile and
records a session path. `--template-build` creates the native Training-derived
starter catalog. `--observe` adds local-only viewport captures and wall-clock
frame-time logging. `--playtest festival` or `--playtest world_boss --boss <id>`
runs native combat. `run-local-playtests.py` runs the matrix sequentially.

World Boss playtest scenes **explicitly seed one branch in a disposable QA
profile**, after proving admission is rejected with zero branches. They never
grant branches to a real save or install a grant into the normal game. They are
combat tests, not proof of natural drop rates. Remove QA scenes/scripts and the
observer autoload before exporting a player preview.

Raw evidence is local under `work/wave43/sessions/`, `batches/`, and
`lan-native-qa/`. Keep compact summaries in Git; do not commit recovered source,
PCKs, original assets, binaries, profiles or signaling payloads.

## Local player preview at close of this round

`work/wave43/CHOI_PC_WAVE43.cmd` opens the retained native project
`work/wave43/dev-gameplay` with the local Godot binary. This is a local native
preview, **not** a standalone exported Windows EXE or an Android release.
The auto-play scenes, Training-catalog generator and performance observer were
removed from that player project. The launch script uses a persistent isolated
`work/wave43/play-preview-user` folder; it does not touch the player's installed
save. No branch is seeded or granted at normal startup. World Boss still needs
a Bloody Branch obtained in Adventure. Public Web remains unchanged.

`work/wave43/PC_PREVIEW_HANDOFF.json` records the source checkpoint. The extra
fresh preparation directory `preview-b11c0f3` was interrupted when the owner
asked to close the test round; it is incomplete and must not be used as a build.

## Deferred checks, not claims of completion

The owner considers the observed preview sufficient to stop this test round.
Before a later broad platform-completion claim: second-class and idle/failure
cases; manual Emp/Boss play; controller and
touch modal checks including the Emp shop/keypad; complete native Save/reward
regression; local Web gameplay/cache checks; produce the concrete PC preview.
Real phone, physical controller and two-device Wi-Fi measurements remain
separate hardware acceptance. Natural Bloody Branch rates and cross-crash
pickup identity are not proven. Do not claim the whole game is complete.


## Native updater follow-up — 01/12/2026

At owner request, signed PC/Android update source was added at edc8994. A standalone
PC preview now exists at work/client-updates/PC-Preview/VotriValley.exe, using the
same isolated play-preview-user save folder. It was actually opened through its
launcher; Prontera and Options/Game/update dialog were observed. See
PLANNED_CLIENT_UPDATES.md and CLIENT_UPDATE_QA_WAVE43.json for reproduction,
signing boundaries and remaining Android/real-save upgrade acceptance. The older
CHOI_PC_WAVE43.cmd above still opens the retained project. No public update feed
or Web deployment was activated, and gameplay matrix was not repeated.
