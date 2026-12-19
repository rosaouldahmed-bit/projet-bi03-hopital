# Schémas des modèles – Projet BI 03

Ces diagrammes s'affichent directement sur GitHub (format Mermaid). Pour le rapport, faire une capture d'écran depuis la page GitHub, ou coller le code dans https://mermaid.live pour exporter une image PNG ou SVG.

## 1. Modèle relationnel de la base opérationnelle Hopital_OLTP

Script : `01_Base_de_donnees/01_Hopital_OLTP_creation.sql`

```mermaid
erDiagram
    POLE ||--|{ SERVICE : "regroupe"
    SERVICE ||--|{ MEDECIN : "emploie"
    SERVICE ||--o{ RENDEZ_VOUS : "programme"
    MEDECIN ||--o{ RENDEZ_VOUS : "assure"
    PATIENT ||--|{ RENDEZ_VOUS : "prend"
    RENDEZ_VOUS ||--o| CONSULTATION : "donne lieu a (si HONORE)"

    POLE {
        char7 Code_Pole PK "POL-xxx"
        nvarchar80 Nom_Pole UK
    }
    SERVICE {
        char7 Code_Service PK "SRV-001 a SRV-012"
        nvarchar80 Nom_Service UK
        char7 Code_Pole FK
        tinyint Nb_Salles_Consult "> 0"
    }
    MEDECIN {
        int Id_Medecin PK
        char7 Matricule UK "MED-xxx, anonymise"
        nvarchar40 Grade
        char7 Code_Service FK
    }
    PATIENT {
        char8 Ref_Patient PK "PAT-xxxx, anonymise"
        char1 Sexe "F ou M"
        smallint Annee_Naissance "1920 a 2026"
    }
    RENDEZ_VOUS {
        char8 Ref_RDV PK "RDV-xxxx"
        char8 Ref_Patient FK
        char7 Code_Service FK
        int Id_Medecin FK "medecin du meme service"
        date Date_RDV "janv. a juin 2026, dim. a jeu."
        time Heure_RDV "creneaux de 20 min, 08:00 a 15:40"
        varchar10 Type_RDV "PREMIERE ou SUIVI"
        varchar10 Statut_RDV "HONORE, ANNULE, ABSENT"
    }
    CONSULTATION {
        char7 Ref_Consultation PK "CON-xxx"
        char8 Ref_RDV FK,UK "un RDV = au plus une consultation"
        datetime2 Date_Heure_Arrivee
        datetime2 Date_Heure_Prise_Charge ">= arrivee"
        datetime2 Date_Heure_Fin "> prise en charge"
        int Delai_Attente_Min "calcule"
        int Duree_Consultation_Min "calcule"
    }
```

## 2. Schéma en constellation de l'entrepôt DW_Hopital

Script : `03_Data_Warehouse/Scripts_SQL/04_DW_Hopital.sql`. Deux tables de faits ; `Dim_Date`, `Dim_Service` et `Dim_Medecin` sont des **dimensions conformes** (partagées par les deux faits).

```mermaid
erDiagram
    DIM_DATE ||--o{ FACT_CONSULTATION : "date d'arrivee"
    DIM_SERVICE ||--o{ FACT_CONSULTATION : "decrit"
    DIM_MEDECIN ||--o{ FACT_CONSULTATION : "decrit"
    DIM_PATIENT ||--o{ FACT_CONSULTATION : "decrit"
    DIM_DATE ||--o{ FACT_SATISFACTION : "date d'enquete"
    DIM_SERVICE ||--o{ FACT_SATISFACTION : "service de la consultation"
    DIM_MEDECIN ||--o{ FACT_SATISFACTION : "decrit"
    DIM_APPRECIATION ||--o{ FACT_SATISFACTION : "decrit"

    FACT_CONSULTATION {
        bigint Fact_Consultation_Key PK
        int Date_Key FK
        int Service_Key FK
        int Medecin_Key FK
        int Patient_Key FK
        char7 Ref_Consultation UK "dimension degeneree"
        tinyint Nb_Consultation "mesure additive (1)"
        smallint Delai_Attente_Min "mesure a moyenner"
        smallint Duree_Consultation_Min "mesure a moyenner"
    }
    FACT_SATISFACTION {
        bigint Fact_Satisfaction_Key PK
        int Date_Key FK
        int Service_Key FK
        int Medecin_Key FK
        tinyint Appreciation_Key FK
        char7 Ref_Enquete UK "dimension degeneree"
        char7 Ref_Consultation "lien drill-across"
        tinyint Nb_Reponse "mesure additive (1)"
        tinyint Note_Accueil "1 a 5"
        tinyint Note_Attente "1 a 5"
        tinyint Note_Prise_Charge "1 a 5"
    }
    DIM_DATE {
        int Date_Key PK "AAAAMMJJ"
        date Date_Complete UK
        smallint Annee "Annee > Trimestre > Mois > Jour"
        tinyint Trimestre
        tinyint Mois
        varchar12 Nom_Mois
        tinyint Semaine_Annee "ISO 8601"
        tinyint Jour_Semaine "1 = dimanche"
        varchar10 Nom_Jour
        bit Est_Jour_Ouvre "dimanche a jeudi"
    }
    DIM_SERVICE {
        int Service_Key PK "cle de substitution"
        char7 Code_Service UK "cle metier"
        nvarchar80 Nom_Service "Pole > Service"
        char7 Code_Pole
        nvarchar80 Nom_Pole
        tinyint Nb_Salles_Consult
    }
    DIM_MEDECIN {
        int Medecin_Key PK
        int Id_Medecin UK
        char7 Matricule
        nvarchar40 Grade
        char7 Code_Service
    }
    DIM_PATIENT {
        int Patient_Key PK
        char8 Ref_Patient UK
        char1 Sexe
        smallint Annee_Naissance
        varchar10 Tranche_Age
    }
    DIM_APPRECIATION {
        tinyint Appreciation_Key PK "0 = Non renseigne"
        nvarchar20 Libelle_Appreciation UK
        tinyint Ordre_Satisfaction
    }
```

## 3. Architecture du flux ETL

```mermaid
flowchart LR
    A[(Hopital_OLTP<br/>6 tables)] -->|Pkg_01| C[(ODS_Hopital<br/>copie brute)]
    B[/CSV enquetes<br/>100 lignes, intact/] -->|Pkg_01<br/>Conversion de donnees| C
    C -->|Pkg_02| D[Dimensions<br/>Date, Service, Medecin,<br/>Patient, Appreciation]
    C -->|Pkg_03 : usp_Preparer_Staging| E[STG_Enquete<br/>statut + motif]
    E -->|VALIDE 95| F[Fact_Satisfaction]
    E -->|REJET 1 + QUARANTAINE 4| G[ODS_Rejets_Enquete]
    C -->|Pkg_03 : Recherches| H[Fact_Consultation<br/>480]
    D --> F
    D --> H
    F & H --> I[(DW_Hopital)]
    I --> J[Cube SSAS] --> K[Power BI]
    D & F & H -.journal.-> L[ETL_Log]
```
