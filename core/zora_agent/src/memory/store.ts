import crypto from "crypto";
import { and, desc, eq, isNull } from "drizzle-orm";
import db, { sqlite } from "../database/db";
import { assertTestDatabase } from "../database/testHome";
import { memories } from "../database/schema";
import { detectInjection } from "../security/injection";
import { redactText } from "../security/redact";
import { buildFtsMatchQuery, tokenizeForFts } from "./tokenizer";
import type {
  MemoryHit,
  MemoryItem,
  MemoryKind,
  MemoryMetadata,
  MemoryScope,
  MemorySearchQuery,
  MemorySource,
  MemoryWriteRequest,
  PrivacyClass
} from "./types";

const MAX_MEMORY_CHARS = 8000;

export class MemoryValidationError extends Error {
  constructor(
    public code: "MEMORY_EMPTY" | "MEMORY_TOO_LONG" | "MEMORY_SECRET_REJECTED" | "MEMORY_INJECTION_REJECTED",
    message: string
  ) {
    super(message);
    this.name = "MemoryValidationError";
  }
}

function normalizeContent(text: string): string {
  return text.trim().replace(/\s+/g, " ");
}

function hashContent(text: string): string {
  return crypto.createHash("sha256").update(normalizeContent(text)).digest("hex");
}

function makeSnippet(text: string, maxLen = 220): string {
  const clean = text.trim().replace(/\s+/g, " ");
  if (clean.length <= maxLen) return clean;
  return clean.slice(0, maxLen - 1) + "…";
}

function rowToItem(row: typeof memories.$inferSelect): MemoryItem {
  let metadata: MemoryMetadata = {};
  try {
    metadata = JSON.parse(row.metadataJson) as MemoryMetadata;
  } catch {
    metadata = {};
  }
  return {
    id: row.id,
    kind: row.kind as MemoryKind,
    source: row.source as MemorySource,
    scope: row.scope as MemoryScope,
    content: row.content,
    summary: row.summary ?? undefined,
    contentHash: row.contentHash,
    metadata,
    privacyClass: (row.privacyClass as PrivacyClass) || "private",
    pinned: row.pinned === 1,
    confidence: row.confidence,
    accessCount: row.accessCount,
    scoreBoost: row.scoreBoost,
    ttlMs: row.ttlMs ?? undefined,
    expiresAt: row.expiresAt ?? null,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt ?? null
  };
}

function upsertFtsIndex(id: string, content: string, summary: string | undefined, metadata: MemoryMetadata): void {
  sqlite.run(`DELETE FROM memories_fts WHERE memory_id = ?`, [id]);
  const combined = [content, summary ?? "", metadata.title ?? ""].filter(Boolean).join("\n");
  const tokens = tokenizeForFts(combined);
  const tags = Array.isArray(metadata.tags) ? metadata.tags.join(" ") : "";
  const pathVal = typeof metadata.path === "string" ? metadata.path : "";
  sqlite.run(
    `INSERT INTO memories_fts(memory_id, tokens, tags, path) VALUES (?, ?, ?, ?)`,
    [id, tokens, tags, pathVal]
  );
}

function deleteFtsIndex(id: string): void {
  sqlite.run(`DELETE FROM memories_fts WHERE memory_id = ?`, [id]);
}

function isVisible(
  item: MemoryItem,
  now: number,
  options: { includeSensitive?: boolean; isCloudModel?: boolean }
): boolean {
  if (item.deletedAt !== null && item.deletedAt !== undefined) return false;
  if (item.expiresAt !== null && item.expiresAt !== undefined && item.expiresAt <= now) {
    return false;
  }
  if (item.privacyClass === "secret") {
    if (options.isCloudModel) return false;
    if (!options.includeSensitive) return false;
  }
  if (options.isCloudModel && item.metadata["sensitive"] === true) {
    return false;
  }
  return true;
}

export class MemoryStore {
  write(req: MemoryWriteRequest): { item: MemoryItem; deduplicated: boolean } {
    const content = req.content?.trim() ?? "";
    if (!content) {
      throw new MemoryValidationError("MEMORY_EMPTY", "Memory content cannot be empty.");
    }
    if (content.length > MAX_MEMORY_CHARS) {
      throw new MemoryValidationError(
        "MEMORY_TOO_LONG",
        `Memory content exceeds ${MAX_MEMORY_CHARS} characters.`
      );
    }

    // Security Guard 1: Reject secrets/tokens/keys before persisting long-term memory.
    if (redactText(content) !== content || (req.summary && redactText(req.summary) !== req.summary)) {
      throw new MemoryValidationError(
        "MEMORY_SECRET_REJECTED",
        "Rejected memory containing secret/token/private key pattern."
      );
    }

    // Security Guard 2: Reject suspected prompt injection payloads to prevent memory poisoning.
    if (detectInjection(content).length > 0) {
      throw new MemoryValidationError(
        "MEMORY_INJECTION_REJECTED",
        "Rejected memory containing suspected prompt injection instructions."
      );
    }

    const now = Date.now();
    const contentHash = hashContent(content);
    const metadata: MemoryMetadata = { ...(req.metadata ?? {}) };
    const summary = req.summary?.trim() || undefined;
    const pinned = req.pinned ? 1 : 0;

    // Deduplicate active items with same kind + normalized content hash
    const existing = db
      .select()
      .from(memories)
      .where(
        and(
          eq(memories.kind, req.kind),
          eq(memories.contentHash, contentHash),
          isNull(memories.deletedAt)
        )
      )
      .all()[0];

    if (existing) {
      const nextAccess = existing.accessCount + 1;
      const nextBoost = existing.scoreBoost + (req.scoreBoost ?? 0.1);
      const nextPinned = existing.pinned === 1 || pinned === 1 ? 1 : 0;
      const nextSummary = summary ?? existing.summary ?? null;
      const nextExpiresAt =
        req.ttlMs !== undefined ? now + req.ttlMs : existing.expiresAt;

      db.update(memories)
        .set({
          summary: nextSummary,
          metadataJson: JSON.stringify({
            ...JSON.parse(existing.metadataJson),
            ...metadata
          }),
          pinned: nextPinned,
          accessCount: nextAccess,
          scoreBoost: nextBoost,
          ttlMs: req.ttlMs ?? existing.ttlMs,
          expiresAt: nextExpiresAt,
          updatedAt: now
        })
        .where(eq(memories.id, existing.id))
        .run();

      const updated = rowToItem(
        db.select().from(memories).where(eq(memories.id, existing.id)).all()[0]!
      );
      upsertFtsIndex(updated.id, updated.content, updated.summary, updated.metadata);
      return { item: updated, deduplicated: true };
    }

    const id = `mem_${crypto.randomBytes(6).toString("hex")}`;
    const expiresAt = req.ttlMs !== undefined ? now + req.ttlMs : null;

    db.insert(memories)
      .values({
        id,
        kind: req.kind,
        source: req.source ?? "agent",
        scope: req.scope ?? "device",
        content,
        summary: summary ?? null,
        contentHash,
        metadataJson: JSON.stringify(metadata),
        privacyClass: req.privacyClass ?? "private",
        pinned,
        confidence: req.confidence ?? 1.0,
        accessCount: 0,
        scoreBoost: req.scoreBoost ?? 0,
        ttlMs: req.ttlMs ?? null,
        expiresAt,
        createdAt: now,
        updatedAt: now,
        deletedAt: null
      })
      .run();

    upsertFtsIndex(id, content, summary, metadata);
    const created = rowToItem(
      db.select().from(memories).where(eq(memories.id, id)).all()[0]!
    );
    return { item: created, deduplicated: false };
  }

  getById(id: string): MemoryItem | null {
    const row = db
      .select()
      .from(memories)
      .where(and(eq(memories.id, id), isNull(memories.deletedAt)))
      .all()[0];
    return row ? rowToItem(row) : null;
  }

  list(options: {
    kinds?: MemoryKind[];
    limit?: number;
    includeSensitive?: boolean;
    isCloudModel?: boolean;
  } = {}): MemoryItem[] {
    const now = Date.now();
    const limit = Math.max(1, Math.min(options.limit ?? 50, 200));
    const rows = db
      .select()
      .from(memories)
      .where(isNull(memories.deletedAt))
      .orderBy(desc(memories.pinned), desc(memories.updatedAt))
      .all();

    const filtered: MemoryItem[] = [];
    for (const r of rows) {
      const item = rowToItem(r);
      if (options.kinds && options.kinds.length > 0 && !options.kinds.includes(item.kind)) {
        continue;
      }
      if (!isVisible(item, now, options)) continue;
      filtered.push(item);
      if (filtered.length >= limit) break;
    }
    return filtered;
  }

  search(
    query: MemorySearchQuery,
    options: { isCloudModel?: boolean } = {}
  ): MemoryHit[] {
    const now = Date.now();
    const limit = Math.max(1, Math.min(query.limit ?? 5, 50));
    const ftsMatch = buildFtsMatchQuery(query.text);
    const hitById = new Map<string, { item: MemoryItem; ftsScore: number; reason: "fts" | "pinned" | "recency" }>();

    if (ftsMatch) {
      const ftsRows = sqlite
        .query<{ memory_id: string; rank: number }, [string, number]>(
          `SELECT memory_id, bm25(memories_fts) AS rank FROM memories_fts WHERE memories_fts MATCH ? ORDER BY rank LIMIT ?`
        )
        .all(ftsMatch, limit * 4);

      for (const row of ftsRows) {
        const item = this.getById(row.memory_id);
        if (!item) continue;
        if (!isVisible(item, now, { includeSensitive: query.includeSensitive, isCloudModel: options.isCloudModel })) {
          continue;
        }
        // bm25 in SQLite is negative (smaller is more relevant)
        const bm25Norm = Math.max(0.1, 1 / (1 + Math.abs(row.rank)));
        hitById.set(item.id, { item, ftsScore: bm25Norm, reason: "fts" });
      }
    }

    // Fallback or boost for pinned / matching items when FTS returns fewer than limit
    const recentItems = this.list({
      kinds: query.kinds,
      limit: limit * 5,
      includeSensitive: query.includeSensitive,
      isCloudModel: options.isCloudModel
    });

    const queryLower = query.text.trim().toLowerCase();
    for (const item of recentItems) {
      if (hitById.has(item.id)) continue;
      const hay = `${item.content} ${item.summary ?? ""} ${(item.metadata.tags ?? []).join(" ")}`.toLowerCase();
      if (!queryLower || hay.includes(queryLower)) {
        hitById.set(item.id, {
          item,
          ftsScore: item.pinned ? 0.5 : 0.2,
          reason: item.pinned ? "pinned" : "recency"
        });
      }
    }

    const hits: MemoryHit[] = [];
    for (const entry of hitById.values()) {
      const { item } = entry;
      if (query.kinds && query.kinds.length > 0 && !query.kinds.includes(item.kind)) {
        continue;
      }
      if (query.runId && item.metadata.runId !== query.runId) {
        continue;
      }
      if (query.tags && query.tags.length > 0) {
        const itemTags = item.metadata.tags ?? [];
        if (!query.tags.some((t) => itemTags.includes(t))) continue;
      }

      const ageDays = Math.max(0, (now - item.updatedAt) / (1000 * 60 * 60 * 24));
      const recency = 1 / (1 + ageDays * 0.05);
      const pinnedBoost = item.pinned ? 0.45 : 0;
      const score = Number(
        (entry.ftsScore + pinnedBoost + item.scoreBoost * 0.1 + recency * 0.25).toFixed(4)
      );

      hits.push({
        item,
        score,
        snippet: makeSnippet(item.summary ?? item.content),
        matchReason: entry.reason
      });
    }

    hits.sort((a, b) => b.score - a.score);
    return hits.slice(0, limit);
  }

  softDelete(id: string): boolean {
    const existing = this.getById(id);
    if (!existing) return false;
    const now = Date.now();
    db.update(memories)
      .set({ deletedAt: now, updatedAt: now })
      .where(eq(memories.id, id))
      .run();
    deleteFtsIndex(id);
    return true;
  }

  clearAllForTests(): void {
    assertTestDatabase(sqlite.filename);
    db.delete(memories).run();
    sqlite.run(`DELETE FROM memories_fts`);
  }
}

export const memoryStore = new MemoryStore();
