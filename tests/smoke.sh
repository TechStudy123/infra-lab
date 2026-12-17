#!/usr/bin/env bash
# 実機確認: full のラボで、サーバーを建てる手順がひととおり動くか・資源が足りるかを確かめる（教材ではない）
# 使い方: lab start full の後に  bash tests/smoke.sh 2>&1 | tee smoke.log
L=full; x() { docker exec "clab-$L-$1" bash -c "$2"; }; n() { docker exec "clab-$L-$1" sh -c "$2"; }
r() { if eval "$2" >/dev/null 2>&1; then echo "OK  $1"; else echo "NG  $1"; fi; }
echo "== 0 土台"; 
x dhcp1 "cat /opt/repo/MISSING"; echo "(上は入れられなかったパッケージ。空なら全部あり)"
n pc1 "ip addr add 192.168.10.101/24 dev eth1; ip route replace default via 192.168.10.254" 
r "VLAN: pc1→サーバーのゲートウェイ" 'n pc1 "ping -c1 -W1 192.168.30.254"'
r "VLAN 間: pc1→dns1" 'n pc1 "ping -c1 -W1 192.168.30.12"'
r "出口: pc1→擬似インターネット(NAPT)" 'n pc1 "curl -s -m3 http://203.0.113.10/"'
n pc1 "ip addr flush dev eth1"
r "systemd: systemctl が動く" 'x dhcp1 "systemctl is-system-running --wait | grep -E \"running|degraded\""'
echo "== 1 DHCP (Kea)"; x dhcp1 "dnf -y install kea >/dev/null 2>&1; rpm -q kea"
x dhcp1 'cat > /etc/kea/kea-dhcp4.conf <<E
{ "Dhcp4": { "interfaces-config": { "interfaces": [ "eth1" ] },
  "lease-database": { "type": "memfile" }, "valid-lifetime": 3600,
  "subnet4": [
   { "id": 30, "subnet": "192.168.30.0/24", "pools": [ { "pool": "192.168.30.100 - 192.168.30.199" } ],
     "option-data": [ { "name": "routers", "data": "192.168.30.254" }, { "name": "domain-name-servers", "data": "192.168.30.12" } ] },
   { "id": 10, "subnet": "192.168.10.0/24", "pools": [ { "pool": "192.168.10.100 - 192.168.10.199" } ],
     "option-data": [ { "name": "routers", "data": "192.168.10.254" }, { "name": "domain-name-servers", "data": "192.168.30.12" } ] } ] } }
E
kea-dhcp4 -t /etc/kea/kea-dhcp4.conf && systemctl enable --now kea-dhcp4; sleep 2; systemctl is-active kea-dhcp4'
n adm1 "udhcpc -i eth1 -n -q -t 5 2>&1 | tail -2"; r "DHCP: 同じセグメントの adm1 が受け取る" 'n adm1 "ip -4 addr show eth1 | grep 192.168.30.1"'
n l3sw "dnsmasq --port=0 --dhcp-relay=192.168.10.254,192.168.30.11 --pid-file=/tmp/relay.pid"; sleep 1
n pc1 "udhcpc -i eth1 -n -q -t 5 2>&1 | tail -2"; r "DHCP リレー: pc1 が受け取る" 'n pc1 "ip -4 addr show eth1 | grep 192.168.10.1"'
echo "== 2 DNS (BIND)"; x dns1 "dnf -y install bind >/dev/null 2>&1; rpm -q bind"
x dns1 'cat > /etc/named.conf <<E
options { directory "/var/named"; listen-on { any; }; listen-on-v6 { none; }; allow-query { any; }; recursion yes; dnssec-validation no; forwarders { 203.0.113.10; }; };
zone "corp.example.jp" { type primary; file "corp.example.jp.zone"; };
zone "30.168.192.in-addr.arpa" { type primary; file "30.168.192.rev"; };
E
cat > /var/named/corp.example.jp.zone <<E
\$TTL 3600
@ IN SOA dns1.corp.example.jp. admin.corp.example.jp. ( 2026121701 3600 900 604800 3600 )
  IN NS dns1.corp.example.jp.
dns1 IN A 192.168.30.12
portal IN A 192.168.30.30
web1 IN A 192.168.30.21
E
cat > /var/named/30.168.192.rev <<E
\$TTL 3600
@ IN SOA dns1.corp.example.jp. admin.corp.example.jp. ( 2026121701 3600 900 604800 3600 )
  IN NS dns1.corp.example.jp.
12 IN PTR dns1.corp.example.jp.
E
named-checkconf && named-checkzone corp.example.jp /var/named/corp.example.jp.zone && systemctl enable --now named; sleep 2; systemctl is-active named'
r "DNS: pc1 から正引き" 'n pc1 "dig +short portal.corp.example.jp | grep 192.168.30.30"'
r "DNS: 逆引き" 'n pc1 "dig +short -x 192.168.30.12 | grep dns1"'
echo "== 3 Web (Apache) ×2"
for w in web1 web2; do x $w "dnf -y install httpd mod_ssl >/dev/null 2>&1; echo $w > /var/www/html/index.html; apachectl configtest 2>&1 | tail -1; systemctl enable --now httpd; systemctl is-active httpd"; done
r "Web: pc1→web1" 'n pc1 "curl -s -m3 http://192.168.30.21/ | grep web1"'
echo "== 4 LB (HAProxy) + VIP (Keepalived)"
for l in lb1 lb2; do pr=100; st=BACKUP; [ $l = lb1 ] && pr=150 && st=MASTER
x $l "dnf -y install haproxy keepalived >/dev/null 2>&1; rpm -q haproxy keepalived
cat > /etc/haproxy/haproxy.cfg <<E
defaults
  mode http
  timeout connect 3s
  timeout client 10s
  timeout server 10s
frontend portal
  bind *:80
  default_backend web
backend web
  balance roundrobin
  option httpchk GET /
  server web1 192.168.30.21:80 check
  server web2 192.168.30.22:80 check
E
cat > /etc/keepalived/keepalived.conf <<E
vrrp_instance VI_1 {
  state $st
  interface eth1
  virtual_router_id 30
  priority $pr
  advert_int 1
  virtual_ipaddress { 192.168.30.30/24 }
}
E
haproxy -c -f /etc/haproxy/haproxy.cfg; sysctl -qw net.ipv4.ip_nonlocal_bind=1; systemctl enable --now haproxy keepalived; sleep 1; systemctl is-active haproxy keepalived"; done
sleep 4
r "LB: VIP で振り分け(web1 と web2 の両方)" '[ "$(for i in 1 2 3 4; do n pc1 "curl -s -m3 http://portal.corp.example.jp/"; done | sort -u | wc -l)" = 2 ]'
x lb1 "systemctl stop keepalived"; sleep 4
r "VIP: lb1 を止めても開ける(lb2 が引き継ぐ)" 'n pc1 "curl -s -m3 http://192.168.30.30/"'
r "VIP: lb2 が持っている" 'x lb2 "ip -4 addr show eth1 | grep 192.168.30.30"'
x lb1 "systemctl start keepalived"
echo "== 5 証明書 (OpenSSL の認証局 → HAProxy で HTTPS)"
x lb1 'mkdir -p /root/ca && cd /root/ca && openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=Corp Lab CA" -keyout ca.key -out ca.crt 2>/dev/null \
 && openssl req -newkey rsa:2048 -nodes -subj "/CN=portal.corp.example.jp" -keyout p.key -out p.csr 2>/dev/null \
 && printf "subjectAltName=DNS:portal.corp.example.jp\n" > san.ext && openssl x509 -req -in p.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile san.ext -out p.crt 2>/dev/null \
 && cat p.crt p.key > /etc/haproxy/portal.pem && sed -i "s/^  bind \*:80/  bind *:80\n  bind *:443 ssl crt \/etc\/haproxy\/portal.pem/" /etc/haproxy/haproxy.cfg && haproxy -c -f /etc/haproxy/haproxy.cfg && systemctl restart haproxy'
docker cp clab-$L-lb1:/root/ca/ca.crt /tmp/ca.crt && docker cp /tmp/ca.crt clab-$L-pc1:/tmp/ca.crt
sleep 3; r "HTTPS: pc1 から認証局を指定して警告なし" 'n pc1 "curl -s -m3 --cacert /tmp/ca.crt https://portal.corp.example.jp/"'
echo "== 6 プロキシ (Squid・DMZ)"
x proxy1 "dnf -y install squid >/dev/null 2>&1; rpm -q squid; squid -k parse 2>&1 | tail -1; systemctl enable --now squid; sleep 3; systemctl is-active squid"
r "プロキシ: pc1→proxy1→擬似インターネット" 'n pc1 "curl -s -m5 -x http://192.168.40.11:3128 http://203.0.113.10/ | grep ok"'
r "プロキシ: ログに出る" 'x proxy1 "grep 203.0.113.10 /var/log/squid/access.log"'
echo "== 7 ファイアウォール (nftables・転送のルール)"
n fw1 "nft add table ip filter; nft add chain ip filter forward '{ type filter hook forward priority 0 ; policy drop ; }'; nft add rule ip filter forward ct state established,related accept; nft add rule ip filter forward iifname eth2 oifname eth3 tcp dport 80 accept; nft add rule ip filter forward iifname eth1 oifname eth2 tcp dport 3128 accept"
r "FW: 社内→DMZ のプロキシは通る" 'n pc1 "curl -s -m5 -x http://192.168.40.11:3128 http://203.0.113.10/"'
r "FW: 社内→外部の直接は止まる" '! n pc1 "curl -s -m3 http://203.0.113.10/"'
echo "== 8 RADIUS (FreeRADIUS)・時刻 (chrony)・ログ (rsyslog)"
x log1 "dnf -y install freeradius freeradius-utils chrony rsyslog >/dev/null 2>&1; rpm -q freeradius chrony rsyslog"
x log1 'echo "tanaka Cleartext-Password := \"pass1234\"" >> /etc/raddb/users; (cd /etc/raddb/certs && ./bootstrap >/dev/null 2>&1); systemctl enable --now radiusd; sleep 2; systemctl is-active radiusd'
r "RADIUS: 認証に成功" 'x log1 "radtest tanaka pass1234 127.0.0.1 0 testing123 | grep Access-Accept"'
r "RADIUS: 違うパスワードは失敗" 'x log1 "radtest tanaka wrong 127.0.0.1 0 testing123 | grep Access-Reject"'
x log1 'printf "local stratum 10\nallow 192.168.0.0/16\n" >> /etc/chrony.conf; systemctl enable --now chronyd; sleep 1; systemctl is-active chronyd'
x web1 'dnf -y install chrony rsyslog >/dev/null 2>&1; sed -i "s/^pool .*/server 192.168.30.41 iburst/;s/^server [^1].*//" /etc/chrony.conf; grep -q 192.168.30.41 /etc/chrony.conf || echo "server 192.168.30.41 iburst" >> /etc/chrony.conf; systemctl enable --now chronyd; sleep 6; chronyc sources | tail -2'
r "時刻: web1 が log1 を見ている" 'x web1 "chronyc sources | grep 192.168.30.41"'
x log1 'printf "module(load=\"imudp\")\ninput(type=\"imudp\" port=\"514\")\n" > /etc/rsyslog.d/recv.conf; systemctl enable --now rsyslog; systemctl restart rsyslog'
x web1 'echo "*.* @192.168.30.41:514" > /etc/rsyslog.d/fwd.conf; systemctl enable --now rsyslog; systemctl restart rsyslog; logger "smoke-test-from-web1"'
sleep 2; r "ログ: web1 のログが log1 に届く" 'x log1 "grep -r smoke-test-from-web1 /var/log/"'
echo "== 9 資源"; free -m | sed -n 2p; nproc; docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | sort
df -h / | tail -1; docker images --format '{{.Repository}}:{{.Tag}} {{.Size}}' | grep infralab
