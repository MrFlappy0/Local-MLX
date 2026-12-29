# Phase 2 : comparatif et idées (29/12/2026)

## Méthode

Pages officielles lues le 29/12/2026. « oui » ou « partiel » : la page le dit. « ? » : la page lue ne le dit pas, ce qui ne prouve pas l'absence. La colonne Local MLX vient du code.

| Fonction | Local MLX | Claude | ChatGPT | LM Studio | Ollama | Jan | Msty | Private LLM | Locally AI |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Projets | oui | oui | oui | ? | ? | oui | ? | ? | ? |
| Recherche dans l'historique | oui | ? | partiel | ? | ? | ? | ? | partiel (titres) | ? |
| Questions sur documents | oui | ? | partiel | ? | partiel | partiel | partiel | oui | ? |
| Comparaison côte à côte | oui | ? | ? | ? | ? | ? | oui | ? | ? |
| Prompts enregistrés | oui | ? | ? | ? | ? | ? | partiel | partiel | ? |
| Voix | oui | partiel | oui | ? | partiel (lecture) | ? | ? | oui | oui |
| Raccourci global | oui | oui | ? | ? | ? | ? | ? | ? | ? |
| Widgets, partage, Raccourcis/Siri | oui | ? | partiel | ? | ? | ? | ? | ? | oui (Siri, Raccourcis) |
| Conseil « tient en mémoire » | partiel (estimation) | sans objet | sans objet | oui | ? | oui | ? | ? | ? |
| MCP ou outils | oui | oui | partiel | ? | partiel | oui | partiel | ? | ? |
| API locale | oui | ? | ? | partiel | partiel | oui | partiel | oui | ? |

Versions lues : LM Studio 0.4.32 (19/12), Jan 0.8.8 (28/10), ChatGPT notes du 23/12, Claude changelog du 22/12, blog Ollama du 16/11, Private LLM testé en 12/2026.

Sources : [LM Studio](https://lmstudio.ai/changelog/lmstudio), [Ollama](https://ollama.com/blog), [Jan](https://www.jan.ai/changelog), [Msty](https://msty.ai/), [Private LLM](https://privatellm.app/), [Locally AI](https://locallyai.app/), [ChatGPT](https://help.openai.com/en/articles/6825453-chatgpt-release-notes), [Claude](https://claude.com/changelog), [Claude, téléchargement](https://claude.com/download).

## Ce que ça change

- La liste du plan (projets, recherche, documents, comparaison, prompts, voix, raccourcis, widgets, partage) **existe déjà** dans Local MLX. Le retard n'est pas dans les fonctions mais dans leur découverte et leur présentation.
- Le marché local avance sur deux points : dire avant le téléchargement si un modèle tiendra (LM Studio, Jan), et utiliser les modèles du Mac depuis le téléphone (LM Studio : LM Link, Bionic pour iOS).
- Locally AI annonce rejoindre LM Studio : le concurrent natif Apple le plus proche va se renforcer.

## Nouvelles fonctionnalités, classées valeur/coût

Coût : S environ un jour, M quelques jours, L plus d'une semaine.

| Rang | Idée | Valeur | Coût | Ce qui existe déjà | Risque |
| --- | --- | --- | --- | --- | --- |
| 1 | **Budget mémoire visible** : avant de télécharger et pendant la conversation, poids + contexte comparés à la mémoire de cet appareil, avec un conseil clair | Haute | S-M | estimations, graphique mémoire | promettre trop : toujours dire « estimation » |
| 2 | **Vitesse mesurée ici** : tok/s, chargement et premier token de chaque modèle sur cet appareil, dans le sélecteur et le catalogue | Haute | S | tok/s par réponse, benchmarks | aucun |
| 3 | **Page projet** : consigne, documents, skills et conversations au même endroit | Haute | M | consigne, skills, espace de documents par projet | faible |
| 4 | **Dossier comme base de documents** (Mac), réindexé quand il change | Haute | M | extraction, OCR, index local (fichiers un à un) | droits d'accès au dossier |
| 5 | **Importer l'historique** exporté de ChatGPT ou Claude | Moyenne | M | magasin de conversations | formats non garantis |
| 6 | **Modèles du Mac depuis l'iPhone et l'iPad** sur le réseau local | Très haute | L | API locale (127.0.0.1) | ouvre un port au réseau : appairage, chiffrement, promesse de confidentialité à réécrire |
| 7 | **Exécution de code** en bac à sable | Moyenne | L | aperçu des artefacts | règles App Store |

**Recommandation : 1, 2, 3 et 4.** Ils renforcent ce que seul un modèle local permet (connaître sa machine, lire ses fichiers sans les envoyer). La 6 mérite un projet à part, après la refonte.
