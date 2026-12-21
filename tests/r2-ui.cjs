// SPDX-License-Identifier: GPL-2.0-only
// node tests/r2-ui.cjs <unpacked-r2-root>. Only use trusted local builds.
// The KuCat code runs with a mock DOM and the first-boot hook has a mock UCI.
'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

if (process.argv.length !== 3)
    throw new Error('Usage: node tests/r2-ui.cjs <unpacked-r2-root>');
const read = file => fs.readFileSync(path.join(process.argv[2], file), 'utf8');
const config = read('etc/config/luci');
const language = read('etc/uci-defaults/zz-houyi-r2-language');
const menu = read('www/luci-static/resources/menu-kucat.js');
const runtime = read('usr/share/ucode/luci/runtime.uc');

assert.match(config, /config core 'main'\s+option lang 'en'/);
assert.match(read('etc/uci-defaults/luci-i18n-base-zh-cn'), /luci\.languages\.zh_cn=/);
assert.ok(read('usr/lib/lua/luci/i18n/base.zh-cn.lmo').length > 0);
const mock = String.raw`
    scenario=$1
    # No fallback to the host's utilities.
    PATH=/nonexistent
    uci() {
        case "$*" in
            '-q get luci.main') [ "$scenario" != broken ] && echo core ;;
            '-q get luci.main.lang')
                case "$scenario" in
                    missing) return 1 ;;
                    failed) echo auto ;;
                    *) echo "$scenario" ;;
                esac ;;
            '-q set luci.main.lang=en')
                [ "$scenario" != failed ] || return 1
                echo en ;;
            *) exit 99 ;;
        esac
    }
`;
for (const [value, output, code] of [
    ['auto', 'en', 0], ['missing', 'en', 0], ['en', '', 0], ['zh_cn', '', 0],
    ['fr', '', 0], ['broken', '', 1], ['failed', '', 1]
]) {
    const r = spawnSync('sh', ['-s', '--', value], { input: mock + language, encoding: 'utf8' });
    if (r.error) throw r.error;
    assert.equal(r.status, code, value + ': ' + r.stderr);
    assert.equal(r.stdout.trim(), output, value);
}
console.log('PASS English default, Chinese catalog and 7 UCI migration cases');

// LuCI derives the JS URL from this template. Test both a fixed firmware
// timestamp and a later APK installation. The template is valid JS too.
const suffix = runtime.split('\n').filter(line =>
    line.includes('self.env.pkgs_update_time = ') && line.includes('houyi-r2-ui1'));
assert.equal(suffix.length, 1);
for (const t of [1796740403, 1796740404]) {
    const self = { env: { pkgs_update_time: t } };
    new Function('self', suffix[0])(self);
    assert.equal(self.env.pkgs_update_time, t + '-houyi-r2-ui1');
}
console.log('PASS LuCI resource version changes after firmware and package updates');

const create = new Function('baseclass', 'localStorage', 'document', 'console', menu);
const oldKey = 'luci-menu-category';
const key = 'houyi-menu-category-v1';
for (const previous of [undefined, 'basic', 'allmenu', 'invalid']) {
    const data = new Map();
    if (previous !== undefined) data.set(oldKey, previous);
    const store = {
        getItem(k) { return data.get(k) ?? null; },
        setItem(k, v) { data.set(k, v); }
    };
    function load() {
        const ui = create({ extend: obj => obj }, store, { querySelector: () => null },
            { warn() {}, error() {}, log() {} });
        ui.applyCategoryFilter = category => { ui.displayed = category; };
        ui.loadSavedCategory();
        return ui;
    }
    let ui = load();
    assert.equal(ui.currentCategory, 'allmenu');
    for (const next of ['basic', 'allmenu']) {
        ui.toggleCategory();
        assert.equal(ui.displayed, next);
        assert.equal(data.get(key), next);
        assert.equal(data.get(oldKey), previous);
        ui = load();
        assert.equal(ui.currentCategory, next);
    }
}
console.log('PASS 4 KuCat legacy preferences, both switches and reloads');
