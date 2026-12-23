// Collects the licence of everything that ships in the app, for Settings > Licences.
// The packages come from what esbuild really bundled, so the list can't fall behind.
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';

const here = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(here(path), 'utf8').trim();

/** For the packages that name a licence but leave out its text. */
const mit = (holder) => `MIT License

Copyright (c) ${holder}

Permission is hereby granted, free of charge, to any person obtaining a copy
${read('../LICENSE').split('obtaining a copy\n')[1]}`;

function packageOf(input) {
  const parts = input.split('node_modules/');
  if (parts.length < 2 || input.startsWith('(disabled)')) return null;
  const last = parts.pop().split('/');
  return [...parts, last.slice(0, last[0].startsWith('@') ? 2 : 1).join('/')].join('node_modules/');
}

export function writeLicences(metafile, out) {
  const folders = new Set();
  for (const { inputs } of Object.values(metafile.outputs)) {
    for (const [input, { bytesInOutput }] of Object.entries(inputs)) {
      const folder = bytesInOutput > 0 && packageOf(input);
      if (folder) folders.add(folder);
    }
  }
  const found = new Map();
  for (const folder of folders) {
    const { name, license = 'See below', author } = JSON.parse(read(`${folder}/package.json`));
    const file = readdirSync(here(folder)).find((file) => /^(licen[sc]e|copying)/i.test(file));
    if (/GPL/.test(license)) throw new Error(`${name} is ${license}, which asks for more than a notice. Decide what to do about it.`);
    const holder = name.startsWith('@arx-research/') ? 'Arx Research' : (author?.name ?? author ?? name);
    if (!file && license !== 'MIT') throw new Error(`${name} is ${license} but doesn't include its licence. Add it by hand.`);
    const text = file ? read(`${folder}/${file}`) : mit(holder);
    // Two versions of a package usually share one licence.
    found.set(`${name}\n${text}`, { name, licence: license, text });
  }
  const packages = [...found.values()].sort((a, b) => a.name.localeCompare(b.name));
  const list = [
    { name: 'Reown Swift', licence: 'WalletConnect Community License', text: `Portions © 2025 Reown, Inc. All Rights Reserved\n\n${read('licences/reown.txt')}` },
    { name: 'Yttrium', licence: 'Apache-2.0', text: read('licences/yttrium.txt') },
    { name: 'Allo', licence: 'SIL Open Font License', text: read('../ios/Matchhead/Resources/Allo-OFL.txt') },
    ...packages,
  ];
  writeFileSync(out, `${JSON.stringify(list, null, 1)}\n`);
}
