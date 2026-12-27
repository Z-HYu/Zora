/**
 * Lightweight multilingual FTS5 tokenizer for SQLite.
 *
 * Splits ASCII words/identifiers and generates CJK character bigrams (+ unigrams
 * for single-char CJK runs) so SQLite FTS5 `unicode61` matches Chinese, English,
 * and file paths reliably without external native tokenizers.
 */
const CJK_SEQ = /[\u4e00-\u9fff\u3400-\u4dbf]+/g;
const LATIN_WORD = /[a-z0-9_.-]+/gi;

export function tokenizeForFts(input: string): string {
  if (!input) return "";
  const tokens: string[] = [];
  const seen = new Set<string>();

  const push = (tok: string) => {
    const clean = tok.trim().toLowerCase();
    if (!clean || seen.has(clean)) return;
    seen.add(clean);
    tokens.push(clean);
  };

  for (const match of input.matchAll(LATIN_WORD)) {
    const raw = match[0];
    if (!raw) continue;
    push(raw);
    for (const part of raw.split(/[._/-]+/)) {
      if (part && part.length >= 2) push(part);
    }
  }

  for (const match of input.matchAll(CJK_SEQ)) {
    const seq = match[0];
    if (!seq) continue;
    if (seq.length === 1) {
      push(seq);
      continue;
    }
    for (let i = 0; i < seq.length - 1; i++) {
      push(seq.slice(i, i + 2));
    }
    for (let i = 0; i < seq.length; i++) {
      push(seq[i]!);
    }
  }

  return tokens.join(" ");
}

/**
 * Builds an FTS5 `OR` query safely escaping punctuation so user text never
 * triggers SQLite FTS syntax errors.
 */
export function buildFtsMatchQuery(queryText: string, maxTerms = 16): string {
  const tokenized = tokenizeForFts(queryText);
  if (!tokenized) return "";
  const terms = tokenized
    .split(/\s+/)
    .filter((t) => t.length >= 1)
    .slice(0, maxTerms)
    .map((t) => `"${t.replace(/"/g, "")}"`);
  return terms.join(" OR ");
}
