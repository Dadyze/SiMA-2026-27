# v5-p1: izbor odgovarajućeg serverskog OS-a

## Postavka

Program `izbor_os.py` s pet kandidata (Windows Server 2016 Standard i Datacenter, Ubuntu Server 24.04 LTS, Debian 12,
Red Hat Enterprise Linux 9), osam kriterija s vježbi i tri scenarija (ured s Windows računarima, web startup, banka).

## Problem

Izbor serverskog OS-a se često radi "po navici". Treba pokazati metodu kojom se izbor obrazlaže po kriterijima s
vježbi: potrebe radnog okruženja, postojeća infrastruktura, kompatibilnost s poslovnim aplikacijama, minimalni
sistemski zahtjevi, podrška i održavanje, stabilnost i iskustva drugih, cijena i način licenciranja.

## Pristup rješavanju

Matrica odlučivanja (težinski zbir): svaki kandidat ima ocjenu 1-5 po kriteriju, svaki kriterij težinu 0-5 za dati
scenarij. Rezultat je težinski prosjek `zbir(težina x ocjena) / zbir(težina)` i rang lista. Program ispisuje matricu
za sva tri scenarija, pa obrazloženje ocjena. Težine se mogu zadati i ručno: `make v5-p1 TEZINE="cijena=5,aplikacije=1"`.

## Arhitektonske odluke

- **Ocjene i težine su odvojene**: ocjena opisuje OS (npr. cijena licence), težina opisuje naručioca (koliko mu je
  cijena bitna). Isti OS zato nije najbolji za sve, a to se vidi poređenjem scenarija.
- **Potrebe i infrastruktura zavise od scenarija**, ostali kriteriji od OS-a: firma s 40 Windows računara i
  domenom ima drugačiju "postojeću infrastrukturu" od startupa na Linuxu.

## Dizajnerske odluke

- Kriteriji su doslovno s prezentacije, istim redom, pa se tabela direktno veže za slajd.
- Ocjene su eksplicitno označene kao procjena za primjer, uz obrazloženje: metoda je predmet vježbe, a ne presuda.
- Standard i Datacenter su odvojeni kandidati jer se razlikuju upravo po cijeni i licenciranju (broj VM-ova).

## Implementacijske odluke

- Podaci su Python rječnici na vrhu datoteke (`KRITERIJI`, `KANDIDATI`, `SCENARIJI`), pa se kandidat ili scenarij
  dodaje bez mijenjanja logike.
- `--tezine` provjerava ime kriterija i opseg 0-5; neispisane težine su 3 (neutralno).
- Bez vanjskih biblioteka (samo standardna biblioteka).

## Pokretanje

```bash
make v5-p1                                   # sva tri scenarija
make v5-p1 TEZINE="cijena=5,aplikacije=1"    # vlastite težine
python3 v5/p1/izbor_os.py --scenarij banka
```
