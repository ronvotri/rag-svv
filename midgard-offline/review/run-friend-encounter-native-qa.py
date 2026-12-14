"""Recover pinned 0.2.13 into a disposable project and run native friend QA.
No export, release, raw-source log upload or real save/profile access.
"""
from pathlib import Path
import argparse
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


ULTIMATE_JOBS = ["acolyte","swordsman","mage","archer","thief","merchant","novice","gunslinger","taekwon","ninja","doram"]
ULTIMATE_FLAGS = ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-ultimate10-qa']
PHASES = tuple(('ult'+job+'_start', ULTIMATE_FLAGS+['--ultimate-job='+job]) for job in ULTIMATE_JOBS) + (
    ('ultacolyte_resume', ULTIMATE_FLAGS+['--ultimate-job=acolyte','--party-bond-resume-qa']),
    ('candidate_start', ['--wave46-playtest']),
    ('candidateguest_start', ['--wave46-playtest','--wave46-guest-smoke']),
    ('ultheal_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-ultimate10-qa', '--ultimate-heal-qa']),
    ('ultward_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-ultimate10-qa', '--ultimate-ward-qa']),
    ('ultcontrol_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-ultimate10-qa', '--ultimate-control-qa']),
    ('friend8_suspend', ['--friend-party-bonds-qa', '--friend-story8-qa']),
    ('friend8_resume', ['--friend-party-bonds-qa', '--friend-story8-qa', '--party-bond-resume-qa']),
    ('guard8_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-bond8-qa', '--friend-defense6-qa']),
    ('control6_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-control6-qa']),
    ('recovery6_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-recovery6-qa']),
    ('petguard6_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-petguard6-qa']),
    ('defense6_start', ['--friend-party-bonds-qa', '--friend-support6-qa', '--friend-defense6-qa']),
    ('support6_start', ['--friend-party-bonds-qa', '--friend-support6-qa']),
    ('friendstory_suspend', ['--friend-party-bonds-qa', '--friend-story-qa']),
    ('friendstory_resume', ['--friend-party-bonds-qa', '--friend-story-qa', '--party-bond-resume-qa']),
    ('partybond_suspend', ['--friend-party-bonds-qa']),
    ('partybond_resume', ['--friend-party-bonds-qa', '--party-bond-resume-qa']),
    ('native_suspend', []),
    ('native_restart_resume', ['--friend-resume-qa']),
    ('native_recruited_journal', ['--friend-journal-final-qa']),
    ('elowen_forest_suspend', ['--elowen-native-qa', '--elowen-direct-map-fixture', '--elowen-partial-spawn-fixture']),
    ('elowen_forest_resume', ['--elowen-native-qa', '--elowen-direct-map-fixture', '--elowen-resume-qa']),
    ('elowen_cave', ['--elowen-native-qa', '--elowen-direct-map-fixture', '--elowen-cave-qa']),
    ('schedule_start', ['--friend-schedule-qa']),
    ('schedule_resume', ['--friend-schedule-qa', '--friend-schedule-resume-qa']),
    ('eira_suspend', ['--eira-native-qa', '--eira-direct-map-fixture', '--eira-partial-spawn-fixture']),
    ('eira_resume', ['--eira-native-qa', '--eira-direct-map-fixture', '--eira-resume-qa']),
    ('lumi_pet', ['--lumi-pet-native-qa']),
    ('lumiquest_suspend', ['--lumi-pet-native-qa', '--lumi-quest-native-qa', '--lumi-direct-map-fixture', '--lumi-partial-spawn-fixture']),
    ('lumiquest_resume', ['--lumi-pet-native-qa', '--lumi-quest-native-qa', '--lumi-direct-map-fixture', '--lumi-quest-resume-qa']),
    ('nao_suspend', ['--nao-native-qa']),
    ('nao_resume', ['--nao-native-qa', '--nao-resume-qa']),
    ('naomanaged_suspend', ['--nao-native-qa', '--friend-schedule-qa', '--nao-managed-fixture']),
    ('naomanaged_resume', ['--nao-native-qa', '--friend-schedule-qa', '--nao-managed-fixture', '--nao-resume-qa']),
    ('alden_suspend', ['--alden-native-qa', '--alden-direct-map-fixture', '--alden-partial-spawn-fixture']),
    ('alden_resume', ['--alden-native-qa', '--alden-direct-map-fixture', '--alden-resume-qa']),
    ('mino_suspend', ['--mino-native-qa', '--mino-direct-map-fixture']),
    ('mino_resume', ['--mino-native-qa', '--mino-direct-map-fixture', '--mino-resume-qa']),
    ('orclocked_gate', ['--friend-schedule-qa', '--orc-locked-schedule-qa']),
    ('riku_suspend', ['--riku-native-qa', '--riku-direct-map-fixture']),
    ('riku_resume', ['--riku-native-qa', '--riku-direct-map-fixture', '--riku-resume-qa']),
    ('rikumanaged_suspend', ['--riku-native-qa', '--friend-schedule-qa', '--riku-managed-fixture']),
    ('rikumanaged_resume', ['--riku-native-qa', '--friend-schedule-qa', '--riku-managed-fixture', '--riku-resume-qa']),
    ('cole_suspend', ['--cole-native-qa', '--cole-direct-map-fixture']),
    ('cole_resume', ['--cole-native-qa', '--cole-direct-map-fixture', '--cole-resume-qa']),
    ('colemanaged_suspend', ['--cole-native-qa', '--friend-schedule-qa', '--cole-managed-fixture']),
    ('colemanaged_resume', ['--cole-native-qa', '--friend-schedule-qa', '--cole-managed-fixture', '--cole-resume-qa']),
    ('haneul_suspend', ['--haneul-native-qa', '--haneul-direct-map-fixture']),
    ('haneul_resume', ['--haneul-native-qa', '--haneul-direct-map-fixture', '--haneul-resume-qa']),
    ('haneulmanaged_suspend', ['--haneul-native-qa', '--friend-schedule-qa', '--haneul-managed-fixture']),
    ('haneulmanaged_resume', ['--haneul-native-qa', '--friend-schedule-qa', '--haneul-managed-fixture', '--haneul-resume-qa']),
    ('kira_suspend', ['--kira-native-qa', '--kira-direct-map-fixture']),
    ('kira_resume', ['--kira-native-qa', '--kira-direct-map-fixture', '--kira-resume-qa']),
    ('kiramanaged_suspend', ['--kira-native-qa', '--friend-schedule-qa', '--kira-managed-fixture']),
    ('kiramanaged_resume', ['--kira-native-qa', '--friend-schedule-qa', '--kira-managed-fixture', '--kira-resume-qa']),
)

# Select related profiles together while keeping their saves isolated.
QA_GROUPS = {
    'ultimate10': tuple('ult'+job for job in ULTIMATE_JOBS)+('ultheal','ultward','ultcontrol'),
    'candidate': ('candidate','candidateguest'),
    'friend8': ('friend8',),
    'guard8': ('guard8',),
    'control6': ('control6',),
    'recovery6': ('recovery6',),
    'petguard6': ('petguard6',),
    'defense6': ('defense6',),
    'support6': ('support6',),
    'friendstory': ('friendstory',),
    'partybond': ('partybond',),
    'mira': ('native',),
    'elowen': ('elowen',),
    'scheduler': ('schedule',),
    'eira': ('eira',),
    'lumi': ('lumi', 'lumiquest'),
    'nao': ('nao', 'naomanaged'),
    'alden': ('alden',),
    'mino': ('mino',),
    'orc-gate': ('orclocked',),
    'riku': ('riku', 'rikumanaged'),
    'cole': ('cole', 'colemanaged'),
    'haneul': ('haneul','haneulmanaged'),
    'kira': ('kira', 'kiramanaged'),
}

# These assertions are emitted by the selected group on the native client.
REQUIRED_MARKERS = {
    'candidate': ('w46_candidate_party_started','w46_candidate_scheduler_started','w46_candidate_both_perks','w46_candidate_heal_and_save','w46_candidate_scheduler_preserved','w46_candidate_both_snapshots','w46_candidate_both_closed','w46_candidate_journal','w46_guest_mira_selected','w46_guest_ward_durable','w46_guest_rescue_after_party_write','w46_guest_not_permanent_party','w46_guest_preserve_party_ledger','w46_guest_separate_snapshot','w46_guest_disk','w47_recruited_identity_acolyte','w47_recruited_identity_swordsman','w47_recruited_identity_archer','w47_recruited_party_identity','w47_square_portrait_1280','w47_readable_back_1280','w47_square_portrait_844','w47_readable_back_844','w47_square_portrait_390','w47_readable_back_390','w47_web_heart_icons','w47_no_donation_in_town','w48_giftcode_native_menu','w48_giftcode_reward_persisted','w48_giftcode_duplicate_rejected','w48_giftcode_bad_code_rejected','w48_giftcode_keypad','w48_giftcode_dialog_open','w48_giftcode_class_visible','w48_giftcode_class_open','w48_cloud_heading_removed','w48_spanish_ui_copy','w48_artist_button_hidden','w48_native_town_shop_hidden','w48_native_town_shop_stays_hidden','w49_live_heart_icons','w49_failure_notice_visible','w49_failure_notice_before_10s','w49_failure_notice_hidden_no_save_change','w49_mira_failed_run_closed','w49_mira_retry_worst_roll_preserves_progress','w49_mira_retry_real_map','w49_objective_beacon_visible','w49_objective_distance_hint','w49_objective_removed_no_stale_hint','w49_objective_hidden_on_failure','w47_interaction_distant_pad_rejected','w47_interaction_lower_visible','w47_interaction_pad_rescue','w47_interaction_keyboard_join'),
    'ultimate10': tuple('w46_ultimate_job_'+job for job in ULTIMATE_JOBS)+('w46_ultimate_native_heal', 'w46_ultimate_native_ward', 'w46_ultimate_native_control', 'w46_ultimate_native_disk', 'w46_ultimate_native_shared', 'w46_ultimate_resume_spent', 'w46_ultimate_resume_no_repeat'),
    'friend8': ('w46_story8_native_start', 'w46_story8_native_snapshot', 'w46_story8_native_suspend', 'w46_story8_native_resume', 'w46_story8_native_first_clear', 'w46_story8_native_second_start', 'w46_story8_native_keepsake', 'w46_story8_native_replay', 'w46_story8_native_journal'),
    'guard8': ('w46_guard8_native_runtime', 'w46_guard8_native_three', 'w46_guard8_native_downed', 'w46_guard8_native_active_no_stack', 'w46_guard8_native_hp_debit', 'w46_guard8_native_read_only'),
    'control6': ('w46_control_native_runtime', 'w46_control_native_gunslinger', 'w46_control_native_taekwon', 'w46_control_native_ninja', 'w46_control_native_disk'),
    'recovery6': ('w46_recovery_native_runtime', 'w46_recovery_native_mira', 'w46_recovery_native_supply_wait', 'w46_recovery_native_supply_heal', 'w46_recovery_native_no_direct_revive', 'w46_recovery_native_nao', 'w46_recovery_native_no_repeat', 'w46_recovery_native_disk'),
    'petguard6': ('w46_petguard_native_runtime', 'w46_petguard_native_follower', 'w46_petguard_native_deselect', 'w46_petguard_native_inventory'),
    'defense6': ('w46_defense_native_runtime', 'w46_defense_native_riku', 'w46_defense_native_alden', 'w46_defense_native_eira', 'w46_defense_native_no_stack', 'w46_defense_native_disk'),
    'support6': ('w46_support_native_runtime', 'w46_support_native_mira', 'w46_support_native_cooldown', 'w46_support_native_unattributed_hit', 'w46_support_native_mark', 'w46_support_native_next_hit', 'w46_support_native_no_repeat', 'w46_support_native_disk'),
    'friendstory': ('w46_story_native_runtime_start', 'w46_story_native_ui', 'w46_story_native_mira_identity', 'w46_story_native_correct_map_prompt', 'w46_story_native_real_dialogue', 'w46_story_native_cancel_no_award', 'w46_story_native_choice_before_award', 'w46_story_native_button_award', 'w46_story_native_suspend', 'w46_story_native_resume', 'w46_story_native_runtime_resume', 'w46_story_native_restart_no_replay', 'w46_story_native_victory_separate'),
    'partybond': ('w46_native_start', 'w46_native_party_identity', 'w46_no_early_award', 'w46_suspend_native', 'w46_snapshot_binds_serial', 'w46_regular_party_snapshot', 'w46_native_resume', 'w46_native_existing', 'w46_resume_same_roster', 'w46_no_early_award_resume', 'w46_native_victory_points', 'w46_native_closed_serial', 'w46_replay_and_disk_points', 'w46_keeps_saved_roster', 'w46_native_journal_opens', 'w46_native_journal_saved_points', 'w46_native_journal_honest_perks', 'w46_native_journal_read_only'),
    'mira': (
        'native_kills_rescue_one_heart',
        'w47_interaction_pad_pickup',
        'actual_midrun_guest_joins',
        'guest_native_ai_same_female_identity',
        'guest_native_ai_moves',
        'qa_bond_state_survives_native_save_reload',
        'legacy_friend_and_party_survive_reload',
        'guest_support_heals_actual_player_hp',
        'actual_native_deaths_drop_three_quest_bags',
        'w49_real_bags_beacon_and_hint',
        'w49_real_bag_pickup_removes_beacon',
        'partial_supply_progress_survives_encrypted_reload',
        'native_suspend_writes_run',
        'snapshot_guest_separate_from_party',
        'restart_partial_quest_from_disk',
        'native_run_resume_after_process_restart',
        'restore_native_guest_after_restart',
        'restored_guest_level_and_hp',
        'restore_only_uncollected_bags_no_repeat_kills',
        'turn_in_unlocks_two_hearts_consumes_bags',
        'atomic_recruitment_survives_native_save_reload',
        'recruitment_does_not_autoequip_saved_party',
        'journal_0_native_entry_opens_journal',
        'journal_0_actual_ten_heart_detail',
        'journal_1_actual_partial_quest_from_disk',
        'journal_1_guest_not_menu_recruitable',
        'journal_2_recruited_mira_invitable',
        'journal_2_controller_focus_trapped_in_journal',
        'journal_2_controller_all_rows_back_and_invite',
        'journal_2_controller_dpad_stays_inside',
        'elowen_native_spawn_contract_payon',
        'elowen_native_spawn_contract_pay_cave',
        'journal_2_modal_close_restores_pause',
        'journal_real_invite_updates_native_party',
        'journal_remove_keeps_friendship',
        'native_prep_correct_stage_prontera',
        'native_prep_counts_prontera',
        'native_prep_correct_stage_payon',
        'native_prep_counts_payon',
        'native_training_teleporter_no_friend_caption',
        'native_prep_read_only_relationship',
        'elowen_payon_native_monster_candidates',
        'elowen_native_female_composed_asset',
        'elowen_exact_native_quest_targets',
        'native_actual_world_selector',
        'native_selector_visible_prontera_counter',
        'native_selector_payon_card_counter',
        'journal_0_nao_native_alias_available_event_locked',
        'journal_0_nao_unmet_no_menu_recruit',
    ),
    'elowen': (
        'elowen_real_native_kills_payon',
        'elowen_real_native_kills_pay_cave',
        'elowen_correct_friend_boundary_payon',
        'elowen_correct_friend_boundary_pay_cave',
        'elowen_disk_chapter_pay_cave',
        'elowen_persistent_chapter_pay_cave',
        'elowen_real_first_kill_before_suspend',
        'elowen_native_suspend_writes_run',
        'elowen_snapshot_separate_native_hp',
        'elowen_suspend_not_recruited',
        'elowen_restart_partial_disk',
        'elowen_native_resume_after_restart',
        'elowen_resume_regular_roster',
        'elowen_wrong_snapshot_serial_rejected',
        'elowen_restore_native_guest',
        'elowen_restored_guest_identity_hp',
        'elowen_restore_replay_rejected',
        'elowen_only_two_missing_targets_respawn',
        'elowen_completed_snapshot_does_not_restart_hunt',
    ),
    'scheduler': (
        'schedule_native_start_automatically_spawns',
        'schedule_native_persisted_before_meeting',
        'schedule_native_snapshot_durable_decision',
        'schedule_native_resume_original_route',
        'schedule_native_resume_same_decision',
        'schedule_native_resume_same_npc_no_guest',
        'schedule_native_town_abandon_no_pity',
        'schedule_native_new_adventure_next_serial',
    ),
    'eira': (
        'eira_actual_native_target_contract',
        'eira_native_composed_sprite',
        'eira_native_guest_identity',
        'eira_independent_real_crystal_pickup',
        'eira_real_first_kill',
        'eira_native_suspend',
        'eira_restart_partial_disk',
        'eira_restore_only_missing_objectives',
        'eira_restored_native_hp_level',
        'eira_real_remaining_kills',
        'eira_kills_missing_crystal_not_ready',
        'eira_final_real_crystal_ready',
        'eira_native_turn_in_recruits',
        'eira_native_persistent_completion',
        'eira_completed_snapshot_matches',
    ),
    'lumi': (
        'lumi_native_no_pet_rejected',
        'lumi_native_owned_equipped_visible_pet',
        'lumi_native_deselected_pet_rejected',
        'lumi_native_hidden_follower_rejected',
        'lumi_native_doram_specific_composition',
        'lumi_native_doram_field_visual',
        'lumi_native_doram_guest_created',
        'lumi_native_doram_guest_look',
        'lumi_native_probe_no_friend_or_pet_consumption',
        'lumi_quest_native_encounter',
        'lumi_quest_real_guest_herbs_injured_creature',
        'lumi_quest_pet_required_to_meet',
        'lumi_quest_missing_pet_blocks_pickup',
        'lumi_quest_independent_native_pickup',
        'lumi_quest_real_first_kill',
        'lumi_quest_native_suspend',
        'lumi_quest_restored_real_pet',
        'lumi_quest_only_missing_objectives_restored',
        'lumi_quest_restored_guest_hp_level',
        'lumi_quest_real_remaining_kills',
        'lumi_quest_final_herb_ready',
        'lumi_quest_pet_required_at_rescue',
        'lumi_quest_real_rescue_recruits',
        'lumi_quest_pet_inventory_and_roster_preserved',
        'lumi_quest_completion_persistent',
        'lumi_quest_completed_snapshot_valid',
    ),
    'nao': (
        'nao_native_unlocked_prontera',
        'nao_native_composed_sprite',
        'nao_native_guest_identity',
        'nao_native_three_distinct_map_points',
        'nao_native_distant_meet_rejected',
        'nao_native_first_arrival',
        'nao_native_suspend',
        'nao_native_separate_snapshot',
        'nao_native_restart_disk',
        'nao_native_resume_original_route',
        'nao_native_remaining_route_only',
        'nao_native_restored_identity_hp',
        'nao_native_wrong_serial_rejected',
        'nao_native_second_arrival',
        'nao_native_final_arrival',
        'nao_native_recruits_two_hearts',
        'nao_native_persistent_completion',
        'nao_native_completed_snapshot',
        'nao_native_recruited_invitable',
        'nao_native_invite_canonical_save_actual_engine_id',
        'nao_native_remove_preserves_friend',
        'nao_managed_persisted_selection',
        'nao_managed_real_guest',
        'nao_managed_first_arrival',
        'nao_managed_save_decision_guest',
        'nao_managed_same_choice_and_guest',
        'nao_managed_second_arrival',
        'nao_managed_final_arrival',
        'nao_managed_recruits',
        'nao_managed_completed_snapshot',
    ),
    'alden': (
        'alden_native_actual_lineup',
        'alden_native_composed_sprite',
        'alden_native_guest_identity',
        'alden_native_zone_hold',
        'alden_native_first_real_death',
        'alden_native_suspend',
        'alden_native_separate_snapshot',
        'alden_native_restart_disk',
        'alden_native_resume_one_missing_target',
        'alden_native_restore_hp_level',
        'alden_native_first_wave_clear',
        'alden_native_second_wave_clear',
        'alden_native_third_wave_clear',
        'alden_native_completion_persistent',
        'alden_native_completed_snapshot',
    ),
    'mino': (
        'mino_native_actual_contract',
        'mino_native_composed_sprite',
        'mino_native_guest_and_sites',
        'mino_native_first_delivery',
        'mino_native_carry_not_delivery',
        'mino_native_suspend',
        'mino_native_separate_snapshot',
        'mino_native_restart_disk',
        'mino_native_wrong_cargo_snapshot_rejected',
        'mino_native_restore_carry_and_missing_sites',
        'mino_native_restore_identity_hp',
        'mino_native_second_delivery',
        'mino_native_final_delivery',
        'mino_native_completion_persistent',
        'mino_native_completed_snapshot',
    ),
    'orc-gate': (
        'orc_locked_native_gate',
        'orc_locked_managed_runtime_rejects',
        'orc_locked_no_guest_or_relationship_write',
    ),
    'riku': (
        'riku_native_actual_contract',
        'riku_native_composed_sprite',
        'riku_native_guest_and_tablets',
        'riku_native_all_clues',
        'riku_native_wrong_seal_resets',
        'riku_native_partial_seal',
        'riku_native_suspend',
        'riku_native_separate_snapshot',
        'riku_native_restart_disk',
        'riku_native_stale_prefix_snapshot_rejected',
        'riku_native_restored_seals_guest',
        'riku_native_guardian_spawned_after_seals',
        'riku_native_real_guardian_death',
        'riku_native_final_chest',
        'riku_native_completion_persistent',
        'riku_native_completed_snapshot',
        'riku_managed_native_selection',
        'riku_managed_save_bound_choice',
        'riku_managed_same_decision_resume',
        'riku_managed_completed_snapshot',
    ),
    'cole': (
        'cole_managed_native_selection',
        'cole_managed_save_bound_choice',
        'cole_managed_same_decision_resume',
        'cole_native_actual_contract',
        'cole_native_exact_class_asset',
        'cole_native_composed_sprite',
        'cole_native_guest',
        'cole_native_first_selection',
        'cole_native_contact_binds_clock',
        'cole_native_real_first_death',
        'cole_native_first_claim',
        'cole_native_second_hunt_saved',
        'cole_native_separate_snapshot',
        'cole_native_restart_disk',
        'cole_native_stale_snapshot_rejected',
        'cole_native_cancel_unconfirmed_on_restore',
        'cole_native_refreshed_snapshot',
        'cole_native_restored_identity_hp',
        'cole_native_real_alternative_death',
        'cole_native_final_claim',
        'cole_native_completion_persistent',
        'cole_native_completed_snapshot',
    ),
    'haneul': (
        'haneul_native_actual_contract',
        'haneul_native_composed_sprite',
        'haneul_native_guest_ring',
        'haneul_native_failed_dodge',
        'haneul_native_first_dodge',
        'haneul_native_pause_freezes_clock',
        'haneul_native_suspend_active_pulse',
        'haneul_native_separate_snapshot',
        'haneul_native_restart_disk',
        'haneul_native_wrong_pulse_snapshot_rejected',
        'haneul_native_restore_cancels_pulse',
        'haneul_native_restored_identity_hp',
        'haneul_native_second_dodge',
        'haneul_native_third_dodge_spawns_foe',
        'haneul_native_real_spar_death',
        'haneul_native_final_report',
        'haneul_native_completion_persistent',
        'haneul_native_completed_snapshot',
        'haneul_managed_native_selection',
        'haneul_managed_save_bound_choice',
        'haneul_managed_same_decision_resume',
        'haneul_managed_completed_snapshot',
    ),
    'kira': (
        'kira_native_composed_sprite',
        'kira_native_portrait_identity',
        'kira_native_guest',
        'kira_native_hostile_interrupt',
        'kira_native_pause_reset',
        'kira_native_three_caches',
        'kira_native_two_exact_targets',
        'kira_native_first_ambush_death',
        'kira_native_separate_snapshot',
        'kira_native_stale_snapshot_rejected',
        'kira_native_only_missing_target',
        'kira_native_final_ambush_death',
        'kira_native_report_persistent',
        'kira_native_completed_snapshot',
        'w47_kira_completion_visible_once',
        'w47_kira_completion_auto_hide_preserves_guest',
        'kira_managed_native_selection',
        'kira_managed_save_bound_choice',
        'kira_managed_same_decision_resume',
        'kira_managed_completed_snapshot',
    ),
}


def load(name):
    path = ROOT / "tools" / (name + ".py")
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _text(value):
    if isinstance(value, bytes):
        return value.decode("utf-8", errors="replace")
    return value or ""


def run_bounded(command, env, timeout):
    """Preserve partial output on a timeout; never upload raw client logs."""
    try:
        return subprocess.run(command, env=env, capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=timeout)
    except subprocess.TimeoutExpired as error:
        return subprocess.CompletedProcess(command, 124, _text(error.stdout),
                                           _text(error.stderr) + "\nW45_QA_TIMEOUT\n")


def diagnostics(output):
    # Original recovered scripts: only location and category, not raw text.
    # Authored addon errors: include bounded compiler message when the
    # following location identifies one of our own Wave 45 scripts.
    paths = load("preflight-upstream-direct").diagnostic_locations(output)
    authored = []
    lines = output.splitlines()
    for index, line in enumerate(lines):
        if not ("SCRIPT ERROR:" in line or "Parse Error:" in line or "Compile Error:" in line):
            continue
        nearby = "\n".join(lines[index:index+5])
        locations = re.findall(r"res://(addons/svv_offline/(?:qa/)?(?:friend_[A-Za-z0-9_]+|wave45_load_probe|giftcode_ui|giftcode_rules|ui_accessibility|native_fullscreen)\.gd):(\d+)", nearby)
        if not locations:
            continue
        # No full file paths, environment contents or arbitrary error logs.
        message = line.split("SCRIPT ERROR:", 1)[-1].strip()
        if not message.startswith(("Parse Error:", "Compile Error:", "Invalid ", "Cannot ", "Trying ", "Attempt ", "Out of bounds")):
            message = "Script error"
        for path, number in locations[:2]:
            row = {"path":path, "line":int(number), "message":message[:220]}
            if row not in authored and len(authored) < 30:
                authored.append(row)
    return {"diagnostic_locations":paths, "authored_errors":authored,
            "timed_out": "W45_QA_TIMEOUT" in output}


def phase_group(phase):
    # All stages that depend on the same saved adventure share a group.
    # Failed groups cannot resume; independent groups still run.
    return phase.split("_", 1)[0]


def phases_for(groups):
    profiles = {profile for group in groups for profile in QA_GROUPS[group]}
    return [(phase, flags) for phase, flags in PHASES if phase_group(phase) in profiles]


def missing_markers(groups, markers):
    observed = set(markers)
    return [key for group in groups for key in REQUIRED_MARKERS[group]
            if "W45_NATIVE_QA PASS " + key not in observed]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--group", action="append", choices=tuple(QA_GROUPS),
                        help="Run this group, including all dependent save/restart phases. Repeat to run several.")
    parser.add_argument("--list-groups", action="store_true", help="List group names without preparing the native client.")
    args = parser.parse_args(argv)
    if args.list_groups:
        print("\n".join(QA_GROUPS))
        return
    full_suite = args.group is None
    groups = tuple(g for g in QA_GROUPS if g != "candidate") if full_suite else tuple(dict.fromkeys(args.group))
    if "candidate" in groups and groups != ("candidate",):
        parser.error("Run the isolated playtest scope separately")
    selected_phases = phases_for(groups)
    cloud = load("cloud-build-original")
    config = json.loads((ROOT / "config/cloud-tools.json").read_text())
    pck = ROOT / "work/pinned-input/source-0213.pck"
    pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
    if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
        raise ValueError("Native QA PCK checksum mismatch")
    report = {"scope": "disposable native friend encounter, journal, independent profile groups and map probes; not export, unlock progression or manual play",
              "source_hash_matched": True, "stage": "prepare", "markers": [],
              "native_encounter_passed": False, "deployed": False,
              "full_suite": full_suite, "selected_groups": groups,
              "selected_phases": [phase for phase, _ in selected_phases],
              "selected_groups_passed": False}
    report_name = "wave45-native-qa.json" if full_suite else f"wave45-native-qa-{'-'.join(groups)}.json"
    report_path = ROOT / "work" / report_name
    try:
        with tempfile.TemporaryDirectory(prefix="wave45-native-", dir=ROOT / "work") as temp:
            work = Path(temp)
            tools = {}
            for key, marker in [("gdre_linux", "gdre"), ("godot_linux", "godot")]:
                archive = cloud.download(config[key], work / (key + ".zip"))
                cloud.extract_safe(archive, work / key)
                tools[key] = cloud.executable(work / key, marker)
            godot, gdre = tools["godot_linux"], tools["gdre_linux"]
            version = subprocess.check_output([str(godot), "--version"], text=True, timeout=30).strip()
            if not version.startswith(config["godot_version"] + "."):
                raise ValueError("Godot version mismatch")
            (godot.parent / "_sc_").touch()
            if "candidate" in groups:
                subprocess.run([sys.executable, str(ROOT / "tools/run-coop-rules-qa.py"), "--godot", str(godot)], check=True, timeout=180)
            recovered, project = work / "recovered", work / "prepared"
            report["stage"] = "recover"
            subprocess.run([str(gdre), "--headless", "--recover=" + str(pck), "--output=" + str(recovered),
                            "--exclude=res://eos/credentials.cfg"], check=True, timeout=600,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            report["stage"] = "prepare"
            load("prepare-original-offline").prepare(recovered, project)
            load("install-original-assistant").install(project)
            load("prepare-upstream-candidate").enforce_web_fallback(project)
            load("prepare-upstream-candidate").disable_optional_online(project)
            load("patch-offline-native-activities").apply(project)
            patcher = load("patch-native-destination-review")
            for path, function in [(project / "scripts/ui/menus.gd", patcher.inject),
                                   (project / "scripts/core/main.gd", patcher.inject_town_class)]:
                path.write_text(function(path.read_text(encoding="utf-8")), encoding="utf-8")
            contract = load("audit-native-destinations").inspect(recovered)["selected_native_menu"]
            if contract is None:
                raise ValueError("Native destination contract drift")
            (project / "addons/svv_offline/native_destination_review.json").write_text(json.dumps(contract))
            load("install-start-background").install(project)
            cloud.seed_cache(recovered, project)
            fonts = work / "fonts"
            for name, spec in config["fonts"].items():
                cloud.download(spec, fonts / name)
            load("localize_original").localize(project, ROOT / "patches/vi-ui.json",
                                              fonts / "NotoSans-Regular.ttf", fonts / "NotoSans-Bold.ttf")
            shutil.copyfile(fonts / "OFL.txt", project / "assets/ro/fonts/NotoSans-OFL.txt")
            load("patch-friend-encounter-wave45").install(project)
            load("patch-friend-journal-wave45").install(project)
            if any(g in groups for g in ("partybond", "friendstory", "support6", "defense6", "recovery6", "petguard6", "control6", "friend8", "guard8", "ultimate10", "candidate")):
                load("patch-friend-party-wave46").install(project)
            if "control6" in groups or "ultimate10" in groups or "candidate" in groups:
                load("patch-friend-control-wave46").install(project)
            if "defense6" in groups or "guard8" in groups or "ultimate10" in groups or "candidate" in groups:
                load("patch-friend-defense-wave46").install(project)
            if "support6" in groups or "candidate" in groups:
                load("patch-friend-support-wave46").install(project)
            elif "recovery6" in groups or "defense6" in groups:
                load("patch-friend-support-wave46").install(project, include_damage=False)
            if "candidate" in groups:
                load("enable-friend-playtest-wave46").enable(project)
            env = os.environ.copy()
            for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                location = work / "qa-profile" / key.lower()
                location.mkdir(parents=True)
                env[key] = str(location)
            def run(args, timeout):
                return run_bounded([str(godot), "--headless", "--path", str(project), *args], env, timeout)
            report["stage"] = "import"
            result = run(["--editor", "--import", "--quit"], 600)
            combined = result.stdout + result.stderr
            report["import_script_errors"] = combined.count("SCRIPT ERROR:")
            if result.returncode or report["import_script_errors"]:
                report.update(diagnostics(combined))
                raise ValueError("Native encounter import failed")
            # Editor import does not prove that the actual QA script compiles
            # or can be instantiated. Use an independent no-preload scene.
            report["stage"] = "script_load_probe"
            result = run(["res://addons/svv_offline/qa/wave45_load_probe.tscn", "--",
                          "--offline-test", "--friend-encounter-qa", "--friend-journal-qa", "--no-native"], 60)
            combined = result.stdout + result.stderr
            report["load_probe"] = [line for line in result.stdout.splitlines() if line.startswith("W45_LOAD_PROBE ")]
            for line in report["load_probe"]:
                print(line, flush=True)
            if result.returncode or "SCRIPT ERROR:" in combined or "W45_LOAD_PROBE COMPLETE errors=0" not in result.stdout:
                report.update(diagnostics(combined))
                raise ValueError("Native script load probe failed")
            # Three independent Godot processes share the same isolated disk profile.
            # Before rescue, after restart with partial quest, and after recruitment.
            report["runtime_script_errors"] = 0
            report["processes"] = []
            report["failed_phases"] = []
            report["skipped_phases"] = []
            failed_groups = set()
            for phase, extra in selected_phases:
                group = phase_group(phase)
                if group in failed_groups:
                    report["skipped_phases"].append({"phase": phase, "reason": "earlier dependent phase failed"})
                    print("W45_NATIVE_SKIP " + phase, flush=True)
                    continue
                for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                    location = work / (group + "-profile") / key.lower()
                    location.mkdir(parents=True, exist_ok=True)
                    env[key] = str(location)
                report["stage"] = phase
                print("W45_NATIVE_PHASE " + phase, flush=True)
                scene = "friend_lumi_pet_probe" if phase.startswith(("lumi_", "lumiquest_")) else "friend_encounter_native_qa"
                if phase.startswith(("nao_", "naomanaged_")):
                    scene = "friend_nao_native_probe"
                if phase.startswith("alden_"):
                    scene = "friend_alden_native_probe"
                if phase.startswith(("mino_", "orclocked_")):
                    scene = "friend_mino_native_probe"
                if phase.startswith(("riku_", "rikumanaged_")):
                    scene = "friend_riku_native_probe"
                if phase.startswith(("cole_", "colemanaged_")):
                    scene = "friend_cole_native_probe"
                if phase.startswith(("haneul_", "haneulmanaged_")):
                    scene = "friend_haneul_native_probe"
                if phase.startswith(("kira_", "kiramanaged_")):
                    scene = "friend_kira_native_probe"
                if phase.startswith(("partybond_", "friendstory_", "support6_", "defense6_", "recovery6_", "petguard6_", "control6_", "friend8_", "guard8_", "ult", "candidate_", "candidateguest_")):
                    scene = "friend_party_native_probe"
                flags = ["--offline-test","--no-native"] if phase.startswith(("candidate_","candidateguest_")) else ["--offline-test","--friend-encounter-qa","--friend-journal-qa","--no-native"]
                result = run(["res://addons/svv_offline/qa/" + scene + ".tscn", "--", *flags, *extra], 300)
                combined = result.stdout + result.stderr
                markers = [line for line in result.stdout.splitlines() if line.startswith("W45_NATIVE_QA ")]
                count = combined.count("SCRIPT ERROR:")
                report["markers"].extend(markers)
                report["runtime_script_errors"] += count
                report["processes"].append({"phase": phase, "returncode": result.returncode,
                                            "script_errors": count, "markers": len(markers),
                                            "timed_out":result.returncode == 124})
                for line in markers:
                    print(line, flush=True)
                if result.returncode or count or "W45_NATIVE_QA COMPLETE errors=0" not in result.stdout:
                    failed_groups.add(group)
                    failure = {"phase":phase, **diagnostics(combined)}
                    report["failed_phases"].append(failure)
                    print("W45_NATIVE_FAILURE " + json.dumps(failure), flush=True)
                    for line in result.stdout.splitlines():
                        if line.startswith("W45_SCHEDULE_STATUS "):
                            print(line, flush=True)
            if report["failed_phases"]:
                report["stage"] = "failed_groups"
                raise ValueError("Native friend encounter acceptance failed: " + ", ".join(row["phase"] for row in report["failed_phases"]))
            missing = missing_markers(groups, report["markers"])
            if missing:
                report["missing_markers"] = missing
                raise ValueError("Incomplete encounter acceptance: " + ", ".join(missing))
            report["selected_groups_passed"] = True
            report["native_encounter_passed"] = full_suite
            report["stage"] = "complete"
    finally:
        report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print("W45_NATIVE_REPORT " + json.dumps(report), flush=True)


if __name__ == "__main__":
    main()
