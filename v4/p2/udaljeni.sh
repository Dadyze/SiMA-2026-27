#!/usr/bin/env bash
# v4/p2: udaljeni pristup računaru (Windows: Remote Desktop, RDP na portu 3389). Na Linuxu je to SSH (port 22) za
# naredbenu liniju, a xrdp ili GNOME Remote Desktop za grafički pristup preko istog RDP protokola. Vježba: pristup iz
# LAN-a, pristup izvana preko rutera (port forwarding = destination NAT), promjena podrazumijevanog porta i
# ograničenje na poznatu adresu. Sve u izoliranim network namespace-ovima, pa mreža računara ostaje netaknuta.
#
#   [sima-v4-pc] 192.168.1.2  (računar kojem se pristupa, sshd)  --+
#                                                                    +-- br0 [sima-v4-rtr] 192.168.1.1 | 203.0.113.1 --- [sima-v4-vani]
#   [sima-v4-lan] 192.168.1.3 (kolega u LAN-u)                   ---+          ruter: NAT, port forwarding               203.0.113.50 (laptop kod kuće)
#                                                                                                                          203.0.113.66 (nepoznat napadač)
#
#   ./udaljeni.sh pregled   da li ovaj računar prima udaljene veze (SSH, RDP), samo čita
#   ./udaljeni.sh vjezba    pristup iz LAN-a, port forwarding, promjena porta, ograničenje izvora (root)
#   ./udaljeni.sh down      briše namespace-ove
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/../../lib/zajednicko.sh"
LAB=/run/sima-v4p2
PC=192.168.1.2; WAN=203.0.113.1

# sshd u namespace-u računara, s vlastitom konfiguracijom (sistemski sshd i /etc/ssh ostaju netaknuti)
sshd_pokreni() {
  local port="$1"
  [ -f "$LAB/sshd.pid" ] && kill "$(cat "$LAB/sshd.pid")" 2>/dev/null && sleep 0.5
  cat > "$LAB/sshd_config" <<CFG
Port $port
HostKey $LAB/host_ed25519
PidFile $LAB/sshd.pid
AuthorizedKeysFile $LAB/authorized_keys
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
StrictModes no
CFG
  mkdir -p /run/sshd
  ip netns exec sima-v4-pc "$(command -v sshd)" -f "$LAB/sshd_config"
  sleep 0.5
}

# spoji ns [ssh opcije] adresa: udaljena prijava ključem; na udaljenom računaru ispiše adresu na koju je spojen
spoji() {
  local ns="$1"; shift
  echo "[${ns#sima-v4-}]\$ ssh $*"
  if ip netns exec "$ns" ssh -i "$LAB/kljuc" -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "$@" \
       'echo "   spojen na udaljeni računar: $(ip -4 -br addr show eth0 | tr -s " ")"; echo "   veza vidi klijenta kao: ${SSH_CLIENT%% *}"'
  then ok "udaljeni pristup radi"; else ne "nema veze"; fi
}

# port ns adresa port [izvor]: da li je TCP port otvoren (kao skener portova)
port() {
  local ns="$1" a="$2" p="$3" s="${4:-}"
  if ip netns exec "$ns" nc -z -w 1 ${s:+-s "$s"} "$a" "$p" 2>/dev/null; then ok "[${ns#sima-v4-}] $a:$p otvoren ${s:+(izvor $s)}"
  else ne "[${ns#sima-v4-}] $a:$p zatvoren / nedostupan ${s:+(izvor $s)}"; fi
}

pregled() {
  korak "1. Servisi za udaljeni pristup na ovom računaru: ko sluša na portu 22 (SSH) i 3389 (RDP)"
  kmd sh -c "ss -tln | awk 'NR==1 || \$4 ~ /:(22|3389)\$/'"
  korak "2. Stanje servisa (Windows: Settings > System > Remote Desktop > Enable Remote Desktop)"
  if [ "$(ps -p 1 -o comm=)" = systemd ]; then
    for s in ssh xrdp gnome-remote-desktop; do printf '   %-22s %s\n' "$s" "$(systemctl is-active "$s" 2>/dev/null || true)"; done
  else info "systemd nije aktivan"; fi
  korak "3. Postavke SSH servera (efektivne vrijednosti, ako je instaliran)"
  if command -v sshd >/dev/null && [ -r /etc/ssh/sshd_config ]; then
    kmd sh -c "grep -hiE '^\s*(Port|PasswordAuthentication|PermitRootLogin|AllowUsers)\b' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null || echo '   (sve na podrazumijevanim vrijednostima: Port 22)'"
  else info "SSH server nije instaliran (openssh-server)"; fi
  info "Uključivanje: sudo apt install openssh-server  (grafički: xrdp ili Settings > System > Remote Desktop na Ubuntu 24.04)"
}

vjezba() {
  treba_root vjezba; treba sshd; treba ssh; treba nft; treba nc
  down >/dev/null 2>&1
  mkdir -p "$LAB"
  ns_novi sima-v4-pc; ns_novi sima-v4-lan; ns_novi sima-v4-rtr; ns_novi sima-v4-vani
  ip -n sima-v4-rtr link add br0 type bridge; ip -n sima-v4-rtr link set br0 up
  ip -n sima-v4-rtr addr add 192.168.1.1/24 dev br0
  for h in pc lan; do
    ip link add eth0 netns "sima-v4-$h" type veth peer name "p-$h" netns sima-v4-rtr
    ip -n sima-v4-rtr link set "p-$h" master br0 up; ip -n "sima-v4-$h" link set eth0 up
  done
  ip -n sima-v4-pc addr add $PC/24 dev eth0; ip -n sima-v4-lan addr add 192.168.1.3/24 dev eth0
  ip -n sima-v4-pc route add default via 192.168.1.1; ip -n sima-v4-lan route add default via 192.168.1.1
  veza sima-v4-rtr wan sima-v4-vani eth0
  ip -n sima-v4-rtr addr add $WAN/24 dev wan
  ip -n sima-v4-vani addr add 203.0.113.50/24 dev eth0; ip -n sima-v4-vani addr add 203.0.113.66/24 dev eth0
  ip netns exec sima-v4-rtr sysctl -qw net.ipv4.ip_forward=1
  # ruter: LAN izlazi na internet preko jedne javne adrese (source NAT)
  ip netns exec sima-v4-rtr nft -f - <<NFT
table ip nat {
  chain prerouting { type nat hook prerouting priority dstnat; }
  chain postrouting { type nat hook postrouting priority srcnat; oifname "wan" masquerade; }
}
NFT
  ssh-keygen -q -t ed25519 -N "" -f "$LAB/host_ed25519"
  ssh-keygen -q -t ed25519 -N "" -C "student@laptop" -f "$LAB/kljuc"
  cp "$LAB/kljuc.pub" "$LAB/authorized_keys"

  korak "1. Udaljeni pristup isključen: na računaru $PC niko ne sluša na portu 22"
  port sima-v4-lan $PC 22
  info "Isto kao kad je u Windowsu 'Enable Remote Desktop' = Off: veza se odbija."; pauza

  korak "2. Uključen udaljeni pristup (Enable Remote Desktop: On): SSH server, prijava samo ključem"
  sshd_pokreni 22
  kmd cat "$LAB/sshd_config"
  kmd sima-v4-pc ss -tln
  spoji sima-v4-lan root@$PC
  info "Iz iste LAN mreže pristup radi odmah: računari su u istoj podmreži."; pauza

  korak "3. Pristup izvana (laptop kod kuće, 203.0.113.50): privatna adresa nije dostupna s interneta"
  spoji sima-v4-vani root@$PC
  spoji sima-v4-vani root@$WAN
  info "192.168.x.x se ne rutira na internetu, a ruter sam nema SSH server. Treba port forwarding."; pauza

  korak "4. Port forwarding na ruteru (NAT translation): $WAN:3389 -> $PC:22"
  kmd sima-v4-rtr nft add rule ip nat prerouting iifname wan tcp dport 3389 dnat to $PC:22
  kmd sima-v4-rtr nft list chain ip nat prerouting
  spoji sima-v4-vani -p 3389 root@$WAN
  info "Klijent se spaja na javnu adresu rutera; ruter mijenja odredište (destination NAT) i prosljeđuje vezu u LAN."
  info "Računar vidi pravu adresu klijenta (203.0.113.50), pa ga može i ograničiti po adresi (korak 6)."; pauza

  korak "5. Promjena podrazumijevanog porta: skeneri na internetu prvo probaju poznate portove"
  for p in 22 80 443 3389; do port sima-v4-vani $WAN $p; done
  info "Mijenjamo port servisa na računaru (22 -> 3390) i vanjski port na ruteru (3389 -> 50389)."
  sshd_pokreni 3390
  kmd grep '^Port' "$LAB/sshd_config"
  kmd sima-v4-rtr nft flush chain ip nat prerouting
  kmd sima-v4-rtr nft add rule ip nat prerouting iifname wan tcp dport 50389 dnat to $PC:3390
  for p in 22 3389 50389; do port sima-v4-vani $WAN $p; done
  spoji sima-v4-vani -p 50389 root@$WAN
  info "Nestandardni port smanjuje automatske napade, ali nije zaštita sam po sebi: port se može naći skeniranjem."; pauza

  korak "6. Firewall: prosljeđivanje samo s poznate adrese (laptop 203.0.113.50), svi ostali odbijeni"
  kmd sima-v4-rtr nft flush chain ip nat prerouting
  kmd sima-v4-rtr nft add rule ip nat prerouting iifname wan ip saddr 203.0.113.50 tcp dport 50389 dnat to $PC:3390
  port sima-v4-vani $WAN 50389 203.0.113.50
  port sima-v4-vani $WAN 50389 203.0.113.66
  info "Sigurniji udaljeni pristup: prijava ključem (ne lozinkom), ograničenje izvora i, najbolje, VPN do mreže,"
  info "pa port uopće nije otvoren prema internetu."
}

down() {
  [ -f "$LAB/sshd.pid" ] && kill "$(cat "$LAB/sshd.pid")" 2>/dev/null
  ns_obrisi sima-v4-pc sima-v4-lan sima-v4-rtr sima-v4-vani; rm -rf "$LAB"
}

case "${1:-}" in pregled) pregled ;; vjezba) vjezba ;; down) treba_root down; down ;;
  *) echo "Upotreba: $0 pregled | vjezba | down"; exit 1 ;; esac
