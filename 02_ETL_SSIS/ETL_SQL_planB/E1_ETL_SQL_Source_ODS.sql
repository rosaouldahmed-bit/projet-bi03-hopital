/* ============================================================================
   Projet BI 03 - Script E1 : ETL en SQL pur (plan B) - equivalent de Pkg_01_Source_ODS
   Cree dans ODS_Hopital la procedure dbo.usp_ETL_Source_ODS :
     1. vide les 7 tables de l'ODS ;
     2. copie les 6 tables de Hopital_OLTP (copie brute, memes colonnes) ;
     3. importe le CSV d'enquetes tel quel (BULK INSERT, tout en texte).
   A utiliser si le package SSIS ne fonctionne pas, ou pour tester sans Visual Studio.
   Pre-requis : scripts 01, 02 (Python) et 03.
   ATTENTION : BULK INSERT lit le fichier depuis le SERVEUR SQL. Placer le CSV dans
   un dossier accessible au service SQL Server, par exemple C:\TP_Hopital\
   (un dossier du profil utilisateur, comme Telechargements, est souvent refuse).
   Remarque  : fichier ecrit sans caracteres accentues.
   ============================================================================ */
SET NOCOUNT ON;
GO
USE ODS_Hopital;
GO

/* Vue d'import : les 8 colonnes du CSV, dans l'ordre du fichier.
   Id_Ligne (IDENTITY), NomFichierSource et DateChargement prennent leurs valeurs par defaut. */
CREATE OR ALTER VIEW dbo.v_Import_Enquete
AS
SELECT Ref_Enquete, Ref_Consultation, Code_Service, Date_Enquete,
       Note_Accueil, Note_Attente, Note_Prise_Charge, Appreciation_Globale
FROM dbo.ODS_Enquete_Satisfaction;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ETL_Source_ODS
    @CheminCSV NVARCHAR(260) = N'C:\TP_Hopital\enquetes_satisfaction_hopital.csv'
AS
BEGIN
    SET NOCOUNT ON;

    /* 1. Vider l'ODS (meme instruction que la tache "SQL - Vider ODS") */
    TRUNCATE TABLE dbo.ODS_Pole;
    TRUNCATE TABLE dbo.ODS_Service;
    TRUNCATE TABLE dbo.ODS_Medecin;
    TRUNCATE TABLE dbo.ODS_Patient;
    TRUNCATE TABLE dbo.ODS_Rendez_Vous;
    TRUNCATE TABLE dbo.ODS_Consultation;
    TRUNCATE TABLE dbo.ODS_Enquete_Satisfaction;

    /* 2. Copie des 6 tables OLTP (equivalent du flux "DFT Tables OLTP-ODS") */
    INSERT INTO dbo.ODS_Pole (Code_Pole, Nom_Pole)
    SELECT Code_Pole, Nom_Pole FROM Hopital_OLTP.dbo.Pole;

    INSERT INTO dbo.ODS_Service (Code_Service, Nom_Service, Code_Pole, Nb_Salles_Consult)
    SELECT Code_Service, Nom_Service, Code_Pole, Nb_Salles_Consult FROM Hopital_OLTP.dbo.Service;

    INSERT INTO dbo.ODS_Medecin (Id_Medecin, Matricule, Grade, Code_Service)
    SELECT Id_Medecin, Matricule, Grade, Code_Service FROM Hopital_OLTP.dbo.Medecin;

    INSERT INTO dbo.ODS_Patient (Ref_Patient, Sexe, Annee_Naissance)
    SELECT Ref_Patient, Sexe, Annee_Naissance FROM Hopital_OLTP.dbo.Patient;

    INSERT INTO dbo.ODS_Rendez_Vous (Ref_RDV, Ref_Patient, Code_Service, Id_Medecin, Date_RDV, Heure_RDV, Type_RDV, Statut_RDV)
    SELECT Ref_RDV, Ref_Patient, Code_Service, Id_Medecin, Date_RDV, Heure_RDV, Type_RDV, Statut_RDV
    FROM Hopital_OLTP.dbo.Rendez_Vous;

    -- Les deux colonnes calculees de l'OLTP sont copiees comme des entiers ordinaires
    INSERT INTO dbo.ODS_Consultation (Ref_Consultation, Ref_RDV, Date_Heure_Arrivee, Date_Heure_Prise_Charge,
                                      Date_Heure_Fin, Delai_Attente_Min, Duree_Consultation_Min)
    SELECT Ref_Consultation, Ref_RDV, Date_Heure_Arrivee, Date_Heure_Prise_Charge,
           Date_Heure_Fin, Delai_Attente_Min, Duree_Consultation_Min
    FROM Hopital_OLTP.dbo.Consultation;

    /* 3. Import brut du CSV (equivalent du flux "DFT CSV enquetes").
          Fichier UTF-8 avec BOM, separateur ';', fins de ligne CRLF, en-tete en ligne 1.
          ROWTERMINATOR '\n' est interprete par BULK INSERT comme CR+LF. */
    DECLARE @sql NVARCHAR(MAX) = N'
        BULK INSERT dbo.v_Import_Enquete
        FROM ''' + REPLACE(@CheminCSV, N'''', N'''''') + N'''
        WITH (FIRSTROW = 2, FIELDTERMINATOR = '';'', ROWTERMINATOR = ''\n'',
              CODEPAGE = ''65001'', DATAFILETYPE = ''char'', TABLOCK);';
    EXEC sys.sp_executesql @sql;

    /* Securite : si le fichier etait lu avec des fins de ligne LF seules, un retour chariot
       resterait colle a la derniere colonne. On ne retire QUE ce caractere technique :
       le contenu des donnees n'est pas modifie (les anomalies restent pour l'ETL). */
    UPDATE dbo.ODS_Enquete_Satisfaction
    SET Appreciation_Globale = REPLACE(Appreciation_Globale, NCHAR(13), N'')
    WHERE Appreciation_Globale LIKE N'%' + NCHAR(13) + N'%';

    /* 4. Controle : nombre de lignes par table de l'ODS */
    SELECT 'ODS_Pole' AS Table_ODS, COUNT(*) AS Nb FROM dbo.ODS_Pole               -- 3
    UNION ALL SELECT 'ODS_Service', COUNT(*) FROM dbo.ODS_Service                  -- 12
    UNION ALL SELECT 'ODS_Medecin', COUNT(*) FROM dbo.ODS_Medecin                  -- 36
    UNION ALL SELECT 'ODS_Patient', COUNT(*) FROM dbo.ODS_Patient                  -- 357
    UNION ALL SELECT 'ODS_Rendez_Vous', COUNT(*) FROM dbo.ODS_Rendez_Vous          -- 538
    UNION ALL SELECT 'ODS_Consultation', COUNT(*) FROM dbo.ODS_Consultation        -- 480
    UNION ALL SELECT 'ODS_Enquete_Satisfaction', COUNT(*) FROM dbo.ODS_Enquete_Satisfaction; -- 100
END;
GO

PRINT 'Procedure ODS_Hopital.dbo.usp_ETL_Source_ODS creee.';
GO
