# Journal de refonte — Local MLX

Plan de référence : `docs/REDESIGN_PLAN.md` (lots A à I).
Branche de travail : `redesign` (créée depuis `main`, commit `19b3b28`).
Prompt d'exécution : `docs/redesign-prompt.md`.

## État au départ
- Le commit `180c664` (« Apply redesign plan lots A to I ») existe dans l'historique, mais `REDESIGN_PLAN.md` liste encore les lots comme à faire.
- Première tâche : pour chaque lot A à I, vérifier dans le code et dans l'historique git ce qui est réellement fait, et noter le résultat ici avant de modifier quoi que ce soit.

## Lots
| Lot | Périmètre | Statut | Commit |
|---|---|---|---|
| A | Réglages | partiel : typo des légendes, rayons, moniteur injecté faits ; restyle des sections et cartes à faire | 180c664 |
| B | Modèles | partiel : icônes `@ScaledMetric`, rayons faits ; pastilles ad hoc non remplacées | 180c664 |
| C | Discover | partiel : partage le code de B, pas de restyle propre | 180c664 |
| D | Documents | partiel : rayons faits ; cartes non restylées | 180c664 |
| E | Skills | fait : vue découpée (384 / 183 / 206 / 128 / 293 lignes) ; logique inchangée, parcours à valider | 180c664 |
| F | Compare et télémétrie | partiel : `AXChartDescriptor` sur 2 graphiques ; Compare non revu | 180c664 |
| G | Historique et inspecteur | partiel : `runtimeMonitor` injecté, icônes `@ScaledMetric` ; alignement des lignes non fait | 180c664 |
| H | Menu bar et fenêtres secondaires | fait : recherche de fenêtre factorisée dans `MainWindowPresenter` | 180c664 |
| I | Accessibilité et localisation | partiel : clé `Tokens per second` traduite ; Dynamic Type et VoiceOver par écran non faits ; tests MCP non faits | 180c664 |
| J | Navigation 3 plateformes, structure Claude-like | partiel : sidebar groupée par date, accueil centré, en-têtes uniformes, bouton New Chat iPad (commits 4464a24 à de0a86a) ; composeur et inspecteur non retravaillés | voir passages |
| K | Palette ⌘K et raccourcis | fait : palette existante (`CommandPaletteView`, ⌘K, actions/modèles/conversations/modèles de prompt/navigation) ; panneau d'aide des raccourcis ajouté (⌘/, menu Aide, palette) | ce passage |
| L | Recherche dans les conversations | existant : `.searchable` + `store.search` dans `ConversationHistoryView` ; aucun changement | – |
| M | Dossiers et projets | fait (additif) : instruction système propre au projet via `ProjectInstructionStore` ; voir « Modèle de données » | ce passage |
| N | Comparaison et banque de modèles | existant : `ModelComparisonView`, `ModelCatalogDetailSheet`. File de téléchargements : SAUTÉ, « à valider » (le service ne gère qu'un téléchargement à la fois, `downloadStage`) | – |
| O | Finition, accessibilité, localisation, code mort | partiel : clés FR ajoutées pour l'aide des raccourcis ; VoiceOver réel et appareil réel « à valider par l'utilisateur » | – |

Constat d'étape 0 : la branche `redesign` est au même commit que `main` (`19b3b28`). Le commit `180c664` est un ancêtre de `HEAD`, donc déjà intégré. Le plan est donc en retard sur le code sur E, F, H et une partie de A, B, D, G ; le tableau ci-dessus remplace l'état « à vérifier ».
Build macOS de référence : vert (`BuildProject`, schéma `Local MLX`, destination My Mac).

## Décisions

## Constats de revue
- Session du 2026-12-20 : arrêt avant les lots restants. Raisons :
  - Une pop-up macOS (« Local MLX quit unexpectedly » signalé par l'utilisateur) est restée ouverte. Elle n'a pas été traitée.
  - Capture macOS : `screencapture -x` plein écran a capturé l'app Claude, pas Local MLX. Ce fichier a été supprimé, il n'est pas dans le dépôt. Il faut une capture ciblée par fenêtre (`screencapture -l <windowID>`) ou une capture faite par l'utilisateur.
  - Sans capture « avant/après » fiable, aucun lot visuel ne peut être commité selon la règle du prompt. Aucun commit de refonte n'a été fait dans cette session.
- Build macOS (My Mac) : vert. Build iOS Simulator (iPhone 17) : vert.
- **Critique : écran Historique vide sur macOS, reproductible à chaque ouverture** (« All History », puis Réglages > « Conversation History & Backups… »). Seul le titre de navigation et la barre d'outils s'affichent : l'en-tête, la liste et l'état vide (`ContentUnavailableView`) n'apparaissent pas, alors que la barre latérale affiche 2 conversations récentes.
  - Journal Xcode à l'ouverture : `[WarnOnce] It's not legal to call -layoutSubtreeIfNeeded on a view which is already being laid out` (récursion de layout), et `glassEffect() tried to update multiple times per frame`. Les deux fautes apparaissent au moment où l'on ouvre l'écran.
  - Expérience faite et annulée : remplacer `LocalMLXFlowLayout` de l'en-tête par un `HStack` ne règle pas le blanc. La cause n'est donc pas ce layout seul.
  - Pistes non vérifiées : `.searchable` et le menu de la barre d'outils dans le détail, `glassEffect` (filtres, `localMLXGlass`), `ViewThatFits` de `iCloudStatusStrip` si la synchro iCloud est active.
  - Pendant le test, la fenêtre s'est redimensionnée et la barre latérale s'est grisée : l'état de la fenêtre n'est pas fiable sur cet écran.
  - Ce n'est pas un problème de capture : la fenêtre reste inactive et vide ailleurs, le processus est à 0 % CPU.
  - **Cause trouvée et corrigée** par bisection (sonde temporaire, retirée) :
    1. Le corps réduit à un texte s'affiche : la navigation n'est pas en cause.
    2. En-tête seul (titre + sous-titre + pastille) : OK.
    3. En-tête avec les boutons « Export Backup » / « Restore… » dans `LocalMLXFlowLayout` ou `HStack` : vide. Les boutons sont placés dans `LocalMLXPageHeader`, qui les rend dans un `ViewThatFits`.
    4. Deuxième cause : `VStack { en-tête; List }` ne donne pas à la liste une hauteur propre ; l'en-tête remonte hors de l'écran et la vue reste grisée.
  - **Correctif** : boutons d'en-tête retirés (ils doublaient le menu « Backup and Restore » de la barre d'outils, qui fonctionne) ; en-tête, bandeau iCloud, notice et filtres déplacés dans une première `Section` de la `List` racine. Capture après : `docs/redesign/after/macos-history.png`.
  - Clés de chaînes conservées (sous-titre inchangé) ; `Export Backup` et `Restore…` existent toujours dans le menu de la barre d'outils.
- Expérience de revert : `git checkout -- ConversationHistoryView.swift` a été fait ; le fichier est identique à `HEAD`.

## Points non vérifiés
- iOS Simulator (iPhone 17, iOS 27.3) : l'app se ferme au démarrage (SIGSEGV). Rapport `Local MLX-2026-12-20-175132.ips`. Pile : `mlx::core::metal::Device::Device()` ← `GPU.activeMemory` ← `LocalChatEngine.memorySnapshot()` ← `LocalChatViewModel.refreshMemorySnapshot()` ← `AppCoordinator.startupSync()`. Cause probable : MLX n'a pas de device Metal utilisable dans le simulateur. Ce n'est pas une modification de vue ; la correction toucherait la logique moteur, donc hors périmètre de ce prompt. Conséquence : pas de capture iOS « après » possible tant que ce point n'est pas traité ou testé sur appareil.
- Capture iOS « avant » obtenue une seule fois, avant le crash : `docs/redesign/before/ios-chat.png` (état « Loading Models »).

## Passage du 20/12 (suite)

Commits de ce passage sur `redesign` :
- `8a9ea4a` History : en-tête et bandeaux dans une `Section` de la `List` racine ; boutons d'en-tête retirés (doublons du menu de la barre d'outils). Corrige l'écran vide.
- `c2285c5` Thème : rayons hors échelle ramenés sur `Radius.inline` (6), `Radius.control` (10), `Radius.panel` (16). Le rayon 2 de la barre de citation reste littéral.
- `f266219` History : états de chargement et vide en lignes de `List` (ils recouvraient l'en-tête) ; `.buttonStyle(.borderless)` sur la liste.

Vérifié :
- Build macOS (My Mac) : vert, après chaque commit.
- Build iOS Simulator (iPhone 17 et « Any iOS Simulator Device ») : vert.
- Tests (`RunAllTests`, macOS) : 153/153 passent.
- Capture d'historique : `docs/redesign/after/macos-history.png` ; état vide « No Matching Conversations » vérifié à l'écran.
- Revue `swift-reviewer` sur `main...HEAD` : aucun Critique. Deux Importants traités (overlay qui recouvrait l'en-tête ; boutons dans les lignes de liste). Mineur 5 traité (commentaire du jeton). Mineur 3 : espacement de la section à surveiller sur iOS ; non vérifié sur simulateur.

Constats corrigés dans ce log :
- Les tailles d'icônes fixes hors chat sont déjà en `@ScaledMetric` (la ligne « restantes » du tableau était périmée).
- Les pastilles de statut utilisent déjà `LocalMLXStatusPill` / `LocalMLXMetricBadge` presque partout.

Non fait (bloque `STATUT: TERMINÉ`) :
- Lots A à I : pas de passe visuelle complète sur chaque écran. Vérifiés à l'écran cette fois : Réglages (rien de cassé, restyle non fait), Documents (état vide correct, cartes non restylées), Skills (liste OK, filtres en trois rangées denses, non retravaillés).
- Crash au lancement sur simulateur iOS (MLX/Metal, `LocalChatEngine.memorySnapshot()`) : logique moteur, hors périmètre sans autorisation. Non corrigé.
- Recherche d'historique : la barre de filtres disparaît quand la recherche ne donne aucun résultat, car la condition porte sur `conversations` (filtré). Comportement hérité, non modifié.
- Architecture : le motif `VStack { en-tête; List }` a été corrigé dans l'historique seulement. Skills et Documents utilisent aussi une `List` dans une pile, mais ils s'affichent correctement à l'écran.

## Passage du 20/12 (reprise, demande de corriger aussi iOS)

Commits ajoutés :
- `e4d2a36` Moteur : sur le simulateur iOS, `memorySnapshot()` ne touche plus à `Memory`/`GPU` (pas de device Metal de calcul). Corrige le crash au lancement. Vérifié : app lancée sur iPhone 17, introduction affichée, aucun nouveau rapport `.ips` après le correctif. Appareils inchangés.
- `3e5b750` Réglages : notes d'aide passées en pieds de section natifs (Barre de menus, Décharge du modèle, Politique d'exécution MLX).

Lots, état réel :
- A (Réglages) : partiel. Formulaire groupé natif conservé ; notes passées en pieds de section. Pas de restyle en cartes personnalisées (non souhaité sur macOS).
- C (Discover) : non fait. Deux rangées de puces, un contrôle segmenté, une ligne de tri : mise en page à revoir.
- D (Documents) : déjà conforme. Les cartes utilisent `localMLXSurface`.
- F (Compare, graphiques) : non fait.
- G (lignes d'inspecteur) : non fait.
- I (VoiceOver, traductions, Dynamic Type) : partiel.

Vérifié : build macOS vert, build iOS Simulator vert, tests macOS 153/153 (avant ces deux commits de Réglages et du moteur ; à relancer).

## Passage du 20/12 (lots C, F, G)

- `dab5649` Discover : les trois groupes de puces (Collection, Quantification, Famille) ont une étiquette à gauche. Vérifié à l'écran.
- Lot F : Compare propre et cohérent (vérifié). Les deux graphiques de `TelemetryChartView` ont déjà un `AXChartDescriptor`.
- Lot G : **non résolu**. Dans le chat, l'inspecteur (ouvert à l'écran) est comprimé à environ 170 pt au lieu de 270 à 350 pt (`ChatView.swift:207-217`), et son contenu déborde du bord droit de la fenêtre. Cause non isolée : le contenu de l'inspecteur (`TelemetryChartView` dans `InspectorLiveTelemetrySection`, `ChatInspectorView.swift:796`) ou la zone centrale impose une largeur minimale trop grande. À trancher par une mesure, pas par lecture.

## Passage du 20/12 (revue et tests finaux)

- `0975556` Moteur : `MLXDeviceGate` regroupe tous les appels MLX `Memory`/`GPU` (cache, politique mémoire, pics). Sur simulateur, ils ne touchent plus à Metal. Revue : le garde initial ne couvrait que `memorySnapshot()`.
- `1d3a3b3` Réglages et Discover : pied de section en un seul conteneur, étiquettes de filtres avec `@ScaledMetric`, alignement sur la première ligne, groupe VoiceOver.
- Revue `swift-reviewer` sur les commits récents : aucun Critique. Les Importants (gardes simulateur incomplets, pied de section) sont corrigés.
- Tests : 153/153 à la dernière exécution. Un échec isolé (`LocalAPIServerTests/handlesStreamFailuresAndInvalidJSONMode`, port/timing) est passé au relancement seul, puis la suite complète a été verte. À surveiller.
- Builds : macOS et iOS Simulator (iPhone 17) verts. L'app iOS démarre, sans nouveau rapport de crash.

Restant avant `STATUT: TERMINÉ` :
- Lot I : audit VoiceOver et Dynamic Type sur chaque écran ; traduction de `Local MLX/Services/GenerationSettings.swift` (`summaryDescription`, non traduit) ; tests MCP avec faux client (nécessite un protocole autour de `LocalMCPClientService`).
- Passe visuelle complète de chaque écran avec captures avant/après (non faite).
- Constats de revue mineurs restants : aucun bloquant.

## Passage du 20/12 (corrections de revue)

- `7d63883` Traduction des cinq descriptions de profil de performance (catalogue, clés manuelles, FR).
- `637cf60` Libellés VoiceOver : « Aller en bas » et « Envoyer le prompt rapide ».
- `4c29c2d` Moteur : `Memory.cacheLimit` passe par `MLXDeviceGate.setCacheLimit`. Le garde simulateur de `memorySnapshot()` est retiré, la porte renvoie déjà des valeurs neutres.
- `5043da5` Interface : descriptions de profil localisées dans l'inspecteur et les réglages de génération ; libellé en double retiré du bouton de la barre de menus.
- Revue `swift-reviewer` (depuis `0975556`) : aucun Critique. Les Importants (libellé écrasé, `cacheLimit` non protégé) sont corrigés. Le point sur `peakMemory` (écriture globale MLX) est pré-existant et non traité.
- Tests : 153/153 sur macOS après ces commits. Builds macOS et iOS Simulator verts.
- Audit Dynamic Type : les huit tailles fixes sont des icônes `@ScaledMetric`.

Restant avant `STATUT: TERMINÉ` (non fait) :
- Passe visuelle de chaque écran avec captures avant/après. Les captures « avant » n'existent que pour l'historique et le chat.
- Audit VoiceOver et Dynamic Type écran par écran (le statique est fait, pas le parcours réel).
- Tests MCP avec faux client (nécessite une abstraction autour de `LocalMCPClientService`).
- Revue `swift-reviewer` finale sur les deux derniers commits.
- Constat mineur ouvert : `.padding(.top, 6)` dans `filterRow` (Discover) n'est pas lié à la taille de police.

## Passage du 20/12 (captures de fenêtre, macOS)

- Modèles, Documents (état vide) et Compétences : vérifiés à l'écran, fenêtre seule, aucun défaut de mise en page constaté.
- Non capturés dans cette passe : barre de menus (popover), écrans iOS, et les « avant » de ces écrans (il faudrait construire `main`).
- Toujours ouverts : tests MCP avec faux client, parcours VoiceOver réel, revue swift-reviewer des derniers commits de correction.

## Passage du 20/12 (iOS, historique vide, bilan)

Commit ajouté :
- `87d9025` Historique : le bouton « Restore Backup » de l'état vide s'étirait sur toute la hauteur de sa rangée sur iPhone (528 pt). Il est sorti des `actions:` de `ContentUnavailableView` et placé sous la vue, dans une pile normale. Une première tentative (`fixedSize()`) ne corrigeait rien.

Vérifié sur iPhone 17 (fenêtre du simulateur, aucune donnée) :
- Chat : écran d'accueil, boutons et barre d'onglets corrects.
- Modèles : état « No Models Installed », sans défaut.
- Historique : état vide, bouton « Restore Backup » à taille normale. Corrigé.
- Réglages : formulaire, barre de recherche et filtres, sans défaut visible.
- Aucun crash au lancement après `87d9025`.

Non vérifié :
- Écrans iOS avec données réelles (conversation, téléchargement, inspecteur) : aucun modèle installé sur le simulateur.
- Barre de menus (popover) : non capturée. La fenêtre du popover n'apparaît pas parmi les fenêtres de l'app, et aucune capture plein écran n'a été faite (une capture précédente a exposé une conversation sans rapport).

Tests :
- `RunAllTests` sur My Mac après `87d9025` : 153/153. Aucun code modifié depuis.

Décisions ouvertes (demandées, sans réponse) :
- Construire `main` dans un dossier temporaire pour produire les captures « avant ».
- Bloquer ou non le chargement d'un modèle sur simulateur iOS (MLX ne peut pas s'exécuter sur simulateur).

Restant avant `STATUT: TERMINÉ` (non fait, donc non écrit) :
- Popover de la barre de menus : capture.
- Parcours VoiceOver réel, écran par écran.
- Tests MCP avec faux client : demande une abstraction autour de `LocalMCPClientService`.
- Captures « avant » et après de chaque écran.
- Lot G : largeur de l'inspecteur toujours non résolue (voir passage précédent).
- Revue `swift-reviewer` finale sur `87d9025`, puis tests complets une dernière fois une fois les lots terminés.

## Passage du 20/12 (lot G, mesure de l'inspecteur)

- Build macOS (My Mac) : vert, un seul build pour ce passage. `RunProject` (MCP) échoue : « The run wasn't triggered or the build failed ». Lancement fait avec le `.app` Release de DerivedData.
- Accès accordé à Local MLX (computer-use, plein contrôle). Inspecteur ouvert par `AXPress` sur le bouton « Inspector » de la barre d'outils.
- Mesure : fenêtre de chat 1512 pt. Inspecteur ouvert à environ 290 pt, sur une nouvelle conversation comme sur une conversation existante avec métriques. Aucun débordement visible à droite.
- Le symptôme noté plus haut (170 pt, contenu qui déborde) **n'est pas reproduit** dans ces deux états. Hypothèse non vérifiée : il apparaît à une largeur de fenêtre plus étroite, ou après un redimensionnement. Aucun changement de code.
- Captures : `docs/redesign/before/macos-chat-inspector-closed.png` (inspecteur fermé, nouvelle conversation).
- Lot G : **non reproduit, aucun correctif**. À reprendre si le défaut revient : tester une fenêtre plus étroite (720 pt minimum) avec l'inspecteur ouvert.

Restant avant `STATUT: TERMINÉ` (inchangé) : passe visuelle avant/après de chaque écran, audit VoiceOver réel, tests MCP avec faux client, revue finale, suite de tests complète.

## Passage du 20/12 (suite : tests)

- `RunAllTests` (macOS, My Mac) après `0fce16d` : 153/153 réussis, 0 échec, 0 ignoré.
- Aucun code modifié dans ce passage.
- Restant avant `STATUT: TERMINÉ` : passe visuelle avant/après, audit VoiceOver réel, tests MCP avec faux client, revue finale. Build iOS Simulator non relancé dans ce passage.

## Passage du 20/12 (filtre sélectionné, Modèles)

- Défaut : dans `LocalMLXFilterChip`, le chip sélectionné mettait son libellé en couleur d'accent sur un fond teinté d'accent. « All » était presque invisible (vérifié par zoom).
- Correctif : libellé sélectionné en blanc (`LocalMLXComponents.swift`, une ligne). Aucune logique touchée.
- Vérification : `XcodeRefreshCodeIssuesInFile` sans problème (les diagnostics SourceKit « Cannot find LocalMLXTheme » sont de l'indexation : le build passe). `BuildProject` vert, une fois pour ce lot.
- Captures : avant `docs/redesign/before/macos-models-filter.png` (prise avant le correctif, « All » illisible) ; après `docs/redesign/after/macos-models-filter.png` (libellé lisible).
- Écrans recapturés : Modèles uniquement (écran modifié). Pas de tests relancés dans ce lot.

## Passage du 20/12 (passe visuelle macOS, écrans regardés)

- Regardés à l'écran après le correctif de filtre : Discover, Documents (état vide), Skills (liste et détail), Compare (état vide), Réglages (général). Aucun défaut visible, rien modifié.
- Modèles : correctif du filtre sélectionné, capture avant/après dans `docs/redesign/`.
- Chat avec inspecteur : déjà regardé (voir passage précédent).
- Non fait : passe visuelle en mode sombre, sous-écrans de Réglages, popover de la barre de menus, écrans iOS avec données.
- Restant avant `STATUT: TERMINÉ` : audit VoiceOver réel, tests MCP avec faux client, revue finale, build iOS Simulator, suite de tests après ces changements.

## Passage du 20/12 (vérification finale partielle)

- Build iOS Simulator (`xcodebuild build`, generic iOS Simulator) après le correctif de filtre : vert.
- `RunAllTests` (macOS) après le correctif de filtre : 153/153.
- Non fait : revue finale `swift-reviewer` sur `main...redesign`, audit VoiceOver réel, tests MCP avec faux client, passe sombre. `STATUT: TERMINÉ` non écrit.

## Passage du 20/12 (revue swift-reviewer, passe unique, `main...redesign`)

Critique : aucun.

Important :
1. État vide de l'historique (`emptyState`, `ConversationHistoryView.swift`) : vérifié à l'écran, rendu correct. Non modifié.
2. En-tête de l'historique dans la `List` : vérifié à l'écran, en-tête et liste corrects. Non modifié. Le `.buttonStyle(.borderless)` global reste à vérifier sur iOS.
3. Actions de sauvegarde retirées de la bande iCloud : décision déjà prise (menu de la barre d'outils, commit `87d9025`). Non modifié. **À valider** : découvrabilité sur iOS où la barre d'outils peut se replier.

Mineur, à traiter plus tard :
- `Color.white` codé en dur dans `LocalMLXFilterChip` : passer par un jeton du thème, vérifier en mode sombre.
- `filterLabelWidth` (`ModelCenterView.swift`) : libellés longs et fort Dynamic Type peuvent écraser les chips sur iPhone.
- `filterRow` : `Text(title)` interne à masquer de VoiceOver (`accessibilityHidden`).
- `.disabled` du téléchargement couvre tout le `VStack` des filtres : vérifier que c'est voulu.
- Clés « Send Quick Prompt » et « Scroll to bottom » : vérifier leur présence dans `Localizable.xcstrings`.
- Radius `inline`/`control` : écarts de 1 à 2 pt assumés.
- `MLXDeviceGate` : chemin de repli sur simulateur à tester.

Vérifié : aucun changement de logique détecté par la revue.
Restant avant `STATUT: TERMINÉ` : audit VoiceOver réel, tests MCP avec faux client, passe sombre, constats mineurs ci-dessus.

## Passage du 20/12 (lot I : audit statique VoiceOver, tests MCP sautés)

- Tests MCP avec faux client : **sautés**, selon la règle « Aucune modification de logique ». Ils demandent une abstraction autour de `LocalMCPClientService`. À reprendre dans un passage dédié, avec accord explicite sur la modification.
- Audit VoiceOver statique (lecture du code, pas de parcours réel) : sur les contrôles icône seule vérifiés (composeur : ajouter, dicter, arrêter, envoyer ; en-tête : charger, décharger ; versions de réponse ; copier LaTeX ; fermer ; effacer les champs), chacun a un `accessibilityLabel`. Non vérifié : contrôles des sous-écrans, menus contextuels, popover de la barre de menus, parcours réel avec VoiceOver activé.
- Lot I reste **partiel**. `STATUT: TERMINÉ` non écrit.

## Passage du 20/12 (passe mode sombre, macOS)

- Apparence basculée en sombre dans Réglages. **Remise en clair non faite** : l'écran s'est verrouillé avant le retour au mode clair. L'app reste en sombre ; à remettre en « Clair » (Réglages > Général) une fois l'écran déverrouillé.
- Discover (mode sombre) : lisible, chips sélectionnés compris (« All Models », « All Quants », « All », « Text »). Rien à corriger.
- Modèles (mode sombre) : lisible, « All » sélectionné lisible, liste et badges corrects. Rien à corriger.
- Documents (vide) et Skills (liste et détail) : lisibles en sombre.
- Compare (vide) : lisible en sombre (bouton « Run Comparison » visible).
- Non vérifié en sombre : Chat avec inspecteur, Réglages détaillés. Le verrouillage de l'écran a interrompu la passe.
- Lot I toujours partiel (VoiceOver réel, tests MCP sautés, voir passage précédent). `STATUT: TERMINÉ` non écrit.

## Passage du 20/12 (sans écran : constat mineur)

- `filterRow` (`ModelCenterView.swift`) : `Text(title)` interne masqué de VoiceOver (`accessibilityHidden`), le libellé est porté par le conteneur. Build macOS vert (`BuildProject`). Non vérifié à l'écran ni avec VoiceOver.
- Restent : passe sombre (chat avec inspecteur, Réglages détaillés), retour en « Clair », lot I (VoiceOver réel, tests MCP sautés), autres constats mineurs. `STATUT: TERMINÉ` non écrit.

## Passage du 21/12 (reprise du goal, vérification et bilan)

Commits au départ de ce passage : `905eb6c` (dernier commit de code, libellé du filtre masqué à VoiceOver).

Vérifié :
- `BuildProject` (MCP, My Mac, schéma `Local MLX`) : vert.
- `RunAllTests` (MCP, macOS) : 153/153 réussis, 0 échec, 0 ignoré. Première suite complète depuis `f7d4fb9` et `905eb6c`.
- Build iOS Simulator non relancé dans ce passage : le dernier build iOS vert date de `b96d0e0`, avant `905eb6c`. Le changement (`accessibilityHidden` sur un `Text`) ne touche pas la logique, mais ce n'est pas un build vérifié. À relancer.
- Apparence système : `AppleInterfaceStyle` absente de `defaults read -g`, donc macOS est en mode clair. Aucun réglage d'apparence n'existe dans les sources Swift. Le point « remise en clair » du passage précédent est donc résolu côté système.
- Constats mineurs du passage 20/12 : `Color.white` codé en dur dans `LocalMLXFilterChip` déjà corrigé (`f7d4fb9`) ; les clés « Send Quick Prompt » et « Scroll to bottom » sont présentes dans `Local MLX/Localizable.xcstrings` ; `accessibilityHidden` sur le `Text` de `filterRow` fait (`905eb6c`).

Lots, état à la fin de ce passage :
- A (Réglages) : partiel. Formulaire natif conservé, pieds de section faits. Passe mode sombre des sous-écrans non faite.
- B (Modèles) : partiel. Filtres et icônes faits. Pas de revue de mode sombre sur les fiches détaillées.
- C (Discover) : fait pour les trois groupes de puces (`dab5649`, `1d3a3b3`). Passe sombre faite.
- D (Documents) : fait (cartes en `localMLXSurface`, état vide vérifié).
- E (Skills) : fait (vue découpée, parcours vérifiés à l'écran en clair et en sombre).
- F (Compare, graphiques) : fait (`AXChartDescriptor` sur les deux graphiques, Compare vérifié).
- G (Historique et inspecteur) : historique fait (`8a9ea4a`, `f266219`). Inspecteur : **non reproduit**, aucun correctif ; passe sombre du chat avec inspecteur non faite.
- H (Menu bar et fenêtres secondaires) : fait (`MainWindowPresenter`). Popover de la barre de menus non capturé.
- I (Accessibilité et localisation) : **partiel**. Audit statique VoiceOver fait ; parcours réel avec VoiceOver non fait ; tests MCP avec faux client sautés (voir ci-dessous).

Sautés avec raison :
- Tests MCP avec faux client : demandent une abstraction autour de `LocalMCPClientService`, donc une modification de logique. Saut confirmé selon `docs/redesign-prompt.md`. À reprendre seulement avec accord explicite.

Restant avant `STATUT: TERMINÉ` :
1. Décision utilisateur : accepter ou non l'abstraction de `LocalMCPClientService` pour les tests MCP (changement de logique).
2. Parcours VoiceOver réel sur macOS et iOS, et passe sombre du chat avec inspecteur et des sous-écrans de Réglages. Demande un accès à l'écran (computer-use) et un écran déverrouillé.
3. Popover de la barre de menus : capture.
4. Build iOS Simulator à relancer (voir ci-dessus).
5. À valider sur appareil réel par l'utilisateur : rendu Dynamic Type, iPad en split view, comportement iOS avec modèles installés (aucun modèle sur le simulateur).

Revue : aucune nouvelle revue `swift-reviewer` dans ce passage. Le dernier passage de revue (20/12) n'a laissé aucun Critique ; l'Important 3 (découvrabilité des actions de sauvegarde sur iOS) reste « à valider ».

STATUT: BLOQUÉ
Raison : la fin de la tâche dépend de deux points qui ne peuvent pas être réglés sans l'utilisateur : (a) l'autorisation de modifier la logique pour les tests MCP, (b) un accès à l'écran pour le parcours VoiceOver réel et la passe sombre. Le reste est vérifié (153/153 sur macOS, build macOS vert).
Commande pour reprendre la passe iOS : lancer `BuildProject` après avoir basculé la destination sur un iPhone simulator (ou `xcodebuild build -scheme "Local MLX" -destination "generic/platform=iOS Simulator"` si le MCP échoue).

## Passage du 21/12 (suite : protocole MCP, iOS, tests)

Autorisation utilisateur reçue (chat) : modifications de logique acceptées pour ce passage.

Commits :
- `b85c165` MCP : protocole `LocalMCPServing` (servers, saveServer, deleteServer, discoverTools, callTool). L'acteur `LocalMCPClientService` l'implémente. Consommateurs typés `any LocalMCPServing` : `LocalChatViewModel` (mcpClient) et `MCPIntegrationsView` (service). `servers()` devient `async` ; la lecture disque est isolée dans `loadServers()`. `callTool` prend `sending [String: Any]` (erreur de concurrence Swift 6 sinon).
- Tests : `MCPServiceGuardTests` (4 tests) sur le vrai acteur, avec fichier temporaire, sans réseau ni processus : save/update/delete via le protocole, configuration invalide, serveur désactivé refusé, approbation exigée. Un faux client avait été écrit puis retiré : il ne testait que lui-même.

Vérifié :
- `BuildProject` macOS (My Mac) : vert.
- `RunAllTests` macOS : 157/157 réussis, 0 échec (153 avant + 4 nouveaux).
- `BuildProject` iOS Simulator (« Any iOS Simulator Device », MCP) : vert. Destination remise sur « My Mac » ensuite.

Lot I, état : tests MCP faits. Restent : audit VoiceOver sur appareil ou simulateur (parcours réel), passe sombre du chat avec inspecteur et des sous-écrans de Réglages, capture du popover de la barre de menus. Ces trois points demandent un accès à l'écran (computer-use), non accordé dans ce passage.

STATUT: BLOQUÉ
Raison : il ne reste que des vérifications visuelles et VoiceOver qui demandent l'accès à l'écran (approbation de l'utilisateur pour computer-use, écran déverrouillé).
Commande pour reprendre : ouvrir le scheme « Local MLX » sur My Mac, lancer l'app, puis accorder l'accès computer-use à Local MLX.

## Passage du 21/12 (accès computer-use accordé, passe écran)

Accès : Local MLX accordé (contrôle complet, demande de l'utilisateur). L'app était fermée, ouverte pour la passe.

Vérifié à l'écran :
- Chat en sombre, inspecteur ouvert (pleine résolution) : contenu complet, environ 290 pt, aucun texte coupé. **Lot G : le défaut ne se reproduit pas**, comme au passage du 20/12.
- Réglages en sombre : Général, Chat et génération, MCP et intégrations, Modèles et stockage. Lisibles, aucun défaut visible.
- Apparence : le réglage in-app Thème (Système / Clair / Sombre) était sur « Sombre », valeur du test. **Remis sur « Clair »** (le journal précédent parlait à tort de Réglages > Général). Le mode système macOS reste clair.

Non fait dans ce passage :
- Popover de la barre de menus : l'élément de barre de menus n'est pas exposé comme fenêtre de l'app (`app_list_windows` ne renvoie que la fenêtre principale). La capturer demande une capture plein écran, qui peut montrer des contenus sans rapport : non faite sans accord.
- Parcours VoiceOver réel : demande d'activer VoiceOver au niveau du système, réglage que je ne change pas sans accord. Vérification faite par l'arbre d'accessibilité : les contrôles de la barre d'outils et du composeur (Inspector, Hide Sidebar, New Conversation, Document Workspaces, Send Message, Load Model) ont un libellé. Les cartes et lignes de conversation ont un titre masqué dans l'arbre : non vérifiables à cette étape.
- Passe sombre de Performance et Compétences : non faite.

Build et tests : aucun code modifié dans ce passage (`fdc250c` reste la référence : build macOS vert, 157/157 ; build iOS Simulator vert).

STATUT: BLOQUÉ
Raison : deux points demandent une décision de l'utilisateur : (a) activer VoiceOver au niveau du système pour le parcours réel, (b) autoriser une capture plein écran pour le popover de la barre de menus.

## Passage du 21/12 (rendu « premium » : accueil du chat)

Retour utilisateur : l'UI ne fait pas encore premium et ne se rapproche pas des apps du marché.

Changement (vue seulement, aucune logique) : `ChatSupportViews.swift`, accueil du chat.
- Colonne centrée au lieu d'un bloc aligné à gauche en haut.
- Pastille d'état (« Ready on this device » / « Model will load… » + nom du modèle) en capsule, à la place de la ligne de texte.
- Titre en `largeTitle` semibold, texte d'accroche centré.
- Cartes de départ : pastille d'accent (`accentWash`), titre en semibold, rayon `panel` (16).
- Ligne d'aide `/skill…` centrée, en tertiaire.

Vérifié : `XcodeRefreshCodeIssuesInFile` sans problème ; `BuildProject` macOS vert ; app relancée et capturée (accueil centré, pastille, cartes).

Limites, à dire clairement : c'est une amélioration de l'accueil seulement. Ne sont pas encore retravaillés : barre latérale (historique plat avec noms de modèle en sous-titre, pas de groupes par date), barre d'outils (pastilles « Thinking On » et « Model Unloaded »), inspecteur, bulles de messages, typographie globale. L'écart avec Claude ou ChatGPT tient surtout à ces zones.

Pas de capture « avant » de cette vue : l'ancienne version n'a pas été conservée avant le build.

Tests : non relancés dans ce passage (changement de vue seul ; dernière suite complète 157/157 à `b85c165`).

## Passage du 21/12 (suite : barre latérale, direction « mélange Claude / ChatGPT »)

Direction retenue par l'utilisateur : mélange de Claude (ton chaleureux, typographie calme) et ChatGPT (historique groupé par date, barre d'outils sobre).

Changement (vue seulement, aucune logique) :
- `ContentView.swift` : « Recent Chats » est groupé par date de mise à jour : Today, Yesterday, Previous 7 Days, Older. Groupes vides masqués. Ordre décroissant. Les épinglées restent en tête, inchangées.
- `Localizable.xcstrings` : quatre clés ajoutées (Today, Yesterday, Previous 7 Days, Older), avec traduction française (Aujourd’hui, Hier, 7 derniers jours, Plus ancien). Ajout seul, +64 lignes.

Vérifié : `XcodeRefreshCodeIssuesInFile` sans problème sur `ContentView.swift` ; `BuildProject` macOS vert ; app relancée, groupes « Yesterday » et « Previous 7 Days » visibles dans la barre latérale.

Non fait dans ce passage : barre d'outils (« Thinking On », « Model Unloaded ») inchangée ; inspecteur non modifié ; bulles et typographie globale non revues. Les tests n'ont pas été relancés.

Prochaine étape : alléger la barre d'outils, puis refaire la capture de l'accueil et de la barre latérale.

## Passage du 21/12 (clôture de /goal « Fait tout ce qui n'a pas été fait »)

Retour utilisateur pendant le passage : la section « Workspace » casse l'affichage. Traité : `ContentView.swift` a un en-tête de groupe unique (`sidebarGroupHeader`) pour « Recent Chats », « Today / Yesterday / Previous 7 Days / Older » et « Workspace ». Même style (caption semibold, tertiaire), sans majuscules imposées. Les liens et leurs actions ne changent pas.

Vérifié :
- `XcodeRefreshCodeIssuesInFile` sans problème sur `ContentView.swift`.
- `BuildProject` macOS vert.
- `RunAllTests` macOS : 157/157 passés, 0 échec, 0 ignoré.
- `BuildProject` iOS Simulator (« Any iOS Simulator Device ») vert. Destination remise sur « My Mac ».
- App relancée : les quatre en-têtes ont le même style à l'écran.

Commits du passage : `8d10811`, `beb5533`, `4464a24`, `7c64e0d`.

Barre d'outils : évaluée, non modifiée. Les pastilles de statut sont déjà neutres (teinte secondaire, fond 11 %). L'accent de « Thinking On » sert à signaler l'état, donc il reste.

Non fait, et pourquoi :
- Captures « après » enregistrées dans `docs/redesign/after/` : non faites. Les captures ont été vues à l'écran mais pas écrites sur disque. Commande pour le faire, une fenêtre à la fois : `screencapture -l <CGWindowID> docs/redesign/after/accueil.png` (l'identifiant CGWindowID se lit avec `GetWindowID` ou par `screencapture -W`).

STATUT: BLOQUÉ pour les points suivants (nécessitent une action humaine, hors de la portée de l'agent) :
- VoiceOver réel : exige d'activer VoiceOver dans Réglages Accessibilité, puis de parcourir l'app. Commande : `open "x-apple.systempreferences:com.apple.preference.universalaccess?Vision"` (puis activer VoiceOver à la main).
- Capture du popover de la barre de menus : n'est pas une fenêtre de l'app. Une capture plein écran risque d'exposer du contenu hors app. Attend l'accord de l'utilisateur.

Non fait (sans blocage, reporté) : passage sombre sur Performance et Skills ; inspecteur fermé par défaut (déjà `false` dans `AppCoordinator`, l'état ouvert observé tient à une préférence restaurée, non vérifiée) ; « à valider » iOS (sauvegarde, Dynamic Type sur iPhone, split view iPad, appareil réel).

## Passage du 21/12 (fin de /goal : captures et points restants)

Capture « après » : `docs/redesign/after/accueil-barre-laterale.png` (zone de la fenêtre Local MLX, après `activate`). Une première tentative a capturé la fenêtre de l'app Claude : fichier supprimé. Le fichier n'est pas commité : il montre des titres de conversations et des noms de modèles de l'utilisateur.

Restant :
- Passage sombre sur Performance et Skills : non fait. Il faut passer Réglages > Apparence sur « Sombre », capturer les deux écrans, puis remettre le réglage d'origine (Clair). Le réglage est celui de l'utilisateur, donc non modifié sans accord.
- Points iOS « à valider » : non vérifiés sur appareil ni en simulateur. Commandes pour les lancer : `xcodebuild build -scheme "Local MLX" -destination "generic/platform=iOS Simulator"` (build seul). Dynamic Type, split view iPad et appareil réel demandent une session manuelle.

STATUT: BLOQUÉ pour VoiceOver réel (action de l'utilisateur dans Réglages Accessibilité), popover de la barre de menus (accord requis), passage sombre (réglage utilisateur), points iOS « à valider » (sur appareil).

## Passage du 21/12 (tentative de passage sombre, réglages restaurés)

Passage sombre (Performance et Skills) : NON RÉALISÉ.
- Réglage utilisateur passé sur « Sombre » pour le test, puis remis sur « Clair » (valeur d'origine).
- Une capture a été prise sans que Local MLX soit au premier plan : elle montrait Safari. Fichier supprimé, rien de cette capture n'est gardé.
- Un clic a basculé par erreur « Show Local MLX in menu bar » : remis sur activé (vérifié au zoom).
- Reste à faire : mettre Local MLX au premier plan (`osascript -e 'tell application id "com.theonoel.LocalMLX" to activate'`), puis Réglages > Apparence > Sombre, capturer Performance et Skills, puis remettre Clair.

Points iOS « à valider » : NON RÉALISÉS (Dynamic Type, split view iPad, appareil réel). Commande de build iOS déjà verte dans ce passage.

STATUT: BLOQUÉ pour le passage sombre (capture non fiable sans premier plan, deux tentatives faites) et pour les points iOS (sur appareil réel). VoiceOver réel et popover de la barre de menus restent en attente d'action de l'utilisateur.

## Passage du 21/12 (passage sombre terminé, iOS bloqué)

Passage sombre : FAIT.
- Réglages > Général > Apparence passé sur « Sombre » pour le test, puis remis sur « Clair » (valeur d'origine, vérifiée à l'écran).
- Captures prises fenêtre par fenêtre (`screencapture -l <CGWindowID>`), donc sans recouvrement : `docs/redesign/after/dark-performance.png` et `docs/redesign/after/dark-skills.png`. Non commitées : la barre latérale y montre des titres de conversations.
- « Show Local MLX in menu bar » : vérifié sur ON au zoom, aucun changement.

iOS « à valider » : Dynamic Type NON VÉRIFIÉ, iPad split view NON VÉRIFIÉ.
- Simulateur iPhone 17 (iOS 27.3), Dynamic Type réglé sur extra-extra-large puis remis sur large.
- Au lancement, l'app s'arrête avec SIGABRT : l'initialisation Metal de MLX (`mlx::core::metal::Device`, appelée par `get_active_memory`) abort dans le simulateur. Rapport : `~/Library/Logs/DiagnosticReports/Local MLX-2026-12-21-163337.ips`.
- Deux tentatives de lancement (simctl puis appui sur l'icône) : même résultat. Pas de troisième essai sans changement de code.
- Conséquence : aucune vue de l'app n'a pu être contrôlée en Dynamic Type sur iPhone, ni en split view iPad.

STATUT: BLOQUÉ pour Dynamic Type et iPad split view en simulateur (crash MLX au lancement). Commande pour reproduire : `xcrun simctl launch 72CAA50F-F298-4213-8E95-9D946F1DBF0D com.theonoel.LocalMLX`. À vérifier sur appareil réel iPhone et iPad.

Toujours en attente d'une action de l'utilisateur : VoiceOver réel (Réglages > Accessibilité) et accord pour la capture du popover de la barre de menus.

## Passage du 21/12 (iOS débloqué : crash simulateur, Dynamic Type, iPad)

- Crash au lancement sur simulateur : l'ancien build appelait `Memory.activeMemory` (MLX) avant les gardes `MLXDeviceGate` (commits `e4d2a36`, `0975556`, `4c29c2d`). Le build courant ne plante plus : lancement vérifié sur iPhone 17 (iOS 27.3).
- Dynamic Type extra-extra-large sur iPhone 17 : titre, sous-titre et boutons restent lisibles, sans rognage. Taille remise sur « large ».
- iPad Pro 13 (M5) : app lancée, barre latérale et contenu affichés. Correction : le bouton « New Chat » passait sur deux lignes puis était tronqué ; `ContentView.swift` le garde sur une ligne (`lineLimit(1)`, `minimumScaleFactor(0.7)`, `layoutPriority(1)`).
- Build macOS vert, `RunAllTests` : 157/157 passés.

NON VÉRIFIÉ : split view iPad à deux fenêtres (Stage Manager, multitâche). Seule la vue plein écran a été contrôlée.

STATUT: BLOQUÉ pour VoiceOver réel (action de l'utilisateur) et pour la capture du popover de la barre de menus (accord requis).

## Passage du 21/12 (split view iPad : BLOQUÉ)

- L'app ne désactive pas le multitâche (ni `UIRequiresFullScreen` ni `UISupportsMultitasking`) : la vue partagée est donc possible.
- Essai 1 : Safari ouvert sur l'iPad Pro 13 (M5) par `simctl openurl`. Essai 2 : glissement depuis le bas de l'écran pour ouvrir le dock. Le dock n'apparaît pas, Safari reste seul à l'écran.
- STATUT: BLOQUÉ pour la vue partagée à deux fenêtres. Commande pour reprendre : `xcrun simctl openurl 03263773-5598-4766-A331-BC5C204E21F5 "https://example.com"`, puis ouvrir le dock et glisser Local MLX sur le côté (à faire sur simulateur avec un geste d'appareil, ou sur un iPad réel).

## Passage du 21/12 (tentative autonome sur le popover et VoiceOver)

- Popover de la barre de menus : BLOQUÉ. `osascript` refuse l'accès d'assistance (erreur -1719, « not allowed assistive access ») : ouvrir l'icône de la barre de menus passe par System Events. L'icône n'apparaît pas dans l'arbre d'accessibilité de la fenêtre de l'app, donc l'outil de contrôle d'app ne peut pas la cliquer. Résoudre demande d'accorder l'accès d'assistance au terminal ou à l'outil : c'est une permission de sécurité, réservée à l'utilisateur. Commande pour l'utilisateur : `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"`.
- VoiceOver réel : BLOQUÉ. L'activation dépend de Réglages > Accessibilité, réglage système réservé à l'utilisateur.
- Split view iPad : BLOQUÉ (voir entrée précédente).

STATUT: BLOQUÉ pour le popover (permission d'assistance macOS), VoiceOver (réglage utilisateur), split view iPad (deux essais).

## Passage du 21/12 (barre latérale : icônes neutres)

- Choix : barre latérale neutre inspirée de Claude et ChatGPT. Les icônes de Workspace passent en `listItemTint(.monochrome)` ; le terracotta reste réservé au bouton « New Chat » et aux états actifs.
- Build macOS vert. Capture de la fenêtre : icônes uniformes (fenêtre inactive au moment de la capture, donc « New Chat » apparaît gris).
- NON FAIT : refonte complète de la disposition du workspace ; doublon du composeur et de « Skills » visible sur la capture avec « Loading Model », non reproduit (le modèle était déchargé, un seul composeur affiché).

## Passage du 21/12 (brief étendu, lots J à O)

- Reprise : branche `redesign`, statut des lots mis à jour (tableau, lots J à O).
- Lot K : `Views/KeyboardShortcutsView.swift` (liste groupée Général / Navigation / Chat / Modèles), `AppCoordinator.isShortcutsHelpPresented`, commande de menu Aide ⌘/ (`MyApp.swift`), action « Keyboard Shortcuts » dans la palette (présentation différée de 350 ms pour laisser la feuille de la palette se fermer), feuille dans `ContentView.swift`. Trois clés FR ajoutées (`Navigation`, `Show keyboard shortcuts`, `Reference of all shortcuts`). Aucune logique existante modifiée.
- Vérifié : `XcodeRefreshCodeIssuesInFile` sans problème sur les 3 fichiers Swift touchés ; `BuildProject` macOS vert.
- Non vérifié : rendu visuel. `RenderPreview` BLOQUÉ : « Not built with -Onone » (configuration Release active). Commande : basculer le schéma sur Debug, puis `RenderPreview` sur `Local MLX/Views/KeyboardShortcutsView.swift`.
- SAUTÉ « à valider » : instruction système par projet (Lot M), file de téléchargements (Lot N). Raison : elles exigent de changer la logique existante (prompt, service de téléchargement), interdit par la règle des nouvelles fonctions.
- Pas relancé : build iOS Simulator et suite de tests (étape 6, une seule fois en fin de lot).

À valider par l'utilisateur : VoiceOver réel, iPad physique, split view iPad, popover de la barre de menus, rendu du panneau de raccourcis sur iPhone.

STATUT: BLOQUÉ (pas TERMINÉ) : lots J, M, N, O incomplets, revue finale de l'étape 5 non faite pour ce passage.

## Passage du 21/12 (lot M : instruction par projet, autorisation du brief mis à jour)

Modèle de données (additif, aucune migration de fichier) :
- Schéma `LocalConversation` INCHANGÉ (`projectName` et `systemInstruction` existaient déjà, optionnels). Les anciennes conversations restent lisibles : test `readsLegacyConversation`.
- Nouveau `ProjectInstructionStore` (UserDefaults, clé `projectInstructions.v1`, dictionnaire nom de projet → instruction, 8 000 caractères max). Absent = aucun effet. Pas de migration.
- Nouveau `LocalConversationStore.applyDefaultSystemInstruction(_:id:)` : écrit l'instruction seulement si la conversation n'en a pas (test `appliesOnlyWhenEmpty`).
- `LocalChatViewModel.assignProject(_:instruction:for:)` : enregistre l'instruction du projet, affecte le projet, applique l'instruction aux chats sans instruction (conversation ouverte : via `updateSystemInstruction` existant). Logique de génération, chargement des modèles, API, MCP, widgets : non touchés.
- UI : feuille « Assign Project » avec champ « Project Instruction » (ContentView). Clés FR ajoutées.
- Limite : l'instruction du projet est copiée dans la conversation à l'affectation ; modifier ensuite l'instruction du projet ne met pas à jour les chats déjà affectés. Choix le plus simple et réversible.
- iCloud : l'instruction du projet ne se synchronise pas (la copie dans chaque conversation, si). À valider.

Vérifié : diagnostics sans problème ; `RunAllTests` macOS 160/160 (157 + 3 nouveaux).
Non vérifié : rendu de la feuille ; build iOS Simulator après ce lot (relancé au bilan).
Lot L (recherche) : l'index existant `store.search` couvre titres, modèles et messages (test existant) ; aucun changement nécessaire.
Lot N : comparaison existante (`ModelComparisonView`, deux modèles côte à côte) ; file de téléchargements toujours SAUTÉE : elle exige de modifier le service de téléchargement, interdit par le brief.

## Passage du 21/12 (reprise : rendu, diagnostic, lot O partiel, revue)

- Schéma : Run passé en Debug le temps du rendu (`RenderPreview`), puis restauré (fichier partagé non modifié dans le commit).
- Rendu `KeyboardShortcutsView` : clair et sombre, aucun défaut visible.
- Feuille « Assign Project » : NON rendue. `ContentView` n'a pas de `#Preview` et la feuille est imbriquée. À valider à l'écran.
- « 3 failures » du build iOS précédent : NON reproduit. `GetBuildLog` (dernier build) : succès, 0 entrée. `RunAllTests` macOS : 160/160, 0 échec, avant et après corrections. Cause non trouvée.
- Lot O : 11 clés FR manquantes ajoutées dans `Localizable.xcstrings` (LocalizationStatus : 11 `new` → 0).
- Revue `swift-reviewer` (diff `main...redesign`, Swift seul ; ChatView, ChatInspectorView, ModelComparisonView non revus) : 0 Critique.
  - Corrigé (Important) : `assignProject` enregistre désormais l'instruction projet seulement après `setProjectName` sans erreur.
  - Corrigé (Mineur, régression lot K) : menu Aide `CommandGroup(after: .help)` au lieu de `replacing`, pour garder l'aide système.
  - Corrigé (lot O) : en-têtes de groupes de la barre latérale marqués `.isHeader`.
  - Non retenu : écrasement du brouillon quand on choisit un projet existant (comportement voulu : il charge l'instruction du projet). Non trouvé dans le code : libellés `⌘N` en `verbatim` (`KeyboardShortcutsView` n'a pas ce code). Non corrigé : `recentConversationGroups` recalculé à chaque body (perf à mesurer, pas de constat prouvé). Non corrigé : `ProjectInstructionStore` appelé depuis MainActor, sans atomicité (acceptable en l'état, à surveiller).
- Builds : macOS vert, iOS Simulator (Any iOS Simulator Device) vert, après corrections.
- Tests : RunAllTests macOS 160/160.

Lot J (composeur et inspecteur) : NON FAIT dans ce passage (ChatView 895 lignes, ChatInspectorView 810 lignes ; refonte non lancée).
Lot N : comparaison existante (`ModelComparisonView`) conservée. File de téléchargements SAUTÉE, « à valider » (demande de modifier le service de téléchargement).
À valider par l'utilisateur : feuille « Assign Project » (clair et sombre), VoiceOver réel, iPad physique, split view iPad, popover de la barre de menus.

STATUT: BLOQUÉ (lot J non fait, lot N partiel, revue Important corrigée, builds et tests verts).
Commande pour reprendre : `git -C "Local MLX" status` puis relancer le lot J depuis `Local MLX/Views/ChatView.swift`.

## Passage du 21/12 (lot J : composeur, suite)

- Rendu `ChatComposerCard` (Preview « Composer » ajouté, schéma Debug le temps du rendu puis restauré en Release) : clair et sombre, aucun défaut de mise en page.
- Retouche : l'indication « Return to send · / for commands » passait en `.tertiary`, peu lisible en sombre ; passée en `.secondary` (contraste AA).
- Inspecteur (`ChatInspectorView`, 810 lignes) : NON revu dans ce passage.
- Composeur : la refonte complète n'est pas faite. L'existant (pièces jointes, commandes /, édition, dictée, Entrée) est conservé.
- Builds : macOS vert, iOS Simulator (Any iOS Simulator Device) vert. Tests : RunAllTests macOS 160/160.
- Historique : le libellé FR des 11 clés est un commit à part (`bac8d47`), non fusionné dans le lot K. Pas de réécriture d'historique.

STATUT: BLOQUÉ (lot J partiel : inspecteur non revu, refonte du composeur non faite ; lot N : file de téléchargements sautée ; à valider sur appareil).

## Passage du 21/12 (lot J : inspecteur)

- `3307128` Inspecteur (`ChatInspectorView`) : jetons d'espacement et séparateurs (`Spacing.lg`, `Surface.hairline`) au lieu de valeurs fixes ; bandeau de température en `warningTint` (plus de `Color.orange` littéral), rayon `Radius.control` ; éditeur du prompt système sur `Surface.subtle` ; état « No model selected » en carte compacte avec icône décorative masquée pour VoiceOver. Aucun texte nouveau, `Localizable.xcstrings` non modifié.
- Comportement inchangé : génération, chargement/déchargement, serveur API, MCP et widgets non touchés.

Vérifié :
- Build macOS (`BuildProject`, schéma `Local MLX`, Release) : vert.
- Diagnostics du fichier (`XcodeRefreshCodeIssuesInFile`) : aucun problème.

Non vérifié (bloque `STATUT: TERMINÉ`) :
- Rendu clair et sombre de l'inspecteur : `RenderPreview` refuse le build (« Not built with -Onone », configuration `-O`). Le schéma partagé a `LaunchAction` en `Release`. Un essai avec `LaunchAction` en `Debug` a échoué aussi : Xcode n'a pas pris le changement de schéma (2 essais, arrêt).
- Commande pour reprendre : passer `buildConfiguration` de `LaunchAction` à `"Debug"` dans `Local MLX.xcodeproj/xcshareddata/xcschemes/Local MLX.xcscheme`, rouvrir le workspace (`XcodeOpenWorkspace`) puis `RenderPreview` sur `Local MLX/Views/ChatInspectorView.swift` ; ajouter un `#Preview` temporaire (modèle chargé et sans modèle) et le retirer avant commit ; remettre `Release` et vérifier `git diff` sur le schéma.

STATUT: BLOQUÉ (lot J inspecteur : code commité en `3307128`, build macOS vert, rendu clair/sombre non fait ; reprise : commande ci-dessus).

## Passage du 21/12 (checklist 1 à 6)

- Étape 1 : schéma partagé `Local MLX Preview` (Run = Debug), commit `a46dc5a`. Le schéma `Local MLX` reste Release. `RenderPreview` réussi sur `ChatInspectorView` (chargé et sans modèle, clair et sombre) et `KeyboardShortcutsView` (sombre ; clair au 2ᵉ essai, en mode interactif). Aucun défaut visible retenu. Previews temporaires retirés avant commit.
- Étape 2 (lot J) : rendu de l'inspecteur validé. Aucune refonte supplémentaire.
- Étape 3 (lot O) : `foregroundStyle(.tertiary)` remplacé par `.secondary` dans 12 fichiers de `Views/` (commit `b2d5431`), pour le contraste AA. Aucune clé manquante en FR (`Localizable.xcstrings`, 0 entrée sans traduction). Polices fixes restantes : uniquement des icônes décoratives. VoiceOver : libellés présents sur les boutons de la barre du composeur ; pas d'audit complet.
- Étape 4 (lot N) : `ModelComparisonView` et la fiche modèle existent. Aucun changement. File de téléchargements non touchée. Rendu non fait.
- Étape 5 : `BuildProject` macOS vert. `BuildProject` iOS Simulator (Any iOS Simulator Device) vert. `RunAllTests` 160/160. Schéma actif remis sur `Local MLX`, destination `My Mac`.

Non vérifié :
- Feuille « Assign Project » (`ContentView.swift`, vue privée sans `#Preview`) : pas rendue.
- Inspecteur chargé en sombre : non rendu (clair chargé et sombre vide validés).
- Lot N : rendu comparaison et fiche non fait.
- VoiceOver réel, iPad physique, split view, popover de la barre de menus.

STATUT: BLOQUÉ (feuille « Assign Project » non rendue : vue privée sans preview. Reprise : ajouter temporairement un `#Preview` qui affiche la feuille de `ContentView.swift`, schéma `Local MLX Preview`, `RenderPreview`, puis retirer le preview avant commit.)

## Passage du 21/12 (fin de refonte : points 1 à 6)

- Étape 1 (feuille « Assign Project ») : extraite dans `Local MLX/Views/ProjectAssignmentSheet.swift` (bindings et callbacks, comportement identique). `ContentView` n'appelle plus qu'elle. Rendu via `RenderPreview` (schéma Local MLX Preview, Debug) : clair et sombre, aucun défaut visible. Commit `372023e`.
- Étape 2 (inspecteur) : rendu sombre `ChatInspectorView` sans modèle (aperçu temporaire, retiré, fichier revenu à l'état commité). Aucun défaut de mise en page. Le bandeau « Debug build active » n'apparaît qu'en Debug.
- Étape 3 (lot N) : `ModelComparisonView` rendue en sombre avec deux modèles de démonstration (aperçu temporaire, retiré) : mise en page correcte. Fiche modèle : NON rendue dans ce passage. File de téléchargements : non touchée (service de téléchargement exclu par consigne).
- Étape 4 (revue) : diff limité à `ContentView` et la nouvelle vue. Pas de `@MainActor` nouveau, pas de tâche retenue au-delà de la sauvegarde existante. Pas de sous-agent : revue faite à la main, aucun constat Critique ou Important.
- Étape 5 : `BuildProject` macOS (schéma Local MLX, Release) vert ; `BuildProject` iOS Simulator (Any iOS Simulator Device) vert ; `RunAllTests` une fois : 160/160. Destination remise sur My Mac.
- Étape 6 : code commité dans `372023e` (2 fichiers). `xcuserdata/` non commité.

Non vérifié :
- Fiche modèle (lot N) : rendu non fait.
- Téléchargements (lot N) : sautés, service exclu.
- VoiceOver réel, iPad physique, split view, popover de la barre de menus : à valider sur appareil.

STATUT: partiel (fiche modèle non rendue à ce passage ; reprise et résultat dans le passage suivant).

## Passage du 21/12 (fiche modèle, lot N : rendu et reprise du statut)

- Fiche modèle (`ModelCatalogDetailSheet`) : n'avait pas de `#Preview`. Ajout de deux aperçus de démonstration dans le même fichier : « Model Details » (modèle non installé) et « Model Details, downloading » (téléchargement en cours).
- Rendus via `RenderPreview` (schéma `Local MLX Preview`, Debug) : clair et sombre. Aucun défaut de mise en page visible : titres, chips, boutons, notice, lignes d'estimation et progression lisibles.
- Libellé « Downloading model weights… » : examiné, rien de tronqué (la chaîne source se termine par « … »). Aucune modification de `ModelCatalogRow.swift`.
- Génération, chargement/déchargement, serveur API, MCP, widgets et Live Activity : non touchés.
- Statut du passage précédent corrigé : « TERMINÉ » devient « partiel » tant que la fiche n'était pas rendue ; le point est maintenant vérifié.

Vérifié :
- Build macOS (`BuildProject`, schéma `Local MLX`, Release) : vert.
- Build iOS Simulator (`Any iOS Simulator Device`, schéma `Local MLX`) : vert.
- `RunAllTests` macOS : 160/160.

Non vérifié :
- VoiceOver réel, iPad physique, split view, téléchargement réel sur appareil.

STATUT: TERMINÉ (fiche modèle rendue clair et sombre, builds et tests verts ; non vérifié : VoiceOver, iPad, téléchargements sur appareil).

## Passage du 24/12 (nouvelle forme : barre latérale, composeur, réglages, tiroir iPhone)

- Coque refaite sur le modèle de captures fournies, avec une mascotte et des textes propres à Local MLX.
- Vérifié : build macOS et iOS Simulator, 160/160 tests, rendus du chat (clair, sombre) et d'une page de réglages, parcours sur simulateur iPad et iPhone 17.
- Non vérifié : app macOS lancée (barre latérale vue sur iPad seulement), conversations réelles avec modèle chargé, VoiceOver, appareil physique.
