#!/usr/bin/env bash
# 実機確認4回目（教材ではない）: lab start full の後に bash tests/verify4.sh > verify4.log 2>&1
L=full; x(){ docker exec clab-$L-$1 bash -c "$2" 2>&1; }; n(){ docker exec clab-$L-$1 sh -c "$2" 2>&1; }
h(){ echo; echo "=== $*"; }
h "1 bridge vlan show sw1"; n sw1 "bridge vlan show"
h "1b bridge vlan show l3sw"; n l3sw "bridge vlan show"
h "2 vlan30 を消して3行だけで作り直す"
n pc1 "ip addr add 192.168.10.11/24 dev eth1; ip route replace default via 192.168.10.254"
n l3sw "ip link del vlan30; bridge vlan del dev br0 vid 30 self; bridge vlan show dev br0"
n l3sw "ip link add link br0 name vlan30 type vlan id 30; ip addr add 192.168.30.254/24 dev vlan30; ip link set vlan30 up"
echo "-- 3行だけ"; n pc1 "ping -c2 -W1 192.168.30.12 | tail -2"; n dns1 "ping -c2 -W1 192.168.30.254 | tail -2"
n l3sw "bridge vlan add dev br0 vid 30 self"
echo "-- self の後"; n pc1 "ping -c2 -W1 192.168.30.12 | tail -2"; n dns1 "ping -c2 -W1 192.168.30.254 | tail -2"
h "3 ip route / traceroute / ip -br addr"; n l3sw "ip route"; n pc1 "traceroute -n 203.0.113.10"; n pc1 "ip -br addr"; n pc1 "ping -c2 192.168.30.254"
h "4 kea"
x dhcp1 "dnf -y install kea >/dev/null 2>&1; rpm -q kea; cd /etc/kea; ls; cp kea-dhcp4.conf kea-dhcp4.conf.org"
x dhcp1 'cat > /etc/kea/kea-dhcp4.conf <<E
{ "Dhcp4": {
  "interfaces-config": { "interfaces": [ "eth1" ] },
  "lease-database": { "type": "memfile" },
  "subnet4": [
    { "id": 10,
      "subnet": "192.168.10.0/24",
      "pools": [ { "pool": "192.168.10.100 - 192.168.10.199" } ],
      "valid-lifetime": 28800,
      "option-data": [
        { "name": "routers", "data": "192.168.10.254" },
        { "name": "domain-name-servers", "data": "192.168.30.12" } ],
      "reservations": [ { "hw-address": "02:42:c0:a8:0a:32", "ip-address": "192.168.10.50" } ] },
    { "id": 20,
      "subnet": "192.168.20.0/24",
      "pools": [ { "pool": "192.168.20.100 - 192.168.20.199" } ],
      "valid-lifetime": 3600,
      "option-data": [
        { "name": "routers", "data": "192.168.20.254" },
        { "name": "domain-name-servers", "data": "192.168.30.12" } ] },
    { "id": 30,
      "subnet": "192.168.30.0/24",
      "pools": [ { "pool": "192.168.30.100 - 192.168.30.199" } ],
      "option-data": [ { "name": "routers", "data": "192.168.30.254" } ] }
  ] } }
E
kea-dhcp4 -t /etc/kea/kea-dhcp4.conf; echo "rc=$?"; systemctl enable --now kea-dhcp4; sleep 2; systemctl status kea-dhcp4 | head -6; journalctl -u kea-dhcp4 --no-pager | tail -4'
n adm1 "udhcpc -i eth1 -n -q -t 5 | tail -2; ip -br addr"
n l3sw "dnsmasq --port=0 --dhcp-relay=192.168.10.254,192.168.30.11 --dhcp-relay=192.168.20.254,192.168.30.11; echo relay rc=\$?"; sleep 1
n pc1 "ip addr flush dev eth1; udhcpc -i eth1 -n -q -t 5 | tail -2; ip -br addr; ip route; cat /etc/resolv.conf"
n pc2 "udhcpc -i eth1 -n -q -t 5 | tail -2; ip -br addr"
x dhcp1 "tail -4 /var/lib/kea/kea-leases4.csv"
h "5 bind"
x dns1 "dnf -y install bind bind-utils >/dev/null 2>&1; rpm -q bind; grep -n 'listen-on\|allow-query\|recursion\|dnssec\|forward' /etc/named.conf"
x dns1 'cd /etc; cp named.conf named.conf.org
sed -i "s/listen-on port 53 { 127.0.0.1; };/listen-on port 53 { any; };/; s/allow-query     { localhost; };/allow-query     { localhost; 192.168.0.0\/16; };\n\tforwarders      { 203.0.113.10; };\n\tallow-recursion { localhost; 192.168.0.0\/16; };/" named.conf
cat >> named.conf <<E
zone "corp.example.jp" IN {
    type primary;
    file "corp.example.jp.zone";
};
zone "30.168.192.in-addr.arpa" IN {
    type primary;
    file "30.168.192.rev";
};
E
cat > /var/named/corp.example.jp.zone <<E
\$TTL 3600
@       IN SOA  dns1.corp.example.jp. admin.corp.example.jp. (
                2026121701 3600 900 604800 3600 )
        IN NS   dns1.corp.example.jp.
dns1    IN A    192.168.30.12
dhcp1   IN A    192.168.30.11
portal  IN A    192.168.30.21
E
cat > /var/named/30.168.192.rev <<E
\$TTL 3600
@       IN SOA  dns1.corp.example.jp. admin.corp.example.jp. (
                2026121701 3600 900 604800 3600 )
        IN NS   dns1.corp.example.jp.
12      IN PTR  dns1.corp.example.jp.
11      IN PTR  dhcp1.corp.example.jp.
E
grep -n "listen-on\|allow-\|forwarders" named.conf; named-checkconf; echo "checkconf rc=$?"; cd /var/named; named-checkzone corp.example.jp corp.example.jp.zone; named-checkzone 30.168.192.in-addr.arpa 30.168.192.rev; systemctl enable --now named; sleep 2; systemctl is-active named; journalctl -u named --no-pager | grep "loaded serial" | tail -3'
n pc1 "dig portal.corp.example.jp"; n pc1 "dig nosuch.corp.example.jp | grep -i 'status\|SERVER'"; n pc1 "dig -x 192.168.30.12 +short"
x dns1 "systemctl stop named"; echo "-- named を止めた"; n pc1 "time dig portal.corp.example.jp"
echo "-- 届かない宛先"; n pc1 "time dig @192.168.30.99 portal.corp.example.jp"
x dns1 "systemctl start named"; sleep 2
h "6 apache"
for w in web1 web2; do x $w 'dnf -y install httpd >/dev/null 2>&1; mkdir -p /var/www/portal; echo "portal from '$w'" > /var/www/portal/index.html
cat > /etc/httpd/conf.d/portal.conf <<E
<VirtualHost *:80>
    ServerName   portal.corp.example.jp
    DocumentRoot /var/www/portal
</VirtualHost>
E
apachectl configtest; systemctl enable --now httpd; systemctl is-active httpd'; done
n pc1 "curl -sI http://portal.corp.example.jp/"; n pc1 "curl -s http://portal.corp.example.jp/"
h "7 haproxy"
for l in lb1 lb2; do x $l 'dnf -y install haproxy keepalived >/dev/null 2>&1; rpm -q haproxy keepalived; cp /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.org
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
haproxy -c -f /etc/haproxy/haproxy.cfg; echo "rc=$?"; systemctl enable --now haproxy; sleep 1; systemctl is-active haproxy'; done
for i in 1 2 3 4; do n pc1 "curl -s -m3 http://192.168.30.31/"; done
h "8 keepalived"
for l in lb1 lb2; do st=MASTER; pr=100; [ $l = lb2 ] && st=BACKUP && pr=90
x $l "cat > /etc/keepalived/keepalived.conf <<E
vrrp_instance VI_1 {
    state $st
    interface eth1
    virtual_router_id 51
    priority $pr
    advert_int 1
    virtual_ipaddress { 192.168.30.30/24 }
}
E
keepalived -t; echo rc=\$?; systemctl enable --now keepalived"; done; sleep 5
x lb1 "ip -br addr show eth1"; x lb2 "ip -br addr show eth1"
x lb1 "systemctl stop keepalived"; sleep 4; echo "-- lb1 を止めた"; x lb2 "ip -br addr show eth1; journalctl -u keepalived --no-pager | tail -3"; n pc1 "curl -s -m3 http://192.168.30.30/"
x lb1 "systemctl start keepalived"; sleep 5; echo "-- lb1 を戻した"; x lb1 "ip -br addr show eth1"; x lb2 "ip -br addr show eth1"
h "9 squid"
x proxy1 'dnf -y install squid >/dev/null 2>&1; rpm -q squid; grep -n "^http_access\|^acl localnet\|INSERT YOUR OWN" /etc/squid/squid.conf; squid -k parse; echo "rc=$?"; systemctl enable --now squid; sleep 3; systemctl is-active squid'
n pc1 "curl -s -m5 -o /dev/null -w '%{http_code}\n' -x http://192.168.40.11:3128 http://203.0.113.10/"; x proxy1 "tail -2 /var/log/squid/access.log"
h "10 nft"
n fw1 'cat > /root/fw.nft <<E
table ip filter {
  chain forward {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    ip saddr 192.168.10.0/24 ip daddr 192.168.40.11 tcp dport 3128 accept
    ip saddr 192.168.40.11 oifname "eth3" tcp dport { 80, 443 } accept
    ip saddr 192.168.40.11 ip daddr 192.168.30.12 udp dport 53 accept
  }
}
E
cd /root; nft -c -f fw.nft; echo "check rc=$?"; nft -f fw.nft; echo "apply rc=$?"; nft list ruleset'
n pc1 "curl -s -m3 -o /dev/null -w 'direct %{http_code}\n' http://203.0.113.10/; echo rc=\$?"
n pc1 "curl -s -m5 -o /dev/null -w 'proxy %{http_code}\n' -x http://192.168.40.11:3128 http://203.0.113.10/"
n fw1 "nft delete table ip filter"
h "11 radius"
x log1 'dnf -y install freeradius freeradius-utils >/dev/null 2>&1; rpm -q freeradius; echo "tanaka Cleartext-Password := \"pass1234\"" >> /etc/raddb/users; (cd /etc/raddb/certs && ./bootstrap >/dev/null 2>&1); grep -n "^\s*auth = \|auth_badpass\|auth_goodpass" /etc/raddb/radiusd.conf; systemctl enable --now radiusd; sleep 2; systemctl is-active radiusd'
echo "-- client の登録なしで 192.168.30.41 へ"; x log1 "radtest -t pap tanaka pass1234 192.168.30.41 0 testing123 | tail -3"
x log1 'cat >> /etc/raddb/clients.conf <<E
client servers {
    ipaddr = 192.168.30.0/24
    secret = testing123
}
E
sed -i "s/^\(\s*\)auth = no/\1auth = yes/" /etc/raddb/radiusd.conf; systemctl restart radiusd; sleep 2; systemctl is-active radiusd'
x web1 "dnf -y install freeradius-utils >/dev/null 2>&1; radtest tanaka pass1234 192.168.30.41 0 testing123; radtest tanaka wrong 192.168.30.41 0 testing123 | tail -2"
x log1 "tail -5 /var/log/radius/radius.log"
echo "-- 違う共有鍵"; x web1 "time radtest tanaka pass1234 192.168.30.41 0 badsecret | tail -3"
h "12 chrony"
x log1 'dnf -y install chrony >/dev/null 2>&1; grep -n "^pool\|^server" /etc/chrony.conf; printf "local stratum 10\nallow 192.168.0.0/16\n" >> /etc/chrony.conf; systemctl enable --now chronyd; sleep 1; systemctl is-active chronyd'
x web1 'dnf -y install chrony >/dev/null 2>&1; sed -i "s/^pool .*/server 192.168.30.41 iburst/" /etc/chrony.conf; grep -n "^server" /etc/chrony.conf; systemctl enable --now chronyd; sleep 10; chronyc sources; echo ---; chronyc tracking | head -4'
h "13 rsyslog tcp"
x log1 'dnf -y install rsyslog >/dev/null 2>&1; grep -n "imtcp\|imudp" /etc/rsyslog.conf; printf "module(load=\"imtcp\")\ninput(type=\"imtcp\" port=\"514\")\n" > /etc/rsyslog.d/recv.conf; rsyslogd -N1 2>&1 | tail -2; systemctl enable --now rsyslog; systemctl restart rsyslog; sleep 1; systemctl is-active rsyslog'
x web1 'dnf -y install rsyslog >/dev/null 2>&1; echo "*.* @@192.168.30.41:514" > /etc/rsyslog.d/fwd.conf; systemctl enable --now rsyslog; systemctl restart rsyslog; sleep 1; logger "test from web1"'
sleep 3; x log1 "grep -r 'test from web1' /var/log/ | tail -2; tail -2 /var/log/messages"
x dns1 "systemctl reload named; sleep 1; journalctl -u named --no-pager -o short | grep 'loaded serial' | tail -1"
h "14 資源"; free -m | sed -n 2p; date
