/* ============================================================================
   Projet BI 03 - Script E2 : ETL en SQL pur (plan B) - equivalent de Pkg_02_ODS_DWH
   Cree dans DW_Hopital la procedure dbo.usp_ETL_Dimensions :
     vide le DW (sauf ETL_Log), charge les 5 dimensions avec les memes regles
     que le package SSIS, puis ecrit 5 lignes dans ETL_Log.
   Pre-requis : scripts 04 et 05, puis E1 (ou Pkg_01_Source_ODS) execute.
   Remarque  : fichier ecrit sans caracteres accentues (sauf les libelles N'...').
   ============================================================================ */
SET NOCOUNT ON;
GO
USE DW_Hopital;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ETL_Dimensions
    @AnneeReference INT = 2026
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @id NVARCHAR(40) = CONVERT(NVARCHAR(40), NEWID());

    /* 1. Vider le DW : faits d'abord (ils referencent les dimensions). ETL_Log est conserve. */
    DELETE FROM dbo.Fact_Satisfaction;
    DELETE FROM dbo.Fact_Consultation;
    DELETE FROM dbo.Dim_Appreciation;
    DELETE FROM dbo.Dim_Patient;
    DELETE FROM dbo.Dim_Medecin;
    DELETE FROM dbo.Dim_Service;
    DELETE FROM dbo.Dim_Date;

    /* 2. Dim_Date : calendrier complet du 01/01/2026 au 30/06/2026 (181 jours).
          Le 07/01/1900 est un dimanche : resultat independant de DATEFIRST.
          Jours ouvres : dimanche a jeudi. */
    ;WITH Cal AS (
        SELECT CAST('20260101' AS DATE) AS D
        UNION ALL
        SELECT DATEADD(DAY, 1, D) FROM Cal WHERE D < '20260630'
    )
    INSERT INTO dbo.Dim_Date (Date_Key, Date_Complete, Annee, Trimestre, Mois, Nom_Mois,
                              Semaine_Annee, Jour_Semaine, Nom_Jour, Est_Jour_Ouvre)
    SELECT YEAR(D) * 10000 + MONTH(D) * 100 + DAY(D),
           D,
           YEAR(D),
           (MONTH(D) + 2) / 3,
           MONTH(D),
           CHOOSE(MONTH(D), N'Janvier', N'Février', N'Mars', N'Avril', N'Mai', N'Juin',
                  N'Juillet', N'Août', N'Septembre', N'Octobre', N'Novembre', N'Décembre'),
           DATEPART(ISO_WEEK, D),
           DATEDIFF(DAY, '19000107', D) % 7 + 1,
           CHOOSE(DATEDIFF(DAY, '19000107', D) % 7 + 1, N'Dimanche', N'Lundi', N'Mardi',
                  N'Mercredi', N'Jeudi', N'Vendredi', N'Samedi'),
           CASE WHEN DATEDIFF(DAY, '19000107', D) % 7 BETWEEN 0 AND 4 THEN 1 ELSE 0 END
    FROM Cal
    ORDER BY D
    OPTION (MAXRECURSION 0);

    /* 3. Dim_Service : nom du pole retrouve dans ODS_Pole (equivalent du composant Recherche).
          INNER JOIN : un service sans pole n'est pas charge -> ECART dans le journal. */
    INSERT INTO dbo.Dim_Service (Code_Service, Nom_Service, Code_Pole, Nom_Pole, Nb_Salles_Consult)
    SELECT s.Code_Service, s.Nom_Service, s.Code_Pole, p.Nom_Pole, s.Nb_Salles_Consult
    FROM ODS_Hopital.dbo.ODS_Service s
    JOIN ODS_Hopital.dbo.ODS_Pole p ON p.Code_Pole = s.Code_Pole
    ORDER BY s.Code_Service;

    /* 4. Dim_Medecin : copie (cle de substitution attribuee par IDENTITY) */
    INSERT INTO dbo.Dim_Medecin (Id_Medecin, Matricule, Grade, Code_Service)
    SELECT Id_Medecin, Matricule, Grade, Code_Service
    FROM ODS_Hopital.dbo.ODS_Medecin
    ORDER BY Id_Medecin;

    /* 5. Dim_Patient : tranche d'age = annee de reference - annee de naissance
          (equivalent de la Colonne derivee avec la variable User::AnneeReference) */
    INSERT INTO dbo.Dim_Patient (Ref_Patient, Sexe, Annee_Naissance, Tranche_Age)
    SELECT Ref_Patient, Sexe, Annee_Naissance,
           CASE WHEN @AnneeReference - Annee_Naissance < 15 THEN '0-14'
                WHEN @AnneeReference - Annee_Naissance < 30 THEN '15-29'
                WHEN @AnneeReference - Annee_Naissance < 45 THEN '30-44'
                WHEN @AnneeReference - Annee_Naissance < 60 THEN '45-59'
                ELSE '60+' END
    FROM ODS_Hopital.dbo.ODS_Patient
    ORDER BY Ref_Patient;

    /* 6. Dim_Appreciation : referentiel fixe + membre inconnu (cle 0) */
    INSERT INTO dbo.Dim_Appreciation (Appreciation_Key, Libelle_Appreciation, Ordre_Satisfaction)
    VALUES (0, N'Non renseigné', 9),
           (1, N'Très satisfait', 1),
           (2, N'Satisfait',      2),
           (3, N'Mitigé',         3),
           (4, N'Insatisfait',    4);

    /* 7. Journal (meme instruction que la tache "SQL - Journal ETL" du package) */
    INSERT INTO dbo.ETL_Log (Id_Execution, Nom_Package, Table_Cible, Nb_Source, Nb_Charge, Statut, Commentaire)
    SELECT @id, N'usp_ETL_Dimensions', v.Table_Cible, v.Nb_Source, v.Nb_Charge,
           CASE WHEN v.Nb_Source = v.Nb_Charge THEN 'OK' ELSE 'ECART' END, v.Commentaire
    FROM (VALUES
      (N'Dim_Date',    DATEDIFF(DAY, '20260101', '20260630') + 1,
                       (SELECT COUNT(*) FROM dbo.Dim_Date),         N'Calendrier janvier-juin 2026'),
      (N'Dim_Service', (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Service),
                       (SELECT COUNT(*) FROM dbo.Dim_Service),      N'Hierarchie Pole > Service'),
      (N'Dim_Medecin', (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Medecin),
                       (SELECT COUNT(*) FROM dbo.Dim_Medecin),      N'Copie de ODS_Medecin'),
      (N'Dim_Patient', (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Patient),
                       (SELECT COUNT(*) FROM dbo.Dim_Patient),      N'Tranche d''age calculee'),
      (N'Dim_Appreciation', 5,
                       (SELECT COUNT(*) FROM dbo.Dim_Appreciation), N'Referentiel fixe (4 + inconnu)')
    ) AS v (Table_Cible, Nb_Source, Nb_Charge, Commentaire);

    SELECT Table_Cible, Nb_Source, Nb_Charge, Statut
    FROM dbo.ETL_Log WHERE Id_Execution = @id ORDER BY Id_Log;   -- 181 / 12 / 36 / 357 / 5, tout OK
END;
GO

PRINT 'Procedure DW_Hopital.dbo.usp_ETL_Dimensions creee.';
GO
