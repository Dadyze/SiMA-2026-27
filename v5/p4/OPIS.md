# v5-p4: Active Directory, DNS i DHCP role (kontroler domene)

## Postavka

```
[sima-v5-dc] dc1.sima.lab 10.50.0.10/24 ---- kabl (veth) ---- eth0 [sima-v5-klijent] adresa iz DHCP-a
  AD DS (LDAP 389, Kerberos 88, SMB 445), DNS (53), DHCP (67)          domena SIMA.LAB
```

Baza domene je u `/var/tmp/sima-v5p4` (Samba `--targetdir`), Kerberos postavke i keš karata klijenta u
`/run/sima-v5p4`. `/etc/samba`, `/etc/krb5.conf` i mreža računara se ne diraju.

## Problem

Firma želi korisnike, grupe i pravila lozinki na jednom mjestu, prijavu istim nalogom na bilo kojem računaru i
automatsku mrežnu konfiguraciju klijenata. Na Windows Serveru: role Active Directory Domain Services, DNS Server i
DHCP Server, pa "Promote this server to a domain controller".

## Pristup rješavanju

1. Server sa statičkom adresom, klijent bez adrese.
2. Promocija u kontroler domene: `samba-tool domain provision` (nova šuma `sima.lab`, NetBIOS `SIMA`, ugrađeni DNS).
3. Pokretanje servisa i portovi kontrolera domene (53, 88, 389, 445, 464, 636, 3268).
4. DHCP na istom serveru: klijent dobija adresu i DNS = kontroler domene.
5. DNS: SRV zapisi `_ldap._tcp` i `_kerberos._tcp` kojima klijent pronalazi kontroler; registracija imena klijenta.
6. "Active Directory Users and Computers": OU `Studenti`, grupa `SiMA-grupaA`, korisnici `ana` i `emir`.
7. Prijava na domenu s klijenta (Kerberos `kinit`): pogrešna lozinka, ispravna, karta, pristup dijeljenom `NETLOGON`
   bez ponovnog unosa lozinke.
8. Centralno upravljanje: onemogućen nalog se odmah ne može prijaviti; pravila lozinki domene.

`pregled` samo čita: potrebni paketi, da li ovaj računar već ima portove kontrolera domene, vrijeme (Kerberos).

## Arhitektonske odluke

- **Samba AD DC**: implementira isti protokolski skup kao Windows kontroler domene (LDAP, Kerberos, DNS, SMB), pa se
  pravi Windows računar može učlaniti u ovakvu domenu.
- **Tri role na jednom serveru**, kao na slajdu (AD DS + DHCP + DNS): DHCP dijeli DNS server kontrolera, a DNS nosi
  SRV zapise domene. Opis role DNS u čarobnjaku to i kaže: DNS i AD DS rade zajedno.
- **Klijent bez ikakve postavke domene osim DHCP-a**: sve što zna o domeni dobija iz DHCP-a i DNS-a.

## Dizajnerske odluke

- Pogrešna lozinka i onemogućen nalog se pokazuju namjerno: domena je vrijedna zato što odbija, i to centralno.
- Korisnici su u OU, a članstvo u grupi; `user show` ispisuje `distinguishedName` i `memberOf`, isto što se vidi u
  svojstvima korisnika u ADUC-u.
- Klijentovo ime se dodaje u DNS ručno (`samba-tool dns add`) uz napomenu da Windows klijent to radi sam.

## Implementacijske odluke

- `samba-tool domain provision --targetdir` drži cijelu domenu u jednom direktoriju; `pid directory`, `log file`,
  `interfaces` i `bind interfaces only` se zadaju kao `--option`, pa servis sluša samo u namespace-u. Soketi za
  komunikaciju procesa Sambe ostaju u podrazumijevanom `/run/samba` (tmpfs), a `smbd`/`winbindd` pri
  pokretanju naprave i prazne datoteke u `/var/log/samba`; dnevnici idu u `$T/log` (`samba -l`).
- `samba-tool ... -s $T/etc/smb.conf` radi direktno nad bazom kontrolera (kao ADUC na samom DC-u); `dns add` ide
  preko mreže uz korisnika `administrator`.
- Klijent: `KRB5_CONFIG` pokazuje na `krb5.conf` iz provizije (`dns_lookup_kdc = true`, KDC se nalazi preko DNS-a), a
  `KRB5CCNAME` na keš u `/run/sima-v5p4`.
- DHCP klijent (`dhcpcd`) radi u privremenom mount namespace-u s tmpfs-om na `/var/lib/dhcpcd`, kao u `v1-p1`;
  `dhcpcd -U` ispisuje dobijene opcije (adresa, DNS, domena), a `resolv.conf` klijenta se piše iz njih.
- `dnsmasq --port=0` je samo DHCP server (DNS je Samba na portu 53).

## Pokretanje

```bash
make v5-p4          # paketi, portovi, vrijeme (samo čita)
make v5-p4-lab      # vježba (sudo), PAUZA=1 čeka Enter
make v5-p4-clean
```
