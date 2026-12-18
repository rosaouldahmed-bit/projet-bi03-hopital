# -*- coding: utf-8 -*-
"""
Projet BI 03 - Analyse de l'activite et de la qualite des services hospitaliers
Script 02 : alimentation de la base Hopital_OLTP (simulation reproductible).

Prerequis : la base a ete creee avec 01_Hopital_OLTP_creation.sql.

Exemples
  python 02_alimentation_Hopital_OLTP.py --server localhost
  python 02_alimentation_Hopital_OLTP.py --server localhost --user sa --password "***"
  python 02_alimentation_Hopital_OLTP.py --server localhost --reset
  python 02_alimentation_Hopital_OLTP.py --dry-run --csv enquetes_satisfaction_hopital.csv

Hypotheses de simulation (a reprendre dans le rapport)
  H1  Periode : 1er janvier - 30 juin 2026 ; jours ouvres : dimanche a jeudi.
  H2  CON-001..CON-060 et SRV-001..SRV-012 existent tous (convention du sujet).
      Le service de CON-n (n <= 60) est SRV-(((n-1) mod 12)+1), comme dans le CSV.
  H3  La date de chacune des 60 premieres consultations est anterieure ou egale
      a toutes les dates d'enquete plausibles de cette consultation.
  H4  CON-061..CON-480 sont des consultations non enquetees (la cellule qualite
      n'interroge qu'une partie des patients).
  H5  Delais d'attente : loi gamma, moyenne propre a chaque service, plafonnee a 170 min.
  H6  Volumes : poids par service et legere saisonnalite mensuelle simules.
  H7  Environ 12 % des RDV ne sont pas honores (annules ou patient absent) et
      n'ont donc pas de consultation.
  H8  Le fichier d'enquetes n'est PAS recopie dans l'OLTP (il fait autorite).
  H9  Pediatrie : patients nes en 2011 ou apres ; Gynecologie-Obstetrique : femmes.
Le generateur est initialise par une graine fixe : deux executions donnent
exactement les memes donnees.
"""
import argparse
import csv
import datetime as dt
import random
import re
import sys

SEED = 20260101
DEBUT = dt.date(2026, 1, 1)
FIN = dt.date(2026, 6, 30)
NB_CONSULTATIONS = 480          # CON-001 .. CON-480
NB_CSV = 60                     # CON-001 .. CON-060 referencees par le CSV
TAUX_NON_HONORE = 0.12
PLAFOND_ATTENTE = 170           # minutes (le controle C06 rejette > 180)

POLES = [
    ("POL-001", "Medecine et specialites medicales"),
    ("POL-002", "Mere et enfant"),
    ("POL-003", "Chirurgie et specialites chirurgicales"),
]

# code, nom, pole, salles, moyenne attente (min), poids volume, duree moyenne consultation (min)
SERVICES = [
    ("SRV-001", "Médecine générale",              "POL-001", 4, 25, 14, 15),
    ("SRV-002", "Cardiologie",                    "POL-001", 3, 40,  9, 25),
    ("SRV-003", "Pédiatrie",                      "POL-002", 3, 50, 11, 20),
    ("SRV-004", "Gynécologie-obstétrique",        "POL-002", 3, 45, 10, 25),
    ("SRV-005", "Ophtalmologie",                  "POL-003", 2, 30,  9, 18),
    ("SRV-006", "Oto-rhino-laryngologie",         "POL-003", 2, 20,  7, 15),
    ("SRV-007", "Dermatologie",                   "POL-001", 2, 15,  6, 12),
    ("SRV-008", "Orthopédie-traumatologie",       "POL-003", 3, 65, 10, 20),
    ("SRV-009", "Neurologie",                     "POL-001", 2, 35,  5, 30),
    ("SRV-010", "Endocrinologie-diabétologie",    "POL-001", 2, 28,  7, 25),
    ("SRV-011", "Gastro-entérologie",             "POL-001", 2, 38,  7, 22),
    ("SRV-012", "Urologie",                       "POL-003", 2, 55,  5, 20),
]
MEDECINS_PAR_SERVICE = 3
GRADES = ["Professeur", "Maître de conférences", "Praticien spécialiste", "Résident"]

# poids des mois (janvier..juin) : variation saisonniere simulee (H6)
POIDS_MOIS = {1: 1.15, 2: 1.10, 3: 0.90, 4: 1.00, 5: 1.00, 6: 0.85}

# Dates des 60 premieres consultations (H3) : calculees a partir des dates
# d'enquete du CSV de sorte que consultation <= enquete, un jour ouvre (dim-jeu).
DATES_CON_001_060 = {
    1: '2026-04-30', 2: '2026-01-06', 3: '2026-01-08', 4: '2026-01-15', 5: '2026-01-21',
    6: '2026-01-26', 7: '2026-01-29', 8: '2026-02-03', 9: '2026-02-10', 10: '2026-02-15',
    11: '2026-06-18', 12: '2026-02-25', 13: '2026-01-01', 14: '2026-01-05', 15: '2026-01-08',
    16: '2026-01-14', 17: '2026-01-21', 18: '2026-01-25', 19: '2026-01-29', 20: '2026-02-04',
    21: '2026-02-10', 22: '2026-02-12', 23: '2026-04-20', 24: '2026-02-23', 25: '2026-02-26',
    26: '2026-03-05', 27: '2026-03-10', 28: '2026-03-17', 29: '2026-03-19', 30: '2026-03-25',
    31: '2026-04-01', 32: '2026-04-06', 33: '2026-04-09', 34: '2026-04-14', 35: '2026-04-05',
    36: '2026-04-23', 37: '2026-01-01', 38: '2026-01-05', 39: '2026-01-08', 40: '2026-01-14',
    41: '2026-01-20', 42: '2026-01-22', 43: '2026-01-29', 44: '2026-02-04', 45: '2026-02-08',
    46: '2026-02-12', 47: '2026-02-19', 48: '2026-02-24', 49: '2026-03-02', 50: '2026-03-05',
    51: '2026-03-10', 52: '2026-03-15', 53: '2026-03-19', 54: '2026-03-25', 55: '2026-03-31',
    56: '2026-04-06', 57: '2026-04-09', 58: '2026-04-16', 59: '2026-04-20', 60: '2026-04-23',
}

CRENEAUX = [dt.time(8 + (20 * i) // 60, (20 * i) % 60) for i in range(24)]   # 08:00 .. 15:40


def est_jour_ouvre(d):
    """Dimanche a jeudi (weekday : lundi=0 ... vendredi=4, samedi=5, dimanche=6)."""
    return d.weekday() not in (4, 5)


def jours_ouvres():
    d, out = DEBUT, []
    while d <= FIN:
        if est_jour_ouvre(d):
            out.append(d)
        d += dt.timedelta(days=1)
    return out


# --------------------------------------------------------------------------- #
# 1. Generation des donnees (en memoire, sans base)
# --------------------------------------------------------------------------- #
def generer_donnees():
    rnd = random.Random(SEED)
    ouvres = jours_ouvres()
    poids_jours = [POIDS_MOIS[d.month] for d in ouvres]
    codes = [s[0] for s in SERVICES]
    poids_serv = [s[5] for s in SERVICES]
    profil = {s[0]: s for s in SERVICES}

    poles = list(POLES)
    services = [(s[0], s[1], s[2], s[3]) for s in SERVICES]

    medecins, med_par_service, mid = [], {c: [] for c in codes}, 0
    for c in codes:
        for k in range(MEDECINS_PAR_SERVICE):
            mid += 1
            grade = GRADES[0] if k == 0 else rnd.choice(GRADES[1:])
            medecins.append((mid, "MED-%03d" % mid, grade, c))
            med_par_service[c].append(mid)

    # reservoirs de patients (H9) ; seuls ceux effectivement utilises seront charges
    reservoir = {"adulte": [], "femme": [], "enfant": []}
    pid = 0
    for _ in range(520):
        pid += 1
        sexe = rnd.choice("FM")
        p = (pid, sexe, rnd.randint(1940, 2006))
        reservoir["adulte"].append(p)
        if sexe == "F" and p[2] >= 1966:
            reservoir["femme"].append(p)
    for _ in range(140):
        pid += 1
        reservoir["enfant"].append((pid, rnd.choice("FM"), rnd.randint(2011, 2025)))

    def pool(code):
        return reservoir["enfant"] if code == "SRV-003" else (
            reservoir["femme"] if code == "SRV-004" else reservoir["adulte"])

    pris_med, pris_pat = set(), set()
    evenements = []          # dicts : n (CON-n ou None), code, date, honore

    def placer(ev):
        for _ in range(200):
            med = rnd.choice(med_par_service[ev["code"]])
            slot = rnd.choice(CRENEAUX)
            pat = rnd.choice(pool(ev["code"]))[0]
            if (med, ev["date"], slot) in pris_med or (pat, ev["date"], slot) in pris_pat:
                continue
            pris_med.add((med, ev["date"], slot))
            pris_pat.add((pat, ev["date"], slot))
            ev.update(med=med, slot=slot, pat=pat)
            return
        raise RuntimeError("Impossible de placer un rendez-vous (creneaux satures)")

    # (a) CON-001 .. CON-060 : service et date imposes par la compatibilite CSV (H2, H3)
    for n in range(1, NB_CSV + 1):
        ev = {"n": n, "code": codes[(n - 1) % 12],
              "date": dt.date.fromisoformat(DATES_CON_001_060[n]), "honore": True}
        placer(ev)
        evenements.append(ev)

    # (b) CON-061 .. CON-480 : consultations non enquetees (H4, H6)
    extras = []
    for _ in range(NB_CONSULTATIONS - NB_CSV):
        ev = {"n": None, "code": rnd.choices(codes, poids_serv)[0],
              "date": rnd.choices(ouvres, poids_jours)[0], "honore": True}
        placer(ev)
        extras.append(ev)
    extras.sort(key=lambda e: (e["date"], e["slot"], e["med"]))
    for i, ev in enumerate(extras):
        ev["n"] = NB_CSV + 1 + i
    evenements += extras

    # (c) RDV non honores (H7)
    nb_non = round(NB_CONSULTATIONS * TAUX_NON_HONORE)
    for _ in range(nb_non):
        ev = {"n": None, "code": rnd.choices(codes, poids_serv)[0],
              "date": rnd.choices(ouvres, poids_jours)[0],
              "honore": False, "statut": rnd.choices(["ANNULE", "ABSENT"], [55, 45])[0]}
        placer(ev)
        evenements.append(ev)

    # identifiants RDV dans l'ordre chronologique
    evenements.sort(key=lambda e: (e["date"], e["slot"], e["med"]))
    for i, ev in enumerate(evenements, start=1):
        ev["rdv"] = "RDV-%04d" % i

    # patients effectivement utilises, renumerotes sans trou
    utilises = sorted({e["pat"] for e in evenements})
    tous = {p[0]: p for p in reservoir["adulte"] + reservoir["enfant"]}
    renum = {old: i for i, old in enumerate(utilises, start=1)}
    patients = [("PAT-%04d" % renum[o], tous[o][1], tous[o][2]) for o in utilises]

    # type de RDV : premiere apparition du patient dans la periode = PREMIERE
    vus, rdv, consultations = set(), [], []
    for ev in evenements:
        ref_pat = "PAT-%04d" % renum[ev["pat"]]
        type_rdv = "SUIVI" if ref_pat in vus else "PREMIERE"
        vus.add(ref_pat)
        statut = "HONORE" if ev["honore"] else ev["statut"]
        rdv.append((ev["rdv"], ref_pat, ev["code"], ev["med"], ev["date"], ev["slot"],
                    type_rdv, statut))
        if ev["honore"]:
            _, _, _, _, moy_att, _, moy_dur = profil[ev["code"]]
            debut_rdv = dt.datetime.combine(ev["date"], ev["slot"])
            if rnd.random() < 0.85:
                arrivee = debut_rdv - dt.timedelta(minutes=rnd.randint(0, 25))
            else:
                arrivee = debut_rdv + dt.timedelta(minutes=rnd.randint(1, 15))
            attente = int(min(PLAFOND_ATTENTE, max(3, rnd.gammavariate(2.5, moy_att / 2.5))))
            duree = int(min(60, max(8, rnd.gauss(moy_dur, 5))))
            prise = arrivee + dt.timedelta(minutes=attente)
            consultations.append(("CON-%03d" % ev["n"], ev["rdv"], arrivee, prise,
                                  prise + dt.timedelta(minutes=duree)))
    consultations.sort(key=lambda c: c[0])

    return {"pole": poles, "service": services, "medecin": medecins, "patient": patients,
            "rendez_vous": rdv, "consultation": consultations}


# --------------------------------------------------------------------------- #
# 2. Verification des donnees generees (avant tout chargement)
# --------------------------------------------------------------------------- #
def verifier_donnees(data):
    erreurs = []
    ref_con = {c[0] for c in data["consultation"]}
    ref_srv = {s[0] for s in data["service"]}
    rdv = {r[0]: r for r in data["rendez_vous"]}
    for n in range(1, NB_CSV + 1):
        if "CON-%03d" % n not in ref_con:
            erreurs.append("CON-%03d absente" % n)
    if {"SRV-%03d" % i for i in range(1, 13)} != ref_srv:
        erreurs.append("les services ne sont pas exactement SRV-001..SRV-012")
    if "CON-999" in ref_con or "SRV-999" in ref_srv:
        erreurs.append("une reference invalide du CSV existe dans l'OLTP")
    for ref, rdv_ref, arr, pc, fin in data["consultation"]:
        r = rdv[rdv_ref]
        if r[7] != "HONORE":
            erreurs.append("%s liee a un RDV non honore" % ref)
        if arr.date() != r[4]:
            erreurs.append("%s : arrivee un autre jour que le RDV" % ref)
        if not (pc >= arr and fin > pc):
            erreurs.append("%s : horaires incoherents" % ref)
        if (pc - arr).total_seconds() / 60 > 180:
            erreurs.append("%s : attente aberrante" % ref)
        if not est_jour_ouvre(r[4]) or not (DEBUT <= r[4] <= FIN):
            erreurs.append("%s : date hors periode ou jour non ouvre" % ref)
    for r in data["rendez_vous"]:
        if r[7] == "HONORE" and r[0] not in {c[1] for c in data["consultation"]}:
            erreurs.append("%s honore sans consultation" % r[0])
    return erreurs


def resume(data):
    print("Donnees generees (graine %d) :" % SEED)
    for t in ("pole", "service", "medecin", "patient", "rendez_vous", "consultation"):
        print("  %-13s %5d lignes" % (t, len(data[t])))
    statuts = {}
    for r in data["rendez_vous"]:
        statuts[r[7]] = statuts.get(r[7], 0) + 1
    print("  statuts RDV   :", dict(sorted(statuts.items())))
    att = [(c[3] - c[2]).total_seconds() / 60 for c in data["consultation"]]
    print("  attente moyenne globale : %.1f min (min %d, max %d)" % (sum(att) / len(att), min(att), max(att)))


# --------------------------------------------------------------------------- #
# 3. Compatibilite avec le fichier CSV (lecture seule : le CSV reste intact)
# --------------------------------------------------------------------------- #
def dates_plausibles(texte):
    out = []
    for fmt in ("%Y-%m-%d", "%Y/%m/%d", "%d/%m/%Y", "%m/%d/%Y", "%d-%m-%Y"):
        try:
            out.append(dt.datetime.strptime((texte or "").strip(), fmt).date())
        except ValueError:
            pass
    return out


def controler_csv(data, chemin):
    con = {c[0]: c for c in data["consultation"]}
    rdv = {r[0]: r for r in data["rendez_vous"]}
    srv = {s[0] for s in data["service"]}
    inconnues_con, inconnus_srv, incoherents, avant, total = [], [], [], [], 0
    with open(chemin, encoding="utf-8-sig", newline="") as f:
        for ligne in csv.DictReader(f, delimiter=";"):
            total += 1
            ref = (ligne["Ref_Consultation"] or "").strip().upper()
            code = (ligne["Code_Service"] or "").strip().upper()
            if code and code not in srv:
                inconnus_srv.append((ligne["Ref_Enquete"], code))
            if not re.fullmatch(r"CON-\d{3}", ref) or ref not in con:
                inconnues_con.append((ligne["Ref_Enquete"], ref))
                continue
            service_oltp = rdv[con[ref][1]][2]
            if code in srv and code != service_oltp:
                incoherents.append((ligne["Ref_Enquete"], ref, code, service_oltp))
            jour = con[ref][2].date()
            ds = dates_plausibles(ligne["Date_Enquete"])
            if ds and all(d < jour for d in ds):
                avant.append((ligne["Ref_Enquete"], ref))
    print("Controle de compatibilite avec %s (%d lignes) :" % (chemin, total))
    print("  references de consultation absentes de l'OLTP :", inconnues_con or "aucune")
    print("  codes service absents de l'OLTP               :", inconnus_srv or "aucun")
    print("  service CSV different du service OLTP         :", incoherents or "aucun")
    print("  enquete datee avant la consultation           :", avant or "aucune")
    print("  (les anomalies listees ci-dessus sont celles que l'ETL devra traiter ;")
    print("   les 2 derniers controles doivent etre vides pour que les sources soient compatibles)")
    return not incoherents and not avant


# --------------------------------------------------------------------------- #
# 4. Chargement SQL Server
# --------------------------------------------------------------------------- #
def choisir_pilote(pyodbc):
    pilotes = pyodbc.drivers()
    for nom in ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server"):
        if nom in pilotes:
            return nom
    autres = [p for p in pilotes if "SQL Server" in p]
    if autres:
        return autres[-1]
    sys.exit("Aucun pilote ODBC pour SQL Server n'est installe (voir etape 6 du TP).")


def se_connecter(args):
    try:
        import pyodbc
    except ImportError:
        sys.exit("Module pyodbc absent : pip install pyodbc (environnement virtuel actif ?)")
    chaine = "DRIVER={%s};SERVER=%s;DATABASE=%s;TrustServerCertificate=yes;" % (
        choisir_pilote(pyodbc), args.server, args.database)
    if args.user:
        chaine += "UID=%s;PWD=%s;" % (args.user, args.password or "")
    else:
        chaine += "Trusted_Connection=yes;"
    try:
        return pyodbc.connect(chaine, autocommit=False)
    except pyodbc.Error as e:
        sys.exit("Connexion impossible : %s\n(Erreur 4060 : la base %s n'existe pas sur cette "
                 "instance -> executer d'abord 01_Hopital_OLTP_creation.sql)" % (e, args.database))


ORDRE = ["pole", "service", "medecin", "patient", "rendez_vous", "consultation"]
SQL = {
    "pole": "INSERT INTO dbo.Pole (Code_Pole, Nom_Pole) VALUES (?, ?)",
    "service": "INSERT INTO dbo.Service (Code_Service, Nom_Service, Code_Pole, Nb_Salles_Consult) VALUES (?, ?, ?, ?)",
    "medecin": "INSERT INTO dbo.Medecin (Id_Medecin, Matricule, Grade, Code_Service) VALUES (?, ?, ?, ?)",
    "patient": "INSERT INTO dbo.Patient (Ref_Patient, Sexe, Annee_Naissance) VALUES (?, ?, ?)",
    "rendez_vous": ("INSERT INTO dbo.Rendez_Vous (Ref_RDV, Ref_Patient, Code_Service, Id_Medecin, "
                    "Date_RDV, Heure_RDV, Type_RDV, Statut_RDV) VALUES (?, ?, ?, ?, ?, ?, ?, ?)"),
    "consultation": ("INSERT INTO dbo.Consultation (Ref_Consultation, Ref_RDV, Date_Heure_Arrivee, "
                     "Date_Heure_Prise_Charge, Date_Heure_Fin) VALUES (?, ?, ?, ?, ?)"),
}
TABLES_SQL = {"pole": "Pole", "service": "Service", "medecin": "Medecin", "patient": "Patient",
              "rendez_vous": "Rendez_Vous", "consultation": "Consultation"}


def charger(conn, data, reset):
    cur = conn.cursor()
    cur.execute("SELECT COUNT(*) FROM dbo.Service")
    if cur.fetchone()[0] > 0:
        if not reset:
            sys.exit("La base contient deja des donnees : relancer avec --reset pour la recharger.")
        for cle in reversed(ORDRE):
            cur.execute("DELETE FROM dbo.%s" % TABLES_SQL[cle])
    for cle in ORDRE:
        cur.executemany(SQL[cle], data[cle])
        print("  %-13s %5d lignes chargees" % (TABLES_SQL[cle], len(data[cle])))
    conn.commit()


def controler_base(conn):
    cur = conn.cursor()
    cur.execute("EXEC dbo.usp_ControlerCoherence")
    lignes = cur.fetchall()
    ok = True
    print("Controles de coherence (usp_ControlerCoherence) :")
    for controle, nb in lignes:
        print("  %-68s %d" % (controle, nb))
        ok = ok and nb == 0
    return ok


def main():
    ap = argparse.ArgumentParser(description="Alimentation de la base Hopital_OLTP")
    ap.add_argument("--server", default="localhost", help="instance SQL Server (defaut : localhost)")
    ap.add_argument("--database", default="Hopital_OLTP")
    ap.add_argument("--user", help="login SQL Server (sinon authentification Windows)")
    ap.add_argument("--password")
    ap.add_argument("--reset", action="store_true", help="vide les tables avant rechargement")
    ap.add_argument("--dry-run", action="store_true", help="genere et verifie sans toucher a la base")
    ap.add_argument("--csv", help="chemin du CSV d'enquetes : controle de compatibilite (lecture seule)")
    args = ap.parse_args()

    data = generer_donnees()
    resume(data)
    erreurs = verifier_donnees(data)
    if erreurs:
        sys.exit("Donnees generees incoherentes :\n  " + "\n  ".join(erreurs[:20]))
    print("Verification des donnees generees : OK")
    if args.csv and not controler_csv(data, args.csv):
        sys.exit("Les donnees OLTP ne sont pas compatibles avec le CSV.")
    if args.dry_run:
        print("Mode --dry-run : aucune ecriture en base.")
        return

    conn = se_connecter(args)
    print("Chargement dans %s :" % args.database)
    charger(conn, data, args.reset)
    if not controler_base(conn):
        sys.exit("Au moins un controle de coherence a echoue.")
    print("Alimentation terminee avec succes.")


if __name__ == "__main__":
    main()
