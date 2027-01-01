<!--
SPDX-FileCopyrightText: 2026 Dominik Kluge
SPDX-License-Identifier: GPL-3.0-or-later
-->

# Changelog

Alle nennenswerten Änderungen an der Unterrichtsplanung — macOS-App und
Web App — stehen in dieser Datei. Das Format folgt
[Keep a Changelog](https://keepachangelog.com/de/1.1.0/); die Versionsnummer
ist Apples Zählung „Version (Build)“, der Build ist zugleich die Nummer des
Fassungsordners (`macOS-App/v35`, `Web-App/v35`).

Die Fassungen vor 1.2.3 (33) wurden nicht veröffentlicht, sondern
ausschließlich intern entwickelt; sie sind in diesem öffentlichen Changelog
deshalb nicht dokumentiert. Es beginnt mit der ersten Fassung, die unter der
GNU GPL (macOS-App) und der GNU AGPL (Web App) freigegeben ist.

## [3.1.2 (117)] - 2027-01-01

Mit dieser Fassung lässt sich der Sitzplan-Editor mit VoiceOver besser bedienen. An der Bedienung der Web App ändert
sich nichts. Die Daten bleiben in Fassung 2.

### Changed

- **VoiceOver im Sitzplan:** Die App meldet VoiceOver nach `⇥` den ausgewählten Tisch, nach den Pfeiltasten seine neue
  Lage und nach `⌫`, `⌘Z` und `⇧⌘Z` den Schritt. Bis 3.1.1 meldete sie nichts davon.
- **Lage eines Tischs:** VoiceOver nennt Reihe und Platz, zum Beispiel „Reihe 1, Platz 3“. Bis 3.1.1 hieß es „Lage
  168, 336“.
- **Bedienung der Fläche:** Das `ⓘ` im Sitzplan-Editor nennt jetzt auch `⇥` und `⌃⇥`.

### Fixed

- **Platz auf dem Bildschirm:** Die App nennt VoiceOver den Platz eines Tischs auch dann richtig, wenn das Fenster
  inzwischen verschoben wurde.

## [3.1.1 (116)] - 2027-01-01

Diese Fassung behebt zwei kleine Fehler und ändert den Prüfstand. An der Bedienung der Web App ändert sich nichts. Die
Daten bleiben in Fassung 2.

### Fixed

- **Hinweis auf ein Update:** Trifft er ein, während das Blatt eines Vorhabens offen ist, erscheint er nach dem
  Schließen. Bis 3.1.0 kam er erst nach einem anderen Blatt oder mit einer späteren Prüfung.
- **„Löschen“ im Sitzplan:** „Löschen“ im Menü „Bearbeiten“ entfernt die ausgewählten Tische. Bis 3.1.0 blieb der
  Menüpunkt dort ohne Wirkung.
- **Prüfstand:** Die Probe schließt das Blatt „Lernende“ beim Aufräumen mit ⌘Z und ⎋, statt in der Rückfrage auf
  „Verwerfen“ zu klicken. Dieser Klick brachte sie gelegentlich zum Absturz.

## [3.1.0 (115)] - 2026-12-30

Das Raster und der Sitzplan lassen sich ohne Maus bedienen, und VoiceOver erreicht Handlungen, die bisher nur der Mauszeiger
zeigte. Dazu behebt diese Fassung Fehler bei der Tastatur im Raster, beim Angebot der Tour und beim Stand einer Maßnahme.
Die Daten bleiben in Fassung 2.

### Added

- **Raster mit der Tastatur:** Die Pfeiltasten wechseln die Zelle, ⏎ legt dort ein Vorhaben an, ⇥ führt zum nächsten
  Vorhaben. ⌃⏎ öffnet auch das Menü einer Zelle.
- **Kachelmenü:** Ein Vorhaben lässt sich per Rechtsklick als durchgeführt kennzeichnen.
- **VoiceOver:** Haken und Dateien einer Kachel, der Stift am Klassenkopf, das Schirmsymbol einer Woche und die Tische im
  Sitzplan sind erreichbar.
- **Sitzplan:** ⌃⏎ öffnet das Menü des angewählten Tisches, auch für „Bindung lösen“.

### Changed

- **Materialien von 3ducation.org:** Die Suche beginnt wie auf der Website ab dem zweiten Zeichen und beachtet nur
  Titel, Beschreibung, Fach und Schlagworte, nicht mehr die Lizenz.
- **Titel im Raster:** Ein Klick auf eine leere Zelle übernimmt den getippten Titel, wie schon bisher ein Klick auf ein
  anderes Vorhaben.

### Fixed

- **⏎ nach einem Klick auf eine leere Zelle:** ⏎ legt dort ein Vorhaben an. Bis 3.0.5 öffnete es das zuvor gewählte.
- **Tastatur nach ⌘+ und ⌘−:** Pfeiltasten und ⏎ wirken danach weiter. Bis 3.0.5 brauchte es erst einen Klick.
- **⏎ nach dem Umordnen:** ⏎ und ⌥⏎ gelten dem hervorgehobenen Vorhaben, auch nach ⌥⌘↑ und ⌥⌘↓. Bis 3.0.5 öffnete ⏎
  danach ein anderes Vorhaben der Zelle.
- **Tastatur nach dem Entfernen eines Vorhabens:** Pfeiltasten und ⏎ gelten danach der Zelle, in der es lag. Bis 3.0.5
  blieb ⏎ ohne Wirkung oder öffnete ein anderes Vorhaben.
- **Tour:** Endet die App, bevor das Angebot der Tour zu sehen war, kommt es beim nächsten Start. Bis 3.0.5 galt es als
  gezeigt.
- **Stand einer Maßnahme:** Das Menü geht auch mit der Leertaste an der richtigen Stelle auf.

## [3.0.5 (114)] - 2026-12-29

Das Blatt „Materialien von 3ducation.org“ zeigt die Tags der Website. Dazu behebt diese Fassung vier Fehler: am Zähler
dieses Blatts, beim Beenden, beim Öffnen einer Datei und beim Einfügen von Vorhaben. Die Daten bleiben in Fassung 2.

### Added

- **Materialien von 3ducation.org:** Unter dem Suchfeld stehen die Tags der Website, mit Zeichen und Zahl der Inhalte. Das
  Blatt beginnt wie die Website mit „Im Fokus“, „Alle“ zeigt sämtliche Materialien. Die Suche geht weiter über alle
  Bereiche.

### Fixed

- **Zähler der Materialien:** Ein hinterlegtes Material, das die Website in zwei Bereichen führt, zählt einmal. Bis 3.0.4
  stand unter der Liste dann „2 Materialien hinterlegt.“
- **Beenden:** Wird das Beenden bei offenem Blatt „Verschlüsselung“ abgebrochen, geht die Sicherungskopie später nicht
  mehr von selbst an.
- **Datei öffnen:** Gibt es noch keine Planung und steht ein Blatt wie die „Kurzanleitung“ offen, lehnt die App die Datei
  ab und sagt es danach. Bis 3.0.4 lud sie die Datei hinter dem Blatt, und eine Warnung zu fehlenden Vorhaben konnte
  ungelesen verschwinden.
- **Einfügen:** Die App fügt nichts ein, wenn die Planung danach mehr als 20 000 Vorhaben hätte, und meldet es. Bis 3.0.4
  fügte sie ein. Beim nächsten Start fehlten die überzähligen Vorhaben, mit einer Meldung.

## [3.0.4 (113)] - 2026-12-28

Diese Fassung behebt zwei seltene Fehler, einen nach der Übernahme von Vorhaben in eine neue Planung und einen beim
Beenden. Die Daten bleiben in Fassung 2.

### Fixed

- **Neue Planung:** Jedes übernommene Vorhaben hat eine eigene Kennung. Bis 3.0.3 konnten in seltenen Fällen zwei
  Vorhaben dieselbe bekommen. Wurde eines davon verschoben oder gelöscht, verschwand das andere. Dasselbe gilt für das
  Kopieren mehrerer Vorhaben.
- **Beenden:** Die App endet nicht mehr, solange sie eine neue Passphrase verarbeitet. Das gilt beim Einrichten der
  Verschlüsselung, beim Ändern der Passphrase und beim Erneuern des Schlüssels. Bis 3.0.3 konnte sie nach ⌘Q enden,
  bevor eine geänderte Passphrase galt. Dann galt die bisherige weiter, ohne Meldung.

## [3.0.3 (112)] - 2026-12-28

Diese Fassung behebt je einen seltenen Fehler beim Wechsel der Verschlüsselung und beim Beenden sowie zwei Fehler im
Sitzplan. Die Daten bleiben in Fassung 2.

### Fixed

- **Verschlüsselung:** Versagt der Datenträger, während die App die Verschlüsselung einschaltet, ändert oder aufhebt,
  passt ihre Meldung zu dem, was der nächste Start tut. Bis 3.0.2 konnte er einen Wechsel vollenden, den die App als
  zurückgenommen gemeldet hatte.
- **Sitzplan:** Ein auf 100 Zeichen gekürzter Name verhindert das Sichern der Sitzpläne nicht mehr. „+ Tisch“ übernimmt
  einen gerade getippten Namen auch ohne Maus zuerst, etwa mit VoiceOver.
- **Beenden:** Die App öffnet auch dann weiter Dateien und legt neue Planungen an, wenn das Beenden bei offenem Blatt
  „Datei entsperren“ abgebrochen wurde. Bis 3.0.2 ging das erst nach einem Neustart.

### Security

- **Prüfstände:** Sie nehmen keine Dateien aus der echten Ablage mehr an.

## [3.0.2 (111)] - 2026-12-27

Diese Fassung behebt Fehler beim Widerrufen, im Sitzplan und in der Menüleiste. Die Daten bleiben in Fassung 2.

### Changed

- **Einstellungen:** Die Rückfrage beim Kürzen der Planung nennt auch die Termine, die mit den Vorhaben aus der
  Lernendenverwaltung gelöscht werden.

### Fixed

- **Personen eines Termins:** ⌘Z bringt eine herausgenommene Person mit ihrem Stand zurück. Bis 3.0.1 nahm es stattdessen
  einen anderen Schritt zurück.
- **Haken „stattgefunden“:** ⌘Z nach dem Abhaken bringt jeder Person des Termins ihren Stand und Tag zurück. Bis 3.0.1
  setzte es alle Personen auf „offen“.
- **Sitzplan:** „Lehrertisch entfernen“ entfernt nur den Lehrertisch, auch wenn weitere Tische ausgewählt sind.
  „+ Lehrertisch“ übernimmt zuerst einen gerade getippten Namen. Im Druck passt sich der Plan an, wenn sich das Papier
  nach dem Öffnen des Druckdialogs ändert.
- **Namenslisten und Texte:** ⌘Z nimmt Getipptes auch dann zurück, wenn die App das Feld vorher geleert oder ergänzt hat.
- **Gesperrte Ablage:** „Ablage → Unterbrochenen Übergang beiseitelegen …“ erscheint im Menü, sobald die App die Ablage
  wegen eines unterbrochenen Übergangs sperrt.
- **Web App:** Meldungen erscheinen immer im obersten Blatt. Der Druck enthält auch das zuletzt Getippte.

## [3.0.1 (110)] - 2026-12-25

Diese Fassung behebt Fehler im Stundenplan. Die Daten bleiben in Fassung 2.

### Changed

- **Wahl „Plan“:** Ein Plan, der nach einer Änderung des Zeitraums an keinem Tag mehr gilt, trägt den Zusatz
  „(gilt an keinem Tag)“.

### Fixed

- **Zeitraster:** Der Knopf „Stunde hinzufügen“ bleibt beim Eintragen der Stunden unter dem Mauszeiger, die neue Zeile
  erscheint darüber. Bis 3.0.0 war nach jeder Stunde neu zu rollen.
- **Widerrufen im Stundenplan:** ⌘Z und ⇧⌘Z gelten dem Stundenplan auch dann, wenn in einem anderen Feld noch eine
  unlesbare Uhrzeit steht.
- **Einträge im Stundenplan:** Eine getippte Uhrzeit wird übernommen, bevor ein Eintrag über das Kontextmenü angelegt,
  bearbeitet oder entfernt wird.
- **Web App:** Eine Datei mit übermäßig langen Raumangaben hält „Heute“ nicht mehr an. Stunden mit gleichem Beginn
  stehen unter „Klassen/Kurse“ in der richtigen Folge.

## [3.0.0 (109)] - 2026-12-24

Diese Fassung bringt den Stundenplan. „Heute“ zeigt den Tag in der Folge der Uhrzeit. Die Daten bleiben in Fassung 2.

### Added

- **Stundenplan:** „Klassen/Kurse und Fächer“ (⌘K) hat den neuen Eintrag „Stundenplan“. Er nimmt regelmäßig
  wiederkehrende Vorhaben auf, etwa Unterricht, in einem eigenen Zeitraster oder mit freier Uhrzeit, auf Wunsch mit Raum.
  Ein Doppelklick bearbeitet einen Eintrag, Ziehen verschiebt ihn, ein Rechtsklick zeigt weitere Optionen.
  Wochentag und Stunde lassen sich auch unter „Bearbeiten …“ ändern, ohne Maus.
  Eine neue Planung übernimmt das Zeitraster und die Regel für A- und B-Wochen.
- **A- und B-Wochen:** Sie wechseln fortlaufend, nach Kalenderwoche oder nach Schulwoche. Jeder Eintrag gilt in jeder Woche,
  nur in A-Wochen oder nur in B-Wochen.
- **Mehrere Pläne:** Ein neuer Plan gilt ab dem gewählten Tag, etwa zum Halbjahr. Bis dahin gilt der bisherige.
- **Stundenplan in der Web App:** Das Blatt „Klassen/Kurse“ nennt je Klasse und Kurs die Stunden des Plans, der
  heute gilt.

### Changed

- **„Heute“:** Das Blatt „Heute anstehende Vorhaben“ (⌘D) heißt „Heute“. Es zeigt die Stunden des Tages in der Folge der
  Uhrzeit, die Vorhaben unter der ersten Stunde ihrer Klasse und darunter die weiteren Vorhaben. Ohne Stunden mit
  Uhrzeit zeigt es die beiden Gruppen wie bisher. Die Web App zeigt dasselbe. Einen Termin nennt sie in „Heute“
  jetzt mit seiner Uhrzeit, auch ohne Stundenplan.
- **Unterrichtstage:** Sie folgen aus dem Stundenplan. Die Spalte mit den Kästchen „Mo.“ bis „Fr.“ unter „Klassen/Kurse“
  entfällt. Tage aus bisherigen Planungen stehen im Stundenplan als Einträge ohne Uhrzeit.
- **App-Symbol:** App und Web App tragen ein neues Symbol.
- **Ältere Versionen:** Eine Version vor 3.0.0 liest die Planungsdatei weiterhin. Sichert sie die Datei, geht der
  Stundenplan verloren, die Unterrichtstage bleiben.

## [2.9.12 (108)] - 2026-12-21

Diese Fassung behebt einen Fehler bei Titeln, die im Raster getippt und noch nicht bestätigt sind. Die Daten bleiben in
Fassung 2.

### Fixed

- **Titel im Raster beim Beenden:** Ein Titel, der an einer Kachel im Raster getippt und noch nicht mit ⏎ bestätigt ist,
  wird beim Beenden mit ⌘Q übernommen. Bisher ging er verloren. ⎋ verwirft ihn weiterhin.
- **Titel im Raster beim Drucken und Sichern:** Ein solcher Titel erscheint auch im Ausdruck, im PDF und in der
  JSON-Datei, wenn ⌘P, ⇧⌘P, ⌘S oder ⌥⌘S gedrückt wird, während er noch im Feld steht. Bisher konnte dort der alte Titel
  stehen.
- **Titel im Raster beim Schieben in der Zelle:** Wird ein Vorhaben mit ⌥⌘↑ oder ⌥⌘↓ in seiner Zelle verschoben, während
  sein Titel noch im Feld steht, wird der Titel zuerst übernommen. Bisher ging er dabei verloren.
- **Titel im Raster beim Rechtsklick:** Wird das Kontextmenü einer Kachel oder einer Zelle geöffnet, während ein Titel
  noch im Feld steht, wird der Titel zuerst übernommen. Bisher konnten „Öffnen“ und danach „Übernehmen“ den getippten
  Titel mit dem alten überschreiben.
- **Titel im Raster beim Schließen des Fensters:** Endet die App mit ⌘W am letzten Fenster, wird ein solcher Titel
  ebenfalls übernommen. Bisher ging er verloren.
- **Titel im Raster beim Öffnen eines Blatts:** Öffnet sich ein Blatt über dem Raster (etwa „Klassen/Kurse und Fächer“
  mit ⌘K, oder „Neues Vorhaben …“ mit ⌘T), während ein Titel noch im Feld steht, wird der Titel zuerst übernommen.
  Bisher blieb das Feld unter dem Blatt stehen, und der Titel konnte verloren gehen, wenn im Blatt eine Klasse verschoben
  wurde. ⎋ im Feld verwirft den getippten Titel weiterhin.
- **Namensvorschlag beim Sichern als PDF:** Der Dialog schlägt den Dateinamen aus dem aktuellen Titel der Planung vor,
  auch wenn der Titel unmittelbar zuvor geändert wurde.

## [2.9.11 (107)] - 2026-12-19

Diese Fassung behebt kleinere Fehler bei Klicks in die Seitenleiste, bei Eingaben, die noch im Feld stehen, und in der
Web App, zum Teil aus einer externen Review. Die Daten bleiben in Fassung 2.

### Fixed

- **Erster Klick in die Seitenleiste:** Im Vorhaben-Blatt wechselt schon der erste Klick in die Seitenleiste die Seite,
  auch wenn gerade ein Datum getippt wurde. Bisher wechselte erst der zweite.
- **Sitzplan drucken mit einem Namen im Feld:** Ein Tischname, der bei ⌘P oder ⇧⌘P noch im Feld steht, erscheint im
  Ausdruck und im PDF. Bisher stand dort der alte Name.
- **Eingaben im Feld bei weiteren Handlungen:** Eine Eingabe im Blatt „Lernende“ wird übernommen, auch wenn die
  Sprachsteuerung oder eine andere Bedienungshilfe den Reiter oder die Ansicht wechselt oder „Für diese Person
  entfernen“ drückt. Bisher fehlte sie dann. Im Sitzplan-Editor fragt „Abbrechen“ auf diesem Weg nach, wenn ein
  Tischname getippt ist, und „Namen neu eingeben …“ übernimmt ihn in die Liste.
- **Knöpfe bei Maßnahmen:** Die Knöpfe „Auch für …“, „Für diese Person entfernen“ und „Löschen …“ einer Maßnahme stehen
  in einer eigenen Zeile, wie bei den Vereinbarungen. Bisher waren ihre Beschriftungen abgeschnitten, wenn die Maßnahme
  für mehrere Personen galt.
- **Web App, Statusdatei:** Die Web App meldet eine Statusdatei, die nicht mehr gilt, auch dann, wenn sie in derselben
  Sitzung schon eine andere Datei gemeldet hat. Ein überholtes Verbinden bittet nicht mehr darum, erneut zu sichern.

## [2.9.10 (106)] - 2026-12-18

Eingaben, die noch im Feld stehen, gelten in dieser Fassung auch dann, wenn „Übernehmen“ über eine Bedienungshilfe
gedrückt wird. Dazu behebt die Fassung Fehler bei der Wahl in Tabellen, beim Schließen mit ⎋, bei Meldungen und
Weblinks sowie in der Web App, zum Teil nach Hinweisen einer externen Review. Die Daten bleiben in Fassung 2.

### Fixed

- **Eingaben im Feld beim Übernehmen:** Ein getipptes Datum, ein Titel, eine Notiz oder ein Name gilt auch dann, wenn
  „Übernehmen“, „Anlegen“ oder „Fertig“ über die Sprachsteuerung oder eine andere Bedienungshilfe gedrückt wird. Bisher
  fehlte die Eingabe danach.
- **⎋ in drei Blättern:** In „Ferien und unterrichtsfreie Zeiten“, „Prüfungen“ und „Klassen/Kurse und Fächer“ wirkt ⎋
  jetzt wie „Fertig“, und was noch im Feld steht, gilt sofort. Bisher galt es erst später und ohne Meldung.
- **Eingaben beim Beenden:** Eine Eingabe, die beim Beenden in „Ferien und unterrichtsfreie Zeiten“, „Prüfungen“ oder
  „Klassen/Kurse und Fächer“ noch im Feld steht, wird jetzt gesichert. Bisher ging sie verloren.
- **Erster Klick in den Tabellen von „Lernende“:** Eine Lerngruppe oder Zeile ist schon mit dem ersten Klick gewählt,
  auch gleich nach dem Öffnen, nach dem Wechsel des Reiters und nach dem Ändern eines Namens. Bisher war dort oft ein
  zweiter Klick nötig.
- **Unlesbare Sitzpläne:** Lässt sich die Datei der Sitzpläne nicht lesen, meldet die App nach dem Einschalten der
  Verschlüsselung nicht mehr, dass sie noch im Klartext liegen.
- **Meldungen zu beschädigten Dateien:** Die App zeigt Text aus einer beschädigten Datei ohne unsichtbare Steuerzeichen,
  jetzt auch im Hinweis, warum eine Datei gesperrt ist.
- **Weblinks:** Die App weist eine IPv6-Adresse mit Zonenangabe oder mit ungültigem IPv4-Teil ab, wie die Web App.
- **Neue Statusdatei in der Web App:** Die Verbindung zu einer neu angelegten Statusdatei bleibt bestehen, auch wenn
  danach dieselbe Planung noch einmal geöffnet wird. Bisher löste sie sich dann ohne Meldung, wenn die Web App beim
  Anlegen noch die bisherige Datei einlas.

## [2.9.9 (105)] - 2026-12-14

Diese Fassung fragt beim Beenden nach, wenn ein Vorhaben oder ein Sitzplan noch ungesicherte Änderungen trägt. Dazu
behebt sie Fehler bei Tastenkürzeln, Weblinks und Meldungen, zum Teil aus einer externen Review. Die Daten bleiben in
Fassung 2.

### Fixed

- **Beenden mit ungesicherten Änderungen:** ⌘Q fragt nach, wenn im Vorhaben-Blatt oder im Sitzplan-Editor noch nicht
  übernommene Änderungen stehen. Bisher gingen sie ohne Nachfrage verloren.
- **Eingaben, die noch im Feld stehen:** Ein getipptes Datum, eine Notiz oder eine Namensliste zählt auch dann als
  ungesicherte Änderung, wenn die Schreibmarke noch im Feld steht. Bisher gingen solche Eingaben beim Beenden und teils beim
  Abbrechen ohne Nachfrage verloren.
- **Getipptes Datum bei Maßnahmen und Vereinbarungen:** Das Datum gilt für die Person, bei der es eingetragen wurde. Bisher
  stand es bei einer anderen Person, wenn gleich nach dem Tippen deren Zeile angeklickt wurde. Bei Mitteilungen ging der Tag
  des Rücklaufs in diesem Fall verloren.
- **Bezeichnung der Planung ändern:** Sie lässt sich unter „Einstellungen“ → „Zeitraum“ ändern. Bisher war sie nach dem
  Anlegen nicht mehr zu ändern.
- **Tastenkürzel beim Ändern eines Titels:** ⌘A, ⌘C, ⌘X und ⌘V gelten nach „Titel ändern“ sofort dem Text. Bisher
  wirkten sie bis zum ersten getippten Zeichen auf die Vorhaben im Raster. ⌘A wählte dann alle Vorhaben aus, und ⌘V
  fügte ein vorher kopiertes Vorhaben ein.
- **Lernende aus einer neueren Fassung einlesen:** Die Meldung sagt, dass die Datei aus einer neueren Fassung stammt.
  Bisher hieß es, sie sei kein Export der Lernendenverwaltung.
- **Weblinks:** Die App weist Adressen ab, deren Rechnername ein kodiertes Prozentzeichen enthält, wie die Web App.
  Bisher änderte sich eine solche Adresse bei jedem Öffnen der Planung.
- **Import aus IServ:** Die Auswahl der Spalten zeigt die Überschriften ohne unsichtbare Steuerzeichen.
- **Neue Statusdatei in der Web App:** Die Web App schreibt den Stand sofort in eine neu gewählte Statusdatei, auch
  wenn sie noch in die bisherige schreibt. Bisher blieb die neue Datei kurz leer.

## [2.9.8 (104)] - 2026-12-13

Diese Fassung arbeitet die offenen Punkte der Fassungen davor und die Befunde einer externen Review auf: Jeder Punkt
ist behoben oder mit Begründung entschieden. Dazu hängen die Dialoge des Systems jetzt am Fenster der Planung, und die
Übersicht der Verschlüsselung trägt einen Knopf für Rettungskopien. Die Daten bleiben in Fassung 2.

### Added

- **Knopf „Rettungskopien versiegeln …“:** Die Übersicht der Verschlüsselung zeigt ihn unter den unverschlüsselten
  Dateien, wenn darunter eine Rettungskopie liegt. Der Knopf stellt für die Rettungskopien die Rückfrage „Versiegeln“ oder
  „Liegen lassen“, beliebig oft, und fasst andere Dateien nicht an. Bisher kam die Frage nur einmal, nach dem Öffnen.
- **Hinweis beim Start, wenn Klartext an der Stelle der versiegelten Ablage liegt:** Hat die App die Planung zuletzt
  verschlüsselt gesichert, liegt beim Start aber eine Planung im Klartext an ihrer Stelle, und fehlt die Fassung davor, sagt die
  App es in einem Hinweis, der stehen bleibt, bis „OK“ gedrückt ist. Bisher kam dazu kein eigener Hinweis.

### Changed

- **Dialoge des Systems hängen am Fenster der Planung:** Öffnen, Sichern, „Als PDF sichern“ und Drucken aus dem
  Hauptfenster hängen als Bogen am Fenster und wandern mit ihm. Bisher standen sie als freies Fenster davor. Im
  Namensfeld des Dialogs wirken ⌘X, ⌘C, ⌘V, ⌘A, ⌘Z und ⇧⌘Z. Solange ein solcher Dialog hängt, ruhen die Kurzbefehle der
  App und der Verlauf der Planung, wie hinter einem Blatt. Die App öffnet in dieser Zeit keine Datei aus Finder oder
  Dock und bittet nach dem Schließen des Dialogs, die Datei erneut zu öffnen. Öffnet sich ein solcher Dialog, endet
  die Tour wie bei einem Blatt. Hängt ein solcher Dialog am Sitzplan-Editor oder am Blatt „Lernende“, nimmt
  „Widerrufen“ dahinter keinen Schritt in diesem Blatt zurück.
- **Meldungsfenster:** Ein Meldungsfenster mit nur einem Knopf trägt die Überschrift „Hinweis“, eines mit zwei oder
  drei Knöpfen „Rückfrage“. Bisher hieß jedes „Rückfrage“.
- **Namen aus fremden Dateien:** Meldungen und Rückfragen von App und Web App zeigen Datei- und andere Namen ohne
  Steuer- und Richtungszeichen.
- **Blatt „Vorhaben“:** Die jüngste Meldung steht auch im Blatt selbst über den Knöpfen. Fünf Sätze, die im Fuß eines
  Blatts stehen können, sind kürzer.
- **Wortlaute:** Ließ sich eine Datei nicht lesen, steht der Grund hinter der Datei („„x.json“ wurde nicht geöffnet:
  …“). Einige Gründe tragen ihre Anweisung in einem zweiten Satz. Die Meldung zu einem unvollendeten
  Schuljahreswechsel nennt ihn „diesen Übergang“, wie die Werkzeugleiste. Enthält eine Sitzplandatei im Klartext
  keinen Sitzplan mehr, sagen Rückfrage und Meldung das, statt „0 Sitzpläne“ zu zählen. Vor der Freigabe mit Touch ID
  heißt es „… möchte die Planung entsperren“. Lehnt die App etwas ab, weil die Daten der Lernenden noch
  nicht gelesen sind, sagt die Meldung „noch nicht gelesen“.
- **Hinweise in Blättern:** 19 Hinweistexte stehen in ganzen Sätzen statt in Reihen aus Gedankenstrich, Semikolon und
  Doppelpunkt (Archiv, „Aus IServ importieren“, Lernende, „Neue Planung“, „Vorhaben“, Einstellungen und Hilfe).
- **Startbildschirm „Planung verschlüsselt“:** Die Knopfreihe behält ihre volle Breite. Der Untertitel der Kopfleiste
  lautet dort „Planung verschlüsselt“ und bei einer Planung aus einer neueren Fassung „Planung aus einer neueren
  Fassung“. Bisher stand in beiden Fällen „Noch keine Planung angelegt“.
- **Rückfrage zu Sitzplänen im Klartext:** Escape wählt nichts mehr, und die Frage bleibt stehen, bis jemand
  „Versiegeln“ oder „Beiseitelegen“ wählt. Bisher legte Escape die Sitzpläne im Klartext beiseite.
- **„Versiegeln“ in der Rückfrage zu Rettungskopien:** Jede so versiegelte Datei trägt im Kopf den Inhalt „Rohdaten“,
  auch die Kopie einer Planung. Die App lädt eine untergeschobene Datei so nicht als Planung. Die App öffnet eine so
  versiegelte Kopie einer Planung erst nach dem Aufheben der Verschlüsselung wieder, und die Rückfrage sagt es.
- **Beipackzettel des Abbilds:** Der Abschnitt „Verschlüsselung“ sagt jetzt, dass die App nichts an der Ablage
  ändert, bis ein abgebrochener Schritt vollendet oder zurückgenommen ist. Bisher nannte der Satz nur den vollendeten
  Schritt. Neu beschrieben ist auch der Fall, dass sich der Ordner der Ablage beim Start nicht
  lesen lässt.
- **Web App:** Wo die Web App bei einer Datei oder einem Behälter aus einer neueren Fassung oder bei einem Stand aus
  einer anderen Fassung der Web App einen Rat gibt, lautet er „bitte die neueste Web App öffnen.“ Die Web App weist
  Weblinks mit IPv4-Adressen in ungewöhnlicher Schreibweise ab wie die App.

### Fixed

- **Dialoge nach einer Rückfrage:** Nach „Als Klartext sichern“ (Ablage → Als Klartext-JSON sichern …), „Als CSV
  sichern“ (Ablage → Lernende als CSV sichern …) und „Auswählen …“ (ein Material aus dem Raster, auf das die App noch
  keinen Zugriff hat) öffnet sich jetzt der Dialog zum Sichern oder Auswählen. Bisher geschah nach diesen Knöpfen
  nichts.
- **Nicht lesbare Dateien neben der Planung:** Eine Datei, die weder Klartext noch verschlüsselter Behälter ist, heißt
  in Rückfrage und Übersicht nicht mehr „im Klartext“ oder „unverschlüsselt“. Beide nennen sie in einem eigenen Satz.
  Liegen daneben auch lesbare Dateien im Klartext, nennt die Übersicht die nicht lesbaren als „weitere“.
- **Rettungskopien:** Fällt eine zweite Rettungskopie auf denselben Namen, bekommt sie einen Zähler und ersetzt die
  erste nicht mehr. Die Rückfrage nennt einen symbolischen Verweis unter dem Namen einer Rettungskopie nicht, und
  „Versiegeln“ ersetzt ihn nicht. Die App versiegelt keine Datei, die zwischen Frage und Antwort geleert wurde. Die
  Meldung nennt nach Grund gruppiert, was sich nicht versiegeln ließ.
- **Die Fassung davor nach dem Öffnen einer verschlüsselten Planung in einer Ablage ohne Planung:** Der Start bewahrt
  sie als gestempelte Kopie, und unter `planung-vorher.json` liegt sofort der übernommene Stand, versiegelt. Bisher
  blieb dort bis zum ersten Sichern der alte Stand, auch im Klartext. Eine Fassung davor im Klartext bleibt als
  gestempelte Kopie liegen, bis „Versiegeln“ gewählt ist. Rückfrage und Übersicht nennen sie.
- **Nach einem nachgeholten Einsetzen:** Blieb das Einsetzen eines Übergangs unvollendet (etwa nach einem
  Plattenfehler) und holt ein späteres Sichern es nach, öffnet die App die Lernendendaten jetzt in derselben Sitzung,
  liest die Sitzpläne und stellt ihre Rückfragen. Bisher geschah das erst beim nächsten Start. Dabei bleibt es, wenn
  erst das Sichern beim Beenden das Einsetzen nachholt.
- **Eine weitere Datei, während die App noch eine Passphrase oder einen Wiederherstellungsschlüssel prüft:** Die App
  öffnet sie nicht und meldet es mit der Bitte, die Datei erneut zu öffnen. Bisher nahm sie die Datei an, und der
  erste Klick auf „Entsperren“ blieb dann ohne Wirkung und ohne Meldung. Dasselbe gilt für „Ablage → Lernende
  einlesen …“ mit einem Export unter einem anderen Schlüssel.
- **Unlesbarer Ordner der Ablage:** Lässt sich der Ordner beim Start nicht lesen, sind neben der Ablage auch
  Lesezeichen, Sitzpläne und Lernende zu. Bisher blieben Lesezeichen und Sitzpläne offen.
- **„Neue Planung …“ bei gesperrter Ablage:** Die App nennt gleich den Grund und öffnet kein Blatt. Das gilt, wenn
  sich der Ordner der Ablage nicht lesen lässt, und ebenso bei einem unterbrochenen Übergang. Bisher öffnete sich das
  Blatt, und erst „Planung anlegen“ wies ab.
- **Lesezeichen beim Einschalten der Verschlüsselung und bei der Übernahme:** Ein Behälter der Lesezeichen, der sich
  nicht öffnen lässt, weist beides ab, wie bei den Sitzplänen. Scheitert ein Übergang erst danach, entfernt die App
  die eben angelegten Kopien der Lesezeichen und der Sitzpläne wieder. Bisher blieben sie liegen.
- **Meldung nach dem Einschalten der Verschlüsselung:** Bleibt dabei etwas offen, kündigt die Meldung die
  Sicherungskopie für das nächste Beenden nur noch an, wenn ein Zielordner gewählt und die Sicherungskopie eingeschaltet
  ist. Bisher stand der Satz immer da.
- **Unlesbare Sitzplandatei beim Einschalten der Verschlüsselung:** Die Meldung sagt, dass die Sitzpläne unangetastet
  bleiben und die App sie bei einem späteren Start prüft. Bisher hieß es, sie lägen noch im Klartext.
- **Meldungen unter einer Rückfrage:** Läuft die Zeit einer Meldung ab, während eine Rückfrage im Hauptfenster
  steht, bleibt die Meldung stehen, und ihre Zeit beginnt nach der Antwort neu. Bisher war sie nach der Antwort fort.
- **Sitzpläne ohne Klasse:** Ließ sich beim Aufräumen die Rettungskopie nicht schreiben, meldet die App es, und die
  Pläne bleiben in der Datei.
- **Stand der letzten Sicherungskopie nach „Beiseitelegen und neu beginnen“:** Die Einstellungen nennen „noch nie“,
  bis die neue Planung ihre erste Kopie hat. Bisher stand dort weiter der alte Zeitpunkt.
- **Ein Archiv der Lernendenverwaltung ohne Jahresdatei nach einer Übernahme:** Ist es fremd, beschädigt oder
  unverschlüsselt, legt die App es gleich nach der Übernahme beiseite und meldet es. Bisher geschah das erst beim
  nächsten Start.
- **Ein Ordner der Ablage, den es noch nicht gibt:** Das Öffnen auf einem frischen Mac meldet ihn nicht mehr als Rest.
- **Web App, Zusage nach dem Tipp auf die Diskette:** Sagt die Web App zu, dass die Datei gerade geschrieben wird,
  meldet der laufende Vorgang danach auch ein Scheitern. Hatte er den Stand beim Tipp schon gelesen, schreibt erst der
  nächste Vorgang die letzte Änderung. Scheitert dieser Vorgang, meldet die Web App auch das.

## [2.9.7 (103)] - 2026-12-06

Die Wortlaute von App und Web App in natürlichem Deutsch (Satzstellung, Kongruenz, Zahlformen, Anrede, Satzbau);
Grundlage ist eine Liste von 444 Funden. Dazu kommen deutsche Gründe statt englischer Systemtexte und einige Meldungen,
die jetzt den Fall nennen, der wirklich eingetreten ist. Eine neue Funktion kommt nicht dazu; die Daten bleiben in
Fassung 2.

### Changed

- **Satzbau:** Meldungen, Hilfen und Blätter setzen an den geänderten Stellen der Befundliste das Subjekt vor das
  Objekt; lange Reihen aus Gedankenstrich, Semikolon und Doppelpunkt sind dort in Sätze geteilt. Gründe folgen festen
  Regeln: Ein kurzer Grund steht in Klammern, ein ganzer Satz folgt einem Doppelpunkt. Trägt der Grund selbst einen
  Doppelpunkt, folgt er dem Vorgang als eigener Satz; so trägt ein Satz höchstens einen Doppelpunkt (bis auf die Liste
  der Rettungskopien, die sich nicht versiegeln ließen).
- **Zahlformen:** Bei genau einer Sache steht die Einzahl, etwa „+ 1 weiterer Link“ an der Kachel — in App und Web App.
- **Anrede:** App und Web App sprechen niemanden mit „du“ an; die Web App sagt etwa „Bitte … öffnen“ statt „Öffne …“.
  Gibt eine Meldung einen Text von macOS wieder, steht er unverändert da, auch wenn er duzt.
- **Begriffe:** Meldungen nennen keine inneren Begriffe mehr. Statt „Marke“ heißt es „Übergangsdatei“, statt
  „Generation“ „neuer Stand“, statt „Zwilling“ „vorbereitete Fassung“.
- **Verschlüsselung:** Meldungen sagen „mit einem Schlüssel versiegelt“ statt „unter einem Schlüssel“. Nach dem
  Erneuern des Schlüssels und nach dem Ändern der Passphrase sagt die Meldung je Vorgang, was jetzt gilt.
- **VoiceOver** sagt eine Warnung als „Warnung. ‹Meldung›“ an.
- **Materialien von 3ducation.org:** Nennt ein Fehler in der Materialliste seinen Ort, steht in der Zeile unter der
  Meldung jetzt „Einzelheit in Zeile …, Spalte …: …“ (bisher „Einzelheit: Zeile …, Spalte …: …“).
- **Beipackzettel des Abbilds** und **Web App:** Auch dort folgen die Wortlaute denselben Regeln. Sätze, die App und
  Web App gleich führen, ändern sich in beiden zugleich.

### Fixed

- **Englische Systemtexte:** Lässt sich eine Datei nicht öffnen oder scheitert der Übergang zu einem neuen Stand am
  System (etwa beim Einschalten oder Aufheben der Verschlüsselung oder beim Schuljahreswechsel), nennt die Meldung einen
  deutschen Grund wie „keine Berechtigung“, „nicht erlaubt“ oder „Fehler der Platte“. Bisher stand dort etwa
  „Permission denied“.
- **Unlesbarer Ordner der Ablage:** Lässt sich der Ordner der Ablage beim Start nicht lesen, meldet die App genau das,
  mit dem Grund (etwa „keine Berechtigung“), und lädt, schreibt und ändert nichts. Bisher meldete sie einen
  unterbrochenen Übergang und bot „Ablage → Unterbrochenen Übergang beiseitelegen …“ an, obwohl es nichts
  beiseitezulegen gab.
- **„Lernende einlesen …“:** Ist die Lernendenverwaltung versiegelt oder gesperrt, nennt eine Warnung deren Grund.
  Bisher forderte ein Hinweis auch bei eingeschalteter Verschlüsselung dazu auf, sie einzuschalten.
- **Gesperrte Sitzpläne und gemerkte Ordner beim Einschalten und Aufheben der Verschlüsselung:** Die Meldung nennt den
  Weg, den die App dann wirklich nimmt. Sind beim Einschalten die Sitzpläne gesperrt, kündigt die Meldung an, dass die
  App beim Start fragt (versiegeln oder beiseitelegen), sobald sich die Sitzpläne lesen lassen. Bisher versprach die
  Meldung, die Sitzpläne beim nächsten Start zu versiegeln.
- **Sperre aus einer neueren Fassung:** Stammen Sitzpläne, Lernende oder gemerkte Ordner aus einer neueren Fassung der
  App, verspricht die Meldung nicht mehr, ein Neustart lese sie erneut.
- **Gesperrte gemerkte Ordner:** Lässt sich der Behälter der Lesezeichen nicht lesen, nennen Meldung, Blatt
  „Verschlüsselung“, Einstellungen und der Hinweis beim Merken eines Orts oder Öffnen eines Materials beide Wege eines
  späteren Starts: Die App liest den Behälter oder legt ihn beiseite. Bisher versprachen sie, der nächste Start lese
  ihn; das stimmte nicht, wenn sich keine Rettungskopie anlegen ließ. Dazu nennen sie das Aufheben der
  Verschlüsselung: Danach lassen sich Ordner wieder wählen, aber die App kennt die gemerkten Ordner nicht mehr. Lässt
  sich wegen der Sperre kein Zielordner merken, nennt die Meldung beide Wege eines späteren Starts statt „Bitte die
  App neu starten.“
- **Gesperrte Sitzpläne und Lernende:** Lassen sich die Sitzpläne nicht lesen, nennen die Meldung und der Hinweis an
  einem Sitzplan beide Wege eines späteren Starts, das Lesen und das Beiseitelegen. Bisher hieß es „Bis der nächste
  Start sie liest, lässt sich kein Sitzplan öffnen.“ und „… — die App liest sie beim nächsten Start erneut.“ Der
  Hinweis der Lernendenverwaltung nennt dieselben Wege.
- **Abgewiesene Übergänge bei gesperrten Daten:** Weist die App das Ändern der Passphrase oder das Erneuern des
  Schlüssels ab, weil Sitzpläne, Lernende oder gemerkte Ordner gesperrt sind, sagt die Meldung, wann es wieder geht:
  sobald ein späterer Start die Datei gelesen oder beiseitegelegt hat. Die Meldung sagt dasselbe, wenn die App das
  Aufheben der Verschlüsselung bei gesperrten Sitzplänen oder Lernenden abweist. Bisher hieß es „… — nach einem
  Neustart erneut versuchen“. Stammt die Datei aus einer neueren Fassung, rät die Meldung weiter nur, die App zu
  aktualisieren.
- **Daten aus einer neueren Fassung, die die App als Kopie beiseitelegt:** Legt die App beim Einschalten der
  Verschlüsselung oder beim Öffnen einer verschlüsselten Planung in einer Ablage ohne Planung gemerkte Ordner oder
  Sitzpläne aus einer neueren Fassung als Kopie neben die Planung, nennt die Meldung die Kopie und als Grund die
  neuere Fassung. Bisher sagte sie zugleich, die Datei bleibe unangetastet.
- **Dateien neben der Ablage, die sich nicht versiegeln ließen:** Nennt die Meldung nach einem Übergang solche
  Dateien, rät sie, im Ordner der Ablage nachzusehen. Bisher sagte sie, die App hole die Nebendateien beim nächsten
  Start nach. Die App holt aber eine Kopie aus einer neueren Fassung oder mit einem anderen Schlüssel auch bei einem
  späteren Start nicht nach. Diese Meldung und die Meldung beim Start sagen bei einer Datei aus einer neueren Fassung
  statt des Rats, dass diese Fassung der App die Datei nicht lesen kann und unverändert liegen lässt.
- **Satzbau an vier Stellen:** Nach dem Bereinigen der Lernendendaten steht der Satz zum Original („Das Original liegt
  als …“ oder „Das Original ließ sich nicht bewahren.“) für sich, wie bei den Sitzplänen. Bisher stand davor ein
  Gedankenstrich. Beim Ablegen von Materialien, die an einem unsicheren Ort liegen, folgt die Warnung als eigener Satz
  und endet wie die übrigen Warnungen mit „— besser an einen sicheren Ort kopieren und neu verknüpfen.“ Bisher hing sie
  mit Gedankenstrich und Semikolon an der Bestätigung. „Auch neu anlegen ließ sich der Behälter nicht“ heißt jetzt
  „Der Behälter ließ sich auch nicht neu anlegen“. Die Unterzeile des Blatts „Verschlüsselung“ sagt bei nicht
  versiegelt gesicherten Lesezeichen kein „noch“ mehr, denn das Wort klang bei einer Sperre aus einer neueren Fassung
  nach einer Zusage.
- **Abhilfe bei gesperrtem Sichern:** Die Einrichtung und das Blatt „Verschlüsselung“ raten nur noch dann zu
  „Beschreibungen und Kommentare kürzen oder Vorhaben entfernen“, wenn die Planung zu groß ist. Bisher stand der Rat
  bei jeder Sperre, auch wenn Kürzen nicht half.
- **Zu großes Archiv oder zu große Jahresdatei der Lernenden:** Überschreiten das Archiv oder die Jahresdatei ihre
  Grenze, nennt die Meldung die Größe, beim Archiv auch den Ausweg. Bisher konnte zuerst die Grenze beim Zurücklesen
  greifen, und die Meldung nannte nur sie.
- **Satzzeichen und Bezüge:** An einigen Stellen standen zwei Punkte hintereinander oder „.;“, oder ein „er“, „sie“
  oder „ihn“ bezog sich auf das falsche Wort. Diese Stellen sind berichtigt.

## [2.9.6 (102)] - 2026-12-03

Behebungen nach einer externen Review von 2.9.5: Solange keine Planung offen ist, lässt die App Sitzpläne, Lernende und
gemerkte Ordner unberührt; wer dann die eigene verschlüsselte Planung öffnet, findet alle drei wieder vor, soweit sie
zum Schlüssel der Planung passen. Darunter ist ein Fehler, durch den in 2.9.5 die Daten der Lernenden verloren gehen
konnten. Dazu zwei kleine Härtungen. Die Daten bleiben in Fassung 2.

### Changed

- **Sitzpläne im Klartext neben einer verschlüsselten Planung:** Öffnet jemand über „Öffnen …“ eine verschlüsselte
  Planung in einer Ablage ohne Planung, übernimmt die App unverschlüsselte Sitzpläne nicht mehr still. Die App fragt, ob
  die Sitzpläne versiegelt oder beiseitegelegt werden. Bis zur Antwort lässt sich kein Sitzplan anlegen oder öffnen; das
  gilt jetzt auch für dieselbe Rückfrage nach dem Entsperren.
- **Rettungskopien im Klartext:** Öffnet jemand eine verschlüsselte Planung in einer Ablage ohne Planung und liegen
  dort unverschlüsselte Rettungskopien, fragt die App danach einmal, ob sie versiegelt werden oder liegen bleiben.
  Bisher versiegelte die Übernahme sie ohne Rückfrage.
- **Übersicht der Verschlüsselung:** Der Abschnitt „Unverschlüsselt im Ordner der Ablage“ nennt auch beschädigte
  Dateien, die unverschlüsselt daliegen. Sein mittlerer Satz lautet jetzt: „Die App versiegelt sie nicht von sich aus.“
- **Blatt „Zugriff auf die eigenen Ordner“:** Untertitel und erster Satz nennen kein Update mehr als Anlass — das Blatt
  kann auch erscheinen, nachdem eine verschlüsselte Planung geöffnet wurde. Der Untertitel lautet jetzt „Einmal wählen —
  die App merkt sich die Wahl“.

### Fixed

- **Lernende nach dem Öffnen der eigenen verschlüsselten Planung (Datenverlust in 2.9.5):** In 2.9.5 konnte Folgendes
  geschehen: Die App lief ohne Planung, etwa weil die Planungsdatei fehlte oder unlesbar war. Dann öffnete jemand die
  eigene verschlüsselte Kopie. Das Blatt „Lernende“ begann leer, obwohl die Jahresdatei unversehrt im Ordner lag. Wer
  dort eine Person eintrug und übernahm, überschrieb die Jahresdatei. Wer in derselben Sitzung die Passphrase änderte,
  verlor sie ganz, ohne Kopie und ohne Meldung. 2.9.6 liest die Jahresdatei gleich nach dem Öffnen; die Lernenden sind
  sofort da, und die Datei bleibt liegen. Ließ sich der Ordner beim Öffnen nicht beschreiben, sind die Lernenden erst
  nach einem Neustart da.
- **Sitzpläne und gemerkte Ordner in derselben Lage:** Ein Start ohne Planung legte verschlüsselte Sitzpläne als fremd
  beiseite, und die Meldung riet, sie neu anzulegen. Nach dem Öffnen der eigenen Kopie fehlten die Sitzpläne, und die
  App fragte für jeden Ordner neu nach dem Zugriff. Jetzt benennt ein Start ohne Planung keine dieser Dateien um und
  überschreibt keine; nach dem Öffnen sind Sitzpläne und gemerkte Ordner da, in derselben Sitzung und nach einem
  Neustart.
- **„Öffnen …“ nach einem Start mit unlesbarer Planungsdatei:** Hatte der Start die unlesbare Datei beiseitegelegt,
  lehnte die App in derselben Sitzung die eigene verschlüsselte Kopie ab („… die Sitzpläne sind noch nicht
  entsperrt“); erst nach einem Neustart ging es. Jetzt öffnet sie die Kopie sofort.
- **Gemerkte Ordner:** Das Öffnen einer verschlüsselten Planung und „Neue Planung“ mit Verschlüsselung überschrieben
  die liegende Datei der gemerkten Ordner mit einer leeren. Jetzt übernimmt die App sie, wenn sie zum Schlüssel passt.
  Passt sie nicht oder ist sie beschädigt, bleibt sie als Kopie „lesezeichen-fremd-…“ oder „lesezeichen-beschaedigt-…“
  neben der Planung, und die App meldet es. Ebenso bleiben Sitzpläne, die Jahresdatei und das Archiv der Lernenden als
  Kopie liegen, wenn sie nicht zum Schlüssel einer geöffneten Planung passen.
- **„Neue Planung“, während keine Planung offen ist:** Die App entfernte dabei unverschlüsselte Sitzpläne aus dem
  Ordner, ohne Kopie und ohne Meldung. Jetzt legt sie die Datei als Kopie „sitzplaene-verwaist-…“ neben die Planung
  und meldet es.

### Security

- **„Zum Download“ und Verweise in den Notizen eines Release:** Ein Gegenschrägstrich im Pfad — auch als „%5C“ — und ein
  „.“ als eigenes Segment führen nicht mehr auf die Seite.
- **Unsichtbare Steuer- und Richtungszeichen** stehen an weiteren Stellen nicht mehr in der Anzeige: in den Meldungen
  und der Rückfrage zum Ordnerzugriff, im Hinweis zum dauerhaften Zugriff auf ein Material, in den zwei Hilfen an
  einem Material der Kachel („Im Finder zeigen“, „Datei öffnen“), im Text des Auswahldialogs zum Blatt „Zugriff auf
  die eigenen Ordner“ und in der Warnung dieses Blatts zu einem unpassenden Ordner sowie in zwei Meldungen zu
  Rettungskopien und gemerkten Ordnern. Der gespeicherte Pfad bleibt, wie er ist.

## [2.9.5 (101)] - 2026-11-29

Behebungen nach einer externen Review von 2.9.4: Der Start rettet nach einer unlesbaren Autosicherung auch die
verschlüsselte Fassung davor und lässt Sitzpläne und Lernende dabei unberührt; dazu kleine Härtungen in App und Web App.
Die Daten bleiben in Fassung 2.

### Changed

- **IServ-Import** mit sehr vielen Lerngruppen und Lernenden rechnet schneller; das Ergebnis bleibt gleich.

### Fixed

- **Unlesbare oder zu große Autosicherung in einer verschlüsselten Ablage:** Ist die Fassung davor verschlüsselt, bietet
  der Start das Entsperren an und lädt danach diese Fassung. Die unlesbare Autosicherung bleibt liegen, bis das Entsperren
  gelungen ist — wird es abgebrochen, fragt der nächste Start wieder. Bis eine Planung angelegt oder geöffnet ist, bleiben Sitzpläne und
  Lernende unberührt — bisher legte der Start verschlüsselte Sitzpläne schon hier als fremd beiseite.
- **Fassung davor:** Eine verschlüsselte Datei, die keine Planung enthält, lädt die App auch an der Stelle der Fassung
  davor nicht als Planung.
- **Meldungen beim Start ohne rettbaren Stand:** Liegt an der Stelle der Autosicherung eine verschlüsselte Datei ohne
  Planung, sagt es ein kurzer Satz am Blatt „Neue Planungsdatei“. Die Bitte, über „Export“ zu sichern, entfällt dort —
  es gibt noch keine Planung.
- **Abgebrochener Wechsel des Schutzes:** Legt der nächste Start ihn beiseite, folgt die Warnung vor einer
  unverschlüsselten Planung wieder der Ablage.
- **Rettungskopien:** Zwei aus derselben Sekunde ersetzen einander nicht mehr; die zweite heißt „…-2“.
- **Öffnen:** Auch eine noch leere Planung wird nicht hinter einem offenen Blatt ersetzt; nach dem Blatt sagt die App,
  dass die Datei erneut zu öffnen ist.
- **Web App:** Ein zweiter Tipp auf die Diskette, während das Teilen-Blatt steht, lädt nicht mehr zusätzlich herunter und
  quittiert den Stand nicht; ein Hinweis sagt, dass das Blatt noch offen ist. Ein weiterer Tipp danach lädt die Datei
  herunter, für den Fall, dass ein Teilen nie zu Ende kommt; als gesichert gilt der Stand erst, wenn ein Teilen gelingt.
  Ein geschlossenes Passphrase-Blatt öffnet die Datei auch dann nicht, wenn die Passphrase im selben Augenblick fertig
  geprüft ist; während der Prüfung lässt sich der Weg nicht mehr umschalten.
- **Web App, Seite verlassen:** Wer den Tab schließt, neu lädt oder die Seite in den Hintergrund legt, während das
  Kommentarfeld noch den Fokus hat, verliert das zuletzt Getippte nicht mehr ohne Weiteres: Unverschlüsselt liegt es
  sofort im Speicher des Browsers, verschlüsselt, sobald das Versiegeln durchkommt — solange der Browser die Seite dafür
  noch rechnen lässt. Bisher fehlte, was seit der letzten kurzen Tipp-Pause dazukam.

### Security

- **„Zum Download“ und Verweise in den Notizen eines Release:** Ein „..“ vor einem kombinierenden Zeichen führt nicht mehr
  aus der erlaubten Seite heraus.
- **Unsichtbare Steuer- und Richtungszeichen** stehen nicht mehr in Titel und Notizen eines Release, in den angezeigten
  Pfaden und Dateinamen von Materialien und Freigaben und in der Übersicht unverschlüsselter Dateien; gespeichert bleibt
  der Pfad, wie er ist.

## [2.9.4 (100)] - 2026-11-28

Härtungen rund um die Verschlüsselung nach der externen Review von 2.9.2: Die App bemerkt, wenn eine unverschlüsselte
Datei an die Stelle der verschlüsselten Planung tritt, und eine neue Planung lässt sich auch beginnen, wenn die alte
gesperrt ist oder aus einer neueren Fassung stammt. Die Daten bleiben in Fassung 2.

### Added

- **Neue Planung ohne Entsperren:** Ist die Planung verschlüsselt, bietet der Startbildschirm neben dem Entsperren „Neue
  Planung …“. Nach einer Rückfrage wandern alle Dateien der Ablage, wie sie sind, in einen Unterordner „versiegelt-…“
  im Ordner der Ablage; gelöscht wird nichts. Mit ihrer Passphrase oder ihrem Wiederherstellungsschlüssel lässt sich
  die alte Planung später über „Öffnen …“ übernehmen — ist schon eine neue Planung angelegt, nach dem Einschalten der
  Verschlüsselung. Lernende und Sitzpläne bleiben dabei im Unterordner; die neue Planung beginnt ohne sie und
  unverschlüsselt. Ist die alte Planung übernommen, bevor eine neue angelegt war, holt „Ablage → Lernende einlesen …“
  die Lernenden aus dem Unterordner zurück; die Sitzpläne bleiben dort. Die Sicherungskopie ist nach dem Neubeginn aus,
  auch nach einer späteren Übernahme; Rückfrage und Meldung sagen es, und unter „Einstellungen“ lässt sie sich neu
  einrichten.
- **Planung aus einer neueren Fassung der App:** Der Startbildschirm sagt es und bietet „Neue Planung …“; die Dateien
  gehen dann in einen Unterordner „neuere-fassung-…“. Wird die neuere Fassung wieder installiert, findet sie die neue
  Planung vor.
- **Übersicht der Verschlüsselung:** Ein Abschnitt „Unverschlüsselt im Ordner der Ablage“ nennt Dateien, die die App
  wegen ihrer ungeklärten Herkunft nicht versiegelt, und wie sie sich im Finder löschen lassen.

### Changed

- **Unverschlüsselte Planung an der Stelle der verschlüsselten:** Hat die App die Ablage zuletzt selbst verschlüsselt
  geschrieben und liegt dort jetzt eine Planung im Klartext, lädt sie diese nicht still. Nach dem Entsperren lädt sie
  die verschlüsselte Fassung davor und legt die Datei als Rettungskopie daneben; wurde die Datei bewusst ersetzt, lässt
  sie sich über „Öffnen …“ übernehmen.
- **Dateien ungeklärter Herkunft** im Ordner der Ablage, etwa eine unverschlüsselte Rettungskopie, versiegelt die App
  nicht mehr nachträglich mit dem eigenen Schlüssel. Eine verschlüsselte Datei, die keine Planung enthält, lädt sie
  nicht als Planung.
- **Weblinks:** Ein Anker mit einem zweiten „#“ und kombinierende Zeichen in einer Adresse ergeben in der App dieselbe
  Adresse wie in der Web App und im Browser; Leerzeichen am Ende fallen weg. Ein Rechnername wie „S.12“ oder „Kap.3“,
  der auf eine Zahl endet, gilt wie schon in der Web App nicht mehr als Link; IPv4-Adressen nimmt die App nur in der
  gewöhnlichen Schreibweise an (vier Zahlen von 0 bis 255, ohne führende Null). Ein so gespeicherter Link fällt beim
  Öffnen der Planung weg und wird gezählt.
- **IServ-Import** mit vielen Lerngruppen rechnet schneller; das Ergebnis bleibt gleich.

### Fixed

- **Klartext in einer verschlüsselten Ablage:** Die App liest ihn nicht mehr als Teil der Ablage, sondern behandelt die
  Datei als beschädigt.
- **Unlesbarer oder zu großer Stand:** Lässt er sich nicht beiseitelegen, bleibt die Ablage gesperrt, statt dass die
  App „beiseitegelegt“ meldet.
- **Termine und die Grenze der Anliegen** zählen nur die Jahresdatei der geöffneten Planung.
- **Ein bloßes Zeilenende** zählt beim Öffnen nicht mehr als abgewiesener Link.

### Security

- **Bewusst hingenommen,** je ohne Verlust und ohne dass etwas lesbar wird:
  Beim Ändern der Passphrase kann eine laufende Sicherung in einem Fenster von Millisekunden schon die neue Hülle
  schreiben. Beim Entsperren mit Touch ID kann „Abbrechen“ zu spät kommen, wenn dieselbe Person eben freigegeben hat.
  Wird in der Sekunde nach einem abgebrochenen Entsperren eine zweite verschlüsselte Datei geöffnet, wirkt erst der
  zweite Klick auf „Entsperren“ — trägt sie eine Wicklung für Touch ID, vermutlich erst ein Neustart der App.
- **Die Warnung vor einer unverschlüsselten Planung** setzt voraus, dass diese Fassung die Ablage schon einmal
  verschlüsselt gesichert hat und die Fassung davor versiegelt ist; sie schützt vor einem Versehen, nicht vor jemandem,
  der den Mac schon in der Hand hat.

## [2.9.3 (99)] - 2026-11-28

Behebungen nach einer externen Review von 2.9.2: „Als JSON sichern …“ leert „Widerrufen“ nicht mehr, eine eingerichtete
Planung wird nicht mehr ohne Rückfrage ersetzt, und das Löschen mehrerer Vorhaben sagt, wie viele Termine mitgehen. Dazu
Härtungen gegen fremde oder veränderte Dateien in App und Web App. Die Daten bleiben in Fassung 2.

### Changed

- **Sitzplan drucken bei eingeschalteter Verschlüsselung:** Nur ein Auftrag an einen Drucker bekommt die Seite. „Als PDF
  sichern“ oder „In Vorschau öffnen“ im Druckdialog weist die App ab und verweist auf „Als PDF sichern …“; dort ist der
  Kennwortschutz vorgewählt — wie bei der Rückmeldungsliste. Ohne Verschlüsselung wie bisher.
- **Weblinks:** Eine Adresse mit Nutzernamen vor dem Rechnernamen (`https://name@…`) wird in App und Web App abgewiesen.
  Die App sagt es: Beim Ablegen beginnt die Meldung mit „Nur gültige http- und https-Adressen ohne Nutzernamen — …“,
  und im Vorhaben-Blatt unter „Links“ nennt die Erläuterung die Regel. Ein schon gespeicherter Link dieser Art fällt
  beim Öffnen weg; die Meldung „Übergangen: …“ zählt ihn. Verweise in den Notizen eines Updates öffnet die App nur
  noch, wenn sie ins eigene Repository oder zur Web App führen; andere stehen als Text da.
- **„Zum Download“:** Die App öffnet nur Release-Seiten des eigenen Repositorys auf github.com. Nennt die Antwort eine
  andere Adresse, öffnet die App die Liste der Releases; der Knopf bleibt dann wählbar.
- **IServ-Import:** Die Zahlen der Bilanz stehen ab 1 000 mit Tausenderabstand, wie in den Gründen; eine übergangene
  Zeile heißt „1 Zeile“.
- **Web App:** Die Sicherheitsrichtlinie lässt keine eingebetteten Bilder (`data:`) mehr zu; das Manifest beschreibt die
  Web App, wie sie ist.

### Fixed

- **„Als JSON sichern …“ (⌘S)** leert „Widerrufen“ nicht mehr, und ein laufender Abruf der Statusdatei bleibt gültig.
- **Öffnen einer Planung:** Die App fragt jetzt auch, bevor sie eine geöffnete Planung ohne Vorhaben, aber mit Klassen,
  Ferien oder Sperrzeiten ersetzt. Ist dabei ein Blatt offen, öffnet die App die neue Datei nicht und sagt es.
- **Mehrere Vorhaben löschen:** Die Rückfrage sagt, wie viele Termine in der Lernendenverwaltung mitgehen.
- **IServ-Import mit vielen gleichen Namen** (etwa bei falsch gewählter Spalte): Ein Grund nennt höchstens sechs Zeilen
  und entsteht je Name nur einmal, statt für jede Zeile alle übrigen aufzuzählen.
- **Web App, ⌘S oder Diskette direkt nach dem Tippen:** Was in der letzten halben Sekunde im Kommentar getippt wurde,
  kommt mit in die Statusdatei. Ohne Sichern-Dialog (Safari) bittet die Web App bei verschlüsselter Planung dann, noch
  einmal auf die Diskette zu tippen.
- **Web App, lange Leerräume in Texten** werden nicht mehr quadratisch langsam gelesen.
- **Web App, Stand aus einer neueren Fassung:** Ein verschlüsselter Stand einer neueren Web App auf dem Gerät bleibt
  unangetastet.
- **Web App, Passphrase-Blatt:** Wird es während der Prüfung geschlossen, trifft das späte Ergebnis nicht mehr das Blatt
  der nächsten Datei.
- **Weblinks mit „%20“ und Leerzeichen:** Die App macht daraus nicht mehr „%2520“.

### Security

- **Verschlüsselung aufheben:** Die Rettungskopien der Lernendendaten werden dabei nicht mehr im Arbeitsspeicher
  entsiegelt.
- **Termine gelöschter Vorhaben** bleiben nach einem Wechsel der Planung nicht mehr bis zum Beenden im Arbeitsspeicher.
- **Planungsdateien:** `statusGeaendert` gilt nur als Zeitstempel, sonst wird er verworfen; Materialpfade höchstens
  1 024 Zeichen — in App und Web App gleich, und beim Öffnen in der Meldung „Übergangen: …“ gezählt. Steuerzeichen im
  Pfad bleiben, damit er die Datei trifft.
- **Prüfstand:** Die Quellen für Updates und Materialliste lassen sich nur noch im Prüfstand umlenken.
- **Prüfwerkzeuge:** `katalog_pruefen.py` gibt eine Vorlage, deren Prüfsumme nicht passt, nicht mehr an `jsc`;
  `sitzung_pruefen.py` hängt nicht mehr davon ab, wann der Browser beim Schließen eines Blatts das blur meldet.

## [2.9.2 (98)] - 2026-11-20

Behebungen nach einer externen Review von 2.9.1: Nach „Passphrase ändern“ fragt die Web App bei der neuen Kopie nach
der Passphrase und schreibt danach nur noch in der neuen Hülle; die App versiegelt eine Statusdatei aus einem noch
offenen Tab beim Einlesen neu. Haken und Kommentare aus der Web App gehen nicht mehr still verloren. Die Daten bleiben
in Fassung 2.

### Changed

- **Blatt „Verschlüsselung“:** Vor dem Einschalten, vor dem Aufheben und vor „Schlüssel erneuern“ erinnert eine Zeile
  daran, Haken und Kommentare aus der Web App vorher zu übertragen — danach gilt ein Stand der Web App unter dem
  anderen Schutz nicht mehr.
- **Web App, „Bewegung reduzieren“:** Ist die Einstellung an, springt die Web App zur laufenden Woche, statt zu rollen.
  Sie gilt ab dem nächsten Sprung, ohne Neuladen.

### Fixed

- **Web App, Passphrase geändert:** Eine offene Sitzung verwendet ihren Schlüssel nur noch für eine Kopie in derselben
  Hülle. Nach „Passphrase ändern“ am Mac fragt sie bei der neuen Kopie nach der Passphrase und sagt warum; die
  Statusdateien tragen danach die neue Hülle. Eine unveränderte Kopie öffnet weiter ohne Frage.
- **App, Statusdatei in alter Hülle:** Kommt doch eine Statusdatei unter dem eigenen Schlüssel, aber in der Hülle von
  vor „Passphrase ändern“ an — etwa aus einem Tab der Web App, der seit vorher offen war —, versiegelt die App sie beim
  Einlesen gleich neu und bittet, die Web App neu zu laden. Danach öffnet die alte Passphrase sie nicht mehr. Geht das
  Neuversiegeln nicht, sagt die App es mit dem Grund.
- **Web App, Wechsel des Schutzes:** Gehört der gemerkte Stand auf dem Gerät zu einem anderen Schutz — unverschlüsselt
  statt verschlüsselt, umgekehrt, oder ein erneuerter Schlüssel —, sagt die Web App beim Öffnen, dass noch nicht
  übertragene Haken und Kommentare dabei verloren gehen. Umgeschrieben wird nichts.
- **Web App, zweiter Tab:** Ist dieselbe Planung schon in einem anderen Tab geöffnet, sagt es der zweite Tab und bittet,
  ihn zu schließen. Sonst bliebe nur der Stand des Tabs gemerkt, der zuletzt schreibt. Der Hinweis sperrt nichts; zwei
  verschiedene Planungen in zwei Tabs bleiben ohne Hinweis.
- **Prüfstände:** Ein Prüfordner darf sich nicht mit der echten Ablage im Container überschneiden — weder sie sein noch
  über oder unter ihr liegen, auch nicht über einen Alias, in anderer Schreibung oder mit „..“. Startet die App ohne
  Prüfstand mit einem solchen Ordner, lädt sie nichts und sichert nichts.
- **`bauen.sh`:** Scheitert das Signieren, bricht der Bau in jedem Modus ab und startet die App nicht; bisher lief ein
  lokaler Bau weiter und startete mit `--starten` ein Paket ohne bestätigte App Sandbox. Auch `--nur-dmg --starten`
  startet nur ein Paket, dessen Siegel `codesign --verify --strict` besteht und die App Sandbox trägt.

## [2.9.1 (97)] - 2026-11-13

Die Lernendenverwaltung bekommt einen eigenen Knopf in der Werkzeugleiste, das Blatt ⌘K heißt „Klassen/Kurse und
Fächer“. Dazu Behebungen nach einer externen Review von 2.9.0: Keine Statusdatei wird mehr größer, als ihr Leser
annimmt. Die Daten bleiben in Fassung 2.

### Added

- **Knopf „Lernende“** in der Werkzeugleiste, zwischen „Heute anstehende Vorhaben“ und „Klassen/Kurse“, mit dem
  Personen-Symbol: Er öffnet die Lernendenverwaltung wie ⌘L. Ohne Verschlüsselung fragt er, ob sie eingerichtet werden
  soll; ist die Verwaltung gesperrt, nennt er den Grund.

### Changed

- **⌘K heißt „Klassen/Kurse und Fächer“** und hat zwei Einträge, „Klassen/Kurse“ und „Fachfarben“; es öffnet wie die
  anderen Blätter mit Leiste auf dem ersten. Der Eintrag „Lernende“ mit seinem Knopf entfällt — der Weg in die
  Lernendenverwaltung aus einer Zeile (Personen-Symbol, Lerngruppen-Menü) bleibt.
- **Symbole:** Knopf und Eintrag „Klassen/Kurse“ tragen den Doktorhut, die zwei Personen gehören zu „Lernende“. Das
  Symbol der Lerngruppe an den Zeilen von ⌘K bleibt, wie es war.
- **Tour:** Die Karte „Lernende“ hängt am neuen Knopf und kommt immer, ohne Verschlüsselung mit dem Hinweis auf die
  Einrichtung; „Die Kurszelle“ folgt direkt auf „Das Raster“. Mit Zeilen sind es zehn Karten, ohne sechs.
- **README:** die Bilder des Wochenrasters, der Tagesliste, der Lernendenverwaltung, des Sitzplans und des
  Vorhaben-Blatts neu, mit der neuen Werkzeugleiste; das Bild der Web App ab der laufenden Woche.

### Fixed

- **Web App, Größe der Statusdatei:** Die Web App misst die fertige Statusdatei in Byte, bevor sie sie schreibt, teilt
  oder herunterlädt. Über 8 MB — der Grenze, die auch die App beim Lesen zieht — schreibt sie nichts, meldet den Stand
  nicht als gesichert und sagt es: auf einen Tipp auf die Diskette immer, über die Uhr einmal je verbundener Datei.
- **App, Statusdatei beim Übergang der Verschlüsselung:** Die App versiegelt eine Statusdatei nur neu, wenn der Behälter
  unter derselben Grenze bleibt; sonst bleibt die Datei, wie sie ist.

## [2.9.0 (96)] - 2026-11-12

Die Lernendenverwaltung (⌘L) bekommt Unterblätter statt Kopf- und Eingabezeilen, der Sitzplan-Editor ein kompakteres
Blatt mit der Bedienung hinter ⓘ. Dazu Behebungen nach einer externen Review von 2.8.0 in der Web App (Statusdatei) und
in der Leiste der App. Die Daten bleiben in Fassung 2.

### Added

- **Prüfung im echten Browser:** ein Fall in `sitzung_pruefen.py` für „Neue Statusdatei anlegen …“; der Fall des offenen
  Dateiwählers nimmt jetzt „Vorhandene Statusdatei wählen …“.

### Changed

- **Blatt „Lernende“ (⌘L):** Die gewählte Lerngruppe trägt in ihrer Listenzeile ein Zahnrad. Es öffnet „Einstellungen
  der Lerngruppe“ mit Bezeichnung, Zahl der Mitglieder und verknüpften Zeilen, „Zeilen wählen …“, „Zusammenführen mit
  …“, Archivieren oder Zurückholen und „Löschen …“; der Kopf über den Teilen entfällt. Im Teil „Mitteilungen“ legt „Neue
  Mitteilung …“ in einem Unterblatt an (Titel, Empfänger, „Rückmeldung bis“; der Tag ist der heutige). Ein Zahnrad neben
  der Auswahl öffnet „Einstellungen der Mitteilung“ mit Titel, Tag, „Rückmeldung bis“ und „Auch an …“ — „Fertig“ ändert
  alles in einem Schritt. „Rückmeldungsliste …“ steht rechts unter der Tabelle und erscheint mit der ersten Mitteilung
  der Gruppe. Das Blatt misst 980 × 820 Punkt wie ⌘K und endet auf kleinen Bildschirmen 40 Punkt über dem Dock.
- **Sitzplan-Editor:** 820 × 700 Punkt, auf kleinen Bildschirmen wie das Vorhaben-Blatt. Die Bedienung der Fläche steht
  hinter ⓘ neben „Namen neu eingeben …“, die Knöpfe heißen „+ Tisch“ und „+ Lehrertisch“. Das Namensfeld reicht bis kurz
  über den Fuß, über und unter der Fläche steht gleich viel Luft. Der Knopf im Datenschutzhinweis heißt immer
  „Verschlüsselung einrichten …“; nach einer Änderung übernimmt er sie zuerst, wie sein Tooltip sagt.
- **Web App, Statusdatei verbinden (Chrome, Edge):** Ohne verbundene Datei fragt die Diskette beim ersten Tipp:
  „Vorhandene Statusdatei wählen …“ (Öffnen-Dialog — die Web App liest, prüft und vereint, bevor sie schreibt) oder
  „Neue Statusdatei anlegen …“ (Sichern-Dialog). Bei einer unverschlüsselten Planung übernimmt sie beim Verbinden nur
  Einträge zu Vorhaben dieser Planung; trägt die Datei Einträge, aber keinen zu dieser Planung, wird sie abgewiesen und
  bleibt unverändert.
- **README:** „Curriculum“ statt „Lehrplan“; die Planung kommt auch über einen Wechseldatenträger (z. B. USB-Stick) aufs
  iPad; die Bilder der Tagesliste, der Lernendenverwaltung und des Sitzplans neu, als Bildschirmfotos der App.

### Fixed

- **Web App, vorhandene Statusdatei:** Chrome leerte eine im Sichern-Dialog gewählte vorhandene Datei, bevor die Web App
  sie prüfen konnte — auch eine versehentlich gewählte fremde. Eine vorhandene Datei wird jetzt über den Öffnen-Dialog
  verbunden.
- **Web App, Ausweich-Download:** Scheiterte das Teilen-Blatt, quittierte der Download den aktuellen Stand statt des
  beim Tipp festgehaltenen; eine Änderung dazwischen galt dann als gesichert. Jetzt gilt der festgehaltene Stand.
- **Leiste, vorsorglich:** Im Ablauf der Leiste konnte ein vorgemerkter älterer Stand einen sofort angewendeten neueren
  in der Anzeige überschreiben; von Hand ließ sich das nicht herbeiführen. Jetzt gewinnt stets der neuere.
- **Web App, Doppelklick:** Der zweite Klick eines Doppelklicks auf einen Knopf der Leiste schloss das eben geöffnete
  Blatt gleich wieder. Jetzt bleibt es offen; ein einfacher Klick daneben schließt es wie bisher.
- **Sitzplan-Editor:** „Verschlüsselung einrichten …“ übernimmt Änderungen zuerst — ließ sich der Sitzplan dabei nicht
  sichern, sagt es jetzt eine Warnung wie bei „Übernehmen“.

## [2.8.0 (95)] - 2026-11-09

Das Vorhaben-Blatt, die Einstellungen und das Blatt „Lernende, Klassen/Kurse und Fächer“ (⌘K) bekommen links eine
senkrechte Leiste; Erläuterungen stehen in der ganzen App im grauen Feld, nicht mehr darunter. Dazu Behebungen nach
einer externen Review von 2.7.1 in der Web App und im Prüfwerkzeug `sitzung_pruefen.py`. Die Daten bleiben in Fassung 2.

### Added

- **Prüfung im echten Browser:** drei neue Fälle in `sitzung_pruefen.py` — Dateiwähler und Teilen-Blatt als Schranke,
  Eingabe an der Schranke des Versiegelns; `--selbsttest` prüft den Ergebnis-Server ohne Browser mit rohen Anfragen.

### Changed

- **Vorhaben-Blatt mit Leiste:** Links stehen die sieben Einträge „Grundlegendes“, „Kommentar“, „Prüfung“, „Termin“,
  „Hausaufgabe“, „Material“ und „Links“, rechts der Inhalt des gewählten. Was ein Eintrag trägt, zeigt eine Plakette am
  Ende der Zeile. Zurück und Vorwärts (⌘[ und ⌘]) führen durch die zuletzt gewählten Einträge. Gewählt wird per Klick,
  mit ↑ und ↓ oder durch Tippen des Namens; blau hervorgehoben ist die Wahl nur, solange die Leiste den Fokus hat. Das
  Blatt misst 980 × 820 Punkt; „Material von 3ducation.org“ liegt als Bogen von 900 × 740 Punkt in drei Spalten darauf.
- **Einstellungen mit Leiste:** „Zeitraum“, „Sicherungskopie“, „Verschlüsselung“, „Updates“, „3ducation.org“ und
  „Stand“ als Einträge der Leiste; das Blatt öffnet immer mit „Zeitraum“ und misst 780 × 640 Punkt. Der Schalter für die
  Materialliste steht jetzt unter „Einstellungen → 3ducation.org“.
- **⌘K mit Leiste:** „Lernende“, „Klassen/Kurse“ und „Fachfarben“ als Einträge; das Blatt öffnet immer mit
  „Klassen/Kurse“, auch nach der Rückkehr aus „Lernende“ (⌘L) oder dem Sitzplan, und ist so groß wie das
  Vorhaben-Blatt.
- **Kleinere Bildschirme:** Vorhaben-Blatt, Material-Bogen, Einstellungen, ⌘K und „Verschlüsselung“ werden höchstens so
  hoch, dass sie 40 Punkt über dem Dock bzw. dem unteren Bildschirmrand enden; der Inhalt rollt, die Knöpfe unten bleiben
  sichtbar. Ist genug Platz, bleibt es bei den genannten Maßen. Das Blatt „Prüfungen“ misst höchstens 700 statt 760 Punkt.
- **Einheitliche Maße:** „Prüfungen“, „Ferien und unterrichtsfreie Zeiten“, „Heute anstehende Vorhaben“,
  „Verschlüsselung“ und der Bogen „Aus IServ importieren“ am Blatt „Lernende“ sind 744 Punkt breit (bisher 860, 720,
  760, 640 und 820) — so breit, wie die Kästen das Blatt ausfüllen, ohne breite leere Ränder. „Ferien“ misst wie
  „Prüfungen“ und „Heute“ höchstens 700 Punkt in der Höhe, „Verschlüsselung“ 640 wie die Einstellungen. In „Prüfungen“
  passen Termine und Sperrzeiträume in ihren Kasten; die Spalte „Bezeichnung“ der Sperrzeiträume ist breiter, „Tage“
  schmaler — „Ende vor Beginn“ steht dort in zwei Zeilen, eine vertippte Dauer über 999 Tage wird kleiner gesetzt statt
  abgeschnitten.
- **Erläuterungen im grauen Feld:** Jede Erläuterung steht im Kasten, auf den sie sich bezieht — als graue Unterzeile
  der Zeile, der sie gilt, sonst als eigene Zeile im Kasten; Warnungen in einer Form mit Warnzeichen. Die Wortlaute
  bleiben.

### Fixed

- **Web App, Sichern über die Diskette bei einem Wechsel der Planung:** Wurde während des Dateiwählers oder des
  Teilen-Blatts eine andere Planung geöffnet, konnte der Dateiwähler die für die erste Planung gewählte Datei an die
  neue binden und mit deren Status beschreiben, und das Teilen-Blatt meldete die neue Planung als gesichert. Jetzt
  verbindet und schreibt die Web App dann nichts, meldet nichts als gesichert und sagt: „Inzwischen ist eine andere
  Planung offen — bitte über die Diskette erneut sichern.“ Chrome leert eine im Sichern-Dialog gewählte Datei schon beim
  Wählen; ist sie danach leer, sagt die Meldung auch das und bittet, die vorige Planung wieder zu öffnen und erneut zu
  sichern.
- **Web App, Öffnen einer anderen Datei, während im Blatt noch getippt wird:** Kam das Blatt in zehn Runden nicht zur
  Ruhe, konnte das zuletzt Getippte nur im Feld stehen und beim Wechsel verloren gehen. Jetzt öffnet die Web App die neue
  Datei dann nicht, das Blatt bleibt offen, und die Meldung lautet: „Im Blatt wird noch geändert — bitte die Datei noch
  einmal öffnen.“
- **Prüfwerkzeug `sitzung_pruefen.py`:** Der Ergebnis-Server nahm für jeden Fall jedes Ergebnis an — gleich von wem, in
  beliebiger Länge und Form —, und ein späteres ersetzte ein früheres. Jetzt nimmt er nur Ergebnisse des eigenen Laufs in
  fester Form und begrenzter Länge an, das erste je Fall gilt; alles andere weist er mit Grund ab.

## [2.7.1 (94)] - 2026-11-07

Behebungen nach einer externen Review von 2.7.0, in der Web App und in der README. Die App ändert nur ihre Nummer; die
Daten bleiben in Fassung 2.

### Added

- **Prüfung im echten Browser:** `sitzung_pruefen.py` lässt den Wechsel der Planung in Headless-Chrome laufen — zehn
  Fälle mit Blatt, Fokus, Entpreller, Wiederaufnahme, verschlüsselter Planung, Text, der während des Merkens noch
  getippt wird, einem Blatt, das sich neu aufbaut, und ⌘S, während die neue Planung geladen wird — und gehört zum
  Prüflauf `pruefen.sh`, der dafür Google Chrome braucht. Die Fälle liefen auch in Safari im iOS-Simulator.

### Fixed

- **Web App, Haken und Kommentar beim Öffnen einer anderen Datei:** Wurde bei offenem Vorhaben-Blatt eine andere
  Planungsdatei geöffnet, etwa auf das Blatt gezogen, konnte ein eben getippter Kommentar im Status und im
  Gerätespeicher der neuen Planung landen, von einer verschlüsselten Planung zu einer Klartextdatei sogar im Klartext;
  in der eigenen Planung kam er nie an. Ebenso ein Haken, während die neue Planung noch geladen wurde. Ein Haken in
  einer verschlüsselten Planung, direkt vor dem Öffnen gesetzt, konnte verloren gehen. Jetzt merkt sich die Web App vor
  dem Wechsel auf dem Gerät, was im Blatt noch offen ist, auch was währenddessen noch getippt wird — für die bisherige
  Planung und unter ihrem Schlüssel; was danach noch aus dem alten Blatt oder Raster kommt, schreibt nichts mehr, und
  hätte es etwas geändert, sagt es eine Meldung. Lässt sich der Stand der bisherigen Planung auf dem Gerät nicht merken,
  öffnet die Web App die neue Datei nicht und bittet, erst über die Diskette zu sichern. Auch ⌘S oder die Diskette,
  genau im Augenblick des Öffnens betätigt, überschreiben einen auf dem Gerät gemerkten Stand nicht mehr.
- **README, Datenschutz:** Der Satz „Schülerdaten gelangen nie aufs iPad“ versprach zu viel. Jetzt steht dort: Die
  Lernendenverwaltung bleibt auf dem Mac; was in Titel, Beschreibung oder Kommentar eines Vorhabens steht — auch im
  Titel eines Termins —, gehört zur Planung und erscheint bei Verwendung der Web App auch auf dem iPad.

## [2.7.0 (93)] - 2026-11-07

Eine dritte Kennzeichnung für Vorhaben, „Vorbereitung“, eine Meldung bei Angaben, die diese Fassung nicht kennt, und
Behebungen nach einer externen Review von 2.6.1. Die Daten bleiben in Fassung 2.

### Added

- **Kennzeichnung „Vorbereitung“:** Ein Vorhaben lässt sich im Vorhaben-Blatt (zwischen „dringlich“ und „Korrektur“) oder
  im Rechtsklickmenü „Als Vorbereitung kennzeichnen“; „Nicht mehr als Vorbereitung führen“ löst es wieder. Die Kachel
  trägt einen gestrichelten blauen Rahmen und die umrandete Zeile „Vorbereitung“, im Stil der Korrektur; eine dringliche
  Vorbereitung behält den gelben Rahmen und die blaue Zeile. Tagesliste, Druck, Kurzanleitung, VoiceOver und die Web App
  führen die Kennzeichnung ebenso; Kopieren und das neue Schuljahr behalten sie wie die Korrektur.
- **Angaben einer neueren Fassung:** Trägt eine Planungsdatei an Vorhaben Angaben, die diese Fassung nicht kennt, sagt es
  die Meldung beim Öffnen und zählt die Vorhaben — etwa „Die Datei enthält Angaben einer neueren Fassung, die diese
  Fassung nicht kennt (3 Vorhaben); die App führt sie nicht weiter.“ Bei der Autosicherung heißt es „sie gehen beim
  nächsten Sichern verloren“, bei einer schon gesicherten Fassung „gesichert wurde sie ohne diese Angaben“. Die Web App
  meldet es beim Öffnen ebenso, ohne Nachsatz.

### Changed

- **Ein Vorhaben ist entweder Prüfung, Korrektur, Vorbereitung oder Termin.** Die übrigen Schalter und Menüpunkte sind
  dann gesperrt; die gesperrten Schalter im Vorhaben-Blatt sagen in ihrer Hilfe, warum — jetzt auch an Korrektur und
  Prüfung.
- **Lösen geht immer:** Korrektur, Prüfung und Termin lassen sich auch lösen, wenn eine fremde Datei sie nebeneinander
  stellt; bisher waren Schalter und Menüpunkt dann gesperrt.
- **Rechtsklickmenü der Kachel:** dringlich, Vorbereitung, Korrektur, Prüfung, Termin.

### Fixed

- **Web App, zwei Öffnungen kurz nacheinander:** Wurde eine zweite Datei geöffnet, während eine verschlüsselte Planung
  noch entsiegelt wurde, konnte die Web App die verschlüsselte Planung ohne ihren Schlüssel übernehmen; ihr Stand
  landete dann unverschlüsselt im Gerätespeicher. Jetzt bleiben Planung und Schlüssel ein Paar; eine Öffnung, die erst
  fertig wird, nachdem eine jüngere übernommen ist, wird verworfen und fragt nicht mehr nach der Passphrase.
- **Vorhaben-Blatt, Termin neben einem Merkmal:** Führte eine fremde Datei ein Vorhaben als Termin neben Prüfung oder
  Korrektur, nahm „Übernehmen“ ihm den Termin — still oder mit der Rückfrage, ihn zu löschen. Jetzt bleibt er.
- **Termin an der Kachel:** Haken und Titelfeld standen bei einem Termin eine Zeile zu hoch, auf der Zeile des Termins.
- **Prüfwerkzeug `tresor_pruefen.py`:** Das Hilfsprogramm, das es übersetzt, meldet eine abgewiesene Datei mit Text und
  fester Rückgabe, statt abzustürzen; jeder Absturz hinterließ bisher einen Absturzbericht.

### Bewusst so entschieden (E1073, E1048)

Eine externe Review von 2.6.1 nannte zwei Punkte, die so gewollt sind:

- **Lässt sich der Ordner der Autosicherung nicht lesen, nennt die Rückfrage zum endgültigen Löschen keine älteren
  Kopien.** Der Ordner ist der der Planung; lässt er sich nicht lesen, scheitert auch das Schreiben der Lernendendaten,
  und die Löschung kommt nicht zustande.
- **Nach einem Klick nehmen die Tabellen der Lernendenverwaltung alle Vormerkungen von AppKit an der Tabelle zurück.**
  Gemessen unter macOS 26 und 27 merkt AppKit dort ab dem Klick genau eine Wahl vor; die Messung wird je neuer
  macOS-Fassung wiederholt.

### Hinweis zu älteren Versionen

2.6.1 und früher kennen die Vorbereitung nicht. Eine Planung aus 2.7.0 öffnen sie ohne Meldung und lassen die
Kennzeichnung beim nächsten Sichern fallen; die Vorhaben selbst bleiben.

## [2.6.1 (92)] - 2026-11-06

Behebungen nach einer externen Review von 2.6.0. Die Daten bleiben in Fassung 2.

### Added

- **Ältere Kopien beim endgültigen Löschen:** Liegen Kopien aus der Umstellung auf 2.5.0 (`…-fassung1-…`) im Ordner der
  Autosicherung, sagt die Rückfrage beim endgültigen Löschen — einer Person, mehrerer Personen, einer Person in allen
  archivierten Schuljahren, eines Schuljahrs im Archiv, einer Lerngruppe, eines Anliegens (auch im Archiv) oder eines
  Sitzplans, auch mit seiner Klasse —, dass das Löschen sie nicht erreicht und wo sie liegen. Genannt werden nur Kopien,
  die das Gelöschte enthalten können. Ohne solche Kopien bleibt die Rückfrage, wie sie war.

### Changed

- **Rückmeldungsliste:** Unter den Mitteilungen wählt die Zeile „Die Liste nennt“ zwischen „nur Betroffene“ und
  „alle Mitglieder“; vorgegeben ist „nur Betroffene“ — wer von mindestens einer gewählten Mitteilung betroffen ist. Mit
  „alle Mitglieder“ steht die ganze Lerngruppe da wie bisher, wer nicht betroffen ist, mit Strich. Die Legende nennt den
  Strich nur, wenn er vorkommt. Steht in der Liste kein Name, gibt der Bogen nichts aus und sagt, warum.
- **Sitzplan ab dem 51. Tisch:** Neben der Zahl der Plätze steht „Es wird empfohlen, nicht mehr als 50 Tische zu
  platzieren.“ — auch beim Öffnen eines solchen Plans, VoiceOver sagt es an. Eine Grenze gibt es weiterhin nicht.
- **Meldungen in schmalen Bögen** am Blatt „Lernende“ stehen auf eigener Zeile über den Knöpfen; neben den Knöpfen
  waren sie auf zwei Wörter gekürzt.
- **Web App:** nur die Nummer.

### Fixed

- **Tabellen der Lernendenverwaltung:** Ändert sich die Folge der Zeilen im Augenblick eines Klicks auf eine von
  mehreren Gewählten, wählt die Tabelle die geklickte Person — bisher konnte die Zeilennummer eine andere treffen. Ist
  die geklickte Person nicht mehr da, bleibt die Auswahl.
- **Skripte unter einem deutschen Gebietsschema:** `beglaubigen.sh` und die übrigen Skripte lesen Variablen vor
  Anführungszeichen wie „…“ richtig; die Beglaubigung brach dort bisher ab.

### Bewusst so entschieden (E980, E982)

Eine externe Review von 2.6.0 nannte zwei Punkte erneut, die schon bei 2.5.0 entschieden waren — Entscheidungen, keine
Mängel:

- **Ein Termin, der in der Planung steht, schreibt beim Ändern Jahresdatei und Planung nacheinander, ohne Journal.**
  Endet die App genau zwischen beiden Schreibvorgängen, gleicht der nächste Start Titel, Tag und Uhrzeit des Termins an
  die Planung an. Ein Journal über zwei verschlüsselte Dateien wäre für ein Fenster von Millisekunden
  unverhältnismäßig; scheitert nur das Schreiben der Planung, warnt die App.
- **Ein Archiv aus 2.4.0 oder früher schreibt die App beim ersten Lesen auf dem Hauptstrang in Fassung 2 um.** Das
  geschieht einmal je Archiv und kostete in der Messung rund 90 ms je MB. Ein Umbau lohnt erst, wenn übliche Archive
  dabei spürbar stocken.

## [2.6.0 (91)] - 2026-11-05

Die Mitteilungen einer Lerngruppe erscheinen einzeln, mit wahlweiser Rückmeldefrist und wählbaren Adressaten; die
Eingabezeilen der Vereinbarungen und Maßnahmen sind zweizeilig, die Listen der Lerngruppen und Mitglieder Tabellen. Die
Daten bleiben in Fassung 2.

### Added

- **Rückmeldefrist an Mitteilungen:** Beim Anlegen und unter der Tabelle wahlweise „Rückmeldung bis“ mit Datum
  (vorgeschlagen in einer Woche). Eine verstrichene Frist steht orange, solange die Person offen ist — wie bei den
  Maßnahmen. Die Frist erscheint auch in „Offen: …“ unter „Alle Lernenden“, im Archiv („07.09.2026, Rückmeldung bis
  14.09.2026“) und im Spaltenkopf der Rückmeldungsliste („bis 14.09.2026“). Mitteilungen ohne Frist zeigen „—“.
- **Adressaten einer Mitteilung:** „an alle Mitglieder“ ist vorgegeben; „Einzelne …“ öffnet einen Bogen mit den aktiven
  Mitgliedern zum Ankreuzen — auch für eine einzelne Person. Betroffen ist, wer beim Anlegen gewählt ist: Wer später in die
  Lerngruppe kommt, ist nicht betroffen; „Auch an …“ nimmt von Hand auf, mit „Alle Mitglieder der Lerngruppe“ in einem
  Schritt. Nach dem Anlegen und beim Wechsel der Lerngruppe steht die Wahl wieder auf „an alle Mitglieder“.

### Changed

- **Mitteilungen einzeln:** Ein Auswahlfeld über der Tabelle wählt, welche Mitteilung die Tabelle zeigt und welche
  „Löschen …“ betrifft; beim Öffnen und nach dem Wechsel der Lerngruppe die zuletzt angelegte, nach ⌘Z oder ⇧⌘Z die
  zurückgekehrte. Die Tabelle hat die Spalten der Maßnahmen — Person, Mitteilung, Frist, Stand — und zeigt die
  Betroffenen, statt einer Spalte je Mitteilung für alle Mitglieder; „Person“ und „Stand“ ordnen per Kopfklick wie dort.
  Stand für mehrere, die Leiste einer Person, ↓/↑ nach ⌘A und „Rückmeldungsliste …“ bleiben; der Knopf steht jetzt in
  der Zeile über der Tabelle.
- **Eingabezeile „Neue Mitteilung“** in zwei Zeilen: oben Titel und „an …“, darunter „Rückmeldung bis“, Datum und
  „+ Anlegen“.
- **Vereinbarungen:** „Neue Vereinbarung“ steht in der Breite der Zeile neben „für“; „gültig bis einschließlich“, Datum
  und „+ Anlegen“ rücken in eine zweite Zeile. Ein langer Name in „für“ wird gekürzt, statt das Feld zu verdrängen.
- **Maßnahmen:** Die Eingabezeile ist zweizeilig wie bei den Vereinbarungen — ein langer Name in „für“ drückt das Feld
  und „+ Anlegen“ nicht mehr zusammen. Ob eine Frist verstrichen ist, entscheidet dieselbe Regel wie bei den
  Mitteilungen — am Tag des angezeigten Stands, wie bei den Vereinbarungen.
- **Tabellen der Lernendenverwaltung:** Alle zwölf — Lerngruppen, Mitglieder, „Alle Lernenden“, die Tabelle einer
  Mitteilung, Maßnahmen, Vereinbarungen, Anliegen einer Person und die Tabellen des Archivs — sind Tabellen von AppKit mit
  Zellen aus SwiftUI und sehen aus wie zuvor. Ein Klick auf eine von mehreren Gewählten wählt sofort genau sie; ein
  Doppelklick lässt danach nur sie gewählt. ⌘- und ⇧-Klick, ⌘A, ↓/↑, Aufziehen und VoiceOver wählen wie in jeder Tabelle
  von macOS.
- **Daten:** keine neue Fassung — Frist und Adressaten stehen in Feldern, die Fassung 2 schon trägt. 2.5.0 liest und
  schreibt eine Datei aus 2.6.0 ohne Verlust; die Frist einer Mitteilung zeigt es nicht an.
- **Prüfstand:** Die Fensterprobe der Lernenden schließt nach der Probe am Importbogen das Blatt „Lernende“ mit ⌘Z und ⎋,
  statt in der Rückfrage auf „Verwerfen“ zu klicken — dieser Klick brachte die Probe gelegentlich zum Absturz. Sie bedient
  die Auswahlfelder und Menüs der Lernendenverwaltung wie von Hand, mit einem Klick an ihren Platz — auch unter macOS 27,
  wo SwiftUI sie ohne eigene Steuerung aus AppKit zeichnet.
- **Web App:** nur die Nummer.

### Removed

- **„In die Mitteilung aufnehmen“** an einer nicht betroffenen Person — die Tabelle zeigt nur Betroffene; „Auch an …“
  unter der Tabelle nimmt auf, mit „Archivierte zeigen“ auch archivierte Mitglieder.

### Fixed

- **Auswahl geleert:** Unter „Alle Lernenden“ leerte ein Klick auf eine von mehreren gewählten Personen die ganze
  Auswahl (so schon in 2.5.0, unter macOS 26 und 27); jetzt wählt er genau diese Person, mit ihrer Leiste.
- **Maßnahmen und Vereinbarungen nach dem Wechsel der Lerngruppe:** „für“ steht auf einem Mitglied der neuen Lerngruppe.
  Bisher blieb dort eine Person der vorigen, und „Anlegen“ legte für sie an — der Eintrag erschien dann in der vorigen
  Lerngruppe.
- **Lerngruppen und Mitglieder im Blatt „Lernende“:** Die beiden Listen sind jetzt Tabellen wie die übrigen des Blatts.
  In großen Lerngruppen meldete macOS beim Schließen des Blatts eine interne Warnung, die künftig zum Abbruch der App
  führen soll. Aussehen und Bedienung bleiben.

## [2.5.0 (90)] - 2026-11-01

Die Obergrenzen für Personen je Lerngruppe, Anliegen und Termin und für die Tische je Sitzplan fallen; es bleiben
technische Grenzen mit Warnung. Lernendendaten und Sitzpläne liegen dafür in einer neuen Fassung; dazu Behebungen nach
einer externen Review der Änderungen seit 2.2.1.

### Changed

- **Keine Obergrenze der Personen:** Eine Lerngruppe, eine Mitteilung, eine Maßnahme, eine Vereinbarung und ein Termin
  nehmen jede Zahl von Personen auf — beim Eingeben, beim Import aus IServ, bei den Sammelgriffen, beim Zusammenführen
  und im Termin. Unter der Mitgliederliste steht „10 Mitglieder, dazu 2 archiviert“ statt „12 von 40 Plätzen“; die
  Menüs nennen keine Lerngruppe mehr „(voll)“. Es bleibt die Grenze des Schuljahrs: 2 000 Personen, archivierte
  eingeschlossen.
- **Keine Obergrenze der Tische:** Ein Sitzplan nimmt jede Zahl von Tischen — beim Eingeben der Namen, aus der
  Lerngruppe und mit „Tisch hinzufügen“. Mehr als 40 Tische belegen zuerst die Gänge, dann den oberen Rand; was das
  Raster dann nicht mehr fasst, liegt übereinander oben links und lässt sich von dort verschieben. Die Unterzeile
  nennt „‹n› Plätze · Lehrertisch“.
- **Technische Grenzen mit Warnung:** Ab 1 800 Personen steht vor der Eintrags-, Import- und Einlesemeldung „Die
  Lernendenverwaltung umfasst jetzt 1 801 Personen — höchstens 2 000 je Schuljahr.“; Lernendendaten (16 MB) und
  Sitzpläne (1 MB) warnen ab 90 % einmal je Sitzung, das Archiv (128 MB) nach dem Jahreswechsel. Wird eine Grenze
  überschritten, nennt die App den Grund — etwa „… wären mit 16,1 MB größer als die Grenze von 16 MB“ — und schreibt
  nicht.
- **Neue Fassung der Daten:** Jahresdatei, Archiv und Sitzpläne tragen die Fassung 2. Beim ersten Lesen einer Datei
  aus 2.4.0 oder früher schreibt die App sie um; vorher legt sie das Original als `lernende-fassung1-…`,
  `archiv-fassung1-…` bzw. `sitzplaene-fassung1-<Stempel>.json` neben die Planung, und eine Meldung nennt die Kopie.
  Versionen bis 2.4.0 lesen die Fassung 2 nicht; sie sperren die Lernenden und lassen die Dateien unangetastet.
- **Hinweis „Bitte bei Version 2.5.0 oder höher bleiben“** (statt „Bitte bei Version 2 bleiben“): einmal beim ersten
  Start mit 2.5.0 — nach einem Update von 2.0.0 bis 2.4.0 mit drei Absätzen, nach einem Update von früher oder einer
  Neuinstallation mit vier; ohne Anleitung zum Rückweg.
- **Zählzeile** im Blatt „Lernende“, in ⌘K und in der Einlesemeldung mit Tausenderabstand, etwa „1 999 Personen in 2
  Lerngruppen“.
- **Schneller bei vielen Namen:** die Vorschau von „Namen eingeben …“, der Abgleich beim Import aus IServ und „Stand
  für mehrere“ bei den Mitteilungen.
- **Löschfragen im Archiv:** „Das geschieht gleich nach dieser Frage, unabhängig von „Übernehmen“, und lässt sich
  nicht widerrufen.“ statt „Das gilt sofort, …“.
- **Material:** Ablagefläche, „Datei wählen …“ und „Ordner wählen …“ im Vorhaben-Blatt und das Ablegen auf eine Kachel
  im Raster legen den dauerhaften Zugriff erst für verknüpfte Dateien an — nicht mehr vorab und nicht für die über der
  Grenze; eine schon verknüpfte Datei, erneut gezogen oder gewählt, frischt ihn auf. Fehlt er, sagt die App es; im
  Blatt steht dann ein fremder Ort zuerst und der Zugriff kurz („Für ein Material fehlt der dauerhafte Zugriff.“).
- **Prüfstand:** `runde.py` beendet eine Probe über der Frist selbst, ohne `pkill -f`.
- **Web App:** nur die Nummer.

### Fixed

- **Ziehen aufs Raster:** Ein fremdes Programm, das Daten mit dem Typ der Vorhaben zog, verschob eine Kachel; jetzt
  wird es abgewiesen wie ein Ziehen ohne Datei und Link.
- **Dauerhafter Zugriff auf Material:** Ließ er sich für eine verknüpfte Datei nicht sichern, fragte die App erst nach
  einem Neustart beim Öffnen danach. Jetzt sagt sie es gleich: „„a.pdf“ ist verknüpft, der dauerhafte Zugriff ließ
  sich aber nicht sichern — nach einem Neustart fragt die App beim Öffnen danach.“

## [2.4.0 (89)] - 2026-10-31

Das Archiv der Lernendenverwaltung wird bei einer bestätigten Löschung und vor „Verschlüsselung aufheben …“ abseits
des Hauptstrangs gelesen; Dateinamen mit Leerraum am Ende bleiben beim Ablegen und bei der Dateiwahl unverkürzt.

### Changed

- **Löschen im Archiv:** Eine bestätigte Löschung im Archiv — ein Schuljahr, eine Person in allen archivierten
  Schuljahren, ein Anliegen — liest das Archiv abseits des Hauptstrangs; die App bleibt dabei bedienbar. Bei einem
  Archiv von 100 MB (üblich sind nach zehn Jahren rund 8 MB) stockte sie fürs Lesen bisher rund 2 Sekunden, jetzt im
  üblichen Ablauf höchstens einige Hundertstel; nur in Rückfällen — Archiv oder Schlüssel änderten sich beim Lesen, sie
  wartete ein zweites Mal hinter einer Rückfrage, die App wird beendet — liest sie wie bisher auf dem Hauptstrang.
  Geschrieben wird wie bisher auf dem Hauptstrang, bei 100 MB rund 8 Sekunden. Die Löschung geschieht, sobald die
  Rückfrage zu ist und das Archiv gelesen ist, spätestens beim Beenden; endet die App vorher ohne Beenden (Absturz,
  Stromausfall), unterbleibt sie. Steht nach dem Lesen eine andere Rückfrage offen oder blendet ein Alert noch aus,
  wartet sie dahinter und liest danach neu.
- **„Verschlüsselung aufheben …“:** Die Prüfung des Archivs vor der Frage liest abseits des Hauptstrangs; der Knopf
  ist solange gesperrt. Geht das Blatt vorher zu, entfällt die Frage.
- **Meldungen in ⌘K:** „Lernende, Klassen/Kurse und Fächer“ zeigt seine Meldungen selbst, unten im Fuß, wie „Lernende“
  und das Vorhaben-Blatt; liegt der Bogen „Farbe wählen“ darauf, zeigt er sie. Bisher standen sie in der Kapsel des
  Hauptfensters, bei kleinem Fenster unter dem Blatt.
- **Prüfstand:** Die Probe der Lernendenverwaltung (Lauf 31) führt ihre Schritte als eigene Funktionen; ihr
  Übersetzen braucht rund 2 statt 71 GB Speicher.
- **Web App:** nur die Nummer.

### Fixed

- **Dateinamen mit Leerzeichen am Ende:** Ein Name wie „Bericht.pdf “ verlor beim Ablegen (im Blatt und auf der Kachel),
  bei „Datei wählen …“ und „Ordner wählen …“ und bei der Verwaltungsdatei, dem Curriculum oder der externen
  Leistungsdokumentation einer Zeile das Leerzeichen, ebenso ein gerades Anführungszeichen (" oder ') am Ende; der
  Verweis zeigte auf eine Datei, die es nicht gibt, und das Öffnen endete in einer Rückfrage zum Zugriff, die nicht
  half. Jetzt bleibt der Pfad unverkürzt; der angezeigte Titel bleibt zugeschnitten. Ein so verknüpftes Material aus
  2.3.0 oder früher einmal neu ablegen und den alten Eintrag entfernen, eine Datei einer Zeile mit
  „Andere Datei wählen …“ neu wählen.
- **Datei einer Zeile mit Steuer- oder Richtungszeichen im Pfad:** Beim nächsten Öffnen fiel das Zeichen fort, und der
  Verweis zeigte ins Leere. Jetzt nimmt die App so eine Datei nicht an und sagt es — mit der Art der Datei und, steht
  das Zeichen in einem Ordner, mit dessen Namen; Datei oder Ordner im Finder umbenennen und neu wählen.

## [2.3.0 (88)] - 2026-10-31

Ablegen von Dateien und Links auf ein Vorhaben im Raster und ein Stand für mehrere Gewählte bei den Mitteilungen.

### Added

- **Ablegen auf ein Vorhaben:** Dateien und Ordner aus dem Finder, Anhänge aus Mail und Links aus dem Browser lassen
  sich auf eine Kachel im Raster ziehen — Dateien und Ordner kommen nach „Material“, http- und https-Adressen nach
  „Links“, in einem Schritt, den ⌘Z zurücknimmt. Die Zielkachel trägt beim Ziehen einen Ring; ein „+“ zeigt sich nur
  über einer Kachel, nicht daneben, nicht in einer leeren Zelle und nicht, solange ein Blatt offen ist. Es gelten die
  Grenzen des Blatts, schon Verknüpftes kommt nicht doppelt; die Meldung nennt das Vorhaben mit Zeile und Woche, etwa
  „„Photosynthese“ (5a Biologie · KW 35): 1 Material verknüpft.“ Abgelegt wird nur auf die Kachel unter dem Zeiger,
  gleich, was angewählt ist; die Kachel nimmt kein Dateiversprechen an (eine Datei, die die andere App erst beim
  Ablegen schreibt), wie das Blatt.
- **Stand für mehrere bei den Mitteilungen:** Die Rücklaufliste wählt mehrere mit ⌘- oder ⇧-Klick auf den Namen und
  mit ⌘A; ab zwei Gewählten steht unter ihr „3 gewählt“ mit dem Menü „Stand für „…““ — offen, erledigt oder abgelehnt
  für alle in einem Schritt, der nach der Zahl derer heißt, deren Rücklauf sich ändert („Rücklauf von 2 Personen
  ändern“). Bei erledigt oder abgelehnt bekommt den heutigen Tag, wer noch keinen hatte; ein eingetragener Tag bleibt.
  Bei offen ohne Notiz geht der Rücklauf samt Tag weg, wie bei einer Person. Einen Haken trägt das Menü nur, wenn alle
  betroffenen, aktiven Gewählten denselben Stand haben. Wen die Mitteilung nicht betrifft oder wer archiviert ist,
  bleibt unverändert, ein Hinweis nennt die Zahl; ist niemand Betroffenes und Aktives gewählt, ist das Menü gesperrt.

### Changed

- **Material aus fremden Orten:** Liegt eine Datei im Ordner einer anderen App (etwa ein Anhang im Download-Ordner von
  Mail) oder im temporären Ordner, den macOS je Benutzer führt (`/var/folders`), warnt die App beim Verknüpfen — im
  Blatt wie auf der Kachel —, dass sie dort verschwinden kann, und rät, sie zuerst im Finder zu sichern.
- **Tour:** Die Karte „Die Kacheln“ nennt das Ablegen.
- **Web App:** nur die Nummer.

### Fixed

- **Raster:** Verließ das Verschieben einer Kachel die Fläche oder endete es mit ⎋, blieb die Hervorhebung stehen —
  jetzt räumt das Raster sie auf, ebenso beim Ablegen.
- **Lernende:** Nach ⌘A leerten ↓ und ↑ unter „Alle Lernenden“ die Auswahl; jetzt wählt ↓ die letzte und ↑ die
  vorletzte Zeile, wie in den Mitgliedern — ebenso in der Rücklaufliste der Mitteilungen.

## [2.2.2 (87)] - 2026-10-28

Behebungen nach zwei externen Reviews von 2.2.1 und die Wahl, beim endgültigen Löschen einer Person ihre
Tische mit zu entfernen.

### Added

- **Tische beim Löschen mit entfernen:** Ist an eine Person, die endgültig gelöscht wird, ein Tisch im Sitzplan
  gebunden, bietet die Rückfrage neben „Löschen“ den Knopf „Löschen und Tisch entfernen“ bzw. „Löschen und Tische
  entfernen“; er nimmt zusätzlich die gebundenen Tische aus dem Sitzplan, wirksam mit „Übernehmen“. Die übrigen Tische
  behalten Platz, Name und Bindung, die Lücke bleibt; ⌘Z im Blatt nimmt beides zurück. Der Knopf zum Bestätigen heißt
  in beiden Rückfragen (eine Person, mehrere) jetzt „Löschen“ und steht oben; keiner der beiden roten Knöpfe liegt
  auf ⏎. Liegen die Tische in mehreren Sitzplänen, sagt die Rückfrage „in den Sitzplänen“.

### Changed

- **Kennwort des Sitzplan-PDFs:** dieselbe Regel wie bei der Rückmeldungsliste — mindestens 12, höchstens 32 Zeichen,
  nur ASCII, nicht nur Leerraum, keine Steuerzeichen; ein Hinweis unter den Feldern nennt die Grenzen. Geschrieben wird
  das PDF erst, wenn eine Nachprüfung am Ergebnis trägt (verschlüsselt mit AES-128, zu ohne Kennwort, offen mit genau
  diesem); sonst sagt eine Meldung, warum kein PDF entstand.
- **Import aus IServ:** Bleibt in der Datei ein Anführungszeichen bis zum Ende offen oder schließt es erst in einer
  späteren Zeile, importiert der Bogen nichts und nennt die Zeile; der Bogen zerlegt eine große Datei nur noch einmal
  statt bei jedem Neuzeichnen, auch die Vorschau rechnet ihre Bilanz einmal je Einstellung.
- **Externe Leistungsdokumentation:** So heißt sie jetzt auch in Hilfen, Dialogtiteln, Schritten, ⌘K, VoiceOver und der
  Tour; das Angebot in der Kurszelle bleibt „+ Leistungsdokumentation“.
- **Termine:** Der Fuß im Bogen sagt, dass ein Name im Titel auch in der Planung und in der Web App steht.
- **Web App:** nur die Nummer; sieben ihrer Prüfskripte und die Kommentare in ihrem Skript nennen sie jetzt durchgehend
  „Web App“.

### Fixed

- **CSV-Export der Lernenden:** Ein Feld, das mit „=“, „+“, „-“, „@“, Tab oder Wagenrücklauf (CR) beginnt, bekommt ein
  Hochkomma vorangestellt — Tabellenprogramme wie Excel und Numbers rechnen es dann nicht als Formel.
- **Sitzplan-PDF:** Ein Kennwort mit einem Steuerzeichen (etwa einer NUL) wird abgewiesen — an einer NUL hätte Core
  Graphics es gekürzt.
- **Termine:** Ändert „Übernehmen“ im Blatt „Lernende“ die Planung, wird sie sofort gesichert — ein Absturz in der
  Pause davor ließ sonst eine neue Jahresdatei neben einer alten Planung zurück. Ebenso, wenn ein Termin mit seinem
  Vorhaben geht, zurückkommt oder neu entsteht (etwa Entfernen, Ausschneiden, „Als Termin führen“, ⌘Z): Sonst stand
  nach einem Absturz das Vorhaben ohne seinen Termin im Raster oder der Termin ohne sein Vorhaben in der
  Lernendenverwaltung.
- **Ablage:** Auch die Prüfung einer Nebendatei liest gebunden — an einer benannten Pipe unter ihrem Namen wartet sie
  nicht mehr.
- **Prüfwerk:** Das Inventar verlangt jeden gedeckten Ordner und meldet eine gescheiterte Aufzählung; eine neue Regel
  hält fest, dass die Ablage nur gebunden liest.

## [2.2.1 (86)] - 2026-10-26

Lernendenverwaltung, Wochentag, externe Leistungsdokumentation und neue Tour.

### Added

- **Archiv des laufenden Schuljahrs:** Im Teil „Archiv“ steht oben das laufende Schuljahr mit seinen archivierten
  Personen und Lerngruppen — Lerngruppen mit Zahl der Mitglieder und Tag der Archivierung —, je mit „Zurückholen“
  (ein Schritt, gesichert mit „Übernehmen“).
- **Vereinbarungen:** ein vierter Teil der Lerngruppe und „Vereinbarung …“ unter „Alle Lernenden“; Stand je Person
  gültig oder ungültig, auf Wunsch „gültig bis einschließlich“ eines Tages, danach abgeleitet ungültig, ohne etwas
  zu schreiben. Eine Vereinbarung ist kein offenes Anliegen; beim Schuljahreswechsel kommt eine geltende mit. In der
  Lerngruppe steht der Stand in der Spalte als kompaktes Menü wie bei den Mitteilungen, die Leiste hat drei Zeilen mit
  ungekürzten Knöpfen, „Auch für …“ bietet „Alle Mitglieder der Lerngruppe“ (die Aktiven, ein Schritt); unter „Alle
  Lernenden“ nennt eine Zeile „Vereinbarungen: …“ alle der Person mit Lerngruppe und Stand.
- **Mehrere zugleich:** Mehrfachauswahl in der Mitgliederliste und in „Alle Lernenden“ (⌘-Klick, ⇧-Klick, ⌘A) mit
  Sammelleiste: „Auch aufnehmen in“, „Umziehen nach“, „Aus der Lerngruppe nehmen“, „Archivieren“, „Endgültig
  löschen …“ — ganz oder gar nicht, je ein Schritt mit Zahl („3 Personen umziehen“).
- **Wochentag im Kachelmenü:** Rechtsklick auf die Kachel → „Wochentag“ → „Mo.“ … „Fr.“, die Unterrichtstage der
  Zeile halbfett; ein Termin wechselt seinen Tag nur, eine Prüfung zieht ihren Termin mit. Die Bedienungshilfen bekommen
  den ganzen Tag („Montag“).
- **Externe Leistungsdokumentation:** eine vierte Verwaltungszeile in der Kurszelle und in ⌘K, auf jeder Zeile;
  die Datei merkt sich nur den Pfad, eine Planung ohne bleibt Byte für Byte, wie sie war.

### Changed

- **Schuljahreswechsel:** Je Lerngruppe legt das Kästchen „mit Mitgliedern“ fest, ob sie mit Personen kommt —
  vorbelegt bei einer Klassenstufe im Namen. Termine kommen beim echten Wechsel nach ihrem Datum mit (ab dem neuen
  Schuljahr, auch stattgefundene), bei „Andere Planung öffnen“, „Früheres Schuljahr öffnen“ und „Neue Planung“ im
  laufenden Schuljahr nur offene. Der Fuß der Blätter sagt es.
- **Tour:** bis zu zehn kürzere Karten, von links nach rechts durch die Werkzeugleiste, durch eine Zelle des Rasters
  bis zur Kurszelle.
- **Wortlaute:** unpersönlich, ohne Anrede (etwa „Zugriff auf die eigenen Ordner“).
- **Menü „Bearbeiten“:** Steht ein Bogen über dem Blatt „Lernende“, nennt es keinen Schritt.
- **Archiv:** ohne Kürzel ⌘⌫ zum Löschen.
- **Meldungen in Blättern:** „Lernende“ samt Bögen und das Vorhaben-Blatt zeigen ihre Meldung links im Fuß neben
  „Abbrechen“/„Übernehmen“ statt über dem Inhalt — nur die jüngste, höchstens zwei Zeilen; die Knöpfe bleiben frei.

### Fixed

- Das Vorhaben-Blatt schließt nach „Als Termin führen …“ oder „Hausaufgabe hinzufügen …“ ohne weitere Eingabe mit
  ⎋ ohne Rückfrage; weist es „Übernehmen“ ab, wechselt es auch bei der Grenze der Anliegen auf „Termin“.
- ⌘Z unter einem offenen Bogen am Blatt „Lernende“ nimmt nichts mehr zurück (nur ein Ton).
- Wird beim ersten Start nach „Überspringen“ in „Neue Planung“ eine Datei geöffnet, wartet ihre Meldung — auch eine
  Warnung über Verlorenes — hinter der Ersteinrichtung, die gleich danach kommt; das Blatt nennt den Verlust sofort.
- Die Werkzeugleiste springt während der Tour bei mittlerer Fensterbreite nicht mehr mit jeder Karte zwischen zwei Lagen.

## [2.2.0 (85)] - 2026-10-26

Vorhaben-Blatt mit Abschnitten und Rückmeldungslisten.

### Added

- **Rückmeldungsliste:** Im Teil „Mitteilungen“ einer Lerngruppe steht rechts in der Zeile „Neue Mitteilung“
  der Knopf „Rückmeldungsliste …“ (gesperrt, solange die Lerngruppe keine Mitteilung hat). Der Bogen nimmt
  gewählte Mitteilungen — nichts ist vorgewählt — und gibt sie als Liste aus: je Mitteilung eine Spalte mit
  allen Rückläufen und ihrem Stand, die Notizen im Anhang, auf DIN A4 quer. „Als PDF sichern (verschlüsselt) …“
  schreibt das PDF nur verschlüsselt (AES-128) mit einem zweimal getippten Kennwort; der Bogen sagt, dass der
  Knopf erst dann wählbar ist. „Drucken …“ geht nur an einen Drucker — die PDF-Wege des Druckdialogs weist die
  App ab und sagt es. Wer betroffen, aber nicht mehr Mitglied ist, steht unter der Zwischenzeile „nicht mehr in
  der Lerngruppe“; sie steht nie allein am Fuß einer Seite und oben auf jeder Folgeseite, die mit solchen
  Personen beginnt. Der Dateiname nennt die Lerngruppe und den Tag.
- **Planung übernehmen:** Ein Mac ohne Planung und ohne Verschlüsselung öffnet eine versiegelte Planung über das
  Blatt „Planung übernehmen“ — mit ihrer Passphrase oder ihrem Wiederherstellungsschlüssel werden ihre Schlüssel
  die der Ablage; nie Klartext auf der Platte. Auch aus Frage 1 der Ersteinrichtung („Planung öffnen …“).

### Changed

- **Vorhaben-Blatt:** so groß wie das Blatt „Lernende“, oben eine Leiste mit sieben gleich breiten Teilen —
  Grundlegendes, Kommentar, Prüfung, Termin, Hausaufgabe, Material, Links (Materialien von 3ducation.org unter
  „Links“). Der Inhalt nutzt die volle Breite; Kennzeichen an der Leiste zeigen, wo etwas eingetragen ist; weist
  „Übernehmen“ etwas ab, öffnet das Blatt den Teil, der es betrifft. „Hausaufgabe hinzufügen …“ im Kachelmenü
  öffnet den Teil „Hausaufgabe“.
- **Rücklaufliste:** Die Spalten der Mitteilungen sind fest breit; ihr Kopf nennt den Tag vorn
  („07.09. · Elternbrief Wandertag“).
- **Öffnen- und Sichern-Dialoge an einem Blatt** stehen nicht mehr weit über das Blatt hinaus: höchstens so breit
  wie das Blatt, nie schmaler als ihre Mindestbreite.
- **Herkunftszeile:** überall nur „Erstellt mit Claude Code“.

### Fixed

- **Termin ohne offene Lernendenverwaltung:** Im Vorhaben-Blatt ließ sich „Als Termin führen“ bei einem bestehenden
  Termin aus-, aber nicht wieder einschalten; jetzt geht beides, und „Übernehmen“ behält den Termin.
- **Planung aus der Ersteinrichtung:** Wird in Frage 1 eine Planung im Klartext geöffnet, erscheint ihre Meldung —
  auch eine Warnung über Verlorenes — nach dem Blatt, statt unbemerkt darunter zu vergehen.

## [2.1.0 (84)] - 2026-10-26

Erweiterung der Lernendenverwaltung.

### Added

- **Lernende aus IServ beim Anlegen:** Das Blatt „Neue Planung“ hat einen
  Abschnitt „Lernende“ mit „Aus IServ importieren …“ (nur mit
  Verschlüsselung). Die Klassen der Datei kommen als Zeilen ins Feld;
  geschrieben wird erst mit „Planung anlegen“ — die Lernendenverwaltung
  entsteht dabei verschlüsselt, nie im Klartext, und neue Lerngruppen sind an
  die Zeilen gleichen Namens gebunden.
- **Ersteinrichtung:** Ohne Planung fragt die App vor „Neue Planung“ zuerst
  nach der Verschlüsselung (Frage 1 von 4). „Planung anlegen“ schaltet sie mit
  der neuen Planung ein; „Überspringen“ legt die Planung im Klartext an.
- **Blatt „Lernende“:** Suche über Nachname, Vorname und Rufname (⌘F);
  Ordnung per Klick auf den Spaltenkopf in den Tabellen des Blatts, auch im
  Archiv;
  ein Filter der Lerngruppen; in der Personenzeile ein Menü „Lerngruppen“
  mit Häkchen und „Umziehen nach“; der Zusatz „auch in …“ in der
  Mitgliederliste; eine Meldungszeile am unteren Rand des Blatts.
- **Mehrere Lerngruppen je Zeile:** Eine Zeile kann mehreren Lerngruppen
  zugeordnet sein und eine Lerngruppe mehreren Zeilen. Der Kopf der
  Lerngruppe nennt ihre Zeilen; „Zeilen wählen …“ ordnet sie zu (höchstens
  20), „Zusammenführen mit …“ legt zwei Lerngruppen zusammen — Mitglieder,
  Zeilen und Anliegen gehen mit, die andere wird archiviert. Ist eine
  Unterrichtszeile mit mehreren verknüpft, legt die Kurszelle die eine für den
  Sitzplan fest: Eine Lerngruppe mit dem Namen der Zeile bleibt oder wird
  verknüpft, sonst entsteht eine neue.
- **Bogen „Lerngruppen zuordnen“** an den Blättern „Neue Planung“ und „Neues
  Schuljahr öffnen“ (⌘O): links die Lerngruppen, rechts die Zeilen; zugeordnet
  wird über ein Menü mit Häkchen oder durch Ziehen einer Lerngruppe auf eine
  Zeile, „Vorschlag wiederherstellen“ stellt den Vorschlag wieder her. Ins
  neue Schuljahr kommt mit, wer eine Zeile trägt oder im Import erkannt ist;
  die übrigen Lerngruppen werden archiviert. Vertretungen tragen nie eine
  Lerngruppe.
- **⌘K** heißt „Lernende, Klassen/Kurse und Fächer“ und beginnt mit einem
  Abschnitt „Lernende“; nach dem Blatt „Lernende“ steht ⌘K wieder. Am
  Personen-Symbol einer Zeile je verknüpfter Lerngruppe „Lernende …“ und
  „Bindung lösen“, dazu „An eine Lerngruppe binden“ und „Lerngruppe aus der
  Zeile anlegen“.
- **Import (⌘L):** „Neue Lerngruppen an gleichnamige Zeilen binden“ bei „Je
  Klasse“. Der Bogen nennt alle Fehlenden und wie viele davon noch in einer
  anderen Lerngruppe stehen; „Fehlende archivieren“ und „Fehlende aus der
  Lerngruppe nehmen“ sind getrennt.

### Changed

- **Lerngruppen ohne Fach:** Eine Lerngruppe heißt wie ihre Klasse oder ihr
  Kurs (etwa „6a“); das Fach kommt allein über die Zeile („6a · Biologie“).
  Ein Fach aus einer älteren Jahresdatei wird beim Lesen geleert.
- **„Übernehmen“ im Blatt „Lernende“:** Wer eine Lerngruppe verlassen hat,
  dessen Tisch geht aus den Sitzplänen der gebundenen Zeilen, mit einer
  Warnung; gebundene Tische folgen einer Namensänderung, ein von Hand
  geänderter Tischname bleibt. Die Frage beim Beenden nennt diese Folgen.
- **Wortlaute:** Kein sichtbarer Satz beginnt mit „Sie“ oder „Ihr“; nach
  einem Doppelpunkt beginnt ein ganzer Satz groß. Die Rückfrage beim
  CSV-Export ist neu gefasst.
- **Prüfwerk:** Die Zeitgeber der App laufen über einen gemeinsamen
  Taktgeber; die Prüfungen rücken die Zeit über eine Stelluhr vor, statt auf
  Fristen zu warten, und jeder volle Prüflauf fährt die Suite zusätzlich
  gestaucht und gedehnt. Bei einem ✗ stehen die Befundzeilen im Vermerk. Die
  Prüfstandsrunde hat 43 Läufe (neu: die Dialogprobe verschlüsselt ohne
  Jahresdatei); die Dialogprobe prüft die Bögen „Lerngruppen zuordnen“ und
  „Zeilen wählen“.

## [2.0.3 (83)] - 2026-10-26

Behebungen nach 2.0.2 (E449–E475).

### Fixed

- **VoiceOver:** Neue Meldungen werden angesagt — mehrere einer Änderung in
  einer Ansage, in ihrer Reihenfolge, Warnungen mit „Warnung:“ davor —, sobald
  der Fokus ruht: auch nach einem Dialog, beim Aktivieren aus dem Finder und
  beim Start. Bisher hörte VoiceOver von mehreren Meldungen nur die letzte, und
  das Objekt unter dem Mauszeiger oder der Fenstertitel übertönte die Ansage.
- **„Als PDF sichern …“ im Sitzplan** fragt bei eingeschalteter
  Verschlüsselung nicht mehr vorab; der Kennwortschutz bleibt vorgewählt.
- **Ein zweiter Dialog am selben Blatt:** PDF und Druck des Sitzplans geben
  den Systemton und tun nichts, solange am Blatt schon ein Bogen hängt.
  Dialoge aus einem Blatt hängen nichts an ein Blatt, das nach kurzer Frist
  noch belegt ist (mit Ton); ein verwaistes Zusatzfenster bleibt nicht mehr
  stehen.
- **„Übernehmen“ im Blatt „Lernende“** trägt eine getippte, noch nicht
  eingetragene Namensliste ein und übernimmt dann, statt zu fragen, ob sie
  verworfen werden soll. Mit einer fehlerhaften Zeile bleibt das Blatt offen,
  eine Warnung nennt die Zeile; ist die Liste verdeckt, holt „Übernehmen“ sie
  nur nach vorn, mit einem Hinweis — eingetragen wird beim nächsten
  „Übernehmen“.
- **„Trotzdem beenden“:** Scheitert dabei eine eben bestätigte Löschung im
  Archiv, bleibt die App mit ihrer Warnung, und das nächste Beenden fragt
  wieder — bisher ging die Warnung mit der App.
- **Lesen mit Verlust oder ersetzten Kennungen:** Jahresdatei, Archiv und
  Sitzpläne bewahren das Original als Kopie und werden einmal geschrieben,
  mit einer Meldung — bisher legte jeder Start (außer bei ersetzten Kennungen
  der Jahresdatei, 2.0.2) eine neue Kopie an und warnte erneut, und eine
  Löschung im Archiv konnte ins Leere gehen. Die Planung
  ebenso, wenn das Lesen Kennungen ersetzte: Sitzpläne an Klassen mit
  ersetzter Kennung fielen sonst beim nächsten Start aus der Planung.
- **Löschung im Archiv ohne Ziel:** Findet eine bestätigte Löschung ihren
  Eintrag nicht mehr, wird nichts geschrieben, und eine Warnung sagt es.

### Changed

- **Archiv:** Eine Löschung entschlüsselt das Archiv einmal weniger.
- **Prüfwerk:** Die Dialogprobe prüft am Sitzplan einen zweiten Dialog bei
  hängendem Bogen und am Klassen-Blatt einen Dialog aus der Antwort auf eine
  Rückfrage; ruft sie das Netz direkt auf und ist dabei nicht vorn, endet
  dieser Schritt sofort mit Befund. Die Lernendenprobe prüft „Übernehmen“ mit
  getippter, fehlerhafter und verdeckter Namensliste.

## [2.0.2 (82)] - 2026-10-26

Behebungen nach 2.0.1 (E413–E446).

### Fixed

- **Rückfragen hinter Blättern:** Eine Frage, deren Ort gerade nicht zu sehen
  ist, stand bisher unsichtbar — sie sperrte das Menü still und hielt
  bestätigte Handlungen fest. Jetzt wartet sie, solange ein Bogen über ihrem
  Blatt liegt oder das Blatt erst kommt; ist ihr Ort fort (ihr Blatt oder Bogen
  ist zu, oder ein Blatt liegt über der Hauptfläche), entfällt sie — eine neue
  gleich mit Ton —, und ein Hinweis kommt, wenn nichts mehr offen ist.
- **Antworten, die die Fläche umbauen:** Was eine Antwort umbaut — die
  Hauptfläche oder ein Blatt —, geschieht erst, wenn die Rückfrage zu ist;
  bisher schloss das System die Rückfrage mitten im Umbau. Das gilt auch für
  die eigenen Rückfragen des Vorhaben-Blatts und des Sitzplan-Editors. In der
  kurzen Lücke bis dahin prallen Tasten, Klicks, Befehle und das Beenden ab,
  mit Ton.
- **„Trotzdem beenden“:** Wird das Beenden danach doch abgelehnt, fragt das
  nächste wieder — bisher beendete jedes spätere ⌘Q ohne Frage, obwohl die
  Sicherung weiter scheiterte.
- **Beenden per AppleScript bei offenem Blatt:** Das Skript erfährt, ob die App
  endete oder warum das Beenden abgelehnt wurde; bisher meldete es Gelingen,
  bevor die Blätter zu waren.
- **„Übernehmen“ beim Beenden** nimmt den Stand des Blatts „Lernende“ zur Zeit
  der Antwort, nicht der Frage; ist dann nichts mehr geändert, wird nichts
  geschrieben.
- **Ersetzte Kennungen in der Jahresdatei:** Ersetzte das Lesen ungültige oder
  doppelte Kennungen, würfelte jedes Lesen neu, und Tische im Sitzplan
  verloren beim nächsten Start ihre Bindung. Jetzt bleibt das Original als
  Kopie daneben, und die Jahresdatei wird einmal geschrieben.
- **Meldungen hinter Blättern:** Ein Fehler beim Sichern der Sitzpläne beim
  Öffnen des Editors kommt nach dessen Schließen. Dateifehler beim Öffnen aus
  dem Finder hinter einem Blatt geben den Ton sofort und kommen danach, mit dem
  Namen der Datei; ein Export der Lernendenverwaltung nennt dort gleich den
  Grund, aus dem er nicht eingelesen würde.

### Changed

- **Prüfwerk:** Lehnt das System das Beenden an der Endstelle eines
  Prüfstands endgültig ab, endet der Lauf binnen Sekunden mit Grund und
  Rückgabe 3 statt erst an der Frist der Runde; die Lernendenprobe hat eine
  eigene Reißleine. Die Prüfstände warten die Lücke nach einer Antwort ab.

## [2.0.1 (81)] - 2026-10-26

Behebungen nach 2.0.0 (E325–E348 und E391–E399).

### Fixed

- **Personenzeile im Blatt „Lernende“:** Im Teil „Lerngruppen“ waren die
  Knöpfe zu „Aus…“, „Ar…“, „En…“ gekürzt. Die Personenzeile ist jetzt
  zweizeilig — oben die Namen, unten „angelegt …“ und die Knöpfe mit voller
  Beschriftung.
- **„Trotzdem beenden“** beendet beim ersten Klick, nicht erst nach einem
  zweiten ⌘Q.
- **Löschungen im Archiv** geschehen erst, wenn die Rückfrage geschlossen ist,
  und noch vor dem Beenden; lässt sich eine dabei nicht schreiben, bleibt die
  App offen und sagt es. Damit entfällt die Ursache eines seltenen Absturzes,
  der sich im Prüfstand zeigte.
- **Rückfragen:** Eine wartende Frage, deren Blatt inzwischen geschlossen
  wurde, sperrte das Menü still — sie entfällt jetzt und ein Hinweis sagt es.
  Weist die App eine Datei aus dem Finder ab, weil eine Frage oder ein Blatt
  offen ist, kommt der Hinweis, wenn beides zu ist. Eine Planung aus dem
  Finder stellte hinter einem offenen Blatt eine unsichtbare Frage „… wird
  ersetzt“, die das Menü sperrte; jetzt öffnet die App sie hinter einem
  Blatt nicht, wenn sie erst fragen müsste, und der Hinweis kommt — wie vor dem
  Entsperren — erst, wenn das Blatt zu ist.
- **Verschlüsselte Datei aus dem Finder hinter einem Blatt:** Ein Export der
  Lernendenverwaltung wurde hinter dem Blatt „Lernende“ eingelesen, und ein
  „Übernehmen“ des Blatts nahm die eingelesenen Personen wieder heraus; eine
  Datei unter fremdem Schlüssel schloss ein offenes Blatt samt Eingaben, um
  entsperrt zu werden. Hinter einem Blatt öffnet die App beides jetzt nicht und
  sagt es, wenn das Blatt zu ist — nur ohne Planung, wenn allein „Neue
  Planungsdatei“ steht, entsperrt sie eine fremde Datei wie bisher.
- **Beenden:** ⌘Q holt ein Fenster mit Rückfrage aus dem Dock. Ein Beenden
  per AppleScript nennt, was sich nicht sichern ließ — die Planung, die
  Sitzpläne, die Lernendendaten.
- **Sitzpläne:** Ein Tisch, dessen Person die Jahresdatei nicht mehr trägt
  (etwa weil die Sitzpläne beim Löschen gesperrt waren), verliert die Bindung;
  der Name bleibt, und die App sagt es einmal. Die Namensliste des Editors
  korrigiert keine Namen mehr.

### Changed

- **Lerngruppen stehen überall in derselben Ordnung:** Name, dann Fach,
  Ziffern als Zahl wie im Finder — in den Listen des Blatts, im Menü „An eine
  Lerngruppe binden ▸“ (⌘K), im Vorhaben-Blatt, beim Schuljahreswechsel, im
  Archiv, nach einem Import und in der Spalte „Lerngruppen“ der CSV. Die
  Jahresdatei bleibt in Anlegefolge.
- **Prüfwerk:** Die Prüfstände antworten auf Rückfragen per Klick und warten
  an mehr Stellen auf das, was sie prüfen, statt eine feste Zeit; neue Schritte für die Wege
  des Beendens, das Dock und die Sitzplanbindungen. Die meisten Prüfstände
  brauchen eine gesäte Planung.

## [2.0.0 (80)] - 2026-10-26

Die Lernendenverwaltung. Geplant und entschieden (E246–E257, E270–E320). **Lernendendaten gibt es nur mit eingeschalteter
Verschlüsselung, und sie liegen nie im Klartext auf der Platte** — außer in
einer CSV-Datei, die man nach einer Warnung ausdrücklich sichert. Die Web App
sieht keine Lernendendaten.

### Added

- **Das Blatt „Lernende“** („Planung → Lernende …“, ⌘L) mit den Teilen
  „Lerngruppen“, „Alle Lernenden“ und „Archiv“. Lerngruppen (Klasse oder Kurs,
  mit Fach) anlegen, umbenennen, archivieren, zurückholen, löschen; Personen
  von Hand eingeben — eine je Zeile, „Nachname, Vorname“ oder „Vorname
  Nachname“, mit Vorschau der Trennung —, umbenennen, mit Rufname versehen,
  aus der Gruppe nehmen, archivieren, endgültig löschen. Höchstens 40 Personen
  je Lerngruppe. Das Blatt arbeitet an einem Entwurf mit eigenem ⌘Z;
  „Übernehmen“ schreibt, „Abbrechen“ fragt bei Änderungen.
- **Jahresdatei und Archiv:** je Schuljahr eine Jahresdatei `lernende.json`,
  an die Planung gebunden und stets versiegelt; die Vorjahre samt ihrer Planung
  in einem gemeinsamen, schreibgeschützten Archiv `archiv.json`. Im Teil
  „Archiv“: ein Schuljahr lesen, seine Planung versiegelt sichern (die Web App
  öffnet sie) und drei Löschungen — ein Schuljahr, eine Person in allen
  archivierten Schuljahren, ein einzelnes Anliegen.
- **Rückmeldungen und Anliegen:** Mitteilungen an eine Lerngruppe mit Rücklauf
  je Person (offen, erledigt, abgelehnt — ein Klick auf den Stand in der
  Tabelle wählt ihn), Maßnahmen je Person mit Frist (offen, erfüllt, nicht
  erfüllt; eine verstrichene Frist erscheint orange) und Termine mit Personen,
  Tag und Uhrzeit. „Alle Lernenden“ zählt die offenen Anliegen je Person und
  filtert danach.
- **Termine in der Planung:** Ein Termin lässt sich „In der Planung
  eintragen“ (in einer wählbaren Zeile, vorbelegt die Klassenleitung), und ein
  Vorhaben lässt sich als Termin führen — im Vorhaben-Dialog („Als Termin
  führen“) und im Kontextmenü der Kachel („Als Termin führen …“). Tag, Uhrzeit, Titel und der Haken („stattgefunden“)
  bleiben auf beiden Seiten gleich; die Kachel trägt „Termin · hh:mm“. In die
  Planung — und damit zur Web App — gehen Titel, Tag und Uhrzeit des Termins
  und seine Kennung, nie die Namen seiner Personen.
- **Planung und Lerngruppe:** Eine Zeile unter „Klassen/Kurse und Fächer“ (⌘K)
  oder per Rechtsklick in die Kurszelle lässt sich an eine Lerngruppe binden
  oder eine Lerngruppe aus ihr anlegen. Die Verwaltungszeile der Kurszelle
  zeigt dann „Name · Zahl · n offen“; ein Klick öffnet die Gruppe.
- **Sitzplan aus der Lerngruppe:** „Namen aus der Lerngruppe übernehmen“ (⇧⌘L)
  setzt die Tische mit ihren Personen — mit Rufname, wo einer steht. Der Name
  am Tisch bleibt frei änderbar, die Bindung bleibt; ein Personen-Symbol zeigt
  sie, im Druck erscheint es nicht. Höchstens 40 Tische je Sitzplan.
- **Import aus IServ:** „Aus IServ importieren …“ im Blatt liest die CSV-Datei
  der Schulplattform (Kodierung, Trenner und Kopfzeile erkannt) und übernimmt
  nur Vorname, Nachname und Klasse — mit Vorschau und Bilanz. Bei
  Gleichnamigen wird nichts geraten, sondern genannt; eine archivierte Person,
  die wieder auftaucht, wird zurückgeholt.
- **Export und Einlesen** im Menü „Ablage“: „Lernende exportieren …“
  (versiegelt, zu öffnen mit Passphrase oder Wiederherstellungsschlüssel),
  „Lernende als CSV sichern …“ (unverschlüsselt, nach einer Warnung) und
  „Lernende einlesen …“ (der Export zurück, nur in eine leere
  Lernendenverwaltung derselben Planung; auch über ⌘O).
- **Schuljahreswechsel:** „Neue Planung“ übernimmt die gewählten Lerngruppen
  ins neue Schuljahr — Personen, Mitgliedschaften und offene Anliegen; die
  bisherige Planung geht samt ihren Lernendendaten ins Archiv. „Lerngruppen
  hochstufen“ schlägt die Namen eine Stufe höher vor (aus „K6a“ wird „K7a“,
  änderbar) und ordnet jede Gruppe einer Zeile der neuen Planung zu; das Fach
  folgt der Zeile. Öffnet ⌘O eine Planung anderer Herkunft, fragt das Blatt
  dasselbe — „Neues Schuljahr öffnen“, „Früheres Schuljahr öffnen“ oder
  „Andere Planung öffnen“. Planung, Jahresdatei und Archiv wechseln in einem
  Übergang: Bricht er ab, findet der nächste Start alle drei alt oder alle
  drei neu.
- **Einmaliger Hinweis „Bitte bei Version 2 bleiben“** beim ersten Start ab
  2.0.0: Eine Fassung bis 1.9.8 kennt die Lernendenverwaltung nicht — die
  Bindungen an Tische und die Kopplung von Vorhaben und Termin gingen beim
  Sichern verloren, Jahresdatei und Archiv nach „Schlüssel erneuern“ oder
  „Verschlüsselung aufheben“. Vor einer Rückkehr die Lernenden exportieren.
- Die Jahresdatei hat Platz für Arbeits- und Sozialverhalten je Halbjahr,
  Leistungen und Beurteilungen; die App bearbeitet sie in dieser Fassung noch
  nicht.

### Changed

- **Rückfragen:** Steht eine Rückfrage, wartet das Beenden auf ihre Antwort —
  über ⌘Q, das Dock und AppleScript, das den Grund nennt. Befehle, die selbst
  fragen oder darunter etwas ändern würden (⌘Z, ⇧⌘Z, Drucken und PDF des
  Sitzplans, Beiseitelegen, Öffnen aus dem Finder), geben dann den Systemton;
  eine weitere Frage wartet und erscheint nach der Antwort. Die App nimmt eine
  angezeigte Rückfrage nie selbst weg.
- **Beenden mit offenem Blatt „Lernende“:** Mit Änderungen fragt es
  „Übernehmen“, „Verwerfen“ oder „Abbrechen“; eine getippte, nicht
  eingetragene Namensliste und ein offener Bogen fragen vorher. Nach der
  Antwort beendet sich die App von selbst.
- **Aufheben der Verschlüsselung** geht nur, wenn Jahresdatei und Archiv leer
  sind; Rettungskopien der Lernendendaten werden dabei nach einer Rückfrage
  gelöscht, nie entsiegelt.
- Das endgültige Löschen einer Person löst ihre Bindung an Tischen im
  Sitzplan; der Name am Tisch bleibt.
- „Neue Planung“ ohne Verschlüsselung fragt vorher: Ohne sie gibt es weder
  Archiv noch Lernendenverwaltung.
- **Prüfwerk:** Die Prüfstandsrunde hat 42 Läufe statt 29 — die
  Lernendenverwaltung versiegelt und gesperrt, das Beenden mit geändertem
  Blatt, der Schuljahreswechsel und sein Abbruch an jeder der vier Stellen
  samt zweitem Start. `tresor_pruefen.py` kennt Jahresdatei und Export,
  `leser_pruefen.py` die Termine am Vorhaben (die Web App übergeht sie ohne
  Verlust).

## [1.9.8 (79)] - 2026-09-27

Wartung am Prüfwerk nach einer externen Review der Fassung 1.9.7. Geplant und
entschieden (E244, E245). Der eine Befund ist mild
und betrifft ein Werkzeug, nicht die App: **An der App ist keine Zeile
geändert.**

### Fixed

- **`runde.py --packen` prüft jetzt den Ordner, den es anlegt.** Seit 1.9.7
  löst der Wächter das ZIEL auf, bevor er es prüft — er baute den Pfad aber
  weiterhin aus der Schreibweise des Aufrufs, und beides meint nicht denselben
  Ort, sobald auf einen Aliasnamen ein `..` folgt: Das Auflösen geht durch den
  Alias hindurch und dann hinauf, das textliche Kürzen streicht `alias/..`
  weg, ohne den Alias anzusehen. Hinter einem Alias über die Grenze eines
  Rundenpakets wies der Wächter darum den einen Ordner zu und ließ das Paket
  im anderen anlegen — in beide Richtungen: Ein Ziel im Rundenpaket wurde
  angenommen, ein Ziel außerhalb abgewiesen. Jetzt wird zuerst der Ordner
  gebildet, der wirklich beschrieben wird, und dann **dessen** Ort geprüft.
  Gebaut wird weiterhin aus der Schreibweise, damit im Packprotokoll der
  Ordner steht, den der Aufruf genannt hat. Der Selbsttest verlangt die Zusage
  nun an jedem angenommenen Fall: Der Ordner, der entsteht, liegt in keinem
  Rundenpaket.

## [1.9.7 (78)] - 2026-09-20

Wartung nach einer externen Review der Fassung 1.9.6. Geplant und entschieden
(E241–E243). Beide Befunde sind mild und keiner
betrifft die Arbeit mit der App: **Am Verhalten ändert sich nichts.**

### Changed

- **Was ein Abbruch beim Lesen des Standes bedeutet, ist jetzt festgelegt.**
  Die Review fragte, ob ein Abbruch der Leseaufgabe das Anwenden des
  Ergebnisses verhindern soll. Er soll es nicht: **Eine zugelassene Übernahme
  läuft zu Ende.** Die Aufgabe, die „Stand der Web App abrufen“ und der Abruf
  nach dem Aufwachen zurückgeben, ist eine Wartemarke für die Prüfungen, kein
  Griff zum Abbrechen — und im Programm bricht sie niemand ab. Ein Wächter
  darauf brächte auch nichts ein: Gelesen wird auf einer Warteschlange, die
  sich nicht abbrechen lässt; unterdrückt würde nur das Anwenden, während der
  Lesevorgang weiterliefe. Verworfen wird weiterhin nach der Lage — nach
  Anfragenummer und Marke der Sitzung. Die Festlegung steht am Quelltext und
  ist durch zwei Prüfungen festgehalten, damit ein später eingefügter
  Abbruchwächter auffällt.
- **Prüfwerk:** `runde.py --packen` löst sein Ziel auf, bevor es prüft. Seit
  1.9.6 weist der Treiber ein Ziel ab, das schon ein Rundenpaket benennt —
  er sah dabei aber nur die Schreibweise an, nicht den Ordner: `.`, `..` aus
  einem Unterordner und ein Aliasname kamen durch. Jetzt wird abgewiesen, was
  in einem Rundenpaket liegt, gleich wie es geschrieben ist; gebaut wird der
  Pfad unverändert aus der Schreibweise des Aufrufs. Sieben Fälle am echten
  Arbeitsverzeichnis prüfen das mit.
- **Prüfwerk:** Eine Lücke geschlossen — die Rückkehr in die Ersteinrichtung
  nach einem **gescheiterten** Schutzübergang ist jetzt belegt. Sie bestand
  schon seit 1.9.6, war aber nur für den gelungenen und den abgebrochenen
  Übergang geprüft.

## [1.9.6 (77)] - 2026-09-20

Behebungen nach einer externen Review der Fassung 1.9.5 und einem Fund des
Nutzers. Geplant und entschieden (E235–E240); jeder
Befund am Verhalten wurde am Lauf nachgestellt, bevor er behoben wurde.

### Fixed

- **Ein im Hintergrund gelesener Stand gilt nur für seine Sitzung.** Bis 1.9.5
  erkannte die App ihre Sitzung am Zeitstempel der Erstellung — der steht in
  der Planungsdatei und überlebt jedes Sichern und Öffnen. Wer während eines
  laufenden Abrufs dieselbe Planung erneut öffnete oder eine Sicherungskopie
  zurückholte, bekam den alten Stand in die frisch geladene Planung, und der
  Verlauf zum Widerrufen begann dort neu. Die App führt jetzt eine eigene
  Marke der Sitzung. Eine gewöhnliche Bearbeitung — auch Widerrufen und
  Wiederholen — sperrt den Stand der Web App weiterhin nicht aus; dafür
  entscheidet der Abgleich je Vorhaben nach Zeitstempel.
- **Auch der Zugang zum Zielordner hält die App nicht mehr an.** 1.9.5 las die
  Statusdatei abseits des Hauptstrangs, löste aber das Lesezeichen des
  Zielordners noch davor auf — und ein verschobener Ordner wurde dabei gleich
  neu gemerkt. Beides fasst den Zielordner an und dauert dort so lange, wie
  der Speicher braucht. Jetzt gibt der Hauptstrang nur noch die Merkdaten
  heraus; aufgelöst wird, wo gelesen wird. Ein erneuertes Lesezeichen kommt
  mit dem Ergebnis zurück und wird nur übernommen, wenn die Lage noch gilt.
- **„Stand der Web App abrufen“ liest nur noch einmal zugleich.** Gegen einen
  Zielordner, der nicht antwortet, legte jeder weitere Aufruf einen weiteren
  Lesevorgang an. Jetzt liest einer, weitere Anfragen bündeln sich zu einer
  Wiederholung, und der Menüeintrag ist währenddessen grau. Wer dennoch
  klickt, bekommt die Antwort „Der Stand der Web App wird gerade gelesen.“
- **Die Ersteinrichtung wird auf jedem Weg zu Ende geführt.** Wer bei der
  ersten Frage die Verschlüsselung übersprang und dann einen Ordner für die
  Sicherungskopie wählte, richtete die Verschlüsselung nachträglich ein — und
  deren Blatt löste die Ersteinrichtung nach der zweiten von vier Fragen ab.
  Die Fragen nach den Updates und nach der Materialliste kamen danach einzeln,
  und die Tour wurde vor ihnen angeboten. Jetzt kehrt die App in die
  Ersteinrichtung zurück, gleich ob die Verschlüsselung eingerichtet oder
  abgebrochen wurde; die Tour ist ein Angebot und kommt zuletzt. Der Fehler
  bestand seit 1.7.7.

### Changed

- **Prüfwerk:** Die vierte Frage der Ersteinrichtung lässt sich abbilden;
  die Reihenfolge der Blätter nach einer Planung steht an einer Stelle statt
  in der Oberfläche, damit die Prüfungen dieselbe Folge gehen. `runde.py
  --packen` weist ein Ziel ab, das schon ein Rundenpaket benennt, und nennt
  den richtigen Aufruf — sonst entstünde ein Rundenpaket im Rundenpaket, das
  im Gast nicht läuft.

## [1.9.5 (76)] - 2026-09-19

Behebungen nach einer externen Review der Fassung 1.9.4 und eigenen Funden.
Geplant und entschieden (E225–E233); jeder Befund
wurde am Lauf nachgestellt, bevor er behoben wurde — einer im Live-Test.

### Fixed

- **Die Übernahme aus der Web App hält die App nicht mehr an.** Nach dem
  Aufwachen und über „Stand der Web App abrufen“ liest, entsiegelt und deutet
  die App die Statusdatei abseits des Hauptstrangs: Eine Datei, die erst aus
  dem Cloud-Speicher geladen wird, oder ein langsamer Datenträger lässt die
  Oberfläche nicht mehr stehen. Wechseln währenddessen Planung, Schlüssel oder
  Zielordner, verwirft die App das Ergebnis; ist dann ein Blatt offen, wartet
  sie. Beim Start, nach dem Entsperren, beim Übergang des Schutzes und nach der
  Wahl des Zielordners liest sie wie bisher gleich — dort ist die Reihenfolge
  festgelegt.
- **Auch hinter einem Dialog des Systems wartet die Übernahme.** War beim
  Aufwachen „Planung öffnen …“, ein Sichern- oder der Druckdialog offen, übernahm
  1.9.4 dahinter. Jetzt wartet sie, bis der Dialog geschlossen ist — wie hinter
  den eigenen Blättern.
- **Prüfwerk:** Ein Ordner, der sich nicht lesen lässt, heißt beim Prüfschritt
  „Name der Web App“ und beim Manifest des Rundenpakets nicht mehr „stimmig“,
  sondern wird benannt; die Gegenproben prüfen die Meldung, nicht nur die
  Rückgabe.
- **Prüfwerk:** Die Prüfungen zum Entzug der Erlaubnis hingen seit 1.9.2 an der
  Zeitgrenze des Betriebs (10 s): Kamen sie im vollen Prüflauf erst später
  wieder an die Reihe, lief die festgehaltene Anfrage ab — etwa jeder zwanzigste
  Lauf wurde so rot. Sie haben jetzt ihre eigene Grenze; der Betrieb behält
  seine 10 s.

## [1.9.4 (75)] - 2026-09-19

Die Übernahme aus der Web App bei geöffneter App, dazu Behebungen nach einer
externen Review der Fassung 1.9.3 und eigenen Funden. Geplant und entschieden
(E213–E224); jeder Befund wurde am Lauf nachgestellt,
bevor er behoben wurde.

### Added

- **„Stand der Web App abrufen“** im Menü „Ablage“: übernimmt Haken und
  Kommentare aus der Web App sofort; liegt nichts Neues vor oder ist der
  Zielordner nicht erreichbar, sagt die App es. Solange keine Planung offen oder
  kein Zielordner gewählt ist, ist der Eintrag ausgegraut.
- **Prüfstand `--statustest`**, Lauf 29 der Prüfstandsrunde: Aufwachen,
  Wartezeit, offener Dialog und Befehl am gesiegelten Paket.

### Changed

- **Die Übernahme aus der Web App auch bei geöffneter App:** 15 Sekunden nach
  dem Aufwachen des Macs aus dem Ruhezustand liest die App `current_status.json`
  einmal, wie beim Start. Ist dann ein Blatt oder Dialog offen, wartet sie, bis
  er geschlossen ist. Bewusst so — siehe unten. Die Meldung sagt, wenn der
  Verlauf zum Widerrufen neu beginnt.
- **Die Web App heißt überall Web App** — in allen Texten der App, in der Web
  App selbst (Seitentitel, „Über diese Web App“), im Manifest, im Beipackzettel
  des Abbilds und in der Dokumentation. Sie ist fürs iPad optimiert und läuft
  auch auf anderen Geräten; die Texte der App nennen darum kein iPad mehr.
- **Der Startbildschirm der Web App** zeigt kein Rastersymbol mehr.

### Fixed

- **Die Warnung vor dem gleichen Namen der Sicherungskopie gilt dem Titel, den
  die neue Planung trägt.** Zuvor prüften Dialog und App den eingegebenen
  Titel; bei einem Titel über 500 Zeichen konnte das Kappen den Namen der Kopie
  ändern — dann fehlte die Warnung oder stand zu Unrecht.
- **Ein Stand der Web App, der nur Zeitstempel bringt** — etwa ein Haken, der
  gesetzt und wieder entfernt wurde —, leert den Verlauf zum Widerrufen nicht
  mehr.
- **Prüfwerk:** Der Prüflauf erkennt jede Wartestelle mit Takt oder Uhr auch in
  Unterordnern und ohne Ausnahme für `while`, und ein Lesefehler heißt nicht
  mehr „stimmig“; drei Prüfungen, die bei einem Rückschritt hängen blieben,
  werden jetzt mit Meldung rot. Ein neuer Schritt hält den Namen der Web App in
  allen sichtbaren Texten.

### Bewusst so entschieden (E216, E217)

Entscheidungen, keine Mängel:

- **Kein laufendes Beobachten der Statusdatei, kein Takt.** Eine Übernahme mit
  Haken oder Kommentaren ist nicht widerrufbar und lässt den Verlauf zum
  Widerrufen neu beginnen. Ein ⌘Z, das fremde Haken still zurücknähme, wäre eine
  Falle. Mitten in der Arbeit wöge dieser Neubeginn schwerer als ein früherer
  Abruf. Während die macOS-App aktiv in Verwendung ist, wird zudem üblicherweise
  nicht mit der Web App gearbeitet. Es sind daher keine Haken und Kommentare aus
  der Web App während des Arbeitens mit der macOS-App zu erwarten.
- **Nur das Aufwachen des Macs aus dem Ruhezustand löst aus**, nicht das des
  Bildschirms. Ein dunkler Bildschirm ist oft nur eine kurze Unterbrechung; das
  Aufwachen trennt zwei Arbeitsphasen wie ein Neustart.
- **Genau eine Abfrage, 15 Sekunden danach, ohne Wiederholung.** Kommt die Datei
  später, holt sie „Stand der Web App abrufen“.
- **Ist ein Blatt, ein Dialog oder eine Rückfrage offen, wartet die Übernahme**,
  bis es geschlossen ist.
- **Ein Stand, der nur Zeitstempel bringt, lässt den Verlauf stehen**; ein
  Widerrufen senkt diese Stempel nicht.

## [1.9.3 (74)] - 2026-09-19

Behebungen nach einer externen Review der Fassung 1.9.2 und zwei eigenen
Funden. Geplant und entschieden (E206–E209); jeder
Befund wurde am Lauf nachgestellt, bevor er behoben wurde.

### Fixed

- **Ein Text, der an seiner Grenze gekappt wird, bleibt beim nächsten Sichern,
  wie er ist:** Titel, Beschreibung, Kommentar, Hausaufgabe und die
  Bezeichnungen von Links und Materialien werden erst getrimmt, dann gekappt —
  und was das Kappen am Ende an Leerraum freilegt, fällt gleich mit weg. Zuvor
  fiel es erst beim nächsten Sichern still weg — beim Kommentar, sobald er
  wieder bearbeitet wurde. Ebenso beim Titel einer neuen Planung und beim
  Kommentar aus der Statusdatei, dort in App und Ansicht gleich.
- **Den Ersatznamen einer leeren Bezeichnung liest die App, wie sie ihn
  schreibt:** bereinigt und ohne Leerraum am Rand. Zuvor kam ein Dateiname, der
  nur aus Leerraum oder Steuerzeichen besteht, beim Öffnen ungefiltert in die
  Bezeichnung.
- **Die Prüfung des Entzugs wartet auf das Ende der alten Anfrage:** Die
  Prüfungen zum Entzug der Erlaubnis fragen erst, wenn die abgebrochene Anfrage
  zu Ende ist, statt ihr eine feste Zahl von Schritten Zeit zu lassen. Neu
  geprüft werden „aus und gleich wieder an“ auf dem Update-Weg, der Entzug
  mitten in der Antwort und drei Ladevorgänge zugleich. Der Prüflauf erkennt
  außerdem jede Prüfung, die eine Zahl von Schritten oder eine Uhr abwartet:
  Wo eine Uhr bleiben soll — etwa um die Frist der Entprellung zu messen —,
  ist sie am Ort mit Grund benannt; eine neue fällt auf.

## [1.9.2 (73)] - 2026-09-18

Behebungen nach einer externen Review der Fassung 1.9.1 und drei eigenen
Funden. Geplant und entschieden (E196–E200); jeder
Befund wurde am Lauf nachgestellt, bevor er behoben wurde.

### Fixed

- **Quellenstand nur mit stimmigem Inventar:** Ohne stimmiges Inventar gibt es
  keinen Stand der Quellen mehr — nicht nur im Prüflauf, sondern überall, wo er
  gelesen wird. `bauen.sh` übersetzt dann nicht; es bestimmt den Stand nach dem
  Übersetzen, nach dem Signieren und nach dem Schnüren des Abbilds noch einmal
  und verwirft, wenn er sich geändert hat. Der Prüflauf bestimmt ihn auch am
  Ende und trägt sonst einen Befund. `beglaubigen.sh` nennt den Grund, ohne
  sich von anderen Meldungen auf stderr beirren zu lassen. Zuvor blieb eine
  symbolische Verknüpfung, die nach dem Prüflauf in die Quellen kam, beim Bauen
  und Beglaubigen unbemerkt. Ein Selbsttest im Prüflauf hält die Regel.
- **Der Leser der `inhalte.js` liest Kommentare und Leerraum wie JavaScript:**
  `//` endet an jedem Zeilenende — auch an CR, U+2028 und U+2029, nicht nur an
  LF. Leerraum ist, was JavaScript dafür hält (NEL nicht mehr); Schlüssel ohne
  Anführungszeichen sind nur ASCII; die Datei muss `KATEGORIEN` deklarieren, wie
  die Startseite sie liest. Was die Website anders oder gar nicht läse, wird
  abgewiesen. Zeilen einer Meldung zählen wie in JavaScript (CRLF als eine),
  Spalten in Zeichen. Neue
  Grenzfälle halten ganze kleine Dateien gegen `jsc`.
- **Entzug einer Erlaubnis bricht ab:** Wird die Erlaubnis für die Materialliste
  oder für die Prüfung auf Updates entzogen, während eine Anfrage läuft, wird
  sie abgebrochen, und ihr Ergebnis gilt nicht — auch nicht nach erneutem
  Einschalten. Zuvor lief die Anfrage zu Ende, und auf dem Update-Weg erschien
  das Angebot trotzdem. Eine Prüfung von Hand läuft wie bisher zu Ende.
- **Bezeichnungen von Links und Materialien** überstehen das Wiederlesen: Ist
  eine Bezeichnung nach dem Bereinigen leer, trägt sie gleich beim Sichern den
  Namen, den sie beim nächsten Öffnen bekäme — der Rechnername eines Links, der
  Dateiname eines Materials. Zuvor wurde sie leer gesichert und änderte sich
  beim Öffnen.

## [1.9.1 (72)] - 2026-09-18

Behebungen nach einer externen Review der Fassung 1.9.0 und ein neues Merkmal:
Vorhaben als Korrektur kennzeichnen. Geplant und entschieden (E184–E192); jeder Befund wurde am Lauf nachgestellt, bevor er
behoben wurde.

### Added

- **Als Korrektur kennzeichnen:** Ein Vorhaben lässt sich im Vorhaben-Dialog
  oder im Rechtsklickmenü als Korrektur kennzeichnen — gehandhabt wie die
  Dringlichkeit, ohne Pflichtdatum. Die Kachel trägt einen gestrichelten Rahmen
  im Rot der Prüfung und die umrandete Zeile „Korrektur“: der Bezug über die
  Farbe, der Unterschied über die Form, die auch im Schwarzweißdruck trägt.
  Tagesliste, Druck, Bedienungshilfen und die Ansicht fürs iPad führen das
  Merkmal ebenso. Ein Vorhaben ist entweder Prüfung oder Korrektur: Der Schalter
  des jeweils anderen ist gesperrt, und trägt eine fremde Datei beides, gilt die
  Prüfung. Das Feld `korrektur` ist additiv; das Dateiformat bleibt.

### Fixed

- **Quellenstand:** Der Stand der Quellen kommt aus einem Inventar statt aus
  einer Aufzählung von Hand — jedes Skript der Fassungswurzel, `LICENSE.txt` und
  die Symbole der Ansicht sind gedeckt; der erste Schritt jedes Prüflaufs macht
  ihn rot, wenn in einer der Wurzeln etwas liegt, das weder gedeckt noch
  ausgenommen ist. Zuvor fehlte `katalog_pruefen.py`.
- **Der Leser der `inhalte.js`:** Annehmen heißt dasselbe lesen. Was JavaScript
  anders läse, wird abgewiesen statt umgedeutet — Oktal-Escapes, Zahlen mit
  führender Null, nicht-endliche Zahlen, der Schlüssel `__proto__`, ein
  einzelnes Ersatzzeichen; `\u{…}` und die Fortsetzung vor U+2028/U+2029 liest
  er wie JavaScript. Eine Grenzfall-Vorlage hält jedes Literal einzeln gegen
  `jsc`.
- **Adressen ohne Schema** werden nach den Regeln für Adressen gegen die Wurzel
  der Website aufgelöst, wie im Browser: `//rechner/pfad` behält seinen
  Rechner, `../` und `a/../b` lösen sich auf.
- **Bezeichnungen ohne Steuerzeichen:** Titel, Fach, Lizenz und Schlagworte der
  Liste, der übernommene Kacheltitel und jede Bezeichnung eines Links oder
  Materials — auch von Hand eingegeben — werden bereinigt wie beim Dateileser,
  bevor gekappt wird. Was die App schreibt, muss ihr Leser nicht mehr
  bereinigen.
- **Weiterleitungen:** Beide Wege ins Netz — Prüfung auf Updates und
  Materialliste — folgen einer Weiterleitung nur über https zum selben Rechner
  und Anschluss und ohne Zugangsdaten; alles andere wird verweigert, bevor die
  Anfrage hinausgeht, und gilt als „nicht erreichbar“.
- **Material-Blatt:** Geladen wird auf einem Weg, gebunden an das Blatt;
  „Erneut laden“ startet ihn neu. Wird die Erlaubnis während des Ladens
  entzogen, kommt keine Liste mehr an. Ist die Liste unlesbar, nennt das Blatt
  den Grund in einer Zeile.

## [1.9.0 (71)] - 2026-09-18

Materialien von 3ducation.org zu Vorhaben hinzufügen — mit Opt-in wie bei der
Prüfung auf Updates. Geplant und entschieden (E174–E183).

### Added

- **Material von 3ducation.org:** Am Ende des Vorhaben-Dialogs, unter den
  Links, öffnet „Material von 3ducation.org hinzufügen“ ein Blatt mit den
  Kacheln der Website — Kategorien, Titel, Beschreibung, Fach, Lizenz, ein
  Suchfeld wie auf der Startseite. Ein Klick hinterlegt das Material als
  gewöhnlichen Link am Vorhaben (Bezeichnung = Kacheltitel), ein zweiter nimmt
  ihn wieder heraus; „Fertig“ schließt. In der Ansicht fürs iPad erscheint der
  Link wie jeder andere; am Dateiformat ändert sich nichts.
- **Nur mit Erlaubnis:** Die Ersteinrichtung stellt die Frage als vierte;
  eine bestehende Planung bekommt sie einmal als eigenes Blatt beim ersten
  Start dieser Fassung; der Schalter steht unter „Einstellungen → Materialien
  von 3ducation.org“. Ohne Erlaubnis zeigt der Knopf die Frage — vor
  „Einschalten“ geht nichts ins Netz. Übertragen werden beim Öffnen des Blatts
  die IP-Adresse dieses Rechners und die Versionsnummer der App, sonst nichts;
  gespeichert wird nichts, die Liste wird bei jedem Öffnen neu geladen.
- **Der Leser der `inhalte.js`:** Die Liste der Website ist JavaScript; die App
  liest sie mit einem eigenen Leser der Literal-Teilmenge, ohne ein Skript
  auszuführen, mit Grenzen und der bestehenden Schranke für Adressen (nur
  http und https). Das Prüfwerk hält den Leser gegen `jsc`
  (`katalog_pruefen.py`, Vorlagen unter `Pruefungen/Vorlagen/`); die
  Sollzahlen stammen aus der Vorlage, nie aus dem Code — die Kachelzahl der
  Website steigt.
- **Prüfstände:** `--materialtest` (Liste aus `MATERIAL_QUELLE`, Zahlen gegen
  `MATERIAL_ERWARTET`), zwei neue Schritte im `--dialogtest` (der Bogen am
  Vorhaben-Blatt: die Frage, die Liste; ⎋ schließt), Lauf 28 der Runde,
  `--abbild --dialog material`, die Erststartprobe beantwortet die vierte Frage.

### Changed

- Die Kurzanleitung und die Berechtigungen nennen beide Wege ins Netz — Updates
  und Materialliste —, beide nur mit Erlaubnis und unter „Einstellungen“
  umschaltbar.

## [1.8.1 (70)] - 2026-09-17

Behebungen nach der fünfzehnten externen Code-Review an 1.8.0 und der eigenen
Review: Die Gegenprobe des Rundentreibers beweist ihr Szenario, und der Leser
beider Fassungen behandelt Sonderzeilen aus fremden Dateien stimmig. Am
Verhalten der App im gewöhnlichen Gebrauch ändert sich nichts. Ein zunächst
geplanter „Entfall von Vorhaben“ mit Kette wurde vor der Umsetzung in der App
verworfen: Vorhaben sind verschiedenartig, nicht jedes ist eine
Unterrichtsstunde.

### Fixed

- **Gegenprobe des Rundentreibers (N69-01):** Der Lauf mit frühem Ausstieg
  gilt nur noch als bestanden, wenn er sein Szenario beweist — Paketzeile, eine
  Zusicherung vor der Hakenzeile, die Hakenzeile genau einmal, Rückgabe 0,
  „ABGEBROCHEN“ genau einmal und als letzte Zeile des Prüfstands, kein „ENDE“,
  keine weitere ✗-Zeile — und die gewöhnliche Bewertung ihn abweist. Die Bilanz
  nennt jede Voraussetzung und den Ausgang in Worten; der Selbsttest führt die
  Fälle des Berichts.
- **Dateiverweise an Sonderzeilen (B34):** Ein Verwaltungs- oder
  Curriculumverweis, den die Art einer Sonderzeile nicht vorsieht, fällt beim
  Lesen — in App und Ansicht gleich — und wird im Ladehinweis genannt
  („1 Dateiverweis“). Bisher blieb er unsichtbar in der Planung und ließ sich
  nicht entfernen; erreichbar war das nur über von Hand bearbeitete Dateien.
- **Doppelte Sonderzeilen (B35):** Zwei Sonderzeilen derselben Art aus einer
  fremden Datei bleiben beide — fester Titel, Reihenfolge, Vorhaben —; das ist
  jetzt in Prüfungen beider Fassungen festgeschrieben.
- **Titel einer Sonderzeile (B36):** Der Speicher lässt den festen Titel auch
  dann stehen, wenn ein Aufrufer einen Namen reicht.
- **Höchstzahl (B37):** Die Meldung sagt „Mehr als 75 Zeilen sind nicht
  vorgesehen“ — die Höchstzahl gilt für Klassen/Kurse und Sonderzeilen zusammen.

## [1.8.0 (69)] - 2026-09-17

Sonderzeilen „Klassenleitung“, „Weiteres“ und „Vertretungen“ unterhalb der
Klassen/Kurse — und das Prüfwerk beweist den Abschluss jedes Prüfstands (die
Behebungen nach der vierzehnten externen Code-Review an 1.7.9). Geplant und
entschieden je Fassung für sich.

### Added

- **Sonderzeilen:** „Klassenleitung“, „Weiteres“ und „Vertretungen“ stehen als
  eigene Zeilen unterhalb der Klassen/Kurse — in fester Reihenfolge, mit festem
  Titel; Vorhaben, Termine, Sperren, Farbe und Notiz wie an jeder Zeile. Die
  Klassenleitung trägt ihre Klasse als Fach (etwa „7a“), Weiteres und
  Vertretungen tragen kein Fach. Klassenleitung und Weiteres
  tragen dazu eine Verwaltungsdatei, aber kein Curriculum und keinen Sitzplan;
  Vertretungen keines von dreien — nicht Vorgesehenes ist abgeblendet und nicht
  klickbar. Die Zähler „Klassen/Kurse“ nennen nur die Klassen/Kurse. Wählbar
  per Kästchen im Blatt „Neue Planungsdatei“ unterhalb der freien
  Eingabe und nachträglich per „+ Klassenleitung hinzufügen“, „+ Weiteres
  hinzufügen“, „+ Vertretungen hinzufügen“ im Blatt „Klassen/Kurse und Fächer“
  — je Art höchstens eine. Eine kräftigere Trennlinie über der ersten
  Sonderzeile zeigt die Zweiteilung im Raster; der Druck bleibt unverändert.
  In der Datei trägt jede Zeile ihre Art (`art`); Dateien früherer Fassungen
  laden unverändert, und eine ältere Ansicht zeigt eine neue Datei weiter
  richtig, nur ohne Linie.
- **Ansicht fürs iPad:** liest die Art, setzt den Titel einer Sonderzeile fest,
  ordnet wie die App, zeigt die Trennlinie und nennt Sonderzeilen im
  Klassen-Blatt als solche — derselbe Paritätsfall in `leser_pruefen.py` und
  `DateiPruefungen.swift`; die Prüfsaat der Runde trägt eine Klassenleitung.

### Removed

- **„Standardliste ergänzen“** im Blatt „Klassen/Kurse und Fächer“ — an ihrer
  Stelle stehen die drei Knöpfe der Sonderzeilen. Die Liste selbst bleibt als
  Saat der Prüfungen.

### Fixed

- **N67-01, Rest — die Ende-Zeile bewies das Beenden, nicht den Abschluss:**
  Seit 1.7.9 druckt der Delegat beim Beenden „ENDE <Name>“; die vierzehnte
  Review zeigte, dass ein Prüfstand, der nach seiner ersten Zusicherung regulär
  beendet wird, dieselbe Zeile bekam und bestand — am Lauf nachgestellt. Jetzt
  meldet sich jeder Prüfstand an seiner Endstelle selbst ab; ENDE steht nur
  danach, sonst „ABGEBROCHEN <Name> ✗ — beendet vor dem Abschluss“, und der
  Treiber weist das ab. Die Runde führt dafür eine Gegenprobe: Der Klicktest
  endet mit `PRUEFSTAND_FRUEHES_ENDE` absichtlich früh und darf nicht
  bestehen — 27 Läufe statt 26.
- **N68-01 — der Abbruch-Lauf wurde nicht an der verlangten Stelle gemessen:**
  Die Bewertung nahm jede Zeile „harter Abbruch nach …“; jetzt verlangt sie
  genau die verlangte Stelle, die Bilanz nennt verlangt und beobachtet, und der
  Selbsttest führt die vier Fälle des Berichts.

## [1.7.9 (68)] - 2026-09-17

Das Prüfwerk beweist Start und Ende: Ein Lauf der Prüfstandsrunde gilt erst als
bestanden, wenn er sein Ende bewiesen hat, und das Rundenpaket beweist auf dem
zweiten Mac, dass es das gepackte ist. Am Verhalten der App ändert sich nichts.
Die Behebungen nach der dreizehnten externen Code-Review an 1.7.8 — die erste
Fassung mit einem vorab festgelegten Plan.

### Fixed

- **N67-01 — ein Lauf ohne Ende galt als bestanden:** Der Rundentreiber nahm
  einen Lauf an, sobald Rückgabe und Paketzeile stimmten und keine rote Zeile
  fiel; ein Ende verlangte er nicht, und zehn Prüfstände endeten bei fehlender
  Planung oder fehlendem Fenster still mit Rückgabe 0 — im leeren Ordner hing
  der Ausstieg bis zur Frist am Blatt „Neue Planung“. Jetzt druckt jeder
  regulär beendete Prüfstand als Letztes „ENDE <Name>“, die Frühausstiege sagen
  ✗ und enden ordentlich, und `runde.py` verlangt das Ende und wenigstens eine
  Zusicherung; ein gewollter Abbruch (Exit 3) beweist sich mit der Zeile des
  Dienstes. Der Treiber prüft seine Bewertung selbst an synthetischen Ausgaben
  (`python3 runde.py --selbsttest`), und `pruefen.sh` ruft ihn statt der
  bloßen Formprüfung.
- **N67-02 — das Rundenpaket prüfte seine Unversehrtheit nicht:** Es trug nur
  die Prüfsumme des Programms von vor dem Umsignieren, die im Gast nicht zu
  vergleichen ist, und startete ungeprüft. Jetzt schreibt `runde.py --packen`
  nach dem Siegeln `MANIFEST.txt` mit der SHA-256-Prüfsumme jeder Datei;
  `--laufen` prüft jede Datei dagegen und die Signatur der Probe, bevor es die
  Quarantäne entfernt oder einen Prüfstand startet, und nennt die Prüfsumme des
  Manifests — sie muss der Zeile „Manifest:“ im Packprotokoll auf dem Mac
  gleichen. Beim Anlegen der Probe brechen Byteverschiedenheit und ein
  verify-Fehler ab.

### Added

- **`Anleitung-VM.txt` und `Terminalbefehl.txt` im Rundenpaket:** `--packen`
  legt die Schritte für eine frische virtuelle Maschine bei — Manifest-Abgleich,
  die Probe einmal öffnen, „Lokales Netzwerk“ in den Systemeinstellungen
  erlauben, den Container der Probe löschen, dann starten — und den Befehl zum
  Kopieren.

## [1.7.8 (67)] - 2026-09-16

Die Runde in der VM: Der Treiber der Prüfstandsrunde gehört jetzt zur Fassung
und packt ein Rundenpaket, mit dem dieselben 26 Läufe auf einem zweiten Mac
ohne Xcode laufen. Am Verhalten der App ändert sich nichts.

### Added

- **`runde.py` — der Treiber der Prüfstandsrunde liegt im Fassungsordner und im
  Quellenstand:** `python3 runde.py` fährt die 26 Läufe am Paket dieses Ordners
  an einer Probe-Kopie mit eigener Kennung (das Paket selbst startet nie),
  erzeugt die Prüfdaten selbst und legt ein Protokoll je Lauf samt Bilanz ab;
  `pruefen.sh` prüft die Form des Treibers mit, und eine Änderung an ihm
  entwertet den Prüfvermerk wie eine an den Bauskripten. Bisher lebte der
  Treiber nur im Arbeitsbereich einer Sitzung.
- **Das Rundenpaket:** `python3 runde.py --packen ZIEL` legt einen Ordner mit
  der fertigen, ad hoc gesiegelten Probe-Kopie, den Prüfdaten, dem Skript, einer
  Anleitung und den Prüfsummen an. Auf dem anderen Mac genügt
  `python3 runde.py --laufen` — ohne Xcode; im Gast wird nichts signiert, nur
  die Quarantäne des Ordners entfernt. Es gelten dieselben Läufe und
  Erwartungen wie hier; Rechner, Touch ID und die Bedingung der Wicklung dieses
  Macs stehen in der Bilanz, und die Erwartung an die Bedingung folgt dem
  Gerät: ohne angelernte Finger „Anmeldepasswort“, sonst „Touch ID oder
  Anmeldepasswort“.

## [1.7.7 (66)] - 2026-09-16

Das Prüfwerk ohne Rest: Der Entsperr-Prüfstand sagt, was er sieht, jeder
Prüfstand nennt sein Paket als erste Zeile, und die Prüfungen warten auf
Signale statt auf die Uhr. Am Verhalten der App ändert sich nichts.

### Changed

- **Der Entsperr-Prüfstand misst das Verhalten, nicht einen Knopf, den er
  nicht sehen kann:** Die Knöpfe des Freigabeblatts sind SwiftUI-Knöpfe und
  erscheinen im Bedienungshilfen-Baum des eigenen Prozesses nur als Geometrie
  ohne Rolle und Namen. Seit 1.4.9 suchte der Prüfstand dort einen Knopf
  „Entsperren“ und meldete ihn dreimal je Lauf als nicht gefunden, ohne dass
  etwas falsch war. Jetzt prüft er, was zählt: ⏎ bei leerem Feld löst nichts
  aus, ⏎ nach dem Tippen löst aus — und sagt in einer Hinweiszeile, warum der
  Knopf selbst nicht gelesen wird. Die Prüfstandsrunde meldet damit kein
  „bekanntes ✗“ mehr.
- **Die Paketzeile steht vor der Schranke:** Jeder Prüfstand nennt Kennung,
  Fassung, Quellenstand und Werkzeugstand seines Pakets als erste Zeile — auch
  der Lauf, den die Schranke abweist, und der erste Start ohne eigenen Ordner,
  vor dem bisher die Schranke sprach.
- **Die Prüfungen warten ohne Uhr:** Zwölf Wartestellen in acht Suiten warteten
  feste Zeit oder liefen in Schleifen still aus. Jetzt erzwingen sie, was
  fällig ist (der entprellte Sicherungsweg auf Zuruf, verschiedene Stempel über
  die angehaltene Prüfuhr, Fortsetzungen statt Schleifen an der Naht der
  Rückmeldungen), oder sie warten mit einer gemeinsamen Hilfe, die bei Ablauf
  benennt, was nicht eingetreten ist. Eine Prüfung misst die Entprell-Frist
  bewusst mit der Uhr und behält sie.

## [1.7.6 (65)] - 2026-09-16

Die Behebungen nach der zwölften externen Code-Review an 1.7.5 (64): Die
Bauidentität kennt Debug und Release, die Einrichtung sagt, welche Wicklung
dieses Macs wirklich entstand, und ob Touch ID eingerichtet ist, wird im
Augenblick bestimmt — die Wicklung trägt ihre Bedingung.

### Fixed

- **Die Bauidentität unterscheidet Debug von Release (N61-01, Rest):** Der
  Werkzeugstand nannte als Ziel immer „release“, auch für ein mit `--debug`
  gebautes Paket; ein solches Paket trug denselben Quellen- und Werkzeugstand
  und dieselbe Bindung wie das Release und hätte die Vorprüfung der
  Beglaubigung bestanden. Jetzt gehört die Konfiguration zum Werkzeugstand,
  das Paket trägt sie mitsigniert (`UPKonfiguration`), `beglaubigen.sh`
  verlangt „release“ und benennt einen Debug-Bau, und `bauen.sh` schnürt einen
  Debug-Bau weder signiert noch als Abbild noch zur Installation. Nachgewiesen
  am nicht gestarteten Debug-Paket: vorher bestanden, jetzt abgewiesen.
- **Schritt 2 sagt, welche Wicklung dieses Macs wirklich entstand (N64-02):**
  Wurde die Wicklung gar nicht versucht — keine Secure Enclave, oder der
  Prüfstand meidet sie —, galt „kein Grund“ als „Wicklung da“, und das Blatt
  versprach das Anmeldepasswort; die Meldung nach dem Einschalten ebenso.
  Jetzt liefert die Vorbereitung ein Ergebnis mit drei Fällen — angelegt (mit
  Touch ID oder mit dem Anmeldepasswort), nicht verfügbar, gescheitert mit
  Grund —, und Blatt wie Meldung lesen daraus: Ohne Wicklung heißt es „Beim
  Start ist deshalb die Passphrase fällig.“
- **Ob Touch ID eingerichtet ist, wird im Augenblick bestimmt (N64-01):** Der
  Wert wurde einmal je Start gemerkt. Wer Touch ID nach dem Start einrichtete
  und die Wicklung unter „Dieser Mac“ aus- und wieder einschaltete, bekam die
  Bedingung „Anmeldepasswort allein“ noch einmal — entgegen dem Fußtext des
  Schalters. Jetzt wird die Fähigkeit bei jedem Anlegen frisch gefragt (rund
  eine Millisekunde); eine Sperre nach zu vielen Fehlversuchen oder eine
  getrennte Tastatur mit Touch ID gilt dabei als eingerichtet. Und die Wicklung
  dieses Macs trägt ihre Bedingung als Feld: Schalter, Wicklungsliste,
  Entsperr-Knopf und Fußtext beschreiben die liegende Wicklung — bleibt sie
  hinter dem Gerät zurück, sagt der Fuß, dass Aus und wieder An sie umstellt.
  Dateien aus früheren Fassungen ohne das Feld öffnen unverändert; dort gilt
  weiter, was das Gerät kann.

## [1.7.5 (64)] - 2026-09-16

Die Verschlüsselung lässt sich jetzt auch auf einem Mac ohne eingerichtete
Touch ID einschalten — MacBook Neo ohne Touch ID, Mac mini und Mac Studio mit
einer Tastatur ohne Sensor, eine virtuelle Maschine.

### Fixed

- **Verschlüsselung ohne Touch ID (B32):** Beim Einschalten legt die App
  neben Passphrase und Wiederherstellungsschlüssel eine Wicklung für diesen
  Mac in der Secure Enclave an. Ihre Zugriffsbedingung verlangte bisher die
  angelernten Finger oder das Anmeldepasswort — und ließ sich ohne
  eingerichtete Touch ID gar nicht anlegen. Weil die Einrichtung daran
  scheiterte, blieb das Blatt mit „Fehler bei der Authentifizierung.“ stehen;
  ein Weg ohne die Wicklung fehlte. Jetzt folgt die Zugriffsbedingung dem
  Gerät: mit eingerichteter Touch ID wie bisher, ohne sie das Anmeldepasswort
  allein. Und die Wicklung dieses Macs ist keine Bedingung mehr: Gelingt sie
  nicht, wird ohne sie eingerichtet, das Blatt sagt vorher den Grund und den
  Weg („Beim Start ist die Passphrase fällig; unter Verschlüsselung → Dieser
  Mac lässt sie sich später einschalten“), die Meldung nach dem Einschalten
  wiederholt ihn. Die Wörter folgen dem Gerät: Auf einem Mac ohne Touch ID
  heißt der Schalter „Mit dem Anmeldepasswort öffnen“, und nirgends wird
  Touch ID versprochen, wo es keines gibt. Gemessen in einer virtuellen
  Maschine mit macOS 27.0 ohne Touch ID; dort scheiterte die bisherige
  Zugriffsbedingung, die neue legt an.
- **Die Einrichtung sagt, womit dieser Mac beim Start öffnet:** Ein eigener
  Abschnitt „Dieser Mac“ in der Frage der Ersteinrichtung und in Schritt 2
  vor dem Einschalten nennt es unmissverständlich — auf einem Mac ohne
  eingerichtete Touch ID: „Beim Start öffnet deshalb das Anmeldepasswort
  dieses Macs die Planung — dasselbe Passwort wie bei der Anmeldung am Mac“ —,
  und die Meldung nach dem Einschalten wiederholt es. Bisher stand das nur in
  einem Nebensatz.

## [1.7.4 (63)] - 2026-09-16

Bauidentität nach der elften externen Code-Review an 1.7.2 (61): Prüfvermerk,
Paket und Beglaubigung tragen jetzt denselben Werkzeugstand, der Prüfbau ist
gebunden wie das Paket, und jeder Prüfstand nennt das Paket, an dem er läuft.

### Changed

- **Prüfung und Paket tragen den Werkzeugstand (N61-01):** Der Stand der
  Quellen band bisher, *welche* Quellen geprüft und gebaut wurden — nicht,
  *womit*. Ein Wechsel von Xcode, Swift oder SDK zwischen Prüfung und Bau
  entwertete den Prüfvermerk nicht, und der Prüfbau lief ohne die
  Linkerargumente des Pakets. Jetzt liegt die Bauumgebung an einer Stelle
  (`bauumgebung.sh`, von den drei Skripten eingelesen): Prüfbau und Paket
  bekommen dieselben Linkerargumente, der Prüfvermerk nennt Werkzeugstand
  (Xcode, Swift, SDK, Mindestsystem, Ziel, Linker) und die Bindung des
  geprüften Programms, das Paket trägt den Werkzeugstand mitsigniert in seiner
  Info.plist (`UPWerkzeugstand`), und die Beglaubigung verlangt, dass Vermerk,
  Paket und der bauende Rechner denselben tragen — sonst wird nichts
  eingereicht.
- **Jeder Prüfstand nennt sein Paket:** Die erste Zeile eines Prüfstandslaufs
  sagt Kennung, Fassung, Quellenstand und Werkzeugstand des laufenden Pakets.
  Im Releasebericht steht damit, welches Paket die Prüfstandsrunde bekam.

## [1.7.3 (62)] - 2026-09-16

Behebungen nach der elften externen Code-Review an 1.7.2 (61): Der Stand vom
iPad und die Entscheidungen am Mac messen sich an einem Zeitstempel je
Vorhaben — kein Widerrufen setzt ihn mehr zurück, und das Vorhaben-Blatt
schreibt nur, was darin geändert wurde.

### Fixed

- **Kein Widerrufen senkt einen Statusstempel (N58-01, Rest):** Seit 1.7.1
  trägt ein Vorhaben, dessen Haken oder Kommentar ein Widerrufen ändert,
  einen frischen Stempel. Ein Vorhaben, das dabei gleich blieb, kam aber mit
  dem Stempel der Momentaufnahme zurück — auch wenn es inzwischen einen
  jüngeren trug. Wer einen Haken setzte, ihn widerrief und dann ein zweites
  Mal widerrief (etwa eine Titeländerung davor), setzte den Stempel damit auf
  den alten Stand zurück, und ein liegengebliebener Stand vom iPad gewann
  wieder gegen die jüngere Entscheidung. Jetzt behält, was gleich bleibt, den
  jüngeren seiner Stempel; als neu entschieden gilt weiterhin nur, was sich
  ändert. Eine Eigenschaftsprüfung über zweihundert zufällige Folgen aus
  Handlungen und Rücknahmen bezeugt: Kein Zurücklegen senkt den Stempel eines
  Vorhabens, das bleibt.
- **Das Vorhaben-Blatt schreibt nur, was darin geändert wurde:** „Übernehmen“
  schrieb Haken und Kommentar aus dem Blatt immer zurück — auch unberührt —
  und stempelte sie frisch, sobald sie vom Bestand abwichen. Ein Stand vom
  iPad, der die Planung erreicht, während das Blatt offen steht, wäre damit
  überschrieben worden. Jetzt gelten für die beiden Felder, die sich App und
  Ansicht teilen, dieselbe Regel wie für den Prüfungstermin: Geschrieben wird
  nur, was das Blatt gegenüber seinem Ausgangsstand geändert hat. Ein Weg, auf
  dem das bisher geschah, ist nicht bekannt; die Schranke steht für jeden, der
  kommt.

## [1.7.2 (61)] - 2026-09-16

Dialoge, die aus einem Blatt aufgehen, sind jetzt Bögen an diesem Blatt; und
solange ein Blatt offen ist, ruht das Widerrufen im Hauptfenster.

### Fixed

- **Druck- und Dateidialoge aus einem Blatt als Bögen.** Der Druckdialog des
  Sitzplan-Editors ging als freies Fenster über dem Blatt auf, größer als das
  Blatt und auf einer anderen Fensterebene; sein durchscheinender Rand lag auf
  zwei verschieden hellen Untergründen und flackerte. Dasselbe galt für jeden
  Sichern- und Öffnen-Dialog aus einem Blatt: Sitzplan als PDF, Kursdatei im
  Klassen-Blatt, Material im Vorhaben-Blatt, das Wiederherstellungsblatt, die
  Nachwahl. Jetzt gilt eine Regel: Ist das vorderste Fenster ein Blatt, hängt
  der Dialog als Bogen daran; aus dem Hauptfenster bleibt er, was er war.
  Liegt gerade eine Rückfrage auf dem Blatt, wartet der Dialog, bis sie zu ist.
  Ein Öffnen-Dialog behält seine Mindestbreite und steht dann mittig über
  einem schmaleren Blatt — das ist das Verhalten des Systems.
- **Widerrufen bei offenem Blatt.** Das Vorhaben-Blatt puffert seinen Entwurf;
  ⌘Z änderte derweil die Planung dahinter, und „Übernehmen“ schrieb den
  Entwurf über den zurückgelegten Stand. Jetzt ruht das Widerrufen und
  Wiederholen des Hauptfensters, solange ein Blatt offen ist — der Verlauf
  bleibt stehen und gilt wieder, sobald das Blatt zu ist. Der Sitzplan-Editor
  führt weiterhin seinen eigenen Verlauf; ein Textfeld mit Schreibmarke behält
  seine Rücknahme.

## [1.7.1 (60)] - 2026-09-15

Behebungen nach der zehnten externen Code-Review an 1.6.0 (58). Der Schutz vor
dem Überschreiben erkennt einen verschlüsselten Behälter jetzt nach derselben
Regel wie die Ansicht fürs iPad, das Widerrufen legt Inhalt zurück, aber keine
veraltete Autorität, und ein wiederholtes Löschen nimmt den Sitzplan mit, der
dann da ist.

### Fixed

- **Eine Deutungsregel für alle (N57-01, Rest):** Ob eine Datei ein
  verschlüsselter Behälter ist, entschied die App an Byte — am Anfang, in einem
  Fenster von 64 Byte, an einer Zeichenfolge irgendwo in der Datei. Ein
  umformatierter und abgeschnittener Behälter fiel damit durch und galt als
  Klartext, der ersetzt werden darf; ein unversehrter Behälter mit
  Byte-Reihenfolgemarke, Ausweichschreibung im Typnamen oder mehr Leerraum
  davor ebenso, obwohl die App ihn öffnete. Jetzt gilt an allen siebzehn
  Stellen die Regel, die die Ansicht seit je hat: deuten, dann das Feld `typ`
  lesen. Und was sich nicht deuten lässt, ist kein Klartext: Der Schutz sperrt
  dann und sagt es („lässt sich nicht deuten — weder als Planung noch als
  Behälter“); nur eine leere Datei darf beschrieben werden. Dasselbe gilt für
  die Sitzplandatei und die Statusdatei der Ansicht.
- **Widerrufen legt Inhalt zurück, keine Autorität (N58-01):** Haken und
  Kommentar eines Vorhabens tragen einen Zeitstempel, an dem sich der Stand
  vom iPad misst. Ein Widerrufen setzte die ganze Momentaufnahme zurück, mit
  dem alten Stempel — ein liegengebliebener iPad-Stand, älter als das
  Widerrufen, gewann dann gegen die jüngere Entscheidung und wurde
  geschrieben. Jetzt trägt jedes Vorhaben, dessen Haken oder Kommentar sich
  durch Widerrufen oder Wiederholen ändert, einen frischen Stempel, nie einen
  älteren; alles andere behält seinen — auch ein Vorhaben, das ein Widerrufen
  nur zurückholt.
- **Wiederholtes Löschen nimmt den Sitzplan, der da ist (N58-02):** Wer einen
  Kurs samt Sitzplan löschte, das Löschen widerrief, den Sitzplan neu
  anlegte und dann Wiederholen und Widerrufen drückte, bekam den alten
  Sitzplan zurück; der neue war fort. Der Löschschritt hatte den Sitzplan beim
  Löschen festgehalten. Jetzt greift das Wiederholen den Sitzplan, der dann
  liegt, und das Widerrufen bringt genau den zurück — beim Kurs wie beim
  eigenständigen „Sitzplan löschen“. Und ein Kurs ohne Sitzplan trägt den
  Schritt genauso: Ein nach dem Widerrufen angelegter Sitzplan reist beim
  Wiederholen mit, statt verwaist liegenzubleiben.

### Changed

- **Benannt, nicht gebaut:** Die Rettung „Fassung davor“ (`planung-vorher.json`)
  hält genau eine Sicherung; ⌘Z, während das Vorhaben-Blatt offen steht,
  ändert die Planung hinter dem Blatt. Das
  Zweite wird in 1.7.2 gebaut.

## [1.7.0 (59)] - 2026-09-15

Die Anpassung an Xcode 27 und Swift 6.4. Keine neue Funktion, keine
Behebung an der Sache — dieselbe App, mit der neuen Werkzeugkette gebaut.

### Changed

- **Gebaut mit Xcode 27.0 (Swift 6.4, SDK macOS 27).** Programm und Prüfungen
  übersetzen ohne eine einzige Warnung; die vierzehn Stellen, die die neue
  Werkzeugkette an 1.6.0 (58) anmerkte, sind bereinigt (Hauptakteur-Isolation
  an örtlichen Funktionen eines Prüfstands, eine veraltete Überladung von
  `withValue`, zwei Prüfzeilen). Das **Mindestsystem bleibt macOS 26.0**: gebaut
  gegen das SDK 27, lauffähig ab 26 — und das Paket benennt beides getrennt
  (`-platform_version macos 26.0 27.0`), weil der neue `swift build` sonst das
  Mindestsystem als Bau-SDK eintrüge. Die Nummer hebt MINOR, weil ein Sprung
  der Werkzeugkette einer ist.
- **`pruefen.sh` zählt die Warnungen.** Der Prüflauf übersetzt Programm und
  Prüfungen frisch und schreibt „Warnungen (…): 0“ in den Vermerk; jede Warnung
  ist ein Befund, und `beglaubigen.sh` verlangt die Zählung.
- **Eine Prüfsuite ohne Uhr.** „Entprellte Eingaben“ wartete mit `Task.sleep`
  darauf, dass eine Aufgabe auf dem Hauptakteur drankommt — unter Swift 6.4
  kam sie im vollen Parallellauf zufällig nicht dran, und die Prüfung kippte,
  ohne dass etwas falsch war. Jetzt wird erzwungen, was fällig ist, und
  geprüft, was dabei geschieht.

## [1.6.0 (58)] - 2026-09-14

Widerrufen und Wiederholen — für die Planung und für die Sitzpläne. Dazu die
Behebungen nach der neunten externen Code-Review an 1.5.7 (57).

### Added

- **„Widerrufen“ und „Wiederholen“ im Menü „Bearbeiten“ (⌘Z, ⇧⌘Z).** Bisher
  standen die beiden Einträge blass da: Die App hat nie eine Rücknahme
  angemeldet. Jetzt lässt sich jeder Handgriff zurücknehmen — Vorhaben
  verschieben, einsetzen, löschen, kennzeichnen, Kurse und Fächer ändern,
  Farben wählen, Ferien und Sperrzeiten pflegen. Der Eintrag nennt, was er
  zurücknimmt: „Widerrufen: Vorhaben entfernen“. Der Verlauf reicht fünfzig
  Schritte zurück und gilt für die Sitzung.
- **Auch im Sitzplan.** Das Blatt führt seinen eigenen Verlauf: Umbenennen,
  Hinzufügen und Entfernen eines Tisches je ein Schritt, ein Zug mit der Maus
  ebenfalls einer — und wer die Pfeiltasten hält, nimmt den ganzen Weg auf
  einmal zurück. Solange das Blatt steht, gehört ⌘Z ihm; ein Textfeld mit
  Schreibmarke behält seine eigene Rücknahme.
- **Ein entfernter Sitzplan kommt zurück.** Wird ein Kurs samt Sitzplan
  entfernt, holt „Widerrufen“ beides zurück; ebenso nach „Sitzplan entfernen“.
  Ist die Ablage der Sitzpläne gerade nicht zu haben, wird der Schritt gar
  nicht erst genommen und die App sagt, warum — ein halbes Zurück gibt es
  nicht.

### Fixed

- **Erkennen ist nicht Erlauben (N57-01):** Der Schutz vor dem Überschreiben
  gab eine verschlüsselte Datei schon dann zum Ersetzen frei, wenn ihr Anfang
  die Kennung der Sitzung nannte — auch dann, wenn die App sie gar nicht
  öffnen kann, etwa weil sie aus einer neueren Fassung stammt oder
  abgeschnitten ist. Jetzt gibt allein die Regel des Lesers frei. Und die
  Meldung sagt, was wirklich los ist („stammt aus einer neueren Fassung“)
  statt „liegt unter einem anderen Schlüssel“.
- **Veraltete Rückmeldungen der Autosicherung (N57-02):** Geschrieben wurde
  schon immer in fester Reihenfolge; gemeldet wurde, wer zuletzt fertig war.
  Ein alter Erfolg konnte damit einen frischen Fehlschlag löschen. Jetzt trägt
  jede Rückmeldung ihre Nummer, und ältere gelten nicht mehr.

## [1.5.7 (57)] - 2026-09-14

Behebungen nach der achten externen Code-Review an 1.5.6 (56). Der Schutz vor
dem Überschreiben erkennt jetzt in jedem Fall denselben Schlüssel wie der
Leser, und die Autosicherung unterscheidet ihre Fassungen am Inhalt statt am
Zeitstempel.

### Fixed

- **Der Schutz konnte den falschen Schlüssel ablesen (N56-01):** Er hat die
  Schlüsselkennung im Kopf der Datei gesucht, statt sie an ihrer Stelle zu
  lesen. Stand in der Datei ein eingebettetes Objekt mit einer zweiten
  Kennung — etwa nachdem ein fremdes Werkzeug sie angefasst hat —, nahm er
  diese; der Leser der App nimmt dagegen immer die oberste. Damit hätte eine
  Sitzung mit dem falschen Schlüssel schreiben dürfen, während die mit dem
  richtigen abgewiesen wurde. Jetzt liest der schnelle Weg den Anfang der
  Datei Feld für Feld: Nur wenn er genau so beginnt, wie diese App ihn
  schreibt, gilt die Kennung — sonst wird die ganze Datei gedeutet wie beim
  Lesen.
- **Zwei Änderungen in derselben Millisekunde (N56-02):** Die Autosicherung
  hat am Zeitstempel der Planung erkannt, ob der Stand schon auf der Platte
  liegt. Der Stempel sagt aber, *wann* zuletzt geändert wurde, nicht *was*:
  Zwei Änderungen unmittelbar nacheinander tragen denselben. Die zweite galt
  dann als längst gesichert und wurde stillschweigend übergangen — auch die
  Nachfrage beim Beenden hätte sie nicht bemerkt. Jetzt vergleicht die
  Sicherung den Inhalt selbst, und die Sitzung zählt ihre Änderungen mit;
  der Zeitstempel bleibt, was er ist: die Angabe, wann zuletzt geändert wurde.

## [1.5.6 (56)] - 2026-09-14

Behebungen nach der siebten externen Code-Review an 1.5.5 (55). Die vier
Befunde der sechsten Review sind dort geschlossen; neu ist ein Befund am
Formwächter, der mit 1.5.5 hinzugekommen war: Er erkannte nicht jede
verschlüsselte Datei als solche, und was er nicht einsehen konnte, hielt er
für gar nichts.

### Fixed

- **Der Formwächter erkannte nicht jede verschlüsselte Datei (N55-01):** Er
  hat einen Behälter allein an seinen ersten Byte erkannt, der Leser der App
  dagegen am Feld `typ` in der Datei. Eine verschlüsselte Planung, die ein
  fremdes Werkzeug umformatiert hat — etwa nach einer Wiederherstellung —,
  galt dem einen als Schutz und dem anderen als Klartext; der Wächter hätte
  sie ersetzen lassen. Jetzt deutet er nach derselben Regel wie der Leser: Der
  Kopf entscheidet den Regelfall, sonst wird die ganze Datei gelesen und
  gedeutet.
- **Was sich nicht einsehen ließ, galt als gar nichts (N55-01):** Scheiterte
  das Öffnen, Messen oder Lesen einer Datei, nahm der Wächter an, dort liege
  nichts — und ließ schreiben. Eine verschlüsselte Planung, die sich nicht
  mehr lesen ließ, wurde so ersetzt, ohne Rettungskopie. Jetzt sperrt jeder
  Fehlschlag; die Meldung nennt die Datei und den Weg hinaus. Die
  Autosicherung ruht dabei, überschrieben wird nichts.

### Changed

- Die Deutung einer liegenden Datei steht an einer Stelle. Wächter und Leser
  teilen dieselbe Vorprüfung, und eine Prüfung hält beide über eine Tabelle
  von Fällen gegeneinander: Was der Leser für einen Behälter hält, darf der
  Wächter nie für Klartext halten, und ein Lesefehlschlag nie für
  „darf ersetzt werden“.

## [1.5.5 (55)] - 2026-09-13

Behebungen nach der sechsten externen Code-Review an 1.5.4 (54). Ein
Ablageordner, den es noch nicht gibt, ist kein unlesbarer: Die erste
Inbetriebnahme läuft wieder an. Der Weg aus einer gesperrten Ablage liest den
bisherigen Stand danach neu ein, statt eine leere Sitzung darüber schreiben zu
lassen. Und kein Schreibweg ersetzt mehr eine versiegelte Datei durch Klartext.

1.5.4 (54) wurde am Tag der Veröffentlichung zurückgenommen; seine Behebungen
sind hier enthalten.

### Fixed

- **Der erste Start sperrte die Ablage (N54-02):** Seit 1.5.4 galt ein
  Ablageordner, der sich nicht auflisten ließ, als unbekannt — und ein Ordner,
  den es noch gar nicht gibt, ließ sich ebenso wenig auflisten. Eine frisch
  eingerichtete App sperrte darum beim ersten Start ihre eigene, leere Ablage,
  und der Ausweg scheiterte an derselben Stelle. Jetzt wird die Lage des
  Ordners vor dem Auflisten festgestellt: Fehlt er, läuft der Start gewöhnlich
  an und die erste Sicherung legt ihn an; jeder andere Grund sperrt weiterhin.
- **Der Ausweg ließ die Sitzung leer zurück (N54-01):** „Unterbrochenen
  Übergang beiseitelegen“ nahm die Sperre, las aber nichts nach — die Sitzung
  blieb ohne Planung und ohne Schlüssel und hätte über den bewahrten Stand
  geschrieben. Jetzt verhält sich der Ausweg wie ein Neustart: Wiederanlauf,
  Lesen, nötigenfalls Entsperren, Lesezeichen und Sitzpläne; erst dieser Weg
  gibt die Ablage wieder frei. Eine Meldung nennt, was beiseitegelegt wurde
  und was danach gilt.
- **Ein gelungenes Einsetzen gab sich als Sperre aus (N54-03):** Hatte die
  Zweitschrift für eine fehlende Marke getragen, scheiterte das Aufräumen
  daran, dass die Marke nicht mehr zu entfernen war — obwohl alles eingesetzt
  und geprüft war. Was schon fort ist, gilt jetzt als fort.
- **Ein Zwilling ohne Marke wurde stillschweigend entfernt (N53-02):** Ob eine
  Marke nie geschrieben wurde oder nur nicht mehr liegt, sagt der Ordner
  nicht, und eine neu angelegte Datei hinterlässt keinen Vorgänger. Jede Spur
  eines Übergangs ohne deutbare Marke sperrt jetzt; entfernt wird nichts, und
  der Ausweg im Menü führt heraus.

### Added

- **Formwächter:** Kein unmittelbarer Schreibweg ersetzt eine versiegelte
  Datei durch Klartext oder durch einen fremden Schlüssel. Geprüft wird am
  Kopf der liegenden Datei, der Übergang des Schutzes bleibt ausgenommen.
  Trifft der Wächter zu, ruht die Autosicherung und nennt den Grund.

## [1.5.4 (54)] - 2026-09-13

**Zurückgenommen am 13.09.2026.** Diese Fassung sperrt beim ersten Start in
einem noch nicht angelegten Ablageordner die Ablage und lässt sich dann nicht
in Betrieb nehmen; wer sie schon benutzt, ist davon nicht betroffen. Release
und Tag sind aus dem Repository entfernt, veröffentlicht ist wieder 1.5.3 (53).
Die Behebungen unten gehen in der nächsten Fassung auf.

Behebungen nach der fünften externen Code-Review an 1.5.3 (53): Eine Sperre,
die der Start setzt, gilt jetzt für jeden Weg in die Ablage und nicht nur für
die Autosicherung; dafür gibt es einen ausdrücklichen Weg zurück. Fehlt die
Marke eines unterbrochenen Übergangs oder lässt sie sich nicht einsehen, wird
nichts mehr angenommen und nichts mehr angerührt. Und die Marke wird doppelt
geschrieben.

### Fixed

- **Die Sperre erreichte nicht jeden Schreiber (N53-01):** Konnte der Start
  keinen stimmigen Stand feststellen, ruhte die Autosicherung — Sitzpläne,
  Lesezeichen, Rettungskopien und das Nachziehen der Nebendateien liefen
  trotzdem. Eine neue Sitzung ohne Schlüssel hätte dabei einen versiegelten
  Sitzplan durch einen unverschlüsselten ersetzt, und zwar in genau dem
  Ordner, für den die Meldung zusagte, es werde nichts angerührt. Die Lage der
  Ablage liegt jetzt an einer Stelle, an der alle fragen; sie beginnt gesperrt
  und wird erst frei, wenn der Wiederanlauf es belegt. In einer gesperrten
  Ablage wird auch keine Planung mehr angelegt oder geöffnet.
- **Fehlende Beweislage galt als heiler Ordner (N53-02):** Eine fehlende Marke
  neben liegenden Vorgängern führte ins gewöhnliche Laden; ein Ordner, der
  sich nicht auflisten ließ, sah aus wie ein leerer; und aus dem Fehlen von
  Vorgängern wurde geschlossen, dass nichts eingesetzt sei — obwohl eine neu
  angelegte Datei keinen hinterlässt. Jede Spur eines Übergangs ohne deutbare
  Marke sperrt jetzt, ein Fehler beim Auflisten wird gemeldet statt verschluckt.

### Added

- **Ein Weg aus der Sperre:** „Ablage → Unterbrochenen Übergang beiseitelegen“
  zählt in einer Rückfrage auf, was im Weg liegt, und legt es unter
  Stempelnamen neben die Planung. Gelöscht wird nichts; erst wenn alles
  umgezogen ist, schreibt die App wieder.
- **Eine Zweitschrift der Marke:** Der Moment, ab dem der neue Stand gilt,
  steht doppelt auf der Platte. Ist eine der beiden nicht mehr zu deuten,
  trägt die andere — eine Sperre kostet Arbeitszeit, und ein doppelter Fehler
  ist seltener als ein einfacher.

## [1.5.3 (53)] - 2026-09-13

Behebungen nach der vierten externen Code-Review an 1.5.2 (52): Ein
Wiederanlauf, der die Marke nicht mehr deuten kann, rührt nichts mehr an,
statt den Weg zurück zu verschütten; der Einsetzweg prüft jede Datei vor und
nach dem Tausch; die Schreibsperre eines offenen Übergangs gilt jetzt für
jede Änderung an der Ablage, nicht nur für die drei Hauptwege; Zwillinge und
Marke werden auf die Platte gezwungen; und der Stand der Quellen bricht ab,
statt unvollständig zu gelten.

### Fixed

- **Unbrauchbare Marke nach halbem Einsetzen (N52-01):** Eine Marke, die sich
  nicht deuten ließ, kam mit den Zwillingen ins Register, und die Meldung
  sagte „es gilt der bisherige Stand“ — auch wenn ein Teil der Dateien schon
  den neuen trug. Der nächste Start fand dann keine Marke mehr und entfernte
  die Vorgänger als Rest eines vollendeten Einsetzens: der einzige Weg zurück
  war fort. Jetzt bleibt alles liegen, solange ein Vorgänger da ist; es wird
  nichts geladen und nichts geschrieben, und die Meldung sagt, was zu prüfen
  ist. Ist eine schon eingesetzte Datei beschädigt, geht der Rückweg trotzdem
  über ihren Vorgänger.
- **Nachholen ohne Prüfung (N52-02):** Das Einsetzen prüfte die Prüfsumme nur,
  wenn kein Zwilling lag. Ein Zwilling, den eine Wiederherstellung, ein
  Abgleichdienst oder ein Datenträgerfehler nach der Marke verändert hatte,
  wurde im laufenden Programm ungeprüft übergetauscht. Jetzt prüft derselbe
  Weg vor dem Tausch und liest danach zurück — beim ersten Versuch, beim
  Nachholen und beim Wiederanlauf gleich; ein Vorgänger fällt erst, wenn
  belegt ist, dass sein Nachfolger richtig liegt.
- **Schreibwege um die Sperre herum (N52-03):** Die Sperre eines offenen
  Übergangs hing an drei Diensten. Das Nachziehen der Nebendateien nach dem
  Entsperren, das Beiseitelegen eines beschädigten Stands, das Entfernen und
  Beiseitelegen von Lesezeichen und Sitzplänen sowie die Rettungskopien
  änderten Dateien der Generation daran vorbei. Jetzt fragt die Ablage selbst,
  an jeder Stelle, die etwas ändert.
- **Stand der Quellen ohne Abbruch (N52-04):** Scheiterte eine Aufzählung oder
  eine Prüfsumme, kam trotzdem eine Kennung heraus, und `./pruefen.sh --stand`
  endete stets erfolgreich — ein unvollständiger Stand hätte als vollständige
  Herkunft gegolten. Jetzt zählt jede Stufe: kein Stand, kein Prüfvermerk,
  kein Paket.

### Changed

- **Dauerhaftigkeit des Übergangs:** Zwillinge und Marke werden vor dem
  jeweils nächsten Schritt auf die Platte gezwungen. Der Moment, ab dem der
  neue Stand gilt, übersteht damit auch einen Stromausfall, nicht nur das Ende
  des Prozesses. Nur im Übergang, nicht bei jeder Sicherung.
- **Aufräumen vor der Marke:** Das vollendete Einsetzen entfernt erst die
  Vorgänger, dann die Marke. Ein Vorgänger ohne Marke stammt damit aus keinem
  sauberen Abschluss mehr; er wird gestempelt neben der Planung verwahrt
  (`…-vorgaenger-<Stempel>.json`) und folgt jedem weiteren Wechsel des
  Schutzes, statt gelöscht zu werden.
- **Der Wiederanlauf sagt, was er getan hat:** „zurückgenommen“, „beiseite­
  gelegt“, „verwahrt“, „blockiert“ und „zwei Stände“ sind fünf verschiedene
  Meldungen statt einer.

## [1.5.2 (52)] - 2026-09-13

Behebungen nach der dritten externen Code-Review an 1.5.1 (51): Der
Übergabestand bekommt einen Rückweg und eine Schreibsperre, die Marke wird
geprüft statt geglaubt, die Rückfrage zu Klartext-Sitzplänen ist eine Grenze
der Platte, die Bewahrungskopie gehört zur Generation, die Ansicht hält
fremde Fehlerpfade von der Sitzung fern, und das Paket trägt den Stand seiner
Quellen.

### Fixed

- **Übergeben, nicht eingesetzt (N51-01):** Blieb ein Übergang nach der Marke
  unvollendet, schrieben Autosicherung, Sitzpläne und Lesezeichen daran
  vorbei — ein liegengebliebener Zwilling hätte beim nächsten Start Jüngeres
  ersetzt, und ein Wiederanlauf, der nicht vollenden konnte, meldete „es gilt
  der bisherige Stand“, obwohl schon getauschte Dateien den neuen trugen.
  Jetzt ruht jedes Schreiben, bis der Übergang eingesetzt ist; jeder
  Schreibanlass holt das Einsetzen zuerst nach, die Werkzeugleiste nennt den
  Grund. Das Einsetzen behält jedes ersetzte Original als
  `<name>.vorgaenger`, bis die Marke fort ist; kann der nächste Start nicht
  vollenden, stellt er die Vorgänger zurück — der alte Stand gilt dann
  wirklich —, und fehlt ein Vorgänger, lässt er alles liegen und sagt, dass
  zwei Stände liegen (E53, E54).
- **Die Marke wird geprüft, nicht geglaubt (N51-02):** Der Wiederanlauf setzt
  nur Einträge ein, die Namen der Generation sind — kein Pfad, nicht die
  Marke, kein Zwilling, kein Vorgänger —, einmalig, mit einer Prüfsumme aus
  64 Hexziffern oder ohne; sonst kommt die Marke beiseite wie eine unlesbare,
  ehe etwas angerührt wird.
- **Die Bewahrungskopie gehört zur Generation (N51-03):** Ein Übergang fragt
  zuerst die Sitzpläne an — ihr Dienst holt dabei eine ausstehende Kopie des
  Originals nach — und zählt dann das Register; die Kopie lag sonst außerhalb
  der Generation, beim Erneuern unter dem alten Schlüssel (E56).
- **Die Rückfrage zu Klartext-Sitzplänen ist eine Grenze der Platte (F04):**
  Solange die Frage offen ist, geht der Klartext in keine Generation, und das
  Angleichen der Wicklung dieses Macs nach dem Entsperren wartet auf die
  Antwort (E55). Bisher konnte es die unbestätigten Pläne versiegeln, ehe die
  Frage beantwortet war.
- **Ansicht — fremde Fehlerpfade (F05):** Das Lesen aus dem Gerätespeicher
  ändert keinen Zustand mehr; die Wiederaufnahme setzt Sperre und Meldung erst,
  wenn die Planung noch ihre ist, und der Fehlerpfad des Merkens prüft die
  Zugehörigkeit wie der Erfolgspfad. Eine inzwischen geöffnete Planung verlor
  sonst das Merken bis zum Neuladen und bekam eine fremde Warnung.

### Changed

- **Das Paket trägt den Stand seiner Quellen (N51-04):** `bauen.sh` schreibt
  ihn als `UPQuellenstand` in die `Info.plist`, mitsigniert; `beglaubigen.sh`
  verlangt, dass er der aktuelle ist — und damit der des Prüfvermerks —, und
  hält in der Zusammenfassung Quellenstand und CDHash fest (E57).
- Der Prüfhaken des Übergangs feuert nach jedem Tausch, nicht nur nach dem
  ersten; die Prüfungen halten jede Tauschgrenze fest.

## [1.5.1 (51)] - 2026-09-12

Der Übergabestand mit Generationen: Jeder Übergang des Schutzes — Einschalten,
Erneuern, Passphrase ändern, Wicklung dieses Macs, Aufheben — gilt in einem
einzigen Moment, und ein Neustart vollendet oder verwirft, was ein Abbruch
offen ließ. Damit entfällt das Restrisiko, das 1.4.9 und 1.5.0 benannten
(E37, E42).

### Changed

- **Übergänge in einem Stand:** Ein Übergang schreibt nichts mehr über das,
  was gilt. Er legt jede Datei der Generation — Ablage, Vorgängerfassung,
  Register, Lesezeichen, Sitzpläne — unter dem neuen Schutz als Zwilling
  (`<name>.uebergang`) daneben und liest sie zurück, schreibt dann atomar die
  Marke `uebergang.json` (Art, Stempel, Kennung des neuen Schlüssels, je Datei
  Name und SHA-256 — kein Schlüsselmaterial) und tauscht danach jeden Zwilling
  atomar über sein Original. Vor der Marke hat sich nichts geändert, danach
  gilt der neue Stand; die Sitzung wechselt erst mit der Marke. (E47, E48)
- **Wiederanlauf beim Start:** Liegt eine Marke, setzt die App ein, was ihre
  Prüfsummen bestätigen — ohne Schlüssel — und sagt es; Zwillinge ohne Marke
  werden entfernt. Fehlt ein Zwilling oder weicht er ab, bleibt der alte
  Stand, Marke und Zwillinge kommen gestempelt ins Register, und die App
  bittet, den Übergang zu wiederholen. Lesezeichen sind nicht neu zu wählen,
  Sitzpläne nicht neu einzugeben. (E50)
- **Kopie außer Haus und Statusdatei** bleiben Außenstellen: nach dem
  Einsetzen nachgezogen, gemeldet wie bisher. (E51)
- Was sich nach der Marke nicht ersetzen ließe — eine unveränderbare Datei,
  ein Ordner an ihrer Stelle —, weist der Übergang vorher ab; nichts hat sich
  dann geändert.

### Removed

- Die Vorab- und Rücknahmepfade der Übergänge aus 1.4.9 und 1.5.0 (Lesezeichen
  und Sitzpläne vorab versiegeln, Rücknahme auf den alten Schlüssel, die
  Rücknahme nach dem Aufheben) und die Meldung „trug noch eine ältere Hülle
  und ist neu versiegelt“: In der Generation kann kein Behälter unter älterer
  Hülle mehr entstehen; einen aus einer früheren Fassung versiegelt die App
  beim Öffnen still neu. Die Rückfrage zu Klartext-Sitzplänen neben der
  versiegelten Planung (E43) und das Nachholen gewöhnlicher Schreibvorgänge
  bleiben. (E49)
- Der Hinweis „womöglich aus einem Übergang, der nicht zu Ende kam“ in den
  Meldungen zu beiseitegelegten Lesezeichen und Sitzplänen — der Fall entsteht
  nicht mehr.

### Added

- Prüfstand `--uebergangstest einschalten|erneuern|passphrase|wicklung|aufheben|pruefen`
  am gebauten Paket, mit `UEBERGANG_ABBRUCH=vorbereitet|uebergeben|einsetzen`
  als hartem Abbruch nach dem Schritt; der zweite Start mit `pruefen` zeigt den
  Wiederanlauf. (E52)
- Suite „Übergang“ (16 Prüfungen: jeder Schritt, jeder Abbruch, Prüfsummen,
  Register, gesperrter Ordner) und für jeden Übergang der Abbruch nach dem
  Vorbereiten, nach dem Übergeben und mitten im Einsetzen mit einem zweiten
  Start — 543 Prüfungen in 54 Suiten. Die Ansicht fürs iPad zieht in der
  Nummer mit.

## [1.5.0 (50)] - 2026-09-12

Die Kurszelle: Was an einer Klasse oder einem Kurs hängt — Verwaltungsdatei,
Curriculum, Sitzplan —, steht in der Zeile des Rasters, hinterlegt oder als
Angebot. Dazu die Behebungen nach der zweiten externen Review (an 1.4.9): die
Rücknahme nach einem gescheiterten Aufheben, Klartext-Sitzpläne neben der
versiegelten Planung, die Grenzen des PDF-Kennworts, die Ansicht beim
Planungswechsel, die Sitzplandatei und der Prüfvermerk.

### Fixed

- **Rücknahme nach dem Aufheben:** Scheitert das Aufheben der Verschlüsselung,
  nachdem die Sitzpläne vorab im Klartext lagen, gilt für sie der versiegelte
  Zustand weiter — auch wenn das erneute Versiegeln scheitert: Der Stand gilt
  für die Sitzung, die App versiegelt beim nächsten Schreiben, beim Beenden
  und beim nächsten Start, die Klartextdatei wird entfernt, und die Meldung
  nennt die Sitzpläne. Bisher fiel der Dienst in den Klartext-Modus zurück und
  schrieb bis zum nächsten Start Klartext, ohne es zu sagen. (B17)
- **PDF-Kennwort:** Der Sichern-Dialog weist ein Kennwort mit Zeichen außerhalb
  von ASCII oder mit mehr als 32 Zeichen ab und sagt warum — der
  Kennwortschutz des PDF-Formats nimmt nichts anderes; bisher scheiterte das
  PDF ohne Grund oder das Kennwort galt nur bis zum 32. Zeichen. (B18, E45)
- **Ansicht fürs iPad:** Die Wiederaufnahme aus dem Browserspeicher gehört der
  Planung, für die sie begann — eine zweite Datei, während sie wartete, bekommt
  nichts davon; ein Schreiben in die verbundene Datei, das während des
  Schreibens überholt wurde, wird verworfen statt abgeschlossen. (B22)
- **Sitzplandatei:** Ein Plan, dessen Tischliste keine Liste ist, wird
  verworfen und gezählt, nicht still zum leeren Plan; scheitert die
  Rettungskopie eines verlustbehaftet gelesenen Originals, geht nichts
  darüber, bis die Kopie liegt — der Stand gilt für die Sitzung, der
  Beenden-Wächter greift. (B23, E46)
- **Prüfvermerk:** `pruefen.sh` benennt den Vermerk erst nach dem letzten
  Schritt und trägt Profil und Ergebniszeile; `beglaubigen.sh --probe` nennt
  einen abgebrochenen oder verkürzten Lauf beim Namen, und `--ja` reicht nur
  mit vollständigem Vermerk ohne Befund zum Stand der Quellen ein —
  `--ohne-pruefung` umgeht das ausdrücklich und wird protokolliert. (B19, B24,
  E44)

### Added

- **Kurszelle mit drei Zeilen, immer:** Unter Klasse, Fach und Notiz stehen
  Verwaltungsdatei, Curriculum und Sitzplan — hinterlegt mit Symbol und Name,
  sonst als Angebot „+ Verwaltungsdatei“, „+ Curriculum“, „+ Sitzplan“ in
  leiser Schrift. Ein Klick auf ein Angebot öffnet den Dateiwähler bzw. den
  Sitzplan-Editor; ein Klick auf „Sitzplan“ öffnet den Editor, das
  Rechtsklickmenü sichert das PDF oder entfernt den Plan mit Rückfrage; das
  Rechtsklickmenü einer hinterlegten Datei kann jetzt auch eine andere Datei
  wählen. Der Weg über „Klassen/Kurse und Fächer“ (⌘K) bleibt. (E34, E35, E36)
- **Tour:** eine siebte Karte „Die Kurszelle“ nach „Die Planung einrichten“,
  am ersten Klassenkopf des Rasters; findet die Tour keinen, hängt die Karte
  am Werkzeug „Klassen/Kurse“.
- **Klartext-Sitzpläne neben der versiegelten Planung** übernimmt die App
  nicht mehr stillschweigend: Beim Entsperren fragt sie, ob sie versiegelt
  oder beiseitegelegt werden; Beiseitegelegtes liegt als
  `sitzplaene-unerwartet-<Stempel>.json` neben der Planung. (B21, E43)

### Changed

- Die Zeile einer Klasse ohne hinterlegte Dateien wird höher: Drei Zeilen zu
  22 pt kommen zum Kopf hinzu, bei zehn Klassen bis zu 660 pt mehr Rollweg —
  die Folge der drei Zeilen, immer (E34).
- Prüfstände: `--klicktest` klickt „+ Sitzplan“ in der Kurszelle und prüft die
  Rückfrage beim Entfernen, `--tourtest` zählt sieben Karten; Abbilder der
  Kurszelle hell und dunkel und der siebten Karte; 529 Prüfungen in 53
  Suiten, `leser_pruefen.py` mit vier weiteren jsc-Fällen.
- Ein abgebrochener Schutzübergang bleibt das benannte Restrisiko aus 1.4.9
  (E37, E42); ein Übergabestand mit Generationen ist für 1.5.1 vorgemerkt.

## [1.4.9 (49)] - 2026-09-12

Behebungen nach den beiden Reviews an 1.4.8 — der internen (B01–B08) und der
externen (F01–F08, nachgeprüft als B09–B16): die Übergänge des Schutzes rund
um die Sitzpläne symmetrisch und ehrlich, das Beenden wachsam, die Lesebilanz
sichtbar, Tastatur und Werkzeuge nachgezogen. Dazu der Kennwortschutz des
Sitzplan-PDFs.

### Fixed

- **Aufheben der Verschlüsselung** legt die Sitzpläne zuerst im Klartext hin;
  scheitert das, bleibt alles, wie es ist — Schlüssel, Behälter, Sitzung.
  Bisher blieb ein Behälter, der nicht in den Klartext kam, unter einem
  Schlüssel liegen, den es danach nicht mehr gab, und der nächste Start legte
  ihn als „fremd“ beiseite. Sind die Sitzpläne gerade nicht lesbar, wird das
  Aufheben abgewiesen und auf einen Neustart verwiesen. (B02, E38)
- **Rücknahmen** beim Ein- und Ausschalten nennen die Sitzpläne, wenn ihr
  Rückweg in den Klartext scheitert; die Meldung nach einem gescheiterten
  Schreiben verspricht den nächsten Start nur, wenn die Datei auf der Platte
  dazu passt. (B02)
- **Einschalten aus dem Klartext** wird von gesperrten Sitzplänen oder
  Lesezeichen nicht mehr abgewiesen: Die Datei bleibt liegen und wird beim
  nächsten Start versiegelt; beim Erneuern bleibt die Abweisung. (B03)
- **„Nachgeholt“** meldet das Versiegeln nur, wenn es gelang. (B05)
- **Nebendateien unter einer älteren Hülle** (Passphrase geändert, während
  ihr Schreiben scheiterte) werden beim nächsten Start nachgezogen —
  Lesezeichen und Sitzpläne; bis dahin sagt die Meldung, dass die bisherige
  Passphrase die Datei noch öffnet. (B09, extern F01)
- **Beenden:** Ein Sitzplan, den die Platte nicht trägt, hält das Beenden auf
  wie eine ungesicherte Planung; „Jetzt sichern“ und das Beenden holen ihn
  nach. (B10, extern F02)
- **Namensliste:** Jeder Zeilenwechsel trennt (auch `\r` und U+2028); ein
  eingesetzter Absatz wird beim Umbenennen eine Zeile. (B01)
- **Lesen der Sitzplandatei:** Was das Lesen wegnimmt oder kürzt, wird
  gemeldet, und das Original liegt als `sitzplaene-bereinigt-<Stempel>.json`
  daneben; ein unlesbarer Zeitstempel wird geleert. (B14, extern F06; H01)
- **Editor:** ⏎ übernimmt verlässlich (über die Fläche, nicht über die
  Responder-Kette), ⌫/⌦ entfernt die Auswahl, ⌥⏎ benennt um; ein Tisch über
  dem Lehrertisch ist das, was der Klick trifft; in der Listenphase sagen ⌘P
  und ⇧⌘P, dass noch nichts zu drucken ist. (B06, B07, B08, H04)
- **Ansicht fürs iPad:** Das Schreiben in die verbundene Statusdatei und das
  Versiegeln für den Browserspeicher gehören der Planung, dem Schlüssel und
  der Verbindung, mit denen sie begannen — ein Planungswechsel oder eine
  Neuverbindung währenddessen bleibt unberührt. (B13, extern F05)
- Die Meldung im Vorhaben-Dialog, wenn nichts eingetragen ist, passt zur
  Regel: Titel, Beschreibung, Material oder Link. (H03)

### Added

- **Kennwortschutz des Sitzplan-PDFs:** Im Sichern-Dialog lässt sich das PDF
  mit einem Kennwort schützen — Kennwort und Wiederholung, vorgewählt bei
  eingeschalteter Verschlüsselung; der Standard-Kennwortschutz des
  PDF-Formats, den Vorschau und andere Leser abfragen. (E40)
- **Verwaiste Sitzpläne** — Pläne, deren Klasse die Planung nicht kennt —
  räumt die App beim Laden einer Planung auf und bewahrt sie als
  `sitzplaene-verwaist-<Stempel>.json` im Register der Nebendateien. (B04, E41)
- **`pruefen.sh`:** alle Prüfungen vor dem Bau in einem Lauf — `swift test` im
  eigenen Prüfordner, die Skripte der Ansicht — mit Vermerk
  `Paket/Pruefung-<Stempel>.txt` und dem Stand der Quellen; `beglaubigen.sh
  --probe` weist hin, wenn der Vermerk fehlt, nicht zum Stand passt oder
  einen Befund trägt. (B16, extern F08; E39)

### Changed

- Die Prüfskripte der Ansicht geben jedem Kindprozess eine Frist (jsc,
  swiftc) — ein hängender Lauf hält die Prüfung nicht ewig. (B15, extern F07)
- Prüfstand `--sitzplantest` prüft ⌫, ⌥⏎ und ⏎ — ein Rückfall über den
  Speicher ist ein Befund; `leser_pruefen.py` mit Fällen zum Schreiben in die
  Zieldatei und zum Planungswechsel; 520 Prüfungen in 53 Suiten.
- Ein abgebrochener Schutzübergang — die App stirbt zwischen zwei
  Schreibvorgängen — bleibt ein benanntes Restrisiko (E37): Die Planung bleibt
  heil, die Nebendateien werden beim nächsten Start beiseitegelegt, und die
  Meldung nennt den Fall samt Rettungskopie. Dokumentiert unter „Datenschutz“.

## [1.4.8 (48)] - 2026-09-12

Sitzplan — Jede Klasse und jeder Kurs kann einen Sitzplan tragen: Namen als
Liste eingeben, Tische entstehen in Reihen und lassen sich frei verschieben,
die Tafel steht unten, ein PDF DIN A4 quer kommt heraus. Nur in der
macOS-App; die Ansicht fürs iPad zeigt keine Sitzpläne und zieht nur in der
Nummer mit.

### Added

- **Sitzplan je Klasse und Kurs** — in „Klassen/Kurse und Fächer“ (⌘K) als
  dritte Spalte neben Verwaltungsdatei und Curriculum (der Stuhl): anlegen,
  bearbeiten, als PDF sichern, entfernen. Der Editor ist ein breites Blatt:
  Zuerst die Namensliste (eine Zeile je Name, höchstens 35, je Name höchstens
  100 Zeichen), dann die Fläche — Tische in Reihen zu acht von der Tafel weg,
  ab dem 33. Namen eine fünfte Reihe, dazu ein Lehrertisch vorn seitlich neben
  der Tafel. Das Raster fasst zehn Plätze je Reihe, die Anfangsanordnung belegt
  die mittleren acht — so lassen sich bis zu zwei Gänge aussparen. Ziehen verschiebt einen Tisch oder alle angewählten, die rechte
  Maustaste zieht eine Bereichsauswahl auf und öffnet kurz gedrückt das Menü
  (Umbenennen, Entfernen), Doppelklick benennt um, Pfeiltasten verschieben um
  8 Punkt (⇧ um 1), „Tisch hinzufügen“ setzt einen an eine freie Stelle,
  „Namen neu eingeben …“ erzeugt die Anordnung neu. Die Tische rasten an einem
  unsichtbaren 8-Punkt-Raster ein; ⌥ beim Ziehen hebt das auf. „Übernehmen“
  schreibt, „Abbrechen“ verwirft alles seit dem Öffnen; „Sitzplan entfernen“
  fragt vor dem endgültigen Löschen nach — im Editor wie in ⌘K.
- **PDF und Druck** — „Als PDF sichern …“ (⇧⌘P) und „Drucken …“ (⌘P) im
  Editor: eine Seite DIN A4 quer mit der Kopfzeile „Klasse/Kurs · Fach ·
  Sitzplan · Stand“, die Fläche 1:1 wie im Editor, die Tafel unten. Bei
  eingeschalteter Verschlüsselung fragt die App vorher: Das PDF trägt die
  Namen im Klartext.
- **Ablage und Schutz** — Die Sitzpläne liegen als `sitzplaene.json` neben der
  Planung im Container und tragen denselben Schutz wie sie: Klartext, solange
  die Planung Klartext ist; versiegelt unter dem Datenschlüssel, sobald die
  Verschlüsselung eingeschaltet ist (Einschalten versiegelt, Aufheben legt
  wieder Klartext hin, Passphrase ändern und Schlüssel erneuern nehmen die
  Datei mit — mit derselben Rücknahme wie bei den Lesezeichen). Solange die
  Verschlüsselung aus ist, empfiehlt der Editor sie beim Öffnen. Sitzpläne
  gehen nie in den Export, die Sicherungskopie oder die Ansicht fürs iPad;
  ein gesichertes PDF ist ihre dauerhafte Form. Wird eine Klasse entfernt,
  geht ihr Sitzplan mit (die Rückfrage nennt ihn); bei „Neue Planung“ folgen
  Sitzpläne nur den übernommenen Klassen.

### Changed

- Prüfstände und Skripte: `--sitzplantest` führt den Editor am Fenster durch
  (tippen, anordnen, ziehen, Bereichsauswahl, Rückfrage, übernehmen, Datei,
  PDF), `--abbild --dialog sitzplan` bildet ihn ab (`ABBILD_SITZPLAN=namen`
  für die Liste, `ABBILD_DUNKEL=1` für die dunkle Darstellung);
  `leser_pruefen.py` belegt, dass die Ansicht einen Behälter mit Inhalt
  `sitzplaene` abweist.

## [1.4.7 (47)] - 2026-09-12

Hausaufgaben — Ein Vorhaben kann eine Hausaufgabe tragen: ein Schalter im
Dialog, dazu eine freiwillige Zeile, was aufgegeben ist. Das Zeichen dafür
steht an der Kachel, in der Tagesliste, im Ausdruck und in der Ansicht fürs
iPad.

### Added

- **Hausaufgabe je Vorhaben** — „Hausaufgabe hinzufügen“ im Dialog und im
  Rechtsklickmenü der Kachel: ein Merkmal am Vorhaben, dazu eine Zeile („S. 42,
  Nr. 3–5“, freiwillig, höchstens 500 Zeichen). Im Raster trägt die Kachel den
  Ranzen rechts neben dem Titel; die Zeile steht in der Tagesliste
  („Hausaufgabe: …“), im Ausdruck („Hausaufgabe · …“) und in der Ansicht fürs
  iPad (Kachel, Detail, Tagesliste, Ausdruck). Die Suche findet sie.
- **Dateiformat** — zwei Felder je Vorhaben, `hausaufgabe` und
  `hausaufgabenText`; die Fassung der Datei bleibt 2. Ältere Fassungen der App
  und der Ansicht lesen die Datei weiter; eine ältere App lässt beide Felder
  beim Sichern fallen.

### Changed

- **Prüfstände und Skripte** — `--klicktest` schaltet die Hausaufgabe an und
  aus; `--abbild` legt mit `ABBILD_ENDE=1` ein langes Blatt ans Ende gerollt
  ab; `leser_pruefen.py` mit vier Fällen zur Hausaufgabe, `abzug_pruefen.py`
  erzeugt und vergleicht beide Felder.

## [1.4.6 (46)] - 2026-09-10

Fehlerpfade — nach einem externen Prüfbericht zu 1.4.5: Wenn ein Schritt
scheitert, steht danach nichts, was niemand benennt. Der Behälter der
Lesezeichen kehrt beim Erneuern des Schlüssels auf den geltenden Schlüssel
zurück, die Ansicht hält einen Stand erst für gemerkt, wenn er im Speicher
liegt, eine liegen gebliebene Fassung davor wird benannt, jede Datei wird an
dem Objekt gemessen, das gelesen wird, und die Prüfskripte wachen über die
ganze Policy.

### Fixed

- **Lesezeichen beim Erneuern des Schlüssels** — Scheiterte beim Erneuern das
  Versiegeln des Lesezeichen-Behälters, blieb der Behälter auf dem abgewiesenen
  Schlüssel, während Ablage und Sitzung beim alten blieben; der nächste
  Schreibvorgang legte ihn unter dem falschen Schlüssel hin, und der nächste
  Start legte die Lesezeichen beiseite — jeder Ort war neu zu wählen. Jetzt
  kehrt der Behälter bei jedem Fehlschlag auf den geltenden Schlüssel zurück,
  ein schon abgelegter wird einmal nachgeschrieben, und scheitert die Rücknahme
  nach einer gescheiterten Ablage, steht es in der Meldung.
- **Ansicht: gemerkt heißt gespeichert** — Ein gescheitertes Ablegen im
  Speicher des Browsers (voll, gesperrt, privater Modus) galt seit 1.4.3 als
  erledigt; der Stand blieb bis zur nächsten Änderung unpersistiert. Jetzt gilt
  ein Stand erst als gemerkt, wenn er im Speicher liegt; die Uhr holt einen
  Fehlschlag nach, ohne neu zu versiegeln, und die Warnung wird nach jedem
  Erfolg wieder scharf.
- **Fassung davor** — Ließ sich `planung-vorher.json` nicht fortschreiben
  (etwa unveränderbar), blieb die ältere still liegen. Jetzt sagt es die App
  einmal je Wechsel und zeigt den Grund unter „Einstellungen → Stand“; die
  Autosicherung selbst läuft weiter.

### Changed

- **Gebundenes Lesen** — Ablage, Fassung davor, Lesezeichen, Nebendateien,
  Import und Statusdatei werden auf einem Weg gelesen: Datei öffnen, Art und
  Größe am geöffneten Objekt messen, höchstens die Grenze plus ein Byte lesen.
  Eine Datei, die zwischen Messen und Lesen wächst oder ersetzt wird, geht
  nicht mehr ganz in den Speicher; ein Symlink führt zu seinem Ziel, eine Pipe
  blockiert nicht.
- **Werkzeuge** — `bauen.sh --installieren` legt die neue App neben die alte,
  prüft ihre Signatur und tauscht erst dann; `csp_hashes.py` prüft die ganze
  Policy gegen ihr Soll (`--selbsttest`); `pruefhilfen.py` kennt Regex-Literale
  (Selbsttest per Aufruf) und verlangt Python 3.10 oder neuer mit einem Satz
  statt eines `TypeError`; `leser_pruefen.py` prüft das Merken der Ansicht.

## [1.4.5 (45)] - 2026-09-10

Nachfassen nach der Code-Review an v43 und dessen Nachprüfung: Die Grenzen der
eigenen Ablage stehen an einer Stelle, ein Übergang der Verschlüsselung beginnt
nur, wenn die Ablage geschrieben werden kann, und gilt erst, wenn sie ihn trägt;
beide Leser folgen einer Verweisregel und lesen Textfelder gleich. (1.4.4 (44)
blieb eine interne Zwischenfassung.)

### Fixed

- **Eine Decke für die eigene Ablage** — Der Start las die eigene Ablage bis
  128 MB, das Rücklesen nach einem Übergang der Verschlüsselung nur bis 32 MB.
  Ein Bestand dazwischen ließ Sitzung und Platte auseinanderlaufen: die
  Sitzung versiegelt, die Ablage im Klartext, die Lesezeichen verwaist. Jetzt
  gilt eine Decke auf jedem Leseweg. Dazu liest die Ablage Größe und Art einer
  Datei frisch statt aus dem Vorrat des URL-Werts.
- **Verschlüsselung nur bei schreibbarer Ablage** — „Passphrase ändern“ und
  der Schalter „Mit Touch ID öffnen“ übernahmen die neue Wicklung, bevor die
  Ablage geschrieben war; lag die Planung über der Schreibgrenze, trugen
  Kopie, Lesezeichen und Statusdatei die neue Hülle, die Ablage die alte — und
  die Meldung versprach das Gegenteil. Jetzt beginnt kein Übergang, solange
  die Sicherung wegen der Größe still liegt (das Blatt nennt den Grund und
  sperrt Knöpfe und Schalter), und die neue Wicklung gilt erst, wenn die
  Ablage sie trägt: Scheitert das Schreiben, bleibt alles bei der alten.
  Auch die Ersteinrichtung nennt den Grund und schaltet dann nichts ein.

### Changed

- **Verweisregel** — Ein Verweis auf eine ersetzte Kennung folgt ihr, wenn der
  Wert nach dem Stutzen nicht leer ist, nicht Kennung einer früheren Zeile ist
  und noch keiner Zeile gehört. Die leere Kennung wird nie mehr Verweis (bisher
  hingen Vorhaben ohne `klasseId` an der ersten Zeile ohne Kennung); ein
  Duplikat mit Leerraum („ k1“ neben „k1“) zieht seine Verweise nach. In App
  und Ansicht gleich; die Ansicht nimmt ein führendes U+FEFF vor einer
  Zeilen-Kennung nur noch einmal ab, wie die App.
- **Texte sind Zeichenketten** — Eine Zahl, ein Wahrheitswert oder ein Objekt
  in einem Textfeld gilt in beiden Lesern als leer; bisher schrieben sie
  `1e16` und `1e-7` verschieden, und dieselbe Datei zeigte auf Mac und iPad
  Verschiedenes. `abzug_pruefen.py` erzeugt solche Felder.
- **Eine Prüfung der Passphrase-Wicklung** — Öffnen, das Belegen der
  bisherigen Passphrase („Passphrase ändern“, „Schlüssel erneuern“) und das
  Neuwickeln prüfen den Kopf gleich (`kdf`, Rundenzahl, Salt); ein beschädigter
  Kopf heißt auf jedem Weg beschädigt, nicht „passt nicht“.
- **Struktur** — Ein Schreibfehler im Übergang wird einmal gesprochen (kurzer
  Grund in der Meldung, ein Systemfehler in Klammern, der ganze Satz nur an
  der Werkzeugleiste); die Grenze der Autosicherung heißt überall
  Schreibgrenze (zugleich die Lesegrenze von App und Ansicht); ein Ort, den
  die Wahl im Dialog schon gemerkt hat, bekommt kein zweites Lesezeichen.

## [1.4.3 (43)] - 2026-09-10

Grenzen, Verweise, Sparsamkeit — der Feinschliff nach der Code-Review an v42:
Was die App nicht liest, schreibt sie auch nicht; ein Leser, der eine Kennung
ersetzt, zieht die Verweise darauf nach; die Ansicht rechnet nur, wenn sich
etwas geändert hat; kein Blatt behält ein Geheimnis, und die letzten Lesewege
ohne Schranke bekommen eine.

### Fixed

- **Schreibgrenze der Autosicherung** — Die Autosicherung schrieb jede Größe,
  der nächste Start las aber nur bis 32 MB und legte die eigene Planung als
  beschädigt beiseite. Jetzt schreibt sie nichts über der Lesegrenze: Der
  letzte gute Stand bleibt auf der Platte, die Werkzeugleiste zeigt
  „Sicherung liegt still“, eine Meldung nennt Größe, Grenze und den Weg hinaus
  (Beschreibungen und Kommentare kürzen, Vorhaben entfernen), und das Beenden
  fragt zurück, solange die Platte nicht den Stand der Sitzung trägt. Eine
  eigene Ablage aus früheren Fassungen wird bis zu einer Decke von 128 MB noch
  geladen; unter „Einstellungen → Stand“ steht die Größe der Autosicherung
  neben ihrer Grenze.
- **Verweise folgen einer ersetzten Kennung** — Bekam eine Zeile beim Lesen
  eine neue Kennung, verloren ihre Vorhaben, freien Zellen und die Kurse eines
  Sperrzeitraums den Anschluss. Jetzt folgen sie ihr — in App und Ansicht
  gleich, gezählt bleibt die ersetzte Kennung; bei einer doppelten bleiben sie
  bei der ersten Zeile.
- **Passphrase ändern: Abbrechen leert die Felder** — Bisherige, neue und
  wiederholte Passphrase blieben im Blatt stehen und erschienen beim nächsten
  Öffnen wieder; auch nach „Weiter“ bleibt keine Passphrase mehr im Blatt.

### Changed

- **Ansicht fürs iPad: Merken nur bei Änderung** — Der Stand wurde alle fünf
  Sekunden neu versiegelt und in den Browserspeicher geschrieben, auch ohne
  Änderung. Jetzt nur, wenn seit dem letzten Merken ein Haken oder Kommentar
  dazukam; der Behälter fürs Teilen-Blatt liegt weiter bereit.
- **Schlüsselarbeit gegen Schlüsselwechsel** — Ein Ergebnis von „Passphrase
  ändern“, das für einen inzwischen abgelösten Sitzungsschlüssel gerechnet
  wurde (Aufheben, Einschalten, Erneuern oder Entsperren dazwischen), wird
  verworfen; eine Wicklung kommt nur in den Tresor, für dessen Kennung sie
  gerechnet wurde.
- **Gebunden gelesen** — Die Nebendateien des Registers (Vorgängerfassung,
  Rettungskopien) werden beim Versiegeln und Entsiegeln wie die Ablage
  gemessen, bevor ein Byte gelesen wird; Übergroßes und Nicht-Reguläres bleibt
  benannt liegen. Die Antwort der Update-Prüfung ist auf 1 MiB begrenzt — an
  `Content-Length` und an der Bytezahl; mehr ist unlesbar und wird nicht
  gemerkt.
- **Struktur** — Jeder Lesezugriff auf Einstellungen geht über die eine
  Schranke (`Einstellungen.wert`): Ein Prüflauf erbt nichts, Prüfstände und
  Abbilder laufen mit Vorgabewerten. `Tresor.entwickeln` nimmt Kennung und
  Wicklungen statt eines Attrappen-Kopfes; eine Durchreichung im Speicher
  entfällt.

## [1.4.2 (42)] - 2026-09-09

Format, Grenzen, Ansicht, Werkzeuge, Struktur — Phase B der Nachbesserung
nach den Reviews an v40: Beide Leser sind gleich streng, jede Datei wird vor
dem Lesen gemessen, Schlüsselarbeit läuft abseits des Hauptstrangs, die
Werkzeuge halten Geheimnisse von der Kommandozeile fern, und die Ansicht fürs
iPad ist als Release-Asset prüfbar.

### Security

- **Formatstrenge beider Leser** — Kennungen in Planung und Status müssen
  einem Muster genügen (ASCII-Buchstaben und Ziffern, dazu `-` `_` `.` `:`,
  höchstens 64 Zeichen); leere, doppelte und unpassende bekommen eine neue,
  gezählt — jetzt auch bei Ferien und Sperrzeiten, deren doppelte Kennungen
  bisher Löschen und Ändern durcheinanderbrachten. Steuer- und Bidi-Zeichen
  fallen aus Titeln, Texten und Kommentaren heraus, gezählt; die App schreibt
  sie auch beim Eingeben nicht. Ein Nicht-Objekt in `klassen` wird verworfen
  statt als leere Zeile nachgebildet. Zwei Fachfarben-Schlüssel, die sich nur
  in der Unicode-Form unterscheiden, sind einer (NFC). Doppelte JSON-Schlüssel
  bleiben Sache der Parser: Die App liest den ersten, die Ansicht den letzten
  Wert — dokumentiert und in `abzug_pruefen.py` festgehalten; die App schreibt
  nie welche.
- **Grenzen vor dem Lesen** — Ablage, Vorgängerfassung und der Behälter der
  Lesezeichen werden gemessen, bevor ein Byte gelesen wird (`Planungsdatei.
  hoechstgroesse` 32 MB, `Statusdatei.hoechstgroesse` 8 MB, geteilt mit den
  Lesezeichen). Übergroßes wird beiseitegelegt und benannt; keine reguläre
  Datei und eine gescheiterte Größenabfrage sind ein Fehler, keine Null — beim
  Öffnen von außen, an der Statusdatei, an der Ablage. Der Behälter der
  Lesezeichen wird vor dem Ablegen geprüft und über denselben Weg zurückgelesen
  wie beim Öffnen. Ein Behälterkopf trägt höchstens vier Wicklungen mit
  begrenzter Tiefe, Breite und Textlänge — in App und Ansicht; die Ansicht
  nimmt in einen Statusbehälter nur Passphrase und Wiederherstellung mit.
  Export und Sicherungskopie sagen, wenn die geschriebene Datei über der
  Lesegrenze liegt.
- **Werkzeuge** — `tresor_pruefen.py` nimmt Passphrase und
  Wiederherstellungsschlüssel verdeckt oder von stdin entgegen und reicht sie
  per Pipe weiter, nie über die Kommandozeile; `--kopf --ziel` unterscheidet
  Ablage (Enklave erlaubt) von Kopie und Export; die Fassung muss genau die
  Zahl 1 sein; die Probeseite schreibt über das Dokumentmodell.
  `csp_hashes.py` sichert in einen privaten Temporärordner, schreibt über eine
  unvorhersagbar benannte Nachbardatei, hasht mit den Zeilenenden des Browsers
  (CR LF → LF) und lässt fremde Quellen einer Direktive stehen.
  `beglaubigen.sh --probe` bleibt ohne Netz; das Profil belegt `--online` oder
  der Lauf vor `--ja`. `bauen.sh` und `beglaubigen.sh` lesen die Berechtigungen
  als XML-Plist.

### Changed

- **Schlüsselarbeit abseits des Hauptstrangs** — Einrichten, Passphrase ändern
  und Schlüssel erneuern rechnen wie das Entsperren in einer abgesetzten
  Aufgabe; die Blätter zeigen einen Kreisel und sperren ihre Knöpfe, ein
  zweites Absenden ist wirkungslos, Abbrechen verwirft das Ergebnis.
- **Ansicht fürs iPad** — Teilen-Blatt und Download laufen synchron in der
  Geste (der Behälter liegt seit dem letzten Haken bereit); scheitert das
  Herausgeben, bleibt der Stand offen, und die Meldung sagt es. Das
  Passphrase-Blatt nimmt eine Datei zur Zeit. Die Prüfungsliste sortiert nach
  Codepunkten wie die App. Das Info-Blatt sagt, wie sich die Echtheit der
  Seite prüfen lässt.
- **Zusatzdaten nach dem Kopf** — Die App beglaubigt einen Behälter mit der
  Fassung aus seinem Kopf, wie die Ansicht; heute byteweise dasselbe.
  Rettungskopien tragen ihren Zeitstempel in Ortszeit.
- **Struktur** — Der Schlüssel eines gemerkten Ortes ist rein lexikalisch:
  Ein Ort hinter einem Symlink bleibt unter dem gewählten Namen gemerkt — das
  Auflösen bräuchte Zugriff, den der nächste Start noch nicht hat.
  `Ordnerzugriff.zugang(fuer:)` ist die eine Frage der Nachwahl; alle Dienste
  melden über eine Senke; ein Einstellungsspeicher mit einer
  Prüfstand-Schranke; eine Ganzzahl-Hilfe je Übersetzungseinheit.
  `pruefhilfen.py` bündelt die zeichenketten- und kommentarfeste
  Blockextraktion der vier Prüfskripte; `symbole_bauen.py` nimmt das Symbol
  der eigenen Fassung; `schulwochen_pruefen.py` legt seine Probe im
  Temporärordner ab.

### Documentation

- **Was die Verschlüsselung verspricht** und das **Vertrauensmodell der
  Ansicht**: Die Hash-CSP schützt vor eingeschleustem
  Code, nicht vor einem ersetzten Server — darum liegt die Ansicht jedem
  Release als Datei mit SHA-256-Prüfsumme bei, samt Anleitung zum Abgleich.

## [1.4.1 (41)] - 2026-09-09

Die Nachbesserung des Schlüssellebenszyklus: Ein Wechsel von Passphrase,
Datenschlüssel oder Wicklung erreicht jetzt jede Datei, die diese App
verwaltet — und die Lesezeichen fallen im versiegelten Zustand nie in den
Klartext zurück.

### Security

- **Passphrase ändern wickelt alles neu** — Bisher blieben der Behälter der
  Lesezeichen und die Statusdatei der Ansicht unter der alten Passphrase; mit
  ihr ließ sich der Datenschlüssel weiter entwickeln und die Planung öffnen.
  Jetzt bekommen Ablage, Nebendateien, Lesezeichen, Kopie außer Haus und
  Statusdatei die neue Hülle sofort; die alte Passphrase öffnet danach keine
  Datei mehr, die diese App schreibt.
- **Touch ID abschalten erreicht die Vorgängerfassung** — `planung-vorher.json`
  behielt die Wicklung dieses Macs. Jeder Wechsel der Hülle zieht jetzt alle
  Nebendateien über ein Register nach — auch die Rettungskopien.
- **Schlüssel erneuern verlangt eine neue Passphrase** — Bisher blieb die
  Passphrase beim Erneuern erhalten, obwohl es als Antwort auf eine verbrannte
  Passphrase empfohlen war. Übersicht und Blatt sagen, was Ändern und Erneuern
  leisten — und dass keines von beiden Kopien zurückholt, die vorher jemand
  mitgenommen hat.
- **Kein Klartext-Rückfall der Lesezeichen** — Lässt sich der Behälter nicht
  schreiben, bleibt der Vorrat in der Sitzung und wird beim nächsten Anlass
  erneut versiegelt; Einstellungen und Verschlüsselungs-Übersicht zeigen den
  Zustand, bis er behoben ist. Einschalten schreibt den Behälter vor der
  Ablage und findet ohne ihn nicht statt.
- **Verweise in Release-Notizen** — Links im Update-Blatt öffnen nur noch als
  http/https, wie der Download-Knopf.

### Fixed

- **Behälter der Lesezeichen wird nicht mehr überschrieben** — Ein Behälter,
  der sich nicht lesen ließ oder aus einer neueren Fassung stammt, bleibt
  unangetastet; der Vorrat ist bis zum nächsten Start gesperrt. Ein Behälter
  unter einem fremden Schlüssel wird als `lesezeichen-fremd-…` beiseitegelegt,
  ein beschädigter als `lesezeichen-beschaedigt-…` — erst dann wird neu
  angelegt. Der Rettungsweg über die Vorgängerfassung öffnet die Lesezeichen
  erst, wenn der Schlüssel der Sitzung feststeht.
- **Neue Planung im gesperrten Zustand** — Lag die Ablage von einer neueren
  Fassung versiegelt, wurde eine neue oder geöffnete Planung still verworfen
  und trotzdem Erfolg gemeldet. Jetzt sagt die App, warum nichts angelegt
  wird; eine Planungsdatei aus einer neueren Fassung bleibt unangetastet.
- **Kursdatei-Menü** — „Im Finder zeigen“ zeigte die Zugriffs-Rückfrage
  hinter dem offenen Blatt und blockierte Menüs.
- **Zielordner verloren** — Geht der Zielordner mit dem Behälter verloren,
  fragt die Nachwahl danach, und das Beenden merkt die ausgebliebene Kopie
  vor, statt still keine zu schreiben.
- **Passphrase aus Leerraum** — ließ sich anlegen, aber am Mac nicht
  eingeben; sie wird jetzt beim Anlegen abgewiesen.
- **Passphrase ändern, Schlüssel erneuern** — Ist die neue Passphrase die
  bisherige, sagt das Blatt es jetzt, statt nur den Knopf zu sperren.
- **Ansicht fürs iPad** — Der normale Rundlauf meldete jeden übernommenen
  Eintrag als „bereits neuer beantwortet und verworfen“, und ein tatsächlich
  überholter Eintrag blieb im Browserspeicher liegen und wurde bei jedem Öffnen
  erneut gemeldet — jetzt einmal, mit Vorhaben und beiden Zeitpunkten; ein
  Klartext-Altstand im Browserspeicher blieb bei verschlüsselter Planung liegen;
  ein fremder Behälterinhalt wurde erst nach der Passphrase benannt.

### Changed

- **Vormerkung eines Kopiefehlers** — trägt keinen Systemtext mit Datei- und
  Ordnernamen mehr in die Einstellungen; den Grund nennt „Jetzt schreiben“.
- **Leistung** — Mehrere gewählte oder hergezogene Dateien schreiben den
  Behälter der Lesezeichen einmal statt je Datei.

## [1.4.0 (40)] - 2026-09-08

Die Lesezeichen versiegelt: Bei eingeschalteter Verschlüsselung liegen die
gemerkten Orte des App Sandbox und der Zielordner der Sicherungskopie als
Behälter neben der Planung — unter demselben Datenschlüssel, nirgends mehr
im Klartext. Am Behälterformat, am Tresor und an der Ansicht ändert sich
nichts als die Nummer.

### Security

- **Lesezeichen und Zielordner versiegelt** — Die Lesezeichen mit
  Sicherheitsbereich (Materialien, Kursdateien, Ordner der Sicherungskopie)
  und der Pfad des Zielordners lagen bisher im Klartext in den Einstellungen
  des Containers. Ist die Verschlüsselung eingeschaltet, liegen sie jetzt als
  Behälter `lesezeichen.json` neben `planung.json`, versiegelt unter dem
  Datenschlüssel der Planung; die Einstellungen tragen dann keinen Pfad mehr.
  Bis zum Entsperren ist der Vorrat zu: Nichts ist zuständig, und nichts fragt
  vorher nach einem Ort.

### Changed

- **Übergänge** — Einschalten bringt die Lesezeichen aus den Einstellungen in
  den Behälter (zurückgelesen; misslingt es, bleibt der Klartext, und die
  Meldung sagt es), Erneuern schreibt den Behälter unter den neuen Schlüssel,
  Aufheben holt die Lesezeichen in die Einstellungen zurück und entfernt den
  Behälter; Passphrase ändern lässt ihn unangetastet. Beim ersten Start
  dieser Fassung hinter einer versiegelten Ablage wandert der bisherige
  Klartext-Vorrat nach dem Entsperren in den Behälter — die App sagt es
  einmal. Ein beschädigter oder fremd versiegelter Behälter wird als
  `lesezeichen-beschaedigt-<Stempel>.json` beiseitegelegt, benannt und leer
  neu angelegt; ein Fehlschlag beim Schreiben wird gemeldet, nicht verschluckt.
- **Ordnerzugriff je Ablage** — Der Vorrat der Lesezeichen ist kein
  prozessweiter Zustand mehr, sondern gehört zum Sicherungsdienst der Ablage;
  Prüfungen mit eigener Ablage haben ihren eigenen.
- **Prüfstand** — `--ordnertest` belegt an einer versiegelten Ablage, dass der
  Vorrat vor dem Entsperren zu ist, das neue Lesezeichen im Behälter liegt,
  die Einstellungen keinen Pfad tragen und ein zweiter Lauf derselben Ablage
  Lesezeichen und Zielordner ohne Nachwahl wiederfindet.

## [1.3.2 (39)] - 2026-09-08

Härtung nach einer externen Code-Review: Der Weg vom iPad zurück zur App
nimmt bei verschlüsselter Planung nur noch Beglaubigtes an, das Einschalten
der Verschlüsselung belegt sein Ergebnis auf der Platte, und die Dateileser
lesen nur noch, was eine veröffentlichte Fassung geschrieben hat. Am
Behälterformat, am Tresor und an der Oberfläche ändert sich nichts.

### Security

- **Status nur beglaubigt** — Ist die Planung verschlüsselt, nehmen App und
  Ansicht eine unverschlüsselte Statusdatei nicht mehr an: Sie wird benannt,
  nicht übernommen und nicht überschrieben. Eine Statusdatei ändert nichts
  mehr am Schlüsselkopf — Wicklungen aus ihr werden nicht übernommen.
- **Schlüsselableitung** — Die Rundenzahl wird an der tiefsten Stelle geprüft,
  an der kein Aufrufer vorbeikommt; ein Wahrheitswert gilt nicht als Fassung
  eines Behälters.

### Changed

- **Einschalten, Erneuern, Passphrase ändern** — Der Übergang läuft in fester
  Reihenfolge: erst den letzten Stand der Ansicht übernehmen, dann die Ablage
  schreiben und zurücklesen, dann Nebendateien, Kopie außer Haus und
  Statusdatei sofort nachziehen — nicht erst beim Beenden. Die Meldung kommt
  aus dem Ergebnis; lässt sich die Ablage nicht schreiben, bleibt alles beim
  Alten, und die Meldung sagt es.
- **Dateileser** — Eine Planungsdatei braucht Typ und Fassung 2, wie sie jede
  veröffentlichte Fassung schreibt; eine ältere wird benannt abgewiesen statt
  mit falschen Farben geöffnet, eine neuere nicht gedeutet. Eine Statusdatei
  braucht die Fassung 1. Zahlen gelten nur als Zahlen; die alten Feldnamen
  `basisordner` und `beschreibung` und die Übersetzung der alten Farbpalette
  entfallen — in App und Ansicht gleich (Abzugvergleich).
- **Entsperren** — Passphrase und Wiederherstellungsschlüssel werden abseits
  des Hauptstrangs abgeleitet; das Blatt bleibt bedienbar, ein verspätetes
  Ergebnis für ein anderes Ziel wird verworfen.
- **Ansicht** — Ein Schreibziel, das sich nicht lesen lässt oder keine
  Statusdatei ist, wird nicht überschrieben; ein Stand, der nicht gilt, wird
  mit Grund benannt. Der schlüssellose Altstand des Browserspeichers wird
  nicht mehr umgehängt.
- **Kleineres** — Lässt sich eine Datei nicht öffnen, sagt es die App; die
  vorgemerkte Warnung zur Sicherungskopie nennt keinen Pfad mehr; das
  Prüfziel von `swift test` arbeitet auch ohne `PLANUNGSORDNER` in einem
  eigenen Ordner. 409 Prüfungen in 47 Suiten, neue Suite „Schutzübergang“.

## [1.3.1 (38)] - 2026-09-07

Innerer Umbau des Quelltextes, ohne Änderung am Verhalten: Am Dateiformat, am
Tresor, an der Oberfläche und an der Ansicht fürs iPad ändert sich nichts.

### Changed

- **Aufteilung des Speichers** — Der Planungsspeicher besteht aus einer
  Hauptdatei und zwölf Erweiterungen je Abschnitt. Der Sitzungszustand — leer,
  gesperrt, Klartext, verschlüsselt — ist ein einziger Wert mit einer
  Serialisierungsgrenze; unmögliche Kombinationen (Planung ohne Schlüssel bei
  eingeschalteter Verschlüsselung) gibt es darin nicht. Die Ablage versiegelt
  weiter allein, bekommt den Schlüssel aber je Schreibvorgang mit, statt ihn
  zu halten.
- **Dienste** — Die laufende Sicherung samt Kopie außer Haus, der Abgleich mit
  der Statusdatei der iPad-Ansicht und die Prüfung auf Updates sind eigene
  Typen mit hereingereichter Ablage; `Ablage.shared` kennt nur noch der
  Anwendungsdelegat, Prüfungen arbeiten mit einem Temp-Ordner.
- **Prüfstände** — Ein Verteiler (`App/Pruefstaende.swift`) liest die
  Argumente einmal, prüft die Schranke einmal und ruft genau einen Prüfstand
  (`--mischtest` geht `--abbild` vor); die Prüfstände liegen nach Aufgaben in
  eigenen Dateien und laufen weiter gegen den signierten Bau. 402 Prüfungen
  in 46 Suiten (neu: Sitzungszustand, Dienste, Verteiler).

## [1.3.0 (37)] - 2026-09-07

Die App läuft im App Sandbox von macOS. Am Dateiformat, am Tresor und an der
Ansicht fürs iPad ändert sich nichts.

### Added

- **App Sandbox** — Von sich aus liest und schreibt die App nur noch ihre
  eigenen Dateien. Auf alles andere — Materialien, Kursdateien, den Ordner
  der Sicherungskopie — darf sie erst zugreifen, wenn es ihr einmal gezeigt
  wurde: über „Datei wählen …“, „Ordner wählen …“ oder Ziehen aus dem Finder.
  Die Wahl wird als Lesezeichen gemerkt; ein Ordner gilt für alles darin. Ein
  Ort, der noch nicht gezeigt wurde, fragt beim Öffnen nach der Auswahl.
- **Nachwahl nach dem Update** — Beim ersten Start fragt die App einmal nach
  den Ordnern, die sie bisher benutzt hat (Sicherungskopie, Basisordner der
  Materialien), und erklärt, warum. „Später“ ist möglich; die Frage kommt beim
  nächsten Start wieder, bis die Ordner gewählt sind.
- **Prüfstände** — `--container` nennt den Container der App, `--ordnertest`
  belegt die Lesezeichen im Sandbox, `--abbild --dialog nachwahl` zeigt das
  Blatt. Prüfstände arbeiten nur noch unterhalb des Containers; ein Abbild mit
  Ziel außerhalb wandert in den Prüfordner. 385 Prüfungen in 43 Suiten.

### Changed

- **Ablage** — Die laufende Sicherung liegt im Container der App
  (`~/Library/Containers/org.3ducation.Unterrichtsplanung/Data/Library/Application Support/Unterrichtsplanung/`);
  beim ersten Start dieser Fassung ziehen Planung und Einstellungen von selbst
  dorthin um.
- **Berechtigungen** — neben dem Sandbox: vom Nutzer gewählte Dateien und
  Ordner, Lesezeichen mit Sicherheitsbereich, Netz nur für die Prüfung auf
  Updates, Drucken. `bauen.sh` und `beglaubigen.sh --probe` prüfen, dass das
  Sandbox in der Signatur steht.

### Removed

- **„Pfad einfügen“** im Vorhaben-Dialog — ein eingetippter Pfad gewährt im
  Sandbox keinen Zugriff. Materialien kommen über „Datei wählen …“, „Ordner
  wählen …“ und Ziehen hinzu.

## [1.2.6 (36)] - 2026-09-07

Behebungen nach einer externen Code-Review von 1.2.5 (35); am Dateiformat
und am Tresor ändert sich nichts.

### Fixed

- **Ansicht fürs iPad** — eine abgewiesene Planungsdatei ließ die geöffnete,
  verschlüsselte Planung ohne Schlüssel zurück: Haken und Kommentare wären ab
  dann im Klartext gemerkt und geschrieben worden. Jetzt wird eine Datei erst
  vollständig gelesen und geprüft; Planung und Schlüssel wechseln nur zusammen.
- **Verschlüsselte Dateien** — ein Kopf mit einer Rundenzahl außerhalb des
  darstellbaren Bereichs (etwa `1e100`) beendete die App beim Öffnen; jetzt
  gilt er als beschädigt. Dieselbe Schranke greift bei „Passphrase ändern“.
- **Versiegeln der Nebendateien** — was sich beim Einschalten der
  Verschlüsselung, beim Erneuern des Schlüssels oder beim Ändern der
  Passphrase nicht versiegeln ließ, wird benannt statt übergangen; beim
  nächsten Start holt die App es nach und meldet, was übrig bleibt.
- **Materialien öffnen** — ein Alias wird einmal aufgelöst, geprüft und genau
  so geöffnet; ein Alias, der sich nicht auflösen lässt, wird abgewiesen.
- **Statusdatei** — App und Ansicht prüfen die Fassung der Datei: Fehlt sie,
  gilt der Altbestand; `1` wird gelesen; alles andere wird benannt und weder
  gelesen noch überschrieben.

### Changed

- **Repository** — `beglaubigen.sh` und die Prüf- und Abgleichskripte der
  Ansicht liegen je Fassung bei, auch für 1.2.3 und 1.2.5.
- **Prüfungen** — 372 in 42 Suiten; `leser_pruefen.py` hält zusätzlich die
  Fassung der Statusdatei in beiden Lesern gegeneinander.

## [1.2.5 (35)] - 2026-09-06

### Added

- **Prüfung auf Updates** — auf Wunsch sieht die App beim Öffnen nach, ob
  unter *Releases* dieses Repositorys eine neuere Fassung liegt, und zeigt
  dann ein Blatt mit den Release-Notizen und dem Weg zur Release-Seite;
  geladen oder installiert wird nichts von selbst. Nur mit Einwilligung: als
  dritte Frage der Ersteinrichtung, für bestehende Planungen einmal als
  eigenes Blatt, jederzeit unter „Einstellungen → Updates“; höchstens einmal
  je Woche. Von Hand über „Nach Updates suchen …“ im Menü „Unterrichtsplanung“.
- **Was dabei übertragen wird** — eine Anfrage an api.github.com (GitHub,
  Inc., USA) mit der IP-Adresse, der Versionsnummer der App und dem
  Kennzeichen der zuletzt gesehenen Antwort (ETag); keine Planungsdaten, keine
  Gerätekennung, keine Cookies. Ausgeschaltet geht beim Öffnen nichts ins Netz.
- **Prüfstände** — `--updatetest` (Befund gegen die Schnittstelle oder eine
  Datei aus `UPDATE_QUELLE`), `--abbild --dialog update|updateNachfrage`,
  `ABBILD_SCHRITT=updates`; 367 Prüfungen in 41 Suiten.

### Changed

- **Ersteinrichtung** — drei Fragen: Verschlüsselung, Sicherungskopie, Updates.
- **Einstellungen** — Abschnitt „Updates“ mit Schalter, „Zuletzt geprüft“,
  „Jetzt suchen“ und dem Ergebnis der letzten Prüfung.
- **Beipackzettel und Kurzanleitung** nennen die Prüfung und was sie überträgt.
- **Ansicht fürs iPad** — unverändert bis auf die Versionsnummer.

## [1.2.3 (33)] - 2026-09-05

Erste Veröffentlichung unter GPL-3.0-or-later (macOS-App) und
AGPL-3.0-or-later (Ansicht fürs iPad).

### Added

- **Jahresplanung im Wochenraster** — native macOS-App (Swift/SwiftUI,
  macOS 26, Apple Silicon, ohne fremde Bibliothek): Kalenderwochen als
  Spalten, Klassen und Kurse als Zeilen, Vorhaben als Kacheln je Zelle;
  Schulwochen-Zählung („KW X / Y. Schulwoche“) ab dem ersten Schultag.
- **Planungsdateien** — neue Planung mit Zeitraum, Wochenzahl, erstem
  Schultag und Klassen/Kursen aus einer Standardliste, wahlweise mit Übernahme
  aus der aktiven Planung; Öffnen und Sichern als JSON (`⌘O`, `⌘S`),
  Klartext-Export mit Rückfrage (`⌥⌘S`); laufende Sicherung auf dem Rechner
  samt Vorgängerfassung.
- **Klassen, Kurse und Fächer** — Fächer mit Fachfarben, Farbe je Zeile aus
  einer Palette von 24 Farben, Unterrichtstage je Klasse/Kurs, Verwaltungs-
  und Curriculumdatei je Kurs.
- **Vorhaben** — Titel, Wochentag und Datum, Dringlichkeit, Haken
  „durchgeführt“ und Kommentar; anlegen, kopieren, verschieben und ziehen (auch mehrere),
  Reihenfolge in der Zelle, Titel direkt ändern, Suche (`⌘F`).
- **Materialien kuratieren** — je Vorhaben Verweise auf Dateien und Ordner
  über einen Basisordner sowie Weblinks; je Klasse/Kurs eine Verwaltungs- und
  eine Curriculumdatei, aus der Kursspalte zu öffnen.
- **Ferien und unterrichtsfreie Zeiten** — Ferienzeiträume, Sperrzeiträume
  je Kurs, ganze Wochen oder einzelne Zellen unterrichtsfrei.
- **Überblicke** — alle Prüfungen chronologisch und kursübergreifend, die
  heute anstehenden Vorhaben zum Abhaken (`⌘D`), Sprung zur laufenden Woche
  (`⌘J`), Spaltenbreite in drei Stufen, Hell/Dunkel/Systemvorgabe.
- **Drucken und PDF** — blattweiser Ausdruck des Rasters und Export als
  PDF.
- **Verschlüsselung** — AES-256-GCM über einen zufälligen Datenschlüssel,
  der in drei Wicklungen im Kopf jeder Datei liegt: Secure Enclave dieses
  Macs (Touch ID oder Anmeldepasswort), Passphrase (PBKDF2) und gedruckter
  Wiederherstellungsschlüssel; Freigabe beim Start wie bei iWork; Passphrase
  ändern, Schlüssel erneuern, Verschlüsselung aufheben; die Ersteinrichtung
  fragt zuerst nach der Verschlüsselung, dann nach der Sicherungskopie. Kein
  Geheimnis liegt irgendwo im Klartext.
- **Sicherungskopie beim Beenden** — eine Kopie der Planung in einen Ordner
  der Wahl (etwa iCloud Drive), ausschließlich verschlüsselt; Haken und
  Kommentare aus der Ansicht kommen über die Statusdatei versiegelt zurück.
- **Hilfe** — Tour durch die Oberfläche, Kurzanleitung, Über-Dialog mit
  Lizenz und Adresse des Quelltextes.
- **Ansicht fürs iPad** — eine einzige HTML-Datei ohne Abhängigkeiten
  (<https://3ducation.org/upapp/>): öffnet die verschlüsselte Kopie mit der
  Passphrase (Web Crypto), zeigt die Planung als Raster oder Liste, nimmt
  Haken und Kommentare je Vorhaben entgegen und schreibt die Statusdatei
  versiegelt zurück (Teilen, verbundene Datei oder Download); blattweiser
  Ausdruck; Content Security Policy mit Hashes; Info-Blatt mit Lizenz und
  Quelltext.
- **Weitergabe** — mit Developer ID signiert und von Apple beglaubigt; Abbild
  (DMG) mit Lizenztext und Beipackzettel; `bauen.sh` und `beglaubigen.sh`;
  346 Prüfungen in 39 Suiten sowie Abgleichskripte, die App und Ansicht
  gegeneinander halten (`masse_pruefen.py`, `abzug_pruefen.py`,
  `tresor_pruefen.py`, `csp_hashes.py`, `schulwochen_pruefen.py`,
  `leser_pruefen.py`, `weblinks_pruefen.py`).
