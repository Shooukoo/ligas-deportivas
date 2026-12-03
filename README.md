# Liga de Básquetbol de Sahuayo

App web instalable en el teléfono para ver los partidos de la liga (calendario, resultados,
tabla y partidos en vivo) y administrarla desde una mesa de control.

- Plan de desarrollo: https://claude.ai/artifact/BWNhmnML6s467FeBK7Necx
- Modelo de datos: [docs/modelo-de-datos.md](docs/modelo-de-datos.md)
- Decisiones de arquitectura: [docs/adr](docs/adr)

## Stack

Next.js (App Router, TypeScript, Tailwind) · Supabase (PostgreSQL, Auth, Storage, Realtime) ·
Vercel · GitHub Actions.

## Empezar

Requisitos: Node.js 22 o más reciente.

```bash
npm install
cp .env.example .env.local   # llena la URL y la clave publicable de tu proyecto de Supabase
npm run dev                  # http://localhost:3000
```

### Base de datos

Las migraciones están en `supabase/migrations/`. Para aplicarlas a tu proyecto de Supabase:

```bash
npx supabase login
npx supabase link --project-ref TU_PROJECT_REF
npx supabase db push
```

Para una base local completa con Docker: `npx supabase start`.

## Comandos

| Comando | Qué hace |
| --- | --- |
| `npm run dev` | Servidor de desarrollo |
| `npm run lint` | ESLint |
| `npm run typecheck` | Genera tipos de rutas y revisa TypeScript |
| `npm test` | Pruebas con Vitest, incluidas las de permisos de la base en PGlite |
| `npm run build` | Build de producción |

## Forma de trabajo

- `main` protegida; una rama por historia (`feature/HU-xx-...`) y squash merge.
- Commits con Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`).
- Cada pull request pasa lint, tipos, pruebas y build en CI.
