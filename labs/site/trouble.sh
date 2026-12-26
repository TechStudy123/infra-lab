#!/usr/bin/env bash
# 総合演習の障害を起こす（lab trouble <1〜3>。0 で、すべて元に戻す）。中身を見ると答えが分かるので、演習の間は開かないこと
cd "$(dirname "$0")"
P=clab-site
x() { local n=$1; shift; docker exec "$P-$n" bash -c "$*" </dev/null >/dev/null 2>&1; }
s() { local n=$1; shift; docker exec "$P-$n" sh -c "$*" </dev/null >/dev/null 2>&1; }
put() { docker exec -i "$P-$2" sh -c "cat > /$3" < "files/$1/$2/$3"; }
back() {
  put 10-3 dhcp1 etc/kea/kea-dhcp4.conf; x dhcp1 'systemctl reset-failed kea-dhcp4; systemctl restart kea-dhcp4'
  for w in web1 web2; do x $w '[ -d /var/www/portal_new ] && mv /var/www/portal_new /var/www/portal'; done
  put 10-6 fw1 etc/nftables.d/filter.nft; s fw1 'nft -f /etc/nftables.d/filter.nft'
  sleep 2; s pc3 'killall udhcpc; udhcpc -i eth1 -b -p /run/dhcp.pid'
}
back
case "$1" in
  0) echo "すべて、元に戻しました。"; exit ;;
  1) x dhcp1 "sed -i '/203.0.113.10/s/ },\$/ }/' /etc/kea/kea-dhcp4.conf; systemctl restart kea-dhcp4"
     s pc3 'killall udhcpc; sleep 1; ip route flush dev eth1; ip addr flush dev eth1' ;;
  2) for w in web1 web2; do x $w 'mv /var/www/portal /var/www/portal_new'; done; sleep 8 ;;
  3) s fw1 "sed -i '/192.168.40.11 oifname/s/{ 80, 443 }/{ 80 }/' /etc/nftables.d/filter.nft; nft -f /etc/nftables.d/filter.nft" ;;
  *) echo "番号（1〜3）を付けてください。例: lab trouble 1"; exit 1 ;;
esac
echo "総合演習の$1題目の障害を起こしました。説明資料の「連絡」から始めてください。"
