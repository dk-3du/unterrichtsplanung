// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// E1575: Das Blatt kommt nach dem Wechsel in die App Sandbox, nach einer Übernahme und nach beiseitegelegten
/// Lesezeichen — der Wortlaut nennt darum keinen Anlass.
@Suite("Blatt der Nachwahl: Der Wortlaut nennt keinen Anlass (E1575)")
@MainActor
struct NachwahlWortlautPruefungen {
    @Test("Untertitel und erster Absatz des Blatts, wie entschieden")
    func wortlaut() {
        #expect(NachwahlDialog.unterzeile == "Einmal wählen — die App merkt sich die Wahl")
        #expect(NachwahlDialog.grund
                == "Die App darf von sich aus nur ihre eigenen Dateien lesen und schreiben; sie greift erst dann auf andere "
                   + "Ordner zu, wenn sie diese einmal gezeigt bekommen hat. Das schützt die übrigen Dateien auf dem Mac, falls "
                   + "die App je missbraucht würde.")
    }
}
