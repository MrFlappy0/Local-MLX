# Source de l'icône (Icon Composer)

Calques de travail pour `AppIcon` au format Icon Composer.

1. `01-background.svg` : fond dégradé terracotta (couche arrière).
2. `02-foreground-chip.svg` : glyphe de puce (couche avant).

Import : Icon Composer > glisser les deux fichiers dans la barre latérale, puis enregistrer `AppIcon.icon`.
Ajouter ensuite `AppIcon.icon` au projet Xcode et vérifier que le nom correspond au réglage App Icon de la cible.

Ces fichiers ne sont pas encore utilisés par le build : l'icône actuelle reste `Assets.xcassets/AppIcon.appiconset`.
