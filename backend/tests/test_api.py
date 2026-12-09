from pathlib import Path

SAMPLE = Path(__file__).parent / "data" / "greeting.png"  # the image says "Hello MLOps 2026"


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_predict_reads_text(client):
    with SAMPLE.open("rb") as f:
        r = client.post("/ocr/predict", files={"file_upload": ("greeting.png", f, "image/png")})
    assert r.status_code == 200
    body = r.json()
    assert body["status_code"] == 200
    text = " ".join(item["text"] for item in body["data"])
    assert "Hello" in text
    for item in body["data"]:
        assert len(item["bbox"]) == 4
        assert 0 <= item["score"] <= 1


def test_predict_rejects_non_image(client):
    files = {"file_upload": ("note.txt", b"not an image", "text/plain")}
    r = client.post("/ocr/predict", files=files)
    assert r.status_code == 422
