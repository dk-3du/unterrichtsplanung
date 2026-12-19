// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Testing

@testable import Unterrichtsplanung

@Suite("Blatt „Verschlüsselung“: Erinnerung ans Übertragen (R97-04, E1309)")
@MainActor
struct UebertragenErinnerungPruefungen {

    @Test("Erinnerung vor dem Einschalten und vor dem Aufheben (R97-04, E1309, Wortlaute E1317, seit 2.9.7 nach W8-55)")
    func erinnerungen() {
        #expect(Passphrasenwahl.erinnerungEinrichten == "Haken und Kommentare aus der Web App bitte vorher übertragen: "
                + "Nach dem Einschalten übernimmt die App keinen unverschlüsselten Stand der Web App mehr.")
        #expect(VerschluesselungDialog.erinnerungAufheben == "Haken und Kommentare aus der Web App bitte vorher "
                + "übertragen: Nach dem Aufheben übernimmt die App keinen verschlüsselten Stand der Web App mehr.")
    }

    @Test("Erinnerung auch vor „Schlüssel erneuern“ (R97-E1, E1322, seit 2.9.7 nach W8-55 und R13)")
    func erinnerungErneuern() {
        #expect(Passphrasenwahl.erinnerung(erneuern: false) == Passphrasenwahl.erinnerungEinrichten)
        #expect(Passphrasenwahl.erinnerung(erneuern: true) == "Haken und Kommentare aus der Web App bitte vorher "
                + "übertragen: Nach dem Erneuern übernimmt die App keinen Stand der Web App mehr, der mit dem alten "
                + "Schlüssel versiegelt ist.")
    }
}
