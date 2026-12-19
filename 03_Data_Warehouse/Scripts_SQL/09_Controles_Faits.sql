/* ============================================================================
   Projet BI 03 - Script 09 : controles apres chargement des faits et bilan des anomalies
   A executer apres Pkg_03_ODS_Faits (ou EXEC dbo.usp_Charger_Faits).
   Resultat attendu : NbViolations = 0 partout ; Statut = OK.
   Remarque : fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO
USE DW_Hopital;
GO

/* --- 1. Comptages et reconciliation --- */
SELECT N'Fact_Consultation = ODS_Consultation' AS Controle,
       (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Consultation) AS Attendu,
       (SELECT COUNT(*) FROM dbo.Fact_Consultation) AS Obtenu
UNION ALL
SELECT N'Somme des delais d''attente ODS = DW',
       (SELECT SUM(CAST(Delai_Attente_Min AS BIGINT)) FROM ODS_Hopital.dbo.ODS_Consultation),
       (SELECT SUM(CAST(Delai_Attente_Min AS BIGINT)) FROM dbo.Fact_Consultation)
UNION ALL
SELECT N'Lignes CSV = faits + rejets + quarantaine',
       (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Enquete_Satisfaction),
       (SELECT COUNT(*) FROM dbo.Fact_Satisfaction)
     + (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Rejets_Enquete);
GO

/* --- 2. Controles d'integrite (NbViolations doit valoir 0) --- */
SELECT N'G01 - Ref_Consultation en double dans Fact_Consultation' AS Controle, COUNT(*) AS NbViolations
FROM (SELECT Ref_Consultation FROM dbo.Fact_Consultation GROUP BY Ref_Consultation HAVING COUNT(*) > 1) x
UNION ALL
SELECT N'G02 - Ref_Enquete en double dans Fact_Satisfaction', COUNT(*)
FROM (SELECT Ref_Enquete FROM dbo.Fact_Satisfaction GROUP BY Ref_Enquete HAVING COUNT(*) > 1) x
UNION ALL
SELECT N'G03 - Note hors echelle 1-5 dans Fact_Satisfaction', COUNT(*)
FROM dbo.Fact_Satisfaction
WHERE Note_Accueil NOT BETWEEN 1 AND 5 OR Note_Attente NOT BETWEEN 1 AND 5 OR Note_Prise_Charge NOT BETWEEN 1 AND 5
UNION ALL
SELECT N'G04 - Reponse dont la consultation est absente de Fact_Consultation', COUNT(*)
FROM dbo.Fact_Satisfaction s
WHERE NOT EXISTS (SELECT 1 FROM dbo.Fact_Consultation c WHERE c.Ref_Consultation = s.Ref_Consultation)
UNION ALL
SELECT N'G05 - Service de la reponse different de celui de la consultation (conformite)', COUNT(*)
FROM dbo.Fact_Satisfaction s
JOIN dbo.Fact_Consultation c ON c.Ref_Consultation = s.Ref_Consultation
WHERE s.Service_Key <> c.Service_Key OR s.Medecin_Key <> c.Medecin_Key
UNION ALL
SELECT N'G06 - Enquete datee avant la consultation', COUNT(*)
FROM dbo.Fact_Satisfaction s
JOIN dbo.Fact_Consultation c ON c.Ref_Consultation = s.Ref_Consultation
WHERE s.Date_Key < c.Date_Key
UNION ALL
SELECT N'G07 - Ligne ecartee sans motif', COUNT(*)
FROM ODS_Hopital.dbo.ODS_Rejets_Enquete WHERE Motif IS NULL OR LTRIM(RTRIM(Motif)) = N''
UNION ALL
SELECT N'G08 - Ligne CSV sans statut dans le staging', COUNT(*)
FROM ODS_Hopital.dbo.STG_Enquete WHERE Statut IS NULL
UNION ALL
SELECT N'G09 - Derniere execution : tables en ECART', COUNT(*)
FROM dbo.ETL_Log
WHERE Id_Execution = (SELECT TOP 1 Id_Execution FROM dbo.ETL_Log ORDER BY Id_Log DESC) AND Statut <> 'OK';
GO

/* --- 3. Bilan chiffre des anomalies du CSV --- */
SELECT Statut, COUNT(*) AS Nb_Lignes
FROM ODS_Hopital.dbo.STG_Enquete GROUP BY Statut ORDER BY Statut;

SELECT Type_Traitement, Motif, COUNT(*) AS Nb_Lignes
FROM ODS_Hopital.dbo.ODS_Rejets_Enquete GROUP BY Type_Traitement, Motif ORDER BY Type_Traitement, Motif;

SELECT Corrections, COUNT(*) AS Nb_Lignes
FROM ODS_Hopital.dbo.STG_Enquete
WHERE Statut = 'VALIDE' AND Corrections IS NOT NULL GROUP BY Corrections ORDER BY Corrections;

SELECT Id_Ligne, Ref_Enquete, Statut, Motif, Corrections
FROM ODS_Hopital.dbo.STG_Enquete
WHERE Statut <> 'VALIDE' OR Corrections IS NOT NULL ORDER BY Id_Ligne;
GO

/* --- 4. Journal --- */
SELECT TOP 10 Id_Log, Nom_Package, Table_Cible, Nb_Source, Nb_Charge, Nb_Rejet, Nb_Quarantaine, Statut, Date_Log
FROM dbo.ETL_Log ORDER BY Id_Log DESC;
GO
