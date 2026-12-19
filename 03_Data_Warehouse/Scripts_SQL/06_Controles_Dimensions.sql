/* ============================================================================
   Projet BI 03 - Script 06 : controles apres chargement des dimensions
   A executer apres Pkg_02_ODS_DWH (partie dimensions).
   Resultat attendu : Statut = OK sur toutes les lignes.
   Les trois bases sont sur la meme instance : requetes inter-bases possibles.
   Fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO

/* --- 1. Comptages : ODS (source) contre DW (cible) --- */
SELECT x.Dimension, x.NbAttendu, x.NbDW,
       CASE WHEN x.NbAttendu = x.NbDW THEN 'OK' ELSE 'ECART' END AS Statut
FROM (
    SELECT 'Dim_Date' AS Dimension,
           CAST(DATEDIFF(DAY, '20260101', '20260630') + 1 AS INT) AS NbAttendu,
           (SELECT COUNT(*) FROM DW_Hopital.dbo.Dim_Date) AS NbDW
    UNION ALL SELECT 'Dim_Service',
           (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Service),
           (SELECT COUNT(*) FROM DW_Hopital.dbo.Dim_Service)
    UNION ALL SELECT 'Dim_Medecin',
           (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Medecin),
           (SELECT COUNT(*) FROM DW_Hopital.dbo.Dim_Medecin)
    UNION ALL SELECT 'Dim_Patient',
           (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Patient),
           (SELECT COUNT(*) FROM DW_Hopital.dbo.Dim_Patient)
    UNION ALL SELECT 'Dim_Appreciation (4 + membre inconnu)', 5,
           (SELECT COUNT(*) FROM DW_Hopital.dbo.Dim_Appreciation)
) x;
GO

/* --- 2. Controles d'integrite et de conformite (NbViolations doit valoir 0) --- */
USE DW_Hopital;
GO
SELECT N'D01 - Service sans pole (hierarchie Pole > Service)' AS Controle, COUNT(*) AS NbViolations
FROM dbo.Dim_Service WHERE Code_Pole IS NULL OR Nom_Pole IS NULL
UNION ALL
SELECT N'D02 - Medecin dont le service est absent de Dim_Service', COUNT(*)
FROM dbo.Dim_Medecin m
WHERE NOT EXISTS (SELECT 1 FROM dbo.Dim_Service s WHERE s.Code_Service = m.Code_Service)
UNION ALL
SELECT N'D03 - Code_Pole associe a deux noms de pole differents', COUNT(*)
FROM (SELECT Code_Pole FROM dbo.Dim_Service GROUP BY Code_Pole HAVING COUNT(DISTINCT Nom_Pole) > 1) t
UNION ALL
SELECT N'D04 - Dim_Date : Date_Key different de AAAAMMJJ', COUNT(*)
FROM dbo.Dim_Date
WHERE Date_Key <> YEAR(Date_Complete) * 10000 + MONTH(Date_Complete) * 100 + DAY(Date_Complete)
UNION ALL
SELECT N'D05 - Dim_Date : jour ouvre incoherent (dimanche a jeudi)', COUNT(*)
FROM dbo.Dim_Date
WHERE Est_Jour_Ouvre <> CASE WHEN Jour_Semaine BETWEEN 1 AND 5 THEN 1 ELSE 0 END
UNION ALL
SELECT N'D06 - Dim_Date : date hors periode janvier-juin 2026', COUNT(*)
FROM dbo.Dim_Date
WHERE Date_Complete < '20260101' OR Date_Complete > '20260630'
UNION ALL
SELECT N'D07 - Dim_Patient : tranche d''age manquante', COUNT(*)
FROM dbo.Dim_Patient WHERE Tranche_Age IS NULL OR LTRIM(RTRIM(Tranche_Age)) = ''
UNION ALL
SELECT N'D08 - Dim_Patient : tranche d''age incoherente avec l''annee de naissance', COUNT(*)
FROM dbo.Dim_Patient
WHERE Tranche_Age <> CASE WHEN 2026 - Annee_Naissance < 15 THEN '0-14'
                          WHEN 2026 - Annee_Naissance < 30 THEN '15-29'
                          WHEN 2026 - Annee_Naissance < 45 THEN '30-44'
                          WHEN 2026 - Annee_Naissance < 60 THEN '45-59'
                          ELSE '60+' END
UNION ALL
SELECT N'D09 - Dim_Appreciation : membre inconnu (cle 0) absent', CASE WHEN EXISTS
       (SELECT 1 FROM dbo.Dim_Appreciation WHERE Appreciation_Key = 0) THEN 0 ELSE 1 END
UNION ALL
SELECT N'D10 - Cle metier en double (Service, Medecin, Patient)', 
       (SELECT COUNT(*) FROM (SELECT Code_Service FROM dbo.Dim_Service GROUP BY Code_Service HAVING COUNT(*) > 1) a)
     + (SELECT COUNT(*) FROM (SELECT Id_Medecin   FROM dbo.Dim_Medecin GROUP BY Id_Medecin   HAVING COUNT(*) > 1) b)
     + (SELECT COUNT(*) FROM (SELECT Ref_Patient  FROM dbo.Dim_Patient GROUP BY Ref_Patient  HAVING COUNT(*) > 1) c);
GO

/* --- 3. Pre-controle des faits : toute reference de l'ODS doit trouver sa dimension --- */
SELECT N'F01 - Consultation dont le service est absent de Dim_Service' AS Controle, COUNT(*) AS NbViolations
FROM ODS_Hopital.dbo.ODS_Consultation c
JOIN ODS_Hopital.dbo.ODS_Rendez_Vous r ON r.Ref_RDV = c.Ref_RDV
WHERE NOT EXISTS (SELECT 1 FROM DW_Hopital.dbo.Dim_Service s WHERE s.Code_Service = r.Code_Service)
UNION ALL
SELECT N'F02 - Consultation dont le medecin est absent de Dim_Medecin', COUNT(*)
FROM ODS_Hopital.dbo.ODS_Consultation c
JOIN ODS_Hopital.dbo.ODS_Rendez_Vous r ON r.Ref_RDV = c.Ref_RDV
WHERE NOT EXISTS (SELECT 1 FROM DW_Hopital.dbo.Dim_Medecin m WHERE m.Id_Medecin = r.Id_Medecin)
UNION ALL
SELECT N'F03 - Consultation dont le patient est absent de Dim_Patient', COUNT(*)
FROM ODS_Hopital.dbo.ODS_Consultation c
JOIN ODS_Hopital.dbo.ODS_Rendez_Vous r ON r.Ref_RDV = c.Ref_RDV
WHERE NOT EXISTS (SELECT 1 FROM DW_Hopital.dbo.Dim_Patient p WHERE p.Ref_Patient = r.Ref_Patient)
UNION ALL
SELECT N'F04 - Consultation dont la date est absente de Dim_Date', COUNT(*)
FROM ODS_Hopital.dbo.ODS_Consultation c
WHERE NOT EXISTS (SELECT 1 FROM DW_Hopital.dbo.Dim_Date d
                  WHERE d.Date_Complete = CAST(c.Date_Heure_Arrivee AS DATE));
GO

/* --- 4. Journal des executions --- */
SELECT TOP 20 Id_Log, Nom_Package, Table_Cible, Nb_Source, Nb_Charge, Statut, Date_Log
FROM DW_Hopital.dbo.ETL_Log
ORDER BY Id_Log DESC;
GO
