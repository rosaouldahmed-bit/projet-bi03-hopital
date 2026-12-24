# Bilan chiffré des anomalies du fichier enquetes_satisfaction_hopital.csv

Valeurs vérifiées en rejouant les règles de `usp_Preparer_Staging` sur le CSV et sur l'OLTP simulé (graine 20260101). Valeurs confirmées par le script `09_Controles_Faits.sql` après exécution de Pkg_03 (95 VALIDE, 4 QUARANTAINE, 1 REJET).

## Synthèse

| Catégorie | Nombre de lignes | Détail |
|---|---|---|
| Lignes du CSV brut | 100 | |
| Chargées sans modification | 88 | 95 valides − 7 corrigées |
| Chargées après correction | 7 | service 2 · référence 1 · date 3 · appréciation vide 1 |
| Mises en quarantaine | 4 | doublon 1 · date impossible 1 · note manquante 1 · note hors échelle 1 |
| Rejetées | 1 | consultation inexistante |
| **Total** | **100** | 88 + 7 + 4 + 1 |

## Détail ligne par ligne

| Ligne | Anomalie | Traitement | Statut |
|---|---|---|---|
| ENQ-010 | `Ref_Consultation = CON-999`, absente de l'OLTP | Ligne écartée | REJET |
| ENQ-022 (2e ligne) | `Ref_Enquete` en double (ENQ-023 absente) | 1re occurrence conservée | QUARANTAINE |
| ENQ-029 | Date impossible `31/02/2026` | Aucune date déductible | QUARANTAINE |
| ENQ-048 | `Note_Accueil` vide | On n'invente pas de note | QUARANTAINE |
| ENQ-054 | `Note_Prise_Charge = -5`, hors échelle 1-5 | Valeur non interprétable | QUARANTAINE |
| ENQ-017 | `Code_Service = SRV-999`, inexistant | Service repris de la consultation | VALIDE (corrigée) |
| ENQ-076 | `Code_Service` vide | Service repris de la consultation | VALIDE (corrigée) |
| ENQ-041 | Référence `" con-042 "` (espaces, minuscules) | TRIM + UPPER | VALIDE (corrigée) |
| ENQ-034 | Date `04/05/2026` (ambiguë) | Lue JJ/MM/AAAA → 04/05/2026 | VALIDE (corrigée) |
| ENQ-062 | Date `2026/04/17` | Convertie en 2026-04-17 | VALIDE (corrigée) |
| ENQ-082 | Date `15-06-2026` | Convertie en 2026-06-15 | VALIDE (corrigée) |
| ENQ-070 | `Appreciation_Globale` vide | Membre inconnu, clé 0 « Non renseigné » | VALIDE (clé 0) |

## Limites à signaler dans le rapport

1. **Date ambiguë.** `04/05/2026` peut se lire 4 mai ou 5 avril. La lecture JJ/MM/AAAA (usage algérien, cohérente avec `15-06-2026`) est retenue ; la consultation CON-035 a été simulée le 05/04/2026, ce qui rend les deux lectures compatibles.
2. **Consultations enquêtées plusieurs fois.** 39 consultations ont deux réponses dans le CSV brut (78 lignes), dont 37 parmi les 95 réponses chargées dans Fact_Satisfaction (74 lignes). Les deux sont conservées (grain : une réponse) ; on n'agrège jamais les deux faits dans une même jointure, et le taux de couverture compte les consultations distinctes.
3. **Notes et appréciation globale incohérentes.** Le fichier est synthétique : par exemple ENQ-005 a les notes 1 / 1 / 1 et l'appréciation « Satisfait », ENQ-020 a 1 / 1 / 1 et « Très satisfait ». Le KPI « taux de satisfaction globale » doit être présenté avec cette réserve.
