#!/usr/bin/env python3
"""v5/p1: izbor odgovarajućeg serverskog OS-a: matrica odlučivanja (težinski zbir) po kriterijima s vježbi.

Svaki kandidat dobije ocjenu 1-5 po kriteriju, svaki kriterij težinu 0-5 prema potrebama okruženja.
  ukupno = zbir(težina * ocjena) / zbir(težina) -> 1.00 do 5.00

  python3 izbor_os.py                                svi scenariji s vježbi
  python3 izbor_os.py --scenarij windows-ured        jedan scenarij
  python3 izbor_os.py --tezine cijena=5,infrastruktura=1,aplikacije=3   vlastite težine (ostale ostaju 3)

Ocjene su procjena za tipičnu malu/srednju firmu i služe kao primjer metode, ne kao presuda: u stvarnom izboru
svaka ocjena se obrazlaže (izvor, test, iskustvo), a težine dogovaraju s naručiocem.
"""
import argparse
import sys

KRITERIJI = {  # ključ: opis s vježbi
    "potrebe": "Potrebe radnog okruženja",
    "infrastruktura": "Postojeća infrastruktura",
    "aplikacije": "Kompatibilnost sa poslovnim aplikacijama",
    "zahtjevi": "Minimalni sistemski zahtjevi",
    "podrska": "Podrška i održavanje",
    "stabilnost": "Stabilnost i iskustva drugih korisnika",
    "cijena": "Cijena",
    "licenciranje": "Način licenciranja",
}

# ocjene 1-5 po kriteriju (redoslijed kao KRITERIJI); "potrebe" i "infrastruktura" zavise od scenarija
KANDIDATI = {
    "Windows Server 2016 Standard": dict(aplikacije=5, zahtjevi=2, podrska=4, stabilnost=4, cijena=2, licenciranje=2),
    "Windows Server 2016 Datacenter": dict(aplikacije=5, zahtjevi=2, podrska=4, stabilnost=4, cijena=1, licenciranje=3),
    "Ubuntu Server 24.04 LTS": dict(aplikacije=3, zahtjevi=5, podrska=4, stabilnost=4, cijena=5, licenciranje=5),
    "Debian 12": dict(aplikacije=3, zahtjevi=5, podrska=3, stabilnost=5, cijena=5, licenciranje=5),
    "Red Hat Enterprise Linux 9": dict(aplikacije=4, zahtjevi=4, podrska=5, stabilnost=5, cijena=2, licenciranje=3),
}

OBRAZLOZENJE = {
    "aplikacije": "Windows: AD, Exchange, MS SQL, .NET Framework, poslovni programi pisani za Windows; RHEL: certifikacije "
                  "komercijalnih proizvođača (Oracle, SAP); Ubuntu/Debian: web, kontejneri, open source servisi",
    "zahtjevi": "Windows Server (Desktop Experience) traži više RAM-a i diska; Linux server bez GUI-a radi na malim VM-ovima",
    "podrska": "Microsoft i Red Hat: komercijalna podrška; Ubuntu: 5 godina LTS (+ Ubuntu Pro); Debian: zajednica",
    "cijena": "Windows: licenca po jezgri + CAL po korisniku/uređaju; RHEL: pretplata; Ubuntu/Debian: besplatno",
    "licenciranje": "WS2016 Standard: 2 VM-a po licenci, Datacenter: neograničeno VM-ova; RHEL: pretplata po sistemu; "
                    "Ubuntu/Debian: slobodne licence (GPL i sl.)",
}

SCENARIJI = {
    "windows-ured": dict(
        opis="Ured s 40 Windows računara: centralni korisnici (domena), dijeljenje datoteka, poslovni program za Windows",
        tezine=dict(potrebe=5, infrastruktura=5, aplikacije=5, zahtjevi=2, podrska=4, stabilnost=4, cijena=3, licenciranje=2),
        okruzenje={"Windows": (5, 5), "Linux": (3, 2), "RHEL": (3, 2)}),
    "web-startup": dict(
        opis="Startup: web aplikacija i baza u oblaku, mali budžet, tim radi na Linuxu",
        tezine=dict(potrebe=5, infrastruktura=3, aplikacije=3, zahtjevi=4, podrska=3, stabilnost=4, cijena=5, licenciranje=4),
        okruzenje={"Windows": (2, 2), "Linux": (5, 5), "RHEL": (4, 4)}),
    "banka": dict(
        opis="Banka: certificiran poslovni softver, ugovorena podrška 24/7, stabilnost ispred cijene",
        tezine=dict(potrebe=5, infrastruktura=3, aplikacije=5, zahtjevi=1, podrska=5, stabilnost=5, cijena=1, licenciranje=2),
        okruzenje={"Windows": (3, 3), "Linux": (3, 3), "RHEL": (5, 4)}),
}


def porodica(ime):
    return "Windows" if ime.startswith("Windows") else "RHEL" if "Red Hat" in ime else "Linux"


def ocjene_za(scenarij, ime):
    o = dict(KANDIDATI[ime])
    o["potrebe"], o["infrastruktura"] = SCENARIJI[scenarij]["okruzenje"][porodica(ime)]
    return o


def matrica(scenarij, tezine):
    print(f"\n\033[1;36m== Scenarij '{scenarij}': {SCENARIJI[scenarij]['opis']}\033[0m")
    imena = list(KANDIDATI)
    kratko = ["WS16 Std", "WS16 DC", "Ubuntu", "Debian", "RHEL 9"]
    print(f"   {'Kriterij':42} {'tež.':>4}  " + "  ".join(f"{k:>8}" for k in kratko))
    for k, opis in KRITERIJI.items():
        red = "  ".join(f"{ocjene_za(scenarij, i)[k]:>8}" for i in imena)
        print(f"   {opis:42} {tezine[k]:>4}  {red}")
    suma_t = sum(tezine.values())
    if suma_t == 0:
        sys.exit("Sve težine su 0.")
    rez = {i: sum(tezine[k] * ocjene_za(scenarij, i)[k] for k in KRITERIJI) / suma_t for i in imena}
    print(f"   {'UKUPNO (težinski prosjek, 1-5)':42} {'':>4}  " + "  ".join(f"{rez[i]:>8.2f}" for i in imena))
    print("\n   Rang:")
    for n, (i, r) in enumerate(sorted(rez.items(), key=lambda x: -x[1]), 1):
        print(f"   {n}. {i:32} {r:.2f}  {'#' * round(r * 8)}")
    return rez


def parsiraj_tezine(tekst):
    t = {k: 3 for k in KRITERIJI}
    for dio in filter(None, tekst.split(",")):
        k, _, v = dio.partition("=")
        if k not in KRITERIJI or not v.isdigit() or not 0 <= int(v) <= 5:
            sys.exit(f"Neispravna težina '{dio}'. Kriteriji: {', '.join(KRITERIJI)}; vrijednost 0-5.")
        t[k] = int(v)
    return t


def main():
    p = argparse.ArgumentParser(description="Izbor serverskog OS-a: matrica odlučivanja")
    p.add_argument("--scenarij", choices=SCENARIJI)
    p.add_argument("--tezine", help="npr. cijena=5,aplikacije=2 (ostale 3); okruženje se uzima iz --scenarij ili windows-ured")
    a = p.parse_args()
    if a.tezine:
        matrica(a.scenarij or "windows-ured", parsiraj_tezine(a.tezine))
    else:
        for s in ([a.scenarij] if a.scenarij else SCENARIJI):
            matrica(s, SCENARIJI[s]["tezine"])
    print("\n\033[1mObrazloženje ocjena (kriteriji koji ne zavise od scenarija):\033[0m")
    for k, t in OBRAZLOZENJE.items():
        print(f"   {KRITERIJI[k]}: {t}")
    print("\n   Isti OS nije najbolji za sve: rezultat mijenjaju težine, tj. potrebe i postojeća infrastruktura naručioca.")


if __name__ == "__main__":
    main()
