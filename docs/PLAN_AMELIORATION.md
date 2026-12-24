# Plan d'amélioration — Local MLX

Date : 24 décembre 2026
Sources : trois audits en lecture seule (architecture ; logique, sécurité et performance ; interface) et des captures sur simulateurs iPad et iPhone.

**Repères**
- **[V]** : constat relu dans le code. **[A]** : signalé par un audit, pas encore recontrôlé. Rien ici n'a été reproduit à l'exécution.
- Effort : **S** (un ou deux fichiers), **M** (plusieurs fichiers), **L** (changement de structure).
- Chemins relatifs à `Local MLX/`.

## Ordre des lots

| Lot | Sujet | Pourquoi à cette place |
|---|---|---|
| 1 | Données, confidentialité, sécurité | Perte de données et fuite possibles |
| 2 | Voix et mémoire de l'appareil | Défauts du code vocal le plus récent |
| 3 | Affichage | Le plus visible pour l'utilisateur |
| 4 | Moteur, logique et tests | Prépare les découpages |
| 5 | Modularité | Sans risque une fois les tests en place |
| 6 | Nouvelles fonctions | Sur une base saine |

Chaque lot se termine par un build Mac et iOS, les tests et un commit local.

## Lot 1 — Données, confidentialité, sécurité

| # | Problème | Correction | Où | Effort |
|---|---|---|---|---|
| 1.1 | L'aperçu d'artefact insère sa règle de sécurité (CSP) après le premier `<head`, même dans un commentaire : le contenu peut alors accéder au réseau [V] | Placer la règle avant tout contenu du modèle et bloquer le réseau avec `WKContentRuleList` | `Views/ArtifactPreviewSheet.swift:256` | S |
| 1.2 | Le résultat d'un outil est relu comme une réponse du modèle : un titre d'événement contenant `<tool_call>` déclenche un appel [V] | N'analyser que le texte produit après le résultat | `Services/Chat/LocalChatViewModel+Generation.swift:303`, `Models/LocalToolCall.swift:117` | S |
| 1.3 | Changer de chat réenregistre un chat inchangé et peut écraser la version iCloud plus récente [V] | Ne pas sauvegarder un chat inchangé ; fusionner avant l'envoi | `Services/Chat/LocalChatViewModel+Conversations.swift:253,333`, `Services/Sync/iCloudConversationSyncService.swift:291` | M |
| 1.4 | Après l'approbation d'un outil : réponse non envoyée à iCloud, échec si le modèle a été déchargé, chargement en attente oublié [V] | Vérifier le modèle avant l'outil et réutiliser la fin de génération normale | `Services/Chat/LocalChatViewModel+MCP.swift:68` | M |
| 1.5 | Brouillon, pièces jointes et comparaison perdus en changeant de section [V] | Sortir cet état des vues (`ComposerModel` détenu par le coordinateur) | `Views/ChatView.swift:76`, `Views/ModelComparisonView.swift:81` | M |
| 1.6 | Un texte partagé remplace le brouillon [V] ; deux partages n'en gardent qu'un [A] | Ajouter au brouillon, mettre les partages en file | `Views/ChatView.swift:196` | S |
| 1.7 | Des chats supprimés peuvent revenir si la synchro est coupée ou échoue [A] | Garder les suppressions en local et les renvoyer | `Services/AppCoordinator.swift:152` | M |
| 1.8 | Revenir à un ancien dossier d'historique remet d'anciennes versions [A] | Fusionner par identifiant et date | `Services/LocalConversationStore.swift:142` | M |
| 1.9 | Copies de conflit créées pendant une régénération, puis marque perdue [A] | Exclure le chat actif pendant la génération, conserver le champ | `Services/Sync/ConversationSyncMerger.swift:53` | S |
| 1.10 | La mémoire personnelle part dans iCloud dès que la synchro des chats est active [V] | **Recommandé :** la désactiver par défaut (revient sur un choix fait à sa création) | `Services/Sync/ICloudSyncController.swift:107` | S |

**Terminé quand :** un test reproduit puis bloque 1.1, 1.2, 1.3 et 1.7.

## Lot 2 — Voix et mémoire de l'appareil

| # | Problème | Correction | Effort |
|---|---|---|---|
| 2.1 | Les modèles vocaux ne sont jamais déchargés (jusqu'à environ 2 Go en plus du modèle de chat) [V] | Décharger après usage, sur alerte mémoire et avant de charger un modèle de chat | S |
| 2.2 | Supprimer une voix en cours d'usage la retélécharge sans demande [V] | Arrêter les usages ; refuser tout chargement d'un modèle non installé | S |
| 2.3 | Pendant la transcription Whisper, « Envoyer » reste actif et l'ancien brouillon peut revenir [V] | Bloquer l'envoi ; insérer dans le brouillon actuel du même chat | S |
| 2.4 | Sur iOS, la génération et la voix continuent en arrière-plan sur le GPU (arrêt de l'app plausible) [V pour le chemin] | Arrêter et attendre toute inférence au passage en arrière-plan | M |
| 2.5 | Lecture et dictée se gênent ; l'annulation d'une lecture efface l'état de la suivante [A] | Identifier chaque lecture, rendre les deux modes exclusifs | S |
| 2.6 | Aucun modèle vocal n'a encore été installé ni lancé | Essai réel : téléchargement, progression, qualité, suppression, fichier de voix de Pocket TTS | M |

L'essai 2.6 télécharge environ 380 Mo depuis Hugging Face (Soprano et Whisper Tiny) et demande votre accord.

## Lot 3 — Affichage

### Règles visuelles communes
1. Quatre styles de texte (titre, section, corps, détail), définis une fois.
2. Espacements 4, 8, 12, 16, 24, 32 ; marges de 16 sur iPhone, 24 ailleurs.
3. Trois arrondis : 10 (contrôles), 16 (cartes), 26 (zone de saisie).
4. Liquid Glass seulement sur la zone de saisie, les barres et les menus.
5. Une seule carte, avec bordure et sans ombre.
6. Un seul composant « puce » ; bouton principal en capsule.
7. Bleu pour l'action et la sélection ; états avec icône, texte et couleur contrastée.
8. Listes sur deux lignes au plus.

Aujourd'hui : environ 400 réglages de police écrits à la main et la carte commune presque jamais utilisée [V].

### Écran par écran

| # | Écran | À changer | Effort |
|---|---|---|---|
| 3.1 | Tous | Appliquer les règles ci-dessus, en commençant par le chat et les réglages | L |
| 3.2 | iPhone, chat | Ajouter « Nouveau chat » en haut à droite [V] | S |
| 3.3 | Accueil | Suggestions coupées au bord sur iPad [V, capture] : passer en grille. Expliquer le bouton « Configure » grisé [V, capture] | S |
| 3.4 | Messages | Garder Copier, Régénérer, Lire et « … » ; menu contextuel ; accès clavier et VoiceOver sur Mac [A] | M |
| 3.5 | Barre latérale | Masquer « Projects » vide ; titres plus lisibles [V, capture] ; balayage pour épingler et supprimer [A] | S |
| 3.6 | Compare | Copier une réponse, la poursuivre dans un chat [A] | M |
| 3.7 | Réglages Mac | Une seule structure entre la fenêtre principale et ⌘, [A] | M |
| 3.8 | Mémoire | Afficher « Mémorisé · Annuler » ; montrer les erreurs ; confirmer « Forget » et la suppression d'une voix [A] | S |
| 3.9 | Accessibilité | Contraste en mode sombre, plafond des boutons avec les grandes polices, annonces VoiceOver de fin et d'échec [A] | M |
| 3.10 | Arabe | Code, tableaux et formules de gauche à droite ; chevrons adaptés [A] | S |
| 3.11 | Traductions | `%lld conversations` et `%lld tools` non traduits en 6 langues [V] ; pluriels (« 1 models ») [A] | M |
| 3.12 | Mac | Revue visuelle complète : aucun écran Mac n'a été capturé | M |

**Terminé quand :** captures avant et après sur iPhone, iPad et Mac, en clair, sombre, grande police et arabe.

## Lot 4 — Moteur, logique et tests

| # | Travail | Effort |
|---|---|---|
| 4.1 | Protocole `ChatEngine` et faux moteur pour tester édition, régénération, outils et comparaison. **En premier.** | M |
| 4.2 | Un seul exécuteur de tour (flux, outils, finalisation) | M |
| 4.3 | Un seul chargement de modèle : la barre de menus et les App Intents oublient le modèle brouillon [V] | S |
| 4.4 | Un arbitre unique du moteur : la comparaison peut coexister avec un second modèle [V] | M |
| 4.5 | L'historique passe par le view model au lieu d'écrire dans le magasin [A] | S |
| 4.6 | Clés de préférences centralisées | S |

## Lot 5 — Modularité

| # | Travail | Effort |
|---|---|---|
| 5.1 | Découper `LocalChatViewModel` (environ 2 100 lignes) : conversation, modèle, génération, mesures | L |
| 5.2 | Découper `LocalChatEngine` (1 746 lignes) : verrou GPU, benchmark, Apple, API externe | M |
| 5.3 | Sortir la sauvegarde de `LocalConversationStore`, le codec HTTP de `LocalAPIServer`, la recherche des espaces de documents | M |
| 5.4 | Un conteneur de dépendances ; plus de singletons par défaut | M |
| 5.5 | Supprimer le code mort, isoler le code propre à macOS et Live Activity | S |
| 5.6 | Ranger `Services/` (24 fichiers en vrac) ; sortir la langue du fichier de thème | S |
| 5.7 | Paquet Swift sans MLX : **plus tard**, après 5.1 à 5.4 | L |

À laisser tel quel : la machine à états des opérations, le moteur et les magasins en acteurs, les coques iOS et macOS.

## Lot 6 — Nouvelles fonctions

| # | Fonction | Effort |
|---|---|---|
| 6.1 | Chat éphémère (ni historique, ni mémoire, ni Spotlight), verrouillage Face ID en option | M |
| 6.2 | Conversation vocale mains libres (après le lot 2) | M |
| 6.3 | Transcription d'un fichier audio, puis résumé et questions | M |
| 6.4 | Projets complets : instructions, documents, modèle par défaut | M |
| 6.5 | Raccourci global Mac : réécrire ou traduire la sélection | M |
| 6.6 | Recherche par le sens dans l'historique, avec citations | L |
| 6.7 | Application Apple Watch | L |

## Reste en attente
- Extension de partage : ajouter le compte dans Xcode > Settings > Accounts, puis lancer `python3 tools/enable-share-extension.py`.

## Non couvert par les audits
Peu ou pas lus : widgets, Live Activity, Spotlight, import des skills, catalogue et bibliothèque de modèles, plusieurs pages de réglages, le contenu des tests et les dépendances MLX.
