import js from '@eslint/js';
import stylistic from '@stylistic/eslint-plugin';
import { defineConfig, globalIgnores } from 'eslint/config';
import tseslint from 'typescript-eslint';

const sources = ['**/*.{js,jsx,mjs,cjs,ts,tsx,mts,cts}'];

// 质量检查沿用 eslint-suppressions.json，格式警告由 pnpm format:check 单独检查。
export default defineConfig(
  globalIgnores(['**/build/**', '**/dist/**', '**/target/**', '**/.dart_tool/**', '**/coverage/**']),
  {
    files: sources,
    extends: [js.configs.recommended],
  },
  {
    files: ['**/*.jsx'],
    languageOptions: { parserOptions: { ecmaFeatures: { jsx: true } } },
  },
  {
    files: ['**/*.{ts,tsx,mts,cts}'],
    extends: [tseslint.configs.recommended],
    rules: {
      '@typescript-eslint/no-unused-vars': ['error', {
        argsIgnorePattern: '^_',
        ignoreRestSiblings: true,
      }],
      '@typescript-eslint/no-unused-expressions': ['error', { allowTernary: true }],
    },
  },
  {
    files: ['packages/plugin-sdk/zora.js'],
    languageOptions: {
      sourceType: 'script',
      globals: { window: 'readonly', setTimeout: 'readonly', clearTimeout: 'readonly' },
    },
  },
  {
    files: sources,
    ignores: ['i18n/runtime/keys.generated.ts'],
    extends: [
      stylistic.configs.customize({
        severity: 'warn',
        indent: 2,
        quotes: 'single',
        semi: true,
        commaDangle: 'always-multiline',
        arrowParens: true,
        braceStyle: '1tbs',
        quoteProps: 'as-needed',
      }),
    ],
    rules: {
      // 保留联合类型、三元表达式和列表的手动换行，仅整理缩进与间距。
      '@stylistic/operator-linebreak': 'off',
      '@stylistic/multiline-ternary': 'off',
      '@stylistic/list-style': 'off',
      '@stylistic/max-statements-per-line': 'off',
      '@stylistic/no-mixed-operators': 'off',
    },
  },
);
