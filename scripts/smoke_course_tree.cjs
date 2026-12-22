'use strict';

// Exercise the compiled client with isolated API fixtures; no production writes.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const net = require('node:net');
const {spawn} = require('node:child_process');
const {once} = require('node:events');

function argument(name) {
  const index = process.argv.indexOf(name);
  return index < 0 ? undefined : process.argv[index + 1];
}

function playwright() {
  if (process.env.TUTOR_PLAYWRIGHT_MODULE) {
    return require(process.env.TUTOR_PLAYWRIGHT_MODULE);
  }
  return require('playwright');
}

async function main() {
  const {chromium} = playwright();
  const buildRoot = argument('--build-root');
  let url = argument('--url');
  assert(Boolean(buildRoot) !== Boolean(url), 'Specify --build-root or --url');
  const output = argument('--output') || fs.mkdtempSync(path.join(os.tmpdir(), 'tutor-tree-smoke-'));
  fs.mkdirSync(output, {recursive: true});
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'tutor-tree-site-'));
  let server, browser;
  const checks = [], errors = [], assets = new Set();
  let page;
  try {
    if (buildRoot) {
      const manifest = JSON.parse(fs.readFileSync(path.join(buildRoot, 'release.json'), 'utf8'));
      const target = path.resolve(temporary, manifest.baseHref.replace(/^\/+/, ''));
      fs.mkdirSync(path.dirname(target), {recursive: true});
      fs.symlinkSync(path.resolve(buildRoot), target, 'junction');
      const listener = net.createServer();
      listener.listen(0, '127.0.0.1');
      await once(listener, 'listening');
      const port = listener.address().port;
      await new Promise(resolve => listener.close(resolve));
      server = spawn(process.execPath, [path.join(__dirname, 'support/serve_web_candidate.js'),
        '--root', temporary, '--port', String(port)], {stdio: ['ignore', 'pipe', 'pipe']});
      let serverError = '';
      server.stderr.on('data', chunk => { serverError += chunk; });
      server.on('error', error => { serverError += error.message; });
      url = `http://127.0.0.1:${port}${manifest.baseHref}`;
      let ready = false;
      for (let attempt = 0; attempt < 50; attempt++) {
        if (server.exitCode !== null) throw Error(`Candidate server exited: ${serverError}`);
        try {
          if ((await fetch(url)).ok) { ready = true; break; }
        } catch (_) { /* Wait for this owned server to start listening. */ }
        await new Promise(resolve => setTimeout(resolve, 100));
      }
      assert(ready, `Candidate server did not start: ${serverError}`);
    }
    const manifest = await (await fetch(new URL('release.json', url))).json();
    const expectedRelease = argument('--expected-release');
    if (expectedRelease) assert.equal(manifest.releaseId, expectedRelease);
    browser = await chromium.launch({headless: true,
      ...(process.env.CHROME_EXECUTABLE
        ? {executablePath: process.env.CHROME_EXECUTABLE} : {channel: 'chrome'})});
    for (const width of [1100, 390]) {
      const context = await browser.newContext({viewport: {width, height: 850}, serviceWorkers: 'block'});
      try {
        page = await context.newPage();
        page.setDefaultTimeout(15000);
        page.on('pageerror', error => errors.push(error.message));
        page.on('console', message => {
          if (/exception was thrown|RenderFlex overflow/i.test(message.text())) errors.push(message.text());
        });
        page.on('request', request => {
          if (new URL(request.url()).pathname.endsWith('/main.dart.js')) assets.add(request.url());
        });
        const course = {id: 22, title: 'Tree regression', student_id: 73, bundle_version_id: 1,
          nodes: [{id: '1', title: 'Chapter one', leaf: false},
            {id: '1.1', title: 'First topic', leaf: true},
            {id: '1.2', title: 'Second topic', leaf: true}], progress: {}};
        await context.route('https://api.tutor1on1.org/**', async route => {
          const request = route.request(), pathname = new URL(request.url()).pathname;
          let data;
          if (pathname.endsWith('/auth/login')) {
            data = {access_token: 'fixture.' + Buffer.from(JSON.stringify({sub: 73,
              device_session_nonce: 'tree-regression'})).toString('base64url') + '.signature', refresh_token: 'fixture'};
          } else if (pathname.endsWith('/account/profile')) {
            data = {user_id: 73, username: 'Tree fixture', role: 'student', is_teacher: false};
          } else if (pathname.endsWith('/learning/capabilities')) data = {protocol: 3};
          else if (pathname.endsWith('/student/device/heartbeat')) data = {ok: true};
          else if (pathname.endsWith('/learning/courses')) data = [course];
          else if (pathname.endsWith('/learning/courses/22')) data = course;
          else if (pathname.endsWith('/learning/mistakes')) data = [];
          else if (pathname.endsWith('/learning/settings')) data = {data: {}, revision: 0};
          else {
            errors.push(`Unexpected API request: ${request.method()} ${pathname}`);
            return route.fulfill({status: 404, json: {message: 'Unexpected fixture request'}});
          }
          return route.fulfill({json: data});
        });
        const enableSemantics = async () => {
          const placeholder = page.locator('flt-semantics-placeholder');
          await placeholder.waitFor({state: 'attached'});
          await placeholder.evaluate(element => element.click());
        };
        const fill = async (name, value) => {
          const field = page.getByRole('textbox', {name, exact: true});
          await field.click();
          await page.waitForTimeout(250); // Flutter must finish focusing its editable DOM node.
          await field.fill(value);
        };
        const root = () => page.getByRole('button', {name: 'Tree regression · 0%', exact: true});
        const branch = () => page.getByRole('button', {name: /^1\s+Chapter one · 0%$/});
        const leaf = () => page.getByRole('button', {name: /^1\.1\s+.* · 0%$/});
        const openCourse = async () => {
          await page.getByRole('button', {name: 'Tree regression', exact: true}).click();
          await root().waitFor();
        };
        const rootState = async expanded => {
          await page.waitForFunction(({expanded}) => {
            const saved = JSON.parse(localStorage.getItem('tutor.tree_view.v1:73:22:73') || 'null');
            return saved && saved.expanded.includes('math') === expanded;
          }, {expanded});
          await branch().waitFor({state: expanded ? 'visible' : 'detached'});
        };
        await page.goto(url);
        await enableSemantics();
        await fill('Username', 'fixture');
        await fill('Password', 'fixture');
        await page.getByRole('button', {name: 'Continue', exact: true}).click();
        await openCourse();
        await leaf().waitFor();
        // Both transitions must work repeatedly, including the special root node.
        for (let cycle = 0; cycle < 2; cycle++) {
          await root().click(); await rootState(false);
          await root().click(); await rootState(true);
          await leaf().waitFor();
        }
        checks.push(`${width}px: root collapse/reopen twice restores descendants`);
        await branch().click(); await leaf().waitFor({state: 'detached'});
        await root().click(); await rootState(false);
        await root().click(); await rootState(true);
        assert.equal(await leaf().count(), 0, 'Root reopening must preserve a collapsed branch');
        await branch().click(); await leaf().waitFor();
        checks.push(`${width}px: ordinary branch toggles and survives root collapse/reopen`);
        await root().click(); await rootState(false);
        await page.getByRole('button', {name: 'Back', exact: true}).click();
        await openCourse(); await rootState(false);
        await root().click(); await rootState(true);
        await root().click(); await rootState(false);
        await page.reload(); await enableSemantics(); await openCourse(); await rootState(false);
        await root().click(); await rootState(true);
        checks.push(`${width}px: saved collapsed root reopens after route return and full reload`);
        await root().click(); await rootState(false);
        await fill('Search knowledge points', '1.1');
        await page.getByRole('button', {name: '1.1', exact: true}).click();
        await rootState(true); await leaf().waitFor();
        await leaf().click(); await leaf().waitFor(); await branch().waitFor();
        checks.push(`${width}px: search reveals a leaf beneath a collapsed root; leaf selection remains usable`);
        assert([...assets].every(asset => new URL(asset).pathname === `${manifest.baseHref}main.dart.js`),
          'Loaded runtime differs from the checked release manifest');
        assert(assets.size > 0, 'No compiled runtime observed');
        assert.deepEqual(errors, []);
        await page.screenshot({path: path.join(output, `tree-${width}.png`)});
      } catch (error) {
        if (page) {
          fs.writeFileSync(path.join(output, 'failure.txt'), await page.locator('body').ariaSnapshot());
          await page.screenshot({path: path.join(output, 'failure.png')});
        }
        throw error;
      } finally {
        await context.close();
        page = undefined;
      }
    }
    fs.writeFileSync(path.join(output, 'result.json'), JSON.stringify({ok: true,
      releaseId: manifest.releaseId, checks, assets: [...assets], errors}, null, 2));
    console.log(`PASS course tree browser checks: ${manifest.releaseId}\n${checks.join('\n')}\nEvidence: ${output}`);
  } catch (error) {
    fs.writeFileSync(path.join(output, 'result.json'), JSON.stringify({ok: false,
      error: error.message, checks, assets: [...assets], errors}, null, 2));
    console.error(`Course tree browser check failed. Evidence: ${output}`);
    throw error;
  } finally {
    if (browser) await browser.close();
    if (server && server.exitCode === null) {
      server.kill();
      await once(server, 'exit');
    }
    fs.rmSync(temporary, {recursive: true, force: true});
  }
}

main().catch(error => { console.error(error); process.exitCode = 1; });
