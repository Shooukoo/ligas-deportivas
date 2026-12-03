# Modelo de datos

La base vive en Supabase (PostgreSQL). Todo cambio se hace con una migración en
`supabase/migrations/`. La primera es `20261203000000_esquema_inicial.sql`.

```mermaid
erDiagram
    liga ||--o{ perfil : "tiene usuarios"
    liga ||--o{ temporada : organiza
    liga ||--o{ cancha : tiene
    liga ||--o{ equipo : tiene
    liga ||--o{ jugador : tiene
    temporada ||--o{ categoria : divide
    categoria ||--o{ inscripcion : "inscribe equipos"
    equipo ||--o{ inscripcion : "se inscribe"
    equipo ||--o| equipo_contacto : "contacto (privado)"
    jugador ||--o| jugador_privado : "datos (privados)"
    jugador ||--o{ plantel : "juega en"
    inscripcion ||--o{ plantel : "tiene plantel"
    categoria ||--o{ partido : agenda
    inscripcion ||--o{ partido : "local / visita"
    cancha ||--o{ partido : sede
    perfil ||--o{ partido : "opera la mesa"
    partido ||--o{ evento_partido : "jugada a jugada"
    plantel ||--o{ evento_partido : protagoniza
    partido ||--o{ historial_cambios : "correcciones"
```

## Tablas

| Tabla | Para qué sirve | Quién la escribe |
| --- | --- | --- |
| liga | La liga (nombre, ciudad, zona horaria) | Admin |
| perfil | Usuarios con sesión: `admin` u `operador` | Admin |
| temporada | Un torneo: formato (`jornadas`, `jornadas_playoffs`, `rapido`), vueltas, puntos y orden de desempate | Admin |
| categoria | Libre, Femenil, Sub-17… dentro de una temporada | Admin |
| cancha | Canchas y gimnasios | Admin |
| equipo / equipo_contacto | Equipo público y su contacto privado | Admin |
| jugador / jugador_privado | Jugador público y sus datos privados (fecha de nacimiento, teléfono, consentimiento del tutor) | Admin |
| inscripcion | Equipo inscrito en una categoría | Admin |
| plantel | Jugador en un equipo para una temporada, con número | Admin |
| partido | Partido, marcador, estado y reloj de la mesa de control | Admin; el operador asignado mientras está abierto |
| evento_partido | Bitácora de la mesa de control: puntos, faltas, tiempos muertos, cambios, jugadas clave | Operador asignado |
| historial_cambios | Cada corrección de un partido cerrado (automático) | Trigger |

## Reglas

- **La tabla de posiciones no se guarda.** Es la vista `tabla_posiciones`, calculada desde los
  partidos de fase regular finalizados o con no presentación. Los desempates por enfrentamiento
  directo (reglas FIBA) se aplican en la app.
- **Puntos FIBA por defecto:** 2 por victoria, 1 por derrota, 0 por no presentación (20-0).
  Se pueden cambiar en cada temporada.
- **Datos privados aparte.** Fecha de nacimiento, teléfonos y contacto van en tablas que solo
  lee un admin, porque puede haber menores de edad.
- **Permisos en la base (RLS).** El público lee sin sesión. El operador solo escribe en el
  partido que tiene asignado y solo mientras no está cerrado. Un partido cerrado solo lo corrige
  un admin y queda registrado en `historial_cambios`.
- **Deshacer en la mesa de control** marca el evento como `anulado`; nunca se borra.
- **Tiempo real.** `partido` y `evento_partido` se publican en Supabase Realtime para el
  marcador en vivo.

Las reglas de permisos y la tabla se prueban en `supabase/tests/esquema.test.ts`, que aplica
las migraciones en un Postgres en memoria (PGlite).
