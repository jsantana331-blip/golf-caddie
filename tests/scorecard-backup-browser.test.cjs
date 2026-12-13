const assert = require('node:assert/strict');
const { readFile, writeFile } = require('node:fs/promises');
const { createServer } = require('node:http');
const path = require('node:path');
const { test } = require('node:test');
const { chromium } = require('playwright');
const memory = require('../memory.js');
const results = require('../results.js');
const course = require('../data/courses/nevel-meade.json');
const player = require('../data/player.json');
const key = 'caddie:/golf-caddie/:memory:v1.3';

test('exports saved PWA history and active state without modifying the source', async () => {
  const config = memory.courseRound(course, 'blue', player);
  const initial = memory.empty();
  initial.active = memory.create(config, player, 'prior-round', '2026-01-01T12:00:00Z');
  initial.active.results[1] = { score: 5, putts: 0, penalties: 0, gir: false, note: 'Fixture only' };
  const source = memory.complete(initial, '2026-01-01T13:00:00Z');
  source.active = memory.migrate({ version: 1, activeHole: 8, results: { 1: { score: 4, penalties: 0 } } },
    config, player, 'previous-key').active;

  const root = path.resolve(__dirname, '..');
  const mime = { '.js': 'application/javascript', '.css': 'text/css', '.json': 'application/json' };
  const server = createServer(async (request, response) => {
    const filename = new URL(request.url, 'http://localhost').pathname.replace(/^\/golf-caddie\//, '') || 'index.html';
    if (!/^[\w./-]+$/.test(filename) || filename.split('/').includes('..')) return response.writeHead(404).end();
    try {
      const body = await readFile(path.join(root, filename));
      response.writeHead(200, { 'Content-Type': mime[path.extname(filename)] || 'text/html' }).end(body);
    } catch { response.writeHead(404).end(); }
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  let browser;
  try {
    browser = await chromium.launch(process.env.BROWSER_PATH ? { executablePath: process.env.BROWSER_PATH } : { channel: 'msedge' });
    const page = await browser.newPage({ acceptDownloads: true });
    await page.addInitScript(({ key, source }) => {
      if (!localStorage.getItem(key)) localStorage.setItem(key, JSON.stringify(source));
    }, { key, source });
    await page.goto('http://127.0.0.1:' + server.address().port + '/golf-caddie/');
    await page.locator('[data-tab="rounds"]').click();
    const button = page.getByRole('button', { name: 'Export scorecard backup' });
    page.once('dialog', dialog => dialog.dismiss());
    await button.click();
    assert.equal(await page.evaluate(key => localStorage.getItem(key), key), JSON.stringify(source));
    page.once('dialog', dialog => dialog.accept());
    const downloadEvent = page.waitForEvent('download');
    await button.click();
    const download = await downloadEvent;
    assert.equal(download.suggestedFilename(), 'caddie-scorecards.json');
    const archive = await readFile(await download.path(), 'utf8');
    assert.equal(archive, memory.exportBackup(source));
    assert.equal(await page.evaluate(key => localStorage.getItem(key), key), JSON.stringify(source));
    const stats = results.stats(config.holes, source.active.results);
    assert.deepEqual([stats.played, stats.score, stats.relative], [1, 4, 0]);
    if (process.env.CADDIE_PARITY_OUTPUT) await writeFile(process.env.CADDIE_PARITY_OUTPUT, archive);
  } finally {
    await browser?.close();
    server.close();
  }
});
