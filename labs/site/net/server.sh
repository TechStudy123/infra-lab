# サーバーのアドレス（サーバーの種類ごとに決まった値）: server.sh <アドレス> <ゲートウェイ>
ip addr add $1/24 dev eth1
ip route add default via $2
: > /etc/resolv.conf
