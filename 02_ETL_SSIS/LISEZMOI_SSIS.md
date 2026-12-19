# Packages SSIS du projet BI 03

Ce dossier contient les trois packages de l'ETL, construits comme dans les guides TP2 et TP3 :

| Package | Rôle | Guide |
|---|---|---|
| `Pkg_01_Source_ODS.dtsx` | Hopital_OLTP (6 tables) et CSV d'enquêtes → ODS_Hopital (copie brute) | TP2 BI03 |
| `Pkg_02_ODS_DWH.dtsx` | ODS_Hopital → 5 dimensions de DW_Hopital + journal ETL_Log | TP3 BI03 Partie 1 |
| `Pkg_03_ODS_Faits.dtsx` | Staging et qualité du CSV → Fact_Consultation et Fact_Satisfaction + journal | TP3 BI03 Partie 2 |

> **Important.** Ces fichiers ont été écrits sans Visual Studio ni SQL Server : ils n'ont jamais été ouverts ni exécutés. Leur XML est valide et toutes les références internes ont été contrôlées, mais un avertissement ou une petite correction à l'ouverture reste possible (voir « En cas de problème »). Si un package bloque, le dossier `02_ETL_SSIS/ETL_SQL_planB/` contient le même ETL en SQL pur (plan B).

## 1. Prérequis

Avoir exécuté dans SSMS, dans l'ordre : `01`, le script Python `02`, `03`, `04`, `05`, `07` et `08` (voir le README à la racine). Copier le CSV dans `C:\TP_Hopital\enquetes_satisfaction_hopital.csv`.

## 2. Ajouter les packages à un projet Visual Studio

1. Visual Studio → **Fichier › Nouveau › Projet** → **Projet Integration Services**, nommé `Hopital_SSIS`, créé dans ce dossier `ssis`.
2. Dans l'Explorateur de solutions, supprimer le `Package.dtsx` vide créé par défaut.
3. Clic droit sur **Packages SSIS › Ajouter un package existant** → **Système de fichiers** → choisir `Pkg_01_Source_ODS.dtsx`. Recommencer pour `Pkg_02` et `Pkg_03`.
4. Si les composants s'affichent empilés en haut à gauche : **Format › Disposition automatique › Diagramme**, dans le flux de contrôle puis dans chaque flux de données.

## 3. Adapter les variables (une seule fois par package)

Menu **SSIS › Variables** dans chaque package :

| Variable | Valeur par défaut | À changer si… |
|---|---|---|
| `NomServeur` | `localhost` | votre instance a un nom, par exemple `.\SQLEXPRESS` ou `MONPC\SQL2022` (le nom utilisé dans SSMS) |
| `Fournisseur` | `MSOLEDBSQL` | le pilote « Microsoft OLE DB Driver for SQL Server » n'est pas installé : essayer `MSOLEDBSQL19` (voir plus bas) |
| `CheminCSV` (Pkg_01) | `C:\TP_Hopital\enquetes_satisfaction_hopital.csv` | le CSV est ailleurs |
| `AnneeReference` (Pkg_02) | `2026` | ne pas modifier (calcul de la tranche d'âge) |

Les chaînes de connexion sont construites à partir de ces variables par des expressions : il suffit de changer la variable, sans toucher aux connexions.

Pour transformer les connexions de package en connexions de projet, comme dans les TP : clic droit sur la connexion en bas du package › **Convertir en connexion de projet**.

## 4. Exécuter dans l'ordre

`Pkg_01_Source_ODS` → `Pkg_02_ODS_DWH` → `Pkg_03_ODS_Faits` (clic droit › Exécuter le package). L'ordre est strict : Pkg_02 vide aussi les faits.

Valeurs attendues :

| Package | Nombre de lignes |
|---|---|
| Pkg_01 | 3 · 12 · 36 · 357 · 538 · 480 (tables OLTP) et 100 (CSV) |
| Pkg_02 | Dim_Date 181 · Dim_Service 12 · Dim_Medecin 36 · Dim_Patient 357 · Dim_Appreciation 5 ; 5 lignes OK dans ETL_Log |
| Pkg_03 | 480 sur chaque flèche de Fact_Consultation · 95 pour Fact_Satisfaction ; 2 lignes OK dans ETL_Log |

Puis exécuter `06_Controles_Dimensions.sql` et `09_Controles_Faits.sql` : NbViolations = 0 partout.

## 5. En cas de problème

| Message ou symptôme | Que faire |
|---|---|
| Erreur de connexion, « fournisseur non enregistré » (`MSOLEDBSQL`) | Mettre `Fournisseur` à `MSOLEDBSQL19`. Si une erreur de certificat apparaît alors, ouvrir la connexion › page **Tout** › `Trust Server Certificate = True` |
| « Impossible de se connecter au serveur » | Vérifier `NomServeur` (même nom que dans SSMS) |
| Triangle jaune « les métadonnées externes ne sont pas synchronisées » ou avertissement de page de codes | Double-cliquer sur le composant concerné, puis OK : Visual Studio relit la table et corrige. Si on vous le propose, accepter la correction automatique |
| Le fichier CSV n'est pas trouvé | Vérifier `CheminCSV` |
| Un composant reste en erreur | Supprimer ce composant et le recréer à la main en suivant le guide TP2 ou TP3 (les requêtes SQL à copier y sont données), ou utiliser le plan B `02_ETL_SSIS/ETL_SQL_planB/E3_ETL_SQL_Complet.sql` |
