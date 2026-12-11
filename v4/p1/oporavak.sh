#!/usr/bin/env bash
# v4/p1: oporavak izgubljenih podataka (Windows: GetDataBack, Recuva, Stellar Data Recovery). Na Linuxu:
# ntfsundelete (obrisane datoteke iz MFT-a, kao Recuva) i photorec (pretraga cijelog diska po potpisima datoteka,
# kao "Level 4" u GetDataBacku). Sve se radi na disku-datoteci s NTFS-om (loop), pa diskovi računara ostaju netaknuti.
#
#   USB disk (NTFS, 128 MB):  Dokumenti/diplomski.txt  Dokumenti/ocjene.csv  Slike/ekskurzija.png
#   kopija diska (dd)  ->  oporavak s kopije  ->  odredište: drugi disk (/var/tmp/sima-v4p1/oporavljeno)
#
#   ./oporavak.sh pregled   diskovi i datotečni sistemi računara, alati za oporavak (samo čita)
#   ./oporavak.sh vjezba    brisanje, oporavak obrisanih datoteka, brzi format, oporavak po potpisima (root)
#   ./oporavak.sh down      otkači i obriši disk vježbe
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/../../lib/zajednicko.sh"
LAB=/var/tmp/sima-v4p1
SLIKA="$LAB/usb-disk.img"
KOPIJA="$LAB/kopija-diska.img"
MNT=/mnt/sima-usb
ODR="$LAB/oporavljeno"

# slika s "fotografijom": PNG sa šumom (ne kompresuje se, pa zauzima više klastera, kao prava fotografija)
napravi_png() {
  python3 - "$1" <<'PY'
import random, struct, sys, zlib
w, h = 160, 120
random.seed(2026)
raw = b"".join(b"\x00" + bytes(random.getrandbits(8) for _ in range(w * 3)) for _ in range(h))
def ch(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                              + ch(b"IDAT", zlib.compress(raw)) + ch(b"IEND", b""))
PY
}

# uporedi oporavljenu datoteku s originalom (po sadržaju, prvih N bajtova = veličina originala)
uporedi() {
  local orig="$1" opor="$2" n
  n="$(stat -c %s "$LAB/original/$orig")"
  if [ -f "$opor" ] && cmp -s -n "$n" "$LAB/original/$orig" "$opor"; then ok "$orig: sadržaj identičan originalu ($n bajtova)"
  else ne "$orig: nije oporavljena"; fi
}

pregled() {
  korak "1. Diskovi i particije računara (lsblk): s kojeg diska bi se oporavljalo"
  kmd lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINT -e 7
  korak "2. Datotečni sistemi (df -T)"
  kmd df -hT -x tmpfs -x devtmpfs -x squashfs -x overlay
  korak "3. Alati za oporavak (besplatni, open source)"
  for t in ntfsundelete photorec testdisk extundelete; do
    if command -v "$t" >/dev/null; then ok "$t"; else ne "$t (nije instaliran)"; fi; done
  info "ntfsundelete: obrisane datoteke s NTFS-a (Recuva);  testdisk: izgubljene particije, undelete (FAT/NTFS/ext);"
  info "photorec: pretraga cijelog diska po potpisima datoteka, radi i nakon formatiranja (GetDataBack Level 4)."
  korak "4. Zlatno pravilo"
  info "Ništa ne pisati na disk s kojeg se oporavlja: prvo napraviti kopiju diska (dd), oporavljati s kopije,"
  info "a oporavljene datoteke spremati na DRUGI disk (Stellar: 'Select Destination')."
}

vjezba() {
  treba_root vjezba; treba mkntfs; treba ntfs-3g; treba ntfsundelete; treba photorec
  dolje >/dev/null 2>&1
  mkdir -p "$LAB/original" "$ODR/level2" "$ODR/level4" "$MNT"

  korak "1. USB disk (128 MB) s NTFS-om i podacima korisnika"
  truncate -s 128M "$SLIKA"
  kmd mkntfs -F -Q -q -L USB-STUDENT "$SLIKA" 2>/dev/null
  mount -t ntfs-3g -o loop "$SLIKA" "$MNT"; echo "\$ mount -t ntfs-3g -o loop $SLIKA $MNT"
  mkdir -p "$MNT/Dokumenti" "$MNT/Slike"
  seq 1 3000 | sed 's/^/Diplomski rad, red /' > "$MNT/Dokumenti/diplomski.txt"
  printf 'indeks;ime;ocjena\n101;Ana;9\n102;Emir;8\n' > "$MNT/Dokumenti/ocjene.csv"
  napravi_png "$MNT/Slike/ekskurzija.png"
  cp "$MNT/Dokumenti/diplomski.txt" "$MNT/Dokumenti/ocjene.csv" "$MNT/Slike/ekskurzija.png" "$LAB/original/"
  kmd ls -lR "$MNT"; pauza

  korak "2. Greška korisnika: brisanje bez kante za smeće (Shift+Delete)"
  kmd rm "$MNT/Dokumenti/diplomski.txt" "$MNT/Slike/ekskurzija.png"
  kmd ls -lR "$MNT"
  kmd umount "$MNT"
  info "Datoteka nije izbrisana s diska: u MFT-u je samo označena kao obrisana, a njeni klasteri kao slobodni."
  info "Sve dok se ti klasteri ne prepišu novim podacima, sadržaj se može vratiti. Zato: odmah prestati pisati na disk."; pauza

  korak "3. Kopija diska (forenzička slika): oporavak se radi s kopije, original se više ne dira"
  L="$(losetup -f --show -r "$SLIKA")"; echo "\$ losetup -f --show -r $SLIKA   ->  $L (samo za čitanje)"
  kmd dd if="$L" of="$KOPIJA" bs=4M status=none
  losetup -d "$L"
  kmd sha256sum "$SLIKA" "$KOPIJA"
  info "Isti hash: kopija je identična disku. Na pravom disku: dd if=/dev/sdb of=kopija.img (ili ddrescue za oštećen disk)."; pauza

  korak "4. Level 1 (GetDataBack): samo montiranje datotečnog sistema. Obrisane datoteke se ne vide"
  kmd mount -t ntfs-3g -o loop,ro "$KOPIJA" "$MNT"
  kmd ls -lR "$MNT"
  kmd umount "$MNT"; pauza

  korak "5. Level 2 (Recuva): pretraga MFT-a za obrisanim zapisima. % = koliko je sadržaja još neprepisano"
  kmd ntfsundelete "$KOPIJA" --scan --percentage 1
  pauza
  korak "6. Oporavak obrisanih datoteka na DRUGI disk (odredište $ODR)"
  kmd ntfsundelete "$KOPIJA" --undelete --percentage 100 --match '*' --destination "$ODR/level2" --force
  kmd ls -l "$ODR/level2"
  uporedi diplomski.txt "$ODR/level2/diplomski.txt"
  uporedi ekskurzija.png "$ODR/level2/ekskurzija.png"
  info "Ime i putanja su vraćeni jer su zapisani u MFT zapisu. Oporavljena datoteka može biti duža (dopunjena do kraja"
  info "klastera), pa se poredi sadržaj u veličini originala."; pauza

  korak "7. Teži slučaj: disk je u međuvremenu brzo formatiran (Quick Format): novi, prazan MFT"
  kmd mkntfs -F -Q -q -L NOVI-DISK "$KOPIJA" 2>/dev/null
  kmd ntfsundelete "$KOPIJA" --scan --percentage 1
  info "Level 2 više ništa ne nalazi: zapisi o datotekama (imena, lokacije) su prepisani. Sadržaj je i dalje na disku."; pauza

  korak "8. Level 4 (GetDataBack) / Deep Scan (Stellar): photorec čita cijeli disk i traži potpise (zaglavlja) datoteka"
  echo "\$ photorec /d $ODR/level4/rec /cmd $KOPIJA partition_none,options,paranoid,fileopt,everything,disable,png,enable,txt,enable,search"
  photorec /log /logname "$LAB/photorec.log" /d "$ODR/level4/rec" /cmd "$KOPIJA" \
    partition_none,options,paranoid,fileopt,everything,disable,png,enable,txt,enable,search >/dev/null 2>&1
  kmd sh -c "ls -l $ODR/level4/rec*/ | grep -v report"
  local f nadjen
  for orig in diplomski.txt ekskurzija.png; do
    nadjen=""
    for f in "$ODR"/level4/rec*/*."${orig##*.}"; do
      [ -f "$f" ] && cmp -s -n "$(stat -c %s "$LAB/original/$orig")" "$LAB/original/$orig" "$f" && nadjen="$f"
    done
    uporedi "$orig" "${nadjen:-/nema}"; [ -n "$nadjen" ] && info "   pronađena kao $(basename "$nadjen")"
  done
  info "Sadržaj je vraćen po potpisu (PNG počinje s \\x89PNG, tekst se prepoznaje po znakovima), ali imena i mape"
  info "su izgubljeni: photorec ih imenuje po sektoru (f0012345.png). Zato je Level 4 sporiji i zadnji izbor."; pauza

  korak "9. Sažetak"
  printf '   %-30s %-28s %s\n' "Situacija" "Alat (Linux)" "Windows"
  printf '   %-30s %-28s %s\n' "obrisano, disk nije mijenjan" "ntfsundelete, testdisk" "Recuva, GetDataBack Level 2"
  printf '   %-30s %-28s %s\n' "formatirano, prepisan MFT" "photorec" "GetDataBack Level 4, Stellar Deep Scan"
  printf '   %-30s %-28s %s\n' "izgubljena particija" "testdisk" "GetDataBack, TestDisk"
  printf '   %-30s %-28s %s\n' "prepisani klasteri" "nema alata" "backup (3-2-1)"
}

dolje() {
  mountpoint -q "$MNT" && umount "$MNT"
  local s l; for s in "$SLIKA" "$KOPIJA"; do for l in $(losetup -j "$s" 2>/dev/null | cut -d: -f1); do losetup -d "$l"; done; done
  rm -rf "$LAB"; rmdir "$MNT" 2>/dev/null
  return 0
}

case "${1:-}" in pregled) pregled ;; vjezba) vjezba ;; down) treba_root down; dolje; echo "obrisan disk vježbe v4-p1" ;;
  *) echo "Upotreba: $0 pregled | vjezba | down"; exit 1 ;; esac
