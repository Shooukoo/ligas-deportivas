import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { PGlite } from "@electric-sql/pglite";
import { beforeAll, describe, expect, it } from "vitest";

// Aplica las migraciones en un Postgres en memoria (PGlite) con un esquema `auth`
// mínimo que imita a Supabase, y prueba las reglas de permisos y la tabla.

const MIGRACIONES = join(__dirname, "..", "migrations");

const AUTH_STUB = `
  create schema auth;
  create table auth.users (id uuid primary key);
  create function auth.uid() returns uuid language sql stable as $$
    select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
  $$;
  create role anon nologin;
  create role authenticated nologin;
`;

const ADMIN = "00000000-0000-0000-0000-00000000000a";
const OPERADOR = "00000000-0000-0000-0000-00000000000b";
const OTRO_OPERADOR = "00000000-0000-0000-0000-00000000000c";

let db: PGlite;

async function como<T>(usuario: string | null, fn: () => Promise<T>): Promise<T> {
  await db.exec(`set role ${usuario ? "authenticated" : "anon"}`);
  await db.query(`select set_config('request.jwt.claim.sub', $1, false)`, [usuario ?? ""]);
  try {
    return await fn();
  } finally {
    await db.exec("reset role");
    await db.query(`select set_config('request.jwt.claim.sub', '', false)`);
  }
}

beforeAll(async () => {
  db = new PGlite();
  await db.exec(AUTH_STUB);
  for (const archivo of readdirSync(MIGRACIONES).sort()) {
    await db.exec(readFileSync(join(MIGRACIONES, archivo), "utf8"));
  }
  await db.exec(`
    grant usage on schema public, auth to anon, authenticated;
    grant select on all tables in schema public to anon;
    grant select, insert, update, delete on all tables in schema public to authenticated;
    grant execute on all functions in schema auth to anon, authenticated;

    insert into auth.users values ('${ADMIN}'), ('${OPERADOR}'), ('${OTRO_OPERADOR}');
    insert into liga (id, nombre, ciudad) values ('10000000-0000-0000-0000-000000000001', 'Liga Sahuayo', 'Sahuayo');
    insert into perfil (id, liga_id, nombre, rol) values
      ('${ADMIN}', '10000000-0000-0000-0000-000000000001', 'Admin', 'admin'),
      ('${OPERADOR}', '10000000-0000-0000-0000-000000000001', 'Mesa 1', 'operador'),
      ('${OTRO_OPERADOR}', '10000000-0000-0000-0000-000000000001', 'Mesa 2', 'operador');
    insert into temporada (id, liga_id, nombre, estado) values
      ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Apertura 2027', 'en_curso');
    insert into categoria (id, temporada_id, nombre) values
      ('30000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'Libre');
    insert into equipo (id, liga_id, nombre) values
      ('40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Halcones'),
      ('40000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'Toros'),
      ('40000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'Coyotes');
    insert into inscripcion (id, equipo_id, categoria_id) values
      ('50000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001'),
      ('50000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001'),
      ('50000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001');
    insert into jugador (id, liga_id, nombre, apellido) values
      ('60000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Ana', 'López');
    insert into jugador_privado (jugador_id, fecha_nacimiento) values
      ('60000000-0000-0000-0000-000000000001', '2010-05-01');
    insert into partido (id, categoria_id, jornada, local_id, visita_id, estado, operador_id) values
      ('70000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 1,
       '50000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000002', 'programado', '${OPERADOR}');
    insert into partido (id, categoria_id, jornada, local_id, visita_id, estado, ausente_id, puntos_local, puntos_visita) values
      ('70000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001', 1,
       '50000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000002', 'no_presentacion',
       '50000000-0000-0000-0000-000000000002', 20, 0);
  `);
});

describe("permisos", () => {
  it("el público ve partidos pero no datos privados de jugadores", async () => {
    await como(null, async () => {
      const partidos = await db.query("select id from partido");
      expect(partidos.rows).toHaveLength(2);
      const privados = await db.query("select * from jugador_privado");
      expect(privados.rows).toHaveLength(0);
    });
  });

  it("el público no puede escribir", async () => {
    await expect(
      como(null, () => db.query("update partido set puntos_local = 99")),
    ).rejects.toThrow();
  });

  it("el operador asignado registra eventos y marcador de su partido", async () => {
    await como(OPERADOR, async () => {
      await db.query(
        `insert into evento_partido (partido_id, tipo, inscripcion_id, valor, cuarto)
         values ('70000000-0000-0000-0000-000000000001', 'punto', '50000000-0000-0000-0000-000000000001', 3, 1)`,
      );
      const r = await db.query(
        `update partido set puntos_local = 3, estado = 'en_juego'
         where id = '70000000-0000-0000-0000-000000000001' returning id`,
      );
      expect(r.rows).toHaveLength(1);
    });
  });

  it("otro operador no puede tocar un partido que no es suyo", async () => {
    await como(OTRO_OPERADOR, async () => {
      const r = await db.query(
        `update partido set puntos_local = 50 where id = '70000000-0000-0000-0000-000000000001' returning id`,
      );
      expect(r.rows).toHaveLength(0);
      await expect(
        db.query(
          `insert into evento_partido (partido_id, tipo, valor, cuarto)
           values ('70000000-0000-0000-0000-000000000001', 'punto', 2, 1)`,
        ),
      ).rejects.toThrow();
    });
  });

  it("el operador no puede cambiar los equipos del partido", async () => {
    await expect(
      como(OPERADOR, () =>
        db.query(
          `update partido set visita_id = '50000000-0000-0000-0000-000000000003'
           where id = '70000000-0000-0000-0000-000000000001'`,
        ),
      ),
    ).rejects.toThrow(/administrador/);
  });

  it("corregir un partido cerrado deja historial", async () => {
    await como(OPERADOR, () =>
      db.query(
        `update partido set puntos_local = 70, puntos_visita = 65, estado = 'finalizado'
         where id = '70000000-0000-0000-0000-000000000001'`,
      ),
    );
    await como(ADMIN, () =>
      db.query(`update partido set puntos_visita = 66 where id = '70000000-0000-0000-0000-000000000001'`),
    );
    const h = await db.query<{ antes: { puntos_visita: number }; despues: { puntos_visita: number } }>(
      "select antes, despues from historial_cambios",
    );
    expect(h.rows).toHaveLength(1);
    expect(h.rows[0].antes.puntos_visita).toBe(65);
    expect(h.rows[0].despues.puntos_visita).toBe(66);
  });
});

describe("tabla de posiciones", () => {
  it("aplica 2 por victoria, 1 por derrota y 0 por no presentación", async () => {
    const r = await db.query<{ equipo: string; pj: number; pg: number; pp: number; dif: number; pts: number }>(
      "select equipo, pj, pg, pp, dif, pts from tabla_posiciones order by pts desc, dif desc",
    );
    const porEquipo = Object.fromEntries(r.rows.map((f) => [f.equipo, f]));
    expect(porEquipo.Halcones).toMatchObject({ pj: 1, pg: 1, pp: 0, dif: 4, pts: 2 });
    expect(porEquipo.Coyotes).toMatchObject({ pj: 1, pg: 1, pp: 0, dif: 20, pts: 2 });
    // Toros: perdió 70-66 (1 pt) y no se presentó (0 pts)
    expect(porEquipo.Toros).toMatchObject({ pj: 2, pg: 0, pp: 2, pts: 1 });
  });
});
