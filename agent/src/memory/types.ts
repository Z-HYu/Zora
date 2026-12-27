export type MemoryKind =
  | "fact"
  | "chunk"
  | "episode"
  | "preference"
  | "note";

export type MemorySource = "user" | "agent" | "file" | "tool" | "system";

export type MemoryScope = "device" | "user" | "run" | "skill";

export type PrivacyClass = "public" | "private" | "secret";

export interface MemoryMetadata {
  title?: string;
  path?: string;
  tags?: string[];
  skillId?: string;
  runId?: string;
  threadId?: string;
  [key: string]: unknown;
}

export interface MemoryItem {
  id: string;
  kind: MemoryKind;
  source: MemorySource;
  scope: MemoryScope;
  content: string;
  summary?: string;
  contentHash: string;
  metadata: MemoryMetadata;
  privacyClass: PrivacyClass;
  pinned: boolean;
  confidence: number;
  accessCount: number;
  scoreBoost: number;
  ttlMs?: number;
  expiresAt?: number | null;
  createdAt: number;
  updatedAt: number;
  deletedAt?: number | null;
}

export interface MemoryWriteRequest {
  kind: MemoryKind;
  content: string;
  summary?: string;
  source?: MemorySource;
  scope?: MemoryScope;
  metadata?: MemoryMetadata;
  privacyClass?: PrivacyClass;
  pinned?: boolean;
  confidence?: number;
  scoreBoost?: number;
  ttlMs?: number;
}

export interface MemorySearchQuery {
  text: string;
  kinds?: MemoryKind[];
  tags?: string[];
  runId?: string;
  limit?: number;
  includeSensitive?: boolean;
}

export interface MemoryHit {
  item: MemoryItem;
  score: number;
  snippet: string;
  matchReason: "fts" | "pinned" | "recency";
}

export interface MemoryContextBlock {
  hits: Array<{
    id: string;
    kind: MemoryKind;
    snippet: string;
    path?: string;
    score: number;
  }>;
  tokenBudget: number;
  estimatedTokens: number;
  truncated: boolean;
}
