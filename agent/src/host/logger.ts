import fs from "fs";
import path from "path";
import { redactText, redactValue } from "../security/redact";
import { zoraPaths } from "./paths";

export type LogLevel = "debug" | "info" | "warn" | "error";

export interface LoggerOptions {
  dir?: string;
  maxBytes?: number;
  maxAgeDays?: number;
  consoleEcho?: boolean;
  now?: () => Date;
}

const DEFAULT_MAX_BYTES = 10 * 1024 * 1024; // 10 MB
const DEFAULT_MAX_AGE_DAYS = 7;

function formatDateStamp(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

export class FileLogger {
  private readonly dir: string;
  private readonly maxBytes: number;
  private readonly maxAgeDays: number;
  private readonly consoleEcho: boolean;
  private readonly now: () => Date;
  private lastPruneDate = "";

  constructor(options: LoggerOptions = {}) {
    this.dir =
      options.dir ??
      process.env["ZORA_LOG_DIR"]?.trim() ??
      zoraPaths.log;
    this.maxBytes = options.maxBytes ?? DEFAULT_MAX_BYTES;
    this.maxAgeDays = options.maxAgeDays ?? DEFAULT_MAX_AGE_DAYS;
    this.consoleEcho =
      options.consoleEcho ?? process.env["NODE_ENV"] !== "test";
    this.now = options.now ?? (() => new Date());
  }

  get logDir(): string {
    return this.dir;
  }

  currentFilePath(date: Date = this.now()): string {
    return path.join(this.dir, `agent-${formatDateStamp(date)}.log`);
  }

  private ensureDir(): void {
    if (!fs.existsSync(this.dir)) {
      fs.mkdirSync(this.dir, { recursive: true });
    }
  }

  private rotateIfNeeded(filePath: string, dateStamp: string): void {
    try {
      if (!fs.existsSync(filePath)) return;
      const stat = fs.statSync(filePath);
      if (stat.size < this.maxBytes) return;

      let seq = 1;
      while (
        fs.existsSync(path.join(this.dir, `agent-${dateStamp}.${seq}.log`))
      ) {
        seq += 1;
      }
      fs.renameSync(
        filePath,
        path.join(this.dir, `agent-${dateStamp}.${seq}.log`)
      );
    } catch {
      // Never crash runtime due to log rotation errors
    }
  }

  private pruneOldLogs(today: Date, dateStamp: string): void {
    if (this.lastPruneDate === dateStamp) return;
    this.lastPruneDate = dateStamp;
    try {
      const cutoffMs = today.getTime() - this.maxAgeDays * 24 * 60 * 60 * 1000;
      const files = fs.readdirSync(this.dir);
      for (const name of files) {
        if (!/^agent-\d{4}-\d{2}-\d{2}(?:\.\d+)?\.log$/.test(name)) continue;
        const full = path.join(this.dir, name);
        const stat = fs.statSync(full);
        if (stat.mtimeMs < cutoffMs) {
          fs.unlinkSync(full);
        }
      }
    } catch {
      // ignore retention cleanup failures
    }
  }

  log(level: LogLevel, module: string, message: string, data?: unknown): void {
    const dt = this.now();
    const dateStamp = formatDateStamp(dt);
    const safeMsg = redactText(message);
    const safeData = data !== undefined ? redactValue(data) : undefined;

    const record: Record<string, unknown> = {
      ts: dt.toISOString(),
      level,
      module,
      msg: safeMsg
    };
    if (safeData !== undefined) {
      record["data"] = safeData;
    }

    const line = JSON.stringify(record) + "\n";

    try {
      this.ensureDir();
      const filePath = this.currentFilePath(dt);
      this.rotateIfNeeded(filePath, dateStamp);
      fs.appendFileSync(filePath, line, "utf8");
      this.pruneOldLogs(dt, dateStamp);
    } catch {
      // Fallback gracefully if disk is unavailable
    }

    if (this.consoleEcho) {
      const prefix = `[${module}] ${safeMsg}`;
      if (level === "error") {
        safeData !== undefined ? console.error(prefix, safeData) : console.error(prefix);
      } else if (level === "warn") {
        safeData !== undefined ? console.warn(prefix, safeData) : console.warn(prefix);
      } else {
        safeData !== undefined ? console.log(prefix, safeData) : console.log(prefix);
      }
    }
  }

  debug(module: string, message: string, data?: unknown): void {
    this.log("debug", module, message, data);
  }

  info(module: string, message: string, data?: unknown): void {
    this.log("info", module, message, data);
  }

  warn(module: string, message: string, data?: unknown): void {
    this.log("warn", module, message, data);
  }

  error(module: string, message: string, data?: unknown): void {
    this.log("error", module, message, data);
  }
}

export function createLogger(options?: LoggerOptions): FileLogger {
  return new FileLogger(options);
}

export const logger = new FileLogger();
