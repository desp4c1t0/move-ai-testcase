// #[test_only]
// module suitrump_dex::contract_integration_test {
//     use sui::test_scenario::{Self as ts, Scenario};
//     use sui::clock::{Self, Clock};
//     use sui::coin::{Self, mint_for_testing};
//     use suitrump_dex::victory_token_locker::{Self, AdminCap, TokenLocker, LockedTokenVault};
//     use suitrump_dex::victory_token::{VICTORY_TOKEN};
//     use suitrump_dex::global_emission_controller::{Self, GlobalEmissionConfig};
//     use std::debug;
//     use std::string::utf8;

//     // Test addresses
//     const ADMIN: address = @0x1;
//     const USER1: address = @0x2;
    
//     // Time constants 
//     const SECONDS_PER_DAY: u64 = 86400;
    
//     // Lock periods
//     const WEEK_LOCK: u64 = 7;
//     const THREE_MONTH_LOCK: u64 = 90;
//     const YEAR_LOCK: u64 = 365;
//     const THREE_YEAR_LOCK: u64 = 1095;

//     /// Setup function
//     fun setup_test(scenario: &mut Scenario): (Clock, GlobalEmissionConfig) {
//         // Initialize all modules
//         ts::next_tx(scenario, ADMIN);
//         {
//             victory_token_locker::init_for_testing(ts::ctx(scenario));
//             global_emission_controller::init_for_testing(ts::ctx(scenario));
//         };
        
//         // Create clock starting at realistic timestamp (not 0)
//         let mut clock = clock::create_for_testing(ts::ctx(scenario));
//         // Set to January 1, 2025 00:00:00 UTC (1735689600)
//         clock::set_for_testing(&mut clock, 1735689600000); // milliseconds
        
//         // Initialize emission schedule
//         ts::next_tx(scenario, ADMIN);
//         {
//             let admin_cap = ts::take_from_address<global_emission_controller::AdminCap>(scenario, ADMIN);
//             let mut config = ts::take_shared<GlobalEmissionConfig>(scenario);
            
//             global_emission_controller::initialize_emission_schedule(
//                 &admin_cap, 
//                 &mut config, 
//                 &clock, 
//                 ts::ctx(scenario)
//             );
            
//             ts::return_to_address(ADMIN, admin_cap);
//             ts::return_shared(config);
//         };
        
//         // Create vaults
//         ts::next_tx(scenario, ADMIN);
//         {
//             let admin_cap = ts::take_from_address<AdminCap>(scenario, ADMIN);
//             victory_token_locker::create_locked_token_vault(&admin_cap, ts::ctx(scenario));
//             ts::return_to_address(ADMIN, admin_cap);
//         };
        
//         let config = ts::take_shared<GlobalEmissionConfig>(scenario);
//         (clock, config)
//     }

//     #[test]
//     /// Test the actual contract integration with realistic timestamps
//     public fun test_contract_lock_end_behavior() {
//         let mut scenario = ts::begin(ADMIN);
//         let (mut clock, config) = setup_test(&mut scenario);
        
//         debug::print(&utf8(b"=== Testing Contract Lock End Behavior ==="));
        
//         let lock_amount = 1000000000000u64; // 1M Victory tokens
//         let launch_time = clock::timestamp_ms(&clock) / 1000;
        
//         debug::print(&utf8(b"Test launch time:"));
//         debug::print(&launch_time);
        
//         // Expected emission end = launch + 156 weeks
//         let expected_emission_end = launch_time + (156 * 7 * SECONDS_PER_DAY);
//         debug::print(&utf8(b"Expected emission end:"));
//         debug::print(&expected_emission_end);
        
//         // TEST 1: Create first lock to set launch_timestamp
//         debug::print(&utf8(b"=== TEST 1: First Lock (Sets Launch Timestamp) ==="));
        
//         ts::next_tx(&mut scenario, USER1);
//         {
//             let tokens = mint_for_testing<VICTORY_TOKEN>(lock_amount, ts::ctx(&mut scenario));
//             let mut locker = ts::take_shared<TokenLocker>(&scenario);
//             let mut locked_vault = ts::take_shared<LockedTokenVault>(&scenario);
            
//             debug::print(&utf8(b"Creating first 1-week lock..."));
            
//             victory_token_locker::lock_tokens(
//                 &mut locker,
//                 &mut locked_vault,
//                 tokens,
//                 WEEK_LOCK,
//                 &config,
//                 &clock,
//                 ts::ctx(&mut scenario)
//             );
            
//             // Check the lock details
//             let (amount, period, lock_id, lock_end, stake_time) = victory_token_locker::get_user_lock_details(
//                 &locker, USER1, WEEK_LOCK, 0
//             );
            
//             debug::print(&utf8(b"First lock created:"));
//             debug::print(&utf8(b"Stake time:"));
//             debug::print(&stake_time);
//             debug::print(&utf8(b"Lock end:"));
//             debug::print(&lock_end);
            
//             let expected_normal_end = stake_time + (WEEK_LOCK * SECONDS_PER_DAY);
//             debug::print(&utf8(b"Expected normal end:"));
//             debug::print(&expected_normal_end);
            
//             // Week lock should be normal (not capped)
//             assert!(lock_end == expected_normal_end, 2001);
            
//             ts::return_shared(locker);
//             ts::return_shared(locked_vault);
//         };
        
//         // TEST 2: Advance to week 150 and test capping
//         debug::print(&utf8(b"=== TEST 2: Week 150 - Should Be Capped ==="));
        
//         // Advance 150 weeks in milliseconds
//         let advance_ms = 150 * 7 * 24 * 60 * 60 * 1000;
//         clock::increment_for_testing(&mut clock, advance_ms);
        
//         let current_time_week_150 = clock::timestamp_ms(&clock) / 1000;
//         debug::print(&utf8(b"Advanced to week 150:"));
//         debug::print(&current_time_week_150);
        
//         let weeks_elapsed = (current_time_week_150 - launch_time) / (7 * SECONDS_PER_DAY);
//         debug::print(&utf8(b"Weeks elapsed:"));
//         debug::print(&weeks_elapsed);
        
//         ts::next_tx(&mut scenario, USER1);
//         {
//             let tokens = mint_for_testing<VICTORY_TOKEN>(lock_amount, ts::ctx(&mut scenario));
//             let mut locker = ts::take_shared<TokenLocker>(&scenario);
//             let mut locked_vault = ts::take_shared<LockedTokenVault>(&scenario);
            
//             debug::print(&utf8(b"Creating 1-year lock in week 150..."));
            
//             victory_token_locker::lock_tokens(
//                 &mut locker,
//                 &mut locked_vault,
//                 tokens,
//                 YEAR_LOCK,
//                 &config,
//                 &clock,
//                 ts::ctx(&mut scenario)
//             );
            
//             // Check if this lock is capped
//             let (amount, period, lock_id, lock_end, stake_time) = victory_token_locker::get_user_lock_details(
//                 &locker, USER1, YEAR_LOCK, 0
//             );
            
//             debug::print(&utf8(b"Week 150 lock created:"));
//             debug::print(&utf8(b"Stake time:"));
//             debug::print(&stake_time);
//             debug::print(&utf8(b"Lock end:"));
//             debug::print(&lock_end);
            
//             let expected_normal_end = stake_time + (YEAR_LOCK * SECONDS_PER_DAY);
//             debug::print(&utf8(b"Expected normal end:"));
//             debug::print(&expected_normal_end);
//             debug::print(&utf8(b"Emission end:"));
//             debug::print(&expected_emission_end);
            
//             // Check if lock_end is capped at emission end
//             let is_capped = lock_end == expected_emission_end;
//             let is_normal = lock_end == expected_normal_end;
            
//             debug::print(&utf8(b"Is capped at emission end?"));
//             debug::print(&is_capped);
//             debug::print(&utf8(b"Is normal duration?"));
//             debug::print(&is_normal);
            
//             if (is_capped) {
//                 debug::print(&utf8(b"✅ SUCCESS: Lock properly capped at emission end!"));
//                 let weeks_saved = (expected_normal_end - expected_emission_end) / (7 * SECONDS_PER_DAY);
//                 debug::print(&utf8(b"Weeks saved by capping:"));
//                 debug::print(&weeks_saved);
//             } else if (is_normal) {
//                 debug::print(&utf8(b"❌ PROBLEM: Lock NOT capped - using normal duration"));
//                 debug::print(&utf8(b"This means helper function is not working!"));
//             } else {
//                 debug::print(&utf8(b"❓ UNEXPECTED: Lock end is neither normal nor capped"));
//             };
            
//             // This assertion will tell us if capping works
//             assert!(lock_end == expected_emission_end, 2002);
            
//             ts::return_shared(locker);
//             ts::return_shared(locked_vault);
//         };
        
//         debug::print(&utf8(b"=== CONTRACT INTEGRATION TEST COMPLETE ==="));
        
//         ts::return_shared(config);
//         clock::destroy_for_testing(clock);
//         ts::end(scenario);
//     }
// }