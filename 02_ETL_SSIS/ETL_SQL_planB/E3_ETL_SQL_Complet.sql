/* ============================================================================
   Projet BI 03 - Script E3 : execution complete de l'ETL en SQL pur (plan B)
   Enchaine les trois etapes, dans le meme ordre que les packages SSIS :
     Pkg_01_Source_ODS  -> ODS_Hopital.dbo.usp_ETL_Source_ODS   (script E1)
     Pkg_02_ODS_DWH     -> DW_Hopital.dbo.usp_ETL_Dimensions    (script E2)
     Pkg_03_ODS_Faits   -> DW_Hopital.dbo.usp_Charger_Faits     (script 08)
   Pre-requis : 01, 02 (Python), 03, 04, 05, 07, 08, E1, E2 deja executes.
   Modifier le chemin du CSV ci-dessous si besoin (dossier lisible par SQL Server).
   Re-executable : les comptages ne changent pas d'une execution a l'autre.
   ============================================================================ */
SET NOCOUNT ON;
GO

-- Etape 1 : sources -> ODS (attendu : 3 / 12 / 36 / 357 / 538 / 480 / 100)
EXEC ODS_Hopital.dbo.usp_ETL_Source_ODS
     @CheminCSV = N'C:\TP_Hopital\enquetes_satisfaction_hopital.csv';
GO

-- Etape 2 : ODS -> dimensions (attendu : 181 / 12 / 36 / 357 / 5, Statut OK)
EXEC DW_Hopital.dbo.usp_ETL_Dimensions @AnneeReference = 2026;
GO

-- Etape 3 : staging, qualite et faits (attendu : 480 consultations ; 100 = 95 + 1 rejet + 4 quarantaine)
EXEC DW_Hopital.dbo.usp_Charger_Faits;
GO

-- Controles : executer ensuite 06_Controles_Dimensions.sql et 09_Controles_Faits.sql
-- (NbViolations = 0 partout), puis 10_Requetes_KPI_Hopital.sql
-- (KPI attendus : 35,2 min ; 15,0 % ; 3,02 ; 51,1 %).
