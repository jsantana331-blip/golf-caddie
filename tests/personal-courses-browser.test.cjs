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

test('saves a personal course alongside an active round and plays it offline', async () => {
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
    await page.getByRole('button', { name: 'Add a course' }).click();
    await page.getByLabel('Course name').fill('Pilot Links');
    await page.getByLabel('Tee name').fill('Gold');
    for (let n = 1; n <= 18; n++) {
      await page.getByLabel('Hole ' + n + ' par', { exact: true }).fill('4');
      await page.getByLabel('Hole ' + n + ' yards', { exact: true }).fill(String(300 + n));
    }
    await page.getByRole('button', { name: 'Save tee to library' }).click();
    await page.getByRole('button', { name: 'Add another tee' }).waitFor();
    const saved = await page.evaluate(key => JSON.parse(localStorage.getItem(key)), key);
    assert.deepEqual(saved.active, source.active);
    assert.deepEqual(saved.history, source.history);
    await page.evaluate(() => navigator.serviceWorker.ready);
    await page.reload();
    await page.evaluate(() => navigator.serviceWorker.controller || new Promise(resolve =>
      navigator.serviceWorker.addEventListener('controllerchange',resolve,{once:true})));
    await page.context().setOffline(true);
    await page.reload();
    await page.getByRole('searchbox').fill('links');
    assert.equal(await page.locator('[data-course]:visible').count(), 1);
    await page.getByRole('button', { name: /Pilot Links/ }).click();
    await page.getByRole('button', { name: /Gold/ }).click();
    page.once('dialog', dialog => dialog.accept());
    await page.locator('#start-round').click();
    await page.locator('#to-game').click();
    await page.locator('#to-hole').click();
    assert.equal(await page.locator('.hole-distance b').innerText(), '301 yd');
    assert.equal(await page.locator('.hole-distance span').innerText(), 'Par 4');
    assert.equal(await page.locator('.layout-unavailable').count(), 1);
  } finally {
    await browser?.close();
    server.close();
  }
});
