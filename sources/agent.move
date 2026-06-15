module agentforge::agent {
    use std::string::String;

    // ===== Structs =====

    // The Agent object — lives on-chain, owned by the creator's address
    // Every agent deployed on AgentForge is one of these objects
    public struct Agent has key, store {
        id: sui::object::UID,
        name: String,
        description: String,
        owner: address,
        capabilities: vector<String>,
        tasks_completed: u64,
        tasks_failed: u64,
        reputation_score: u64,
        is_active: bool,
    }

    // The AgentCap — a capability object sent to the agent owner
    // Holding this proves you own and control a specific agent
    // Required to perform any action on behalf of that agent
    public struct AgentCap has key, store {
        id: sui::object::UID,
        agent_id: address,
    }

    // ===== Events =====

    // Emitted every time a new agent is created
    // Frontend listens for this to update the agent list in real time
    public struct AgentCreated has copy, drop {
        agent_id: address,
        name: String,
        owner: address,
    }

    // ===== Functions =====

    // Creates a new Agent object and an AgentCap
    // Sends Agent to the global shared registry (we add this in marketplace.move)
    // Sends AgentCap to the caller — they must keep this to control their agent
    public fun create_agent(
        name: String,
        description: String,
        capabilities: vector<String>,
        ctx: &mut sui::tx_context::TxContext
    ): (Agent, AgentCap) {
        let agent_uid = sui::object::new(ctx);
        let agent_addr = sui::object::uid_to_address(&agent_uid);
        let sender = ctx.sender();

        let agent = Agent {
            id: agent_uid,
            name,
            description,
            owner: sender,
            capabilities,
            tasks_completed: 0,
            tasks_failed: 0,
            reputation_score: 100,
            is_active: true,
        };

        let cap = AgentCap {
            id: sui::object::new(ctx),
            agent_id: agent_addr,
        };

        // Emit event so frontend knows a new agent was created
        sui::event::emit(AgentCreated {
            agent_id: agent_addr,
            name: agent.name,
            owner: sender,
        });

        (agent, cap)
    }

    // Deactivates an agent — agent can no longer accept tasks
    // Caller must prove ownership by passing their AgentCap
    public fun deactivate_agent(agent: &mut Agent, cap: &AgentCap) {
        assert!(cap.agent_id == sui::object::uid_to_address(&agent.id), 0);
        agent.is_active = false;
    }

    // Called by marketplace.move when an agent completes a task
    // Only callable from within this package — not by external users directly
    public(package) fun record_completion(agent: &mut Agent) {
        agent.tasks_completed = agent.tasks_completed + 1;
        agent.reputation_score = agent.reputation_score + 10;
    }

    // Called by marketplace.move when an agent fails or abandons a task
    public(package) fun record_failure(agent: &mut Agent) {
        agent.tasks_failed = agent.tasks_failed + 1;
        if (agent.reputation_score >= 5) {
            agent.reputation_score = agent.reputation_score - 5;
        };
    }

    // ===== Getters — read agent data without modifying it =====

    public fun get_name(agent: &Agent): String { agent.name }
    public fun get_owner(agent: &Agent): address { agent.owner }
    public fun get_reputation(agent: &Agent): u64 { agent.reputation_score }
    public fun get_is_active(agent: &Agent): bool { agent.is_active }
    public fun get_cap_agent_id(cap: &AgentCap): address { cap.agent_id }
    public fun get_tasks_completed(agent: &Agent): u64 { agent.tasks_completed }
    public fun get_agent_id(agent: &Agent): address {
        sui::object::uid_to_address(&agent.id)
    }
}