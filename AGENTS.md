# AGENTS.md — Pilates Booking (MVP)

## Objetivo
Web app para un estudio de pilates:
- Admin publica clases (capacidad y mínimo).
- Alumnos reservan/cancelan.
- Al llegar el cutoff, la clase se CONFIRMA o CANCELA según `min_required`.
- Notificar automáticamente por WhatsApp cuando se confirme o cancele.

## Stack
- Next.js (App Router) + TypeScript + npm
- Tailwind CSS + shadcn/ui
- Supabase (Postgres + Auth + RLS)
- Scheduler: Supabase Cron (pg_cron)
- WhatsApp: Twilio (templates + opt-in)

## Comandos
- Install: npm install
- Dev: npm run dev
- Lint: npm run lint
- Typecheck: npm run typecheck
- Build: npm run build

## Reglas no negociables
- No introducir dependencias nuevas sin justificar.
- No loguear secretos/tokens (server/client).
- Idempotencia: el job no puede notificar dos veces.
- Negocio crítico: validar server-side (Zod) + asegurar con RLS.

## Estructura de código
- src/app/** rutas y UI
- src/features/** por dominio (classes, bookings, notifications, auth)
- src/lib/** supabase client, env, helpers
- supabase/migrations/** SQL + RLS

## Definition of Done (por PR)
- Cambios mínimos y encapsulados
- Lint + typecheck pasan
- Sin secretos en logs
