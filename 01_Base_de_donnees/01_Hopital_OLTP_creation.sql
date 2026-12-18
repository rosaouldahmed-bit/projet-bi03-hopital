/* ============================================================================
   Projet BI 03 - Analyse de l'activite et de la qualite des services hospitaliers
   Script 01 : creation de la base Hopital_OLTP (6 tables, vides) et de la
               procedure de controle usp_ControlerCoherence
   SGBD      : SQL Server 2016 SP1 ou plus recent (CREATE OR ALTER)
   Execution : ouvrir dans SSMS puis F5. Le script est re-executable : il
               supprime puis recree les objets (la base est videe).
   Remarque  : le fichier est volontairement ecrit sans caracteres accentues
               pour eviter tout probleme d'encodage dans SSMS.
   ============================================================================ */
SET NOCOUNT ON;
GO

IF DB_ID(N'Hopital_OLTP') IS NULL
    CREATE DATABASE Hopital_OLTP;
GO

USE Hopital_OLTP;
GO

/* ---------------------------------------------------------------------------
   0. Nettoyage (ordre inverse des dependances)
   --------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.usp_ControlerCoherence', N'P') IS NOT NULL DROP PROCEDURE dbo.usp_ControlerCoherence;
IF OBJECT_ID(N'dbo.Consultation', N'U')  IS NOT NULL DROP TABLE dbo.Consultation;
IF OBJECT_ID(N'dbo.Rendez_Vous', N'U')   IS NOT NULL DROP TABLE dbo.Rendez_Vous;
IF OBJECT_ID(N'dbo.Patient', N'U')       IS NOT NULL DROP TABLE dbo.Patient;
IF OBJECT_ID(N'dbo.Medecin', N'U')       IS NOT NULL DROP TABLE dbo.Medecin;
IF OBJECT_ID(N'dbo.Service', N'U')       IS NOT NULL DROP TABLE dbo.Service;
IF OBJECT_ID(N'dbo.Pole', N'U')          IS NOT NULL DROP TABLE dbo.Pole;
GO

/* ---------------------------------------------------------------------------
   1. Tables
   --------------------------------------------------------------------------- */

-- Pole hospitalier : regroupement de services (hierarchie Service -> Pole)
CREATE TABLE dbo.Pole (
    Code_Pole   CHAR(7)       NOT NULL,
    Nom_Pole    NVARCHAR(80)  NOT NULL,
    CONSTRAINT PK_Pole        PRIMARY KEY (Code_Pole),
    CONSTRAINT UQ_Pole_Nom    UNIQUE (Nom_Pole),
    CONSTRAINT CK_Pole_Code   CHECK (Code_Pole LIKE 'POL-[0-9][0-9][0-9]')
);
GO

-- Service de consultation (convention du sujet : SRV-001 a SRV-012)
CREATE TABLE dbo.Service (
    Code_Service        CHAR(7)       NOT NULL,
    Nom_Service         NVARCHAR(80)  NOT NULL,
    Code_Pole           CHAR(7)       NOT NULL,
    Nb_Salles_Consult   TINYINT       NOT NULL,
    CONSTRAINT PK_Service         PRIMARY KEY (Code_Service),
    CONSTRAINT UQ_Service_Nom     UNIQUE (Nom_Service),
    CONSTRAINT FK_Service_Pole    FOREIGN KEY (Code_Pole) REFERENCES dbo.Pole (Code_Pole),
    CONSTRAINT CK_Service_Code    CHECK (Code_Service LIKE 'SRV-[0-9][0-9][0-9]'),
    CONSTRAINT CK_Service_Salles  CHECK (Nb_Salles_Consult > 0)
);
GO

-- Medecin : identifie par un matricule anonymise (aucune donnee nominative)
CREATE TABLE dbo.Medecin (
    Id_Medecin    INT           NOT NULL,
    Matricule     CHAR(7)       NOT NULL,
    Grade         NVARCHAR(40)  NOT NULL,
    Code_Service  CHAR(7)       NOT NULL,
    CONSTRAINT PK_Medecin            PRIMARY KEY (Id_Medecin),
    CONSTRAINT UQ_Medecin_Matricule  UNIQUE (Matricule),
    -- cle candidate supplementaire : permet la cle etrangere composite de Rendez_Vous
    CONSTRAINT UQ_Medecin_Service    UNIQUE (Id_Medecin, Code_Service),
    CONSTRAINT FK_Medecin_Service    FOREIGN KEY (Code_Service) REFERENCES dbo.Service (Code_Service),
    CONSTRAINT CK_Medecin_Matricule  CHECK (Matricule LIKE 'MED-[0-9][0-9][0-9]')
);
GO

-- Patient : reference technique anonymisee, aucune donnee nominative
CREATE TABLE dbo.Patient (
    Ref_Patient       CHAR(8)   NOT NULL,
    Sexe              CHAR(1)   NOT NULL,
    Annee_Naissance   SMALLINT  NOT NULL,
    CONSTRAINT PK_Patient       PRIMARY KEY (Ref_Patient),
    CONSTRAINT CK_Patient_Ref   CHECK (Ref_Patient LIKE 'PAT-[0-9][0-9][0-9][0-9]'),
    CONSTRAINT CK_Patient_Sexe  CHECK (Sexe IN ('F', 'M')),
    CONSTRAINT CK_Patient_Naiss CHECK (Annee_Naissance BETWEEN 1920 AND 2026)
);
GO

-- Rendez-vous programme (honore, annule ou patient absent)
CREATE TABLE dbo.Rendez_Vous (
    Ref_RDV       CHAR(8)      NOT NULL,
    Ref_Patient   CHAR(8)      NOT NULL,
    Code_Service  CHAR(7)      NOT NULL,
    Id_Medecin    INT          NOT NULL,
    Date_RDV      DATE         NOT NULL,
    Heure_RDV     TIME(0)      NOT NULL,
    Type_RDV      VARCHAR(10)  NOT NULL,   -- PREMIERE | SUIVI
    Statut_RDV    VARCHAR(10)  NOT NULL,   -- HONORE | ANNULE | ABSENT
    CONSTRAINT PK_RendezVous          PRIMARY KEY (Ref_RDV),
    CONSTRAINT FK_RDV_Patient         FOREIGN KEY (Ref_Patient)  REFERENCES dbo.Patient (Ref_Patient),
    CONSTRAINT FK_RDV_Service         FOREIGN KEY (Code_Service) REFERENCES dbo.Service (Code_Service),
    -- le medecin doit appartenir au service du rendez-vous
    CONSTRAINT FK_RDV_Medecin_Service FOREIGN KEY (Id_Medecin, Code_Service)
                                      REFERENCES dbo.Medecin (Id_Medecin, Code_Service),
    -- un medecin ne peut pas avoir deux rendez-vous au meme creneau
    CONSTRAINT UQ_RDV_Medecin_Creneau UNIQUE (Id_Medecin, Date_RDV, Heure_RDV),
    -- un patient ne peut pas avoir deux rendez-vous au meme creneau
    CONSTRAINT UQ_RDV_Patient_Creneau UNIQUE (Ref_Patient, Date_RDV, Heure_RDV),
    CONSTRAINT CK_RDV_Ref             CHECK (Ref_RDV LIKE 'RDV-[0-9][0-9][0-9][0-9]'),
    CONSTRAINT CK_RDV_Periode         CHECK (Date_RDV BETWEEN '20260101' AND '20260630'),
    -- RG9 : creneaux de 20 minutes de 08:00 a 15:40 (dernier creneau 15:40)
    CONSTRAINT CK_RDV_Horaire         CHECK (Heure_RDV BETWEEN '08:00:00' AND '15:40:00'
                                             AND DATEPART(MINUTE, Heure_RDV) % 20 = 0
                                             AND DATEPART(SECOND, Heure_RDV) = 0),
    CONSTRAINT CK_RDV_Type            CHECK (Type_RDV   IN ('PREMIERE', 'SUIVI')),
    CONSTRAINT CK_RDV_Statut          CHECK (Statut_RDV IN ('HONORE', 'ANNULE', 'ABSENT'))
);
GO

-- Consultation : un rendez-vous honore donne lieu a exactement une consultation
-- (Ref_Consultation suit la convention du sujet : CON-001, CON-002, ...)
CREATE TABLE dbo.Consultation (
    Ref_Consultation         CHAR(7)      NOT NULL,
    Ref_RDV                  CHAR(8)      NOT NULL,
    Date_Heure_Arrivee       DATETIME2(0) NOT NULL,
    Date_Heure_Prise_Charge  DATETIME2(0) NOT NULL,
    Date_Heure_Fin           DATETIME2(0) NOT NULL,
    -- mesures derivees (en minutes), calculees et stockees par le SGBD
    Delai_Attente_Min        AS DATEDIFF(MINUTE, Date_Heure_Arrivee, Date_Heure_Prise_Charge) PERSISTED,
    Duree_Consultation_Min   AS DATEDIFF(MINUTE, Date_Heure_Prise_Charge, Date_Heure_Fin)     PERSISTED,
    CONSTRAINT PK_Consultation        PRIMARY KEY (Ref_Consultation),
    CONSTRAINT UQ_Consultation_RDV    UNIQUE (Ref_RDV),
    CONSTRAINT FK_Consultation_RDV    FOREIGN KEY (Ref_RDV) REFERENCES dbo.Rendez_Vous (Ref_RDV),
    CONSTRAINT CK_Consultation_Ref    CHECK (Ref_Consultation LIKE 'CON-[0-9][0-9][0-9]'),
    CONSTRAINT CK_Consult_PriseCharge CHECK (Date_Heure_Prise_Charge >= Date_Heure_Arrivee),
    CONSTRAINT CK_Consult_Fin         CHECK (Date_Heure_Fin > Date_Heure_Prise_Charge)
);
GO

/* ---------------------------------------------------------------------------
   2. Index utiles aux jointures et aux futurs chargements ETL
   --------------------------------------------------------------------------- */
CREATE INDEX IX_RDV_Service_Date ON dbo.Rendez_Vous (Code_Service, Date_RDV);
CREATE INDEX IX_RDV_Patient      ON dbo.Rendez_Vous (Ref_Patient);
CREATE INDEX IX_Medecin_Service  ON dbo.Medecin (Code_Service);
GO

/* ---------------------------------------------------------------------------
   3. Procedure de controle de coherence
      Renvoie une ligne par controle ; apres alimentation, NbViolations doit
      valoir 0 pour tous les controles.
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_ControlerCoherence
AS
BEGIN
    SET NOCOUNT ON;

    SELECT N'C01 - Consultation rattachee a un RDV non honore' AS Controle,
           COUNT(*) AS NbViolations
    FROM dbo.Consultation c
    JOIN dbo.Rendez_Vous r ON r.Ref_RDV = c.Ref_RDV
    WHERE r.Statut_RDV <> 'HONORE'

    UNION ALL
    SELECT N'C02 - RDV honore sans consultation', COUNT(*)
    FROM dbo.Rendez_Vous r
    WHERE r.Statut_RDV = 'HONORE'
      AND NOT EXISTS (SELECT 1 FROM dbo.Consultation c WHERE c.Ref_RDV = r.Ref_RDV)

    UNION ALL
    SELECT N'C03 - Date d''arrivee differente de la date du RDV', COUNT(*)
    FROM dbo.Consultation c
    JOIN dbo.Rendez_Vous r ON r.Ref_RDV = c.Ref_RDV
    WHERE CAST(c.Date_Heure_Arrivee AS DATE) <> r.Date_RDV

    UNION ALL
    SELECT N'C04 - Prise en charge anterieure a l''arrivee', COUNT(*)
    FROM dbo.Consultation
    WHERE Date_Heure_Prise_Charge < Date_Heure_Arrivee

    UNION ALL
    SELECT N'C05 - Fin de consultation non posterieure a la prise en charge', COUNT(*)
    FROM dbo.Consultation
    WHERE Date_Heure_Fin <= Date_Heure_Prise_Charge

    UNION ALL
    SELECT N'C06 - Delai d''attente aberrant (< 0 ou > 180 min)', COUNT(*)
    FROM dbo.Consultation
    WHERE Delai_Attente_Min < 0 OR Delai_Attente_Min > 180

    UNION ALL
    SELECT N'C07 - Consultation hors periode janvier-juin 2026', COUNT(*)
    FROM dbo.Consultation
    WHERE Date_Heure_Arrivee < '20260101' OR Date_Heure_Arrivee >= '20260701'

    UNION ALL
    -- 1900-01-07 est un dimanche : reste 0..4 = dimanche..jeudi, 5 = vendredi, 6 = samedi
    SELECT N'C08 - RDV un jour non ouvre (vendredi ou samedi)', COUNT(*)
    FROM dbo.Rendez_Vous
    WHERE DATEDIFF(DAY, '19000107', Date_RDV) % 7 IN (5, 6)

    UNION ALL
    SELECT N'C09 - Medecin non rattache au service du RDV', COUNT(*)
    FROM dbo.Rendez_Vous r
    JOIN dbo.Medecin m ON m.Id_Medecin = r.Id_Medecin
    WHERE m.Code_Service <> r.Code_Service

    UNION ALL
    SELECT N'C10 - Service sans medecin', COUNT(*)
    FROM dbo.Service s
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Medecin m WHERE m.Code_Service = s.Code_Service)

    UNION ALL
    SELECT N'C11 - Medecin avec deux RDV au meme creneau', COUNT(*)
    FROM (SELECT Id_Medecin, Date_RDV, Heure_RDV
          FROM dbo.Rendez_Vous
          GROUP BY Id_Medecin, Date_RDV, Heure_RDV
          HAVING COUNT(*) > 1) x

    UNION ALL
    SELECT N'C12 - Patient sans aucun RDV', COUNT(*)
    FROM dbo.Patient p
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Rendez_Vous r WHERE r.Ref_Patient = p.Ref_Patient);
END;
GO

PRINT 'Base Hopital_OLTP creee : 6 tables vides et procedure usp_ControlerCoherence.';
GO
