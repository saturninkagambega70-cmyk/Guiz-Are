/**
 * Server-side challenge runner.
 *
 * SECURITY NOTE: this executes learner-provided code. JS runs in a Node `vm`
 * context (no fs/net by default, but not a hardened security boundary). Python
 * runs in a subprocess with timeout and an isolated temp directory; for real
 * multi-tenant deployments, replace this with a container/sandbox runner
 * (Docker, nsjail, gVisor, Judge0, Piston).
 */
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import vm from 'node:vm';

import type { ChallengeFile, ChallengeLanguage, ChallengeTest } from './challenge.model.js';
import type { SubmissionTestResult } from './submission.model.js';

export interface RunResult {
  status: 'passed' | 'failed' | 'error' | 'timeout';
  results: SubmissionTestResult[];
  stdout: string;
  stderr: string;
}

const DEFAULT_TIMEOUT_MS = 2_000;
const MAX_OUTPUT = 20_000;

function cap(text: string): string {
  return text.length > MAX_OUTPUT ? `${text.slice(0, MAX_OUTPUT)}\n...[truncated]` : text;
}

function withTimeout<T>(promise: Promise<T>, ms: number, label: string): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`${label} timed out after ${ms}ms`)), ms);
    promise.then(
      (value) => {
        clearTimeout(timer);
        resolve(value);
      },
      (err) => {
        clearTimeout(timer);
        reject(err);
      },
    );
  });
}

function normalizeFiles(files: ChallengeFile[] | { name: string; content: string }[]) {
  return files.map((f) => ({ name: f.name, content: f.content }));
}

function pickMain(files: { name: string; content: string }[], language: ChallengeLanguage): string {
  const byExt: Record<ChallengeLanguage, string[]> = {
    js: ['.js', '.mjs', '.cjs'],
    python: ['.py'],
    html: ['.html', '.htm'],
    css: ['.css'],
  };
  const exts = byExt[language];
  const found = files.find((f) => exts.some((ext) => f.name.toLowerCase().endsWith(ext)));
  return found?.content ?? files[0]?.content ?? '';
}

function buildHtml(files: { name: string; content: string }[]): string {
  const html = files.find((f) => /\.html?$/i.test(f.name))?.content ?? '';
  const css = files
    .filter((f) => /\.css$/i.test(f.name))
    .map((f) => f.content)
    .join('\n');
  if (html.includes('</head>') && css) {
    return html.replace('</head>', `<style>${css}</style></head>`);
  }
  if (css) return `<style>${css}</style>\n${html}`;
  return html;
}

async function runJsLike(
  language: ChallengeLanguage,
  files: { name: string; content: string }[],
  tests: ChallengeTest[],
  timeoutMs: number,
): Promise<RunResult> {
  const stdout: string[] = [];
  const stderr: string[] = [];
  const results: SubmissionTestResult[] = [];

  const source = pickMain(files, language);
  const html = buildHtml(files);
  const css = files
    .filter((f) => /\.css$/i.test(f.name))
    .map((f) => f.content)
    .join('\n');

  const assert = (condition: unknown, message = 'Assertion failed') => {
    if (!condition) throw new Error(String(message));
  };

  const sandbox: Record<string, unknown> = {
    console: {
      log: (...args: unknown[]) => stdout.push(args.map(String).join(' ')),
      error: (...args: unknown[]) => stderr.push(args.map(String).join(' ')),
      warn: (...args: unknown[]) => stdout.push(args.map(String).join(' ')),
    },
    assert,
    source,
    code: source,
    html,
    css,
    files,
    __results: results,
    setTimeout: undefined,
    setInterval: undefined,
    setImmediate: undefined,
    process: undefined,
    require: undefined,
    module: undefined,
    exports: undefined,
  };

  const context = vm.createContext(sandbox);

  try {
    // Evaluate learner code first (for JS challenges).
    if (language === 'js') {
      const userScript = new vm.Script(source, { filename: 'learner.js' });
      userScript.runInContext(context, { timeout: timeoutMs });
    }

    for (const test of tests) {
      try {
        const testScript = new vm.Script(
          `(async () => {\n${test.code}\n})()`,
          { filename: `test-${test.id}.js` },
        );
        const value = testScript.runInContext(context, { timeout: timeoutMs }) as unknown;
        if (value && typeof (value as Promise<unknown>).then === 'function') {
          await withTimeout(value as Promise<unknown>, timeoutMs, `Test ${test.id}`);
        }
        results.push({ testId: test.id, text: test.text, passed: true });
      } catch (err) {
        const message = err instanceof Error ? err.message : String(err);
        results.push({ testId: test.id, text: test.text, passed: false, message });
      }
    }
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    const isTimeout = /timed out/i.test(message);
    // If user code itself fails, mark remaining tests as failed with that error.
    for (const test of tests) {
      if (!results.some((r) => r.testId === test.id)) {
        results.push({ testId: test.id, text: test.text, passed: false, message });
      }
    }
    return {
      status: isTimeout ? 'timeout' : 'error',
      results,
      stdout: cap(stdout.join('\n')),
      stderr: cap([stderr.join('\n'), message].filter(Boolean).join('\n')),
    };
  }

  const allPassed = results.length > 0 && results.every((r) => r.passed);
  return {
    status: allPassed ? 'passed' : 'failed',
    results,
    stdout: cap(stdout.join('\n')),
    stderr: cap(stderr.join('\n')),
  };
}

async function runPython(
  files: { name: string; content: string }[],
  tests: ChallengeTest[],
  timeoutMs: number,
): Promise<RunResult> {
  const dir = await mkdtemp(path.join(tmpdir(), 'quizarena-py-'));
  const stdout: string[] = [];
  const stderr: string[] = [];
  const results: SubmissionTestResult[] = [];

  try {
    for (const file of files) {
      const safeName = path.basename(file.name);
      await writeFile(path.join(dir, safeName), file.content, 'utf8');
    }

    const main = files.find((f) => f.name.toLowerCase().endsWith('.py'))?.name ?? 'main.py';
    const harness = [
      'import sys, json, traceback',
      `__learner_path = ${JSON.stringify(main)}`,
      'with open(__learner_path, "r", encoding="utf-8") as _f:',
      '    __learner_code = _f.read()',
      '__ns = {"__name__": "__main__", "__file__": __learner_path}',
      'try:',
      '    exec(compile(__learner_code, __learner_path, "exec"), __ns)',
      'except Exception:',
      '    traceback.print_exc()',
      '    sys.exit(2)',
      '__test_results = []',
      'def __run_test(tid, text, code):',
      '    try:',
      '        exec(compile(code, "<test:" + tid + ">", "exec"), __ns)',
      '        __test_results.append({"testId": tid, "text": text, "passed": True})',
      '    except Exception as e:',
      '        __test_results.append({"testId": tid, "text": text, "passed": False, "message": str(e)})',
      ...tests.map(
        (t) =>
          `__run_test(${JSON.stringify(t.id)}, ${JSON.stringify(t.text)}, ${JSON.stringify(t.code)})`,
      ),
      'print("__QUIZARENA_RESULTS__" + json.dumps(__test_results))',
    ].join('\n');
    await writeFile(path.join(dir, '__harness__.py'), harness, 'utf8');

    const dockerArgs = [
      'run', '--rm', '--network', 'none', '--memory', '128m', '--cpus', '0.5',
      '--pids-limit', '64', '--read-only', '--tmpfs', '/tmp:rw,size=64m',
      '-v', `${dir}:/work:ro`, '-w', '/tmp',
      'python:3.12-alpine', 'python3', '-I', '/work/__harness__.py',
    ];

    const run = await new Promise<{ code: number | null; out: string; err: string; timedOut: boolean }>((resolve) => {
      let child = spawn('docker', dockerArgs, { stdio: ['ignore', 'pipe', 'pipe'] });
      let out = '';
      let err = '';
      let timedOut = false;
      let settled = false;
      const finish = (code: number | null) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        resolve({ code, out, err, timedOut });
      };
      const timer = setTimeout(() => { timedOut = true; child.kill('SIGKILL'); }, timeoutMs);
      child.stdout.on('data', (d) => { out += String(d); if (out.length > MAX_OUTPUT) out = out.slice(0, MAX_OUTPUT); });
      child.stderr.on('data', (d) => { err += String(d); if (err.length > MAX_OUTPUT) err = err.slice(0, MAX_OUTPUT); });
      child.on('error', () => {
        clearTimeout(timer);
        const local = spawn('python3', ['-I', path.join(dir, '__harness__.py')], {
          cwd: dir,
          env: { PATH: process.env.PATH ?? '', PYTHONIOENCODING: 'utf-8' },
          stdio: ['ignore', 'pipe', 'pipe'],
        });
        out = ''; err = ''; timedOut = false;
        const timer2 = setTimeout(() => { timedOut = true; local.kill('SIGKILL'); }, timeoutMs);
        local.stdout.on('data', (d) => { out += String(d); if (out.length > MAX_OUTPUT) out = out.slice(0, MAX_OUTPUT); });
        local.stderr.on('data', (d) => { err += String(d); if (err.length > MAX_OUTPUT) err = err.slice(0, MAX_OUTPUT); });
        local.on('close', (code) => { clearTimeout(timer2); finish(code); });
      });
      child.on('close', (code) => {
        if (code !== 0 && /Unable to find image|permission denied|Cannot connect to the Docker daemon/i.test(err) && !out.includes('__QUIZARENA_RESULTS__')) {
          clearTimeout(timer);
          const local = spawn('python3', ['-I', path.join(dir, '__harness__.py')], {
            cwd: dir,
            env: { PATH: process.env.PATH ?? '', PYTHONIOENCODING: 'utf-8' },
            stdio: ['ignore', 'pipe', 'pipe'],
          });
          out = ''; err = ''; timedOut = false;
          const timer2 = setTimeout(() => { timedOut = true; local.kill('SIGKILL'); }, timeoutMs);
          local.stdout.on('data', (d) => { out += String(d); if (out.length > MAX_OUTPUT) out = out.slice(0, MAX_OUTPUT); });
          local.stderr.on('data', (d) => { err += String(d); if (err.length > MAX_OUTPUT) err = err.slice(0, MAX_OUTPUT); });
          local.on('close', (code2) => { clearTimeout(timer2); finish(code2); });
          return;
        }
        finish(code);
      });
    });

    stdout.push(run.out);
    stderr.push(run.err);

    const marker = '__QUIZARENA_RESULTS__';
    const idx = run.out.lastIndexOf(marker);
    if (idx !== -1) {
      const jsonText = run.out.slice(idx + marker.length).trim();
      const parsed = JSON.parse(jsonText) as SubmissionTestResult[];
      results.push(...parsed);
      stdout[0] = run.out.slice(0, idx).trimEnd();
    } else {
      for (const test of tests) {
        results.push({
          testId: test.id,
          text: test.text,
          passed: false,
          message: run.timedOut ? 'Timed out' : run.err || 'Runner did not produce test results',
        });
      }
    }

    if (run.timedOut) {
      return { status: 'timeout', results, stdout: cap(stdout.join('\n')), stderr: cap(stderr.join('\n')) };
    }
    const allPassed = results.length > 0 && results.every((r) => r.passed);
    return {
      status: run.code === 2 ? 'error' : allPassed ? 'passed' : 'failed',
      results,
      stdout: cap(stdout.join('\n')),
      stderr: cap(stderr.join('\n')),
    };
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
}

export async function runChallenge(
  language: ChallengeLanguage,
  files: { name: string; content: string }[],
  tests: ChallengeTest[],
  timeoutMs = DEFAULT_TIMEOUT_MS,
): Promise<RunResult> {
  const normalized = normalizeFiles(files);
  if (language === 'python') return runPython(normalized, tests, timeoutMs);
  return runJsLike(language, normalized, tests, timeoutMs);
}
