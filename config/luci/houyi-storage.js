'use strict';
'require view';
'require form';
'require rpc';
'require uci';

// SPDX-License-Identifier: GPL-2.0-only
const mounts = rpc.declare({ object: 'luci', method: 'getMountPoints', expect: { result: [] } });
const zh = /^zh/i.test(document.documentElement.lang || navigator.language || '');
const t = (cn, en) => zh ? cn : en;
const gib = bytes => (bytes / 1073741824).toFixed(1) + ' GiB';

return view.extend({
    load: function() {
        return Promise.all([ L.resolveDefault(mounts(), null), uci.load('houyi') ]);
    },

    render: function(data) {
        const m = new form.Map('houyi', t('eMMC 数据盘', 'eMMC data partition'),
            t('只处理原厂布局的 p26。保留已有挂载配置，不格式化、不修复，也不自动开启网络共享。',
              'Only stock-layout p26 is eligible. Existing mounts take priority. No formatting, repairs or network sharing.'));
        const s = m.section(form.NamedSection, 'storage', 'storage');
        const status = s.option(form.DummyValue, '_status', t('当前挂载', 'Current mount'));
        status.cfgvalue = function() {
            if (!Array.isArray(data[0]))
                return t('无法读取挂载状态', 'Mount status unavailable');
            const disk = data[0].find(p => p.device === '/dev/mmcblk0p26');
            if (!disk)
                return t('未检测到 p26 挂载。可在系统日志中查看 houyi-storage 记录。',
                         'No p26 mount detected. Check the system log for houyi-storage.');
            return disk.mount + ' · ' + t('可用 ', 'Free ') + gib(disk.avail) + ' / ' + gib(disk.size);
        };

        const mode = s.option(form.ListValue, 'mode', t('下次启动', 'Next boot'),
            t('保存并应用后，重启路由器生效。只挂载状态正常的 ext4 到 /srv/houyi-data。选择读写前请先备份。关闭此功能不会卸载已在使用的磁盘。',
              'Save and apply, then reboot. Only clean ext4 is mounted at /srv/houyi-data. Back up before enabling writes. Disabling this feature will not unmount an active volume.'));
        mode.value('ro', t('只读（默认）', 'Read-only (default)'));
        mode.value('rw', t('读写', 'Read/write'));
        mode.value('off', t('关闭自动挂载', 'Disable automatic mounting'));
        mode.default = 'ro';
        mode.rmempty = false;
        return m.render();
    }
});
