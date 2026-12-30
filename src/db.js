const { Pool } = require('pg');

function createPool() {
  return new Pool({
    host: process.env.PGHOST || 'db',
    port: Number(process.env.PGPORT) || 5432,
    user: process.env.PGUSER || 'notes',
    password: process.env.PGPASSWORD || 'notes',
    database: process.env.PGDATABASE || 'notes',
    max: 5,
    connectionTimeoutMillis: 2000,
  });
}

// The app can start before Postgres accepts connections. Wait for it here and
// log how long that took, so the wait shows up in the logs as a number instead
// of the container crash-looping until the database happens to be ready.
async function waitForDatabase(pool, { attempts = 60, delayMs = 500 } = {}) {
  const started = Date.now();
  for (let attempt = 1; attempt <= attempts; attempt += 1) {
    try {
      await pool.query('SELECT 1');
      const ms = Date.now() - started;
      console.log(`db ready after ${ms}ms (attempts: ${attempt})`);
      return { ms, attempts: attempt };
    } catch (error) {
      console.log(`db not ready, attempt ${attempt}/${attempts}: ${error.code || error.message}`);
      await new Promise((resolve) => setTimeout(resolve, delayMs));
    }
  }
  throw new Error(`database not reachable after ${attempts} attempts`);
}

module.exports = { createPool, waitForDatabase };
