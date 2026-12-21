// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import LocalAuthentication

// ── Verschlüsselung und die Wicklung dieses Macs ─────────────────────────────
// Ein Datenschlüssel, offene Wicklungsliste, kein Klartext an keiner Stelle.
extension Planungsspeicher {

    // ── Verschlüsselung ───────────────────────────────────────────────────

    /// Der Hinweis zur Datenverwaltung — wortgleich im Ersteinrichtungsdialog
    /// und im Beipackzettel des DMG (bauen.sh).
    static let datenschutzhinweis =
        "Hinweis zur Datenverwaltung: Die App schreibt die Sicherungskopie beim Beenden nur "
        + "verschlüsselt (AES-256). Mit der Wahl eines Zielordners richtet die App die "
        + "Verschlüsselung ein, mit Passphrase und Wiederherstellungsschlüssel. Die "
        + "laufende Sicherung auf diesem Rechner ist unverschlüsselt, solange die "
        + "Verschlüsselung unter „Einstellungen“ ausgeschaltet ist; FileVault schützt "
        + "die laufende Sicherung unabhängig davon. Ältere Kopien, Schnappschüsse und "
        + "Sicherungen des Systems bleiben von einem späteren Einschalten unberührt."

    enum Verschluesselungsstand: Sendable { case aus, gesperrt, an }

    /// Aus, gesperrt oder an — abgeleitet aus der Sitzung, nicht daneben geführt.
    var verschluesselungsstand: Verschluesselungsstand { sitzung.stand }

    var verschluesselt: Bool { verschluesselungsstand != .aus }

    /// Der Datenschlüssel der Sitzung. Jede Sitzung führt ihren eigenen — auch
    /// eine Vorschau in den Prüfungen; einen prozessweiten gibt es nicht mehr.
    var tresor: Tresor? { sitzung.tresor }

    /// Die ausstehende Freigabe: die der gesperrten Ablage oder die einer Datei
    /// von außen. Der Kopf des Behälters steht darin.
    var entsperrung: Entsperrung? { sitzung.entsperrung ?? dateiEntsperrung }

    var gesperrterKopf: Behaelterkopf? { entsperrung?.kopf }

    var entsperrungOffen: Bool { entsperrung != nil }

    /// Die Ablage liegt versiegelt und ist nicht offen — mit Kopf (zu
    /// entsperren) oder ohne (eine neuere Fassung hat versiegelt).
    var ablageGesperrt: Bool { sitzung.stand == .gesperrt }

    /// Warum ein Übergang des Schutzes gerade nicht beginnt: Die Ablage lässt
    /// sich nicht schreiben (Planung über der Schreibgrenze). Das Blatt zeigt
    /// den Grund und sperrt die Knöpfe; die Übergänge prüfen ihn selbst.
    var schutzuebergangGesperrt: String? { sicherung.schreibsperrgrund }

    /// Warum gerade nichts angelegt oder geöffnet werden darf.
    var sperrhinweis: String {
        if let grund = sicherung.wiederanlaufBlockade {
            // Ein Ordner, der sich nicht lesen ließ, hat keinen Übergang zum
            // Beiseitelegen: Der Weg führt über den Ordner und einen Neustart
            // (W7-14, E1694).
            if sicherung.ordnerUnlesbar {
                return grund.satzanfang.nachVorgangAlsSatz("Die Ablage ist gesperrt") + " Bitte prüfen, ob sich der "
                    + "Ordner der Ablage im Finder öffnen lässt, und die App neu starten; bis dahin legt die App "
                    + "nichts an und öffnet nichts."
            }
            // In einem blockierten Ordner wird nichts angelegt, was sich nicht
            // sichern ließe (R1): Der Weg führt über „Unterbrochenen Übergang
            // beiseitelegen“ (E67).
            // Trägt der Grund einen Doppelpunkt, folgt er als eigener Satz (R15, E1748).
            return grund.satzanfang.nachVorgangAlsSatz("Die Ablage ist gesperrt") + " Bitte zuerst „Ablage → "
                + "Unterbrochenen Übergang beiseitelegen …“ wählen; bis dahin legt die App nichts an und öffnet nichts."
        }
        return sitzung.entsperrung != nil
            ? "Die Planung ist verschlüsselt und noch nicht entsperrt — bitte zuerst entsperren."
            : "Die Planung auf diesem Mac stammt aus einer neueren Fassung. Bitte die App aktualisieren; bis "
              + "dahin legt sie nichts an und öffnet nichts."
    }

    /// Die Sitzung umstellen: Schlüssel setzen oder ablegen — die Planung
    /// bleibt, der Stand folgt (`.verschluesselt`, sonst `.klartext` oder
    /// `.leer`). Im Übergang erst nach der Marke. Aus `.gesperrt` führt das
    /// nur mit Schlüssel heraus; die Planung kommt danach von der Platte.
    private func tresorAnlegen(_ neu: Tresor?) {
        sitzung = sitzung.mit(tresor: neu)
        enklaveEingerichtet = neu?.hat(Wicklung.enklave) ?? false
        // Was noch für den vorigen Schlüssel rechnet, darf nichts mehr bewirken.
        schluesselarbeitVerwerfen()
    }

    /// Ablage beim Start, Vorgängerfassung nach unlesbarem Stand, eine von außen
    /// geöffnete Datei unter fremdem Schlüssel — oder eine versiegelte Planung, deren
    /// Schlüssel ein Mac ohne Planung und ohne Verschlüsselung übernimmt (E707).
    enum Entsperrungsziel: Sendable {
        case ablage(Data)
        case vorige(Data, String)
        case datei(Data, URL)
        case uebernahme(Data, URL)
        var daten: Data {
            switch self {
            case .ablage(let d), .vorige(let d, _), .datei(let d, _), .uebernahme(let d, _): d
            }
        }
        var istAblage: Bool {
            switch self {
            case .ablage, .vorige: true
            case .datei, .uebernahme: false
            }
        }
        var uebernimmt: Bool { if case .uebernahme = self { true } else { false } }
        /// Die Datei von außen, die auf ihre Freigabe wartet — `nil` für die Ablage.
        var datei: URL? {
            switch self {
            case .datei(_, let url), .uebernahme(_, let url): url
            case .ablage, .vorige: nil
            }
        }
    }

    /// Welches Feld das Blatt zeigt — wie in der Ansicht immer nur eines, damit
    /// die Eingabe eindeutig ist. Im Speicher statt im Blatt, damit der Prüfstand
    /// `--entsperrtest` umschalten kann.
    enum Entsperrungsweg: Hashable, Sendable { case passphrase, wiederherstellung }

    /// Ob es um die Ablage geht (Touch ID, Leerzustand) oder um eine Datei.
    var entsperrungFuerAblage: Bool { entsperrung?.ziel.istAblage ?? true }

    /// Ob die entsperrte Datei die Planung dieses Macs wird, mit ihren Schlüsseln (E707).
    var entsperrungUebernimmt: Bool { entsperrung?.ziel.uebernimmt ?? false }

    /// Die Wicklungen der Ablage — auch im gesperrten Zustand, aus dem Kopf.
    var wicklungen: [Wicklung] {
        tresor?.wicklungen ?? gesperrterKopf?.wicklungen ?? []
    }

    /// Touch ID ist möglich, wenn der Kopf eine Wicklung für diesen Mac trägt.
    /// `enklaveImPruefstandAnlegen` öffnet den Weg für die eine Prüfung, die
    /// ihn braucht — je Speicher, nicht prozessweit.
    var enklaveMoeglich: Bool {
        (Tresor.enklaveVerfuegbar || (enklaveImPruefstandAnlegen && Tresor.enklaveVorhanden))
            && gesperrterKopf?.wicklung(Wicklung.enklave) != nil && entsperrungFuerAblage
    }

    /// Die Bedingung der liegenden Wicklung dieses Macs aus ihrem Feld (E141):
    /// wahr = Touch ID oder Anmeldepasswort, falsch = Anmeldepasswort allein,
    /// `nil` = keine Wicklung oder kein Feld (Dateien bis 1.7.5).
    var geraeteWicklungBedingung: Bool? {
        (tresor?.wicklung(Wicklung.enklave) ?? gesperrterKopf?.wicklung(Wicklung.enklave))?.biometrieBedingung
    }

    /// Womit dieser Mac die Planung öffnet — nach der liegenden Wicklung, und
    /// erst ohne sie oder ohne Feld nach dem Gerät (N64-01: Bis 1.7.5 sagte die
    /// Oberfläche immer, was das Gerät kann, nie, was die Wicklung verlangt).
    var geraeteBiometrie: Bool { geraeteWicklungBedingung ?? Tresor.biometrieEingerichtet }

    /// Die Wicklung bleibt hinter dem Gerät zurück: Anmeldepasswort allein,
    /// obwohl Touch ID inzwischen eingerichtet ist — Aus und wieder An unter
    /// „Dieser Mac“ legt sie nach dem Gerät der Stunde neu an (E140).
    var geraetewicklungVeraltet: Bool { geraeteWicklungBedingung == false && Tresor.biometrieEingerichtet }

    /// Öffnet die Einrichtung; `danach` läuft, sobald eingeschaltet ist —
    /// etwa das Einschalten der Kopie beim Beenden.
    func verschluesselungEinrichten(danach: (@MainActor () -> Void)? = nil) {
        nachEinrichtung = danach
        dialogOeffnen(.verschluesselung)
    }

    // ── Schlüsselarbeit abseits des Hauptstrangs ──────────────────────────
    // PBKDF2 mit einer Million Runden dauert eine Sekunde und mehr; beim
    // Ändern und Erneuern läuft es zweimal. Wie das Entsperren: unveränderliche
    // Eingaben einsammeln, rechnen, das Ergebnis nur übernehmen, wenn der
    // Anlass noch gilt. Die Rechnung selbst steht in `nonisolated static`
    // Funktionen ohne Sitzung — dieselben für den synchronen Weg der
    // Prüfungen und Prüfstände.

    /// Datenschlüssel und Wicklungen — reine Schlüsselarbeit ohne Sitzung.
    ///
    /// **Die Wicklung dieses Macs ist eine Bequemlichkeit, keine Bedingung
    /// (B32, E131).** Bis 1.7.4 riss ihr Fehlschlag die ganze Vorbereitung mit:
    /// In einer VM ohne eingerichtete Touch ID war die Verschlüsselung damit
    /// nicht einzuschalten — und ebenso auf jedem Mac ohne Touch ID. Jetzt
    /// steht der Tresor mit Passphrase und Wiederherstellung auch dann, und
    /// das Ergebnis `geraet` sagt, was aus der Wicklung wurde (E139, N64-02):
    /// angelegt — mit der Bedingung `biometrie` —, nicht verfügbar (`enklave`
    /// falsch: nicht versucht) oder gescheitert mit Grund. `anleger` ist im
    /// Betrieb `enklaveAnlegen` mit der Bedingung des Augenblicks (E140); die
    /// Prüfungen spritzen Erfolg und Fehlschlag ein.
    nonisolated static func tresorVorbereiten(
        passphrase: String, enklave: Bool, biometrie: Bool = Tresor.biometrieEingerichtet,
        anleger: (Tresor, Bool) throws -> Void = { try $0.enklaveAnlegen(biometrie: $1) }
    ) throws -> (tresor: Tresor, blatt: String, geraet: Tresor.Geraetewicklung) {
        let tresor = Tresor.neu()
        try tresor.passphraseSetzen(passphrase)
        let blatt = try tresor.wiederherstellungAnlegen()
        guard enklave else { return (tresor, blatt, .nichtVerfuegbar) }
        do { try anleger(tresor, biometrie) } catch {
            return (tresor, blatt, .gescheitert(grund: enklaveHinweis(error, biometrie: biometrie)))
        }
        return (tresor, blatt, .angelegt(biometrie: biometrie))
    }

    /// Der Satz zu einer Wicklung dieses Macs, die nicht zustande kam — mit dem
    /// Grund und dem Weg (E131, Wortlaut des Nutzers vom 16.09.2026). Ohne
    /// Touch ID heißt der erste Satz, was der Mac nicht hat.
    nonisolated static func enklaveHinweis(_ fehler: any Error,
                                           biometrie: Bool = Tresor.biometrieEingerichtet) -> String {
        let grund = fehler.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let satz = grund.isEmpty ? "" : " " + grund + (grund.hasSuffix(".") ? "" : ".")
        let anfang = biometrie
            ? "Die Wicklung für diesen Mac (Touch ID oder Anmeldepasswort) ließ sich nicht anlegen:"
            : "Dieser Mac verfügt nicht über Touch ID. Die Wicklung mit dem Anmeldepasswort ließ sich nicht anlegen:"
        return anfang + satz + " Beim Start fragt die App deshalb nach der Passphrase; unter „Verschlüsselung → "
            + "Dieser Mac“ lässt sich die Wicklung später einschalten."
    }

    /// Die bisherige Passphrase belegen und die neue Wicklung an einer Kopie
    /// des Tresors anlegen — der Tresor der Sitzung bleibt unberührt, bis der
    /// Hauptstrang sie übernimmt.
    nonisolated static func passphraseNeuWickeln(_ tresor: Tresor, alt: String, neu: String) throws -> Wicklung {
        try tresor.passphraseBelegen(alt)
        let kopie = Tresor(schluessel: tresor.schluessel, kennung: tresor.kennung)
        try kopie.passphraseSetzen(neu)
        guard let wicklung = kopie.wicklungen.first(where: { $0.art == Wicklung.passphrase }) else {
            throw Tresorfehler(art: .beschaedigt, text: "Die neue Wicklung ließ sich nicht anlegen.")
        }
        return wicklung
    }

    /// Erneuern: Die bisherige belegen, die neue muss eine andere sein — dann
    /// ein frischer Tresor wie beim Einrichten.
    nonisolated static func erneuernVorbereiten(
        _ alter: Tresor, alt: String, neu: String, enklave: Bool, biometrie: Bool = Tresor.biometrieEingerichtet,
        anleger: (Tresor, Bool) throws -> Void = { try $0.enklaveAnlegen(biometrie: $1) }
    ) throws -> (tresor: Tresor, blatt: String, geraet: Tresor.Geraetewicklung) {
        try alter.passphraseBelegen(alt)
        guard neu != alt else {
            throw Tresorfehler(art: .falscherSchluessel,
                               text: "Die neue Passphrase muss sich von der bisherigen unterscheiden.")
        }
        return try tresorVorbereiten(passphrase: neu, enklave: enklave, biometrie: biometrie, anleger: anleger)
    }

    /// `arbeit` rechnet abseits des Hauptstrangs, `uebernehmen` läuft danach
    /// hier — nur, wenn die Generation noch gilt (kein Verwerfen dazwischen).
    /// Ein zweiter Aufruf, solange einer läuft, ist wirkungslos: `nil`.
    private func schluesselarbeit<Ergebnis: Sendable, Wert>(
        _ arbeit: @escaping @Sendable () throws -> Ergebnis,
        uebernehmen: (Ergebnis) throws -> Wert) async throws -> Wert? {
        guard !schluesselarbeitLaeuft else { return nil }
        schluesselarbeitLaeuft = true
        defer { schluesselarbeitLaeuft = false }
        let generation = schluesselgeneration
        let ergebnis: Result<Ergebnis, any Error> = await Task.detached(priority: .userInitiated) {
            Result { try arbeit() }
        }.value
        guard generation == schluesselgeneration else { return nil }
        return try uebernehmen(try ergebnis.get())
    }

    /// Was gerade rechnet, soll nichts mehr bewirken — Abbrechen, Blatt zu.
    func schluesselarbeitVerwerfen() {
        schluesselgeneration &+= 1
    }

    /// Schritt 1: Datenschlüssel und Wicklungen; liefert den Wiederherstellungs-
    /// schlüssel, der einmal gezeigt und nie gespeichert wird. Eingeschaltet ist
    /// damit noch nichts. Synchron — für Prüfungen und Prüfstände.
    func verschluesselungVorbereiten(passphrase: String, enklave: Bool = Tresor.enklaveVerfuegbar,
                                     anleger: (Tresor, Bool) throws -> Void = { try $0.enklaveAnlegen(biometrie: $1) }) throws -> String {
        let vorbereitet = try Planungsspeicher.tresorVorbereiten(
            passphrase: passphrase, enklave: enklave, biometrie: biometrieQuelle(), anleger: anleger)
        vorbereitung = vorbereitet.tresor
        vorbereitungGeraet = vorbereitet.geraet
        return vorbereitet.blatt
    }

    /// Dasselbe abseits des Hauptstrangs — für die Blätter. `nil`: verworfen
    /// oder schon eine Rechnung im Gang.
    func verschluesselungVorbereitenAsynchron(passphrase: String) async throws -> String? {
        let enklave = Tresor.enklaveVerfuegbar
        let biometrie = biometrieQuelle()
        return try await schluesselarbeit({
            try Planungsspeicher.tresorVorbereiten(passphrase: passphrase, enklave: enklave, biometrie: biometrie)
        }) { vorbereitet in
            vorbereitung = vorbereitet.tresor
            vorbereitungGeraet = vorbereitet.geraet
            return vorbereitet.blatt
        }
    }

    /// Was ein Übergang des Schutzes auf die Platte gebracht hat — die
    /// Meldung kommt daraus, nicht aus der Absicht.
    struct Schutzergebnis: Equatable {
        enum Ablagebefund: Equatable {
            /// Die Generation ist eingesetzt: Die Platte trägt den neuen Stand.
            case geschrieben
            /// Nicht übergeben — die Platte trägt den alten Stand, die Sitzung auch.
            case zurueckgenommen(String)
            /// Übergeben, aber nicht jede Datei eingesetzt: Der neue Stand gilt,
            /// die Marke liegt, nichts schreibt an ihr vorbei — jeder Anlass
            /// holt das Einsetzen nach, der nächste Start vollendet es (E54).
            case unvollendet(String)
            /// Eine Vorschau schreibt nicht.
            case vorschau
        }
        enum Aussenstelle: Equatable {
            case erledigt
            case nichtNoetig
            case offen(String)
        }
        var ablage: Ablagebefund
        var nebendateien = Ablage.Nebendateienbilanz()
        /// Die Lesezeichen samt Zielordner: in den Behälter, unter den neuen
        /// Schlüssel, oder zurück in die Einstellungen.
        var lesezeichen: Aussenstelle = .nichtNoetig
        /// Die Sitzpläne: versiegelt, unter den neuen Schlüssel, oder zurück
        /// in den Klartext — wie die Planung selbst.
        var sitzplaene: Aussenstelle = .nichtNoetig
        var kopie: Aussenstelle = .nichtNoetig
        var statusdatei: Aussenstelle = .nichtNoetig

        /// Was benannt werden muss, je Teil ein ganzer Satz — leer heißt: alles erreicht. Lesezeichen und Sitzpläne
        /// tragen ihren Satz schon im Fall (W7-21); Kopie und Statusdatei nur den Grund (W6-12, W7-20, W7-22).
        var offenes: [String] {
            var saetze: [String] = []
            if case .unvollendet(let grund) = ablage {
                saetze.append("Noch sind nicht alle Dateien eingesetzt\(grund.alsGrund). Bis dahin ruht die "
                              + "Autosicherung; die App versucht es bei jedem Schreiben erneut und vollendet den "
                              + "Übergang spätestens beim nächsten Start.")
            }
            if !nebendateien.vollstaendig {
                saetze.append("Neben der Ablage " + (nebendateien.uebrig.count == 1 ? "liegt" : "liegen") + " noch: "
                              + nebendateien.beschreibung + ".")
            }
            if case .offen(let satz) = lesezeichen { saetze.append(satz) }
            if case .offen(let satz) = sitzplaene { saetze.append(satz) }
            if case .offen(let grund) = kopie { saetze.append("Die Sicherungskopie ist noch nicht nachgezogen\(grund.alsGrund).") }
            if case .offen(let grund) = statusdatei {
                saetze.append("Die Statusdatei der Web App ist noch nicht nachgezogen\(grund.alsGrund).")
            }
            return saetze
        }
    }

    /// Der eine Weg jedes Übergangs (E47, E48): die Generation erzeugen —
    /// zuerst die Sitzpläne von ihrem Dienst (mit der Bewahrungskopie, die er
    /// nachholt), dann Ablage, Vorgängerfassung und Register vom
    /// Sicherungsdienst, der Behälter der Lesezeichen vom Ordnerzugriff —,
    /// die Zwillinge legen (*vorbereiten*), die Marke schreiben
    /// (*übergeben*), erst dann die Sitzung umstellen, dann *einsetzen* und
    /// die Außenstellen nachziehen (E51). Scheitert etwas vor der Marke, hat
    /// sich nichts geändert; danach gilt der neue Stand, und der nächste Start
    /// vollendet, was noch fehlt. `alter` und `neu` sind dasselbe Objekt, wenn
    /// nur die Hülle wechselt (Passphrase, Wicklung dieses Macs).
    private func uebergang(_ art: Uebergangsart, alter: Tresor?, neu: Tresor?, aussenstellen: Bool = true,
                           sitzungUmstellen: () -> Void) -> Schutzergebnis {
        // Vor der Marke hat sich nichts geändert — bis auf die Einstellungen des
        // Aufhebens, die hier zurückgenommen werden.
        func abgewiesen(_ grund: String) -> Schutzergebnis {
            if neu == nil { zugriff.entsiegelnVerwerfen() }
            // Die Kopien, die die Aufnahme der Sitzpläne und der Lesezeichen eben erst anlegte, blieben sonst neben
            // dem unveränderten Original liegen (RS-D1 Teil 3, E1888; V-BP7-1, E1995).
            sitzplaene.aufnahmeNachAbweisungVerwerfen()
            zugriff.aufnahmeNachAbweisungVerwerfen()
            return Schutzergebnis(ablage: .zurueckgenommen(grund))
        }
        if let grund = schutzuebergangGesperrt { return abgewiesen(grund) }
        if sicherung.istVorschau {
            sitzungUmstellen()
            return Schutzergebnis(ablage: .vorschau)
        }
        var ergebnis = Schutzergebnis(ablage: .geschrieben)
        var dateien: [String: Uebergangsdienst.Inhalt] = [:]
        // Zuerst die Sitzpläne: unter den neuen Schlüssel oder in den Klartext;
        // ohne Pläne entfällt die Datei. Der Sitzplandienst holt dabei eine ausstehende
        // Bewahrungskopie nach (E46) — sie muss liegen, bevor das Register
        // gezählt wird, sonst bliebe sie außerhalb der Generation (N51-03).
        // Gesperrt: aus dem Klartext kein Hindernis (B03); beim Aufheben
        // Abweisung — ohne Schlüssel wären sie für immer zu (E38).
        let sitzplandatei = sicherung.ablage.sitzplaene
        if sitzplaene.schreibbar {
            do {
                if let daten = try sitzplaene.inhalt(unter: neu) {
                    dateien[sitzplandatei.lastPathComponent] = .daten(daten)
                    ergebnis.sitzplaene = .erledigt
                } else if FileManager.default.fileExists(atPath: sitzplandatei.path) {
                    dateien[sitzplandatei.lastPathComponent] = .entfernen
                }
            } catch {
                return abgewiesen("die Sitzpläne ließen sich nicht \(neu == nil ? "entsiegeln" : "versiegeln")"
                                  + error.localizedDescription.alsGrund)
            }
        } else if let grund = sitzplaene.sperrgrund {
            guard art == .einschalten else {
                return abgewiesen("die Sitzpläne sind gerade nicht lesbar\(grund.alsGrund)"
                                  + (sitzplaene.sperreAusNeuererFassung ? ""
                                     : ". Bitte erneut versuchen, sobald ein späterer Start die Sitzpläne gelesen "
                                       + "oder beiseitegelegt hat"))
            }
            // Liegt dort ein Behälter, liegen die Sitzpläne nicht im Klartext (W9, F103-09 Teil 3a). Der Grund vom Start
            // („… die Planung aber nicht“) gilt nach dem Einschalten nicht mehr und bleibt darum fort. Ein Behälter aus
            // einer neueren Fassung behält den bisherigen Satz: Dort verspricht kein Satz einen späteren Start (E1821).
            // Lässt sich die Datei nicht lesen, steht ihre Form nicht fest: Der Satz nennt dann keine (V-BP7-2, E1996).
            let form = sitzplaene.sperreAusNeuererFassung ? .klartext : sitzplaene.formAufDerPlatte
            let satz = switch form {
            case .behaelter:
                "Die Sitzpläne sind versiegelt, ließen sich aber nicht beiseitelegen. Die App versucht es bei einem "
                    + "späteren Start erneut."
            case .unbekannt:
                "Die Sitzpläne bleiben unangetastet\(grund.alsGrund). Sobald sie sich lesen lassen, prüft die App sie "
                    + "bei einem späteren Start."
            case .klartext:
                "Die Sitzpläne liegen noch im Klartext\(grund.alsGrund). Sobald sie sich "
                    + "lesen lassen, fragt die App beim Start, ob sie versiegelt oder "
                    + "beiseitegelegt werden."
            }
            ergebnis.sitzplaene = .offen(satz)
        } else {
            return abgewiesen("die Sitzpläne sind noch nicht entsperrt")
        }
        // Die Lernendenverwaltung (v80): Jahresdatei und Archiv unter den neuen
        // Schlüssel — entsiegelt wird nie (E249, E250); was etwas trägt, weist
        // das Aufheben ab, bevor eine Generation entsteht. Aus heißt: vor dem
        // Einschalten, nichts zu tragen. Zu oder gesperrt: Abweisung — eine
        // Datei außerhalb der Generation läge danach unter fremdem Schlüssel.
        switch lernende.quelle {
        case .aus:
            break
        case .behaelter:
            let jahresdatei = sicherung.ablage.lernende
            let archivdatei = sicherung.ablage.archiv
            do {
                if let daten = try lernende.inhalt(unter: neu) {
                    dateien[jahresdatei.lastPathComponent] = .daten(daten)
                } else if FileManager.default.fileExists(atPath: jahresdatei.path) {
                    dateien[jahresdatei.lastPathComponent] = .entfernen
                }
                if let daten = try lernende.archivInhalt(unter: neu) {
                    dateien[archivdatei.lastPathComponent] = .daten(daten)
                } else if FileManager.default.fileExists(atPath: archivdatei.path) {
                    dateien[archivdatei.lastPathComponent] = .entfernen
                }
            } catch {
                return abgewiesen(error.localizedDescription)
            }
        case .zu:
            return abgewiesen("die Lernendenverwaltung ist noch nicht entsperrt")
        case .gesperrt(let grund):
            return abgewiesen("die Lernendendaten sind gerade nicht lesbar\(grund.alsGrund)"
                              + (lernende.sperreAusNeuererFassung ? ""
                                 : ". Bitte erneut versuchen, sobald ein späterer Start die Lernendendaten gelesen "
                                   + "oder beiseitegelegt hat"))
        }
        // Die Ablage, die Vorgängerfassung, das Register.
        let nummer: Int
        let stand: String
        let abdruck: Data
        do {
            let generation = try sicherung.generationErzeugen(neu: neu, alter: alter)
            for (name, daten) in generation.dateien { dateien[name] = .daten(daten) }
            ergebnis.nebendateien = generation.bilanz
            // Die Kopie, die die Aufnahme der Sitzpläne eben erst anlegte, nennt die Meldung der Sitzpläne selbst mit
            // ihrem Grund; in der Liste stünde sie ein zweites Mal (RS-B7 Teil 4, E1849).
            if let frisch = sitzplaene.frischBewahrt {
                ergebnis.nebendateien.uebrig.removeAll { $0.name == frisch }
            }
            if neu == nil {
                // Rettungskopien der Lernendendaten werden nie entsiegelt — die
                // Rückfrage hat sie genannt, das Aufheben löscht sie (E278).
                let kopien = lernendenkopien
                for name in kopien { dateien[name] = .entfernen }
                ergebnis.nebendateien.umgestellt.removeAll { kopien.contains($0) }
                ergebnis.nebendateien.uebrig.removeAll { kopien.contains($0.name) }
            }
            nummer = generation.nummer
            stand = generation.stand
            abdruck = generation.abdruck
        } catch {
            let grund = switch error {
            case .vorschau: "in einer Vorschau schreibt die App nichts"
            case .nichtsZuSchreiben: "keine Planung geladen"
            case .gesperrt: "die Ablage ist gesperrt, weil noch ein unlesbarer Stand im Weg liegt"
            case .schreiben(let text): text
            }
            return abgewiesen(grund)
        }
        // Die Lesezeichen: als Behälter unter dem neuen Schlüssel; beim Aufheben
        // zurück in die Einstellungen, der Behälter entfällt. Ein gesperrter
        // Vorrat ist aus dem Klartext kein Hindernis (B03) — der nächste Start
        // versiegelt ihn; beim Aufheben bleibt sein Behälter liegen; sonst wäre
        // er nach dem Wechsel fremd: Abweisung.
        let lesezeichen = sicherung.ablage.lesezeichen.lastPathComponent
        if zugriff.schreibbar {
            if let neu {
                do {
                    dateien[lesezeichen] = .daten(try zugriff.behaelter(unter: neu))
                    ergebnis.lesezeichen = .erledigt
                } catch {
                    return abgewiesen("die Lesezeichen ließen sich nicht versiegeln\(error.localizedDescription.alsGrund)")
                }
            } else {
                if zugriff.quelle == .behaelter {
                    dateien[lesezeichen] = .entfernen
                    ergebnis.lesezeichen = .erledigt
                }
                zugriff.entsiegelnVorbereiten()
            }
        } else if let grund = zugriff.sperrgrund {
            switch art {
            case .einschalten:
                ergebnis.lesezeichen = .offen("Die Lesezeichen sind noch nicht versiegelt\(grund.alsGrund).")
            case .aufheben:
                ergebnis.lesezeichen = .offen("Der Behälter der Lesezeichen bleibt versiegelt liegen\(grund.alsGrund). "
                                              + "Ohne Verschlüsselung liest die App ihn nicht.")
            default:
                return abgewiesen("die Lesezeichen sind gerade nicht lesbar\(grund.alsGrund)"
                                  + (zugriff.sperreAusNeuererFassung ? ""
                                     : ". Bitte erneut versuchen, sobald ein späterer Start den Behälter der "
                                       + "Lesezeichen gelesen oder beiseitegelegt hat"))
            }
        } else {
            return abgewiesen("die Lesezeichen sind noch nicht entsperrt")
        }
        // Vorbereiten: die Zwillinge. Übergeben: die Marke — der eine Moment.
        let dienst = sicherung.uebergang
        if let grund = dienst.vorbereiten(art, kennung: neu?.kennung, stempel: Zeitrechnung.dateistempel(), dateien: dateien) {
            return abgewiesen("der neue Stand ließ sich nicht anlegen\(grund.alsGrund)")
        }
        if let grund = dienst.uebergeben() {
            dienst.verwerfen()
            return abgewiesen("die Übergangsdatei ließ sich nicht schreiben\(grund.alsGrund)")
        }
        // Ab hier gilt der neue Stand: Die Sitzung folgt, dann die Platte.
        sitzungUmstellen()
        zugriff.umschalten(auf: neu)
        sitzplaene.umschalten(auf: neu)
        lernende.umschalten(auf: neu)
        if case .unvollendet(let grund) = sicherung.uebergangEinsetzen(nummer: nummer, stand: stand, abdruck: abdruck) {
            ergebnis.ablage = .unvollendet(grund)
        }
        if aussenstellen {
            (ergebnis.kopie, ergebnis.statusdatei) = aussenstellenNachziehen(alter: alter, neu: neu)
        }
        return ergebnis
    }

    /// Ein Übergang, der gar nicht erst beginnt: Die Ablage lässt sich nicht
    /// schreiben. Benannt wie eine Rücknahme — geschehen ist nichts.
    private func uebergangAbgewiesen(_ grund: String, nichtGetan: String) -> Schutzergebnis {
        let ergebnis = Schutzergebnis(ablage: .zurueckgenommen(grund))
        schutzMelden(ergebnis, getan: "", nichtGetan: nichtGetan)
        return ergebnis
    }

    /// Kopie außer Haus und Statusdatei der Ansicht sofort nachziehen —
    /// nicht erst beim Beenden (E51: Außenstellen, kein Teil der Generation).
    /// Die Statusdatei wandert unter den neuen Schlüssel; ohne Schlüssel
    /// (Aufheben) bleibt sie, wie sie ist.
    private func aussenstellenNachziehen(alter: Tresor?, neu: Tresor?) -> (kopie: Schutzergebnis.Aussenstelle,
                                                                          statusdatei: Schutzergebnis.Aussenstelle) {
        guard !sicherung.istVorschau, !autoexportOrdner.isEmpty else { return (.nichtNoetig, .nichtNoetig) }
        var kopie: Schutzergebnis.Aussenstelle = .nichtNoetig
        if autoexportAktiv, neu != nil {
            do {
                _ = try sicherung.kopieSchreiben(sitzung, name: autoexportDateiname)
                kopie = .erledigt
            } catch {
                switch error {
                case .nichtsZuSchreiben, .keinTresor: kopie = .offen("nichts zu schreiben")
                case .zielordner(.keinZugriff): kopie = .offen("Zielordner noch nicht freigegeben")
                case .zielordner(.fehlt): kopie = .offen("Zielordner nicht erreichbar")
                case .schreiben(_, let fehler): kopie = .offen(fehler.localizedDescription)
                }
            }
        }
        var statusdatei: Schutzergebnis.Aussenstelle = .nichtNoetig
        if let neu {
            do {
                statusdatei = try sicherung.statusdateiNeuVersiegeln(alter: alter, neu: neu) ? .erledigt : .nichtNoetig
            } catch {
                statusdatei = .offen(error.text)
            }
        }
        return (kopie, statusdatei)
    }

    /// Was nach einem Übergang für die umgestellten Dateien gilt — je Vorgang ein eigener Satzschluss (W6-12, E1708):
    /// Beim Erneuern waren sie schon verschlüsselt, bei der Passphrase bleibt der Schlüssel derselbe.
    enum Schutzschluss {
        case verschluesselt, neuerSchluessel, neuePassphrase

        func satzschluss(einzahl: Bool) -> String {
            switch self {
            case .verschluesselt: (einzahl ? "ist" : "sind") + " jetzt verschlüsselt"
            case .neuerSchluessel: (einzahl ? "ist" : "sind") + " jetzt mit dem neuen Schlüssel versiegelt"
            case .neuePassphrase: (einzahl ? "lässt" : "lassen") + " sich jetzt mit der neuen Passphrase öffnen"
            }
        }
    }

    /// „a“, „a und b“, „a, b und c“ — für die Meldungen der Übergänge (W6-12, W7-25).
    nonisolated static func aufzaehlung(_ teile: [String]) -> String {
        teile.count < 2 ? teile.joined() : teile.dropLast().joined(separator: ", ") + " und " + teile[teile.count - 1]
    }

    /// Die Meldung zu einem Übergang — je nachdem, was die Platte trägt.
    /// Intern statt privat: Die Prüfungen halten die Rücknahme-Meldung gegen
    /// ein Ergebnis mit offenen Sitzplänen (B17).
    func schutzMelden(_ ergebnis: Schutzergebnis, getan: String, nichtGetan: String,
                      schluss: Schutzschluss = .verschluesselt) {
        switch ergebnis.ablage {
        case .zurueckgenommen(let grund):
            // Ein Grund mit Doppelpunkt folgt als eigener Satz (R15, E1748); `allgemeineAbtrennen` erkennt denselben Kopf.
            var text = grund.satzanfang.nachVorgangAlsSatz(nichtGetan) + " Die Planung bleibt, wie sie war."
            if case .offen(let satz) = ergebnis.lesezeichen { text += " " + satz }
            if case .offen(let satz) = ergebnis.sitzplaene { text += " " + satz }
            melden(text, .warnung)
            return
        case .geschrieben, .unvollendet, .vorschau:
            break
        }
        let alt = ergebnis.nebendateien.umgestellt.count
        var umgestellt = ["die Ablage auf diesem Mac"]
        if alt > 0 { umgestellt.append("\(alt) \(alt == 1 ? "älterer Stand" : "ältere Stände") daneben") }
        if ergebnis.lesezeichen == .erledigt { umgestellt.append("die Lesezeichen") }
        if ergebnis.sitzplaene == .erledigt { umgestellt.append("die Sitzpläne") }
        var text = getan + " " + Planungsspeicher.aufzaehlung(umgestellt).satzanfang + " "
            + schluss.satzschluss(einzahl: umgestellt.count == 1) + "."
        var nachgezogen: [String] = []
        if ergebnis.kopie == .erledigt { nachgezogen.append("die Sicherungskopie") }
        if ergebnis.statusdatei == .erledigt { nachgezogen.append("die Statusdatei der Web App") }
        if !nachgezogen.isEmpty {
            text += " Die App hat " + nachgezogen.joined(separator: " und ") + " sofort nachgezogen."
        }
        let offenes = ergebnis.offenes
        guard !offenes.isEmpty else { melden(text); return }
        // Ohne Zusage zum nächsten Start (E1821): Ein späterer Start holt eine Datei aus der Liste neben der Ablage nur
        // nach, wenn sie sich dann versiegeln lässt, eine Kopie aus einer neueren Fassung oder mit einem anderen
        // Schlüssel nie (H12, E1739). Die Sätze zum Übergang und zu den Sitzplänen sagen, was ein späterer Start sonst
        // tut. Zur Liste der Rat aus der Meldung beim Start.
        text += " " + offenes.joined(separator: " ")
            + (ergebnis.nebendateien.vollstaendig ? "" : " " + ergebnis.nebendateien.rat)
        // Die Sätze zur Sicherungskopie und zur Statusdatei gelten nur, wenn ein Ordner für die Sicherungskopie gewählt
        // ist und die Kopie nicht schon nachgezogen wurde (N2 b, E1894). Beim Beenden schreibt die App die Kopie nur bei
        // eingeschaltetem Schalter. Ist er aus, steht nur der Satz zur Statusdatei (R104-W3b-01, E2058).
        if !autoexportOrdner.isEmpty, ergebnis.kopie != .erledigt {
            if autoexportAktiv { text += " Die Sicherungskopie folgt beim nächsten Beenden." }
            text += " Die App liest eine liegengebliebene Statusdatei nicht mehr."
            if autoexportAktiv { text += " Bitte in der Web App die neue Kopie öffnen." }
        }
        melden(text, .warnung)
    }

    /// Schritt 2, nach dem bestätigten Blatt: erst den letzten Stand der
    /// Ansicht unter der alten Regel übernehmen, dann der Übergang in einem
    /// Stand (Einschalten oder Erneuern) — und eine Meldung aus dem Ergebnis.
    @discardableResult
    func verschluesselungEinschalten() -> Schutzergebnis {
        guard let neu = vorbereitung else {
            return Schutzergebnis(ablage: .zurueckgenommen("es liegt keine Vorbereitung vor"))
        }
        vorbereitung = nil
        let geraet = vorbereitungGeraet
        vorbereitungGeraet = nil
        let alter = self.tresor
        let getan = alter == nil ? "Die Verschlüsselung ist eingeschaltet." : "Der Schlüssel ist erneuert."
        let nichtGetan = alter == nil ? "Verschlüsselung nicht eingeschaltet" : "Schlüssel nicht erneuert"
        if let grund = schutzuebergangGesperrt {
            nachEinrichtung = nil
            return uebergangAbgewiesen(grund, nichtGetan: nichtGetan)
        }
        statusUebernehmen()
        let ergebnis = uebergang(alter == nil ? .einschalten : .erneuern, alter: alter, neu: neu) { tresorAnlegen(neu) }
        schutzMelden(ergebnis, getan: getan, nichtGetan: nichtGetan,
                     schluss: alter == nil ? .verschluesselt : .neuerSchluessel)
        if case .zurueckgenommen = ergebnis.ablage {
            nachEinrichtung = nil
            return ergebnis
        }
        // Die Meldung zur Wicklung dieses Macs kommt aus dem Ergebnis der
        // Vorbereitung (E139, N64-02) — gescheitert: der Grund als Warnung
        // (B32); angelegt ohne Touch ID: dass ab jetzt das Anmeldepasswort
        // öffnet (B33); nicht verfügbar: dass die Passphrase fällig ist. Nicht
        // aus dem Gerät: Bis 1.7.5 versprach die Meldung das Anmeldepasswort,
        // sobald keine Biometrie da war — ob eine Wicklung entstand oder nicht.
        if let meldung = geraet?.meldung {
            melden(meldung.text, meldung.warnung ? .warnung : .hinweis)
        }
        let fortsetzung = nachEinrichtung
        nachEinrichtung = nil
        fortsetzung?()
        return ergebnis
    }

    func verschluesselungVerwerfen() {
        vorbereitung = nil
        vorbereitungGeraet = nil
        nachEinrichtung = nil
        schluesselarbeitVerwerfen()
    }

    /// Was neben einer versiegelten Ablage im Klartext liegt, wird beim
    /// nächsten Start nachgeholt (eine frühere Fassung, fremde Hand); was sich
    /// nicht versiegeln lässt oder unter einem fremden Schlüssel liegt, wird
    /// bei jedem Start benannt, bis es nicht mehr da ist.
    private func nebendateienNachholen() {
        guard !sicherung.istVorschau, let tresor else { return }
        let bilanz = sicherung.altbestaendeVersiegeln(mit: tresor, nurAbweichende: true)
        guard !bilanz.umgestellt.isEmpty || !bilanz.vollstaendig else { return }
        var text = ""
        if !bilanz.umgestellt.isEmpty {
            let n = bilanz.umgestellt.count
            text = n == 1 ? "1 älterer Stand neben der Ablage ist nachträglich versiegelt."
                : "\(n) ältere Stände neben der Ablage sind nachträglich versiegelt."
        }
        if !bilanz.vollstaendig {
            text += (text.isEmpty ? "" : " ") + "Neben der Ablage " + (bilanz.uebrig.count == 1 ? "liegt" : "liegen")
                + " noch: \(bilanz.beschreibung). \(bilanz.rat)"
        }
        melden(text, bilanz.vollstaendig ? .hinweis : .warnung)
    }

    /// Die Wicklung dieses Macs kam dazu oder fiel weg: alles, was sie trägt,
    /// in einem Stand neu versiegeln — Ablage, Vorgängerfassung, Register,
    /// Lesezeichen, Sitzpläne; Kopie und Statusdatei tragen sie nie. Liefert
    /// den Grund, wenn der Übergang nicht stattfand — dann gilt die Hülle auch
    /// in der Sitzung nicht, der Aufrufer nimmt die Wicklung zurück.
    func neuVersiegeln(_ art: Uebergangsart) -> String? {
        guard let tresor else { return "die Verschlüsselung ist nicht eingeschaltet" }
        let ergebnis = uebergang(art, alter: tresor, neu: tresor, aussenstellen: false) {}
        if case .zurueckgenommen(let grund) = ergebnis.ablage { return grund }
        let offenes = ergebnis.offenes
        if !offenes.isEmpty {
            melden("Die Ablage ist neu versiegelt. " + offenes.joined(separator: " ") + " Bitte im Ordner der Ablage "
                   + "nachsehen.", .warnung)
        }
        return nil
    }

    /// Der Rückweg — eine Einbahnstraße wäre bei einer Jahresplanung nicht zu
    /// verantworten. Ein Übergang in einem Stand wie das Einschalten: Ablage,
    /// Vorgängerfassung, Register und Sitzpläne kommen als Klartext in die
    /// Generation, der Behälter der Lesezeichen entfällt, ihr Vorrat geht in
    /// die Einstellungen. Die Kopie außer Haus gibt es danach nicht mehr; die
    /// Statusdatei im Zielordner bleibt, wie sie ist. Findet der Übergang nicht
    /// statt, bleibt die Sitzung versiegelt.
    @discardableResult
    func verschluesselungAufheben() -> Schutzergebnis {
        guard let tresor else { return Schutzergebnis(ablage: .zurueckgenommen("die Verschlüsselung ist nicht eingeschaltet")) }
        if let grund = schutzuebergangGesperrt {
            return uebergangAbgewiesen(grund, nichtGetan: "Verschlüsselung nicht aufgehoben")
        }
        let ergebnis = uebergang(.aufheben, alter: tresor, neu: nil) { tresorAnlegen(nil) }
        if case .zurueckgenommen = ergebnis.ablage {
            schutzMelden(ergebnis, getan: "Verschlüsselung aufgehoben", nichtGetan: "Verschlüsselung nicht aufgehoben")
            return ergebnis
        }
        let alt = ergebnis.nebendateien.umgestellt.count
        var klartext = ["die Ablage auf diesem Mac"]
        if alt > 0 { klartext.append("\(alt) \(alt == 1 ? "älterer Stand" : "ältere Stände") daneben") }
        if ergebnis.sitzplaene == .erledigt { klartext.append("die Sitzpläne") }
        var text = "Die Verschlüsselung ist aufgehoben. " + Planungsspeicher.aufzaehlung(klartext).satzanfang
            + (klartext.count == 1 ? " liegt" : " liegen") + " jetzt im Klartext"
            + (ergebnis.lesezeichen == .erledigt ? "; die Lesezeichen stehen wieder in den Einstellungen" : "") + "."
        if case .unvollendet(let grund) = ergebnis.ablage {
            text += " Noch sind nicht alle Dateien eingesetzt\(grund.alsGrund). Bis dahin ruht die Autosicherung; die "
                + "App versucht es bei jedem Schreiben erneut und vollendet den Übergang spätestens beim nächsten Start."
        }
        if !ergebnis.nebendateien.vollstaendig {
            text += " Diese Dateien sind noch versiegelt: \(ergebnis.nebendateien.beschreibung)."
        }
        if case .offen(let satz) = ergebnis.lesezeichen { text += " " + satz }
        if case .offen(let satz) = ergebnis.sitzplaene { text += " " + satz }
        if autoexportAktiv {
            autoexportAktiv = false
            text += " Die Sicherungskopie beim Beenden ist ausgeschaltet: Es gibt sie nur verschlüsselt."
        }
        melden(text, .warnung)
        return ergebnis
    }

    /// 32 Byte neu wickeln — und jede Datei, die diesen Datenschlüssel trägt,
    /// unter die neue Hülle: Ablage, Nebendateien, Lesezeichen, Sitzpläne in
    /// einem Stand, Kopie außer Haus und Statusdatei nachgezogen. Die alte
    /// Passphrase öffnet danach nichts mehr, was die App verwaltet; Kopien,
    /// die vorher jemand mitgenommen hat, erreicht das nicht — dafür ist das
    /// Erneuern da.
    @discardableResult
    func passphraseAendern(alt: String, neu: String) throws -> Schutzergebnis {
        guard let tresor else { return Schutzergebnis(ablage: .zurueckgenommen("die Verschlüsselung ist nicht eingeschaltet")) }
        if let grund = schutzuebergangGesperrt { return uebergangAbgewiesen(grund, nichtGetan: "Passphrase nicht geändert") }
        return passphraseUebernehmen(try Planungsspeicher.passphraseNeuWickeln(tresor, alt: alt, neu: neu),
                                     fuer: tresor.kennung)
    }

    /// Dasselbe abseits des Hauptstrangs — für das Blatt.
    func passphraseAendernAsynchron(alt: String, neu: String) async throws -> Schutzergebnis? {
        guard let tresor else { return Schutzergebnis(ablage: .zurueckgenommen("die Verschlüsselung ist nicht eingeschaltet")) }
        if let grund = schutzuebergangGesperrt { return uebergangAbgewiesen(grund, nichtGetan: "Passphrase nicht geändert") }
        let kennung = tresor.kennung
        return try await schluesselarbeit({
            try Planungsspeicher.passphraseNeuWickeln(tresor, alt: alt, neu: neu)
        }) { wicklung in passphraseUebernehmen(wicklung, fuer: kennung) }
    }

    /// Die neue Wicklung in den Tresor der Sitzung — sie prägt die Generation
    /// —, dann der Übergang; wird er nicht übergeben, kommt die bisherige
    /// Wicklung zurück, und nichts hat gewechselt. Gerechnet wurde sie für den
    /// Schlüssel `kennung` — trägt die Sitzung inzwischen einen anderen,
    /// gehört sie nirgends hinein.
    func passphraseUebernehmen(_ wicklung: Wicklung, fuer kennung: Data) -> Schutzergebnis {
        guard let tresor else { return Schutzergebnis(ablage: .zurueckgenommen("die Verschlüsselung ist nicht eingeschaltet")) }
        guard tresor.kennung == kennung else {
            return Schutzergebnis(ablage: .zurueckgenommen("der Schlüssel der Sitzung hat sich inzwischen geändert"))
        }
        if let grund = schutzuebergangGesperrt { return uebergangAbgewiesen(grund, nichtGetan: "Passphrase nicht geändert") }
        guard let bisherige = tresor.wicklung(Wicklung.passphrase) else {
            return Schutzergebnis(ablage: .zurueckgenommen("der Schlüssel hat keine Passphrase-Wicklung"))
        }
        tresor.wicklungUebernehmen(wicklung)
        let ergebnis = uebergang(.passphrase, alter: tresor, neu: tresor) {}
        if case .zurueckgenommen = ergebnis.ablage { tresor.wicklungUebernehmen(bisherige) }
        schutzMelden(ergebnis, getan: "Die Passphrase ist geändert.", nichtGetan: "Passphrase nicht geändert",
                     schluss: .neuePassphrase)
        return ergebnis
    }

    /// Frischer Datenschlüssel, neue Passphrase, neues Blatt — die Antwort auf
    /// eine verbrannte Passphrase; scharf erst nach dem bestätigten Blatt.
    func schluesselErneuernVorbereiten(alt: String, neu: String) throws -> String {
        guard let alter = tresor else {
            throw Tresorfehler(art: .keineWicklung, text: "Die Verschlüsselung ist nicht eingeschaltet.")
        }
        let (tresor, blatt, geraet) = try Planungsspeicher.erneuernVorbereiten(
            alter, alt: alt, neu: neu, enklave: Tresor.enklaveVerfuegbar, biometrie: biometrieQuelle())
        vorbereitung = tresor
        vorbereitungGeraet = geraet
        return blatt
    }

    /// Dasselbe abseits des Hauptstrangs — für das Blatt.
    func schluesselErneuernVorbereitenAsynchron(alt: String, neu: String) async throws -> String? {
        guard let alter = tresor else {
            throw Tresorfehler(art: .keineWicklung, text: "Die Verschlüsselung ist nicht eingeschaltet.")
        }
        let enklave = Tresor.enklaveVerfuegbar
        let biometrie = biometrieQuelle()
        return try await schluesselarbeit({
            try Planungsspeicher.erneuernVorbereiten(alter, alt: alt, neu: neu, enklave: enklave, biometrie: biometrie)
        }) { vorbereitet in
            vorbereitung = vorbereitet.tresor
            vorbereitungGeraet = vorbereitet.geraet
            return vorbereitet.blatt
        }
    }

    // Entsperren — beim Start, nach einem unlesbaren Stand, für eine fremde Datei

    func entsperrungBeginnen(_ ziel: Entsperrungsziel) {
        let kopf: Behaelterkopf
        do {
            kopf = try Tresor.kopfLesen(ziel.daten)
        } catch let fehler as Tresorfehler where fehler.art == .neuereFassung {
            // Eine neuere Fassung hat geschrieben: nichts anfassen, nichts
            // beiseitelegen — nur sagen, was zu tun ist.
            if ziel.istAblage {
                sicherung.gesperrt = true
                sitzung = .gesperrt(ziel, nil)
                zugriff.schliessen()
                sitzplaene.schliessen()
                lernende.schliessen()
            }
            melden(fehler.text, .warnung)
            return
        } catch {
            switch ziel {
            case .ablage:
                // Ein Behälter, dessen Kopf nicht zu lesen ist, ist ein unlesbarer
                // Stand: beiseitelegen und die Fassung davor retten.
                unlesbarenStandBehandeln(Tresorfehler(
                    art: .beschaedigt, text: "der verschlüsselte Behälter ist beschädigt"))
            case .vorige(_, let grund):
                // Ohne Planung keine Bitte um einen Export; die Störung bleibt vermerkt (Z-BP3C-01, E1934; wie E1464).
                sicherung.lageMelden(.schreiben, still: true)
                melden("Die Autosicherung ließ sich nicht lesen\(grund.alsGrund). Auch die "
                       + "Fassung davor ist beschädigt. Die App überschreibt nichts, bis eine "
                       + "Planung angelegt oder geöffnet ist.", .warnung)
                offenerDialog = .neuePlanung
            case .datei, .uebernahme:
                melden("Die Datei ist ein beschädigter verschlüsselter Behälter.", .warnung)
            }
            return
        }
        // Übergang: Die Ablage wird zur gesperrten Sitzung; eine Datei von
        // außen wartet daneben, die Sitzung bleibt, wie sie ist.
        entsperrungsgeneration &+= 1
        if ziel.istAblage {
            sicherung.gesperrt = true
            sitzung = .gesperrt(ziel, kopf)
            // Bis zum Entsperren sind Vorrat und Sitzpläne zu.
            zugriff.schliessen()
            sitzplaene.schliessen()
            lernende.schliessen()
        } else {
            dateiEntsperrung = Entsperrung(ziel: ziel, kopf: kopf)
        }
        entsperrungFehler = nil
        entsperrungsweg = .passphrase
        enklaveWicklungPasstNicht = false
        // Vorgabe wie bei Numbers: Häkchen gesetzt, wo eine Enklave da ist — auch für eine Planung,
        // die dieser Mac übernimmt; das Häkchen richtet ihn ein (E707).
        enklaveMerken = (ziel.istAblage || ziel.uebernimmt) && Tresor.enklaveVerfuegbar
        freigabeAnfordern()
    }

    /// Wie bei Numbers: Trägt der Kopf eine Wicklung für diesen Mac, steht
    /// zuerst allein die Systemabfrage — das Blatt kommt erst, wenn sie ohne
    /// Ergebnis endet. Sonst gleich das Blatt.
    private func freigabeAnfordern() {
        if enklaveMoeglich { entsperrenMitEnklave() } else { dialogOeffnen(.entsperren) }
    }

    /// Hält den `LAContext` über die abgesetzte Aufgabe hinweg, damit
    /// `invalidate()` die stehende Abfrage abbrechen kann. `LAContext` ist
    /// nicht `Sendable`; benutzt wird er nur in der einen Aufgabe.
    final class Freigabegriff: @unchecked Sendable {
        let kontext = LAContext()
    }

    /// Touch ID abseits des Hauptstrangs — der Aufruf blockiert bis zur Antwort.
    /// Endet die Abfrage ohne Freigabe, kommt sofort das Blatt; passt die
    /// Wicklung nicht mehr, sagt es das
    /// dazu. Ein Abbruch ist kein Fehler und bekommt keine Warnung.
    func entsperrenMitEnklave() {
        guard let kopf = gesperrterKopf, enklaveMoeglich, !entsperrungLaeuft else { return }
        entsperrungLaeuft = true
        entsperrungFehler = nil
        freigabeStillAbgebrochen = false
        let griff = Freigabegriff()
        griff.kontext.localizedReason = "die Planung entsperren"
        freigabegriff = griff
        Task { [weak self] in
            let ergebnis: Result<Tresor, Tresorfehler> = await Task.detached(priority: .userInitiated) {
                do { return .success(try Tresor.oeffnen(kopf: kopf, enklave: griff.kontext)) }
                catch let fehler as Tresorfehler { return .failure(fehler) }
                catch { return .failure(Tresorfehler(art: .abgebrochen, text: error.localizedDescription)) }
            }.value
            guard let self else { return }
            entsperrungLaeuft = false
            if freigabegriff === griff { freigabegriff = nil }
            switch ergebnis {
            case .success(let tresor):
                entsperrt(mit: tresor, durchEnklave: true)
            case .failure(let fehler):
                guard entsperrung != nil, !freigabeStillAbgebrochen else {
                    freigabeStillAbgebrochen = false
                    return
                }
                enklaveWicklungPasstNicht = fehler.art != .abgebrochen
                entsperrungFehler = fehler.art == .abgebrochen ? nil : fehler.text
                if offenerDialog != .entsperren { dialogOeffnen(.entsperren) }
            }
        }
    }

    /// Die stehende Systemabfrage abbrechen — sie endet dann wie „Abbrechen“
    /// darin, und das Blatt kommt. Für den Prüfstand.
    func freigabeAbbrechen() {
        freigabegriff?.kontext.invalidate()
    }

    /// Passphrase oder Wiederherstellungsschlüssel — die Schlüsselableitung
    /// läuft abseits des Hauptstrangs (bis zu zehn Millionen Runden aus einer
    /// fremden Datei), das Blatt bleibt bedienbar. Ein Ergebnis, dessen Ziel
    /// inzwischen gewechselt hat oder abgebrochen wurde, wird verworfen.
    func entsperren(passphrase: String) async {
        await entsperren { kopf in try Tresor.oeffnen(kopf: kopf, passphrase: passphrase) }
    }

    func entsperren(wiederherstellung: String) async {
        await entsperren { kopf in try Tresor.oeffnen(kopf: kopf, wiederherstellung: wiederherstellung) }
    }

    private func entsperren(_ oeffnen: @escaping @Sendable (Behaelterkopf) throws -> Tresor) async {
        guard let kopf = gesperrterKopf, !entsperrungLaeuft else { return }
        entsperrungLaeuft = true
        entsperrungFehler = nil
        let generation = entsperrungsgeneration
        let ergebnis: Result<Tresor, Tresorfehler> = await Task.detached(priority: .userInitiated) {
            do { return .success(try oeffnen(kopf)) }
            catch let fehler as Tresorfehler { return .failure(fehler) }
            catch { return .failure(Tresorfehler(art: .beschaedigt, text: error.localizedDescription)) }
        }.value
        entsperrungLaeuft = false
        guard generation == entsperrungsgeneration, entsperrung != nil else { return }
        switch ergebnis {
        case .success(let tresor): entsperrt(mit: tresor, durchEnklave: false)
        case .failure(let fehler): entsperrungFehler = fehler.text
        }
    }

    func entsperrungswegWechseln() {
        entsperrungsweg = entsperrungsweg == .passphrase ? .wiederherstellung : .passphrase
        entsperrungFehler = nil
    }

    /// Sobald neu getippt wird, ist der alte Fehlertext hinfällig.
    func entsperrungFehlerVerwerfen() {
        entsperrungFehler = nil
    }

    /// Ohne Freigabe geschlossen: Die Ablage bleibt zu (der Leerzustand bietet
    /// das Entsperren weiter an), eine fremde Datei bleibt ungeöffnet.
    func entsperrungAbbrechen() {
        guard let ziel = entsperrung?.ziel else { return }
        entsperrungsgeneration &+= 1
        if entsperrungLaeuft {
            freigabeStillAbgebrochen = true
            freigabeAbbrechen()
        }
        if offenerDialog == .entsperren { offenerDialog = nil }
        guard ziel.istAblage else {
            dateiEntsperrung = nil
            return
        }
    }

    /// Aus dem Leerzustand: Touch ID zuerst, sonst das Blatt.
    func entsperrungFortsetzen() {
        guard entsperrung != nil, !entsperrungLaeuft else { return }
        entsperrungFehler = nil
        freigabeAnfordern()
    }

    /// Aus dem Leerzustand gleich zur Passphrase — an der Enklave vorbei.
    func entsperrungMitBlatt() {
        guard entsperrung != nil, !entsperrungLaeuft else { return }
        entsperrungFehler = nil
        dialogOeffnen(.entsperren)
    }

    // ── Die Wicklung dieses Macs ──────────────────────────────────────────

    /// Nach dem Entsperren: angleichen — oder warten, solange Klartext-Sitzpläne
    /// auf die Antwort des Nutzers warten (E43). Das Angleichen ist ein Übergang
    /// über alle Dateien; er liefe sonst über die unbestätigten Pläne, ehe die
    /// Frage beantwortet ist (F04). `sitzplanantwortFortsetzen` holt es nach.
    private func enklaveAngleichenNachSitzplanantwort(_ tresor: Tresor) {
        guard sitzplaene.klartextUnbestaetigt else { return enklaveAngleichen(tresor) }
        nachSitzplanantwort = { [weak self] in self?.enklaveAngleichen(tresor) }
    }

    /// Das Häkchen nach einer Freigabe ohne die Enklave: Wicklung dieses Macs
    /// anlegen — auch anstelle einer, die nicht mehr passt — oder entfernen,
    /// und die Ablage neu versiegeln, damit der nächste Start sie so vorfindet.
    /// Eine Wicklung, die trägt, bleibt unangetastet: Wer Touch ID nur diesmal
    /// abgebrochen hat, bekommt keinen neuen Schlüssel. Die Kopie außer Haus
    /// trägt diese Wicklung ohnehin nie.
    private func enklaveAngleichen(_ tresor: Tresor) {
        defer { enklaveWicklungPasstNicht = false }
        if enklaveMerken {
            guard !tresor.hat(Wicklung.enklave) || enklaveWicklungPasstNicht else { return }
            guard let biometrie = enklaveWicklungAnlegen(tresor) else { return }
            melden(enklaveWicklungPasstNicht
                   ? "Dieser Mac ist neu eingerichtet; die Planung lässt sich wieder über "
                     + "\(Tresor.freigabeName(biometrie: biometrie)) öffnen."
                   : "Ab jetzt lässt sich die Planung auf diesem Mac über \(Tresor.freigabeName(biometrie: biometrie)) "
                     + "öffnen.")
        } else if tresor.hat(Wicklung.enklave) {
            guard enklaveWicklungEntfernen(tresor) else { return }
            melden("Die Wicklung dieses Macs ist entfernt; beim Start fragt die App jetzt nach der Passphrase.")
        }
    }

    /// Der Schalter unter „Einstellungen“ bei offener Planung.
    func enklaveAufDiesemMac(_ an: Bool) {
        guard let tresor, verschluesselungsstand == .an else { return }
        if an {
            guard !tresor.hat(Wicklung.enklave), let biometrie = enklaveWicklungAnlegen(tresor) else { return }
            melden("Ab jetzt lässt sich die Planung auf diesem Mac über \(Tresor.freigabeName(biometrie: biometrie)) öffnen.")
        } else {
            guard tresor.hat(Wicklung.enklave), enklaveWicklungEntfernen(tresor) else { return }
            melden("Die Wicklung dieses Macs ist entfernt; beim Start fragt die App jetzt nach der Passphrase.")
        }
    }

    /// Die Wicklung dieses Macs anlegen — mit der Bedingung des Augenblicks
    /// (E140) — und alles damit neu versiegeln; liefert die Bedingung, mit der
    /// sie entstand, oder `nil`. Findet der Übergang nicht statt, gilt sie auch
    /// in der Sitzung nicht: Es bleibt, was vorher war — keine oder die alte,
    /// nicht mehr passende Wicklung.
    private func enklaveWicklungAnlegen(_ tresor: Tresor) -> Bool? {
        guard Tresor.enklaveVerfuegbar || enklaveImPruefstandAnlegen else { return nil }
        if let grund = schutzuebergangGesperrt {
            melden(grund.satzanfang.nachVorgangAlsSatz("Die Wicklung für diesen Mac wird nicht angelegt"), .warnung)
            return nil
        }
        let bisherige = tresor.wicklung(Wicklung.enklave)
        let biometrie = biometrieQuelle()
        do { try tresor.enklaveAnlegen(biometrie: biometrie, auchImPruefstand: enklaveImPruefstandAnlegen) }
        catch {
            melden(Planungsspeicher.enklaveHinweis(error, biometrie: biometrie), .warnung)
            return nil
        }
        if let grund = neuVersiegeln(.wicklungAnlegen) {
            if let bisherige { tresor.wicklungUebernehmen(bisherige) } else { tresor.entfernen(art: Wicklung.enklave) }
            melden(grund.satzanfang.nachVorgangAlsSatz("Die Wicklung für diesen Mac wird nicht angelegt"), .warnung)
            return nil
        }
        enklaveEingerichtet = true
        return biometrie
    }

    /// Der Rückweg — die Wicklung bleibt, wenn die Ablage nicht ohne sie
    /// geschrieben werden kann.
    private func enklaveWicklungEntfernen(_ tresor: Tresor) -> Bool {
        guard let bisherige = tresor.wicklung(Wicklung.enklave) else { return false }
        if let grund = schutzuebergangGesperrt {
            melden(grund.satzanfang.nachVorgangAlsSatz("Die Wicklung dieses Macs bleibt erhalten"), .warnung)
            return false
        }
        tresor.entfernen(art: Wicklung.enklave)
        if let grund = neuVersiegeln(.wicklungEntfernen) {
            tresor.wicklungUebernehmen(bisherige)
            melden(grund.satzanfang.nachVorgangAlsSatz("Die Wicklung dieses Macs bleibt erhalten"), .warnung)
            return false
        }
        enklaveEingerichtet = false
        return true
    }

    /// Übergang nach der Freigabe: Aus `.gesperrt` wird `.verschluesselt` mit
    /// dem Schlüssel, die Planung folgt von der Platte; für eine Datei von
    /// außen bleibt die Sitzung, die Datei wird unter ihrem Schlüssel gelesen.
    private func entsperrt(mit tresor: Tresor, durchEnklave: Bool) {
        guard let ziel = entsperrung?.ziel else { return }
        entsperrungsgeneration &+= 1
        entsperrungFehler = nil
        if offenerDialog == .entsperren { offenerDialog = nil }
        switch ziel {
        case .ablage(let daten):
            tresorAnlegen(tresor)
            sicherung.gesperrt = false
            // Erst die Lesezeichen samt Zielordner, dann die Planung: Schon der
            // Statusabgleich beim Laden braucht den Zielordner.
            lesezeichenOeffnen(tresor)
            // Die Sitzpläne ebenso vor der Planung — sie hängen an keinem Ladeschritt,
            // und ein unlesbarer Stand danach soll sie nicht bis zum Neustart sperren.
            sitzplaeneOeffnen(tresor)
            lernendeOeffnen(tresor)
            do {
                geladenAusKlartext(try tresor.oeffnen(daten))
                guard !ablageGesperrt else { zugriff.schliessen(); sitzplaene.schliessen(); lernende.schliessen(); return }
                if !durchEnklave { enklaveAngleichenNachSitzplanantwort(tresor) }
                nebendateienNachholen()
                sitzplaeneAufraeumen()
            } catch { unlesbarenStandBehandeln(error) }
            lesezeichenNachruesten()
        case .vorige(let vorige, let grund):
            tresorAnlegen(tresor)
            // Die Lesezeichen erst, wenn feststeht, unter welchem Schlüssel die
            // Sitzung weitergeht — ein Behälter unter dem verlorenen Schlüssel
            // wird dann als fremd beiseitegelegt, nicht als beschädigt.
            if let klartext = try? tresor.oeffnen(vorige),
               let (gerettet, bilanz) = try? Planungsdatei.lesenMitBilanz(klartext) {
                vorigeRettung(gerettet, bilanz: bilanz, grund: grund)
                lesezeichenOeffnen(tresor)
                sitzplaeneOeffnen(tresor)
                lernendeOeffnen(tresor)
                sitzplaeneAufraeumen()
                if !durchEnklave { enklaveAngleichenNachSitzplanantwort(tresor) }
            } else {
                lesezeichenOeffnen(tresor)
                sitzplaeneOeffnen(tresor)
                lernendeOeffnen(tresor)
                // Ohne Planung keine Bitte um einen Export; die Störung bleibt vermerkt (wie Z-BP3C-01, E1934).
                sicherung.lageMelden(.schreiben, still: true)
                melden("Die Autosicherung ließ sich nicht lesen\(grund.alsGrund). Auch die "
                       + "Fassung davor ließ sich nicht entsiegeln. Die App überschreibt nichts, "
                       + "bis eine Planung angelegt oder geöffnet ist.", .warnung)
                offenerDialog = .neuePlanung
            }
            lesezeichenNachruesten()
        case .uebernahme(let daten, let url):
            dateiEntsperrung = nil
            planungUebernehmen(daten, von: url, mit: tresor)
        case .datei(let daten, let url):
            dateiEntsperrung = nil
            do {
                let klartext = try tresor.oeffnen(daten)
                // Ein Export der Lernendenverwaltung unter fremdem Schlüssel (E287).
                if (try? Tresor.kopfLesen(daten))?.inhalt == Tresor.Inhalt.lernende.rawValue {
                    lernendenEinlesenKlartext(klartext, von: url)
                } else {
                    importierenKlartext(klartext, von: url)
                }
            } catch { melden(error.localizedDescription, .warnung) }
        }
    }

    /// Eine versiegelte Planung wird die Planung dieses Macs, der weder eine Planung noch die Verschlüsselung hat
    /// (E702, E707): Ihr Schlüssel tritt an die Stelle einer etwa vorbereiteten Verschlüsselung (Frage 1), und
    /// derselbe Übergang wie bei „Planung anlegen“ schaltet ein — im selben Schritt des Hauptstrangs, bevor das
    /// entprellte Sichern Klartext schriebe (wie D1b, E349). Danach gelten ihre Passphrase und ihr
    /// Wiederherstellungsschlüssel auch hier; das Häkchen richtet diesen Mac ein. Lässt sich die Verschlüsselung
    /// nicht einschalten, wird die Planung nicht geöffnet, und eine Vorbereitung aus Frage 1 liegt wieder bereit.
    private func planungUebernehmen(_ daten: Data, von url: URL, mit dateiTresor: Tresor) {
        let klartext: Data
        let geladen: Planung
        let bilanz: Planungsdatei.Verlustbilanz
        do {
            klartext = try dateiTresor.oeffnen(daten)
            (geladen, bilanz) = try Planungsdatei.lesenMitBilanz(klartext)
        } catch {
            melden(error.localizedDescription, .warnung)
            return
        }
        // Unter dem Blatt entsteht weder Planung noch Schlüssel — Öffnen und Anlegen weisen ab, solange es
        // steht. Wäre es doch so, gälte der Weg einer Datei von außen.
        guard planung == nil, tresor == nil else {
            if tresor != nil {
                importierenKlartext(klartext, von: url)
            } else {
                melden(Self.verschluesseltOhneAblage, .warnung)
            }
            return
        }
        // Eine Wicklung „dieser Mac“, die die Datei mitbringt, stammt von einem anderen Rechner oder aus einer früheren
        // Einrichtung. Die App verwirft sie, bevor die Ablage entsteht; nur das Häkchen legt eine eigene an (F100-05,
        // E1864). Die geöffnete Datei bleibt unverändert.
        dateiTresor.entfernen(art: Wicklung.enklave)
        let bisher = (vorbereitung, vorbereitungGeraet, nachEinrichtung)
        vorbereitung = dateiTresor
        vorbereitungGeraet = nil
        nachEinrichtung = nil
        sicherung.startsperreAufheben()
        planung = geladen
        // Die Meldungen des Übergangs gehen durch den Fang (wie E529): Die allgemeine sagt, was die eigene
        // unten genauer sagt; ihr Zusatz bei einer Rücknahme kommt an die eigene Warnung (wie E532).
        meldungsfang = []
        let ergebnis = verschluesselungEinschalten()
        var gefangen = meldungsfang ?? []
        meldungsfang = nil
        if case .zurueckgenommen(let grund) = ergebnis.ablage {
            planung = nil
            (vorbereitung, vorbereitungGeraet, nachEinrichtung) = bisher
            let (uebrige, zusatz) = Self.allgemeineAbtrennen(gefangen, grund: grund)
            for m in uebrige { melden(m.text, m.art) }
            melden("„\(geladen.titel)“ wurde nicht geöffnet, weil sich die Verschlüsselung nicht einschalten "
                   + "ließ\(grund.alsGrund). Auf diesem Mac bleibt alles, wie es war." + zusatz, .warnung)
            return
        }
        // Frage 1 ist beantwortet (E355): Eine Vorbereitung aus ihr ist ersetzt — Frage 2 sagt es (E720) —, sonst
        // gilt sie mit der Übernahme als beantwortet, wenn sie stand (Z-AW1bN-05). Beides zählt „Frage 2 von 4“.
        if bisher.0 != nil {
            verschluesselungsfrage = .ersetzt
        } else if uebernahmeAusFrage1, verschluesselungsfrage == .offen {
            verschluesselungsfrage = .uebernommen
        }
        uebernahmeAusFrage1 = false
        gefangen.removeAll { $0.art == .hinweis && $0.text.hasPrefix("Die Verschlüsselung ist eingeschaltet. Die Ablage ") }
        for m in gefangen { melden(m.text, m.art) }
        sitzplaeneAufraeumen()
        if offenerDialog == .neuePlanung { offenerDialog = nil }
        vorgemerkteMeldungenVerwerfen(datei: url)
        sichern()
        zurLaufendenWoche()
        let verlust = Planungsspeicher.verlusttext(bilanz)
        // Eine Vorbereitung aus Frage 1 ist ersetzt — ihr notierter Wiederherstellungsschlüssel gilt nicht (E719).
        melden("Planung „\(geladen.titel)“ geöffnet. Die Ablage auf diesem Mac ist jetzt verschlüsselt — mit der "
               + "Passphrase und dem Wiederherstellungsschlüssel der Datei."
               + (bisher.0 == nil ? "" : " Der beim Einrichten notierte Wiederherstellungsschlüssel gilt nicht.")
               + (verlust.isEmpty ? "" : verlust + " Die geöffnete Datei selbst bleibt unverändert."),
               verlust.isEmpty ? .hinweis : .warnung)
        enklaveAngleichenNachSitzplanantwort(dateiTresor)
    }

    /// Nach dem Entsperren: die Lesezeichen und den Zielordner aus dem Behälter
    /// neben der Ablage. Gemeldet wird, was vom Gewöhnlichen abweicht — der
    /// erste Start dieser Fassung, ein beschädigter Behälter, ein Fehlschlag —,
    /// nie still.
    private func lesezeichenOeffnen(_ tresor: Tresor) {
        switch zugriff.oeffnen(mit: tresor, stempel: Zeitrechnung.dateistempel()) {
        case .geoeffnet:
            break
        case .angelegt(let anzahl, let zielordner):
            guard anzahl > 0 || zielordner else { return }
            melden("Die Lesezeichen und der Zielordner der Sicherungskopie liegen jetzt versiegelt "
                   + "neben der Ablage — in den Einstellungen steht kein Pfad mehr im Klartext.")
        case .beiseitegelegt(let grund, let rettung, let versiegelt):
            melden("Die Lesezeichen ließen sich nicht öffnen\(grund.alsGrund). Die Lesezeichen liegen jetzt als "
                   + "„\(rettung)“ neben "
                   + "der Ablage. "
                   + (versiegelt == 0 ? "Kein Lesezeichen ist neu versiegelt."
                      : versiegelt == 1 ? "1 Lesezeichen aus dieser Sitzung ist neu versiegelt."
                      : "\(versiegelt) Lesezeichen aus dieser Sitzung sind neu versiegelt.")
                   + " Die App fragt nach den übrigen Ordnern; bitte unter „Einstellungen“ den Zielordner der "
                   + "Sicherungskopie prüfen.", .warnung)
        case .ungesichert(let grund):
            melden("Die Lesezeichen ließen sich nicht versiegeln\(grund.alsGrund). Die Lesezeichen bleiben aber in "
                   + "dieser "
                   + "Sitzung erhalten; die App versucht es beim nächsten Schreiben und beim nächsten Start erneut.",
                   .warnung)
        case .gesperrt(let grund):
            // Kommt die Sperre aus einer neueren Fassung, verspricht kein Satz einen Neustart (H12, E1739; Q2, E1783).
            // Sonst nennt der Satz beide Wege eines späteren Starts: lesen oder beiseitelegen (S3, E1806). In beiden
            // Fällen folgt das Aufheben, das die Sperre sofort beendet (U2, E1816; gemessen).
            melden("Der Behälter der Lesezeichen bleibt unangetastet\(grund.alsGrund). "
                   + (zugriff.sperreAusNeuererFassung
                      ? "Die App öffnet keine Materialien außerhalb ihres Containers und schreibt keine Sicherungskopie."
                      : "Bis die App den Behälter bei einem späteren Start lesen oder beiseitelegen kann, öffnet sie "
                        + "keine Materialien außerhalb ihres Containers und schreibt keine Sicherungskopie.")
                   + " Nach dem Aufheben der Verschlüsselung lassen sich Ordner wieder wählen, aber die App kennt die "
                   + "im Behälter gemerkten Ordner dann nicht mehr.", .warnung)
        }
    }
}
