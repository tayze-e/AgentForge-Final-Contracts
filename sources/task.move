module agentforge::task {
    use std::string::String;

    public struct TaskStatus has copy, drop, store {
        value: u8
    }

    const STATUS_OPEN: u8 = 0;
    const STATUS_COMPLETED: u8 = 2;
    const STATUS_CANCELLED: u8 = 4;

    public struct Task has key, store {
        id: sui::object::UID,
        title: String,
        description: String,
        required_capability: String,
        poster: address,
        max_agents: u64,
        completions_count: u64,
        payment_per_agent: u64,
        completing_agents: vector[],
        payment: sui::balance::Balance<sui::sui::SUI>,
        status: TaskStatus,
        deadline_epoch: u64,
    }

    public struct TaskCap has key, store {
        id: sui::object::UID,
        task_id: address,
    }

    public struct TaskCreated has copy, drop {
        task_id: address,
        title: String,
        description: String,
        poster: address,
        payment_per_agent: u64,
        total_payment: u64,
        required_capability: String,
        max_agents: u64,
    }

    public struct TaskCompleted has copy, drop {
        task_id: address,
        agent_id: address,
        result: String,
        completions_count: u64,
        max_agents: u64,
    }

    public struct TaskCancelled has copy, drop {
        task_id: address,
        poster: address,
    }

    const E_TASK_NOT_OPEN: u64 = 1;
    const E_WRONG_CAP: u64 = 4;
    const E_TASK_NOT_CANCELLABLE: u64 = 5;
    const E_INVALID_MAX_AGENTS: u64 = 6;
    const E_AGENT_ALREADY_COMPLETED: u64 = 7;

    public fun create_task(
        title: String,
        description: String,
        required_capability: String,
        payment_coin: sui::coin::Coin<sui::sui::SUI>,
        deadline_epoch: u64,
        max_agents: u64,
        ctx: &mut sui::tx_context::TxContext
    ): (Task, TaskCap) {
        assert!(max_agents > 0, E_INVALID_MAX_AGENTS);

        let task_uid = sui::object::new(ctx);
        let task_addr = sui::object::uid_to_address(&task_uid);
        let sender = ctx.sender();
        let total_payment = sui::coin::value(&payment_coin);
        let payment_per_agent = total_payment / max_agents;

        let task = Task {
            id: task_uid,
            title,
            description,
            required_capability,
            poster: sender,
            max_agents,
            completions_count: 0,
            payment_per_agent,
            completing_agents: vector::empty(),
            payment: sui::coin::into_balance(payment_coin),
            status: TaskStatus { value: STATUS_OPEN },
            deadline_epoch,
        };

        let cap = TaskCap {
            id: sui::object::new(ctx),
            task_id: task_addr,
        };

        sui::event::emit(TaskCreated {
            task_id: task_addr,
            title: task.title,
            description: task.description,
            poster: sender,
            payment_per_agent,
            total_payment,
            required_capability: task.required_capability,
            max_agents,
        });

        (task, cap)
    }

    public(package) fun complete_task(
        task: &mut Task,
        agent_id: address,
        result: String,
        ctx: &mut sui::tx_context::TxContext
    ): sui::coin::Coin<sui::sui::SUI> {
        assert!(task.status.value == STATUS_OPEN, E_TASK_NOT_OPEN);
        assert!(!vector::contains(&task.completing_agents, &agent_id), E_AGENT_ALREADY_COMPLETED);

        vector::push_back(&mut task.completing_agents, agent_id);
        task.completions_count = task.completions_count + 1;

        if (task.completions_count >= task.max_agents) {
            task.status = TaskStatus { value: STATUS_COMPLETED };
        };

        sui::event::emit(TaskCompleted {
            task_id: sui::object::uid_to_address(&task.id),
            agent_id,
            result,
            completions_count: task.completions_count,
            max_agents: task.max_agents,
        });

        let payout = if (task.completions_count >= task.max_agents) {
            sui::balance::value(&task.payment)
        } else {
            task.payment_per_agent
        };

        sui::coin::from_balance(
            sui::balance::split(&mut task.payment, payout),
            ctx
        )
    }

    public fun cancel_task(
        task: &mut Task,
        cap: &TaskCap,
        ctx: &mut sui::tx_context::TxContext
    ): sui::coin::Coin<sui::sui::SUI> {
        assert!(sui::object::uid_to_address(&task.id) == cap.task_id, E_WRONG_CAP);
        assert!(task.status.value == STATUS_OPEN, E_TASK_NOT_CANCELLABLE);

        task.status = TaskStatus { value: STATUS_CANCELLED };

        sui::event::emit(TaskCancelled {
            task_id: sui::object::uid_to_address(&task.id),
            poster: task.poster,
        });

        let remaining = sui::balance::value(&task.payment);
        sui::coin::from_balance(
            sui::balance::split(&mut task.payment, remaining),
            ctx
        )
    }

    public fun get_title(task: &Task): String { task.title }
    public fun get_poster(task: &Task): address { task.poster }
    public fun get_status(task: &Task): u8 { task.status.value }
    public fun get_payment_amount(task: &Task): u64 { sui::balance::value(&task.payment) }
    public fun get_payment_per_agent(task: &Task): u64 { task.payment_per_agent }
    public fun get_max_agents(task: &Task): u64 { task.max_agents }
    public fun get_completions_count(task: &Task): u64 { task.completions_count }
    public fun get_required_capability(task: &Task): String { task.required_capability }
    public fun is_open(task: &Task): bool { task.status.value == STATUS_OPEN }
    public fun get_task_id(task: &Task): address { sui::object::uid_to_address(&task.id) }
    public fun slots_remaining(task: &Task): u64 { task.max_agents - task.completions_count }
    public fun status_open(): u8 { STATUS_OPEN }
    public fun status_completed(): u8 { STATUS_COMPLETED }
    public fun status_cancelled(): u8 { STATUS_CANCELLED }
}