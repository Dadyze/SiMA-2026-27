#!/usr/bin/env bash
# v5/p4: Active Directory, DNS i DHCP role na jednom serveru (Windows Server: Add Roles and Features > Active Directory
# Domain Services + DNS Server + DHCP Server, pa "Promote this server to a domain controller"). Na Linuxu: Samba kao
# AD kontroler domene (s ugrađenim DNS serverom) i dnsmasq kao DHCP server. Klijent dobija adresu i DNS iz DHCP-a,
# pronalazi kontroler domene preko DNS-a (SRV zapisi) i prijavljuje se korisnikom iz domene (Kerberos).
# Server i klijent su u network namespace-ovima, a baza domene u /var/tmp/sima-v5p4: sistem računara ostaje netaknut.
#
#   [sima-v5-dc] dc1.sima.lab 10.50.0.10/24 ---- kabl (veth) ---- eth0 [sima-v5-klijent] adresa iz DHCP-a
#     AD DS (LDAP 389, Kerberos 88, SMB 445), DNS (53), DHCP (67)          domena SIMA.LAB
#
#   ./ad.sh pregled   šta treba za AD na Linuxu (paketi, vrijeme) i shema laba, samo čita
#   ./ad.sh vjezba    role, promocija u kontroler domene, DHCP, DNS, korisnici/grupe/OU, prijava na domenu (root)
#   ./ad.sh down      gasi servere i briše domenu i namespace-ove
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/../../lib/zajednicko.sh"
T=/var/tmp/sima-v5p4                     # baza domene (Samba targetdir)
LAB=/run/sima-v5p4
DC=10.50.0.10; REALM=SIMA.LAB; DOM=sima.lab
ADMINPASS='Sima.2026!'

# samba-tool na kontroleru domene, nad bazom ove vježbe (ne dira /etc/samba računara)
st() { echo "[dc1]\$ samba-tool $*"; ip netns exec sima-v5-dc samba-tool "$@" -s "$T/etc/smb.conf"; return 0; }

# naredba na klijentu s Kerberos postavkama domene (krb5.conf iz provizije, keš karata u $LAB)
kl() { echo "[klijent]\$ $*"; KRB5_CONFIG="$LAB/krb5.conf" KRB5CCNAME="FILE:$LAB/krb5cc" ip netns exec sima-v5-klijent "$@"; }

prijava() {  # korisnik lozinka: prijava na domenu (dobijanje Kerberos karte), kao Windows logon na domenu
  echo "[klijent]\$ kinit $1@$REALM"
  if printf '%s\n' "$2" | KRB5_CONFIG="$LAB/krb5.conf" KRB5CCNAME="FILE:$LAB/krb5cc" ip netns exec sima-v5-klijent kinit "$1@$REALM" >"$LAB/kinit.log" 2>&1
  then ok "prijava korisnika $1 na domenu $REALM"
  else ne "prijava korisnika $1 odbijena: $(grep -v '^Password' "$LAB/kinit.log" | tail -n1 | sed 's/.*Password for [^:]*: //')"; fi
}

pregled() {
  korak "1. Potrebni paketi (Windows: Add Roles and Features)"
  local p; for p in samba-ad-dc samba-tool:samba krb5-user smbclient dnsmasq; do
    if command -v "${p%%:*}" >/dev/null 2>&1 || dpkg -s "${p%%:*}" >/dev/null 2>&1; then ok "${p%%:*}"; else ne "${p%%:*} (./00-setup.sh)"; fi; done
  korak "2. Kontroler domene na ovom računaru? (portovi 53, 88, 389, 445)"
  kmd sh -c "ss -tln | awk 'NR==1 || \$4 ~ /:(53|88|389|445)\$/'"
  korak "3. Vrijeme: Kerberos odbija prijavu ako se satovi klijenta i servera razlikuju više od 5 minuta"
  command -v timedatectl >/dev/null && [ "$(ps -p 1 -o comm=)" = systemd ] && kmd timedatectl || kmd date
  korak "4. Shema laba (make v5-p4-lab)"
  sed -n '8,9p' "$0" | sed 's/^# \{0,1\}/   /'
}

vjezba() {
  treba_root vjezba; treba samba; treba samba-tool; treba kinit; treba smbclient; treba dnsmasq; treba dhcpcd; treba dig
  down >/dev/null 2>&1
  mkdir -p "$LAB" "$T" /etc/netns/sima-v5-dc /etc/netns/sima-v5-klijent
  ns_novi sima-v5-dc; ns_novi sima-v5-klijent
  ip link add eth0 netns sima-v5-dc type veth peer name eth0 netns sima-v5-klijent
  ip -n sima-v5-dc addr add $DC/24 dev eth0; ip -n sima-v5-dc link set eth0 up
  ip -n sima-v5-klijent link set eth0 up
  printf 'nameserver %s\nsearch %s\n' $DC $DOM > /etc/netns/sima-v5-dc/resolv.conf
  printf '127.0.0.1 localhost\n%s dc1.%s dc1\n' $DC $DOM > /etc/netns/sima-v5-dc/hosts
  echo "# DNS dolazi iz DHCP-a" > /etc/netns/sima-v5-klijent/resolv.conf
  printf '127.0.0.1 localhost\n' > /etc/netns/sima-v5-klijent/hosts

  korak "1. Server dc1: statička adresa $DC (server ne uzima adresu iz DHCP-a), klijent još nema adresu"
  kmd sima-v5-dc ip -br addr show eth0
  kmd sima-v5-klijent ip -br addr show eth0; pauza

  korak "2. Promote this server to a domain controller: nova šuma i domena $DOM (NetBIOS: SIMA), DNS ugrađen u AD"
  echo "[dc1]\$ samba-tool domain provision --realm=$REALM --domain=SIMA --server-role=dc --dns-backend=SAMBA_INTERNAL ..."
  ip netns exec sima-v5-dc samba-tool domain provision --realm=$REALM --domain=SIMA --server-role=dc --dns-backend=SAMBA_INTERNAL \
    --host-name=dc1 --host-ip=$DC --adminpass="$ADMINPASS" --targetdir="$T" \
    --option="pid directory = $T/run" --option="log file = $T/log/samba.log" --option="interfaces = lo eth0" \
    --option="bind interfaces only = yes" > "$LAB/provision.log" 2>&1 \
    || { tail -n 20 "$LAB/provision.log"; ne "provizija domene nije uspjela"; exit 1; }
  grep -E 'Server Role|Hostname|NetBIOS Domain|DNS Domain|DOMAIN SID' "$LAB/provision.log" | sed 's/.*#[0-9]*: /   /'
  info "Isto pitaju čarobnjak Windowsa: ime domene (FQDN), NetBIOS ime, lozinka administratora domene (DSRM)."; pauza

  korak "3. Pokretanje servisa kontrolera domene i portovi koje otvara"
  mkdir -p "$T/run" "$T/log" /run/samba
  kmd sima-v5-dc samba -s "$T/etc/smb.conf" -l "$T/log" -D
  local i; for i in $(seq 1 30); do ip netns exec sima-v5-dc ss -tln 2>/dev/null | grep -q ':389 ' && break; sleep 1; done
  kmd sh -c "ip netns exec sima-v5-dc ss -tlnu | awk 'NR==1 || (\$1==\"tcp\" && \$5 ~ /^10.50.0.10:(53|88|389|445|464|636|3268)\$/)'"
  info "53 DNS, 88 Kerberos (prijava), 389/636 LDAP (imenik), 445 SMB (SYSVOL, NETLOGON), 464 promjena lozinke, 3268 Global Catalog."; pauza

  korak "4. DHCP role na istom serveru: klijent uz adresu dobija i DNS server = kontroler domene"
  ip netns exec sima-v5-dc dnsmasq --conf-file=/dev/null --port=0 --pid-file="$LAB/dhcp.pid" --interface=eth0 --bind-interfaces \
    --dhcp-range=10.50.0.100,10.50.0.150,255.255.255.0,12h --dhcp-option=option:dns-server,$DC \
    --dhcp-option=option:domain-name,$DOM --dhcp-leasefile="$LAB/dhcp.leases" --log-facility="$LAB/dhcp.log" --log-dhcp
  echo "[klijent]\$ dhcpcd -4 -1 eth0 && dhcpcd -U eth0"
  mkdir -p /var/lib/dhcpcd
  ip netns exec sima-v5-klijent unshare -m sh -c \
    'mount -t tmpfs none /var/lib/dhcpcd && dhcpcd -c /bin/true -4 -1 -B -q -t 15 eth0 && dhcpcd -U -4 eth0' > "$LAB/zakup.txt" 2>/dev/null
  grep -E "^(ip_address|domain_name_servers|domain_name)=" "$LAB/zakup.txt" | sed 's/^/   /'
  local ip dns
  ip="$(sed -n "s/^ip_address='\{0,1\}\([0-9.]*\).*/\1/p" "$LAB/zakup.txt")"
  dns="$(sed -n "s/^domain_name_servers='\{0,1\}\([0-9.]*\).*/\1/p" "$LAB/zakup.txt")"
  printf 'nameserver %s\nsearch %s\n' "${dns:-$DC}" $DOM > /etc/netns/sima-v5-klijent/resolv.conf
  kmd sima-v5-klijent ip -br addr show eth0
  kmd sima-v5-klijent cat /etc/resolv.conf; pauza

  korak "5. DNS: klijent pronalazi kontroler domene preko SRV zapisa (zato AD ne radi bez ispravnog DNS-a)"
  kmd sima-v5-klijent dig +short -t SRV _ldap._tcp.$DOM
  kmd sima-v5-klijent dig +short -t SRV _kerberos._tcp.$DOM
  kmd sima-v5-klijent dig +short dc1.$DOM
  info "Klijent registruje svoje ime u DNS-u domene (Windows to radi sam, dinamičkim ažuriranjem):"
  st dns add $DC $DOM klijent1 A "${ip:-10.50.0.100}" -U administrator --password="$ADMINPASS" 2>&1 | grep -v WARNING
  kmd sima-v5-klijent dig +short klijent1.$DOM; pauza

  korak "6. Active Directory Users and Computers: organizacijska jedinica, grupa i korisnici"
  st ou add OU=Studenti
  st group add SiMA-grupaA --description="Studenti SiMA, grupa A"
  st user create ana 'Ana.Sima2026' --given-name=Ana --surname=Anic --userou=OU=Studenti 2>&1 | grep -v WARNING
  st user create emir 'Emir.Sima2026' --given-name=Emir --surname=Emiric --userou=OU=Studenti 2>&1 | grep -v WARNING
  st group addmembers SiMA-grupaA ana,emir
  st group listmembers SiMA-grupaA
  st user show ana --attributes=distinguishedName,memberOf,userPrincipalName
  pauza

  korak "7. Prijava na domenu s klijenta (Kerberos): korisnik postoji samo na serveru, ne na klijentu"
  cp "$T/private/krb5.conf" "$LAB/krb5.conf"
  kmd cat "$LAB/krb5.conf"
  prijava ana 'pogresna-lozinka'
  prijava ana 'Ana.Sima2026'
  kl klist
  kl smbclient //dc1.$DOM/netlogon --use-kerberos=required -N -c ls 2>&1 | grep -v -i 'password for'
  info "Jednom prijavom (karta za $REALM) korisnik pristupa resursima domene bez ponovnog unosa lozinke (single sign-on)."; pauza

  korak "8. Centralno upravljanje: administrator onemogući nalog na serveru i prijava odmah ne radi ni na jednom računaru"
  kl kdestroy
  st user disable ana
  prijava ana 'Ana.Sima2026'
  st user enable ana
  prijava ana 'Ana.Sima2026'
  st domain passwordsettings show
  info "Pravila lozinki, nalozi i grupe su na jednom mjestu (kontroler domene), a ne na svakom računaru posebno."
}

down() {
  local f; for f in "$T/run/samba.pid" "$LAB/dhcp.pid"; do [ -f "$f" ] && kill "$(cat "$f")" 2>/dev/null; done
  sleep 1
  ns_obrisi sima-v5-dc sima-v5-klijent
  rm -rf "$T" "$LAB" /etc/netns/sima-v5-dc /etc/netns/sima-v5-klijent
}

case "${1:-}" in pregled) pregled ;; vjezba) vjezba ;; down) treba_root down; down ;;
  *) echo "Upotreba: $0 pregled | vjezba | down"; exit 1 ;; esac
