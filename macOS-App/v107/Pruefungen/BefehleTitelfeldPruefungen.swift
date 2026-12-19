// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Testing

@testable import Unterrichtsplanung

/// Wem ⌘A, ⌘C, ⌘X, ⌘V und ⌫ gelten (N105-01, E2120): dem Text, sobald ein Textfeld die Schreibmarke hat, auch bevor etwas
/// getippt ist. Am echten Fenster misst es `--widerruftest`.
@Suite("Befehle im Titelfeld")
@MainActor
struct BefehleTitelfeldPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    @Test("Hat ein Textfeld die Schreibmarke, gelten die Tastenkürzel dem Text, auch vor dem ersten getippten Zeichen (N105-01)")
    func titelfeld() {
        let s = Planungsspeicher()
        #expect(!s.schreibstelleAktiv, "Vorbedingung: kein Blatt, kein Suchfeld, nichts getippt")
        #expect(Befehle.schreibt(s, ersthelfer: NSTextView()), "der Feldeditor hat die Schreibmarke")
    }

    @Test("Ohne Textfeld gelten die Tastenkürzel wie bisher dem Raster, an einem Blatt, im Suchfeld und beim Tippen dem Text (N105-01)")
    func wieBisher() {
        let s = Planungsspeicher()
        for ersthelfer in [nil, NSView(), NSWindow()] as [NSResponder?] {
            #expect(!Befehle.schreibt(s, ersthelfer: ersthelfer), "im Raster")
            s.suchfeldAktiv = true
            #expect(Befehle.schreibt(s, ersthelfer: ersthelfer), "im Suchfeld")
            s.suchfeldAktiv = false
            s.textfeldAktiv = true
            #expect(Befehle.schreibt(s, ersthelfer: ersthelfer), "beim Tippen")
            s.textfeldAktiv = false
            s.offenerDialog = .hilfe
            #expect(Befehle.schreibt(s, ersthelfer: ersthelfer), "an einem Blatt")
            s.offenerDialog = nil
        }
    }
}
