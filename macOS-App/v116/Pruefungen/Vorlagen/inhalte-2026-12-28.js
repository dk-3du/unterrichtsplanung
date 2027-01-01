/* =========================================================
   INHALTE DES CONTENT-GRIDS
   ---------------------------------------------------------
   Felder je Bereich:
     titel        – Name des Bereichs
     kurz         – freiwillig: kürzerer Name für die Bereichsleiste;
                    fehlt das Feld, steht dort der volle Titel
     zeichen      – freiwillig: Zeichen vor dem Namen in der Leiste
                    (gespraech, puzzle, laub, kolben, laptop,
                    globus, gruppe, drucker-3d); weitere kommen als
                    Klasse „z-…“ in styles.css dazu. Fehlt das Feld,
                    steht dort ein neutrales Blatt
     beschreibung – kurze Unterzeile des Bereichs
     kacheln      – die Materialien des Bereichs

   Felder je Kachel:
     titel        – Überschrift der Kachel
     fokus        – true: Die Kachel erscheint zusätzlich im Bereich
                    „Im Fokus“, der beim Aufrufen der Startseite
                    gezeigt wird (höchstens 8 Kacheln, in der
                    Reihenfolge dieser Datei). Fehlt das Feld oder
                    steht dort false, erscheint sie nur in ihrem
                    Abschnitt und unter „Alle“.
     beschreibung – kurzer Beschreibungstext (1–2 Sätze oder Stichworte)
     meta         – kleine Zusatzinfo (Fach · X. Lernjahr / Klasse X)
     schlagworte  – Suchbegriffe für die Schlagwortsuche der Startseite
                    (mind. 5 je Kachel: 2 aus den Meta-Angaben sowie
                    mind. 3 weitere basierend auf Titel und Beschreibung)
     lizenz       – Lizenzangabe des Materials (z. B. CC BY-SA 4.0);
                    wird als eigene Zeile unter der Beschreibung angezeigt
     link         – Pfad oder URL zum Lernmaterial
     download     – Pfad zum Zip-Archiv der Offline-Variante (gleicher
                    Ordner, Namenszusatz "_offline"); nur bei lokalen
                    HTML-Materialien vorhanden und Grundlage für den
                    Knopf „Download“ an der Kachel
     qr           – Pfad zur zugehörigen QR-Code-Grafik (PNG, 1024×1024 px,
                    lokal abgelegt im selben Unterordner wie das Lern-
                    material – auch bei externen/link-Zielen und
                    .zip-Downloads); wird erst beim Öffnen des Overlays
                    geladen
     qrMin        – Pfad zur Miniatur derselben Grafik (…_64px.png,
                    64×64 px) für den kleinen QR-Button der Kachel
   ========================================================= */
const KATEGORIEN = [
  {
    titel: "AIS.chat",
    zeichen: "gespraech",
    beschreibung: "Assistenten und Lernszenarien",
    kacheln: [
      {
        titel: "Assistent zum Erstellen von Konfigurationen für AIS.chat (externer Link)",
        beschreibung: "KI-assistiertes Erstellen fertiger, copy-paste-fähiger Konfigurationen für AIS.chat (Lernszenarien, Dialogpartner und Assistenten; Version vom 06.11.2026)",
        meta: "AIS.chat · alle Lernjahre",
        schlagworte: ["AIS.chat", "alle Lernjahre", "Assistent", "KI", "Lernszenarien", "Dialogpartner", "Konfiguration"],
        lizenz: "CC BY-SA 4.0",
        link: "https://app.ais-chat.schule/assistants/742d65a9-8d62-471a-80b5-54047643d973",
        download: "",
        qr: "aischat/assistent_konfiguration_aischat.png",
        qrMin: "aischat/assistent_konfiguration_aischat_64px.png"
      },
      {
        titel: "Lernfeld 3: Erweiterung zur Umsetzung eines individuellen Projektes (Download)",
        beschreibung: "Projektplan und -tagebuch, Feedbackbögen sowie AIS.chat-Lernszenario und Blockübersicht für ein individuelles Projekt in Scratch (Version vom 21.11.2026)",
        meta: "Digitale Welt · 1./2. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1./2. Lernjahr", "Lernfeld 3", "Programmierung", "Scratch", "Visual Coding", "Blockprogrammierung", "AIS.chat"],
        lizenz: "CC BY-SA 4.0",
        link: "dw/scratch_projekt.zip",
        download: "dw/scratch_projekt.zip",
        qr: "dw/scratch_projekt.png",
        qrMin: "dw/scratch_projekt_64px.png"
      },
      {
        titel: "Lernplakatassistent: Mein Lieblingssäugetier (externer Link + Download)",
        fokus: true,
        beschreibung: "Lernszenario zur Unterstützung beim Strukturieren und Organisieren der Partner-/Teamarbeit am Lernplakat im Fach Biologie, Gymnasium, inkl. umfangreichem Materialpaket hinter dem Download-Button (Version vom 06.11.2026)",
        meta: "AIS.chat · 1. Lernjahr",
        schlagworte: ["AIS.chat", "Biologie", "1. Lernjahr", "Gymnasium", "Lernszenario", "KI", "Lernplakat", "Unterstützung", "Kollaboration", "Strukturieren", "Organisieren", "Skill", "Claude Code"],
        lizenz: "CC BY-SA 4.0",
        link: "https://app.ais-chat.schule/learning-scenarios/24141a5b-16c1-40d7-b644-149e7316bf08",
        download: "aischat/lernszenario_lernplakatassistent_saeugetiere.zip",
        qr: "aischat/lernszenario_lernplakatassistent_saeugetiere.png",
        qrMin: "aischat/lernszenario_lernplakatassistent_saeugetiere_64px.png"
      },
      {
        titel: "Lernplakatassistent: Mein liebstes Haus- oder Nutztier (externer Link + Download)",
        beschreibung: "Lernszenario zur Unterstützung beim Strukturieren und Organisieren der Partner-/Teamarbeit am Lernplakat im Fach Biologie, Förderstufe bzw. Haupt- & Realschule, inkl. umfangreichem Materialpaket hinter dem Download-Button (Version vom 06.11.2026)",
        meta: "AIS.chat · 1. Lernjahr",
        schlagworte: ["AIS.chat", "Biologie", "1. Lernjahr", "Förderstufe", "Hauptschule", "Realschule", "Lernszenario", "KI", "Lernplakat", "Unterstützung", "Kollaboration", "Strukturieren", "Organisieren", "Skill", "Claude Code"],
        lizenz: "CC BY-SA 4.0",
        link: "https://app.ais-chat.schule/learning-scenarios/d48ba053-31f8-4156-9ed8-9319b078decf",
        download: "aischat/lernszenario_lernplakatassistent_haus-_nutztiere.zip",
        qr: "aischat/lernszenario_lernplakatassistent_haus-_nutztiere.png",
        qrMin: "aischat/lernszenario_lernplakatassistent_haus-_nutztiere_64px.png"
      },
      {
        titel: "Podcastwerkstatt: Küste und Meer (externer Link + Download)",
        beschreibung: "Lernszenario zur Unterstützung bei der Erstellung eines Podcasts in Partner-/Teamarbeit im Fach Geographie, inkl. umfangreichem Materialpaket hinter dem Download-Button (Version vom 07.11.2026)",
        meta: "AIS.chat · 1./2. Lernjahr",
        schlagworte: ["AIS.chat", "Geographie", "1. Lernjahr", "2. Lernjahr", "Lernszenario", "KI", "Podcast", "Unterstützung", "Kollaboration", "Skill", "Claude Code"],
        lizenz: "CC BY-SA 4.0",
        link: "https://app.ais-chat.schule/learning-scenarios/1351e131-57f7-4c75-858e-f6e2262485e5",
        download: "aischat/lernszenario_podcastwerkstatt.zip",
        qr: "aischat/lernszenario_podcastwerkstatt.png",
        qrMin: "aischat/lernszenario_podcastwerkstatt_64px.png"
      }
    ]
  },
  {
    titel: "Allgemein",
    zeichen: "puzzle",
    beschreibung: "Interaktive Lernmaterialien, Tools und Skills (KI)",
    kacheln: [
      {
        titel: "Unterrichtsplanung-App (externer Link)",
        fokus: true,
        beschreibung: "Native, kompakte macOS-App zur Unterrichts- und Vorhabenplanung, zum Kuratieren von Lehr- und Lernmaterialien sowie zur Verwaltung von Klassen und Kursen mit Fokus auf Datensicherheit (ab macOS 26, Mac mit M-Prozessor) inkl. optionaler Web App",
        meta: "allgemein · alle Lernjahre",
        schlagworte: ["Unterrichtsplanung", "Vorbereitung", "Nachbereitung", "Planen", "Kuratieren", "alle Lernjahre", "macOS", "Datensicherheit"],
        lizenz: "GPL-3.0-or-later & AGPL-3.0-or-later",
        link: "https://github.com/dk-3du/unterrichtsplanung",
        download: "https://github.com/dk-3du/unterrichtsplanung/releases",
        qr: "allgemein/unterrichtsplanung-app.png",
        qrMin: "allgemein/unterrichtsplanung-app_64px.png"
      },
      {
        titel: "Claude-Skill zum Erstellen interaktiver Lernumgebungen (Download)",
        fokus: true,
        beschreibung: "methodisch-didaktisch und technisch optimierter KI-Skill (learning-artifacts-builder), inkl. gestufter Hilfen, Selbstcheck und Wahlaufgaben, optimiert für Opus 5.6 (lab-o5) via Claude Code (Version vom 24.12.2026)",
        meta: "allgemein · alle Lernjahre",
        schlagworte: ["allgemein", "alle Lernjahre", "lab", "Skill", "KI", "Lernumgebung", "Claude Code", "Opus 5", "interaktiv", "gestufte Hilfen", "Selbstcheck", "Wahlaufgaben"],
        lizenz: "CC BY-SA 4.0",
        link: "skills/lab-o5.zip",
        download: "skills/lab-o5.zip",
        qr: "skills/lab-o5.png",
        qrMin: "skills/lab-o5_64px.png"
      },
      {
        titel: "Claude-Skill zum Erstellen interaktiver Lernumgebungen (Download)",
        beschreibung: "methodisch-didaktisch und technisch optimierter KI-Skill (learning-artifacts-builder), inkl. gestufter Hilfen, Selbstcheck und Wahlaufgaben, optimiert für Fable 5.2 (lab-f5) via Claude Code (Version vom 24.12.2026)",
        meta: "allgemein · alle Lernjahre",
        schlagworte: ["allgemein", "alle Lernjahre", "lab", "Skill", "KI", "Lernumgebung", "Claude Code", "Fable 5", "interaktiv", "gestufte Hilfen", "Selbstcheck", "Wahlaufgaben"],
        lizenz: "CC BY-SA 4.0",
        link: "skills/lab-f5.zip",
        download: "skills/lab-f5.zip",
        qr: "skills/lab-f5.png",
        qrMin: "skills/lab-f5_64px.png"
      },
      {
        titel: "Claude-Skill zum Erstellen interaktiver 3D-Lernwelten (Download)",
        fokus: true,
        beschreibung: "methodisch-didaktisch und technisch optimierter KI-Skill (learning-artifacts-builder-threejs), realisiert mittels three.js (r188), inkl. gestufter Hilfen, Selbstcheck und Wahlaufgabe sowie Arbeits- und Lösungsblatterstellung (PDF), optimiert für Opus 5.6 (lab-threejs-o5) via Claude Code (Version vom 28.12.2026)",
        meta: "allgemein · alle Lernjahre",
        schlagworte: ["allgemein", "alle Lernjahre", "lab", "lab-threejs", "Skill", "KI", "Lernwelt", "3D", "three.js", "Claude Code", "Opus 5", "interaktiv", "gestufte Hilfen", "Selbstcheck", "Wahlaufgaben"],
        lizenz: "CC BY-SA 4.0",
        link: "skills/lab-threejs-o5.zip",
        download: "skills/lab-threejs-o5.zip",
        qr: "skills/lab-threejs-o5.png",
        qrMin: "skills/lab-threejs-o5_64px.png"
      },
      {
        titel: "Claude-Skill zum Erstellen interaktiver 3D-Lernwelten (Download)",
        beschreibung: "methodisch-didaktisch und technisch optimierter KI-Skill (learning-artifacts-builder-threejs), realisiert mittels three.js (r188), inkl. gestufter Hilfen, Selbstcheck und Wahlaufgabe sowie Arbeits- und Lösungsblatterstellung (PDF), optimiert für Fable 5.2 (lab-threejs-f5) via Claude Code (Version vom 28.12.2026)",
        meta: "allgemein · alle Lernjahre",
        schlagworte: ["allgemein", "alle Lernjahre", "lab", "lab-threejs", "Skill", "KI", "Lernwelt", "3D", "three.js", "Claude Code", "Fable 5", "interaktiv", "gestufte Hilfen", "Selbstcheck", "Wahlaufgaben"],
        lizenz: "CC BY-SA 4.0",
        link: "skills/lab-threejs-f5.zip",
        download: "skills/lab-threejs-f5.zip",
        qr: "skills/lab-threejs-f5.png",
        qrMin: "skills/lab-threejs-f5_64px.png"
      },
      {
        titel: "Claude-Skill zum Erstellen von Konfigurationen für AIS.chat (Download)",
        beschreibung: "KI-assistiertes Erstellen fertiger, copy-paste-fähiger Konfigurationen für AIS.chat (Lernszenarien, Dialogpartner und Assistenten; optimiert für Claude, Version vom 06.11.2026)",
        meta: "AIS.chat · alle Lernjahre",
        schlagworte: ["AIS.chat", "alle Lernjahre", "Assistent", "Claude", "Lernszenarien", "Dialogpartner", "Konfiguration"],
        lizenz: "CC BY-SA 4.0",
        link: "skills/aischat-builder.zip",
        download: "skills/aischat-builder.zip",
        qr: "skills/aischat-builder.png",
        qrMin: "skills/aischat-builder_64px.png"
      },
      {
        titel: "Pinnwand zur Projektplanung",
        beschreibung: "Vielseitig einsatzbare und leichtgewichtige digitale Pinnwand zur Projektplanung mit Anschlussmöglichkeit zur Weiterarbeit mit KI-Unterstützung (Version vom 27.12.2026)",
        meta: "allgemein · alle Lernjahre",
        schlagworte: ["allgemein", "alle Lernjahre", "Projektplanung", "Pinnwand"],
        lizenz: "AGPL-3.0-or-later",
        link: "allgemein/pinnwand.html",
        download: "allgemein/pinnwand_offline.zip",
        qr: "allgemein/pinnwand.png",
        qrMin: "allgemein/pinnwand_64px.png"
      },
      {
        titel: "QR-Code-Generator",
        beschreibung: "Einfaches Webtool zur schnellen, datensparsamen Erzeugung von QR-Codes (Version vom 21.09.2026)",
        meta: "allgemein · alle Lernjahre",
        schlagworte: ["allgemein", "alle Lernjahre", "QR-Code", "Generator", "Webtool", "teilen"],
        lizenz: "AGPL-3.0-or-later",
        link: "allgemein/qrcodegenerator.html",
        download: "allgemein/qrcodegenerator_offline.zip",
        qr: "allgemein/qrcodegenerator.png",
        qrMin: "allgemein/qrcodegenerator_64px.png"
      },
      {
        titel: "KomPo7-Beobachtungstool (externer Link)",
        beschreibung: "Hilfsmittel zur strukturierten Beobachtungsdokumentation zur späteren Übertragung in das Eingaberaster der zugehörigen App",
        meta: "Berufsorientierung · Klasse 7",
        schlagworte: ["Berufsorientierung", "Klasse 7", "KomPo7", "Beobachtung", "Dokumentation", "Kompetenzfeststellung"],
        lizenz: "AGPL-3.0-or-later",
        link: "https://lbs-50.de/kompo7/",
        download: "allgemein/kompo7-beobachtungstool_offline.zip",
        qr: "allgemein/kompo7-beobachtungstool.png",
        qrMin: "allgemein/kompo7-beobachtungstool_64px.png"
      }
    ]
  },
  {
    titel: "Biologie",
    zeichen: "laub",
    beschreibung: "Interaktive Lernumgebungen und Spiele",
    kacheln: [
      {
        titel: "Lernplakatassistent: Mein Lieblingssäugetier (externer Link + Download)",
        beschreibung: "Lernszenario zur Unterstützung beim Strukturieren und Organisieren der Partner-/Teamarbeit am Lernplakat im Fach Biologie, Gymnasium, inkl. umfangreichem Materialpaket hinter dem Download-Button (Version vom 06.11.2026)",
        meta: "Biologie · 1. Lernjahr",
        schlagworte: ["AIS.chat", "Biologie", "1. Lernjahr", "Gymnasium", "Lernszenario", "KI", "Lernplakat", "Unterstützung", "Kollaboration", "Strukturieren", "Organisieren", "Skill", "Claude Code"],
        lizenz: "CC BY-SA 4.0",
        link: "https://app.ais-chat.schule/learning-scenarios/24141a5b-16c1-40d7-b644-149e7316bf08",
        download: "aischat/lernszenario_lernplakatassistent_saeugetiere.zip",
        qr: "aischat/lernszenario_lernplakatassistent_saeugetiere.png",
        qrMin: "aischat/lernszenario_lernplakatassistent_saeugetiere_64px.png"
      },
      {
        titel: "Lernplakatassistent: Mein liebstes Haus- oder Nutztier (externer Link + Download)",
        beschreibung: "Lernszenario zur Unterstützung beim Strukturieren und Organisieren der Partner-/Teamarbeit am Lernplakat im Fach Biologie, Förderstufe bzw. Haupt- & Realschule, inkl. umfangreichem Materialpaket hinter dem Download-Button (Version vom 06.11.2026)",
        meta: "Biologie · 1. Lernjahr",
        schlagworte: ["AIS.chat", "Biologie", "1. Lernjahr", "Förderstufe", "Hauptschule", "Realschule", "Lernszenario", "KI", "Lernplakat", "Unterstützung", "Kollaboration", "Strukturieren", "Organisieren", "Skill", "Claude Code"],
        lizenz: "CC BY-SA 4.0",
        link: "https://app.ais-chat.schule/learning-scenarios/d48ba053-31f8-4156-9ed8-9319b078decf",
        download: "aischat/lernszenario_lernplakatassistent_haus-_nutztiere.zip",
        qr: "aischat/lernszenario_lernplakatassistent_haus-_nutztiere.png",
        qrMin: "aischat/lernszenario_lernplakatassistent_haus-_nutztiere_64px.png"
      },
      {
        titel: "Team-Quiz: Die Magische Wand (Kuh und Milch)",
        beschreibung: "Quiz für zwei Teams rund um Milchkuh, Kalb und Milch – mit Podcast zum Einstieg und Ergebnisübersicht am Spielende (Version vom 24.12.2026)",
        meta: "Biologie · 1. Lernjahr",
        schlagworte: ["Biologie", "1. Lernjahr", "Podcast", "Quiz", "Magische Wand", "Spiel", "Kuhmilch", "Nutztiere"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "biologie/kuhmilch_magische_wand/kuhmilch_magische_wand.html",
        download: "biologie/kuhmilch_magische_wand/kuhmilch_magische_wand_offline.zip",
        qr: "biologie/kuhmilch_magische_wand/kuhmilch_magische_wand.png",
        qrMin: "biologie/kuhmilch_magische_wand/kuhmilch_magische_wand_64px.png"
      }
    ]
  },
  {
    titel: "Chemie",
    zeichen: "kolben",
    beschreibung: "Interaktive Lernumgebungen und Spiele",
    kacheln: [
      {
        titel: "Memory: GHS-Symbole",
        beschreibung: "Erlernen und Einüben der GHS-Symbole mit deren Bedeutungen (Version vom 24.12.2026)",
        meta: "Chemie · ab 1. Lernjahr",
        schlagworte: ["Chemie", "1. Lernjahr", "GHS", "Gefahrstoffe", "Memory", "Spiel", "Sicherheit"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "chemie/ghs-memory.html",
        download: "chemie/ghs-memory_offline.zip",
        qr: "chemie/ghs-memory.png",
        qrMin: "chemie/ghs-memory_64px.png"
      },
      {
        titel: "Lernumgebung: Dichte",
        beschreibung: "Digitales Erforschen der Stoffeigenschaft Dichte auf Stoff- und Teilchenebene (Version vom 24.12.2026)",
        meta: "Chemie · 1. Lernjahr",
        schlagworte: ["Chemie", "1. Lernjahr", "Dichte", "Stoffeigenschaft", "Teilchenebene", "Lernumgebung"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "chemie/dichte.html",
        download: "chemie/dichte_offline.zip",
        qr: "chemie/dichte.png",
        qrMin: "chemie/dichte_64px.png"
      },
      {
        titel: "3D-Lernwelt: Die Dichte von Stoffen",
        beschreibung: "Virtueller Labortisch mit Waage, Überlaufgefäß und Messzylinder · Probekörper wiegen und eintauchen, Masse und Volumen bestimmen, Dichte berechnen, Schwimmen und Sinken vorhersagen, unbekannten Stoff bestimmen · inkl. Materialpaket (Version vom 24.12.2026)",
        meta: "Chemie · 1. Lernjahr",
        schlagworte: ["Chemie", "1. Lernjahr", "Dichte", "Stoffeigenschaft", "Masse", "Volumen", "3D", "Lernwelt", "virtuelles Labor"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "chemie/dichte_von_stoffen.html",
        download: "chemie/dichte_von_stoffen_offline.zip",
        qr: "chemie/dichte_von_stoffen.png",
        qrMin: "chemie/dichte_von_stoffen_64px.png"
      },
      {
        titel: "3D-Lernwelt: Hochofenprozess mit Winderhitzern und Gasreinigung",
        fokus: true,
        beschreibung: "Dreh- und zoombares 3D-Modell eines Hochofens mit Winderhitzern und Gasreinigung · Aufbau erkunden, Arbeitsweise verfolgen, Verbrennungs- und Reduktionszone mit Reaktionsschemata und Symbolgleichungen deuten · inkl. Materialpaket (Version vom 24.12.2026)",
        meta: "Chemie · 2. Lernjahr",
        schlagworte: ["Chemie", "2. Lernjahr", "Hochofen", "Hochofenprozess", "Industrie", "Eisen", "Redoxreaktion", "Redoxchemie", "Sauerstoffübertragung", "3D", "Lernwelt"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "chemie/hochofenprozess_mit_winderhitzer_und_gasreinigung.html",
        download: "chemie/hochofenprozess_mit_winderhitzer_und_gasreinigung_offline.zip",
        qr: "chemie/hochofenprozess_mit_winderhitzer_und_gasreinigung.png",
        qrMin: "chemie/hochofenprozess_mit_winderhitzer_und_gasreinigung_64px.png"
      },
      {
        titel: "3D-Lernwelt: Thermitverfahren",
        beschreibung: "Dreh- und zoombares 3D-Modell einer Gleisbaustelle · Tiegel und Gießform erkunden, Vorhersagen treffen, Schweißung verfolgen, Thermitreaktion als Sauerstoffübertragung mit Reaktionsschema und Formelgleichung deuten · inkl. Materialpaket (Version vom 24.12.2026)",
        meta: "Chemie · 2. Lernjahr",
        schlagworte: ["Chemie", "2. Lernjahr", "Thermitverfahren", "Thermitreaktion", "Aluminothermie", "Schienenschweißen", "Affinitätsreihe", "Redoxreaktion", "Sauerstoffübertragung", "3D", "Lernwelt"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "chemie/thermitverfahren.html",
        download: "chemie/thermitverfahren_offline.zip",
        qr: "chemie/thermitverfahren.png",
        qrMin: "chemie/thermitverfahren_64px.png"
      },
      {
        titel: "3D-Lernwelt: Analyse von Wasser",
        beschreibung: "Virtuelles Labor mit dem Hofmannschen Wasserzersetzungsapparat · Aufbau erkunden, Elektrolyse durchführen, Gasvolumen ablesen, Knallgas- und Glimmspanprobe, Deutung mit dem Teilchenmodell · inkl. Materialpaket (Version vom 24.12.2026)",
        meta: "Chemie · 2. Lernjahr",
        schlagworte: ["Chemie", "2. Lernjahr", "Wasser", "Analyse", "Elektrolyse", "Hofmannscher Wasserzersetzungsapparat", "Knallgasprobe", "Glimmspanprobe", "Teilchenmodell", "3D", "Lernwelt", "virtuelles Labor"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "chemie/analyse_von_wasser.html",
        download: "chemie/analyse_von_wasser_offline.zip",
        qr: "chemie/analyse_von_wasser.png",
        qrMin: "chemie/analyse_von_wasser_64px.png"
      }
    ]
  },
  {
    titel: "Digitale Welt / Informatische Grundbildung",
    kurz: "Digitale Welt",
    zeichen: "laptop",
    beschreibung: "Interaktive Lernumgebungen sowie Zusatzmaterialien und Tools zu den Lernfeldern 1 bis 4 (Digitale Welt, Hessen) – alle zuletzt aktualisiert am 24.12.2026",
    kacheln: [
      {
        titel: "Einstieg in die Digitale Welt (Inhaltsübersicht)",
        fokus: true,
        beschreibung: "Übersicht aller Interaktionen der Lernumgebungen sowie Zusatzmaterialien und Tools",
        meta: "Digitale Welt · 1./2. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1./2. Lernjahr", "Inhaltsübersicht", "Überblick", "Lernfelder", "Informatik"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "dw/inhaltsuebersicht.html",
        download: "dw/inhaltsuebersicht_offline.zip",
        qr: "dw/inhaltsuebersicht.png",
        qrMin: "dw/inhaltsuebersicht_64px.png"
      },
      {
        titel: "Lernfeld 1: Computer überall",
        beschreibung: "Aufbau eines Computers · EVA(S)-Prinzip · Robotik · Smartphones",
        meta: "Digitale Welt · 1. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1. Lernjahr", "Lernfeld 1", "Computer", "EVA-Prinzip", "Robotik", "Smartphone"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "dw/lernfeld_1_computer_ueberall.html",
        download: "dw/lernfeld_1_computer_ueberall_offline.zip",
        qr: "dw/lernfeld_1_computer_ueberall.png",
        qrMin: "dw/lernfeld_1_computer_ueberall_64px.png"
      },
      {
        titel: "Lernfeld 2: Informationen und Daten",
        beschreibung: "Binärsystem · Textrepräsentation · Bunte Pixel",
        meta: "Digitale Welt · 1. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1. Lernjahr", "Lernfeld 2", "Informationen", "Daten", "Binärsystem", "Pixel"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "dw/lernfeld_2_informationen_und_daten.html",
        download: "dw/lernfeld_2_informationen_und_daten_offline.zip",
        qr: "dw/lernfeld_2_informationen_und_daten.png",
        qrMin: "dw/lernfeld_2_informationen_und_daten_64px.png"
      },
      {
        titel: "Lernfeld 3: Grundlagen der Programmierung",
        beschreibung: "Algorithmen · Bedingungen & Variablen · Wiederholungen · Spielprojekt",
        meta: "Digitale Welt · 1./2. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1./2. Lernjahr", "Lernfeld 3", "Programmierung", "Algorithmen", "Variablen", "Wiederholungen", "Scratch", "Visual Coding", "Blockprogrammierung"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "dw/lernfeld_3_grundlagen_der_programmierung.html",
        download: "dw/lernfeld_3_grundlagen_der_programmierung_offline.zip",
        qr: "dw/lernfeld_3_grundlagen_der_programmierung.png",
        qrMin: "dw/lernfeld_3_grundlagen_der_programmierung_64px.png"
      },
      {
        titel: "Lernfeld 3: Erweiterung zur Umsetzung eines individuellen Projektes (Download)",
        beschreibung: "Projektplan und -tagebuch, Feedbackbögen sowie AIS.chat-Lernszenario und Blockübersicht für ein individuelles Projekt in Scratch",
        meta: "Digitale Welt · 1./2. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1./2. Lernjahr", "Lernfeld 3", "Programmierung", "Scratch", "Visual Coding", "Blockprogrammierung", "AIS.chat"],
        lizenz: "CC BY-SA 4.0",
        link: "dw/scratch_projekt.zip",
        download: "dw/scratch_projekt.zip",
        qr: "dw/scratch_projekt.png",
        qrMin: "dw/scratch_projekt_64px.png"
      },
      {
        titel: "Lernfeld 3: Verschmelzen von Scratch-Projektdateien",
        beschreibung: "Webtool zum Verschmelzen von zwei sb3-Dateien für die Teamarbeit an einem gemeinsamen Scratch-Projekt",
        meta: "Digitale Welt · 1./2. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1./2. Lernjahr", "Lernfeld 3", "Programmierung", "Scratch", "Visual Coding", "Blockprogrammierung"],
        lizenz: "AGPL-3.0-or-later",
        link: "dw/scratch-sb3-merger.html",
        download: "dw/scratch-sb3-merger_offline.zip",
        qr: "dw/scratch-sb3-merger.png",
        qrMin: "dw/scratch-sb3-merger_64px.png"
      },
      {
        titel: "Lernfeld 4: Vernetzung",
        beschreibung: "Internet · World Wide Web · HTML",
        meta: "Digitale Welt · 1. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "1. Lernjahr", "Lernfeld 4", "Vernetzung", "Internet", "World Wide Web", "HTML"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "dw/lernfeld_4_vernetzung.html",
        download: "dw/lernfeld_4_vernetzung_offline.zip",
        qr: "dw/lernfeld_4_vernetzung.png",
        qrMin: "dw/lernfeld_4_vernetzung_64px.png"
      },
      {
        titel: "Lernfeld 4: Erweiterung zur Funktionsweise von Suchmaschinen",
        beschreibung: "Interaktives Erkunden der Funktionsweise von Suchmaschinen und Einüben der Anwendung erweiterter Suchkriterien",
        meta: "Digitale Welt · 2. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "2. Lernjahr", "Lernfeld 4", "Suchmaschinen", "Internet", "Recherche"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "dw/lernfeld_4_erweiterung_suchmaschinen.html",
        download: "dw/lernfeld_4_erweiterung_suchmaschinen_offline.zip",
        qr: "dw/lernfeld_4_erweiterung_suchmaschinen.png",
        qrMin: "dw/lernfeld_4_erweiterung_suchmaschinen_64px.png"
      },
      {
        titel: "Interaktive Podcastserie: Zwischen den Räumen",
        fokus: true,
        beschreibung: "Philosophische und medientheoretische Auseinandersetzung mit KI (Version vom 24.12.2026)",
        meta: "Digitale Welt · 2. Lernjahr",
        schlagworte: ["Digitale Welt", "DW", "Informatik", "Ethik", "2. Lernjahr", "Künstliche Intelligenz", "KI", "Podcast"],
        lizenz: "CC BY-SA 4.0 / CC BY-NC-ND 4.0",
        link: "dw/zwischen_den_raeumen/zwischen_den_raeumen.html",
        download: "dw/zwischen_den_raeumen/zwischen_den_raeumen_offline.zip",
        qr: "dw/zwischen_den_raeumen/zwischen_den_raeumen.png",
        qrMin: "dw/zwischen_den_raeumen/zwischen_den_raeumen_64px.png"
      }
    ]
  },
  {
    titel: "Geographie",
    zeichen: "globus",
    beschreibung: "Interaktive Lernumgebungen",
    kacheln: [
      {
        titel: "3D-Lernwelt: Paris – Metropole an der Seine",
        beschreibung: "Dreh- und zoombares 3D-Stadtmodell von Paris · sich mit Fluss, Achse und Ringen orientieren, Orte im Suchgitter angeben, Strecken mit dem Maßstab berechnen, das Wachstum der Stadt Ring um Ring verfolgen, sechs Orte vom Louvre bis La Défense vor Ort erkunden · inkl. Materialpaket (Version vom 24.12.2026)",
        meta: "Geographie · 2. Lernjahr",
        schlagworte: ["Geographie", "2. Lernjahr", "Paris", "Frankreich", "Metropole", "Hauptstadt", "Stadtentwicklung", "Atlasarbeit", "Maßstab", "3D", "Lernwelt"],
        lizenz: "CC BY-SA 4.0 (Arbeitsblätter: CC BY-NC-SA 4.0)",
        link: "geographie/paris.html",
        download: "geographie/paris_offline.zip",
        qr: "geographie/paris.png",
        qrMin: "geographie/paris_64px.png"
      },
      {
        titel: "Podcastwerkstatt: Küste und Meer (externer Link + Download)",
        beschreibung: "Lernszenario zur Unterstützung bei der Erstellung eines Podcasts in Partner-/Teamarbeit im Fach Geographie, inkl. umfangreichem Materialpaket hinter dem Download-Button (Version vom 07.11.2026)",
        meta: "AIS.chat · 1./2. Lernjahr",
        schlagworte: ["AIS.chat", "Geographie", "1. Lernjahr", "2. Lernjahr", "Lernszenario", "KI", "Podcast", "Unterstützung", "Kollaboration", "Skill", "Claude Code"],
        lizenz: "CC BY-SA 4.0",
        link: "https://app.ais-chat.schule/learning-scenarios/1351e131-57f7-4c75-858e-f6e2262485e5",
        download: "aischat/lernszenario_podcastwerkstatt.zip",
        qr: "aischat/lernszenario_podcastwerkstatt.png",
        qrMin: "aischat/lernszenario_podcastwerkstatt_64px.png"
      }
    ]
  },
  {
    titel: "Klassenleitung",
    zeichen: "gruppe",
    beschreibung: "Tools für Reflexion & Feedback – alle zuletzt aktualisiert am 24.12.2026",
    kacheln: [
      {
        titel: "Reflexionsumgebung für Klasse 5 (1. Halbjahr)",
        beschreibung: "Reflexion zum Ende des ersten Halbjahres an der neuen Schule · Tipp: Einsatz als Grundlage für ein Feedback- und/oder Elterngespräch",
        meta: "Klassenleitung · Klasse 5",
        schlagworte: ["Klassenleitung", "Klasse 5", "Reflexion", "Halbjahr", "Elterngespräch", "Feedbackgespräch", "Schulwechsel"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "klassenleitung/reflexion_5-1.html",
        download: "klassenleitung/reflexion_5-1_offline.zip",
        qr: "klassenleitung/reflexion_5-1.png",
        qrMin: "klassenleitung/reflexion_5-1_64px.png"
      },
      {
        titel: "Reflexionsumgebung für Klasse 5 (2. Halbjahr)",
        beschreibung: "Reflexion zum Ende des ersten Schuljahres an der neuen Schule · Tipp: Einsatz als Grundlage für ein Feedback- und/oder Elterngespräch",
        meta: "Klassenleitung · Klasse 5",
        schlagworte: ["Klassenleitung", "Klasse 5", "Reflexion", "Schuljahr", "Elterngespräch", "Feedbackgespräch", "Schuljahresende"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "klassenleitung/reflexion_5-2.html",
        download: "klassenleitung/reflexion_5-2_offline.zip",
        qr: "klassenleitung/reflexion_5-2.png",
        qrMin: "klassenleitung/reflexion_5-2_64px.png"
      },
      {
        titel: "Reflexionsumgebung für Klasse 6 (1. Halbjahr)",
        beschreibung: "Reflexion zum Ende des ersten Halbjahres mit Rückblick auf die Ziele und Vorsätze aus Klasse 5 · Tipp: Einsatz als Grundlage für ein Feedback- und/oder Elterngespräch",
        meta: "Klassenleitung · Klasse 6",
        schlagworte: ["Klassenleitung", "Klasse 6", "Reflexion", "Halbjahr", "Rückblick", "Ziele", "Vorsätze", "Elterngespräch", "Feedbackgespräch"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "klassenleitung/reflexion_6-1.html",
        download: "klassenleitung/reflexion_6-1_offline.zip",
        qr: "klassenleitung/reflexion_6-1.png",
        qrMin: "klassenleitung/reflexion_6-1_64px.png"
      },
      {
        titel: "Reflexionsumgebung für Klasse 6 (2. Halbjahr)",
        beschreibung: "Reflexion zum Ende des zweiten Schuljahres mit Rückblick auf die Ziele und Vorsätze vom Halbjahr · Tipp: Einsatz als Grundlage für ein Feedback- und/oder Elterngespräch",
        meta: "Klassenleitung · Klasse 6",
        schlagworte: ["Klassenleitung", "Klasse 6", "Reflexion", "Schuljahr", "Rückblick", "Ziele", "Vorsätze", "Elterngespräch", "Feedbackgespräch", "Schuljahresende"],
        lizenz: "CC BY-NC-SA 4.0",
        link: "klassenleitung/reflexion_6-2.html",
        download: "klassenleitung/reflexion_6-2_offline.zip",
        qr: "klassenleitung/reflexion_6-2.png",
        qrMin: "klassenleitung/reflexion_6-2_64px.png"
      }
    ]
  },
  {
    titel: "Maker Education & Technische Bildung",
    kurz: "Maker Education",
    zeichen: "drucker-3d",
    beschreibung: "Interaktive Lernumgebungen",
    kacheln: [
      {
        titel: "3D-Druck verstehen",
        fokus: true,
        beschreibung: "Interaktive Lernumgebung zu den Grundlagen des FDM-/FFF-3D-Druckes · Sicherheit, technische Grundlagen, Materialkunde und Prozess (Version vom 24.12.2026)",
        meta: "3D-Druck · Klasse 9+",
        schlagworte: ["3D-Druck", "Materialkunde", "Prozesslehre", "Maker Education", "technische Bildung", "FDM", "FFF"],
        lizenz: "CC BY-SA 4.0",
        link: "3dp/3ddruck_grundlagen.html",
        download: "3dp/3ddruck_grundlagen_offline.zip",
        qr: "3dp/3ddruck_grundlagen.png",
        qrMin: "3dp/3ddruck_grundlagen_64px.png"
      }
    ]
  }
];
