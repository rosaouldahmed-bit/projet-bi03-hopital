/* ============================================================================
   Projet BI 03 - Script 10 : cinq requetes analytiques (Q1-Q5) et quatre KPI
   A executer dans DW_Hopital apres le script 09 (tous controles a 0).
   Regle : on n'agrege JAMAIS les deux faits dans une meme jointure (double comptage) ;
           on agrege chaque fait separement, puis on joint sur la dimension conforme
           (technique du drill-across).
   Hypotheses : attente longue = plus de 60 minutes (seuil a justifier) ;
                un patient "satisfait" = appreciation Tres satisfait ou Satisfait.
   Remarque : fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO
USE DW_Hopital;
GO

/* Q1 - Evolution du nombre de consultations par service et par mois */
SELECT s.Code_Service, s.Nom_Service,
       SUM(CASE WHEN d.Mois = 1 THEN f.Nb_Consultation ELSE 0 END) AS Janvier,
       SUM(CASE WHEN d.Mois = 2 THEN f.Nb_Consultation ELSE 0 END) AS Fevrier,
       SUM(CASE WHEN d.Mois = 3 THEN f.Nb_Consultation ELSE 0 END) AS Mars,
       SUM(CASE WHEN d.Mois = 4 THEN f.Nb_Consultation ELSE 0 END) AS Avril,
       SUM(CASE WHEN d.Mois = 5 THEN f.Nb_Consultation ELSE 0 END) AS Mai,
       SUM(CASE WHEN d.Mois = 6 THEN f.Nb_Consultation ELSE 0 END) AS Juin,
       SUM(f.Nb_Consultation) AS Total
FROM dbo.Fact_Consultation f
JOIN dbo.Dim_Date d    ON d.Date_Key    = f.Date_Key
JOIN dbo.Dim_Service s ON s.Service_Key = f.Service_Key
GROUP BY s.Code_Service, s.Nom_Service
ORDER BY s.Code_Service;
GO

/* Q2 - Attente moyenne par service (hierarchie Pole > Service), classee */
SELECT s.Nom_Pole, s.Nom_Service,
       COUNT(*) AS Nb_Consultations,
       ROUND(AVG(1.0 * f.Delai_Attente_Min), 1) AS Attente_Moy_Min,
       ROUND(100.0 * SUM(CASE WHEN f.Delai_Attente_Min > 60 THEN 1 ELSE 0 END) / COUNT(*), 1) AS Pct_Attente_sup_60
FROM dbo.Fact_Consultation f
JOIN dbo.Dim_Service s ON s.Service_Key = f.Service_Key
GROUP BY s.Nom_Pole, s.Nom_Service
ORDER BY Attente_Moy_Min DESC;
GO

/* Q3 - Notes de satisfaction moyennes par service */
SELECT s.Nom_Service,
       COUNT(*) AS Nb_Reponses,
       ROUND(AVG(1.0 * f.Note_Accueil), 2)      AS Note_Accueil_Moy,
       ROUND(AVG(1.0 * f.Note_Attente), 2)      AS Note_Attente_Moy,
       ROUND(AVG(1.0 * f.Note_Prise_Charge), 2) AS Note_Prise_Charge_Moy
FROM dbo.Fact_Satisfaction f
JOIN dbo.Dim_Service s ON s.Service_Key = f.Service_Key
GROUP BY s.Nom_Service
ORDER BY Note_Attente_Moy;
GO

/* Q4 - Attente mesuree et attente percue par service (drill-across sur Dim_Service) */
WITH A AS (SELECT Service_Key, AVG(1.0 * Delai_Attente_Min) AS Att_Mesuree
           FROM dbo.Fact_Consultation GROUP BY Service_Key),
     B AS (SELECT Service_Key, AVG(1.0 * Note_Attente) AS Note_Attente, COUNT(*) AS Nb_Reponses
           FROM dbo.Fact_Satisfaction GROUP BY Service_Key)
SELECT s.Nom_Service,
       ROUND(A.Att_Mesuree, 1) AS Attente_Mesuree_Min,
       ROUND(B.Note_Attente, 2) AS Note_Attente_Percue,
       B.Nb_Reponses,
       RANK() OVER (ORDER BY A.Att_Mesuree DESC)  AS Rang_Attente_Mesuree,    -- 1 = la plus longue
       RANK() OVER (ORDER BY B.Note_Attente ASC)  AS Rang_Attente_Percue,     -- 1 = la plus mal notee
       RANK() OVER (ORDER BY A.Att_Mesuree DESC) - RANK() OVER (ORDER BY B.Note_Attente ASC) AS Ecart_Rang
FROM A
JOIN B ON B.Service_Key = A.Service_Key
JOIN dbo.Dim_Service s ON s.Service_Key = A.Service_Key
ORDER BY Rang_Attente_Mesuree;
GO

/* Q5 - Services candidats a une amelioration organisationnelle :
        attente mesuree superieure a la moyenne generale ET attente percue inferieure a la moyenne generale */
WITH A AS (SELECT Service_Key, AVG(1.0 * Delai_Attente_Min) AS Att_Mesuree FROM dbo.Fact_Consultation GROUP BY Service_Key),
     B AS (SELECT Service_Key, AVG(1.0 * Note_Attente) AS Note_Attente, COUNT(*) AS Nb_Reponses FROM dbo.Fact_Satisfaction GROUP BY Service_Key),
     G AS (SELECT (SELECT AVG(1.0 * Delai_Attente_Min) FROM dbo.Fact_Consultation) AS Att_Globale,
                  (SELECT AVG(1.0 * Note_Attente) FROM dbo.Fact_Satisfaction)      AS Note_Globale)
SELECT s.Nom_Service,
       ROUND(A.Att_Mesuree, 1) AS Attente_Mesuree_Min,
       ROUND(B.Note_Attente, 2) AS Note_Attente_Percue,
       B.Nb_Reponses,
       CASE WHEN A.Att_Mesuree > G.Att_Globale AND B.Note_Attente < G.Note_Globale THEN N'PRIORITAIRE'
            WHEN A.Att_Mesuree > G.Att_Globale THEN N'Attente longue, bien percue'
            WHEN B.Note_Attente < G.Note_Globale THEN N'Attente courte, mal percue'
            ELSE N'Sans alerte' END AS Diagnostic
FROM A JOIN B ON B.Service_Key = A.Service_Key
JOIN dbo.Dim_Service s ON s.Service_Key = A.Service_Key
CROSS JOIN G
ORDER BY Diagnostic, A.Att_Mesuree DESC;
GO

/* ------------------------------ KPI ------------------------------ */
/* KPI1 - Delai d'attente moyen (minutes) */
SELECT ROUND(AVG(1.0 * Delai_Attente_Min), 1) AS KPI1_Attente_Moy_Min FROM dbo.Fact_Consultation;

/* KPI2 - Taux d'attente longue (% de consultations avec plus de 60 minutes d'attente) */
SELECT SUM(CASE WHEN Delai_Attente_Min > 60 THEN 1 ELSE 0 END) AS Nb_Attente_sup_60,
       COUNT(*) AS Nb_Consultations,
       ROUND(100.0 * SUM(CASE WHEN Delai_Attente_Min > 60 THEN 1 ELSE 0 END) / COUNT(*), 1) AS KPI2_Taux_Attente_Longue_Pct
FROM dbo.Fact_Consultation;

/* KPI3 - Note moyenne de l'attente percue (sur 5) */
SELECT ROUND(AVG(1.0 * Note_Attente), 2) AS KPI3_Note_Attente_Moy_sur5, COUNT(*) AS Nb_Reponses
FROM dbo.Fact_Satisfaction;

/* KPI4 - Taux de satisfaction globale (% Tres satisfait + Satisfait, appreciations renseignees) */
SELECT SUM(CASE WHEN Appreciation_Key IN (1, 2) THEN 1 ELSE 0 END) AS Nb_Satisfaits,
       COUNT(*) AS Nb_Appreciations_Renseignees,
       ROUND(100.0 * SUM(CASE WHEN Appreciation_Key IN (1, 2) THEN 1 ELSE 0 END) / COUNT(*), 1) AS KPI4_Taux_Satisfaction_Pct
FROM dbo.Fact_Satisfaction
WHERE Appreciation_Key BETWEEN 1 AND 4;

/* Indicateur de contexte (limite des comparaisons) : taux de couverture de l'enquete */
SELECT COUNT(DISTINCT s.Ref_Consultation) AS Consultations_Enquetees,
       (SELECT COUNT(*) FROM dbo.Fact_Consultation) AS Consultations,
       ROUND(100.0 * COUNT(DISTINCT s.Ref_Consultation) / (SELECT COUNT(*) FROM dbo.Fact_Consultation), 1) AS Taux_Couverture_Pct
FROM dbo.Fact_Satisfaction s;
GO
