# W45-13 — Native timeout isolation and early load gate

W45-12 journal run 46830009492 succeeded. Native run 46830009598
failed in the first native_suspend process: subprocess.TimeoutExpired
after 300 seconds, editor import_script_errors=0, no recorded runtime
markers because subprocess.run raised before the capture handling.
Do not interpret the zero marker count as zero script errors or a
failed combat rule. Root cause not yet known.

Keep existing native test gates intact. Add a separate no-preload
Godot loader scene checking eight actual scripts (including native
World, RunSave, actual map card and the authored runtime/QA). It reports
each resource and exits before combat on a failure. Preserve partial
stdout/stderr on process timeout, report safe original script
locations and bounded authored compiler diagnostics, record the
failed phase, and add a native QA watchdog. Remove the unnecessary
preload of Runtime from the legacy QA harness: only its constant was
used there. The loader still explicitly validates that script.
Runtime dynamic load now guards can_instantiate before script.new.
Do not add Eira or activate ordinary saves while this regression is
open. Next inspect actual loader/timeout output, fix the specific
failure and rerun old and new acceptance gates. No merge/deploy.
