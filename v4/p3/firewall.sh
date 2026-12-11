#!/usr/bin/env bash
# v4/p3: lični (personal) firewall i blokiranje web stranica (Windows Defender Firewall with Advanced Security,
# hosts datoteka, firewall rutera) te prisluškivanje nekriptovanog saobraćaja (Wireshark). Na Linuxu: nftables,
# /etc/hosts, DNS rutera (dnsmasq) i tcpdump. Sve u izoliranim network namespace-ovima: firewall računara se ne dira.
#
#   [sima-v4-pc]     192.168.1.2  lični firewall (licni-firewall.nft), web servis na portu 8080  --+
#                                                                                                   +-- br0 [sima-v4-rtr] 192.168.1.1 --- [sima-v4-net] "internet"
#   [sima-v4-kolega] 192.168.1.3  drugi računar u LAN-u                                          --+     DNS (dnsmasq), NAT,              klix.lab          198.51.100.10
#                                                                                                         firewall rutera                  x.lab             104.244.42.129
#                                                                                                                                          www.facebook.lab  157.240.0.35
#
#   ./firewall.sh pregled   stanje firewalla ovog računara (nftables, ufw) i hosts datoteka, samo čita
#   ./firewall.sh vjezba    profil, inbound i outbound pravila, hosts, blokiranje na ruteru, prisluškivanje (root)
#   ./firewall.sh down      briše namespace-ove
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/../../lib/zajednicko.sh"
LAB=/run/sima-v4p3
FB=157.240.0.35; X=104.244.42.129; KLIX=198.51.100.10

# web ns url [curl opcije...]: dohvati stranicu (kao preglednik), ispis prvog reda odgovora ili greške
web() {
  local ns="$1" url="$2"; shift 2
  local o; o="$(ip netns exec "$ns" curl -s -k --noproxy '*' --max-time 3 "$@" "$url" 2>&1 | head -n1)"
  if [ -n "$o" ]; then ok "[${ns#sima-v4-}] $url  ->  $o"; else ne "[${ns#sima-v4-}] $url  ->  nema odgovora"; fi
}

zona() {  # DNS zapisi na ruteru; $1 = adresa za facebook (0.0.0.0 = blokirano)
  printf '%s klix.lab\n%s x.lab\n%s www.facebook.lab facebook.lab\n' "$KLIX" "$X" "$1" > "$LAB/zona.hosts"
  [ -f "$LAB/dnsmasq.pid" ] && kill -HUP "$(cat "$LAB/dnsmasq.pid")" && sleep 0.3
  return 0
}

pregled() {
  korak "1. Pravila firewalla (nftables): bez sudo se ne vide; ufw/firewalld su sučelja koja prave ta pravila"
  if [ "$(id -u)" = 0 ]; then kmd nft list ruleset; else info "sudo nft list ruleset"; fi
  command -v ufw >/dev/null && { if [ "$(id -u)" = 0 ]; then kmd ufw status verbose; else info "sudo ufw status verbose"; fi; }
  korak "2. Otvoreni portovi (koji servisi primaju veze izvana)"
  kmd ss -tuln
  korak "3. hosts datoteka (Windows: C:\\Windows\\System32\\drivers\\etc\\hosts)"
  kmd cat /etc/hosts
  kmd grep -E '^hosts:' /etc/nsswitch.conf
  info "'files' prije 'dns': zapis u /etc/hosts ima prednost pred DNS serverom (zato blokiranje preko hosts radi)."
}

vjezba() {
  treba_root vjezba; treba nft; treba dnsmasq; treba curl; treba tcpdump; treba openssl; treba python3
  down >/dev/null 2>&1
  mkdir -p "$LAB/pc-dijeljeno" /etc/netns/sima-v4-pc /etc/netns/sima-v4-kolega
  ns_novi sima-v4-pc; ns_novi sima-v4-kolega; ns_novi sima-v4-rtr; ns_novi sima-v4-net
  ip -n sima-v4-rtr link add br0 type bridge; ip -n sima-v4-rtr link set br0 up
  ip -n sima-v4-rtr addr add 192.168.1.1/24 dev br0
  local h i=2
  for h in pc kolega; do
    ip link add eth0 netns "sima-v4-$h" type veth peer name "p-$h" netns sima-v4-rtr
    ip -n sima-v4-rtr link set "p-$h" master br0 up; ip -n "sima-v4-$h" link set eth0 up
    ip -n "sima-v4-$h" addr add "192.168.1.$i/24" dev eth0; ip -n "sima-v4-$h" route add default via 192.168.1.1
    echo "nameserver 192.168.1.1" > "/etc/netns/sima-v4-$h/resolv.conf"
    printf '127.0.0.1 localhost\n::1 localhost\n' > "/etc/netns/sima-v4-$h/hosts"
    i=$((i + 1))
  done
  veza sima-v4-rtr wan sima-v4-net eth0
  ip -n sima-v4-rtr addr add 203.0.113.1/24 dev wan; ip -n sima-v4-net addr add 203.0.113.2/24 dev eth0
  ip -n sima-v4-rtr route add default via 203.0.113.2
  for a in $KLIX $X $FB; do ip -n sima-v4-net addr add "$a/32" dev lo; done
  ip netns exec sima-v4-rtr sysctl -qw net.ipv4.ip_forward=1
  ip netns exec sima-v4-rtr nft -f - <<NFT
table ip nat {
  chain postrouting { type nat hook postrouting priority srcnat; oifname "wan" masquerade; }
}
table inet ruter {
  chain naprijed { type filter hook forward priority filter; policy accept; }
}
NFT
  zona "$FB"
  ip netns exec sima-v4-rtr dnsmasq --conf-file=/dev/null --pid-file="$LAB/dnsmasq.pid" --listen-address=192.168.1.1 \
    --bind-interfaces --no-resolv --no-hosts --addn-hosts="$LAB/zona.hosts"
  openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=klix.lab" -keyout "$LAB/key.pem" -out "$LAB/cert.pem" 2>/dev/null
  ip netns exec sima-v4-net python3 "$DIR/web_server.py" "$LAB/cert.pem" "$LAB/key.pem" >"$LAB/web.log" 2>&1 & echo $! > "$LAB/web.pid"
  echo "dijeljeni dokumenti na računaru 192.168.1.2" > "$LAB/pc-dijeljeno/index.html"
  ip netns exec sima-v4-pc python3 -m http.server 8080 -d "$LAB/pc-dijeljeno" >/dev/null 2>&1 & echo $! > "$LAB/pc-web.pid"
  sleep 1

  korak "1. Bez firewalla: kolega iz LAN-a dolazi do servisa na računaru, računar do svih stranica"
  ping1 sima-v4-kolega 192.168.1.2 "(ping na računar)"
  web sima-v4-kolega http://192.168.1.2:8080/
  web sima-v4-pc http://klix.lab/; web sima-v4-pc http://x.lab/; web sima-v4-pc http://www.facebook.lab/; pauza

  korak "2. Uključen lični firewall: dolazne veze koje nisu dozvoljene pravilom se blokiraju, odlazne dozvoljavaju"
  kmd sima-v4-pc nft -f "$DIR/licni-firewall.nft"
  kmd sima-v4-pc nft list ruleset
  ping1 sima-v4-kolega 192.168.1.2 "(ping na računar)"
  web sima-v4-kolega http://192.168.1.2:8080/
  web sima-v4-pc http://klix.lab/
  info "Odgovori na veze koje je računar sam otvorio prolaze (ct state established): surfanje radi, a izvana se ne vidi"
  info "ništa. Isto je u Windowsu: na Public profilu ni ping na računar ne prolazi."; pauza

  korak "3. Inbound rule (Rule Type: Port): dozvoljen TCP 8080, ali samo iz lokalne mreže (Scope)"
  kmd sima-v4-pc nft add rule inet sima_licni ulaz ip saddr 192.168.1.0/24 tcp dport 8080 accept comment '"web dijeljenje (LAN)"'
  kmd sima-v4-pc nft list chain inet sima_licni ulaz
  web sima-v4-kolega http://192.168.1.2:8080/
  ping1 sima-v4-kolega 192.168.1.2 "(ping i dalje blokiran: nema pravila za ICMP)"; pauza

  korak "4. Outbound rule (Custom, All programs, Any protocol, Scope: $X, Action: Block the connection)"
  kmd sima-v4-pc nft add rule inet sima_licni izlaz ip daddr $X drop comment '"blokiran x.lab"'
  web sima-v4-pc http://x.lab/
  ping1 sima-v4-pc $X "(x.lab)"
  web sima-v4-pc http://klix.lab/
  info "Pravilo po IP adresi blokira sve programe i protokole prema toj adresi (ping, preglednik, aplikacije)."; pauza

  korak "5. Pravilo za program: Windows bira program (putanja .exe), Linux korisnika ili servis koji ga pokreće"
  kmd sima-v4-pc nft add rule inet sima_licni izlaz meta skuid nobody tcp dport '{ 80, 443 }' drop comment '"nobody bez weba"'
  echo "[pc]\$ setpriv --reuid=nobody --regid=nogroup --clear-groups curl http://klix.lab/"
  if ip netns exec sima-v4-pc setpriv --reuid=nobody --regid=nogroup --clear-groups curl -s --noproxy '*' --max-time 2 http://klix.lab/ >/dev/null 2>&1
  then ne "korisnik nobody je došao do weba"; else ok "korisnik nobody: web blokiran"; fi
  web sima-v4-pc http://klix.lab/
  info "Za servise: 'socket cgroupv2 level 2 \"system.slice/ime.service\"' bira tačno jedan systemd servis."; pauza

  korak "6. Blokiranje stranice preko hosts datoteke (preusmjerava ime, kao DNS, prije pitanja DNS serveru)"
  echo "0.0.0.0 www.facebook.lab facebook.lab   # BLOKIRANJE PRISTUPA FACEBOOKU SA PC RAČUNARA" >> /etc/netns/sima-v4-pc/hosts
  kmd sima-v4-pc cat /etc/hosts
  kmd sima-v4-pc getent hosts www.facebook.lab
  web sima-v4-pc http://www.facebook.lab/
  web sima-v4-kolega http://www.facebook.lab/
  web sima-v4-pc http://$FB/
  info "hosts djeluje samo na jednom računaru i samo na ime: kolega i dalje može, a i ovaj računar preko IP adrese."; pauza

  korak "7. Blokiranje na ruteru, za cijelu LAN mrežu: DNS rutera vraća 0.0.0.0, firewall rutera odbacuje adresu"
  zona 0.0.0.0; echo "\$ (ruter) www.facebook.lab -> 0.0.0.0 u DNS zapisima, kill -HUP dnsmasq"
  kmd sima-v4-kolega dig +short www.facebook.lab
  kmd sima-v4-rtr nft add rule inet ruter naprijed iifname br0 ip daddr $FB drop
  web sima-v4-kolega http://www.facebook.lab/
  web sima-v4-kolega http://$FB/
  web sima-v4-pc http://$FB/
  web sima-v4-kolega http://klix.lab/
  info "Jedno pravilo na ruteru važi za sve računare u LAN-u i korisnik ga ne može zaobići na svom računaru."; pauza

  korak "8. Prisluškivanje (Wireshark): ruter (ili bilo ko na javnoj WiFi mreži) vidi nekriptovan saobraćaj"
  ip netns exec sima-v4-rtr timeout 5 tcpdump -i br0 -l -n -A 'tcp port 80 or tcp port 443' > "$LAB/snimak.txt" 2>/dev/null &
  local snimac=$!; sleep 1
  web sima-v4-pc http://klix.lab/prijava -d 'korisnik=ana&lozinka=Tajna2026'
  web sima-v4-pc https://klix.lab/prijava -d 'korisnik=emir&lozinka=Sifra2026'
  wait "$snimac"
  echo "\$ tcpdump -i br0 -A 'tcp port 80 or tcp port 443' | grep lozinka"
  if grep -a 'lozinka=' "$LAB/snimak.txt" | sed 's/^/   uhvaćeno: /'; then :; else info "ništa"; fi
  grep -aq 'Sifra2026' "$LAB/snimak.txt" && ne "HTTPS lozinka vidljiva" || ok "HTTPS: lozinka (Sifra2026) nije vidljiva, saobraćaj je kriptovan"
  info "HTTP šalje lozinku kao običan tekst. HTTPS kriptuje sadržaj jedne stranice, a VPN cijeli saobraćaj računara,"
  info "zato je VPN sigurnija zaštita na javnim (Public) mrežama."
}

down() {
  local f; for f in web pc-web; do [ -f "$LAB/$f.pid" ] && kill "$(cat "$LAB/$f.pid")" 2>/dev/null; done
  ns_obrisi sima-v4-pc sima-v4-kolega sima-v4-rtr sima-v4-net
  rm -rf "$LAB" /etc/netns/sima-v4-pc /etc/netns/sima-v4-kolega
}

case "${1:-}" in pregled) pregled ;; vjezba) vjezba ;; down) treba_root down; down ;;
  *) echo "Upotreba: $0 pregled | vjezba | down"; exit 1 ;; esac
