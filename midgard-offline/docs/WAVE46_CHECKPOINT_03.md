# W46-03 — Native Party lifecycle candidate
- W46-02 CI #1 (47187196629): 71 W45 + 38 W46 checks passed.
- Native adapter uses explicit svv_bot_class at native spawn, excludes the player and W45 guest marker, maps super_novice to novice, and checks permanent recruitment.
- Uses its own durable Party serial/roster independent of W45 quest closure. Save/restore binds active record and regular NPC snapshot identities. Rejects malformed/mismatched records; never gives resume an extra award.
- Scoped to disposable profile_offline_test and --friend-party-bonds-qa. Uses existing Save.flush transaction, checks importer and dirty status. Production installer unchanged.
- W46 installer adds start, end and town/suspend hooks after verified W45 anchors. Native QA reuses pinned 0.2.13 recovery in an isolated folder and two processes; end_run receives a controlled victory boolean, not natural boss combat.
- Build workflow exclusion added to avoid full Windows packaging on W46 QA branch. No Web deploy or merge.
- Pending: native CI acceptance, abandon and quest coexistence tests, journal display, actual perks. No claim of released functionality.
