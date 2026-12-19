# Refonte premium de Local MLX — design

Statut : brouillon, en attente de validation.
Taille : projet (refonte globale, plusieurs lots).

## Intention

Donner à Local MLX une interface premium, sobre et native, proche des standards actuels (ChatGPT, Claude, LM Studio, Ollama) : une action quotidienne évidente, et les réglages avancés accessibles sans encombrer l'écran principal. La refonte reprend les fondations déjà posées (`LocalMLXTheme`, plan `docs/REDESIGN_PLAN.md`) et les applique à l'ensemble de l'app, pas écran par écran en retouches.

## Usage visé

- **Au quotidien** : ouvrir l'app, choisir ou garder un modèle, écrire, lire la réponse. Rien d'autre ne doit distraire.
- **Utilisateur avancé** : régler les paramètres de génération, comparer des modèles, lancer des benchmarks, exposer l'API locale, gérer les serveurs MCP. Ces outils existent, mais ils sont un niveau plus loin.

## Objectifs

1. Un écran de conversation qui met le texte et le composeur au centre.
2. Le modèle actif est visible en un coup d'œil, avec son état (chargement, prêt, erreur).
3. Les paramètres avancés sont dans un panneau repliable ou dans Réglages, jamais affichés d'office.
4. Une seule grammaire visuelle : même cartes, mêmes pastilles, mêmes lignes de liste, mêmes marges sur macOS et iOS.
5. Liquid Glass réservé à la couche de navigation et de contrôle (barres d'outils, recherche, boutons flottants). Le contenu reste sur des surfaces unies.

## Non-objectifs

- Aucune nouvelle fonctionnalité produit dans cette refonte.
- Aucun changement de la logique de génération MLX, de la persistance, de la synchronisation iCloud, de l'API locale ou de MCP. Ces logiques ne changent pas, seule leur présentation change.
- Pas de nouvelle dépendance.

## Anti-objectifs

- Une interface « jolie » qui cache l'état réel du modèle ou les confirmations existantes (téléchargement, suppression, appel d'outil MCP).
- Un style Liquid Glass partout, qui nuit à la lisibilité du texte.

## Contraintes

- macOS 27 et iOS / iPadOS 27 minimum. Pas de visionOS.
- Textes UI en anglais, traductions françaises dans `Localizable.xcstrings` pour chaque chaîne nouvelle ou modifiée.
- Dynamic Type, VoiceOver, Réduire les animations, clavier macOS (⌘N, ⌘K, ⌘1–7, ⌘I, etc.).
- Chaque lot doit compiler sur macOS et iOS Simulator avant le suivant.

## Approches

1. **Lots successifs, comme aujourd'hui.** Chaque écran est refait, validé, puis le suivant. Sûr, mais le résultat reste hétérogène pendant longtemps. Écarté : ce n'est pas une refonte globale.
2. **Fondations globales, puis tous les écrans (recommandé et retenu).** On pose d'abord les tokens, les composants partagés et la coque de navigation, puis on applique le tout aux lots A à I. Le résultat est cohérent dès la fin de chaque phase.
3. **Réécriture complète de la coque et des vues.** Résultat le plus propre, mais coût et risque de régression les plus élevés, et les règles métier seraient touchées. Écarté.

Retenu : approche 2.

## Structure proposée

### macOS et iPadOS
- Barre latérale : Nouvelle conversation, conversations récentes, puis Modèles, Découvrir, Documents, Skills, MCP, Comparer.
- Barre d'outils au-dessus de la conversation : sélecteur de modèle avec son état, à gauche de l'action « nouvelle conversation ». Le titre de la conversation est discret.
- Conversation centrée, composeur flottant en bas, verre léger.
- Inspecteur à droite, replié par défaut : paramètres de génération, métriques de la dernière réponse. Il s'ouvre avec ⌘I.
- Réglages (⌘,) : Développeur (API locale, MCP), Performance (benchmarks), Modèles et stockage, Confidentialité.

### iPhone
- Barre d'onglets : Chat, Modèles, Historique, Réglages.
- Les paramètres de génération sont dans une feuille accessible depuis la conversation.
- Les benchmarks, l'API locale et MCP sont dans Réglages, pas en premier niveau.

## Logique à améliorer (en plus de la refonte)

- Un seul état du modèle partout : « Aucun modèle », « Chargement… », « Prêt », « Erreur ». Il apparaît dans la barre d'outils et dans la liste des modèles.
- Une nouvelle conversation garde le dernier modèle utilisé.
- La palette de commandes (⌘K) regroupe les commandes slash, pour qu'elles restent accessibles sans être visibles en permanence.
- Les états vides donnent une action claire : télécharger un modèle si aucun n'est présent.

## Ce qui reste à décider après validation

- Ordre des lots dans la nouvelle phase de fondations (je proposerai : tokens et composants, coque, chat, puis le reste).
- Liste exacte des éléments déplacés dans Réglages ou dans l'inspecteur.

## Choix faits sans toi (à relire)

- Lecture du Liquid Glass : couche de contrôle uniquement, comme décidé dans l'échange.
- Les paramètres avancés sont dans l'inspecteur replié, pas dans la barre latérale.
- Les benchmarks restent dans Réglages > Performance, pas dans la conversation.

## Relecture (faite à la place du builder)

Le document tient seul : chaque choix a une raison, les contraintes viennent du projet (`Agent.md`, `docs/REDESIGN_PLAN.md`), et les approches écartées sont nommées. Aucune question n'est restée ouverte qui changerait ce qui est construit, à part l'ordre des lots, déjà proposé ci-dessus.
