// Écrit build/version.json (même numéro que package.json) après chaque construction.
import { readFileSync, writeFileSync } from 'node:fs';
const { version } = JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf8'));
writeFileSync(new URL('../build/version.json', import.meta.url), JSON.stringify({ version }) + '\n');
console.log(`version.json : ${version}`);
