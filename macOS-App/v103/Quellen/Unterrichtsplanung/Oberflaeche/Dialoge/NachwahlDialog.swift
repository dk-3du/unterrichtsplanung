// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Die Nachwahl: Ordner, die die App bisher benutzt hat, einmal neu wählen. Erklärt ohne Fachsprache, warum — und
/// was ohne die Wahl liegen bleibt. Entstanden für den Wechsel in die App Sandbox; das Blatt kommt aber auch nach einer
/// Übernahme und nach beiseitegelegten Lesezeichen, darum nennt der Wortlaut keinen Anlass (E1575).
struct NachwahlDialog: View {
    @Environment(Planungsspeicher.self) private var speicher

    /// Der Untertitel und der erste Absatz — benannt, damit eine Prüfung den Wortlaut hält (E1575).
    static let unterzeile = "Einmal wählen — die App merkt sich die Wahl"
    static let grund = "Die App darf von sich aus nur ihre eigenen Dateien "
        + "lesen und schreiben; sie greift erst dann auf andere Ordner zu, wenn sie "
        + "diese einmal gezeigt bekommen hat. Das schützt die übrigen Dateien auf dem Mac, falls die App je "
        + "missbraucht würde."

    var body: some View {
        // Unpersönlich (E828, E829).
        Dialograhmen(titel: "Zugriff auf die eigenen Ordner",
                     unterzeile: Self.unterzeile,
                     breite: 660, hoehe: 600, beimSchliessen: { speicher.nachwahlSpaeter() }) {
            Section {
                Text(Self.grund)
                Text("Die bisher verwendeten Ordner bitte noch einmal auswählen. "
                     + "Das Auswahlfenster zeigt den bisherigen Ordner schon an; ein Klick auf „Wählen“ genügt. Auch "
                     + "ein übergeordneter Ordner ist möglich; er gilt dann für alles darin.")
            } header: {
                Text("Warum diese Frage?")
            }

            Section {
                ForEach(speicher.ausstehendeFreigaben) { freigabe in
                    LabeledContent(freigabe.titel) {
                        HStack(spacing: 8) {
                            Text(freigabe.pfad.isEmpty ? "noch keiner gewählt" : Pfade.angezeigt(freigabe.pfad))
                                .font(.callout.monospaced())
                                .foregroundStyle(freigabe.pfad.isEmpty ? .secondary : .primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(Pfade.angezeigt(freigabe.pfad))
                            Button("Wählen …") { speicher.nachwahlWaehlen(freigabe) }
                        }
                    }
                }
                // Gilt allen Ordnerzeilen: als letzte Zeile im Kasten (E1122).
                Erlaeuterung("Ohne die Wahl bleibt der Ordner ungenutzt: Beim Beenden entsteht keine "
                             + "Sicherungskopie, und Materialien darin lassen sich nicht öffnen. Beim "
                             + "nächsten Start fragt die App noch einmal; nach einzelnen Dateien fragt "
                             + "sie beim Öffnen.")
            } header: {
                Text("Ordner")
            }
        } fuss: {
            Button("Später") { speicher.nachwahlSpaeter() }
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 0)
        }
    }
}
