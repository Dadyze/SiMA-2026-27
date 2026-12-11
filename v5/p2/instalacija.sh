#!/usr/bin/env bash
# v5/p2: instalacija serverskog OS-a. Windows Server 2016 se instalira kao Server Core (bez GUI-a, preporučeno) ili
# Desktop Experience; Ubuntu Server se instalira bez GUI-a, a ponovljiva instalacija je opisana datotekom
# autoinstall.yaml (Windows: autounattend.xml). Vježba: da li hardver zadovoljava minimalne zahtjeve i provjera
# datoteke za automatsku instalaciju. Ništa se ne instalira; probna instalacija u VM-u: v2-p6.
#
#   ./instalacija.sh pregled    ovaj računar u odnosu na minimalne zahtjeve (samo čita)
#   ./instalacija.sh provjera   provjera autoinstall.yaml (YAML, obavezni ključevi, lozinka je hash, cloud-init schema)
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/../../lib/zajednicko.sh"

zahtjev() {  # opis ima treba jedinica (veće ili jednako)
  local opis="$1" ima="$2" treba="$3" j="$4"
  if awk -v a="$ima" -v b="$treba" 'BEGIN{exit !(a+0 >= b+0)}'; then ok "$(printf '%-38s ima %6s %-3s  treba >= %s %s' "$opis" "$ima" "$j" "$treba" "$j")"
  else ne "$(printf '%-38s ima %6s %-3s  treba >= %s %s' "$opis" "$ima" "$j" "$treba" "$j")"; fi
}

pregled() {
  korak "1. Hardver ovog računara"
  local arh ghz ram disk virt
  arh="$(uname -m)"
  ghz="$(awk -F: '/^cpu MHz/ {m=$2>m?$2:m} END {printf "%.1f", m/1000}' /proc/cpuinfo)"
  ram="$(awk '/^MemTotal/ {printf "%.1f", $2/1048576}' /proc/meminfo)"
  disk="$(df -BG --output=avail / | tail -n1 | tr -dc 0-9)"
  virt="$(grep -cwE 'vmx|svm' /proc/cpuinfo)"
  kmd sh -c "lscpu | grep -E '^(Architecture|Model name|CPU\\(s\\)|Virtualization)'"
  printf '   %-27s %s\n' "arhitektura:" "$arh" "procesor (GHz):" "$ghz" "RAM (GB):" "$ram" "slobodno na / (GB):" "$disk" \
    "virtualizacija (vmx/svm):" "$([ "$virt" -gt 0 ] && echo da || echo ne)"
  [ "$arh" = x86_64 ] && ok "64-bitni procesor (x64): oba OS-a su samo 64-bitna" || ne "nije x86_64"

  korak "2. Windows Server 2016 (Microsoft: minimalni zahtjevi)"
  zahtjev "procesor" "$ghz" 1.4 GHz
  zahtjev "RAM, Server Core" "$ram" 0.5 GB
  zahtjev "RAM, Desktop Experience" "$ram" 2 GB
  zahtjev "disk (sistemska particija)" "$disk" 32 GB
  info "Server Core je oko 4 GB manji od Desktop Experience, ima manje ažuriranja i manju površinu za napad."

  korak "3. Ubuntu Server 24.04 LTS (Canonical: minimalni zahtjevi, ISO instalacija)"
  zahtjev "RAM (minimum / preporuka 3 GB)" "$ram" 1.5 GB
  zahtjev "disk (minimum / preporuka 25 GB)" "$disk" 5 GB
  info "Napomena: cpu MHz je trenutna frekvencija (štednja energije je može prikazati nižom od nominalne)."

  korak "4. Izbor načina instalacije (Windows Setup: 'Select the operating system you want to install')"
  printf '   %-50s %s\n' "Windows Server 2016 Standard" "Server Core: bez GUI-a, upravljanje PowerShellom/udaljeno" \
    "Windows Server 2016 Standard (Desktop Experience)" "s GUI-em (Server Manager, Explorer)" \
    "Datacenter / Datacenter (Desktop Experience)" "isto, licenca za neograničen broj VM-ova" \
    "Ubuntu Server (minimal)" "bez GUI-a; upravljanje SSH-om (v4-p2), Cockpit (web)"
}

provjera() {
  korak "1. autoinstall.yaml: Ubuntu instalacija bez pitanja (Windows: autounattend.xml)"
  kmd sed -n '/^autoinstall:/,$p' "$DIR/autoinstall.yaml"
  korak "2. Provjera: ispravan YAML, obavezni ključevi, lozinka nije običan tekst"
  python3 - "$DIR/autoinstall.yaml" <<'PY'
import sys
try:
    import yaml
except ImportError:
    sys.exit("   nema python3-yaml (sudo apt install python3-yaml)")
d = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
a = d.get("autoinstall", {})
def r(uslov, tekst):
    print(("   \033[32mOK\033[0m   " if uslov else "   \033[31mNE\033[0m   ") + tekst)
    return uslov
sve = all([
    r(a.get("version") == 1, "autoinstall.version = 1"),
    r("identity" in a and {"hostname", "username", "password"} <= set(a["identity"]), "identity: hostname, username, password"),
    r(str(a.get("identity", {}).get("password", "")).startswith("$6$"), "lozinka je SHA-512 hash ($6$...), ne običan tekst"),
    r(a.get("ssh", {}).get("install-server") is True, "ssh.install-server: udaljeno upravljanje odmah nakon instalacije"),
    r(a.get("ssh", {}).get("allow-pw") is False, "ssh.allow-pw: false (prijava samo ključem)"),
    r("layout" in a.get("storage", {}), "storage.layout: raspored diska zadan (" + str(a.get("storage", {}).get("layout", {}).get("name")) + ")"),
    r(bool(a.get("network", {}).get("ethernets")), "network: statička adresa servera"),
])
sys.exit(0 if sve else 1)
PY
  korak "3. Provjera sheme alatom cloud-init (ako je instaliran)"
  if command -v cloud-init >/dev/null; then kmd cloud-init schema --config-file "$DIR/autoinstall.yaml"
  else info "cloud-init nije instaliran; shema se provjerava na instalacijskom mediju"; fi
  info "Lozinka u datoteci: hash od 'Sima.2026!'. Vlastiti hash: openssl passwd -6"
}

case "${1:-}" in pregled) pregled ;; provjera) provjera ;;
  *) echo "Upotreba: $0 pregled | provjera"; exit 1 ;; esac
