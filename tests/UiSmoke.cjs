const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const http = require('node:http');
const path = require('node:path');
const { chromium } = require(process.env.RUKIA_PLAYWRIGHT_MODULE || 'playwright');

const root = path.resolve(__dirname, '..');
const pages = ['home', 'stats', 'triggers', 'zones', 'items', 'weapons', 'rules', 'info', 'custom', 'settings'];
const panes = ['profile', 'appearance', 'week', 'sources', 'cards', 'system'];
const types = { '.html': 'text/html', '.css': 'text/css', '.json': 'application/json', '.woff2': 'font/woff2', '.png': 'image/png' };
const weaponFixture = { total: 1, weapons: [{ name: 'Тестовый предмет', code: 'weapon_test', kind: 'pistol', damageBody: 22 }] };

async function serve(request, response) {
    try {
        const file = path.resolve(root, `.${new URL(request.url, 'http://127.0.0.1').pathname}`);
        if (!file.startsWith(root + path.sep)) {
            response.writeHead(404).end();
            return;
        }
        const data = file === path.join(root, 'data', 'weapons.json')
            ? JSON.stringify(weaponFixture)
            : await fs.readFile(file);
        response.writeHead(200, { 'Content-Type': types[path.extname(file)] || 'application/octet-stream' }).end(data);
    } catch {
        response.writeHead(404).end();
    }
}

async function checkView(page, name) {
    assert.equal(await page.locator('.view.active').getAttribute('id'), `view-${name}`);
    const active = page.locator(`[data-view="${name}"]`);
    assert.equal(await active.getAttribute('aria-current'), 'page');
    assert.equal((await page.locator('#pageHeading').textContent()).trim(), (await active.locator('span').first().textContent()).trim());
    const clipped = await page.locator('#content').evaluate(element => element.scrollWidth > element.clientWidth + 1);
    assert.equal(clipped, false, `Horizontal overflow in ${name} at ${page.viewportSize().width}px`);
}

async function main() {
    const server = http.createServer(serve);
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    const origin = `http://127.0.0.1:${server.address().port}`;
    let browser;
    try {
        browser = await chromium.launch({ channel: 'msedge' });
        const context = await browser.newContext({ viewport: { width: 1220, height: 790 }, reducedMotion: 'reduce' });
        const page = await context.newPage();
        const errors = [];
        page.on('pageerror', error => errors.push(error.message));
        await context.route(url => url.origin !== origin, route => route.fulfill({ status: 204, body: '' }));
        await page.addInitScript(() => {
            window.BinderHost = {
                send(message) {
                    if (message.cmd === 'saveTrigger') window.lastTriggerSave = message;
                    if (message.cmd === 'setOverlaySettings') window.lastOverlaySave = message;
                    if (message.cmd === 'setTriggerPasteMode') window.lastTriggerPasteMode = message.enabled;
                },
                copy(text) { window.lastCopied = text; return Promise.resolve(); },
                on(callback) { window.deliver = callback; },
            };
        });
        await page.goto(`${origin}/ui/index.html`);
        await page.waitForFunction(() => typeof window.deliver === 'function');
        assert.equal(await page.locator('.shell').evaluate(element => getComputedStyle(element).getPropertyValue('--accent').trim()), '#c0b2ff');
        await page.evaluate(() => window.deliver({
            type: 'state', enabled: 1, gender: 'male',
            triggers: [
                { trigger: 'test', text: 'Тестовая строка', category: 'Прочее', uses: 0 },
                { trigger: '.банк', text: '/ctp 315 -277 54', category: 'Телепорты', uses: 0 },
                { trigger: '.ответ', text: 'Ответ', category: 'Адм Ответы', uses: 0 },
            ],
        }));
        const engine = page.getByRole('switch', { name: 'Работа биндера' });
        assert.equal(await engine.getAttribute('aria-checked'), 'true');
        assert.equal(await page.locator('#engineLabel').textContent(), 'Включена');
        await page.evaluate(() => window.deliver({ type: 'state', enabled: 0 }));
        assert.equal(await engine.getAttribute('aria-checked'), 'false');
        assert.equal(await page.locator('#engineLabel').textContent(), 'Выключена');
        await page.evaluate(() => {
            document.querySelector('[data-interface-mode="lite"]').click();
            const today = new Date();
            const daily = [69, 48, 48, 39, 0, 54, 100].map((reports, index) => {
                const day = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 6 + index);
                const date = new Intl.DateTimeFormat('sv-SE', { dateStyle: 'short' }).format(day);
                return { date, reports };
            });
            window.deliver({ type: 'state', daily, today: { reports: 22 } });
        });
        assert.equal(await page.locator('#homeWeekTotal').textContent(), '280');
        assert.deepEqual(await page.locator('#homeWeek strong').allTextContents(), ['69', '48', '48', '39', '0', '54', '22']);
        assert.equal(await page.locator('#homeWeek li:last-child time').getAttribute('aria-current'), 'date');
        assert.equal(await page.locator('#homeTrendSeries circle').count(), 7);
        assert.equal(await page.locator('#homeTrendSeries').evaluate(series => series.getAnimations().length), 0);

        await page.locator('[data-interface-mode="normal"]').evaluate(button => button.click());
        for (const [view, series, counter, total] of [
            ['stats', '#statsTrendSeries', '#chartTotal', '358'],
            ['stats', '#statsTrendSeries', '#chartTotal', '358'],
            ['home', '#homeTrendSeries', '#homeWeekTotal', '280'],
            ['stats', '#statsTrendSeries', '#chartTotal', '358'],
            ['home', '#homeTrendSeries', '#homeWeekTotal', '280'],
        ]) {
            const result = await page.evaluate(async ({ view, series, counter }) => {
                const count = document.querySelector(counter);
                const graph = document.querySelector(series);
                const frames = [];
                const observer = new MutationObserver(() => frames.push(Number(count.textContent)));
                observer.observe(count, { childList: true });
                document.querySelector(`[data-view="${view}"]`).click();
                const [reveal] = graph.getAnimations();
                const start = count.textContent;
                window.deliver({ type: 'stats', enabled: 0 });
                const preserved = Boolean(reveal && reveal === graph.getAnimations()[0]);
                await reveal?.finished;
                observer.disconnect();
                return { start, preserved, frames };
            }, { view, series, counter });
            assert.equal(result.start, '0', `Initial count in ${view}`);
            assert.equal(result.preserved, true, 'A stats update restarted the chart');
            assert(result.frames.some(value => value > 0 && value < Number(total)),
                `No intermediate count in ${view}: ${result.frames.join(', ')}`);
            await page.waitForFunction(({ counter, total, series }) =>
                document.querySelector(counter).textContent === total && !document.querySelector(series).getAnimations().length,
            { counter, total, series });
        }
        for (const [width, height] of [[1440, 900], [1220, 790], [930, 620], [720, 520], [560, 400]]) {
            await page.setViewportSize({ width, height });
            for (const name of pages) {
                if (name === 'custom') {
                    await page.evaluate(() => window.deliver({ type: 'navigate', view: 'custom' }));
                } else {
                    if (await page.locator('#navToggle').isVisible()) await page.locator('#navToggle').click();
                    await page.locator(`[data-view="${name}"]`).click();
                }
                await checkView(page, name);
                if (name === 'info') {
                    await page.locator('[data-guide="contraband"]').waitFor();
                    const heights = await page.locator('#guideList .guide-card').evaluateAll(cards =>
                        cards.map(card => card.getBoundingClientRect().height));
                    assert(Math.max(...heights) - Math.min(...heights) < 1, `Guide cards differ in height at ${width}px`);
                }
                if (name === 'home' && width > 1100) {
                    const report = await page.locator('.hud-report').boundingBox();
                    const journal = await page.locator('.hud-log').boundingBox();
                    assert(report.width >= 400 && Math.abs(report.width - journal.width) < 1 && report.y < journal.y, 'Dashboard column is misaligned');
                }
                if (name === 'settings') {
                    for (const pane of panes) {
                        await page.locator(`[data-settings-tab="${pane}"]`).click();
                        assert.equal(await page.locator('.settings-pane.active').getAttribute('data-settings-pane'), pane);
                        await checkView(page, name);
                    }
                }
            }
        }
        const sizes = page.getByRole('group', { name: 'Размер окна' });
        const pasteToggle = page.getByRole('switch', { name: 'Вставка через Ctrl+V' });
        assert.equal(await pasteToggle.getAttribute('aria-checked'), 'false');
        await pasteToggle.click();
        assert.equal(await page.evaluate(() => window.lastTriggerPasteMode), 1);
        await page.evaluate(() => window.deliver({ type: 'state', pasteTriggers: 1 }));
        assert.equal(await pasteToggle.getAttribute('aria-checked'), 'true');
        await pasteToggle.click();
        assert.equal(await page.evaluate(() => window.lastTriggerPasteMode), 0);
        await sizes.getByRole('radio', { name: /Большой/ }).check();
        await page.evaluate(() => window.deliver({ type: 'state', overlay: { hotkey: 'F7', size: 'normal', opacity: 96 } }));
        assert.equal(await sizes.getByRole('radio', { name: /Большой/ }).isChecked(), true);
        await page.locator('#saveOverlaySettings').click();
        assert.equal(await page.evaluate(() => window.lastOverlaySave.size), 'large');
        await sizes.getByRole('radio', { name: /Большой/ }).press('ArrowLeft');
        assert.equal(await sizes.getByRole('radio', { name: /Обычный/ }).isChecked(), true);
        await page.locator('#previewOverlay').click();
        assert.equal(await page.evaluate(() => window.lastOverlaySave.size), 'normal');

        await page.evaluate(() => window.deliver({ type: 'navigate', view: 'triggers' }));
        await page.locator('#globalSearch').fill('test');
        const boxes = await page.locator('.trigger-head span').evaluateAll(cells => cells.map(cell => {
            const range = document.createRange();
            range.selectNodeContents(cell);
            const rect = range.getBoundingClientRect();
            return { left: rect.left, right: rect.right };
        }));
        assert(boxes.every((box, index) => !index || box.left > boxes[index - 1].right), 'Trigger headers overlap');
        assert.equal(await page.locator('.trigger-category').first().isVisible(), true);
        await page.locator('#triggerRows .copy-button').first().click();
        assert.equal(await page.evaluate(() => window.lastCopied), 'Тестовая строка');
        await page.locator('#navToggle').click();
        await page.locator('#sideNewTrigger').click();
        assert.equal(await page.locator('.modal:visible').count(), 1);
        assert.equal(await page.locator('.workspace').getAttribute('inert'), null);
        assert.equal(await page.locator('.shell').getAttribute('inert'), '');
        assert.equal(await page.locator('#triggerKeyInput').evaluate(input => input === document.activeElement), true);
        await page.locator('#cancelTrigger').focus();
        await page.keyboard.press('Tab');
        assert.equal(await page.locator('#triggerModalClose').evaluate(button => button === document.activeElement), true);
        await page.keyboard.press('Escape');
        assert.equal(await page.locator('.modal:visible').count(), 0);

        const categorySelect = page.getByLabel('Категория', { exact: true });
        await page.locator('#triggerRows .edit-trigger').first().click();
        assert.equal(await categorySelect.inputValue(), 'Прочее');
        await categorySelect.selectOption('Телепорты');
        await page.locator('#saveTrigger').click();
        assert.deepEqual(await page.evaluate(() => window.lastTriggerSave), {
            cmd: 'saveTrigger', original: 'test', trigger: 'test', category: 'Телепорты', text: 'Тестовая строка',
        });
        await page.keyboard.press('Escape');

        await page.locator('#navToggle').click();
        await page.locator('#sideNewTrigger').click();
        await page.locator('#triggerKeyInput').fill('.новый');
        await page.locator('#triggerTextInput').fill('Новый триггер');
        await categorySelect.selectOption({ label: 'Новая категория…' });
        await page.getByLabel('Название новой категории').fill('Свои ответы');
        await page.locator('#saveTrigger').click();
        assert.deepEqual(await page.evaluate(() => window.lastTriggerSave), {
            cmd: 'saveTrigger', original: '', trigger: '.новый', category: 'Свои ответы', text: 'Новый триггер',
        });
        await page.keyboard.press('Escape');

        await page.evaluate(() => window.deliver({ type: 'navigate', view: 'items' }));
        await page.locator('#itemGrid .item-open-button').first().press('Enter');
        await page.locator('#guideModalClose').waitFor();
        await page.keyboard.press('Escape');
        assert.equal(await page.locator('#itemGrid .item-open-button').first().evaluate(button => button === document.activeElement), true);

        await page.evaluate(() => window.deliver({ type: 'navigate', view: 'info' }));
        await page.locator('#globalSearch').fill('лосось');
        const frying = page.locator('[data-guide="fry"] [data-open-topic]');
        await frying.click();
        await page.locator('#topicModal[aria-hidden="false"]').waitFor();
        assert.match(await page.locator('#topicBody').textContent(), /Стальноголовый лосось/);
        assert.doesNotMatch(await page.locator('#topicBody').textContent(), /Краснопёрка/);
        await page.locator('#topicSearch').fill('');
        await page.locator('#topicBlocks').getByRole('button', { name: 'Мясо' }).click();
        assert.match(await page.locator('#topicBody').textContent(), /Койот/);
        assert.equal(await page.locator('.topic-reader').evaluate(element => element.scrollWidth > element.clientWidth + 1), false);
        await page.keyboard.press('Escape');
        assert.equal(await frying.evaluate(button => button === document.activeElement), true);
        assert.equal(await page.locator('#globalSearch').inputValue(), 'лосось');

        await page.locator('#globalSearch').fill('навыки персонажа');
        await page.locator('[data-guide="skills"] [data-open-topic]').click();
        await page.locator('#topicBody').getByRole('button', { name: /Сила/ }).first().click();
        assert.match(await page.locator('.topic-detail').textContent(), /strength/);
        assert.equal(await page.locator('.modal:visible').count(), 1);
        await page.locator('#topicFavorite').click();
        await page.locator('#topicClose').click();
        assert.equal(await page.locator('[data-guide="skills"] [data-guide-favorite]').getAttribute('aria-pressed'), 'true');
        await page.locator('#globalSearch').fill('дрон');
        await page.locator('[data-guide="cooldowns"] [data-open-topic]').click();
        assert.match(await page.locator('#topicBody').textContent(), /30 секунд.*1 минута/);
        const update = { version: '3.31', auto: 1, compiled: 1, state: 'available', latest: '3.32', notes: 'Тестовое обновление' };
        await page.evaluate(update => window.deliver({ type: 'state', update }), update);
        assert.equal(await page.locator('#updateModal').isVisible(), false);
        await page.keyboard.press('Escape');
        await page.locator('#updateModal').waitFor();
        assert.match(await page.locator('#updateModalTitle').textContent(), /3\.32/);
        await page.locator('#updateModalLater').click();
        assert.equal(await page.locator('#updateNotice').isVisible(), true);
        await page.locator('#updateNotice').click();
        await page.locator('#updateModal').waitFor();
        await page.locator('#updateModalLater').click();
        await page.evaluate(() => window.deliver({ type: 'state', update: { state: 'current' } }));
        await page.locator('#globalSearch').fill('');

        const sections = page.locator('#topicBlocks');
        const contraband = page.locator('[data-guide="contraband"] [data-open-topic]');
        for (const [width, height] of [[860, 550], [560, 400]]) {
            await page.setViewportSize({ width, height });
            await contraband.click();
            await page.locator('#topicModal[aria-hidden="false"]').waitFor();
            const buttons = sections.getByRole('button');
            assert.equal(await buttons.count(), 10);
            const layout = await sections.evaluate(nav => {
                const bounds = nav.getBoundingClientRect();
                const tabs = Array.from(nav.querySelectorAll('button'), button => button.getBoundingClientRect());
                return {
                    overflow: nav.scrollWidth > nav.clientWidth,
                    wrapped: tabs.at(-1).top > tabs[0].top,
                    fits: tabs.every(tab => tab.left >= bounds.left && tab.right <= bounds.right &&
                        tab.top >= bounds.top && tab.bottom <= bounds.bottom),
                };
            });
            assert.deepEqual(layout, { overflow: false, wrapped: true, fits: true }, `Subsection layout at ${width}px`);
            assert((await page.locator('#topicBody').boundingBox()).height >= 55, 'Topic content lost its reading area');
            await buttons.last().click();
            assert.equal(await buttons.last().getAttribute('aria-pressed'), 'true');
            await page.keyboard.press('Escape');
        }

        for (const [key, query] of [
            ['faqState', 'детектора лжи'],
            ['faqCrime', 'покинуть территорию'],
            ['faqSituations', 'Сейв друга'],
            ['faqMechanics', 'стартовых наборов'],
            ['faqModeration', 'отделам'],
            ['faqTimingAndCooking', 'мясо зайца'],
        ]) {
            await page.locator('#globalSearch').fill(query);
            await page.locator(`[data-guide="${key}"] [data-open-topic]`).click();
            await page.locator('#topicModal[aria-hidden="false"]').waitFor();
            const body = await page.locator('#topicBody').textContent();
            assert(body.toLowerCase().includes(query.toLowerCase()), `Search match missing in ${key}`);
            await page.keyboard.press('Escape');
        }
        await page.locator('#globalSearch').fill('');
        assert.deepEqual(errors, []);

        const themePreview = await context.newPage();
        await themePreview.goto(`${origin}/ui/overlay.html`);
        await page.bringToFront();
        await page.evaluate(() => window.deliver({ type: 'navigate', view: 'settings' }));
        await page.locator('[data-settings-tab="appearance"]').click();
        await page.locator('[data-theme-preset="black"]').click();
        assert.equal(await page.locator('[data-theme-preset="black"]').getAttribute('aria-pressed'), 'true');
        await page.waitForFunction(() => getComputedStyle(document.querySelector('.content')).backgroundColor === 'rgb(0, 0, 0)');
        await themePreview.waitForFunction(() => getComputedStyle(document.querySelector('.palette')).backgroundColor === 'rgb(0, 0, 0)');
        await themePreview.close();
        await page.reload();
        await page.waitForFunction(() => getComputedStyle(document.querySelector('.content')).backgroundColor === 'rgb(0, 0, 0)');

        await page.goto(`${origin}/ui/overlay.html`);
        for (const [width, height] of [[760, 500], [620, 410], [500, 340], [350, 280]]) {
            await page.setViewportSize({ width, height });
            await page.locator('#ruleFilters').selectOption('all');
            await page.locator('#search').fill('Правила');
            await page.waitForSelector('[data-copy-rule]');
            await page.locator('[data-copy-rule]').first().click();
            assert.equal(await page.locator('#copyStatus').textContent(), 'Правило скопировано');
            assert.equal(await page.locator('.palette').evaluate(element => element.scrollWidth > element.clientWidth + 1), false);
        }
        assert.deepEqual(errors, []);
        console.log('UI smoke passed for 10 views, 6 settings panes and 4 overlay sizes.');
    } finally {
        await browser?.close();
        server.close();
    }
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
