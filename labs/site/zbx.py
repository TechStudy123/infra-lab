#!/usr/bin/env python3
"""監視サーバー（Zabbix）の、練習用の準備。steps.sh から呼ぶ
  zbx.py base     … 画面を日本語にし、サインインを省いて使えるようにする（練習用。ゲストに管理者の役割を付ける）。名前も引けるようにする
  zbx.py hosts    … web1・web2 を登録する（第8章の「監視ツールにサーバーを登録する」が終わった形）
  zbx.py all      … 残りのサーバーも登録する（結合試験で見つけた抜けを直した形）
  zbx.py portal   … ポータルが開けるかの監視を足す（「サービスを止めて、検知されるまでを確かめる」が終わった形）"""
import json, subprocess, sys, time, urllib.request
U, T = "http://127.0.0.1:8080/api_jsonrpc.php", None


def c(m, p):
    h = {"Content-Type": "application/json-rpc", **({"Authorization": "Bearer " + T} if T else {})}
    d = json.load(urllib.request.urlopen(urllib.request.Request(U, json.dumps(dict(jsonrpc="2.0", method=m, params=p, id=1)).encode(), h), timeout=30))
    if "error" in d:
        raise RuntimeError(f"{m}: {d['error']}")
    return d["result"]


def one(m, **f):
    r = c(m, dict(filter=f))
    return r[0] if r else None


for i in range(90):      # 起動して、答えられるようになるまで待つ
    try:
        T = c("user.login", dict(username="Admin", password="zabbix"))
        break
    except Exception as e:
        err = e
        time.sleep(2)
else:
    sys.exit(f"Zabbix が答えません: {err}")
for what in sys.argv[1:]:
    if what == "base":
        subprocess.run(["docker", "exec", "clab-site-mon1", "sh", "-c", r'printf "nameserver 192.168.30.12\nnameserver 192.168.30.13\n" > /etc/resolv.conf'])
        c("settings.update", dict(default_lang="ja_JP"))      # ゲストの画面は、全体の言葉に従う
        g = one("user.get", username="guest")
        c("user.update", dict(userid=g["userid"], roleid="3", autologout="0", usrgrps=[dict(usrgrpid=one("usergroup.get", name="Zabbix administrators")["usrgrpid"])]))
        z = one("host.get", host="Zabbix server")
        if z:      # 監視サーバー自身の見本の登録は、一覧に出さない
            c("host.delete", [z["hostid"]])
        t = one("template.get", host="Linux by Zabbix agent")      # ラボは1台の上で全部動くので、「CPU が混んでいる」の知らせが出やすい。出さないようにする
        for m in c("usermacro.get", dict(hostids=[t["templateid"]], filter=dict(macro="{$LOAD_AVG_PER_CPU.MAX.WARN}"))):
            c("usermacro.update", dict(hostmacroid=m["hostmacroid"], value="100"))
    grp = [dict(groupid=one("hostgroup.get", name="Linux servers")["groupid"])]
    if what in ("hosts", "all"):
        t = [dict(templateid=one("template.get", host="Linux by Zabbix agent")["templateid"])]
        rest = (("dhcp1", "192.168.30.11"), ("dns1", "192.168.30.12"), ("dns2", "192.168.30.13"), ("lb1", "192.168.30.31"), ("lb2", "192.168.30.32"), ("log1", "192.168.30.41"), ("proxy1", "192.168.40.11"))
        for h, ip in (("web1", "192.168.30.21"), ("web2", "192.168.30.22")) + (rest if what == "all" else ()):
            if not one("host.get", host=h):
                c("host.create", dict(host=h, interfaces=[dict(type=1, main=1, useip=1, ip=ip, dns="", port="10050")], groups=grp, templates=t))
    if what == "portal" and not one("host.get", host="portal"):
        p = c("host.create", dict(host="portal", groups=grp))["hostids"][0]
        c("httptest.create", dict(name="portal", hostid=p, delay="10s", steps=[dict(name="top", no=1, url="https://portal.corp.example.jp/", required="Soramine Portal", status_codes="200", timeout="5s")]))
        c("trigger.create", dict(description="ポータルが開けない", expression="last(/portal/web.test.fail[portal])<>0", priority=4))
print("OK:", " ".join(sys.argv[1:]))
