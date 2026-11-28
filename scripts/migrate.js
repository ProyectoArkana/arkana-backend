#!/usr/bin/env node
// Prepara la base de datos al arrancar en la nube: ejecuta, en orden, el esquema y las semillas.
// Todos los .sql son idempotentes (IF NOT EXISTS / ON CONFLICT), así que correrlos en cada
// despliegue es seguro y no duplica datos.
//
//   node scripts/migrate.js        (lo llama scripts/start-cloud.js antes de levantar los servicios)
const fs = require('fs');
const path = require('path');
const { getPool } = require('@arkana/shared');

const FILES = ['init-db.sql', 'seed-cartas.sql', 'seed-cartas-v3.sql', 'seed-arte-fisicas.sql'];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function waitForDb(pool, attempts = 30) {
  for (let i = 1; i <= attempts; i++) {
    try {
      await pool.query('SELECT 1');
      return;
    } catch (e) {
      console.log(`[migrate] esperando a PostgreSQL (${i}/${attempts}): ${e.message}`);
      await sleep(5000);
    }
  }
  throw new Error('PostgreSQL no respondió a tiempo');
}

async function migrate() {
  const pool = getPool();
  await waitForDb(pool);
  for (const file of FILES) {
    const full = path.resolve(__dirname, '..', file);
    if (!fs.existsSync(full)) {
      console.log(`[migrate] (omitido, no existe) ${file}`);
      continue;
    }
    const t0 = Date.now();
    await pool.query(fs.readFileSync(full, 'utf8'));
    console.log(`[migrate] OK ${file} (${Date.now() - t0} ms)`);
  }
}

module.exports = { migrate };

if (require.main === module) {
  migrate()
    .then(() => getPool().end())
    .catch((e) => {
      console.error('[migrate] falló:', e.message);
      process.exit(1);
    });
}
