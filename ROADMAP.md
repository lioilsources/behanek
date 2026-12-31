# ROADMAP — behanek

Běhánek: minimalistická běžecká appka (GPS záznam, pacer s hlasovými cue, mapy, GPX), Flutter.

Rozdíl mezi plánem a skutečným stavem k **31. 12. 2026**, ověřeno proti hlavní větvi repa. Co z repa ověřit nejde, je označené „neověřeno“.

## Stav

- Stav: aktivní (v1.2.0 s Ol1n Pass)
- Poslední commit 2026-12-23
- Sdílené balíčky: Ol1n Pass, telemetrie, žádost o hodnocení

## Zbývá

- [ ] Fáze 0 spike na zařízení nikdy neproběhla: GPS 1 h na pozadí, cue + ducking při Spotify, baterie (`README.md`)
- [ ] Live Activity (iOS) a Live Update (Android): kód je v `main`, ověřit iOS build, druhý provisioning profil a test na telefonu (`Prompts/01-HANDOFF_LIVE_ACTIVITY.md`, neověřeno)
- [ ] Ovládání tlačítky sluchátek odloženo; metronom + ducking na iOS ověřit (`README.md`)
- [ ] Fáze 5: logo Mapy.com (povinná atribuce), store assets, test na slunci/v rukavicích (`README.md`)
- [ ] Měsíční report jen jako PNG, bez PDF (`README.md`)
- [ ] Založit IAP `gpx_import` v obou obchodech, pokud ještě není (`README.md`; neověřeno)

## Údržba

Po milníku odškrtni hotové, doplň nové a oprav datum. Podrobnosti patří do plánů, tady je jen výtah.
