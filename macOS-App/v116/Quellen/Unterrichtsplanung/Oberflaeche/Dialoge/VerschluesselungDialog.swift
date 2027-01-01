// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

// ── Entsperren ────────────────────────────────────────────────────────────

/// Die Freigabe beim Start oder für eine fremde Datei: Touch ID läuft von
/// selbst an; darunter, wie in der Web App, immer nur eines von zwei Feldern —
/// Passphrase oder Wiederherstellungsschlüssel — kein Aufklappen: Ein Knopf am
/// Aufklappzustand einer `DisclosureGroup` blieb wirkungslos, und ein aufgeklapptes
/// Feld zeigte in der gruppierten Form nur seine Beschriftung. Das Blatt schließt
/// sich, sobald der Speicher die Freigabe hat.
struct EntsperrenDialog: View {
    @Environment(Planungsspeicher.self) private var speicher
    @Environment(\.dismiss) private var schliessen

    @State private var passphrase = ""
    @State private var wiederherstellung = ""
    @FocusState private var fokus: Planungsspeicher.Entsperrungsweg?

    private var fuerAblage: Bool { speicher.entsperrungFuerAblage }
    /// Eine versiegelte Planung, die dieser Mac samt ihren Schlüsseln übernimmt (E707, E715).
    private var uebernimmt: Bool { speicher.entsperrungUebernimmt }
    private var mitWiederherstellung: Bool { speicher.entsperrungsweg == .wiederherstellung }
    /// Nur leer sperrt — nicht getrimmt: Eine Passphrase aus Leerraum, die
    /// eine frühere Fassung annahm, muss weiter hineinkommen.
    private var eingabeLeer: Bool {
        mitWiederherstellung ? wiederherstellung.trimmingCharacters(in: .whitespaces).isEmpty : passphrase.isEmpty
    }
    /// Das Häkchen gibt es für die Ablage und für eine Planung, die dieser Mac
    /// übernimmt (E707) — nur, wo eine Enklave da ist.
    private var mitHaekchen: Bool { (fuerAblage || uebernimmt) && Tresor.enklaveVerfuegbar }
    /// Das Blatt wächst mit dem, was es zeigt — sonst rutscht der
    /// Fehlerabschnitt unter den Rand.
    private var hoehe: CGFloat {
        430 + (mitHaekchen ? 50 : 0) + (speicher.enklaveMoeglich ? 46 : 0) + (uebernimmt ? 34 : 0)
            + (speicher.entsperrungFehler == nil ? 0 : 74)
    }

    var body: some View {
        @Bindable var speicher = speicher
        // Kompakt wie das Passwortblatt von Numbers: ein Feld, das Häkchen, die
        // Wege daneben; die Systemabfrage steht davor allein.
        Dialograhmen(titel: fuerAblage ? "Passphrase eingeben" : uebernimmt ? "Planung übernehmen" : "Datei entsperren",
                     unterzeile: fuerAblage
                        ? "Die Planung auf diesem Mac ist verschlüsselt"
                        : uebernimmt
                        ? "Die Planung ist verschlüsselt. Mit ihrer Übernahme gelten ihre Passphrase und ihr "
                          + "Wiederherstellungsschlüssel auf diesem Mac."
                        : "Die geöffnete Datei ist mit einem anderen Schlüssel versiegelt",
                     breite: 540, hoehe: hoehe,
                     beimSchliessen: abbrechen) {
            Section {
                if mitWiederherstellung {
                    TextField("Wiederherstellungsschlüssel", text: $wiederherstellung,
                              prompt: Text("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX"))
                        .labelsHidden()
                        .monospaced()
                        .autocorrectionDisabled()
                        .focused($fokus, equals: .wiederherstellung)
                        .onSubmit(entsperren)
                } else {
                    // Die eigene Zeile lässt dem Knopf „Passwörter …“ der
                    // Systemergänzung Platz; er erreicht den Eintrag der Passwörter-App.
                    SecureField("Passphrase", text: $passphrase, prompt: Text("Passphrase"))
                        .labelsHidden()
                        .textContentType(.password)
                        .focused($fokus, equals: .passphrase)
                        .onSubmit(entsperren)
                }
                // Gilt dem einen Feld, dessen Etikett verborgen ist: eigene Zeile direkt darunter, im Kasten (E1122).
                Erlaeuterung(fusszeile)
            } header: {
                Text(mitWiederherstellung ? "Wiederherstellungsschlüssel" : "Passphrase")
            }

            if mitHaekchen {
                Section {
                    // Gilt genau dem Kästchen: als zweiter Text im Etikett — die Unterzeile beginnt unter seinem Titel,
                    // nicht unter dem Kästchen (E1122, R-BG5b-03).
                    Toggle(isOn: $speicher.enklaveMerken) {
                        Text(Tresor.schalterName)
                        Text(haekchentext)
                    }
                    .toggleStyle(.checkbox)
                }
            }

            Section {
                Button(mitWiederherstellung
                       ? "Stattdessen die Passphrase eingeben"
                       : "Stattdessen den Wiederherstellungsschlüssel eingeben") {
                    speicher.entsperrungswegWechseln()
                }
                if speicher.enklaveMoeglich {
                    Button {
                        speicher.entsperrenMitEnklave()
                    } label: {
                        Label("\(Tresor.freigabeNameGross(biometrie: speicher.geraeteBiometrie)) erneut versuchen",
                              systemImage: speicher.geraeteBiometrie ? Zeichen.touchID : Zeichen.schluessel)
                    }
                    .disabled(speicher.entsperrungLaeuft)
                }
            }

            if let fehler = speicher.entsperrungFehler {
                Section {
                    // Warnzeile in der einen Erscheinung (E1144).
                    Erlaeuterung(fehler, warnung: true)
                }
            }
        } fuss: {
            Button("Abbrechen") { abbrechen() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button(uebernimmt ? "Übernehmen" : "Entsperren") { entsperren() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(eingabeLeer)
        }
        .onAppear { fokus = speicher.entsperrungsweg }
        .onChange(of: speicher.entsperrungsweg) { _, weg in fokus = weg }
        .onChange(of: passphrase) { _, _ in speicher.entsperrungFehlerVerwerfen() }
        .onChange(of: wiederherstellung) { _, _ in speicher.entsperrungFehlerVerwerfen() }
    }

    private var fusszeile: String {
        if mitWiederherstellung {
            return "Das gedruckte Blatt aus der Einrichtung. Groß- und Kleinschreibung, "
                + "Bindestriche und Leerzeichen spielen keine Rolle."
        }
        if uebernimmt {
            return "Die Passphrase, mit der die Planung geschrieben wurde. Nach der Übernahme gelten sie und der "
                + "Wiederherstellungsschlüssel auch auf diesem Mac."
        }
        return fuerAblage ? "Dieselbe Passphrase öffnet die Kopie in der Web App."
                          : "Die Passphrase, mit der die Datei geschrieben wurde."
    }

    private var haekchentext: String {
        if speicher.enklaveWicklungPasstNicht {
            return "Der Schlüssel dieses Macs passt nicht mehr, etwa nach einem Umzug oder Neuaufsetzen. Mit dem "
                + "Häkchen richtet die App den Mac nach der Freigabe neu ein."
        }
        return speicher.enklaveMerken
            ? "Danach genügt \(Tresor.freigabeName) dieses Macs; die Passphrase "
              + "bleibt für die Kopie in der Web App und für andere Macs."
            : "Ohne Häkchen ist die Passphrase bei jedem Start fällig."
    }

    private func entsperren() {
        guard !eingabeLeer else { return }
        // Die Ableitung läuft abseits des Hauptstrangs; das Blatt zeigt derweil
        // `entsperrungLaeuft` und nimmt keine zweite Eingabe an.
        let wiederherstellung = wiederherstellung
        let passphrase = passphrase
        let mitWiederherstellung = mitWiederherstellung
        Task { @MainActor in
            if mitWiederherstellung {
                await speicher.entsperren(wiederherstellung: wiederherstellung)
            } else {
                await speicher.entsperren(passphrase: passphrase)
            }
        }
    }

    private func abbrechen() {
        speicher.entsperrungAbbrechen()
        schliessen()
    }
}

// ── Einrichten und verwalten ──────────────────────────────────────────────

/// Einschalten in zwei Schritten (Passphrase, dann das Blatt — scharf erst
/// nach der Bestätigung, eine verlorene Jahresplanung wäre der größere
/// Schaden) und verwalten (Passphrase ändern, Schlüssel erneuern, aufheben).
struct VerschluesselungDialog: View {
    /// Vor dem Aufheben (R97-04, E1309; Wortlaut E1317, seit 2.9.7 nach W8-55): Die App übernimmt danach keinen
    /// verschlüsselten Stand der Web App mehr.
    static let erinnerungAufheben = "Haken und Kommentare aus der Web App bitte vorher übertragen: Nach dem Aufheben übernimmt die App keinen verschlüsselten Stand der Web App mehr."

    @Environment(Planungsspeicher.self) private var speicher
    @Environment(\.dismiss) private var schliessen

    private enum Schritt: Equatable {
        case uebersicht
        /// Passphrase wählen (Einrichtung) oder belegen (Schlüssel erneuern).
        case passphrase(erneuern: Bool)
        case blatt(schluessel: String, erneuern: Bool)
        case passphraseAendern
    }

    @State private var schritt: Schritt = .uebersicht
    @State private var passphrase = ""
    @State private var wiederholung = ""
    @State private var bisherige = ""
    @State private var verwahrt = false
    /// Der Hinweis, womit dieser Mac beim Start öffnet, ist bestätigt (B33).
    @State private var verstanden = false
    @State private var fehler: String?
    /// Die Frage vor dem Aufheben liest das Archiv abseits des Hauptstrangs (F-02) — derweil kein zweiter Klick.
    @State private var aufhebenPrueft = false
    /// Die Aufgabe des Lesens — abgebrochen, wenn das Blatt geht; ihr Ergebnis gilt dann nicht (Z-BA3-02).
    @State private var aufhebenAufgabe: Task<Void, Never>?
    /// Unverschlüsselt im Ordner der Ablage (E1404) — gelesen, sobald die Übersicht steht.
    @State private var unverschluesselt: [String] = []
    /// Die Namen daraus, die sich nicht lesen lassen — nur für den Wortlaut (A1 d, W1).
    @State private var unlesbar: Set<String> = []
    /// Die Namen daraus, die als Rettungskopie im Register liegen — für sie steht der Knopf „Rettungskopien
    /// versiegeln …“ (W8, RS-F12).
    @State private var rettungskopien: [String] = []
    /// Kommt die App wieder nach vorn, wird neu gelesen: Wer dem Rat folgt und die Datei im Finder fortlegt, sieht es
    /// beim Zurückkehren (Z-BL8c-03).
    @State private var auffrischung = 0

    /// Wann die Liste neu gelesen wird: bei jedem Schritt und nach jeder Rückkehr der App nach vorn.
    private struct Lesung: Equatable {
        let schritt: Schritt
        let auffrischung: Int
    }

    /// Solange die Ablage nicht geschrieben werden kann, beginnt kein Übergang —
    /// der Grund steht im Blatt, bevor jemand eine Passphrase tippt.
    private var sperrgrund: String? { speicher.schutzuebergangGesperrt }

    /// Die Höhe dieses Blatts — wie die Einstellungen 640, auf kleinem Bildschirm niedriger (E1154, E1150); beim ersten
    /// Zeichnen festgelegt.
    @State private var blattmass = Blatthoehe(EinstellungenDialog.blatthoehe)

    var body: some View {
        // Höhe wie die Einstellungen (E1154): 640 fest, auf kleinem Bildschirm bis 40 pt über dem Dock; der Inhalt rollt.
        // 744 breit wie jedes Blatt mit gruppiertem `Form` ohne Leiste (E1156; die Einstellungen tragen eine Leiste, 780).
        Dialograhmen(titel: "Verschlüsselung", unterzeile: unterzeile,
                     breite: Formblatt.breite, hoehe: blattmass.wert, mindesthoehe: blattmass.wert,
                     beimSchliessen: abbrechen) {
            switch schritt {
            case .uebersicht: uebersicht
            case .passphrase(let erneuern):
                Passphrasenwahl(passphrase: $passphrase, wiederholung: $wiederholung,
                                bisherige: erneuern ? $bisherige : nil)
            case .blatt(let schluessel, let erneuern):
                // Der Abschnitt „Dieser Mac“ — womit beim Start geöffnet wird,
                // oder warum die Wicklung fehlt — steht im Schritt selbst (B32, B33).
                Wiederherstellungsschritt(schluessel: schluessel, erneuern: erneuern,
                                          verwahrt: $verwahrt, verstanden: $verstanden)
            case .passphraseAendern: passphraseAenderung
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
            if let sperrgrund {
                Section {
                    // Warnzeile in der einen Erscheinung (E1144). Die Abhilfe nur bei zu großer Planung; bei den
                    // übrigen Sperren hilft Kürzen nicht (W2-09, E1782).
                    Erlaeuterung(sperrgrund.satzanfang.nachVorgangAlsSatz("Die Verschlüsselung lässt sich gerade nicht ändern")
                                 + " "
                                 + (speicher.sicherung.sperreWegenGroesse
                                    ? "Abhilfe: Beschreibungen und Kommentare kürzen oder Vorhaben entfernen. " : "")
                                 + "Sobald die Sicherung wieder gelingt, geht es weiter.", warnung: true)
                }
            }
        } fuss: {
            fuss
        }
        .onDisappear { aufhebenAufgabe?.cancel() }
        .rueckfrage(speicher, ort: .verschluesselung)
        .onAppear {
            if !speicher.verschluesselt { schritt = .passphrase(erneuern: false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            auffrischung += 1
        }
        .task(id: Lesung(schritt: schritt, auffrischung: auffrischung)) {
            guard schritt == .uebersicht else { return }
            let (namen, nichtLesbar, imRegister) = await speicher.offenliegendeDateienErmitteln()
            // Abgebrochen (das Blatt ging, der Schritt wechselte, neu gelesen): Das Ergebnis gilt nicht (wie Z-BA3-02).
            guard !Task.isCancelled else { return }
            unverschluesselt = namen
            unlesbar = nichtLesbar
            rettungskopien = imRegister
        }
    }

    private var unterzeile: String {
        switch schritt {
        case .uebersicht:
            speicher.zugriff.ungesichert != nil || speicher.zugriff.sperrgrund != nil
                // Ohne „noch“: Bei einer Sperre aus einer neueren Fassung klänge es nach einer Zusage (H5).
                ? "Eingeschaltet — die Lesezeichen sind nicht versiegelt gesichert"
                // Stehen unten unverschlüsselte Dateien, sagt es die Unterzeile auch (R100-W3-15, E1434).
                : unverschluesselt.isEmpty
                    ? "Eingeschaltet — Ablage, Lesezeichen, Sicherungskopie und Export sind versiegelt"
                    : Planungsspeicher.unverschluesseltUnterzeile(unlesbar: !unlesbar.isEmpty)
        case .passphrase(false): "Schritt 1 von 2: eine Passphrase wählen"
        case .passphrase(true): "Schlüssel erneuern — Schritt 1 von 2: bisherige Passphrase belegen, neue wählen"
        case .blatt: "Schritt 2 von 2: den Wiederherstellungsschlüssel verwahren"
        case .passphraseAendern: "Passphrase ändern"
        }
    }

    // ── Übersicht ─────────────────────────────────────────────────────────

    /// Was der Schalter „Dieser Mac“ beschreibt (E141): die liegende Wicklung —
    /// oder, ohne Wicklung, was „An“ jetzt anlegen würde (das Gerät der Stunde).
    private var dieserMacBiometrie: Bool {
        speicher.enklaveEingerichtet ? speicher.geraeteBiometrie : Tresor.biometrieEingerichtet
    }

    /// Die Unterzeile des Schalters (E1122) sagt, was ist — und den Weg, wenn die Wicklung hinter dem Gerät
    /// zurückbleibt (N64-01: seit 1.7.6 legt „An“ nach dem Gerät der Stunde an,
    /// nicht nach dem vom Start; der Satz war bis dahin nicht wahr).
    private var dieserMacFuss: String {
        var text = "An: Beim Start genügt \(Tresor.freigabeName(biometrie: dieserMacBiometrie)). "
            + "Aus: Beim Start ist die Passphrase einzugeben. "
        if speicher.geraetewicklungVeraltet {
            text += "Touch ID ist inzwischen eingerichtet: Es genügt, den Schalter einmal aus- und wieder einzuschalten. "
        } else if !Tresor.biometrieEingerichtet {
            text += "Wird Touch ID später eingerichtet, genügt es, den Schalter einmal aus- und wieder einzuschalten. "
        }
        return text + "Die Kopie beim Beenden und der Export bleiben davon unberührt."
    }

    @ViewBuilder
    private var uebersicht: some View {
        Section {
            ForEach(speicher.wicklungen, id: \.art) { wicklung in
                Label(wicklung.beschriftung, systemImage: Zeichen.schluessel)
            }
            // Gilt allen Wicklungen: als letzte Zeile im Kasten (E1122).
            Erlaeuterung("Mit jeder Wicklung lässt sich derselbe Datenschlüssel öffnen. Die Wicklung dieses Macs "
                         + "bleibt immer auf dem Mac; die Kopie beim Beenden und der Export lassen sich nur mit "
                         + "Passphrase oder Wiederherstellungsschlüssel öffnen.")
        } header: {
            Text("Wicklungen des Datenschlüssels")
        }

        if let grund = speicher.zugriff.ungesichert ?? speicher.zugriff.sperrgrund {
            Section {
                // Warnzeile in der einen Erscheinung (E1144). Kommt die Sperre aus einer neueren Fassung, verspricht
                // kein Satz einen Neustart (H12, E1739; W2-01, E1783). Die Folgesätze wie in der Meldung nach dem
                // Öffnen der Lesezeichen (S2, E1805; S3, E1806), in beiden Fällen mit dem Aufheben (U2, E1816).
                Erlaeuterung(speicher.zugriff.ungesichert != nil
                             ? "Die Lesezeichen ließen sich nicht versiegelt sichern\(grund.alsGrund). Die App behält sie "
                               + "und versucht es beim nächsten Schreiben und beim nächsten Start erneut."
                             : "Der Behälter der Lesezeichen bleibt unangetastet\(grund.alsGrund). "
                               + (speicher.zugriff.sperreAusNeuererFassung
                                  ? "Die App öffnet keine Materialien außerhalb ihres Containers und schreibt keine "
                                    + "Sicherungskopie."
                                  : "Bis die App den Behälter bei einem späteren Start lesen oder beiseitelegen kann, "
                                    + "öffnet sie keine Materialien außerhalb ihres Containers und schreibt keine "
                                    + "Sicherungskopie.")
                               + " Nach dem Aufheben der Verschlüsselung lassen sich Ordner wieder wählen, aber die "
                               + "App kennt die im Behälter gemerkten Ordner dann nicht mehr.",
                             warnung: true)
            } header: {
                Text("Lesezeichen")
            }
        }

        if !unverschluesselt.isEmpty {
            Section {
                // Warnzeile in der einen Erscheinung (E1144); genannt, nicht beseitigt (E1399, E1404).
                Erlaeuterung(Planungsspeicher.unverschluesseltText(unverschluesselt, unlesbar: unlesbar), warnung: true)
                // W8 (RS-F12, E1887): nur, wenn unter den genannten Dateien eine Rettungskopie im Register liegt. Der
                // Knopf stellt für genau diese die Rückfrage aus E1553; die festen Dateien fasst er nicht an. Nach
                // „Versiegeln“ liest die Übersicht neu. In der Lücke nach einer Antwort prallt er ab (E437).
                if !rettungskopien.isEmpty {
                    Button("Rettungskopien versiegeln …", action: speicher.blattknopf {
                        speicher.rettungskopienFragen(rettungskopien, unlesbar: unlesbar.intersection(rettungskopien),
                                                      ort: .verschluesselung) { auffrischung += 1 }
                    })
                }
            } header: {
                Text(Planungsspeicher.unverschluesseltUeberschrift(unlesbar: !unlesbar.isEmpty))
            }
        }

        if Tresor.enklaveVerfuegbar {
            Section {
                // Gilt genau dem Schalter: als zweiter Text im Etikett (E1122).
                Toggle(isOn: Binding(
                    get: { speicher.enklaveEingerichtet },
                    set: { speicher.enklaveAufDiesemMac($0) })) {
                    Text(Tresor.schalterName(biometrie: dieserMacBiometrie))
                    Text(dieserMacFuss)
                }
                .disabled(sperrgrund != nil)
            } header: {
                Text("Dieser Mac")
            }
        }

        Section {
            Button("Passphrase ändern …") {
                fehler = nil
                schritt = .passphraseAendern
            }
            .disabled(sperrgrund != nil)
            Button("Schlüssel erneuern …") {
                fehler = nil
                schritt = .passphrase(erneuern: true)
            }
            .disabled(sperrgrund != nil)
            // Gilt beiden Knöpfen: als letzte Zeile im Kasten (E1122).
            Erlaeuterung("Mit „Passphrase ändern“ wickelt die App sofort jede ihrer Dateien neu — Ablage, "
                         + "Lesezeichen, Nebendateien, Kopie und Statusdatei. Kopien, die vorher jemand mitgenommen "
                         + "hat, lassen sich weiterhin mit der alten Passphrase öffnen. Ist die alte Passphrase nicht "
                         + "mehr geheim, den Schlüssel erneuern: Das ergibt einen neuen Datenschlüssel, eine neue "
                         + "Passphrase und ein neues Wiederherstellungsblatt. Auch das ändert nichts an Kopien, die "
                         + "schon jemand hat.")
        } header: {
            Text("Ändern")
        }

        Section {
            // Gilt dem Knopf: als Unterzeile in seiner Zeile (E1122).
            VStack(alignment: .leading, spacing: 4) {
                Button("Verschlüsselung aufheben …", role: .destructive) { aufhebenFragen() }
                    .disabled(sperrgrund != nil || aufhebenPrueft)
                Erlaeuterung(Self.erinnerungAufheben + " Der Klartext-Export („Als Klartext-JSON sichern …“ im Menü "
                             + "„Ablage“) bleibt unabhängig von der Verschlüsselung verfügbar.")
            }
        } header: {
            Text("Aufheben")
        }
    }

    // ── Passphrase ändern ─────────────────────────────────────────────────

    @ViewBuilder
    private var passphraseAenderung: some View {
        Section {
            SecureField("Bisherige Passphrase", text: $bisherige)
                .textContentType(.password)
            SecureField("Neue Passphrase", text: $passphrase)
                .textContentType(.newPassword)
            SecureField("Neue Passphrase wiederholen", text: $wiederholung)
                .textContentType(.newPassword)
            // Gilt allen drei Feldern: als letzte Zeile im Kasten (E1122).
            Erlaeuterung("Die App verschlüsselt nur den Datenschlüssel (32 Byte) neu; die Daten bleiben unberührt, "
                         + "und jede Datei dieser App bekommt sofort die neue Hülle. Mindestens "
                         + "\(Tresor.passphraseMindestlaenge) Zeichen, nicht nur Leerzeichen.")
        } header: {
            Text("Passphrase")
        }
    }

    // ── Fuß ───────────────────────────────────────────────────────────────

    @ViewBuilder
    private var fuss: some View {
        switch schritt {
        case .uebersicht:
            Spacer(minLength: 0)
            // In der Lücke nach „Aufheben“ prallt der Knopf ab (E437).
            Button("Fertig", action: speicher.blattknopf { schliessen() })
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        case .passphrase(let erneuern):
            Button("Abbrechen") { abbrechen() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Weiter") { weiter(erneuern: erneuern) }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(speicher.schluesselarbeitLaeuft || sperrgrund != nil
                          || !Passphrasenwahl.vollstaendig(passphrase, wiederholung,
                                                           bisherige: erneuern ? bisherige : nil))
        case .blatt(_, let erneuern):
            Button("Abbrechen") { abbrechen() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button(erneuern ? "Schlüssel erneuern" : "Verschlüsselung einschalten") {
                speicher.verschluesselungEinschalten()
                schliessen()
            }
            .buttonStyle(.glassProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(!verwahrt || !verstanden || sperrgrund != nil)
        case .passphraseAendern:
            Button("Abbrechen") {
                // Was gerade rechnet, soll nichts mehr ändern.
                speicher.schluesselarbeitVerwerfen()
                fehler = nil
                felderLeeren()
                schritt = .uebersicht
            }
            .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
            Button("Ändern") { aendern() }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(speicher.schluesselarbeitLaeuft || sperrgrund != nil
                          || !Passphrasenwahl.vollstaendig(passphrase, wiederholung, bisherige: bisherige))
        }
    }

    /// Die Schlüsselableitung läuft abseits des Hauptstrangs; das Blatt zeigt
    /// derweil `schluesselarbeitLaeuft` und nimmt keine zweite Eingabe an. Ein
    /// verworfenes Ergebnis (Abbrechen) lässt den Schritt stehen.
    private func weiter(erneuern: Bool) {
        fehler = nil
        let bisherige = bisherige
        let passphrase = passphrase
        speicher.schluesselarbeitAnstossen {
            do {
                let schluessel = erneuern
                    ? try await speicher.schluesselErneuernVorbereitenAsynchron(alt: bisherige, neu: passphrase)
                    : try await speicher.verschluesselungVorbereitenAsynchron(passphrase: passphrase)
                guard let schluessel, schritt == .passphrase(erneuern: erneuern) else { return }
                felderLeeren()
                verwahrt = false
                verstanden = false
                schritt = .blatt(schluessel: schluessel, erneuern: erneuern)
            } catch {
                fehler = error.localizedDescription
            }
        }
    }

    /// Lernendendaten werden nie entsiegelt (E250): erst gar nicht fragen, solange etwas im Weg steht. Gelesen wird
    /// abseits des Hauptstrangs (F-02), der Knopf ist solange grau (E956); ist das Blatt danach zu — dann ist die
    /// Aufgabe abgebrochen, ihr Ergebnis verworfen — oder auf einem anderen Schritt, entfällt die Frage. Die Logik
    /// steht im Speicher (`aufhebenFragenAnstossen`, E965); hier bleiben der graue Knopf und der Abbruch beim
    /// Schließen.
    private func aufhebenFragen() {
        aufhebenPrueft = true
        aufhebenAufgabe = speicher.aufhebenFragenAnstossen(gilt: { schritt == .uebersicht },
                                                           geprueft: { aufhebenPrueft = false }) {
            schliessen()
        }
    }

    private func aendern() {
        fehler = nil
        let bisherige = bisherige
        let passphrase = passphrase
        speicher.schluesselarbeitAnstossen {
            do {
                guard try await speicher.passphraseAendernAsynchron(alt: bisherige, neu: passphrase) != nil,
                      schritt == .passphraseAendern else { return }
                felderLeeren()
                schritt = .uebersicht
            } catch {
                fehler = error.localizedDescription
            }
        }
    }

    /// Kein Geheimnis bleibt im stehenden Blatt liegen — nach „Abbrechen“ beim Ändern der Passphrase (zurück zur
    /// Übersicht), nach „Weiter“ (das Blatt braucht die Passphrase nicht mehr) und nach „Ändern“. Schließt das Blatt,
    /// verwirft SwiftUI die Felder ohnehin (`@State`); vorher zu leeren, nullte keinen Speicher (F-22, E1384).
    private func felderLeeren() {
        passphrase = ""
        wiederholung = ""
        bisherige = ""
    }

    private func abbrechen() {
        guard !speicher.frageSperrtBefehl() else { return }
        speicher.verschluesselungVerwerfen()
        schliessen()
    }
}
