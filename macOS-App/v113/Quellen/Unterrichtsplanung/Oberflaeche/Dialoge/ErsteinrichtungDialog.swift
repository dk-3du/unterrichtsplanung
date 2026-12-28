// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Die vier Fragen beim ersten Start, alle freiwillig. Zuerst:
/// Soll die Planung verschlüsselt werden? Wer will, richtet sie gleich hier
/// ein — in den zwei Schritten aus „Einstellungen → Verschlüsselung“ —, wer
/// nicht, überspringt. Ohne Planung steht diese Frage vor „Neue Planung“ und
/// führt dorthin; eingeschaltet wird dann mit „Planung anlegen“ (v84, D1b).
/// Nach der Planung: Soll die App beim Beenden zusätzlich eine
/// Kopie ablegen? Die Web App auf dem iPad liest diese Kopie.
/// Dann: Soll die App beim Öffnen nach Updates suchen? Zuletzt: Soll der
/// Vorhaben-Dialog die Materialliste von 3ducation.org anbieten (v71, E176)?
/// Gefragt wird genau einmal; „Überspringen“, „Später“ und „Nicht jetzt“
/// zählen als Antwort.
///
/// Dazu der Hinweis zur Datenverwaltung: Die Kopie gibt es nur
/// verschlüsselt, mit der Wahl des Ordners wird die Verschlüsselung
/// eingerichtet, falls die erste Frage sie nicht schon gebracht hat. Das
/// gehört gesagt, bevor die ersten Daten hineingehen.
struct ErsteinrichtungDialog: View {
    @Environment(Planungsspeicher.self) private var speicher
    @Environment(\.dismiss) private var schliessen

    @State private var passphrase = ""
    @State private var wiederholung = ""
    @State private var verwahrt = false
    /// Der Hinweis, womit dieser Mac beim Start öffnet, ist bestätigt (B33).
    @State private var verstanden = false
    @State private var fehler: String?
    @State private var hinweis: String?
    /// Wie viele Fragen das Blatt stellt: vier — oder drei, wenn es ohne die
    /// Verschlüsselungsfrage begann, weil die Planung schon versiegelt war und
    /// Frage 1 nicht vor ihr stand (E355).
    @State private var fragen = 4

    /// Solange die Ablage nicht geschrieben werden kann, wird nichts
    /// eingeschaltet — wie im Verschlüsselungsblatt steht der Grund vorweg.
    private var sperrgrund: String? { speicher.schutzuebergangGesperrt }

    private var inDerEinrichtung: Bool {
        switch speicher.ersteinrichtungsschritt {
        case .verschluesselung, .passphrase, .blatt: true
        case .sicherung, .updates, .materialien: false
        }
    }

    var body: some View {
        // Die dritte und die vierte Frage sind kurz — ihr Blatt auch.
        Dialograhmen(titel: titel, unterzeile: unterzeile, breite: 640,
                     hoehe: [.updates, .materialien].contains(speicher.ersteinrichtungsschritt) ? 560 : 680,
                     beimSchliessen: zurueck) {
            // Ein Verlust beim Öffnen einer Planung — die Meldung folgt nach dem Blatt (E779, Z-AW10N-04).
            if let titel = speicher.verlustUnterDerErsteinrichtung {
                Section {
                    // Warnzeile in der einen Erscheinung (E1144).
                    Erlaeuterung(Planungsspeicher.verlustzeileErsteinrichtung(titel), warnung: true)
                }
            }
            switch speicher.ersteinrichtungsschritt {
            case .verschluesselung:
                verschluesselungsfrage
            case .passphrase:
                Passphrasenwahl(passphrase: $passphrase, wiederholung: $wiederholung,
                                mitEinleitung: false)
            case .blatt(let schluessel):
                Wiederherstellungsschritt(schluessel: schluessel, verwahrt: $verwahrt,
                                          verstanden: $verstanden)
            case .sicherung:
                sicherungsfrage
            case .updates:
                Updatefrage()
            case .materialien:
                Materialfrage()
            }
            if speicher.schluesselarbeitLaeuft {
                Schluesselarbeitszeile()
            }
            if let fehler {
                Section {
                    // Warnzeile in der einen Erscheinung (E1144).
                    Erlaeuterung(fehler, warnung: true)
                }
            }
            if let sperrgrund, inDerEinrichtung {
                Section {
                    // Warnzeile in der einen Erscheinung (E1144). Die Abhilfe nur bei zu großer Planung; bei den
                    // übrigen Sperren hilft Kürzen nicht (W2-09, E1782).
                    Erlaeuterung(sperrgrund.satzanfang.nachVorgangAlsSatz("Die Verschlüsselung lässt sich gerade nicht einschalten")
                                 + " "
                                 + (speicher.sicherung.sperreWegenGroesse
                                    ? "Abhilfe: Beschreibungen und Kommentare kürzen oder Vorhaben entfernen. " : "")
                                 + "Sobald die Sicherung wieder gelingt, geht es unter „Einstellungen“ weiter.",
                                 warnung: true)
                }
            }
        } fuss: {
            fuss
        }
        .onAppear {
            fragen = Planungsspeicher.ersteinrichtungFragen(schritt: speicher.ersteinrichtungsschritt,
                                                           frage: speicher.verschluesselungsfrage)
        }
    }

    private var titel: String {
        switch speicher.ersteinrichtungsschritt {
        case .verschluesselung, .passphrase, .blatt: "Verschlüsselung"
        case .sicherung: "Sicherungskopie beim Beenden"
        case .updates: "Updates"
        case .materialien: Materialien.titel
        }
    }

    private var unterzeile: String {
        let freiwillig = "freiwillig, einmalig — später jederzeit unter „Einstellungen“ änderbar"
        return switch speicher.ersteinrichtungsschritt {
        case .verschluesselung: "Ersteinrichtung, Frage 1 von \(fragen) — " + freiwillig
        case .passphrase: "Ersteinrichtung — Schritt 1 von 2: eine Passphrase wählen"
        case .blatt: "Ersteinrichtung — Schritt 2 von 2: den Wiederherstellungsschlüssel verwahren"
        case .sicherung: "Ersteinrichtung, Frage \(fragen - 2) von \(fragen) — " + freiwillig
        case .updates: "Ersteinrichtung, Frage \(fragen - 1) von \(fragen) — " + freiwillig
        case .materialien: "Ersteinrichtung, Frage \(fragen) von \(fragen) — " + freiwillig
        }
    }

    // ── Frage 1: die Verschlüsselung ──────────────────────────────────────

    /// Ohne Planung steht die Frage vor „Neue Planung“ (v84, D1b).
    private var vorDerPlanung: Bool { !speicher.hatPlanung }

    @ViewBuilder
    private var verschluesselungsfrage: some View {
        // Eine Vorbereitung ging verloren, ohne eingeschaltet zu haben (E477 b, E478).
        if speicher.verschluesselungsfrage == .verworfen { verworfenHinweis }
        Section {
            Text("Die App sichert die Planung laufend auf diesem Rechner, im Klartext, "
                 + "solange die Verschlüsselung aus ist. FileVault schützt die Planung unabhängig "
                 + "davon. Ist die Verschlüsselung eingeschaltet, versiegelt die App die "
                 + "Ablage, jede Kopie und jeden Export mit einem zufälligen Datenschlüssel "
                 + "(AES-256).")
            Text("Auf diesem Mac genügt \(Tresor.freigabeName) zum Öffnen der Planung. "
                 + "Überall sonst gilt die Passphrase: in der Web App, "
                 + "auf einem neuen Rechner und für eine exportierte Datei. Für "
                 + "den Notfall gibt es einen gedruckten Wiederherstellungsschlüssel.")
        } header: {
            Text("Worum es geht")
        }

        Section {
            Text("Jetzt einrichten heißt zwei kurze Schritte: eine Passphrase wählen, den "
                 + "Wiederherstellungsschlüssel verwahren. Überspringen heißt: Die Planung "
                 + "bleibt im Klartext, bis die Verschlüsselung unter „Einstellungen“ "
                 + "eingeschaltet wird.")
            Text("Die Lernendenverwaltung und den Import aus IServ gibt es nur mit "
                 + "eingeschalteter Verschlüsselung.")
            Text("Die Sicherungskopie beim Beenden gibt es nur verschlüsselt: Wer sie wählt, richtet "
                 + "spätestens damit die Verschlüsselung ein. Die Frage dazu folgt"
                 + (vorDerPlanung ? ", sobald die Planung angelegt ist." : " gleich danach."))
            // Gilt der ganzen Frage: als letzte Zeile im Kasten (E1122).
            Erlaeuterung(Self.frage1Fuss(vorDerPlanung: vorDerPlanung))
        } header: {
            Text("Das ist die Frage")
        }
    }

    /// Die Erläuterung im Kasten von Frage 1 (E1122) — ohne Planung mit „Planung öffnen …“ (E777, G3-03).
    static func frage1Fuss(vorDerPlanung: Bool) -> String {
        (vorDerPlanung
         ? "Eingeschaltet wird erst mit „Planung anlegen“ im nächsten Blatt; bis dahin "
           + "ist nichts geschehen. „Planung öffnen …“ übernimmt stattdessen eine Planung eines anderen Macs — "
           + "eine versiegelte mit ihrer Passphrase und ihrem Wiederherstellungsschlüssel."
         : "Die Verschlüsselung ist erst eingeschaltet, wenn das Wiederherstellungsblatt "
           + "bestätigt ist; bis dahin ändert sich nichts.")
            + " Der Rückweg bleibt offen: „Verschlüsselung aufheben“ unter „Einstellungen“."
    }

    // ── Frage 2: die Sicherungskopie ──────────────────────────────────────

    /// Der Satz zu einer verlorenen Vorbereitung — in Frage 1 nach E477 b/E478, in Frage 2 nach einer Übernahme,
    /// die sie ersetzt hat (E720).
    private var verworfenHinweis: some View {
        Section {
            // Warnzeile in der einen Erscheinung (E1144).
            Erlaeuterung("Die zuvor vorbereitete Verschlüsselung ist verworfen — ein dabei notierter "
                         + "Wiederherstellungsschlüssel gilt nicht.", warnung: true)
        }
    }

    @ViewBuilder
    private var sicherungsfrage: some View {
        // Die Übernahme einer versiegelten Planung hat die Vorbereitung aus Frage 1 ersetzt (E719, E720).
        if speicher.verschluesselungsfrage == .ersetzt { verworfenHinweis }
        Section {
            Text("Die App sichert die Planung laufend auf diesem Rechner. Daran ändert "
                 + "diese Frage nichts, und dafür ist nichts einzustellen.")
        } header: {
            Text("Das läuft ohnehin")
        }

        Section {
            Text("Zusätzlich kann die App bei jedem Beenden eine Kopie der Planung in "
                 + "einen frei gewählten Ordner legen — immer unter demselben Namen, sodass "
                 + "jede Kopie die vorige ersetzt.")
            Text("Liegt dieser Ordner in einem Cloud-Speicher oder auf einem Wechseldatenträger, "
                 + "lässt sich die Planung unterwegs "
                 + "ansehen: Die Web App unter 3ducation.org/upapp/ öffnet die Datei im "
                 + "Browser.")
            Text("Dort lassen sich Vorhaben abhaken und kommentieren — diese App holt beides "
                 + "beim Start und nach dem Aufwachen des Macs aus dem Ruhezustand von "
                 + "selbst zurück. Die Planung selbst (Titel, "
                 + "Wochen, Klassen/Kurse, Termine) bleibt dem Mac vorbehalten.")
            // Warnzeile in der einen Erscheinung (E1144).
            if let hinweis {
                Erlaeuterung(hinweis, warnung: true)
            }
            // Gilt der ganzen Frage: als letzte Zeile im Kasten, nach der Warnzeile (E1122).
            Erlaeuterung("Die App liest im Ordner nur die Statusdatei der Web App und räumt dort nie "
                         + "auf. Gleich nach der Wahl schreibt sie einmal hinein — so steht "
                         + "sofort fest, dass es klappt. Die verbindliche Sicherung bleibt der Export "
                         + "als JSON-Datei (⌘S).")
        } header: {
            Text("Das ist die Frage")
        }

        // Wortgleich mit dem Beipackzettel des DMG (bauen.sh) —
        // solange die Verschlüsselung aus ist; danach bleibt, was noch gilt.
        Section {
            Label {
                if speicher.verschluesselt {
                    Text("Die Verschlüsselung ist eingeschaltet: Die App schreibt die Kopie nur "
                         + "versiegelt, und die Web App öffnet sie mit der Passphrase. "
                         + "Schnappschüsse und Sicherungen des Systems, die vor dem Einschalten "
                         + "entstanden sind, bleiben davon unberührt.")
                } else {
                    Text(Planungsspeicher.datenschutzhinweis)
                }
            } icon: {
                Image(systemName: Zeichen.schloss)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Das ist zu bedenken")
        }
    }

    // ── Fuß ───────────────────────────────────────────────────────────────

    @ViewBuilder
    private var fuss: some View {
        switch speicher.ersteinrichtungsschritt {
        case .verschluesselung:
            // Vor der ersten Planung: eine Planung von einem anderen Mac öffnen — versiegelt wird sie samt
            // ihren Schlüsseln übernommen (E716, E707).
            if vorDerPlanung {
                Button("Planung öffnen …") { speicher.importDialog() }
            }
            Button("Überspringen") { ueberspringen() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Verschlüsselung einrichten …") { speicher.ersteinrichtungEinrichten() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(sperrgrund != nil)
        case .passphrase:
            Button("Abbrechen") { abbrechen() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Weiter") { weiter() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(speicher.schluesselarbeitLaeuft || sperrgrund != nil
                          || !Passphrasenwahl.vollstaendig(passphrase, wiederholung))
        case .blatt:
            Button("Abbrechen") { abbrechen() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            // Vor der Planung gibt es nichts zu versiegeln: weiter zu „Neue Planung“ (D1b).
            Button(vorDerPlanung ? "Weiter zur Planung" : "Verschlüsselung einschalten") {
                if vorDerPlanung { speicher.ersteinrichtungZurPlanung() } else { einschalten() }
            }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!verwahrt || !verstanden || sperrgrund != nil)
        case .sicherung:
            Button("Später") { spaeter() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Ordner wählen …") { waehlen() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        case .updates:
            Button("Nicht jetzt") { updates(false) }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Einschalten") { updates(true) }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        case .materialien:
            Button("Nicht jetzt") { materialien(false) }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Einschalten") { materialien(true) }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    /// ⎋: auf der ersten Frage überspringen, in der Einrichtung zurück zur
    /// Frage, auf der zweiten „Später“, auf der dritten und vierten „Nicht jetzt“ — nie
    /// aus einer Frage heraus das ganze Blatt, sonst fiele die nächste
    /// unbeantwortet weg.
    private func zurueck() {
        switch speicher.ersteinrichtungsschritt {
        case .verschluesselung: ueberspringen()
        case .passphrase, .blatt: abbrechen()
        case .sicherung: spaeter()
        case .updates: updates(false)
        case .materialien: materialien(false)
        }
    }

    /// Abseits des Hauptstrangs; das Blatt bleibt bedienbar, „Weiter“ gesperrt.
    private func weiter() {
        fehler = nil
        verwahrt = false
        verstanden = false
        let eingegeben = passphrase
        speicher.schluesselarbeitAnstossen {
            do {
                try await speicher.ersteinrichtungWeiterAsynchron(passphrase: eingegeben)
                // Die Felder tragen die Passphrase nicht länger als nötig (G110-15). Nach einem Fehler bleiben sie stehen, ebenso
                // nach einem verworfenen Ergebnis: Dann steht darin schon, was nach „Abbrechen“ neu getippt wurde.
                guard case .blatt = speicher.ersteinrichtungsschritt else { return }
                passphrase = ""
                wiederholung = ""
            } catch {
                fehler = error.localizedDescription
            }
        }
    }

    /// Was die erste Frage an Fehlertext hinterließ, gehört nicht auf die zweite.
    private func ueberspringen() {
        fehler = nil
        speicher.ersteinrichtungUeberspringen()
    }

    /// Nimmt der Speicher den Übergang zurück, steht wieder die Frage — mit
    /// dem Grund im Blatt, das offen bleibt und den Melder verdeckte.
    private func einschalten() {
        fehler = nil
        if case .zurueckgenommen(let grund) = speicher.ersteinrichtungEinschalten().ablage {
            fehler = grund.satzanfang.nachVorgangAlsSatz("Nicht eingeschaltet") + " Die Planung bleibt, wie sie war."
            passphrase = ""
            wiederholung = ""
            verwahrt = false
            verstanden = false
        }
    }

    private func abbrechen() {
        fehler = nil
        passphrase = ""
        wiederholung = ""
        verwahrt = false
        verstanden = false
        speicher.ersteinrichtungAbbrechen()
    }

    /// „Später“ schließt nicht: Die dritte Frage folgt.
    private func spaeter() {
        speicher.ersteinrichtungBeantwortet()
        speicher.ersteinrichtungZuUpdates()
    }

    /// Weiter geht es erst, wenn die Kopie wirklich liegt — sonst verschwände
    /// mit der Frage die Gelegenheit, einen anderen Ordner zu wählen.
    private func waehlen() {
        speicher.ersteinrichtungBeantwortet()
        hinweis = nil
        speicher.autoexportOrdnerWaehlen { gelungen in
            if gelungen { speicher.ersteinrichtungZuUpdates(); return }
            // Leer heißt: abgebrochen.
            guard !speicher.autoexportOrdner.isEmpty else { return }
            hinweis = "In diesen Ordner ließ sich nicht schreiben — bitte einen anderen wählen."
        }
    }

    /// „Nicht jetzt“ und „Einschalten“ schließen nicht: Die vierte Frage folgt.
    private func updates(_ erlauben: Bool) {
        speicher.ersteinrichtungUpdates(erlauben: erlauben)
    }

    /// Die vierte Antwort schließt das Blatt.
    private func materialien(_ erlauben: Bool) {
        speicher.ersteinrichtungMaterialien(erlauben: erlauben)
        schliessen()
    }
}
