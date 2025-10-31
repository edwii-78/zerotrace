const { onSchedule } = require("firebase-functions/v2/scheduler");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();
const bucket = admin.storage().bucket();

exports.deleteExpiredMessages = onSchedule(
  { schedule: "every 60 minutes", timeZone: "Asia/Kolkata" },
  async () => {
    try {
      const now = Date.now();
      let lastDoc = null;
      let totalDeleted = 0;

      do {
        let query = db.collectionGroup("messages")
          .where("expiryTime", "<=", now)
          .orderBy("expiryTime")
          .limit(100); // Reduced batch size to 100

        if (lastDoc) {
          query = query.startAfter(lastDoc); // Use startAfter() for proper pagination
        }

        const expiredMessages = await query.get();
        if (expiredMessages.empty) break;

        const batch = db.batch();
        const deletePromises = [];

        for (const doc of expiredMessages.docs) {
          const message = doc.data();
          
          if (message.text && isStorageUrl(message.text)) {
            try {
              const filePath = extractFilePath(message.text);
              if (filePath) {
                deletePromises.push(
                  bucket.file(filePath).delete().catch(err => {
                    if (err.code !== 404) console.error(`Error deleting file ${filePath}:`, err);
                  })
                );
              }
            } catch (err) {
              console.error("Error extracting file path:", err);
            }
          }

          batch.delete(doc.ref);
        }

        // Execute deletions
        await Promise.all(deletePromises);
        await batch.commit();

        totalDeleted += expiredMessages.size;
        lastDoc = expiredMessages.docs[expiredMessages.docs.length - 1]; // Set lastDoc for pagination

        console.log(`✅ Deleted ${expiredMessages.size} expired messages, total: ${totalDeleted}`);
        await delay(100); // Added delay to prevent Firestore overload
      } while (lastDoc);

      console.log(`✅ Finished deleting expired messages. Total deleted: ${totalDeleted}`);
      return null;
    } catch (error) {
      console.error("❌ Error deleting expired messages:", error);
      throw error;
    }
  }
);

// Helper function to check if the URL is a Firebase Storage URL
function isStorageUrl(url) {
  return url.startsWith("https://firebasestorage.googleapis.com");
}

// Helper function to extract file path from Firebase Storage URL
function extractFilePath(url) {
  try {
    const match = url.match(/\/o\/(.*?)\?/);
    return match ? decodeURIComponent(match[1]) : null;
  } catch (err) {
    console.error("❌ Error parsing file path:", err);
    return null;
  }
}

// Helper function to introduce delay
function delay(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}
