# 社員と来客をつなぐスイッチ（はじめからある）
ip link add br0 type bridge vlan_filtering 1
ip link set br0 up
for i in eth1 eth2 eth3 eth4; do ip link set $i master br0; ip link set $i up; bridge vlan del dev $i vid 1; done
bridge vlan add dev eth1 vid 10 pvid untagged
bridge vlan add dev eth2 vid 20 pvid untagged
bridge vlan add dev eth4 vid 10
bridge vlan add dev eth4 vid 20
# 同じ区画の中の通信には、ルーター用のルールを当てない（Docker の設定を打ち消す）
for f in /proc/sys/net/bridge/bridge-nf-call-iptables /proc/sys/net/bridge/bridge-nf-call-ip6tables; do [ -w $f ] && echo 0 > $f; done; true
