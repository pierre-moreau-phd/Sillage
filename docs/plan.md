# Sillage — plan et suivi

| Lot | Contenu | Dépend de | État |
| --- | --- | --- | --- |
| S0 | Squelette Flutter, dépendances, Android, contrat du domaine en signatures, coquille, outils | — | fait |
| S1 | Domaine : nettoyage, statistiques, direct, records, segments, chaleur, GPX/TCX/FIT, tests | S0 | à faire |
| S2 | Données (SQLite, tracés, sauvegarde) + enregistrement (GPS, service, journal) + écran Enregistrer | S0 | à faire |
| S3a | Activités : liste, détail, carte, graphiques, export, création de segment | S1, S2 | à faire |
| S3b | Progrès, records, segments, carte de chaleur, import (archive Strava), réglages | S1, S2 | à faire |
| S4 | Relecture indépendante + essai complet sur l'émulateur | S3 | à faire |
| S5 | Corrections, captures, bilan | S4 | à faire |

S1 et S2 en parallèle, puis S3a et S3b en parallèle.

## Journal

- 09-12 : S0 lancé. Cadrage, contrat (`docs/architecture.md`), décisions 001 et 002.
- 09-12 : S0 livré (branche du développeur) : squelette, contrat du domaine en code (`lib/domain/`), coquille à
  trois onglets, sorties GPX de test, `tool/rejouer_gpx.sh`. `permission_handler` gardé en 12.0.3 (la 13 exige
  AGP 9). Émulateur presque plein : l'APK de débogage (150 Mo) ne s'y installe pas.
