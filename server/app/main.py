import os

from fastapi import FastAPI

# Mode du serveur, lu dans l'environnement ("dev" si la variable n'existe pas)
ENV = os.environ.get("PETSIM_ENV", "dev")
if ENV not in ("dev", "prod"):
    raise RuntimeError(f"PETSIM_ENV invalide : {ENV} (attendu : dev ou prod)")
IS_PROD = ENV == "prod"

# En production, les pages de documentation automatiques sont supprimées
app = FastAPI(
    title="Pet Sim API",
    docs_url=None if IS_PROD else "/docs",
    redoc_url=None if IS_PROD else "/redoc",
    openapi_url=None if IS_PROD else "/openapi.json",
)


@app.get("/health")
def health():
    return {"ok": True}