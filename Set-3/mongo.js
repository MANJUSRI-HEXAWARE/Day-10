const hospitalDb = db.getSiblingDB("HospitalBedCapacityDB");
const wardAlerts = hospitalDb.collection("ward_alerts");

const changeStream = wardAlerts.watch([
    {
        $match: {
            operationType: "insert",
            "fullDocument.severity": "critical"
        }
    }
]);

print("Watching for critical ward alerts...");

try {
    while (true) {
        const change = await changeStream.next();
        const alert = change.fullDocument;

        const ward = alert.ward ?? alert.ward_name ?? alert.ward_id ?? "Unknown";
        const alertTime = alert.alert_time ?? alert.created_at ?? change.wallTime ?? new Date();

        print("\nCRITICAL WARD ALERT");
        print("Ward: " + ward);
        print("Time: " + alertTime);
    }
} finally {
    changeStream.close();
}
