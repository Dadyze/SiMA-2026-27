# v5-p2: instalacija serverskog OS-a (zahtjevi i automatska instalacija)

## Postavka

Skripta `instalacija.sh` i datoteka `autoinstall.yaml` (Ubuntu Server 24.04, instalacija bez pitanja). Ništa se ne
instalira; stvarna probna instalacija se radi u virtuelnoj mašini (`v2-p6`).

## Problem

Prije instalacije servera treba provjeriti da hardver zadovoljava minimalne zahtjeve i izabrati način instalacije
(Windows Server 2016: Server Core ili Desktop Experience, Standard ili Datacenter). Instalacija na više servera treba
biti ponovljiva, a ne niz klikova u čarobnjaku.

## Pristup rješavanju

`pregled`: hardver računara (arhitektura, procesor, RAM, slobodan disk, virtualizacija) u odnosu na minimalne zahtjeve
Windows Servera 2016 (1.4 GHz 64-bit, 512 MB za Server Core / 2 GB za Desktop Experience, 32 GB) i Ubuntu Servera
24.04 (1.5 GB RAM i 5 GB diska za ISO instalaciju, preporuka 3 GB i 25 GB), te tabela načina instalacije.

`provjera`: `autoinstall.yaml` se čita kao YAML i provjeravaju obavezni ključevi (verzija, identitet, lozinka kao hash,
SSH, raspored diska, statička mreža); ako postoji `cloud-init`, provjerava se i shema.

## Arhitektonske odluke

- **Automatska instalacija kao datoteka** (autoinstall; Windows: `autounattend.xml`): server se instalira isto svaki
  put, a datoteka se može pregledati i verzionirati.
- **Server bez GUI-a** (`ubuntu-server-minimal`, kao Server Core): manje paketa, ažuriranja i površine za napad;
  upravlja se udaljeno (`v4-p2`, `v5-p3`).
- **Provjera bez instalacije**: vježba ne traži ISO, VM ni root.

## Dizajnerske odluke

- `autoinstall.yaml` povezuje prethodne vježbe: statička adresa (v1-p1), SSH bez lozinke (v4-p2), automatska
  ažuriranja (v3-p1), `chrony` za tačno vrijeme koje treba Kerberosu (v5-p4).
- Zahtjevi se ispisuju kao "ima / treba", isto za oba OS-a, pa se odmah vidi razlika u zahtjevima.

## Implementacijske odluke

- Frekvencija procesora se čita iz `/proc/cpuinfo` (trenutna, može biti niža zbog štednje energije), RAM iz
  `/proc/meminfo`, disk iz `df --output=avail /`.
- Lozinka u datoteci je SHA-512 hash (`openssl passwd -6`); provjera odbija običan tekst.
- Provjera YAML-a je kratak Python program u skripti (`python3-yaml`), s izlaznim kodom 1 ako neki uslov ne prođe.

## Pokretanje

```bash
make v5-p2          # zahtjevi + provjera autoinstall.yaml (samo čita)
```
