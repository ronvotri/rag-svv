# Wave 43 — Emp day reset and reward ledger compatibility

Local candidate audit, 01/12/2026. This is not a public release or a claim of
complete economy/gameplay balancing. Read `CODEX_HANDOFF_WAVE42.md` for the
starting implementation and remaining device/playtest requirements.

## Confirmed issue and change

Emp entry resets at midnight Vietnam time, but its paid-result gate previously
used UTC. Three host runs before midnight VN and three after midnight VN all
fell in one UTC bucket. The sixth valid entry could therefore be blocked by
the five-paid-result limit despite the UI still reporting one host attempt.

`Rewards.day_for("festival")` now uses VN (+07:00) for both admission-facing
reward checks and settlement. `Rewards.day_for("world_boss")` keeps UTC.
Reward amounts, shop prices, three host Emp attempts per VN day and five paid
results per activity day remain unchanged. Guests still use their own reward
limit; NPCs never multiply wallets.

Use `Rewards.new_token(-1, activity)` for new battles. The original
`new_token(unix_time)` overload keeps UTC for callers that have not specified
an activity. `utc_day()` remains available for explicitly UTC diagnostics.

## Existing saves and pending results

Only the addon ledger inside `settings.svv_coop_rewards_v1` advances from
schema 1 to schema 2. The Save profile format, encryption, names, namespace,
IndexedDB and backup behavior do not change.

- Existing token strings, dates, reward counts and receipts stay in place.
- The next successful transaction adds per-activity `latest_days`. A failed
  write rolls back the whole wallet/ledger change, including this migration.
- Old pending tokens contain only their original UTC date, not a start hour.
  They may settle once under that original date; no guessed VN date is assigned.
  An already-settled legacy token is rejected across activities and dates.
- The ledger keeps two dates per activity, at most four date buckets. Pruning
  Emp must not erase a previous-UTC-day World Boss claim while that token is
  still valid. Calendar rollback checks are independent for the two activities.

The first newly generated Emp token after a VN rollover uses that VN date.
Legacy result counts are not retroactively relabeled; the existing three-entry
host ledger remains the source of host attempt limits during the transition.

## Branch admission and economy findings

World Boss still requires one collected Bloody Branch per actual host/local
launch. Opening/selecting/canceling the picker does not debit it. Guests do not
pay another branch. Failed admission persistence rolls back the debit, and the
same immediate launch callback cannot debit twice. Dead Branch, Training,
Emp/raid collections and guest-side collections do not credit a ticket.

The audited native source has ordinary Bloody Branch chance 0.0003 (0.03%) and
elite chance 0.12 (12%), before its existing special/drop/fused multipliers.
Summoned enemies do not run those natural drops. These are source constants,
not measured live drop rates or a guarantee of one branch per run. No drop
rate, reward amount, fake card or equipment grant was changed in this audit.

The pickup identity guard is still in-memory. Exactly-once pickup credit after
every crash/resume is not established. A failed branch-pickup write currently
reports failure after the original summon effect; it has no persistent retry
queue. These remain distinct from the tested atomic reward/debit behavior.

## Evidence and limits

`python midgard-offline/tools/run-coop-rules-qa.py --godot <Godot 4.7.2>` runs
the standalone Godot probes, without original game assets or player profiles.
The extended probes cover the VN midnight boundary, six host-result plans
either side of it, independent UTC Boss payout, legacy pending/paid tokens,
cross-calendar replay rejection, malformed ledgers, failed migration writes,
branch capacity/invalid balances, pickup eligibility and failed debit rollback.

Local result: all five probe groups completed with `errors=0`; retained log:
`work/wave43/economy-rules-regression.log`. The transaction probes use Save
doubles. They complement rather than replace native encrypted-save/reload,
actual Bloody Branch drops, combat, browser IndexedDB and mixed-device QA.

Controller coverage inherited from Wave 42 includes boss selection/cancel,
branch gating and existing modal focus. The Emp shop has not yet received its
own physical controller/touch acceptance in this audit. The reward receipt
still uses translated material labels and the chest category “MVP hiếm”; these
should be reviewed in the active UI pass to keep native item names and avoid
implying that the material chest awards an MVP Card.
