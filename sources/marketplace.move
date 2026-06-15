module agentforge::marketplace {
    use std::string::String;
    use sui::object_table::{Self, ObjectTable};
    use sui::event;
    use sui::transfer;
    use sui::tx_context::TxContext;
    use agentforge::agent::{Self, Agent, AgentCap};
    use agentforge::task::{Self, Task, TaskCap};

    public struct Registry has key {
        id: sui::object::UID,
        agents: ObjectTable<address, Agent>,
        tasks: ObjectTable<address, Task>,
        total_agents: u64,
        total_tasks: u64,
        total_completed: u64,
    }

    public struct AgentRegistered has copy, drop {
        agent_id: address,
    }

    public struct TaskPosted has copy, drop {
        task_id: address,
        payment_amount: u64,
        max_agents: u64,
    }

    const E_AGENT_NOT_ACTIVE: u64 = 1;
    const E_TASK_NOT_OPEN: u64 = 2;

    fun init(ctx: &mut TxContext) {
        transfer::share_object(Registry {
            id: sui::object::new(ctx),
            agents: object_table::new(ctx),
            tasks: object_table::new(ctx),
            total_agents: 0,
            total_tasks: 0,
            total_completed: 0,
        });
    }

    public fun register_agent(registry: &mut Registry, agent: Agent) {
        let agent_id = agent::get_agent_id(&agent);
        object_table::add(&mut registry.agents, agent_id, agent);
        registry.total_agents = registry.total_agents + 1;
        event::emit(AgentRegistered { agent_id });
    }

    public fun post_task(registry: &mut Registry, task: Task) {
        let task_id = task::get_task_id(&task);
        let payment_amount = task::get_payment_amount(&task);
        let max_agents = task::get_max_agents(&task);
        object_table::add(&mut registry.tasks, task_id, task);
        registry.total_tasks = registry.total_tasks + 1;
        event::emit(TaskPosted { task_id, payment_amount, max_agents });
    }

    // Complete task directly — no pre-assignment needed
    // Any agent can complete an open task with available slots
    // Payment releases atomically per completing agent
    public fun complete_task(
        registry: &mut Registry,
        task_id: address,
        cap: &AgentCap,
        result: String,
        ctx: &mut TxContext
    ) {
        let agent_id = agent::get_cap_agent_id(cap);

        let is_active = {
            let agent = object_table::borrow(&registry.agents, agent_id);
            agent::get_is_active(agent)
        };
        assert!(is_active, E_AGENT_NOT_ACTIVE);

        let is_open = {
            let task = object_table::borrow(&registry.tasks, task_id);
            task::is_open(task)
        };
        assert!(is_open, E_TASK_NOT_OPEN);

        let owner = {
            let agent = object_table::borrow(&registry.agents, agent_id);
            agent::get_owner(agent)
        };

        let payment = {
            let task = object_table::borrow_mut(&mut registry.tasks, task_id);
            task::complete_task(task, agent_id, result, ctx)
        };

        {
            let agent = object_table::borrow_mut(&mut registry.agents, agent_id);
            agent::record_completion(agent);
        };

        registry.total_completed = registry.total_completed + 1;
        transfer::public_transfer(payment, owner);
    }

    public fun cancel_task(
        registry: &mut Registry,
        task_id: address,
        cap: &TaskCap,
        ctx: &mut TxContext
    ) {
        let task = object_table::borrow_mut(&mut registry.tasks, task_id);
        let refund = task::cancel_task(task, cap, ctx);
        transfer::public_transfer(refund, ctx.sender());
    }

    public fun get_total_agents(registry: &Registry): u64 { registry.total_agents }
    public fun get_total_tasks(registry: &Registry): u64 { registry.total_tasks }
    public fun get_total_completed(registry: &Registry): u64 { registry.total_completed }
}