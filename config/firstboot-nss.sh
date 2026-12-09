#!/bin/sh

uci -q get nss.general >/dev/null || uci set nss.general=nss
uci set nss.general.enabled='0'
uci set nss.general.firmware='12.2'
uci set nss.general.wifi_offload='1'
uci commit nss

uci set firewall.@defaults[0].flow_offloading='0'
uci set firewall.@defaults[0].flow_offloading_hw='0'
uci commit firewall

# Configure uplinks and policy routing before enabling the multi-WAN service.
if [ -x /etc/init.d/mwan3 ]; then
    /etc/init.d/mwan3 disable
fi

exit 0
