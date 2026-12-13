const assert = require('node:assert/strict');
const { readFile } = require('node:fs/promises');
const { createServer } = require('node:http');
const path = require('node:path');
const { test } = require('node:test');
const { chromium } = require('playwright');
const memory = require('../memory.js');
const course = require('../data/courses/nevel-meade.json');
const player = require('../data/player.json');
const key = 'caddie:/golf-caddie/:memory:v1.3';

test('finds published scorecards on a fresh device and starts a searched course offline', async () => {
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
    await page.locator('[data-tab="home"]').click();
    const search = page.getByRole('searchbox');
    await search.fill('unlikelymissingcoursename');
    await page.getByText('No matching courses in this library.').waitFor();
    await search.fill('shepherdsville');
    await page.getByRole('button', {name:/Heritage Hill Golf Course/}).waitFor();
    await search.fill('');
    assert.equal(await page.locator('[data-course]').count(), 2);
    const saved = await page.evaluate(key => JSON.parse(localStorage.getItem(key)), key);
    assert.deepEqual(saved.active, source.active);
    assert.deepEqual(saved.history, source.history);
    await page.evaluate(() => navigator.serviceWorker.ready);
    await page.reload();
    await page.evaluate(() => navigator.serviceWorker.controller || new Promise(resolve =>
      navigator.serviceWorker.addEventListener('controllerchange',resolve,{once:true})));
    await page.context().setOffline(true);
    await page.reload();
    await page.getByRole('searchbox').fill('Kentucky heritage hill');
    await page.getByText('1 matching course', {exact:true}).waitFor();
    assert.equal(await page.locator('[data-course]:visible').count(), 1);
    await page.getByRole('button', { name: /Heritage Hill Golf Course/ }).click();
    await page.getByRole('button', { name: /Gold/ }).click();
    page.once('dialog', dialog => dialog.accept());
    await page.locator('#start-round').click();
    await page.locator('#to-game').click();
    await page.locator('#to-hole').click();
    assert.equal(await page.locator('.hole-distance b').innerText(), '490 yd');
    assert.equal(await page.locator('.hole-distance span').innerText(), 'Par 5');
    assert.equal(await page.locator('.layout-unavailable').count(), 1);
  } finally {
    await browser?.close();
    server.close();
  }
});
