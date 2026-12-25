# PC・スイッチ・L3 スイッチ・ファイアウォール・外部の代わりに使う軽い機器
FROM alpine:3.21
RUN apk add --no-cache iproute2 bridge iputils-ping traceroute curl bind-tools nftables dnsmasq busybox-extras python3 openssl nano \
      chrony ulogd openssh-client ca-certificates diffutils less tcpdump
COPY udhcpc.script /usr/share/udhcpc/default.script
RUN chmod +x /usr/share/udhcpc/default.script
# ラボの中だけで使う鍵と、外部の Web サイトの証明書（サーバーのイメージで作ったもの）
COPY --from=infralab-server:3 /root/.ssh/id_ed25519 /root/.ssh/config /root/.ssh/
COPY --from=infralab-server:3 /opt/lab/ /opt/lab/
RUN chmod 700 /root/.ssh && cp /opt/lab/public-ca.crt /usr/local/share/ca-certificates/lab-public-ca.crt
RUN update-ca-certificates >/dev/null 2>&1; true
CMD ["sleep", "infinity"]
