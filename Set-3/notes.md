# Hospital Bed Capacity Control – Notes

## Trigger behaviour

The capacity trigger runs after INSERT and UPDATE statements on `admission`. It counts rows with `admission_status = 'Admitted'` for each affected ward. If the count is greater than `bed_capacity`, it raises error 51101 using `THROW`. The triggering statement is rolled back, so an invalid admission is not stored.

The trigger checks all affected wards and supports multi-row statements. It also checks both the old and new ward IDs when an admission is moved between wards. `UPDLOCK` and `HOLDLOCK` on the ward rows help serialize concurrent capacity checks for the same ward.

## Audit behaviour

The audit trigger runs after INSERT, UPDATE and DELETE. It reads the `inserted` and `deleted` logical tables and uses a FULL OUTER JOIN to record each affected admission. It stores the operation type, previous and new values, timestamp, and login. The audit insert is part of the same transaction as the admission change, so if the admission statement is rolled back, its audit rows are rolled back too.

The audit table is not tamper-proof against privileged users who can disable triggers, alter database objects, or modify the audit table directly. Restrict permissions and protect backups for stronger audit integrity.

## Multi-row insert result

The test attempts to insert three active admissions into a ward with capacity two. The capacity trigger detects that the resulting occupied-bed count would be three and raises an error. SQL Server rolls back the entire INSERT statement; it does not keep the first two rows and reject only the third. The occupancy query after the test should show zero occupied beds for that ward.

## Constraint, stored procedure, or trigger

- **Constraint:** Best for simple rules that depend on values in the same row, such as `bed_capacity > 0`. A normal CHECK constraint cannot enforce an aggregate count of active admissions across multiple rows.
- **Stored procedure:** Best when the application can be required to perform admissions through one approved database operation. A procedure can validate capacity, manage a transaction, and return a clear result. Table permissions should prevent callers from bypassing the procedure with direct inserts.
- **Trigger:** Best when the rule must apply even if different applications or users issue direct INSERT or UPDATE statements. A trigger enforces the rule automatically, but its effects are less visible to callers and it must handle multi-row operations correctly.

## MongoDB change-stream limits

- Change streams require a replica set or sharded cluster; they are not available on a standalone server.
- The watcher needs permission to watch the collection.
- The pipeline filters for inserted documents whose `severity` is `critical`.
- The watcher must remain running to receive alerts.
- Change streams rely on the replica set oplog. If the required resume position is older than the available oplog history, resuming may not be possible.
