# サーバー用（RHEL 系の AlmaLinux 10・systemd つき）。
# ラボの中はインターネットにつながないので、使うパッケージをイメージの中のリポジトリ（/opt/repo）に入れておき、
# サーバーの中で「dnf install kea」のように、ふつうの手順で入れられるようにする。
FROM almalinux:10
RUN dnf -y install systemd dnf-plugins-core createrepo_c iproute iputils procps-ng nano less bind-utils curl openssl tar
RUN dnf -y install epel-release || true
RUN mkdir -p /opt/repo && cd /opt/repo && : > /opt/repo/MISSING \
 && for p in kea bind httpd mod_ssl squid haproxy keepalived freeradius freeradius-utils rsyslog chrony nftables traceroute net-snmp net-snmp-utils tcpdump; do \
      dnf -y download --resolve --alldeps --destdir /opt/repo "$p" >/dev/null 2>&1 || echo "$p" >> /opt/repo/MISSING; \
    done; createrepo_c -q /opt/repo; cat /opt/repo/MISSING
RUN mkdir -p /etc/yum.repos.d/off && mv /etc/yum.repos.d/*.repo /etc/yum.repos.d/off/ \
 && printf '[lab]\nname=lab\nbaseurl=file:///opt/repo\nenabled=1\ngpgcheck=0\n' > /etc/yum.repos.d/lab.repo \
 && dnf clean all
RUN systemctl mask systemd-resolved.service systemd-networkd.service getty.target console-getty.service 2>/dev/null; true
STOPSIGNAL SIGRTMIN+3
CMD ["/usr/sbin/init"]
