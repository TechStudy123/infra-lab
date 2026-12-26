#!/usr/bin/env bash
# 各回が終わったときの設定を当てる（章の開始の状態を作るときに使う）
#   steps.sh <章> [何本目のハンズオン] … その章（その回）の開始の状態にする（前までの設定を順に当てる）
#   steps.sh --until <回>           … その回が終わった状態にする（動作の確認用）
cd "$(dirname "$0")"
P=clab-site
x() { local n=$1; shift; docker exec "$P-$n" bash -c "$*" </dev/null; }
s() { local n=$1; shift; docker exec "$P-$n" sh -c "$*" </dev/null; }
has() { docker inspect "$P-$1" >/dev/null 2>&1; }
put() { [ -d "files/$1/$2" ] && has "$2" && (cd "files/$1/$2" && find . -type f | tar --owner=0 --group=0 -cf - -T -) | docker exec -i "$P-$2" tar -C / -xmf -; }
inst() { local n=$1; shift; x "$n" "dnf -y -q install $* >/dev/null 2>&1; rpm -q $* >/dev/null"; }
all() { for f in files/$1/*/; do put "$1" "$(basename "$f")"; done; }
SRV="dhcp1 dns1 dns2 web1 web2 lb1 lb2 proxy1"

s_2_4() { s l3sw 'for i in 2 3 4 5 6 7 8 9 10 11; do bridge vlan add dev eth$i vid 30 pvid untagged; done; bridge vlan add dev br0 vid 30 self; ip link add link br0 name vlan30 type vlan id 30; ip link set vlan30 up'; }
s_2_6() { s l3sw 'ip addr add 192.168.30.254/24 dev vlan30'; s fw1 'ip route add 192.168.30.0/24 via 10.0.0.1'; }
s_3_2() { inst dhcp1 kea && all 3-2 && x dhcp1 'kea-dhcp4 -t /etc/kea/kea-dhcp4.conf >/dev/null 2>&1 && systemctl -q enable --now kea-dhcp4'; }
s_3_4() { all 3-4; x dhcp1 'systemctl restart kea-dhcp4'; s l3sw 'dnsmasq --test 2>/dev/null; dnsmasq'; sleep 1; for p in pc1 pc2; do s $p 'ip route flush dev eth1; ip addr flush dev eth1; udhcpc -i eth1 -b -p /run/dhcp.pid >/dev/null 2>&1'; done; }
s_4_2() { inst dns1 bind && all 4-2 && x dns1 'named-checkconf -z >/dev/null && systemctl -q enable --now named'; }
s_4_4() { all 4-4; x dns1 'named-checkconf && rndc reload >/dev/null'; }
s_4_6() { all 4-6; x dns1 'named-checkconf -z >/dev/null && rndc reload >/dev/null'; }
s_5_2() { inst web1 httpd && all 5-2 && x web1 'httpd -t 2>/dev/null; systemctl -q enable --now httpd'; }
s_5_3() { all 5-3; x dns1 'rndc reload >/dev/null'; }
s_5_5() { inst proxy1 squid && all 5-5 && x proxy1 'squid -k parse >/dev/null 2>&1; systemctl -q enable --now squid'; }
s_6_0() { ( inst web2 httpd; put 6-0 web2; x web2 'systemctl -q enable --now httpd' ) & ( inst lb2 haproxy keepalived; put 6-0 lb2; x lb2 'systemctl -q enable --now haproxy keepalived' ) & wait; }
s_6_3() { inst dns2 bind; all 6-3; x dns1 'named-checkconf -z >/dev/null && rndc reload >/dev/null'; x dns2 'systemctl -q enable --now named'; }
s_6_4() { all 6-4; x dhcp1 'systemctl restart kea-dhcp4'; x proxy1 'squid -k reconfigure'; for p in pc1; do s $p 'kill -USR1 $(cat /run/dhcp.pid)'; done; }
s_6_6() { inst lb1 haproxy && all 6-6 && x lb1 'haproxy -c -q -f /etc/haproxy/haproxy.cfg && systemctl -q enable --now haproxy'; }
s_6_8() { inst lb1 keepalived && all 6-8 && x lb1 'keepalived -t && systemctl -q enable --now keepalived'; x dns1 'rndc reload >/dev/null'; }
s_7_4() { all 7-4; for n in l3sw fw1; do s $n 'nft -c -f /etc/nftables.d/filter.nft && nft -f /etc/nftables.d/filter.nft'; done; }
s_7_6() { s adm1 'mkdir -p /root/ca && cd /root/ca && openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 3650 -subj "/O=Soramine/CN=Soramine Internal CA" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout portal.key -out portal.csr -subj "/O=Soramine/CN=portal.corp.example.jp" 2>/dev/null
printf "subjectAltName=DNS:portal.corp.example.jp\nbasicConstraints=CA:FALSE\n" > portal.ext
openssl x509 -req -in portal.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 90 -extfile portal.ext -out portal.crt 2>/dev/null'
  docker exec $P-adm1 cat /root/ca/ca.crt | docker exec -i $P-pc1 sh -c 'cat > /usr/local/share/ca-certificates/soramine-ca.crt; update-ca-certificates >/dev/null 2>&1'; }
s_7_8() { s adm1 'cd /root/ca && cat portal.crt portal.key > portal.pem && for h in 31 32; do scp -q portal.pem 192.168.30.$h:/etc/haproxy/portal.pem; ssh 192.168.30.$h chmod 600 /etc/haproxy/portal.pem; done'; all 7-8; for l in lb1 lb2; do x $l 'haproxy -c -q -f /etc/haproxy/haproxy.cfg && systemctl reload haproxy'; done; }
s_8_0() { all 8-0; x dns1 'rndc reload >/dev/null'; }
s_8_2() { put 8-2 log1; inst log1 chrony; put 8-2 log1; x log1 'systemctl -q enable --now chronyd'; for n in $SRV; do ( inst $n chrony; put 8-2 $n; x $n 'systemctl -q enable chronyd; systemctl restart chronyd' ) & done; wait; }
s_8_4a() { inst log1 rsyslog; put 8-4 log1; x log1 'systemctl -q enable rsyslog; systemctl restart rsyslog; systemctl -q enable --now logrotate.timer'; for n in dhcp1 dns1 dns2 web1 web2 lb1 lb2; do ( inst $n rsyslog; put 8-4-forward $n; x $n 'systemctl -q enable rsyslog; systemctl restart rsyslog' ) & done; wait; }      # ログを集める動画の前半が終わった形
s_8_4() { s_8_4a; inst proxy1 rsyslog; all 8-4; x proxy1 'systemctl -q enable rsyslog; systemctl restart rsyslog; squid -k reconfigure'; s fw1 'nft -f /etc/nftables.d/filter.nft'; for w in web1 web2; do x $w 'httpd -t 2>/dev/null; systemctl reload httpd'; done; python3 zbx.py base; }
s_8_6() { all 8-6; s fw1 'nft -f /etc/nftables.d/filter.nft'; for n in $SRV log1; do ( inst $n zabbix-agent2; x $n "sed -i 's/^Server=.*/Server=192.168.30.51/;s/^ServerActive=.*/# ServerActive=/;s/^Hostname=.*/Hostname=$n/' /etc/zabbix/zabbix_agent2.conf; systemctl -q enable zabbix-agent2; systemctl restart zabbix-agent2" ) & done; wait; python3 zbx.py hosts; }
s_8_7() { python3 zbx.py portal; }
s_8_9() { x log1 'mkdir -p /srv/backup'; x dns1 'cd / && tar czf /root/dns1_$(date +%Y%m%d).tgz etc/named.conf var/named/corp.example.jp.zone var/named/30.168.192.rev && scp -q /root/dns1_*.tgz 192.168.30.41:/srv/backup/'; }
s_9_3() { python3 zbx.py all; }
s_10_2() { s sw1 'bridge vlan add dev eth3 vid 50 pvid untagged; bridge vlan add dev eth4 vid 50'; s l3sw 'bridge vlan add dev eth1 vid 50; bridge vlan add dev br0 vid 50 self; ip link add link br0 name vlan50 type vlan id 50; ip addr add 192.168.50.254/24 dev vlan50; ip link set vlan50 up'; s fw1 'ip route add 192.168.50.0/24 via 10.0.0.1'; }
s_10_3() { all 10-3; x dhcp1 'systemctl restart kea-dhcp4'; x dns1 'named-checkconf && rndc reload >/dev/null'; x dns2 'named-checkconf && rndc reload >/dev/null'; s l3sw 'killall dnsmasq; sleep 1; dnsmasq; nft -f /etc/nftables.d/filter.nft'; s pc3 'udhcpc -i eth1 -b -p /run/dhcp.pid >/dev/null 2>&1'; }
s_10_6() { all 10-6; docker exec $P-adm1 cat /root/ca/ca.crt | docker exec -i $P-pc3 sh -c 'cat > /usr/local/share/ca-certificates/soramine-ca.crt; update-ca-certificates >/dev/null 2>&1'; for n in l3sw fw1; do s $n 'nft -f /etc/nftables.d/filter.nft'; done; x proxy1 'squid -k reconfigure'; }

ORDER="2_4 2_6 3_2 3_4 4_2 4_4 4_6 5_2 5_3 5_5 6_0 6_3 6_4 6_6 6_8 7_4 7_6 7_8 8_0 8_2 8_4 8_6 8_7 8_9 9_3 10_2 10_3 10_6"
[ -n "$LAB_EMUL" ] && . "$LAB_EMUL"      # 確認用の環境で、VLAN の機能だけを置き換えるとき
run() { local t=$SECONDS; if s_$1; then [ -n "$V" ] && echo "  $1 ($((SECONDS-t))秒)"; else echo "  $1: うまくいきませんでした"; fi; return 0; }
if [ "$1" = --only ]; then run "${2//-/_}"; exit; fi
if [ "$1" = --until ]; then lim=${2//-/_}; for o in $ORDER; do run $o; [ $o = "$lim" ] && break; done; exit; fi
c=${1:-2}; k=${2:-1}
[ "$c" = 1 ] && c=9      # 第1章は、できあがった形を先に使う
# 章ごとのハンズオン（- は、終わっても設定が増えない回）
case $c in 2) H="- 2_4 2_6";; 3) H="3_2 3_4";; 4) H="4_2 4_4 4_6";; 5) H="5_2 5_3 5_5";; 6) H="6_3 6_4 6_6 6_8";; 7) H="- 7_4 7_6 7_8";;
  8) H="8_2 8_4 8_6 8_7 8_9 -";; 9) H="- 9_3 -";; 10) H="10_2 10_3 - 10_6";; *) H="";; esac
for o in $ORDER; do
  if [ "${o%%_*}" -lt "$c" ] || [ "$o" = "${c}_0" ]; then run $o; fi
done
i=1; for o in $H; do [ "$i" -ge "$k" ] && break; [ "$o" = - ] || run $o; i=$((i+1)); done      # 番号は i（n は上の関数が使う）
exit 0
