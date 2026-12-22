import { getStorage } from "firebase-admin/storage";
import { defaultApp, fail } from "./common.js";

export type Bucket = ReturnType<ReturnType<typeof getStorage>["bucket"]>;
export const MAX_PHOTO_AGE_MS = 23 * 3_600_000;

export function photoBucket(): Bucket {
  return getStorage(defaultApp()).bucket();
}

/** Only `photos/{own uid}/{plain name}` is accepted. */
export function requireOwnPhoto(value: unknown, uid: string): string {
  if (typeof value !== "string") throw fail("entree_invalide", "Photo manquante.");
  const [folder, owner, name, ...rest] = value.split("/");
  if (folder !== "photos" || owner !== uid || rest.length > 0 || !/^[A-Za-z0-9_-]+(\.[A-Za-z0-9]+)?$/.test(name ?? "")) {
    throw fail("role_requis", "Cette photo n'est pas la tienne.");
  }
  return value;
}

/** Gives the photo to `use`, then deletes it whatever happens. */
export async function withPhoto<T>(
  bucket: Bucket, path: string, use: (image: { mimeType: string; base64: string }) => Promise<T>,
): Promise<T> {
  const file = bucket.file(path);
  try {
    const [exists] = await file.exists();
    if (!exists) throw fail("introuvable", "Photo introuvable. Reprends-la.");
    const [[metadata], [content]] = await Promise.all([file.getMetadata(), file.download()]);
    return await use({ mimeType: metadata.contentType ?? "image/jpeg", base64: content.toString("base64") });
  } finally {
    await file.delete({ ignoreNotFound: true }).catch(() => console.error("photo_non_supprimee"));
  }
}

export async function purgeOldPhotos(bucket: Bucket, now: number = Date.now()): Promise<number> {
  const [files] = await bucket.getFiles({ prefix: "photos/" });
  const old = files.filter((f) => now - Date.parse(String(f.metadata.timeCreated)) > MAX_PHOTO_AGE_MS);
  await Promise.all(old.map((f) => f.delete({ ignoreNotFound: true })));
  return old.length;
}
