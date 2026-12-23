# Efficiency

Weltraum-Sandbox mit Fabrikbau für Mobilgeräte: Auf einem fremden Mond baust du aus Blöcken eine automatisierte Fabrik. Gebaut mit Godot 4.8 (GDScript). Android zuerst, iOS über denselben Code möglich.

![Screenshot](docs/screenshot.png)

## Spielprinzip

- Frei begehbare, prozedural erzeugte Mondlandschaft: Staubebenen mit Leuchtmoos, Quarzdünen, Rost-Tafelberge, Eisfelder und Vulkanland mit Magmaseen, dazu Gebirge, Schluchten, Krater und Kristallformationen. Blöcke abbauen und setzen.
- Fabrikgebäude und Lagercontainer sind 3×3×3 Blöcke groß; die Zentrale steht beim Start schon. Bohrer auf eine der kleinen, festen Erzquellen setzen und per Förderband mit Schmelzofen, Konstruktor und Montageanlage verbinden.
- Förderbänder bilden von selbst Kurven; per Tipp lässt sich ein Band auf „Split“ oder „Merge“ stellen.
- Teile abliefern (Menü → Ziele oder per Förderband in die Zentrale), um Meilensteine abzuschließen und neue Gebäude freizuschalten.
- Endziel: 20 Raketenmodule herstellen, daraus die Rakete bauen und aufstellen – dann folgt die Abflug-Sequenz mit Abspann.
- Der Spielstand wird automatisch gespeichert.

## Steuerung

| Aktion | Touch | PC (zum Testen) |
| --- | --- | --- |
| Laufen | links ziehen | W A S D |
| Umsehen | rechts ziehen | Maus ziehen |
| Bauen | Bauteil aus der Leiste auf die Fläche wischen | aus der Leiste ziehen |
| Bandstrecke legen | Band wischen, kurz stillhalten, weiterwischen | ebenso |
| Maschine / Förderband öffnen | tippen | klicken |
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
| `scripts/cutscene.gd` | Raketenstart in der Außenansicht und Abspann |

Alle Grafiken und Sounds entstehen zur Laufzeit per Code; das Projekt enthält keine fremden Assets.

## Starten und Bauen

- Projekt in Godot 4.8 öffnen und mit F5 starten.
- Android: Exportvorlage „Android“ (liegt in `export_presets.cfg`), benötigt Android SDK und JDK 17 in den Godot-Editor-Einstellungen.
- Selbsttests: `godot --path . -- --selftest` (Fabrikkette) und `godot --path . -- --touchtest` (Touch-Eingaben).
