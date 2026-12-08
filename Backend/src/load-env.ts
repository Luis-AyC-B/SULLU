import { existsSync, readFileSync } from 'fs';
import { resolve } from 'path';

function parseEnvFile(filePath: string): void {
  if (!existsSync(filePath)) return;
  const content = readFileSync(filePath, 'utf8');
  for (const rawLine of content.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const eqIdx = line.indexOf('=');
    if (eqIdx <= 0) continue;
    const key = line.slice(0, eqIdx).trim();
    let val = line.slice(eqIdx + 1).trim();
    if (
      (val.startsWith('"') && val.endsWith('"')) ||
      (val.startsWith("'") && val.endsWith("'"))
    ) {
      val = val.slice(1, -1);
    }
    if (process.env[key] === undefined) {
      process.env[key] = val;
    }
  }
}

const envCandidates =
  process.env.NODE_ENV === 'production'
    ? ['.env.production', '.env']
    : ['.env', '.env.production'];

for (const candidate of envCandidates) {
  parseEnvFile(resolve(process.cwd(), candidate));
}
