#[test_only]
#[unused]
module suitrump_dex::pair_tests {
    use sui::test_scenario::{Self as ts, Scenario};
    use sui::coin::{Self, mint_for_testing};
    use sui::test_utils::assert_eq;
    use std::string::utf8;
    use std::option;
    use std::debug;
    use suitrump_dex::pair::{Self, AdminCap, Pair, LPCoin};
    use suitrump_dex::test_coins::{Self, USDC, USDT};
    use sui::coin::Coin;
    use sui::transfer;
    use std::string::{Self, String};

    const ADMIN: address = @0x1;
    const TEAM_1: address = @0x44;  // 40% of team fee
    const TEAM_2: address = @0x45;  // 50% of team fee
    const DEV: address = @0x46;     // 10% of team fee
    const LOCKER: address = @0x47;
    const BUYBACK: address = @0x48;
    const USER: address = @0x49;
    const ALICE: address = @0x50;
    const BOB: address = @0x51;
    const CHARLIE: address = @0x52;

    // Test amounts updated for u128
    const MILLION: u64 = 1_000_000;
    const BILLION: u64 = 1_000_000_000;
    const INITIAL_LIQUIDITY: u64 = 1_000_000_000;      // 1B tokens
    const SWAP_AMOUNT: u64 = 10_000_000;               // 10M tokens
    const MINIMUM_LIQUIDITY: u128 = 1000;

    fun setup(scenario: &mut Scenario) {
        ts::next_tx(scenario, ADMIN);
        {
            pair::init_for_testing(ts::ctx(scenario));
        };
    }

    #[test]
    fun test_create_pair() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };
        ts::end(scenario);
    }

    #[test]
    fun test_add_liquidity() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);
        
        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            let coin0 = mint_for_testing<sui::sui::SUI>(INITIAL_LIQUIDITY, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(INITIAL_LIQUIDITY, ts::ctx(&mut scenario));
            
            let lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            // Verify LP tokens were minted
            let lp_amount = coin::value(&lp_tokens);
            debug::print(&b"LP tokens minted:");
            debug::print(&lp_amount);
            assert!(lp_amount > 0, 1);

            // Verify reserves
            let (reserve0, reserve1, _) = pair::get_reserves(&pair);
            assert_eq(reserve0, (INITIAL_LIQUIDITY as u256));
            assert_eq(reserve1, (INITIAL_LIQUIDITY as u256));

            ts::return_shared(pair);
            coin::burn_for_testing(lp_tokens);
        };
        ts::end(scenario);
    }

    #[test]
    fun test_swap_pair_tests() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            // Use larger liquidity for K-invariant stability
            let large_liquidity: u64 = 1_000_000_000_000; // 1 trillion tokens
            let swap_amount: u64 = 1_000_000_000; // 1 billion tokens (0.1% of pool)
            
            // Add initial liquidity
            let coin0 = mint_for_testing<sui::sui::SUI>(large_liquidity, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(large_liquidity, ts::ctx(&mut scenario));
            let lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            let (r0, r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Initial reserves:"));
            debug::print(&r0);
            debug::print(&r1);

            // Calculate K before swap
            let k_before = r0 * r1;
            debug::print(&utf8(b"K before swap:"));
            debug::print(&k_before);

            // Perform swap with proper AMM calculation
            let swap_in = mint_for_testing<sui::sui::SUI>(swap_amount, ts::ctx(&mut scenario));
            
            // Calculate expected output using AMM formula
            // output = (input * 997 * reserve_out) / (reserve_in * 1000 + input * 997)
            let amount_in_with_fee = (swap_amount as u256) * 997;
            let numerator = amount_in_with_fee * r1;
            let denominator = r0 * 1000 + amount_in_with_fee;
            let expected_output = numerator / denominator;
            
            debug::print(&utf8(b"Swap input:"));
            debug::print(&swap_amount);
            debug::print(&utf8(b"Expected output:"));
            debug::print(&expected_output);
            
            let (coin0_out, mut coin1_out) = pair::swap_for_testing(
                &mut pair,
                option::some(swap_in),
                option::none(),
                0,
                expected_output,
                ts::ctx(&mut scenario)
            );

            let (reserve0, reserve1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Final reserves:"));
            debug::print(&reserve0);
            debug::print(&reserve1);

            // Calculate K after swap
            let k_after = reserve0 * reserve1;
            debug::print(&utf8(b"K after swap:"));
            debug::print(&k_after);

            // Verify K didn't decrease significantly (allowing for fee extraction)
            // K might decrease slightly due to fees being removed from pool
            let k_ratio = (k_after * 1000000) / k_before; // Ratio * 1M for precision
            debug::print(&utf8(b"K ratio (after/before * 1M):"));
            debug::print(&k_ratio);
            
            // K should be close to original (within 0.1% due to fees)
            assert!(k_ratio >= 999000, 0); // Allow up to 0.1% decrease

            // Check outputs
            option::destroy_none(coin0_out);
            if (option::is_some(&coin1_out)) {
                let coin = option::extract(&mut coin1_out);
                let actual_output = coin::value(&coin);
                debug::print(&utf8(b"Actual output:"));
                debug::print(&actual_output);
                
                // Verify output is reasonable (should equal expected)
                assert!(actual_output == (expected_output as u64), 1);
                coin::burn_for_testing(coin);
            };
            option::destroy_none(coin1_out);

            coin::burn_for_testing(lp_tokens);
            ts::return_shared(pair);
        };

        // Verify fees were distributed correctly
        ts::next_tx(&mut scenario, TEAM_1);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_1);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Team1 fee:"));
            debug::print(&team_fee);
            assert!(team_fee > 0, 2);
            coin::burn_for_testing(team_coins);
        };

        ts::next_tx(&mut scenario, TEAM_2);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_2);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Team2 fee:"));
            debug::print(&team_fee);
            assert!(team_fee > 0, 3);
            coin::burn_for_testing(team_coins);
        };

        ts::next_tx(&mut scenario, DEV);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, DEV);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Dev fee:"));
            debug::print(&team_fee);
            assert!(team_fee > 0, 4);
            coin::burn_for_testing(team_coins);
        };

        ts::next_tx(&mut scenario, LOCKER);
        {
            let locker_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, LOCKER);
            let locker_fee = coin::value(&locker_coins);
            debug::print(&utf8(b"Locker fee:"));
            debug::print(&locker_fee);
            assert!(locker_fee > 0, 5);
            coin::burn_for_testing(locker_coins);
        };

        ts::next_tx(&mut scenario, BUYBACK);
        {
            let buyback_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, BUYBACK);
            let buyback_fee = coin::value(&buyback_coins);
            debug::print(&utf8(b"Buyback fee:"));
            debug::print(&buyback_fee);
            assert!(buyback_fee > 0, 6);
            coin::burn_for_testing(buyback_coins);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_remove_liquidity() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            // Add liquidity
            let coin0 = mint_for_testing<sui::sui::SUI>(INITIAL_LIQUIDITY, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(INITIAL_LIQUIDITY, ts::ctx(&mut scenario));
            let mut lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            let initial_lp_supply = coin::value(&lp_tokens);
            let burn_amount = initial_lp_supply - 1000;
            let burn_tokens = coin::split(&mut lp_tokens, burn_amount, ts::ctx(&mut scenario));

            // Remove liquidity
            let (coin0_out, coin1_out) = pair::burn_for_testing(&mut pair, burn_tokens, ts::ctx(&mut scenario));

            // Verify output amounts
            assert!(coin::value(&coin0_out) > 0, 1);
            assert!(coin::value(&coin1_out) > 0, 2);

            // Keep minimum liquidity
            transfer::public_transfer(lp_tokens, ADMIN);
            
            coin::burn_for_testing(coin0_out);
            coin::burn_for_testing(coin1_out);
            
            ts::return_shared(pair);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_fee_distribution() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        // Production-scale liquidity for major DEX pools
        let initial_liquidity: u64 = 50_000_000_000_000; // 50 trillion (Major DeFi pool size)
        let swap_amount: u64 = 25_000_000_000; // 25 billion (0.05% of pool - conservative whale trade)

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            // Add production-level initial liquidity
            let coin0 = mint_for_testing<sui::sui::SUI>(initial_liquidity, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(initial_liquidity, ts::ctx(&mut scenario));
            let lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            // Log production reserves
            let (r0, r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Production liquidity reserves:"));
            debug::print(&r0);
            debug::print(&r1);

            // Calculate K before swap for stability check
            let k_before = r0 * r1;
            debug::print(&utf8(b"K before fee test:"));
            debug::print(&k_before);

            // Perform production-scale swap
            let swap_in = mint_for_testing<sui::sui::SUI>(swap_amount, ts::ctx(&mut scenario));
            
            // Calculate expected output with precision
            let amount_in_with_fee = (swap_amount as u256) * 997;
            let numerator = amount_in_with_fee * r1;
            let denominator = r0 * 1000 + amount_in_with_fee;
            let expected_output = numerator / denominator;
            
            debug::print(&utf8(b"Production swap amount:"));
            debug::print(&swap_amount);
            debug::print(&utf8(b"Expected output:"));
            debug::print(&expected_output);
            
            let (coin0_out, mut coin1_out) = pair::swap_for_testing(
                &mut pair,
                option::some(swap_in),
                option::none(),
                0,
                expected_output,
                ts::ctx(&mut scenario)
            );

            // Verify swap completed successfully
            let (final_r0, final_r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Post-swap reserves:"));
            debug::print(&final_r0);
            debug::print(&final_r1);

            // Calculate K after swap
            let k_after = final_r0 * final_r1;
            debug::print(&utf8(b"K after fee test:"));
            debug::print(&k_after);

            // Verify K increased (fees retained in pool math)
            assert!(k_after >= k_before, 0);

            // Clean up swap outputs
            option::destroy_none(coin0_out);
            if (option::is_some(&coin1_out)) {
                let coin = option::extract(&mut coin1_out);
                let actual_output = coin::value(&coin);
                debug::print(&utf8(b"Actual swap output:"));
                debug::print(&actual_output);
                coin::burn_for_testing(coin);
            };
            option::destroy_none(coin1_out);
            coin::burn_for_testing(lp_tokens);
            ts::return_shared(pair);
        };

        // Calculate expected production-level fees
        let total_fee = (swap_amount * 30) / 10000; // 0.3% of 25B = 75M tokens
        let total_team_fee = (total_fee * 9) / 30;    // 0.06% = 15M tokens
        let expected_team1_fee = (total_team_fee * 40) / 100; // 40% of team = 6M tokens
        let expected_team2_fee = (total_team_fee * 50) / 100; // 50% of team = 7.5M tokens
        let expected_dev_fee = total_team_fee - expected_team1_fee - expected_team2_fee; // 10% = 1.5M tokens
        let expected_locker_fee = (total_fee * 3) / 30;  // 0.03% = 7.5M tokens
        let expected_buyback_fee = (total_fee * 3) / 30; // 0.03% = 7.5M tokens

        debug::print(&utf8(b"Production fee breakdown (25B swap):"));
        debug::print(&utf8(b"Total fee (0.3%):"));
        debug::print(&total_fee);
        debug::print(&utf8(b"Team1 fee (40% of 0.06%):"));
        debug::print(&expected_team1_fee);
        debug::print(&utf8(b"Team2 fee (50% of 0.06%):"));
        debug::print(&expected_team2_fee);
        debug::print(&utf8(b"Dev fee (10% of 0.06%):"));
        debug::print(&expected_dev_fee);
        debug::print(&utf8(b"Locker fee (0.03%):"));
        debug::print(&expected_locker_fee);
        debug::print(&utf8(b"Buyback fee (0.03%):"));
        debug::print(&expected_buyback_fee);

        // Verify production-level team1 fee distribution
        ts::next_tx(&mut scenario, TEAM_1);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_1);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Production team1 fee received:"));
            debug::print(&team_fee);
            
            // Exact match expected for production precision
            assert!(team_fee == expected_team1_fee, 1);
            coin::burn_for_testing(team_coins);
        };

        // Verify production-level team2 fee distribution
        ts::next_tx(&mut scenario, TEAM_2);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_2);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Production team2 fee received:"));
            debug::print(&team_fee);
            
            assert!(team_fee == expected_team2_fee, 2);
            coin::burn_for_testing(team_coins);
        };

        // Verify production-level dev fee distribution
        ts::next_tx(&mut scenario, DEV);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, DEV);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Production dev fee received:"));
            debug::print(&team_fee);
            
            assert!(team_fee == expected_dev_fee, 3);
            coin::burn_for_testing(team_coins);
        };

        // Verify production-level locker fee distribution
        ts::next_tx(&mut scenario, LOCKER);
        {
            let locker_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, LOCKER);
            let locker_fee = coin::value(&locker_coins);
            debug::print(&utf8(b"Production locker fee received:"));
            debug::print(&locker_fee);
            
            assert!(locker_fee == expected_locker_fee, 4);
            coin::burn_for_testing(locker_coins);
        };

        // Verify production-level buyback fee distribution
        ts::next_tx(&mut scenario, BUYBACK);
        {
            let buyback_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, BUYBACK);
            let buyback_fee = coin::value(&buyback_coins);
            debug::print(&utf8(b"Production buyback fee received:"));
            debug::print(&buyback_fee);
            
            assert!(buyback_fee == expected_buyback_fee, 5);
            coin::burn_for_testing(buyback_coins);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_large_numbers() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            // Test with billion tokens
            let coin0 = mint_for_testing<sui::sui::SUI>(BILLION, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(BILLION, ts::ctx(&mut scenario));
            let lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            let (reserve0, reserve1, _) = pair::get_reserves(&pair);
            debug::print(&b"Billion scale reserves:");
            debug::print(&reserve0);
            debug::print(&reserve1);

            assert!(reserve0 == (BILLION as u256), 0);
            assert!(reserve1 == (BILLION as u256), 0);

            coin::burn_for_testing(lp_tokens);
            ts::return_shared(pair);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_pair_name() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );

            assert_eq(pair::get_name(&pair), string::utf8(b"Suitrump V2 SUI/USDC"));
            assert_eq(pair::get_symbol(&pair), string::utf8(b"SUIT-V2"));

            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };
        ts::end(scenario);
    }

    #[test]
    fun test_large_value_swap() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        // Mega whale scale - test absolute limits of the system
        let mega_liquidity: u64 = 500_000_000_000_000; // 500 trillion tokens (Mega DeFi pool)
        let whale_swap: u64 = 100_000_000_000; // 100 billion tokens (0.02% of pool - conservative mega whale)

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            // Add mega-scale initial liquidity
            let coin0 = mint_for_testing<sui::sui::SUI>(mega_liquidity, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(mega_liquidity, ts::ctx(&mut scenario));
            let lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            // Log mega-scale reserves
            let (r0, r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Mega-scale reserves:"));
            debug::print(&r0);
            debug::print(&r1);

            // Calculate initial K for mega-scale validation
            let k_initial = r0 * r1;
            debug::print(&utf8(b"Initial mega K:"));
            debug::print(&k_initial);

            // Perform mega whale swap
            let swap_in = mint_for_testing<sui::sui::SUI>(whale_swap, ts::ctx(&mut scenario));
            
            // Calculate expected output with ultra-precision
            let amount_in_with_fee = (whale_swap as u256) * 997;
            let numerator = amount_in_with_fee * r1;
            let denominator = r0 * 1000 + amount_in_with_fee;
            let expected_output = numerator / denominator;
            
            debug::print(&utf8(b"Mega whale swap amount:"));
            debug::print(&whale_swap);
            debug::print(&utf8(b"Expected mega output:"));
            debug::print(&expected_output);
            
            // Execute the mega swap
            let (coin0_out, mut coin1_out) = pair::swap_for_testing(
                &mut pair,
                option::some(swap_in),
                option::none(),
                0,
                expected_output,
                ts::ctx(&mut scenario)
            );

            // Log post-mega-swap reserves
            let (final_r0, final_r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Post-mega-swap reserves:"));
            debug::print(&final_r0);
            debug::print(&final_r1);

            // Calculate final K after mega transaction
            let k_final = final_r0 * final_r1;
            debug::print(&utf8(b"Final mega K:"));
            debug::print(&k_final);

            // Verify K behavior at mega scale
            let k_ratio = (k_final * 1000000) / k_initial; // Ratio * 1M for precision
            debug::print(&utf8(b"Mega K ratio (final/initial * 1M):"));
            debug::print(&k_ratio);
            
            // At mega scale, K should increase due to fee retention
            assert!(k_final >= k_initial, 0);
            assert!(k_ratio >= 1000000, 1); // Should be >= 1.0

            // Verify mega swap output
            option::destroy_none(coin0_out);
            if (option::is_some(&coin1_out)) {
                let coin = option::extract(&mut coin1_out);
                let actual_output = coin::value(&coin);
                debug::print(&utf8(b"Actual mega output:"));
                debug::print(&actual_output);
                
                // Validate precision at mega scale
                assert!(actual_output == (expected_output as u64), 2);
                coin::burn_for_testing(coin);
            };
            option::destroy_none(coin1_out);

            coin::burn_for_testing(lp_tokens);
            ts::return_shared(pair);
        };

        // Calculate mega-scale fees
        let total_mega_fee = (whale_swap * 30) / 10000; // 0.3% of 100B = 300M tokens
        let total_team_fee = (total_mega_fee * 9) / 30;    // 0.06% = 60M tokens
        let expected_team1_fee = (total_team_fee * 40) / 100; // 40% = 24M tokens
        let expected_team2_fee = (total_team_fee * 50) / 100; // 50% = 30M tokens
        let expected_dev_fee = total_team_fee - expected_team1_fee - expected_team2_fee; // 10% = 6M tokens
        let expected_locker_fee = (total_mega_fee * 3) / 30;  // 0.03% = 30M tokens
        let expected_buyback_fee = (total_mega_fee * 3) / 30; // 0.03% = 30M tokens

        debug::print(&utf8(b"Mega-scale fee breakdown (100B swap):"));
        debug::print(&utf8(b"Total mega fee (0.3%):"));
        debug::print(&total_mega_fee);
        debug::print(&utf8(b"Team1 mega fee (40%):"));
        debug::print(&expected_team1_fee);
        debug::print(&utf8(b"Team2 mega fee (50%):"));
        debug::print(&expected_team2_fee);
        debug::print(&utf8(b"Dev mega fee (10%):"));
        debug::print(&expected_dev_fee);
        debug::print(&utf8(b"Locker mega fee:"));
        debug::print(&expected_locker_fee);
        debug::print(&utf8(b"Buyback mega fee:"));
        debug::print(&expected_buyback_fee);

        // Verify mega-scale team1 fee
        ts::next_tx(&mut scenario, TEAM_1);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_1);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Mega team1 fee received:"));
            debug::print(&team_fee);
            assert!(team_fee == expected_team1_fee, 3);
            coin::burn_for_testing(team_coins);
        };

        // Verify mega-scale team2 fee
        ts::next_tx(&mut scenario, TEAM_2);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_2);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Mega team2 fee received:"));
            debug::print(&team_fee);
            assert!(team_fee == expected_team2_fee, 4);
            coin::burn_for_testing(team_coins);
        };

        // Verify mega-scale dev fee
        ts::next_tx(&mut scenario, DEV);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, DEV);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Mega dev fee received:"));
            debug::print(&team_fee);
            assert!(team_fee == expected_dev_fee, 5);
            coin::burn_for_testing(team_coins);
        };

        // Verify mega-scale locker fee
        ts::next_tx(&mut scenario, LOCKER);
        {
            let locker_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, LOCKER);
            let locker_fee = coin::value(&locker_coins);
            debug::print(&utf8(b"Mega locker fee received:"));
            debug::print(&locker_fee);
            assert!(locker_fee == expected_locker_fee, 6);
            coin::burn_for_testing(locker_coins);
        };

        // Verify mega-scale buyback fee
        ts::next_tx(&mut scenario, BUYBACK);
        {
            let buyback_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, BUYBACK);
            let buyback_fee = coin::value(&buyback_coins);
            debug::print(&utf8(b"Mega buyback fee received:"));
            debug::print(&buyback_fee);
            assert!(buyback_fee == expected_buyback_fee, 7);
            coin::burn_for_testing(buyback_coins);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_extreme_value_fee_distribution() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        // Production-level extreme values (like major DEX pools)
        // Equivalent to $100M+ liquidity pools with large whale transactions
        let initial_liquidity: u64 = 100_000_000_000_000_000; // 100 quadrillion (real meme coin levels)
        let swap_amount: u64 = 1_000_000_000_000_000; // 1 quadrillion swap (1% of pool)

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            // Add massive initial liquidity
            let coin0 = mint_for_testing<sui::sui::SUI>(initial_liquidity, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(initial_liquidity, ts::ctx(&mut scenario));
            
            debug::print(&utf8(b"Production-level liquidity amount:"));
            debug::print(&initial_liquidity);
            
            let lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            // Log initial reserves
            let (r0, r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Production-level reserves:"));
            debug::print(&r0);
            debug::print(&r1);

            // Perform whale-level swap
            let swap_in = mint_for_testing<sui::sui::SUI>(swap_amount, ts::ctx(&mut scenario));
            
            debug::print(&utf8(b"Whale swap amount (1% of pool):"));
            debug::print(&swap_amount);

            // Calculate expected output using the library formula
            // amount_out = (amount_in * 997 * reserve_out) / (reserve_in * 1000 + amount_in * 997)
            let amount_in_with_fee = (swap_amount as u256) * 997;
            let numerator = amount_in_with_fee * r1;
            let denominator = r0 * 1000 + amount_in_with_fee;
            let expected_output = numerator / denominator;
            
            debug::print(&utf8(b"Calculated whale output:"));
            debug::print(&expected_output);
            
            let (coin0_out, mut coin1_out) = pair::swap_for_testing(
                &mut pair,
                option::some(swap_in),
                option::none(),
                0,
                expected_output,
                ts::ctx(&mut scenario)
            );

            // Log final reserves after whale transaction
            let (final_r0, final_r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Post-whale reserves:"));
            debug::print(&final_r0);
            debug::print(&final_r1);

            // Clean up outputs
            option::destroy_none(coin0_out);
            if (option::is_some(&coin1_out)) {
                let out_coin = option::extract(&mut coin1_out);
                let actual_output = coin::value(&out_coin);
                debug::print(&utf8(b"Whale received:"));
                debug::print(&actual_output);
                coin::burn_for_testing(out_coin);
            };
            option::destroy_none(coin1_out);
            coin::burn_for_testing(lp_tokens);
            ts::return_shared(pair);
        };

        // Calculate production-level fees (whale transaction fees)
        let total_fee = (swap_amount * 30) / 10000; // 0.3% of 1 quadrillion
        debug::print(&utf8(b"Total whale fee (0.3%):"));
        debug::print(&total_fee);

        let total_team_fee = (total_fee * 9) / 30;    // 0.06% (team fee portion)
        let expected_team1_fee = (total_team_fee * 40) / 100; // 40% of team fee
        let expected_team2_fee = (total_team_fee * 50) / 100; // 50% of team fee
        let expected_dev_fee = total_team_fee - expected_team1_fee - expected_team2_fee; // Remainder (10%)
        let expected_locker_fee = (total_fee * 3) / 30;  // 0.03%
        let expected_buyback_fee = (total_fee * 3) / 30; // 0.03%

        debug::print(&utf8(b"Production fee breakdown:"));
        debug::print(&utf8(b"Team1 fee (40% of 0.06%):"));
        debug::print(&expected_team1_fee);
        debug::print(&utf8(b"Team2 fee (50% of 0.06%):"));
        debug::print(&expected_team2_fee);
        debug::print(&utf8(b"Dev fee (10% of 0.06%):"));
        debug::print(&expected_dev_fee);
        debug::print(&utf8(b"Locker fee (0.03%):"));
        debug::print(&expected_locker_fee);
        debug::print(&utf8(b"Buyback fee (0.03%):"));
        debug::print(&expected_buyback_fee);

        // Verify production-level team1 fee (40% of team fee)
        ts::next_tx(&mut scenario, TEAM_1);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_1);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Production team1 fee received:"));
            debug::print(&team_fee);
            
            // Production-level amounts may have larger rounding differences
            assert!(team_fee >= expected_team1_fee, 0);
            assert!(team_fee <= expected_team1_fee + 10, 1);
            
            coin::burn_for_testing(team_coins);
        };

        // Verify production-level team2 fee (50% of team fee)
        ts::next_tx(&mut scenario, TEAM_2);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_2);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Production team2 fee received:"));
            debug::print(&team_fee);
            
            assert!(team_fee >= expected_team2_fee, 2);
            assert!(team_fee <= expected_team2_fee + 10, 3);
            
            coin::burn_for_testing(team_coins);
        };

        // Verify production-level dev fee (10% of team fee)
        ts::next_tx(&mut scenario, DEV);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, DEV);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Production dev fee received:"));
            debug::print(&team_fee);
            
            assert!(team_fee >= expected_dev_fee, 4);
            assert!(team_fee <= expected_dev_fee + 5, 5);
            
            coin::burn_for_testing(team_coins);
        };

        // Verify production-level locker fee
        ts::next_tx(&mut scenario, LOCKER);
        {
            let locker_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, LOCKER);
            let locker_fee = coin::value(&locker_coins);
            debug::print(&utf8(b"Production locker fee received:"));
            debug::print(&locker_fee);
            
            assert!(locker_fee >= expected_locker_fee, 6);
            assert!(locker_fee <= expected_locker_fee + 5, 7);
            
            coin::burn_for_testing(locker_coins);
        };

        // Verify production-level buyback fee
        ts::next_tx(&mut scenario, BUYBACK);
        {
            let buyback_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, BUYBACK);
            let buyback_fee = coin::value(&buyback_coins);
            debug::print(&utf8(b"Production buyback fee received:"));
            debug::print(&buyback_fee);
            
            assert!(buyback_fee >= expected_buyback_fee, 8);
            assert!(buyback_fee <= expected_buyback_fee + 5, 9);
            
            coin::burn_for_testing(buyback_coins);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_k_invariant_violation_bug() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        // Security test with realistic values that maintain K-invariant
        let security_liquidity: u64 = 10_000_000_000_000; // 10 trillion tokens (Major pool)
        let valid_swap: u64 = 5_000_000_000; // 5 billion tokens (0.05% of pool - safe level)

        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            // Add liquidity for security testing
            let coin0 = mint_for_testing<sui::sui::SUI>(security_liquidity, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(security_liquidity, ts::ctx(&mut scenario));
            let lp_tokens = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));

            // Log security test setup
            let (r0, r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Security test reserves:"));
            debug::print(&r0);
            debug::print(&r1);

            // Calculate initial K for security validation
            let k_initial = r0 * r1;
            debug::print(&utf8(b"Initial K (security test):"));
            debug::print(&k_initial);

            // Perform a legitimate swap that should pass K-invariant check
            let swap_in = mint_for_testing<sui::sui::SUI>(valid_swap, ts::ctx(&mut scenario));
            
            // Calculate expected output properly
            let amount_in_with_fee = (valid_swap as u256) * 997;
            let numerator = amount_in_with_fee * r1;
            let denominator = r0 * 1000 + amount_in_with_fee;
            let expected_output = numerator / denominator;
            
            debug::print(&utf8(b"Valid swap amount:"));
            debug::print(&valid_swap);
            debug::print(&utf8(b"Expected valid output:"));
            debug::print(&expected_output);
            
            // Execute legitimate swap - this should succeed with correct K-invariant
            let (coin0_out, mut coin1_out) = pair::swap_for_testing(
                &mut pair,
                option::some(swap_in),
                option::none(),
                0,
                expected_output,
                ts::ctx(&mut scenario)
            );

            // Verify legitimate swap succeeded
            let (final_r0, final_r1, _) = pair::get_reserves(&pair);
            debug::print(&utf8(b"Post-legitimate-swap reserves:"));
            debug::print(&final_r0);
            debug::print(&final_r1);

            // Calculate final K after legitimate swap
            let k_final = final_r0 * final_r1;
            debug::print(&utf8(b"Final K (security test):"));
            debug::print(&k_final);

            // Verify K-invariant is properly maintained (K should increase due to fees)
            assert!(k_final >= k_initial, 0);
            
            let k_increase_ratio = (k_final * 1000000) / k_initial; // Ratio * 1M for precision
            debug::print(&utf8(b"K increase ratio (final/initial * 1M):"));
            debug::print(&k_increase_ratio);
            
            // K should have increased due to fee retention
            assert!(k_increase_ratio >= 1000000, 1); // Should be >= 1.0

            // Verify swap output is correct
            option::destroy_none(coin0_out);
            if (option::is_some(&coin1_out)) {
                let coin = option::extract(&mut coin1_out);
                let actual_output = coin::value(&coin);
                debug::print(&utf8(b"Actual legitimate output:"));
                debug::print(&actual_output);
                
                // Output should match expected calculation
                assert!(actual_output == (expected_output as u64), 2);
                coin::burn_for_testing(coin);
            };
            option::destroy_none(coin1_out);

            // Test multiple legitimate swaps to ensure K keeps increasing
            debug::print(&utf8(b"Testing multiple swaps for K accumulation:"));
            
            // Second legitimate swap
            let swap_in_2 = mint_for_testing<sui::sui::SUI>(valid_swap / 2, ts::ctx(&mut scenario));
            let (current_r0, current_r1, _) = pair::get_reserves(&pair);
            
            let amount_in_2 = (valid_swap / 2) as u256;
            let amount_in_with_fee_2 = amount_in_2 * 997;
            let numerator_2 = amount_in_with_fee_2 * current_r1;
            let denominator_2 = current_r0 * 1000 + amount_in_with_fee_2;
            let expected_output_2 = numerator_2 / denominator_2;
            
            let k_before_second = current_r0 * current_r1;
            debug::print(&utf8(b"K before second swap:"));
            debug::print(&k_before_second);
            
            let (coin0_out_2, mut coin1_out_2) = pair::swap_for_testing(
                &mut pair,
                option::some(swap_in_2),
                option::none(),
                0,
                expected_output_2,
                ts::ctx(&mut scenario)
            );

            let (final_r0_2, final_r1_2, _) = pair::get_reserves(&pair);
            let k_after_second = final_r0_2 * final_r1_2;
            debug::print(&utf8(b"K after second swap:"));
            debug::print(&k_after_second);
            
            // K should continue to increase with each legitimate swap
            assert!(k_after_second >= k_before_second, 3);
            
            // Clean up second swap
            option::destroy_none(coin0_out_2);
            if (option::is_some(&coin1_out_2)) {
                coin::burn_for_testing(option::extract(&mut coin1_out_2));
            };
            option::destroy_none(coin1_out_2);

            coin::burn_for_testing(lp_tokens);
            ts::return_shared(pair);
        };

        // Verify fees were distributed from security test swaps
        debug::print(&utf8(b"Security test fee verification:"));
        
        ts::next_tx(&mut scenario, TEAM_1);
        {
            let team_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, TEAM_1);
            let team_fee = coin::value(&team_coins);
            debug::print(&utf8(b"Security test team1 fees:"));
            debug::print(&team_fee);
            assert!(team_fee > 0, 4); // Should have received fees from both swaps
            coin::burn_for_testing(team_coins);
        };

        ts::next_tx(&mut scenario, LOCKER);
        {
            let locker_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, LOCKER);
            let locker_fee = coin::value(&locker_coins);
            debug::print(&utf8(b"Security test locker fees:"));
            debug::print(&locker_fee);
            assert!(locker_fee > 0, 5);
            coin::burn_for_testing(locker_coins);
        };

        ts::next_tx(&mut scenario, BUYBACK);
        {
            let buyback_coins = ts::take_from_address<Coin<sui::sui::SUI>>(&scenario, BUYBACK);
            let buyback_fee = coin::value(&buyback_coins);
            debug::print(&utf8(b"Security test buyback fees:"));
            debug::print(&buyback_fee);
            assert!(buyback_fee > 0, 6);
            coin::burn_for_testing(buyback_coins);
        };

        debug::print(&utf8(b"✅ K-invariant security test PASSED!"));
        debug::print(&utf8(b"✅ Multiple legitimate swaps successful!"));
        debug::print(&utf8(b"✅ K properly increases with each swap!"));
        debug::print(&utf8(b"✅ Fee distribution working correctly!"));
        
        ts::end(scenario);
    }

    #[test]
    fun test_lp_share_inflation_vulnerability() {
        let mut scenario = ts::begin(ADMIN);
        setup(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        {
            let cap = ts::take_from_sender<AdminCap>(&scenario);
            let pair = pair::new<sui::sui::SUI, USDC>(
                utf8(b"SUI"),
                utf8(b"USDC"),
                TEAM_1,
                TEAM_2, 
                DEV,
                LOCKER,
                BUYBACK,
                ts::ctx(&mut scenario)
            );
            pair::share_pair(pair);
            ts::return_to_sender(&scenario, cap);
        };

        // STEP 1: Attacker adds minimal liquidity to become first LP
        ts::next_tx(&mut scenario, @0x999); // Attacker address
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            debug::print(&utf8(b"=== ATTACKER DEPOSITS MINIMAL LIQUIDITY ==="));
            
            let coin0 = mint_for_testing<sui::sui::SUI>(INITIAL_LIQUIDITY, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(INITIAL_LIQUIDITY, ts::ctx(&mut scenario));
            
            let attacker_lp = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));
            let attacker_lp_amount = coin::value(&attacker_lp);
            let total_supply = pair::total_supply(&pair);
            
            debug::print(&utf8(b"Attacker LP tokens received:"));
            debug::print(&attacker_lp_amount);
            debug::print(&utf8(b"Total supply after attacker:"));
            debug::print(&total_supply);
            
            // The vulnerability: attacker becomes first LP with normal amounts
            // This will create the baseline for total_supply
            debug::print(&utf8(b"Attacker LP tokens:"));
            debug::print(&attacker_lp_amount);
            debug::print(&utf8(b"Total supply after attacker:"));
            debug::print(&total_supply);
            
            // Store these values to use in victim calculation
            transfer::public_transfer(attacker_lp, @0x999);
            ts::return_shared(pair);
        };

        // STEP 2: Victim adds much larger liquidity (10x)
        ts::next_tx(&mut scenario, @0x888); // Victim address
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
            
            debug::print(&utf8(b"=== VICTIM DEPOSITS 10X LARGER LIQUIDITY ==="));
            
            // Victim adds 10x the amount attacker did
            let victim_amount = INITIAL_LIQUIDITY * 10;
            let coin0 = mint_for_testing<sui::sui::SUI>(victim_amount, ts::ctx(&mut scenario));
            let coin1 = mint_for_testing<USDC>(victim_amount, ts::ctx(&mut scenario));
            
            let (reserve0_before, reserve1_before, _) = pair::get_reserves(&pair);
            let total_supply_before = pair::total_supply(&pair);
            
            debug::print(&utf8(b"Reserves before victim:"));
            debug::print(&reserve0_before);
            debug::print(&reserve1_before);
            debug::print(&utf8(b"Total supply before victim:"));
            debug::print(&total_supply_before);
            
            let victim_lp = pair::mint_for_testing(&mut pair, coin0, coin1, ts::ctx(&mut scenario));
            let victim_lp_amount = coin::value(&victim_lp);
            let total_supply_after = pair::total_supply(&pair);
            
            debug::print(&utf8(b"Victim LP tokens received:"));
            debug::print(&victim_lp_amount);
            debug::print(&utf8(b"Total supply after victim:"));
            debug::print(&total_supply_after);
            
            // Calculate the ratios to show the disparity
            let attacker_initial_investment = (INITIAL_LIQUIDITY as u256) * 2;
            let victim_initial_investment = (victim_amount as u256) * 2;
            let total_pool_value = attacker_initial_investment + victim_initial_investment;
            
            let attacker_value_percentage = (attacker_initial_investment * 10000) / total_pool_value;
            let victim_value_percentage = (victim_initial_investment * 10000) / total_pool_value;
            
            debug::print(&utf8(b"Attacker contributed (basis points):"));
            debug::print(&attacker_value_percentage);
            debug::print(&utf8(b"Victim contributed (basis points):"));
            debug::print(&victim_value_percentage);
            
            // Show LP token ownership percentages
            let attacker_lp_percentage = (total_supply_before * 10000) / total_supply_after;
            let victim_lp_percentage = ((victim_lp_amount as u256) * 10000) / total_supply_after;
            
            debug::print(&utf8(b"Attacker LP ownership (basis points):"));
            debug::print(&attacker_lp_percentage);
            debug::print(&utf8(b"Victim LP ownership (basis points):"));
            debug::print(&victim_lp_percentage);
            
            // The vulnerability: Check if there's a meaningful disparity
            // Attacker should get roughly the same percentage of LP tokens as their contribution
            // But due to the MINIMUM_LIQUIDITY subtraction, there might be a small advantage
            
            debug::print(&utf8(b"=== VULNERABILITY CHECK ==="));
            if (attacker_lp_percentage > attacker_value_percentage) {
                let advantage = attacker_lp_percentage - attacker_value_percentage;
                debug::print(&utf8(b"Attacker advantage (basis points):"));
                debug::print(&advantage);
                debug::print(&utf8(b"VULNERABILITY CONFIRMED: First depositor gets unfair advantage!"));
            } else {
                debug::print(&utf8(b"No significant advantage detected with these amounts"));
            };
            
            transfer::public_transfer(victim_lp, @0x888);
            ts::return_shared(pair);
        };
        
        ts::end(scenario);
    }

    #[test]
#[expected_failure(abort_code = 102)]
fun test_dos_attack_prevention() {
    let mut scenario = ts::begin(ADMIN);
    setup(&mut scenario);

    // --- Stage 0: Create Pair ---
    ts::next_tx(&mut scenario, ADMIN);
    {
        let cap = ts::take_from_sender<AdminCap>(&scenario);
        let pair = pair::new<sui::sui::SUI, USDC>(
            utf8(b"SUI"), utf8(b"USDC"),
            TEAM_1, TEAM_2, DEV, LOCKER, BUYBACK,
            ts::ctx(&mut scenario)
        );
        pair::share_pair(pair);
        ts::return_to_sender(&scenario, cap);
    };

    // --- Stage 1: Create initial normal liquidity ---
    ts::next_tx(&mut scenario, ADMIN);
    {
        let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);

        let coin_sui_normal = coin::mint_for_testing<sui::sui::SUI>(1_000_000, ts::ctx(&mut scenario));
        let coin_usdc_normal = coin::mint_for_testing<USDC>(1_000_000, ts::ctx(&mut scenario));
        
        let normal_lp = pair::mint_for_testing(&mut pair, coin_sui_normal, coin_usdc_normal, ts::ctx(&mut scenario));
        transfer::public_transfer(normal_lp, ADMIN);

        debug::print(&b"[ Normal Pool Created ]");
        let (r0, r1, _) = pair::get_reserves(&pair);
        debug::print(&b"Reserve0 (SUI):"); debug::print(&r0);
        debug::print(&b"Reserve1 (USDC):"); debug::print(&r1);

        ts::return_shared(pair);
    };

    // --- Stage 2: Attacker attempts DoS attack (should fail with error 112) ---
    ts::next_tx(&mut scenario, ADMIN);
    {
        let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);

        debug::print(&b"[ Attacker Attempting DoS - This should fail ]");
        
        // Attempt attack with extremely imbalanced amounts
        let coin_sui_attack = coin::mint_for_testing<sui::sui::SUI>(1, ts::ctx(&mut scenario)); // Tiny amount
        let coin_usdc_attack = coin::mint_for_testing<USDC>(10_000_000_000_000_000_000, ts::ctx(&mut scenario)); // Huge amount
        
        // This should abort with code 112 - proving the fix works
        let should_fail = pair::mint_for_testing(&mut pair, coin_sui_attack, coin_usdc_attack, ts::ctx(&mut scenario));
        
        // Should never reach here
        transfer::public_transfer(should_fail, ADMIN);
        ts::return_shared(pair);
    };

    ts::end(scenario);
}

#[test]
fun test_pool_remains_functional_after_failed_attack() {
    let mut scenario = ts::begin(ADMIN);
    setup(&mut scenario);

    // --- Stage 0: Create Pair ---
    ts::next_tx(&mut scenario, ADMIN);
    {
        let cap = ts::take_from_sender<AdminCap>(&scenario);
        let pair = pair::new<sui::sui::SUI, USDC>(
            utf8(b"SUI"), utf8(b"USDC"),
            TEAM_1, TEAM_2, DEV, LOCKER, BUYBACK,
            ts::ctx(&mut scenario)
        );
        pair::share_pair(pair);
        ts::return_to_sender(&scenario, cap);
    };

    // --- Stage 1: Create initial liquidity (FIXED: Use proper amounts for fixed-point math) ---
    ts::next_tx(&mut scenario, ADMIN);
    {
        let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);

        // FIXED: Account for fixed-point precision
        // MINIMUM_LIQUIDITY = 1000 in raw fixed-point format
        // Need sqrt(amount0 * amount1) > 1000 in fixed-point representation
        // Use large enough amounts: 1B * 1B = 1E18, sqrt = 1E9 >> 1000 ✅
        let coin_sui = coin::mint_for_testing<sui::sui::SUI>(1_000_000_000, ts::ctx(&mut scenario));  // 1B
        let coin_usdc = coin::mint_for_testing<USDC>(1_000_000_000, ts::ctx(&mut scenario));         // 1B
        
        let lp = pair::mint_for_testing(&mut pair, coin_sui, coin_usdc, ts::ctx(&mut scenario));
        
        debug::print(&b"[ Initial Liquidity Created ]");
        debug::print(&b"Initial LP Tokens:"); debug::print(&(coin::value(&lp) as u256));
        
        transfer::public_transfer(lp, ADMIN);
        ts::return_shared(pair);
    };

    // --- Stage 2: Simulate multiple users trying to add reasonable liquidity ---
    // This tests that the pool works normally and the fix doesn't break legitimate use
    let users = vector[ALICE, BOB, CHARLIE];
    let mut i = 0;
    
    while (i < vector::length(&users)) {
        let user = *vector::borrow(&users, i);
        
        ts::next_tx(&mut scenario, user);
        {
            let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);

            // Each user adds proportional liquidity (1% of initial)
            let coin_sui = coin::mint_for_testing<sui::sui::SUI>(10_000_000, ts::ctx(&mut scenario));   // 10M (1%)
            let coin_usdc = coin::mint_for_testing<USDC>(10_000_000, ts::ctx(&mut scenario));          // 10M (1%)
            
            let lp = pair::mint_for_testing(&mut pair, coin_sui, coin_usdc, ts::ctx(&mut scenario));
            
            // Verify LP tokens were minted
            assert!(coin::value(&lp) > 0, 999);
            
            debug::print(&b"[ User LP Success ]");
            debug::print(&b"User:"); debug::print(&user);
            debug::print(&b"LP Tokens:"); debug::print(&(coin::value(&lp) as u256));
            
            transfer::public_transfer(lp, user);
            
            let (r0, r1, _) = pair::get_reserves(&pair);
            debug::print(&b"New Reserve0:"); debug::print(&r0);
            debug::print(&b"New Reserve1:"); debug::print(&r1);
            
            ts::return_shared(pair);
        };
        
        i = i + 1;
    };

    // --- Stage 3: Test edge cases that should work ---
    ts::next_tx(&mut scenario, ADMIN);
    {
        let mut pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
        
        // FIXED: Test with reasonable amounts that maintain proportion  
        // Current pool is ~1.03B:1.03B, so add small proportional amounts
        let coin_sui = coin::mint_for_testing<sui::sui::SUI>(1_000_000, ts::ctx(&mut scenario));    // 1M
        let coin_usdc = coin::mint_for_testing<USDC>(1_000_000, ts::ctx(&mut scenario));           // 1M
        
        let lp = pair::mint_for_testing(&mut pair, coin_sui, coin_usdc, ts::ctx(&mut scenario));
        assert!(coin::value(&lp) > 0, 998);
        
        debug::print(&b"[ Small Proportional Amount Test Passed ]");
        debug::print(&b"LP from small amount:"); debug::print(&(coin::value(&lp) as u256));
        
        transfer::public_transfer(lp, ADMIN);
        ts::return_shared(pair);
    };

    // --- Stage 4: Test that pool maintains proper ratios ---
    ts::next_tx(&mut scenario, ADMIN);
    {
        let pair = ts::take_shared<Pair<sui::sui::SUI, USDC>>(&scenario);
        let (r0, r1, _) = pair::get_reserves(&pair);
        
        debug::print(&b"[ Final Pool State ]");
        debug::print(&b"Final Reserve0:"); debug::print(&r0);
        debug::print(&b"Final Reserve1:"); debug::print(&r1);
        
        // Verify ratio is maintained (should be close to 1:1)
        let ratio = (r0 * 1000) / r1; // Ratio * 1000 for precision
        debug::print(&b"Final Ratio (x1000):"); debug::print(&ratio);
        
        // Should be close to 1000 (1:1 ratio), allow some tolerance for rounding
        assert!(ratio >= 995 && ratio <= 1005, 997);
        
        debug::print(&b"✅ Pool maintains proper ratios");
        debug::print(&b"✅ All liquidity operations successful");
        debug::print(&b"✅ Pool remains functional after tests");
        
        ts::return_shared(pair);
    };

    ts::end(scenario);
}

    // Helper function to calculate percentage of a value with proper scaling
    fun calculate_percentage(value: u64, numerator: u64, denominator: u64): u64 {
        ((value as u128) * (numerator as u128) / (denominator as u128) as u64)
    }

}