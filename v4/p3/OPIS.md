# v4-p3: lični firewall, blokiranje web stranica i prisluškivanje saobraćaja

## Postavka

```
[sima-v4-pc]     192.168.1.2  lični firewall, web servis :8080  --+
                                                                   +-- br0 [sima-v4-rtr] 192.168.1.1 --- [sima-v4-net] "internet"
[sima-v4-kolega] 192.168.1.3                                     --+     DNS (dnsmasq), NAT,              klix.lab          198.51.100.10
                                                                          firewall rutera                  x.lab             104.244.42.129
                                                                                                           www.facebook.lab  157.240.0.35
```

Datoteke: `licni-firewall.nft` (profil ličnog firewalla) i `web_server.py` (web stranice na HTTP i HTTPS).

## Problem

Računar treba zaštititi od neželjenih dolaznih veza, a korisnicima blokirati pojedine stranice: na jednom računaru i
za cijelu LAN mrežu. Uz to treba pokazati zašto je nekriptovan saobraćaj na javnoj WiFi mreži opasan. Na Windowsu:
Windows Defender Firewall with Advanced Security (profili, Inbound/Outbound Rules), hosts datoteka, firewall rutera
i Wireshark.

## Pristup rješavanju

1. Bez firewalla: kolega dolazi do servisa na računaru, računar do svih stranica.
2. Profil ličnog firewalla: dolazno blokirano, odlazno dozvoljeno; odgovori na vlastite veze prolaze.
3. Inbound rule (Port 8080, Scope: LAN).
4. Outbound rule (Custom: sve programe, svi protokoli, adresa `104.244.42.129`, Block).
5. Pravilo za "program": na Linuxu po korisniku (`meta skuid`) ili systemd servisu (`socket cgroupv2`).
6. hosts datoteka: `0.0.0.0 www.facebook.lab` blokira ime na jednom računaru (IP adresa i drugi računari prolaze).
7. Ruter: DNS vraća `0.0.0.0` i firewall rutera odbacuje adresu, za sve u LAN-u.
8. `tcpdump` na ruteru: lozinka poslana HTTP-om se vidi, poslana HTTPS-om ne.

`pregled` samo čita: pravila nftables/ufw (sa sudo), otvoreni portovi, `/etc/hosts` i redoslijed u `nsswitch.conf`.

## Arhitektonske odluke

- **nftables** je firewall jezgre na koji se svode ufw i firewalld; pravila se vide tačno kako ih jezgra primjenjuje.
- **Tri mjesta blokiranja** (računar, hosts, ruter) jer imaju različit domet i različito se zaobilaze; to je poenta
  slajda "Blokiranje pristupa izabranim web stranicama".
- **Ruter kao tačka prisluškivanja**: na javnoj WiFi mreži upravo uređaj na putu (ili napadač u istoj mreži) vidi
  saobraćaj.

## Dizajnerske odluke

- Profil je datoteka u repozitoriju (`licni-firewall.nft`), a pravila se dodaju jedno po jedno, kao koraci čarobnjaka
  New Inbound/Outbound Rule (Rule Type, Scope, Action).
- Adrese i imena liče na prave (x.lab na adresi X/Twittera, facebook.lab na Facebookovoj), ali su u dokumentacijskim
  i lokalnim domenama, pa se ništa ne šalje na internet.
- Svaka blokada se odmah provjerava "izvana" (kolega, IP adresa umjesto imena), da se vidi i šta NE blokira.

## Implementacijske odluke

- `ip netns exec` montira `/etc/netns/<ime>/hosts` i `resolv.conf` preko `/etc/...`, pa svaki namespace ima svoju hosts
  datoteku bez diranja `/etc/hosts` računara.
- DNS rutera čita zapise iz `--addn-hosts`; promjena zapisa i `kill -HUP` je blokiranje bez restarta servera.
- `ct state established,related accept` je prvo pravilo ulaznog lanca: bez njega bi `policy drop` blokirao i odgovore
  na odlazne veze.
- `curl --noproxy '*'`: proxy postavke okruženja ne smiju preusmjeriti zahtjeve laba.
- `tcpdump -A` piše u datoteku dok `timeout` ne završi snimanje; traži se tekst `lozinka=`.

## Pokretanje

```bash
make v4-p3          # firewall i hosts ovog računara (samo čita)
make v4-p3-lab      # vježba (sudo), PAUZA=1 čeka Enter
make v4-p3-clean
```
