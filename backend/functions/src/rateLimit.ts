import type { Firestore } from "firebase-admin/firestore";
import { sha256 } from "./store";

export interface Limit {
  name: string;
  key: string;
  limit: number;
  windowSec: number;
}

/**
 * Fixed-window counters, one small document per key and window, removed by the Firestore TTL
 * policy on `expireAt`. Returns the seconds to wait when any limit is exhausted, else null.
 */
function windows(db: Firestore, nowMs: number, limits: Limit[]) {
  return limits.map((l) => {
    const windowMs = l.windowSec * 1000;
    const window = Math.floor(nowMs / windowMs);
    return {
      limit: l.limit,
      windowEndMs: (window + 1) * windowMs,
      ref: db.collection("rateLimits").doc(`${l.name}_${sha256(l.key).slice(0, 32)}_${window}`),
    };
  });
}

export async function hitRateLimits(db: Firestore, nowMs: number, limits: Limit[]): Promise<number | null> {
  const entries = windows(db, nowMs, limits);
  return db.runTransaction(async (tx) => {
    const counts: number[] = [];
    for (const e of entries) {
      const snap = await tx.get(e.ref);
      counts.push((snap.data()?.count as number | undefined) ?? 0);
    }
    const waits = entries.filter((e, i) => counts[i] >= e.limit).map((e) => Math.ceil((e.windowEndMs - nowMs) / 1000));
    if (waits.length > 0) return Math.max(1, ...waits);
    entries.forEach((e, i) => tx.set(e.ref, { count: counts[i] + 1, expireAt: new Date(e.windowEndMs) }));
    return null;
  });
}

/** Gives back one hit taken at `nowMs`, for a request whose outcome should not count against the caller. */
export async function refundRateLimits(db: Firestore, nowMs: number, limits: Limit[]): Promise<void> {
  const entries = windows(db, nowMs, limits);
  await db.runTransaction(async (tx) => {
    const counts: number[] = [];
    for (const e of entries) {
      const snap = await tx.get(e.ref);
      counts.push((snap.data()?.count as number | undefined) ?? 0);
    }
    entries.forEach((e, i) => {
      if (counts[i] > 0) tx.set(e.ref, { count: counts[i] - 1, expireAt: new Date(e.windowEndMs) });
    });
  });
}
