import { createHash } from "node:crypto";
import type { DocumentReference, Firestore } from "firebase-admin/firestore";
import { MAX_RECORDED_INSTALLS } from "./config";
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
  installCount: number;
}

export function sha256(value: string): string {
  return createHash("sha256").update(value).digest("hex");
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
  return {
    state: (data.state as PurchaseState | undefined) ?? "unknown",
    acknowledged: data.acknowledged === true,
    orderId: (data.orderId as string | null | undefined) ?? null,
    firstSeenAtMs: millis(data.firstSeenAt),
    lastCheckedAtMs: millis(data.lastCheckedAt),
    voided: data.voided === true,
    installs,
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
  /** Already hashed. Counted once per purchase. */
  installHash?: string;
  /** Above 0: a new install beyond this many is refused instead of recorded. */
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
    const installs = existing?.installs ?? [];
    // Capped so a widely shared token cannot grow the document; the count then reads "50 or more".
    const isNew = update.installHash !== undefined && !installs.includes(update.installHash);
    // Decided inside the transaction, so two installs arriving together cannot both take the last slot.
    const installRefused = isNew && (update.installCap ?? 0) > 0 && installs.length >= update.installCap!;
    if (isNew && !installRefused && installs.length < MAX_RECORDED_INSTALLS) {
      data.installs = [...installs, update.installHash];
      data.installCount = installs.length + 1;
    }
    tx.set(ref, data);
    return { ...(toRecord(data) as PurchaseRecord), installRefused };
  });
}
