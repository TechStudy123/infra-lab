# 出口のファイアウォール（経路とアドレス変換は、はじめからある。通信のルールは第7章で足す）
ip addr add 10.0.0.2/30 dev eth1
ip addr add 192.168.40.254/24 dev eth2
ip addr add 203.0.113.1/24 dev eth3
ip route add 192.168.10.0/24 via 10.0.0.1
ip route add 192.168.20.0/24 via 10.0.0.1
sysctl -qw net.ipv4.ip_forward=1
nft add table ip nat
nft 'add chain ip nat post { type nat hook postrouting priority 100 ; }'
nft add rule ip nat post oifname eth3 masquerade
mkdir -p /var/log/ulog
printf '[global]\nlogfile="/var/log/ulog/ulogd.log"\nstack=log1:NFLOG,base1:BASE,ifi1:IFINDEX,ip2str1:IP2STR,print1:PRINTPKT,emu1:LOGEMU\n[log1]\ngroup=1\n[emu1]\nfile="/var/log/firewall.log"\nsync=1\n' > /etc/ulogd.conf
ulogd -d
