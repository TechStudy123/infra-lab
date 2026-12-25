# PC（はじめは仮のアドレスを手で設定してある）: pc.sh <アドレス> <ゲートウェイ>
[ -n "$1" ] && ip addr add $1/24 dev eth1 && ip route replace default via $2
: > /etc/resolv.conf
