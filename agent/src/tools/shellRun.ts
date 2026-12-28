import { t } from '../i18n/locale';
import { abortedError, throwIfAborted, type Tool } from './types';
import { planShellCommand } from '../host';

function killProcess(proc: { kill: (signal?: number | 'SIGKILL' | 'SIGTERM') => void }): void {
  try {
    proc.kill('SIGKILL');
  } catch {
    try {
      proc.kill();
    } catch {
      // already exited
    }
  }
}

export class ShellRunTool implements Tool {
  name = 'shell_run';
  get description() { return t('tool.shell.run'); }
  risk = 'high' as const;
  get inputSchema() {
    return {
      type: 'object',
      properties: {
        command: {
          type: 'string',
          description: t('argument.shell'),
        },
      },
      required: ['command'],
    };
  }

  async execute(
    input: { command: string },
    signal?: AbortSignal,
  ): Promise<{ exitCode: number; stdout: string; stderr: string }> {
    throwIfAborted(signal);
    if (typeof input?.command !== 'string' || !input.command.trim()) throw new Error(t('tool.invalidArgument', 'command'));
    const invocation = planShellCommand(input.command);
    const proc = Bun.spawn({
      cmd: invocation.argv,
      cwd: invocation.cwd,
      stdout: 'pipe',
      stderr: 'pipe',
    });

    const onAbort = () => killProcess(proc);
    if (signal?.aborted) {
      killProcess(proc);
      await proc.exited.catch(() => undefined);
      throw abortedError();
    }
    signal?.addEventListener('abort', onAbort, { once: true });
    if (signal?.aborted) {
      killProcess(proc);
      await proc.exited.catch(() => undefined);
      throw abortedError();
    }

    try {
      const stdoutText = new Response(proc.stdout).text().catch(() => '');
      const stderrText = new Response(proc.stderr).text().catch(() => '');
      const exitCode = await proc.exited;
      throwIfAborted(signal);
      return {
        exitCode,
        stdout: await stdoutText,
        stderr: await stderrText,
      };
    } catch (err) {
      killProcess(proc);
      await proc.exited.catch(() => undefined);
      throwIfAborted(signal);
      throw err;
    } finally {
      signal?.removeEventListener('abort', onAbort);
    }
  }
}
