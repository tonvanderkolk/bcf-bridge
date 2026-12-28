# Changelog

## 0.6.2 - 2026-12-28
- Knopteksten in het menu ingekort, zodat ze niet meer worden afgekapt (Engels en Nederlands)
- README en afbeelding van het menu bijgewerkt

## 0.6.1 - 2026-12-28
- App ondertekend met Developer ID en genotariseerd door Apple: macOS blokkeert hem niet meer bij de eerste keer openen
- Download werkt nu ook op Intel-Macs (niet getest)
- Bouwscript: `release` ondertekent, notariseert en controleert de app
- README: installatie-uitleg ingekort, afbeelding van het menu vernieuwd (getekend met voorbeeldgegevens)

## 0.6.0 - 2026-12-28
- MIDI-ingang en MIDI-uitgang van de BCF2000 zijn te kiezen in het menu. Zo werkt de bridge ook als de BCF2000 via een losse MIDI-interface is aangesloten (BCF2000 in stand S-4). Standaard blijft automatisch via USB
- De gekozen poorten horen bij de Mac: importeren of herstellen van de mapping verandert ze niet
- Aanleiding: op een MacBook Pro M5 met macOS 26.7.3 bewegen de motorfaders niet via USB. Op de Mac mini M1 met macOS 15 werken dezelfde BCF2000, kabel en hub wel. Via een Volt 2 bewegen ze op de MacBook ook (getest door Ton)
- README: uitleg over aansluiten via een MIDI-interface

## 0.5.1 - 2026-11-04 (testversie)
Onderzoek: op een MacBook Pro M5 bewegen de motorfaders niet, terwijl de bridge de berichten wel verstuurt.
- Knop "Test motorfaders" in het menu en commando `motortest`: beweegt de faders zonder Logic, eerst via de klassieke MIDI-methode (A), daarna via de nieuwe MIDI-methode met Universal MIDI Packets (B)
- De log meldt het als macOS een bericht naar de BCF2000 weigert (OSStatus)
- De log toont bij het verbinden technische gegevens van de BCF2000-uitgang (offline, MIDI-protocol, driver, apparaat)

## 0.5.0 - 2026-11-04
Eerste openbare release (GitHub, v0.5.0).
- App tweetalig: Engels standaard, Nederlands als de Mac in het Nederlands staat (of met BCF_BRIDGE_LANG=nl)
- Technische MIDI-regels in de log, de command line-hulp en de selftest zijn Engelstalig
- Modelnaam-aanpassing voor Logic is nu een instelling (standaard aan), met schakelaar in het menu en commando `hidemodel on|off`; uitzetten zet de naam terug naar "BCF2000"
- Backup van de mapping heet nu mapping.backup.json
- Engelse README, MIT-licentie, icoon voor GitHub
- HANDOVER.md en TESTEN.md verplaatst naar docs/dev
- `scripts/build-app.sh release` maakt een zip voor GitHub Releases

## 0.4.0 - 2026-11-04
- Mappingvenster in de app ("Mapping bekijken"): alle koppelingen per groep, per element opnieuw leren of wissen
- Tekstcommando `clear <element>` wist de koppeling van één element
- "Alles leren" slaat transport over, omdat de BCF2000 alleen voor mixen wordt gebruikt

## 0.3.2 - 2026-11-04
- Logic zette na elke start een nieuwe BCF2000 als control surface neer. De bridge zet nu bij het starten de modelnaam van de BCF2000 in CoreMIDI op "BCF2000 Bridge", waarna Logic hem niet meer herkent. De BCF2000 zelf blijft ongewijzigd
- Hulpscript `scripts/set-bcf-model.swift` om de modelnaam met de hand te zetten of terug te zetten

## 0.3.1 - 2026-11-04
- App-icoon (drie faders), te herbouwen met `scripts/make-icon.swift`
- TESTEN.md: automatisch toegevoegde BCF2000 in Logic niet verwijderen maar op een doodlopende poort zetten
- Menubalk-app getest: BCF2000 en Logic verbonden, starten bij inloggen aan

## 0.3.0 - 2026-11-04
- Menubalk-app "BCF Bridge" (SwiftUI): status van BCF2000 en Logic, knoprijfuncties, fader-loslaattijd, alles leren, exporteren, importeren, standaard herstellen, starten bij inloggen
- Logvenster met kopieerknop en knop naar het logbestand
- Bridge-motor verplaatst naar een gedeelde bibliotheek (BridgeEngine), gebruikt door app en command line
- Bridge weigert te starten als er al een bridge draait
- Logbestanden ouder dan 14 dagen worden opgeruimd, een logbestand groeit niet verder dan 50 MB
- Script `scripts/build-app.sh` bouwt en installeert de app

## 0.2.1 - 2026-11-04
- Standaardmapping aangevuld met de vier knoppen rechtsonder (CC 89-92: bank links/rechts, kanaal links/rechts), bevestigd met de echte BCF2000
- Commando `reset` zet de mapping terug naar de standaard, vorige versie blijft bewaard
- Tijdens het leren worden berichten van Logic niet getoond, zodat de LEARN-regels zichtbaar blijven

## 0.2.0 - 2026-11-04
- Faders 1-8 met gesimuleerde touch en feedback-onderdrukking
- Encoders 1-8 als V-Pots, absoluut of relatief, encoderstand volgt de LED-krans van Logic
- Bovenste en onderste knoprij met lampjes, functie per rij instelbaar met `row1` en `row2`
- Bank en kanaal links/rechts, transport en encoder indrukken
- Learn-modus: `learn` voor alles achter elkaar, `learn fader 3` enzovoort voor één element, met `skip` en `stop`
- Herkenning van absolute en relatieve encoders en van toggle- en momentary-knoppen
- Instellingen versie 2, oude instellingen worden automatisch overgenomen
- Commando's `mapping` en `help`
- Status toont "Mackie online = ja" ook als Logic de host connection reply overslaat

## 0.1.0 - 2026-11-04
- Project opgezet als Swift Package met PROJECT.md, ROADMAP.md en TESTEN.md
- Command line-tool `bcf-bridge`: poorten tonen, virtuele poort "BCF Bridge", MIDI-log met uitleg
- Mackie-handshake (device query, host connection, versie en serienummer)
- Fader 1: CC naar Pitch Bend met gesimuleerde touch, feedback-onderdrukking, ontdubbelen en echo-filter
- Learn-commando voor fader 1, instellingen in JSON met backup van de vorige versie
- Automatisch opnieuw verbinden met de BCF2000
- `selftest` die de vertaallogica zonder hardware controleert
