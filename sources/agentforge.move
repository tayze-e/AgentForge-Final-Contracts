module agentforge::hello {
    use std::string::{Self, String};
    use sui::object::{Self, UID};
    use sui::tx_context::TxContext;

    public struct HelloObject has key, store {
        id: UID,
        message: String,
    }

    public fun create_hello(ctx: &mut TxContext): HelloObject {
        HelloObject {
            id: object::new(ctx),
            message: string::utf8(b"AgentForge is launching on Sui!"),
        }
    }
}