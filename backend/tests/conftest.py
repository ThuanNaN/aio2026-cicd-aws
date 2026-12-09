import pytest
from fastapi.testclient import TestClient

from app.main import app


@pytest.fixture
def client(tmp_path, monkeypatch):
    # log_image() writes to ./app/logs/images: keep test uploads out of the repo
    monkeypatch.chdir(tmp_path)
    return TestClient(app)
