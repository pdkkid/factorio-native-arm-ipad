# Abgrenzung der enthaltenen Dateien

Die MIT-Lizenz dieses Repositorys gilt für den hier enthaltenen Portierungs-Code,
die Build-Werkzeuge und die Dokumentation. Sie erteilt keine Rechte an Factorio,
dessen ausführbaren Dateien, Grafiken, Audio, Spieldaten oder Marken.

Factorio und dessen Daten sind nicht Bestandteil dieses Repositorys. Der Build
liest eine eigene lokale macOS-Installation und erzeugt daraus ausschließlich
lokale Build-Produkte. Die darin enthaltenen Original-Lizenzdateien bleiben beim
Kopieren der Spieldaten erhalten. Die erzeugten Apps und Spielarchive sind nicht
Teil der zum Hochladen vorgesehenen Dateien.

SDL 3.4.18 wird beim ersten Build aus dem offiziellen SDL-Repository geladen.
SDL steht unter der zlib-Lizenz; die zugehörige LICENSE.txt bleibt im lokal
entpackten Quellcode unter build/vendor/SDL-release-3.4.18 erhalten. Das Projekt
ergänzt dessen CMake-Ziel um probe/SDLInputBridge.c und ändert eine
Bedingung in src/video/uikit/SDL_uikitvideo.m (siehe tools/prepare_sdl.py).

Python/PyYAML, CMake und Apple SDKs werden lokal verwendet und nicht mit diesem
Repository ausgeliefert. Ihre jeweiligen Lizenzbedingungen bleiben bestehen.

Dieses Projekt ist ein unabhängiger experimenteller Portierungsversuch und kein
offizieller iPad-Client von Wube Software.
