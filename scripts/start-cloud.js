#!/usr/bin/env node
// Arranque en contenedor (Azure Container Apps): migra la base de datos y levanta los 6
// microservicios como procesos hijos. El gateway (puerto 3000) es el único expuesto.
// Si un servicio cae, el contenedor termina y Azure lo reinicia (política de reinicio).
//
// Los servicios se comunican por 127.0.0.1 dentro del mismo contenedor. La cola de matchmaking y
// las partidas viven en memoria, por eso el despliegue usa UNA sola réplica.
const { spawn } = require('child_process');
const path = require('path');
const { migrate } = require('./migrate');

const SERVICES = [
  ['auth', 'services/auth-service/src/index.js'],
  ['users', 'services/user-service/src/index.js'],
  ['cards', 'services/card-service/src/index.js'],
  ['match', 'services/match-service/src/index.js'],
  ['queue', 'services/matchmaking-service/src/index.js'],
  ['gateway', 'services/api-gateway/src/index.js'],
];

const children = [];
let stopping = false;

function stopAll(code) {
  if (stopping) return;
  stopping = true;
  children.forEach((c) => c.kill('SIGTERM'));
  setTimeout(() => process.exit(code), 3000).unref();
}

async function main() {
  if (process.env.RUN_MIGRATIONS !== 'false') {
    await migrate();
    await require('@arkana/shared').getPool().end();
  }
  for (const [name, file] of SERVICES) {
    const child = spawn(process.execPath, [path.resolve(__dirname, '..', file)], { stdio: 'inherit', env: process.env });
    child.on('exit', (code, signal) => {
      if (stopping) return;
      console.error(`[start] el servicio "${name}" terminó (código ${code}, señal ${signal}); reiniciando el contenedor`);
      stopAll(1);
    });
    children.push(child);
  }
  console.log('[start] 6 microservicios en marcha; gateway en el puerto', process.env.GATEWAY_PORT || 3000);
}

process.on('SIGTERM', () => stopAll(0));
process.on('SIGINT', () => stopAll(0));

main().catch((e) => {
  console.error('[start] no se pudo arrancar:', e.message);
  process.exit(1);
});
