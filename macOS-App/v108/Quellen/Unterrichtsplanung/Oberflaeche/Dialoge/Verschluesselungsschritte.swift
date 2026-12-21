// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Die zwei Schritte der Einrichtung — dieselben unter „Einstellungen →
// Verschlüsselung“ und in der Ersteinrichtung. Abschnitte einer
// gruppierten Form; den Fuß mit „Weiter“ und „Einschalten“ stellt das Blatt,
// das sie zeigt.

/// Schritt 1: die Passphrase wählen (Einrichtung) — oder beim Erneuern des
/// Schlüssels die bisherige belegen und eine neue wählen.
struct Passphrasenwahl: View {
    @Binding var passphrase: String
    @Binding var wiederholung: String
    /// Erneuern: dazu die bisherige Passphrase, die belegt wird.
    var bisherige: Binding<String>? = nil
    var erneuern: Bool { bisherige != nil }
    /// Der Absatz „Worum es geht“ — die Ersteinrichtung hat ihn schon gesagt.
    var mitEinleitung = true

    /// Vor dem Einschalten (R97-04, E1309; Wortlaut E1317, seit 2.9.7 nach W8-55): Die App übernimmt danach keinen
    /// unverschlüsselten Stand der Web App mehr.
    static let erinnerungEinrichten = "Haken und Kommentare aus der Web App bitte vorher übertragen: Nach dem Einschalten übernimmt die App keinen unverschlüsselten Stand der Web App mehr."

    /// Vor dem Erneuern (R97-E1, E1322; seit 2.9.7 nach W8-55 und R13): Die App übernimmt danach keinen Stand der Web
    /// App mehr, der mit dem alten Schlüssel versiegelt ist.
    static let erinnerungErneuern = "Haken und Kommentare aus der Web App bitte vorher übertragen: Nach dem Erneuern übernimmt die App keinen Stand der Web App mehr, der mit dem alten Schlüssel versiegelt ist."

    /// Die Erinnerung als letzte Zeile in „Worum es geht“: beim Einschalten und beim Erneuern (E1309, E1322).
    static func erinnerung(erneuern: Bool) -> String {
        erneuern ? erinnerungErneuern : erinnerungEinrichten
    }

    /// Ob „Weiter“ freizugeben ist — für den Fuß des Blatts. Beim Erneuern
    /// muss die bisherige belegt und die neue eine andere sein.
    static func vollstaendig(_ passphrase: String, _ wiederholung: String,
                             bisherige: String? = nil) -> Bool {
        Tresor.passphraseZulaessig(passphrase) && passphrase == wiederholung
            && (bisherige.map { !$0.isEmpty && $0 != passphrase } ?? true)
    }

    private var langGenug: Bool { Tresor.passphraseZulaessig(passphrase) }
    private var laengentext: String {
        let zahl = "\(passphrase.count) Zeichen"
        return langGenug ? zahl : zahl + " — mindestens \(Tresor.passphraseMindestlaenge)"
    }

    /// Warum „Weiter“ gesperrt bleibt, sobald es nicht die Länge ist —
    /// sonst stünde nur ein grauer Knopf da.
    private var hinweis: String? {
        if passphrase.count >= Tresor.passphraseMindestlaenge, !langGenug {
            return "Nur Leerzeichen gelten nicht."
        }
        if let bisherige, !bisherige.wrappedValue.isEmpty, passphrase == bisherige.wrappedValue {
            return "Die neue Passphrase ist die bisherige — bitte eine andere wählen."
        }
        if !wiederholung.isEmpty, wiederholung != passphrase {
            return "Die Wiederholung weicht ab."
        }
        return nil
    }

    var body: some View {
        if mitEinleitung {
            Section {
                if erneuern {
                    Text("Ein frischer Datenschlüssel versiegelt Ablage, Lesezeichen, Nebendateien, "
                         + "Kopie und Statusdatei neu — mit einer neuen Passphrase und einem neuen "
                         + "Wiederherstellungsblatt. Die bisherige Passphrase öffnet danach nichts "
                         + "mehr, was diese App schreibt; Kopien, die vorher jemand mitgenommen hat, "
                         + "bleiben davon unberührt.")
                    // Gilt dem Erneuern insgesamt: als letzte Zeile im Kasten (E1122, E1322).
                    Erlaeuterung(Self.erinnerung(erneuern: true))
                } else {
                    Text("Die App versiegelt die Planung mit einem zufälligen Datenschlüssel (AES-256). Auf "
                         + "diesem Mac genügt \(Tresor.freigabeName) zum Öffnen. Überall sonst gilt die "
                         + "Passphrase: in der Web App, auf einem neuen Rechner und für eine exportierte "
                         + "Datei.")
                    // Gilt dem Einschalten insgesamt: als letzte Zeile im Kasten (E1122).
                    Erlaeuterung(Self.erinnerung(erneuern: false))
                }
            } header: {
                Text("Worum es geht")
            }
        }

        Section {
            if let bisherige {
                SecureField("Bisherige Passphrase", text: bisherige)
                    .textContentType(.password)
            }
            SecureField(erneuern ? "Neue Passphrase" : "Passphrase", text: $passphrase)
                .textContentType(.newPassword)
            SecureField(erneuern ? "Neue Passphrase wiederholen" : "Passphrase wiederholen", text: $wiederholung)
                .textContentType(.newPassword)
            LabeledContent("Länge") {
                Text(laengentext)
                    .foregroundStyle(langGenug ? Color.secondary : Color.orange)
                    .monospacedDigit()
            }
            // Gleich nach „Länge“, vor der Warnzeile, die beim Tippen kommt und geht — so springt die Erläuterung nicht
            // (E1122).
            if erneuern {
                Erlaeuterung("Nur wer die bisherige Passphrase kennt, darf den Schlüssel erneuern; die neue "
                             + "muss eine andere sein — mindestens \(Tresor.passphraseMindestlaenge) Zeichen.")
            } else {
                Erlaeuterung("Mindestens \(Tresor.passphraseMindestlaenge) Zeichen, sonst keine Regeln. "
                             + "Ein Satz, den man behält, ist besser als acht Sonderzeichen, die man "
                             + "aufschreibt. Die Härte der Verschlüsselung ist die Härte dieser "
                             + "Passphrase — eine kurze gleicht kein Verfahren aus. FileVault schützt "
                             + "mehr als diese Einstellung; sie schützt vor allem die Kopie, die den "
                             + "Rechner verlässt.")
            }
            // Warnzeile in der einen Erscheinung (E1144).
            if let hinweis {
                Erlaeuterung(hinweis, warnung: true)
            }
        } header: {
            Text(erneuern ? "Bisherige belegen, neue wählen" : "Eine Passphrase wählen")
        }
    }
}

/// Solange die Schlüsselableitung abseits des Hauptstrangs läuft: ein Kreisel
/// und ein Satz — die Knöpfe des Blatts sind derweil gesperrt.
struct Schluesselarbeitszeile: View {
    var body: some View {
        Section {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Der Schlüssel wird abgeleitet — das dauert einen Moment.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Der Abschnitt „Dieser Mac“ (B33): womit dieser Mac beim Start öffnet — der
/// Kern fett, damit er ins Auge fällt; Symbol Touch ID oder Schlüssel. Der
/// Hinweis kommt aus dem Ergebnis der Vorbereitung (E139), nicht aus dem Gerät.
struct Starthinweiszeile: View {
    let hinweis: Tresor.Starthinweis
    let symbol: String

    var body: some View {
        Label {
            // Interpolation statt `+`: Das Zusammenfügen von `Text` ist unter
            // macOS 26 veraltet (der Wächter zählte zwei Warnungen).
            Text("\(hinweis.vorsatz.map { $0 + " " } ?? "")\(Text(hinweis.kern).bold()) \(hinweis.rest)")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
        }
    }
}

/// Schritt 2: das Blatt mit dem Wiederherstellungsschlüssel — drucken oder als
/// PDF sichern — und die Bestätigung, die erst scharf schaltet.

struct Wiederherstellungsschritt: View {
    @Environment(Planungsspeicher.self) private var speicher

    let schluessel: String
    var erneuern = false
    @Binding var verwahrt: Bool
    /// Der Hinweis „Dieser Mac“ ist gelesen und bestätigt (B33) — ohne beide
    /// Bestätigungen wird nicht eingeschaltet.
    @Binding var verstanden: Bool

    private var planungstitel: String { speicher.planung?.titel ?? "Unterrichtsplanung" }

    var body: some View {
        Section {
            // Nicht markierbar: Die Zwischenablage wandert über den Rechner hinaus
            // (Universal Clipboard); der digitale Weg ist die PDF-Datei.
            Text(schluessel)
                .font(.system(.title3, design: .monospaced).weight(.semibold))
                .kerning(1)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 8)
            HStack(spacing: 12) {
                Button {
                    Wiederherstellungsblatt.drucken(schluessel: schluessel,
                                                    planungstitel: planungstitel, speicher: speicher)
                } label: {
                    Label("Drucken …", systemImage: Zeichen.drucker)
                }
                Button {
                    Wiederherstellungsblatt.alsPDFSichern(schluessel: schluessel,
                                                          planungstitel: planungstitel,
                                                          speicher: speicher)
                } label: {
                    Label("Als PDF sichern …", systemImage: Zeichen.datei)
                }
            }
            // Gilt dem ganzen Kasten: als letzte Zeile (E1122).
            Erlaeuterung("Er öffnet die Planung — die Ablage, die Kopie und jede exportierte Datei —, wenn "
                         + "die Passphrase vergessen ist. Er wird nirgends gespeichert und nur "
                         + "jetzt gezeigt. Verwahren wie bei FileVault: gedruckt, an einem sicheren "
                         + "Ort, nicht neben der Planung und nicht in der Cloud der Kopie.")
        } header: {
            Text("Der Wiederherstellungsschlüssel")
        }

        Section {
            Toggle("Ich habe den Wiederherstellungsschlüssel verwahrt", isOn: $verwahrt)
        }

        // Vor dem Einschalten, womit dieser Mac beim Start öffnet (B33) — aus
        // dem Ergebnis der Vorbereitung (E139, N64-02): angelegt → der
        // Starthinweis nach der Bedingung der Wicklung; nicht verfügbar → die
        // Passphrase ist fällig; gescheitert → warum und wie es weitergeht
        // (B32, E131). Bis 1.7.5 galt „kein Grund“ als „Wicklung da“ — im
        // Prüfstand, der die Enklave meidet, in jedem Abbild. Mit eigener
        // Bestätigung: Ein Missverständnis hier kostet viel Frust (Nutzer,
        // 16.09.2026). `nil` (keine Vorbereitung bekannt — hier nicht zu
        // erwarten) fällt auf das Gerät zurück.
        Section {
            switch speicher.vorbereitungGeraet {
            case .gescheitert(let grund)?:
                // Warnzeile in der einen Erscheinung (E1144).
                Erlaeuterung(grund, warnung: true)
            case let geraet?:
                if let hinweis = geraet.starthinweis {
                    Starthinweiszeile(hinweis: hinweis,
                                      symbol: geraet == .angelegt(biometrie: true) ? Zeichen.touchID : Zeichen.schluessel)
                }
            case nil:
                Starthinweiszeile(hinweis: Tresor.starthinweis,
                                  symbol: Tresor.biometrieEingerichtet ? Zeichen.touchID : Zeichen.schluessel)
            }
            Toggle("Ich habe den Hinweis zur Öffnung der Planung verstanden", isOn: $verstanden)
            // Gilt beiden Bestätigungen: als letzte Zeile im Kasten (E1122).
            // Ohne Planung (Ersteinrichtung vor „Neue Planung“, v84, D1b) wird erst beim Anlegen eingeschaltet.
            Erlaeuterung(erneuern
                         ? "Erst mit beiden Bestätigungen wird der Schlüssel erneuert."
                         : speicher.planung == nil
                           ? "Erst mit beiden Bestätigungen geht es weiter zur Planung; eingeschaltet wird mit "
                             + "„Planung anlegen“. Bis dahin ist nichts geschehen."
                           : "Erst mit beiden Bestätigungen wird die Verschlüsselung eingeschaltet. Bis "
                             + "dahin ist nichts geschehen.")
        } header: {
            Text("Dieser Mac")
        }
    }
}
