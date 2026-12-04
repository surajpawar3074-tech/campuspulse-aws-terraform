import os
import time
import psycopg2
from flask import Flask, jsonify, request
from psycopg2.extras import RealDictCursor
app = Flask(__name__)
SERVER_NAME = os.environ.get("SERVER_NAME", "unknown")
def get_conn():
    return psycopg2.connect(
        host=os.environ["DB_HOST"],
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        connect_timeout=5,
    )
def init_db(retries=30):
    """Create the students table. Retries because the DB may still be starting."""
    for _ in range(retries):
        try:
            conn = get_conn()
            with conn, conn.cursor() as cur:
                # Lock so two workers / two servers don't create the table at once
                cur.execute("SELECT pg_advisory_xact_lock(42)")
                cur.execute(
                    """
                    CREATE TABLE IF NOT EXISTS students (
                        student_id SERIAL PRIMARY KEY,
                        first_name VARCHAR(50) NOT NULL,
                        last_name  VARCHAR(50) NOT NULL,
                        email      VARCHAR(120) NOT NULL
                    )
                    """
                )
            conn.close()
            return
        except psycopg2.Error as exc:
            print(f"DB not ready yet: {exc}", flush=True)
            time.sleep(5)
    raise RuntimeError("Could not connect to the database")
init_db()
def clean(data):
    fields = [(data or {}).get(k, "").strip() for k in ("first_name", "last_name", "email")]
    return fields if all(fields) else None
@app.get("/health")
def health():
    return jsonify(status="ok", server=SERVER_NAME)
@app.get("/api/server")
def server():
    return jsonify(server=SERVER_NAME)
@app.get("/api/students")
def list_students():
    conn = get_conn()
    with conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute("SELECT * FROM students ORDER BY student_id")
        rows = cur.fetchall()
    conn.close()
    return jsonify(rows)
@app.post("/api/students")
def add_student():
    fields = clean(request.get_json(silent=True))
    if not fields:
        return jsonify(error="first_name, last_name and email are required"), 400
    conn = get_conn()
    with conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            "INSERT INTO students (first_name, last_name, email) VALUES (%s, %s, %s) RETURNING *",
            fields,
        )
        row = cur.fetchone()
    conn.close()
    return jsonify(row), 201
@app.put("/api/students/<int:student_id>")
def update_student(student_id):
    fields = clean(request.get_json(silent=True))
    if not fields:
        return jsonify(error="first_name, last_name and email are required"), 400
    conn = get_conn()
    with conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
                 "UPDATE students SET first_name=%s, last_name=%s, email=%s "
            "WHERE student_id=%s RETURNING *",
            fields + [student_id],
        )
        row = cur.fetchone()
    conn.close()
    if row is None:
        return jsonify(error="student not found"), 404
    return jsonify(row)
@app.delete("/api/students/<int:student_id>")
def delete_student(student_id):
    conn = get_conn()
    with conn, conn.cursor() as cur:
        cur.execute("DELETE FROM students WHERE student_id=%s", (student_id,))
        deleted = cur.rowcount
    conn.close()
    if deleted == 0:
        return jsonify(error="student not found"), 404
    return jsonify(deleted=student_id)

