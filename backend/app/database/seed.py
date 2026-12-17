"""Database seed data for demonstration subjects, topics, and demo student account."""

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.models.subject import Subject, Topic
from app.models.user import User

DEMO_USER_EMAIL = "student@aiteacher.edu"

SEED_CATALOG = [
    {
        "slug": "physics",
        "name": "Physics",
        "description": "Classical mechanics, electromagnetism, optics, and modern physical laws.",
        "icon_name": "science",
        "sort_order": 1,
        "topics": [
            {
                "slug": "laws-of-motion",
                "name": "Laws of Motion",
                "description": "Newton's three laws of motion, inertia, momentum, and free-body analysis.",
                "estimated_minutes": 25,
                "default_objectives_json": [
                    "Understand inertia and Newton's First Law",
                    "Relate force, mass, and acceleration via F = ma",
                    "Identify action-reaction force pairs in real systems",
                ],
            },
            {
                "slug": "work-energy-power",
                "name": "Work, Energy and Power",
                "description": "Mechanical work, kinetic and potential energy, and conservation of energy.",
                "estimated_minutes": 25,
                "default_objectives_json": [
                    "Define mechanical work and its dot-product form",
                    "Apply the work-energy theorem",
                    "Solve conservation of mechanical energy problems",
                ],
            },
            {
                "slug": "electric-circuits",
                "name": "Electric Circuits & Ohm's Law",
                "description": "Current, voltage, resistance, series and parallel networks, and Kirchhoff's rules.",
                "estimated_minutes": 20,
                "default_objectives_json": [
                    "Relate voltage, current, and resistance using Ohm's Law",
                    "Compute equivalent resistance in series and parallel circuits",
                    "Apply Kirchhoff's voltage and current laws",
                ],
            },
        ],
    },
    {
        "slug": "mathematics",
        "name": "Mathematics",
        "description": "Calculus, linear algebra, probability, and analytical problem solving.",
        "icon_name": "calculate",
        "sort_order": 2,
        "topics": [
            {
                "slug": "differential-calculus",
                "name": "Differential Calculus",
                "description": "Limits, derivatives as rates of change, chain rule, and optimization.",
                "estimated_minutes": 30,
                "default_objectives_json": [
                    "Interpret the derivative geometrically and physically",
                    "Apply power, product, quotient, and chain rules",
                    "Find maxima and minima using first and second derivatives",
                ],
            },
            {
                "slug": "linear-algebra",
                "name": "Matrices & Linear Transformations",
                "description": "Vectors, matrix multiplication, determinants, and eigenvalues.",
                "estimated_minutes": 30,
                "default_objectives_json": [
                    "Represent linear systems in matrix form Ax = b",
                    "Compute determinants and understand invertibility",
                    "Interpret eigenvalues and eigenvectors geometrically",
                ],
            },
            {
                "slug": "probability-bayes",
                "name": "Probability & Bayes' Theorem",
                "description": "Conditional probability, independence, and Bayesian updating.",
                "estimated_minutes": 20,
                "default_objectives_json": [
                    "Compute conditional probabilities accurately",
                    "Distinguish independent vs mutually exclusive events",
                    "Apply Bayes' theorem to diagnostic problems",
                ],
            },
        ],
    },
    {
        "slug": "computer-science",
        "name": "Computer Science",
        "description": "Algorithms, data structures, operating systems, and database engineering.",
        "icon_name": "computer",
        "sort_order": 3,
        "topics": [
            {
                "slug": "data-structures-graphs",
                "name": "Trees & Graph Algorithms",
                "description": "BFS, DFS, shortest paths, and hierarchical tree traversals.",
                "estimated_minutes": 30,
                "default_objectives_json": [
                    "Model problems using adjacency lists and matrices",
                    "Compare Breadth-First Search and Depth-First Search",
                    "Trace Dijkstra's shortest-path algorithm",
                ],
            },
            {
                "slug": "operating-systems",
                "name": "Process Scheduling & Deadlocks",
                "description": "CPU scheduling algorithms, concurrency, mutexes, and deadlock avoidance.",
                "estimated_minutes": 25,
                "default_objectives_json": [
                    "Compare FCFS, SJF, and Round-Robin scheduling",
                    "Identify the four Coffman conditions for deadlock",
                    "Understand semaphores and critical sections",
                ],
            },
            {
                "slug": "database-normalization",
                "name": "Relational Databases & Normalization",
                "description": "ER modeling, functional dependencies, 1NF to BCNF, and indexing.",
                "estimated_minutes": 25,
                "default_objectives_json": [
                    "Eliminate update anomalies using 1NF, 2NF, and 3NF",
                    "Design primary and foreign key relationships",
                    "Understand how B-Tree indexes accelerate queries",
                ],
            },
        ],
    },
    {
        "slug": "chemistry",
        "name": "Chemistry",
        "description": "Atomic structure, chemical bonding, thermodynamics, and reaction kinetics.",
        "icon_name": "biotech",
        "sort_order": 4,
        "topics": [
            {
                "slug": "chemical-bonding",
                "name": "Chemical Bonding & Molecular Geometry",
                "description": "Ionic, covalent, metallic bonds, VSEPR theory, and hybridization.",
                "estimated_minutes": 20,
                "default_objectives_json": [
                    "Differentiate ionic and covalent electron sharing",
                    "Predict molecular shapes using VSEPR theory",
                    "Relate polarity to electronegativity differences",
                ],
            },
            {
                "slug": "thermodynamics",
                "name": "Chemical Thermodynamics",
                "description": "Enthalpy, entropy, Gibbs free energy, and spontaneity.",
                "estimated_minutes": 25,
                "default_objectives_json": [
                    "Apply the First Law of Thermodynamics to reactions",
                    "Interpret entropy changes in physical and chemical processes",
                    "Predict reaction spontaneity using Delta G = Delta H - T Delta S",
                ],
            },
        ],
    },
    {
        "slug": "biology",
        "name": "Biology",
        "description": "Cellular mechanisms, molecular genetics, and human physiology.",
        "icon_name": "spa",
        "sort_order": 5,
        "topics": [
            {
                "slug": "dna-replication",
                "name": "DNA Structure & Protein Synthesis",
                "description": "Central dogma of molecular biology: replication, transcription, and translation.",
                "estimated_minutes": 20,
                "default_objectives_json": [
                    "Describe complementary base pairing in DNA",
                    "Trace mRNA transcription from a DNA template",
                    "Explain how ribosomes translate codons into amino acids",
                ],
            },
        ],
    },
]


def seed_initial_data(db: Session) -> None:
    """Idempotently seed demo user and initial subjects/topics."""
    existing_user = db.scalar(select(User).where(User.email == DEMO_USER_EMAIL))
    if existing_user is None:
        demo_user = User(
            email=DEMO_USER_EMAIL,
            full_name="Aarav Sharma (Demo Student)",
            hashed_password=hash_password("DemoPass123!"),
            preferred_level="Beginner",
            is_active=True,
        )
        db.add(demo_user)

    for subject_data in SEED_CATALOG:
        subject = db.scalar(select(Subject).where(Subject.slug == subject_data["slug"]))
        if subject is None:
            subject = Subject(
                slug=subject_data["slug"],
                name=subject_data["name"],
                description=subject_data["description"],
                icon_name=subject_data["icon_name"],
                sort_order=subject_data["sort_order"],
            )
            db.add(subject)
            db.flush()

        for idx, topic_data in enumerate(subject_data["topics"], start=1):
            topic = db.scalar(select(Topic).where(Topic.slug == topic_data["slug"]))
            if topic is None:
                topic = Topic(
                    subject_id=subject.id,
                    slug=topic_data["slug"],
                    name=topic_data["name"],
                    description=topic_data["description"],
                    estimated_minutes=topic_data["estimated_minutes"],
                    default_objectives_json=topic_data["default_objectives_json"],
                    sort_order=idx,
                )
                db.add(topic)

    db.commit()
