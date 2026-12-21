import { onSchedule } from "firebase-functions/v2/scheduler";
import { REGION, database } from "./common.js";
import { photoBucket, purgeOldPhotos } from "./photos.js";

export const purgerPhotos = onSchedule({ region: REGION, schedule: "every 1 hours" }, async () => {
  database();
  console.info("photos_purgees", { nb: await purgeOldPhotos(photoBucket()) });
});
