#!/usr/bin/env python3
"""v4/p3: "web stranice na internetu" za vježbu: HTTP (port 80) i HTTPS (port 443, samopotpisani certifikat).
Odgovara imenom stranice prema adresi na koju je stigao zahtjev; POST /prijava prima korisničko ime i lozinku.

  python3 web_server.py cert.pem key.pem
"""
import http.server
import ssl
import sys
import threading

STRANICE = {"198.51.100.10": "klix.lab", "104.244.42.129": "x.lab", "157.240.0.35": "www.facebook.lab"}


class Handler(http.server.BaseHTTPRequestHandler):
    def odgovor(self, tekst):
        tijelo = (tekst + "\n").encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(tijelo)))
        self.end_headers()
        self.wfile.write(tijelo)

    def do_GET(self):
        self.odgovor(f"stranica {STRANICE.get(self.connection.getsockname()[0], '?')}")

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        self.odgovor("prijava uspješna")

    def log_message(self, *a):
        pass


def pokreni(port, kontekst=None):
    s = http.server.ThreadingHTTPServer(("0.0.0.0", port), Handler)
    if kontekst:
        s.socket = kontekst.wrap_socket(s.socket, server_side=True)
    threading.Thread(target=s.serve_forever, daemon=True).start()


if __name__ == "__main__":
    k = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    k.load_cert_chain(sys.argv[1], sys.argv[2])
    pokreni(80)
    pokreni(443, k)
    threading.Event().wait()
