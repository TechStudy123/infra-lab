#!/usr/bin/env bash
# 実機確認: 監視（Zabbix）にログインした後の操作を API で確かめる（ラボの初期の利用者）
L=full; API=http://localhost:8080/api_jsonrpc.php; T=
call() { curl -s -m30 -H 'Content-Type: application/json-rpc' ${T:+-H "Authorization: Bearer $T"} -d "{\"jsonrpc\":\"2.0\",\"method\":\"$1\",\"params\":$2,\"id\":1}" $API; }
j() { python3 -c "import sys,json;d=json.load(sys.stdin);print($1)" 2>&1; }
for i in $(seq 30); do [ "$(curl -s -m5 -o /dev/null -w '%{http_code}' http://localhost:8080/index.php)" = 200 ] && break; sleep 3; done
echo "== login"; R=$(call user.login '{"username":"Admin","password":"zabbix"}'); T=$(echo "$R" | j 'd["result"]'); echo "$R" | cut -c1-60 | sed 's/"result":"[0-9a-f]*/"result":"(token)/'
echo "== locale"; docker exec clab-$L-mon1 sh -c 'locale -a | grep -i ja'
echo "== ja"; call user.update '{"userid":"1","lang":"ja_JP"}'; echo
TPL=$(call template.get '{"output":["templateid"],"filter":{"host":["Linux by Zabbix agent"]}}' | j 'd["result"][0]["templateid"]')
GRP=$(call hostgroup.get '{"output":["groupid"],"filter":{"name":["Linux servers"]}}' | j 'd["result"][0]["groupid"]'); echo "tpl=$TPL grp=$GRP"
echo "== agent on web1"
docker exec clab-$L-web1 bash -c 'dnf -y install zabbix-agent2 >/dev/null 2>&1; sed -i "s/^Server=.*/Server=192.168.30.51/;s/^ServerActive=.*/ServerActive=192.168.30.51/;s/^Hostname=.*/Hostname=web1/" /etc/zabbix/zabbix_agent2.conf; systemctl enable --now zabbix-agent2 2>/dev/null; systemctl is-active zabbix-agent2'
echo "== host.create"; call host.create "{\"host\":\"web1\",\"interfaces\":[{\"type\":1,\"main\":1,\"useip\":1,\"ip\":\"192.168.30.21\",\"dns\":\"\",\"port\":\"10050\"}],\"groups\":[{\"groupid\":\"$GRP\"}],\"templates\":[{\"templateid\":\"$TPL\"}]}"; echo
echo "== guest（ログインなしで画面を見るための確認用）"
GG=$(call usergroup.get '{"output":["usrgrpid"],"filter":{"name":["Guests"]}}' | j 'd["result"][0]["usrgrpid"]')
GU=$(call user.get '{"output":["userid"],"filter":{"username":["guest"]}}' | j 'd["result"][0]["userid"]')
call usergroup.update "{\"usrgrpid\":\"$GG\",\"hostgroup_rights\":[{\"id\":\"$GRP\",\"permission\":2}]}"; echo
call user.update "{\"userid\":\"$GU\",\"usrgrps\":[{\"usrgrpid\":\"$GG\"}],\"lang\":\"ja_JP\"}"; echo
sleep 100
echo "== available (1=届く)"; call host.get '{"output":["host"],"filter":{"host":["web1"]},"selectInterfaces":["available","error"]}'; echo
echo "== items"; call item.get '{"output":["key_","lastvalue"],"host":"web1","search":{"key_":"system.cpu.load"},"limit":3}'; echo
call item.get '{"countOutput":true,"host":"web1"}'; echo
echo "== 障害試験: web1 のエージェントを止める"; docker exec clab-$L-web1 systemctl stop zabbix-agent2; sleep 230
call problem.get '{"output":["name","severity","clock"]}' | cut -c1-600; echo
docker exec clab-$L-web1 systemctl start zabbix-agent2
echo "== 資源"; free -m | sed -n 2p; docker stats --no-stream --format '{{.Name}} {{.MemUsage}} {{.CPUPerc}}' | grep mon1; echo done
