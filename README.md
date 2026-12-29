# BuildFlow Nepal — Integrated ERP baseline v0.2

This package combines the initial DWG/PDF quantity-takeoff prototype with the confirmed integrated ERP architecture.

## Product decisions
- Single construction company workspace; multiple role-based users.
- Nepal-first defaults: NPR, Kathmandu district, configurable fiscal years.
- DWG and PDF prioritized for CAD takeoff.
- iPhone and desktop responsive web app.
- Open-source-first and no paid AI/CAD API dependency.

## Existing prototype
- `api/`: FastAPI CAD upload/inspection/calibration prototype.
- `web/`: initial CAD takeoff interface.
- `docs/ARCHITECTURE.md`: integrated module scope, roles, connected workflows and controls.

## Important status
This is not yet a complete ERP. The existing CAD prototype remains an early measurement slice. The architecture document defines the whole system; accounting, inventory, payroll, procurement, billing and project modules still require implementation, tests and module-specific permissions.

## Local CAD API
```bash
cd api
python -m venv .venv
# Windows: .venv\\Scripts\\activate
source .venv/bin/activate
pip install -r requirements.txt
uvicorn main:app --reload
```

## Local web app
```bash
cd web
npm install
npm run dev
```

## Next implementation milestones
1. Supabase schema, authentication, company onboarding and least-privilege role policies.
2. Project, employee, supplier, material and client master records.
3. Estimates/BOQ, district rate import and revision approvals.
4. Procurement, inventory and accounting posting workflows.
5. Scheduling, site diary, billing, payroll and reporting.
6. CAD drawing viewer, takeoff review and BBS calculation validation.

Do not publish service-role keys to the browser. Keep drawing storage private. GitHub repository creation and deployment have not been performed by this package.


## GitHub Pages deployment
The repository includes `.github/workflows/deploy.yml`. In GitHub, open Settings → Pages → Build and deployment → Source and choose **GitHub Actions**. Push the repository files to the `main` branch; the workflow builds `web/` with Vite and publishes `web/dist`. The Vite base path is configured for the repository name `buildflow-nepal`.
