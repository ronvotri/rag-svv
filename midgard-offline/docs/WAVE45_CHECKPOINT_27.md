# W45-27 — Native alias acceptance and independent QA groups

W45-26 journal 46907559841 passed 278/278 (six new Nao alias checks);
foundation 46907559773 passed. Native 46907559885 compiled and
load-probed with zero script errors. Failed the first phase solely at
journal_0_missing_class_locked_novice: old acceptance checked the
canonical profile key in GameData.CLASSES instead of the native
alias. No Nao movement or escort result yet.

Correct the real journal assertion using Catalog.native_job. Explicitly
require Nao's native availability with super_novice present, novice
absent, and quest still inactive/unmet/disabled. Retain missing-class
checks for other jobs; direct menu action must not recruit Nao.
After successful native escort, test actual journal invite/remove:
canonical saved novice -> engine super_novice; keep friendship.

Move evaluated class/map spawn metadata into independent script
load probe so it is available before any gameplay phase. Native
runner retains all failure evidence, skips only dependent phases in
failed profile groups, and continues independent groups. Every group
gets its own disposable profile. Any failed group fails the full CI;
all original required acceptance markers remain mandatory.
No implementation of Alden yet; wait for actual ordinary Orc IDs.
No scheduler activation, production changes, merge, deploy.
