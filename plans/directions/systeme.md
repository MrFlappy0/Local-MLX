# Trois directions 2027 : système de design (phase 3)

Maquettes HTML avec des **données d'exemple** (mémoire, tok/s, tailles de modèles). Aucun code de l'app n'a été touché. Les images sont dans `renders/`.

Régénérer : depuis ce dossier, `swift render.swift <dossier de sortie>` produit des PNG ; les JPEG de `renders/` sont réduits à 2000 px avec `sips`. Pour une seule planche : `index.html?d=a|b|c&t=light|dark&p=1|2`.

## Comparaison

| | A · Gauge | B · Page | C · Companion |
| --- | --- | --- | --- |
| Intention | Instrument précis : voir ce que fait la machine | Carnet calme : lire d'abord | Présence amicale : le robot dit ce que fait le modèle |
| Point focal | La jauge de mémoire | La question, en titre de page | Le robot et son état |
| Signature | Une jauge à l'échelle de la mémoire réelle, partout | La marge : modèle, vitesse, sources | Le robot actuel en trois états : prêt, charge, écrit |
| Écart avec l'app actuelle | Faible : garde le bleu et la structure | Fort : typographie, message, navigation | Fort : navigation en rail et tuiles, robot animé |
| Coût estimé | M | L | L |
| Risque | Trop technique pour un débutant | Moins à l'aise avec beaucoup de code et d'outils | Peut paraître enfantin ; animation à entretenir |

## Défauts refusés

| Direction | Défaut courant refusé | Remplacement |
| --- | --- | --- |
| A | « Quel modèle ? » réduit à un menu de noms | Jauge et verdict (tient, juste, trop grand) en toutes lettres |
| A | Accueil vide avec suggestions | La mémoire de l'appareil et le modèle conseillé |
| A | Page d'accueil du site avec slogan et capture | « Est-ce que ça tourne chez moi ? », avec sélecteur de mémoire |
| B | Bulles de discussion | Question en titre, réponse en texte courant |
| B | Barre d'outils sous chaque réponse | Actions et provenance dans la marge |
| B | Liste de modèles par nom | Modèles rangés par usage : coder, écrire, voir |
| C | Liste d'historique dans une barre latérale | Tuiles de projets et de chats récents |
| C | Indicateur de chargement générique | Le robot, toujours accompagné d'un mot |
| C | Tableau technique des modèles | Trois points et un mot |

## Valeurs

| | A | B | C |
| --- | --- | --- | --- |
| Fond clair / sombre | `#ffffff` / `#16181c` | `#fbfcfc` / `#121615` | `#f7f6f9` / `#141218` |
| Surface | `#ffffff` / `#1f2228` | `#ffffff` / `#1a1f1e` | `#ffffff` / `#201d27` |
| Texte | `#15171c` / `#f1f2f5` | `#14201d` / `#e9efed` | `#1b1922` / `#f2f0f6` |
| Texte secondaire | `#5c616d` / `#9ea4b0` | `#56635f` / `#98a5a1` | `#615d6e` / `#a6a1b4` |
| Accent | `#0a5fe0` / `#5b9bff` | `#0d6550` / `#62d0ac` | `#4a47c9` / `#a6a8ff` |
| Trait | `#dde0e6` / `#2e323a` | `#d8dfdd` / `#29312f` | `#dedbe4` / `#322e3c` |
| Contraste texte | 17,9 / 15,9 | 16,3 / 15,7 | 16,1 / 16,4 |
| Contraste secondaire | 6,2 / 7,1 | 6,1 / 7,1 | 5,9 / 7,4 |
| Contraste accent | 5,6 / 6,4 | 6,8 / 9,7 | 6,4 / 8,6 |
| Titres | SF Pro Display | New York | SF Pro Rounded |
| Lecture | SF Pro Text 14 pt | New York 16 pt | SF Pro Text 14 pt |
| Code, mesures | SF Mono | SF Mono | SF Mono |
| Espacements | 4 · 8 · 12 · 16 · 24 · 32 | 8 · 14 · 20 · 28 · 56 | 6 · 10 · 14 · 16 · 34 |
| Rayons | 10 contrôles, 12 listes, 18 saisie | 6 boutons, forme système pour les widgets | 20 à 28, boutons en pilule |
| Profondeur | Traits fins, une seule ombre (saisie) | Ni ombre ni carte : filets et blanc | Liquid Glass sur la saisie seulement |
| Composants | Jauge, étiquette de verdict, page projet, ligne de modèle, ligne de mesures | Titre-question, marge, chapitre de projet, modèles par usage | Robot à trois états, tuiles, indicateur à trois points |
| Animation | La jauge se remplit au chargement | Le texte se pose ligne par ligne | L'anneau tourne pendant le chargement et l'écriture |
| Reduce Motion | Saut direct avec un pourcentage | Apparition immédiate | Anneau fixe et un mot |
| Icône | Jauge blanche sur bleu | Lignes de page sur vert | Robot sur bleu nuit |

Contrastes calculés par la maquette, sur le fond.

## Recommandation : A, avec le robot actuel comme icône

- Elle porte les deux premières idées du comparatif (budget mémoire visible, vitesse mesurée sur l'appareil) : c'est la seule signature que les données du produit imposent.
- Elle garde les espacements et la structure de `LocalMLXTheme.swift` et un bleu proche, ajusté (`#0a6bff`/`#4087ff` deviennent `#0a5fe0`/`#5b9bff`). Les rayons changent (10/12/18 contre 10/16/26).
- L'icône robot reste : c'est l'identité existante. On ne prend à C que cela.
- B se reprend plus tard comme mode de lecture, et sa marge pour les sources de la base documentaire.

## À régler quel que soit le choix

- `AccentColor` des assets est terracotta, le thème Swift est bleu : un seul accent à garder.
- Les tailles de 9 à 11 px des maquettes deviennent des styles de texte système (Dynamic Type).
- Non vérifié sur maquette : VoiceOver, clavier, grandes tailles de texte, cibles tactiles, animations (décrites, non jouées).
