# ADR 0001: Next.js + Supabase como app web instalable

- Fecha: 2026-12-03
- Estado: aceptada

## Contexto

La app debe funcionar en teléfono y en computadora desde el inicio, la desarrolla una persona
con unas 2 horas diarias y debe operar en planes gratuitos durante la primera temporada.

## Decisión

Una sola app Next.js (TypeScript + Tailwind) instalable como PWA, con Supabase como base de
datos, inicio de sesión, archivos y tiempo real, y Vercel como hosting.

## Alternativas descartadas

- **Django + PWA:** tecnología conocida, pero habría que mantener servidor, autenticación y
  tiempo real (Channels) por cuenta propia.
- **Kotlin nativo + web aparte:** dos interfaces que mantener desde el día uno.

## Consecuencias

- Hay que aprender React y TypeScript (fase 0).
- Los permisos viven en la base (RLS) y se prueban con migraciones reales.
- Si más adelante hace falta estar en App Store o Google Play, se envuelve la PWA o se migra la
  interfaz a Expo con el mismo Supabase.
