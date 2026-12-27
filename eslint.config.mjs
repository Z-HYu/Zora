import js from "@eslint/js";
import { defineConfig, globalIgnores } from "eslint/config";
import tseslint from "typescript-eslint";

// Run pnpm lint from the workspace root. Existing violations are counted per
// file and rule in eslint-suppressions.json. Run pnpm lint:fix to prune resolved counts.
export default defineConfig(
  globalIgnores(["**/build/**", "**/dist/**", "**/target/**", "**/.dart_tool/**", "**/coverage/**"]),
  {
    files: ["**/*.{js,mjs,cjs,ts,tsx,mts,cts}"],
    extends: [js.configs.recommended],
  },
  {
    files: ["**/*.{ts,tsx,mts,cts}"],
    extends: [tseslint.configs.recommended],
    rules: {
      "@typescript-eslint/no-unused-vars": ["error", {
        argsIgnorePattern: "^_",
        ignoreRestSiblings: true,
      }],
      "@typescript-eslint/no-unused-expressions": ["error", { allowTernary: true }],
    },
  },
  {
    files: ["packages/plugin-sdk/zora.js"],
    languageOptions: {
      sourceType: "script",
      globals: { window: "readonly", setTimeout: "readonly", clearTimeout: "readonly" },
    },
  },
);
