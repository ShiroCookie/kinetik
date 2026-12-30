# Kinetik – Hinweise für die Arbeit am Projekt

## Abhängigkeiten immer prüfen und aktuell halten
- Zu Beginn jeder größeren Änderung `tools/check_deps.sh` ausführen. Der Build
  macht das auch bei jedem Push und warnt, wenn etwas veraltet ist.
- Nur stabile Versionen, keine Betas oder Release Candidates.
- Vor dem Umstieg die Upgrade-Anleitung und das Änderungsprotokoll lesen, vor
  allem XR, Mobile-Renderer und das Profil der Steam-Frame-Controller
  (`openxr_action_map.tres`).
- Zuerst in einer Kopie testen: alle Tests aus der README, der VR-Test und ein
  Bildvergleich. Erst danach umstellen und hochladen.
- Ein Update der Engine kommt in einen eigenen Commit. So lässt es sich leicht
  zurücknehmen, falls es im Headset Probleme gibt.
- Die Godot-Version steht an drei Stellen: `.github/workflows/build.yml`,
  `project.godot` und `README.md`.
- Nicht automatisch geprüft: die Python-Pakete in `tools/make_*.py`. Sie erzeugen
  nur Dateien, die fertig im Repo liegen. Vor dem nächsten Einsatz ansehen.
