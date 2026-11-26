// Run once with appropriate privileges on a supported MongoDB version.
db.runCommand({
    collMod: "products",
    changeStreamPreAndPostImages: { enabled: true }
});

// Watch the products collection for price updates.
const priceStream = db.products.watch([], {
    fullDocument: "updateLookup",
    fullDocumentBeforeChange: "required"
});

print("Watching product price changes...");

while (priceStream.hasNext()) {
    const event = priceStream.next();

    if (
        event.operationType === "update" &&
        Object.prototype.hasOwnProperty.call(
            event.updateDescription.updatedFields,
            "price"
        )
    ) {
        printjson({
            productId: event.documentKey._id,
            oldPrice: event.fullDocumentBeforeChange.price,
            newPrice: event.fullDocument.price,
            changedAt: new Date()
        });
    }
}
