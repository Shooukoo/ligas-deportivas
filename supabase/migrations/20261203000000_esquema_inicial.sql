-- Esquema inicial de la app de la liga (MVP, fase 0).
-- Ver docs/modelo-de-datos.md para el diagrama y las reglas.

-- ============================================================
-- Tipos
-- ============================================================

create type rol_usuario as enum ('admin', 'operador');
create type estado_temporada as enum ('borrador', 'en_curso', 'terminada');
create type formato_torneo as enum ('jornadas', 'jornadas_playoffs', 'rapido');
create type fase_partido as enum ('regular', 'grupos', 'playoff');
create type estado_partido as enum ('programado', 'en_juego', 'finalizado', 'suspendido', 'no_presentacion');
create type tipo_evento as enum (
  'inicio_cuarto', 'fin_cuarto', 'punto', 'falta', 'tiempo_muerto', 'cambio', 'jugada_clave'
);

-- ============================================================
-- Liga y usuarios
-- ============================================================

create table liga (
  id uuid primary key default gen_random_uuid(),
  nombre text not null,
  ciudad text,
  logo_url text,
  descripcion text,
  zona_horaria text not null default 'America/Mexico_City',
  creado_en timestamptz not null default now()
);

-- Un perfil por usuario de Supabase Auth. El público no tiene perfil.
create table perfil (
  id uuid primary key references auth.users (id) on delete cascade,
  liga_id uuid not null references liga (id) on delete cascade,
  nombre text not null,
  rol rol_usuario not null,
  creado_en timestamptz not null default now()
);

-- ============================================================
-- Temporadas y torneos
-- ============================================================

-- Una temporada es un torneo: por jornadas (1 o 2 vueltas), con playoffs o rápido.
create table temporada (
  id uuid primary key default gen_random_uuid(),
  liga_id uuid not null references liga (id) on delete cascade,
  nombre text not null,
  formato formato_torneo not null default 'jornadas',
  vueltas smallint not null default 1 check (vueltas in (1, 2)),
  fecha_inicio date,
  fecha_fin date,
  estado estado_temporada not null default 'borrador',
  pts_victoria smallint not null default 2,
  pts_derrota smallint not null default 1,
  pts_no_presentacion smallint not null default 0,
  -- Marcador que se registra al equipo presente cuando el rival no se presenta (FIBA: 20-0).
  marcador_no_presentacion smallint not null default 20,
  -- Orden de desempate. Valores permitidos: enfrentamiento_puntos, enfrentamiento_diferencia,
  -- enfrentamiento_anotados, diferencia_total, anotados_total.
  criterios_desempate text[] not null default array[
    'enfrentamiento_puntos', 'enfrentamiento_diferencia', 'enfrentamiento_anotados',
    'diferencia_total', 'anotados_total'
  ],
  minutos_por_cuarto smallint not null default 10,
  calendario_publicado_en timestamptz,
  creado_en timestamptz not null default now(),
  check (fecha_fin is null or fecha_inicio is null or fecha_fin >= fecha_inicio)
);

create table categoria (
  id uuid primary key default gen_random_uuid(),
  temporada_id uuid not null references temporada (id) on delete cascade,
  nombre text not null,
  unique (temporada_id, nombre)
);

create table cancha (
  id uuid primary key default gen_random_uuid(),
  liga_id uuid not null references liga (id) on delete cascade,
  nombre text not null,
  direccion text
);

-- ============================================================
-- Equipos y jugadores
-- ============================================================

create table equipo (
  id uuid primary key default gen_random_uuid(),
  liga_id uuid not null references liga (id) on delete cascade,
  nombre text not null,
  logo_url text,
  color_primario text,
  color_secundario text,
  unique (liga_id, nombre)
);

-- Datos de contacto del equipo: solo administradores.
create table equipo_contacto (
  equipo_id uuid primary key references equipo (id) on delete cascade,
  contacto_nombre text,
  contacto_telefono text
);

-- Equipo inscrito en una categoría de una temporada.
create table inscripcion (
  id uuid primary key default gen_random_uuid(),
  equipo_id uuid not null references equipo (id) on delete cascade,
  categoria_id uuid not null references categoria (id) on delete cascade,
  unique (equipo_id, categoria_id)
);

create table jugador (
  id uuid primary key default gen_random_uuid(),
  liga_id uuid not null references liga (id) on delete cascade,
  nombre text not null,
  apellido text not null,
  foto_url text
);

-- Datos personales del jugador: nunca públicos (puede haber menores de edad).
create table jugador_privado (
  jugador_id uuid primary key references jugador (id) on delete cascade,
  fecha_nacimiento date,
  telefono text,
  consentimiento_tutor boolean not null default false
);

-- Jugador en el plantel de un equipo para una temporada.
create table plantel (
  id uuid primary key default gen_random_uuid(),
  jugador_id uuid not null references jugador (id) on delete cascade,
  inscripcion_id uuid not null references inscripcion (id) on delete cascade,
  numero_camiseta smallint check (numero_camiseta between 0 and 99),
  es_capitan boolean not null default false,
  unique (jugador_id, inscripcion_id),
  unique (inscripcion_id, numero_camiseta)
);

-- ============================================================
-- Partidos y mesa de control
-- ============================================================

create table partido (
  id uuid primary key default gen_random_uuid(),
  categoria_id uuid not null references categoria (id) on delete cascade,
  fase fase_partido not null default 'regular',
  jornada smallint,
  ronda text, -- para playoffs y torneos rápidos: "Semifinal", "Final", "Grupo A"...
  fecha_hora timestamptz,
  cancha_id uuid references cancha (id) on delete set null,
  local_id uuid not null references inscripcion (id) on delete cascade,
  visita_id uuid not null references inscripcion (id) on delete cascade,
  puntos_local smallint not null default 0 check (puntos_local >= 0),
  puntos_visita smallint not null default 0 check (puntos_visita >= 0),
  estado estado_partido not null default 'programado',
  -- En no presentación: qué equipo no se presentó.
  ausente_id uuid references inscripcion (id),
  operador_id uuid references perfil (id) on delete set null,
  cuarto_actual smallint not null default 0,
  reloj_segundos integer,
  reloj_corriendo boolean not null default false,
  actualizado_en timestamptz not null default now(),
  check (local_id <> visita_id),
  check (estado <> 'no_presentacion' or ausente_id in (local_id, visita_id))
);

create index partido_categoria_idx on partido (categoria_id, jornada);
create index partido_operador_idx on partido (operador_id);

-- Bitácora jugada a jugada que registra la mesa de control.
create table evento_partido (
  id bigint generated always as identity primary key,
  partido_id uuid not null references partido (id) on delete cascade,
  tipo tipo_evento not null,
  inscripcion_id uuid references inscripcion (id),
  plantel_id uuid references plantel (id),
  -- punto: 1, 2 o 3; cambio: plantel que sale va en plantel_id y el que entra en plantel_entra_id
  valor smallint,
  plantel_entra_id uuid references plantel (id),
  cuarto smallint not null,
  segundo_reloj integer,
  descripcion text,
  anulado boolean not null default false, -- "deshacer" marca el evento como anulado
  creado_por uuid references perfil (id) default auth.uid(),
  creado_en timestamptz not null default now(),
  check (tipo <> 'punto' or valor in (1, 2, 3))
);

create index evento_partido_idx on evento_partido (partido_id, id);

-- Cada corrección de un marcador cerrado.
create table historial_cambios (
  id bigint generated always as identity primary key,
  partido_id uuid not null references partido (id) on delete cascade,
  usuario_id uuid references perfil (id) default auth.uid(),
  antes jsonb not null,
  despues jsonb not null,
  creado_en timestamptz not null default now()
);

-- ============================================================
-- Funciones auxiliares para permisos
-- ============================================================

create function es_admin() returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from perfil where id = auth.uid() and rol = 'admin');
$$;

create function es_operador_de(p_partido uuid) returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from partido
    where id = p_partido and operador_id = auth.uid() and estado in ('programado', 'en_juego')
  );
$$;

-- ============================================================
-- Reglas del partido
-- ============================================================

-- Un operador no puede cambiar quién juega ni reabrir un partido cerrado;
-- toda corrección de un partido finalizado queda en historial_cambios.
create function validar_cambio_partido() returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  new.actualizado_en := now();

  if not es_admin() then
    if new.categoria_id <> old.categoria_id or new.local_id <> old.local_id
       or new.visita_id <> old.visita_id or new.operador_id is distinct from old.operador_id
       or new.fecha_hora is distinct from old.fecha_hora or new.cancha_id is distinct from old.cancha_id then
      raise exception 'Solo un administrador puede cambiar equipos, horario, cancha u operador';
    end if;
    if old.estado in ('finalizado', 'no_presentacion', 'suspendido') then
      raise exception 'El partido está cerrado; solo un administrador puede corregirlo';
    end if;
  end if;

  if old.estado in ('finalizado', 'no_presentacion')
     and (new.puntos_local, new.puntos_visita, new.estado) is distinct from (old.puntos_local, old.puntos_visita, old.estado) then
    insert into historial_cambios (partido_id, antes, despues)
    values (
      old.id,
      jsonb_build_object('puntos_local', old.puntos_local, 'puntos_visita', old.puntos_visita, 'estado', old.estado),
      jsonb_build_object('puntos_local', new.puntos_local, 'puntos_visita', new.puntos_visita, 'estado', new.estado)
    );
  end if;

  return new;
end;
$$;

create trigger partido_validar_cambio
before update on partido
for each row execute function validar_cambio_partido();

-- ============================================================
-- Tabla de posiciones (se calcula, nunca se guarda)
-- Orden base: puntos de tabla, diferencia, anotados. Los desempates de
-- enfrentamiento directo se aplican en la app (src/lib/tabla.ts).
-- ============================================================

create view tabla_posiciones with (security_invoker = true) as
with resultados as (
  select p.categoria_id, p.local_id as inscripcion_id, p.visita_id as rival_id,
         p.estado, p.ausente_id,
         p.puntos_local as a_favor, p.puntos_visita as en_contra
  from partido p
  where p.fase = 'regular' and p.estado in ('finalizado', 'no_presentacion')
  union all
  select p.categoria_id, p.visita_id, p.local_id,
         p.estado, p.ausente_id,
         p.puntos_visita, p.puntos_local
  from partido p
  where p.fase = 'regular' and p.estado in ('finalizado', 'no_presentacion')
)
select
  i.categoria_id,
  i.id as inscripcion_id,
  e.nombre as equipo,
  count(r.inscripcion_id)::int as pj,
  count(*) filter (where r.a_favor > r.en_contra)::int as pg,
  count(*) filter (where r.a_favor < r.en_contra)::int as pp,
  coalesce(sum(r.a_favor), 0)::int as pf,
  coalesce(sum(r.en_contra), 0)::int as pc,
  coalesce(sum(r.a_favor - r.en_contra), 0)::int as dif,
  coalesce(sum(
    case
      when r.estado = 'no_presentacion' and r.ausente_id = r.inscripcion_id then t.pts_no_presentacion
      when r.a_favor > r.en_contra then t.pts_victoria
      else t.pts_derrota
    end
  ), 0)::int as pts
from inscripcion i
join equipo e on e.id = i.equipo_id
join categoria c on c.id = i.categoria_id
join temporada t on t.id = c.temporada_id
left join resultados r on r.inscripcion_id = i.id
group by i.categoria_id, i.id, e.nombre;

-- ============================================================
-- Row Level Security
-- Lectura pública de lo que se muestra; escritura según rol.
-- ============================================================

alter table liga enable row level security;
alter table perfil enable row level security;
alter table temporada enable row level security;
alter table categoria enable row level security;
alter table cancha enable row level security;
alter table equipo enable row level security;
alter table equipo_contacto enable row level security;
alter table inscripcion enable row level security;
alter table jugador enable row level security;
alter table jugador_privado enable row level security;
alter table plantel enable row level security;
alter table partido enable row level security;
alter table evento_partido enable row level security;
alter table historial_cambios enable row level security;

-- Lectura pública
create policy lectura_publica on liga for select using (true);
create policy lectura_publica on temporada for select using (estado <> 'borrador' or es_admin());
create policy lectura_publica on categoria for select using (true);
create policy lectura_publica on cancha for select using (true);
create policy lectura_publica on equipo for select using (true);
create policy lectura_publica on inscripcion for select using (true);
create policy lectura_publica on jugador for select using (true);
create policy lectura_publica on plantel for select using (true);
create policy lectura_publica on partido for select using (true);
create policy lectura_publica on evento_partido for select using (not anulado or es_admin() or es_operador_de(partido_id));

-- Perfiles: cada quien ve el suyo; el admin ve y gestiona todos.
create policy perfil_propio on perfil for select using (id = auth.uid() or es_admin());
create policy perfil_admin on perfil for all using (es_admin()) with check (es_admin());

-- Administración total para admins.
create policy admin_todo on liga for all using (es_admin()) with check (es_admin());
create policy admin_todo on temporada for all using (es_admin()) with check (es_admin());
create policy admin_todo on categoria for all using (es_admin()) with check (es_admin());
create policy admin_todo on cancha for all using (es_admin()) with check (es_admin());
create policy admin_todo on equipo for all using (es_admin()) with check (es_admin());
create policy admin_todo on equipo_contacto for all using (es_admin()) with check (es_admin());
create policy admin_todo on inscripcion for all using (es_admin()) with check (es_admin());
create policy admin_todo on jugador for all using (es_admin()) with check (es_admin());
create policy admin_todo on jugador_privado for all using (es_admin()) with check (es_admin());
create policy admin_todo on plantel for all using (es_admin()) with check (es_admin());
create policy admin_todo on partido for all using (es_admin()) with check (es_admin());
create policy admin_todo on evento_partido for all using (es_admin()) with check (es_admin());
create policy admin_lectura on historial_cambios for select using (es_admin());

-- Mesa de control: el operador asignado opera su partido mientras está abierto.
create policy operador_partido on partido for update
  using (es_operador_de(id))
  with check (operador_id = auth.uid());

create policy operador_eventos_insertar on evento_partido for insert
  with check (es_operador_de(partido_id) and creado_por = auth.uid());

create policy operador_eventos_anular on evento_partido for update
  using (es_operador_de(partido_id))
  with check (es_operador_de(partido_id));

-- El marcador en vivo llega al público por Supabase Realtime.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table partido, evento_partido;
  end if;
end $$;
