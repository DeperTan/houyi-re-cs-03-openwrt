// SPDX-License-Identifier: GPL-2.0-only
// Check the LuCI view against fixtures. No RPC call or router is involved.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const dir = path.join(__dirname, '../config/luci');
const file = name => fs.readFileSync(path.join(dir, 'houyi-storage.' + name), 'utf8');
const menu = JSON.parse(file('menu.json'))['admin/system/houyi-storage'];
assert.equal(menu.action.path, 'system/houyi-storage');
const acl = JSON.parse(file('acl.json'))[menu.depends.acl[0]];
assert.deepEqual(acl.write, { uci: ['houyi'] });
const make = new Function('view', 'form', 'rpc', 'uci', 'document', 'L', file('js'));
const form = {
    Map: class {
        constructor(name) { assert.equal(name, 'houyi'); }
        section(_, id, type) {
            assert.equal(id, 'storage');
            assert.equal(type, 'storage');
            return this;
        }
        option(_, key) {
            this[key] = { values: [], value(v) { this.values.push(v); } };
            return this[key];
        }
        render() { return this; }
    }
};
async function test(lang, devices, expected) {
    const page = make({ extend: v => v }, form, {
        declare: ({ object, method }) => {
            assert.ok(acl.read.ubus[object].includes(method));
            return () => devices;
        }
    }, { load: k => assert.equal(k, 'houyi') }, { documentElement: { lang } },
    { resolveDefault: x => x });
    const map = page.render(await page.load());
    assert.match(map._status.cfgvalue(), expected);
    assert.deepEqual(map.mode.values, ['ro', 'rw', 'off']);
    assert.equal(map.mode.default, 'ro');
    assert.equal(map.mode.rmempty, false);
}
const p26 = { device: '/dev/mmcblk0p26', mount: '/srv/houyi-data', size: 50 * 2**30, avail: 40 * 2**30 };
Promise.all([
    test('zh-cn', [p26], /可用 40\.0 GiB \/ 50\.0 GiB/),
    test('en', [p26], /Free 40\.0 GiB/),
    test('zh-Hans', [], /未检测到/),
    test('en', [{ ...p26, device: '/dev/mmcblk0p23' }], /No p26/),
    test('en', null, /unavailable/)
]).then(() => console.log('PASS 5 storage UI cases'));
