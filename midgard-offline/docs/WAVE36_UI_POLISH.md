# Wave 36 — UI polish from player screenshots

Base: release/ragnarok-web 111e824 (0.2.13 + Wi-Fi co-op). Separate branch
feature/ui-polish-wave36; do not merge/deploy until candidate QA passes.

- Friends: permanent header Back (Esc), keyboard cancel in input phase even
  when the chat field is focused, preserves existing paused state and B
  controller path. No browser Back navigation or destructive save change.
- Discord: use owner-provided https://discord.gg/z36Hb9775K, centered original
  icon and common button styling; open via existing explicit external-link
  bridge. The invite's server availability is not proven by source tests.
- Temporarily disable only custom friend sprites/nameplates and fallback
  interaction buttons in town. Native town NPCs, portraits, recruitment,
  saved roster and in-battle AI/healing stay. Explicit isolated old visual
  QA flags still exercise the existing sprite implementation.
- Responsive shared toolbar seeks an unoccupied rectangle using visible
  native controls, keeps the fullscreen lane, and avoids the native class
  dialog. In very tight layouts without a safe slot it hides rather than
  overlap; L3 and original sidebar remain available. Real touch acceptance
  remains required.
- Translate visible Friends List/rarity/Party/Merchant/Acolyte labels and
  exact observed native Shop/skin tooltip. Preserve rarity IDs, save keys,
  quest counts and user-provided portraits. This is a targeted localization
  pass, not a claim of full game translation.

Controller QA now exercises physical-key event synthesis, existing joypad
path, Back button, hidden town friends and native toolbar geometry. Build
through the established 0.2.13 direct-base Web candidate workflow, no legacy
pipeline or automatic production publish.
