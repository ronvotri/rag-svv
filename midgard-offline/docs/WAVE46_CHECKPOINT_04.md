# W46-04 — Friendship journal
W46-03 Native QA #1 (47188336731) passed 16 assertions across two processes; controlled victory, not natural combat.
- Read-only points and milestone display for recognized and recruited NPCs with valid bond records.
- Show current points/100, remaining points to next heart and milestone, and max cap.
- 4/6/8/10 heart benefit descriptions explicitly labeled planned/not available. No combat bonus, story award, romance or real-save activation added.
- Preserve old journal actions, portrait visibility, unknown legacy friends and quest progression.
- Include PartyBonds dependency in W45 journal installer and fixture runner on this branch.
- Extended isolated fixtures for progress, thresholds, narrow row and malformed data. Native Party QA now opens actual Friends journal after victory/reload and asserts visible text and read-only behavior.
- Separate journal CI + native CI; results pending at commit. No release/deploy.
