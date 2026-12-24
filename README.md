# Projet BI 03 – Analyse de l'activité et de la qualité des services hospitaliers

Université Mouloud Mammeri de Tizi-Ouzou (UMMTO) · 4e année Ingénieur – Intelligence Artificielle · Module Business Intelligence
Enseignantes : Mme Roza Lachi et Mme Samia Lazib · Année universitaire 2026-2027

## Membres du groupe

| Nom | Prénom |
|---|---|
| OULD AHMED | Rosa |
| BOUSSOUEL | Fatma |
| SI MOUSSI | Chaima |
| DJEMAI | Lynda |

Section : IA

## Objectif

Construire une chaîne décisionnelle complète (source → ODS → entrepôt → cube → tableau de bord) pour un hôpital, afin de :

- suivre l'activité des services (nombre de consultations, durée, délai d'attente) ;
- mesurer la satisfaction des patients à partir d'une enquête (fichier CSV) ;
- **comparer l'attente mesurée et l'attente perçue** par service, pour repérer les services à améliorer en priorité.

## Outils utilisés

| Outil | Rôle |
|---|---|
| SQL Server 2025 + SSMS | Bases Hopital_OLTP, ODS_Hopital, DW_Hopital ; scripts de contrôle et requêtes |
| Python 3 (module `pyodbc`) | Alimentation de la base source Hopital_OLTP |
| SSIS (Visual Studio 2022) | ETL : 3 packages Source → ODS → DW |
| SSAS multidimensionnel (instance `localhost\MULTIDIM`) | Cube OLAP `Cube_Hopital` |
| Power BI Desktop | Tableau de bord connecté en direct au cube |
| Git / GitHub Desktop | Travail en groupe et partage des fichiers |

## Organisation du dépôt

| Dossier | Contenu |
|---|---|
| `01_Base_de_donnees` | Création de la base source (`01`), alimentation en Python (`02`), création de l'ODS (`03`), fichier CSV de l'enquête |
| `02_ETL_SSIS` | Projet SSIS `Hopital_SSIS` (Pkg_01, Pkg_02, Pkg_03), script de staging qualité (`07`), ETL de secours en SQL pur (`ETL_SQL_planB`), notice `LISEZMOI_SSIS.md` |
| `03_Data_Warehouse` | Création du DW (`04`), journal ETL (`05`), contrôles des dimensions (`06`), chargement des faits (`08`), contrôles des faits (`09`), requêtes et KPI (`10`) |
| `04_SSAS_OLAP` | Projet du cube `Hopital_Cube` (vue de source, 5 dimensions, 3 groupes de mesures, 10 membres calculés) |
| `05_Rapports` | PowerPoint de la soutenance ; dans `Exports` : tableau de bord Power BI (`.pbix`), son export PDF, résultats des requêtes (`Resultats_Etape7`) |
| `06_Documentation` | Énoncé, schémas des modèles (MCD, relationnel, constellation, flux ETL), bilan des anomalies du CSV, captures d'écran |

## Modèle de l'entrepôt (DW_Hopital)

Schéma en constellation : deux tables de faits qui partagent des dimensions conformes.

- **Fact_Consultation** (grain : une consultation) : 480 lignes
- **Fact_Satisfaction** (grain : une réponse valide à l'enquête) : 95 lignes
- Dimensions : Dim_Date (181), Dim_Service (12, hiérarchie Pôle → Service), Dim_Medecin (36), Dim_Patient (357), Dim_Appreciation (5)

Les deux faits ne sont jamais agrégés dans la même jointure : chacun est agrégé séparément puis rapproché par service (drill-across), pour éviter le double comptage.

## Comment reproduire le projet sur un autre PC

> GitHub partage les **fichiers**, pas les bases de données ni les logiciels. Chaque membre doit refaire ces étapes sur son propre PC.

### 1. Prérequis

- SQL Server avec SSMS, Visual Studio 2022 avec les extensions SSIS et Analysis Services, une instance SSAS multidimensionnelle, Power BI Desktop, Python 3 avec `pip install pyodbc`.
- Copier le fichier `01_Base_de_donnees/enquetes_satisfaction_hopital.csv` dans **`C:\TP_Hopital\enquetes_satisfaction_hopital.csv`** (chemin utilisé par Pkg_01, identique pour tout le groupe).

### 2. Bases de données (SSMS, ouvrir chaque script puis F5, dans cet ordre)

1. `01_Base_de_donnees/01_Hopital_OLTP_creation.sql`
2. `python 01_Base_de_donnees/02_alimentation_Hopital_OLTP.py --server localhost`
3. `01_Base_de_donnees/03_ODS_Hopital.sql`
4. `03_Data_Warehouse/Scripts_SQL/04_DW_Hopital.sql`
5. `03_Data_Warehouse/Scripts_SQL/05_ETL_Support_Hopital.sql`
6. `02_ETL_SSIS/Scripts_SQL/07_Staging_Qualite_Hopital.sql`
7. `03_Data_Warehouse/Scripts_SQL/08_Chargement_Faits_Hopital.sql`

### 3. ETL (Visual Studio, solution `02_ETL_SSIS/Hopital_SSIS/Hopital_SSIS.sln`)

Exécuter les packages **dans cet ordre obligatoire** (Pkg_02 vide aussi les faits) :

1. `Pkg_01_Source_ODS.dtsx`
2. `Pkg_02_ODS_DWH.dtsx`
3. `Pkg_03_ODS_Faits (1).dtsx`

Puis vérifier dans SSMS avec `06_Controles_Dimensions.sql` et `09_Controles_Faits.sql` : **Statut = OK et NbViolations = 0 partout**.

En cas de blocage d'un package : voir `02_ETL_SSIS/LISEZMOI_SSIS.md` ou utiliser le plan B `ETL_SQL_planB/E3_ETL_SQL_Complet.sql`.

### 4. Requêtes et KPI

Exécuter `03_Data_Warehouse/Scripts_SQL/10_Requetes_KPI_Hopital.sql` (5 requêtes analytiques Q1 à Q5 et 4 KPI).

### 5. Cube SSAS

Ouvrir `04_SSAS_OLAP/Cube/Hopital_Cube/Hopital_Cube.slnx` dans Visual Studio, vérifier que le serveur cible est `localhost\MULTIDIM` (propriétés du projet), puis **Générer › Déployer Hopital_Cube**.
Si les packages ont été relancés après le déploiement : dans SSMS, se connecter à Analysis Services, clic droit sur la base `Hopital_Cube` › **Traiter** (traitement complet).

### 6. Tableau de bord

Ouvrir `05_Rapports/Exports/Hopital_Tableau_de_bord_Cube.pbix` dans Power BI Desktop (connexion active au cube `localhost\MULTIDIM`, base `Hopital_Cube`).

## Valeurs de contrôle attendues

| Élément | Valeur |
|---|---|
| Lignes du CSV d'enquête | 100 = 88 chargées telles quelles + 7 corrigées + 4 en quarantaine + 1 rejet |
| Fact_Consultation / Fact_Satisfaction | 480 / 95 |
| Taux de couverture de l'enquête | 12,1 % (58 consultations enquêtées sur 480) |

## Résultats principaux

| KPI | Valeur |
|---|---|
| KPI 1 – Délai d'attente moyen | **35,2 min** |
| KPI 2 – Taux d'attente longue (> 60 min) | **15,0 %** (72 / 480) |
| KPI 3 – Note moyenne de l'attente perçue | **3,02 / 5** |
| KPI 4 – Taux de satisfaction globale | **51,1 %** (48 / 94 appréciations renseignées) |

Services jugés **prioritaires** (attente supérieure à la moyenne **et** attente mal perçue) : **Cardiologie, Urologie, Gynécologie-obstétrique**.

## Tableau de bord Power BI (3 pages)

1. **Synthèse** : les 6 indicateurs clés, l'activité par mois, l'attente par service, la répartition des appréciations, avec des filtres Trimestre, Pôle et Grade.
2. **Attente mesurée vs perçue** : nuage de points par service avec les moyennes, tableau de diagnostic, matrice par pôle.
3. **Qualité des données et limites** : couverture de l'enquête, bilan des anomalies du CSV, hypothèses et limites des comparaisons.

## Livrables

| Livrable | Emplacement |
|---|---|
| Rapport du projet | `06_Documentation/Rapport_Projet_BI03.pdf` |
| Tableau de bord | `05_Rapports/Exports/Hopital_Tableau_de_bord_Cube.pbix` |
| Export PDF du tableau de bord | `05_Rapports/Exports/Hopital_Tableau_de_bord.pdf` |
| Captures d'écran | `06_Documentation/Captures/` |
| Présentation orale (PowerPoint) | `05_Rapports/Presentation_Projet_BI03.pptx` |

## Limites

Les données sont simulées : les résultats illustrent la méthode et non un hôpital réel. L'enquête ne couvre que 12,1 % des consultations (échantillon non aléatoire), avec seulement 7 à 9 réponses par service : les écarts de notes entre services sont des signaux à confirmer, pas des preuves. Le seuil d'attente longue (60 minutes) est une hypothèse à valider avec la direction.
