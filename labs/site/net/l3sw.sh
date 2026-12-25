# レイヤー3スイッチ（社員と来客のセグメントは、はじめからある。サーバー用は第2章で足す）
ip link add br0 type bridge vlan_filtering 1
ip link set br0 up
for i in 1 2 3 4 5 6 7 8 9 10 11; do ip link set eth$i master br0; ip link set eth$i up; bridge vlan del dev eth$i vid 1; done
bridge vlan add dev eth1 vid 10
bridge vlan add dev eth1 vid 20
for v in 10 20; do
  bridge vlan add dev br0 vid $v self
  ip link add link br0 name vlan$v type vlan id $v
  ip addr add 192.168.$v.254/24 dev vlan$v
  ip link set vlan$v up
done
ip addr add 10.0.0.1/30 dev eth20
ip link set eth20 up
ip route add default via 10.0.0.2
sysctl -qw net.ipv4.ip_forward=1
mkdir -p /var/log/ulog /etc/dnsmasq.d
: > /etc/dnsmasq.conf
printf '[global]\nlogfile="/var/log/ulog/ulogd.log"\nstack=log1:NFLOG,base1:BASE,ifi1:IFINDEX,ip2str1:IP2STR,print1:PRINTPKT,emu1:LOGEMU\n[log1]\ngroup=1\n[emu1]\nfile="/var/log/firewall.log"\nsync=1\n' > /etc/ulogd.conf
ulogd -d
# 同じ区画の中の通信には、ルーター用のルールを当てない（Docker の設定を打ち消す）
for f in /proc/sys/net/bridge/bridge-nf-call-iptables /proc/sys/net/bridge/bridge-nf-call-ip6tables; do [ -w $f ] && echo 0 > $f; done; true
