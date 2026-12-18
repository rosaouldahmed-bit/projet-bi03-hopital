/* ============================================================================
   Projet BI 03 - Analyse de l'activite et de la qualite des services hospitaliers
   Script 03 : creation de la base intermediaire ODS_Hopital (Operational Data Store)
   Contenu   : 6 tables copiees de Hopital_OLTP + 1 table brute pour le CSV d'enquetes
   Principes : - memes noms de tables (prefixe ODS_) et memes noms de colonnes que l'OLTP,
                 pour que SSIS associe les colonnes automatiquement par leur nom ;
               - aucune cle etrangere (permet TRUNCATE TABLE et un chargement dans
                 n'importe quel ordre) ;
               - les colonnes calculees de Consultation deviennent des colonnes ordinaires ;
               - la table du CSV est volontairement tout en texte : l'ODS recoit les
                 donnees brutes, les corrections sont faites plus tard par l'ETL.
   Execution : ouvrir dans SSMS puis F5. Re-executable (la base est videe).
   Remarque  : fichier ecrit sans caracteres accentues (pas de souci d'encodage).
   ============================================================================ */
SET NOCOUNT ON;
GO

IF DB_ID(N'ODS_Hopital') IS NULL
    CREATE DATABASE ODS_Hopital;
GO

USE ODS_Hopital;
GO

IF OBJECT_ID(N'dbo.ODS_Enquete_Satisfaction', N'U') IS NOT NULL DROP TABLE dbo.ODS_Enquete_Satisfaction;
IF OBJECT_ID(N'dbo.ODS_Consultation', N'U')  IS NOT NULL DROP TABLE dbo.ODS_Consultation;
IF OBJECT_ID(N'dbo.ODS_Rendez_Vous', N'U')   IS NOT NULL DROP TABLE dbo.ODS_Rendez_Vous;
IF OBJECT_ID(N'dbo.ODS_Patient', N'U')       IS NOT NULL DROP TABLE dbo.ODS_Patient;
IF OBJECT_ID(N'dbo.ODS_Medecin', N'U')       IS NOT NULL DROP TABLE dbo.ODS_Medecin;
IF OBJECT_ID(N'dbo.ODS_Service', N'U')       IS NOT NULL DROP TABLE dbo.ODS_Service;
IF OBJECT_ID(N'dbo.ODS_Pole', N'U')          IS NOT NULL DROP TABLE dbo.ODS_Pole;
GO

/* --- Tables issues de Hopital_OLTP (copie fidele, sans cles etrangeres) --- */
CREATE TABLE dbo.ODS_Pole (
    Code_Pole   CHAR(7)       NOT NULL,
    Nom_Pole    NVARCHAR(80)  NOT NULL,
    CONSTRAINT PK_ODS_Pole PRIMARY KEY (Code_Pole)
);
GO

CREATE TABLE dbo.ODS_Service (
    Code_Service        CHAR(7)       NOT NULL,
    Nom_Service         NVARCHAR(80)  NOT NULL,
    Code_Pole           CHAR(7)       NOT NULL,
    Nb_Salles_Consult   TINYINT       NOT NULL,
    CONSTRAINT PK_ODS_Service PRIMARY KEY (Code_Service)
);
GO

CREATE TABLE dbo.ODS_Medecin (
    Id_Medecin    INT           NOT NULL,
    Matricule     CHAR(7)       NOT NULL,
    Grade         NVARCHAR(40)  NOT NULL,
    Code_Service  CHAR(7)       NOT NULL,
    CONSTRAINT PK_ODS_Medecin PRIMARY KEY (Id_Medecin)
);
GO

CREATE TABLE dbo.ODS_Patient (
    Ref_Patient       CHAR(8)   NOT NULL,
    Sexe              CHAR(1)   NOT NULL,
    Annee_Naissance   SMALLINT  NOT NULL,
    CONSTRAINT PK_ODS_Patient PRIMARY KEY (Ref_Patient)
);
GO

CREATE TABLE dbo.ODS_Rendez_Vous (
    Ref_RDV       CHAR(8)      NOT NULL,
    Ref_Patient   CHAR(8)      NOT NULL,
    Code_Service  CHAR(7)      NOT NULL,
    Id_Medecin    INT          NOT NULL,
    Date_RDV      DATE         NOT NULL,
    Heure_RDV     TIME(0)      NOT NULL,
    Type_RDV      VARCHAR(10)  NOT NULL,
    Statut_RDV    VARCHAR(10)  NOT NULL,
    CONSTRAINT PK_ODS_Rendez_Vous PRIMARY KEY (Ref_RDV)
);
GO

-- Les deux colonnes calculees de l'OLTP sont ici de simples entiers (valeurs copiees)
CREATE TABLE dbo.ODS_Consultation (
    Ref_Consultation         CHAR(7)      NOT NULL,
    Ref_RDV                  CHAR(8)      NOT NULL,
    Date_Heure_Arrivee       DATETIME2(0) NOT NULL,
    Date_Heure_Prise_Charge  DATETIME2(0) NOT NULL,
    Date_Heure_Fin           DATETIME2(0) NOT NULL,
    Delai_Attente_Min        INT          NULL,
    Duree_Consultation_Min   INT          NULL,
    CONSTRAINT PK_ODS_Consultation PRIMARY KEY (Ref_Consultation)
);
GO

/* --- Table brute du fichier enquetes_satisfaction_hopital.csv ---
   Tout est en texte (NVARCHAR) et aucune contrainte metier : l'ODS doit accepter
   les references invalides, les dates mal formatees, les notes manquantes, les
   doublons... Id_Ligne est une cle technique (non presente dans le CSV).
   NomFichierSource et DateChargement assurent la tracabilite. */
CREATE TABLE dbo.ODS_Enquete_Satisfaction (
    Id_Ligne              INT IDENTITY(1,1) NOT NULL,
    Ref_Enquete           NVARCHAR(20)  NULL,
    Ref_Consultation      NVARCHAR(20)  NULL,
    Code_Service          NVARCHAR(20)  NULL,
    Date_Enquete          NVARCHAR(30)  NULL,
    Note_Accueil          NVARCHAR(10)  NULL,
    Note_Attente          NVARCHAR(10)  NULL,
    Note_Prise_Charge     NVARCHAR(10)  NULL,
    Appreciation_Globale  NVARCHAR(30)  NULL,
    NomFichierSource      NVARCHAR(260) NOT NULL
        CONSTRAINT DF_ODS_Enquete_Fichier DEFAULT (N'enquetes_satisfaction_hopital.csv'),
    DateChargement        DATETIME2(0)  NOT NULL
        CONSTRAINT DF_ODS_Enquete_Date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_ODS_Enquete_Satisfaction PRIMARY KEY (Id_Ligne)
);
GO

PRINT 'Base ODS_Hopital creee : 7 tables vides.';
GO
