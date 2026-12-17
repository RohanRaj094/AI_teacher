# Web Production Deployment Guide — AI Teacher

## 1. Architecture Separation (Dev vs Production)

- **Development**: Flutter Web / Windows runs against `http://127.0.0.1:8000/api/v1` with SQLite (`backend/.env`, `AI_PROVIDER=demo`).
- **Production**: Flutter Web static bundle (`frontend/build/web`) is served over HTTPS via Nginx / CDN, while FastAPI runs behind TLS with PostgreSQL and environment-injected `AI_API_KEY` (`backend/.env.production`). No API keys or database credentials ever ship inside `frontend/build/web`.

## 2. Production Frontend Build

### Option A: Same-Origin Reverse Proxy (Recommended — Zero CORS Issues)
When Nginx (or Caddy/Cloudflare) proxies `/api/v1/` to FastAPI on the same domain:
```powershell
cd frontend
flutter build web --release
```
`ApiConstants.defaultBaseUrl` automatically resolves `${Uri.base.origin}/api/v1` when hosted on any non-localhost domain.

### Option B: Separate API Subdomain (e.g. `https://api.aiteacher.edu`)
Inject the API URL at build time:
```powershell
cd frontend
flutter build web --release --dart-define=API_BASE_URL=https://api.aiteacher.edu/api/v1
```
And set `CORS_ORIGINS=https://app.aiteacher.edu` in `backend/.env`.

## 3. Production Backend & PostgreSQL Deployment

1. Copy `backend/.env.production.example` to `backend/.env.production` and set:
   - `SECRET_KEY` (strong 48+ byte random string)
   - `DATABASE_URL=postgresql+psycopg://...`
   - `CORS_ORIGINS=https://your-web-domain.com`
   - `AI_PROVIDER=openai_compatible` and `AI_API_KEY=...`
2. Apply Alembic database migrations:
   ```bash
   alembic upgrade head
   ```
3. Run with Docker Compose:
   ```bash
   docker compose up -d --build
   ```
   - Web app: `http://localhost:8080` (front with TLS via Caddy/Certbot/Cloudflare in production)
   - FastAPI docs: `http://localhost:8000/docs`

## 4. Static Hosting Alternatives (Firebase Hosting / Vercel / Cloudflare Pages)

1. Build with explicit backend URL:
   `flutter build web --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1`
2. Deploy `frontend/build/web` and configure SPA fallback rewrites (`/* -> /index.html` HTTP 200) so refreshing `/classroom/12` works directly.
3. Ensure `CORS_ORIGINS` on the FastAPI host includes the static hosting URL.
