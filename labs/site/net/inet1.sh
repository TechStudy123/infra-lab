# 外部の代わり（Web サイト2つ・名前を引く相手・時刻の合わせ先）
ip addr add 203.0.113.10/24 dev eth1
mkdir -p /srv/www && echo '<h1>www.example.com</h1>' > /srv/www/index.html
cat > /srv/web.py <<'P'
import http.server, ssl, threading, functools
h = functools.partial(http.server.SimpleHTTPRequestHandler, directory="/srv/www")
a = http.server.ThreadingHTTPServer(("", 80), h); b = http.server.ThreadingHTTPServer(("", 443), h)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain("/opt/lab/www.crt", "/opt/lab/www.key")
b.socket = c.wrap_socket(b.socket, server_side=True)
threading.Thread(target=a.serve_forever).start(); b.serve_forever()
P
python3 /srv/web.py >/dev/null 2>&1 &
dnsmasq --no-resolv --no-hosts --address=/example.com/203.0.113.10 --address=/example.net/203.0.113.10
printf 'local stratum 3\nallow all\ndriftfile /var/lib/chrony/drift\n' > /etc/chrony/chrony.conf
chronyd -x
