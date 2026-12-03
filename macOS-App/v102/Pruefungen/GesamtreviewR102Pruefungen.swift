// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// ── Texte mit Namen aus der Ablage oder aus einer Wahl des Nutzers (Gesamtreview zu 2.9.6) ──────────────
// Vier Sätze nannten einen Namen oder einen Grund roh: zwei der Nachwahl (R102-W2-01), die Restbilanz der
// Rettungskopien (R102-W1-07) und der Satz zu einem bewahrten Behälter der Lesezeichen. Jeder zeigt ihn jetzt über
// `Pfade.angezeigt`; im Modell und auf der Platte bleibt der Name roh.

@Suite("Gesamtreview 2.9.6: Vier Sätze nennen Namen und Gründe ohne Steuer- und Bidi-Zeichen (R102-W2-01, R102-W1-07)")
@MainActor
struct GesamtreviewR102Pruefungen {

    /// Das Umkehrzeichen (U+202E): Dahinter erscheint „fdp.exe“ in der Anzeige als „exe.pdf“.
    private static let umkehr = "\u{202E}"

    @Test("Nachwahl: Der Text des Auswahldialogs nennt den Ordner ohne Umkehrzeichen; ohne Pfad fragt er nach dem Ordner der Sicherungskopie")
    func nachwahlTitel() {
        let titel = Planungsspeicher.nachwahlTitel("/Unterricht/aufgaben_\(Self.umkehr)fdp.exe")
        #expect(titel == "Zugriff erlauben: „aufgaben_fdp.exe“ wählen — oder einen Ordner darüber; er gilt dann für alles darin",
                "\(titel.unicodeScalars.map(\.value))")
        #expect(Planungsspeicher.nachwahlTitel("") == "Ordner für die Sicherungskopie wählen")
    }

    @Test("Nachwahl: Die Warnung zu einem Ordner, der den Basisordner nicht enthält, nennt ihn ohne Umkehrzeichen")
    func nachwahlWarnung() {
        let warnung = Planungsspeicher.nachwahlOhneBasisordner("/Volumes/Stick/aufgaben_\(Self.umkehr)fdp.exe")
        #expect(warnung == "„aufgaben_fdp.exe“ enthält den Basisordner nicht — die Materialien darin bleiben unerreichbar, bis er selbst oder ein Ordner darüber gewählt ist.",
                "\(warnung.unicodeScalars.map(\.value))")
    }

    @Test("Rettungskopien: Die Restbilanz nach „Versiegeln“ nennt Namen und Grund ohne Umkehrzeichen — die Form bleibt")
    func restbilanz() {
        let bilanz = Ablage.Nebendateienbilanz(umgestellt: [], uebrig: [
            .init(name: "planung-beschaedigt_\(Self.umkehr)fdp.exe", grund: "nicht mehr da"),
            .init(name: "sitzplaene-unerwartet-2026.json", grund: "ge\(Self.umkehr)sperrt"),
        ])
        let text = Planungsspeicher.rettungskopienUebrigText(bilanz)
        #expect(text == "2 Rettungskopien ließen sich nicht versiegeln: planung-beschaedigt_fdp.exe (nicht mehr da), sitzplaene-unerwartet-2026.json (gesperrt).",
                "\(text.unicodeScalars.map(\.value))")
    }

    @Test("Lesezeichen: Der Satz zu einem bewahrten Behälter nennt den Grund ohne Umkehrzeichen")
    func lesezeichensatz() {
        let text = Planungsspeicher.lesezeichenBewahrtText(grund: "Behälter mit Inhalt „les\(Self.umkehr)ezeichen“",
                                                         fremd: false, rettung: "lesezeichen-beschaedigt-2026.json")
        #expect(text == "Der bisherige Behälter der Lesezeichen ließ sich nicht lesen (Behälter mit Inhalt „lesezeichen“) und liegt als „lesezeichen-beschaedigt-2026.json“ neben der Planung. Die App fragt neu nach den Ordnern, die darin gemerkt waren.",
                "\(text.unicodeScalars.map(\.value))")
    }
}
