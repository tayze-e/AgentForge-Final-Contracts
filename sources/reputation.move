module agentforge::reputation {
    use std::string::{Self, String};
    use sui::event;
    use sui::tx_context::TxContext;
    use agentforge::agent::{Self, Agent};

    // ===== Tier Constants =====

    // Agents start at score 100, gain 10 per completion, lose 5 per failure
    // These thresholds define when an agent earns a higher badge tier
    const TIER_BRONZE: u8 = 0;
    const TIER_SILVER: u8 = 1;
    const TIER_GOLD: u8 = 2;
    const TIER_PLATINUM: u8 = 3;

    const SILVER_THRESHOLD: u64 = 150;
    const GOLD_THRESHOLD: u64 = 200;
    const PLATINUM_THRESHOLD: u64 = 300;

    // ===== Structs =====

    // A ReputationBadge is a Sui object that lives in the agent owner's wallet
    // It updates in place as the agent completes more tasks
    // The frontend displays this to show how trustworthy an agent is
    public struct ReputationBadge has key, store {
        id: sui::object::UID,
        agent_id: address,
        tier: u8,
        tier_name: String,
        reputation_score: u64,
        tasks_completed: u64,
    }

    // ===== Events =====

    public struct BadgeIssued has copy, drop {
        badge_id: address,
        agent_id: address,
        tier_name: String,
    }

    public struct BadgeUpgraded has copy, drop {
        badge_id: address,
        agent_id: address,
        old_tier: u8,
        new_tier: u8,
        new_tier_name: String,
    }

    // ===== Internal Helpers =====

    // Calculates what tier an agent deserves based on their score
    // Private function — only callable within this module
    fun calculate_tier(score: u64): u8 {
        if (score >= PLATINUM_THRESHOLD) { TIER_PLATINUM }
        else if (score >= GOLD_THRESHOLD) { TIER_GOLD }
        else if (score >= SILVER_THRESHOLD) { TIER_SILVER }
        else { TIER_BRONZE }
    }

    // Converts a tier number into a human-readable name for the frontend
    fun tier_to_name(tier: u8): String {
        if (tier == TIER_PLATINUM) { string::utf8(b"Platinum") }
        else if (tier == TIER_GOLD) { string::utf8(b"Gold") }
        else if (tier == TIER_SILVER) { string::utf8(b"Silver") }
        else { string::utf8(b"Bronze") }
    }

    // ===== Functions =====

    // Issues a brand new badge to an agent
    // Returns the badge — the caller's PTB transfers it to the agent owner's wallet
    // Called after an agent completes their first task
    public fun issue_badge(
        agent: &Agent,
        ctx: &mut TxContext
    ): ReputationBadge {
        let score = agent::get_reputation(agent);
        let tasks = agent::get_tasks_completed(agent);
        let agent_id = agent::get_agent_id(agent);
        let tier = calculate_tier(score);

        let badge_uid = sui::object::new(ctx);
        let badge_id = sui::object::uid_to_address(&badge_uid);

        let badge = ReputationBadge {
            id: badge_uid,
            agent_id,
            tier,
            tier_name: tier_to_name(tier),
            reputation_score: score,
            tasks_completed: tasks,
        };

        event::emit(BadgeIssued {
            badge_id,
            agent_id,
            tier_name: tier_to_name(tier),
        });

        badge
    }

    // Checks if the agent has levelled up and upgrades the badge if so
    // Badges only go up — a bad run cannot downgrade an earned tier
    // Called by the frontend after each task completion
    public fun upgrade_badge(badge: &mut ReputationBadge, agent: &Agent) {
        let score = agent::get_reputation(agent);
        let new_tier = calculate_tier(score);

        if (new_tier > badge.tier) {
            let old_tier = badge.tier;
            badge.tier = new_tier;
            badge.tier_name = tier_to_name(new_tier);
            badge.reputation_score = score;
            badge.tasks_completed = agent::get_tasks_completed(agent);

            event::emit(BadgeUpgraded {
                badge_id: sui::object::uid_to_address(&badge.id),
                agent_id: badge.agent_id,
                old_tier,
                new_tier,
                new_tier_name: tier_to_name(new_tier),
            });
        }
    }

    // ===== Getters =====

    public fun get_tier(badge: &ReputationBadge): u8 { badge.tier }
    public fun get_tier_name(badge: &ReputationBadge): String { badge.tier_name }
    public fun get_score(badge: &ReputationBadge): u64 { badge.reputation_score }
    public fun get_tasks_completed(badge: &ReputationBadge): u64 { badge.tasks_completed }
    public fun get_agent_id(badge: &ReputationBadge): address { badge.agent_id }

    // Returns true if the badge can be upgraded based on current agent score
    public fun can_upgrade(badge: &ReputationBadge, agent: &Agent): bool {
        let score = agent::get_reputation(agent);
        calculate_tier(score) > badge.tier
    }
}