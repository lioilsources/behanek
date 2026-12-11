# Běhánek

Minimalistická běžecká appka (Flutter, iOS + Android). Plán: `Prompts/00-BEHANEK_PLAN.md`.

```
flutter pub get
dart run build_runner build          # po změně lib/core/db.dart
flutter test
flutter run --dart-define=MAPY_API_KEY=...   # bez klíče: OpenTopoMap + Esri (jen vývoj)
```

Anonymní statistiky používání (`ol1n_telemetry`): slovník v `docs/telemetry.md`, kód v
`lib/telemetry/`. Bez `TELEMETRY_KEY` a `TELEMETRY_HOST` (`--dart-define`) je build tichý a vypínač
v nastavení se nezobrazuje; `--dart-define=TELEMETRY_DEBUG=true` vypisuje události do konzole.
Poloha, trasy ani vzdálenosti se neposílají.

## Struktura

```
lib/core/    db.dart (drift: runs, track_points, splits, settings), settings, units, track
lib/gps/     geo (haversine, filtr, statistiky, splity), run_tracker (živý výpočet, auto-pauza),
             location_source (geolocator 1 Hz, foreground service / background mode), run_controller
lib/pacer/   form_model (medián formy, ghost), cue (hlášení ve 45 jazycích, tóny)
lib/audio/   audio_cues (TTS + ducking, tóny, metronom)
lib/map/     tiles (Mapy.com / fallback), route_thumb
lib/export/  gpx, importer (GPX/ZIP/.gz), share (GPX, ZIP záloha, PNG), report, purchases (IAP)
lib/ui/      history, run, detail, trim, settings, import
```

Texty obchodů jsou v `store/<jazyk>.json` (45 jazyků, nahrávají se ručně). Limity a kódy jazyků pro
App Store Connect / Play Console: `python3 tools/store_check.py`; iOS prompt polohy z nich: `python3 tools/ios_l10n.py`.

## Rozhodnutí (otevřené otázky z plánu)

- **GPS na pozadí (ot. 6):** `geolocator` s vestavěnou foreground service (Android, typ `location`)
  a `allowBackgroundLocationUpdates` + `UIBackgroundModes: location, audio` (iOS). Žádná placená
  licence. Oprávnění jen „při používání“ — „vždy“ se nežádá.
- **Mapy (ot. 7):** Mapy.com REST API (`aerial` + `outdoor`) — obojí z jednoho zdroje, free tarif,
  klíč přes `--dart-define=MAPY_API_KEY`. Bez klíče fallback OpenTopoMap/Esri, který **není** pro
  store (licenční podmínky). Mapy.com vyžaduje atribuci a logo — logo ještě doplnit.
- **Bundle id:** `com.ol1n.behanek` (Android i iOS), zobrazovaný název „Běhánek“. iOS min. 15.0.
- **IAP:** produkt `gpx_import` (non-consumable) — založit v App Store Connect i Play Console.
  Bez nákupu import ukáže náhled 1 souboru; export je vždy zdarma.
- **Odolnost:** body se zapisují do DB průběžně (každých ~10 s); běh přerušený pádem se při dalším
  startu uloží z bodů (`recoverUnfinished`).
- **Splity:** v DB vždy po km (podklad pro pacer); v detailu se pro míle přepočítají z bodů.
- **Pauza = přerušení úseku:** mezera > 20 s mezi body se nepočítá do vzdálenosti ani času
  (platí pro živý záznam, ořez i import).
- **Živý stav mimo appku:** `lib/gps/live_status.dart` → kanál `behanek/live`.
  iOS: Live Activity + Dynamic Island (widget extension `ios/BehanekLive`, iOS 16.2+; na starších nic).
  Android: foreground notifikace geolocatoru se přepisuje živými daty (stejné id 75415), na
  Androidu 16+ jako Live Update (čip ve stavovém řádku). Čas tiká systém sám, data jdou ~1× za 5 s
  a hned při pauze. Pro release iOS je potřeba druhý profil (`IOS_PROVISION_PROFILE_LIVE_BASE64`).

## Stav fází

- **Fáze 1–4: kód hotový**, unit testy (`test/`) na výpočty, pacer, cue, GPX a DB.
  Ověřený build iOS simulátor + Android debug APK.
- **Fáze 0 (spike na zařízení) — neproběhla**, je potřeba fyzický telefon:
  GPS 1 h na pozadí se zhasnutým displejem, cue s duckingem při Spotify, baterie.
- **Nedokončeno / vědomě odloženo:**
  - Ovládání tlačítky sluchátek (media buttons). Na iOS remote commands dostává appka, která je
    „now playing“ — při běžící Spotify je to Spotify, ne Běhánek. Rozhodnout po spiku
    (`audio_service` by navíc přidal vlastní media notifikaci, což jde proti plánu).
  - Metronom + ducking: na iOS je jedna audio session; během metronomu může být hudba
    ztlumená trvale. Ověřit ve spiku.
  - Haptika (na pozadí s telefonem v kapse nemá smysl) — místo ní tóny.
  - Měsíční report jen PNG (bez PDF).
  - Fáze 5: ikona, store assets, logo Mapy.com, test na slunci/v rukavicích.
