# Imagen del backend de Aurora para la nube.
# Construir (desde la carpeta backend):  docker build -t aurora-backend .
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    ENTORNO=produccion \
    # El contenedor solo debe ser accesible a través del proxy HTTPS del proveedor. Así el backend
    # lee la IP real del usuario (la usa el límite de intentos de inicio de sesión).
    FORWARDED_ALLOW_IPS="*"

WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt

COPY app ./app
COPY scripts ./scripts

# No corre como root
RUN useradd --create-home --uid 10001 aurora && chown -R aurora /app
USER aurora

EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/salud', timeout=4).status == 200 else 1)"

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--workers", "2", "--no-server-header"]
