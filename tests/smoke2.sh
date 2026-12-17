#!/usr/bin/env bash
# 実機確認 2回目: chrony・Squid の許可の設定・監視（Zabbix 8.0 LTS）
L=full; x() { docker exec "clab-$L-$1" bash -c "$2"; }; n() { docker exec "clab-$L-$1" sh -c "$2"; }
r() { if eval "$2" >/dev/null 2>&1; then echo "OK  $1"; else echo "NG  $1"; fi; }
echo "== 0"; docker images --format '{{.Repository}}:{{.Tag}} {{.Size}}' | grep infralab; x dhcp1 "cat /opt/repo/MISSING; ls /opt/repo | grep -c rpm"
tail -3 .build-server.log 2>/dev/null; tail -3 .build-mon.log 2>/dev/null
n pc1 "ip addr add 192.168.10.101/24 dev eth1; ip route replace default via 192.168.10.254"
echo "== 1 chrony"
x log1 'dnf -y install chrony >/dev/null 2>&1; printf "local stratum 10\nallow 192.168.0.0/16\n" >> /etc/chrony.conf; systemctl enable --now chronyd; sleep 2; systemctl is-active chronyd; journalctl -u chronyd --no-pager | tail -4'
x web1 'dnf -y install chrony >/dev/null 2>&1; sed -i "/^pool /d;/^server /d" /etc/chrony.conf; echo "server 192.168.30.41 iburst" >> /etc/chrony.conf; systemctl enable --now chronyd; sleep 10; systemctl is-active chronyd; chronyc sources; chronyc tracking | head -3'
r "時刻: web1 が log1 に同期（^*）" 'x web1 "chronyc sources | grep \"^\\^\\*\""'
echo "== 2 Squid"
x proxy1 'dnf -y install squid >/dev/null 2>&1; grep -v "^#" /etc/squid/squid.conf | grep -v "^$"'
x proxy1 'cat > /etc/squid/squid.conf <<E
acl office src 192.168.10.0/24
acl ok_sites dstdomain .example.com 203.0.113.10
http_access allow office ok_sites
http_access deny all
http_port 3128
E
squid -k parse 2>&1 | tail -1; systemctl enable --now squid; sleep 4; systemctl is-active squid'
r "プロキシ: 許可した宛先は通る" 'n pc1 "curl -s -m5 -x http://192.168.40.11:3128 http://203.0.113.10/ | grep ok"'
r "プロキシ: 許可していない宛先は 403" 'n pc1 "curl -s -m5 -o /dev/null -w %{http_code} -x http://192.168.40.11:3128 http://203.0.113.99/ | grep 403"'
x proxy1 'tail -3 /var/log/squid/access.log'
echo "== 3 Zabbix"
x mon1 'rpm -q zabbix-server-pgsql zabbix-agent2 postgresql-server nginx; sleep 20; systemctl is-active postgresql zabbix-server nginx php-fpm zabbix-agent2; tail -3 /var/log/zabbix/zabbix_server.log'
echo "http: $(curl -s -m10 -o /dev/null -w '%{http_code}' http://localhost:8080/)"
curl -s -m10 -X POST -H 'Content-Type: application/json-rpc' -d '{"jsonrpc":"2.0","method":"apiinfo.version","params":[],"id":1}' http://localhost:8080/api_jsonrpc.php; echo
r "監視: 画面が開く(200)" '[ "$(curl -s -m10 -o /dev/null -w %{http_code} http://localhost:8080/)" = 200 ]'
x web1 'dnf -y install zabbix-agent2 >/dev/null 2>&1; rpm -q zabbix-agent2; sed -i "s/^Server=.*/Server=192.168.30.51/;s/^ServerActive=.*/ServerActive=192.168.30.51/;s/^Hostname=.*/Hostname=web1/" /etc/zabbix/zabbix_agent2.conf; systemctl enable --now zabbix-agent2; sleep 2; systemctl is-active zabbix-agent2'
r "監視: mon1 から web1 のエージェント(10050)に届く" 'x mon1 "timeout 3 bash -c \"</dev/tcp/192.168.30.21/10050\""'
r "監視: mon1 から pc1 のセグメントに届く" 'x mon1 "ping -c1 -W1 192.168.10.254"'
echo "== 9 資源"; free -m | sed -n 2p; docker stats --no-stream --format '{{.Name}} {{.MemUsage}} {{.CPUPerc}}' | sort; df -h / | tail -1; uptime
