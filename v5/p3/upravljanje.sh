#!/usr/bin/env bash
# v5/p3: upravljanje serverom. Windows Server 2016 GUI (Start meni: Server Manager, Windows PowerShell, Task Manager,
# Event Viewer, Control Panel, Windows Administrative Tools, Remote Desktop) i njihovi ekvivalenti na Linux serveru
# bez GUI-a. Samo čita: pregled stanja servera kao na kontrolnoj tabli Server Managera.
#
#   ./upravljanje.sh pregled    "Server Manager" za ovaj računar: ime, OS, role/servisi, portovi, greške, resursi
#   ./upravljanje.sh alati      tabela: Windows Server alat -> Linux naredba
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/../../lib/zajednicko.sh"

ima_systemd() { [ "$(ps -p 1 -o comm=)" = systemd ]; }

pregled() {
  korak "1. Local Server: ime računara, OS, jezgra, vrijeme rada (Server Manager > Local Server)"
  if ima_systemd; then kmd hostnamectl; else kmd uname -a; kmd grep -E '^(PRETTY_NAME|VERSION)=' /etc/os-release; fi
  kmd uptime
  korak "2. Role i servisi: koji servisi rade (Server Manager > Roles and Features, services.msc)"
  if ima_systemd; then
    kmd systemctl list-units --type=service --state=running --no-pager --no-legend
    korak "3. Servisi u grešci (crveno na kontrolnoj tabli Server Managera)"
    kmd systemctl --failed --no-pager
  else info "systemd nije aktivan (WSL bez systemd): servisi se ne mogu prikazati"; fi
  korak "4. Mrežni servisi koji primaju veze (role vidljive izvana): DNS 53, Kerberos 88, LDAP 389, SMB 445, RDP 3389 ..."
  kmd ss -tlnu
  korak "5. Event Viewer: greške iz ovog pokretanja (journalctl -p err -b)"
  if command -v journalctl >/dev/null && ima_systemd; then kmd sh -c "journalctl -p err -b --no-pager -q | tail -n 15"
  else info "journald nije dostupan"; fi
  korak "6. Task Manager / Performance: opterećenje, memorija, disk (detaljno: v3-p5)"
  kmd free -h
  kmd df -h /
  korak "7. Korisnici prijavljeni na server (Task Manager > Users)"
  kmd who
}

alati() {
  korak "Windows Server 2016 (GUI) -> Linux server (naredbe; grafički: Cockpit na https://server:9090)"
  printf '   %-40s %-44s %s\n' "Windows Server" "Linux" "Primjer" \
    "Server Manager > Local Server" "hostnamectl, timedatectl, ip addr" "v5-p3" \
    "Server Manager > Add Roles and Features" "apt install <paket>, systemctl enable --now" "v5-p4" \
    "Windows PowerShell" "bash (ssh za udaljeni rad)" "sve vježbe" \
    "Services (services.msc)" "systemctl status|start|stop|enable" "v3-p5" \
    "Event Viewer" "journalctl (-u servis, -p err, -b)" "v5-p3" \
    "Task Manager" "top, ps, free, kill" "v3-p5" \
    "Control Panel / Settings" "datoteke u /etc, netplan, timedatectl" "v1-p1" \
    "Computer Management > Disk Management" "lsblk, sfdisk, mdadm" "v2-p4, v2-p5" \
    "Local Users and Groups" "useradd, usermod, groups (domena: v5-p4)" "v5-p4" \
    "Windows Firewall with Advanced Security" "nftables, ufw" "v4-p3" \
    "Remote Desktop" "ssh, xrdp" "v4-p2" \
    "Windows Update" "apt, unattended-upgrades" "v3-p1"
  info "Server bez GUI-a (Server Core, Ubuntu Server) troši manje resursa i ima manje ažuriranja; upravlja se udaljeno."
}

case "${1:-}" in pregled) pregled ;; alati) alati ;;
  *) echo "Upotreba: $0 pregled | alati"; exit 1 ;; esac
