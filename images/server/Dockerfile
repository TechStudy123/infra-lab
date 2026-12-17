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
# 監視のエージェント（Zabbix 8.0 LTS の公式のリポジトリから）もイメージの中のリポジトリに入れておく
RUN (rpm -Uvh https://repo.zabbix.com/zabbix/8.0/release/alma/10/noarch/zabbix-release-latest-8.0.el10.noarch.rpm \
  || rpm -Uvh https://repo.zabbix.com/zabbix/8.0/release/rhel/10/noarch/zabbix-release-latest.el10.noarch.rpm) \
 && (dnf -y download --resolve --alldeps --destdir /opt/repo --disablerepo='epel*' zabbix-agent2 >/dev/null 2>&1 || echo zabbix-agent2 >> /opt/repo/MISSING) \
 ; createrepo_c -q /opt/repo; cat /opt/repo/MISSING; ls /opt/repo | grep -c rpm
# chrony: ラボの機器は同じ時計を共有するので、時計は動かさず（-x）、参照先との同期の状態だけを扱う。
# コンテナの中では systemd への通知で止まるため、前面で動かす形にしておく
RUN mkdir -p /etc/systemd/system/chronyd.service.d && printf '[Service]\nType=simple\nPIDFile=\nExecStart=\nExecStart=/usr/sbin/chronyd -d -x\n' > /etc/systemd/system/chronyd.service.d/lab.conf
RUN mkdir -p /etc/yum.repos.d/off && mv /etc/yum.repos.d/*.repo /etc/yum.repos.d/off/ \
 && printf '[lab]\nname=lab\nbaseurl=file:///opt/repo\nenabled=1\ngpgcheck=0\n' > /etc/yum.repos.d/lab.repo \
 && dnf clean all
RUN systemctl mask systemd-resolved.service systemd-networkd.service getty.target console-getty.service 2>/dev/null; true
STOPSIGNAL SIGRTMIN+3
CMD ["/usr/sbin/init"]
