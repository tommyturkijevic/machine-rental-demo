FROM python:3.13-slim
RUN pip install --no-cache-dir "psycopg[binary]==3.2.10" "faker==40.1.0" tzdata || pip install --no-cache-dir "psycopg[binary]" "faker>=40,<41" tzdata
WORKDIR /seed
COPY schema.sql seed.py ./
CMD ["python", "seed.py"]
