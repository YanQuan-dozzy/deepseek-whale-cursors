// SPDX-License-Identifier: GPL-3.0-only
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const {bitmap, cursor, ani} = require('./encode');

const sizes = [32, 40, 48, 56, 64, 80, 96, 128];
// Keep the RIFF icon chunks small enough for the Windows animated cursor loader.
const motionSizes = [32, 40, 48, 56, 64, 96];

async function render(filename, role) {
  const image = sharp(filename, {limitInputPixels: 4096 * 4096});
  const meta = await image.metadata();
  if (meta.format !== 'png' || meta.width !== meta.height || !meta.hasAlpha) {
    throw new Error('Expected a square transparent PNG: ' + filename);
  }
  const images = await Promise.all(sizes.map(async size => {
    let scaled = image.clone().resize(size, size, {kernel: 'lanczos3'}).toColourspace('srgb').ensureAlpha();
    if (size <= 64) scaled = scaled.sharpen({sigma: 0.51, m1: 0.45, m2: 1.65, x1: 1, y2: 16, y3: 13});
    const rgba = await scaled.raw().toBuffer();
    return {size, buf: bitmap(size, rgba)};
  }));
  return {
    still: cursor(role, images),
    motion: cursor(role, images.filter(i => motionSizes.includes(i.size)))
  };
}

async function main() {
  const [profile, directory] = process.argv.slice(2);
  const profiles = new Set(Object.values(require('../themes.json')).map(t => t.profile));
  if (!profiles.has(profile) || !directory) {
    throw new Error('Usage: npm run build -- <' + [...profiles].join('|') + '> <input-directory>');
  }
  const roles = require('../profiles/' + profile + '.json');
  const output = path.resolve(__dirname, '../dist', profile);
  const jobs = roles.map(role => {
    const {id, x, y, rates} = role;
    if (!/^[A-Za-z]+$/.test(id) || ![x,y].every(n => Number.isFinite(n) && n >= 0 && n < 64)) {
      throw new Error('Invalid cursor ID or hotspot: ' + id);
    }
    if (!rates.length || (rates.length > 1 && !rates.every(n => Number.isSafeInteger(n) && n > 0))) {
      throw new Error('Invalid animation timing: ' + id);
    }
    const files = rates.map((_, i) => path.join(directory, id + '_' + i + '.png'));
    for (const file of files) fs.accessSync(file, fs.constants.R_OK);
    return {role, files};
  });
  for (const sub of ['Cursors', 'Motion']) fs.mkdirSync(path.join(output,sub), {recursive:true});
  for (const {role, files} of jobs) {
    const frames = [];
    for (const file of files) {
      const frame = await render(file, role);
      if (!frames.length) fs.writeFileSync(path.join(output,'Cursors',role.id+'.cur'),frame.still);
      frames.push(frame.motion);
    }
    if (frames.length > 1) fs.writeFileSync(path.join(output,'Motion',role.id+'.ani'),ani(frames,role.rates));
  }
  console.log('Built ' + jobs.length + ' cursor roles in ' + output);
}
main().catch(error => { console.error(error.message); process.exitCode = 1; });
