import fs from "node:fs";
import path from "node:path";
import { createTestHome } from "../src/database/testHome";

// Do not import host or database modules until these overrides are in place.
const home = createTestHome();
process.env["ZORA_HOME"] = home;
process.env["ZORA_USER"] = "default";
process.env["ZORA_WORKSPACE"] = path.join(home, "workspace");
fs.mkdirSync(process.env["ZORA_WORKSPACE"], { recursive: true });
