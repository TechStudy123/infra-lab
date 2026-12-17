# 監視サーバー（Zabbix 8.0 LTS・PostgreSQL・Nginx を入れ済み。データベースも作成済み）
FROM infralab-server:2
RUN mv /etc/yum.repos.d/off/*.repo /etc/yum.repos.d/ && rm -f /etc/yum.repos.d/epel*.repo /etc/yum.repos.d/lab.repo \
 && (rpm -q zabbix-release || rpm -Uvh https://repo.zabbix.com/zabbix/8.0/release/alma/10/noarch/zabbix-release-latest-8.0.el10.noarch.rpm \
  || rpm -Uvh https://repo.zabbix.com/zabbix/8.0/release/rhel/10/noarch/zabbix-release-latest.el10.noarch.rpm) \
 && dnf -y install zabbix-server-pgsql zabbix-web-pgsql zabbix-nginx-conf zabbix-sql-scripts zabbix-agent2 postgresql-server glibc-langpack-ja glibc-langpack-en \
 && dnf clean all && rpm -q zabbix-server-pgsql
RUN mkdir -p /run/postgresql && chown postgres:postgres /run/postgresql && su - postgres -c "/usr/bin/initdb -D /var/lib/pgsql/data -E UTF8 --locale=C" >/dev/null \
 && su - postgres -c "/usr/bin/pg_ctl -D /var/lib/pgsql/data -l /tmp/pg.log -w start" || (cat /tmp/pg.log; false) \
 && su - postgres -c "psql -c \"create user zabbix password 'zabbix'\"" \
 && su - postgres -c "createdb -O zabbix zabbix" \
 && zcat /usr/share/zabbix/sql-scripts/postgresql/server.sql.gz | su - postgres -c "psql -q -U zabbix zabbix" >/dev/null \
 && su - postgres -c "/usr/bin/pg_ctl -D /var/lib/pgsql/data -w stop" >/dev/null
RUN sed -i 's/^# DBPassword=.*/DBPassword=zabbix/' /etc/zabbix/zabbix_server.conf \
 && sed -i -E 's/^#\s*listen\s+8080;/        listen 8080;/; s/^#\s*server_name.*/        server_name _;/' /etc/nginx/conf.d/zabbix.conf \
 && printf "<?php\n\$DB['TYPE']='POSTGRESQL';\n\$DB['SERVER']='localhost';\n\$DB['PORT']='0';\n\$DB['DATABASE']='zabbix';\n\$DB['USER']='zabbix';\n\$DB['PASSWORD']='zabbix';\n\$DB['SCHEMA']='';\n\$DB['ENCRYPTION']=false;\n\$DB['DOUBLE_IEEE754']=true;\n\$ZBX_SERVER_NAME='lab';\n\$IMAGE_FORMAT_DEFAULT=IMAGE_FORMAT_PNG;\n" > /etc/zabbix/web/zabbix.conf.php \
 && systemctl enable postgresql zabbix-server nginx php-fpm zabbix-agent2
