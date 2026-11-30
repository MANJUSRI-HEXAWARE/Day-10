# Trigger Limits and Notes

## SQL Server triggers

- A DML trigger fires once per statement, not once per affected row. Always use the `inserted` and `deleted` tables in a set-based way; do not assume they contain only one row.
- `AFTER` triggers run after the triggering statement passes its constraints. The audit trigger records INSERT, UPDATE and DELETE changes from `account_transaction`.
- The audit table is append-only in this example. Its `INSTEAD OF UPDATE, DELETE` trigger rejects attempts to modify or remove audit rows. Database administrators can still alter or drop objects, so permissions and protected backups are also needed for stronger audit integrity.
- An `INSTEAD OF` trigger replaces the requested operation on its target view or table. The accounts view trigger validates every row in the batch before updating the underlying accounts table.
- If one row in the five-account batch has a negative savings balance, `THROW` raises an error and the statement is rolled back as a whole. The other four changes are not partially applied.

## Nested and recursive triggers

- Nested triggers occur when a trigger's action causes another trigger to fire. SQL Server allows nested AFTER triggers up to 32 levels.
- Recursive triggers occur when a trigger causes itself to fire again, directly or indirectly. Direct recursion is controlled by the database `RECURSIVE_TRIGGERS` setting.
- The server-level `nested triggers` option controls whether AFTER triggers can cascade into other triggers. Disabling it prevents nested AFTER-trigger chains, but does not disable `INSTEAD OF` triggers.
- Use `TRIGGER_NESTLEVEL()` to stop a trigger from continuing when it is called at an unexpected nesting depth. Also avoid updating the same source rows unnecessarily, use a clear condition for changes, and keep trigger actions small.
- The SQL example shows a guarded trigger and demonstrates a nested trigger firing after an update causes an audit-log insert.

## MongoDB change-stream limits

- Change streams require a replica set or a sharded cluster; they do not work on a standalone server.
- The watcher needs permission to use change streams on the database or collection.
- The script filters for `operationType: "insert"` and prints `fullDocument`. It does not print update or delete events.
- The watcher must remain running to receive events. If it stops, it is not continuously monitoring the collection.
- Change streams depend on the replica set oplog. If the resume position becomes older than the available oplog history, the stream cannot resume from that position.
