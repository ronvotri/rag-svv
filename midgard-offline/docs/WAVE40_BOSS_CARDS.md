# Wave 40 — Chọn World Boss bằng hình

Base: 5ac9f859 (Publish #26 SUCCESS). Preserve Wave 39 quick offline entry,
the native boss roster, timers, rewards, saved builds and Wi-Fi invitation
protocol. No public deploy until actual candidate passes.

- Shared card picker uses existing RoAssets.sprite / RoVisual.setup to render
  a real still frame for each supported native boss. Exact identifiers and
  native declared sprite field only. No external images, generated assets,
  substitute boss art or spawn of a combat enemy.
- Six selectable cards, aspect-preserving cropped previews, selected gold
  state, responsive one/two/three columns; unsupported boss disabled,
  missing art explicitly labelled. No battle starts until confirm.
- Native solo boss dialog and local Co-op use the same picker. Local Co-op
  first chooses activity; World Boss opens the card screen; solo hides
  unnecessary saved-build selection and reuses current class quick build.
  Wi-Fi keeps saved-build contract and explains missing build, without
  blocking adventure. Back returns to activity choices, and controller
  focuses cards.
- Graphical controller acceptance requires real textures for all six boss
  IDs, selects Osiris without launching, checks back and confirm.
  Headless quick-party combat QA still checks native fight entry.
- Candidate branch opt-in is isolated; legacy push build ignored.
  Production publish, cache, save schema, rewards and networking untouched.
- Prior screenshot Shop/Discord/party feedback: Wave 38 already changed
  Discord styling and staged Co-op. Full Shop prose and actual visual review
  remain pending; this patch specifically delivers the boss-card workflow.
  No claim of actual rendered screenshots or mobile validation until CI.
