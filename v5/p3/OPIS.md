# v5-p3: upravljanje serverom (GUI Windows Servera i Linux ekvivalenti)

## Postavka

Skripta `upravljanje.sh`, samo čita stanje računara na kojem se pokreće.

## Problem

Windows Server 2016 se upravlja iz Start menija: Server Manager, PowerShell, Task Manager, Event Viewer, Control
Panel, Administrative Tools, Remote Desktop. Linux server obično nema GUI. Treba pokazati gdje se na Linuxu nalazi
ista informacija i kojom naredbom se radi isti posao.

## Pristup rješavanju

`pregled` je "kontrolna tabla Server Managera" u naredbama: ime i OS (`hostnamectl`), vrijeme rada, servisi koji rade
i servisi u grešci (`systemctl`), portovi na kojima server prima veze (`ss -tlnu`), greške iz dnevnika
(`journalctl -p err -b`), memorija i disk, prijavljeni korisnici.

`alati` ispisuje tabelu Windows Server alat -> Linux naredba -> primjer u repozitoriju.

## Arhitektonske odluke

- **Samo čitanje**: upravljanje se uči gledanjem stanja; promjene (role, servisi, korisnici) su u drugim primjerima,
  na koje tabela upućuje.
- **Naredbe umjesto GUI-a**: iste naredbe rade lokalno i preko SSH-a, pa je to i udaljeno upravljanje.

## Dizajnerske odluke

- Redoslijed prati Server Manager: Local Server, Roles, greške (crveni dio), pa performanse i korisnici.
- Tabela upućuje na primjere iz ranijih vježbi (servisi v3-p5, diskovi v2-p4/p5, firewall v4-p3), pa student vidi
  da je "GUI servera" skup alata koje je već koristio.

## Implementacijske odluke

- `systemctl` i `journalctl` se pozivaju samo ako je PID 1 systemd (WSL bez systemd-a dobija poruku umjesto greške).
- Ispis servisa je `--no-pager --no-legend`, da se ne zaustavlja na nastavi.

## Pokretanje

```bash
make v5-p3          # stanje servera + tabela alata (samo čita)
```
