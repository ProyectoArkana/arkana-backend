const { Pool } = require('pg');
const { loadEnv } = require('./env');

let pool;

// Un solo pool por proceso.
function getPool() {
  if (pool) return pool;
  loadEnv();

  // En la nube (Azure Database for PostgreSQL) la conexión va cifrada: DB_SSL=true.
  // DB_SSL_STRICT=true además valida el certificado del servidor contra las CA de Node.
  const ssl = process.env.DB_SSL === 'true' ? { rejectUnauthorized: process.env.DB_SSL_STRICT === 'true' } : undefined;

  pool = new Pool(
    process.env.DATABASE_URL
      ? { connectionString: process.env.DATABASE_URL, ssl }
      : {
          host: process.env.DB_HOST || 'localhost',
          port: Number(process.env.DB_PORT || 5432),
          user: process.env.DB_USER || 'arkana_admin',
          password: process.env.DB_PASSWORD || 'secretpassword',
          database: process.env.DB_NAME || 'arkana_db',
          ssl,
          max: Number(process.env.DB_POOL_MAX || 5), // 6 procesos comparten un servidor pequeño
        },
  );

  pool.on('error', (err) => console.error('[db] error inesperado en el pool:', err.message));
  return pool;
}

module.exports = { getPool };
