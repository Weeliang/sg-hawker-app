# Multi-stage build for SG Hawker API
FROM python:3.12-slim AS builder

WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt


FROM python:3.12-slim AS runtime

WORKDIR /app
COPY --from=builder /install /usr/local

# Copy application code
COPY main.py db.py models.py schema.sql ./
COPY routers/ ./routers/

# Copy pre-built database (or mount as volume in production)
COPY hawker.db ./hawker.db

ENV PYTHONUNBUFFERED=1
EXPOSE 8000

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "2"]
