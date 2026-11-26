# Trigger Approach – Short Pitfalls Note

## Two risks

1. **Hidden logic:** Triggers execute automatically and may not be obvious to developers reading the application code. This can make debugging and maintenance harder.
2. **Cascading effects:** One trigger can modify another table and activate additional triggers, creating unexpected chains of updates, performance problems or difficult-to-trace behaviour.

## When application code is better

Application code is often better when price validation depends on external services, user permissions, complex business workflows or needs to return a detailed validation message to the user. Those rules are easier to test, explain and maintain in the application layer.

## This assignment's implementation

The SQL Server trigger is useful for enforcing a database-wide rule that a product's selling price must not be below its cost, regardless of which application performs the update.
