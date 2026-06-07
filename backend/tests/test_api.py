"""
Phase 6 — API Tests
Run: pytest tests/test_api.py -v
"""

import sys, os
sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))

import pytest
from fastapi.testclient import TestClient
from main import app

client = TestClient(app)


# ── /health ───────────────────────────────────────────────────────────────

def test_health_ok():
    r = client.get("/api/v1/health")
    assert r.status_code == 200
    data = r.json()["data"]
    assert data["status"] == "ok"
    assert data["hawker_centres"] > 0
    assert data["stalls"] > 0


# ── /centres ──────────────────────────────────────────────────────────────

def test_centres_list():
    r = client.get("/api/v1/centres")
    assert r.status_code == 200
    body = r.json()
    assert "data" in body and "meta" in body
    assert body["meta"]["total"] > 0
    assert len(body["data"]) <= 20


def test_centres_pagination():
    r1 = client.get("/api/v1/centres?page=1&limit=5")
    r2 = client.get("/api/v1/centres?page=2&limit=5")
    assert r1.status_code == 200
    assert r2.status_code == 200
    ids1 = [c["id"] for c in r1.json()["data"]]
    ids2 = [c["id"] for c in r2.json()["data"]]
    assert set(ids1).isdisjoint(set(ids2)), "Paginated results should not overlap"


def test_centres_proximity_filter():
    # Adam Road Food Centre is around lat=1.324, lng=103.814
    r = client.get("/api/v1/centres?lat=1.324&lng=103.814&radius_km=1")
    assert r.status_code == 200
    data = r.json()["data"]
    # Should find Adam Road Food Centre nearby
    names = [c["name"] for c in data]
    assert any("Adam" in n for n in names), f"Expected Adam Road in proximity results: {names}"


def test_centres_type_filter():
    r = client.get("/api/v1/centres?type=HC")
    assert r.status_code == 200
    data = r.json()["data"]
    for c in data:
        assert c["type_of_centre"] == "HC"


def test_centres_type_filter_empty():
    r = client.get("/api/v1/centres?type=INVALID")
    assert r.status_code == 200
    assert r.json()["meta"]["total"] == 0


# ── /centres/{id} ─────────────────────────────────────────────────────────

def test_centre_detail():
    # Get first centre ID
    r = client.get("/api/v1/centres?limit=1")
    centre_id = r.json()["data"][0]["id"]

    r = client.get(f"/api/v1/centres/{centre_id}")
    assert r.status_code == 200
    data = r.json()["data"]
    assert "stalls" in data
    assert isinstance(data["stalls"], list)


def test_centre_not_found():
    r = client.get("/api/v1/centres/999999")
    assert r.status_code == 404


# ── /centres/{id}/stalls ──────────────────────────────────────────────────

def test_centre_stalls():
    r = client.get("/api/v1/centres?limit=1")
    centre_id = r.json()["data"][0]["id"]

    r = client.get(f"/api/v1/centres/{centre_id}/stalls")
    assert r.status_code == 200
    body = r.json()
    assert body["meta"]["total"] >= 0


def test_centre_stalls_grade_filter():
    r = client.get("/api/v1/centres?limit=1")
    centre_id = r.json()["data"][0]["id"]

    r = client.get(f"/api/v1/centres/{centre_id}/stalls?safe_grade=A")
    assert r.status_code == 200
    for stall in r.json()["data"]:
        assert stall["safe_grade"] == "A"


def test_centre_stalls_not_found():
    r = client.get("/api/v1/centres/999999/stalls")
    assert r.status_code == 404


# ── /stalls ───────────────────────────────────────────────────────────────

def test_stalls_list():
    r = client.get("/api/v1/stalls")
    assert r.status_code == 200
    body = r.json()
    assert body["meta"]["total"] > 0


def test_stalls_name_search():
    r = client.get("/api/v1/stalls?q=chicken")
    assert r.status_code == 200
    for stall in r.json()["data"]:
        assert "chicken" in stall["name"].lower()


def test_stalls_name_search_no_results():
    r = client.get("/api/v1/stalls?q=xyznonexistentstall12345")
    assert r.status_code == 200
    assert r.json()["meta"]["total"] == 0


def test_stalls_proximity():
    r = client.get("/api/v1/stalls?lat=1.324&lng=103.814&radius_km=0.5")
    assert r.status_code == 200
    assert r.json()["meta"]["total"] >= 0


def test_stalls_out_of_range_radius():
    r = client.get("/api/v1/stalls?lat=1.3&lng=103.8&radius_km=0.001")
    assert r.status_code == 200
    assert r.json()["meta"]["total"] == 0


# ── /stalls/{id} ──────────────────────────────────────────────────────────

def test_stall_detail():
    r = client.get("/api/v1/stalls?limit=1")
    stall_id = r.json()["data"][0]["id"]

    r = client.get(f"/api/v1/stalls/{stall_id}")
    assert r.status_code == 200
    data = r.json()["data"]
    assert "centre_name" in data
    assert "licence_no" in data


def test_stall_not_found():
    r = client.get("/api/v1/stalls/999999")
    assert r.status_code == 404


# ── /cuisines ─────────────────────────────────────────────────────────────

def test_cuisines_list():
    r = client.get("/api/v1/cuisines")
    assert r.status_code == 200
    data = r.json()["data"]
    assert isinstance(data, list)
    for item in data:
        assert "cuisine_type" in item and "count" in item
