# v4-p1: softverski alati za oporavak podataka

## Postavka

USB disk od 128 MB s NTFS-om (datoteka `/var/tmp/sima-v4p1/usb-disk.img`, montirana preko `ntfs-3g` na
`/mnt/sima-usb`) i na njemu podaci korisnika:

```
Dokumenti/diplomski.txt    ~70 KB teksta
Dokumenti/ocjene.csv       mala datoteka (ostaje)
Slike/ekskurzija.png       ~57 KB "fotografije"
```

Kopija diska (`kopija-diska.img`) i odredište oporavljenih datoteka (`oporavljeno/`) su na drugom mjestu, kao
"drugi disk".

## Problem

Korisnik je obrisao datoteke bez kante za smeće, a kasnije je disk i brzo formatiran. Treba vratiti podatke i
objasniti zašto se nekad vraćaju s imenima, nekad bez njih, a nekad nikako. Na Windowsu to rade GetDataBack (nivoi
1-4), Recuva i Stellar Data Recovery (uključujući Deep Scan).

## Pristup rješavanju

1. Disk s podacima, pa brisanje dvije datoteke (`rm`, bez kante).
2. **Kopija diska** (`dd` s loop uređaja otvorenog samo za čitanje) i provjera `sha256sum`: dalje se radi samo s kopijom.
3. **Level 1** (samo montiranje): obrisane datoteke se ne vide.
4. **Level 2** (`ntfsundelete --scan`): obrisani MFT zapisi s procentom neprepisanog sadržaja, pa oporavak na drugi
   disk s imenima; sadržaj se poredi s originalom.
5. Brzi format (`mkntfs -Q`): `ntfsundelete` više ništa ne nalazi.
6. **Level 4** (`photorec`): pretraga cijelog diska po potpisima datoteka; sadržaj je vraćen, imena nisu.
7. Sažetak: situacija, Linux alat, Windows alat.

`pregled` samo čita: diskovi (`lsblk`), datotečni sistemi, instalirani alati i zlatno pravilo oporavka.

## Arhitektonske odluke

- **NTFS na disku-datoteci**: NTFS je datotečni sistem s vježbi (Windows, USB diskovi), a `ntfs-3g` i `ntfsundelete`
  rade na Linuxu. Disk je datoteka, pa nema rizika za diskove računara.
- **Dva alata, dva principa**: `ntfsundelete` čita metapodatke datotečnog sistema (brzo, s imenima), `photorec` čita
  sirove sektore i prepoznaje potpise (sporo, bez imena, radi i nakon formatiranja). To su upravo nivoi GetDataBacka.
- **Kopija prije oporavka**: forenzički postupak; svaki pokušaj oporavka na originalu može prepisati ono što se vraća.

## Dizajnerske odluke

- "Fotografija" je PNG sa šumom: ne kompresuje se, pa zauzima više klastera izvan MFT-a, kao prava fotografija
  (mala datoteka bi bila *resident* u MFT zapisu i nestala bi već pri formatiranju).
- Svaki oporavak se **provjerava** poređenjem s originalom (`cmp`), ne samo listanjem direktorija.
- Odredište je uvijek drugi direktorij/disk, kao "Select Destination" u Stellaru.
- Sažetak razdvaja situacije, jer izbor alata zavisi od toga šta je prepisano.

## Implementacijske odluke

- Loop uređaj za kopiju se otvara s `losetup -r` (samo čitanje), kao write-blocker.
- `ntfsundelete --percentage 100` vraća samo datoteke čiji su svi klasteri neprepisani; oporavljena datoteka je
  dopunjena do kraja klastera, pa `cmp -n veličina` poredi samo dužinu originala.
- `photorec` se pokreće neinteraktivno (`/cmd ... partition_none,options,paranoid,fileopt,everything,disable,png,enable,txt,enable,search`):
  cijeli disk kao jedna "particija", samo PNG i tekst.
- Pronađena datoteka iz photoreca se traži po sadržaju, jer je ime određeno sektorom (`f0135168.txt`).

## Pokretanje

```bash
make v4-p1          # diskovi, datotečni sistemi i alati ovog računara (samo čita)
make v4-p1-lab      # vježba (sudo), PAUZA=1 čeka Enter
make v4-p1-clean
```
