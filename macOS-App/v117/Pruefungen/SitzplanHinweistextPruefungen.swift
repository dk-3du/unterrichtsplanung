// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Testing

@testable import Unterrichtsplanung

@Suite("Sitzplan: Der Text hinter dem ⓘ nennt den Weg mit der Tastatur (E2475)")
struct SitzplanHinweistextPruefungen {
    @Test("E2475: Das ⓘ nennt ⇥, ⌃⏎ und ⌃⇥")
    func nenntDenWeg() {
        let text = Sitzplanbedienung.text
        #expect(text.contains("öffnet das Menü. Mit der Tastatur wählt ⇥ den nächsten Tisch an, ⌃⏎ öffnet sein Menü. ⌃⇥ führt weiter "
                              + "zu den Knöpfen, wenn die Tastaturnavigation von macOS an ist. Doppelklick oder ⌥⏎ benennt um"))
        #expect(!text.contains("des angewählten Tisches"), "der alte Satz ist fort")
    }
}
