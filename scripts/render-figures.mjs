import { chromium } from '@playwright/test';
import { spawn } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { setTimeout as sleep } from 'node:timers/promises';

const [slug, baseUrl] = process.argv.slice(2);
const outDir = 'static/images';
const figureRe = /^<figure class="([\w-]+)[^"]*">\n([\s\S]*?)^<\/figure>$/gm;

const body = readFileSync(0, 'utf8').replace(/^<(style|script)\b[^>]*>[\s\S]*?^<\/\1>\n?/gm, '');
const squash = (s) => s.replace(/\s+/g, ' ').trim();
const names = [];

const output = body.replace(figureRe, (_, name, inner) => {
  names.push(name);
  const alt = squash(inner.match(/aria-label="([^"]*)"/)?.[1] ?? name).replace(/[[\]]/g, '\\$&');
  const caption = squash(inner.match(/<figcaption>([\s\S]*?)<\/figcaption>/)?.[1] ?? '')
    .replace(/<\/?p>/g, '')
    .replace(/<code>(.*?)<\/code>/g, '`$1`')
    .replace(/<strong>(.*?)<\/strong>/g, '**$1**');
  const image = `![${alt}](${baseUrl}/images/${slug}-${name}.png)`;
  return caption ? `${image}\n\n${caption}` : image;
});

if (names.length) {
  mkdirSync(outDir, { recursive: true });
  const server = spawn('hugo', ['server', '--buildDrafts', '-p', '1313', '--watch=false'], { stdio: 'ignore' });
  let browser;
  try {
    browser = await chromium.launch({ executablePath: '/usr/bin/chromium' });
    const page = await browser.newPage({ deviceScaleFactor: 2, colorScheme: 'light' });
    const url = `http://localhost:1313/posts/${slug}/`;
    let loaded = false;
    for (let i = 0; i < 50 && !loaded; i++) {
      try { loaded = (await page.goto(url, { timeout: 5000 })).ok(); } catch {}
      if (!loaded) await sleep(300);
    }
    if (!loaded) throw new Error(`Could not load ${url}`);
    await page.evaluate(() => document.fonts.ready);
    const shots = [];
    for (const name of names) {
      const figure = page.locator(`figure.${name}`);
      const chart = figure.locator('.chart');
      const target = (await chart.count()) ? chart : figure;
      shots.push([`${outDir}/${slug}-${name}.png`, await target.screenshot()]);
    }
    for (const [path, png] of shots) {
      writeFileSync(path, png);
      console.error(`Rendered ${path}`);
    }
  } finally {
    await browser?.close();
    server.kill();
  }
}

process.stdout.write(output);
