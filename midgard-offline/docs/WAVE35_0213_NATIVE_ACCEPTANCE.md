# Wave 35 / 0.2.13 candidate — runtime acceptance

Development branch: `feature/wave35-native-upstream-0213`, draft PR #25, based on Cloud Wave 35. Production remains `release/ragnarok-web`; these checks do not authorize an incomplete deployment.

## Verified locally, 2026-11-29

- Original 0.2.13 client, Godot 4.7.2, `--no-native` GDScript combat path. All test profiles were isolated using `--offline-test` and separate APPDATA/XDG directories.
- Native character selector: both paging arrows and both interior reorder arrows keep their original callbacks. Interior left actually moves the chosen character and saves the order. All four buttons share the outer navigation style and size; fixed icon width and identical padding in normal/hover/pressed/disabled/focus states prevent the disabled left arrow shrinking. Screenshot inspected after the sizing/style correction; runtime comparison confirms interior and outer sizes match.
- The existing Save/Discord cleanup now runs consistently on Web and native clients. A shared toolbar owns Friends, Save and offline activities; its single Save button opens the real manager. The publisher strip is disabled as a unit, including its animated heart; Discord keeps its original callback. Toolbar controls share layout and reserve a 64px lane for HTML fullscreen. The fullscreen icon uses inline SVG to avoid missing-font squares.
- Controller UI runtime checks use real `InputEventJoypadButton` events through the original gamepad, plus a relay for embedded Windows/PopupMenus. D-pad changes the native character selection and Options slider; A opens Friends/Save/MVP and activates an embedded dialog button; B cancels each and restores pause state. L3 opens a paused quick menu from town, with real Save and native destination routes; closing restores the prior pause state. Focus stays in the active modal; a boss dropdown selection does not start combat. Toolbar bounds and pairwise overlap were checked at 1280x900, 1280x720, 640x360 and 390x844. These are automated desktop viewport checks, not a physical-controller/phone acceptance claim.
- Training: entered through the original card, original map, movement, native dummy damage and damage meter, return to the same class in Prontera, repeat entry. Selected Archer/Acolyte BotHero companions join the actual run.
- Festival: original saved-build selector, Comodo arena and Emperium, full native 60-second timer, completed combat and original result/home UI. Archer and Acolyte bots independently dealt real damage in native per-hero meters. The adapter preserves the selected roster and applies only an existing saved build matching each bot's class; otherwise its native starting build remains. No companion build is invented in the player's save.
- Festival records distinguish solo from each AI class roster. Completed native score is authoritative, repeat settlement is idempotent, the player's saved build is preserved, and records/build survive profile reload. Wallet, inventory, cards and class progression remain unchanged by the activity.
- MVP: original shared destination card opens six-boss picker, native map/boss, player plus three native bots, genuine combat damage and HP HUD, pause/unpause. Leaving an active hunt requires the in-game confirmation and returns to Prontera without crediting MVP victory rewards.
- Python regression suite: 162 passed. Node suite: 65 passed, including service-worker streaming/cache/update fallback and IndexedDB save-import rollback.

## Scope and remaining acceptance

The original adventure and tower paths already create selected companions through `start_run`/`HeroInput.BotHero`; Festival no longer strips that roster. Training/Festival/MVP were exercised above. This is not a claim that every tower floor, boss, rare companion, Android device or cooperative mechanic has been accepted.

Full candidate Web export/import and browser offline restart/save transfer still require the candidate workflow and browser acceptance. Worker VM tests do not establish real browser offline behavior. Full localization and optional LLM dialogue remain incomplete. The candidate workflow exports a review artifact and does not deploy production.

Reproducible probes: `review/class-navigation-qa.gd`, `review/native-activity-gameplay-qa.gd`, and `original-addons/offline_mvp_menu_qa.gd`, and `review/controller-ui-qa.gd`. The export/preflight tools reject script errors or nonzero acceptance failures. No official assets or recovered source are committed.
