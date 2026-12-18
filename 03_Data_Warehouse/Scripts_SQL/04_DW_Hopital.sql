/* ============================================================================
   Projet BI 03 - Analyse de l'activite et de la qualite des services hospitaliers
   Script 04 : creation de l'entrepot de donnees DW_Hopital (schema en constellation)
   Deux tables de faits (maximum autorise par le sujet) :
     Fact_Consultation  - grain : une consultation realisee
     Fact_Satisfaction  - grain : une reponse d'enquete rattachee a une consultation
   Dimensions conformes (partagees par les deux faits) :
     Dim_Date, Dim_Service (hierarchie Pole > Service), Dim_Medecin
   Autres dimensions : Dim_Patient (Fact_Consultation), Dim_Appreciation (Fact_Satisfaction)
   Les tables sont creees VIDES. Chargement :
     - dimensions : package Pkg_02_ODS_DWH (TP3 Partie 1) ;
     - faits      : package Pkg_03_ODS_Faits (TP3 Partie 2), apres les scripts 07 et 08 ;
     - plan B sans Visual Studio : scripts E1, E2, E3 (02_ETL_SSIS/ETL_SQL_planB).
   Controles apres chargement : scripts 06 (dimensions) et 09 (faits).
   Granularite, mesures et conformite des dimensions sont justifiees dans le rapport.
   Fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO

IF DB_ID(N'DW_Hopital') IS NULL
    CREATE DATABASE DW_Hopital;
GO

USE DW_Hopital;
GO

IF OBJECT_ID(N'dbo.Fact_Satisfaction', N'U') IS NOT NULL DROP TABLE dbo.Fact_Satisfaction;
IF OBJECT_ID(N'dbo.Fact_Consultation', N'U') IS NOT NULL DROP TABLE dbo.Fact_Consultation;
IF OBJECT_ID(N'dbo.Dim_Appreciation', N'U') IS NOT NULL DROP TABLE dbo.Dim_Appreciation;
IF OBJECT_ID(N'dbo.Dim_Patient', N'U')      IS NOT NULL DROP TABLE dbo.Dim_Patient;
IF OBJECT_ID(N'dbo.Dim_Medecin', N'U')      IS NOT NULL DROP TABLE dbo.Dim_Medecin;
IF OBJECT_ID(N'dbo.Dim_Service', N'U')      IS NOT NULL DROP TABLE dbo.Dim_Service;
IF OBJECT_ID(N'dbo.Dim_Date', N'U')         IS NOT NULL DROP TABLE dbo.Dim_Date;
GO

/* ------------------------------ Dimensions ------------------------------ */

-- Hierarchie : Jour > Mois > Trimestre > Annee (et Jour > Semaine)
CREATE TABLE dbo.Dim_Date (
    Date_Key         INT          NOT NULL,          -- format AAAAMMJJ
    Date_Complete    DATE         NOT NULL,
    Annee            SMALLINT     NOT NULL,
    Trimestre        TINYINT      NOT NULL,
    Mois             TINYINT      NOT NULL,
    Nom_Mois         VARCHAR(12)  NOT NULL,
    Semaine_Annee    TINYINT      NOT NULL,          -- semaine ISO 8601 (commence le lundi ; la semaine de travail locale commence le dimanche)
    Jour_Semaine     TINYINT      NOT NULL,          -- 1 = dimanche ... 7 = samedi
    Nom_Jour         VARCHAR(10)  NOT NULL,
    Est_Jour_Ouvre   BIT          NOT NULL,          -- dimanche a jeudi
    CONSTRAINT PK_Dim_Date PRIMARY KEY (Date_Key),
    CONSTRAINT UQ_Dim_Date_Complete UNIQUE (Date_Complete)
);
GO

-- Hierarchie : Pole > Service
CREATE TABLE dbo.Dim_Service (
    Service_Key        INT IDENTITY(1,1) NOT NULL,
    Code_Service       CHAR(7)       NOT NULL,       -- cle metier (SRV-001 ...)
    Nom_Service        NVARCHAR(80)  NOT NULL,
    Code_Pole          CHAR(7)       NOT NULL,
    Nom_Pole           NVARCHAR(80)  NOT NULL,
    Nb_Salles_Consult  TINYINT       NOT NULL,
    CONSTRAINT PK_Dim_Service PRIMARY KEY (Service_Key),
    CONSTRAINT UQ_Dim_Service_Code UNIQUE (Code_Service)
);
GO

CREATE TABLE dbo.Dim_Medecin (
    Medecin_Key   INT IDENTITY(1,1) NOT NULL,
    Id_Medecin    INT           NOT NULL,            -- cle metier
    Matricule     CHAR(7)       NOT NULL,
    Grade         NVARCHAR(40)  NOT NULL,
    Code_Service  CHAR(7)       NOT NULL,
    CONSTRAINT PK_Dim_Medecin PRIMARY KEY (Medecin_Key),
    CONSTRAINT UQ_Dim_Medecin_Id UNIQUE (Id_Medecin)
);
GO

CREATE TABLE dbo.Dim_Patient (
    Patient_Key       INT IDENTITY(1,1) NOT NULL,
    Ref_Patient       CHAR(8)      NOT NULL,         -- cle metier (reference anonymisee)
    Sexe              CHAR(1)      NOT NULL,
    Annee_Naissance   SMALLINT     NOT NULL,
    Tranche_Age       VARCHAR(10)  NOT NULL,         -- ex. 0-14, 15-29, 30-44, 45-59, 60+
    CONSTRAINT PK_Dim_Patient PRIMARY KEY (Patient_Key),
    CONSTRAINT UQ_Dim_Patient_Ref UNIQUE (Ref_Patient)
);
GO

CREATE TABLE dbo.Dim_Appreciation (
    Appreciation_Key        TINYINT      NOT NULL,
    Libelle_Appreciation    NVARCHAR(20) NOT NULL,   -- Tres satisfait, Satisfait, Mitige, Insatisfait
    Ordre_Satisfaction      TINYINT      NOT NULL,   -- 1 = le plus favorable
    CONSTRAINT PK_Dim_Appreciation PRIMARY KEY (Appreciation_Key),
    CONSTRAINT UQ_Dim_Appreciation_Libelle UNIQUE (Libelle_Appreciation)
);
GO

/* ------------------------------ Faits ------------------------------ */

-- Grain : une ligne par consultation realisee.
-- Ref_Consultation est une dimension degeneree ; son unicite empeche tout double comptage.
CREATE TABLE dbo.Fact_Consultation (
    Fact_Consultation_Key  BIGINT IDENTITY(1,1) NOT NULL,
    Date_Key               INT      NOT NULL,
    Service_Key            INT      NOT NULL,
    Medecin_Key            INT      NOT NULL,
    Patient_Key            INT      NOT NULL,
    Ref_Consultation       CHAR(7)  NOT NULL,
    Nb_Consultation        TINYINT  NOT NULL CONSTRAINT DF_FC_Nb DEFAULT (1),
    Delai_Attente_Min      SMALLINT NOT NULL,        -- mesure semi-additive (a moyenner)
    Duree_Consultation_Min SMALLINT NOT NULL,
    CONSTRAINT PK_Fact_Consultation PRIMARY KEY (Fact_Consultation_Key),
    CONSTRAINT UQ_FC_Ref_Consultation UNIQUE (Ref_Consultation),
    CONSTRAINT FK_FC_Date    FOREIGN KEY (Date_Key)    REFERENCES dbo.Dim_Date (Date_Key),
    CONSTRAINT FK_FC_Service FOREIGN KEY (Service_Key) REFERENCES dbo.Dim_Service (Service_Key),
    CONSTRAINT FK_FC_Medecin FOREIGN KEY (Medecin_Key) REFERENCES dbo.Dim_Medecin (Medecin_Key),
    CONSTRAINT FK_FC_Patient FOREIGN KEY (Patient_Key) REFERENCES dbo.Dim_Patient (Patient_Key),
    CONSTRAINT CK_FC_Delai   CHECK (Delai_Attente_Min BETWEEN 0 AND 180)
);
GO

-- Grain : une reponse d'enquete (Ref_Enquete) rattachee a une consultation.
-- Date_Key est la date de l'enquete ; le service et le medecin sont ceux de la consultation.
CREATE TABLE dbo.Fact_Satisfaction (
    Fact_Satisfaction_Key  BIGINT IDENTITY(1,1) NOT NULL,
    Date_Key               INT      NOT NULL,
    Service_Key            INT      NOT NULL,
    Medecin_Key            INT      NOT NULL,
    Appreciation_Key       TINYINT  NOT NULL,
    Ref_Enquete            CHAR(7)  NOT NULL,        -- dimension degeneree
    Ref_Consultation       CHAR(7)  NOT NULL,        -- lien (drill-across) avec Fact_Consultation
    Nb_Reponse             TINYINT  NOT NULL CONSTRAINT DF_FS_Nb DEFAULT (1),
    Note_Accueil           TINYINT  NOT NULL,
    Note_Attente           TINYINT  NOT NULL,
    Note_Prise_Charge      TINYINT  NOT NULL,
    CONSTRAINT PK_Fact_Satisfaction PRIMARY KEY (Fact_Satisfaction_Key),
    CONSTRAINT UQ_FS_Ref_Enquete UNIQUE (Ref_Enquete),
    CONSTRAINT FK_FS_Date         FOREIGN KEY (Date_Key)         REFERENCES dbo.Dim_Date (Date_Key),
    CONSTRAINT FK_FS_Service      FOREIGN KEY (Service_Key)      REFERENCES dbo.Dim_Service (Service_Key),
    CONSTRAINT FK_FS_Medecin      FOREIGN KEY (Medecin_Key)      REFERENCES dbo.Dim_Medecin (Medecin_Key),
    CONSTRAINT FK_FS_Appreciation FOREIGN KEY (Appreciation_Key) REFERENCES dbo.Dim_Appreciation (Appreciation_Key),
    CONSTRAINT CK_FS_Accueil      CHECK (Note_Accueil      BETWEEN 1 AND 5),
    CONSTRAINT CK_FS_Attente      CHECK (Note_Attente      BETWEEN 1 AND 5),
    CONSTRAINT CK_FS_PriseCharge  CHECK (Note_Prise_Charge BETWEEN 1 AND 5)
);
GO

CREATE INDEX IX_FC_Date_Service ON dbo.Fact_Consultation (Date_Key, Service_Key);
CREATE INDEX IX_FS_Date_Service ON dbo.Fact_Satisfaction (Date_Key, Service_Key);
CREATE INDEX IX_FS_RefConsult   ON dbo.Fact_Satisfaction (Ref_Consultation);
GO

PRINT 'Base DW_Hopital creee : 5 dimensions et 2 tables de faits (vides).';
GO
