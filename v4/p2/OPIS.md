# v4-p2: udaljeni pristup računaru (Remote Desktop) i port forwarding

## Postavka

```
[sima-v4-pc]  192.168.1.2 (sshd)  --+
                                     +-- br0 [sima-v4-rtr] 192.168.1.1 | 203.0.113.1 --- [sima-v4-vani] 203.0.113.50 (laptop kod kuće)
[sima-v4-lan] 192.168.1.3          --+          NAT, port forwarding                                     203.0.113.66 (nepoznat)
```

Računar kojem se pristupa ima SSH server s vlastitom konfiguracijom u `/run/sima-v4p2` (sistemski `/etc/ssh` i
sshd računara se ne diraju). Prijava je samo ključem.

## Problem

Korisnik treba pristupiti svom računaru u firmi: iz iste LAN mreže i od kuće, preko interneta. Računar ima privatnu
adresu iza rutera s NAT-om. Na Windowsu: Enable Remote Desktop, port forwarding 3389 na ruteru i, radi sigurnosti,
promjena podrazumijevanog porta.

## Pristup rješavanju

1. Udaljeni pristup isključen: port 22 zatvoren (veza odbijena).
2. Uključen SSH server: pristup iz LAN-a radi.
3. Izvana: privatna adresa je nedostupna, a ruter nema servis.
4. Port forwarding (destination NAT) `203.0.113.1:3389 -> 192.168.1.2:22`: pristup izvana radi; server vidi pravu
   adresu klijenta.
5. Skeniranje poznatih portova (22, 80, 443, 3389), pa promjena porta servisa (3390) i vanjskog porta (50389).
6. Prosljeđivanje samo s poznate adrese: laptop prolazi, nepoznata adresa ne.

`pregled` samo čita: ko sluša na portovima 22 i 3389, stanje servisa `ssh`/`xrdp`, postavke SSH servera.

## Arhitektonske odluke

- **SSH umjesto RDP-a**: na Linux serveru udaljena administracija je SSH; grafički pristup (xrdp, GNOME Remote Desktop)
  koristi isti RDP protokol i istu mrežnu logiku (port, forwarding), pa je pouka ista.
- **Ruter s NAT-om u sredini**: problem "zašto ne mogu od kuće" je u NAT-u, ne u servisu. Bez rutera se port
  forwarding ne može pokazati.
- **Dvije vanjske adrese** (laptop i nepoznat): jedino tako se vidi da ograničenje izvora zaista radi.

## Dizajnerske odluke

- Prijava ključem i `PasswordAuthentication no` od prvog koraka: vježba ne pokazuje nesiguran način kao "normalan".
- Udaljena naredba ispisuje adresu računara i adresu klijenta koju server vidi: jasno je gdje je student "ušao" i da
  DNAT ne skriva klijenta.
- Promjena porta je prikazana kao smanjenje šuma, ne kao zaštita; zaštita su ključ, ograničenje izvora i VPN.

## Implementacijske odluke

- `sshd -f $LAB/sshd_config` u namespace-u, s vlastitim host ključem, `PidFile` i `AuthorizedKeysFile`; `UsePAM no` i
  `StrictModes no` jer su ključevi u `/run`, ne u home direktoriju.
- Port forwarding: `nft add rule ip nat prerouting iifname wan tcp dport 3389 dnat to 192.168.1.2:22`; povratni promet
  prevodi conntrack, pa nije potrebno posebno pravilo.
- Skener portova je `nc -z -w 1`; izvorna adresa se bira s `nc -s` i `ssh -b` umjesto posebnog namespace-a.

## Pokretanje

```bash
make v4-p2          # udaljeni pristup na ovom računaru (samo čita)
make v4-p2-lab      # vježba (sudo), PAUZA=1 čeka Enter
make v4-p2-clean
```
