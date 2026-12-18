/* ============================================================================
   Projet BI 03 - Analyse de l'activite et de la qualite des services hospitaliers
   Script 05 : objets de support de l'ETL dans DW_Hopital
               - dbo.ETL_Log : journal des traitements (une ligne par table chargee et par execution)
   Principes : - le journal n'est JAMAIS vide par le package (historique des executions) ;
               - Id_Execution = System::ExecutionInstanceGUID de SSIS (une valeur par execution) ;
               - re-executable : la table n'est creee que si elle n'existe pas.
   Execution : ouvrir dans SSMS puis F5 (apres 04_DW_Hopital.sql).
   Remarque  : fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO

USE DW_Hopital;
GO

IF OBJECT_ID(N'dbo.ETL_Log', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ETL_Log (
        Id_Log         INT IDENTITY(1,1) NOT NULL,
        Id_Execution   NVARCHAR(40)   NOT NULL,   -- GUID de l'execution SSIS
        Nom_Package    NVARCHAR(100)  NOT NULL,
        Table_Cible    NVARCHAR(60)   NOT NULL,   -- ex. Dim_Date, Fact_Consultation
        Nb_Source      INT            NOT NULL,   -- lignes attendues (comptage cote ODS ou regle)
        Nb_Charge      INT            NOT NULL,   -- lignes presentes dans la cible apres chargement
        Nb_Rejet       INT            NOT NULL CONSTRAINT DF_ETL_Log_Rejet DEFAULT (0),
        Nb_Quarantaine INT            NOT NULL CONSTRAINT DF_ETL_Log_Quar  DEFAULT (0),
        Statut         VARCHAR(10)    NOT NULL,   -- OK | ECART
        Commentaire    NVARCHAR(200)  NULL,
        Date_Log       DATETIME2(0)   NOT NULL CONSTRAINT DF_ETL_Log_Date DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_ETL_Log PRIMARY KEY (Id_Log),
        CONSTRAINT CK_ETL_Log_Statut CHECK (Statut IN ('OK', 'ECART'))
    );
END
GO

PRINT 'Table dbo.ETL_Log prete dans DW_Hopital.';
GO
