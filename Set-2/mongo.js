const database = db.getSiblingDB("BankAccountGuardDB");
const fraudAlerts = database.collection("fraud_alerts");

const changeStream = fraudAlerts.watch([
    {
        $match: {
            operationType: "insert"
        }
    }
]);

print("Watching for new fraud alerts...");

try {
    while (true) {
        const change = changeStream.tryNext();

        if (change !== null) {
            print("\nNEW FRAUD ALERT");
            printjson(change.fullDocument);
        }
    }
} finally {
    changeStream.close();
}
