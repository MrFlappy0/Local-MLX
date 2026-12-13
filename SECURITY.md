# Politique de sécurité et de confidentialité — Local MLX

## Modèle de confidentialité

Local MLX est conçu pour exécuter des LLM localement sur appareils Apple en limitant strictement la surface réseau :

- **Inférence locale** : les prompts, réponses et traces de raisonnement sont calculés sur l’appareil via MLX.
- **Documents & espaces documentaires** : les PDF, images, textes, Markdown et CSV sont extraits localement (PDFKit / Vision). Les extraits sont encapsulés comme données de référence non fiables dans les prompts.
- **Accès réseau explicites uniquement** :
  - Découverte et téléchargement de modèles depuis Hugging Face sur action explicite de l’utilisateur.
  - Synchronisation iCloud Drive des conversations strictement opt-in (désactivée par défaut, sans envoi des modèles ni des fichiers sources).
- **Serveur API locale (`LocalAPIServer`)** :
  - Désactivé au démarrage.
  - Écoute uniquement sur `127.0.0.1` (loopback IPv4).
  - Exige un jeton Bearer éphémère régénéré à chaque démarrage et limite la taille des en-têtes (16 Ko) et du corps (1 Mo).
  - Ne sauvegarde aucune requête API dans l’historique de chat.
- **Entrées non fiables** : les imports de modèles vérifient les liens symboliques, la traversée de chemins et les index de fragments ; les historiques corrompus sont mis en quarantaine avant toute récupération.

---

## Signaler une vulnérabilité

Si vous identifiez une faille de sécurité, une fuite de données ou un contournement d’isolation :

1. **N’ouvrez pas d’issue publique** contenant des détails exploitables.
2. Utilisez l’onglet **Security Advisories** du dépôt GitHub (ou contactez directement le mainteneur `@MrFlappy0`).
3. Décrivez les étapes de reproduction, les versions macOS/iOS concernées et l’impact estimé.
