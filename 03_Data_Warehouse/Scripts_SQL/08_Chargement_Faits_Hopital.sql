/* ============================================================================
   Projet BI 03 - Script 08 : chargement des deux tables de faits (base DW_Hopital)
     dbo.usp_Journaliser_Faits : ecrit 2 lignes dans ETL_Log (appelee par le package SSIS)
     dbo.usp_Charger_Faits     : version 100 % SQL du meme chargement (alternative au package,
                                 utile pour tester ou reproduire sans Visual Studio)
   Grain     : Fact_Consultation = une consultation ; Fact_Satisfaction = une reponse VALIDE.
   Anti double comptage : UNIQUE sur Ref_Consultation et Ref_Enquete + DELETE prealable.
   Pre-requis: scripts 01 a 07, Pkg_01_Source_ODS, Pkg_02_ODS_DWH.
   Remarque  : fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO

USE DW_Hopital;
GO

IF OBJECT_ID(N'dbo.usp_Charger_Faits', N'P')     IS NOT NULL DROP PROCEDURE dbo.usp_Charger_Faits;
IF OBJECT_ID(N'dbo.usp_Journaliser_Faits', N'P') IS NOT NULL DROP PROCEDURE dbo.usp_Journaliser_Faits;
GO

CREATE PROCEDURE dbo.usp_Journaliser_Faits
    @IdExecution NVARCHAR(40),
    @NomPackage  NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @nbConsult INT = (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Consultation);
    DECLARE @nbCsv     INT = (SELECT COUNT(*) FROM ODS_Hopital.dbo.ODS_Enquete_Satisfaction);
    DECLARE @nbRejet   INT = (SELECT COUNT(*) FROM ODS_Hopital.dbo.STG_Enquete WHERE Statut = 'REJET');
    DECLARE @nbQuar    INT = (SELECT COUNT(*) FROM ODS_Hopital.dbo.STG_Enquete WHERE Statut = 'QUARANTAINE');
    DECLARE @nbFC      INT = (SELECT COUNT(*) FROM dbo.Fact_Consultation);
    DECLARE @nbFS      INT = (SELECT COUNT(*) FROM dbo.Fact_Satisfaction);

    INSERT INTO dbo.ETL_Log (Id_Execution, Nom_Package, Table_Cible, Nb_Source, Nb_Charge,
                             Nb_Rejet, Nb_Quarantaine, Statut, Commentaire)
    VALUES (@IdExecution, @NomPackage, N'Fact_Consultation', @nbConsult, @nbFC, 0, 0,
            CASE WHEN @nbConsult = @nbFC THEN 'OK' ELSE 'ECART' END,
            N'Une ligne par consultation realisee');

    -- Reconciliation : lignes du CSV = chargees + rejetees + en quarantaine
    INSERT INTO dbo.ETL_Log (Id_Execution, Nom_Package, Table_Cible, Nb_Source, Nb_Charge,
                             Nb_Rejet, Nb_Quarantaine, Statut, Commentaire)
    VALUES (@IdExecution, @NomPackage, N'Fact_Satisfaction', @nbCsv, @nbFS, @nbRejet, @nbQuar,
            CASE WHEN @nbCsv = @nbFS + @nbRejet + @nbQuar THEN 'OK' ELSE 'ECART' END,
            N'Lignes CSV = chargees + rejetees + quarantaine');
END;
GO

CREATE PROCEDURE dbo.usp_Charger_Faits
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @id NVARCHAR(40) = CONVERT(NVARCHAR(40), NEWID());

    DELETE FROM dbo.Fact_Satisfaction;
    DELETE FROM dbo.Fact_Consultation;

    EXEC ODS_Hopital.dbo.usp_Preparer_Staging;      -- nettoyage, statuts, quarantaine

    INSERT INTO dbo.Fact_Consultation
        (Date_Key, Service_Key, Medecin_Key, Patient_Key, Ref_Consultation,
         Nb_Consultation, Delai_Attente_Min, Duree_Consultation_Min)
    SELECT CONVERT(INT, CONVERT(CHAR(8), c.Date_Heure_Arrivee, 112)),
           s.Service_Key, m.Medecin_Key, p.Patient_Key, c.Ref_Consultation,
           1, CAST(c.Delai_Attente_Min AS SMALLINT), CAST(c.Duree_Consultation_Min AS SMALLINT)
    FROM ODS_Hopital.dbo.ODS_Consultation c
    JOIN ODS_Hopital.dbo.ODS_Rendez_Vous r ON r.Ref_RDV = c.Ref_RDV
    JOIN dbo.Dim_Service s ON s.Code_Service = r.Code_Service
    JOIN dbo.Dim_Medecin m ON m.Id_Medecin   = r.Id_Medecin
    JOIN dbo.Dim_Patient p ON p.Ref_Patient  = r.Ref_Patient
    ORDER BY c.Ref_Consultation;

    INSERT INTO dbo.Fact_Satisfaction
        (Date_Key, Service_Key, Medecin_Key, Appreciation_Key, Ref_Enquete, Ref_Consultation,
         Nb_Reponse, Note_Accueil, Note_Attente, Note_Prise_Charge)
    SELECT CONVERT(INT, CONVERT(CHAR(8), e.Date_Enquete, 112)),
           s.Service_Key, m.Medecin_Key, e.Appreciation_Key, e.Ref_Enquete, e.Ref_Consultation,
           1, e.Note_Accueil, e.Note_Attente, e.Note_Prise_Charge
    FROM ODS_Hopital.dbo.STG_Enquete e
    JOIN ODS_Hopital.dbo.ODS_Consultation c ON c.Ref_Consultation = e.Ref_Consultation
    JOIN ODS_Hopital.dbo.ODS_Rendez_Vous  r ON r.Ref_RDV = c.Ref_RDV
    JOIN dbo.Dim_Service s ON s.Code_Service = r.Code_Service      -- service de la consultation
    JOIN dbo.Dim_Medecin m ON m.Id_Medecin   = r.Id_Medecin
    WHERE e.Statut = 'VALIDE'
    ORDER BY e.Id_Ligne;

    EXEC dbo.usp_Journaliser_Faits @IdExecution = @id, @NomPackage = N'usp_Charger_Faits';

    SELECT Table_Cible, Nb_Source, Nb_Charge, Nb_Rejet, Nb_Quarantaine, Statut
    FROM dbo.ETL_Log WHERE Id_Execution = @id ORDER BY Id_Log;
END;
GO

PRINT 'Procedures usp_Journaliser_Faits et usp_Charger_Faits creees dans DW_Hopital.';
GO
