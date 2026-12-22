# Efficiency

Weltraum-Sandbox mit Fabrikbau für Mobilgeräte: Auf einem fremden Mond baust du aus Blöcken eine automatisierte Fabrik. Gebaut mit Godot 4.8 (GDScript). Android zuerst, iOS über denselben Code möglich.

![Screenshot](docs/screenshot.png)

## Spielprinzip

- Frei begehbare, prozedural erzeugte Mondlandschaft mit Kratern, Kristallformationen und Erzvorkommen; Blöcke abbauen und setzen.
- Bohrer auf ein Vorkommen setzen, per Förderband mit Schmelzofen, Konstruktor und Montageanlage verbinden.
- Teile in die Zentrale liefern, um Meilensteine abzuschließen und neue Gebäude freizuschalten.
- Der Spielstand wird automatisch gespeichert.

## Steuerung

| Aktion | Touch | PC (zum Testen) |
| --- | --- | --- |
| Laufen | links ziehen | W A S D |
| Umsehen | rechts ziehen | Maus ziehen |
| Bauen / Maschine öffnen | tippen | klicken |
| Abbauen | halten | Maustaste halten |
| Springen | Button unten rechts | Leertaste |
| Ausgaberichtung drehen | Pfeil-Button | R |
| Menü | Button neben der Leiste | E |

## Aufbau

| Datei | Inhalt |
| --- | --- |
| `scripts/defs.gd` | Blöcke, Items, Rezepte, Meilensteine |
| `scripts/atlas.gd` | Erzeugt alle Texturen und Symbole per Code |
| `scripts/worldgen.gd` | Geländeerzeugung aus dem Seed |
| `scripts/mesher.gd` | Chunk-Meshes mit Ambient Occlusion |
| `scripts/world.gd` | Chunk-Verwaltung in Worker-Threads, Blockzugriff, Raycast |
| `scripts/factory.gd`, `scripts/machine.gd` | Fabriksimulation |
| `scripts/player.gd` | Touch-Steuerung und Kollision |
| `scripts/hud.gd` | Oberfläche |
| `scripts/game.gd` | Spielzustand, Bauen, Speichern |

Alle Grafiken und Sounds entstehen zur Laufzeit per Code; das Projekt enthält keine fremden Assets.

## Starten und Bauen

- Projekt in Godot 4.8 öffnen und mit F5 starten.
- Android: Exportvorlage „Android“ (liegt in `export_presets.cfg`), benötigt Android SDK und JDK 17 in den Godot-Editor-Einstellungen.
- Selbsttests: `godot --path . -- --selftest` (Fabrikkette) und `godot --path . -- --touchtest` (Touch-Eingaben).
