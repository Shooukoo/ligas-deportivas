# ADR 0002: Mesa de control en vivo en el MVP, video en fase 2

- Fecha: 2026-12-03
- Estado: aceptada

## Contexto

El marcador lo carga la persona que opera el partido desde la app, con control de puntos,
faltas, tiempos muertos, cambios y jugadas clave. Las repeticiones y la transmisión en video
cuestan mucho más en tiempo y en almacenamiento.

## Decisión

El MVP incluye la mesa de control sin video. Cada acción es una fila de `evento_partido`; el
marcador de `partido` se actualiza a la par y ambos se transmiten por Supabase Realtime.
El video (repeticiones y transmisión) queda para la fase 2.

## Consecuencias

- El MVP crece a 55 puntos de historias (9 sprints de 2 semanas).
- La bitácora de eventos deja lista la base para estadísticas por jugador en la fase 2.
