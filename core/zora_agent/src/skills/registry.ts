import fs from "fs";
import path from "path";
import { logger, zoraPaths } from "../host";
import { skillRepository } from "../database/repository";

export interface SkillMetadata {
  id: string;
  name: string;
  version: string;
  description: string;
  triggers: string[];
  capabilities: string[];
  permissions: Array<{ id: string; risk: string; reason: string }>;
  tools: string[];
  platforms: string[];
  entry: string;
}

export interface LoadedSkill {
  metadata: SkillMetadata;
  instructions: string;
  path: string;
  enabled: boolean;
}

export class SkillRegistry {
  private static instance: SkillRegistry;
  private memorySkills = new Map<string, LoadedSkill>();

  private constructor() {}

  public static getInstance(): SkillRegistry {
    if (!SkillRegistry.instance) {
      SkillRegistry.instance = new SkillRegistry();
    }
    return SkillRegistry.instance;
  }

  /**
   * Scans both workspace/built-in and runtime directories for skills.
   */
  public async scan(): Promise<void> {
    const scanPaths: string[] = [];

    // 1. Built-in workspace path (during development)
    const devSkillsPath = path.resolve(__dirname, "../../../../skills");
    if (fs.existsSync(devSkillsPath)) {
      scanPaths.push(devSkillsPath);
    }

    // 2. User unified ~/.zora/skills directory (runtime custom installations)
    const userSkillsPath = zoraPaths.skills;
    if (fs.existsSync(userSkillsPath)) {
      scanPaths.push(userSkillsPath);
    } else {
      try {
        fs.mkdirSync(userSkillsPath, { recursive: true });
      } catch (e) {
        logger.error("skills", "Failed to create user skills directory", {
          error: e instanceof Error ? e.message : String(e)
        });
      }
    }

    logger.info("skills", "Scanning skill directories", { paths: scanPaths });

    for (const basePath of scanPaths) {
      try {
        const entries = fs.readdirSync(basePath);
        for (const entry of entries) {
          const entryPath = path.join(basePath, entry);
          if (fs.statSync(entryPath).isDirectory()) {
            await this.loadSkillFromDir(entryPath);
          }
        }
      } catch (err) {
        logger.error("skills", `Error scanning path ${basePath}`, {
          error: err instanceof Error ? err.message : String(err)
        });
      }
    }
  }

  private async loadSkillFromDir(dirPath: string): Promise<void> {
    const jsonPath = path.join(dirPath, "skill.json");
    if (!fs.existsSync(jsonPath)) {
      return;
    }

    try {
      const rawJson = fs.readFileSync(jsonPath, "utf-8");
      const metadata = JSON.parse(rawJson) as SkillMetadata;

      // Basic validation
      if (!metadata.id || !metadata.name || !metadata.version) {
        logger.error("skills", `Invalid skill metadata in ${jsonPath}`);
        return;
      }

      // Read instructions if entry exists
      const entryName = metadata.entry || "SKILL.md";
      const entryPath = path.join(dirPath, entryName);
      let instructions = "";
      if (fs.existsSync(entryPath)) {
        instructions = fs.readFileSync(entryPath, "utf-8");
      } else {
        instructions = `# ${metadata.name}\n\n${metadata.description}`;
      }

      // Upsert into DB
      skillRepository.upsertSkill(
        metadata.id,
        metadata.name,
        metadata.version,
        metadata.description,
        dirPath,
        rawJson
      );

      // Check enabled status in DB
      const dbSkill = skillRepository.getSkill(metadata.id);
      const enabled = dbSkill ? dbSkill.enabled === 1 : true;

      this.memorySkills.set(metadata.id, {
        metadata,
        instructions,
        path: dirPath,
        enabled
      });

      logger.info("skills", `Loaded skill ${metadata.name} v${metadata.version}`, {
        id: metadata.id,
        enabled
      });
    } catch (err) {
      logger.error("skills", `Failed to load skill from ${dirPath}`, {
        error: err instanceof Error ? err.message : String(err)
      });
    }
  }

  public getSkills(): LoadedSkill[] {
    // Sync memory state with DB enabled status
    const dbSkills = skillRepository.getSkills();
    const result: LoadedSkill[] = [];
    
    for (const dbSkill of dbSkills) {
      const memSkill = this.memorySkills.get(dbSkill.id);
      if (memSkill) {
        memSkill.enabled = dbSkill.enabled === 1;
        result.push(memSkill);
      } else {
        // Fallback or rebuild if not loaded (e.g. registry path changed or deleted on disk)
        try {
          const metadata = JSON.parse(dbSkill.metadataJson) as SkillMetadata;
          result.push({
            metadata,
            instructions: "",
            path: dbSkill.path,
            enabled: dbSkill.enabled === 1
          });
        } catch (e) {
          // ignore
        }
      }
    }
    return result;
  }

  public toggleSkill(id: string, enabled: boolean): void {
    skillRepository.setEnabled(id, enabled);
    const memSkill = this.memorySkills.get(id);
    if (memSkill) {
      memSkill.enabled = enabled;
    }
  }

  public getSkill(id: string): LoadedSkill | null {
    const memSkill = this.memorySkills.get(id);
    if (!memSkill) return null;
    
    // Sync status with DB
    const dbSkill = skillRepository.getSkill(id);
    if (dbSkill) {
      memSkill.enabled = dbSkill.enabled === 1;
    }
    return memSkill;
  }
}

export const skillRegistry = SkillRegistry.getInstance();
