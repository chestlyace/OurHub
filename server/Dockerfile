FROM python:3.12-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .

USER nobody
ENV PYTHONUNBUFFERED=1
# One process only: sign-in limits and live connections are kept in memory.
# Only Caddy can reach this port, so its word on who is calling is trusted.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8080", \
     "--ws-ping-interval", "300", "--forwarded-allow-ips", "*"]
