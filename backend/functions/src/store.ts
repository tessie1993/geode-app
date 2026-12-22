import { createHash } from "node:crypto";
import type { DocumentReference, Firestore } from "firebase-admin/firestore";
import { INSTALL_ACTIVE_MS, MAX_RECORDED_INSTALLS } from "./config";
import type { PurchaseState } from "./play";

export interface PurchaseRecord {
  state: PurchaseState;
  acknowledged: boolean;
  orderId: string | null;
  firstSeenAtMs: number;
  lastCheckedAtMs: number;
  /** Set by a voided-purchase notification. Final: Play is not asked again for this token. */
  voided: boolean;
  installs: string[];
  /** When each of `installs` last checked in. */
  installSeenAtMs: Record<string, number>;
  installCount: number;
}

export function sha256(value: string): string {
  return createHash("sha256").update(value).digest("hex");
}

// Marks the hash of an install that proved it holds its key. Never a hex digit, so no hash of a
// caller-chosen installId can pass for one.
const PROVEN_INSTALL_PREFIX = "k";

export function provenInstallHash(publicKeyDer: Buffer): string {
  return PROVEN_INSTALL_PREFIX + sha256(publicKeyDer.toString("base64")).slice(0, 32);
}

function isProvenInstall(hash: string): boolean {
  return hash.startsWith(PROVEN_INSTALL_PREFIX);
}

export function purchaseRef(db: Firestore, purchaseToken: string): DocumentReference {
  return db.collection("purchases").doc(sha256(purchaseToken));
}

// The Admin SDK returns Timestamp objects for the Date values written below.
function millis(value: unknown): number {
  if (value instanceof Date) return value.getTime();
  const ts = value as { toMillis?: () => number } | undefined;
  return typeof ts?.toMillis === "function" ? ts.toMillis() : 0;
}

function toRecord(data: Record<string, unknown> | undefined): PurchaseRecord | null {
  if (!data) return null;
  const installs = Array.isArray(data.installs) ? (data.installs as string[]) : [];
  const seenAt = (data.installSeenAt ?? {}) as Record<string, unknown>;
  // Documents written before installs carried a time: none can have been seen after the last check.
  const undated = millis(data.lastCheckedAt) || millis(data.firstSeenAt);
  return {
    state: (data.state as PurchaseState | undefined) ?? "unknown",
    acknowledged: data.acknowledged === true,
    orderId: (data.orderId as string | null | undefined) ?? null,
    firstSeenAtMs: millis(data.firstSeenAt),
    lastCheckedAtMs: millis(data.lastCheckedAt),
    voided: data.voided === true,
    installs,
    installSeenAtMs: Object.fromEntries(installs.map((hash) => [hash, millis(seenAt[hash]) || undated])),
    installCount: typeof data.installCount === "number" ? data.installCount : installs.length,
  };
}

export async function readPurchase(db: Firestore, purchaseToken: string): Promise<PurchaseRecord | null> {
  return toRecord((await purchaseRef(db, purchaseToken).get()).data());
}

export interface PurchaseUpdate {
  state?: PurchaseState;
  acknowledged?: boolean;
  orderId?: string | null;
  checkedAtMs?: number;
  /** When the Play call behind this update began. An answer older than the stored check is dropped. */
  startedAtMs?: number;
  voidedAtMs?: number;
  /** Already hashed. Counted once per purchase, and marked as seen now. */
  installHash?: string;
  /**
   * Above 0: a new install is refused, not recorded, while this many others are in recent use.
   * Only proven installs (`provenInstallHash`) count or get in; an installId the caller made up does neither.
   */
  installCap?: number;
}

export async function writePurchase(
  db: Firestore,
  purchaseToken: string,
  nowMs: number,
  update: PurchaseUpdate,
): Promise<PurchaseRecord & { installRefused: boolean }> {
  const ref = purchaseRef(db, purchaseToken);
  return db.runTransaction(async (tx) => {
    const data: Record<string, unknown> = { ...(await tx.get(ref)).data() };
    const existing = toRecord(Object.keys(data).length > 0 ? data : undefined);
    if (!existing) {
      Object.assign(data, { state: "unknown", acknowledged: false, orderId: null, installs: [], installCount: 0 });
      data.firstSeenAt = new Date(nowMs);
    }
    if (update.voidedAtMs !== undefined) {
      Object.assign(data, { voided: true, voidedAt: new Date(update.voidedAtMs), state: "refunded" });
    }
    const stale = update.startedAtMs !== undefined && (existing?.lastCheckedAtMs ?? 0) > update.startedAtMs;
    if (!stale) {
      if (update.voidedAtMs === undefined && update.state !== undefined && !existing?.voided) data.state = update.state;
      if (update.acknowledged !== undefined) data.acknowledged = update.acknowledged;
      if (update.orderId) data.orderId = update.orderId;
      if (update.checkedAtMs !== undefined) data.lastCheckedAt = new Date(update.checkedAtMs);
    }
    const seenAtMs = existing?.installSeenAtMs ?? {};
    // A reinstall gets a new id, so one that stopped checking in gives its slot back.
    const installs = (existing?.installs ?? []).filter((hash) => nowMs - seenAtMs[hash] < INSTALL_ACTIVE_MS);
    const hash = update.installHash;
    const isNew = hash !== undefined && !installs.includes(hash);
    // Decided inside the transaction, so two installs arriving together cannot both take the last slot.
    const cap = update.installCap ?? 0;
    const held = installs.filter(isProvenInstall).length;
    const installRefused = hash !== undefined && cap > 0 && (!isProvenInstall(hash) || (isNew && held >= cap));
    // Capped so a widely shared token cannot grow the document; the count then reads "50 or more".
    if (isNew && !installRefused && installs.length < MAX_RECORDED_INSTALLS) installs.push(hash);
    data.installs = installs;
    data.installSeenAt = Object.fromEntries(installs.map((h) => [h, new Date(h === hash ? nowMs : seenAtMs[h])]));
    data.installCount = installs.length;
    tx.set(ref, data);
    return { ...(toRecord(data) as PurchaseRecord), installRefused };
  });
}

/**
 * Files the purchase under the signed-in user. A purchase belongs to one account at a time: false,
 * and nothing written, when another holds it. The purchase must already be stored.
 */
export async function linkPurchase(db: Firestore, purchaseToken: string, uid: string, nowMs: number): Promise<boolean> {
  const ref = purchaseRef(db, purchaseToken);
  return db.runTransaction(async (tx) => {
    const data = (await tx.get(ref)).data();
    if (!data) throw new Error("purchase to link is not stored");
    if (data.uid === uid) return true;
    if (data.uid !== undefined) return false;
    tx.set(ref, { ...data, uid, linkedAt: new Date(nowMs) });
    return true;
  });
}

/** Takes the user off every purchase filed under them; the purchase records themselves stay. */
export async function unlinkPurchases(db: Firestore, uid: string): Promise<void> {
  const held = await db.collection("purchases").where("uid", "==", uid).get();
  for (const { ref } of held.docs) {
    await db.runTransaction(async (tx) => {
      const data = { ...(await tx.get(ref)).data() };
      if (data.uid !== uid) return;
      delete data.uid;
      delete data.linkedAt;
      tx.set(ref, data);
    });
  }
}
