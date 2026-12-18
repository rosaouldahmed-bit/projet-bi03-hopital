/* ============================================================================
   Projet BI 03 - Analyse de l'activite et de la qualite des services hospitaliers
   Script 07 : zone de staging du CSV d'enquetes et table des rejets/quarantaine
               (base ODS_Hopital) + procedure usp_Preparer_Staging
   Principe  : - le CSV brut n'est jamais modifie ; ODS_Enquete_Satisfaction reste intacte ;
               - STG_Enquete recoit une copie NETTOYEE et ANNOTEE (statut + motif) ;
               - chaque ligne a un statut unique :
                   VALIDE        -> chargee dans Fact_Satisfaction (eventuellement corrigee)
                   QUARANTAINE   -> donnee inexploitable en l'etat, conservee pour analyse
                   REJET         -> reference impossible a rattacher (consultation inconnue)
               - la procedure est re-executable (elle vide STG_Enquete et ODS_Rejets_Enquete).
   Pre-requis: scripts 01 a 05, Pkg_01_Source_ODS et Pkg_02_ODS_DWH deja executes
               (Dim_Appreciation doit etre chargee : la cle de l'appreciation y est lue).
   Execution : ouvrir dans SSMS puis F5 (cree les objets) ; la procedure est appelee
               par le package Pkg_03_ODS_Faits ou a la main : EXEC dbo.usp_Preparer_Staging;
   Remarque  : fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO

USE ODS_Hopital;
GO

IF OBJECT_ID(N'dbo.usp_Preparer_Staging', N'P') IS NOT NULL DROP PROCEDURE dbo.usp_Preparer_Staging;
IF OBJECT_ID(N'dbo.ODS_Rejets_Enquete', N'U') IS NOT NULL DROP TABLE dbo.ODS_Rejets_Enquete;
IF OBJECT_ID(N'dbo.STG_Enquete', N'U')        IS NOT NULL DROP TABLE dbo.STG_Enquete;
GO

/* --- Zone de staging : une ligne par ligne du CSV (cle technique Id_Ligne) --- */
CREATE TABLE dbo.STG_Enquete (
    Id_Ligne              INT            NOT NULL,   -- meme valeur que ODS_Enquete_Satisfaction
    Ref_Enquete           NVARCHAR(20)   NULL,       -- nettoyee (TRIM, majuscules)
    Ref_Consultation_Brut NVARCHAR(20)   NULL,       -- valeur d'origine (tracabilite)
    Ref_Consultation      NVARCHAR(20)   NULL,       -- nettoyee (TRIM, majuscules)
    Code_Service_Brut     NVARCHAR(20)   NULL,
    Date_Brute            NVARCHAR(30)   NULL,
    Date_Enquete          DATE           NULL,       -- NULL si format illisible ou date impossible
    Note_Accueil          SMALLINT       NULL,       -- SMALLINT : une note de -5 doit pouvoir etre stockee
    Note_Attente          SMALLINT       NULL,
    Note_Prise_Charge     SMALLINT       NULL,
    Appreciation_Brute    NVARCHAR(30)   NULL,
    Appreciation_Key      TINYINT        NULL,       -- 0 si vide ; NULL si libelle inconnu
    Date_Consultation     DATE           NULL,       -- issue de ODS_Consultation (NULL = consultation inconnue)
    Code_Service_Final    CHAR(7)        NULL,       -- service de la consultation (reference OLTP)
    Rang_Ref_Enquete      INT            NULL,       -- 1 = premiere occurrence de Ref_Enquete
    Statut                VARCHAR(12)    NULL,       -- VALIDE | QUARANTAINE | REJET
    Motif                 NVARCHAR(200)  NULL,       -- motif du rejet ou de la quarantaine
    Corrections           NVARCHAR(200)  NULL,       -- corrections appliquees aux lignes VALIDE
    CONSTRAINT PK_STG_Enquete PRIMARY KEY (Id_Ligne),
    CONSTRAINT CK_STG_Statut CHECK (Statut IN ('VALIDE', 'QUARANTAINE', 'REJET'))
);
GO

/* --- Table des lignes ecartees (rejet ou quarantaine) --- */
CREATE TABLE dbo.ODS_Rejets_Enquete (
    Id_Rejet          INT IDENTITY(1,1) NOT NULL,
    Id_Ligne          INT            NOT NULL,
    Ref_Enquete       NVARCHAR(20)   NULL,
    Ref_Consultation  NVARCHAR(20)   NULL,
    Type_Traitement   VARCHAR(12)    NOT NULL,        -- REJET | QUARANTAINE
    Motif             NVARCHAR(200)  NOT NULL,
    Ligne_Brute       NVARCHAR(400)  NULL,            -- contenu d'origine du CSV
    Date_Rejet        DATETIME2(0)   NOT NULL CONSTRAINT DF_Rejets_Date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ODS_Rejets_Enquete PRIMARY KEY (Id_Rejet),
    CONSTRAINT CK_Rejets_Type CHECK (Type_Traitement IN ('REJET', 'QUARANTAINE'))
);
GO

/* --- Vues de consultation : une "table" par traitement, avec le motif de chaque ligne ---
   v_Quarantaine_Enquete : lignes a reference valide mais valeur inexploitable
                           (rechargeables si la source est corrigee) ;
   v_Rejet_Enquete       : lignes impossibles a rattacher (nouvelle saisie necessaire). */
CREATE OR ALTER VIEW dbo.v_Quarantaine_Enquete
AS
SELECT Id_Rejet, Id_Ligne, Ref_Enquete, Ref_Consultation, Motif, Ligne_Brute, Date_Rejet
FROM dbo.ODS_Rejets_Enquete
WHERE Type_Traitement = 'QUARANTAINE';
GO

CREATE OR ALTER VIEW dbo.v_Rejet_Enquete
AS
SELECT Id_Rejet, Id_Ligne, Ref_Enquete, Ref_Consultation, Motif, Ligne_Brute, Date_Rejet
FROM dbo.ODS_Rejets_Enquete
WHERE Type_Traitement = 'REJET';
GO

CREATE PROCEDURE dbo.usp_Preparer_Staging
AS
BEGIN
    SET NOCOUNT ON;

    DELETE FROM dbo.ODS_Rejets_Enquete;
    DELETE FROM dbo.STG_Enquete;

    /* ---- Etape 1 : harmonisation des formats (aucune ligne n'est supprimee) ---- */
    INSERT INTO dbo.STG_Enquete
        (Id_Ligne, Ref_Enquete, Ref_Consultation_Brut, Ref_Consultation, Code_Service_Brut,
         Date_Brute, Date_Enquete, Note_Accueil, Note_Attente, Note_Prise_Charge,
         Appreciation_Brute, Appreciation_Key)
    SELECT e.Id_Ligne,
           UPPER(LTRIM(RTRIM(e.Ref_Enquete))),
           e.Ref_Consultation,
           UPPER(LTRIM(RTRIM(e.Ref_Consultation))),
           e.Code_Service,
           e.Date_Enquete,
           CASE
               WHEN x.d LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                    THEN TRY_CONVERT(DATE, x.d, 23)                          -- AAAA-MM-JJ
               WHEN x.d LIKE '[0-9][0-9][0-9][0-9]/[0-9][0-9]/[0-9][0-9]'
                    THEN TRY_CONVERT(DATE, REPLACE(x.d, '/', '-'), 23)       -- AAAA/MM/JJ
               WHEN x.d LIKE '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]'
                    THEN TRY_CONVERT(DATE, x.d, 103)                         -- JJ/MM/AAAA
               WHEN x.d LIKE '[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9]'
                    THEN TRY_CONVERT(DATE, REPLACE(x.d, '-', '/'), 103)      -- JJ-MM-AAAA
           END,
           TRY_CAST(NULLIF(LTRIM(RTRIM(e.Note_Accueil)), N'')      AS SMALLINT),
           TRY_CAST(NULLIF(LTRIM(RTRIM(e.Note_Attente)), N'')      AS SMALLINT),
           TRY_CAST(NULLIF(LTRIM(RTRIM(e.Note_Prise_Charge)), N'') AS SMALLINT),
           e.Appreciation_Globale,
           CASE WHEN LTRIM(RTRIM(ISNULL(e.Appreciation_Globale, N''))) = N'' THEN 0
                ELSE a.Appreciation_Key END                                   -- NULL si libelle inconnu
    FROM dbo.ODS_Enquete_Satisfaction e
    CROSS APPLY (SELECT LTRIM(RTRIM(e.Date_Enquete)) AS d) x
    LEFT JOIN DW_Hopital.dbo.Dim_Appreciation a
           ON a.Libelle_Appreciation COLLATE French_CI_AI = LTRIM(RTRIM(e.Appreciation_Globale))
          AND a.Appreciation_Key > 0;

    /* ---- Etape 2 : rapprochement avec la consultation (reference OLTP) ---- */
    UPDATE s
    SET Date_Consultation  = CAST(c.Date_Heure_Arrivee AS DATE),
        Code_Service_Final = r.Code_Service
    FROM dbo.STG_Enquete s
    JOIN dbo.ODS_Consultation c ON c.Ref_Consultation = s.Ref_Consultation
    JOIN dbo.ODS_Rendez_Vous  r ON r.Ref_RDV = c.Ref_RDV;

    /* ---- Etape 3 : doublons de Ref_Enquete (la premiere ligne est conservee) ---- */
    ;WITH R AS (
        SELECT Id_Ligne,
               ROW_NUMBER() OVER (PARTITION BY Ref_Enquete ORDER BY Id_Ligne) AS Rang
        FROM dbo.STG_Enquete
    )
    UPDATE s SET Rang_Ref_Enquete = R.Rang
    FROM dbo.STG_Enquete s JOIN R ON R.Id_Ligne = s.Id_Ligne;

    /* ---- Etape 4 : statut et motif (premier motif rencontre, par ordre de priorite) ---- */
    UPDATE dbo.STG_Enquete
    SET Statut = CASE
            WHEN Date_Consultation IS NULL THEN 'REJET'
            WHEN Rang_Ref_Enquete > 1
              OR Date_Enquete IS NULL
              OR Date_Enquete < '20260101' OR Date_Enquete > '20260630'
              OR Date_Enquete < Date_Consultation
              OR Note_Accueil      IS NULL OR Note_Accueil      NOT BETWEEN 1 AND 5
              OR Note_Attente      IS NULL OR Note_Attente      NOT BETWEEN 1 AND 5
              OR Note_Prise_Charge IS NULL OR Note_Prise_Charge NOT BETWEEN 1 AND 5
              OR Appreciation_Key  IS NULL THEN 'QUARANTAINE'
            ELSE 'VALIDE' END,
        Motif = CASE
            WHEN Date_Consultation IS NULL THEN N'Consultation inexistante dans l''OLTP'
            WHEN Rang_Ref_Enquete > 1 THEN N'Doublon de Ref_Enquete (premiere occurrence conservee)'
            WHEN Date_Enquete IS NULL THEN N'Date d''enquete illisible ou impossible'
            WHEN Date_Enquete < '20260101' OR Date_Enquete > '20260630' THEN N'Date d''enquete hors periode janvier-juin 2026'
            WHEN Date_Enquete < Date_Consultation THEN N'Enquete anterieure a la consultation'
            WHEN Note_Accueil      IS NULL THEN N'Note_Accueil manquante ou illisible'
            WHEN Note_Attente      IS NULL THEN N'Note_Attente manquante ou illisible'
            WHEN Note_Prise_Charge IS NULL THEN N'Note_Prise_Charge manquante ou illisible'
            WHEN Note_Accueil      NOT BETWEEN 1 AND 5 THEN N'Note_Accueil hors echelle 1-5'
            WHEN Note_Attente      NOT BETWEEN 1 AND 5 THEN N'Note_Attente hors echelle 1-5'
            WHEN Note_Prise_Charge NOT BETWEEN 1 AND 5 THEN N'Note_Prise_Charge hors echelle 1-5'
            WHEN Appreciation_Key  IS NULL THEN N'Appreciation_Globale inconnue du referentiel'
            ELSE NULL END;

    /* ---- Etape 5 : corrections tracees pour les lignes VALIDE ---- */
    UPDATE dbo.STG_Enquete
    SET Corrections = NULLIF(CONCAT(
            CASE WHEN Code_Service_Brut IS NULL OR LTRIM(RTRIM(Code_Service_Brut)) = N''
                      OR UPPER(LTRIM(RTRIM(Code_Service_Brut))) <> Code_Service_Final
                 THEN N'Service repris de la consultation; ' END,
            CASE WHEN Ref_Consultation_Brut COLLATE Latin1_General_BIN2 <> Ref_Consultation
                      OR DATALENGTH(Ref_Consultation_Brut) <> DATALENGTH(Ref_Consultation)
                 THEN N'Reference de consultation nettoyee; ' END,
            CASE WHEN LTRIM(RTRIM(Date_Brute)) NOT LIKE '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
                 THEN N'Date reformatee; ' END,
            CASE WHEN Appreciation_Key = 0 THEN N'Appreciation vide : cle 0; ' END), N'')
    WHERE Statut = 'VALIDE';

    /* ---- Etape 6 : alimentation de la table des rejets / quarantaine ---- */
    INSERT INTO dbo.ODS_Rejets_Enquete (Id_Ligne, Ref_Enquete, Ref_Consultation, Type_Traitement, Motif, Ligne_Brute)
    SELECT s.Id_Ligne, s.Ref_Enquete, s.Ref_Consultation, s.Statut, s.Motif,
           CONCAT(e.Ref_Enquete, ';', e.Ref_Consultation, ';', e.Code_Service, ';', e.Date_Enquete, ';',
                  e.Note_Accueil, ';', e.Note_Attente, ';', e.Note_Prise_Charge, ';', e.Appreciation_Globale)
    FROM dbo.STG_Enquete s
    JOIN dbo.ODS_Enquete_Satisfaction e ON e.Id_Ligne = s.Id_Ligne
    WHERE s.Statut <> 'VALIDE'
    ORDER BY s.Id_Ligne;

    /* ---- Bilan ---- */
    SELECT Statut, COUNT(*) AS Nb_Lignes FROM dbo.STG_Enquete GROUP BY Statut ORDER BY Statut;
END;
GO

PRINT 'Objets crees dans ODS_Hopital : STG_Enquete, ODS_Rejets_Enquete, usp_Preparer_Staging.';
GO
