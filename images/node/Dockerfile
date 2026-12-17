# PC・スイッチ・L3 スイッチ・ファイアウォール・擬似インターネット用の軽い機器
FROM alpine:3.21
RUN apk add --no-cache iproute2 bridge iputils-ping traceroute curl bind-tools nftables dnsmasq busybox-extras python3 openssl nano
COPY udhcpc.script /usr/share/udhcpc/default.script
RUN chmod +x /usr/share/udhcpc/default.script
CMD ["sleep", "infinity"]
