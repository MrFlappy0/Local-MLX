# Contribuer à Local MLX

Merci de votre intérêt pour **Local MLX** ! Avant de proposer une modification, veuillez lire ce guide ainsi que [Agent.md](Agent.md).

---

## Prérequis techniques

- Mac **Apple Silicon**
- **Xcode 27.2+** (SDK macOS 27.2 et iOS 27.2)
- Swift 6 (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`)

---

## Conventions du projet

1. **Langue** :
   - Les noms de types, propriétés et API Swift restent en **anglais**.
   - L’interface utilisateur, les messages d’erreur localisés et la documentation utilisateur sont en **français**.
   - Tout texte visible nouveau ou modifié doit être ajouté dans `Local MLX/Localizable.xcstrings` en anglais (clé source) et en français.
2. **Architecture & Concurrence** :
   - Isoler les opérations disque et la session MLX dans des acteurs (`LocalChatEngine`, `LocalConversationStore`, `LocalDocumentWorkspaceStore`).
   - Marquer `nonisolated` les types de domaine `Codable`/`Sendable` purs et expliciter chaque `import`.
   - Ne jamais bloquer le thread principal pendant le chargement de modèles ou l’extraction de documents.
3. **Confidentialité & Intégrité des données** :
   - Ne jamais transmettre de conversations, prompts ou extraits de documents à un service externe (hors action explicite de l’utilisateur sur une fonctionnalité dédiée comme iCloud Drive).
   - Ne jamais télécharger ni sélectionner silencieusement un modèle au démarrage ou dans les tests.
   - Traiter tout fichier, manifeste ou dépôt externe comme une entrée non fiable.
4. **Tests** :
   - Écrire des tests déterministes avec **Swift Testing** dans `Local MLXTests/` sur des dossiers temporaires isolés.
   - Ne jamais utiliser de téléchargement réseau réel ni de données personnelles dans les tests.

---

## Validation locale avant Pull Request

```bash
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" test
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "generic/platform=iOS Simulator" build
git diff --check
```
